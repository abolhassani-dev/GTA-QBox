<#
    Mars Community 2 - finds the newest GAME (F8 console) log on THIS computer
    and copies it to the Desktop as mars-game-log.txt.
    Run it on the computer where you PLAY (not the server), right after you saw the warnings.
#>
$ErrorActionPreference = 'SilentlyContinue'
Write-Host 'Searching for the game log (this can take a minute)...' -ForegroundColor Cyan

$roots = @($env:LOCALAPPDATA, $env:APPDATA)
foreach ($d in (Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -match '^[A-Z]:\\$' })) {
    $roots += (Get-ChildItem -Path $d.Root -Directory -Force | Where-Object { $_.Name -match 'vmp|fivem|citizen|gta' }).FullName
    foreach ($pf in 'Program Files', 'Program Files (x86)', 'Games') {
        $roots += (Get-ChildItem -Path (Join-Path $d.Root $pf) -Directory -Force | Where-Object { $_.Name -match 'vmp|fivem|citizen' }).FullName
    }
}

$logs = foreach ($r in ($roots | Where-Object { $_ } | Select-Object -Unique)) {
    Get-ChildItem -Path $r -Recurse -File -Force -Include 'CitizenFX*.log', '*vmp*.log' -ErrorAction SilentlyContinue
}
$newest = $logs | Sort-Object LastWriteTime -Descending | Select-Object -First 1

if (-not $newest) {
    Write-Host 'No game log found. Take a phone photo of the F8 screen instead.' -ForegroundColor Red
} else {
    $dest = Join-Path ([Environment]::GetFolderPath('Desktop')) 'mars-game-log.txt'
    Copy-Item -LiteralPath $newest.FullName -Destination $dest -Force
    Write-Host "Found: $($newest.FullName)" -ForegroundColor Green
    Write-Host "Last changed: $($newest.LastWriteTime)"
    Write-Host "`nCopied to your Desktop as: mars-game-log.txt" -ForegroundColor Green
    Write-Host 'Send that file to the developer (Telegram / USB / shared folder).'
}
