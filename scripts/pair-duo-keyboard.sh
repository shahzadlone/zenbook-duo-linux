#!/usr/bin/env bash
# Pair the detached Zenbook Duo keyboard over Bluetooth. No sudo needed.
# Run this in YOUR terminal (the passkey must be visible to you live):
#   bash scripts/pair-duo-keyboard.sh
# Before starting: have a working input path (touchscreen, or a USB keyboard/mouse),
# because the keyboard is unusable while detached and unpaired.
set -uo pipefail
cat <<'EOF'
1. Take the keyboard off the laptop.
2. Press its Bluetooth key (F11) to enter pairing mode (the light should blink).
   Each pairing-mode entry gives the keyboard a NEW Bluetooth address.
3. Press Enter here (with the touchscreen or a USB keyboard) to start scanning.
EOF
read -r _
bluetoothctl power on >/dev/null
echo "Scanning for 25 s..."
bluetoothctl --timeout 25 scan le >/dev/null 2>&1
mapfile -t found < <(bluetoothctl devices | grep -iE 'zenbook|asus.*keyboard')
if ((${#found[@]} == 0)); then
    echo "No Duo keyboard found. Re-press F11 on the detached keyboard and run again."
    bluetoothctl devices
    exit 1
fi
mac=$(awk '{print $2}' <<<"${found[-1]}")
echo "Found: ${found[-1]}"
echo "Pairing $mac. If a passkey appears, TYPE IT ON THE DETACHED KEYBOARD and press Enter there."
{
    echo 'agent KeyboardDisplay'
    echo 'default-agent'
    echo "pair $mac"
    sleep 45
    echo "trust $mac"
    echo "connect $mac"
    sleep 6
    echo 'quit'
} | bluetoothctl
if bluetoothctl info "$mac" | grep -q 'Paired: yes'; then
    echo "Paired. Connected: $(bluetoothctl info "$mac" | awk '/Connected:/{print $2}')"
    echo "Test typing with the keyboard detached; re-docking switches it back to USB."
else
    echo "Pairing did not complete. Re-enter pairing mode (F11) and run again."
    exit 1
fi
