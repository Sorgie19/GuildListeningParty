# Shared helpers for the development scripts. Dot-source this file:
#   . "$PSScriptRoot\common.ps1"
#
# Works in Windows PowerShell 5.1 and in PowerShell 7+.

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:AddonName = 'GuildListeningParty'
$script:AddonDir = Join-Path $script:RepoRoot $script:AddonName
$script:ToolsDir = Join-Path $script:RepoRoot '.tools'
$script:DistDir = Join-Path $script:RepoRoot 'dist'

function Write-Step([string]$Message) {
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Write-Ok([string]$Message) {
    Write-Host "    $Message" -ForegroundColor Green
}

# Finds a development tool: first in the project-local .tools folder (filled
# by scripts/setup-dev.ps1), then on PATH. Returns $null when it is missing.
function Find-Tool {
    param([string[]]$Names, [string[]]$LocalPaths = @())
    foreach ($relative in $LocalPaths) {
        $candidate = Join-Path $script:ToolsDir $relative
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    foreach ($name in $Names) {
        $command = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command) { return $command.Source }
    }
    return $null
}

function Get-RequiredTool {
    param([string]$Label, [string[]]$Names, [string[]]$LocalPaths = @())
    $tool = Find-Tool -Names $Names -LocalPaths $LocalPaths
    if (-not $tool) {
        throw "$Label was not found. Run scripts\setup-dev.ps1 (Windows) or install it and put it on PATH. See CONTRIBUTING.md."
    }
    return $tool
}

function Get-Lua { Get-RequiredTool 'Lua 5.1' @('lua5.1', 'lua51', 'lua') @('lua\lua5.1.exe') }
function Get-Luac { Get-RequiredTool 'luac 5.1' @('luac5.1', 'luac51', 'luac') @('lua\luac5.1.exe') }
function Get-Luacheck { Get-RequiredTool 'luacheck' @('luacheck') @('bin\luacheck.exe') }
function Get-StyLua { Get-RequiredTool 'StyLua' @('stylua') @('bin\stylua.exe') }

# Reads the addon TOC. Returns metadata (hashtable) and the listed files.
function Get-TocInfo {
    $tocPath = Join-Path $script:AddonDir "$($script:AddonName).toc"
    if (-not (Test-Path -LiteralPath $tocPath)) { throw "TOC not found: $tocPath" }
    $metadata = @{}
    $files = New-Object System.Collections.Generic.List[string]
    foreach ($line in [System.IO.File]::ReadAllLines($tocPath)) {
        if ($line -match '^##\s*([^:]+):\s*(.*?)\s*$') {
            $metadata[$Matches[1]] = $Matches[2]
        } elseif ($line -notmatch '^\s*#' -and $line.Trim().Length -gt 0) {
            $files.Add($line.Trim().Replace('\', '/'))
        }
    }
    return [pscustomobject]@{ Path = $tocPath; Metadata = $metadata; Files = $files }
}

function Get-AddonVersion {
    $version = (Get-TocInfo).Metadata['Version']
    if (-not $version) { throw 'The TOC has no "## Version" line.' }
    return $version
}

# Runs an external program and fails when it exits with a non-zero status.
function Invoke-Checked {
    param([string]$FilePath, [string[]]$Arguments)
    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$(Split-Path -Leaf $FilePath) exited with status $LASTEXITCODE."
    }
}
