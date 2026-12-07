#!/usr/bin/env bash
# ts-guardrails check: the definition of done for a change.
#
# Usage: check.sh [--base REF] [--lint-all] [--if-changed] [--help]
#   --base REF     what counts as "changed": diff against REF (default HEAD; in CI, e.g. origin/main)
#   --lint-all     lint the whole project; every finding counts
#   --if-changed   exit at once if nothing relevant changed since the last passing run
#
# Run it from anywhere inside the project. Settings: .agents/ts-guardrails.env
# Steps: guards, typecheck, lint (findings on changed lines), suppressions, test.
# Linting is optional: the lint step runs the project's own linter and is left out
# when the project has none. It uses only ESLint options that every version accepts.
# Projects installed with only the "testing" layer run the test step alone.
# Exit status: 0 = all required steps passed, 1 = a step failed, 2 = could not run.

set -o pipefail

die() { echo "check.sh: $*" >&2; exit 2; }

here=$(cd "$(dirname "$0")" && pwd)
root=$(git rev-parse --show-toplevel 2>/dev/null) || root=$PWD
cd "$root" || die "cannot cd to $root"

env_file=.agents/ts-guardrails.env
if [ -f "$env_file" ]; then
  # shellcheck disable=SC1090
  . "./$env_file" || die "failed to read $env_file"
fi

layers="testing typescript"
[ -f .agents/ts-guardrails.layers ] && layers=$(tr -s '[:space:]' ' ' <.agents/ts-guardrails.layers | sed 's/ $//')
[ -n "${GUARDRAILS_LAYERS:-}" ] && layers=$GUARDRAILS_LAYERS
has_layer() { case " $layers " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

base=${GUARDRAILS_DIFF_BASE:-HEAD}
lint_all=0
if_changed=0
while [ $# -gt 0 ]; do
  case $1 in
    --base) [ $# -ge 2 ] || die "--base needs a git ref"; base=$2; shift 2 ;;
    --base=*) base=${1#*=}; shift ;;
    --lint-all) lint_all=1; shift ;;
    --if-changed) if_changed=1; shift ;;
    -h|--help) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
done

command -v node >/dev/null 2>&1 || die "node is not installed or not on PATH"

ts_specs=('*.ts' '*.tsx' '*.mts' '*.cts')
if has_layer typescript; then
  watch_specs=("${ts_specs[@]}" '*.js' '*.jsx' '*.mjs' '*.cjs' '*package.json' '*tsconfig*.json'
               '*eslint.config.*' '*.eslintrc*' "$env_file" .agents/ts-guardrails.layers)
else
  watch_specs=(.)
fi

in_git=0
has_base=0
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  in_git=1
  git rev-parse --verify --quiet "$base^{commit}" >/dev/null && has_base=1
  # A fresh repository has no HEAD yet (everything counts as changed). Any other bad ref is an error.
  [ $has_base = 1 ] || [ "$base" = HEAD ] || die "unknown git ref for --base: $base"
fi

# Changed (vs the diff base) and untracked files matching the given pathspecs, one per line.
changed_files() {
  [ $in_git = 1 ] || return 0
  {
    if [ $has_base = 1 ]; then
      git diff --name-only --diff-filter=ACMR "$base" -- "$@"
    else
      git ls-files --cached -- "$@"
    fi
    git ls-files --others --exclude-standard -- "$@"
  } 2>/dev/null | grep -v -e '^node_modules/' -e '/node_modules/' | sort -u
}

untracked_files() {
  [ $in_git = 1 ] || return 0
  git ls-files --others --exclude-standard -- "$@" 2>/dev/null | grep -v -e '^node_modules/' -e '/node_modules/'
}

# Fingerprint of the current changes, so --if-changed can skip repeat runs.
change_stamp() {
  {
    printf 'layers=%s base=%s\n' "$layers" "$base"
    [ $has_base = 1 ] && git diff --binary "$base" -- "${watch_specs[@]}"
    untracked_files "${watch_specs[@]}" |
      while IFS= read -r f; do printf '%s\n' "$f"; cat "$f"; done
  } 2>/dev/null | git hash-object --stdin
}

