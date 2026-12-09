# Open issues and completed checkpoints

## Active

| ID | Priority | State | Next evidence/action |
| --- | --- | --- | --- |
| DUO-001 | High | DMC freeze observed once (2026-11-03); not recurred through 2026-11-22 on boots -3..0 | Keep `xe.enable_dc=0` one-boot trial in reserve if it recurs. Chronic non-fatal xe plane faults on pipe A (131 lines on current boot) recorded separately. |
| DUO-010 | Resolved (validated 2026-12-09) | Top touchscreen dead: `raydium_i2c_ts` on HID-over-I2C RAYD0001 crashed in `raydium_i2c_irq` | Fixed by `touchscreen-hid` (blacklist + calibration). Verified on 7.3.8: RAYD0001 on `i2c_hid_acpi`, no Oops. See [quickstart](new-system-quickstart.md). |
| DUO-011 | Resolved (validated 2026-12-09) | Detached keyboard dead: Bluetooth never paired | Paired automatically with `scripts/pair-duo-keyboard.sh` using Just Works (no code); the user confirmed typing while detached. |
| DUO-013 | High | Detached (Bluetooth) keyboard: keys reported not working. 2026-12-09 05:22: it now enumerates as `0005:0B05:1CD8` and binds `asus` (ID part resolved), but `Asus handshake 5a failed to send: -5` and backlight init fail. Detached test 05:31 (kdialog typed-text check, time-limited): BT connected in 9 s, `asus` bound, no -5 this time, but no text arrived. The BT HID devices were re-created every ~30.5 s (05:31:58, 05:32:29, 05:32:59): the link or HoG session cycles, so keys are lost. Ruled out: power-runtime-pm (the BT PCI function 8086:e476 never runtime-suspended). bluetoothd logs `Error reading PNP_ID` on reconnects. Afterwards, docked keys were dead at the kernel level (0 evdev events; the USB touchpad worked). Recovered by a BT block plus lift/re-dock; the keyboard is now BT-blocked (`bluetoothctl unblock EF:46:46:DB:01:90` to undo). Next: `btmon` plus raw evdev (`touch-capture.py 60 'asus keyboard|zenbook'`) while detached, to see the disconnect reason. Earlier: appeared as `0005:0000:0000`, so no `hid-asus` backlight or Fn keys while detached | bluetoothd logs `Error reading PNP_ID value` on every connection, yet `bluetoothctl info` shows `Modalias usb:v0B05p1CD8`. New hypothesis: the HoG HID device was created at first pairing before the ID was known, and persists while bluetoothd runs. Test: after the next reboot (or `sudo systemctl restart bluetooth`), detach and check for `0005:0B05:1CD8` in `/sys/bus/hid/devices`. Fallback: re-pair with `--secure`. |
| DUO-002 | High | Bottom panel after a docked power-on (TCSS), plus dock/undock panel switching; patch ready, not applied | 2026-12-09: the `display-edp2-tcss` patches apply to CachyOS `cachyos-7.3.8-1` with offsets only (no fuzz). The out-of-tree xe build passed (LLVM=1, vermagic 7.3.8-1, parameter present). pacman 7.1 libalpm supports `NetworkAccess` (DUO-007). Apply with `bash scripts/duo-stage.sh apply dock` (adds `desktop-kde-duo` for undock-on/dock-off); root post-checks verify the initramfs carries the patched xe and disk unlocking. Upstream validated on BIOS 310; this machine has 305. |
| DUO-003 | Resolved (in system use since 2026-12-03) | SRC-001 fixed in the reviewed checkout and used for all applies | 16-scenario matrix passes; re-apply hygiene added 2026-12-09 (test 10). Not upstream. |
| DUO-004 | High | Full installed-system logs received, reviewed and published 2026-11-22 | See `logs/reviewed/2026-11-03-ux8407aa/`. Originals checksummed; only MAC addresses redacted. Close after confirming no further intake expected for this incident. |
| DUO-005 | Medium | Kernel/package/boot baseline complete 2026-11-22 | Diagnostics capture `20261123T030620Z-RVwiDq`: mounts, subvolumes, limine.conf entries (7.3.3 + LTS + 25 snapshot entries), Secure Boot disabled, xe parameters (all auto/-1), battery 94.5/99 Wh, sensors working, UFW active. Snapshot rollback path untested. |
| DUO-006 | Medium | Core hardware validation incomplete | Observed: both panels present (eDP-1 enabled rotated 180°, eDP-2 connected disabled — user intent unconfirmed); brightness control supported; RAYD0001 touchscreen suspect since Nov 21 crash; RAYD0002 touch/stylus devices enumerated. Still to test: dock matrix, audio, BT, sleep, Fn, pen mapping. |
| DUO-007 | Resolved (2026-12-09) | Pacman hook capability | pacman 7.1.0 (`libalpm.so.16`) documents and contains `NetworkAccess = allowed`; the source-fetch hooks are supported. |
| DUO-012 | Medium | eDP-1 console/early-boot upside down | Top panel physically mounted 180° (upstream-confirmed). User's KDE rotation is the correct userspace workaround; TTY/splash stay inverted until a kernel panel_orientation quirk or desktop-kde-duo/touchscreen-hid modules. |
| DUO-008 | Medium | Update/rollback procedure not exercised | Preserve /boot separately from root snapshots; test module rebuild and kernel-update recovery. |
| DUO-009 | Future | UX8406MA/CA route unselected | Verify exact model and desktop preference; assess Zakstam/Cceelen with fresh sources and native live tests. |

## Completed checkpoints, with limits

| ID | Result | Evidence/limit |
| --- | --- | --- |
| DONE-001 | Usable official CachyOS USB prepared | Hash/signature checks from earlier session; Rufus log and successful live boot. No full USB byte verification. |
| DONE-002 | USB boot after Secure Boot violation | User reached live system. Firmware setting not remeasured. |
| DONE-003 | Live Wi-Fi and Wayland baseline | User outputs and 14:27 photograph. |
| DONE-004 | Installer timeout identified and retry completed | Failed log, exact source match, tested config edit, later successful user installation. Successful full installer log missing. |
| DONE-005 | Installed desktop reached | User reports successful login after cold recovery. One boot is not stability qualification. |
| DONE-006 | Kernel/Wayland and DMC signature established | User confirms 7.3.1-1-cachyos/Wayland; previous-boot warning photograph. |
| DONE-007 | Current filtered journal and Limine config collected photographically | No matches for specified graphics patterns at 16:41; complete current log still pending. |
| DONE-008 | Full failed/current kernel logs received, reviewed and published | `logs/reviewed/2026-11-03-ux8407aa/` with SHA-256 provenance; kernel-only journals, MAC redaction only. No 7.3.3 stability evidence yet. |

Close an active issue only with the affected machine/kernel, evidence, validation conditions and rollback state recorded in a dated trial. If a workaround merely suppresses a symptom, say so and retain the maintenance obligation.
