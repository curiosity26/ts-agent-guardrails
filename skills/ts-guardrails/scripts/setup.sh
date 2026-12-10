#!/usr/bin/env bash
# Wire the ts-guardrails skill into the project it is installed in. Safe to re-run.
#
# install.sh in the ts-agent-guardrails repo runs this for you. Run it yourself after
# installing or updating the skill some other way, such as with a skills CLI:
#   bash .agents/skills/ts-guardrails/scripts/setup.sh --react
# or ask your agent to: /ts-guardrails setup react
#
# Usage: setup.sh [options] [project-dir]
#   --testing-only  turn on one layer: testing. For projects that don't use TypeScript
#   --typescript    turn on two layers: testing and TypeScript (the default for a new setup)
#   --react         turn on all three layers: testing, TypeScript and React
#   --no-claude     skip the Claude Code adapter (CLAUDE.md import and .claude/skills link)
#   --claude-hook   also add a Claude Code Stop hook that runs the check before Claude finishes
#   --copy          copy the skill into .claude/skills instead of symlinking it (for Windows)
#   -h, --help      show this help
#
# project-dir defaults to the git repository you run this from, or the current folder.
# The skill has to be inside the project. With no layer option, the layers the project
# already has are kept.
#
# What it writes into the project:
#   AGENTS.md                       core rules for the chosen layers, between BEGIN/END markers (replaced on every run)
#   .agents/ts-guardrails.layers    the chosen layers (replaced on every run)
#   .agents/ts-guardrails.env       project settings (created once, never overwritten)
#   CLAUDE.md, .claude/skills/...   Claude Code adapter (unless --no-claude)
#   .claude/settings.json           Stop hook (only with --claude-hook)
# It never edits package.json, tsconfig.json, or the lint config. It prints what to do next.

set -eu

name=ts-guardrails
die() { echo "setup.sh: $*" >&2; exit 1; }
say() { printf '  %-10s %s\n' "$1" "$2"; }

claude=1 hook=0 copy=0 project='' layers=''
while [ $# -gt 0 ]; do
  case $1 in
    --react) layers="testing typescript react" ;;
    --typescript) layers="testing typescript" ;;
    --testing-only) layers="testing" ;;
    --no-claude) claude=0 ;;
    --claude-hook) hook=1 ;;
    --copy) copy=1 ;;
    -h|--help) sed -n '2,28p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "unknown option: $1 (see --help)" ;;
    *) [ -z "$project" ] || die "only one project directory, please"; project=$1 ;;
  esac
  shift
done
[ $hook = 1 ] && [ $claude = 0 ] && die "--claude-hook needs the Claude adapter (drop --no-claude)"

# The skill is the folder above this script. Resolve links, so that running the script
# through .claude/skills/ finds the real folder.
skill=$(cd "$(dirname "$0")/.." && pwd -P)
[ -f "$skill/SKILL.md" ] || die "can't find $skill/SKILL.md"

if [ -z "$project" ]; then
  project=$(git rev-parse --show-toplevel 2>/dev/null) || project=$PWD
fi
[ -d "$project" ] || die "not a directory: $project"
proj=$(cd "$project" && pwd -P)

