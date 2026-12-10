#!/usr/bin/env bash
# Guided setup for the ASUS Zenbook Duo UX8407AA: one command, one terminal.
#
#   bash scripts/duo-setup.sh            start or continue
#   bash scripts/duo-setup.sh --status   where it stands (read-only)
#   bash scripts/duo-setup.sh --retry S  try a failed or undone stage again
# Agent-guided mode (the agent drives, sudo steps open in a pane via agent-sudo.sh):
#   --next                    print the next step (same planner as the interactive run)
#   --mark S yes|failed [MSG] record the user's hands-on result for stage S
#   --mark power-settings     record that the saved power settings were handled
#   --install S...            install stages (sudo; meant for agent-sudo.sh)
#
# The features ("stages") come from stages/*.stage; see stages/README.md. The plan
# keeps restarts to a minimum: everything that works without a restart is installed
# and tested first; changes that might not need a restart are tried live and only
# get a restart if their checks fail; the remaining restart-bound stages share one
# restart (stages marked ALONE get their own). Every stage gets automatic checks,
# then short yes/no hands-on tests, and can be undone on the spot.
# After a restart the setup reopens by itself (herdr program resume and KDE autostart).
# Re-running is always safe: it only does what is missing, and offers new or updated stages.
# State and log: .local/setup/ (the agent reads setup.log; nothing needs to be pasted).
set -uo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=duo-stage.sh
source "$here/duo-stage.sh"
sdir=$repo_root/.local/setup
mkdir -p "$sdir"
log=$sdir/setup.log
statef=$sdir/state
autostart=${XDG_CONFIG_HOME:-$HOME/.config}/autostart/zenbook-duo-setup-resume.desktop
power_profile=default

# ---- look ---------------------------------------------------------------------------
if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
	B=$'\e[1m' D=$'\e[2m' I=$'\e[3m' G=$'\e[38;5;114m' Y=$'\e[38;5;221m' R=$'\e[38;5;203m' C=$'\e[38;5;117m' M=$'\e[38;5;183m' N=$'\e[0m'
