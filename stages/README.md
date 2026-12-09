# Stages

Each `NN-name.stage` file defines one user-visible feature: which reviewed modules
make it work, how it becomes active, and how to test it. `scripts/duo-setup.sh` (the
guided setup) and `scripts/duo-stage.sh` (single-stage tool) read these files; the
scripts contain no per-stage knowledge. **To add a patch or improvement, add or edit a
stage file.** A re-run of `bash scripts/duo-setup.sh` then picks it up by itself:
new stages are offered, and stages whose definition or module checkout changed are
offered again as an update.

The file is Bash, sourced by the scripts. Keys:

| Key | Required | Meaning |
|---|---|---|
| `TITLE` | yes | Short name shown in the setup |
| `WHAT` | yes | What the user gets, one sentence |
| `MODULES` | yes | Reviewed Burakgon modules, applied in this order (reverted in reverse) |
| `ACTIVATE` | yes | `none` (immediate), `live` (try without a restart, see `FALLBACK`), `relogin`, `reboot`, `poweroff` (full power cycle) |
| `FALLBACK` | no | For `live`: restart kind if the live activation's checks fail (default `reboot`) |
| `ALONE` | no | `yes`: never share a restart with other stages (risky changes, clear attribution) |
| `TEST_AFTER` | no | Stages that must work before this stage's hands-on tests make sense |
| `TESTS` | yes | Yes/no questions asked after the automatic checks pass; "yes" means it works. Only for what needs the user's eyes or hands **and** is not certain from checks; `TESTS=()` when `checks` covers it |
| `RESTART_NOTE` | no | One line shown on the restart screen when this stage is part of the restart |
| `REVISION` | no | Bump when a change to this file should be re-applied on machines that already have it |

Optional functions, all run as the user (the setup holds a sudo ticket while applying):

| Function | When |
|---|---|
| `checks` | Automatic checks after `duo status`: print `PASS`/`FAIL`/`WARN` lines, return the number of failures. Test behaviour, not just installed files: anything a script can exercise (switch a profile, read a sensor, query KWin) belongs here, restoring what it changed |
| `before_apply LOGDIR` | Before applying; non-zero aborts (e.g. a wrong session type, backups) |
| `activate_live` | After applying an `ACTIVATE=live` stage (e.g. restart a service) |
| `after_tested` | Once the user confirmed the hands-on tests (e.g. follow-up steps) |

Restart planning (in `duo-setup.sh`): `none`/`live` stages are applied and tested first,
without a restart. Then all `reboot`/`poweroff` stages without `ALONE` are applied
together and share one restart, which also activates any `relogin` stage and any `live`
stage whose live activation did not work. Each `ALONE` stage then gets its own restart.
When in doubt whether a module needs a restart, use `live` with checks: the setup only
asks for a restart when the checks show it is needed.

Before adding a module, review its upstream source as described in
[the stage guide](../docs/ux8407aa-stages.md) and the repository workflow.
