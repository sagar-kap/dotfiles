# ==============================================================================
# update-all.ps1
#
# A maintenance script that updates all package managers and tools across
# both Windows and WSL Ubuntu in one run -- with an unreasonable amount of
# rizz: rainbow banner, typewriter greeting, a quip and a progress bar per
# step, an aura score, and a "deal with it" finale when everything passes.
#
# What it updates:
#   - PowerShell 7 (pwsh) via winget
#   - Scoop buckets (package index)
#   - All Scoop-installed apps (includes Node.js on Windows)
#   - Global npm packages on Windows (e.g. opencode, installed with npm -g)
#   - WSL Ubuntu packages (apt upgrade + dist-upgrade)
#   - Node.js LTS in WSL (via nvm)
#   - Homebrew packages in WSL (brew upgrade, if installed)
#
# It also checks if a new Ubuntu release is available and reminds
# you to upgrade manually if so.
#
# Every step is timed, and one failing step never stops the rest: you get a
# scoreboard at the end showing what passed (ATE), what was skipped (NAH),
# what needs a look (MID) and what failed (FLOP), plus an aura score:
# +1000 per ATE, -200 per MID, -1000 per FLOP.
#
# Usage:
#   Double-click update-all.bat  (recommended)
#   OR from a PowerShell terminal:
#   powershell -ExecutionPolicy Bypass -File update-all.ps1
#
# Notes:
#   - This script runs as Windows PowerShell 5.1 when launched via .bat.
#     pwsh 7 version is read by spawning a fresh subprocess after winget.
#   - Keep this file pure ASCII. Windows PowerShell 5.1 reads a .ps1 without
#     a BOM in the legacy ANSI code page, so emoji or box-drawing characters
#     would turn into mojibake (or break parsing).
#   - Step output is never captured, only streamed: winget/apt progress bars
#     and sudo password prompts behave exactly as if run by hand. Each step
#     reports its result through $script:StepStatus instead.
#   - The WSL bash script is written to a temp file inside WSL and then
#     executed. This keeps stdin free so sudo can prompt for a password
#     normally, while also avoiding all CRLF/quoting/escaping issues.
#   - The single-quoted PowerShell here-string @' '@ ensures zero
#     interpolation -- $PATH, $(), etc. reach bash exactly as written.
#   - The Ubuntu Pro / ESM advertisement is suppressed permanently on first
#     run by disabling two systemd services. These calls are idempotent.
#   - Homebrew steps are skipped gracefully if brew is not installed.
#   - Ubuntu release upgrades are intentionally NOT automated.
# ==============================================================================


# --- Stage setup --------------------------------------------------------------

$script:Results    = @()
$script:StepNo     = 0
$script:TotalSteps = 7
$script:StepStatus = 'OK'
$script:StepNote   = ''
$runClock          = [Diagnostics.Stopwatch]::StartNew()
$originalTitle     = $Host.UI.RawUI.WindowTitle

$script:Rainbow = @('Red', 'Yellow', 'Green', 'Cyan', 'Blue', 'Magenta')

# How each result is shown, and what it does to your aura.
$script:StatusStyle = @{
    OK   = @{ Label = ' ATE  '; Color = 'Green';    Aura = 1000  }
    SKIP = @{ Label = ' NAH  '; Color = 'DarkGray'; Aura = 0     }
    WARN = @{ Label = ' MID  '; Color = 'Yellow';   Aura = -200  }
    FAIL = @{ Label = ' FLOP '; Color = 'Red';      Aura = -1000 }
}

$script:AteQuips = @(
    'ate, no crumbs', 'clean', 'locked in', 'slay', 'understood the assignment',
    'W', 'built different', 'easy work', 'certified fresh', 'no notes'
)

# Prints text one character at a time, each in the next rainbow colour.
# $Offset shifts the starting colour, so stacked lines form a diagonal.
function Write-Rainbow {
    param(
        [string]$Text,
        [int]$Offset = 0
    )
    for ($i = 0; $i -lt $Text.Length; $i++) {
        Write-Host $Text[$i] -NoNewline -ForegroundColor $script:Rainbow[($i + $Offset) % $script:Rainbow.Count]
    }
    Write-Host ""
}

