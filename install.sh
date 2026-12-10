#!/usr/bin/env bash
# Install or update ts-guardrails in a project. Safe to re-run: it updates in place.
#
# It copies the skill into the project, then runs the skill's own scripts/setup.sh,
# which wires it in. If the skill got into the project another way (a skills CLI, for
# example), run that setup.sh directly instead of this script.
#
# Usage: install.sh [options] <project-dir>
#   --testing-only  install one layer: testing. For projects that don't use TypeScript
#   --typescript    install two layers: testing and TypeScript (the default for a new install)
#   --react         install all three layers: testing, TypeScript and React
#   --no-claude     skip the Claude Code adapter (CLAUDE.md import and .claude/skills link)
#   --claude-hook   also add a Claude Code Stop hook that runs the check before Claude finishes
#   --copy          copy the skill into .claude/skills instead of symlinking it (for Windows)
#   --force         replace the vendored skill even if it has uncommitted local edits
#   -h, --help      show this help
#
# With no layer option, an update keeps the layers the project already has.
#
# What it writes into the project:
#   .agents/skills/ts-guardrails/   the skill (replaced on every run)
#   AGENTS.md                       core rules for the chosen layers, between BEGIN/END markers (replaced on every run)
#   .agents/ts-guardrails.layers    the chosen layers (replaced on every run)
#   .agents/ts-guardrails.env       project settings (created once, never overwritten)
#   CLAUDE.md, .claude/skills/...   Claude Code adapter (unless --no-claude)
#   .claude/settings.json           Stop hook (only with --claude-hook)
# It never edits package.json, tsconfig.json, or the lint config. It prints what to do next.

set -eu

name=ts-guardrails
die() { echo "install.sh: $*" >&2; exit 1; }
say() { printf '  %-10s %s\n' "$1" "$2"; }

# Options that setup.sh takes are collected and passed on to it.
force=0 project='' layer='' claude='' hook='' copy=''
while [ $# -gt 0 ]; do
  case $1 in
    --react|--typescript|--testing-only) layer=$1 ;;
    --no-claude) claude=$1 ;;
    --claude-hook) hook=$1 ;;
    --copy) copy=$1 ;;
    --force) force=1 ;;
    -h|--help) sed -n '2,27p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "unknown option: $1 (see --help)" ;;
    *) [ -z "$project" ] || die "only one project directory, please"; project=$1 ;;
  esac
  shift
done
[ -n "$project" ] || die "usage: install.sh [options] <project-dir>"
[ -d "$project" ] || die "not a directory: $project"
[ -n "$hook" ] && [ -n "$claude" ] && die "--claude-hook needs the Claude adapter (drop --no-claude)"

here=$(cd "$(dirname "$0")" && pwd)
src=$here/skills/$name
[ -f "$src/SKILL.md" ] || die "can't find $src/SKILL.md"
version=$(tr -d '[:space:]' <"$here/VERSION")
proj=$(cd "$project" && pwd)
dest=$proj/.agents/skills/$name
in_git=0
git -C "$proj" rev-parse --is-inside-work-tree >/dev/null 2>&1 && in_git=1

echo "Installing $name v$version into $proj"

# ---- the skill --------------------------------------------------------------
if [ -d "$dest" ] && [ $force = 0 ] && [ $in_git = 1 ]; then
  edits=$(git -C "$proj" status --porcelain -- ".agents/skills/$name" | grep -v '^??' || true)
  [ -z "$edits" ] || die ".agents/skills/$name has uncommitted edits. Commit or discard them, or pass --force.
Project-specific changes belong in .agents/$name.env or in AGENTS.md outside the managed block."
fi
rm -rf "$dest"
mkdir -p "$dest"
cp -R "$src/." "$dest/"
chmod +x "$dest"/scripts/*
say skill ".agents/skills/$name/"

# ---- everything else --------------------------------------------------------
# The installed copy wires itself into the project: layers, AGENTS.md, settings,
# and the Claude Code adapter.
set --
for option in "$layer" "$claude" "$hook" "$copy"; do
  [ -z "$option" ] || set -- "$@" "$option"
done
exec "$dest/scripts/setup.sh" "$@" "$proj"