else B="" D="" I="" G="" Y="" R="" C="" M="" N=""; fi
cols() { local c; c=$(tput cols 2>/dev/null || echo 80); ((c > 90)) && c=90; echo "$c"; }
logline() { printf '%s %s\n' "$(date '+%F %T')" "$*" | sed 's/\x1b\[[0-9;]*m//g' >>"$log"; }
say() { printf '  %s\n' "$*"; logline "$*"; }
note() { printf '  %s%s%s\n' "$D" "$*" "$N"; logline "$*"; }
ok() { printf '  %s✔%s %s\n' "$G" "$N" "$*"; logline "OK $*"; }
warn() { printf '  %s▲%s %s\n' "$Y" "$N" "$*"; logline "WARN $*"; }
bad() { printf '  %s✘%s %s\n' "$R" "$N" "$*"; logline "FAIL $*"; }
rule() { # rule "Title"
	local t=" $1 " w; w=$(cols)
	local n=$((w - ${#t} - 6)); ((n < 3)) && n=3
	printf '\n  %s──%s%s%s%s%s\n\n' "$M" "$N$B" "$t" "$N$M" "$(printf '─%.0s' $(seq 1 "$n"))" "$N"
	logline "== $1"
}
banner() {
	local w k; w=$(($(cols) - 4)); k=$(uname -r)
	local line; line=$(printf '─%.0s' $(seq 1 $((w - 2))))
	printf '\n  %s╭%s╮%s\n' "$M" "$line" "$N"
	printf '  %s│%s  %s◆ Zenbook Duo%s · Linux setup%*s%s│%s\n' "$M" "$N" "$B$C" "$N" $((w - 31)) "" "$M" "$N"
	local sub="UX8407AA · ${XDG_CURRENT_DESKTOP:-desktop} · kernel $k"
	printf '  %s│%s  %s%s%s%*s%s│%s\n' "$M" "$N" "$D" "$sub" "$N" $((w - 4 - ${#sub})) "" "$M" "$N"
	printf '  %s╰%s╯%s\n' "$M" "$line" "$N"
}
ask() { # ask "question" [y|n] -> 0 yes / 1 no
	local q=$1 d=${2:-y} a hint
	[[ $d == y ]] && hint="Y/n" || hint="y/N"
	while true; do
		printf '  %s?%s %s %s(%s)%s › ' "$C" "$N" "$q" "$D" "$hint" "$N"
		read -r a </dev/tty || a=$d
		a=${a,,}; [[ -z $a ]] && a=$d
		case $a in
		y | yes) logline "  ? $q -> yes"; return 0 ;;
		n | no) logline "  ? $q -> no"; return 1 ;;
		esac
	done
}
# test_ask "question": a hands-on test. Answer in the terminal (y/n/s) or by clicking the
# notification (no keyboard needed: the keyboard may be what is being tested). Time-
# limited (TEST_TIMEOUT s): no answer counts as "not tested yet", never as a failure.
# -> 0 yes, 1 no, 2 skipped/no answer
TEST_TIMEOUT=${TEST_TIMEOUT:-180}
test_ask() {
	local q=$1 a="" f="$sdir/.answer" np t0=$SECONDS
	rm -f "$f"
	(bash "$here/duo-ask.sh" "$q" "$TEST_TIMEOUT" >"$f.tmp" 2>/dev/null; mv -f "$f.tmp" "$f") & np=$!
	printf '  %s?%s %s %s(y/n, s = can\x27t test now; or click the notification)%s › ' "$C" "$N" "$q" "$D" "$N"
	while ((SECONDS - t0 < TEST_TIMEOUT)); do
		if [[ -s $f ]]; then a=$(<"$f"); echo "$a (clicked)"; break; fi
		if read -r -t 1 a </dev/tty; then
			a=${a,,}
			case $a in y | yes | "") a=yes; break ;; n | no) a=no; break ;; s | skip) a=skip; break ;; *) a=""; printf '    y, n or s › ' ;; esac
		fi
	done
	kill "$np" 2>/dev/null; pkill -f "duo-ask.sh $q" 2>/dev/null; rm -f "$f" "$f.tmp"
	[[ -z $a || $a == timeout ]] && { a=skip; echo; note "No answer in $((TEST_TIMEOUT / 60)) min: counted as not tested yet."; }
	logline "  ? $q -> $a"
	case $a in yes) return 0 ;; no) return 1 ;; *) return 2 ;; esac
}
spin() { # spin "label" cmd...: run quietly (output to the log) with a spinner
	local label=$1; shift
	local frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏' i=0 t0=$SECONDS last rc w; w=$(($(cols) - 12 - ${#label}))
	logline "run: $label"
	("$@") >>"$log" 2>&1 &
	local pid=$!
	if [[ -t 1 ]]; then
		while kill -0 "$pid" 2>/dev/null; do
			last=$(tail -n1 "$log" | sed 's/\x1b\[[0-9;]*m//g; s/[[:cntrl:]]//g' | cut -c1-$((w > 10 ? w : 10)))
			printf '\r\e[K  %s%s%s %s %s%s%s' "$C" "${frames:i++%${#frames}:1}" "$N" "$label" "$D" "$last" "$N"
			sleep 0.12
		done
		printf '\r\e[K'
	fi
	wait "$pid"; rc=$?
	if ((rc == 0)); then ok "$label ${D}($((SECONDS - t0)) s)${N}"; else bad "$label ${D}(exit $rc; see .local/setup/setup.log)${N}"; fi
	return "$rc"
}

# ---- state ----------------------------------------------------------------------------
get() { [[ -f $statef ]] && sed -n "s/^$1=//p" "$statef" | tail -1; }
put() { touch "$statef"; sed -i "/^$1=/d" "$statef"; [[ -n $2 ]] && echo "$1=$2" >>"$statef"; return 0; }
boot_id() { cat /proc/sys/kernel/random/boot_id; }
rank() { case $1 in relogin) echo 1 ;; reboot) echo 2 ;; poweroff) echo 3 ;; *) echo 0 ;; esac; }
max_kind() { local k best=none; for k in "$@"; do (($(rank "$k") > $(rank "$best"))) && best=$k; done; echo "$best"; }

