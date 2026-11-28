<#
    Mars Community 2 - update WITHOUT restarting the server.
    1. downloads the developer's changes (git pull)
    2. applies patches
    3. restarts only the scripts that changed, live, through the remote console
    Some changes (items list, core scripts, server.cfg) still need a full restart;
    the script says so.
    Run with hot-update.bat while the server is running.
#>
$ErrorActionPreference = 'Continue'
$Root    = Split-Path -Parent $PSScriptRoot
$Data    = Join-Path $Root 'server-data'
$Res     = Join-Path $Data 'resources'
$Secrets = Join-Path $Data 'secrets.cfg'
Set-Location $Root

# scripts that cannot be restarted live (everything depends on them)
$CoreOnly = @('mars_ops', 'mars_identity', 'oxmysql', 'ox_lib', 'qbx_core', 'ox_inventory', 'ox_target', 'pma-voice', 'npwd')

# ---------- git ----------
$git = 'git'
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    foreach ($d in 'D', 'E', 'F', 'C') {
        foreach ($p in "${d}:\Git\cmd\git.exe", "${d}:\PortableGit\cmd\git.exe") { if (Test-Path $p) { $git = $p } }
    }
}
$before = (& $git rev-parse HEAD).Trim()
Write-Host 'Downloading the latest changes from the developer...' -ForegroundColor Cyan
& $git pull
if ($LASTEXITCODE -ne 0) { Write-Host "`nUPDATE FAILED - send a screenshot to the developer." -ForegroundColor Red; exit 1 }
$after = (& $git rev-parse HEAD).Trim()
$changed = @()
if ($before -ne $after) { $changed = @(& $git diff --name-only $before $after) }

