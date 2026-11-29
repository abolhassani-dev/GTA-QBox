-- mars_chopshop – client (spec T-2)

local contract          -- info from the server (never the target window)
local blips = {}
local scanning, hacking = false, false
local scanProp
local npcPeds = {}
local npcPoints = {}

local function notify(msg, kind) lib.notify({ title = 'Fixer', description = msg, type = kind or 'inform', duration = 7000 }) end

local function loadModel(m)
    m = type(m) == 'string' and joaat(m) or m
    if not IsModelValid(m) then return nil end
    RequestModel(m)
    local t = GetGameTimer()
    while not HasModelLoaded(m) and GetGameTimer() - t < 5000 do Wait(10) end
    return HasModelLoaded(m) and m or nil
end

local function loadDict(d)
    RequestAnimDict(d)
    local t = GetGameTimer()
    while not HasAnimDictLoaded(d) and GetGameTimer() - t < 5000 do Wait(10) end
    return HasAnimDictLoaded(d)
end

local function playAnim(dict, clip, flag)
    if loadDict(dict) then TaskPlayAnim(cache.ped, dict, clip, 3.0, 3.0, -1, flag or 49, 0, false, false, false) end
end

-- ─────────────────────────────────────────────────────────────
-- job panel + blips
-- ─────────────────────────────────────────────────────────────
local steps = {
    key = 'Find the key: use the Signal Scanner around the house.',
    car = 'Find the car by its plate and unlock it with the key.',
    drive = 'Bring the car to the garage.',
    chop = 'Strip every part before time runs out.',
}

local function clearBlips()
    for _, b in pairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    blips = {}
end

local function setBlips()
    clearBlips()
    if not contract then return end
    if (contract.phase == 'key' or contract.phase == 'car') and contract.area then
        local a = contract.area
        blips.area = AddBlipForRadius(a.x, a.y, a.z, 70.0)
        SetBlipColour(blips.area, 1); SetBlipAlpha(blips.area, 90)
        blips.pin = AddBlipForCoord(a.x + math.random(-25, 25), a.y + math.random(-25, 25), a.z)
        SetBlipSprite(blips.pin, 40); SetBlipColour(blips.pin, 1); SetBlipScale(blips.pin, 0.8)
        BeginTextCommandSetBlipName('STRING'); AddTextComponentSubstringPlayerName('Job: ' .. contract.address); EndTextCommandSetBlipName(blips.pin)
    end
    if (contract.phase == 'drive' or contract.phase == 'chop') and contract.garage then
        local g = contract.garage
        blips.garage = AddBlipForCoord(g.x, g.y, g.z)
        SetBlipSprite(blips.garage, 524); SetBlipColour(blips.garage, 1)
        BeginTextCommandSetBlipName('STRING'); AddTextComponentSubstringPlayerName('Garage: ' .. g.label); EndTextCommandSetBlipName(blips.garage)
        if contract.phase == 'drive' then SetBlipRoute(blips.garage, true); SetBlipRouteColour(blips.garage, 1) end
    end
end

local function showPanel()
    if not contract then return SendNUIMessage({ type = 'job', show = false }) end
    local step = steps[contract.phase] or ''
    if contract.phase == 'drive' and contract.garage then step = ('Bring the car to the garage: %s.'):format(contract.garage.label) end
    SendNUIMessage({
        type = 'job', show = true, model = contract.modelLabel, plate = contract.plate, address = contract.address,
        step = step, left = math.max(0, (contract.deadline or 0) - (contract.now or 0)), fails = contract.fails,
    })
end

RegisterNetEvent('mars_chopshop:client:contract', function(info)
    local oldPhase = contract and contract.phase
    contract = info
    if oldPhase ~= info.phase then setBlips() end
    showPanel()
end)

RegisterNetEvent('mars_chopshop:client:ended', function(reason, text)
    contract = nil
    clearBlips()
    showPanel()
    if scanning then TriggerEvent('mars_chopshop:client:toggleScanner') end
    notify(text, reason == 'done' and 'success' or 'error')
end)

local function sync()
    local info = lib.callback.await('mars_chopshop:server:my', false)
    if info then contract = info; setBlips() end
    showPanel()
end

