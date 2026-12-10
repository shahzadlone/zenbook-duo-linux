# ASUS Zenbook Duo · Linux

**For the easiest way to fix Linux issues on your Zenbook Duo, use the AI-assisted setup.** Paste the prompt below into any AI agent’s chat and follow its directions. It will help you identify what isn’t working, choose fixes for your model, and check the results. No need to clone the repository first.

```text
Help me set up Linux on my Zenbook Duo using https://github.com/shahzadlone/zenbook-duo-linux.
First check whether we’re on the Duo itself or on a computer preparing the installation.
Reuse an existing checkout or clone the repo if you have terminal access. Read AGENTS.md
and follow the README prompt for my situation. Verify my model before choosing fixes,
skip what already works, and ask before privileged changes, disk writes or restarts.
If you can’t run commands on my laptop, guide me one step at a time instead.
```

A **local terminal agent** can run the checks for you. A **chat-only assistant** can walk you through them; you run the commands and share the results. If it can’t open the link, give it the relevant prompt below and the [quickstart](docs/new-system-quickstart.md). Never put a password in chat.

![Zenbook Duo Linux field guide: identify, configure, verify](assets/artwork/guide-cover.svg)

## Choose your setup

**2026 UX8407AA · CachyOS · KDE Wayland** is the tested reference. The [2024 UX8406MA trial](machines/ux8406-family/README.md) is planned, not validated. Other models and distros can reuse the checks, **not** the 2026 patches by default.

## Prompt 1 — guide me from another computer

```text
I’m on a preparation computer, not the target laptop. Use the Zenbook Duo guide
at https://github.com/shahzadlone/zenbook-duo-linux and read AGENTS.md. Confirm my
laptop model, backup status and whether I want to keep Windows. Walk me through
image verification, USB creation, installation and first boot. Clearly label which
computer each command is for. Wait for my results before disk changes. Once Linux
boots on the Duo, help me continue there with Prompt 2.
```

## Prompt 2 — finish setup locally on the Linux laptop

```text
I’m on the installed laptop. Reuse or clone https://github.com/shahzadlone/zenbook-duo-linux,
read AGENTS.md and the quickstart, then verify my model, OS, kernel and session. On a
matching UX8407AA / CachyOS / KDE Wayland system, run bash scripts/duo-stage.sh verify
and bash scripts/duo-setup.sh --status. Guide me from bash scripts/duo-setup.sh --next.
On any other system, check stock behavior and model compatibility first. Skip working
features, explain sudo prompts before opening them, and offer saved preferences as
choices. Check actual behavior with me and resume from recorded state after a restart.
```

## What the setup fixes

| Symptom | What to check after setup |
| --- | --- |
| Lower screen switches off with the keyboard on a USB cable | [Only the pogo pins count as docked](docs/pogo-dock.md). Lift the keyboard: both screens on. Dock it: lower screen off. Plug it into a side port while lifted: both stay on. |
| Touch lands on the wrong screen or rotation is upside down | [Touch and rotation](docs/ux8407aa-stages.md): tap each panel, turn the laptop sideways, then back. |
| Brightness changes on only one OLED, or the pointer jumps at the hinge | [Display controls](docs/ux8407aa-stages.md#display) dim both panels; the [saved KDE layout](machines/ux8407aa-2026/saved-desktop.md) aligns their logical edges. |
| Keyboard stops typing after lifting or docking | [Secure pairing and handoff](docs/new-system-quickstart.md#secure-keyboard-pairing-and-recovery): type on Bluetooth, dock, and type on USB without pairing again. |
| Palm contact moves the pointer while typing | [Touchpad setup](docs/ux8407aa-stages.md#touchpad): type with your palm resting on the edge, then resume pointing. |
| Power profile doesn’t follow the charger | Compare the [saved power settings](machines/ux8407aa-2026/saved-desktop.md) on AC and battery; test lid sleep and wake on each. |

[See the keyboard handoff animation](assets/artwork/keyboard-handoff.gif) · [Known issues](docs/open-issues.md) · [Optional extras](docs/ux8407aa-stages.md#optional-extras-and-symptom-specific-fallbacks)

## Prefer no agent?

On the matching **2026 UX8407AA**, dock the keyboard and run this in a KDE terminal. If you already have the repository, open it and run only the last line.

```sh
git clone https://github.com/shahzadlone/zenbook-duo-linux.git
cd zenbook-duo-linux
bash scripts/duo-setup.sh
```

[Setup walkthrough](docs/new-system-quickstart.md) · [Agent installation help](docs/agent-setup.md) · [Hardware profiles](machines/) · [Installation journey](docs/journey/2026-11-03.md) · [Upstream hardware fixes](docs/research/burakgon-modules.md)
