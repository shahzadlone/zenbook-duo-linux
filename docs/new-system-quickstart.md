# New UX8407AA system quickstart: touch and detachable keyboard

This is a playbook for an agent on a freshly installed ASUS Zenbook Duo **UX8407AA** running Linux 7.2.x or 7.3.x. It was validated on CachyOS + KDE Wayland, kernels 7.3.6 and 7.3.8. The user only does three things: types the sudo password once, reboots, and detaches the keyboard and presses F11. The agent does everything else.

Other models need a new machine profile first; see [Adapting to another ASUS laptop](#adapting-to-another-asus-laptop). Never force these fixes onto a board they were not made for.

## What is broken out of the box, and why

| Symptom | Cause | Fix |
|---|---|---|
| Top touchscreen dead, or dies after a few minutes. Kernel log: `raydium_i2c_irq` Oops, then `irq 108: nobody cared` | `raydium_i2c_ts` claims RAYD0001, which uses HID-over-I2C (`_CID PNP0C50`). The crash **recurs**; a reboot only recovers touch until the next crash. | `touchscreen-hid`: blacklists that driver so `i2c_hid_acpi` + `hid-multitouch` bind |
| Top-screen touches land mirrored | The top panel is mounted 180° and its digitizer is not | Same module: libinput calibration `-1 0 1 0 -1 1` |
| Top screen displays upside down | Hardware mounting | Rotate eDP-1 by 180° in display settings. This is correct, not a defect |
| Keyboard works docked but not detached | Detached, it uses Bluetooth, and it was never paired | `scripts/pair-duo-keyboard.sh` |
| Keyboard backlight or Fn keys do nothing | Duo IDs `0b05:1cd7` (USB) and `0b05:1cd8` (Bluetooth) are missing from mainline `hid-asus` | `keyboard-hid-asus` DKMS |

## One command (recommended)

The user, in Konsole, with the keyboard docked:

```
bash scripts/duo-setup.sh
```

It does everything below, plus all remaining stages, in one terminal:
- It plans for the fewest restarts. Everything that needs none (power, rotation) comes first. Then one power-off with the keyboard docked (bottom screen, plus touchpad). Then one restart for brightness, which is isolated.
- One confirmation and one sudo password per step. Automatic checks run first, then short yes/no hands-on tests; a failing stage can be undone on the spot.
- After a restart it reopens by itself, through herdr or KDE autostart.
- It pairs the keyboard and offers the saved power settings.

It is safe to re-run: after a kernel update, or when new stages and improvements arrive in `stages/`. `--status` shows progress. The log is `.local/setup/setup.log`. The order and the stage file format are described in [the stage guide](ux8407aa-stages.md#the-guided-setup-normal-path). The step-by-step playbook below is what it automates, and is the fallback for an agent debugging a single step.

## Keyboard over Bluetooth: dock guard first

Once the Duo keyboard is paired, it can keep sending its keys over a stale Bluetooth link after docking. The laptop then gets no keys over USB, while the keyboard's touchpad still works (DUO-013).
- Install the dock guard **before pairing**: `sudo bash scripts/kbd-dock-guard.sh install`. The setup does this by itself. It drops the keyboard's Bluetooth link whenever it docks.
- If docked keys are dead anyway: `bluetoothctl block <keyboard MAC>`, then lift and re-dock. Undo with `bluetoothctl unblock`.
- Keep a mouse available for Cancel and an external keyboard for recovery/passwords. A clickable answer is not proof that keys work.

## Agent-guided (recommended when an agent is available)

The user just talks to the agent. The agent follows `bash scripts/duo-setup.sh --next`, which uses the same plan as the interactive setup.
- `scripts/agent-sudo.sh` selects an attached tmux session (`TMUX_PANE`), a [Rex split](https://www.superlogical.com/rex/docs/reference/cli) (`REX_BLOCK`), a herdr pane, or a separate Konsole/X11 xterm window. With no usable launcher it prints a command for the user to run in their own terminal; it never assumes the agent’s stdin is visible. A missing or unresponsive launcher does not trigger a second prompt. If a split cannot open, use `bash scripts/agent-sudo.sh --manual "reason" CMD [ARGS...]` yourself from the repository.
- The agent asks the hands-on tests in chat and records them with `--mark`.
- Before opening anything, announce the reason in chat. The clickable confirmation names the destination and keyboard. If notifications are unavailable, stop: use manual mode or `AGENT_SUDO_NOASK=1` only immediately after explicit chat consent. Password characters do not echo. Ctrl+C before authorization cancels; authorization expires after two minutes. A cached sudo ticket can mean no password is needed. Don't close a running installation. No passwords should go into chat, multiplexer's send-keys commands, or transcripts.
- Restarts are the user's. A plain terminal or tmux server is not guaranteed to survive reboot. After login reopen the repo and run `bash scripts/duo-setup.sh --next` in agent-guided mode, or `bash scripts/duo-setup.sh` for interactive setup. Resume from recorded state, not from the first install step.

## Agent playbook

The agent normally has no sudo. Everything except step 2 runs from agent tool calls.

1. **Check** (agent, read-only): run `bash scripts/duo-stage.sh verify` (or `verify-ux8407aa-input-fixes.sh` for the input stage alone). It confirms the board and ends with one `NEXT:` line saying what to do. On a fresh system it reports `RAYD0001 driver is 'raydium_ts'`.
2. **Install** (user, one sudo password). Tell the user:
   > Please run `bash scripts/duo-stage.sh apply input` in a terminal and enter your password. When it says "reboot required", reboot.

   What the script does:
   - checks the DMI board and the kernel headers
   - prepares the reviewed Burakgon checkout with the SRC-001 fix, running its 16-scenario test matrix first
   - takes a snapper snapshot
   - applies only `touchscreen-hid` and `keyboard-hid-asus`
   - writes logs to `.local/trials/<UTC>-input-fixes/`

   The agent reads those logs afterwards. The user never needs to paste output.
3. **Verify** (agent, after the reboot): run the verifier again. Expect 8 passes, with only the Bluetooth pairing missing.
4. **Pair** using the [secure pairing and recovery checklist below](#secure-keyboard-pairing-and-recovery). Keep an external keyboard and mouse available until both detached and docked typing pass.
5. **Confirm by hand** with the user:
   - The top screen, bottom screen and pen respond, and touches land under the finger.
   - The keyboard types while detached and again after re-docking.
   - The backlight key works.
6. **Continue with the remaining stages** (dock/undock bottom screen, rotation, brightness, touchpad, power) in [the stage guide](ux8407aa-stages.md). Use the same pattern: the user applies once and reboots, and the agent verifies.
7. **Optional, last**: apply the user's saved power settings with `python3 scripts/power-config.py check`, then `apply` (see [the stage guide](ux8407aa-stages.md#optional-final-step-the-users-power-settings-profile)).
8. **Record**: add a trial in `docs/trials/`, and update `machines/<id>/state.json` (module ledger), `docs/open-issues.md` and `docs/handoff.md`.

To undo, run `bash scripts/undo-ux8407aa-input-fixes.sh` (it unpairs, reverts both modules with sudo, then asks for a reboot). Use `--bluetooth-only` to unpair only. If the desktop is unusable, boot the pre-apply snapper snapshot or the LTS kernel from the boot menu instead.

If a detached USB-cabled keyboard turns off the lower display, use the [pogo-only desktop update](pogo-dock.md). Wired typing does not imply physical docking.

## Secure keyboard pairing and recovery

On the UX8407AA, a fresh passkey bond restored detached typing and a subsequent reconnect without another code. No driver change or reboot was needed. Do not erase a working pairing as routine setup.

1. **Protect input first.** Install the dock guard first. Its safe default keeps the Duo's Bluetooth blocked even on lift. Keep an external keyboard and mouse available. Pairing itself needs no sudo. Announce any separate privileged install in chat and get confirmation before opening a password prompt; use the external keyboard if the docked one is unreliable.
2. **Identify the keyboard on this machine.** Use `bluetoothctl devices` and `bluetoothctl info <address>`; verify the Duo name. Never copy another machine's address or reset the Bluetooth controller. For a new keyboard, skip removal. For a broken existing bond, explain the loss of the saved pairing and get permission before `bluetoothctl remove <address>`: otherwise BlueZ may silently connect instead of starting fresh pairing.
3. **Pair while lifted.** Detect USB detach; temporarily unblock **only** the Duo if blocked. Run `bash scripts/pair-duo-keyboard.sh --secure --name '^ASUS Zenbook Duo Keyboard$' --timeout 125`. Press F11 on the detached keyboard. Enter the displayed six digits **on that keyboard**, then Enter; no characters appear. A passkey is not a sudo password. Keep pairing logs private. A cached device may emit RSSI changes without repeating its name.
4. **Prove it types.** Check bonded and connected, observe the link for at least 75 seconds (past two prior disconnect intervals), then use a timed input box to test actual detached typing. On timeout, cancel or success, block the Duo **before** instructing a physical re-dock. Detect USB return and test actual docked typing too; a working touchpad or USB enumeration alone is insufficient.
5. **Test the saved bond separately.** On the next lift, temporarily unblock and connect without F11 or another code; repeat both typing tests and restore the block. Only then consider a separately authorized automatic-handoff trial. With the guard installed, enable the trial via `scripts/kbd-dock-guard.sh bt-detached on` through agent-sudo. Lift normally without F11, verify detached typing, then dock without manually disconnecting Bluetooth. Check blocked/disconnected **and** docked typing. If docked typing fails, switch the option off, hold the Duo blocked while lifting and re-docking, then verify typing again. These manual saved-bond tests alone do **not** validate blocking only after docking, Bluetooth Fn/backlight keys, or reconnection after reboot.

**Diagnostic lessons:** “Paired” with Just Works did not prove stable typing. A generic HID ID did not prevent typing, and secure pairing did not guarantee the ASUS ID. Check the whole Bluetooth trace: three host Disconnect commands followed passkey notifications by about 30 seconds; the first remote reason alone was misleading. Neither swapping HID drivers nor re-enumerating USB alone fixed that failure. See the [trial and its corrections](journey/2026-12-09.md).

**Avoid unrelated false failures:** test touch in a touch-aware app, not the herdr terminal. Test dual-panel brightness while both panels are on, using the KDE slider rather than keys on a Bluetooth-blocked keyboard. Verify both readings and ask whether both visibly dimmed. A planner result of `DONE` closes its stages, not the remaining hardware issues.

**Optional, not a final install step:** see [the five extras and fallbacks omitted from the default plan](ux8407aa-stages.md#optional-extras-and-symptom-specific-fallbacks). Only revisit one for a matching preference, symptom and kernel; otherwise skip them all.

For the tested UX8407AA preferences, see the [saved ASUS/KDE configuration](../machines/ux8407aa-2026/saved-desktop.md): exact power profile, panel layout, keyboard handoff, widget placement and touchpad curve. Apply only the preferences wanted on the new machine.

## Finish in fewer physical steps

Once a saved bond is stable and automatic handoff is enabled, combine the remaining checks in **one normal lift and dock**. Do not press F11. Wait up to 75 seconds for BlueZ (2–30 seconds observed), then test real typing. While both screens are on, test detached brightness against both backlight readings, volume against the default audio sink, and keyboard illumination against the LED reading **and** visible light. Announce each key before its observation window. For volume, use the speaker-icon keys (try Fn if needed) and monitor `wpctl get-volume @DEFAULT_AUDIO_SINK@`; a changing level or mute state verifies desktop handling without root input access. No change or no answer means unconfirmed, not broken. Dock normally and verify actual USB typing. Repeat the basic handoff once after the next planned reboot rather than scheduling a separate restart.

When the planner returns `DONE`, consult the machine journal before asking for further tests. Skip already validated features; offer a short speaker sample, a consented microphone level check without saving audio, and an AC lid/resume test after the user saves work. For the battery lid test, first read AC online state and battery status: if already discharging, skip the unplug prompt. Match lid close/open with kernel suspend entry/exit and verify responsiveness after unlock. Record AC and battery cycles separately. A short wake test at unchanged battery percentage is not a drain measurement. For accessory checks, confirm a physical stylus or a headset of the intended type is available; an unoccupied analog jack should report unavailable. For USB-C audio, inspect `wpctl status` first and target the named USB sink and non-monitor source instead of waiting for an analog jack event. Test RGB/IR by streaming a few frames to `/dev/null` (not proof of face authentication). Ask before microphone playback and keep the sample in memory. For overnight drain, record unplugged BAT0 energy_now, energy_full and time before lid close and after wake; verify continuous suspend from the journal. Do not change drivers based on an unanswered question.

### Optional: built-in microphone noise tuning

For normal setup, a brief intelligible speech test is enough. If speech works, continue; background noise is not an installation failure. Only if the user wants better voice quality, offer a 48 kHz quiet-versus-speech comparison at their usual laptop distance. Confirm they spoke during the speech interval. Do not change gain or enable processing by default.

## Pitfalls for agents

- Do not call the raydium Oops a one-time glitch because a reboot recovers touch. It came back within 39 minutes on 7.3.6.
- Never run `duo apply --recommended`. Use only the SRC-001-fixed checkout made by `scripts/setup-burakgon-fixed.sh`, because the pristine upstream revert can delete pre-existing files.
- Applying twice is safe. A re-apply keeps the first manifest record, and revert replays the manifest newest first.
- The `keyboard-hid-asus` sources cover kernels 7.2/7.3 only (`BUILD_EXCLUSIVE_KERNEL`). On 7.4+, check upstream for new sources first. DKMS rebuilt the module automatically on the 7.3.6 → 7.3.8 update. It skips the 6.18 LTS kernel, which is expected and harmless: the keyboard works there without the extras.
- CachyOS kernels are built with clang, so out-of-tree builds need `LLVM=1`. The module's `dkms.conf` detects this.
- Environment:
  - The agent usually has no sudo.
  - The user's shell may be fish, so put Bash syntax in scripts.
  - `/tmp` may not persist between tool calls; use `.local/`.
  - The user may not be able to paste output into chat, so scripts write logs that the agent can read.
- Script bug class: with `set -o pipefail`, `cmd | grep -q` can give false results because grep exits early and the writer gets SIGPIPE. Capture output into a variable first.

## Adapting to another ASUS laptop

The method carries over even where the specific fixes do not:

1. Create `machines/<id>/` from `templates/machine.md`. Record DMI board, kernel and distro.
2. Touch: `ls /sys/bus/i2c/devices/` and `readlink .../driver` for each touch controller. A device with `_CID PNP0C50` (check `cat /sys/bus/i2c/devices/<dev>/firmware_node/modalias` or the ACPI tables) belongs on `i2c_hid_acpi`. If a vendor driver claims it and crashes, blacklist that driver the same way `touchscreen-hid` does. Find the calibration matrix by touching the corners.
3. Keyboard: get the USB ID from `lsusb` when docked and the Bluetooth ID from `bluetoothctl info <mac>` (`Modalias`) when detached. Check whether mainline `hid-asus` lists them (`modinfo hid_asus | grep -i <product>`). Pairing works the same way; pass `--name REGEX` to `scripts/auto-pair-duo-keyboard.py` if the keyboard has a different name.
4. Do not reuse UX8407AA modules or DKMS IDs on another board without a source review and a new trial.
