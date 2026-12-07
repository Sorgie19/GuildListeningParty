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

# The companion app and its sign-in server (docs/BRIDGE.md). The app's tests
# need its packages (npm install in companion/); the server's need nothing.
Write-Step 'Companion app and sign-in server'
$node = Get-RequiredTool 'Node.js' @('node')
foreach ($folder in @('companion', 'server')) {
    $dir = Join-Path $script:RepoRoot $folder
    if ($folder -eq 'companion' -and -not (Test-Path -LiteralPath (Join-Path $dir 'node_modules'))) {
        Write-Host 'note  companion/node_modules is missing: run npm install in companion/ to test the app' -ForegroundColor Yellow
        continue
    }
    Push-Location $dir
    try {
        Invoke-Checked $node @('--test', 'test/*.test.js')
    } finally {
        Pop-Location
    }
}

& "$PSScriptRoot\build.ps1" -CheckReproducible
& "$PSScriptRoot\validate-package.ps1"

Write-Step 'All checks passed'