# Typewriter effect. Short delay so it reads as style, not as lag.
function Write-Typed {
    param(
        [string]$Text,
        [string]$Color = 'White',
        [int]$DelayMs = 12
    )
    foreach ($ch in $Text.ToCharArray()) {
        Write-Host $ch -NoNewline -ForegroundColor $Color
        Start-Sleep -Milliseconds $DelayMs
    }
    Write-Host ""
}

# Runs one step: prints a header with a progress bar and a quip, times it,
# and records how it went. The action reports a non-OK result by setting
# $script:StepStatus (OK / SKIP / WARN / FAIL) and optionally
# $script:StepNote. Call it as: Invoke-Step 'Name' -Vibe 'quip' { ... }
function Invoke-Step {
    param(
        [Parameter(Position = 0)][string]$Name,
        [Parameter(Position = 1)][scriptblock]$Action,
        [string]$Vibe
    )

    $script:StepNo++
    $script:StepStatus = 'OK'
    $script:StepNote   = ''
    $Host.UI.RawUI.WindowTitle = "update-all | [$($script:StepNo)/$($script:TotalSteps)] $Name | cooking..."

    $barWidth = 21
    $filled   = [int][math]::Round($barWidth * $script:StepNo / $script:TotalSteps)
    $bar      = ('=' * [math]::Max($filled - 1, 0)) + '>' + (' ' * ($barWidth - $filled))

    Write-Host ""
    Write-Host ("  [{0}/{1}] " -f $script:StepNo, $script:TotalSteps) -ForegroundColor Black -BackgroundColor Magenta -NoNewline
    Write-Host " $Name " -ForegroundColor White -NoNewline
    Write-Host "[" -ForegroundColor DarkGray -NoNewline
    Write-Host $bar -ForegroundColor $script:Rainbow[($script:StepNo - 1) % $script:Rainbow.Count] -NoNewline
    Write-Host "]" -ForegroundColor DarkGray
    if ($Vibe) { Write-Host "         > $Vibe" -ForegroundColor DarkMagenta }
    Write-Host ("  " + ("-" * 64)) -ForegroundColor DarkGray

    $clock = [Diagnostics.Stopwatch]::StartNew()
    try {
        . $Action
    } catch {
        $script:StepStatus = 'FAIL'
        $script:StepNote   = $_.Exception.Message
        Write-Host "  !! $($_.Exception.Message)" -ForegroundColor Red
    }
    $clock.Stop()
    $seconds = [math]::Round($clock.Elapsed.TotalSeconds, 1)

    # One-line verdict right under the step, so you don't have to wait
    # for the scoreboard to know how it went.
    $style  = $script:StatusStyle[$script:StepStatus]
    $quip   = switch ($script:StepStatus) {
        'OK'   { $script:AteQuips | Get-Random }
        'SKIP' { "skipped -- $($script:StepNote)" }
        'WARN' { "kinda mid -- $($script:StepNote)" }
        'FAIL' { "flopped -- $($script:StepNote)" }
    }
    Write-Host "  [" -NoNewline -ForegroundColor DarkGray
    Write-Host $style.Label -NoNewline -ForegroundColor $style.Color
    Write-Host "] $quip " -NoNewline -ForegroundColor $style.Color
    Write-Host "($($seconds)s)" -ForegroundColor DarkGray

    $script:Results += [pscustomobject]@{
        Step     = $Name
        Status   = $script:StepStatus
        Seconds  = $seconds
        Note     = $script:StepNote
    }
}

function Test-Command {
    param([string]$Name)
    [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}


# --- Banner -------------------------------------------------------------------

$banner = @'
   _   _ ____  ____    _  _____ _____       _    _     _
  | | | |  _ \|  _ \  / \|_   _| ____|     / \  | |   | |
  | | | | |_) | | | |/ _ \ | | |  _| _____ / _ \ | |   | |
  | |_| |  __/| |_| / ___ \| | | |__|_____/ ___ \| |___| |___
   \___/|_|   |____/_/   \_\_| |_____|   /_/   \_\_____|_____|
