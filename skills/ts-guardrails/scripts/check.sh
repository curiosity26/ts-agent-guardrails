#!/usr/bin/env bash
# ts-guardrails check: the definition of done for a change.
#
# Usage: check.sh [--base REF] [--lint-all] [--workspace NAME] [--if-changed] [--help]
#   --base REF        what counts as "changed": diff against REF (default HEAD; in CI, e.g. origin/main)
#   --lint-all        lint the whole project; every finding counts
#   --workspace NAME  in a workspace, check one package only, by its name or its folder
#   --if-changed      exit at once if nothing relevant changed since the last passing run
#
# The project is the folder this skill is installed in, so it can be run from anywhere.
# Installed at the root of a repository, it checks the whole repository. Installed in one
# package of a workspace, or in a subfolder, it checks that folder and nothing outside it.
# Settings: .agents/ts-guardrails.env in the project.
# Steps: guards, typecheck, lint (findings on changed lines), suppressions, test.
# Linting is optional: the lint step runs the project's own linter and is left out
# when the project has none. It uses only ESLint options that every version accepts.
# Projects installed with only the "testing" layer run the test step alone.
#
# The package manager is the one named in "packageManager" in package.json, else the
# one whose lockfile is in the project: pnpm, yarn, bun, then npm.
#
# In a workspace (npm, yarn, pnpm or bun), guards, typecheck and test run in every
# package, unless the root package.json has its own script for the step, which then
# runs instead. Lint does the same when the ESLint configs are in the packages.
#
# A package's own files win over the project's. With its own .agents/ts-guardrails.layers
# that leaves out "typescript", the TypeScript steps skip it. With its own
# .agents/ts-guardrails.env, its type-check and test commands come from there. With its
# own install of this skill, that copy checks it, and the result is the "nested" step.
#
# Exit status: 0 = all required steps passed, 1 = a step failed, 2 = could not run.

set -o pipefail

die() { echo "check.sh: $*" >&2; exit 2; }

here=$(cd "$(dirname "$0")" && pwd -P)
# The skill sits in <project>/.agents/skills/<name>, or in another dot folder such as
# .claude. Anywhere else, the project is the git repository, or the current folder.
installed_re='^(.*)/[.][^/]+/skills/[^/]+/scripts$'
if [[ $here =~ $installed_re ]]; then
  root=${BASH_REMATCH[1]}
else
  root=$(git rev-parse --show-toplevel 2>/dev/null) || root=$PWD
fi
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
ws_only=""
while [ $# -gt 0 ]; do
  case $1 in
    --base) [ $# -ge 2 ] || die "--base needs a git ref"; base=$2; shift 2 ;;
    --base=*) base=${1#*=}; shift ;;
    --lint-all) lint_all=1; shift ;;
    --workspace) [ $# -ge 2 ] || die "--workspace needs a package name or folder"; ws_only=$2; shift 2 ;;
    --workspace=*) ws_only=${1#*=}; shift ;;
    --if-changed) if_changed=1; shift ;;
    -h|--help) sed -n '2,31p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

# Folders with their own install of this skill, one per line. Their files are theirs to check.
nested_list=""

# Changed (vs the diff base) and untracked files matching the given pathspecs, one per line.
changed_files() {
  [ $in_git = 1 ] || return 0
  {
    if [ $has_base = 1 ]; then
      git diff --name-only --relative --diff-filter=ACMR "$base" -- "$@"
    else
      git ls-files --cached -- "$@"
    fi
    git ls-files --others --exclude-standard -- "$@"
  } 2>/dev/null | grep -v -e '^node_modules/' -e '/node_modules/' |
    awk -v list="$nested_list" '
      BEGIN { count = split(list, nested, "\n") }
      { for (i = 1; i <= count; i++) if (nested[i] != "" && index($0, nested[i] "/") == 1) next; print }
    ' | sort -u
}

untracked_files() {
  [ $in_git = 1 ] || return 0
  git ls-files --others --exclude-standard -- "$@" 2>/dev/null | grep -v -e '^node_modules/' -e '/node_modules/'
}

