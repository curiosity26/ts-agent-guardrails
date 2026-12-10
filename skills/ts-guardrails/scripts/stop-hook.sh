#!/usr/bin/env bash
# Claude Code "Stop" hook: when relevant files changed, run check.sh before the agent
# finishes. If the check fails, block once (exit 2) and send the summary back to
# the agent. Other agents with stop hooks can reuse this with their own exit protocol.
#
# Register it in .claude/settings.json (setup.sh --claude-hook does this):
#   {"hooks": {"Stop": [{"hooks": [{"type": "command", "timeout": 900,
#     "command": "\"$CLAUDE_PROJECT_DIR\"/.agents/skills/ts-guardrails/scripts/stop-hook.sh"}]}]}}

input=$(cat)
# If the agent is already continuing because of this hook, don't block again.
# It got one chance to fix the failure and must now report it.
if printf '%s' "$input" | grep -Eq '"stop_hook_active"[[:space:]]*:[[:space:]]*true'; then
  exit 0
fi

here=$(cd "$(dirname "$0")" && pwd)
if [ -n "${CLAUDE_PROJECT_DIR:-}" ] && ! cd "$CLAUDE_PROJECT_DIR"; then
  echo "The ts-guardrails check could not run: can't cd to CLAUDE_PROJECT_DIR ($CLAUDE_PROJECT_DIR). Tell the user; don't claim the change is verified." >&2
  exit 2
fi

# The check's path as the agent should type it: relative to the project when it is inside it.
check=${here#"$PWD"/}/check.sh
output=$("$here/check.sh" --if-changed 2>&1)
status=$?
[ $status = 0 ] && exit 0

{
  if [ $status = 2 ]; then
    echo "The ts-guardrails check could not run. Tell the user why; don't claim the change is verified."
  else
    echo "The ts-guardrails check failed. Fix the cause (don't cast, add any, suppress errors, or weaken the check), then run $check again. If you can't fix it, explain why to the user."
  fi
  echo
  printf '%s\n' "$output" | tail -n 100
} >&2
exit 2
