<#
.SYNOPSIS
    Runs every check: lint, tests, the song library, build and package validation.
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\common.ps1"

& "$PSScriptRoot\lint.ps1"
& "$PSScriptRoot\test.ps1"

Write-Step 'Song library'
Push-Location $script:RepoRoot
try {
    Invoke-Checked (Get-RequiredTool 'Node.js' @('node')) @('scripts/library.mjs', 'check')
} finally {
    Pop-Location
}

# The testing switch lets every guild member DJ whatever their rank. Nothing
# is wrong with it; it just must not go out to a guild by accident.
$owners = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'GuildListeningParty\Data\Owners.lua') -Raw
if ($owners -match '(?m)^ns\.EVERYONE_MAY_DJ\s*=\s*true') {
    Write-Host 'note  the testing switch is ON: every guild member may DJ (GuildListeningParty/Data/Owners.lua, EVERYONE_MAY_DJ)' -ForegroundColor Yellow
}

& "$PSScriptRoot\build.ps1" -CheckReproducible
& "$PSScriptRoot\validate-package.ps1"

Write-Step 'All checks passed'
