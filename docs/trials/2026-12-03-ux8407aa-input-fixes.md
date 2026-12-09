# Trial: UX8407AA touch and keyboard fixes (touchscreen-hid + keyboard-hid-asus)

- Machine: ux8407aa-2026 (DMI board UX8407AA, BIOS 305), CachyOS, KDE Wayland
- Kernel: 7.3.6-3-cachyos (headers installed), LTS 6.18.65-1 fallback
- Source: Burakgon `zenbook-duo-2026-linux` at `8030783aac5273da5f2aa0da217a6bc408ee0533` plus local SRC-001 fix (`evidence/research/burakgon-rollback-fix.patch`)
- State: **applied; touch and keyboard validated by verifier and user (2026-12-09); Bluetooth extras open (DUO-013)**

## Problem (observed)

- 2026-12-03 06:56 boot: `raydium_ts` bound `i2c-RAYD0001:00` (top touchscreen) as "Raydium Touchscreen".
- 07:35:44, about 39 minutes later: `Oops ... NULL pointer dereference 0x10e`, `RIP raydium_i2c_irq+0x138`, `irq 108: nobody cared`, IRQ disabled. This is identical to the 2026-11-21 Oops on 7.3.3, so it recurs and a reboot only recovers touch temporarily.
- The user reports that touch is still not really working after the reboot and that the detached keyboard still does not work.
- `bluetoothctl devices` is empty, so the keyboard has never been paired.

## Root cause (source-verified)

The upstream `touchscreen-hid` README documents that RAYD0001 (`_CID PNP0C50`) uses HID-over-I2C. `raydium_i2c_ts` claims it by `_HID`, misparses its reports and crashes in `raydium_i2c_irq`. The bottom panel's RAYD0002 already binds `i2c_hid_acpi` and `hid-multitouch` correctly. The earlier "single firmware glitch" inference is superseded.

## Change

`bash scripts/apply-ux8407aa-input-fixes.sh` does the following:
1. It checks that the DMI board is UX8407AA and that headers exist for the running kernel.
2. It prepares the SRC-001-fixed checkout (`scripts/setup-burakgon-fixed.sh`) and runs the 13-scenario rollback matrix.
3. It runs `sudo duo apply touchscreen-hid keyboard-hid-asus`, which first creates a snapper snapshot.
4. Changes made by `touchscreen-hid`:
   - `/etc/modprobe.d/zenbook-duo-touchscreen.conf`: `blacklist raydium_i2c_ts` and `install raydium_i2c_ts /bin/false`.
   - `/etc/udev/rules.d/61-zenbook-duo-touchscreen.rules`: libinput calibration `-1 0 1 0 -1 1` for `RAYD0001:00 2386:8C05*`.
5. Changes made by `keyboard-hid-asus`: it installs `dkms`, then builds and installs DKMS `zenbook-duo-hid-asus/1.6` to `/updates/dkms` and rebinds the keyboard.
6. Logs are written to `.local/trials/<UTC>-input-fixes/`.

A pre-check run by the agent built `src/7.3/hid-asus.c` against the 7.3.6-3 headers with `LLVM=1`. The build was clean, vermagic was `7.3.6-3-cachyos`, and the aliases `b0003...1CD7` and `b0005...1CD8` were present. That test build was deleted afterwards.

## Verification

After a reboot, run `bash scripts/verify-ux8407aa-input-fixes.sh` (read-only). It checks:
- RAYD0001 is bound to `i2c_hid_acpi`
- `raydium_i2c_ts` is not loaded
- `RAYD0001:00 2386:8C05` nodes exist, all calibrated
- the current boot has no `raydium_i2c_irq`
- `hid_asus` loads from `updates/dkms`
- the keyboard is bound to the `asus` driver
- the `asus::kbd_backlight` LED exists
- the Bluetooth pairing exists

Also check by hand:
- A touch on the top screen lands under the finger.
- The bottom screen and the pen still work.
- The detached keyboard types after `bash scripts/pair-duo-keyboard.sh`.

Before the fix, the verifier gave 1 pass and 8 failures, the expected pre-fix state.

## Rollback

`sudo .local/research/burakgon-fixed/duo revert touchscreen-hid keyboard-hid-asus`, then reboot. If the desktop is unusable, boot the pre-apply snapper snapshot or the LTS entry from Limine.

## Results

### Apply runs (user-run, logs in ignored `.local/trials/`)

- `20261203T124643Z`, kernel 7.3.6-3:
  - Installed `dkms`.
  - Both modules applied (snapper post snapshot 35).
  - DKMS module built for 7.3.6-3-cachyos and skipped for 6.18.65 LTS (`BUILD_EXCLUSIVE_KERNEL`, expected).
- `20261209T083019Z`, re-apply after the kernel updated to 7.3.8-1:
  - The touchscreen files were reported `unchanged`.
  - DKMS module built for 7.3.8-1-cachyos.
  - The manifest gained redundant backup records (harmless, because revert replays newest first). Later applies avoid them: the fix now keeps the first record, and test 10 was added (16 of 16 pass).

### Verification on 7.3.8-1-cachyos (agent-run, 2026-12-09)

Verifier with the keyboard docked: **9 passed, 0 failed**.
- RAYD0001 is on `i2c_hid_acpi`, and `raydium_i2c_ts` is not loaded.
- 3 top-touch nodes, all calibrated.
- No `raydium_i2c_irq` crash this boot.
- `hid_asus` loads from `updates/dkms`.
- 5 keyboard interfaces are bound to `asus`, and `asus::kbd_backlight` is present.
- The keyboard is paired.

### Bluetooth pairing (agent-run, user detached the keyboard and pressed F11)

1. Attempt 1 (bluetoothctl default agent): the passkey `062737` was displayed but never typed, and pairing timed out with `AuthenticationFailed`. The user believed a detached keyboard could not type at all.
2. Attempt 2: `agent NoInputNoOutput` sent inside a running session had no effect ("Agent is already registered"), so passkeys were shown again. The script also excluded the same keyboard from retries.
3. Attempt 3: `bluetoothctl --agent NoInputNoOutput` gave Just Works pairing with no code. Result: **Paired, Bonded, Trusted, Connected**. **User-confirmed: the detached keyboard types.**

Remaining issue (DUO-013): bluetoothd logged `Error reading PNP_ID value`, and the BLE HID device appeared as `0005:0000:0000`, so `hid-asus` was not bound over Bluetooth. The untested hypothesis is that an authenticated (passkey) pairing is needed; test it with `pair-duo-keyboard.sh --secure` on the retry.

Manual touch test by the user: touch reported working. A detailed check (under the finger, bottom screen, pen) is to be repeated on the retry.