# classify STAGE -> CLASS: done failed undone apply update pending ready waitdeps broken
classify() {
	local s=$1 fp
	CLASS=""
	stage_check "$s" >>"$log" 2>&1
	fp=$(stage_fingerprint "$s")
	if [[ $STAGE_STATE != none && -z $(get "fp_$s") ]]; then put "fp_$s" "$fp"; fi   # baseline (applied before this setup)
	if [[ $STAGE_STATE == ok && -n $(get "fp_$s") && $(get "fp_$s") != "$fp" ]]; then CLASS=update; return; fi
	case $(get "tested_$s") in
	yes) [[ $STAGE_STATE == ok ]] && { CLASS=done; return; } ;;
	failed) CLASS=failed; return ;;
	esac
	[[ $(get "undone_$s") == yes && $STAGE_STATE == none ]] && { CLASS=undone; return; }
	case $STAGE_STATE in
	none | partial) CLASS=apply ;;
	pending) CLASS=pending ;;
	fail) [[ $(get "live_failed_$s") == yes ]] && CLASS=pending || CLASS=broken ;;
	ok)
		local d; CLASS=ready
		for d in ${test_after[$s]}; do [[ $(get "tested_$d") == yes ]] || CLASS=waitdeps; done ;;
	esac
}
pending_kind() { local s=$1 k=${activate[$s]}; [[ $k == live || $k == none ]] && k=${fallback[$s]}; echo "$k"; }

overview() {
	local s icon label
	for s in "${stages[@]}"; do
		classify "$s"
		case $CLASS in
		done) icon="$G✔$N"; label="${D}works$N" ;;
		failed) icon="$R✘$N"; label="${R}needs a look$N" ;;
		undone) icon="$D↺$N"; label="${D}undone$N" ;;
		update) icon="$C↑$N"; label="${C}update available$N" ;;
		pending) icon="$Y◐$N"; label="${Y}active after the restart$N" ;;
		ready | waitdeps) icon="$C●$N"; label="${C}installed, to check$N" ;;
		broken) icon="$R✘$N"; label="${R}checks fail$N" ;;
		apply)
			icon="$D○$N"
			case ${activate[$s]} in
			none | live) label="${D}no restart$N" ;;
			relogin) label="${D}rides along with a restart$N" ;;
			*) [[ ${alone[$s]} == yes ]] && label="${D}own restart$N" || label="${D}shared restart$N" ;;
			esac ;;
		esac
		printf '   %s  %-34s %s\n' "$icon" "${title[$s]}" "$label"
	done
	printf '   %s  %-34s %s\n' "$( [[ $(get power_profile_done) == yes ]] && echo "$G✔$N" || echo "$D○$N")" "Your power settings" "${D}optional, at the end of Power$N"
	echo
}

# ---- resume after a restart --------------------------------------------------------------
# Program resume (OSC 7577, used by herdr): https://www.superlogical.com/rex/docs/build/program-resume
osc_resume() { # osc_resume argv... | osc_resume --clear
	[[ -n ${OSC7577_TOKEN:-} && -t 1 ]] || return 0
	local body a args=() mac
	if [[ $1 == --clear ]]; then body="pid=$$:time=$(date +%s):clear=1"
	else
		for a in "$@"; do args+=("$(printf '%s' "$a" | base64 -w0)"); done
		body="pid=$$:time=$(date +%s):argv=$(IFS=,; echo "${args[*]}"):cwd=$(printf '%s' "$repo_root" | base64 -w0)"
	fi
	mac=$(printf '%s:%s' "$body" "$OSC7577_TOKEN" | sha256sum | cut -d' ' -f1)
	printf '\e]7577;%s:mac=%s\e\\' "$body" "$mac"
}
install_resume() {
	local term="konsole --hold -e"
	command -v konsole >/dev/null || term="xterm -hold -e"
	mkdir -p "$(dirname "$autostart")"
	cat >"$autostart" <<EOF
[Desktop Entry]
Type=Application
Name=Zenbook Duo setup (continue)
Exec=$term bash "$here/duo-setup.sh" --resume
X-KDE-autostart-phase=2
EOF
	osc_resume bash "$here/duo-setup.sh" --resume
}
remove_resume() { rm -f "$autostart"; osc_resume --clear; }

