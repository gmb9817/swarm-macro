param(
    [Parameter(Mandatory)][uri]$Source,
    [Parameter(Mandatory)][ValidatePattern('^[a-fA-F0-9]{64}$')][string]$Sha256,
    [Parameter(Mandatory)][string]$CurrentInstall,
    [ValidateSet('0','1')][string]$CopySettings = '0'
)

$ErrorActionPreference = 'Stop'
if ($Source.Scheme -ne 'https' -or $Source.Host -ne 'github.com' -or
    $Source.AbsolutePath -notmatch '^/gmb9817/swarm-macro/releases/download/([A-Za-z0-9_.-]+)/[A-Za-z0-9_.-]+\.zip$' -or
    $Source.Query -or $Source.Fragment) {
    throw 'The update must come from the Swarm Macro GitHub release.'
}
$tag = $Matches[1]
$current = (Get-Item -LiteralPath $CurrentInstall).FullName
$parent = Split-Path -Parent $current
$target = [IO.Path]::GetFullPath((Join-Path $parent "Swarm Macro $tag"))
if ((Split-Path -Parent $target) -ne $parent -or $target -eq $current -or (Test-Path -LiteralPath $target)) {
    throw 'Choose a new installation directory. The current installation was kept.'
}

$stage = Join-Path $parent ('.swarm-update-' + [guid]::NewGuid())
$archive = Join-Path $stage 'update.zip'
$extracted = Join-Path $stage 'extracted'
New-Item -ItemType Directory -Path $extracted | Out-Null
try {
    Invoke-WebRequest -Uri $Source -OutFile $archive -UseBasicParsing -TimeoutSec 120
    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $Sha256) {
        throw 'Release checksum did not match. The current installation was kept.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($archive)
    try {
        $prefix = [IO.Path]::GetFullPath($extracted) + [IO.Path]::DirectorySeparatorChar
        foreach ($entry in $zip.Entries) {
            $path = [IO.Path]::GetFullPath((Join-Path $extracted $entry.FullName))
            if (!$path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -or $entry.FullName.Contains(':')) {
                throw 'Unexpected archive path.'
            }
        }
    } finally { $zip.Dispose() }
    [IO.Compression.ZipFile]::ExtractToDirectory($archive, $extracted)

    $release = $extracted
    if (!(Test-Path -LiteralPath (Join-Path $release 'START.bat'))) {
        $children = @(Get-ChildItem -LiteralPath $extracted -Force)
        if ($children.Count -ne 1 -or !$children[0].PSIsContainer) { throw 'Unexpected package layout.' }
        $release = $children[0].FullName
    }
    foreach ($file in @('START.bat','submacros/natro_macro.ahk','submacros/AutoHotkey32.exe','lib/TrustedMovement.ahk')) {
        if (!(Test-Path -LiteralPath (Join-Path $release $file) -PathType Leaf)) { throw "Missing release file: $file" }
    }
    if ($CopySettings -eq '1') {
        $settings = Join-Path $release 'settings'
        New-Item -ItemType Directory -Path $settings -Force | Out-Null
        foreach ($file in @('nm_config.ini','field_config.ini','manual_planters.ini','token_pattern.ini')) {
            $old = Join-Path $current "settings/$file"
            if (Test-Path -LiteralPath $old -PathType Leaf) { Copy-Item -LiteralPath $old -Destination $settings }
        }
    }
    if (![IO.Path]::GetFullPath($release).StartsWith([IO.Path]::GetFullPath($stage) + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Unexpected update staging directory.'
    }
    Move-Item -LiteralPath $release -Destination $target
    Write-Output "Installed in: $target"
    Write-Output 'Open START.bat in that folder to use the new version.'
} finally {
    $resolvedStage = [IO.Path]::GetFullPath($stage)
    if ((Split-Path -Parent $resolvedStage) -eq $parent -and (Split-Path -Leaf $resolvedStage) -match '^\.swarm-update-[a-f0-9-]{36}$') {
        Remove-Item -LiteralPath $resolvedStage -Recurse -Force
    }
}
