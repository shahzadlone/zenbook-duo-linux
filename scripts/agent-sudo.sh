#!/usr/bin/env bash
# Agent entry point. Never read sudo credentials from chat, stdin or a pane capture.
set -uo pipefail
umask 077
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
(($# >= 2)) || { echo 'usage: agent-sudo.sh "reason" CMD [ARGS...]' >&2; exit 2; }
desc=$1; shift
has(){ command -v "$1" >/dev/null; }
gui(){ [[ -n ${WAYLAND_DISPLAY:-}${DISPLAY:-} ]]; }
manual(){
	printf 'No prompt opened. In your own visible terminal, from the repository, run:\n  bash scripts/agent-sudo.sh --manual %s\n' "$(printf '%q ' "$desc" "$@")"
	printf 'Run it yourself only if you agree. Never paste a password into chat.\n'
}
if [[ $desc == --manual ]]; then
	(($# >= 2)) && [[ -t 0 && -t 1 ]] || { echo 'Manual mode requires a user-operated terminal, a reason and a command.' >&2; exit 2; }
	desc=$1; shift; backend=manual; where='this terminal'
elif [[ -n ${TMUX:-} && ${TMUX_PANE:-} =~ ^%[0-9]+$ ]] && has tmux && [[ $(tmux display-message -p -t "$TMUX_PANE" '#{session_attached}:#{window_active}' 2>/dev/null) =~ ^[1-9][0-9]*:1$ ]]; then
	backend=tmux; where='a new tmux pane below the agent'
elif [[ -n ${REX_BLOCK:-} ]] && has rex; then backend=rex; where='a new Rex split beside the agent'
elif [[ -n ${HC_TERMINAL_ID:-} ]] && has herdr-app && has hc; then backend=herdr; where='a new herdr pane below the agent'
elif gui && has konsole; then backend=konsole; where='a separate Konsole window'
elif gui && [[ -n ${DISPLAY:-} ]] && has xterm; then backend=xterm; where='a separate xterm window'
else manual "$@"; exit 3; fi
keyboard=${AGENT_SUDO_KEYBOARD:-}
if [[ -z $keyboard ]]; then
	if grep -qsx 1cd7 /sys/bus/usb/devices/*/idProduct; then keyboard='the docked Zenbook keyboard or your external keyboard'
	else keyboard='your external keyboard (reconnect it first if needed)'; fi
fi
if [[ $backend != manual && ${AGENT_SUDO_NOASK:-0} != 1 ]]; then
	a=$(bash "$root/scripts/duo-ask.sh" "$desc
Open $where now? Type on $keyboard. Password entry is hidden. No or timeout opens nothing." 180)
	[[ $a == yes ]] || { echo "Not confirmed ($a); nothing opened. If notifications are unavailable, agree in chat before retrying."; exit 4; }
fi
base=$root/.local/agent-sudo; mkdir -p "$base" || exit 3
dir=$(mktemp -d "$base/$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX") || exit 3
out=$dir/output.txt; result=$dir/result
# A delayed launcher may not present a stale prompt. All arguments stay separate.
argv=(bash "$root/scripts/agent-sudo-terminal.sh" "$dir" "$(( $(date +%s)+30 ))" "$desc" "$keyboard" "$@")
case $backend in
manual) "${argv[@]}"; rc=$?; [[ -s $result ]] || exit "$rc" ;;
tmux) timeout 15 tmux split-window -v -t "$TMUX_PANE" -- "${argv[@]}" || { echo 'tmux did not confirm a split. Check for an existing prompt before using manual mode.'; exit 3; } ;;
rex) rex run -b "$REX_BLOCK" --split=right -- "${argv[@]}" >"$dir/launcher.log" 2>&1 & ;;
herdr) json=$(python3 -c 'import json,sys;print(json.dumps(sys.argv[1:]))' "${argv[@]}"); timeout 15 herdr-app do pane.split --direction down --argv "$json" >"$dir/launcher.log" || { echo 'herdr did not confirm a split. Check for an existing prompt before using manual mode.'; exit 3; } ;;
konsole) konsole --separate -e "${argv[@]}" >"$dir/launcher.log" 2>&1 & ;;
xterm) xterm -T 'Zenbook Duo authorization' -e "${argv[@]}" >"$dir/launcher.log" 2>&1 & ;;
esac
printf 'Destination: %s. Waiting for sudo (at most 2 minutes after opening).\n' "$where"
for ((i=0;i<35;i++)); do [[ -e $dir/open || -e $result ]] && break; sleep 1; done
[[ -e $dir/open || -e $result ]] || { echo 'Terminal did not open in time. No automatic retry; check the launcher before using manual mode.'; exit 3; }
for ((i=0;i<135;i++)); do [[ -e $dir/running || -e $result ]] && break; sleep 1; done
[[ -e $dir/running || -e $result ]] || { echo 'Authorization pane closed or expired; check status before retrying.'; exit 4; }
# Do not terminate a live package transaction if the agent stops waiting.
for ((i=0;i<1800;i++)); do [[ -s $result ]] && break; sleep 1; done
[[ -s $result ]] || { echo "No completion result; inspect $dir before retrying. Do not start a duplicate install."; exit 124; }
[[ ! -f $out ]] || tail -n 100 -- "$out"
rc=$(<"$result"); echo "exit $rc (record: ${dir#"$root"/})"; exit "$rc"
