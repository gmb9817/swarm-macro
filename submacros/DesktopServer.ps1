param([switch]$NoWindow,[Parameter(ValueFromRemainingArguments=$true)][string[]]$EngineArguments)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$settingsPath = Join-Path $root 'settings'
[IO.Directory]::CreateDirectory($settingsPath) | Out-Null
$utf8 = New-Object Text.UTF8Encoding($false)
$urlFile = Join-Path $settingsPath 'desktop-url.txt'
$schema = Get-Content (Join-Path $PSScriptRoot 'DesktopSettings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$ahk = Join-Path $PSScriptRoot 'AutoHotkey32.exe'
$edge = Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Microsoft\Edge\Application\msedge.exe'
$hash = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($utf8.GetBytes($root))).Replace('-','')
$singleton = New-Object Threading.Mutex($false, "Local\SwarmDesktop-$hash")

function Open-Dashboard([string]$url) {
    if ($NoWindow) { return }
    if (Test-Path $edge) {
        $desktopProfile = Join-Path $settingsPath 'desktop-edge'
        Start-Process -FilePath $edge -ArgumentList ('--user-data-dir="'+$desktopProfile+'" --no-first-run --window-size=920,680 --app='+$url)
    }
    else { Start-Process $url }
}

if (-not $singleton.WaitOne(0)) {
    if (Test-Path $urlFile) {
        $existing = [IO.File]::ReadAllText($urlFile).Trim()
        if ($existing -match '^http://127\.0\.0\.1:[0-9]+/#key=[0-9a-f]{64}$') { Open-Dashboard $existing }
    }
    $singleton.Dispose()
    return
}

