# UX8407AA feature stages: making the Duo work like it does on Windows

`scripts/duo-stage.sh` applies the reviewed Burakgon modules in **stages**. Each stage groups the modules behind one user-visible feature. Stages run in order. The user runs one stage at a time, then reboots or logs out and back in, then verifies. The agent runs everything else, read-only.

**Normally just run `bash scripts/duo-setup.sh`.** It drives all of this in one terminal: stages in order, sudo prompts, reboot/relogin with automatic resume, hands-on tests, keyboard pairing and the power profile. The commands below are the underlying steps.

```
bash scripts/duo-stage.sh list            # stages and what is applied
bash scripts/duo-stage.sh verify          # read-only; ends with one NEXT: line
bash scripts/duo-stage.sh apply STAGE     # user's terminal; asks for sudo once
bash scripts/duo-stage.sh undo STAGE      # revert one stage (sudo)
```

How `apply` works:
- It checks the DMI board and the kernel headers.
- It prepares the SRC-001-fixed checkout and runs the rollback test matrix.
- It saves a pre-apply verify, then takes a snapper snapshot (done by `duo`).
- It applies only that stage's modules.
- It then runs **root post-checks** (`scripts/duo-root-postchecks.sh`) for the things `duo` only warns about: DKMS installed for the running kernel; the initramfs carries the patched xe and still contains `systemd-cryptsetup` and was rebuilt; the kernel parameter is in the boot config.
- If any post-check fails, it says not to reboot blindly.
- Logs go to `.local/trials/<UTC>-stage-<name>/` so the agent can read them; the user never needs to paste output.

## Stages

| Stage | Modules | What the user gets | Activate | Risk notes |
|---|---|---|---|---|
| `input` | touchscreen-hid, keyboard-hid-asus | Top touch works (no raydium Oops); keyboard backlight and Fn keys | reboot | Validated 2026-12-09 |
| `dock` | display-edp2-tcss, desktop-kde-duo | Lifting the keyboard turns the bottom screen on; docking turns it off; each touchscreen maps to its own panel; one brightness slider | reboot | Patched xe (DKMS) in the initramfs. Source check on 7.3.8-1 passed. See below |
| `rotation` | sensors-ish-firmware, sensors-accel-mount | Sensor hub firmware (ASUS-signed, SHA-256-pinned download), accelerometer, both panels auto-rotate correctly | reboot | Downloads a vendor file from dlcdnets.asus.com |
| `display` | display-dpcd-backlight, display-psr-et-off, display-dsc-10bit | Brightness keys and slider actually change the OLED panels; no ghost cursors; 10-bit colour | reboot | Adds a kernel parameter; PSR/DSC debugfs knobs. Keep separate from `dock` because of the DUO-001 display-freeze history |
| `touchpad` | touchpad-palm, touchpad-motion, power-kbd-lid-wake | Palm rejection, disable-while-typing, no lost Bluetooth touchpad motion; the docked keyboard cannot wake the laptop in a bag | log out and back in | libinput quirks, plugin and hwdb; sleep hook |
| `power` | power-dtt, power-profile-sync, power-runtime-pm, power-tpm-rng, wifi-powersave-ac, system-health | Windows-like PL1/PL2 limits, a real power-saver profile, lower idle drain, low Wi-Fi latency on AC, warnings after kernel updates | none | Changes power-profiles-daemon (blocks `platform_profile`) and enables thermald |

Deferred, not in any stage:
- `touchpad-accel` installs a **setuid** library preloaded into `kwin_wayland`. It is a feel preference and needs a separate security review.
- `wifi-roam-deauth` is a patched mac80211 DKMS, only useful for WPA3 mesh roaming.
- `desktop-power-widget` is an optional panel widget.

Not applicable on 7.3: `audio-*` (7.2-only backports; audio already works on 7.3).

## Stage details and manual checks

### input
The `verify` checks cover everything except feel. By hand:
- Touch the top screen: the touch lands under the finger.
- The bottom screen and the pen work.
- The backlight key works, docked and detached.

Bluetooth pairing is separate and needs no sudo: `bash scripts/pair-duo-keyboard.sh` (see [quickstart](new-system-quickstart.md)).

