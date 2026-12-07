<#
.SYNOPSIS
    Builds the installable release ZIP: dist/GuildListeningParty-<version>.zip

.DESCRIPTION
    Packages the GuildListeningParty folder (the code and the songs) into a ZIP
    whose only top-level entry is GuildListeningParty/. No credentials or network access are
    needed.

    The build is deterministic: entries are sorted, paths use forward
    slashes and every entry carries the same timestamp, so building the same
    commit twice on the same platform yields a byte-identical file. The
    timestamp comes from SOURCE_DATE_EPOCH when set, otherwise from the last
    commit, otherwise from a fixed date.

.PARAMETER CheckReproducible
    Build twice and fail unless both archives are identical.
#>
[CmdletBinding()]
param([switch]$CheckReproducible)

. "$PSScriptRoot\common.ps1"

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$version = Get-AddonVersion
$zipPath = Join-Path $script:DistDir "$($script:AddonName)-$version.zip"

function Get-BuildTimestamp {
    $epoch = $null
    if ($env:SOURCE_DATE_EPOCH -match '^\d+$') {
        $epoch = [long]$env:SOURCE_DATE_EPOCH
    } else {
        $git = Get-Command git -ErrorAction SilentlyContinue
        if ($git) {
            # Windows PowerShell turns anything a native program writes to
            # stderr into an error record, so a repository without commits
            # must not be allowed to stop the build here.
            $previousPreference = $ErrorActionPreference
            $ErrorActionPreference = 'SilentlyContinue'
            try {
                $output = & git -C $script:RepoRoot log -1 --format=%ct 2>$null
                if ($LASTEXITCODE -eq 0 -and "$output" -match '^\d+$') { $epoch = [long]"$output" }
            } catch {
                $epoch = $null
            } finally {
                $ErrorActionPreference = $previousPreference
            }
        }
    }
    if ($null -eq $epoch) { $epoch = 1767225600 } # 2026-01-01T00:00:00Z
    # ZIP timestamps have two-second resolution and start in 1980.
    $epoch = [Math]::Max($epoch - ($epoch % 2), 315532800)
    return [DateTimeOffset]::FromUnixTimeSeconds($epoch)
}

# Files that never belong in a release, wherever they turn up.
$excluded = @('Thumbs.db', '.DS_Store', 'desktop.ini')

function Get-PackageEntries {
    $entries = @{}
    $prefixLength = $script:AddonDir.TrimEnd('\', '/').Length + 1
    foreach ($file in Get-ChildItem -LiteralPath $script:AddonDir -Recurse -File) {
        if ($excluded -contains $file.Name -or $file.Name -like '*.bak' -or $file.Name -like '*~') { continue }
        $relative = $file.FullName.Substring($prefixLength).Replace('\', '/')
        $entries["$($script:AddonName)/$relative"] = $file.FullName
    }
    return $entries
}

function New-Package([string]$Destination, [DateTimeOffset]$Timestamp) {
    $entries = Get-PackageEntries
    $names = [string[]]@($entries.Keys)
    [Array]::Sort($names, [StringComparer]::Ordinal)

    if (Test-Path -LiteralPath $Destination) { Remove-Item -LiteralPath $Destination -Force }
    $stream = [System.IO.File]::Open($Destination, [System.IO.FileMode]::CreateNew)
    try {
        $archive = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($name in $names) {
                $entry = $archive.CreateEntry($name, [System.IO.Compression.CompressionLevel]::Optimal)
                $entry.LastWriteTime = $Timestamp
                $bytes = [System.IO.File]::ReadAllBytes($entries[$name])
                $writer = $entry.Open()
                try { $writer.Write($bytes, 0, $bytes.Length) } finally { $writer.Dispose() }
            }
        } finally {
            $archive.Dispose()
        }
    } finally {
        $stream.Dispose()
    }
    return $names.Count
}

Write-Step "Building $($script:AddonName) $version"
New-Item -ItemType Directory -Force -Path $script:DistDir | Out-Null
$timestamp = Get-BuildTimestamp
$count = New-Package $zipPath $timestamp
$hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zipPath).Hash.ToLowerInvariant()

if ($CheckReproducible) {
    $second = Join-Path $script:DistDir "$($script:AddonName)-$version.verify.zip"
    try {
        New-Package $second $timestamp | Out-Null
        $secondHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $second).Hash.ToLowerInvariant()
        if ($secondHash -ne $hash) { throw 'The build is not reproducible: two builds of the same tree differ.' }
        Write-Ok 'Reproducible: a second build is byte-identical'
    } finally {
        Remove-Item -LiteralPath $second -Force -ErrorAction SilentlyContinue
    }
}

$hashLine = "$hash  $(Split-Path -Leaf $zipPath)`n"
[System.IO.File]::WriteAllText("$zipPath.sha256", $hashLine, (New-Object System.Text.UTF8Encoding($false)))

$size = (Get-Item -LiteralPath $zipPath).Length
Write-Ok "$count files, $([Math]::Round($size / 1MB, 2)) MB"
Write-Ok "SHA-256 $hash"
Write-Host $zipPath
