#!/usr/bin/env bash
# Staged, verified application of reviewed Burakgon modules on a UX8407AA.
#
#   bash scripts/duo-stage.sh list                 stages, modules, applied state
#   bash scripts/duo-stage.sh verify [STAGE]       read-only checks + one NEXT step
#   bash scripts/duo-stage.sh apply STAGE          user runs; asks for sudo once
#   bash scripts/duo-stage.sh undo STAGE           revert that stage's modules (sudo)
#
# Each stage groups modules that serve one user-visible feature. Stages are applied
# in order, one at a time, with a reboot or re-login in between and a verify after.
# Uses the SRC-001-fixed checkout (scripts/setup-burakgon-fixed.sh); never
# --recommended. Logs: .local/trials/<UTC>-stage-<STAGE>/.
set -uo pipefail
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
tool=$repo_root/.local/research/burakgon-fixed/duo
state=/var/lib/zenbook-duo/modules

stages=(input dock rotation display touchpad power)
declare -A mods=(
	[input]="touchscreen-hid keyboard-hid-asus"
	[dock]="display-edp2-tcss desktop-kde-duo"
	[rotation]="sensors-ish-firmware sensors-accel-mount"
	[display]="display-dpcd-backlight display-psr-et-off display-dsc-10bit"
	[touchpad]="touchpad-palm touchpad-motion power-kbd-lid-wake"
	[power]="power-dtt power-profile-sync power-runtime-pm power-tpm-rng wifi-powersave-ac system-health"
)
declare -A what=(
	[input]="top touchscreen works (no raydium crash), keyboard backlight/Fn keys"
	[dock]="bottom screen turns on when the keyboard is lifted and off when docked; touch mapped per panel; one brightness slider"
	[rotation]="sensor hub firmware, accelerometer, auto-rotate both panels correctly"
	[display]="brightness keys change the OLED panels; no ghost cursors; 10-bit colour"
	[touchpad]="palm rejection, disable-while-typing, smooth Bluetooth touchpad; no wake in the bag"
	[power]="Windows-like power limits and profiles, lower idle power, Wi-Fi latency on AC, health checks"
)
declare -A after=(
	[input]=reboot [dock]=reboot [rotation]=reboot [display]=reboot [touchpad]=relogin [power]=none
)
deferred="touchpad-accel (setuid preload into kwin_wayland), wifi-roam-deauth (patched mac80211; only for WPA3 mesh roaming), desktop-power-widget (optional panel widget)"

die() { echo "error: $*" >&2; exit 2; }
board() { cat /sys/class/dmi/id/board_name 2>/dev/null; }
is_applied() { [[ -f $state/$1/applied ]]; }
applied_epoch() { date -d "$(cat "$state/$1/applied")" +%s 2>/dev/null || echo 0; }
boot_epoch() { echo $(( $(date +%s) - $(cut -d. -f1 /proc/uptime) )); }
session_epoch() { # start of the current graphical session (for "relogin" stages)
	local t
	t=$(ps -o lstart= -C kwin_wayland 2>/dev/null | head -1)
	[[ -n $t ]] && date -d "$t" +%s || boot_epoch
}
stage_of() { local s; for s in "${stages[@]}"; do [[ " ${mods[$s]} " == *" $1 "* ]] && { echo "$s"; return; }; done; }
valid_stage() { [[ -n ${mods[${1:-}]:-} ]] || die "unknown stage '${1:-}' (stages: ${stages[*]})"; }

cmd_list() {
	local s m mark
	for s in "${stages[@]}"; do
		printf '%-9s %s\n' "$s" "${what[$s]}"
		for m in ${mods[$s]}; do
			is_applied "$m" && mark="applied $(cut -c1-10 "$state/$m/applied")" || mark="-"
			printf '          %-24s %s\n' "$m" "$mark"
		done
	done
	echo "deferred: $deferred"
	echo "optional final step: user power settings profile -> python3 scripts/power-config.py check|apply [NAME]"
}

