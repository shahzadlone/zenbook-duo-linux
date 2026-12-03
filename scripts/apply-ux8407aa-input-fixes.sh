#!/usr/bin/env bash
# Apply the two UX8407AA input fixes via the reviewed, SRC-001-fixed Burakgon tool:
#   touchscreen-hid    top touchscreen on i2c_hid_acpi instead of the crashing
#                      raydium_i2c_ts driver, plus 180-degree touch calibration
#   keyboard-hid-asus  DKMS hid-asus with Duo USB (0x1cd7) and Bluetooth (0x1cd8)
#                      IDs: backlight, Fn keys, battery-report filtering
# Run from the laptop's desktop session as your user: bash scripts/apply-ux8407aa-input-fixes.sh
# It asks for sudo once. The duo tool creates a snapper snapshot before applying.
# Undo: sudo .local/research/burakgon-fixed/duo revert touchscreen-hid keyboard-hid-asus; reboot.
set -euo pipefail
if ((EUID == 0)); then echo 'Run as your user; the script calls sudo itself.' >&2; exit 2; fi
board=$(cat /sys/class/dmi/id/board_name 2>/dev/null || true)
if [[ $board != UX8407AA ]]; then
    echo "Refusing: board is '${board:-unknown}', these fixes target UX8407AA." >&2
    exit 2
fi
krel=$(uname -r)
if [[ ! $krel =~ ^7\.3\. ]]; then
    echo "Note: kernel $krel. keyboard-hid-asus sources cover 7.2.x/7.3.x only; DKMS will skip other series." >&2
fi
if [[ ! -d /usr/lib/modules/$krel/build ]]; then
    echo "Refusing: headers for running kernel $krel are missing (install the matching *-headers package)." >&2
    exit 2
fi

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
bash "$repo_root/scripts/setup-burakgon-fixed.sh"
tool=$repo_root/.local/research/burakgon-fixed
log_dir=$repo_root/.local/trials/$(date -u +%Y%m%dT%H%M%SZ)-input-fixes
mkdir -p -- "$log_dir"

{
    echo "== before =="
    uname -r
    readlink /sys/bus/i2c/devices/i2c-RAYD0001:00/driver || echo 'RAYD0001: no driver'
    modinfo -n hid_asus || true
} >"$log_dir/before.txt" 2>&1

sudo -v
sudo "$tool/duo" apply touchscreen-hid keyboard-hid-asus 2>&1 | tee "$log_dir/apply.txt"

{
    echo "== after =="
    sudo dkms status 2>&1 || true
    echo "hid_asus module path: $(modinfo -n hid_asus 2>&1)"
    echo "modprobe.d: $(cat /etc/modprobe.d/zenbook-duo-touchscreen.conf 2>&1 | tail -2 | tr '\n' ' ')"
    echo "udev rule: $(ls /etc/udev/rules.d/61-zenbook-duo-touchscreen.rules 2>&1)"
    sudo "$tool/duo" status touchscreen-hid keyboard-hid-asus 2>&1 || true
} 2>&1 | tee "$log_dir/after.txt"

cat <<EOF

Logs: $log_dir
Expected now: dkms shows zenbook-duo-hid-asus/1.6 installed for $krel and the
hid_asus path ends in updates/dkms. touchscreen-hid reports "reboot pending".
NEXT: reboot, then run: bash scripts/verify-ux8407aa-input-fixes.sh
EOF
