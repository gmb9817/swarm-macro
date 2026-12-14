param([switch]$NoWindow,[Parameter(ValueFromRemainingArguments=$true)][string[]]$EngineArguments)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$settingsPath = Join-Path $root 'settings'
[IO.Directory]::CreateDirectory($settingsPath) | Out-Null
$utf8 = New-Object Text.UTF8Encoding($false)
$urlFile = Join-Path $settingsPath 'desktop-url.txt'
$schema = Get-Content (Join-Path $PSScriptRoot 'DesktopSettings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$ahk = Join-Path $PSScriptRoot 'AutoHotkey32.exe'
$hash = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($utf8.GetBytes($root))).Replace('-','')
$singleton = New-Object Threading.Mutex($false, "Local\SwarmDesktop-$hash")

function Open-Dashboard {
    if ($NoWindow) { return }
    $windowScript = Join-Path $PSScriptRoot 'DesktopWindow.ps1'
    Start-Process powershell.exe -WindowStyle Hidden -ArgumentList ('-NoProfile -STA -ExecutionPolicy Bypass -File "'+$windowScript+'"')
}

if (-not $singleton.WaitOne(0)) {
    if (Test-Path $urlFile) {
        $existing = [IO.File]::ReadAllText($urlFile).Trim()
        if ($existing -match '^http://127\.0\.0\.1:[0-9]+/#key=[0-9a-f]{64}$') { Open-Dashboard }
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
    # The HTTP UI and engine IPC must never share a credential.
    $env:SWARM_IPC_CHANNEL = [guid]::NewGuid().ToString('N')
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $random.GetBytes($keyBytes) } finally { $random.Dispose() }
    $env:SWARM_MACRO_SESSION = [BitConverter]::ToString($keyBytes).Replace('-','').ToLowerInvariant()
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
    $metricsCommand = '"'+(Join-Path $PSScriptRoot 'DesktopMetrics.ahk')+'" '+$PID
    $sampler = $null
    $monitor = $null
    Open-Dashboard

    $appearanceFile = Join-Path $settingsPath 'appearance.txt'
    $japanese = Get-Content (Join-Path $root 'ui\japanese.json') -Encoding UTF8 -Raw | ConvertFrom-Json
    $english = Get-Content (Join-Path $root 'ui\english.json') -Encoding UTF8 -Raw | ConvertFrom-Json
    function Read-Appearance {
        if (Test-Path -LiteralPath $appearanceFile) {
            $value = [IO.File]::ReadAllText($appearanceFile).Trim()
            if ($value -cmatch '^(ko|en|ja) (dark|light)$') { return $value }
        }
        return 'ko dark'
    }

    function Read-Engine {
        $file = Join-Path $directory 'engine.json'
        if (!(Test-Path -LiteralPath $file)) { return $null }
        for ($attempt = 0; $attempt -lt 3; $attempt++) {
            try {
                $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
                $stream = [IO.File]::Open($file,[IO.FileMode]::Open,[IO.FileAccess]::Read,$share)
                try {
                    $reader = [IO.StreamReader]::new($stream, $utf8)
                    try { $json = $reader.ReadToEnd() } finally { $reader.Dispose() }
                } finally { $stream.Dispose() }
                $snapshot = ConvertFrom-Json -InputObject $json
                if ($snapshot.pid -and $snapshot.phase) { return $snapshot }
            } catch {
                if ($attempt -eq 2) { return $null }
            }
            Start-Sleep -Milliseconds 20
        }
        return $null
    }

    # The engine briefly owns the INI exclusively while rewriting it on restart.
    # Wait for the complete contents instead of sharing an in-progress write.
    function Read-ConfigLines([string]$path) {
        for ($attempt = 0; ; $attempt++) {
            try { return ,([IO.File]::ReadAllLines($path)) }
            catch [IO.IOException] {
                if ($attempt -ge 6 -or ($_.Exception.HResult -band 65535) -notin 32,33) { throw }
                Start-Sleep -Milliseconds (15 * ($attempt + 1))
            }
        }
    }

    function Read-Settings {
        $result = @{}
        foreach ($file in @($ini,$manualIni)) {
            if (!(Test-Path $file)) { continue }
            $section = ''
            foreach ($line in (Read-ConfigLines $file)) {
                if ($line -match '^\[([^\]]+)\]$') { $section = $Matches[1]; continue }
                if ($line -notmatch '^([^=]+)=(.*)$') { continue }
                $name = $Matches[1]; $value = $Matches[2]
                $entry = $schema.PSObject.Properties[$name]
                if ($entry -and $entry.Value.section -ceq $section -and
                    (($entry.Value.file -eq 'manual') -eq ($file -eq $manualIni))) {
                    if ($name -match '^MSlot[123]Cycle[1-9]Planter$' -and $value -and $value -ne 'None') {
                        $id = $value -replace ' ', ''
                        if ($id -notmatch 'Planter$' -and $id -ne 'PlanterOfPlenty') { $id += 'Planter' }
                        $value = $entry.Value.options | Where-Object { $_ -eq $id } | Select-Object -First 1
                    }
                    $result[$name] = if ($entry.Value.type -eq 'secret') { '' } else { $value }
                }
            }
        }
        $result
    }

    function Read-FieldDefaults {
        $defaults = @{}
        $file = Join-Path $settingsPath 'field_config.ini'
        if (!(Test-Path -LiteralPath $file)) { return $defaults }
        $field = ''
        foreach ($line in (Read-ConfigLines $file)) {
            if ($line -match '^\[([A-Za-z ]+)\]$') {
                $field = $Matches[1]
                $defaults[$field] = @{}
            } elseif ($field -and $line -match '^(pattern|size|sprinkler|gathertime|percent|camera|convert|width|distance|turns|shiftlock|invertFB|invertLR|drift)=(.*)$') {
                $defaults[$field][$Matches[1]] = $Matches[2]
            }
        }
        $defaults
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
                foreach ($line in (Read-ConfigLines $file)) {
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

    $updateScript = Join-Path $PSScriptRoot 'SwarmUpdate.ps1'
    $updateFile = Join-Path $directory 'update.json'
    $updater = $null
    $checkedAt = 0
    $env:SWARM_UPDATE_ID = $hash
    function Start-UpdateCheck {
        if ($script:updater -and !$script:updater.HasExited) { return }
        [IO.File]::Delete($updateFile)
        $script:checkedAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $script:updater = Start-Process powershell.exe -WindowStyle Hidden -PassThru -WorkingDirectory $root -ArgumentList ('-NoProfile -File "'+$updateScript+'" -Mode Check')
    }

    function Read-Update {
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        if (!$updater -or ($updater.HasExited -and $now-$checkedAt -ge 3600)) { Start-UpdateCheck }
        if (!$updater.HasExited) {
            $data = @{status='checking'}
        } elseif (Test-Path -LiteralPath $updateFile) {
            $data = [IO.File]::ReadAllText($updateFile) | ConvertFrom-Json
        } else { $data = @{status='failed'} }
        return @{status=$data.status;current=$data.current;latest=$data.latest}
    }

    function Start-UpdateInstall($expected) {
        $u = Read-Update
        $engine = Read-Engine
        if ($u.status -notin @('available','retry') -or $expected -cne $u.latest -or
            $u.latest -cnotmatch '^[a-f0-9]{40}$' -or $u.current -cnotmatch '^[a-f0-9]{40}$' -or
            !$engine -or $engine.phase -ne 'ready' -or (Test-Path (Join-Path $directory 'start.pending'))) {return $false}
        $engineProcess = Get-Process -Id $engine.pid -ErrorAction Stop
        if ($engineProcess.Path -ne $ahk) {return $false}
        $handshake = Join-Path $directory 'apply.ready'
        [IO.File]::Delete($handshake)
        $installer = Start-Process powershell.exe -WindowStyle Hidden -PassThru -WorkingDirectory $root -ArgumentList ('-NoProfile -File "'+$updateScript+'" -Mode Apply -Owner '+$PID+' -From '+$u.current+' -Target '+$u.latest)
        for ($i=0; $i -lt 2500 -and !$installer.HasExited -and !(Test-Path $handshake); $i++) { Start-Sleep -Milliseconds 60 }
        if ($installer.HasExited -or !(Test-Path $handshake) -or [IO.File]::ReadAllText($handshake) -ne $u.latest) {return $false}
        $helper = Start-Process -FilePath $ahk -ArgumentList ('"'+(Join-Path $PSScriptRoot 'DesktopCommand.ahk')+'" 5 '+[long]$engine.window) -WindowStyle Hidden -PassThru
        if (!$helper.WaitForExit(3000) -or $helper.ExitCode -ne 0) {return $false}
        if (!$engineProcess.WaitForExit(6000)) {return $false}
        [IO.File]::WriteAllText((Join-Path $directory 'apply.go'),$u.latest,$utf8)
        return $true
    }
    $closingForUpdate=$false
    :serverLoop while ($listener.IsListening -and !$closingForUpdate) {
        $context = $listener.GetContext()
        $request = $context.Request
        try {
            if ($request.UserHostName -cne "127.0.0.1:$port" -or ($request.Headers['Origin'] -and $request.Headers['Origin'] -cne $baseUrl)) {
                Reply $context 403 '{}'; continue
            }
            $route = $request.Url.AbsolutePath
            if ($request.HttpMethod -eq 'GET' -and $route -cin @('/','/desktop.js','/appearance.js','/field-map.js','/dashboard.js','/dashboard.css')) {
                $name = if ($route -eq '/') { 'index.html' } else { $route.Substring(1) }
                $type = if ($route -eq '/') { 'text/html; charset=utf-8' } elseif ($route.EndsWith('.css')) { 'text/css; charset=utf-8' } else { 'text/javascript; charset=utf-8' }
                Reply $context 200 ([IO.File]::ReadAllText((Join-Path $root $name),$utf8)) $type
                continue
            }
            if ($request.HttpMethod -eq 'GET' -and $route -cmatch '^/ui/(fields/[a-z]+\.webp|PretendardVariable\.woff2)$') {
                $asset = Join-Path $root $route.Substring(1)
                if (!(Test-Path -LiteralPath $asset -PathType Leaf)) { Reply $context 404 '{}'; continue }
                $context.Response.ContentType = if ($route.EndsWith('.webp')) { 'image/webp' } else { 'font/woff2' }
                $context.Response.Close([IO.File]::ReadAllBytes($asset),$false)
                continue
            }
            if ($request.HttpMethod -eq 'GET' -and $route -match '^/planters/([a-z]+)\.png$') {
                $icon = Join-Path $root ('nm_image_assets\ptimers\planters\'+$Matches[1]+'.png')
                if (!(Test-Path -LiteralPath $icon)) { Reply $context 404 '{}'; continue }
                $bytes = [IO.File]::ReadAllBytes($icon)
                $context.Response.ContentType = 'image/png'
                $context.Response.Close($bytes,$false)
                continue
            }
            if ($request.Headers['X-Swarm-Key'] -cne $key) { Reply $context 403 '{}'; continue }
            switch ("$($request.HttpMethod) $route") {
                'POST /api/appearance' {
                    $choice = Read-Body $request
                    if ($choice.language -isnot [string] -or $choice.theme -isnot [string] -or
                        $choice.language -cnotin @('ko','en','ja') -or $choice.theme -cnotin @('dark','light')) {
                        throw 'Invalid appearance settings.'
                    }
                    $tmp = $appearanceFile+'.tmp'
                    [IO.File]::WriteAllText($tmp,($choice.language+' '+$choice.theme),$utf8)
                    if (Test-Path -LiteralPath $appearanceFile) { [IO.File]::Replace($tmp,$appearanceFile,$appearanceFile+".bak") }
                    else { [IO.File]::Move($tmp,$appearanceFile) }
                    Reply $context 200 '{"ok":true}'
                }
                'GET /api/update' { Reply $context 200 ((Read-Update) | ConvertTo-Json -Compress) }
                'POST /api/update' {
                    $body = Read-Body $request
                    switch ($body.action) {
                        'check' { Start-UpdateCheck }
                        'install' {
                            if (!(Start-UpdateInstall $body.latest)) {
                                Start-UpdateCheck
                                Reply $context 409 '{"error":"Update deferred."}'
                                continue serverLoop
                            }
                            try { Reply $context 200 '{"ok":true}' } finally { $closingForUpdate=$true }
                        }
                        default { throw 'Invalid update request.' }
                    }
                    if ($closingForUpdate) {break serverLoop}
                    Reply $context 200 ((Read-Update) | ConvertTo-Json -Compress)
                }
                'POST /api/monitor' {
                    if (!$monitor -or $monitor.HasExited) {
                        $monitor = Start-Process -FilePath $ahk -ArgumentList ($metricsCommand+' monitor') -WorkingDirectory $root -PassThru -WindowStyle Hidden
                    }
                    Reply $context 200 '{"ok":true}'
                }
                'GET /api/metrics' {
                    $stats = @{}
                    foreach ($line in (Read-ConfigLines $ini)) {
                        if ($line -match '^((?:Black|Brown|Bucko|Honey|Polar|Riley)QuestProgress|Planter(?:HarvestTime|Name|Field|Nectar)[123]|Last(?:\w+Dis|Clock|AntPass|RoboPass|Honeystorm|\w+MemoryMatch))=(.*)$') {
                            $stats[$Matches[1]] = $Matches[2]
                        }
                    }
                    $events = Join-Path $directory 'events.log'
                    $samples = Join-Path $directory 'hud.csv'
                    $result = @{stats=$stats; events=@(); samples=@(); failure=0}
                    $speedFile = Join-Path $directory 'speed.txt'
                    if ((Test-Path $speedFile) -and (Get-Item $speedFile).LastWriteTime -gt (Get-Date).AddSeconds(-12)) {
                        $result.speed = [IO.File]::ReadAllText($speedFile)
                    }
                    if (Test-Path $events) { $result.events = [string[]]@(Get-Content -LiteralPath $events -Encoding UTF8 -Tail 2000 | ForEach-Object { $_.ToString() }) }
                    if (Test-Path $samples) { $result.samples = [string[]]@(Get-Content -LiteralPath $samples -Encoding UTF8 -Tail 6000 | ForEach-Object { $_.ToString() }) }
                    $failure = Join-Path $directory 'failure.jpg'
                    if (Test-Path $failure) { $result.failure = (Get-Item $failure).LastWriteTimeUtc.ToString('o') }
                    Reply $context 200 ($result | ConvertTo-Json -Depth 4 -Compress)
                }
                'GET /api/failure' {
                    $failure = Join-Path $directory 'failure.jpg'
                    if (!(Test-Path $failure)) { Reply $context 404 '{}'; continue }
                    Reply $context 200 (@{image=[Convert]::ToBase64String([IO.File]::ReadAllBytes($failure))} | ConvertTo-Json -Compress)
                }
                'GET /api/settings' {
                    $mapLimits = @{}
                    $calibration = @()
                    $profile = Join-Path $settingsPath 'token_pattern.ini'
                    if (Test-Path $profile) {
                        $calibration = @([regex]::Matches([IO.File]::ReadAllText($profile),'(?m)^\[([a-zA-Z ]+)\]') | ForEach-Object { $_.Groups[1].Value })
                    }
                    if (Test-Path $profile) {
                        $section = ''
                        foreach ($line in (Read-ConfigLines $profile)) {
                            if ($line -match '^\[([a-zA-Z ]+)\]$') { $section=$Matches[1] }
                            if ($section -and $line -match '^Geometry=(.*)$') {
                                $numbers=$Matches[1].Split(',')
                                if ($numbers.Count -eq 10 -and !($numbers | Where-Object { $_ -notmatch '^-?\d+(\.\d+)?$' })) {
                                    $bounds=@($numbers[6..9] | ForEach-Object { [double]$_ })
                                    if ($bounds[0] -lt 0 -and $bounds[1] -gt 0 -and $bounds[2] -lt 0 -and $bounds[3] -gt 0) { $mapLimits[$section]=$bounds }
                                }
                            }
                        }
                    }
                    $defaults = @{}
                    $defaultFile = Join-Path $directory 'defaults.json'
                    if (Test-Path $defaultFile) { $defaults = [IO.File]::ReadAllText($defaultFile) | ConvertFrom-Json }
                    Reply $context 200 (@{values=(Read-Settings); schema=$schema; appearance=(Read-Appearance); english=$english; japanese=$japanese; mapLimits=$mapLimits; calibrated=$calibration; fieldDefaults=(Read-FieldDefaults); defaults=$defaults} | ConvertTo-Json -Depth 6 -Compress)
                }
                'GET /api/state' {
                    $engine = Read-Engine
                    if (!$engine -or !(Get-Process -Id $engine.pid -ErrorAction SilentlyContinue)) { $engine = @{phase='loading'; state='Starting'; seconds=0} }
                    if ($engine.phase -ne 'loading' -and (!$sampler -or $sampler.HasExited)) {
                        $sampler = Start-Process -FilePath $ahk -ArgumentList $metricsCommand -WorkingDirectory $root -WindowStyle Hidden -PassThru
                    }
                    Reply $context 200 ($engine | ConvertTo-Json -Compress)
                }
                'POST /api/settings' { Write-Settings (Read-Body $request); Reply $context 200 '{"ok":true}' }
                'POST /api/action' {
                    $body = Read-Body $request
                    $actions = @{start=1;pause=2;stop=3;bugrun=4}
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
