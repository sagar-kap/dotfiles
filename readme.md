<div align="center">

# ⚡ dotfiles

**One double-click to update everything. One prompt that looks this good. Zero excuses.**

My Windows + WSL setup: an update script that patches the whole machine,
a Starship prompt with taste, and a Windows Terminal config that doesn't hurt to look at.

![Windows](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?logo=windows&logoColor=white)
![WSL](https://img.shields.io/badge/WSL-Ubuntu-E95420?logo=ubuntu&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%2B%207-5391FE?logo=powershell&logoColor=white)
![Starship](https://img.shields.io/badge/prompt-Starship-DD0B78?logo=starship&logoColor=white)
[![CI](https://github.com/sagar-kap/dotfiles/actions/workflows/ci.yml/badge.svg)](https://github.com/sagar-kap/dotfiles/actions/workflows/ci.yml)
![vibes](https://img.shields.io/badge/vibes-immaculate-8A2BE2)

</div>

---

## 🧳 What's in the bag

| File | What it does |
| --- | --- |
| [`dotfiles/updateWithPS/update-all.ps1`](dotfiles/updateWithPS/update-all.ps1) | Updates Windows **and** WSL in one run, then shows a scoreboard |
| [`dotfiles/updateWithPS/wsl-update.sh`](dotfiles/updateWithPS/wsl-update.sh) | The Linux half: apt, nvm and Homebrew, run inside WSL |
| [`dotfiles/updateWithPS/update-all.bat`](dotfiles/updateWithPS/update-all.bat) | Double-click launcher, because Windows won't run a `.ps1` by double-click |
| [`dotfiles/starship.toml`](dotfiles/starship.toml) | The prompt: OS icon, `user @ host`, directory, git branch and status |
| [`dotfiles/windows-terminal-settings.json`](dotfiles/windows-terminal-settings.json) | Windows Terminal: BirdsOfParadise colours, CaskaydiaCove Nerd Font, Ubuntu as the default profile |

---

## 🔄 update-all: the main character

Double-click `update-all.bat` and go make a coffee. When you're back, everything is up to date:

| Where | What gets updated |
| --- | --- |
| 🪟 Windows | PowerShell 7 (winget), Scoop buckets, every Scoop app, and global npm packages (`npm -g`) |
| 🐧 WSL Ubuntu | `apt upgrade` + `dist-upgrade` + `autoremove`, Node.js LTS through nvm, Homebrew formulae and casks |
| 🔍 Check | Tells you when a new Ubuntu release is out, but **never** upgrades it for you |

It doesn't just update things, it does it with **rizz**:

- 🌈 a rainbow banner and a typewriter greeting that knows what time it is
- 📊 a numbered progress bar and a quip on every step (*"checking if pwsh is still him"*)
- ✅ an instant verdict after each step: **ATE**, **NAH** (skipped), **MID** (worth a look) or **FLOP**
- 🧮 an **aura score** at the end: +1000 per ATE, -200 per MID, -1000 per FLOP
- 😎 a "deal with it" finale when everything passes

One failing step never takes the rest down with it. The run ends with a scoreboard, roughly like this:

```text
  ~~~ THE SCOREBOARD ~~~
  ================================================================
  [ ATE  ] PowerShell 7 (winget)               6.1s   already 7.5.4
  [ ATE  ] Scoop buckets                       3.8s
  [ ATE  ] Scoop apps                         41.2s
  [ ATE  ] Scoop cleanup                       2.0s
  [ ATE  ] Global npm packages (Windows)      12.7s
  [ ATE  ] WSL Ubuntu (apt + nvm + brew)     188.4s
  [ ATE  ] Ubuntu release check                4.9s
  ================================================================
  ATE = done   NAH = skipped   MID = worth a look   FLOP = failed

  Total time: 4m 19s
  Aura: +7000

  Rank: sigma maintenance arc, COMPLETE.
  Updated everything. No notes. Absolute cinema.

  ([o-o])  deal with it.
```

### Setup

1. Put all three files from `dotfiles/updateWithPS/` (`update-all.bat`, `update-all.ps1` and `wsl-update.sh`)
   in one folder, for example `C:\updateWithPS`.
2. Optional, but it's the move: pin a shortcut to `update-all.bat` on your desktop.
3. Double-click it. `sudo` will ask for your WSL password once.

Skips what you don't have: no Scoop, no npm or no Homebrew just means that step shows `NAH`.
It expects a WSL distro named `Ubuntu`.

> **Heads-up for editors:** keep `update-all.ps1` **pure ASCII**. Windows PowerShell 5.1
> (what the `.bat` launches) reads it in the old ANSI code page, so one emoji in there
> and the whole script falls apart. The emoji stay in this README. 😌

---

## 🚀 Starship prompt

```text
 you @ battlestation …/dotfiles via  main
```

OS icon, user, host, the current folder (shortened to its last part), git branch and git status.
Nothing you don't need.

1. Install [Starship](https://starship.rs) and a [Nerd Font](https://www.nerdfonts.com/)
   (CaskaydiaCove matches the terminal config). Without a Nerd Font the icons turn into boxes.
2. Copy `dotfiles/starship.toml` to `~/.config/starship.toml`.
3. Add `eval "$(starship init bash)"` to `~/.bashrc`, or the line for your shell.

---

## 🖥️ Windows Terminal

BirdsOfParadise colours, CaskaydiaCove Nerd Font at size 11, Ubuntu opens by default.

Back up your current settings first, then paste `dotfiles/windows-terminal-settings.json` into
**Settings → Open JSON file**. The profile IDs are standard, but your list of profiles may differ:
drop the ones you don't have installed.

---

## 🛠️ Hacking on this repo

```bash
task   # installs the pre-commit and commit-msg hooks
```

Commits are linted by [crisp](https://github.com/Weburz/crisp): Conventional Commits, and the subject
line has to be **50 characters or less**. It's strict, so keep it short.

**Adding a step to update-all?** Add one entry to the `$steps` table in `update-all.ps1`: a name, a
vibe and an action. The counter, progress bar and scoreboard pick it up on their own.

**CI** runs on every PR, and `main` only accepts PRs that pass it:

| Check | What it checks |
| --- | --- |
| pre-commit hooks | whitespace, YAML, private keys, and **shellcheck** on `wsl-update.sh` |
| update-all.ps1 (powershell) | under Windows PowerShell 5.1: pure ASCII, parses, PSScriptAnalyzer |
| update-all.ps1 (pwsh) | the same, under PowerShell 7 |

Dependabot keeps the GitHub Actions and pre-commit hooks up to date with monthly PRs.

Licensed under [MIT](LICENSE).

---

<div align="center">

**Your machine, but in its prime era.** ✨

</div>