# ---------- what changed ----------
$restart = New-Object System.Collections.Generic.List[string]
$full    = New-Object System.Collections.Generic.List[string]
foreach ($f in $changed) {
    $f = $f -replace '/', '\'
    if ($f -like 'server-data\resources\*') {
        $parts = @($f.Substring('server-data\resources\'.Length).Split('\') | Where-Object { $_ -notmatch '^\[.*\]$' })
        if ($parts.Count -gt 1 -and -not $restart.Contains($parts[0])) { $restart.Add($parts[0]) }
    } elseif ($f -like 'server-data\*.cfg') {
        $full.Add("settings file $([IO.Path]::GetFileName($f))")
    } elseif ($f -like 'tools\ox_items.lua') {
        $full.Add('item list (new or changed items)')
    }
}

# patches (may touch downloaded scripts)
$global:MarsPatchedResources = @()
. (Join-Path $PSScriptRoot 'patches.ps1')
foreach ($r in $global:MarsPatchedResources) { if (-not $restart.Contains($r)) { $restart.Add($r) } }

# item list: copy now, it is used at the next full restart
$itemsSrc = Join-Path $PSScriptRoot 'ox_items.lua'
$itemsDst = Join-Path $Res '[ox]\ox_inventory\data\items.lua'
if ([IO.File]::Exists($itemsSrc) -and [IO.File]::Exists($itemsDst)) {
    if ([IO.File]::ReadAllText($itemsSrc) -ne [IO.File]::ReadAllText($itemsDst)) {
        [IO.File]::Copy($itemsSrc, $itemsDst, $true)
        if (-not ($full -contains 'item list (new or changed items)')) { $full.Add('item list (new or changed items)') }
    }
}

# --- Mars item images -> ox_inventory (mars_* always, others only if missing) ---
$imgSrc = Join-Path $PSScriptRoot 'item-images'
$imgDst = Join-Path (Join-Path $Root 'server-data') 'resources\[ox]\ox_inventory\web\images'
$imagesChanged = $false
if ([IO.Directory]::Exists($imgSrc) -and [IO.Directory]::Exists($imgDst)) {
    foreach ($f in [IO.Directory]::GetFiles($imgSrc, '*.png')) {
        $name = [IO.Path]::GetFileName($f)
        $dst = Join-Path $imgDst $name
        $exists = [IO.File]::Exists($dst)
        if ($name -like 'mars_*') {
            if (-not $exists -or ([IO.File]::ReadAllBytes($f).Length -ne ([IO.FileInfo]$dst).Length)) { [IO.File]::Copy($f, $dst, $true); $imagesChanged = $true }
        } elseif (-not $exists) {
            [IO.File]::Copy($f, $dst, $false); $imagesChanged = $true
        }
    }
}
if ($imagesChanged) { $full.Add('item pictures (new or changed)') }

foreach ($r in @($restart)) {
    if ($CoreOnly -contains $r) { [void]$restart.Remove($r); $full.Add("core script $r") }
}

if ($restart.Count -eq 0 -and $full.Count -eq 0) {
    Write-Host "`nNothing new - the server is already up to date." -ForegroundColor Green
    exit 0
}

# ---------- settings (hot-update-settings.txt) ----------
$countdown = 10
$settingsFile = Join-Path $Root 'hot-update-settings.txt'
if (-not (Test-Path $settingsFile)) {
    # created once with defaults; it is not in git, so your changes are never overwritten
    $default = @(
        '# Mars Community 2 - hot-update.bat settings',
        '# Change the number after the = and save the file.',
        '',
        '# Seconds of warning players get before scripts restart (0 = no countdown).',
        '# If nobody is online, the countdown is skipped automatically.',
        'countdown_seconds=10'
    )
    Set-Content -Path $settingsFile -Value $default -Encoding ASCII
}
if (Test-Path $settingsFile) {
    $m = Select-String -Path $settingsFile -Pattern '^\s*countdown_seconds\s*=\s*(\d+)' | Select-Object -First 1
    if ($m) { $countdown = [int]$m.Matches[0].Groups[1].Value }
}

# ---------- log (logs\hot-updates.log) ----------
$logDir = Join-Path $Root 'logs'
[void][IO.Directory]::CreateDirectory($logDir)
$logFile = Join-Path $logDir 'hot-updates.log'
function Write-Log([string]$line) {
    Add-Content -Path $logFile -Value ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $line) -Encoding UTF8
}
Write-Log ("update {0} -> {1} | live: {2} | full restart needed: {3}" -f $before.Substring(0, 7), $after.Substring(0, 7), ($restart -join ', '), ($full -join ', '))

# resource folder still exists? (deleted scripts are stopped instead of restarted)
function Test-ResourceExists([string]$name) {
    return $null -ne (Get-ChildItem -Path $Res -Directory -Recurse -Filter $name -ErrorAction SilentlyContinue | Select-Object -First 1)
}

# ---------- talk to the running server through mars_ops (files) ----------
$Ops = Join-Path (Join-Path $Res '[mars]') 'mars_ops'
function Read-KV([string]$file) {
    $t = @{}
    if ([IO.File]::Exists($file)) {
        foreach ($line in [IO.File]::ReadAllLines($file)) { if ($line -match '^\s*(\w+)\s*=\s*(.*)$') { $t[$Matches[1]] = $Matches[2].Trim() } }
    }
    return $t
}

if ($restart.Count -gt 0) {
    Write-Host "`nScripts to restart live: $($restart -join ', ')" -ForegroundColor Cyan
    $status = Read-KV (Join-Path $Ops 'status.txt')
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $alive = $status.ContainsKey('alive') -and ($now - [long]$status['alive']) -lt 15
    if (-not $alive) {
        Write-Host '   The server is not running (or mars_ops is not started) - NOTHING was restarted.' -ForegroundColor Red
        Write-Host '   The changes are downloaded; they load the next time you run start.bat.'
        Write-Log 'FAILED: server not running (nothing restarted)'
    } else {
        $players = [int]$status['players']
        $stop = @(); $live = @()
        foreach ($r in $restart) { if (Test-ResourceExists $r) { $live += $r } else { $stop += $r } }
        $id = [guid]::NewGuid().ToString('N').Substring(0, 12)
        $req = @("id=$id", "countdown=$countdown", "restart=$($live -join ',')", "stop=$($stop -join ',')")
        [IO.File]::WriteAllLines((Join-Path $Ops 'request.txt'), $req)
        if ($countdown -gt 0 -and $players -gt 0 -and $live.Count -gt 0) {
            Write-Host "   $players player(s) online - they were warned, restarting in $countdown seconds..." -ForegroundColor Cyan
        }

        # wait for the server's answer
        $result = $null
        $deadline = (Get-Date).AddSeconds($countdown + 30 + 3 * $live.Count)
        while ((Get-Date) -lt $deadline) {
            Start-Sleep -Seconds 1
            $r = Read-KV (Join-Path $Ops 'result.txt')
            if ($r['id'] -eq $id -and $r['state'] -eq 'done') { $result = $r; break }
            if ($r['id'] -eq $id) { Write-Host -NoNewline '.' }
        }
        Write-Host ''
        if (-not $result) {
            Write-Host '   The server did not answer in time - check the server window.' -ForegroundColor Red
            Write-Log "FAILED: no answer for request $id"
        } else {
            $failed = @()
            foreach ($n in ($result['ok'] -split ',' | Where-Object { $_ })) { Write-Host "   restarted $n" -ForegroundColor Green; Write-Log "ok $n" }
            foreach ($n in ($result['stopped'] -split ',' | Where-Object { $_ })) { Write-Host "   stopped $n (it was removed)" -ForegroundColor Yellow; Write-Log "stopped $n (removed)" }
            foreach ($n in ($result['failed'] -split ',' | Where-Object { $_ })) {
                $failed += $n
                $name, $state = $n -split ':'
                Write-Host "   FAILED to start $name (state: $state)" -ForegroundColor Red
                Write-Log "FAILED $name state=$state"
            }
            if ($result['error']) { Write-Host "   ERROR: $($result['error'])" -ForegroundColor Red; Write-Log "ERROR $($result['error'])"; $failed += 'error' }
            if ($failed.Count -gt 0) {
                Write-Host "`nSOME SCRIPTS DID NOT START. Send a screenshot of this window AND of the server window to the developer." -ForegroundColor Red
            } else {
                Write-Host "`nDone - players stay connected. If something looks strange in game, reconnect to the server." -ForegroundColor Green
            }
        }
    }
}

if ($full.Count -gt 0) {
    Write-Host "`nThese changes need a FULL restart (close the server window, run start.bat):" -ForegroundColor Yellow
    foreach ($x in $full) { Write-Host "   - $x" }
}
