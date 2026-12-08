<#
.SYNOPSIS
    Validates a release ZIP built by scripts/build.ps1.

.DESCRIPTION
    Fails (non-zero exit) unless the archive is something a player can unzip
    straight into Interface\AddOns and something CurseForge will accept:

      * exactly one top-level folder, named like its TOC file
      * every file the TOC lists is present, and no Lua file is unlisted
      * only runtime file types; no tests, scripts, docs or Git metadata
      * no credentials
      * version metadata agrees between the file name, the TOC and the code
      * textures are valid power-of-two 32-bit TGA files
      * songs are Ogg files, and every song the list names is present

.PARAMETER Path
    The ZIP to validate. Defaults to dist/GuildListeningParty-<version>.zip.
#>
[CmdletBinding()]
param([string]$Path)

. "$PSScriptRoot\common.ps1"

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$addon = $script:AddonName
$version = Get-AddonVersion
if (-not $Path) { $Path = Join-Path $script:DistDir "$addon-$version.zip" }
if (-not (Test-Path -LiteralPath $Path)) { throw "Package not found: $Path. Run scripts\build.ps1 first." }

$problems = New-Object System.Collections.Generic.List[string]
function Add-Problem([string]$Message) { $problems.Add($Message) }

Write-Step "Validating $(Split-Path -Leaf $Path)"

$archive = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $Path).Path)
try {
    $entries = @{}
    foreach ($entry in $archive.Entries) {
        $name = $entry.FullName
        if ($entries.ContainsKey($name)) { Add-Problem "Duplicate entry: $name" }
        $reader = New-Object System.IO.MemoryStream
        $stream = $entry.Open()
        try { $stream.CopyTo($reader) } finally { $stream.Dispose() }
        $entries[$name] = $reader.ToArray()
    }
} finally {
    $archive.Dispose()
}

$names = [string[]]@($entries.Keys)
[Array]::Sort($names, [StringComparer]::Ordinal)
if ($names.Count -eq 0) { Add-Problem 'The archive is empty.' }

# --- Layout -----------------------------------------------------------------
$allowedExtensions = @('.lua', '.toc', '.tga', '.blp', '.ttf', '.txt', '.md', '.ogg')
$forbiddenFragments = @('/tests/', '/test_', '/mocks/', '/fixtures/', '/scripts/', '/docs/', '/.git', '/.github',
    '/.tools', '/dist/', '/node_modules/', '/__macosx', '.ds_store', 'thumbs.db')

