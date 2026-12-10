#!/usr/bin/env bash
# Wire the ts-guardrails skill into the project it is installed in. Safe to re-run.
#
# install.sh in the ts-agent-guardrails repo runs this for you. Run it yourself after
# installing or updating the skill some other way, such as with a skills CLI:
#   bash .agents/skills/ts-guardrails/scripts/setup.sh --react
# or ask your agent to: /ts-guardrails setup react
#
# Usage: setup.sh [options] [folder]
#   --testing-only  turn on one layer: testing. For projects that don't use TypeScript
#   --typescript    turn on two layers: testing and TypeScript (the default for a new setup)
#   --react         turn on all three layers: testing, TypeScript and React
#   --no-claude     skip the Claude Code adapter (CLAUDE.md import and .claude/skills link)
#   --claude-hook   also add a Claude Code Stop hook that runs the check before Claude finishes
#   --copy          copy the skill into .claude/skills instead of symlinking it (for Windows)
#   -h, --help      show this help
#
# The project is the folder the skill is installed in, and with no folder given that is
# what gets set up. Installed at the root of a repository, the rules reach every folder in
# it. Installed in one package of a workspace, they are for that package.
#
# Give a folder inside the project to set that folder up on its own, with its own layers:
#   bash .agents/skills/ts-guardrails/scripts/setup.sh --react packages/web
# It then gets a rules block that adds to the project's, and its own layers file.
# Setting up the project again later refreshes every such folder too, keeping its layers.
#
# With no layer option, the layers the folder already has are kept.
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
    -h|--help) sed -n '2,35p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

# The folder the skill is installed in: it sits in <folder>/.agents/skills/<name>, or in
# another dot folder such as .claude.
installed_re='^(.*)/[.][^/]+/skills/[^/]+$'
home=""
if [[ $skill =~ $installed_re ]]; then home=${BASH_REMATCH[1]}; fi

user_home=$(cd "${HOME:-/nonexistent}" 2>/dev/null && pwd -P) || user_home=""
if [ -n "$home" ] && [ "$home" = "$user_home" ]; then
  die "the skill in $skill is installed for your whole account, not in a project.
Install it into the project, then run the setup.sh in that copy."
fi

if [ -n "$project" ]; then
  [ -d "$project" ] || die "not a directory: $project"
  proj=$(cd "$project" && pwd -P)
elif [ -n "$home" ]; then
  proj=$home
else
  # The skill is somewhere unusual: fall back to the repository this is run from.
  proj=$(git rev-parse --show-toplevel 2>/dev/null) || proj=$PWD
  proj=$(cd "$proj" && pwd -P)
fi