case $skill in
  "$proj"/*) skill_rel=${skill#"$proj"/} ;;
  *) die "the skill is in $skill, which is not inside the project $proj.
Install the skill into the project (not globally), or pass the project's folder: setup.sh [options] <project-dir>" ;;
esac

version=$(sed -n 's/^  version: *"\{0,1\}\([^"]*\)"\{0,1\} *$/\1/p' "$skill/SKILL.md" | head -n 1)
version=${version:-unknown}

layers_file=$proj/.agents/$name.layers
if [ -z "$layers" ]; then
  if [ -f "$layers_file" ]; then layers=$(tr -s '[:space:]' ' ' <"$layers_file" | sed 's/ $//')
  else layers="testing typescript"; fi
fi
has_layer() { case " $layers " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

echo "Setting up $name v$version in $proj (layers: $layers)"

# A skills CLI may not keep the scripts executable.
chmod +x "$skill"/scripts/* 2>/dev/null || true

mkdir -p "$proj/.agents"
printf '%s\n' "$layers" >"$layers_file"
say layers ".agents/$name.layers ($layers)"

# ---- AGENTS.md block --------------------------------------------------------
# Drops a core-rules file's title and intro line, demotes its headings by two levels,
# and makes skill-relative paths project-relative.
sed_skill_rel=$(printf '%s' "$skill_rel" | sed 's/[&#\\]/\\&/g')
rules() {  # file heading
  echo "### $2"
  sed -e '1d' -e '/^These rules apply to every /d' -e 's/^## /#### /' \
      -e "s#\`references/#\`$sed_skill_rel/references/#g" \
      -e "s#^    scripts/check\.sh#    $sed_skill_rel/scripts/check.sh#" \
    "$skill/references/$1"
}

block=$(mktemp)
trap 'rm -f "$block"' EXIT
{
  echo "<!-- BEGIN $name v$version: managed by the skill's scripts/setup.sh; edits inside this block are overwritten -->"
  echo "## Code guardrails"
  echo
  echo "Follow these rules for every change. They come from the \`$name\` skill in \`$skill_rel/\`."
  echo
  {
    rules core-rules.md "Every change"
    if has_layer typescript; then echo; rules core-rules-typescript.md "TypeScript"; fi
    if has_layer react; then echo; rules core-rules-react.md "React"; fi
  } | cat -s
  echo
  echo "<!-- END $name -->"
} >"$block"

agents=$proj/AGENTS.md
if [ -f "$agents" ] && grep -q "^<!-- BEGIN $name " "$agents"; then
  grep -q "^<!-- END $name -->" "$agents" ||
    die "AGENTS.md has a BEGIN $name marker but no END marker. Fix it by hand, then re-run."
  awk -v begin="<!-- BEGIN $name " -v end="<!-- END $name -->" -v blk="$block" '
    index($0, begin) == 1 { while ((getline l < blk) > 0) print l; skip = 1; next }
    skip && index($0, end) == 1 { skip = 0; next }
    !skip { print }' "$agents" >"$agents.tmp"
  mv "$agents.tmp" "$agents"
  say AGENTS.md "rules block updated"
elif [ -f "$agents" ]; then
  [ -n "$(tail -c 1 "$agents")" ] && echo >>"$agents"
  { echo; cat "$block"; } >>"$agents"
  say AGENTS.md "rules block appended"
else
  { echo "# Agent instructions"; echo; cat "$block"; } >"$agents"
  say AGENTS.md "created"
fi

# ---- project settings -------------------------------------------------------
env_file=$proj/.agents/$name.env
if [ -f "$env_file" ]; then
  say settings ".agents/$name.env kept"
else
  cp "$skill/assets/$name.env.example" "$env_file"
  say settings ".agents/$name.env created"
fi

# ---- Claude Code adapter ----------------------------------------------------
if [ $claude = 1 ]; then
  link=$proj/.claude/skills/$name
  # Where the link leads, or nothing when it is missing or broken.
  link_target=$(cd "$link" 2>/dev/null && pwd -P) || link_target=''
  if [ ! -L "$link" ] && [ "$link_target" = "$skill" ]; then
    # The skill itself lives in .claude/skills. Leave it alone.
    say claude ".claude/skills/$name/ is the skill"
  elif [ $copy = 1 ]; then
    mkdir -p "$proj/.claude/skills"
    rm -rf "$link"
    cp -R "$skill" "$link"
    say claude ".claude/skills/$name/ (copy)"
  elif [ -L "$link" ] && [ "$link_target" = "$skill" ]; then
    say claude ".claude/skills/$name -> $skill_rel"
  else
    mkdir -p "$proj/.claude/skills"
    rm -rf "$link"
    ln -s "../../$skill_rel" "$link"
    say claude ".claude/skills/$name -> $skill_rel"
  fi

  claude_md=$proj/CLAUDE.md
  if [ ! -f "$claude_md" ]; then
    printf '@AGENTS.md\n' >"$claude_md"
    say claude "CLAUDE.md created (imports AGENTS.md)"
  elif ! grep -q '^@AGENTS\.md' "$claude_md"; then
    [ -n "$(tail -c 1 "$claude_md")" ] && echo >>"$claude_md"
    printf '\n@AGENTS.md\n' >>"$claude_md"
    say claude "CLAUDE.md now imports AGENTS.md"
  fi

  if [ $hook = 1 ]; then
    settings=$proj/.claude/settings.json
    cmd="\"\$CLAUDE_PROJECT_DIR\"/$skill_rel/scripts/stop-hook.sh"
    if [ -f "$settings" ] && grep -q "$name/scripts/stop-hook.sh" "$settings"; then
      say hook "Stop hook already registered"
    elif command -v jq >/dev/null 2>&1; then
      current='{}'
      [ -f "$settings" ] && current=$(cat "$settings")
      printf '%s' "$current" | jq --arg cmd "$cmd" \
        '.hooks.Stop = ((.hooks.Stop // []) + [{"hooks": [{"type": "command", "command": $cmd, "timeout": 900}]}])' \
        >"$settings.tmp" || die "couldn't update $settings (is it valid JSON?)"
      mv "$settings.tmp" "$settings"
      say hook "Stop hook added to .claude/settings.json"
    else
      say hook "jq not found. Add this to .claude/settings.json yourself:"
      printf '    {"hooks": {"Stop": [{"hooks": [{"type": "command", "timeout": 900, "command": "%s"}]}]}}\n' \
        "$(printf '%s' "$cmd" | sed 's/"/\\"/g')"
    fi
  fi
fi

# ---- next steps -------------------------------------------------------------
echo
echo "Done. Next steps:"
step=1
if has_layer typescript; then
  # In a workspace the options go in each package, where the check looks for them.
  if (cd "$proj" && node "$skill/scripts/workspaces.mjs" 2>/dev/null) | grep -q .; then
    cat <<EOF
  $step. Make every package's tsconfig.json have the required compiler options, by extending this
     file from the package or from the base config the packages share:
       $skill_rel/assets/tsconfig.guardrails.json
EOF
  else
    cat <<EOF
  $step. Make tsconfig.json extend the required compiler options:
       "extends": "./$skill_rel/assets/tsconfig.guardrails.json"
EOF
  fi
  cat <<EOF
  $((step + 1)). Optional: look through the suggested lint rules and adopt the ones your team wants:
       $skill_rel/references/typescript-lint.md
     This package installs no lint config. The check runs whatever linter the project already has.
EOF
  step=$((step + 2))
fi
cat <<EOF
  $step. Run the check once yourself: $skill_rel/scripts/check.sh
     If your type-check, lint, or test commands aren't the defaults, set them in .agents/$name.env.
  $((step + 1)). Commit the new and changed files so every agent and teammate gets them.
EOF
