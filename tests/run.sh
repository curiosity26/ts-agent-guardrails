#!/usr/bin/env bash
# End-to-end tests. Installs the package into scratch projects, then checks that
# scripts/check.sh passes correct code and catches each kind of problem it promises to.
#
# Usage: tests/run.sh [-k] [-l] [test-name...]
#   -k          keep the scratch folder (it is always kept when a test fails)
#   -l          list the tests
#   test-name   run only these tests (default: all)
#
# Needs bash, git, Node.js 18+, jq, and a TypeScript compiler (tsc) on PATH.
# The lint tests use tests/stub-eslint.mjs in place of ESLint, so nothing is installed.

set -o pipefail

repo=$(cd "$(dirname "$0")/.." && pwd -P)
fixture=$repo/tests/fixtures/ts
skill_rel=.agents/skills/ts-guardrails
check_rel=$skill_rel/scripts/check.sh
hook_rel=$skill_rel/scripts/stop-hook.sh
version=$(tr -d '[:space:]' <"$repo/VERSION")

all_tests="install layers setup_script clean_pass type_error cross_file_error lint_changed_lines suppressions \
lint_is_optional guards tests_step if_changed_and_hook testing_only custom_commands"

keep=0
selected=""
while [ $# -gt 0 ]; do
  case $1 in
    -k) keep=1 ;;
    -l) for t in $all_tests; do echo "$t"; done; exit 0 ;;
    -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "run.sh: unknown option $1" >&2; exit 2 ;;
    *) selected="$selected $1" ;;
  esac
  shift
done
[ -n "$selected" ] || selected=$all_tests

# Scratch repositories get a fixed identity and ignore the user's git config
# (commit signing, hooks, templates).
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=tests GIT_AUTHOR_EMAIL=tests@example.invalid
export GIT_COMMITTER_NAME=tests GIT_COMMITTER_EMAIL=tests@example.invalid
unset GUARDRAILS_STRICT GUARDRAILS_LAYERS GUARDRAILS_DIFF_BASE GUARDRAILS_TYPECHECK_CMD GUARDRAILS_LINT_CMD GUARDRAILS_TEST_CMD

# A space in the path catches quoting bugs.
tmp=${TMPDIR:-/tmp}
work=$(mktemp -d "${tmp%/}/guardrails tests.XXXXXX") || exit 2
work=$(cd "$work" && pwd -P)

missing=""
for t in git node jq tsc; do command -v "$t" >/dev/null 2>&1 || missing="$missing $t"; done
if [ -n "$missing" ]; then
  echo "run.sh: missing tools:$missing" >&2
  exit 2
fi

echo "== Environment"
echo "  node:    $(node --version)"
echo "  tsc:     $(tsc --version)"
echo "  git:     $(git --version)"
echo "  scratch: $work"
echo

# ---- helpers ------------------------------------------------------------------
proj=""      # project folder the current test works in
out=""       # output of the last command
status=0     # exit status of the last command
last=""      # description of the last command
problem=""   # first assertion that failed in the current test

fail() { [ -n "$problem" ] || problem=$1; return 1; }

expect_status() {
  [ "$status" = "$1" ] || fail "expected exit status $1 from '$last', got $status"
}
expect_output() {
  printf '%s\n' "$out" | grep -Eq -- "$1" || fail "expected output matching /$1/ from '$last'"
}
refute_output() {
  if printf '%s\n' "$out" | grep -Eq -- "$1"; then fail "expected no output matching /$1/ from '$last'"; fi
}
expect_step() {  # step status [note regex]
  expect_output "^  $1 +$2( |\$)" || return 1
  [ -z "${3:-}" ] || expect_output "^  $1 +$2 +.*$3"
}
expect_file() { [ -e "$proj/$1" ] || fail "expected $1 to exist"; }
expect_in_file() {  # file regex
  grep -Eq -- "$2" "$proj/$1" 2>/dev/null || fail "expected $1 to match /$2/"
}
refute_in_file() {
  if grep -Eq -- "$2" "$proj/$1" 2>/dev/null; then fail "expected $1 not to match /$2/"; fi
}

