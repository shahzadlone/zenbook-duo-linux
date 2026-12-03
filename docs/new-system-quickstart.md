# New UX8407AA system quickstart (touch, keyboard)

Use this on a freshly installed ASUS Zenbook Duo **UX8407AA** running Linux 7.2.x or 7.3.x (validated route: CachyOS + KDE Wayland). For other models, create a new machine profile first; do not force these fixes.

## Symptoms these fixes address

| Symptom | Cause | Fix |
|---|---|---|
| Top touchscreen dead, or dies after minutes; kernel log shows `raydium_i2c_irq` Oops and `irq 108: nobody cared` | `raydium_i2c_ts` claims RAYD0001, which uses HID-over-I2C | `touchscreen-hid` (blacklist plus 180° calibration) |
| Touches on the top screen land mirrored | The top panel is mounted 180°; its digitizer is not | Same udev calibration rule |
| Top screen shows upside down | Hardware mounting | Rotate eDP-1 180° in display settings. This is correct, not a defect |
| Keyboard works docked but not detached | Bluetooth never paired | `scripts/pair-duo-keyboard.sh` |
| Keyboard backlight or Fn keys do nothing | Duo IDs 0x1cd7/0x1cd8 are missing from mainline `hid-asus` | `keyboard-hid-asus` DKMS |

## Procedure

1. Identify the machine: `cat /sys/class/dmi/id/board_name` must print `UX8407AA`. Check `uname -r` and check that `/usr/lib/modules/$(uname -r)/build` exists; if not, install the matching headers package.
2. Confirm the touch diagnosis without changing anything:
   - `readlink /sys/bus/i2c/devices/i2c-RAYD0001:00/driver`: `raydium_ts` means the fix is needed.
   - `bash scripts/verify-ux8407aa-input-fixes.sh` prints the current failures.
3. Apply: `bash scripts/apply-ux8407aa-input-fixes.sh`. The user must run this in their own terminal because it needs sudo. It prepares the SRC-001-fixed Burakgon checkout, applies only `touchscreen-hid` and `keyboard-hid-asus`, and takes a snapper snapshot first.
4. Reboot, then run `bash scripts/verify-ux8407aa-input-fixes.sh`. All checks except pairing should pass. Test the top screen, bottom screen and pen by hand.
5. Pair the keyboard: run `bash scripts/pair-duo-keyboard.sh` in the user's terminal. Touch must already work, or a USB keyboard or mouse must be connected. Detach the keyboard and press F11 (pairing mode). If a passkey appears, type it on the detached keyboard. The keyboard gets a new address every time it enters pairing mode.
6. Record the results in a trial, then update `state.json`, the open issues and the handoff.

Rollback: `sudo .local/research/burakgon-fixed/duo revert touchscreen-hid keyboard-hid-asus`, then reboot. Alternatively, boot the pre-apply snapper snapshot or the LTS kernel from the boot menu.

## Pitfalls learned (2026-11/12)

- Do not treat the raydium Oops as a one-time glitch because a reboot recovers touch. It recurs within an hour. The wrong driver is the cause.
- Never run `duo apply --recommended`. Use the SRC-001-fixed checkout; the pristine upstream revert can delete pre-existing files.
- Kernel 7.4+: the `keyboard-hid-asus` DKMS sources cover only 7.2/7.3 (`BUILD_EXCLUSIVE_KERNEL`), so check upstream for a newer source first. `touchscreen-hid` works on any kernel.
- CachyOS kernels are built with clang. Out-of-tree builds need `LLVM=1`; the module's `dkms.conf` detects this.
- Agent environment notes:
  - The agent usually has no sudo, so package root steps as `bash scripts/...` for the user.
  - The user's shell is fish, so wrap Bash syntax in a script.
  - `/tmp` may not persist between agent tool calls, so use `.local/`.
  - The user may not be able to paste terminal output into chat; scripts should write logs under `.local/` that the agent can read.
- Script bug class: with `set -o pipefail`, `cmd | grep -q` can report false negatives, because grep exits early and the writer gets SIGPIPE. Capture the output into a variable first.
- Pairing must be interactive, because the passkey appears live. Do not run it from an agent tool call.