# Fingerprint of the current changes, so --if-changed can skip repeat runs.
change_stamp() {
  {
    printf 'layers=%s base=%s workspace=%s\n' "$layers" "$base" "$ws_only"
    [ $has_base = 1 ] && git diff --binary "$base" -- "${watch_specs[@]}"
    untracked_files "${watch_specs[@]}" |
      while IFS= read -r f; do printf '%s\n' "$f"; cat "$f"; done
  } 2>/dev/null | git hash-object --stdin
}

if [ $in_git = 1 ]; then
  log_dir=$(git rev-parse --absolute-git-dir)/ts-guardrails
  # A project inside a larger repository keeps its own logs and its own last-pass stamp.
  git_prefix=$(git rev-parse --show-prefix)
  [ -n "$git_prefix" ] && log_dir=$log_dir/$(printf '%s' "${git_prefix%/}" | tr '/ ' '__')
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
# Where the package manager's files and node_modules can be: this folder, then each folder
# above it in the same repository. A workspace keeps them at its root.
lookup_dirs=(.)
if [ $in_git = 1 ]; then
  cdup=$(git rev-parse --show-cdup)
  above=..
  while [ -n "$cdup" ]; do
    lookup_dirs+=("$above")
    above=$above/..
    cdup=${cdup#../}
  done
fi

# The package manager: the one package.json names, else the one whose lockfile is found.
pm_field=""
pm_locks=""
for d in "${lookup_dirs[@]}"; do
  if [ -z "$pm_field" ] && [ -f "$d/package.json" ]; then
    pm_field=$(node -e '
      let name = ""
      try { name = String(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).packageManager || "") } catch {}
      process.stdout.write(name.split("@")[0])
    ' "$d/package.json" 2>/dev/null)
  fi
  if [ -z "$pm_locks" ]; then
    [ -f "$d/pnpm-lock.yaml" ] && pm_locks="$pm_locks pnpm"
    [ -f "$d/yarn.lock" ] && pm_locks="$pm_locks yarn"
    { [ -f "$d/bun.lock" ] || [ -f "$d/bun.lockb" ]; } && pm_locks="$pm_locks bun"
    { [ -f "$d/package-lock.json" ] || [ -f "$d/npm-shrinkwrap.json" ]; } && pm_locks="$pm_locks npm"
  fi
done
pm_locks=${pm_locks# }
case $pm_field in
  npm|yarn|pnpm|bun)
    pm=$pm_field
    case " $pm_locks " in
      "  "|*" $pm "*) ;;
      *) record pm WARN "package.json names $pm as the package manager, but the lockfile is for $pm_locks" ;;
    esac ;;
  *)
    pm=${pm_locks%% *}
    pm=${pm:-npm}
    case $pm_locks in
      *" "*) record pm WARN "lockfiles for more than one package manager ($pm_locks); using $pm (set \"packageManager\" in package.json to choose)" ;;
    esac ;;
esac
# "bun test" is bun's own test runner, not the package's script.
pm_test="$pm test"
[ "$pm" = bun ] && pm_test="bun run test"

pkg_script() {  # prints the package.json script named $1, or nothing
  [ -f package.json ] || return 0
  node -e '
    let s = {}
    try { s = JSON.parse(require("fs").readFileSync("package.json", "utf8")).scripts || {} } catch {}
    process.stdout.write(typeof s[process.argv[1]] === "string" ? s[process.argv[1]] : "")
  ' "$1" 2>/dev/null
}

local_bin() {  # prints the project's own copy of the tool $1: in the folder $2 if given, here, or a folder above
  local d
  if [ -n "${2:-}" ] && [ -x "$2/node_modules/.bin/$1" ]; then echo "$2/node_modules/.bin/$1"; return; fi
  for d in "${lookup_dirs[@]}"; do
    if [ -x "$d/node_modules/.bin/$1" ]; then echo "${d#./}/node_modules/.bin/$1"; return; fi
  done
  return 1
}

