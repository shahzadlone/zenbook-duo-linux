#!/usr/bin/env bash
# Staged, verified application of reviewed Burakgon modules on a UX8407AA.
# For the guided all-in-one setup use scripts/duo-setup.sh; this is the single-stage tool.
#
#   bash scripts/duo-stage.sh list                 stages, modules, applied state
#   bash scripts/duo-stage.sh verify [STAGE]       read-only checks + one NEXT step
#   bash scripts/duo-stage.sh apply STAGE          user runs; asks for sudo
#   bash scripts/duo-stage.sh undo STAGE           revert that stage's modules (sudo)
#
# Stages are defined by the files in stages/ (see stages/README.md); this script has no
# per-stage knowledge. Uses the SRC-001-fixed checkout (scripts/setup-burakgon-fixed.sh);
# never --recommended. Logs: .local/trials/<UTC>-stage-<STAGE>/.
# Can be sourced (by duo-setup.sh): it then only defines the functions and tables.
set -uo pipefail
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
tool=$repo_root/.local/research/burakgon-fixed/duo
state=/var/lib/zenbook-duo/modules
stage_dir=$repo_root/stages
deferred="touchpad-accel (setuid preload into kwin_wayland), wifi-roam-deauth (patched mac80211; only for WPA3 mesh roaming), desktop-power-widget (optional panel widget)"

die() { echo "error: $*" >&2; exit 2; }
board() { cat /sys/class/dmi/id/board_name 2>/dev/null; }

# ---- stage definitions (stages/NN-name.stage) -------------------------------------
stages=()
declare -A mods=() what=() title=() activate=() fallback=() alone=() test_after=() tests=() revision=() restart_note=() stage_file=()
_stage_hooks=(checks before_apply activate_live after_tested)
load_stages() {
	local f s h
	for f in "$stage_dir"/[0-9]*.stage; do
		s=$(basename "$f" .stage); s=${s#*-}
		unset TITLE WHAT MODULES ACTIVATE FALLBACK ALONE TEST_AFTER REVISION RESTART_NOTE
		TESTS=()
		for h in "${_stage_hooks[@]}"; do unset -f "$h"; done
		# shellcheck disable=SC1090
		source "$f" || die "cannot read $f"
		[[ -n ${TITLE:-} && -n ${WHAT:-} && -n ${MODULES:-} && -n ${ACTIVATE:-} ]] || die "$f: TITLE, WHAT, MODULES and ACTIVATE are required"
		[[ $ACTIVATE =~ ^(none|live|relogin|reboot|poweroff)$ ]] || die "$f: ACTIVATE must be none, live, relogin, reboot or poweroff"
		stages+=("$s"); stage_file[$s]=$f
		title[$s]=$TITLE; what[$s]=$WHAT; mods[$s]=$MODULES; activate[$s]=$ACTIVATE
		fallback[$s]=${FALLBACK:-reboot}; alone[$s]=${ALONE:-no}; test_after[$s]=${TEST_AFTER:-}
		revision[$s]=${REVISION:-1}; restart_note[$s]=${RESTART_NOTE:-}
		tests[$s]=$(printf '%s\n' "${TESTS[@]}")
		# keep each hook as <hook>__<stage>
		for h in "${_stage_hooks[@]}"; do
			declare -F "$h" >/dev/null && eval "$(declare -f "$h" | sed "1s/^$h /${h}__${s//-/_} /")"
			unset -f "$h"
		done
	done
	unset TITLE WHAT MODULES ACTIVATE FALLBACK ALONE TEST_AFTER REVISION RESTART_NOTE TESTS
}
has_hook() { declare -F "${1}__${2//-/_}" >/dev/null; }
run_hook() { local h=$1 s=$2; shift 2; has_hook "$h" "$s" || return 0; "${h}__${s//-/_}" "$@"; }
load_stages

is_applied() { [[ -f $state/$1/applied ]]; }
applied_epoch() { date -d "$(cat "$state/$1/applied")" +%s 2>/dev/null || echo 0; }
boot_epoch() { echo $(( $(date +%s) - $(cut -d. -f1 /proc/uptime) )); }
session_epoch() { # start of the current graphical session (for "relogin" stages)
	local t
	t=$(ps -o lstart= -C kwin_wayland 2>/dev/null | head -1)
	[[ -n $t ]] && date -d "$t" +%s || boot_epoch
}
valid_stage() { [[ -n ${mods[${1:-}]:-} ]] || die "unknown stage '${1:-}' (stages: ${stages[*]})"; }
# what applies a stage: its definition, revision and the module checkout commit
stage_fingerprint() {
	local rev; rev=$(git -C "$(dirname "$tool")" rev-parse HEAD 2>/dev/null)
	printf '%s|%s|%s' "${mods[$1]}" "${revision[$1]}" "$rev" | sha256sum | cut -c1-16
}

cmd_list() {
	local s m mark
	for s in "${stages[@]}"; do
		printf '%-9s %-8s %s\n' "$s" "${activate[$s]}" "${what[$s]}"
		for m in ${mods[$s]}; do
			is_applied "$m" && mark="applied $(cut -c1-10 "$state/$m/applied")" || mark="-"
			printf '                   %-24s %s\n' "$m" "$mark"
		done
	done
	echo "deferred: $deferred"
	echo "optional final step: user power settings profile -> python3 scripts/power-config.py check|apply [NAME]"
}

# stage_check STAGE: print the stage's checks; set STAGE_STATE to one of
#   none (nothing applied), partial, pending (checks fail and it was applied after this
#   boot/login, so it is not active yet), ok, fail
stage_check() {
	local s=$1 m out fails own napplied=0 pending=0 n=0 ref ef erc
	for m in ${mods[$s]}; do
		n=$((n + 1)); is_applied "$m" || continue
		napplied=$((napplied + 1))
		[[ ${activate[$s]} == relogin ]] && ref=$(session_epoch) || ref=$(boot_epoch)
		[[ ${activate[$s]} != none ]] && (( $(applied_epoch "$m") > ref )) && pending=1
	done
	echo "== stage $s ($napplied/$n applied): ${what[$s]}"
	if ((napplied == 0)); then echo "   not applied"; STAGE_STATE=none; return; fi
	# shellcheck disable=SC2086
	out=$("$tool" status ${mods[$s]} 2>&1 | sed 's/\x1b\[[0-9;]*m//g')
	own=$(grep -c '^  ! ' <<<"$out")
	grep -E '^  (✓|!) ' <<<"$out" | sed 's/^  ✓ /   ok    /; s/^  ! /   WARN  /'
	ef=$(run_hook checks "$s" | sed 's/^/   /'; exit "${PIPESTATUS[0]}"); erc=$?
	[[ -n $ef ]] && echo "$ef"
	fails=$((own + erc))
	if ((napplied < n)); then STAGE_STATE=partial
	elif ((pending)) && [[ ${activate[$s]} == relogin || ${activate[$s]} == reboot || ${activate[$s]} == poweroff ]]; then
		echo "   (applied after the current boot or login; becomes active with it)"; STAGE_STATE=pending
	elif ((fails && pending)); then echo "   (applied after the current boot or login: not active yet)"; STAGE_STATE=pending
	elif ((fails)); then STAGE_STATE=fail
	else STAGE_STATE=ok; fi
}

restart_word() { case $1 in relogin) echo "log out and back in" ;; reboot) echo "reboot" ;; poweroff) echo "power off and on" ;; *) echo "nothing" ;; esac; }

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
		none) next="bash scripts/duo-setup.sh (guided), or stage '$s' alone: bash scripts/duo-stage.sh apply $s" ;;
		partial) next="stage '$s' is partly applied: bash scripts/duo-stage.sh apply $s" ;;
		pending)
			local k=${activate[$s]}; [[ $k == live ]] && k=${fallback[$s]}
			next="$(restart_word "$k") to activate stage '$s', then: bash scripts/duo-stage.sh verify $s" ;;
		fail) next="fix stage '$s' (see WARN/FAIL above), or undo it: bash scripts/duo-stage.sh undo $s" ;;
		esac
	done
	echo
	[[ -z $next && -z $only ]] && next="all stages pass. Optional final step: python3 scripts/power-config.py check (then apply) to match the saved power settings"
	echo "NEXT: ${next:-all checked stages pass. Test by hand (see docs/ux8407aa-stages.md for the manual checks of each stage).}"
	((bad == 0))
}