# ---- sudo: one password per round --------------------------------------------------------
keepalive=""
sudo_start() {
	sudo -n true 2>/dev/null || note "Your password is needed once for this step."
	sudo -v || { bad "sudo failed"; exit 1; }
	( while sleep 50; do sudo -n -v 2>/dev/null || exit; done ) &
	keepalive=$!
}
sudo_stop() { [[ -n $keepalive ]] && kill "$keepalive" 2>/dev/null; keepalive=""; }
trap 'sudo_stop' EXIT
trap 'echo; note "Stopped. Run  bash scripts/duo-setup.sh  to continue where you left off."; exit 130' INT

# ---- steps used by stage hooks (stages/*.stage after_tested) -----------------------------
# Pairing comes after the dock guard (DUO-013): once paired, the keyboard can keep sending
# its keys over a stale Bluetooth link after docking, and then types nothing over USB.
# The guard drops that link whenever the keyboard docks.
guard_ok() { bash "$here/kbd-dock-guard.sh" status >/dev/null 2>&1; }
setup_pair_keyboard() {
	if ! guard_ok; then
		rule "Keyboard dock guard"
		say "First a safeguard: when the keyboard is docked, its Bluetooth link is dropped, so docked typing always works."
		sudo bash "$here/kbd-dock-guard.sh" install >>"$log" 2>&1 && ok "Dock guard installed" || { warn "Could not install the dock guard; pairing skipped (noted for the agent)"; return 0; }
	fi
	bluetoothctl devices Paired 2>/dev/null | grep -q 'Zenbook Duo Keyboard' && return 0
	rule "Bluetooth keyboard"
	say "So the keyboard also works when it is lifted off the laptop."
	ask "Pair it now? (about a minute)" y || return 0
	say "Take the keyboard ${B}off${N} the laptop and press ${B}F11${N} once."
	note "Type the displayed six-digit pairing code on the DETACHED Zenbook keyboard and press Enter there. Nothing appears while typing; this is not a sudo password."
	python3 "$here/auto-pair-duo-keyboard.py" --secure --name '^ASUS Zenbook Duo Keyboard$' --timeout 240 2>&1 | tee -a "$log" | sed "s/^/    $D/; s/\$/$N/"
	test_ask "Keyboard still OFF the laptop: type a few letters in any text field. Do they appear?"
	say "Now put the keyboard ${B}back on${N} the laptop and wait 5 seconds."
	test_ask "Keyboard docked: do letters typed on it appear? (Answer by clicking if not.)"
}
setup_power_settings() {
	[[ $(get power_profile_done) == yes ]] && return 0
	if python3 "$here/power-config.py" check "$power_profile" >>"$log" 2>&1; then put power_profile_done yes; return 0; fi
	rule "Your power settings"
	say "Your saved settings (profile '$power_profile'): what happens on charger, battery and low battery."
	echo
	python3 "$here/power-config.py" show "$power_profile" | sed "s/^/    /"
	echo
	if ask "Use these settings on this laptop?" y; then
		python3 "$here/power-config.py" apply "$power_profile" >>"$log" 2>&1 && ok "Power settings applied" || warn "Some settings could not be applied (see the log)"
	fi
	put power_profile_done yes
}

