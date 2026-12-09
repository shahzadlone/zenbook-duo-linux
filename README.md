<a id="top"></a>

<p align="center">
  <img src="assets/artwork/zenbook-duo-linux-hero.png" alt="Concept artwork of an ASUS Zenbook Duo with two cyan-lit displays, a detached keyboard and the Linux Tux penguin." width="1200" />
</p>

<h1 align="center">ASUS Zenbook Duo · Linux</h1>

<p align="center">
  <strong>Two screens. A Linux workspace.</strong><br />
  A community field guide to installing, understanding and refining Linux on the Zenbook Duo.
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
  <a href="#field-guide">Field guide</a>
</p>

---

## Start here

This project brings together hardware research, installation walkthroughs and troubleshooting, beginning with the **2026 UX8407AA on CachyOS + KDE Plasma + Wayland**. Each machine has its own configuration and test record.

| Preparing an installation | Already running Linux |
| --- | --- |
| Work from another computer and get guided through the install. | Run an agent locally to diagnose hardware and finish configuration. |
| [Use the preparation prompt →](#prompt-1--guide-me-from-another-computer) | [Use the local setup prompt →](#prompt-2--finish-setup-locally-on-the-linux-laptop) |

[Explore machine profiles](machines/) · [Read the installation journey](docs/journey/2026-11-03.md)

## Choose your setup

| Laptop | Approach |
| --- | --- |
| 2026 UX8407AA, CachyOS, KDE Wayland | Start with the distribution's kernel, then select applicable [Burakgon modules](docs/research/burakgon-modules.md) based on actual hardware tests. |
| 2024/2025 UX8406 family or another distro | Confirm the exact model and software first; use the [project comparison](docs/research/project-comparison.md) to choose compatible fixes. The 2026 patches are not interchangeable with older models. |

Burakgon modules are individual fixes: some change configuration or add firmware, while others build replacement kernel drivers. Installing Linux does **not** automatically mean you need to patch the whole kernel. Check the [source-review findings](docs/research/source-review-findings.md) and hardware compatibility before selecting fixes.

### Configure an installed UX8407AA

Open the cloned repository in your KDE Wayland session with the Duo keyboard docked. **For guided setup**, start your agent (for example OMP) in the repository using **herdr, Rex, tmux, or a regular terminal**, and paste [Prompt 2](#prompt-2--finish-setup-locally-on-the-linux-laptop) **into the agent chat**, not the shell. If you already have an agent, skip the Codex installation below.

**Without an agent**, run this instead (do not run both flows at once):

```sh
bash scripts/duo-setup.sh
```

The [quickstart](docs/new-system-quickstart.md) covers the six core stages. The [saved ASUS/KDE profile](machines/ux8407aa-2026/saved-desktop.md) also shows how to reproduce these preferences:

| Feature | Recorded UX8407AA setting |
| --- | --- |
| Dual displays | Both at native 2880×1800, 144 Hz and 200% scale. In normal landscape, the lower panel starts at (0,900), directly below the upper one, so the pointer crosses at the same column. |
| Power | Performance on AC, Balanced on battery, Power Saver on low battery; low/critical warnings at 20%/10%. Compare before applying with `python3 scripts/power-config.py check`. |
| Keyboard | Secure Bluetooth pairing and opt-in automatic USB/Bluetooth handoff. Test actual typing lifted and docked. |
| Optional desktop extras | **Zenbook Duo Power** at the right end of the bottom panel; Apple-style acceleration for the Duo touchpad, loaded at next login. Neither is required for the core setup. |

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
| [New UX8407AA quickstart](docs/new-system-quickstart.md) | One command, `bash scripts/duo-setup.sh`: every fix with the fewest restarts (2), guided checks and tests, resumes itself after restarts, keyboard pairing, power settings. |
| [Stage definitions](stages/README.md) | One file per feature; add a file to ship a new patch or improvement. |
| [UX8407AA feature stages](docs/ux8407aa-stages.md) | What each stage changes, its checks and its rollback. |
| [Recording a trial](docs/workflow.md) | A repeatable workflow and [templates](templates/README.md) for preserving results. |

---

<p align="center">
  <sub>Built around real observations, shared research and careful iteration.</sub><br />
  <sub><a href="assets/artwork/README.md">Original AI-generated concept artwork</a> · <a href="#top">Back to top ↑</a></sub>
</p>
