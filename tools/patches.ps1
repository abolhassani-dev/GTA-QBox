<#
    Mars Community 2 - small, idempotent patches to downloaded resources.
    Run automatically by install.ps1 and start.ps1, so a fix pushed by the
    developer reaches the server with update.bat + start.bat only.
#>

$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent $PSScriptRoot
$Res  = Join-Path $Root 'server-data\resources'
$Utf8NoBom = New-Object Text.UTF8Encoding($false)

function Edit-File($path, [scriptblock]$transform) {
    if (-not [IO.File]::Exists($path)) { return }
    $before = [IO.File]::ReadAllText($path)
    $after = & $transform $before
    if ($after -ne $before) {
        [IO.File]::WriteAllText($path, $after, $Utf8NoBom)
        # remember which resource changed (hotupdate.ps1 restarts it live)
        $rel = @($path.Substring($Res.Length).TrimStart('\').Split('\') | Where-Object { $_ -notmatch '^\[.*\]$' })
        if ($rel) { $global:MarsPatchedResources += @($rel[0]) }
        Write-Host "   patched $([IO.Path]::GetFileName([IO.Path]::GetDirectoryName($path)))\$([IO.Path]::GetFileName($path))"
    }
}

# 1. qbx_core: VMP identity shim must load first in qbx_core
Edit-File (Join-Path $Res '[qbx]\qbx_core\fxmanifest.lua') {
    param($t)
    if ($t -match '@mars_identity/shim.lua') { return $t }
    return ($t -replace "server_scripts\s*\{", "server_scripts {`r`n    '@mars_identity/shim.lua',")
}

# 2. (removed) phone/housing tables now exist: npwd and qbx_properties are installed

# 3. ox_lib: version is pinned on purpose (3.41+ needs a 'require' resource VMP lacks)
Edit-File (Join-Path $Res '[ox]\ox_lib\resource\version\server.lua') {
    param($t)
    return ($t -replace "(?m)^lib\.versionCheck\('overextended/ox_lib'\)", "-- lib.versionCheck('overextended/ox_lib') -- disabled by Mars: version pinned for VMP")
}

# 4. scully_emotemenu: its GitHub version check fails behind Iranian internet
Edit-File (Join-Path $Res '[standalone]\scully_emotemenu\fxmanifest.lua') {
    param($t)
    return ($t -replace "(?m)^\s*'server/version_check\.lua',\s*\r?\n", '')
}

# 5. death / respawn (Mars settings)
#    - keep the inventory when respawning at the hospital (Qbox default wipes it)
#    - shorter death and last-stand timers (Qbox default 300 s)
Edit-File (Join-Path $Res '[qbx-jobs]\qbx_ambulancejob\config\server.lua') {
    param($t)
    return ($t -replace 'wipeInvOnRespawn\s*=\s*true', 'wipeInvOnRespawn = false')
}
Edit-File (Join-Path $Res '[qbx-jobs]\qbx_ambulancejob\config\client.lua') {
    param($t)
    return ($t -replace 'laststandTimer\s*=\s*\d+', 'laststandTimer = 180')
}
Edit-File (Join-Path $Res '[qbx]\qbx_medical\config\client.lua') {
    param($t)
    return ($t -replace 'deathTime\s*=\s*\d+', 'deathTime = 180')
}

# 6. City Hall: offer the Mars work jobs (mars_jobs) in the employment menu
Edit-File (Join-Path $Res '[qbx]\qbx_cityhall\config\shared.lua') {
    param($t)
    if ($t -match "pizza\s*=") { return $t }
    $add = "bus = 'Bus Driver',`r`n            pizza = 'Pizza Delivery',`r`n            postal = 'GoPostal Courier',`r`n            vineyard = 'Vineyard Picker',`r`n            miner = 'Quarry Miner',`r`n            lumberjack = 'Lumberjack',"
    return ($t -replace "bus\s*=\s*'Bus Driver',", $add)
}

# 7. the default qbx_pawnshop is replaced by mars_pawnshop
$oldPawn = Join-Path $Res '[qbx-crime]\qbx_pawnshop'
if ([IO.Directory]::Exists($oldPawn)) {
    [IO.Directory]::Delete($oldPawn, $true)
    Write-Host '   removed qbx_pawnshop (replaced by mars_pawnshop)'
}

# 8. ps-mdt / ps_lib (downloaded by hand into resources\[police]) – adapt to Mars
Edit-File (Join-Path $Res '[police]\ps-mdt\config.lua') {
    param($t)
    $t = $t -replace "Resource\s*=\s*'lb-phone'", "Resource     = ''"
    $t = $t -replace "(?m)^(\s*)'lspd',", "`$1'police',"
    $t = $t -replace "(?m)^(\s*)'sahp'(,?)", "`$1'sasp'`$2"
    return $t
}
Edit-File (Join-Path $Res '[police]\ps_lib\Config.lua') {
    param($t)
    $t = $t -replace 'Config\.Banking\s*=\s*"qb"', 'Config.Banking = "Renewed"'
    $t = $t -replace 'Config\.EmoteMenu\s*=\s*"rpemotes"', 'Config.EmoteMenu = "scully"'
    return $t
}

# 9. ps_lib (release 1.0.0) qbx bridge: functions crash when the player is not
#    loaded yet (still connecting) -> return nil instead of erroring
Edit-File (Join-Path $Res '[police]\ps_lib\bridge\framework\qbx\server.lua') {
    param($t)
    if ($t -match 'mars: nil-safe') { return $t }
    $t = $t -replace "(?m)^([ \t]*)local player = ps\.getPlayer\(source\)[ \t]*\r?$", "`$1local player = ps.getPlayer(source)`r`n`$1if not player then return nil end"
    return "-- mars: nil-safe player lookups`r`n" + $t
}

# 10. qbx_adminmenu "Give Item": the plain text box only accepted item codes
#     (goldbar), so "Gold Bar" did nothing -> open the mars_give search menu
#     (search by name or label, A-Z list with pictures) for the selected player
Edit-File (Join-Path $Res '[qbx]\qbx_adminmenu\client\player.lua') {
    param($t)
    if ($t -match 'mars_give:client:open') { return $t }
    return ($t -replace "(?s)local dialog = lib\.inputDialog\('Give Item'.*?ExecuteCommand\('giveitem '[^\r\n]*", "TriggerEvent('mars_give:client:open', '', selectedPlayer.id, 1)")
}

# 11. npwd: the phone config lists the "npwd_qbx_garages" app, which is not installed
#     -> F8 error "Failed to load external app npwd_qbx_garages". Keep only installed apps.
foreach ($cfg in @((Join-Path $Res '[phone]\npwd\config.json'), (Join-Path $Res '[phone]\qbx_npwd\config.json'))) {
    Edit-File $cfg {
        param($t)
        if ([IO.Directory]::Exists((Join-Path $Res '[phone]\npwd_qbx_garages'))) { return $t }
        return ($t -replace '"apps"\s*:\s*\[\s*"npwd_qbx_mail"\s*,\s*"npwd_qbx_garages"\s*\]', '"apps": ["npwd_qbx_mail"]')
    }
}

# 12. qbx_core: the vehicle-name check runs while the game is still loading, so vehicles
#     from newer game builds show ~40 false "Could not find gameName" warnings in F8.
#     Wait 20 s before checking; only vehicles that really do not exist are reported.
Edit-File (Join-Path $Res '[qbx]\qbx_core\client\main.lua') {
    param($t)
    if ($t -match 'mars: late vehicle name check') { return $t }
    return ($t -replace '(?m)^CreateThread\(function\(\)(\r?\n)(\s*)for _, v in pairs\(GetVehiclesByName\(\)\) do', "CreateThread(function()`$1`$2Wait(20000) -- mars: late vehicle name check`$1`$2for _, v in pairs(GetVehiclesByName()) do")
}

# 13. qbx_core vehicle list: remove vehicles that need a newer game build than ours
#     (sv_enforceGameBuild 3258). They cannot spawn, cause F8 warnings and would be
#     sold in the dealership. If the game build is raised later, delete this patch.
Edit-File (Join-Path $Res '[qbx]\qbx_core\shared\vehicles.lua') {
    param($t)
    if ($t -match 'mars: newer than build 3258') { return $t }
    if ($t -notmatch '(?m)^return \{') { return $t }
    $t = [regex]::new('(?m)^return \{').Replace($t, 'local marsVehicles = {', 1)
    $tail = @'

-- mars: newer than build 3258 (they do not exist in our game version)
local marsRemove = {}
for _, model in ipairs({
    'polcoquette4', 'flatbed2', 'banshee3', 'cargobob5', 'maverick2', 'uranus', '1352', 'coquette6',
    'duster2', 'woodlander', 'tampa4', 'suzume', 'stockade4', 'sentinel5', 'policeb2', 'minimus',
    'everon3', 'drift1352', 'driftgauntlet4', 'driftdominator10', 'driftchavosv6', 'cheetah3', 'youga5',
    'driftjester3', 'chavosv6', 'firebolt', 'polcaracara', 'drifthardy', 'titan2', 'hardy', 'driftfuto2',
    'freightcar3', 'polterminus', 'jester5', 'driftcheburek', 'rapidgt4',
}) do marsRemove[model] = true end
-- match the table key AND the model name (in some Qbox versions they differ)
for key, v in pairs(marsVehicles) do
    if marsRemove[key] or (type(v) == 'table' and marsRemove[tostring(v.model)]) then marsVehicles[key] = nil end
end

return marsVehicles
'@
    return $t.TrimEnd() + "`r`n" + $tail
}

# 14. upgrade patch 13 (first version removed by table key only; '1352' and 'drift1352'
#     have a different key in some Qbox versions) -> also match the model name
Edit-File (Join-Path $Res '[qbx]\qbx_core\shared\vehicles.lua') {
    param($t)
    if ($t -notmatch 'do marsVehicles\[model\] = nil end') { return $t }
    $t = $t.Replace('for _, model in ipairs({', "local marsRemove = {}`r`nfor _, model in ipairs({")
    $t = $t.Replace('}) do marsVehicles[model] = nil end', "}) do marsRemove[model] = true end`r`nfor key, v in pairs(marsVehicles) do`r`n    if marsRemove[key] or (type(v) == 'table' and marsRemove[tostring(v.model)]) then marsVehicles[key] = nil end`r`nend")
    return $t
}

# 15. qbx_core: do not warn about vehicles that simply do not exist in our game build
#     (safety net for list entries patch 13 cannot match in some Qbox versions)
Edit-File (Join-Path $Res '[qbx]\qbx_core\client\main.lua') {
    param($t)
    if ($t -match 'mars: skip missing models') { return $t }
    return $t.Replace("            else`r`n                lib.print.warn(('Could not find gameName", "            elseif IsModelInCdimage(joaat(v.model)) then -- mars: skip missing models`r`n                lib.print.warn(('Could not find gameName").Replace("            else`n                lib.print.warn(('Could not find gameName", "            elseif IsModelInCdimage(joaat(v.model)) then -- mars: skip missing models`n                lib.print.warn(('Could not find gameName")
}

# 16. qbx_radio: police radio channels 1-10 also for the other police departments (bcso, sasp)
Edit-File (Join-Path $Res '[qbx]\qbx_radio\config\shared.lua') {
    param($t)
    if ($t -match 'bcso') { return $t }
    return ([regex]::Replace($t, '(?m)^(\s*)police = true,', '$1police = true,$1bcso = true,$1sasp = true,'.Replace('$1bcso', "`r`n`$1bcso").Replace('$1sasp', "`r`n`$1sasp")))
}

# 17. pma-voice: the game remembers the old radio key (Left Alt) per player, and VMP has no
#     key-binding menu for it. Register the radio key under a NEW name, so the new default
#     (voice_defaultRadio = CAPS LOCK) applies to everyone and Alt stops triggering the radio.
Edit-File (Join-Path $Res '[voice]\pma-voice\client\module\radio.lua') {
    param($t)
    if ($t -match 'mars_radiotalk') { return $t }
    $old = "RegisterKeyMapping('+radiotalk', 'Talk over Radio', 'keyboard', GetConvar('voice_defaultRadio', 'LMENU'))"
    $new = "end`r`nif gameVersion ~= 'redm' then -- mars: also on VMP (its game name may not be 'fivem')`r`n`tRegisterCommand('+mars_radiotalk', function() ExecuteCommand('+radiotalk') end, false)`r`n`tRegisterCommand('-mars_radiotalk', function() ExecuteCommand('-radiotalk') end, false)`r`n`tRegisterKeyMapping('+mars_radiotalk', 'Talk over Radio', 'keyboard', GetConvar('voice_defaultRadio', 'LMENU'))"
    return $t.Replace($old, $new)
}

# 18. pma-voice: the old saved Alt key still calls "+radiotalk" directly. Only accept the
#     radio key through the new "+mars_radiotalk" (CAPS LOCK or whatever the player sets).
Edit-File (Join-Path $Res '[voice]\pma-voice\client\module\radio.lua') {
    param($t)
    if ($t -match 'MarsRadioKey') { return $t }
    $t = $t.Replace("RegisterCommand('+radiotalk', function()`r`n", "RegisterCommand('+radiotalk', function()`r`n`tif not MarsRadioKey then return end -- mars: ignore the old Alt binding`r`n")
    $t = $t.Replace("RegisterCommand('+radiotalk', function()`n`tif GetConvarInt", "RegisterCommand('+radiotalk', function()`n`tif not MarsRadioKey then return end -- mars: ignore the old Alt binding`n`tif GetConvarInt")
    $t = $t.Replace("RegisterCommand('+mars_radiotalk', function() ExecuteCommand('+radiotalk') end, false)", "RegisterCommand('+mars_radiotalk', function() MarsRadioKey = true; ExecuteCommand('+radiotalk') end, false)")
    $t = $t.Replace("RegisterCommand('-mars_radiotalk', function() ExecuteCommand('-radiotalk') end, false)", "RegisterCommand('-mars_radiotalk', function() ExecuteCommand('-radiotalk'); MarsRadioKey = false end, false)")
    return $t
}

# 19. pma-voice: on VMP the game name is not 'fivem', so the "Cycle Proximity" key (whisper /
#     normal / shout) was never registered. Register it on VMP too.
Edit-File (Join-Path $Res '[voice]\pma-voice\client\commands.lua') {
    param($t)
    if ($t -match 'mars: proximity key on VMP') { return $t }
    return ([regex]::Replace($t, "if gameVersion == 'fivem' then(\r?\n\s*RegisterKeyMapping\('cycleproximity')", "if gameVersion ~= 'redm' then -- mars: proximity key on VMP`$1", 1))
}

# 20. pma-voice: same as the radio key - register "Cycle Proximity" under a new name so the
#     default from voice.cfg (` key) applies to everyone, and ignore old saved keys (F11 = police MDT).
Edit-File (Join-Path $Res '[voice]\pma-voice\client\commands.lua') {
    param($t)
    if ($t -match 'MarsCycleKey') { return $t }
    $t = [regex]::Replace($t, "RegisterCommand\('cycleproximity', function\(\)(\r?\n)", "RegisterCommand('cycleproximity', function()`$1`tif not MarsCycleKey then return end -- mars: only through mars_cycleproximity`$1", 1)
    $t = $t.Replace("RegisterKeyMapping('cycleproximity', 'Cycle Proximity', 'keyboard', GetConvar('voice_defaultCycle', 'F11'))",
        "RegisterCommand('mars_cycleproximity', function() MarsCycleKey = true; ExecuteCommand('cycleproximity'); SetTimeout(500, function() MarsCycleKey = false end) end, false)`r`n`tRegisterKeyMapping('mars_cycleproximity', 'Cycle Proximity', 'keyboard', GetConvar('voice_defaultCycle', 'F11'))")
    return $t
}

# 21. qbx_ambulancejob: on VMP ox_inventory's exports are not ready yet when this starts
#     ("No such export RegisterShop"). Retry for up to 60 s instead of failing.
Edit-File (Join-Path $Res '[qbx-jobs]\qbx_ambulancejob\server\main.lua') {
    param($t)
    if ($t -match 'mars: wait for ox_inventory') { return $t }
    return ([regex]::Replace($t, "registerArmory\(\)(\r?\n)(\s*)registerStashes\(\)",
        "CreateThread(function() -- mars: wait for ox_inventory (VMP)`$1`$2    for _ = 1, 60 do`$1`$2        if pcall(registerArmory) then break end`$1`$2        Wait(1000)`$1`$2    end`$1`$2    registerStashes()`$1`$2end)", 1))
}

# 22. qbx_prison: same problem for the prison canteen shop
Edit-File (Join-Path $Res '[qbx]\qbx_prison\server\main.lua') {
    param($t)
    if ($t -match 'mars: wait for ox_inventory') { return $t }
    return ([regex]::Replace($t, "(?s)exports\.ox_inventory:RegisterShop\('Canteen', \{(.*?)(\r?\n)\}\)",
        "CreateThread(function() -- mars: wait for ox_inventory (VMP)`$2    for _ = 1, 60 do`$2        if pcall(function() exports.ox_inventory:RegisterShop('Canteen', {`$1`$2        }) end) then return end`$2        Wait(1000)`$2    end`$2    print('^1[qbx_prison] could not register the canteen shop^0')`$2end)", 1))
}

# 23. City Hall: Electrician needs guild level 2 (spec 00-7), so it is not offered at City Hall
Edit-File (Join-Path $Res '[qbx]\qbx_cityhall\config\shared.lua') {
    param($t)
    return ([regex]::Replace($t, "(?m)^\s*electrician\s*=\s*'Electrician',\r?\n", ''))
}

# 24. the default qbx_scrapyard (free materials for listed cars) is replaced by mars_toolmaster (spec T-1)
$oldScrap = Join-Path $Res '[qbx-crime]\qbx_scrapyard'
if ([IO.Directory]::Exists($oldScrap)) {
    [IO.Directory]::Delete($oldScrap, $true)
    Write-Host '   removed qbx_scrapyard (replaced by mars_toolmaster)'
}

# 25. qbx_vehiclekeys: the Chop Shop contract car (state bag "marsChop", spec T-2) opens only with
#     the cloned key: no lockpick, no carjack, no hotwire / key search.
Edit-File (Join-Path $Res '[qbx]\qbx_vehiclekeys\shared\vehicle-config.lua') {
    param($t)
    if ($t -match 'mars: chop contract car') { return $t }
    return ([regex]::Replace($t, "(local findKeysChance = findConfigValue\(filteredConfig, 'findKeysChance', 1\.0\))(\r?\n)",
        "`$1`$2    if Entity(vehicle).state.marsChop then carjackingImmune, lockpickImmune, findKeysChance = true, true, 0.0 end -- mars: chop contract car`$2", 1))
}
