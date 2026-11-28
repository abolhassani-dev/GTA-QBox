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
$CoreOnly = @('mars_identity', 'oxmysql', 'ox_lib', 'qbx_core', 'ox_inventory', 'ox_target', 'pma-voice', 'npwd')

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

foreach ($r in @($restart)) {
    if ($CoreOnly -contains $r) { [void]$restart.Remove($r); $full.Add("core script $r") }
}

if ($restart.Count -eq 0 -and $full.Count -eq 0) {
    Write-Host "`nNothing new - the server is already up to date." -ForegroundColor Green
    exit 0
}

# ---------- remote console ----------
$pw = $null
if (Test-Path $Secrets) {
    $m = Select-String -Path $Secrets -Pattern 'rcon_password\s+"([^"]+)"' | Select-Object -First 1
    if ($m) { $pw = $m.Matches[0].Groups[1].Value }
    if (-not $pw) {
        # create the password now; the server reads it at its next full start
        $chars = [char[]]'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'
        $pw = -join (1..24 | ForEach-Object { $chars | Get-Random })
        Add-Content -Path $Secrets -Value "`r`nrcon_password `"$pw`"" -Encoding ASCII
    }
}

function Send-Rcon([string]$cmd) {
    $udp = New-Object Net.Sockets.UdpClient
    $udp.Client.ReceiveTimeout = 4000
    try {
        $udp.Connect('127.0.0.1', 30120)
        $bytes = [byte[]](@(255, 255, 255, 255) + [Text.Encoding]::UTF8.GetBytes("rcon $pw $cmd"))
        [void]$udp.Send($bytes, $bytes.Length)
        $ep = New-Object Net.IPEndPoint([Net.IPAddress]::Any, 0)
        $reply = $udp.Receive([ref]$ep)
        return ([Text.Encoding]::UTF8.GetString($reply, 4, $reply.Length - 4) -replace '^print ', '').Trim()
    } catch { return $null } finally { $udp.Close() }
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

if ($restart.Count -gt 0) {
    # mars_ops (the helper commands) goes first, so the rest can use it
    if ($restart.Contains('mars_ops')) { [void]$restart.Remove('mars_ops'); $restart.Insert(0, 'mars_ops') }
    Write-Host "`nScripts to restart live: $($restart -join ', ')" -ForegroundColor Cyan
    $ok = $false
    $reply = $null
    if ($pw) {
        $reply = Send-Rcon 'refresh'
        $ok = $null -ne $reply -and $reply -notmatch 'Invalid password|rcon_password'
    }
    if (-not $ok) {
        Write-Host '   The live update could not reach the server - NOTHING was restarted.' -ForegroundColor Red
        if (-not $pw) { Write-Host '   Reason: no rcon_password in server-data\secrets.cfg' -ForegroundColor Red }
        elseif ($null -eq $reply) { Write-Host '   Reason: the server did not answer (not running, or remote console disabled)' -ForegroundColor Red }
        else { Write-Host ('   Reason: server answered: ' + $reply) -ForegroundColor Red }
        Write-Host '   Close the server window and run start.bat once (this turns the live update on).'
        Write-Host '   After that, hot-update.bat works without restarts.'
        Write-Log 'FAILED: could not reach the server (nothing restarted)'
    } else {
        if ($restart.Contains('mars_ops')) { [void](Send-Rcon 'ensure mars_ops'); Start-Sleep -Milliseconds 800 }

        # countdown for players (skipped when nobody is online)
        $players = 0
        $pc = Send-Rcon 'mars_playercount'
        if ($pc -match 'PLAYERS:(\d+)') { $players = [int]$Matches[1] }
        if ($countdown -gt 0 -and $players -gt 0) {
            Write-Host "   $players player(s) online - warning them, restarting in $countdown seconds..." -ForegroundColor Cyan
            [void](Send-Rcon "mars_update start $countdown")
            for ($i = $countdown; $i -gt 0; $i--) { Write-Host -NoNewline "`r   $i  "; Start-Sleep -Seconds 1 }
            Write-Host ''
        }
        [void](Send-Rcon 'mars_update now')

        $failed = @()
        foreach ($r in $restart) {
            if (-not (Test-ResourceExists $r)) {
                [void](Send-Rcon "stop $r")
                Write-Host "   stopped $r (it was removed)" -ForegroundColor Yellow
                Write-Log "stopped $r (removed)"
                continue
            }
            $out = if ($r -eq 'mars_ops') { '' } else { Send-Rcon "ensure $r" }
            Start-Sleep -Milliseconds 1500
            $state = $null
            $st = Send-Rcon "mars_resstate $r"
            if ($st -match "STATE:[^:]+:(\w+)") { $state = $Matches[1] }
            $looksBad = $out -match "Couldn't start|Failed to start|error"
            if ($state -eq 'started' -or ($null -eq $state -and -not $looksBad)) {
                Write-Host "   restarted $r" -ForegroundColor Green
                Write-Log "ok $r"
            } else {
                $failed += $r
                Write-Host "   FAILED to start $r (state: $state)" -ForegroundColor Red
                if ($out) { Write-Host "      $out" -ForegroundColor Red }
                Write-Log "FAILED $r state=$state $out"
            }
        }
        [void](Send-Rcon 'mars_update done')

        if ($failed.Count -gt 0) {
            Write-Host "`nSOME SCRIPTS DID NOT START: $($failed -join ', ')" -ForegroundColor Red
            Write-Host 'Send a screenshot of this window AND of the server window to the developer.' -ForegroundColor Red
        } else {
            Write-Host "`nDone - players stay connected. If something looks strange in game, reconnect to the server." -ForegroundColor Green
        }
    }
}

if ($full.Count -gt 0) {
    Write-Host "`nThese changes need a FULL restart (close the server window, run start.bat):" -ForegroundColor Yellow
    foreach ($x in $full) { Write-Host "   - $x" }
}