$listener = $null
try {
    $keyBytes = New-Object byte[] 32
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $random.GetBytes($keyBytes) } finally { $random.Dispose() }
    $key = [BitConverter]::ToString($keyBytes).Replace('-','').ToLowerInvariant()
    $directory = Join-Path $settingsPath ('desktop-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($directory) | Out-Null
    $env:SWARM_DESKTOP_DIR = $directory
    $env:SWARM_MACRO_SESSION = $key
    $ini = Join-Path $settingsPath 'nm_config.ini'
    $manualIni = Join-Path $settingsPath 'manual_planters.ini'

    for ($i = 0; $i -lt 12; $i++) {
        $port = Get-Random -Minimum 49152 -Maximum 65535
        $baseUrl = "http://127.0.0.1:$port"
        $listener = New-Object Net.HttpListener
        $listener.Prefixes.Add("$baseUrl/")
        try { $listener.Start(); break } catch { $listener.Close(); $listener = $null }
    }
    if (!$listener) { throw 'Unable to listen on the local desktop address.' }
    [IO.File]::WriteAllText($urlFile, "$baseUrl/#key=$key", $utf8)
    $engineCommand = '"' + (Join-Path $PSScriptRoot 'natro_macro.ahk') + '"'
    foreach ($argument in $EngineArguments) {
        if ($argument -notmatch '^[0-9]+$') { throw 'Invalid engine startup argument.' }
        $engineCommand += " $argument"
    }
    Start-Process -FilePath $ahk -ArgumentList $engineCommand -WorkingDirectory $root -WindowStyle Hidden
    Open-Dashboard "$baseUrl/#key=$key"

    function Read-Engine {
        try { [IO.File]::ReadAllText((Join-Path $directory 'engine.json')) | ConvertFrom-Json } catch { $null }
    }

    function Read-Settings {
        $result = @{}
        foreach ($file in @($ini,$manualIni)) {
            if (!(Test-Path $file)) { continue }
            $section = ''
            foreach ($line in [IO.File]::ReadAllLines($file)) {
                if ($line -match '^\[([^\]]+)\]$') { $section = $Matches[1]; continue }
                if ($line -notmatch '^([^=]+)=(.*)$') { continue }
                $name = $Matches[1]; $value = $Matches[2]
                $entry = $schema.PSObject.Properties[$name]
                if ($entry -and $entry.Value.section -ceq $section -and
                    (($entry.Value.file -eq 'manual') -eq ($file -eq $manualIni))) {
                    $result[$name] = if ($entry.Value.type -eq 'secret') { '' } else { $value }
                }
            }
        }
        $result
    }

    function Write-Settings($changes) {
        $engine = Read-Engine
        if (!$engine -or $engine.phase -ne 'ready' -or !(Get-Process -Id $engine.pid -ErrorAction SilentlyContinue) -or
            (Test-Path (Join-Path $directory 'start.pending'))) { throw 'Stop the macro before editing settings.' }
        if ($changes -isnot [pscustomobject]) { throw 'Invalid settings payload.' }
        $validated = @{}
        foreach ($item in $changes.PSObject.Properties) {
            $descriptor = $schema.PSObject.Properties[$item.Name]
            if (!$descriptor -or $null -eq $item.Value -or $item.Value -is [array] -or $item.Value -is [pscustomobject]) { throw 'Unknown or invalid setting.' }
            $d = $descriptor.Value
            $value = [string]$item.Value
            if ($value -match '[\r\n\0]' -or $value.Length -gt 512) { throw 'Invalid setting value.' }
            switch ($d.type) {
                'secret' {
                    if ($value) {
                        $link = $null
                        if (![Uri]::TryCreate($value,[UriKind]::Absolute,[ref]$link) -or $link.Scheme -ne 'https' -or
                            $link.Host -notin @('roblox.com','www.roblox.com') -or $link.UserInfo) { throw 'Use a Roblox HTTPS link.' }
                        Add-Type -AssemblyName System.Security
                        $plain = [Text.Encoding]::Unicode.GetBytes($value + [char]0)
                        $sealed = [Security.Cryptography.ProtectedData]::Protect($plain,$null,[Security.Cryptography.DataProtectionScope]::CurrentUser)
                        $value = 'dpapi:'+[Convert]::ToBase64String($sealed)
                    }
                }
                'bool' { if ($value -cnotmatch '^[01]$') { throw 'Invalid toggle.' } }
                'choice' { if ($value -cnotin $d.options) { throw "Invalid choice: $($item.Name)" } }
                default {
                    if ($d.type -ne 'repeat' -or $value -cne 'Infinite') {
                        if ($value -notmatch '^-?\d+(\.\d+)?$') { throw "Invalid number: $($item.Name)" }
                        $number = [double]::Parse($value,[Globalization.CultureInfo]::InvariantCulture)
                        if ($number -lt $d.options[0] -or $number -gt $d.options[1]) { throw "Value outside range: $($item.Name)" }
                    }
                }
            }
            $validated[$item.Name] = $value
        }
        $mutex = New-Object Threading.Mutex($false,'Local\SwarmMacroConfigWrite')
        $locked = $false
        try {
            $locked = $mutex.WaitOne(3000)
            if (!$locked) { throw 'Settings are busy.' }
            $pending = @{}
            foreach ($file in @($ini,$manualIni)) {
                $lines = [Collections.Generic.List[string]]::new()
                $section = ''
                $changed = $false
                foreach ($line in [IO.File]::ReadAllLines($file)) {
                    if ($line -match '^\[([^\]]+)\]$') { $section = $Matches[1] }
                    if ($line -match '^([^=]+)=(.*)$') {
                        $name = $Matches[1]
                        if ($validated.ContainsKey($name)) {
                            $entry = $schema.PSObject.Properties[$name].Value
                            if ($entry.section -ceq $section -and (($entry.file -eq 'manual') -eq ($file -eq $manualIni))) {
                                $lines.Add("$name=$($validated[$name])")
                                $validated.Remove($name)
                                $changed = $true
                                continue
                            }
                        }
                    }
                    $lines.Add($line)
                }
                if ($changed) { $pending[$file] = $lines }
            }
            if ($validated.Count) { throw 'The engine has not finished preparing these settings.' }
            foreach ($file in $pending.Keys) {
                $temp = "$file.desktop.tmp"
                try {
                    [IO.File]::WriteAllLines($temp,$pending[$file],[Text.Encoding]::Unicode)
                    [IO.File]::Replace($temp,$file,"$file.desktop.bak")
                } finally {
                    if (Test-Path $temp) { Remove-Item -LiteralPath $temp -Force }
                    if (Test-Path "$file.desktop.bak") { Remove-Item -LiteralPath "$file.desktop.bak" -Force }
                }
            }
        } finally {
            if ($locked) { $mutex.ReleaseMutex() }
            $mutex.Dispose()
        }
    }

    function Reply($context, [int]$status, [string]$body, [string]$type = 'application/json; charset=utf-8') {
        $response = $context.Response
        $response.StatusCode = $status
        $response.ContentType = $type
        $response.Headers['Cache-Control'] = 'no-store'
        $response.Headers['X-Content-Type-Options'] = 'nosniff'
        $response.Headers['Content-Security-Policy'] = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; frame-ancestors 'none'"
        $bytes = $utf8.GetBytes($body)
        $response.ContentLength64 = $bytes.Length
        try { $response.OutputStream.Write($bytes,0,$bytes.Length) } finally { $response.Close() }
    }

    function Read-Body($request) {
        if ($request.ContentLength64 -lt 0 -or $request.ContentLength64 -gt 32768 -or $request.ContentType -notlike 'application/json*') { throw 'Invalid request body.' }
        $reader = New-Object IO.StreamReader($request.InputStream,$utf8)
        try { $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    }

    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $request = $context.Request
        try {
            if ($request.UserHostName -cne "127.0.0.1:$port" -or ($request.Headers['Origin'] -and $request.Headers['Origin'] -cne $baseUrl)) {
                Reply $context 403 '{}'; continue
            }
            $route = $request.Url.AbsolutePath
            if ($request.HttpMethod -eq 'GET' -and $route -cin @('/','/desktop.js')) {
                $name = if ($route -eq '/') { 'index.html' } else { 'desktop.js' }
                $type = if ($route -eq '/') { 'text/html; charset=utf-8' } else { 'text/javascript; charset=utf-8' }
                Reply $context 200 ([IO.File]::ReadAllText((Join-Path $root $name),$utf8)) $type
                continue
            }
            if ($request.Headers['X-Swarm-Key'] -cne $key) { Reply $context 403 '{}'; continue }
            switch ("$($request.HttpMethod) $route") {
                'GET /api/settings' {
                    $calibration = @()
                    $profile = Join-Path $settingsPath 'token_pattern.ini'
                    if (Test-Path $profile) {
                        $calibration = @([regex]::Matches([IO.File]::ReadAllText($profile),'(?m)^\[([a-zA-Z ]+)\]') | ForEach-Object { $_.Groups[1].Value })
                    }
                    Reply $context 200 (@{values=(Read-Settings); schema=$schema; calibrated=$calibration} | ConvertTo-Json -Depth 6 -Compress)
                }
                'GET /api/state' {
                    $engine = Read-Engine
                    if (!$engine -or !(Get-Process -Id $engine.pid -ErrorAction SilentlyContinue)) { $engine = @{phase='loading'; state='Starting'; seconds=0} }
                    Reply $context 200 ($engine | ConvertTo-Json -Compress)
                }
                'POST /api/settings' { Write-Settings (Read-Body $request); Reply $context 200 '{"ok":true}' }
                'POST /api/action' {
                    $body = Read-Body $request
                    $actions = @{start=1;pause=2;stop=3}
                    $action = $actions[[string]$body.action]
                    $engine = Read-Engine
                    if (!$action -or !$engine -or !(Get-Process -Id $engine.pid -ErrorAction SilentlyContinue)) { throw 'The engine is not ready.' }
                    $helper = Start-Process -FilePath $ahk -ArgumentList ('"'+(Join-Path $PSScriptRoot 'DesktopCommand.ahk')+'" '+$action+' '+[long]$engine.window) -WindowStyle Hidden -PassThru
                    if (!$helper.WaitForExit(2500) -or $helper.ExitCode -ne 0) { throw 'The engine did not accept this action.' }
                    Reply $context 200 '{"ok":true}'
                }
                default { Reply $context 404 '{}' }
            }
        } catch {
            try { Reply $context 400 (@{error=$_.Exception.Message} | ConvertTo-Json -Compress) } catch {}
        }
    }
} catch {
    [IO.File]::WriteAllText((Join-Path $settingsPath 'desktop-error.log'), $_.ToString(), $utf8)
    throw
} finally {
    if ($listener) { $listener.Close() }
    if (Test-Path $urlFile) { Remove-Item -LiteralPath $urlFile -Force }
    $singleton.ReleaseMutex()
    $singleton.Dispose()
}
