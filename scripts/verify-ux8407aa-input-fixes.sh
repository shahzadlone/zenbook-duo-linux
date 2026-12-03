#!/usr/bin/env bash
# Read-only post-reboot verification of the UX8407AA input fixes. No sudo needed.
set -uo pipefail
pass=0 fail=0
ok() { printf 'PASS  %s\n' "$*"; pass=$((pass + 1)); }
bad() { printf 'FAIL  %s\n' "$*"; fail=$((fail + 1)); }

echo "kernel $(uname -r), boot $(cat /proc/sys/kernel/random/boot_id)"
drv=$(basename "$(readlink /sys/bus/i2c/devices/i2c-RAYD0001:00/driver 2>/dev/null)" 2>/dev/null)
[[ $drv == i2c_hid_acpi ]] && ok "RAYD0001 top touchscreen bound to i2c_hid_acpi" \
    || bad "RAYD0001 driver is '${drv:-none}' (want i2c_hid_acpi)"
if lsmod | grep -q '^raydium_i2c_ts'; then bad "raydium_i2c_ts still loaded"; else ok "raydium_i2c_ts not loaded"; fi

nodes=0 cal=0
for e in /sys/class/input/event*; do
    [[ $(cat "$e/device/name" 2>/dev/null) == "RAYD0001:00 2386:8C05"* ]] || continue
    nodes=$((nodes + 1))
    udevadm info -q property "$e" 2>/dev/null | grep -qx 'LIBINPUT_CALIBRATION_MATRIX=-1 0 1 0 -1 1' && cal=$((cal + 1))
done
((nodes > 0)) && ok "top touch input nodes present ($nodes)" || bad "no 'RAYD0001:00 2386:8C05' input nodes"
((nodes > 0 && cal == nodes)) && ok "180-degree calibration on all top touch/pen nodes" \
    || bad "calibration on $cal of $nodes top touch nodes"

klog=$(journalctl -b 0 -k --no-pager 2>/dev/null)
if [[ $klog == *raydium_i2c_irq* ]]; then
    bad "raydium_i2c_irq crash present in this boot"
else
    ok "no raydium_i2c_irq crash in this boot's kernel log"
fi

mod=$(modinfo -n hid_asus 2>/dev/null)
[[ $mod == */updates/dkms/* ]] && ok "hid_asus from DKMS ($mod)" || bad "hid_asus path '$mod' (want updates/dkms)"
kbd=0
for d in /sys/bus/hid/devices/0003:0B05:1CD7.* /sys/bus/hid/devices/0005:0B05:1CD8.*; do
    [[ -e $d ]] || continue
    [[ $(basename "$(readlink "$d/driver" 2>/dev/null)") == asus ]] && kbd=$((kbd + 1))
done
((kbd > 0)) && ok "keyboard control interface bound to asus driver ($kbd)" \
    || bad "no Duo keyboard interface bound to asus (dock the keyboard or pair Bluetooth)"
[[ -e /sys/class/leds/asus::kbd_backlight/brightness ]] && ok "asus::kbd_backlight LED present" \
    || bad "asus::kbd_backlight LED missing"

if bluetoothctl devices Paired 2>/dev/null | grep -qi 'zenbook\|asus.*keyboard'; then
    ok "Duo keyboard paired over Bluetooth"
else
    bad "Duo keyboard not paired over Bluetooth (run: bash scripts/pair-duo-keyboard.sh)"
fi
printf '\n%d passed, %d failed\n' "$pass" "$fail"
echo "Manual checks: touch the top screen (lands under finger?), bottom screen, pen;"
echo "keyboard backlight key; detached typing after pairing."
((fail == 0))
