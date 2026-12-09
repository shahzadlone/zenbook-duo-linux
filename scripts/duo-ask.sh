#!/usr/bin/env bash
# Ask the user a yes/no question as a KDE notification with buttons, so it can be
# answered with the touchpad, a mouse or touch: no keyboard needed (the keyboard may be
# the thing under test). Time-limited: nobody gets stuck.
#
#   bash scripts/duo-ask.sh "Question?" [SECONDS]      (default 180)
# Prints one of: yes | no | skip | timeout    Exit: 0 yes, 1 no, 2 skip, 3 timeout
set -uo pipefail
q=$1 secs=${2:-180}
a=$(timeout "$((secs + 5))" notify-send --app-name="Zenbook Duo setup" --icon=input-keyboard \
	--urgency=critical --expire-time="$((secs * 1000))" \
	-A yes=Yes -A no=No -A skip="Can't test now" \
	"Zenbook Duo setup: quick check" "$q" 2>/dev/null)
case $a in
yes) echo yes; exit 0 ;;
no) echo no; exit 1 ;;
skip) echo skip; exit 2 ;;
*) echo timeout; exit 3 ;;
esac
