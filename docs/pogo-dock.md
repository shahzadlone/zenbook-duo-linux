# Keep the lower screen on with a cabled keyboard

**UX8407AA / CachyOS / KDE Wayland.** The detachable keyboard reports `0b05:1cd7` both on the pogo pins and on an external USB data cable. The original desktop service treated either as docked. The patch matches the keyboard only on **direct port 6 of the USB2 root hub of PCI `0000:00:14.0`**; the kernel-assigned USB bus number may change. It uses that distinction at boot and during hotplug. A missing keyboard, another controller, a hub child, or a different port is not a positive dock signal. This is a model-specific topology rule, not a universal contact sensor. Don't copy it onto another model without tracing its actual pins.

## Guided or manual

- **New install:** the normal dock stage includes the patch in `desktop-kde-duo`.
- **Already installed:** the guided planner offers `POGO-UPDATE`. To do the same upgrade manually, run this in the repository from your regular KDE terminal:

  ```sh
  bash scripts/update-pogo-dock.sh
  ```

  This prepares the reviewed patches, saves the previous display binary, boot helper and existing KWin output config under `.local/trials/pogo-update-*`, then requests sudo for **only** the desktop module and boot-state refresh. The user display service restarts; the kernel, Bluetooth bond and dock guard do not need changing. No reboot is required for the hotplug test. The [source patch](../evidence/research/ux8407aa-pogo.patch) uses the [port matcher](../config/ux8407aa-pogo).

## Check the behavior

| Keyboard position | Expected lower display | Also check |
| --- | --- | --- |
| Lifted, USB-C or USB-A data cable into a side port | On | Type on the keyboard. Try both ports if available. |
| Lifted, cable unplugged | On | Unplugging is not docking. Bluetooth typing depends on pairing. |
| Seated on the pogo pins, no cable | Off | Type over USB. Lift again: lower screen returns. |

`bash config/ux8407aa-pogo present` exits **0 only on the pins**, otherwise 1. Compare with `kscreen-doctor -o`. A charge-only cable cannot establish wired typing. At a convenient subsequent boot, check lifted+cabled behavior at login; a hotplug pass alone does not verify cold boot.

**Recovery:** if the display service misbehaves, stop `zenbook-duo-rotate.service` with `systemctl --user stop zenbook-duo-rotate.service` and enable the lower output in KDE Display Settings. To roll back just the detector on an upgraded installation, use the exact trial directory printed by the script: from that directory run `sudo install -m755 duo-rotate boot-dock /usr/lib/zenbook-duo/`, then `sudo systemctl restart zenbook-duo-boot-dock.service` and `systemctl --user restart zenbook-duo-rotate.service`. The older binaries ignore the new helper. Do not revert the entire dock stage just to restore the old detection rule.