'@

$bannerLines = $banner -split "`r?`n"
Clear-Host
Write-Host ""
for ($i = 0; $i -lt $bannerLines.Count; $i++) {
    Write-Rainbow $bannerLines[$i] -Offset $i
    Start-Sleep -Milliseconds 60
}
Write-Host ""

$hour = (Get-Date).Hour
$greeting = if ($hour -lt 5) { "it's $(Get-Date -Format 'HH:mm'). Late-night maintenance arc. Respect." }
            elseif ($hour -lt 12) { "gm $env:USERNAME. Your machine is about to get its morning glow-up." }
            elseif ($hour -lt 18) { "afternoon, $env:USERNAME. Mid-day patch-up, let's cook." }
            else { "evening, $env:USERNAME. Updating before bed? Elite behaviour." }
Write-Typed "   $greeting" -Color Cyan
Write-Typed "   $($script:TotalSteps) steps. Windows + WSL. Zero crumbs left behind." -Color DarkCyan -DelayMs 8
Write-Host ("   {0}  |  {1}" -f $env:COMPUTERNAME, (Get-Date -Format 'ddd dd MMM yyyy, HH:mm')) -ForegroundColor DarkGray


# --- PowerShell ---------------------------------------------------------------
#
# Upgrades pwsh 7 via winget (the standard install path for most users).
# The running session is Windows PowerShell 5.1 when launched via .bat, so
# we read the pwsh 7 version by spawning a fresh subprocess before and after.

Invoke-Step 'PowerShell 7 (winget)' -Vibe 'checking if pwsh is still him' {
    $psBefore = & pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>$null
    if ($psBefore) {
        Write-Host "   Current pwsh: $psBefore" -ForegroundColor Gray
    } else {
        Write-Host "   pwsh not found -- it may not be installed yet." -ForegroundColor Yellow
    }

    winget upgrade --id Microsoft.PowerShell --silent --accept-source-agreements --accept-package-agreements
    $wingetExit = $LASTEXITCODE

    $psAfter = & pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>$null
    if ($psAfter -and $psBefore -and ($psAfter -ne $psBefore)) {
        Write-Host "   Updated: $psBefore -> $psAfter" -ForegroundColor Green
        Write-Host "   Restart this terminal to use the new version." -ForegroundColor Yellow
        $script:StepNote = "$psBefore -> $psAfter"
    } elseif ($psAfter) {
        Write-Host "   PowerShell 7 is up to date ($psAfter)." -ForegroundColor Green
        $script:StepNote = "already $psAfter"
    }

    # 0x8A15002B (-1978335189) = "no applicable upgrade": that's a win, not an error.
    if ($wingetExit -ne 0 -and $wingetExit -ne -1978335189 -and -not $psAfter) {
        $script:StepStatus = 'WARN'
        $script:StepNote   = "winget exit code $wingetExit"
    }
}


# --- Scoop --------------------------------------------------------------------

Invoke-Step 'Scoop buckets' -Vibe 'refreshing the plug' {
    if (-not (Test-Command 'scoop')) { $script:StepStatus = 'SKIP'; $script:StepNote = 'scoop not installed'; return }
    # Refresh bucket manifests so Scoop knows about the latest available versions
    scoop update
}

Invoke-Step 'Scoop apps' -Vibe 'every app getting a glow-up' {
    if (-not (Test-Command 'scoop')) { $script:StepStatus = 'SKIP'; $script:StepNote = 'scoop not installed'; return }
    # Update all installed Scoop apps
    scoop update *
}

Invoke-Step 'Scoop cleanup' -Vibe 'throwing out the old fits' {
    if (-not (Test-Command 'scoop')) { $script:StepStatus = 'SKIP'; $script:StepNote = 'scoop not installed'; return }
    # Remove old versions of apps that were updated (frees disk space)
    scoop cleanup *
    # Clear the download cache (installers Scoop kept after installing)
    scoop cache rm *
}