### dock
- `display-edp2-tcss`: after a power-on with the keyboard docked, the stock xe never requests Type-C subsystem power for the bottom panel's PHY. Lifting the keyboard then fails (`PHY B failed to request refclk` …) or hangs the machine (xe #9196).
  - The patches are upstream's v2 series plus an off switch: the `xe.zenbook_duo_edp2_tcss=0` kernel parameter disables the fix for one boot.
  - DKMS fetches the exact CachyOS tag (e.g. `cachyos-7.3.8-1`) and rebuilds after each kernel update through a pacman hook with `NetworkAccess`.
  - The 6.18 LTS kernel keeps the stock xe (`BUILD_EXCLUSIVE_KERNEL=^7.`), which leaves a recovery path.
- `desktop-kde-duo` builds `duo-rotate`, a user service. It:
  - turns eDP-2 off while the keyboard is docked over USB and on when it is lifted;
  - maps each touchscreen and pen to its own panel;
  - sets KWin's own auto-rotation to Never;
  - runs on the login screen too.
- Without the patched xe, `duo-rotate` deliberately keeps the bottom panel off for the whole boot after a docked power-on, and shows a notification. That is why the two modules are one stage.
- It edits `~/.config/kwinoutputconfig.json` (one brightness slider), and its revert does **not** undo that. The stage script backs the file up into the log directory first.
- By hand:
  - Lift the keyboard: the bottom screen comes on within about 1 s.
  - Dock it: the bottom screen turns off.
  - Repeat after a reboot with the keyboard docked: the bottom screen must still come on.
  - Touch each screen: the touch lands on that screen.
  - Check: `journalctl --user -u zenbook-duo-rotate -b`.

### rotation
After the reboot, `verify rotation` checks for the accelerometer. By hand, with the keyboard lifted:
- Turn the laptop into portrait and book positions: both panels rotate, 180° apart, after about 1 s.

### display
`verify display` checks that the DPCD backlight is in use. By hand:
- The brightness keys and slider dim both OLED panels.
- No stale cursor copies on the top panel.
- Watch for any display freeze (DUO-001). If one happens, undo this stage first.

### touchpad
After logging out and back in:
- Typing pauses the touchpad.
- A resting palm does not move the cursor.
- Bluetooth touchpad motion is smooth.
- Closing the lid over the docked keyboard and pressing keys through the bag does not wake the laptop.

### power
- `powerprofilesctl set power-saver` lowers package power (PL1 about 20–30 W) and fans.
- `verify power` reports thermald and the profile sync as active.

## Optional final step: the user's power settings profile

Run this after all stages are done, so every machine uses the same power behaviour. `config/power/<name>/` keeps a named profile:
- `powerdevilrc`: KDE power management for **AC, Battery and Low battery** (power profile, dim/off timeouts, suspend, battery levels).
- `kscreenlockerrc`: screen locking.
- `system.json`: charge limit, sleep mode, logind/sleep overrides.

```
python3 scripts/power-config.py show  [NAME]   # table of the saved settings
python3 scripts/power-config.py check [NAME]   # read-only; lists every difference
python3 scripts/power-config.py apply [NAME]   # writes KDE files (backup in .local/power-backup/), reloads PowerDevil
python3 scripts/power-config.py capture NAME   # save this machine's current settings as NAME
```

The default profile `default` was captured from ux8407aa-2026 on 2026-12-09:

| | AC | Battery | Low battery |
|---|---|---|---|
| Power profile | performance | balanced | power-saver |
| Dim screen | 15 min | 15 min | 5 min |
| Screen off | 30 min | 30 min | 15 min |
| Screen off when locked | 5 min | 5 min | 5 min |
| Auto-suspend | never | never | after 30 min (default action) |

Other saved settings:
- Battery low 20 %, critical 10 %.
- Screen auto-lock off.
- Charge limit 100 %, sleep mode s2idle.
- No logind or sleep overrides.

`apply` changes only user files. System differences, such as the charge limit, are printed with the sudo command to run. The agent can run `check` and `apply` itself; no root is needed for the KDE part.

## Rollback

- `bash scripts/duo-stage.sh undo STAGE`, then reboot or log out and back in.
- If boot breaks: choose the LTS kernel or the pre-apply snapper snapshot in the Limine menu, then undo.
- One-boot off switch for the patched xe: the `xe.zenbook_duo_edp2_tcss=0` kernel parameter.

## Adding a stage or another model
Add the stage to the `stages`, `mods`, `what` and `after` tables in `scripts/duo-stage.sh`. Add stage-specific checks to `extra_checks` and root checks to `duo-root-postchecks.sh`. For another model, do not reuse these stages; start with [Adapting to another ASUS laptop](new-system-quickstart.md#adapting-to-another-asus-laptop).