if [ $in_git = 1 ]; then
  log_dir=$(git rev-parse --absolute-git-dir)/ts-guardrails
else
  log_dir=${TMPDIR:-/tmp}/ts-guardrails-$(printf '%s' "$root" | cksum | cut -d' ' -f1)
fi
stamp_file=$log_dir/last-pass

if [ $if_changed = 1 ] && [ $in_git = 1 ]; then
  if [ -z "$(changed_files "${watch_specs[@]}")" ] &&
     { [ $has_base = 0 ] || git diff --quiet "$base" -- "${watch_specs[@]}"; }; then
    echo "ts-guardrails: no relevant changes since $base; nothing to check."
    exit 0
  fi
  if [ -f "$stamp_file" ] && [ "$(cat "$stamp_file")" = "$(change_stamp)" ]; then
    echo "ts-guardrails: no changes since the last passing check."
    exit 0
  fi
fi

mkdir -p "$log_dir" || die "cannot create $log_dir"

# ---- result bookkeeping -----------------------------------------------------
results=""
failures=""
overall=0
record() {  # step status note [log]
  results="$results$1|$2|$3
"
  case $2 in
    FAIL)
      overall=1
      failures="$failures$1|${4:-}
" ;;
    SKIP|WARN)
      [ "${GUARDRAILS_STRICT:-0}" = 1 ] && overall=1 ;;
  esac
}

run_logged() {  # log command-string
  local log=$1
  printf '$ %s\n' "$2" >"$log"
  bash -c "$2" >>"$log" 2>&1
}

# ---- project facts ----------------------------------------------------------
pm=npm
if [ -f pnpm-lock.yaml ]; then pm=pnpm
elif [ -f yarn.lock ]; then pm=yarn
elif [ -f bun.lock ] || [ -f bun.lockb ]; then pm=bun
fi

pkg_script() {  # prints the package.json script named $1, or nothing
  [ -f package.json ] || return 0
  node -e '
    let s = {}
    try { s = JSON.parse(require("fs").readFileSync("package.json", "utf8")).scripts || {} } catch {}
    process.stdout.write(typeof s[process.argv[1]] === "string" ? s[process.argv[1]] : "")
  ' "$1" 2>/dev/null
}

find_bin() {  # prints a runnable path for the tool $1: the project's own copy first, then PATH
  if [ -x "node_modules/.bin/$1" ]; then echo "node_modules/.bin/$1"; return; fi
  command -v "$1" 2>/dev/null
}