-- ─────────────────────────────────────────────────────────────
-- Fixer + smuggler NPCs
-- ─────────────────────────────────────────────────────────────
local function fixerMenu()
    local d = lib.callback.await('mars_chopshop:server:fixer', false)
    if not d then return end
    local opts = {}
    if d.contract then
        local c = d.contract
        opts[#opts + 1] = { title = ('Current job: %s, plate %s'):format(c.modelLabel, c.plate), icon = 'fa-solid fa-car',
            description = ('%s – %s'):format(c.address, steps[c.phase] or ''), readOnly = true }
        if c.area and (c.phase == 'key' or c.phase == 'car') then
            opts[#opts + 1] = { title = 'Mark the house on my GPS again', icon = 'fa-solid fa-location-dot',
                onSelect = function() SetNewWaypoint(c.area.x, c.area.y); notify('Marked.') end }
        end
        opts[#opts + 1] = { title = 'Cancel the job', icon = 'fa-solid fa-xmark', description = 'The fee is not paid back.',
            onSelect = function()
                if lib.alertDialog({ header = 'Cancel the job?', content = 'The fee is not paid back and you wait before the next job.', centered = true, cancel = true }) ~= 'confirm' then return end
                local ok, msg = lib.callback.await('mars_chopshop:server:cancel', false)
                if not ok and msg then notify(msg, 'error') end
            end }
    else
        opts[#opts + 1] = { title = ('Take a job ($%d)'):format(d.fee), icon = 'fa-solid fa-handshake',
            description = d.cooldown > 0 and ('Lay low. Come back in %d min.'):format(d.cooldown) or 'You need a Signal Scanner. Pay in cash.',
            disabled = d.cooldown > 0,
            onSelect = function()
                local ok, msg = lib.callback.await('mars_chopshop:server:take', false)
                notify(msg, ok and 'success' or 'error')
            end }
    end
    opts[#opts + 1] = { title = ('Buy a Signal Scanner ($%d)'):format(d.scannerPrice), icon = 'fa-solid fa-satellite-dish',
        description = 'Finds a car key signal through the windows. 5 charges.',
        onSelect = function()
            local ok, msg = lib.callback.await('mars_chopshop:server:buyScanner', false)
            notify(msg, ok and 'success' or 'error')
        end }
    opts[#opts + 1] = { title = 'How does it work?', icon = 'fa-solid fa-circle-question', readOnly = true,
        description = 'I give you a car and the house where its key is. Scan the windows, clone the key, take the car to the garage I tell you, strip it. I pay when it is clean. Sell the parts to Tool Master.' }
    lib.registerContext({ id = 'mars_chop_fixer', title = 'Fixer', options = opts })
    lib.showContext('mars_chop_fixer')
end

local function smugglerMenu()
    local d = lib.callback.await('mars_chopshop:server:smuggler', false)
    if not d then return end
    local opts = {}
    if d.open then
        opts[1] = { title = 'Tool Master is open', description = 'Go sell there. I only buy when they are closed.', icon = 'fa-solid fa-store', readOnly = true }
    else
        for _, it in ipairs(d.items) do
            if it.count > 0 then
                opts[#opts + 1] = { title = ('Sell all %s (%d)'):format(it.label, it.count), icon = 'fa-solid fa-sack-dollar',
                    description = ('$%d each – $%d total'):format(it.price, it.price * it.count),
                    onSelect = function()
                        local ok, msg = lib.callback.await('mars_chopshop:server:smugglerSell', false, it.item)
                        notify(msg, ok and 'success' or 'error')
                    end }
            end
        end
        if #opts == 0 then opts[1] = { title = 'You have nothing I want', description = 'I buy doors, wheels, hoods, batteries, engines and catalytic converters.', readOnly = true } end
    end
    lib.registerContext({ id = 'mars_chop_smuggler', title = 'Smuggler', options = opts })
    lib.showContext('mars_chop_smuggler')
end

local function deleteNpc(which)
    if npcPeds[which] and DoesEntityExist(npcPeds[which]) then
        exports.ox_target:removeLocalEntity(npcPeds[which])
        DeleteEntity(npcPeds[which])
    end
    npcPeds[which] = nil
end

