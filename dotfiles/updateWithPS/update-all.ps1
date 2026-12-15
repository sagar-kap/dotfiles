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
# Files (keep all three in one folder, e.g. C:\updateWithPS):
#   update-all.bat   double-click launcher
#   update-all.ps1   this script: the Windows steps and the show
#   wsl-update.sh    the Linux steps, run inside WSL Ubuntu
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
#   - The steps live in one table ($steps). Add a step there and the
#     counter, progress bar and scoreboard pick it up automatically.
#   - The Linux half lives in wsl-update.sh next to this file, so shellcheck
#     can lint it. It's copied into WSL as a temp file and executed, which
#     keeps stdin free so sudo can prompt for a password normally.
#   - Homebrew steps are skipped gracefully if brew is not installed.
#   - Ubuntu release upgrades are intentionally NOT automated.
# ==============================================================================


# --- Stage setup --------------------------------------------------------------

$script:Results    = @()
$script:StepNo     = 0
$script:TotalSteps = 0     # set from the step table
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


# --- The steps ----------------------------------------------------------------
#
# Every step is one entry: Name, Vibe (the quip under its header) and Action.
# Order here is run order, and the step count comes from this table, so the
# [n/N] counter and the progress bar can never drift. To add a step, add an
# entry. That's it.
#
# An Action reports a non-OK result by setting $script:StepStatus
# (SKIP / WARN / FAIL) and optionally $script:StepNote.

$steps = @(

    # Upgrades pwsh 7 via winget (the standard install path for most users).
    # The running session is Windows PowerShell 5.1 when launched via .bat, so
    # we read the pwsh 7 version by spawning a fresh subprocess before and after.
    @{
        Name   = 'PowerShell 7 (winget)'
        Vibe   = 'checking if pwsh is still him'
        Action = {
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
    }

    # Refresh bucket manifests so Scoop knows about the latest available versions.
    @{
        Name   = 'Scoop buckets'
        Vibe   = 'refreshing the plug'
        Action = {
            if (-not (Test-Command 'scoop')) { $script:StepStatus = 'SKIP'; $script:StepNote = 'scoop not installed'; return }
            scoop update
        }
    }

    # Update all installed Scoop apps (includes Node.js on Windows).
    @{
        Name   = 'Scoop apps'
        Vibe   = 'every app getting a glow-up'
        Action = {
            if (-not (Test-Command 'scoop')) { $script:StepStatus = 'SKIP'; $script:StepNote = 'scoop not installed'; return }
            scoop update *
        }
    }

    # Remove old versions of updated apps and the installer cache.
    @{
        Name   = 'Scoop cleanup'
        Vibe   = 'throwing out the old fits'
        Action = {
            if (-not (Test-Command 'scoop')) { $script:StepStatus = 'SKIP'; $script:StepNote = 'scoop not installed'; return }
            scoop cleanup *
            scoop cache rm *
        }
    }

    # `scoop update *` upgrades Node.js itself, but never the packages installed
    # into it with `npm install -g` (opencode, etc.). Those stay frozen at their
    # first-install version unless updated here.
    @{
        Name   = 'Global npm packages (Windows)'
        Vibe   = 'un-fossilising your npm -g packages'
        Action = {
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
    }

    # Runs wsl-update.sh (apt + nvm + brew, see that file) inside Ubuntu.
    # It's copied to /tmp/wsl-update.sh, run as a file and deleted. Running a
    # file (rather than piping into bash) keeps stdin on the terminal so sudo
    # can prompt for a password normally; `tr -d '\r'` makes it immune to
    # CRLF line endings from a Windows checkout.
    #
    # --cd ~ starts each invocation in the Linux home directory. Without it WSL
    # tries to translate the launching Windows CWD (e.g. C:\updateWithPS) into
    # /mnt/c/updateWithPS and chdir there, which prints a harmless but noisy
    # "chdir(...) failed 5" (access denied) before falling back to home.
    @{
        Name   = 'WSL Ubuntu (apt + nvm + brew)'
        Vibe   = 'the Linux side hits the gym (sudo may ask for your password, not sus)'
        Action = {
            $wslScriptPath = Join-Path $PSScriptRoot 'wsl-update.sh'
            if (-not (Test-Path $wslScriptPath)) {
                $script:StepStatus = 'FAIL'
                $script:StepNote   = 'wsl-update.sh is missing -- keep it next to update-all.ps1'
                return
            }

            Get-Content -Raw $wslScriptPath | wsl -d Ubuntu --cd ~ -- bash -c "tr -d '\r' > /tmp/wsl-update.sh && chmod +x /tmp/wsl-update.sh"
            wsl -d Ubuntu --cd ~ -- bash /tmp/wsl-update.sh
            $wslExit = $LASTEXITCODE
            wsl -d Ubuntu --cd ~ -- bash -c "rm -f /tmp/wsl-update.sh"

            if ($wslExit -ne 0) {
                $script:StepStatus = 'FAIL'
                $script:StepNote   = "bash exit code $wslExit (scroll up for the apt/nvm error)"
            }
        }
    }

    # Checks if a new Ubuntu release is available (e.g. 22.04 -> 24.04).
    # Does NOT upgrade automatically -- release upgrades are interactive and
    # can break things, so this just tells you to do it by hand when ready.
    @{
        Name   = 'Ubuntu release check'
        Vibe   = 'is there a new Ubuntu era?'
        Action = {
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
    }
)

$script:TotalSteps = $steps.Count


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


# --- Run it -------------------------------------------------------------------

foreach ($step in $steps) {
    Invoke-Step $step.Name $step.Action -Vibe $step.Vibe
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