find_bin() {  # prints a runnable path for the tool $1: the project's own copy first, then PATH
  local_bin "$@" || command -v "$1" 2>/dev/null
}

# Workspace packages, when the project is a workspace: folder, flags and name, in step.
# The flags are described in workspaces.mjs.
ws_dirs=()
ws_flags=()
ws_names=()
if [ -f package.json ]; then
  while IFS=$'\t' read -r ws_dir ws_flag ws_name; do
    [ -n "$ws_dir" ] || continue
    ws_dirs+=("$ws_dir")
    ws_flags+=("$ws_flag")
    ws_names+=("${ws_name:-$ws_dir}")
  done < <(node "$here/workspaces.mjs" 2>/dev/null)
fi
if [ -n "$ws_only" ]; then
  [ ${#ws_dirs[@]} -gt 0 ] ||
    die "--workspace needs a workspace: package.json has no \"workspaces\", and there is no pnpm-workspace.yaml"
  ws_want=${ws_only#./}
  ws_want=${ws_want%/}
  ws_pick=-1
  for i in "${!ws_dirs[@]}"; do
    if [ "${ws_names[$i]}" = "$ws_want" ] || [ "${ws_dirs[$i]}" = "$ws_want" ]; then ws_pick=$i; fi
  done
  [ $ws_pick -ge 0 ] || die "no workspace package named $ws_only. The packages are: ${ws_names[*]}"
  ws_dirs=("${ws_dirs[$ws_pick]}")
  ws_flags=("${ws_flags[$ws_pick]}")
  ws_names=("${ws_names[$ws_pick]}")
fi

ws_setting() {  # prints what the package in the folder $1 sets the variable $2 to in its own settings, or nothing
  [ -f "$1/.agents/ts-guardrails.env" ] || return 0
  (
    unset "$2"
    # shellcheck disable=SC1090
    . "$1/.agents/ts-guardrails.env" >/dev/null 2>&1
    printf '%s' "${!2:-}"
  )
}

# A package's own files win over the project's.
skill_name=$(basename "$(dirname "$here")")
# A copy never hands a package to itself, and nesting stops long before it could loop.
nested_depth=${GUARDRAILS_NESTED_DEPTH:-0}
[ "$nested_depth" -lt 5 ] || die "checks are nested more than 5 deep. Is a copy of the skill installed inside itself?"
nested_dirs=()
nested_names=()
nested_checks=()
kept_dirs=()
kept_flags=()
kept_names=()
ws_typecheck_cmds=()
ws_test_cmds=()
for i in "${!ws_dirs[@]}"; do
  ws_dir=${ws_dirs[$i]}
  # Its own install of this skill: that copy checks it.
  ws_own=""
  for d in .agents .claude; do
    if [ -z "$ws_own" ] && [ -f "$ws_dir/$d/skills/$skill_name/scripts/check.sh" ] &&
       ! [ "$ws_dir/$d/skills/$skill_name/scripts/check.sh" -ef "$here/check.sh" ]; then
      ws_own=$ws_dir/$d/skills/$skill_name/scripts/check.sh
    fi
  done
  if [ -n "$ws_own" ]; then
    nested_dirs+=("$ws_dir")
    nested_names+=("${ws_names[$i]}")
    nested_checks+=("$ws_own")
    nested_list="$nested_list$ws_dir
"
    continue
  fi
  # Its own settings: commands for the type-check and the tests, run in its folder.
  ws_flag=${ws_flags[$i]}
  ws_typecheck_cmd=$(ws_setting "$ws_dir" GUARDRAILS_TYPECHECK_CMD)
  ws_test_cmd=$(ws_setting "$ws_dir" GUARDRAILS_TEST_CMD)
  [ -n "$ws_typecheck_cmd" ] && ws_flag=${ws_flag}c
  [ -n "$ws_test_cmd" ] && ws_flag=${ws_flag}t
  # Its own layers: without "typescript", the TypeScript steps leave it out.
  if [ -f "$ws_dir/.agents/ts-guardrails.layers" ] && ! grep -qw typescript "$ws_dir/.agents/ts-guardrails.layers"; then
    ws_flag=$(printf '%s' "$ws_flag" | tr -d 'scle-')
    ws_flag=${ws_flag:--}
  fi
  kept_dirs+=("$ws_dir")
  kept_flags+=("$ws_flag")
  kept_names+=("${ws_names[$i]}")
  ws_typecheck_cmds+=("$ws_typecheck_cmd")
  ws_test_cmds+=("$ws_test_cmd")
done
ws_total=${#ws_dirs[@]}
ws_dirs=("${kept_dirs[@]}")
ws_flags=("${kept_flags[@]}")
ws_names=("${kept_names[@]}")
nested_args=(--base "$base")
[ $lint_all = 1 ] && nested_args+=(--lint-all)
# --workspace on a package with its own install: that copy does the whole job.
if [ -n "$ws_only" ] && [ ${#nested_dirs[@]} -gt 0 ]; then
  exec env -u GUARDRAILS_TYPECHECK_CMD -u GUARDRAILS_LINT_CMD -u GUARDRAILS_TEST_CMD -u GUARDRAILS_LAYERS \
    -u GUARDRAILS_DIFF_BASE GUARDRAILS_NESTED_DEPTH=$((nested_depth + 1)) "${nested_checks[0]}" "${nested_args[@]}"
fi
ws_count=${#ws_dirs[@]}
ws_has() {  # true when any selected package has the flag $1
  local flags
  for flags in ${ws_flags[@]+"${ws_flags[@]}"}; do
    case $flags in *"$1"*) return 0 ;; esac
  done
  return 1
}
# With --workspace, only that package's changed files count for lint and suppressions.
scoped_ts_specs=("${ts_specs[@]}")
[ -n "$ws_only" ] && scoped_ts_specs=("${ts_specs[@]/#/${ws_dirs[0]}/}")

if has_layer typescript; then
  tsc_bin=$(find_bin tsc)
  # Only the project's own ESLint: a global one wouldn't have the project's plugins.
  eslint_bin=$(local_bin eslint)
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
  missing_options() {  # prints the required compiler options that the resolved config in $1 lacks
    node -e '
      const o = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).compilerOptions || {}
      const missing = ["strict", "noUncheckedIndexedAccess"].filter((k) => o[k] !== true)
      process.stdout.write(missing.join(", "))
    ' "$1" 2>>"$log_dir/guards.log"
  }
  : >"$log_dir/guards.log"
  if ws_has s; then
    # A workspace: every package with a tsconfig.json has to have the options.
    guard_ok=0
    guard_bad=""
    guard_unread=""
    for i in "${!ws_dirs[@]}"; do
      case ${ws_flags[$i]} in *s*) ;; *) continue ;; esac
      ws_tsc=$(find_bin tsc "${ws_dirs[$i]}")
      if [ -n "$ws_tsc" ] && "$ws_tsc" --showConfig -p "${ws_dirs[$i]}" >"$log_dir/tsconfig.json" 2>>"$log_dir/guards.log"; then
        guard_missing=$(missing_options "$log_dir/tsconfig.json")
        if [ -z "$guard_missing" ]; then guard_ok=$((guard_ok + 1))
        else guard_bad="${guard_bad:+$guard_bad; }${ws_names[$i]} ($guard_missing)"; fi
      else
        guard_unread="${guard_unread:+$guard_unread, }${ws_names[$i]}"
      fi
    done
    if [ -n "$guard_bad" ]; then
      record guards WARN "tsconfig is missing options in: $guard_bad (see assets/tsconfig.guardrails.json in the skill)"
    elif [ -n "$guard_unread" ]; then
      record guards SKIP "couldn't read the TypeScript config of: $guard_unread (is TypeScript installed?)"
    else
      record guards PASS "$guard_ok package(s) have strict and noUncheckedIndexedAccess"
    fi
  elif [ -n "$tsc_bin" ] && "$tsc_bin" --showConfig >"$log_dir/tsconfig.json" 2>>"$log_dir/guards.log"; then
    guard_missing=$(missing_options "$log_dir/tsconfig.json")
    if [ -z "$guard_missing" ]; then record guards PASS "tsconfig has strict and noUncheckedIndexedAccess"
    else record guards WARN "tsconfig is missing: $guard_missing (see assets/tsconfig.guardrails.json in the skill)"; fi
  else
    record guards SKIP "couldn't read the TypeScript config (is TypeScript installed, and is there a tsconfig.json?)"
  fi

  # ---- typecheck: the whole project, every time -----------------------------
  typecheck_cmd=${GUARDRAILS_TYPECHECK_CMD:-}
  # In a workspace, each package is type-checked on its own, unless the root has a
  # "typecheck" script. A root tsconfig.json is left alone there: it is usually a list
  # of references, or a base that the packages extend, and checks nothing by itself.
  typecheck_packages=0
  if [ -z "$typecheck_cmd" ] && { ws_has s || ws_has c; } && { [ -n "$ws_only" ] || [ -z "$(pkg_script typecheck)" ]; }; then
    typecheck_packages=1
  fi
  if [ -z "$typecheck_cmd" ] && [ $typecheck_packages = 0 ]; then
    if [ -n "$(pkg_script typecheck)" ]; then typecheck_cmd="$pm run typecheck"
    elif [ -n "$tsc_bin" ] && [ -f tsconfig.json ]; then typecheck_cmd="\"$tsc_bin\" --noEmit --pretty false"
    fi
  fi
  if [ $typecheck_packages = 1 ]; then
    : >"$log_dir/typecheck.log"
    tc_ran=0
    tc_failed=""
    for i in "${!ws_dirs[@]}"; do
      ws_dir=${ws_dirs[$i]}
      case ${ws_flags[$i]} in
        *c*)
          # The package's own command or script runs in its folder, so its error paths get the folder put back.
          if [ -n "${ws_typecheck_cmds[$i]}" ]; then ws_cmd="cd \"$ws_dir\" && ${ws_typecheck_cmds[$i]}"
          else ws_cmd="cd \"$ws_dir\" && $pm run typecheck"; fi ;;
        *s*)
          ws_tsc=$(find_bin tsc "$ws_dir")
          [ -n "$ws_tsc" ] || continue
          ws_cmd="\"$ws_tsc\" --noEmit --pretty false -p \"$ws_dir\"" ;;
        *) continue ;;
      esac
      tc_ran=$((tc_ran + 1))
      printf '== %s (%s)\n$ %s\n' "$ws_dir" "${ws_names[$i]}" "$ws_cmd" >>"$log_dir/typecheck.log"
      case ${ws_flags[$i]} in
        *c*)
          bash -c "$ws_cmd" 2>&1 |
            awk -v prefix="$ws_dir/" '/^[^ (]+\([0-9]+,[0-9]+\): error TS/ { print prefix $0; next } { print }' >>"$log_dir/typecheck.log" ;;
        *) bash -c "$ws_cmd" >>"$log_dir/typecheck.log" 2>&1 ;;
      esac || tc_failed="${tc_failed:+$tc_failed, }${ws_names[$i]}"
    done
    if [ $tc_ran = 0 ]; then
      record typecheck SKIP "TypeScript not found (install it, or set GUARDRAILS_TYPECHECK_CMD)"
    elif [ -z "$tc_failed" ]; then
      record typecheck PASS "$tc_ran package(s)"
    else
      n=$(grep -c 'error TS[0-9]' "$log_dir/typecheck.log")
      record typecheck FAIL "$n type error(s) in: $tc_failed" "$log_dir/typecheck.log"
    fi
  elif [ -z "$typecheck_cmd" ] && [ -n "$tsc_bin" ]; then
    record typecheck SKIP "no tsconfig.json and no \"typecheck\" script (add one, or set GUARDRAILS_TYPECHECK_CMD)"
  elif [ -z "$typecheck_cmd" ]; then
    record typecheck SKIP "TypeScript not found (install it, or set GUARDRAILS_TYPECHECK_CMD)"
  elif run_logged "$log_dir/typecheck.log" "$typecheck_cmd"; then
    record typecheck PASS "$typecheck_cmd"
  else
    n=$(grep -c 'error TS[0-9]' "$log_dir/typecheck.log")
    record typecheck FAIL "$n type error(s)" "$log_dir/typecheck.log"
  fi

  # ---- lint: optional; the project's own linter, findings on changed lines count ----
  # Reads ESLint's JSON in eslint.json and keeps the findings that count. Sets lint_status
  # (pass, fail, or something else when the output couldn't be read) and note.
  eslint_verdict() {
    local mode=changed lint_base=''
    { [ $lint_all = 1 ] || [ $in_git = 0 ]; } && mode=all
    [ $has_base = 1 ] && lint_base=$base
    node "$here/changed-lines.mjs" lint "$log_dir/eslint.json" "$mode" "$lint_base" >"$log_dir/lint.raw" 2>&1
    lint_status=$(sed -n 's/^STATUS=//p' "$log_dir/lint.raw" | tail -n 1)
    note=$(sed -n 's/^NOTE=//p' "$log_dir/lint.raw" | tail -n 1)
    grep -v -e '^STATUS=' -e '^NOTE=' "$log_dir/lint.raw" >"$log_dir/lint.log"
  }
  lint_script=$(pkg_script lint)
  # In a workspace with no ESLint config at the root, each package's own linter runs,
  # unless the root has a "lint" script.
  lint_packages=0
  if [ -z "${GUARDRAILS_LINT_CMD:-}" ] && [ -z "$eslint_config" ] && { ws_has e || ws_has l; } &&
     { [ -n "$ws_only" ] || [ -z "$lint_script" ]; }; then
    lint_packages=1
  fi
  if [ -n "${GUARDRAILS_LINT_CMD:-}" ]; then
    if run_logged "$log_dir/lint.log" "$GUARDRAILS_LINT_CMD"; then record lint PASS "$GUARDRAILS_LINT_CMD"
    else record lint FAIL "$GUARDRAILS_LINT_CMD" "$log_dir/lint.log"; fi
  elif [ $lint_packages = 1 ]; then
    : >"$log_dir/lint.log"
    : >"$log_dir/eslint.err"
    lint_jsons=()
    lint_scripts=0        # packages whose "lint" script ran
    lint_broken=""        # packages where ESLint could not run
    lint_script_failed="" # packages whose "lint" script failed
    lint_missing=""       # packages with an ESLint config but no ESLint installed
    for i in "${!ws_dirs[@]}"; do
      ws_dir=${ws_dirs[$i]}
      case ${ws_flags[$i]} in
        *e*)
          # As at the root: when the whole project is asked for, the package's own "lint" script knows best.
          ws_lint_script=0
          case ${ws_flags[$i]} in *l*) [ $lint_all = 1 ] && ws_lint_script=1 ;; esac ;;
        *l*) ws_lint_script=1 ;;
        *) continue ;;
      esac
      if [ $ws_lint_script = 1 ]; then
        lint_scripts=$((lint_scripts + 1))
        ws_cmd="cd \"$ws_dir\" && $pm run lint"
        printf '== %s (%s)\n$ %s\n' "$ws_dir" "${ws_names[$i]}" "$ws_cmd" >>"$log_dir/lint.log"
        bash -c "$ws_cmd" >>"$log_dir/lint.log" 2>&1 || lint_script_failed="${lint_script_failed:+$lint_script_failed, }${ws_names[$i]}"
        continue
      fi
      # Only the project's own ESLint: the package's copy, else one from the folders above it.
      ws_eslint=$(local_bin eslint "$ws_dir")
      [ -n "$ws_eslint" ] && ws_eslint=$root/$ws_eslint
      if [ -z "$ws_eslint" ]; then
        lint_missing="${lint_missing:+$lint_missing, }${ws_names[$i]}"
        continue
      fi
      ws_files=()
      if [ $lint_all = 1 ] || [ $in_git = 0 ]; then
        ws_files=(.)
      else
        while IFS= read -r f; do [ -f "$f" ] && ws_files+=("${f#"$ws_dir"/}"); done < <(changed_files "${ts_specs[@]/#/$ws_dir/}")
      fi
      [ ${#ws_files[@]} = 0 ] && continue
      (cd "$ws_dir" && "$ws_eslint" --format json "${ws_files[@]}") >"$log_dir/eslint.$i.json" 2>>"$log_dir/eslint.err"
      if [ $? -ge 2 ] || [ ! -s "$log_dir/eslint.$i.json" ]; then
        lint_broken="${lint_broken:+$lint_broken, }${ws_names[$i]}"
      else
        lint_jsons+=("$log_dir/eslint.$i.json")
      fi
    done
    lint_status=pass
    note=""
    if [ ${#lint_jsons[@]} -gt 0 ] && [ -z "$lint_broken" ] && [ -z "$lint_script_failed" ]; then
      # One report for all the packages, so findings on changed lines are counted once.
      node -e '
        const fs = require("fs")
        const all = process.argv.slice(1).flatMap((file) => JSON.parse(fs.readFileSync(file, "utf8")))
        process.stdout.write(JSON.stringify(all))
      ' "${lint_jsons[@]}" >"$log_dir/eslint.json" 2>>"$log_dir/eslint.err"
      eslint_verdict
    fi
    if [ -n "$lint_broken" ]; then
      cat "$log_dir/eslint.err" >>"$log_dir/lint.log"
      record lint FAIL "ESLint could not run in: $lint_broken" "$log_dir/lint.log"
    elif [ -n "$lint_script_failed" ]; then
      record lint FAIL "$pm run lint failed in: $lint_script_failed" "$log_dir/lint.log"
    elif [ "$lint_status" = fail ]; then
      record lint FAIL "$note" "$log_dir/lint.log"
    elif [ "$lint_status" != pass ]; then
      record lint FAIL "couldn't read ESLint's output" "$log_dir/lint.raw"
    elif [ -n "$lint_missing" ]; then
      record lint SKIP "an ESLint config exists but ESLint isn't installed for: $lint_missing (install the dependencies, or set GUARDRAILS_LINT_CMD)"
    elif [ -n "$note" ]; then
      record lint PASS "$note"
    elif [ $lint_scripts -gt 0 ]; then
      record lint PASS "$lint_scripts package(s): $pm run lint"
    else
      record lint PASS "no changed TypeScript files"
    fi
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
      # With --workspace, the whole of that one package.
      if [ -n "$ws_only" ]; then lint_files=("${ws_dirs[0]}"); else lint_files=(.); fi
    else
      while IFS= read -r f; do [ -f "$f" ] && lint_files+=("$f"); done < <(changed_files "${scoped_ts_specs[@]}")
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
        eslint_verdict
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
    changed_files "${scoped_ts_specs[@]}" >"$log_dir/changed-ts.txt"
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
root_test=0
case $(pkg_script test) in
  ''|*'no test specified'*) ;;
  *) root_test=1 ;;
esac
# In a workspace, each package's own "test" script runs, unless the root has one.
test_packages=0
if [ -z "$test_cmd" ] && [ $ws_count -gt 0 ] && { [ -n "$ws_only" ] || [ $root_test = 0 ]; }; then
  test_packages=1
fi
if [ -z "$test_cmd" ] && [ $test_packages = 0 ] && [ $root_test = 1 ]; then
  test_cmd=$pm_test
fi
if [ $test_packages = 1 ]; then
  : >"$log_dir/test.log"
  test_ran=0
  test_without=0
  test_failed=""
  for i in "${!ws_dirs[@]}"; do
    case ${ws_flags[$i]} in
      *t*) ;;
      *) test_without=$((test_without + 1)); continue ;;
    esac
    test_ran=$((test_ran + 1))
    if [ -n "${ws_test_cmds[$i]}" ]; then ws_cmd="cd \"${ws_dirs[$i]}\" && ${ws_test_cmds[$i]}"
    else ws_cmd="cd \"${ws_dirs[$i]}\" && $pm_test"; fi
    printf '== %s (%s)\n$ %s\n' "${ws_dirs[$i]}" "${ws_names[$i]}" "$ws_cmd" >>"$log_dir/test.log"
    CI=${CI:-1} bash -c "$ws_cmd" >>"$log_dir/test.log" 2>&1 || test_failed="${test_failed:+$test_failed, }${ws_names[$i]}"
  done
  test_note="$test_ran package(s): $pm_test"
  [ $test_without -gt 0 ] && test_note="$test_note; $test_without without a \"test\" script"
  if [ $test_ran = 0 ]; then
    record test WARN "no \"test\" script in any workspace package (add one, or set GUARDRAILS_TEST_CMD)"
  elif [ -z "$test_failed" ]; then
    record test PASS "$test_note"
  else
    record test FAIL "failed in: $test_failed" "$log_dir/test.log"
  fi