local function spawnNpc(which, p)
    deleteNpc(which)
    local m = loadModel(which == 'fixer' and CS.FixerModel or CS.SmugglerModel)
    if not m then return end
    local ped = CreatePed(4, m, p.x, p.y, p.z - 1.0, p.w or 0.0, false, true)
    SetEntityInvincible(ped, true); FreezeEntityPosition(ped, true); SetBlockingOfNonTemporaryEvents(ped, true)
    TaskStartScenarioInPlace(ped, which == 'fixer' and 'WORLD_HUMAN_SMOKING' or 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
    SetModelAsNoLongerNeeded(m)
    npcPeds[which] = ped
    exports.ox_target:addLocalEntity(ped, { {
        name = 'mars_chop_' .. which, icon = which == 'fixer' and 'fa-solid fa-user-secret' or 'fa-solid fa-sack-dollar',
        label = which == 'fixer' and 'Talk' or 'Sell car parts', distance = 2.5,
        onSelect = which == 'fixer' and fixerMenu or smugglerMenu,
    } })
end

local function setNpcs(d)
    for _, p in pairs(npcPoints) do p:remove() end
    npcPoints = {}
    for _, which in ipairs({ 'fixer', 'smuggler' }) do
        deleteNpc(which)
        local p = d and d[which]
        if p then
            npcPoints[which] = lib.points.new({
                coords = vec3(p.x, p.y, p.z), distance = 80.0,
                onEnter = function() spawnNpc(which, p) end,
                onExit = function() deleteNpc(which) end,
            })
        end
    end
end

RegisterNetEvent('mars_chopshop:client:npcs', setNpcs)

-- ─────────────────────────────────────────────────────────────
-- signal scanner (prop + animations) and the frequency hack
-- ─────────────────────────────────────────────────────────────
local ANIM = {
    scan  = { 'amb@world_human_stand_mobile@male@text@base', 'base' },   -- looking at the screen, can walk
    raise = { 'amb@world_human_paparazzi@male@base', 'base' },          -- holding it up, pointing at the walls
    hack  = { 'anim@heists@keypad@', 'idle_a' },                        -- pressed against the window, typing
}

local function attachProp()
    local m = loadModel(CS.ScannerProp)
    if not m then return end
    local c = GetEntityCoords(cache.ped)
    scanProp = CreateObject(m, c.x, c.y, c.z, true, true, false)
    AttachEntityToEntity(scanProp, cache.ped, GetPedBoneIndex(cache.ped, 28422), 0.06, 0.02, -0.02, -80.0, 0.0, 10.0, true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(m)
end

local function removeProp()
    if scanProp and DoesEntityExist(scanProp) then DeleteEntity(scanProp) end
    scanProp = nil
end

local current = 0
local currentAnim

local function setAnim(name)
    if currentAnim == name and IsEntityPlayingAnim(cache.ped, ANIM[name][1], ANIM[name][2], 3) then return end
    currentAnim = name
    playAnim(ANIM[name][1], ANIM[name][2], name == 'hack' and 1 or 49)
end

local function stopScanner()
    scanning = false
    current = 0
    currentAnim = nil
    lib.hideTextUI()
    SendNUIMessage({ type = 'scanner', show = false })
    ClearPedTasks(cache.ped)
    removeProp()
end

local function doHack()
    hacking = true
    lib.hideTextUI()
    local ok, token, rounds = lib.callback.await('mars_chopshop:server:hackStart', false)
    if not ok then hacking = false; notify(token, 'error') return end
    setAnim('hack')
    local result = promise.new()
    local startHealth, startPos = GetEntityHealth(cache.ped), GetEntityCoords(cache.ped)
    RegisterNUICallback('hackDone', function(data, cb) cb('ok'); if result.state == 0 then result:resolve(data and data.ok == true) end end)
    SendNUIMessage({ type = 'hack', rounds = rounds })
    SetNuiFocus(true, false)
    CreateThread(function()   -- moved, hit or down = the hack breaks
        while result.state == 0 do
            Wait(100)
            if IsEntityDead(cache.ped) or IsPedRagdoll(cache.ped) or GetEntityHealth(cache.ped) < startHealth
                or #(GetEntityCoords(cache.ped) - startPos) > 1.0 then
                SendNUIMessage({ type = 'hackAbort' })
                if result.state == 0 then result:resolve(false) end
            end
        end
    end)
    local success = Citizen.Await(result)
    SetNuiFocus(false, false)
    local done, msg = lib.callback.await('mars_chopshop:server:hackResult', false, token, success)
    notify(msg, done and 'success' or 'error')
    hacking = false
    if done then stopScanner() else currentAnim = nil end
end

local function startScanner()
    if cache.vehicle then return notify('Get out of the vehicle to scan.', 'error') end
    scanning = true
    attachProp()
    setAnim('scan')
    SendNUIMessage({ type = 'scanner', show = true, value = 0, plate = contract and contract.plate })
    local ready = false

    CreateThread(function()   -- ask the server for the signal
        while scanning do
            if not hacking then
                local v, r, plate = lib.callback.await('mars_chopshop:server:signal', false)
                if not scanning then break end
                if v == nil then
                    if r == 'noscanner' then notify('You have no Signal Scanner.', 'error'); stopScanner() break end
                    if r == 'vehicle' then notify('Get out of the vehicle to scan.', 'error'); stopScanner() break end
                else
                    current, ready = v, r == true
                    SendNUIMessage({ type = 'scanner', show = true, value = v, ready = ready, plate = plate })
                    lib.showTextUI(ready and '[E] Clone key signal  \n[X] Put the scanner away' or '[X] Put the scanner away')
                end
            end
            Wait(1000)
        end
    end)

    CreateThread(function()   -- keys, animations, stop conditions
        local animCheck = 0
        while scanning do
            Wait(0)
            if not hacking then
                if IsControlJustPressed(0, 73) then stopScanner() break end
                if ready and IsControlJustPressed(0, 38) then doHack() end
                if cache.vehicle or IsEntityDead(cache.ped) then stopScanner() break end
                if GetGameTimer() > animCheck then
                    animCheck = GetGameTimer() + 500
                    if not hacking then setAnim(current >= CS.Signal.raiseAt and 'raise' or 'scan') end
                end
            end
        end
    end)
end

RegisterNetEvent('mars_chopshop:client:toggleScanner', function()
    if hacking then return end
    if scanning then stopScanner() else startScanner() end
end)

-- ─────────────────────────────────────────────────────────────
-- unlock the contract car with the cloned key
-- ─────────────────────────────────────────────────────────────
local function isMyCar(entity)
    return contract and Entity(entity).state.marsChop == contract.id
end

exports.ox_target:addGlobalVehicle({ {
    name = 'mars_chop_unlock', icon = 'fa-solid fa-key', label = 'Unlock with the cloned key', distance = 3.0,
    canInteract = function(entity)
        return contract and contract.phase == 'car' and isMyCar(entity) and (exports.ox_inventory:Search('count', CS.KeyItem) or 0) > 0
    end,
    onSelect = function(data)
        playAnim('anim@mp_player_intmenu@key_fob@', 'fob_click', 48)
        Wait(700)
        local ok, msg = lib.callback.await('mars_chopshop:server:unlock', false, NetworkGetNetworkIdFromEntity(data.entity))
        if ok then SetVehicleDoorsLocked(data.entity, 1); PlaySoundFromEntity(-1, 'Remote_Control_Fob', data.entity, 'PI_Menu_Sounds', true, 0) end
        notify(msg, ok and 'success' or 'error')
    end,
} })

-- ─────────────────────────────────────────────────────────────
-- stripping parts
-- ─────────────────────────────────────────────────────────────
local partAnim = {
    door    = { dict = 'mini@repair', clip = 'fixing_a_ped' },
    hood    = { dict = 'mini@repair', clip = 'fixing_a_ped' },
    battery = { dict = 'mini@repair', clip = 'fixing_a_player' },
    wheel   = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', clip = 'machinic_loop_mechandplayer' },
    catalytic = { scenario = 'WORLD_HUMAN_WELDING' },
}

local function contains(list, v)
    if type(list) ~= 'table' then return false end
    for _, x in ipairs(list) do if x == v then return true end end
    return false
end

local function chop(entity, part)
    local def = CS.Parts[part]
    local netId = NetworkGetNetworkIdFromEntity(entity)
    local ok, secs = lib.callback.await('mars_chopshop:server:chopStart', false, netId, part)
    if not ok then return notify(secs, 'error') end
    local kind = part:match('^(%a+)')
    local done = lib.progressBar({
        duration = secs * 1000, label = ('Taking off the %s...'):format(def.label:lower()),
        canCancel = true, useWhileDead = false,
        disable = { move = true, car = true, combat = true },
        anim = partAnim[kind] or partAnim.door,
    })
    ClearPedTasks(cache.ped)
    local fin, msg = lib.callback.await('mars_chopshop:server:chopFinish', false, netId, part, done)
    if msg then notify(msg, fin and 'success' or 'error') end
end

local targetOptions = {}
for part, def in pairs(CS.Parts) do
    targetOptions[#targetOptions + 1] = {
        name = 'mars_chop_' .. part, icon = def.tool == 'grinder' and 'fa-solid fa-fire' or 'fa-solid fa-screwdriver-wrench',
        label = ('Take off the %s'):format(def.label:lower()), bones = { def.bone }, distance = 2.2,
        canInteract = function(entity)
            local st = Entity(entity).state
            return st.marsChopStrip and contains(st.marsChopLeft, part)
        end,
        onSelect = function(data) chop(data.entity, part) end,
    }
end
exports.ox_target:addGlobalVehicle(targetOptions)

-- visuals: removed parts are kept in the vehicle state bag "marsChopOff"
local applied = {}
local function applyOff(veh, list)
    if not DoesEntityExist(veh) or type(list) ~= 'table' then return end
    applied[veh] = applied[veh] or {}
    for _, part in ipairs(list) do
        if not applied[veh][part] then
            applied[veh][part] = true
            local def = CS.Parts[part]
            if def and def.door then SetVehicleDoorBroken(veh, def.door, true) end
            if def and def.wheel then
                BreakOffVehicleWheel(veh, def.wheel, false, true, true, false)
                SetVehicleTyreBurst(veh, ({ 0, 1, 4, 5 })[def.wheel + 1], true, 1000.0)
            end
            if part == 'battery' then SetVehicleEngineOn(veh, false, true, true); SetVehicleUndriveable(veh, true) end
        end
    end
end

AddStateBagChangeHandler('marsChopOff', nil, function(bagName, _, value)
    local veh = GetEntityFromStateBagName(bagName)
    if veh ~= 0 then applyOff(veh, value) end
end)

CreateThread(function()   -- cars that stream in later
    while true do
        Wait(3000)
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            local off = Entity(veh).state.marsChopOff
            if off then applyOff(veh, off) end
        end
        for veh in pairs(applied) do if not DoesEntityExist(veh) then applied[veh] = nil end end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- /chopadmin
-- ─────────────────────────────────────────────────────────────
local function adminCall(action, arg)
    local ok, msg = lib.callback.await('mars_chopshop:admin', false, action, arg)
    if ok == nil then return notify('Admins only.', 'error') end
    if msg then notify(msg, ok and 'success' or 'error') end
    return ok
end

local openAdmin

local function showPlaces(d)
    notify('Showing all places for 60 seconds.')
    local untilT = GetGameTimer() + 60000
    local function text(x, y, z, s)
        SetDrawOrigin(x, y, z + 0.6, 0)
        SetTextScale(0.3, 0.3); SetTextFont(4); SetTextCentre(true); SetTextOutline()
        BeginTextCommandDisplayText('STRING'); AddTextComponentSubstringPlayerName(s); EndTextCommandDisplayText(0.0, 0.0)
        ClearDrawOrigin()
    end
    CreateThread(function()
        while GetGameTimer() < untilT do
            Wait(0)
            for i, h in ipairs(d.houses) do
                for j, w in ipairs(h.windows) do
                    DrawMarker(28, w.x, w.y, w.z, 0, 0, 0, 0, 0, 0, 0.25, 0.25, 0.25, 60, 140, 255, 180, false, false, 2, false, nil, nil, false)
                    text(w.x, w.y, w.z, ('%s – window %d'):format(h.label, j))
                end
                for j, p in ipairs(h.parking) do
                    DrawMarker(36, p.x, p.y, p.z, 0, 0, 0, 0, 0, 0, 1.0, 1.0, 1.0, 60, 220, 90, 180, false, true, 2, false, nil, nil, false)
                    text(p.x, p.y, p.z, ('%s – parking %d'):format(h.label, j))
                end
            end
            for i, g in ipairs(d.garages) do
                DrawMarker(1, g.x, g.y, g.z - 1.0, 0, 0, 0, 0, 0, 0, CS.GarageRadius * 2, CS.GarageRadius * 2, 1.0, 230, 60, 60, 80, false, false, 2, false, nil, nil, false)
                text(g.x, g.y, g.z, ('Garage %d: %s'):format(i, g.label))
            end
            for _, which in ipairs({ 'fixer', 'smuggler' }) do
                local p = d[which]
                if p then
                    DrawMarker(2, p.x, p.y, p.z + 0.5, 0, 0, 0, 0, 180.0, 0, 0.4, 0.4, 0.4, 255, 210, 60, 200, true, false, 2, false, nil, nil, false)
                    text(p.x, p.y, p.z + 0.5, which == 'fixer' and 'Fixer' or 'Smuggler')
                end
            end
        end
    end)
end

local function houseMenu(i)
    local d = lib.callback.await('mars_chopshop:admin', false, 'data')
    local h = d and d.houses[i]
    if not h then return openAdmin() end
    local back = function() houseMenu(i) end
    lib.registerContext({ id = 'mars_chop_house', title = h.label, menu = 'mars_chop_houses', options = {
        { title = ('%s · %s'):format(h.address, CS.AreaLabels[h.area] or h.area), readOnly = true,
          description = ('Windows: %d · Parking spots: %d · %s'):format(#h.windows, #h.parking, h.usable and 'ready' or 'needs 2+ windows and 1 parking spot') },
        { title = 'Add a window here', icon = 'fa-solid fa-window-maximize', description = 'Stand right in front of the window.',
          onSelect = function() adminCall('addWindow', { house = i }); back() end },
        { title = 'Add a parking spot here', icon = 'fa-solid fa-square-parking', description = 'Stand where the car should be, facing the way it should face.',
          onSelect = function() adminCall('addParking', { house = i }); back() end },
        { title = 'Remove the last window', icon = 'fa-solid fa-delete-left', onSelect = function() adminCall('removeLastWindow', { house = i }); back() end },
        { title = 'Remove the last parking spot', icon = 'fa-solid fa-delete-left', onSelect = function() adminCall('removeLastParking', { house = i }); back() end },
        { title = 'Mark on my GPS', icon = 'fa-solid fa-location-dot', onSelect = function()
            local w = h.windows[1] or h.parking[1]
            if w then SetNewWaypoint(w.x, w.y) end
        end },
        { title = 'Remove this house', icon = 'fa-solid fa-trash', onSelect = function()
            if lib.alertDialog({ header = 'Remove ' .. h.label .. '?', content = 'All its windows and parking spots go too.', centered = true, cancel = true }) == 'confirm' then
                adminCall('removeHouse', { house = i })
            end
            openAdmin()
        end },
    } })
    lib.showContext('mars_chop_house')
end

local function housesMenu(d)
    local opts = { {
        title = 'Add a house here', icon = 'fa-solid fa-plus',
        onSelect = function()
            local r = lib.inputDialog('New house', {
                { type = 'input', label = 'Name (only admins see it)', required = true },
                { type = 'input', label = 'Address the Fixer tells the player', required = true, placeholder = 'Mirror Park, Nikola Ave' },
                { type = 'select', label = 'Area (decides the car)', required = true, default = 'normal', options = {
                    { value = 'downtown', label = CS.AreaLabels.downtown }, { value = 'normal', label = CS.AreaLabels.normal }, { value = 'uptown', label = CS.AreaLabels.uptown } } },
            })
            if not r then return openAdmin() end
            local ok, _, idx = lib.callback.await('mars_chopshop:admin', false, 'addHouse', { label = r[1], address = r[2], area = r[3] })
            if ok and idx then houseMenu(idx) else openAdmin() end
        end,
    } }
    for i, h in ipairs(d.houses) do
        opts[#opts + 1] = { title = ('%s %s'):format(h.usable and '✔' or '✖', h.label), arrow = true,
            description = ('%s · windows %d · parking %d'):format(h.address, #h.windows, #h.parking), onSelect = function() houseMenu(i) end }
    end
    lib.registerContext({ id = 'mars_chop_houses', title = 'Houses', menu = 'mars_chop_admin', options = opts })
    lib.showContext('mars_chop_houses')
end

local function garagesMenu(d)
    local opts = { {
        title = 'Add a garage here', icon = 'fa-solid fa-plus', description = 'Stand in the middle of the garage.',
        onSelect = function()
            local r = lib.inputDialog('New garage', { { type = 'input', label = 'Name the Fixer tells the player', required = true, placeholder = 'Old warehouse, El Burro Heights' } })
            if r then adminCall('addGarage', { label = r[1] }) end
            openAdmin()
        end,
    } }
    for i, g in ipairs(d.garages) do
        opts[#opts + 1] = { title = ('%d. %s'):format(i, g.label), icon = 'fa-solid fa-warehouse',
            description = 'Click: mark on GPS · remove it from the menu below', onSelect = function()
                SetNewWaypoint(g.x, g.y)
                if lib.alertDialog({ header = g.label, content = 'Marked on your GPS. Remove this garage?', centered = true, cancel = true, labels = { confirm = 'Remove', cancel = 'Keep' } }) == 'confirm' then
                    adminCall('removeGarage', { garage = i })
                end
                openAdmin()
            end }
    end
    lib.registerContext({ id = 'mars_chop_garages', title = 'Garages', menu = 'mars_chop_admin', options = opts })
    lib.showContext('mars_chop_garages')
end

openAdmin = function()
    local d = lib.callback.await('mars_chopshop:admin', false, 'data')
    if not d then return notify('Admins only.', 'error') end
    local ready = 0
    for _, h in ipairs(d.houses) do if h.usable then ready = ready + 1 end end
    local clist = {}
    for _, c in ipairs(d.contracts) do clist[#clist + 1] = ('%s: %s %s (%s)'):format(c.owner, c.model, c.plate, c.phase) end
    lib.registerContext({ id = 'mars_chop_admin', title = 'Chop Shop admin', options = {
        { title = ('Houses: %d (%d ready)'):format(#d.houses, ready), icon = 'fa-solid fa-house', arrow = true, onSelect = function() housesMenu(d) end },
        { title = ('Garages: %d'):format(#d.garages), icon = 'fa-solid fa-warehouse', arrow = true, onSelect = function() garagesMenu(d) end },
        { title = 'Move the Fixer here', icon = 'fa-solid fa-user-secret', onSelect = function() adminCall('moveFixer'); openAdmin() end },
        { title = 'Move the smuggler here', icon = 'fa-solid fa-sack-dollar', onSelect = function() adminCall('moveSmuggler'); openAdmin() end },
        { title = 'Show all places for 60 s', icon = 'fa-solid fa-eye', onSelect = function() showPlaces(d) end },
        { title = ('Active jobs: %d'):format(#d.contracts), icon = 'fa-solid fa-list', readOnly = true, description = #clist > 0 and table.concat(clist, ' · ') or 'none' },
        { title = 'Give me a test job (free)', icon = 'fa-solid fa-flask', onSelect = function() adminCall('testContract') end },
        { title = 'Give me scanner + toolbox + grinder', icon = 'fa-solid fa-toolbox', onSelect = function() adminCall('giveTools') end },
        { title = 'Reset my cooldown', icon = 'fa-solid fa-clock-rotate-left', onSelect = function() adminCall('resetCooldown') end },
        { title = 'Cancel all jobs', icon = 'fa-solid fa-ban', onSelect = function()
            if lib.alertDialog({ header = 'Cancel all jobs?', content = 'Every running contract ends now.', centered = true, cancel = true }) == 'confirm' then adminCall('cancelAll') end
        end },
    } })
    lib.showContext('mars_chop_admin')
end

RegisterCommand('chopadmin', function() openAdmin() end, false)

-- ─────────────────────────────────────────────────────────────
-- start / login
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    setNpcs(lib.callback.await('mars_chopshop:server:npcs', false))
    if LocalPlayer.state.isLoggedIn then sync() end
end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() Wait(2000); sync() end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if scanning then stopScanner() end
    clearBlips()
    for which in pairs(npcPeds) do deleteNpc(which) end
end)
