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
lint_is_optional guards tests_step if_changed_and_hook testing_only custom_commands \
workspaces workspace_lint package_manager \
package_install folder_override nested_install subfolder_project"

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
unset GUARDRAILS_STRICT GUARDRAILS_LAYERS GUARDRAILS_DIFF_BASE GUARDRAILS_TYPECHECK_CMD GUARDRAILS_LINT_CMD GUARDRAILS_TEST_CMD GUARDRAILS_NESTED_DEPTH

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

# edit_json FILE CODE: changes a JSON file. CODE is JavaScript that changes the parsed value, j.
edit_json() {
  node -e '
    const fs = require("fs")
    const j = JSON.parse(fs.readFileSync(process.argv[1], "utf8"))
    eval(process.argv[2])
    fs.writeFileSync(process.argv[1], JSON.stringify(j, null, 2) + "\n")
  ' "$1" "$2"
}

# workspace_files NAME: an npm workspace of two packages in a new git repository, with nothing
# installed or committed. Each package has its own tsconfig.json and "test" script. The root has neither.
workspace_files() {
  proj="$work/$1"
  local name
  mkdir -p "$proj"
  printf '{ "name": "ws", "private": true, "workspaces": ["packages/*"] }\n' >"$proj/package.json"
  printf 'node_modules/\n' >"$proj/.gitignore"
  for name in core web; do
    mkdir -p "$proj/packages/$name/src"
    printf '{ "name": "@ws/%s", "private": true, "scripts": { "test": "exit 0" } }\n' "$name" >"$proj/packages/$name/package.json"
    cat >"$proj/packages/$name/tsconfig.json" <<'EOF'
{
	"extends": "../../.agents/skills/ts-guardrails/assets/tsconfig.guardrails.json",
	"compilerOptions": {
		"noEmit": true,
		"target": "ES2023",
		"lib": ["ES2023"],
		"module": "ESNext",
		"moduleResolution": "Bundler",
		"skipLibCheck": true,
		"types": []
	},
	"include": ["src"]
}
EOF
    printf 'export const %s = 1\n' "$name" >"$proj/packages/$name/src/index.ts"
  done
  git -C "$proj" init -q -b main
}