# --- Global npm packages (Windows) --------------------------------------------
#
# `scoop update *` upgrades Node.js itself, but never the packages installed
# into it with `npm install -g` (opencode, etc.). Those stay frozen at their
# first-install version unless updated here.

Invoke-Step 'Global npm packages (Windows)' -Vibe 'un-fossilising your npm -g packages' {
    if (-not (Test-Command 'npm')) { $script:StepStatus = 'SKIP'; $script:StepNote = 'npm not on PATH'; return }

    Write-Host "   Outdated before update:" -ForegroundColor Gray
    # `npm outdated` exits 1 when it finds something; that's expected here.
    npm outdated -g
    npm update -g
    if ($LASTEXITCODE -ne 0) {
        $script:StepStatus = 'WARN'
        $script:StepNote   = "npm exit code $LASTEXITCODE"
    }
}


# --- WSL Ubuntu ---------------------------------------------------------------
#
# Writes a bash script to /tmp/wsl-update.sh inside Ubuntu, executes it,
# then removes it. Writing to a file (rather than piping via stdin or using
# bash -c) keeps stdin connected to the terminal so sudo can prompt for a
# password normally, while avoiding all CRLF and quoting issues.
#
# Steps performed inside Ubuntu:
#   1. Suppress ESM nag         -- disable apt-news/esm-cache + pro config
#                                  (idempotent, no-ops after first run)
#   2. apt update               -- refresh package index
#   3. apt upgrade              -- upgrade installed packages
#   4. apt dist-upgrade         -- upgrade kernel + handle dependency changes
#   5. apt autoremove           -- remove obsolete packages
#   6. nvm install --lts        -- install/upgrade to the latest Node.js LTS
#   7. nvm use --lts            -- switch to it
#   8. brew update/upgrade/cleanup -- skipped gracefully if not installed

# Single-quoted @' '@ means PowerShell does zero interpolation.
$wslScript = @'
#!/bin/bash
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
'@

Invoke-Step 'WSL Ubuntu (apt + nvm + brew)' -Vibe 'the Linux side hits the gym (sudo may ask for your password, not sus)' {
    # Write script to a temp file inside WSL, run it, then clean up.
    # --cd ~ starts each invocation in the Linux home directory. Without it WSL
    # tries to translate the launching Windows CWD (e.g. C:\updateWithPS) into
    # /mnt/c/updateWithPS and chdir there, which prints a harmless but noisy
    # "chdir(...) failed 5" (access denied) before falling back to home.
    $wslScript | wsl -d Ubuntu --cd ~ -- bash -c "tr -d '\r' > /tmp/wsl-update.sh && chmod +x /tmp/wsl-update.sh"
    wsl -d Ubuntu --cd ~ -- bash /tmp/wsl-update.sh
    $wslExit = $LASTEXITCODE
    wsl -d Ubuntu --cd ~ -- bash -c "rm -f /tmp/wsl-update.sh"

    if ($wslExit -ne 0) {
        $script:StepStatus = 'FAIL'
        $script:StepNote   = "bash exit code $wslExit (scroll up for the apt/nvm error)"
    }
}


# --- Ubuntu Release Check -----------------------------------------------------
#
# Checks if a new Ubuntu release is available (e.g. 22.04 -> 24.04).
# Does NOT upgrade automatically -- release upgrades are interactive and
# can break things, so this just notifies you to do it manually when ready.

Invoke-Step 'Ubuntu release check' -Vibe 'is there a new Ubuntu era?' {
    $releaseCheck = wsl -d Ubuntu --cd ~ -- bash -c "sudo do-release-upgrade -c 2>&1"

    if ($releaseCheck -match "New release") {
        Write-Host "   !! A new Ubuntu release is available. Upgrade manually when ready:" -ForegroundColor Yellow
        Write-Host "      wsl -d Ubuntu -- sudo do-release-upgrade" -ForegroundColor Yellow
        $script:StepStatus = 'WARN'
        $script:StepNote   = 'new release available -- upgrade by hand'
    } else {
        Write-Host "   Ubuntu is up to date (no new release available)." -ForegroundColor Green
    }
}