elif [ -z "$test_cmd" ]; then
  record test WARN "no test command (add a \"test\" script to package.json, or set GUARDRAILS_TEST_CMD)"
elif CI=${CI:-1} run_logged "$log_dir/test.log" "$test_cmd"; then
  record test PASS "$test_cmd"
else
  record test FAIL "$test_cmd" "$log_dir/test.log"
fi

# ---- nested: packages with their own install are checked by that copy ---------
if [ ${#nested_dirs[@]} -gt 0 ]; then
  : >"$log_dir/nested.log"
  nested_failed=""
  nested_unverified=""
  for i in "${!nested_dirs[@]}"; do
    printf '== %s (%s): its own check\n' "${nested_dirs[$i]}" "${nested_names[$i]}" >>"$log_dir/nested.log"
    # The commands and layers set for this run are this project's, not the package's.
    env -u GUARDRAILS_TYPECHECK_CMD -u GUARDRAILS_LINT_CMD -u GUARDRAILS_TEST_CMD -u GUARDRAILS_LAYERS \
      -u GUARDRAILS_DIFF_BASE GUARDRAILS_NESTED_DEPTH=$((nested_depth + 1)) \
      "${nested_checks[$i]}" "${nested_args[@]}" >"$log_dir/nested.$i.log" 2>&1
    nested_status=$?
    cat "$log_dir/nested.$i.log" >>"$log_dir/nested.log"
    if [ $nested_status != 0 ]; then
      nested_failed="${nested_failed:+$nested_failed, }${nested_names[$i]}"
    elif grep -q 'SKIP and WARN steps were not verified' "$log_dir/nested.$i.log"; then
      nested_unverified="${nested_unverified:+$nested_unverified, }${nested_names[$i]}"
    fi
  done
  if [ -n "$nested_failed" ]; then
    record nested FAIL "the folder's own check failed in: $nested_failed" "$log_dir/nested.log"
  elif [ -n "$nested_unverified" ]; then
    record nested WARN "the folder's own check had SKIP or WARN steps in: $nested_unverified (run it there to see them)"
  else
    record nested PASS "${#nested_dirs[@]} folder(s) checked by their own install"
  fi
fi

# ---- summary ----------------------------------------------------------------
summary="layers: $layers; changes since $base"
[ -f package.json ] && summary="$summary; package manager: $pm"
if [ -n "$ws_only" ]; then summary="$summary; workspace: ${ws_names[0]}"
elif [ $ws_total -gt 0 ]; then summary="$summary; $ws_total workspace packages"; fi
echo "ts-guardrails check ($summary)"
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