# ---- testing ---------------------------------------------------------------------------
undo_stage() {
	local s=$1
	sudo_start
	spin "Undoing ${title[$s]}" cmd_undo "$s"
	sudo_stop
	put "undone_$s" yes; put "fp_$s" ""; put "live_failed_$s" ""
	local k; k=$(pending_kind "$s")
	[[ $k != none ]] && note "Fully gone after the next $(restart_word "$k" | sed 's/power off and on/power-off/')."
}
# test_stage STAGE: automatic checks were done by classify (CLASS ready); now the user
test_stage() {
	local s=$1 q fail=0
	rule "${title[$s]}"
	note "${what[$s]}"
	ok "Automatic checks passed"
	local skipped=0 r
	while IFS= read -r q; do
		[[ -n $q ]] || continue
		test_ask "$q"; r=$?
		((r == 2)) && { skipped=1; continue; }
		if ((r == 1)); then
			fail=1
			local what_happened
			printf '    %sWhat happened instead? (one line, Enter to skip)%s › ' "$D" "$N"
			read -r what_happened </dev/tty || what_happened=""
			logline "  ! $s: $q -> no; user: ${what_happened:-(no details)}"
			put "report_$s" "${what_happened:-no details}"
		fi
	done <<<"${tests[$s]}"
	if ((skipped && !fail)); then
		note "Not fully tested yet; it is offered again next time (nothing was changed)."
		return 0
	fi
	if ((fail)); then
		warn "${title[$s]} is not working as expected. The details are logged for the agent."
		if ask "Undo it for now? (it can be retried later)" n; then undo_stage "$s"; fi
		put "tested_$s" failed
		return 1
	fi
	put "tested_$s" yes; put "fp_$s" "$(stage_fingerprint "$s")"; put "live_failed_$s" ""
	ok "${B}${title[$s]} works${N}"
	run_hook after_tested "$s"
}
# report automatic-check failures of an applied, active stage
report_broken() {
	local s=$1
	rule "${title[$s]}"
	bad "Automatic checks failed:"
	stage_check "$s" 2>&1 | grep -E 'WARN|FAIL' | sed "s/^ */    $D/; s/\$/$N/" | tee -a "$log"
	if ask "Undo ${title[$s]} for now? (it can be retried later)" n; then undo_stage "$s"; fi
	put "tested_$s" failed
}
declare -A asked_this_run=()   # a skipped test is not asked again in the same run
test_round() { # test everything testable, in order, until nothing changes
	local s progress=1
	while ((progress)); do
		progress=0
		for s in "${stages[@]}"; do
			classify "$s"
			case $CLASS in
			ready) [[ -n ${asked_this_run[$s]:-} ]] && continue; asked_this_run[$s]=1; test_stage "$s"; progress=1 ;;
			broken) report_broken "$s"; progress=1 ;;
			esac
		done
	done
}

# ---- installing and restarting ---------------------------------------------------------------
install_stages() { # install_stages STAGE...: one confirmation, one password
	local s
	sudo_start
	for s in "$@"; do
		if ! spin "Installing ${title[$s]}$([[ $s == dock ]] && echo " (builds a display driver, a few minutes)")" cmd_apply "$s"; then
			sudo_stop
			bad "${title[$s]} did not install cleanly, so nothing will restart."
			ask "Undo ${title[$s]}?" y && undo_stage "$s"
			note "Ask the agent to read .local/setup/setup.log."
			exit 1
		fi
		put "fp_$s" "$(stage_fingerprint "$s")"; put "undone_$s" ""; put "tested_$s" ""
	done
	sudo_stop
}
restart() { # restart KIND STAGE...: the stages' RESTART_NOTE lines are shown
	local kind=$1 s; shift
	put awaiting "$kind:$(boot_id):${XDG_SESSION_ID:-}"
	install_resume
	rule "Restart"
	case $kind in
	poweroff)
		say "Next: ${B}switch the laptop off, then on again${N} (a full power-off, not a restart)."
		say "  ${C}•${N} After you log in, this setup opens again and carries on." ;;
	reboot)
		say "Next: ${B}restart${N}. After you log in, this setup opens again and carries on." ;;
	relogin)
		say "Next: ${B}log out and back in${N}. This setup opens again and carries on." ;;
	esac
	for s in "$@"; do [[ -n ${restart_note[$s]} ]] && say "  ${C}•${N} ${restart_note[$s]}"; done
	echo
	local verb=Restart; [[ $kind == poweroff ]] && verb="Power off"; [[ $kind == relogin ]] && verb="Log out"
	if ask "$verb now?" y; then
		logline "$kind"; sudo_stop
		case $kind in
		poweroff) systemctl poweroff ;;
		reboot) systemctl reboot ;;
		relogin) qdbus6 org.kde.Shutdown /Shutdown logout ;;
		esac
	else
		note "Whenever you're ready. Leave this window open or close it; the setup continues after you log in."
	fi
	sleep infinity
}

