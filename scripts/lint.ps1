<#
.SYNOPSIS
    Checks Lua syntax, runs luacheck and verifies formatting.

.PARAMETER Fix
    Rewrite files with StyLua instead of only checking the formatting.
#>
[CmdletBinding()]
param([switch]$Fix)

. "$PSScriptRoot\common.ps1"

$luac = Get-Luac
$luacheck = Get-Luacheck
$stylua = Get-StyLua
$sourceDirs = @('GuildListeningParty', 'tests')

Push-Location $script:RepoRoot
try {
    Write-Step 'Lua 5.1 syntax'
    $luaFiles = foreach ($dir in $sourceDirs) {
        Get-ChildItem -LiteralPath $dir -Recurse -Filter *.lua -File | ForEach-Object { $_.FullName }
    }
    foreach ($file in $luaFiles) {
        & $luac -p $file
        if ($LASTEXITCODE -ne 0) { throw "Syntax error in $file" }
    }
    Write-Ok "$(@($luaFiles).Count) files parse"

    if ($Fix) {
        Write-Step 'StyLua (formatting files)'
        Invoke-Checked $stylua $sourceDirs
    } else {
        Write-Step 'StyLua (checking formatting)'
        Invoke-Checked $stylua (@('--check') + $sourceDirs)
    }

    Write-Step 'luacheck'
    Invoke-Checked $luacheck @('.', '--no-color', '-q')
    Write-Ok 'Lint passed'
} finally {
    Pop-Location
}