foreach ($name in $names) {
    if ($name.Contains('\')) { Add-Problem "Entry uses a backslash path: $name" }
    if ($name.StartsWith('/') -or $name.Contains('..') -or $name -match '^[A-Za-z]:') { Add-Problem "Unsafe path: $name" }
    if (-not $name.StartsWith("$addon/")) { Add-Problem "Entry outside the $addon/ folder: $name" }
    if ($name.EndsWith('/')) { continue }
    $extension = [System.IO.Path]::GetExtension($name).ToLowerInvariant()
    if ($allowedExtensions -notcontains $extension) { Add-Problem "Unexpected file type: $name" }
    $lower = '/' + $name.ToLowerInvariant()
    foreach ($fragment in $forbiddenFragments) {
        if ($lower.Contains($fragment)) { Add-Problem "Development file in the package: $name" }
    }
}

$tocName = "$addon/$addon.toc"
$tocEntries = @($names | Where-Object { $_ -like '*.toc' })
if ($tocEntries.Count -ne 1 -or $tocEntries[0] -ne $tocName) {
    Add-Problem "Expected exactly one TOC named $tocName, found: $($tocEntries -join ', ')"
}

# --- TOC --------------------------------------------------------------------
$utf8 = New-Object System.Text.UTF8Encoding($false)
$tocMetadata = @{}
$tocFiles = New-Object System.Collections.Generic.List[string]
if ($entries.ContainsKey($tocName)) {
    foreach ($line in ($utf8.GetString($entries[$tocName]) -split "`r?`n")) {
        if ($line -match '^##\s*([^:]+):\s*(.*?)\s*$') {
            $tocMetadata[$Matches[1]] = $Matches[2]
        } elseif ($line -notmatch '^\s*#' -and $line.Trim().Length -gt 0) {
            $tocFiles.Add($line.Trim().Replace('\', '/'))
        }
    }
    foreach ($file in $tocFiles) {
        if (-not $entries.ContainsKey("$addon/$file")) { Add-Problem "The TOC lists a file that is not in the package: $file" }
    }
    foreach ($name in $names) {
        if ($name -like '*.lua') {
            $relative = $name.Substring($addon.Length + 1)
            if (-not $tocFiles.Contains($relative)) { Add-Problem "Lua file is not listed in the TOC: $relative" }
        }
    }
    if ($tocFiles.Count -lt 1) { Add-Problem 'The TOC lists no files.' }

    foreach ($key in @('Interface', 'Title', 'Version', 'Author', 'SavedVariables')) {
        if (-not $tocMetadata.ContainsKey($key) -or -not $tocMetadata[$key]) { Add-Problem "The TOC is missing ## $key" }
    }
    if ($tocMetadata['Interface'] -notmatch '(^|[,\s])16\d{3}([,\s]|$)') {
        Add-Problem "The TOC Interface line does not include a Forever interface version (16xxx): $($tocMetadata['Interface'])"
    }
}

# --- Version ----------------------------------------------------------------
$tocVersion = $tocMetadata['Version']
$fileVersion = [System.IO.Path]::GetFileNameWithoutExtension($Path) -replace "^$addon-", ''
if ($tocVersion -and $tocVersion -match '@') { Add-Problem "The TOC version still contains a placeholder: $tocVersion" }
if ($tocVersion -ne $fileVersion) { Add-Problem "File name version ($fileVersion) does not match the TOC ($tocVersion)" }
$namespaceName = "$addon/Core/Namespace.lua"
if ($entries.ContainsKey($namespaceName)) {
    $namespaceText = $utf8.GetString($entries[$namespaceName])
    if ($namespaceText -match 'ns\.VERSION\s*=\s*"([^"]+)"') {
        if ($Matches[1] -ne $tocVersion) { Add-Problem "Core/Namespace.lua version ($($Matches[1])) does not match the TOC ($tocVersion)" }
    } else {
        Add-Problem 'Core/Namespace.lua does not define ns.VERSION'
    }
}

# --- Credentials ------------------------------------------------------------
$secretPatterns = @(
    'BEGIN [A-Z ]*PRIVATE KEY',
    'ghp_[A-Za-z0-9]{20,}',
    'github_pat_[A-Za-z0-9_]{20,}',
    'AKIA[0-9A-Z]{16}',
    '(?i)api[_-]?(key|token)\s*[:=]\s*["''][A-Za-z0-9]',
    '(?i)password\s*[:=]\s*["'']',
    '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
)
foreach ($name in $names) {
    if ($name -match '\.(lua|toc|txt|md)$') {
        $text = $utf8.GetString($entries[$name])
        foreach ($pattern in $secretPatterns) {
            if ($text -cmatch $pattern) { Add-Problem "Possible credential in $name (pattern: $pattern)" }
        }
    }
}

# --- Textures ---------------------------------------------------------------
function Test-PowerOfTwo([int]$Value) { return $Value -gt 0 -and (($Value -band ($Value - 1)) -eq 0) }
foreach ($name in $names) {
    if ($name -like '*.tga') {
        $data = $entries[$name]
        if ($data.Length -lt 18) { Add-Problem "Truncated texture: $name"; continue }
        $width = $data[12] + 256 * $data[13]
        $height = $data[14] + 256 * $data[15]
        if ($data[2] -ne 2 -or $data[16] -ne 32) { Add-Problem "Texture is not uncompressed 32-bit TGA: $name" }
        if (-not (Test-PowerOfTwo $width) -or -not (Test-PowerOfTwo $height)) { Add-Problem "Texture is not power-of-two: $name (${width}x${height})" }
        if ($data.Length -ne 18 + $width * $height * 4) { Add-Problem "Texture has an unexpected size: $name" }
    }
}

# --- Songs ------------------------------------------------------------------
$songCount = 0
$pieceCount = 0
foreach ($name in $names) {
    if ($name -like '*.ogg') {
        $songCount++
        $data = $entries[$name]
        if ($data.Length -lt 4 -or $data[0] -ne 0x4F -or $data[1] -ne 0x67 -or $data[2] -ne 0x67 -or $data[3] -ne 0x53) {
            Add-Problem "Not an Ogg file: $name"
        }
        # A song is Music/<name>.ogg; a join piece of it is Music/parts/<song number>-<piece number>.ogg.
        $isSong = $name -cmatch "^$addon/Music/[a-z0-9][a-z0-9-]*\.ogg$"
        $isPiece = $name -cmatch "^$addon/Music/parts/\d{3,}-\d{4}\.ogg$"
        if (-not ($isSong -or $isPiece)) { Add-Problem "Song outside the Music folder or with an unsafe name: $name" }
        if ($isPiece) { $pieceCount++; $songCount-- }
    }
}
$libraryName = "$addon/Data/Library.lua"
if ($entries.ContainsKey($libraryName)) {
    $libraryText = $utf8.GetString($entries[$libraryName])
    foreach ($match in [regex]::Matches($libraryText, 'file = "([^"]+)"')) {
        $song = "$addon/Music/$($match.Groups[1].Value)"
        if (-not $entries.ContainsKey($song)) { Add-Problem "The song list names a file that is not in the package: $song" }
    }
    # Every join piece the list promises ("id = 7, ... parts = 357") has to be there too.
    $promised = 0
    foreach ($match in [regex]::Matches($libraryText, '\{ id = (\d+),[^\r\n]*? parts = (\d+) \}')) {
        $songId = [int]$match.Groups[1].Value
        $parts = [int]$match.Groups[2].Value
        $promised += $parts
        for ($part = 1; $part -le $parts; $part++) {
            $piece = '{0}/Music/parts/{1:D3}-{2:D4}.ogg' -f $addon, $songId, $part
            if (-not $entries.ContainsKey($piece)) {
                Add-Problem "The song list promises a join piece that is not in the package: $piece"
                break
            }
        }
    }
    if ($promised -ne $pieceCount) { Add-Problem "The package holds $pieceCount join piece(s), the song list promises $promised." }
} else {
    Add-Problem 'The package has no song list (Data/Library.lua).'
}

# --- Result -----------------------------------------------------------------
$size = (Get-Item -LiteralPath $Path).Length
if ($size -gt 1GB) { Add-Problem "The package is unexpectedly large: $([Math]::Round($size / 1MB, 2)) MB" }

if ($problems.Count -gt 0) {
    Write-Host ''
    foreach ($problem in $problems) { Write-Host "  FAIL  $problem" -ForegroundColor Red }
    throw "Package validation failed with $($problems.Count) problem(s)."
}

Write-Ok "$($names.Count) entries, single top-level folder $addon/"
Write-Ok "TOC lists $($tocFiles.Count) files, all present; no unlisted Lua files"
Write-Ok "Version $tocVersion (Interface $($tocMetadata['Interface']))"
Write-Ok "No development files, no credentials, textures valid, $songCount song(s) and $pieceCount join piece(s) present"
Write-Ok "Size $([Math]::Round($size / 1MB, 2)) MB"
Write-Ok 'Package is valid'
