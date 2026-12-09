#!/usr/bin/env bash
# One command for the whole UX8407AA setup, in order, in one terminal:
#
#   bash scripts/duo-setup.sh
#
# It works out what is already done, then for each remaining step asks before
# doing it: applies a stage (sudo prompts right here), reboots or logs out when
# a stage needs it and reopens itself after the next login to continue, walks
# through the hands-on tests with yes/no questions (offering to undo a stage
# that fails), pairs the Bluetooth keyboard, and finally applies the saved
# power settings profile. Safe to re-run at any time: finished steps are skipped.
#
#   --resume     (used by the autostart entry after a reboot/login)
#   --status     show where the setup stands and exit
# Log: .local/setup/setup.log (the agent reads it; nothing needs to be pasted).
set -uo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=duo-stage.sh
source "$here/duo-stage.sh"
sdir=$repo_root/.local/setup
mkdir -p "$sdir"
log=$sdir/setup.log
statef=$sdir/state            # key=value lines: tested_<stage>=yes, awaiting=<stage>:<boot_id or session>
autostart=${XDG_CONFIG_HOME:-$HOME/.config}/autostart/zenbook-duo-setup-resume.desktop
power_profile=default

B=$'\e[1m' G=$'\e[32m' Y=$'\e[33m' R=$'\e[31m' N=$'\e[0m'
say() { printf '%s\n' "$*"; printf '%s %s\n' "$(date '+%F %T')" "$*" | sed 's/\x1b\[[0-9;]*m//g' >>"$log"; }
step() { echo; say "${B}==> $*${N}"; }
ask() { # ask "question" [default y|n] -> 0 yes, 1 no
	local q=$1 d=${2:-y} a hint
	[[ $d == y ]] && hint="[Y/n]" || hint="[y/N]"
	while true; do
		read -r -p "$q $hint " a </dev/tty || a=""
		a=${a,,}; [[ -z $a ]] && a=$d
		case $a in y | yes) echo "$(date "+%F %T")   > $q yes" >>"$log"; return 0 ;; n | no) echo "$(date "+%F %T")   > $q no" >>"$log"; return 1 ;; esac
	done
}
get() { [[ -f $statef ]] && sed -n "s/^$1=//p" "$statef" | tail -1; }
put() { touch "$statef"; sed -i "/^$1=/d" "$statef"; echo "$1=$2" >>"$statef"; }
boot_id() { cat /proc/sys/kernel/random/boot_id; }
session_id() { echo "${XDG_SESSION_ID:-$(boot_id)}"; }

install_resume() {
	local term
	if command -v konsole >/dev/null; then term="konsole --hold -e"; else term="xterm -hold -e"; fi
	mkdir -p "$(dirname "$autostart")"
	cat >"$autostart" <<EOF
[Desktop Entry]
Type=Application
Name=Zenbook Duo setup (continue)
Exec=$term bash "$here/duo-setup.sh" --resume
X-KDE-autostart-phase=2
EOF
}
remove_resume() { rm -f "$autostart"; }

# Hands-on checks per stage: "question|undo-if-no"
manual_tests() {
	case $1 in
	input) printf '%s\n' \
		"Touch the TOP screen: does the touch land under your finger?" \
		"Touch the BOTTOM screen: does it respond?" \
		"Does the pen work (if you have it)?" ;;
	dock) printf '%s\n' \
		"LIFT the keyboard off the bottom screen. Does the bottom screen turn on within a few seconds?" \
		"Put the keyboard back ON the bottom screen. Does the bottom screen turn off?" \
		"Lift it again: does touching each screen act on that same screen?" ;;
	rotation) printf '%s\n' \
		"With the keyboard lifted, turn the laptop sideways (book position). Do both screens rotate after about a second?" ;;
	display) printf '%s\n' \
		"Press the brightness keys: do both screens get dimmer and brighter?" \
		"Move the mouse around the top screen for a bit: no leftover ghost cursors?" ;;
	touchpad) printf '%s\n' \
		"Type a sentence, then immediately use the touchpad: is it paused while you type and fine afterwards?" \
		"Rest your palm on the touchpad edge while typing: the cursor stays still?" ;;
	power) printf '%s\n' \
		"Unplug the charger for a moment: does the system keep running normally (no freeze)?" ;;
	esac
}

run_manual_tests() { # returns 1 if the user reports a failure
	local s=$1 q failed=0
	[[ $(get "tested_$s") == yes ]] && return 0
	step "Hands-on check for stage '$s' (${what[$s]})"
	while IFS= read -r q; do
		[[ -n $q ]] || continue
		ask "$q" y || failed=1
	done < <(manual_tests "$s")
	if ((failed)); then
		say "${Y}A check failed for stage '$s'.${N}"
		if ask "Undo stage '$s' now (you can retry it later)?" n; then
			cmd_undo "$s" 2>&1 | tee -a "$log"
			put "tested_$s" no
			activation "$s" "undo of stage '$s'"
			return 1
		fi
		say "Keeping stage '$s'. Tell the agent which check failed; the log is $log"
		ask "Continue with the next steps anyway?" n || exit 1
	fi
	put "tested_$s" yes
}

