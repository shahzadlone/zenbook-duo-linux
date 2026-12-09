#!/usr/bin/env bash
# Undo the UX8407AA input fixes so the setup can be repeated from scratch.
#   bash scripts/undo-ux8407aa-input-fixes.sh                  unpair + revert modules (sudo)
#   bash scripts/undo-ux8407aa-input-fixes.sh --bluetooth-only unpair only (no sudo)
# After a module revert, reboot: the old raydium_i2c_ts driver returns and the
# top touchscreen breaks again (that is the expected pre-fix state).
set -euo pipefail
if ((EUID == 0)); then echo 'Run as your user; the script calls sudo itself.' >&2; exit 2; fi
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

mapfile -t kbds < <(bluetoothctl devices | awk '/Zenbook Duo Keyboard/ {print $2}')
for mac in "${kbds[@]}"; do
    bluetoothctl remove "$mac" >/dev/null && echo "Unpaired Duo keyboard $mac"
done
((${#kbds[@]})) || echo "No Duo keyboard pairing found."
[[ ${1:-} == --bluetooth-only ]] && exit 0

tool=$repo_root/.local/research/burakgon-fixed/duo
[[ -x $tool ]] || bash "$repo_root/scripts/setup-burakgon-fixed.sh"
log=$repo_root/.local/trials/$(date -u +%Y%m%dT%H%M%SZ)-input-fixes-undo.txt
mkdir -p -- "$(dirname -- "$log")"
sudo "$tool" revert touchscreen-hid keyboard-hid-asus 2>&1 | tee "$log"
cat <<EOF

Log: $log
Left installed on purpose: the dkms package (harmless; remove with: sudo pacman -Rns dkms).
NEXT: reboot. Then 'bash scripts/verify-ux8407aa-input-fixes.sh' should show the
pre-fix failures, and the setup can be repeated from docs/new-system-quickstart.md.
EOF
