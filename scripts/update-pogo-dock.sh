#!/usr/bin/env bash
# Upgrade an existing UX8407AA desktop module only. No DKMS or kernel reinstall.
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
[[ $EUID != 0 && $(</sys/class/dmi/id/board_name) == UX8407AA && ${XDG_SESSION_TYPE:-} == wayland ]] || { echo 'Run as the desktop user on a native UX8407AA Wayland session.' >&2; exit 2; }
base=/usr/lib/zenbook-duo
[[ -x $base/duo-rotate && -x $base/boot-dock ]] || { echo 'Existing desktop module required. On a fresh machine use the dock stage.' >&2; exit 2; }
bash scripts/setup-burakgon-fixed.sh
mkdir -p .local/trials
log=$(mktemp -d "$root/.local/trials/pogo-update-XXXXXXXX")
cp -p "$base/duo-rotate" "$base/boot-dock" "$log/"
[[ ! -f ~/.config/kwinoutputconfig.json ]] || cp -p ~/.config/kwinoutputconfig.json "$log/"
printf 'Previous service executable and boot helper saved in: %s\nUpdating desktop-kde-duo only. sudo may ask for your password.\n' "$log"
sudo .local/research/burakgon-fixed/duo apply desktop-kde-duo 2>&1 | tee "$log/apply.log"
cmp config/ux8407aa-pogo "$base/ux8407aa-pogo"
sudo systemctl restart zenbook-duo-boot-dock.service
systemctl --user restart zenbook-duo-rotate.service
systemctl --user is-active --quiet zenbook-duo-rotate.service
bash scripts/duo-setup.sh --mark dock pending "pogo-only detector installed; verify cable and pins"
printf 'Service restarted; no reboot required. Check lifted+cabled, lifted+unplugged and physically docked before marking the dock test passed.\n'
