param(
    [Parameter(Mandatory)][ValidateSet('Check','Apply')][string]$Mode,
    [int]$Owner,
    [string]$From,
    [string]$Target
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$session = $env:SWARM_DESKTOP_DIR
if (!$session -or (Split-Path $session -Parent) -ne (Join-Path $root 'settings') -or
    (Split-Path $session -Leaf) -notmatch '^desktop-[a-f0-9]{32}$') { throw 'Invalid desktop session.' }
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'
$env:GIT_OPTIONAL_LOCKS = '0'
$encoding = New-Object Text.UTF8Encoding($false)
$repo = 'https://github.com/gmb9817/swarm-macro.git'
$head = ''
$latest = ''
$reason = 'failed'
$failedVersion = Join-Path $root 'settings\update-failed.txt'

function Invoke-RepoGit {
    $text = & $git -C $root -c core.hooksPath=NUL -c fetch.fsckObjects=true -c http.sslVerify=true -c http.lowSpeedLimit=1 -c http.lowSpeedTime=30 @args 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'Git command failed.' }
    return ($text -join [Environment]::NewLine).Trim()
}

function Test-Installation {
    if (!(Test-Path -LiteralPath (Join-Path $root '.git'))) {return 'noCheckout'}
    if (!$git) {return 'noGit'}
    if ((Invoke-RepoGit remote get-url origin).TrimEnd('/') -cnotin @($repo,$repo.Substring(0,$repo.Length-4))) {return 'wrongRepo'}
    if ((Invoke-RepoGit rev-parse --abbrev-ref HEAD) -cne 'main') {return 'branch'}
    return 'ok'
}

function Test-Candidate($base,$next) {
    if ($base -cnotmatch '^[a-f0-9]{40}$' -or $next -cnotmatch '^[a-f0-9]{40}$') {return 'failed'}
    if ((Invoke-RepoGit rev-parse HEAD) -cne $base -or (Invoke-RepoGit rev-parse refs/remotes/origin/main) -cne $next) {return 'changed'}
    if ($base -ceq $next) {return 'current'}
    if (Invoke-RepoGit status --porcelain --untracked-files=no) {return 'modified'}
    $common = Invoke-RepoGit merge-base $base $next
    if ($common -eq $next) {return 'ahead'}
    if ($common -ne $base) {return 'diverged'}
    if (Invoke-RepoGit ls-tree --name-only $next -- settings .gitmodules) {return 'invalid'}
    foreach($entry in @('START.bat','submacros/DesktopServer.ps1','submacros/DesktopWindow.ps1','submacros/natro_macro.ahk','submacros/AutoHotkey32.exe','index.html','desktop.js')) {
        if ((Invoke-RepoGit cat-file -t ($next+':'+$entry)) -ne 'blob') {return 'invalid'}
    }
    return 'available'
}

. (Join-Path $PSScriptRoot 'PortableUpdate.ps1')
$portable = Test-Portable
$git = if (!$portable) { (Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
if ($Mode -eq 'Check') {
    try {
        if ($portable) {
            $reason = 'offline'
            $recent = Get-PublicJson 'commits?sha=main&per_page=6'
            $latest = $recent[0].sha
            if ($latest -cnotmatch '^[a-f0-9]{40}$') {throw 'Invalid main revision.'}
            $head = Get-InstalledRevision $recent
            if ($head -cnotmatch '^[a-f0-9]{40}$') { $reason = 'modified' }
            elseif ($head -ceq $latest) { $reason = 'current' }
            elseif (!(Test-MainAdvance $head $latest)) { $reason = 'diverged' }
            elseif (!(Test-UpdateBase (Get-ReleaseFiles $head) (Get-ReleaseFiles $latest))) { $reason = 'modified' }
            elseif ([IO.File]::Exists($failedVersion) -and [IO.File]::ReadAllText($failedVersion) -eq $latest) { $reason = 'retry' }
            else { $reason = 'available' }
        } elseif (($reason = Test-Installation) -eq 'ok') {
            $head = Invoke-RepoGit rev-parse HEAD
            $reason = 'offline'
            $null = Invoke-RepoGit fetch --quiet --no-tags --no-recurse-submodules origin '+refs/heads/main:refs/remotes/origin/main'
            $latest = Invoke-RepoGit rev-parse refs/remotes/origin/main
            $reason = 'failed'
            $reason = Test-Candidate $head $latest
            if ($reason -eq 'available' -and (Test-Path -LiteralPath $failedVersion) -and [IO.File]::ReadAllText($failedVersion) -eq $latest) { $reason='retry' }
        }
    } catch { if ($reason -ne 'offline') { $reason='failed' } }
    $result = @{status=$reason; current=$head; latest=$latest; checked=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()}
    [IO.File]::WriteAllText((Join-Path $session 'update.json'),($result|ConvertTo-Json -Compress),$encoding)
    exit 0
}

# Only an idle engine and its supervising server may authorize a restart.
if ($Owner -le 0 -or $Target -cnotmatch '^[a-f0-9]{40}$' -or $From -cnotmatch '^[a-f0-9]{40}$') {exit 1}
$supervisor = Get-Process -Id $Owner
if ($portable) {
    $stage = Join-Path $session ('stage-'+[guid]::NewGuid().ToString('N'))
    try {
        if ((Get-InstalledRevision @()) -cne $From -or (Get-PublicJson 'commits/main').sha -cne $Target -or
            !(Test-MainAdvance $From $Target)) {exit 2}
        $oldFiles = Get-ReleaseFiles $From
        $newFiles = Get-ReleaseFiles $Target
        if (!(Test-UpdateBase $oldFiles $newFiles)) {exit 2}
        New-ReleaseStage $Target $stage $newFiles
    } catch {
        Clear-ReleaseStage $stage
        exit 2
    }
} elseif ((Test-Installation) -ne 'ok' -or (Test-Candidate $From $Target) -ne 'available') {exit 2}
[IO.File]::WriteAllText((Join-Path $session 'apply.ready'),$Target,$encoding)
if (!$supervisor.WaitForExit(20000) -or !(Test-Path -LiteralPath (Join-Path $session 'apply.go'))) {
    if ($portable) {Clear-ReleaseStage $stage}
    exit 3
}
$lock = New-Object Threading.Mutex($false,('Local\SwarmDesktop-'+$env:SWARM_UPDATE_ID))
try {
    try { $owns = $lock.WaitOne(5000) } catch [Threading.AbandonedMutexException] { $owns=$true }
    if (!$owns) {exit 4}
    try {
        [IO.File]::WriteAllText($failedVersion,$Target,$encoding)
        if ($portable) {
            if ((Get-InstalledRevision @()) -cne $From) {throw 'Revision changed.'}
            Install-ReleaseStage $stage $oldFiles $newFiles $Target
        } else {
            if ((Test-Installation) -ne 'ok' -or (Test-Candidate $From $Target) -ne 'available') { throw 'Checkout changed.' }
            $null = Invoke-RepoGit merge --ff-only --no-autostash --no-overwrite-ignore --quiet $Target
            if ((Invoke-RepoGit rev-parse HEAD) -ne $Target) { throw 'Not updated.' }
        }
        [IO.File]::Delete($failedVersion)
    } catch {
        [IO.File]::WriteAllText((Join-Path $session 'apply.failed'),'Update not applied. Check the local checkout.',$encoding)
    } finally { $lock.ReleaseMutex() }
} finally {
    $lock.Dispose()
    if ($portable) {Clear-ReleaseStage $stage}
}
Start-Process -FilePath (Join-Path $root 'START.bat') -WorkingDirectory $root -WindowStyle Hidden
