# Saved ASUS / KDE settings (UX8407AA, CachyOS, Plasma Wayland)

This is the selected configuration, not a copy of the user's entire KDE home directory. Restore the hardware stages using the [quickstart](../../docs/new-system-quickstart.md); do not transplant display identifiers, Bluetooth bonds, panel IDs, or unrelated application settings between machines.

| Setting | Saved choice and how to reproduce it |
| --- | --- |
| Core hardware | Use the six setup stages (18 modules); [module ledger](state.json). No blanket upstream install. |
| Power and lock | [Exact profile files](../../config/power/default/) cover PowerDevil, screen locking and system settings. `python3 scripts/power-config.py show` summarizes the profile; `check` compares it with the running system. Use the quickstart's apply procedure only if different. AC: performance; battery: balanced; low battery: power saver. Low/critical thresholds: 20%/10%. |
| Internal displays | In normal landscape with the keyboard lifted, both panels use native 2880×1800 at 144 Hz and 200% scale, sRGB with no custom ICC. Upper eDP-1 is 1440×900 logical at (0,0); lower eDP-2 is 1440×900 at (0,900). Preserve the rotation service and differing panel mount orientations. On this layout only, reproduce with `kscreen-doctor output.eDP-1.scale.2 output.eDP-2.scale.2 output.eDP-2.position.0,900`. Do not hard-code those positions in portrait. Test straight cursor crossings after a lift/dock or rotation. |
| Detached keyboard | Fresh secure passkey pairing, saved bond and opt-in automatic handoff (`bt-detached on`). Block on dock; reconnect on lift. Follow the [guard and recovery checklist](../../docs/new-system-quickstart.md#secure-keyboard-pairing-and-recovery); do not delete an existing bond as routine setup. |
| Power widget | Optional `desktop-power-widget` installed; add **Zenbook Duo Power** once at the far right of the bottom panel after **Show Desktop**. Add via KDE's widget picker, not by overwriting the panel config. |
| Keyboard touchpad | Standard touchpad stage plus optional `touchpad-accel`. Installed config: `curve=apple`, `px_mm=0.2094` for this panel at 200%. No KDE speed-slider change was required. Verify after next login with actual touchpad motion; installation alone does not verify the live curve. |

Last checked on kernel 7.3.8-1-cachyos: the power profile matched, KWin's on-disk config contained scale 2 for both internal panels, live rectangles matched, and the widget was last on the bottom panel. See the [journal](../../docs/journey/2026-12-09.md) for validation and rollback. The other three upstream modules are [symptom-specific fallbacks](../../docs/ux8407aa-stages.md#optional-extras-and-symptom-specific-fallbacks), not pending installs.
