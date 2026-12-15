#!/usr/bin/env bash
# ==============================================================================
# wsl-update.sh
#
# The Linux half of update-all: run inside WSL Ubuntu by update-all.ps1,
# which copies it to /tmp/wsl-update.sh, runs it and deletes it again.
# Keep it next to update-all.ps1.
#
# Steps:
#   1. Suppress ESM nag         -- disable apt-news/esm-cache + pro config
#                                  (idempotent, no-ops after first run)
#   2. apt update               -- refresh package index
#   3. apt upgrade              -- upgrade installed packages
#   4. apt dist-upgrade         -- upgrade kernel + handle dependency changes
#   5. apt autoremove           -- remove obsolete packages
#   6. nvm install --lts        -- install/upgrade to the latest Node.js LTS
#   7. nvm use --lts            -- switch to it
#   8. brew update/upgrade/cleanup -- skipped gracefully if not installed
#
# Linted by shellcheck through pre-commit, locally and in CI.
# ==============================================================================

# No `set -u`: nvm.sh reads unset variables and would abort.
set -e

# Suppress Ubuntu Pro / ESM advertisement permanently.
# apt -qq intentionally does NOT suppress this (confirmed Ubuntu bug #1992026).
# Disabling these two services is the correct permanent fix.
sudo systemctl disable --now apt-news.service esm-cache.service 2>/dev/null || true
sudo pro config set apt_news=false 2>/dev/null || true

# Update packages
sudo apt update -q
sudo apt upgrade -y
sudo apt dist-upgrade -y
sudo apt autoremove -y

# Node.js via nvm
# shellcheck source=/dev/null
source ~/.nvm/nvm.sh
nvm install --lts
nvm use --lts

# Homebrew
# Added to PATH explicitly -- non-interactive shell skips ~/.bashrc
export PATH="/home/linuxbrew/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/sbin:$PATH"
if command -v brew > /dev/null 2>&1; then
    # Each brew step is guarded with `|| true` so a single broken upstream
    # formula/cask definition (e.g. a cask shipped with a nil sha256) cannot
    # abort the whole script via `set -e`.
    #
    # Formulae and casks are upgraded SEPARATELY on purpose: a bare
    # `brew upgrade` evaluates every installed cask up front, so one invalid
    # cask definition makes it error out before upgrading anything at all.
    # Splitting them means a broken cask only blocks the cask step -- all
    # outdated formulae still upgrade.
    brew update || true
    brew upgrade --formula || true
    brew upgrade --cask || true
    brew cleanup || true
else
    echo "   Homebrew not found in WSL -- skipping brew update."
fi