if has_layer typescript; then
  tsc_bin=$(find_bin tsc)
  # Only the project's own ESLint: a global one wouldn't have the project's plugins.
  eslint_bin=
  [ -x node_modules/.bin/eslint ] && eslint_bin=node_modules/.bin/eslint
  # Any ESLint config counts: flat config (ESLint 9 and later) or .eslintrc (ESLint 8 and earlier).
  eslint_config=
  for f in eslint.config.js eslint.config.mjs eslint.config.cjs eslint.config.ts eslint.config.mts eslint.config.cts \
           .eslintrc .eslintrc.js .eslintrc.cjs .eslintrc.json .eslintrc.yml .eslintrc.yaml; do
    [ -f "$f" ] && { eslint_config=$f; break; }
  done
  if [ -z "$eslint_config" ] && [ -f package.json ] &&
     node -e 'process.exit(JSON.parse(require("fs").readFileSync("package.json", "utf8")).eslintConfig ? 0 : 1)' 2>/dev/null; then
    eslint_config=package.json
  fi

  # ---- guards: is the project set up so the other steps mean something? -----
  guard_missing=""
  if [ -n "$tsc_bin" ] && "$tsc_bin" --showConfig >"$log_dir/tsconfig.json" 2>"$log_dir/guards.log"; then
    guard_missing=$(node -e '
      const o = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).compilerOptions || {}
      const missing = ["strict", "noUncheckedIndexedAccess"].filter((k) => o[k] !== true)
      process.stdout.write(missing.join(", "))
    ' "$log_dir/tsconfig.json" 2>>"$log_dir/guards.log")
    if [ -z "$guard_missing" ]; then record guards PASS "tsconfig has strict and noUncheckedIndexedAccess"
    else record guards WARN "tsconfig is missing: $guard_missing (see assets/tsconfig.guardrails.json in the skill)"; fi
  else
    record guards SKIP "couldn't read the TypeScript config (is TypeScript installed, and is there a tsconfig.json?)"
  fi

  # ---- typecheck: the whole project, every time -----------------------------
  typecheck_cmd=${GUARDRAILS_TYPECHECK_CMD:-}
  if [ -z "$typecheck_cmd" ]; then
    if [ -n "$(pkg_script typecheck)" ]; then typecheck_cmd="$pm run typecheck"
    elif [ -n "$tsc_bin" ]; then typecheck_cmd="\"$tsc_bin\" --noEmit --pretty false"
    fi
  fi
  if [ -z "$typecheck_cmd" ]; then
    record typecheck SKIP "TypeScript not found (install it, or set GUARDRAILS_TYPECHECK_CMD)"
  elif run_logged "$log_dir/typecheck.log" "$typecheck_cmd"; then
    record typecheck PASS "$typecheck_cmd"
  else
    n=$(grep -c 'error TS[0-9]' "$log_dir/typecheck.log")
    record typecheck FAIL "$n type error(s)" "$log_dir/typecheck.log"
  fi

  # ---- lint: optional; the project's own linter, findings on changed lines count ----
  lint_script=$(pkg_script lint)
  if [ -n "${GUARDRAILS_LINT_CMD:-}" ]; then
    if run_logged "$log_dir/lint.log" "$GUARDRAILS_LINT_CMD"; then record lint PASS "$GUARDRAILS_LINT_CMD"
    else record lint FAIL "$GUARDRAILS_LINT_CMD" "$log_dir/lint.log"; fi
  elif [ -z "$eslint_config" ] || { [ $lint_all = 1 ] && [ -n "$lint_script" ]; }; then
    # No ESLint config (another linter, or none), or the whole project was asked for:
    # the project's own "lint" script knows best how to run it.
    if [ -z "$lint_script" ]; then
      record lint NONE "no linter configured (linting is optional)"
    elif run_logged "$log_dir/lint.log" "$pm run lint"; then
      record lint PASS "$pm run lint"
    else
      record lint FAIL "$pm run lint" "$log_dir/lint.log"
    fi
  elif [ -z "$eslint_bin" ]; then
    record lint SKIP "$eslint_config exists but ESLint isn't installed in node_modules (install the dependencies, or set GUARDRAILS_LINT_CMD)"
  else
    lint_files=()
    if [ $lint_all = 1 ] || [ $in_git = 0 ]; then
      lint_files=(.)
    else
      while IFS= read -r f; do [ -f "$f" ] && lint_files+=("$f"); done < <(changed_files "${ts_specs[@]}")
    fi
    if [ ${#lint_files[@]} = 0 ]; then
      record lint PASS "no changed TypeScript files"
    else
      # Only options that every ESLint version and config format accepts.
      "$eslint_bin" --format json "${lint_files[@]}" >"$log_dir/eslint.json" 2>"$log_dir/eslint.err"
      eslint_status=$?
      if [ $eslint_status -ge 2 ] || [ ! -s "$log_dir/eslint.json" ]; then
        { echo "\$ $eslint_bin --format json ${lint_files[*]}"; cat "$log_dir/eslint.err"; } >"$log_dir/lint.log"
        record lint FAIL "ESLint could not run" "$log_dir/lint.log"
      else
        mode=changed
        { [ $lint_all = 1 ] || [ $in_git = 0 ]; } && mode=all
        lint_base=
        [ $has_base = 1 ] && lint_base=$base
        node "$here/changed-lines.mjs" lint "$log_dir/eslint.json" "$mode" "$lint_base" >"$log_dir/lint.raw" 2>&1
        lint_status=$(sed -n 's/^STATUS=//p' "$log_dir/lint.raw" | tail -n 1)
        note=$(sed -n 's/^NOTE=//p' "$log_dir/lint.raw" | tail -n 1)
        grep -v -e '^STATUS=' -e '^NOTE=' "$log_dir/lint.raw" >"$log_dir/lint.log"
        case $lint_status in
          pass) record lint PASS "$note" ;;
          fail) record lint FAIL "$note" "$log_dir/lint.log" ;;
          *) record lint FAIL "couldn't read ESLint's output" "$log_dir/lint.raw" ;;
        esac
      fi
    fi
  fi

  # ---- suppressions: new comments that switch a check off -------------------
  if [ $in_git = 1 ]; then
    sup_base=
    [ $has_base = 1 ] && sup_base=$base
    changed_files "${ts_specs[@]}" >"$log_dir/changed-ts.txt"
    node "$here/changed-lines.mjs" suppressions "$log_dir/changed-ts.txt" "$sup_base" >"$log_dir/suppressions.raw" 2>&1
    sup_status=$(sed -n 's/^STATUS=//p' "$log_dir/suppressions.raw" | tail -n 1)
    note=$(sed -n 's/^NOTE=//p' "$log_dir/suppressions.raw" | tail -n 1)
    grep -v -e '^STATUS=' -e '^NOTE=' "$log_dir/suppressions.raw" >"$log_dir/suppressions.log"
    case $sup_status in
      pass) record suppress PASS "$note" ;;
      warn) record suppress WARN "$note" ;;
      fail) record suppress FAIL "$note" "$log_dir/suppressions.log" ;;
      *) record suppress FAIL "couldn't scan the changes" "$log_dir/suppressions.raw" ;;
    esac
  else
    record suppress SKIP "not a git repository, so changed lines are unknown"
  fi