# Stage-specific checks beyond `duo status`. Print PASS/FAIL lines; return failures.
extra_checks() {
	local s=$1 f=0 v
	case $s in
	input)
		bash "$repo_root/scripts/verify-ux8407aa-input-fixes.sh" >/tmp/.duo-input.$$ 2>&1
		grep -E '^(PASS|FAIL|WARN)' /tmp/.duo-input.$$; f=$(grep -c '^FAIL' /tmp/.duo-input.$$); rm -f /tmp/.duo-input.$$
		;;
	dock)
		v=$(cat /sys/module/xe/parameters/zenbook_duo_edp2_tcss 2>/dev/null)
		[[ $v == Y ]] && echo "PASS  patched xe running (zenbook_duo_edp2_tcss=Y)" || { echo "FAIL  patched xe not running (parameter '${v:-absent}')"; f=$((f + 1)); }
		systemctl --user is-active -q zenbook-duo-rotate && echo "PASS  duo-rotate user service active" \
			|| { echo "FAIL  duo-rotate not active (log out and back in, or: systemctl --user start zenbook-duo-rotate)"; f=$((f + 1)); }
		local klog; klog=$(journalctl -k -b --no-pager 2>/dev/null)
		if [[ $klog =~ (PHY\ B\ failed|DDI\ BUF\ B|Port\ B\ PLL\ not\ locked) ]]; then
			echo "FAIL  eDP-2 PHY B errors in this boot's kernel log"; f=$((f + 1))
		else echo "PASS  no eDP-2 PHY B errors this boot"; fi
		local docked=0 e2
		lsusb -d 0b05:1cd7 >/dev/null 2>&1 && docked=1
		e2=$(kscreen-doctor -o 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | awk '/Output:/{o=$3} o=="eDP-2" && /enabled|disabled/{print ($0 ~ /disabled/) ? "off" : "on"; exit}')
		if [[ -n $e2 ]]; then
			if (( docked )) && [[ $e2 == off ]] || (( !docked )) && [[ $e2 == on ]]; then
				echo "PASS  bottom screen $e2 with keyboard $( ((docked)) && echo docked || echo lifted)"
			else echo "FAIL  bottom screen $e2 but keyboard $( ((docked)) && echo docked || echo lifted)"; f=$((f + 1)); fi
		fi
		;;
	rotation)
		if [[ -n $(grep -l accel /sys/bus/iio/devices/iio:device*/name 2>/dev/null) ]]; then echo "PASS  accelerometer present"
		else echo "FAIL  no accelerometer (ISH firmware not loaded)"; f=$((f + 1)); fi
		;;
	esac
	return "$f"
}

# stage_check STAGE: print the stage's checks; set STAGE_STATE to one of
#   none (nothing applied), partial, pending (own status fails, applied after this
#   boot/login: activation needed), ok, fail
stage_check() {
	local s=$1 m out fails own napplied=0 pending=0 n=0 ref ef erc
	for m in ${mods[$s]}; do
		n=$((n + 1)); is_applied "$m" || continue
		napplied=$((napplied + 1))
		[[ ${after[$s]} == relogin ]] && ref=$(session_epoch) || ref=$(boot_epoch)
		[[ ${after[$s]} != none ]] && (( $(applied_epoch "$m") > ref )) && pending=1
	done
	echo "== stage $s ($napplied/$n applied): ${what[$s]}"
	if ((napplied == 0)); then echo "   not applied"; STAGE_STATE=none; return; fi
	# shellcheck disable=SC2086
	out=$("$tool" status ${mods[$s]} 2>&1 | sed 's/\x1b\[[0-9;]*m//g')
	own=$(grep -c '^  ! ' <<<"$out")
	grep -E '^  (✓|!) ' <<<"$out" | sed 's/^  ✓ /   ok    /; s/^  ! /   WARN  /'
	ef=$(extra_checks "$s" | sed 's/^/   /'; exit "${PIPESTATUS[0]}"); erc=$?
	[[ -n $ef ]] && echo "$ef"
	fails=$((own + erc))
	if ((napplied < n)); then STAGE_STATE=partial
	elif ((own && pending)); then echo "   (applied after the current boot or login: ${after[$s]} pending)"; STAGE_STATE=pending
	elif ((fails)); then STAGE_STATE=fail
	else STAGE_STATE=ok; fi
}

cmd_verify() {
	local only=${1:-} s next="" bad=0
	[[ $(board) == UX8407AA ]] || die "board is '$(board)'; these stages are for UX8407AA (see docs/new-system-quickstart.md)"
	[[ -x $tool ]] || bash "$repo_root/scripts/setup-burakgon-fixed.sh" >/dev/null
	echo "board UX8407AA, kernel $(uname -r)"
	for s in "${stages[@]}"; do
		[[ -n $only && $s != "$only" ]] && continue
		stage_check "$s"
		[[ $STAGE_STATE == ok ]] || bad=1
		[[ -n $next ]] && continue
		case $STAGE_STATE in
		none) next="apply stage '$s': bash scripts/duo-stage.sh apply $s" ;;
		partial) next="stage '$s' is partly applied: bash scripts/duo-stage.sh apply $s" ;;
		pending) next="${after[$s]} to activate stage '$s', then: bash scripts/duo-stage.sh verify $s" ;;
		fail) next="fix stage '$s' (see WARN/FAIL above), or undo it: bash scripts/duo-stage.sh undo $s" ;;
		esac
	done
	echo
	[[ -z $next && -z $only ]] && next="all stages pass. Optional final step: python3 scripts/power-config.py check (then apply) to match the saved power settings"
	echo "NEXT: ${next:-all checked stages pass. Test by hand (see docs/ux8407aa-stages.md for the manual checks of each stage).}"
	((bad == 0))
}

