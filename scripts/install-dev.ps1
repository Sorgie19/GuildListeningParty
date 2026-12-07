<#
.SYNOPSIS
    Installs (or removes) the addon in a local World of Warcraft: Forever
    client for development and testing.

.DESCRIPTION
    Places the addon at <WoW>\_forever_\Interface\AddOns\GuildListeningParty.

    -Mode Copy (default) copies the files; run the script again after every
    change. -Mode Link creates a directory junction to the repository's
    GuildListeningParty folder instead, so edits are picked up by /reload
    (an addon manager may remove such a link).

    The game only finds new files, songs included, after a full restart.

    An existing copy made by this script is updated in place, file by file,
    and files that did not change are left untouched. The game may be running
    and holding a song open, so nothing is deleted first.

    The WoW folder is taken from, in order: -WowPath, the WOW_FOREVER_PATH
    environment variable, scripts\local.config.psd1 (git-ignored), and the
    usual install locations. It is the folder that contains _forever_.

    Safety: an existing GuildListeningParty addon folder that this script did
    not create is never overwritten or deleted. With -Force it is renamed to
    GuildListeningParty.backup-<timestamp> first. Saved settings live in the
    WTF folder and are not touched either way.

.PARAMETER WowPath
    The World of Warcraft folder (the one containing _forever_).

.PARAMETER Mode
    Copy (default) or Link (junction).

.PARAMETER Uninstall
    Remove a development installation created by this script.

.PARAMETER Force
    Move an existing addon folder aside instead of stopping.

.EXAMPLE
    .\scripts\install-dev.ps1 -WowPath "D:\Games\World of Warcraft"

.EXAMPLE
    .\scripts\install-dev.ps1 -Uninstall
#>
[CmdletBinding()]
param(
    [string]$WowPath,
    [ValidateSet('Link', 'Copy')][string]$Mode = 'Copy',
    [switch]$Uninstall,
    [switch]$Force
)

. "$PSScriptRoot\common.ps1"

$marker = '.guildlisteningparty-dev-install'

function Resolve-WowPath {
    $candidates = New-Object System.Collections.Generic.List[string]
    if ($WowPath) { $candidates.Add($WowPath) }
    if ($env:WOW_FOREVER_PATH) { $candidates.Add($env:WOW_FOREVER_PATH) }
    $configPath = Join-Path $PSScriptRoot 'local.config.psd1'
    if (Test-Path -LiteralPath $configPath) {
        $config = Import-PowerShellDataFile -LiteralPath $configPath
        if ($config.WowPath) { $candidates.Add($config.WowPath) }
    }
    $explicit = $candidates.Count
    foreach ($base in @(${env:ProgramFiles(x86)}, $env:ProgramFiles, 'C:\Games', 'D:\Games', 'C:', 'D:')) {
        if ($base) { $candidates.Add((Join-Path $base 'World of Warcraft')) }
    }
    $index = 0
    foreach ($candidate in $candidates) {
        $index++
        if (Test-Path -LiteralPath (Join-Path $candidate '_forever_')) { return $candidate }
        if ($index -le $explicit) {
            throw "No _forever_ folder found in '$candidate'. Point -WowPath at the folder that contains _forever_."
        }
    }
    throw @'
Could not find a World of Warcraft: Forever installation.
Tell the script where it is in one of these ways:
  .\scripts\install-dev.ps1 -WowPath "D:\Games\World of Warcraft"
  $env:WOW_FOREVER_PATH = "D:\Games\World of Warcraft"
  create scripts\local.config.psd1 containing:  @{ WowPath = 'D:\Games\World of Warcraft' }
'@
}

