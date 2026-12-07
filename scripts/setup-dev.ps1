<#
.SYNOPSIS
    Downloads the development tools into the project-local .tools folder.

.DESCRIPTION
    Windows only. Fetches pinned versions of the three tools the project
    needs and verifies each download against a SHA-256 checksum:

      Lua 5.1.5   the Lua version World of Warcraft embeds (runs the tests)
      luacheck    static analysis
      StyLua      formatting

    Nothing is installed system-wide and nothing outside .tools (which is
    git-ignored) is touched. Delete the .tools folder to remove everything.

    On Linux or macOS install the tools with your package manager instead,
    for example:
      sudo apt-get install lua5.1 luarocks && sudo luarocks install luacheck
      cargo install stylua   (or download a release binary)

.PARAMETER Force
    Download again even when a tool is already present.
#>
[CmdletBinding()]
param([switch]$Force)

. "$PSScriptRoot\common.ps1"

if ($PSVersionTable.PSEdition -eq 'Core' -and -not $IsWindows) {
    throw 'setup-dev.ps1 downloads Windows binaries. On this platform install lua5.1, luacheck and stylua with your package manager.'
}

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$downloads = Join-Path $script:ToolsDir 'downloads'
New-Item -ItemType Directory -Force -Path $downloads | Out-Null

$tools = @(
    @{
        Name    = 'Lua 5.1.5'
        Url     = 'https://downloads.sourceforge.net/project/luabinaries/5.1.5/Tools%20Executables/lua-5.1.5_Win64_bin.zip'
        File    = 'lua-5.1.5_Win64_bin.zip'
        Sha256  = '5f34cf7d40a20a587ea351482a4207d93b92ef6f1983e910a13338253819fe93'
        Target  = 'lua'
        Check   = 'lua\lua5.1.exe'
        Extract = $true
    },
    @{
        Name    = 'luacheck 1.2.0'
        Url     = 'https://github.com/lunarmodules/luacheck/releases/download/v1.2.0/luacheck.exe'
        File    = 'luacheck.exe'
        Sha256  = '0f1c69c4d09f1ebb4d8df14c215e4553e2e639bd4cb7bf3c639b0daa6198317b'
        Target  = 'bin'
        Check   = 'bin\luacheck.exe'
        Extract = $false
    },
    @{
        Name    = 'StyLua 2.6.0'
        Url     = 'https://github.com/JohnnyMorganz/StyLua/releases/download/v2.6.0/stylua-windows-x86_64.zip'
        File    = 'stylua-windows-x86_64.zip'
        Sha256  = 'fd13b4014e3b779c244bbc03f2c282e357f15bc526de6a6fa5ecbc447538313c'
        Target  = 'bin'
        Check   = 'bin\stylua.exe'
        Extract = $true
    }
)

function Get-Download([string]$Url, [string]$Destination) {
    $attempt = 0
    while ($true) {
        $attempt++
        try {
            # -UseBasicParsing keeps Windows PowerShell 5.1 from needing IE.
            # The plain user agent matters: PowerShell's default one looks
            # like a browser, and SourceForge answers browsers with its
            # "your download will start shortly" web page instead of the file.
            Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing -UserAgent 'dev-tools-setup/1.0'
            return
        } catch {
            if ($attempt -ge 3) { throw }
            Write-Host "    download failed ($($_.Exception.Message)); retrying..." -ForegroundColor Yellow
            Start-Sleep -Seconds (5 * $attempt)
        }
    }
}

foreach ($tool in $tools) {
    $check = Join-Path $script:ToolsDir $tool.Check
    if ((Test-Path -LiteralPath $check) -and -not $Force) {
        Write-Ok "$($tool.Name) already present"
        continue
    }

    Write-Step "Downloading $($tool.Name)"
    $archive = Join-Path $downloads $tool.File
    Get-Download $tool.Url $archive

    $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $archive).Hash.ToLowerInvariant()
    if ($actual -ne $tool.Sha256) {
        # Say what arrived: a web page here means the server sent an error or
        # an interstitial page rather than a different build of the tool.
        $stream = [System.IO.File]::OpenRead($archive)
        try { $first = $stream.ReadByte() } finally { $stream.Dispose() }
        $size = (Get-Item -LiteralPath $archive).Length
        $kind = if ($first -eq 0x3C) { 'a web page, not the file' } else { 'a different file' }
        Remove-Item -LiteralPath $archive -Force
        throw "Checksum mismatch for $($tool.File): expected $($tool.Sha256), got $actual ($size bytes, $kind). The download was discarded."
    }

    $target = Join-Path $script:ToolsDir $tool.Target
    New-Item -ItemType Directory -Force -Path $target | Out-Null
    if ($tool.Extract) {
        Expand-Archive -LiteralPath $archive -DestinationPath $target -Force
    } else {
        Copy-Item -LiteralPath $archive -Destination (Join-Path $target $tool.File) -Force
    }
    if (-not (Test-Path -LiteralPath $check)) {
        throw "$($tool.Name) did not produce $($tool.Check)."
    }
    Write-Ok "$($tool.Name) ready"
}

Remove-Item -LiteralPath $downloads -Recurse -Force -ErrorAction SilentlyContinue

Write-Step 'Versions'
# Lua prints its banner on the error stream; that must not count as a failure.
$previousPreference = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
try {
    (& (Get-Lua) -v 2>&1) | ForEach-Object { Write-Host "$_" }
} finally {
    $ErrorActionPreference = $previousPreference
}
& (Get-Luacheck) --version | Select-Object -First 1
& (Get-StyLua) --version
Write-Ok 'Development tools are ready. Try: .\scripts\check.ps1'
