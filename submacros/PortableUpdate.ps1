# Git-free releases. The selected commit, its tree and the ZIP all come from
# the same fixed repository; no update URLs are accepted from the web UI.
$api = 'https://api.github.com/repos/gmb9817/swarm-macro'
$stamp = Join-Path $root 'settings\installed-revision.txt'
$bundledRef = Join-Path $root '.git\refs\heads\main'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Test-Portable {
    if (!(Test-Path -LiteralPath (Join-Path $root '.git'))) { return $true }
    # The single-file launcher extracts a shallow snapshot under its build ID.
    return ((Split-Path $root) -eq (Join-Path $env:LOCALAPPDATA 'SwarmMacro') -and
        (Split-Path $root -Leaf) -match '^[a-f0-9]{12}$' -and
        (Test-Path -LiteralPath $bundledRef) -and (Test-Path -LiteralPath (Join-Path $root '.git\shallow')))
}

function Get-PublicJson($path) {
    Invoke-RestMethod -Uri "$api/$path" -Headers @{'User-Agent'='SwarmMacro-Updater'} -TimeoutSec 15 -UseBasicParsing
}

function Get-ReleaseFiles($ref) {
    if ($ref -cnotmatch '^[a-f0-9]{40}$') {throw 'Invalid commit.'}
    $tree = Get-PublicJson "git/trees/$($ref)?recursive=1"
    if ($tree.truncated -or !$tree.tree) {throw 'Incomplete tree.'}
    $files = @{}
    foreach ($item in $tree.tree) {
        if ($item.type -eq 'tree') {continue}
        $path = $item.path
        if ($item.mode -notin '100644','100755' -or $item.type -ne 'blob' -or
            $path -notmatch '^[a-z0-9_. -]+(/[a-z0-9_. -]+)*$' -or
            $path -match '(^|/)(\.git|settings|outputs|\.env|\.gitmodules|con|aux|prn|nul|com\d|lpt\d)(\.|/|$)|[. ](/|$)' -or
            $files.ContainsKey($path) -or $item.sha -cnotmatch '^[a-f0-9]{40}$') {throw 'Invalid release entry.'}
        $files[$path] = $item.sha
    }
    foreach ($name in 'START.bat','index.html','desktop.js','submacros/SwarmUpdate.ps1','submacros/DesktopServer.ps1','submacros/DesktopWindow.ps1','submacros/AutoHotkey32.exe','submacros/natro_macro.ahk','lib/TrustedMovement.ahk') {
        if (!$files.ContainsKey($name)) {throw 'Incomplete release.'}
    }
    return $files
}

function Get-BlobId([byte[]]$bytes) {
    $digest = [Security.Cryptography.SHA1]::Create()
    try {
        $header = [Text.Encoding]::ASCII.GetBytes("blob "+$bytes.Length+[char]0)
        $null = $digest.TransformBlock($header,0,$header.Length,$header,0)
        $null = $digest.TransformFinalBlock($bytes,0,$bytes.Length)
        return [BitConverter]::ToString($digest.Hash).Replace('-','').ToLowerInvariant()
    } finally { $digest.Dispose() }
}

function Test-ReleaseFiles($folder,$files,[switch]$AllowCRLF) {
    foreach ($name in $files.Keys) {
        $file = Join-Path $folder $name
        if (![IO.File]::Exists($file)) {return $false}
        $bytes = [IO.File]::ReadAllBytes($file)
        if ((Get-BlobId $bytes) -ceq $files[$name]) {continue}
        # Older EXEs were made with git archive core.autocrlf=true.
        if (!$AllowCRLF -or [Array]::IndexOf($bytes,[byte]0) -ge 0) {return $false}
        $text = $encoding.GetString($bytes).Replace("`r`n","`n")
        if ((Get-BlobId $encoding.GetBytes($text)) -cne $files[$name]) {return $false}
    }
    return $true
}

function Get-InstalledRevision($recent) {
    if ([IO.File]::Exists($stamp)) {return [IO.File]::ReadAllText($stamp).Trim()}
    if ([IO.File]::Exists($bundledRef)) {return [IO.File]::ReadAllText($bundledRef).Trim()}
    # GitHub's Download ZIP has no local commit metadata. Only adopt an
    # exact published file set, never label arbitrary local edits as current.
    foreach ($commit in $recent) {
        if (Test-ReleaseFiles $root (Get-ReleaseFiles $commit.sha) -AllowCRLF) {
            [IO.File]::WriteAllText($stamp,$commit.sha,$encoding)
            return $commit.sha
        }
    }
    return ''
}