function Test-ReparsePoint([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    return [bool]($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)
}

# Removes a junction without touching what it points at.
function Remove-Link([string]$Path) {
    [System.IO.Directory]::Delete($Path, $false)
}

$wow = Resolve-WowPath
$addons = Join-Path $wow '_forever_\Interface\AddOns'
$target = Join-Path $addons $script:AddonName
Write-Step "World of Warcraft: $wow"

if ($Uninstall) {
    if (-not (Test-Path -LiteralPath $target)) {
        Write-Ok 'Nothing to remove: the addon is not installed there.'
        return
    }
    if (Test-ReparsePoint $target) {
        Remove-Link $target
        Write-Ok "Removed the link $target (the repository was not touched)"
    } elseif (Test-Path -LiteralPath (Join-Path $target $marker)) {
        Remove-Item -LiteralPath $target -Recurse -Force
        Write-Ok "Removed the development copy $target"
    } else {
        throw "'$target' was not created by this script (it may be a CurseForge install), so it was left alone. Delete it yourself if you really want it gone."
    }
    Write-Host 'Your saved settings (WTF\...\SavedVariables\GuildListeningParty.lua) were not touched.'
    return
}

if (-not (Test-Path -LiteralPath $addons)) {
    New-Item -ItemType Directory -Force -Path $addons | Out-Null
}

$updateInPlace = $false
if (Test-Path -LiteralPath $target) {
    if (Test-ReparsePoint $target) {
        Remove-Link $target
        Write-Ok 'Replaced an existing development link'
    } elseif (Test-Path -LiteralPath (Join-Path $target $marker)) {
        if ($Mode -eq 'Copy') {
            $updateInPlace = $true
        } else {
            Remove-Item -LiteralPath $target -Recurse -Force
            Write-Ok 'Replaced an existing development copy'
        }
    } elseif ($Force) {
        $backup = "$target.backup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        Move-Item -LiteralPath $target -Destination $backup
        Write-Host "    The existing addon folder was moved to $backup" -ForegroundColor Yellow
        Write-Host '    Move that backup out of the AddOns folder, or the game will list it as a second addon.' -ForegroundColor Yellow
    } else {
        throw "An addon folder already exists at '$target' and was not created by this script. Re-run with -Force to move it aside (nothing is deleted), or remove it yourself."
    }
}

if ($Mode -eq 'Link') {
    New-Item -ItemType Junction -Path $target -Target $script:AddonDir | Out-Null
    Write-Ok "Linked $target -> $($script:AddonDir)"
} elseif ($updateInPlace) {
    # 92 and 47 are the backslash and the forward slash.
    $sourceRoot = $script:AddonDir.TrimEnd([char]92, [char]47)
    $targetRoot = $target.TrimEnd([char]92, [char]47)
    $wanted = @{}
    $failed = New-Object System.Collections.Generic.List[string]
    $changed = 0
    foreach ($file in Get-ChildItem -LiteralPath $sourceRoot -Recurse -File) {
        $relative = $file.FullName.Substring($sourceRoot.Length + 1)
        $wanted[$relative.ToLowerInvariant()] = $true
        $destination = Join-Path $targetRoot $relative
        $folder = Split-Path -Parent $destination
        if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Force -Path $folder | Out-Null }
        if (Test-Path -LiteralPath $destination) {
            $same = ((Get-Item -LiteralPath $destination).Length -eq $file.Length) -and
                ((Get-FileHash -LiteralPath $destination).Hash -eq (Get-FileHash -LiteralPath $file.FullName).Hash)
            if ($same) { continue }
        }
        try {
            Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
            $changed++
        } catch {
            $failed.Add($relative)
        }
    }
    foreach ($file in Get-ChildItem -LiteralPath $targetRoot -Recurse -File) {
        $relative = $file.FullName.Substring($targetRoot.Length + 1)
        if ($relative -ne $marker -and -not $wanted.ContainsKey($relative.ToLowerInvariant())) {
            try {
                Remove-Item -LiteralPath $file.FullName -Force
                $changed++
            } catch {
                $failed.Add($relative)
            }
        }
    }
    if ($failed.Count -gt 0) {
        throw "Could not update: $($failed -join ', '). The game may be using them; close it and run this again."
    }
    Write-Ok "Updated the copy at $target ($changed file(s) changed)"
} else {
    Copy-Item -LiteralPath $script:AddonDir -Destination $target -Recurse
    Set-Content -LiteralPath (Join-Path $target $marker) -Value 'Created by scripts/install-dev.ps1' -Encoding ASCII
    Write-Ok "Copied the addon to $target"
}

Write-Host 'Restart the game completely (new files are only found at startup), then type /glp.'