# cmd_apply STAGE: needs a valid sudo ticket or asks for the password itself
cmd_apply() {
	local s=$1 log m
	valid_stage "$s"
	((EUID != 0)) || die "run as your user; the script calls sudo itself"
	[[ $(board) == UX8407AA ]] || die "board is '$(board)', not UX8407AA"
	[[ -d /usr/lib/modules/$(uname -r)/build ]] || die "headers for $(uname -r) missing (install the matching *-headers package)"
	bash "$repo_root/scripts/setup-burakgon-fixed.sh" || die "Burakgon checkout setup failed"
	log=$repo_root/.local/trials/$(date -u +%Y%m%dT%H%M%SZ)-stage-$s
	mkdir -p -- "$log"
	cmd_verify "$s" >"$log/verify-before.txt" 2>&1
	run_hook before_apply "$s" "$log" || die "stage '$s' cannot be applied here (see above)"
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
	for m in ${mods[$s]}; do is_applied "$m" || { echo "FAIL  module $m is not recorded as applied"; return 1; }; done
	if [[ ${activate[$s]} == live ]]; then run_hook activate_live "$s"; fi
	echo "fingerprint $(stage_fingerprint "$s")" >"$log/fingerprint"
	case ${activate[$s]} in
	none) echo "NEXT: active now: bash scripts/duo-stage.sh verify $s" ;;
	live) echo "NEXT: bash scripts/duo-stage.sh verify $s (if it fails: $(restart_word "${fallback[$s]}"))" ;;
	*) echo "NEXT: $(restart_word "${activate[$s]}"), then: bash scripts/duo-stage.sh verify $s" ;;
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
	local k=${activate[$s]}; [[ $k == live ]] && k=${fallback[$s]}
	echo "NEXT: $(restart_word "$k") to finish; log: $log"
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