# new_workspace NAME: that workspace, with the package installed at its root, committed.
new_workspace() {
  workspace_files "$1"
  run_install || return 1
  expect_status 0 || return 1
  expect_output "every package's tsconfig.json" || return 1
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

  # A skill installed for the whole account, in the home folder, sets nothing up: not the
  # home folder, and not a project named on the command line.
  local account="$work/setup home"
  mkdir -p "$account/.claude/skills/ts-guardrails"
  cp -R "$repo/skills/ts-guardrails/." "$account/.claude/skills/ts-guardrails/"
  proj="$work/setup outside"
  mkdir -p "$proj"
  git -C "$proj" init -q -b main
  last="setup.sh, from an account-wide install"
  out=$(cd "$proj" && HOME="$account" bash "$account/.claude/skills/ts-guardrails/scripts/setup.sh" 2>&1); status=$?
  expect_status 1 || return 1
  expect_output 'installed for your whole account' || return 1
  out=$(cd "$proj" && HOME="$account" bash "$account/.claude/skills/ts-guardrails/scripts/setup.sh" "$proj" 2>&1); status=$?
  expect_status 1 || return 1
  [ ! -e "$proj/AGENTS.md" ] && [ ! -e "$account/AGENTS.md" ] || fail "setup.sh set up a folder from an account-wide install" || return 1

  # A folder that the skill's project doesn't contain is refused.
  proj="$work/setup claude only"
  run_setup "$proj" ".claude/skills/ts-guardrails/scripts/setup.sh" "$work/setup outside"
  expect_status 1 || return 1
  expect_output 'which is not inside' || return 1
  [ ! -e "$work/setup outside/AGENTS.md" ] || fail "setup.sh wrote into a folder outside the skill's project"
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

test_workspaces() {
  new_workspace "workspace" || return 1

  # Every package is checked, though the root has no tsconfig.json and no scripts.
  run_check
  expect_status 0 || return 1
  expect_output '2 workspace packages' || return 1
  expect_step guards PASS '2 package\(s\) have strict' || return 1
  expect_step typecheck PASS '2 package\(s\)' || return 1
  expect_step test PASS '2 package\(s\): npm test' || return 1

  # A type error in one package fails, with the package's name and a path from the root.
  echo "export const broken: number = 'x'" >"$proj/packages/web/src/broken.ts"
  run_check
  expect_status 1 || return 1
  expect_step typecheck FAIL '1 type error\(s\) in: @ws/web' || return 1
  expect_output '^packages/web/src/broken\.ts\(1,14\): error TS2322' || return 1

  # A root tsconfig.json that only lists references checks nothing by itself.
  # That must never turn the error into a pass.
  printf '{ "files": [], "references": [{ "path": "packages/core" }, { "path": "packages/web" }] }\n' >"$proj/tsconfig.json"
  run_check
  expect_status 1 || return 1
  expect_step typecheck FAIL '@ws/web' || return 1

  # --workspace checks one package, named by its name or by its folder.
  run_check --workspace @ws/core
  expect_status 0 || return 1
  expect_output 'workspace: @ws/core' || return 1
  expect_step typecheck PASS '1 package\(s\)' || return 1
  run_check --workspace packages/web
  expect_status 1 || return 1
  run_check --workspace nope
  expect_status 2 || return 1
  expect_output 'no workspace package named nope' || return 1
  rm "$proj/packages/web/src/broken.ts" "$proj/tsconfig.json"

  # A package's own "typecheck" script runs in its folder. Its error paths still start at the root.
  edit_json "$proj/packages/core/package.json" 'j.scripts.typecheck = "tsc --noEmit --pretty false"'
  echo "export const broken: number = 'x'" >"$proj/packages/core/src/broken.ts"
  run_check
  expect_status 1 || return 1
  expect_step typecheck FAIL '1 type error\(s\) in: @ws/core' || return 1
  expect_output '^packages/core/src/broken\.ts\(1,14\): error TS2322' || return 1
  rm "$proj/packages/core/src/broken.ts"

  # A failing test names its package. A package with no "test" script is counted, not run.
  edit_json "$proj/packages/web/package.json" 'j.scripts.test = "exit 1"'
  run_check
  expect_status 1 || return 1
  expect_step test FAIL 'failed in: @ws/web' || return 1
  edit_json "$proj/packages/web/package.json" 'delete j.scripts.test'
  run_check
  expect_status 0 || return 1
  expect_step test PASS '1 package\(s\): npm test; 1 without a "test" script' || return 1

  # The root's own scripts take over from the packages. The guards still read each package.
  edit_json "$proj/package.json" 'j.scripts = { typecheck: "echo root-typecheck", test: "echo root-test" }'
  run_check
  expect_status 0 || return 1
  expect_step typecheck PASS 'npm run typecheck' || return 1
  expect_step test PASS 'npm test' || return 1
  expect_step guards PASS '2 package' || return 1

  # pnpm keeps its list of packages in pnpm-workspace.yaml.
  edit_json "$proj/package.json" 'delete j.workspaces; delete j.scripts'
  printf 'packages:\n  - "packages/*"\n' >"$proj/pnpm-workspace.yaml"
  run_check
  expect_status 0 || return 1
  expect_output '2 workspace packages' || return 1
  expect_step typecheck PASS '2 package\(s\)' || return 1

  # The globs a workspace can use: one level, any depth, part of a name, and exclusions.
  # node_modules is never searched, and a folder with no package.json is not a package.
  proj="$work/workspace globs"
  local folder
  for folder in apps/api apps/site/admin "tools/cli one" tools/cli-two tools/other apps/api/node_modules/dep; do
    mkdir -p "$proj/$folder"
    printf '{ "name": "%s" }\n' "${folder##*/}" >"$proj/$folder/package.json"
  done
  mkdir -p "$proj/apps/empty"
  printf '{ "workspaces": { "packages": ["apps/**", "tools/cli*", "!tools/cli-two"] } }\n' >"$proj/package.json"
  last="workspaces.mjs"
  out=$(cd "$proj" && node "$repo/skills/ts-guardrails/scripts/workspaces.mjs" | cut -f 1,3 | tr '\t\n' '=,')
  [ "$out" = "apps/api=api,apps/site/admin=admin,tools/cli one=cli one," ] || fail "workspaces.mjs listed: $out"
}

test_workspace_lint() {
  new_workspace "workspace lint" || return 1
  # Each package has its own ESLint config and the root has none. ESLint is installed at the root.
  mkdir -p "$proj/node_modules/.bin"
  cp "$repo/tests/stub-eslint.mjs" "$proj/node_modules/.bin/eslint"
  chmod +x "$proj/node_modules/.bin/eslint"
  echo 'export default []' >"$proj/packages/core/eslint.config.mjs"
  echo 'export default []' >"$proj/packages/web/eslint.config.mjs"
  echo 'export const legacy = 1 // LINT-ERROR(old-rule)' >"$proj/packages/web/src/legacy.ts"
  commit_all "lint configs, and legacy code with a finding"

  run_check
  expect_status 0 || return 1
  expect_step lint PASS 'no changed TypeScript files' || return 1

  # A finding on a changed line in one package fails, with a path from the root. An old
  # finding in another package's changed file is counted and left alone.
  echo 'export const bad = 2 // LINT-ERROR(new-rule)' >>"$proj/packages/core/src/index.ts"
  echo 'export const fine = 3' >>"$proj/packages/web/src/legacy.ts"
  run_check
  expect_status 1 || return 1
  expect_step lint FAIL '1 ESLint error\(s\) on changed lines; 1 pre-existing' || return 1
  expect_output 'packages/core/src/index\.ts:2:1 +new-rule' || return 1
  refute_output 'old-rule' || return 1

  # --workspace looks at one package's changes only.
  run_check --workspace @ws/web
  expect_status 0 || return 1
  expect_step lint PASS '1 pre-existing finding' || return 1

  # --lint-all counts every finding in every package.
  run_check --lint-all
  expect_status 1 || return 1
  expect_step lint FAIL '2 ESLint error\(s\) in the project' || return 1

  # A package's "lint" script is used when the package has no ESLint config.
  rm "$proj/packages/web/eslint.config.mjs"
  edit_json "$proj/packages/web/package.json" 'j.scripts.lint = "exit 1"'
  run_check --workspace @ws/web
  expect_status 1 || return 1
  expect_step lint FAIL 'npm run lint failed in: @ws/web' || return 1

  # A config with no ESLint installed anywhere is reported, not passed over.
  rm -r "$proj/node_modules"
  run_check --workspace @ws/core
  expect_step lint SKIP "ESLint isn't installed for: @ws/core"
}

test_package_manager() {
  new_project "package manager" || return 1
  run_check
  expect_status 0 || return 1
  expect_output 'package manager: npm\)' || return 1

  # The lockfile says which. The test command is set here so yarn and pnpm needn't be installed.
  : >"$proj/yarn.lock"
  run_check GUARDRAILS_TEST_CMD=true
  expect_status 0 || return 1
  expect_output 'package manager: yarn\)' || return 1
  refute_output '^  pm ' || return 1

  # Two lockfiles is a warning, and a failure under GUARDRAILS_STRICT.
  : >"$proj/pnpm-lock.yaml"
  run_check GUARDRAILS_TEST_CMD=true
  expect_status 0 || return 1
  expect_step pm WARN 'more than one package manager \(pnpm yarn\); using pnpm' || return 1
  run_check GUARDRAILS_TEST_CMD=true GUARDRAILS_STRICT=1
  expect_status 1 || return 1

  # "packageManager" in package.json decides, and settles the warning.
  edit_json "$proj/package.json" 'j.packageManager = "yarn@4.5.0"'
  run_check GUARDRAILS_TEST_CMD=true
  expect_status 0 || return 1
  expect_output 'package manager: yarn\)' || return 1
  refute_output '^  pm ' || return 1

  # It warns when the only lockfile belongs to another package manager.
  rm "$proj/yarn.lock"
  run_check GUARDRAILS_TEST_CMD=true
  expect_step pm WARN 'names yarn as the package manager, but the lockfile is for pnpm' || return 1

  # --workspace means nothing outside a workspace.
  run_check --workspace anything
  expect_status 2 || return 1
  expect_output '--workspace needs a workspace'
}

# run_own_check DIR [VAR=value...] [options...]: runs the check of the copy installed in
# DIR/.claude/skills, from the top of the repository, to show that where it is run from doesn't matter.
run_own_check() {
  local dir=$1 envs=()
  shift
  while [ $# -gt 0 ] && case $1 in -*) false ;; *=*) true ;; *) false ;; esac; do
    envs+=("$1"); shift
  done
  last="$dir's own check.sh $*"
  out=$(cd "$proj" && env ${envs[@]+"${envs[@]}"} "./$dir/.claude/skills/ts-guardrails/scripts/check.sh" "$@" 2>&1)
  status=$?
}

test_package_install() {
  # A skills CLI run from inside one package puts the skill in that package.
  workspace_files "package install"
  local web="$proj/packages/web"
  mkdir -p "$web/.claude/skills/ts-guardrails"
  cp -R "$repo/skills/ts-guardrails/." "$web/.claude/skills/ts-guardrails/"
  sed -i.bak 's#"\.\./\.\./\.agents/#"./.claude/#' "$web/tsconfig.json" && rm "$web/tsconfig.json.bak"

  # Setup is then for that package: nothing is written at the root of the repository.
  run_setup "$web" ".claude/skills/ts-guardrails/scripts/setup.sh" --react
  expect_status 0 || return 1
  [ ! -e "$proj/AGENTS.md" ] && [ ! -e "$proj/CLAUDE.md" ] && [ ! -e "$proj/.agents" ] && [ ! -e "$proj/.claude" ] ||
    fail "setup from a package wrote at the root of the repository" || return 1
  expect_in_file packages/web/AGENTS.md '^### React$' || return 1
  expect_in_file packages/web/AGENTS.md '`\.claude/skills/ts-guardrails/references/diagnostics\.md`' || return 1
  expect_in_file packages/web/.agents/ts-guardrails.layers '^testing typescript react$' || return 1
  expect_in_file packages/web/CLAUDE.md '^@AGENTS\.md$' || return 1
  commit_all "set up in one package"

  # Its check is for that package too. A type error and a new suppression in another package
  # are not its business. The package manager is found from the lockfile at the root.
  echo "export const broken: number = 'x'" >"$proj/packages/core/src/broken.ts"
  echo '// @ts-ignore' >>"$proj/packages/core/src/index.ts"
  : >"$proj/yarn.lock"
  run_own_check packages/web GUARDRAILS_TEST_CMD=true
  expect_status 0 || return 1
  expect_output 'package manager: yarn\)' || return 1
  expect_step typecheck PASS || return 1
  expect_step suppress PASS 'no new suppression' || return 1

  # The same two things inside the package fail, with paths that start at the package.
  echo "export const broken: number = 'x'" >"$web/src/broken.ts"
  run_own_check packages/web GUARDRAILS_TEST_CMD=true
  expect_status 1 || return 1
  expect_step typecheck FAIL '1 type error' || return 1
  expect_output '^src/broken\.ts\(1,14\): error TS2322' || return 1
  rm "$web/src/broken.ts"
  echo '// @ts-ignore' >>"$web/src/index.ts"
  run_own_check packages/web GUARDRAILS_TEST_CMD=true
  expect_status 1 || return 1
  expect_step suppress FAIL '1 new @ts-ignore' || return 1
  expect_output '^src/index\.ts:2 ' || return 1
}

test_folder_override() {
  # Installed at the root, the rules reach every package. One package can be given its own layers.
  new_workspace "folder override" || return 1
  local setup=.agents/skills/ts-guardrails/scripts/setup.sh
  run_setup "$proj" "$setup" --react packages/web
  expect_status 0 || return 1
  expect_output 'check\.sh --workspace packages/web' || return 1
  expect_output '"extends": "\.\./\.\./\.agents/skills/ts-guardrails/assets/tsconfig\.guardrails\.json"' || return 1

  # Its block adds what the root doesn't already give, and points back at the root's copy of the skill.
  expect_in_file packages/web/AGENTS.md '^## Code guardrails for this folder$' || return 1
  expect_in_file packages/web/AGENTS.md 'add to the rules in `\.\./\.\./AGENTS\.md`' || return 1
  expect_in_file packages/web/AGENTS.md '^### React$' || return 1
  refute_in_file packages/web/AGENTS.md '^### TypeScript$' || return 1
  refute_in_file packages/web/AGENTS.md '^### Every change$' || return 1
  expect_in_file packages/web/AGENTS.md '`\.\./\.\./\.agents/skills/ts-guardrails/references/react-components\.md`' || return 1
  expect_in_file packages/web/.agents/ts-guardrails.layers '^testing typescript react$' || return 1
  expect_in_file packages/web/CLAUDE.md '^@AGENTS\.md$' || return 1
  refute_in_file AGENTS.md '^### React$' || return 1
  expect_in_file .agents/ts-guardrails.layers '^testing typescript$' || return 1
  [ ! -e "$proj/packages/web/.claude" ] && [ ! -e "$proj/packages/web/.agents/ts-guardrails.env" ] ||
    fail "a folder's setup copied what it inherits from the project" || return 1

  # Running it again changes nothing, and it keeps the folder's layers when none are named.
  commit_all "one package with its own layers"
  run_setup "$proj" "$setup" packages/web
  expect_status 0 || return 1
  [ -z "$(git -C "$proj" status --porcelain)" ] || fail "re-running setup on a folder changed files: $(git -C "$proj" status --porcelain)" || return 1

  # Updating the project refreshes the folder's block too, and keeps the folder's layers.
  sed -i.bak "s/BEGIN ts-guardrails v$version/BEGIN ts-guardrails v0.0.1/" "$proj/packages/web/AGENTS.md"
  rm "$proj/packages/web/AGENTS.md.bak"
  run_install
  expect_status 0 || return 1
  expect_output 'folder +packages/web refreshed \(testing typescript react\)' || return 1
  expect_in_file packages/web/AGENTS.md "^<!-- BEGIN ts-guardrails v$version" || return 1
  expect_in_file packages/web/AGENTS.md '^### React$' || return 1
  [ -z "$(git -C "$proj" status --porcelain)" ] || fail "updating the project left changes: $(git -C "$proj" status --porcelain)" || return 1

  # What belongs to the project is refused for a folder, and a new folder needs its layers named.
  run_setup "$proj" "$setup" --claude-hook packages/web
  expect_status 1 || return 1
  expect_output 'goes with the project' || return 1
  run_setup "$proj" "$setup" packages/core
  expect_status 1 || return 1
  expect_output 'say which layers packages/core gets' || return 1

  # A folder that leaves a layer out says so, and the TypeScript steps leave that package out.
  run_setup "$proj" "$setup" --testing-only packages/core
  expect_status 0 || return 1
  expect_in_file packages/core/AGENTS.md "^The TypeScript rules in \`\.\./\.\./AGENTS\.md\` don't apply in this folder\.$" || return 1
  refute_in_file packages/core/AGENTS.md '^### ' || return 1
  echo "export const broken: number = 'x'" >"$proj/packages/core/src/broken.ts"
  run_check
  expect_status 0 || return 1
  expect_step guards PASS '1 package\(s\)' || return 1
  expect_step typecheck PASS '1 package\(s\)' || return 1
  expect_step test PASS '2 package\(s\)' || return 1

  # A package's own settings give its type-check and test commands.
  printf 'GUARDRAILS_TYPECHECK_CMD="echo own-typecheck"\nGUARDRAILS_TEST_CMD="exit 1"\n' >"$proj/packages/web/.agents/ts-guardrails.env"
  run_check
  expect_status 1 || return 1
  expect_step typecheck PASS '1 package\(s\)' || return 1
  expect_step test FAIL 'failed in: @ws/web' || return 1
  grep -q '^own-typecheck$' "$proj/.git/ts-guardrails/typecheck.log" || fail "the package's own type-check command didn't run" || return 1

  # When the project gains a layer, each folder's block is worked out again from what is left.
  run_install --react
  expect_status 0 || return 1
  expect_in_file AGENTS.md '^### React$' || return 1
  refute_in_file packages/web/AGENTS.md '^### React$' || return 1
  expect_in_file packages/web/AGENTS.md 'has the same layers as the project' || return 1
  expect_in_file packages/core/AGENTS.md "^The TypeScript and React rules in \`\.\./\.\./AGENTS\.md\` don't apply in this folder\.$"
}

test_nested_install() {
  # Installed at the root, and again in one package: that package is checked by its own copy.
  new_workspace "nested install" || return 1
  local web="$proj/packages/web"
  mkdir -p "$web/.claude/skills/ts-guardrails"
  cp -R "$repo/skills/ts-guardrails/." "$web/.claude/skills/ts-guardrails/"
  run_setup "$web" ".claude/skills/ts-guardrails/scripts/setup.sh"
  expect_status 0 || return 1
  commit_all "a package with its own install"

  # Updating the project leaves that package's files to its own copy.
  sed -i.bak "s/BEGIN ts-guardrails v$version/BEGIN ts-guardrails v0.0.1/" "$web/AGENTS.md"
  rm "$web/AGENTS.md.bak"
  commit_all "the package's copy is older"
  run_install
  expect_status 0 || return 1
  refute_output 'refreshed' || return 1
  expect_in_file packages/web/AGENTS.md '^<!-- BEGIN ts-guardrails v0\.0\.1' || return 1

  run_check
  expect_status 0 || return 1
  expect_output '2 workspace packages' || return 1
  expect_step typecheck PASS '1 package\(s\)' || return 1
  expect_step nested PASS '1 folder\(s\) checked by their own install' || return 1

  # Its failures are the "nested" step's. The root's own steps don't count them twice.
  echo "export const broken: number = 'x'" >"$web/src/broken.ts"
  echo '// @ts-ignore' >>"$web/src/index.ts"
  run_check
  expect_status 1 || return 1
  expect_step nested FAIL "own check failed in: @ws/web" || return 1
  expect_step typecheck PASS '1 package\(s\)' || return 1
  expect_step suppress PASS 'no new suppression' || return 1
  expect_output '^src/broken\.ts\(1,14\): error TS2322' || return 1

  # --workspace on that package hands the whole job to its copy.
  run_check --workspace @ws/web
  expect_status 1 || return 1
  refute_output '^  nested ' || return 1
  expect_step typecheck FAIL '1 type error'
}

test_subfolder_project() {
  # The project is one folder of a larger repository, with other code beside it.
  local top="$work/larger repo"
  proj="$top/app"
  mkdir -p "$proj/node_modules/.bin" "$top/other"
  cp -R "$fixture/." "$proj/"
  printf 'node_modules/\n' >"$top/.gitignore"
  cp "$repo/tests/stub-eslint.mjs" "$proj/node_modules/.bin/eslint"
  chmod +x "$proj/node_modules/.bin/eslint"
  git -C "$top" init -q -b main
  run_install || return 1
  expect_status 0 || return 1
  [ ! -e "$top/AGENTS.md" ] && [ ! -e "$top/.agents" ] || fail "install.sh wrote outside the project folder" || return 1
  echo 'export const legacy = 1 // LINT-ERROR(old-rule)' >"$proj/src/legacy.ts"
  echo 'export const outside = 1' >"$top/other/outside.ts"
  commit_all "initial"

  run_check
  expect_status 0 || return 1
  expect_step lint PASS 'no changed TypeScript files' || return 1

  # Changes beside the project are not its business.
  echo 'export const bad = 2 // LINT-ERROR(new-rule) @ts-ignore' >>"$top/other/outside.ts"
  run_check
  expect_status 0 || return 1
  expect_step lint PASS 'no changed TypeScript files' || return 1
  expect_step suppress PASS 'no new suppression' || return 1
  run_check --if-changed
  expect_output 'no relevant changes since HEAD' || return 1

  # Changes inside it count on changed lines only, with paths that start at the project.
  echo 'export const added = 2 // LINT-ERROR(new-rule)' >>"$proj/src/legacy.ts"
  run_check
  expect_status 1 || return 1
  expect_step lint FAIL '1 ESLint error\(s\) on changed lines; 1 pre-existing' || return 1
  expect_output '^src/legacy\.ts:2:1 +new-rule' || return 1
  refute_output 'old-rule'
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
