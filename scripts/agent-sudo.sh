#!/usr/bin/env bash
# Agent side: run a command that needs the user's sudo password in a terminal the user
# sees, wait for it, and print its output and exit code. The password goes straight to
# sudo in that terminal; the agent never sees it.
#
#   bash scripts/agent-sudo.sh "What this does, in one line" CMD [ARGS...]
#
# In herdr (hc + herdr-app, HC_TERMINAL_ID set): splits a pane below the agent's pane.
# Otherwise: opens a Konsole window. The command runs from the repository root.
# Before anything opens, the user is asked (clickable notification, no keyboard
# needed, time-limited) whether to open the password prompt now, and told which keyboard
# to type on. Not confirmed -> nothing opens, exit 4.
#   AGENT_SUDO_KEYBOARD="..."   override the keyboard hint
#   AGENT_SUDO_NOASK=1          skip the question (only when the user just agreed in chat)
# Exit code: the command's. Transcript: .local/agent-sudo/<UTC>.txt
set -uo pipefail
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
(($# >= 2)) || { echo "usage: agent-sudo.sh \"description\" CMD [ARGS...]" >&2; exit 2; }
desc=$1; shift
dir=$repo_root/.local/agent-sudo
mkdir -p "$dir"
id=$(date -u +%Y%m%dT%H%M%SZ)

# which keyboard to type the password on
if [[ -z ${AGENT_SUDO_KEYBOARD:-} ]]; then
	if grep -qsx 1cd7 /sys/bus/usb/devices/*/idProduct; then
		AGENT_SUDO_KEYBOARD="the docked Zenbook keyboard, or your external keyboard (reconnect it if it is off)"
	else
		AGENT_SUDO_KEYBOARD="your external keyboard (reconnect it if it is off), or dock the Zenbook keyboard first"
	fi
fi
if [[ -z ${AGENT_SUDO_NOASK:-} ]]; then
	a=$(bash "$repo_root/scripts/duo-ask.sh" "The agent needs your password for: $desc
Type it on $AGENT_SUDO_KEYBOARD.
Open the password prompt now?" 180)
	[[ $a == yes ]] || { echo "user did not confirm the password prompt ($a); nothing opened"; exit 4; }
fi
out=$dir/$id.txt rcf=$dir/$id.rc
cmd=$(printf '%q ' "$@")

# what runs in the user's terminal
inner=$(cat <<EOF
cd $(printf '%q' "$repo_root")
B=\$'\e[1m' C=\$'\e[38;5;117m' G=\$'\e[38;5;114m' R=\$'\e[38;5;203m' D=\$'\e[2m' N=\$'\e[0m'
printf '\n  %s◆ The agent needs your help%s\n  %s\n\n' "\$C\$B" "\$N" "$(printf '%s' "$desc" | sed "s/'/'\\\\''/g")"
printf '  %sType your password when sudo asks (it is not shown and not seen by the agent).%s\n' "\$D" "\$N"
printf '  Type on: %s\n  Cannot type? Close this pane; nothing happens without the password.\n\n' "$(printf '%s' "$AGENT_SUDO_KEYBOARD" | sed "s/'/'\\\\''/g")"
script -qefc $(printf '%q' "$cmd") $(printf '%q' "$out")
rc=\$?
echo \$rc > $(printf '%q' "$rcf")
echo
if [ \$rc -eq 0 ]; then printf '  %s✔ Done.%s The agent takes it from here; this pane closes in a few seconds.\n' "\$G" "\$N"
else printf '  %s✘ Finished with an error (%s).%s The agent has the output.\n' "\$R" "\$rc" "\$N"; fi
sleep 6
EOF
)

if [[ -n ${HC_TERMINAL_ID:-} ]] && command -v hc >/dev/null && command -v herdr-app >/dev/null; then
	t=$(herdr-app do pane.split --direction down --argv "$(python3 -c 'import json,sys; print(json.dumps(["bash","-c",sys.argv[1]]))' "$inner")" \
		| python3 -c 'import json,sys; print(json.load(sys.stdin)["terminal"])') || { echo "could not open a herdr pane" >&2; exit 3; }
	echo "opened herdr pane $t below the agent: waiting for the user (no time limit)"
	until [[ -f $rcf ]]; do
		hc wait "$t" --timeout 600 >/dev/null 2>&1
		[[ $(hc get "$t" 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["state"])' 2>/dev/null) == live ]] || break
	done
	hc rm "$t" >/dev/null 2>&1
elif command -v konsole >/dev/null; then
	konsole --separate -e bash -c "$inner" >/dev/null 2>&1 &
	echo "opened a Konsole window: waiting for the user"
	while [[ ! -f $rcf ]] && kill -0 $! 2>/dev/null; do sleep 1; done
else
	echo "no herdr or Konsole: ask the user to run in a terminal:  $cmd" >&2; exit 3
fi

[[ -f $out ]] && sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g; s/\r//g' "$out" | grep -v '^Script \(started\|done\) on' > "$out.clean" && mv "$out.clean" "$out" && cat "$out"
rc=$(cat "$rcf" 2>/dev/null || echo 130)
echo "exit $rc  (transcript: ${out#"$repo_root"/})"
exit "$rc"