cmd_apply() {
	local s=$1 log
	valid_stage "$s"
	((EUID != 0)) || die "run as your user; the script calls sudo itself"
	[[ $(board) == UX8407AA ]] || die "board is '$(board)', not UX8407AA"
	[[ -d /usr/lib/modules/$(uname -r)/build ]] || die "headers for $(uname -r) missing (install the matching *-headers package)"
	[[ $s == dock && ${XDG_SESSION_TYPE:-} != wayland ]] && die "run stage 'dock' from the KDE Wayland session (desktop-kde-duo is per user)"
	local i prev
	for ((i = 0; i < ${#stages[@]}; i++)); do [[ ${stages[i]} == "$s" ]] && break; prev=${stages[i]}; done
	if [[ -n ${prev:-} ]]; then
		for m in ${mods[$prev]}; do is_applied "$m" || echo "note: earlier stage '$prev' is not fully applied ($m). Stages are designed to go in order."; done
	fi
	bash "$repo_root/scripts/setup-burakgon-fixed.sh" || die "Burakgon checkout setup failed"
	log=$repo_root/.local/trials/$(date -u +%Y%m%dT%H%M%SZ)-stage-$s
	mkdir -p -- "$log"
	cmd_verify "$s" >"$log/verify-before.txt" 2>&1
	# desktop-kde-duo edits KWin's output config and its revert does not undo that
	[[ $s == dock && -f ~/.config/kwinoutputconfig.json ]] && cp -a ~/.config/kwinoutputconfig.json "$log/kwinoutputconfig.json.before" \
		&& echo "Backed up ~/.config/kwinoutputconfig.json to $log/"
	echo "Applying stage '$s': ${mods[$s]}"
	echo "(a snapper snapshot is taken first; logs: $log)"
	sudo -v || die "sudo failed"
	local start; start=$(date +%s)
	# shellcheck disable=SC2086
	{
		sudo "$tool" apply ${mods[$s]}
		echo "== post-checks =="
		sudo bash "$repo_root/scripts/duo-root-postchecks.sh" "$start" ${mods[$s]}
	} 2>&1 | tee "$log/apply.txt"
	echo
	if grep -q '^FAIL' "$log/apply.txt"; then
		echo "Some post-checks FAILED (see above). Do not reboot into a broken state blindly:"
		echo "ask the agent to read $log/apply.txt, or undo with: bash scripts/duo-stage.sh undo $s"
		return 1
	fi
	case ${after[$s]} in
	reboot) echo "NEXT: reboot, then: bash scripts/duo-stage.sh verify $s" ;;
	relogin) echo "NEXT: log out and back in, then: bash scripts/duo-stage.sh verify $s" ;;
	*) echo "NEXT: bash scripts/duo-stage.sh verify $s" ;;
	esac
}

cmd_undo() {
	local s=$1 log
	valid_stage "$s"
	((EUID != 0)) || die "run as your user"
	[[ -x $tool ]] || bash "$repo_root/scripts/setup-burakgon-fixed.sh"
	log=$repo_root/.local/trials/$(date -u +%Y%m%dT%H%M%SZ)-stage-$s-undo.txt
	mkdir -p -- "$(dirname -- "$log")"
	# reverse order within the stage
	local rev=() m; for m in ${mods[$s]}; do rev=("$m" "${rev[@]}"); done
	sudo "$tool" revert "${rev[@]}" 2>&1 | tee "$log"
	echo "NEXT: ${after[$s]/none/nothing further}; log: $log"
}

[[ ${BASH_SOURCE[0]} == "$0" ]] || return 0
case ${1:-list} in
list) cmd_list ;;
verify) cmd_verify "${2:-}" ;;
apply) cmd_apply "${2:-}" ;;
undo) cmd_undo "${2:-}" ;;
-h | --help | help) sed -n '2,13p' "$0" ;;
*) die "unknown command '$1' (list, verify, apply, undo)" ;;
esac
