<a id="top"></a>

<p align="center">
  <img src="assets/artwork/guide-cover.svg" alt="Zenbook Duo Linux field guide: identify the hardware, configure matching features, verify the result." width="1200" />
</p>

<h1 align="center">ASUS Zenbook Duo · Linux</h1>

<p align="center">
  <strong>Lift the keyboard. Use both screens. Dock it and keep typing.</strong><br />
  An agent-guided Linux setup and field guide for the ASUS Zenbook Duo.
</p>

<p align="center">
  <a href="#choose-your-setup"><img src="assets/badges/cachyos.svg" alt="CachyOS" height="26" /></a>
  <a href="#choose-your-setup"><img src="assets/badges/kde-plasma.svg" alt="KDE Plasma" height="26" /></a>
  <a href="#choose-your-setup"><img src="assets/badges/wayland.svg" alt="Wayland" height="26" /></a>
</p>

<p align="center">
  <a href="#choose-your-setup">Choose your setup</a> &nbsp;·&nbsp;
  <a href="#install-codex-on-the-cachyos-laptop">Get started</a> &nbsp;·&nbsp;
  <a href="#continue-with-an-ai-agent">AI prompts</a> &nbsp;·&nbsp;
  <a href="#what-the-setup-fixes">What it fixes</a> &nbsp;·&nbsp;
  <a href="#field-guide">Field guide</a>
</p>

---

## Start here

On a Duo, getting to the desktop is only half the job: the lower screen must follow the keyboard, touches must land on the right panel, and typing must survive the switch from Bluetooth to USB. This guide walks through those transitions on the **2026 UX8407AA with CachyOS and KDE Wayland**. It builds on [Burakgon’s hardware fixes](docs/research/burakgon-modules.md) and adds model checks, staged installation, recovery steps and hands-on tests.

