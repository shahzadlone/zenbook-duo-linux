#!/usr/bin/env bash
# Read-only post-reboot verification of the UX8407AA input fixes. No sudo needed.
set -uo pipefail
pass=0 fail=0
ok() { printf 'PASS  %s\n' "$*"; pass=$((pass + 1)); }
bad() { printf 'FAIL  %s\n' "$*"; fail=$((fail + 1)); }

board=$(cat /sys/class/dmi/id/board_name 2>/dev/null)
echo "board ${board:-unknown}, kernel $(uname -r), boot $(cat /proc/sys/kernel/random/boot_id)"
if [[ $board != UX8407AA ]]; then
    echo "STOP: these checks and fixes are for UX8407AA. See 'Adapting to another ASUS laptop' in docs/new-system-quickstart.md."
    exit 2
fi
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
warn() { printf 'WARN  %s\n' "$*"; }
docked=0; lsusb -d 0b05:1cd7 >/dev/null 2>&1 && docked=1
kbd=0
for d in /sys/bus/hid/devices/0003:0B05:1CD7.* /sys/bus/hid/devices/0005:0B05:1CD8.*; do
    [[ -e $d ]] || continue
    [[ $(basename "$(readlink "$d/driver" 2>/dev/null)") == asus ]] && kbd=$((kbd + 1))
done
zeroid=0
for d in /sys/bus/hid/devices/0005:0000:0000.*; do
    [[ -e $d/uevent ]] && grep -q 'HID_NAME=ASUS Zenbook Duo Keyboard' "$d/uevent" && zeroid=1
done
if ((kbd > 0)); then
    ok "keyboard ($( ((docked)) && echo docked/USB || echo Bluetooth)) bound to asus driver ($kbd interfaces)"
elif ((docked)); then
    bad "keyboard docked but no USB interface bound to asus"
elif ((zeroid)); then
    warn "detached keyboard types via hid-generic; backlight/Fn keys unavailable over Bluetooth (known issue DUO-013: PnP ID read as 0000:0000)"
else
    warn "keyboard neither docked nor connected over Bluetooth: cannot check the asus driver binding"
fi
[[ -e /sys/class/leds/asus::kbd_backlight/brightness ]] && ok "asus::kbd_backlight LED present" \
    || bad "asus::kbd_backlight LED missing"

if bluetoothctl devices Paired 2>/dev/null | grep -qi 'zenbook\|asus.*keyboard'; then
    ok "Duo keyboard paired over Bluetooth"
else
    bad "Duo keyboard not paired over Bluetooth (run: bash scripts/pair-duo-keyboard.sh)"
fi
printf '\n%d passed, %d failed\n' "$pass" "$fail"

# Tell the user the single next step.
installed=0
[[ -f /etc/modprobe.d/zenbook-duo-touchscreen.conf && -d /usr/src/zenbook-duo-hid-asus-1.6 ]] && installed=1
paired=0
bluetoothctl devices Paired 2>/dev/null | grep -q 'Zenbook Duo Keyboard' && paired=1
if [[ $drv != i2c_hid_acpi || $mod != */updates/dkms/* ]]; then
    if ((installed)); then
        echo "NEXT: fixes are installed but not active yet -> reboot, then run this check again."
    else
        echo "NEXT: install the fixes -> bash scripts/apply-ux8407aa-input-fixes.sh (asks for sudo), then reboot."
    fi
elif ((!paired)); then
    echo "NEXT: pair the keyboard -> bash scripts/pair-duo-keyboard.sh"
    echo "      then detach the keyboard and press F11 once. No code needs to be typed."
else
    echo "NEXT: all automatic checks pass. Test by hand: touch the top screen (lands under"
    echo "      the finger?), bottom screen, pen, backlight key, typing with keyboard detached."
fi
((fail == 0))