fi

# ---- test -------------------------------------------------------------------
test_cmd=${GUARDRAILS_TEST_CMD:-}
if [ -z "$test_cmd" ]; then
  script=$(pkg_script test)
  case $script in
    ''|*'no test specified'*) ;;
    *) test_cmd="$pm test" ;;
  esac
fi
if [ -z "$test_cmd" ]; then
  record test WARN "no test command (add a \"test\" script to package.json, or set GUARDRAILS_TEST_CMD)"
elif CI=${CI:-1} run_logged "$log_dir/test.log" "$test_cmd"; then
  record test PASS "$test_cmd"
else
  record test FAIL "$test_cmd" "$log_dir/test.log"
fi

# ---- summary ----------------------------------------------------------------
echo "ts-guardrails check (layers: $layers; changes since $base)"
printf '%s' "$results" | while IFS='|' read -r step status note; do
  [ -n "$step" ] && printf '  %-10s %-5s %s\n' "$step" "$status" "$note"
done

printf '%s' "$failures" | while IFS='|' read -r step log; do
  [ -n "$step" ] || continue
  echo
  case $step in
    typecheck)
      echo "--- typecheck: first errors (full log: $log) ---"
      grep -A 3 'error TS[0-9]' "$log" | head -n 40 ;;
    test)
      echo "--- test: last output (full log: $log) ---"
      tail -n 40 "$log" ;;
    *)
      echo "--- $step (full log: $log) ---"
      [ -n "$log" ] && head -n 40 "$log" ;;
  esac
done

if [ $overall = 0 ]; then
  echo
  if printf '%s' "$results" | grep -Eq '\|(SKIP|WARN)\|'; then
    echo "Passed, but SKIP and WARN steps were not verified. Report them to the user as printed."
  else
    echo "All steps passed."
  fi
  [ $in_git = 1 ] && change_stamp >"$stamp_file"
  exit 0
fi

echo
if printf '%s' "$results" | grep -q '|FAIL|'; then
  echo "Failed. Fix the cause of each FAIL (don't cast, suppress, or weaken the check), then run this again."
else
  echo "Failed: GUARDRAILS_STRICT=1 treats SKIP and WARN as failures."
fi
exit 1
