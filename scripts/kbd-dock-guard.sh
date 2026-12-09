#!/usr/bin/env bash
# Install, remove or check the keyboard dock guard (DUO-013): when the Duo keyboard is
# docked (USB), its Bluetooth link is dropped so its keys come over USB.
#   bash scripts/kbd-dock-guard.sh status          (user)
#   sudo bash scripts/kbd-dock-guard.sh install|remove
#   sudo bash scripts/kbd-dock-guard.sh bt-detached on|off   (default off, DUO-013)
set -euo pipefail
src=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../config/keyboard-dock-guard" && pwd)
bin=/usr/local/lib/zenbook-duo-linux/zenbook-duo-kbd-dock
unit=/etc/systemd/system/zenbook-duo-kbd-dock.service
unit2=/etc/systemd/system/zenbook-duo-kbd-undock.service
rule=/etc/udev/rules.d/62-zenbook-duo-kbd-dock.rules
case ${1:-status} in
install)
	install -Dm755 "$src/zenbook-duo-kbd-dock" "$bin"
	install -Dm644 "$src/zenbook-duo-kbd-dock.service" "$unit"
	install -Dm644 "$src/zenbook-duo-kbd-undock.service" "$unit2"
	install -Dm644 "$src/62-zenbook-duo-kbd-dock.rules" "$rule"
	systemctl daemon-reload; udevadm control --reload
	echo "installed: $bin, $unit, $rule" ;;
remove)
	rm -f "$bin" "$unit" "$unit2" "$rule"; rmdir --ignore-fail-on-non-empty "$(dirname "$bin")" 2>/dev/null || true
	systemctl daemon-reload; udevadm control --reload
	echo "removed" ;;
bt-detached)
	f=/etc/zenbook-duo-linux/kbd-bluetooth-detached
	case ${2:-} in on) install -Dm644 /dev/null "$f"; echo "detached Bluetooth: on" ;; off) rm -f "$f"; echo "detached Bluetooth: off (stays blocked)" ;; *) echo "usage: bt-detached on|off" >&2; exit 2 ;; esac ;;
status)
	ok=1
	for f in "$bin" "$unit" "$unit2" "$rule"; do [[ -e $f ]] && echo "PASS  $f" || { echo "FAIL  $f missing"; ok=0; }; done
	for f in zenbook-duo-kbd-dock zenbook-duo-kbd-dock.service zenbook-duo-kbd-undock.service 62-zenbook-duo-kbd-dock.rules; do
		t=$bin; [[ $f == *dock.service ]] && t=$unit; [[ $f == *undock.service ]] && t=$unit2; [[ $f == *.rules ]] && t=$rule
		[[ -e $t ]] && ! cmp -s "$src/$f" "$t" && { echo "WARN  $t differs from the repository copy (re-run install)"; ok=0; }
	done
	[[ -e /etc/zenbook-duo-linux/kbd-bluetooth-detached ]] && echo "INFO  detached Bluetooth: on" || echo "INFO  detached Bluetooth: off (Bluetooth stays blocked, DUO-013)"
	journalctl -u zenbook-duo-kbd-dock -u zenbook-duo-kbd-undock --no-pager -n 3 -o cat 2>/dev/null | sed 's/^/      last: /'
	((ok)) ;;
*) echo "usage: kbd-dock-guard.sh status|install|remove" >&2; exit 2 ;;
esac