# run_check [VAR=value...] [check.sh options...]
run_check() {
  local envs=()
  while [ $# -gt 0 ] && case $1 in -*) false ;; *=*) true ;; *) false ;; esac; do
    envs+=("$1"); shift
  done
  last="check.sh $*"
  [ ${#envs[@]} = 0 ] || last="${envs[*]} $last"
  out=$(cd "$proj" && env ${envs[@]+"${envs[@]}"} "./$check_rel" "$@" 2>&1)
  status=$?
}

run_install() {  # install.sh options...
  last="install.sh $*"
  out=$("$repo/install.sh" "$@" "$proj" 2>&1)
  status=$?
}

# run_setup DIR SCRIPT [options...]: runs the skill's own setup.sh from DIR, the way someone
# would after a skills CLI put the skill in the project. It goes through bash because a CLI
# may not keep the script executable.
run_setup() {
  local dir=$1 script=$2
  shift 2
  last="setup.sh $*"
  out=$(cd "$dir" && bash "$script" "$@" 2>&1)
  status=$?
}

commit_all() {
  git -C "$proj" add -A >/dev/null && git -C "$proj" commit -q -m "${1:-change}" >/dev/null
}

# new_project NAME [install options...]: a committed copy of the fixture with the package installed
# and the ESLint stand-in in node_modules/.bin.
new_project() {
  proj="$work/$1"
  shift
  mkdir -p "$proj"
  cp -R "$fixture/." "$proj/"
  printf 'node_modules/\n' >"$proj/.gitignore"
  mkdir -p "$proj/node_modules/.bin"
  cp "$repo/tests/stub-eslint.mjs" "$proj/node_modules/.bin/eslint"
  chmod +x "$proj/node_modules/.bin/eslint"
  git -C "$proj" init -q -b main
  run_install "$@" || return 1
  expect_status 0 || return 1
  commit_all "initial"
}

# ---- tests --------------------------------------------------------------------
test_install() {
  proj="$work/install"
  mkdir -p "$proj/.claude"
  git -C "$proj" init -q -b main
  printf '# My project\n\nKeep this line.\n' >"$proj/AGENTS.md"
  printf 'Project notes for Claude.\n' >"$proj/CLAUDE.md"
  printf '{"permissions": {"allow": ["Bash(ls)"]}}\n' >"$proj/.claude/settings.json"

  run_install --claude-hook
  expect_status 0 || return 1
  expect_file "$skill_rel/SKILL.md" || return 1
  expect_file "$skill_rel/references/type-safety.md" || return 1
  [ -x "$proj/$check_rel" ] || fail "check.sh is not executable" || return 1
  expect_in_file AGENTS.md '^Keep this line\.$' || return 1
  expect_in_file AGENTS.md "^<!-- BEGIN ts-guardrails v$version" || return 1
  expect_in_file AGENTS.md '^<!-- END ts-guardrails -->$' || return 1
  expect_in_file AGENTS.md '^### TypeScript$' || return 1
  expect_in_file AGENTS.md '`\.agents/skills/ts-guardrails/references/diagnostics\.md`' || return 1
  expect_in_file AGENTS.md '^    \.agents/skills/ts-guardrails/scripts/check\.sh$' || return 1
  refute_in_file AGENTS.md '^### React$' || return 1
  expect_in_file .agents/ts-guardrails.layers '^testing typescript$' || return 1
  expect_file .agents/ts-guardrails.env || return 1
  expect_in_file CLAUDE.md '^Project notes for Claude\.$' || return 1
  expect_in_file CLAUDE.md '^@AGENTS\.md$' || return 1
  [ -L "$proj/.claude/skills/ts-guardrails" ] || fail ".claude/skills/ts-guardrails is not a symlink" || return 1
  [ -f "$proj/.claude/skills/ts-guardrails/SKILL.md" ] || fail "the .claude/skills link doesn't resolve" || return 1
  jq -e '.permissions.allow[0] == "Bash(ls)" and (.hooks.Stop | length) == 1' "$proj/.claude/settings.json" >/dev/null ||
    fail "settings.json lost content or has no Stop hook" || return 1

  # Running it again changes nothing.
  commit_all "installed"
  echo "GUARDRAILS_STRICT=1" >>"$proj/.agents/ts-guardrails.env"
  commit_all "settings"
  run_install --claude-hook
  expect_status 0 || return 1
  [ -z "$(git -C "$proj" status --porcelain)" ] || fail "re-running install.sh changed files: $(git -C "$proj" status --porcelain)" || return 1
  expect_in_file .agents/ts-guardrails.env '^GUARDRAILS_STRICT=1$' || return 1

  # Local edits to the vendored skill need --force.
  echo "local edit" >>"$proj/$skill_rel/SKILL.md"
  run_install
  expect_status 1 || return 1
  expect_output 'uncommitted edits' || return 1
  run_install --force
  expect_status 0 || return 1
  refute_in_file "$skill_rel/SKILL.md" '^local edit$'
}

test_layers() {
  proj="$work/layers"
  mkdir -p "$proj"
  git -C "$proj" init -q -b main

  run_install --react
  expect_status 0 || return 1
  expect_in_file .agents/ts-guardrails.layers '^testing typescript react$' || return 1
  expect_in_file AGENTS.md '^### React$' || return 1
  expect_output 'suggested lint rules' || return 1

  # An update with no layer option keeps the layers.
  run_install
  expect_status 0 || return 1
  expect_in_file .agents/ts-guardrails.layers '^testing typescript react$' || return 1
  expect_in_file AGENTS.md '^### React$' || return 1

  run_install --testing-only
  expect_status 0 || return 1
  expect_in_file .agents/ts-guardrails.layers '^testing$' || return 1
  expect_in_file AGENTS.md '^### Every change$' || return 1
  refute_in_file AGENTS.md '^### TypeScript$' || return 1
  refute_output 'lint rules' || return 1
  [ "$(grep -c '^<!-- BEGIN ts-guardrails ' "$proj/AGENTS.md")" = 1 ] || fail "AGENTS.md has more than one rules block"
}

test_setup_script() {
  # A skills CLI puts the skill folder in the project and does nothing else.
  proj="$work/setup script"
  mkdir -p "$proj/$skill_rel" "$proj/src"
  git -C "$proj" init -q -b main
  cp -R "$repo/skills/ts-guardrails/." "$proj/$skill_rel/"
  chmod -x "$proj/$skill_rel"/scripts/*

  run_setup "$proj" "$skill_rel/scripts/setup.sh" --react --claude-hook
  expect_status 0 || return 1
  expect_in_file AGENTS.md "^<!-- BEGIN ts-guardrails v$version" || return 1
  expect_in_file AGENTS.md '^### React$' || return 1
  expect_in_file CLAUDE.md '^@AGENTS\.md$' || return 1
  [ -x "$proj/$check_rel" ] || fail "setup.sh left check.sh not executable" || return 1
  [ -f "$proj/.claude/skills/ts-guardrails/SKILL.md" ] || fail "the .claude/skills link doesn't resolve" || return 1

  # It leaves the project exactly as install.sh does.
  local reference="$work/setup reference" file
  mkdir -p "$reference"
  git -C "$reference" init -q -b main
  "$repo/install.sh" --react --claude-hook "$reference" >/dev/null 2>&1 || fail "install.sh failed on the reference project" || return 1
  for file in AGENTS.md CLAUDE.md .agents/ts-guardrails.layers .agents/ts-guardrails.env .claude/settings.json; do
    cmp -s "$proj/$file" "$reference/$file" || fail "$file differs between setup.sh and install.sh" || return 1
  done
  [ "$(readlink "$proj/.claude/skills/ts-guardrails")" = "$(readlink "$reference/.claude/skills/ts-guardrails")" ] ||
    fail "the .claude/skills link differs between setup.sh and install.sh" || return 1

  # Running it again changes nothing, and keeps the layers. This time it runs from a
  # subfolder, through the .claude/skills link.
  commit_all "set up"
  run_setup "$proj/src" "../.claude/skills/ts-guardrails/scripts/setup.sh" --claude-hook
  expect_status 0 || return 1
  [ -z "$(git -C "$proj" status --porcelain)" ] || fail "re-running setup.sh changed files: $(git -C "$proj" status --porcelain)" || return 1
  expect_in_file .agents/ts-guardrails.layers '^testing typescript react$' || return 1

  # A CLI that copies the skill straight into .claude/skills: the paths follow the skill,
  # and the skill is not replaced by a link to itself.
  proj="$work/setup claude only"
  mkdir -p "$proj/.claude/skills/ts-guardrails"
  git -C "$proj" init -q -b main
  cp -R "$repo/skills/ts-guardrails/." "$proj/.claude/skills/ts-guardrails/"
  run_setup "$proj" ".claude/skills/ts-guardrails/scripts/setup.sh"
  expect_status 0 || return 1
  [ ! -L "$proj/.claude/skills/ts-guardrails" ] && [ -f "$proj/.claude/skills/ts-guardrails/SKILL.md" ] ||
    fail "setup.sh replaced the skill it was run from" || return 1
  expect_in_file AGENTS.md '`\.claude/skills/ts-guardrails/references/diagnostics\.md`' || return 1
  expect_in_file AGENTS.md '^    \.claude/skills/ts-guardrails/scripts/check\.sh$' || return 1
  expect_output '\./\.claude/skills/ts-guardrails/assets/tsconfig\.guardrails\.json' || return 1

  # A skill installed outside the project, as a global install is, sets nothing up.
  local outside="$work/setup home/.claude/skills/ts-guardrails"
  mkdir -p "$outside"
  cp -R "$repo/skills/ts-guardrails/." "$outside/"
  proj="$work/setup outside"
  mkdir -p "$proj"
  git -C "$proj" init -q -b main
  run_setup "$proj" "$outside/scripts/setup.sh"
  expect_status 1 || return 1
  expect_output 'not inside the project' || return 1
  [ ! -e "$proj/AGENTS.md" ] || fail "setup.sh wrote into a project the skill is not in"
}

test_clean_pass() {
  new_project "clean pass" || return 1
  run_check
  expect_status 0 || return 1
  expect_step guards PASS 'strict and noUncheckedIndexedAccess' || return 1
  expect_step typecheck PASS || return 1
  expect_step lint PASS 'no changed TypeScript files' || return 1
  expect_step suppress PASS || return 1
  expect_step test PASS 'npm test' || return 1
  expect_output '^All steps passed\.$'
}

test_type_error() {
  new_project "type error" || return 1
  cat >>"$proj/src/getSaveMessage.ts" <<'EOF'

export const savedCount: number = 'three'
EOF
  run_check
  expect_status 1 || return 1
  expect_step typecheck FAIL '1 type error' || return 1
  expect_output 'src/getSaveMessage\.ts.*error TS2322' || return 1
  expect_output "^Failed\. Fix the cause"
}

test_cross_file_error() {
  # A change in one file must surface as an error in the file that depends on it.
  new_project "cross file" || return 1
  cat >>"$proj/src/SaveState.ts" <<'EOF'
	| { readonly status: 'retrying'; readonly attempt: number }
EOF
  run_check
  expect_status 1 || return 1
  expect_step typecheck FAIL || return 1
  expect_output 'src/getSaveMessage\.ts.*error TS2345' || return 1
  expect_output "not assignable to parameter of type 'never'"
}

test_lint_changed_lines() {
  new_project "lint lines" || return 1
  cat >"$proj/src/legacy.ts" <<'EOF'
export const legacy = 1 // LINT-ERROR(old-rule)
export const other = 2
EOF
  commit_all "legacy code with a finding"
  first=$(git -C "$proj" rev-parse HEAD~1)

  # A pre-existing finding in an unchanged file doesn't run at all.
  run_check
  expect_status 0 || return 1
  expect_step lint PASS 'no changed TypeScript files' || return 1

  # A change elsewhere in the file leaves the old finding alone.
  echo 'export const added = 3' >>"$proj/src/legacy.ts"
  run_check
  expect_status 0 || return 1
  expect_step lint PASS '1 pre-existing finding' || return 1

  # A finding on a changed line fails.
  echo 'export const bad = 4 // LINT-ERROR(new-rule)' >>"$proj/src/legacy.ts"
  run_check
  expect_status 1 || return 1
  expect_step lint FAIL '1 ESLint error\(s\) on changed lines; 1 pre-existing' || return 1
  expect_output 'src/legacy\.ts:4:1 +new-rule' || return 1
  refute_output 'old-rule' || return 1

  # Once committed it is pre-existing, unless the base is older.
  commit_all "more"
  run_check
  expect_status 0 || return 1
  run_check --base "$first"
  expect_status 1 || return 1
  expect_step lint FAIL '2 ESLint error' || return 1
  run_check --lint-all
  expect_status 1 || return 1
  expect_step lint FAIL '2 ESLint error\(s\) in the project' || return 1

  # A new, untracked file counts in full.
  git -C "$proj" checkout -q "$first" -- . 2>/dev/null
  git -C "$proj" reset -q --hard HEAD
  echo 'export const fresh = 5 // LINT-ERROR(fresh-rule)' >"$proj/src/fresh.ts"
  run_check
  expect_status 1 || return 1
  expect_output 'src/fresh\.ts:1:1 +fresh-rule'
}

test_suppressions() {
  new_project "suppressions" || return 1
  cat >>"$proj/src/getSaveMessage.ts" <<'EOF'

// eslint-disable-next-line no-console
export const noisy = 1
EOF
  run_check
  expect_status 0 || return 1
  expect_step suppress WARN '1 new eslint-disable' || return 1
  expect_output 'SKIP and WARN steps were not verified' || return 1
  run_check GUARDRAILS_STRICT=1
  expect_status 1 || return 1
  expect_output 'GUARDRAILS_STRICT=1 treats SKIP and WARN as failures' || return 1

  cat >>"$proj/src/getSaveMessage.ts" <<'EOF'
// @ts-ignore
export const wrong: number = 'three'
EOF
  run_check
  expect_status 1 || return 1
  expect_step typecheck PASS || return 1
  expect_step suppress FAIL '1 new @ts-ignore' || return 1
  expect_output 'src/getSaveMessage\.ts:[0-9]+ +new @ts-ignore' || return 1

  # Committed suppressions are pre-existing.
  commit_all "suppressed"
  run_check
  expect_status 0 || return 1
  expect_step suppress PASS
}

test_guards() {
  new_project "guards" || return 1
  cat >"$proj/tsconfig.json" <<'EOF'
{ "compilerOptions": { "noEmit": true, "strict": true, "module": "ESNext", "moduleResolution": "Bundler", "types": [] }, "include": ["src"] }
EOF
  run_check
  expect_status 0 || return 1
  expect_step guards WARN 'tsconfig is missing: noUncheckedIndexedAccess' || return 1
  run_check GUARDRAILS_STRICT=1
  expect_status 1 || return 1

  rm "$proj/tsconfig.json"
  run_check
  expect_step guards SKIP "couldn't read the TypeScript config"
}

test_lint_is_optional() {
  # No linter at all: the step is left out of the verdict, even in strict mode.
  new_project "lint optional" || return 1
  rm "$proj/eslint.config.mjs"
  commit_all "no linter"
  echo 'export const added = 1 // LINT-ERROR(some-rule)' >"$proj/src/added.ts"
  run_check GUARDRAILS_STRICT=1
  expect_status 0 || return 1
  expect_step lint NONE 'no linter configured' || return 1
  expect_output '^All steps passed\.$' || return 1

  # An ESLint 8 style config is picked up the same way as a flat config.
  echo '{ "root": true }' >"$proj/.eslintrc.json"
  run_check
  expect_status 1 || return 1
  expect_step lint FAIL '1 ESLint error\(s\) on changed lines' || return 1
  rm "$proj/.eslintrc.json"
  jq '.eslintConfig = { root: true }' "$proj/package.json" >"$proj/package.json.tmp" && mv "$proj/package.json.tmp" "$proj/package.json"
  run_check
  expect_step lint FAIL '1 ESLint error' || return 1
  git -C "$proj" checkout -q -- package.json

  # A config with no ESLint installed can't be verified.
  echo '{ "root": true }' >"$proj/.eslintrc.json"
  mv "$proj/node_modules/.bin/eslint" "$proj/node_modules/.bin/eslint.off"
  run_check
  expect_step lint SKIP "ESLint isn't installed" || return 1
  mv "$proj/node_modules/.bin/eslint.off" "$proj/node_modules/.bin/eslint"
  rm "$proj/.eslintrc.json"

  # Another linter: the project's own "lint" script runs.
  jq '.scripts.lint = "echo other-linter && exit 3"' "$proj/package.json" >"$proj/package.json.tmp" && mv "$proj/package.json.tmp" "$proj/package.json"
  run_check
  expect_status 1 || return 1
  expect_step lint FAIL 'npm run lint' || return 1
  expect_output 'other-linter' || return 1
  jq '.scripts.lint = "echo other-linter"' "$proj/package.json" >"$proj/package.json.tmp" && mv "$proj/package.json.tmp" "$proj/package.json"
  run_check
  expect_status 0 || return 1
  expect_step lint PASS 'npm run lint'
}

test_tests_step() {
  new_project "tests step" || return 1
  cat >"$proj/test/failing.test.mjs" <<'EOF'
import assert from 'node:assert/strict'
import { it } from 'node:test'

it('adds numbers', () => {
	assert.equal(1 + 1, 3, 'arithmetic is broken')
})
EOF
  run_check
  expect_status 1 || return 1
  expect_step test FAIL 'npm test' || return 1
  expect_output '^--- test: last output' || return 1
  rm "$proj/test/failing.test.mjs"

  # No test command is a warning, not a pass.
  jq 'del(.scripts.test)' "$proj/package.json" >"$proj/package.json.tmp" && mv "$proj/package.json.tmp" "$proj/package.json"
  run_check
  expect_status 0 || return 1
  expect_step test WARN 'no test command' || return 1
  jq '.scripts.test = "echo \"Error: no test specified\" && exit 1"' "$proj/package.json" >"$proj/package.json.tmp" &&
    mv "$proj/package.json.tmp" "$proj/package.json"
  run_check
  expect_step test WARN 'no test command' || return 1
  run_check GUARDRAILS_STRICT=1
  expect_status 1
}

test_if_changed_and_hook() {
  new_project "if changed" || return 1
  run_check --if-changed
  expect_status 0 || return 1
  expect_output 'no relevant changes since HEAD' || return 1

  echo 'export const extra = 1' >"$proj/src/extra.ts"
  run_check --if-changed
  expect_status 0 || return 1
  expect_step typecheck PASS || return 1
  run_check --if-changed
  expect_status 0 || return 1
  expect_output 'no changes since the last passing check' || return 1

  # A README change is not a reason to run.
  git -C "$proj" add -A && git -C "$proj" commit -q -m extra
  echo "notes" >"$proj/README.md"
  run_check --if-changed
  expect_output 'no relevant changes since HEAD' || return 1

  # The Stop hook passes quietly, blocks once on a failure, and never blocks twice.
  last="stop-hook.sh"
  out=$(cd "$proj" && echo '{}' | CLAUDE_PROJECT_DIR="$proj" "./$hook_rel" 2>&1); status=$?
  expect_status 0 || return 1
  echo "export const broken: number = 'x'" >"$proj/src/broken.ts"
  out=$(cd "$proj" && echo '{}' | CLAUDE_PROJECT_DIR="$proj" "./$hook_rel" 2>&1); status=$?
  expect_status 2 || return 1
  expect_output 'The ts-guardrails check failed' || return 1
  expect_output 'then run \.agents/skills/ts-guardrails/scripts/check\.sh again' || return 1
  expect_output 'error TS2322' || return 1
  out=$(cd "$proj" && echo '{"stop_hook_active": true}' | CLAUDE_PROJECT_DIR="$proj" "./$hook_rel" 2>&1); status=$?
  expect_status 0
}

test_testing_only() {
  # A project with no TypeScript: only the test step runs.
  proj="$work/testing only"
  mkdir -p "$proj"
  git -C "$proj" init -q -b main
  printf 'print("hello")\n' >"$proj/app.py"
  run_install --testing-only
  expect_status 0 || return 1
  commit_all "initial"

  run_check
  expect_status 0 || return 1
  expect_step test WARN 'no test command' || return 1
  refute_output '^  (guards|typecheck|lint|suppress) ' || return 1

  echo "GUARDRAILS_TEST_CMD='test -f app.py'" >>"$proj/.agents/ts-guardrails.env"
  run_check
  expect_status 0 || return 1
  expect_step test PASS 'test -f app\.py' || return 1
  expect_output '^All steps passed\.$' || return 1

  echo "GUARDRAILS_TEST_CMD='test -f missing.py'" >>"$proj/.agents/ts-guardrails.env"
  run_check
  expect_status 1 || return 1
  expect_step test FAIL
}

test_custom_commands() {
  new_project "custom commands" || return 1
  run_check "GUARDRAILS_TYPECHECK_CMD=echo custom-typecheck" "GUARDRAILS_LINT_CMD=echo custom-lint" "GUARDRAILS_TEST_CMD=echo custom-test"
  expect_status 0 || return 1
  expect_step typecheck PASS 'echo custom-typecheck' || return 1
  expect_step lint PASS 'echo custom-lint' || return 1
  expect_step test PASS 'echo custom-test' || return 1

  run_check "GUARDRAILS_LINT_CMD=echo lint-broke && false"
  expect_status 1 || return 1
  expect_step lint FAIL || return 1
  expect_output 'lint-broke' || return 1

  # A package.json "typecheck" script is used when there is one.
  jq '.scripts.typecheck = "echo from-script"' "$proj/package.json" >"$proj/package.json.tmp" &&
    mv "$proj/package.json.tmp" "$proj/package.json"
  run_check
  expect_step typecheck PASS 'npm run typecheck' || return 1

  run_check --base no-such-ref
  expect_status 2 || return 1
  expect_output 'unknown git ref'
}

# ---- runner -------------------------------------------------------------------
passed=0
failed=""
for t in $selected; do
  case " $all_tests " in
    *" $t "*) ;;
    *) echo "run.sh: no such test: $t (see -l)" >&2; exit 2 ;;
  esac
  problem=""
  printf '%-22s' "$t"
  if "test_$t" && [ -z "$problem" ]; then
    echo "ok"
    passed=$((passed + 1))
  else
    echo "FAILED"
    echo "    ${problem:-the test stopped early}"
    printf '%s\n' "$out" | sed 's/^/    | /' | tail -n 40
    failed="$failed $t"
  fi
done

echo
if [ -z "$failed" ]; then
  echo "$passed test(s) passed."
  [ $keep = 1 ] && echo "Scratch folder kept: $work" || rm -rf "$work"
  exit 0
fi
echo "$passed passed; failed:$failed"
echo "Scratch folder kept: $work"
exit 1