| Preparing an installation | Already running Linux |
| --- | --- |
| Work from another computer and get guided through the install. | Run an agent locally to diagnose hardware and finish configuration. |
| [Use the preparation prompt →](#prompt-1--guide-me-from-another-computer) | [Use the local setup prompt →](#prompt-2--finish-setup-locally-on-the-linux-laptop) |

[Explore machine profiles](machines/) · [Read the installation journey](docs/journey/2026-11-03.md)

## Choose your setup

| Laptop | Approach |
| --- | --- |
| 2026 UX8407AA, CachyOS, KDE Wayland | Start with the distribution's kernel, then select applicable [Burakgon modules](docs/research/burakgon-modules.md) based on actual hardware tests. |
| **2024 UX8406MA · trial planned** | Use either agent prompt to start the [2024 field trial](machines/ux8406-family/README.md). No native validation is claimed yet. Compare candidates against this laptop, not the 2026 module list. |
| **2025 UX8406CA or any other laptop / distro** | Best effort: reuse identification, recovery planning and acceptance tests. Use a verified matching profile if available; otherwise start from stock Linux. Skip features the hardware does not have. |

Burakgon modules are individual fixes: some change configuration or add firmware, while others build replacement kernel drivers. Installing Linux does **not** automatically mean you need to patch the whole kernel. Check the [source-review findings](docs/research/source-review-findings.md) and hardware compatibility before selecting fixes.

### Configure an installed UX8407AA

Open the cloned repository in your KDE Wayland session with the Duo keyboard docked. **For guided setup**, start your agent (for example OMP) in the repository using **herdr, Rex, tmux, or a regular terminal**, and paste [Prompt 2](#prompt-2--finish-setup-locally-on-the-linux-laptop) **into the agent chat**, not the shell. If you already have an agent, skip the Codex installation below.

**Without an agent**, run this instead (do not run both flows at once):

```sh
bash scripts/duo-setup.sh
```

### What to expect from the guided setup

1. **The agent checks your laptop.** It identifies the model and kernel, reads the existing setup state and skips working stages. A different Duo model takes a different route.
2. **You approve changes and do the physical checks.** Before an admin step, the agent tells you why, where the password prompt will appear and which keyboard to use. Enter passwords only in that terminal. For tests, lift, dock or rotate when notified; the agent checks what changed.
3. **After login, continue where you left off.** Reopen the agent in the clone if needed. It checks the running drivers and actual behavior before offering the next stage. A working feature does not need reinstalling.

## What the setup fixes

<p align="center"><img src="assets/artwork/keyboard-handoff.gif" width="680" alt="Illustrated 2026 handoff: docked means USB keyboard and lower screen off; lifted means Bluetooth keyboard and lower screen on." /></p>

<p align="center"><em>2026 reference behavior · schematic, not a hardware recording</em> · <a href="assets/artwork/keyboard-handoff-still.svg">View both states without motion</a></p>

Use the symptom column to find your starting point. The six core stages select **18 modules** for the reference UX8407AA. The optional extras are separate choices, not prerequisites. Tests below are acceptance checks for **your** machine, not promises for another model or kernel.

| If you see this… | What the guided flow changes | How to tell it worked |
| --- | --- | --- |
| Top touchscreen stops responding or taps land on the wrong panel | [Input](docs/ux8407aa-stages.md#input) selects the HID driver; [dock](docs/ux8407aa-stages.md#dock) maps touch per screen. | Tap targets on each panel in a touch-aware app, not a terminal. |
| Lower OLED stays dark after lifting the keyboard, or stays on underneath it | [Dock](docs/ux8407aa-stages.md#dock) handles lower-panel power and KDE switching. | Lift → lower screen on, including while typing over a USB-C or USB-A data cable. Only the pogo pins mean docked → lower screen off. [Manual desktop patch](docs/pogo-dock.md). |
| Picture turns sideways or upside down in book mode | [Rotation](docs/ux8407aa-stages.md#rotation) enables the sensors and accounts for panel mounting. | Turn sideways and back; text should stay upright on both panels. |
| Brightness keys change an indicator but not both OLEDs | [Display](docs/ux8407aa-stages.md#display) enables hardware brightness; the dock service synchronizes it. | With both panels on, dim and brighten them together. Also check for a trailing cursor; an active service alone does not prove color depth. |
| Text looks different in size or the cursor jumps sideways at the hinge | [KDE layout](machines/ux8407aa-2026/saved-desktop.md) matches the logical widths: both 2880×1800 at 200%, lower panel at (0,900) in landscape. | Cross the hinge at the center and right edge. [See the before/after diagram.](docs/trials/panel-and-touchpad-comparison.svg) |
| Keyboard pairs but drops keys when lifted, or stops typing after docking | [Secure pairing and dock guard](docs/new-system-quickstart.md#secure-keyboard-pairing-and-recovery) protect USB typing; automatic handoff is opt-in. | Type lifted, docked, and after a reboot **without pairing again**. Test volume and keyboard light separately. |
| Palm contact moves the cursor while typing, or Bluetooth tracking feels uneven | [Touchpad](docs/ux8407aa-stages.md#touchpad) configures palm rejection, timing and tracking. | Type with your palm on the edge, then resume pointing. |
| Power profiles do not stick, or AC and battery use the wrong settings | [Power](docs/ux8407aa-stages.md#power) synchronizes system profiles. The [saved settings](machines/ux8407aa-2026/saved-desktop.md) use performance on AC, balanced on battery and power saver on low battery. | Compare with `python3 scripts/power-config.py check`. Test lid sleep and wake separately on AC and battery. |
| You want to see watts, or prefer finer slow touchpad movements | **Optional:** add *Zenbook Duo Power* to the panel or try the Apple-style curve. [Choices and tradeoffs](docs/ux8407aa-stages.md#optional-extras-and-symptom-specific-fallbacks). | Open the widget for draw versus charge rate. After login compare a slow aim and a fast flick. |

**Not every symptom needs a patch.** The [quickstart](docs/new-system-quickstart.md) includes speaker, mic and camera checks; passing a frame or detecting an audio device is not a quality test. Use the [fallback list](docs/ux8407aa-stages.md#optional-extras-and-symptom-specific-fallbacks) only for a matching symptom and kernel. See [open issues](docs/open-issues.md) for the limits of what has been validated.

## Install Codex on the CachyOS laptop

Open **Konsole** on the installed laptop. Run each step in order, stopping if a command reports an error.

1. Check that Git and curl are available:

   ```sh
   git --version
   curl --version
   ```

   If either is missing, install them on CachyOS:

   ```sh
   sudo pacman -S --needed git curl
   ```

2. Install Codex using the [official standalone Linux installer](https://learn.chatgpt.com/docs/codex/cli). Node.js is not needed:

   ```sh
   curl -fsSL https://chatgpt.com/codex/install.sh | sh
   ```

3. If your shell is **Fish**, add its location and verify it:

   ```fish
   fish_add_path "$HOME/.local/bin"
   codex --version
   ```

   For Bash instead, use `export PATH="$HOME/.local/bin:$PATH"` in the current terminal.

4. Clone this public repository, then start Codex inside it:

   ```sh
   cd ~
   git clone https://github.com/shahzadlone/zenbook-duo-linux.git
   cd zenbook-duo-linux
   codex
   ```

   Choose **Sign in with ChatGPT** and finish the browser sign-in. If the installer already opened Codex outside the repository, exit that session and launch it here.

5. Paste **Prompt 2** below on the installed Linux laptop. Use **Prompt 1** on a separate computer that will guide you through installing Linux.

If you already cloned the repository, open that folder instead of cloning again. See [agent setup](docs/agent-setup.md) for updating an existing checkout, GitHub push access, Bash/WSL setup and installation troubleshooting.

## Use Claude Code instead

<details>
<summary><strong>Install and launch Claude Code</strong></summary>

Use the same repository and prompts. In Konsole, install the [official Claude Code CLI](https://code.claude.com/docs/en/setup):

```sh
curl -fsSL https://claude.ai/install.sh | bash
```

Then, in Fish:

```fish
fish_add_path "$HOME/.local/bin"
claude --version
cd ~/zenbook-duo-linux
claude
```

Clone the repository first if you skipped the Codex instructions. Follow Claude's sign-in flow; Claude access is separate from ChatGPT access. You only need one of these agents. [Additional setup details](docs/agent-setup.md).

</details>

## Continue with an AI agent

Choose the prompt for the computer the agent is actually running on. Expand it, copy the full text, and paste it into your agent chat (for example, OMP, Codex, or Claude Code) from the repository directory. No multiplexer is required. For privileged steps, the confirmation names the destination: a multiplexer pane or a separate desktop terminal. If neither is available, the agent provides a manual command instead of prompting invisibly.

## Prompt 1 — guide me from another computer

Use this on a preparation computer, including Windows with WSL. The agent guides you through work on the target laptop and records the results you return.

<details>
<summary><strong>Copy the preparation-computer prompt</strong></summary>

```text
Help me install and configure Linux on an ASUS Zenbook Duo, guiding me through
the process step by step. You are running on my preparation computer; your
terminal does not automatically control the laptop being installed.

Read AGENTS.md, docs/research/project-comparison.md, and any existing machine
profile, handoff and journal relevant to this target. Use the recorded lessons, but
verify current upstream documentation and compatibility before recommending fixes.

First establish the target laptop's exact model/year, current OS, desired Linux
distro/desktop, whether installation has already begun, backup status and whether
Windows should be kept. Reuse facts already established for this target. Do not
reinstall an already installed system or extend an old disk-erasure approval to
another machine. Distinguish commands for this computer from commands I must run
on the target. For a 2024/2025 model, create its own profile and choose compatible
fixes instead of assuming the UX8407AA approach applies.

Guide me through the remaining stages: image selection and checksum, USB creation,
firmware/boot, live hardware checks, disk/encryption choices, installation,
first boot and troubleshooting. Give a small actionable batch at a time, explain
what I should see, and wait for my results before dependent steps. If something
fails, capture the error and investigate it rather than assuming the cause.

Use docs/workflow.md and templates/experiment.md to record commands, returned
outputs, successes, failures, corrections and decisions. Separate proposed work
from work actually performed. Keep the relevant machine state, issues and handoff
current. Review logs before publication and push meaningful checkpoints to main
without overwriting work from the other computer. When native Linux is usable,
help me install an agent, clone this repository on it and continue with Prompt 2.
```

</details>

## Prompt 2 — finish setup locally on the Linux laptop

Use this **inside the repository on the installed Linux laptop** to continue configuration and troubleshooting from its existing state.

<details>
<summary><strong>Copy the installed-laptop prompt</strong></summary>

```text
Guide this Zenbook Duo through local setup. Drive the steps yourself; ask me only
for choices, passwords, physical actions, or things you cannot measure.

Read AGENTS.md, docs/handoff.md, docs/new-system-quickstart.md and the relevant
machine records first. Verify the actual DMI model, installed OS, kernel, desktop
session, bootloader and root filesystem. Do not apply UX8407AA fixes from WSL,
live media, or on another model. Start with a short summary of what is verified.

Select a route by observed model, distro/session, kernel and device IDs, not model year alone. For a different laptop, reuse the diagnostic and testing workflow, not the 2026 installer. On the planned 2024 trial, record native results separately from WSL preparation. If no profile matches, start one and propose the smallest reversible change only for an observed failure.

On UX8407AA / CachyOS / KDE Wayland, run bash scripts/duo-stage.sh verify and
bash scripts/duo-setup.sh --status. Drive bash scripts/duo-setup.sh --next from
there. Skip working stages; don't use blanket presets. Verify kernel compatibility
and rollback before changing anything. Announce each sudo request in chat, name
the keyboard to use, and use scripts/agent-sudo.sh with clickable confirmation.
Never ask for a password in chat or feed one into a pane. If no visible terminal is available, give me the manual command; if I decline or miss a prompt, do not retry automatically. Save a checkpoint before a restart.

Offer the choices in machines/ux8407aa-2026/saved-desktop.md. Compare the saved
power settings first. Check live display scale, orientation and hinge alignment;
don't force landscape positions in portrait. Offer the power widget and touchpad
curve separately. Do not overwrite unrelated KDE preferences.

Use timed notifications for hands-on tests. Detect lifts, docks and rotation
yourself. Follow the quickstart's secure pairing and recovery checklist; never
remove a saved bond without permission. Test typing on both connections. Combine
brightness, volume and keyboard light checks in one lift, and reuse a planned
reboot to check persistence. Keep external input available and waits bounded.

Verify behavior, not just install status. Record results, failures, rollback and
untested features in this machine's records. Keep raw logs private. When the
planner says DONE, distinguish completed stages from optional tests or unresolved
issues. Continue the agreed work without repeating tests that already passed.
```

</details>

## How the next agent gets context

Start the agent **in the cloned repository** and give it the appropriate prompt. Codex loads [AGENTS.md](AGENTS.md); [CLAUDE.md](CLAUDE.md) imports the same instructions for Claude Code. Those instructions direct the agent to the relevant machine record and require documentation of each trial. The repository carries context between sessions; earlier conversations are not automatically available. See [Codex instructions](https://learn.chatgpt.com/docs/agent-configuration/agents-md) and [Claude project instructions](https://code.claude.com/docs/en/memory).

<p align="center">
  <img src="assets/artwork/zenbook-duo-linux-field-notes.png" alt="Concept illustration of a dual-screen Zenbook Duo and Tux, drawn as a cyan engineering sketch on a midnight-blue drafting grid." width="1000" />
</p>

## Field guide

| Explore | What you will find |
| --- | --- |
| [Installation journey](docs/journey/2026-11-03.md) | USB preparation, installation, first boot and lessons from failed attempts. |
| [Hardware profiles](machines/) | Model-specific configurations and recorded test results. |
| [Research comparison](docs/research/project-comparison.md) | How the available Zenbook Duo Linux projects differ. |
| [Module selection](docs/research/burakgon-modules.md) | What individual fixes do and when they may apply. |
| [Troubleshooting](docs/open-issues.md) | Known issues, including [installer timeouts](docs/troubleshooting/installer-keyring-timeout.md) and [graphics freezes](docs/troubleshooting/graphics-freeze.md). |
| [Evidence and logs](evidence/README.md) | Source material and [how to add diagnostic logs](logs/README.md). |
| [Agent handoff](docs/handoff.md) | The current continuation point for the documented installation. |
| [New UX8407AA quickstart](docs/new-system-quickstart.md) | Core stages, restart planning, secure pairing, power preferences and recovery. Resume from recorded state after login. |
| [Stage definitions](stages/README.md) | One file per feature; add a file to ship a new patch or improvement. |
| [UX8407AA feature stages](docs/ux8407aa-stages.md) | What each stage changes, its checks and its rollback. |
| [Recording a trial](docs/workflow.md) | A repeatable workflow and [templates](templates/README.md) for preserving results. |

---

<p align="center">
  <sub>Built around real observations, shared research and careful iteration.</sub><br />
  <sub><a href="assets/artwork/README.md">Original AI-generated concept artwork</a> · <a href="#top">Back to top ↑</a></sub>
</p>