activation() { # activation STAGE REASON: reboot / relogin if the stage needs it
	local s=$1 why=$2
	case ${after[$s]} in
	reboot)
		put awaiting "$s:boot:$(boot_id)"
		install_resume
		say "The $why needs a ${B}reboot${N}. This setup reopens by itself after you log in again."
		if ask "Reboot now?" y; then say "rebooting"; systemctl reboot; sleep 30; fi
		say "Reboot when you are ready; the setup continues after the next login."
		exit 0 ;;
	relogin)
		put awaiting "$s:session:$(session_id)"
		install_resume
		say "The $why needs you to ${B}log out and back in${N}. This setup reopens by itself after you log in."
		if ask "Log out now?" y; then
			qdbus6 org.kde.Shutdown /Shutdown logout 2>/dev/null || loginctl terminate-session "${XDG_SESSION_ID:-}"
			sleep 30
		fi
		exit 0 ;;
	esac
}

still_waiting() { # true if a reboot/relogin we asked for has not happened yet
	local a s kind id
	a=$(get awaiting); [[ -n $a ]] || return 1
	IFS=: read -r s kind id <<<"$a"
	if [[ $kind == boot && $id == "$(boot_id)" ]] || [[ $kind == session && $id == "$(session_id)" ]]; then
		local need="reboot"; [[ $kind == session ]] && need="logout and login"
		say "${Y}Stage '$s' is waiting for a $need.${N}"
		activation "$s" "stage '$s'"
	fi
	put awaiting ""
	return 1
}

pair_keyboard() {
	bluetoothctl devices Paired 2>/dev/null | grep -q 'Zenbook Duo Keyboard' && return 0
	step "Pair the keyboard over Bluetooth (so it works when detached)"
	say "When asked: take the keyboard OFF and press F11 once. Nothing needs to be typed;"
	say "if a 6-digit code ever pops up, type it on the detached keyboard and press Enter (it won't show on screen)."
	ask "Pair the keyboard now?" y || return 0
	python3 "$here/auto-pair-duo-keyboard.py" 2>&1 | tee -a "$log"
	ask "Put the keyboard back on (docked) when you are done. Does it type while detached?" y \
		|| say "Pairing problem noted in the log for the agent."
}

final_power_profile() {
	[[ $(get power_profile_done) == yes ]] && return 0
	step "Optional: your saved power settings (profile '$power_profile')"
	python3 "$here/power-config.py" show "$power_profile" | tee -a "$log"
	if python3 "$here/power-config.py" check "$power_profile" >>"$log" 2>&1; then
		say "${G}This machine already uses these power settings.${N}"
	elif ask "Apply these power settings here?" y; then
		python3 "$here/power-config.py" apply "$power_profile" 2>&1 | tee -a "$log"
	fi
	put power_profile_done yes
}

status() {
	local s
	for s in "${stages[@]}"; do stage_check "$s" >/dev/null; printf '%-9s %-8s tested=%s\n' "$s" "$STAGE_STATE" "$(get "tested_$s")"; done
	bluetoothctl devices Paired 2>/dev/null | grep -q 'Zenbook Duo Keyboard' && echo "keyboard  paired" || echo "keyboard  not paired"
	echo "power     $(get power_profile_done)"
}

main() {
	[[ -t 0 || -e /dev/tty ]] || die "run this in a terminal"
	((EUID != 0)) || die "run as your user (not with sudo); it asks for sudo when needed"
	[[ $(board) == UX8407AA ]] || die "this setup is for the UX8407AA; board is '$(board)' (see docs/new-system-quickstart.md)"
	[[ ${1:-} == --status ]] && { status; exit 0; }
	say "${B}Zenbook Duo UX8407AA setup${N} (kernel $(uname -r)); log: $log"
	[[ ${1:-} == --resume ]] && say "Continuing after the reboot/login."
	still_waiting
	bash "$here/setup-burakgon-fixed.sh" >>"$log" 2>&1 || die "preparing the reviewed module checkout failed (see $log)"

	local s
	for s in "${stages[@]}"; do
		stage_check "$s" >>"$log" 2>&1
		case $STAGE_STATE in
		ok)
			run_manual_tests "$s" || exit 0 ;;
		none | partial)
			step "Stage '$s': ${what[$s]}"
			say "Modules: ${mods[$s]}. A snapshot is taken first; you will be asked for your sudo password."
			if ! ask "Apply stage '$s' now?" y; then
				say "Stopped before stage '$s'. Run this script again to continue."; remove_resume; exit 0
			fi
			if ! cmd_apply "$s" 2>&1 | tee -a "$log"; then
				say "${R}Stage '$s' did not apply cleanly; NOT rebooting.${N} Ask the agent to read $log"
				ask "Undo stage '$s' now?" y && cmd_undo "$s" 2>&1 | tee -a "$log"
				exit 1
			fi
			activation "$s" "stage '$s'"
			stage_check "$s" >>"$log" 2>&1
			if [[ $STAGE_STATE != ok ]]; then
				stage_check "$s"
				say "${R}Stage '$s' applied but its checks do not pass.${N} Ask the agent to read $log"; exit 1
			fi
			run_manual_tests "$s" || exit 0 ;;
		pending)
			activation "$s" "stage '$s'" ;;
		fail)
			stage_check "$s" 2>&1 | tee -a "$log"
			say "${R}Stage '$s' is applied but its checks fail.${N}"
			if ask "Undo stage '$s'?" n; then cmd_undo "$s" 2>&1 | tee -a "$log"; activation "$s" "undo of stage '$s'"; fi
			ask "Continue with the next stages anyway?" n || exit 1 ;;
		esac
		[[ $s == input ]] && pair_keyboard
	done
	final_power_profile
	remove_resume
	step "${G}All done.${N}"
	status | tee -a "$log"
	say "Re-run 'bash scripts/duo-setup.sh' at any time (e.g. after kernel updates); it only does what is missing."
}

[[ ${BASH_SOURCE[0]} == "$0" ]] && main "$@"
