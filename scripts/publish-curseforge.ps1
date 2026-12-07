<#
.SYNOPSIS
    Uploads a release ZIP to CurseForge through its upload API.

.DESCRIPTION
    Optional. Nothing in the build or test process needs this script, and it
    does nothing without credentials.

    Copied from the author's Kissing Boys addon, where it has uploaded
    releases since 2026-12-03 (with the curl token handling below). Use
    -DryRun first; see docs/RELEASE.md.

    The API token is read from the CF_API_TOKEN environment variable and is
    never written to disk, put on a command line or echoed. The upload needs
    curl 8.3 or newer.

.PARAMETER ProjectId
    Numeric CurseForge project id. Defaults to the CF_PROJECT_ID environment
    variable, then to the "## X-Curse-Project-ID" line of the TOC.

.PARAMETER Path
    The ZIP to upload. Defaults to dist/GuildListeningParty-<version>.zip.

.PARAMETER ReleaseType
    alpha, beta or release. Versions containing "alpha" or "beta" default to
    that type.

.PARAMETER GameVersion
    The Forever client version to tag the file with, as CurseForge names it.

.PARAMETER DryRun
    Show what would be uploaded without contacting CurseForge.
#>
[CmdletBinding()]
param(
    [string]$ProjectId = $env:CF_PROJECT_ID,
    [string]$Path,
    [ValidateSet('alpha', 'beta', 'release')][string]$ReleaseType,
    [string]$GameVersion = '1.60.1',
    [switch]$DryRun
)

. "$PSScriptRoot\common.ps1"

# CurseForge's game version type for World of Warcraft: Forever (the value
# the BigWigs packager uses). Confirm with an authenticated request to
# https://wow.curseforge.com/api/game/version-types if uploads are rejected.
$foreverVersionType = 88568

$version = Get-AddonVersion
# The project id is public and is recorded in the TOC, where CurseForge and
# addon managers also read it. CF_PROJECT_ID only exists to override it.
if (-not $ProjectId) { $ProjectId = (Get-TocInfo).Metadata['X-Curse-Project-ID'] }
if (-not $Path) { $Path = Join-Path $script:DistDir "$($script:AddonName)-$version.zip" }
if (-not (Test-Path -LiteralPath $Path)) { throw "Package not found: $Path. Run scripts\build.ps1 first." }
if (-not $ReleaseType) {
    if ($version -match 'alpha') { $ReleaseType = 'alpha' }
    elseif ($version -match 'beta') { $ReleaseType = 'beta' }
    else { $ReleaseType = 'release' }
}

# Changelog: the section of CHANGELOG.md for this version.
$changelog = "Guild Listening Party $version"
$changelogPath = Join-Path $script:RepoRoot 'CHANGELOG.md'
if (Test-Path -LiteralPath $changelogPath) {
    $text = [System.IO.File]::ReadAllText($changelogPath)
    $pattern = '(?ms)^## \[' + [regex]::Escape($version) + '\][^\n]*\n(.*?)(?=^## \[|^\[[^\]]+\]: |\z)'
    $match = [regex]::Match($text, $pattern)
    if ($match.Success) { $changelog = $match.Groups[1].Value.Trim() }
}

$metadata = [ordered]@{
    changelog     = $changelog
    changelogType = 'markdown'
    displayName   = "Guild Listening Party $version"
    gameVersions  = @()
    releaseType   = $ReleaseType
}

if ($DryRun) {
    Write-Step 'Dry run - nothing will be uploaded'
    Write-Host "  project id:   $(if ($ProjectId) { $ProjectId } else { '(not set)' })"
    Write-Host "  file:         $Path"
    Write-Host "  release type: $ReleaseType"
    Write-Host "  game version: $GameVersion (version type $foreverVersionType)"
    Write-Host "  token:        $(if ($env:CF_API_TOKEN) { 'present' } else { '(CF_API_TOKEN not set)' })"
    Write-Host '  changelog:'
    $changelog -split "`n" | ForEach-Object { Write-Host "    $_" }
    return
}

if (-not $ProjectId) { throw 'No project id. Pass -ProjectId, set CF_PROJECT_ID, or add "## X-Curse-Project-ID" to the TOC.' }
if ($ProjectId -notmatch '^\d+$') { throw "The project id must be numeric, got '$ProjectId'." }
if (-not $env:CF_API_TOKEN) { throw 'CF_API_TOKEN is not set. Create a token on the API tokens page of your CurseForge author account (see docs/RELEASE.md).' }

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$headers = @{ 'X-Api-Token' = $env:CF_API_TOKEN }

Write-Step 'Looking up the CurseForge game version id'
$versions = Invoke-RestMethod -Uri 'https://wow.curseforge.com/api/game/versions' -Headers $headers -Method Get
$matching = @($versions | Where-Object { $_.name -eq $GameVersion -and $_.gameVersionTypeID -eq $foreverVersionType })
if ($matching.Count -eq 0) {
    throw "CurseForge lists no game version '$GameVersion' for World of Warcraft: Forever (version type $foreverVersionType). Check the name on the upload page and pass -GameVersion."
}
$metadata.gameVersions = @($matching | ForEach-Object { [int]$_.id })
Write-Ok "Game version ids: $($metadata.gameVersions -join ', ')"

$curl = Get-Command curl.exe -ErrorAction SilentlyContinue
if (-not $curl) { $curl = Get-Command curl -CommandType Application -ErrorAction SilentlyContinue }
if (-not $curl) { throw 'curl was not found on PATH.' }
# curl reads the token from the environment itself ("--variable", curl 8.3 and
# newer). Do not pipe it to "--config -" instead: Windows PowerShell puts a
# byte order mark in front of piped text, and curl then rejects the option.
$curlBanner = [string](& $curl.Source --version | Select-Object -First 1)
if ($curlBanner -notmatch '^curl (\d+)\.(\d+)' -or [version]"$($Matches[1]).$($Matches[2])" -lt [version]'8.3') {
    throw "curl 8.3 or newer is needed for the upload; found '$curlBanner' at $($curl.Source)."
}

$metadataFile = [System.IO.Path]::GetTempFileName()
try {
    $json = $metadata | ConvertTo-Json -Depth 5 -Compress
    [System.IO.File]::WriteAllText($metadataFile, $json, (New-Object System.Text.UTF8Encoding($false)))

    Write-Step "Uploading to CurseForge project $ProjectId"
    $url = "https://wow.curseforge.com/api/projects/$ProjectId/upload-file"
    # "%CF_API_TOKEN" names the environment variable; the value is expanded
    # inside curl, so it appears neither on a command line nor in a file.
    $output = & $curl.Source --silent --show-error --fail-with-body `
        --variable '%CF_API_TOKEN' `
        --expand-header 'X-Api-Token: {{CF_API_TOKEN:trim}}' `
        -F "metadata=<$metadataFile" `
        -F "file=@$Path" `
        $url
    if ($LASTEXITCODE -ne 0) { throw "Upload failed: $output" }
    Write-Ok "Uploaded. CurseForge answered: $output"
} finally {
    Remove-Item -LiteralPath $metadataFile -Force -ErrorAction SilentlyContinue
}