# scoped=1: the folder being set up is inside the project, and inherits from it.
scoped=0
up=""
if [ -n "$home" ] && [ "$proj" != "$home" ] && case $proj in "$home"/*) true ;; *) false ;; esac; then
  scoped=1
  below=${proj#"$home"/}
  # One "../" for each folder between here and the project.
  up=$(printf '%s' "$below" | sed -e 's#[^/][^/]*#..#g' -e 's#$#/#')
  skill_rel=$up${skill#"$home"/}
else
  case $skill in
    "$proj"/*) skill_rel=${skill#"$proj"/} ;;
    *) die "the skill is in $skill, which is not inside $proj.
Give a folder inside the project the skill is installed in, or install the skill into that project." ;;
  esac
fi
if [ $scoped = 1 ]; then
  [ $hook = 0 ] || die "--claude-hook goes with the project the skill is installed in ($home), not with a folder inside it"
  [ $copy = 0 ] || die "--copy goes with the project the skill is installed in ($home), not with a folder inside it"
fi

version=$(sed -n 's/^  version: *"\{0,1\}\([^"]*\)"\{0,1\} *$/\1/p' "$skill/SKILL.md" | head -n 1)
version=${version:-unknown}

read_layers() { tr -s '[:space:]' ' ' <"$1" | sed 's/ $//'; }
layers_file=$proj/.agents/$name.layers
if [ -z "$layers" ]; then
  if [ -f "$layers_file" ]; then layers=$(read_layers "$layers_file")
  elif [ $scoped = 1 ]; then die "say which layers $below gets: --testing-only, --typescript or --react"
  else layers="testing typescript"; fi
fi
has_layer() { case " $layers " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }
# What the project already gives a folder inside it. Empty when the project isn't set up.
home_layers=""
if [ $scoped = 1 ] && [ -f "$home/.agents/$name.layers" ]; then home_layers=$(read_layers "$home/.agents/$name.layers"); fi
home_has() { case " $home_layers " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

if [ $scoped = 1 ]; then echo "Setting up $name v$version in $proj, inside the project $home (layers: $layers)"
else echo "Setting up $name v$version in $proj (layers: $layers)"; fi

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

# One layer's rules, unless the project above already gives them to this folder.
layer_rules() {  # layer file heading
  has_layer "$1" || return 0
  home_has "$1" && return 0
  echo
  rules "$2" "$3"
}
# The layers the project has that this folder leaves out, as words: "TypeScript and React".
# added=1 when this folder has a layer the project doesn't give it.
dropped=""
added=0
for pair in testing:testing typescript:TypeScript react:React; do
  if home_has "${pair%%:*}" && ! has_layer "${pair%%:*}"; then dropped="${dropped:+$dropped and }${pair#*:}"; fi
  if has_layer "${pair%%:*}" && ! home_has "${pair%%:*}"; then added=1; fi
done

block=$(mktemp)
trap 'rm -f "$block"' EXIT
{
  echo "<!-- BEGIN $name v$version: managed by the skill's scripts/setup.sh; edits inside this block are overwritten -->"
  if [ $scoped = 1 ]; then
    echo "## Code guardrails for this folder"
    echo
    if [ -n "$home_layers" ] && [ $added = 0 ] && [ -z "$dropped" ]; then
      echo "This folder has the same layers as the project, so the rules in \`${up}AGENTS.md\` are all that apply here."
    elif [ -n "$home_layers" ] && [ $added = 0 ]; then
      echo "The rules in \`${up}AGENTS.md\` apply in this folder, with the change below."
    elif [ -n "$home_layers" ]; then
      echo "These rules are for changes in this folder. They add to the rules in \`${up}AGENTS.md\`, which still apply here. They come from the \`$name\` skill in \`$skill_rel/\`. Paths in this block start at this folder."
    else
      echo "Follow these rules for every change in this folder. They come from the \`$name\` skill in \`$skill_rel/\`. Paths in this block start at this folder."
    fi
    if [ -n "$dropped" ]; then
      echo
      echo "The $dropped rules in \`${up}AGENTS.md\` don't apply in this folder."
    fi
  else
    echo "## Code guardrails"
    echo
    echo "Follow these rules for every change. They come from the \`$name\` skill in \`$skill_rel/\`."
  fi
  {
    layer_rules testing core-rules.md "Every change"
    layer_rules typescript core-rules-typescript.md "TypeScript"
    layer_rules react core-rules-react.md "React"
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
elif [ $scoped = 1 ]; then
  say settings "the project's (add .agents/$name.env here to change this folder's commands)"
else
  cp "$skill/assets/$name.env.example" "$env_file"
  say settings ".agents/$name.env created"
fi

# ---- Claude Code adapter ----------------------------------------------------
if [ $claude = 1 ]; then
  link=$proj/.claude/skills/$name
  # Where the link leads, or nothing when it is missing or broken.
  link_target=$(cd "$link" 2>/dev/null && pwd -P) || link_target=''
  if [ $scoped = 1 ]; then
    # A folder inside the project uses the project's copy of the skill.
    :
  elif [ ! -L "$link" ] && [ "$link_target" = "$skill" ]; then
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

# ---- folders inside the project that have their own block -------------------
# Setting up the project refreshes them too, each with the layers it already has. A folder
# with its own install of the skill is a project of its own, and is left to that copy.
own_install() {  # true when the folder $1 holds a copy of this skill
  [ -f "$1/.agents/skills/$name/SKILL.md" ] || [ -f "$1/.claude/skills/$name/SKILL.md" ]
}
if [ $scoped = 0 ] && [ -n "$home" ] && [ "$proj" = "$home" ]; then
  find "$proj" \( -name node_modules -o -name .git \) -prune -o -type f -name "$name.layers" -print 2>/dev/null |
    sort | while IFS= read -r found; do
      folder=${found%/.agents/"$name".layers}
      [ "$folder" != "$found" ] && [ "$folder" != "$proj" ] || continue
      grep -q "^<!-- BEGIN $name " "$folder/AGENTS.md" 2>/dev/null || continue
      # Skip it when it, or a folder between it and the project, has its own install.
      between=$folder
      separate=0
      while [ "$between" != "$proj" ]; do
        if own_install "$between"; then separate=1; fi
        between=${between%/*}
      done
      [ $separate = 0 ] || continue
      refresh_args=()
      [ $claude = 1 ] || refresh_args+=(--no-claude)
      if refreshed=$(bash "$0" ${refresh_args[@]+"${refresh_args[@]}"} "$folder" 2>&1); then
        say folder "${folder#"$proj"/} refreshed ($(read_layers "$found"))"
      else
        printf '%s\n' "$refreshed" >&2
        die "couldn't refresh the rules block in ${folder#"$proj"/}"
      fi
    done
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
    # A path that climbs out of the folder already starts with "../".
    extends_path=./$skill_rel
    [ $scoped = 1 ] && extends_path=$skill_rel
    cat <<EOF
  $step. Make tsconfig.json extend the required compiler options:
       "extends": "$extends_path/assets/tsconfig.guardrails.json"
EOF
  fi
  cat <<EOF
  $((step + 1)). Optional: look through the suggested lint rules and adopt the ones your team wants:
       $skill_rel/references/typescript-lint.md
     This package installs no lint config. The check runs whatever linter the project already has.
EOF
  step=$((step + 2))
fi
check_cmd=$skill_rel/scripts/check.sh
if [ $scoped = 1 ]; then
  # The project's check can look at this folder alone when it is one of its workspace packages.
  if (cd "$home" && node "$skill/scripts/workspaces.mjs" 2>/dev/null) | cut -f 1 | grep -qxF "$below"; then
    check_cmd="$check_cmd --workspace $below"
  fi
fi
cat <<EOF
  $step. Run the check once yourself: $check_cmd
     If your type-check, lint, or test commands aren't the defaults, set them in .agents/$name.env.
  $((step + 1)). Commit the new and changed files so every agent and teammate gets them.
EOF
