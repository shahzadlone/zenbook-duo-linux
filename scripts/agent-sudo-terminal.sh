#!/usr/bin/env bash
# Private worker for agent-sudo.sh. Execute on the visible terminal, not in agent IO.
set -uo pipefail
umask 077
dir=$1; deadline=$2; desc=$3; keyboard=$4; shift 4
finish(){ local rc=$?; printf '%s\n' "$rc" > "$dir/result.tmp" && mv "$dir/result.tmp" "$dir/result"; }
trap finish EXIT
trap 'exit 130' HUP INT TERM
[[ -t 0 && -t 1 && $(date +%s) -le $deadline ]] || { echo 'No visible terminal or stale request; cancelled.'; exit 4; }
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." || exit 3
: > "$dir/open"
printf '\n%s\nType on: %s.\nEnter your own sudo password here only; no characters appear. Ctrl+C cancels before authorization.\nIf sudo is cached there may be no password question.\n\n' "$desc" "$keyboard"
# Authentication happens on this tty, outside ALL command logging. -v uses this
# same tty as the subsequent command (no script(1) pseudo-terminal or input log).
timeout --foreground -k 3 120 sudo -v || { echo 'Authorization cancelled, failed or timed out; command not started.'; exit 4; }
: > "$dir/running"
printf 'Authorized. Running the requested step; do not close during installation.\n'
"$@" 2>&1 | tee "$dir/output.txt"; rc=${PIPESTATUS[0]}
printf '\nFinished (exit %s). Returning to the agent.\n' "$rc"
exit "$rc"
