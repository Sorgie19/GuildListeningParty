<#
.SYNOPSIS
    Runs the offline test suite.

.DESCRIPTION
    Executes tests/run.lua with Lua 5.1 against mocked WoW APIs. These are
    not in-game tests; see docs/TESTING.md for the live-client checklist.

.PARAMETER Filter
    Only run test files whose name contains this text (for example "radar").

.PARAMETER VerboseOutput
    List passing tests as well as failures.
#>
[CmdletBinding()]
param([string]$Filter, [switch]$VerboseOutput)

. "$PSScriptRoot\common.ps1"

$lua = Get-Lua
$arguments = @('tests/run.lua')
if ($VerboseOutput) { $arguments += '-v' }
if ($Filter) { $arguments += $Filter }

Push-Location $script:RepoRoot
try {
    Write-Step 'Running tests'
    Invoke-Checked $lua $arguments
} finally {
    Pop-Location
}