# ---- agent-guided mode ---------------------------------------------------------------
# One machine-readable step, decided like the interactive run:
#   TEST S / BROKEN S / PAIR / POWER-SETTINGS / INSTALL S... THEN none|<restart kind>
#   RESTART kind S... / DONE
needs_pogo_update() { is_applied desktop-kde-duo && { [[ ! -x /usr/lib/zenbook-duo/ux8407aa-pogo ]] || ! grep -q ux8407aa-pogo /usr/lib/zenbook-duo/boot-dock; }; }
next_step() {
	if needs_pogo_update; then echo "POGO-UPDATE (desktop service only: bash scripts/update-pogo-dock.sh)"; return; fi
	local s now=() restart_set=() pend=() batch=() kinds=() d
	for s in "${stages[@]}"; do
		classify "$s"
		case $CLASS in
		ready)
			if [[ -z ${tests[$s]//[$'\n\t ']/} ]]; then   # nothing to ask: checks passed, so it is verified
				put "tested_$s" yes; put "fp_$s" "$(stage_fingerprint "$s")"; logline "auto: $s verified by checks"
				echo "VERIFIED $s (automatic checks passed; nothing to ask)"; continue
			fi
			echo "TEST $s"; echo "WHAT ${what[$s]}"; while IFS= read -r d; do [[ -n $d ]] && echo "ASK $d"; done <<<"${tests[$s]}"; return ;;
		broken) echo "BROKEN $s"; stage_check "$s" 2>&1 | grep -E 'WARN|FAIL'; return ;;
		esac
	done
	if [[ $(get tested_input) == yes ]] && ! guard_ok; then echo "GUARD (sudo: bash scripts/kbd-dock-guard.sh install; before pairing, DUO-013)"; return; fi
	if [[ $(get tested_input) == yes ]] && ! bluetoothctl devices Paired 2>/dev/null | grep -q 'Zenbook Duo Keyboard'; then echo "PAIR"; return; fi
	if [[ $(get tested_power) == yes && $(get power_profile_done) != yes ]] && ! python3 "$here/power-config.py" check "$power_profile" >/dev/null 2>&1; then
		echo "POWER-SETTINGS $power_profile"; return
	fi
	for s in "${stages[@]}"; do
		classify "$s"
		case $CLASS in
		apply | update) case ${activate[$s]} in none | live | relogin) now+=("$s") ;; *) restart_set+=("$s") ;; esac ;;
		pending) pend+=("$s") ;;
		esac
	done
	if ((${#now[@]})); then echo "INSTALL ${now[*]} THEN none"; for s in "${now[@]}"; do echo "WHAT $s: ${what[$s]}"; done; return; fi
	for s in "${restart_set[@]}"; do [[ ${alone[$s]} == yes ]] || batch+=("$s"); done
	# an ALONE stage only goes first when no other restart is already waiting
	((${#batch[@]} || ${#pend[@]})) || { ((${#restart_set[@]})) && batch=("${restart_set[0]}"); }
	if ((${#batch[@]})); then
		for s in "${batch[@]}" "${pend[@]}"; do kinds+=("$(pending_kind "$s")"); done
		echo "INSTALL ${batch[*]} THEN $(max_kind "${kinds[@]}")"
		for s in "${batch[@]}"; do echo "WHAT $s: ${what[$s]}"; done
		for s in "${batch[@]}" "${pend[@]}"; do [[ -n ${restart_note[$s]} ]] && echo "NOTE ${restart_note[$s]}"; done
		return
	fi
	if ((${#pend[@]})); then
		for s in "${pend[@]}"; do kinds+=("$(pending_kind "$s")"); done
		echo "RESTART $(max_kind "${kinds[@]}") ${pend[*]}"
		for s in "${pend[@]}"; do [[ -n ${restart_note[$s]} ]] && echo "NOTE ${restart_note[$s]}"; done
		return
	fi
	echo "DONE"
	for s in "${stages[@]}"; do [[ $(get "tested_$s") == failed ]] && echo "FAILED $s: $(get "report_$s")"; done
	return 0
}
mark() { # mark S yes|failed [MSG]
	local s=$1 r=${2:-}
	if [[ $s == power-settings ]]; then put power_profile_done yes; echo "recorded: power settings handled"; return; fi
	valid_stage "$s"
	case $r in
	yes) put "tested_$s" yes; put "fp_$s" "$(stage_fingerprint "$s")"; put "live_failed_$s" ""; put "report_$s" "" ;;
	pending) put "tested_$s" ""; put "report_$s" "${3:-needs hands-on verification}" ;;
	failed) put "tested_$s" failed; put "report_$s" "${3:-no details}" ;;
	*) die "usage: --mark STAGE yes|failed|pending [MESSAGE]" ;;
	esac
	logline "agent: marked $s $r ${3:-}"
	echo "recorded: $s $r"
}
install_cli() { # install S...: as the user, with sudo (run through agent-sudo.sh)
	local s
	for s in "$@"; do valid_stage "$s"; done
	sudo -v || exit 1
	( while sleep 50; do sudo -n -v 2>/dev/null || exit; done ) & keepalive=$!
	for s in "$@"; do
		echo; echo "━━ Installing ${title[$s]} ($s)"
		if ! cmd_apply "$s"; then sudo_stop; echo "FAILED: $s"; exit 1; fi
		put "fp_$s" "$(stage_fingerprint "$s")"; put "undone_$s" ""; put "tested_$s" ""
		if [[ ${activate[$s]} == live ]]; then
			classify "$s"; [[ $CLASS == pending || $CLASS == broken ]] && { put "live_failed_$s" yes; echo "note: $s did not come up live; it comes up with the next restart"; }
		fi
	done
	sudo_stop
	logline "agent: installed $*"
	echo; echo "INSTALLED: $*"
}

status() {
	banner
	overview
	local a; a=$(get awaiting)
	[[ -n $a ]] && note "Waiting for: $(restart_word "${a%%:*}")."
	note "Log: .local/setup/setup.log · State: .local/setup/state"
}

main() {
	((EUID != 0)) || die "run as your user (not with sudo); it asks for the password when needed"
	[[ $(board) == UX8407AA ]] || die "this setup is for the UX8407AA; board is '$(board)' (see docs/new-system-quickstart.md)"
	[[ ${1:-} == --status ]] && { status; exit 0; }
	[[ ${1:-} == --next ]] && { next_step; exit 0; }
	[[ ${1:-} == --mark ]] && { mark "${@:2}"; exit 0; }
	if [[ ${1:-} == --install ]]; then
		exec 9>"$sdir/lock"; flock -n 9 || die "the interactive setup is running; close it first"
		install_cli "${@:2}"; exit 0
	fi
	if [[ ${1:-} == --retry ]]; then
		valid_stage "${2:-}"
		put "tested_$2" ""; put "undone_$2" ""; put "live_failed_$2" ""
		set -- --resume
	fi
	exec 9>"$sdir/lock"
	flock -n 9 || { echo "The setup is already open in another window; continue there. You can close this one."; exit 0; }
	logline "start ${*:-} kernel $(uname -r) boot $(boot_id)"
	banner
	local a; a=$(get awaiting)
	if [[ -n $a ]]; then
		IFS=: read -r akind aboot asess <<<"$a"
		if [[ $aboot != "$(boot_id)" || ($akind == relogin && $asess != "${XDG_SESSION_ID:-}") ]]; then
			ok "Welcome back. Carrying on after the $(restart_word "$akind" | sed 's/power off and on/power-off/; s/log out and back in/new login/')."
			put awaiting ""; remove_resume
		fi
	fi
	[[ ${XDG_SESSION_TYPE:-} == wayland ]] || warn "Run this inside the KDE desktop (Wayland session)."
	spin "Preparing the reviewed patch set" ${DUO_SETUP_PREP:-bash "$here/setup-burakgon-fixed.sh"} || exit 1
	echo; overview
	if needs_pogo_update; then
		ask "Update the dock detector so a side USB cable leaves the lower screen on? This asks for sudo and restarts only the display service." y || return 0
		bash "$here/update-pogo-dock.sh" || return 1
		put tested_dock ""
	fi

	local s round=0
	while true; do
		round=$((round + 1)); ((round > 20)) && { bad "Too many rounds; ask the agent."; exit 1; }
		test_round

		# 1. everything that needs no restart (or might not): install now
		local now=() restart_set=() pend=() kinds=()
		for s in "${stages[@]}"; do
			classify "$s"
			case $CLASS in
			apply | update)
				case ${activate[$s]} in
				none | live | relogin) now+=("$s") ;;
				*) restart_set+=("$s") ;;
				esac ;;
			pending) pend+=("$s") ;;
			esac
		done
		if ((${#now[@]})); then
			rule "No restart needed"
			for s in "${now[@]}"; do say "${C}•${N} ${B}${title[$s]}${N}  ${D}${what[$s]}${N}"; done
			echo
			ask "Install these now?" y || { note "Stopped. Run  bash scripts/duo-setup.sh  to continue."; exit 0; }
			install_stages "${now[@]}"
			for s in "${now[@]}"; do
				[[ ${activate[$s]} == live ]] || continue
				classify "$s"
				if [[ $CLASS == pending || $CLASS == broken ]]; then
					put "live_failed_$s" yes
					note "${title[$s]} did not come up without a restart; it will come up with the next one."
				elif [[ $CLASS == waitdeps ]]; then
					ok "${title[$s]}: automatic checks passed; tried by hand after $(for d in ${test_after[$s]}; do printf '%s ' "${title[$d]}"; done)"
				fi
			done
			continue   # test what is now active, then plan again
		fi

		# 2. one restart for the restart-bound stages (ALONE stages each get their own)
		local batch=()
		for s in "${restart_set[@]}"; do [[ ${alone[$s]} == yes ]] || batch+=("$s"); done
		((${#batch[@]} || ${#pend[@]})) || { ((${#restart_set[@]})) && batch=("${restart_set[0]}"); }
		if [[ -n $(get awaiting) && ${#pend[@]} -gt 0 ]]; then
			restart "$(get awaiting | cut -d: -f1)" "${pend[@]}"   # asked before and not done yet
		fi
		if ((${#batch[@]})); then
			rule "Needs a restart"
			for s in "${batch[@]}"; do say "${C}•${N} ${B}${title[$s]}${N}  ${D}${what[$s]}${N}"; done
			for s in "${pend[@]}"; do say "${C}•${N} ${title[$s]}  ${D}(installed; becomes active with this restart)${N}"; done
			echo
			note "A snapshot is taken first. If anything goes wrong, each part can be undone, and the boot menu"
			note "offers the previous kernel and snapshots."
			ask "Install now and restart?" y || { note "Stopped. Run  bash scripts/duo-setup.sh  to continue."; exit 0; }
			install_stages "${batch[@]}"
			for s in "${batch[@]}" "${pend[@]}"; do kinds+=("$(pending_kind "$s")"); done
			restart "$(max_kind "${kinds[@]}")" "${batch[@]}" "${pend[@]}"
		fi
		if ((${#pend[@]})); then
			for s in "${pend[@]}"; do kinds+=("$(pending_kind "$s")"); done
			restart "$(max_kind "${kinds[@]}")" "${pend[@]}"
		fi
		break
	done

	remove_resume
	rule "All done"
	overview
	local failed=()
	for s in "${stages[@]}"; do [[ $(get "tested_$s") == failed ]] && failed+=("${title[$s]}"); done
	if ((${#failed[@]})); then
		warn "Needs a look by the agent: ${failed[*]}. Everything else works."
		note "To try one again later:  bash scripts/duo-setup.sh --retry <stage>  ($(for s in "${stages[@]}"; do [[ $(get "tested_$s") == failed ]] && printf '%s ' "$s"; done))"
	else
		ok "${B}Everything works.${N}"
	fi
	note "Run  bash scripts/duo-setup.sh  again any time, e.g. after a kernel update or when new"
	note "improvements arrive: it only does what is missing."
	logline "finished"
}

[[ ${BASH_SOURCE[0]} == "$0" ]] && main "$@"