# --- Scoreboard ---------------------------------------------------------------

$runClock.Stop()
$Host.UI.RawUI.WindowTitle = $originalTitle

Write-Host ""
Write-Host ""
Write-Rainbow "  ~~~ THE SCOREBOARD ~~~"
Write-Host ("  " + ("=" * 64)) -ForegroundColor DarkGray
$aura = 0
foreach ($r in $script:Results) {
    $style = $script:StatusStyle[$r.Status]
    $aura += $style.Aura
    Write-Host "  [" -NoNewline -ForegroundColor DarkGray
    Write-Host $style.Label -NoNewline -ForegroundColor $style.Color
    Write-Host "] " -NoNewline -ForegroundColor DarkGray
    Write-Host ("{0,-32}" -f $r.Step) -NoNewline
    Write-Host ("{0,7}s" -f $r.Seconds) -NoNewline -ForegroundColor DarkGray
    if ($r.Note) { Write-Host "   $($r.Note)" -ForegroundColor DarkGray } else { Write-Host "" }
}
Write-Host ("  " + ("=" * 64)) -ForegroundColor DarkGray
Write-Host "  ATE = done   NAH = skipped   MID = worth a look   FLOP = failed" -ForegroundColor DarkGray
Write-Host ""

$elapsed  = $runClock.Elapsed
$failures = @($script:Results | Where-Object { $_.Status -eq 'FAIL' }).Count
$warnings = @($script:Results | Where-Object { $_.Status -eq 'WARN' }).Count

Write-Host ("  Total time: {0}m {1:00}s" -f [math]::Floor($elapsed.TotalMinutes), $elapsed.Seconds) -ForegroundColor Gray
Write-Host "  Aura: " -NoNewline -ForegroundColor Gray
if ($aura -ge 0) { Write-Rainbow ("+{0}" -f $aura) } else { Write-Host $aura -ForegroundColor Red }
Write-Host ""

if ($failures -gt 0) {
    Write-Host "  Rank: aura debt." -ForegroundColor Red
    Write-Host "  $failures step(s) flopped. Scroll up, read the red, fix it, run it back." -ForegroundColor Red
    Write-Host ""
    Write-Host "  (._.)  it's giving broken." -ForegroundColor Red
} elseif ($warnings -gt 0) {
    Write-Host "  Rank: mid-tier maintenance arc." -ForegroundColor Yellow
    Write-Host "  Done, but $warnings thing(s) above are lowkey worth a look." -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  (-_-)  we take those." -ForegroundColor Yellow
} else {
    $hype = @(
        'Everything is fresh. Unreal aura.',
        'Patched, polished, and dangerously up to date.',
        'Zero outdated packages. Main character energy.',
        'Fresh like a clean install, minus the reinstall.',
        'All green. Your machine is in its prime era.',
        'Updated everything. No notes. Absolute cinema.',
        'Your PC just got rizz. Touch grass, you earned it.'
    )
    Write-Host "  Rank: sigma maintenance arc, COMPLETE." -ForegroundColor Green
    Write-Typed ("  " + ($hype | Get-Random)) -Color Green
    Write-Host ""

    # The finale: the shades come down. `r rewrites the same line each frame.
    $frames = @(
        '  ( -_-)                [o-o]',
        '  ( -_-)          [o-o]',
        '  ( -_-)    [o-o]',
        '  ( -_-)[o-o]',
        '  ([o-o])',
        '  ([o-o])  deal with it.'
    )
    foreach ($frame in $frames) {
        Write-Host ("`r" + $frame.PadRight(40)) -NoNewline -ForegroundColor Cyan
        Start-Sleep -Milliseconds 220
    }
    Write-Host ""
}
Write-Host ""