function Assert-UpdatePaths($files) {
    foreach ($name in $files.Keys) {
        $path = $root
        foreach ($part in $name.Split('/')) {
            $path = [IO.Path]::Combine($path,$part)
            if (([IO.Directory]::Exists($path) -or [IO.File]::Exists($path)) -and
                ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint)) {throw 'Linked update path.'}
        }
    }
}

function New-ReleaseStage($ref,$folder,$files) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = "$folder.zip"
    try {
        Invoke-WebRequest "https://codeload.github.com/gmb9817/swarm-macro/zip/$ref" -OutFile $archive -UseBasicParsing -TimeoutSec 75
        $zip = [IO.Compression.ZipFile]::OpenRead($archive)
        try {
            $prefix = "swarm-macro-$ref/"
            $total = 0
            foreach ($entry in $zip.Entries) {
                if (!$entry.Name) {continue}
                if (!$entry.FullName.StartsWith($prefix,[StringComparison]::Ordinal)) {throw 'Wrong archive.'}
                $name = $entry.FullName.Substring($prefix.Length)
                $total += $entry.Length
                if (!$files.ContainsKey($name) -or $total -gt 256MB) {throw 'Unexpected archive file.'}
                $dest = Join-Path $folder $name
                $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$dest,$false)
            }
        } finally { $zip.Dispose() }
    } finally { [IO.File]::Delete($archive) }
    if (!(Test-ReleaseFiles $folder $files)) {throw 'Archive did not match the commit.'}
}

function Test-UpdateBase($oldFiles,$newFiles) {
    Assert-UpdatePaths $oldFiles
    Assert-UpdatePaths $newFiles
    foreach ($name in $newFiles.Keys) {
        if (!$oldFiles.ContainsKey($name) -and (Test-Path -LiteralPath (Join-Path $root $name))) {return $false}
    }
    return (Test-ReleaseFiles $root $oldFiles -AllowCRLF)
}

function Install-ReleaseStage($folder,$oldFiles,$newFiles,$ref) {
    if (!(Test-UpdateBase $oldFiles $newFiles) -or !(Test-ReleaseFiles $folder $newFiles)) {throw 'Installation changed.'}
    $backup = "$folder.rollback"
    $saved = [Collections.Generic.List[string]]::new()
    $placed = [Collections.Generic.List[string]]::new()
    $nextStamp = "$folder.revision"
    [IO.File]::WriteAllText($nextStamp,$ref,$encoding)
    try {
        foreach ($name in $oldFiles.Keys) {
            if ($oldFiles[$name] -eq $newFiles[$name]) {continue}
            $dest = Join-Path $backup $name
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::Move((Join-Path $root $name),$dest)
            $saved.Add($name)
        }
        foreach ($name in $newFiles.Keys) {
            if ($oldFiles[$name] -eq $newFiles[$name]) {continue}
            $dest = Join-Path $root $name
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::Move((Join-Path $folder $name),$dest)
            $placed.Add($name)
        }
        if ([IO.File]::Exists($stamp)) {[IO.File]::Replace($nextStamp,$stamp,"$folder.previous")}
        else {[IO.File]::Move($nextStamp,$stamp)}
    } catch {
        foreach ($name in $placed) {[IO.File]::Delete((Join-Path $root $name))}
        foreach ($name in $saved) {[IO.File]::Move((Join-Path $backup $name),(Join-Path $root $name))}
        throw
    }
    if ($saved.Count) {Clear-ReleaseStage $backup}
}

function Clear-ReleaseStage($folder) {
    if (![IO.Directory]::Exists($folder)) {return}
    $dir = Get-Item -LiteralPath $folder -Force
    if ($dir.Parent.FullName -ne [IO.Path]::GetFullPath($session) -or
        $dir.Name -notmatch '^stage-[a-f0-9]{32}(\.rollback)?$' -or
        ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {return}
    Remove-Item -LiteralPath $dir.FullName -Recurse -Force -ErrorAction SilentlyContinue
}

function Test-MainAdvance($base,$next) {
    if ($base -cnotmatch '^[a-f0-9]{40}$' -or $next -cnotmatch '^[a-f0-9]{40}$') {return $false}
    $comparison = Get-PublicJson "compare/$base...$($next)?per_page=1"
    return ($comparison.status -eq 'ahead' -and $comparison.merge_base_commit.sha -ceq $base)
}
