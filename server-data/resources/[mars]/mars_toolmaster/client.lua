-- Tool Master (client): the yard in the world. Management is in the Mars Tablet.

local points = {}
local zones, counterPed, blip = {}, nil, nil
local myFlatbed, onFlatbed = nil, nil

local function notify(ok, msg) lib.notify({ title = TM.Label, description = msg, type = ok and 'success' or 'error' }) end
local function point(name) return points[name] or TM.Points[name] end

local function staff(minRank)
    local d = exports.qbx_core:GetPlayerData()
    local job = d and d.job
    return job and job.name == TM.Job and job.onduty and (job.grade and job.grade.level or 0) >= (minRank or 0)
end

local function counterMenu()
    local data = lib.callback.await('mars_toolmaster:server:counter', false)
    if not data then return notify(false, 'Come closer to the counter.') end
    local options = {
        { title = data.staffed and 'Yard staff is here: player prices' or 'No staff on duty: the NPC only buys, at city prices',
          icon = data.staffed and 'fa-solid fa-user-check' or 'fa-solid fa-robot', readOnly = true },
    }
    if #data.sell == 0 then options[#options + 1] = { title = 'You have nothing the yard buys', icon = 'fa-solid fa-box-open', readOnly = true } end
    for _, s in ipairs(data.sell) do
        options[#options + 1] = {
            title = ('Sell %s – $%d each'):format(s.label, s.price), description = ('You have %d'):format(s.have),
            icon = 'fa-solid fa-hand-holding-dollar', image = ('nui://ox_inventory/web/images/%s.png'):format(s.item),
            onSelect = function()
                local input = lib.inputDialog(s.label, { { type = 'number', label = 'How many', default = s.have, min = 1, max = s.have, required = true } })
                if input then notify(lib.callback.await('mars_toolmaster:server:counterSell', false, s.item, input[1])) end
                counterMenu()
            end,
        }
    end
    for _, b in ipairs(data.buy) do
        options[#options + 1] = {
            title = ('Buy %s – $%d each'):format(b.label, b.price), description = ('In stock: %d · cash only'):format(b.stock),
            icon = 'fa-solid fa-cart-shopping', image = ('nui://ox_inventory/web/images/%s.png'):format(b.item),
            onSelect = function()
                local input = lib.inputDialog(b.label, { { type = 'number', label = 'How many', default = 1, min = 1, max = b.stock, required = true } })
                if input then notify(lib.callback.await('mars_toolmaster:server:counterBuy', false, b.item, input[1])) end
                counterMenu()
            end,
        }
    end
    lib.registerContext({ id = 'mars_tm_counter', title = 'Tool Master – counter', options = options })
    lib.showContext('mars_tm_counter')
end

local function nearestVehicle(at, radius)
    local best, bestD
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        local d = #(GetEntityCoords(veh) - at)
        if d <= radius and (not bestD or d < bestD) and veh ~= myFlatbed and veh ~= onFlatbed then best, bestD = veh, d end
    end
    return best
end

local function sellVehicle()
    local veh = nearestVehicle(point('dropoff'), 12.0)
    if not veh then return notify(false, 'Park the vehicle on the drop-off first.') end
    if GetPedInVehicleSeat(veh, -1) ~= 0 then return notify(false, 'Get out of the vehicle first.') end
    local model = GetDisplayNameFromVehicleModel(GetEntityModel(veh))
    if lib.alertDialog({ header = 'Sell for scrap', content = ('Sell this %s to the yard for scrap? It will be gone for good.'):format(model),
        centered = true, cancel = true }) ~= 'confirm' then return end
    notify(lib.callback.await('mars_toolmaster:server:sellVehicle', false, NetworkGetNetworkIdFromEntity(veh), GetVehicleClass(veh), model))
end

-- staff: timed dismantle
local function dismantle()
    local ok, car = lib.callback.await('mars_toolmaster:server:dismantleStart', false)
    if not ok then return notify(false, car) end
    if not lib.progressBar({ duration = TM.DismantleSeconds * 1000, label = ('Dismantling %s...'):format(car.label), canCancel = true,
        disable = { move = true, car = true, combat = true }, anim = { scenario = 'WORLD_HUMAN_WELDING' } }) then
        return lib.callback.await('mars_toolmaster:server:dismantleFinish', false, true) and nil
    end
    notify(lib.callback.await('mars_toolmaster:server:dismantleFinish', false))
end

local function machineMenu(kind)
    local list = lib.callback.await('mars_toolmaster:server:stockList', false, kind) or {}
    local options = {}
    for _, it in ipairs(list) do
        local desc
        if kind == 'recycle' then
            local parts = {}
            for mat, n in pairs(TM.Recycle[it.item].out) do parts[#parts + 1] = ('%d %s'):format(n, mat) end
            desc = ('In stock: %d · each gives %s'):format(it.have, table.concat(parts, ', '))
        else
            local parts = {}
            for mat, n in pairs(TM.Craft[it.item]) do parts[#parts + 1] = ('%d %s'):format(n, mat) end
            desc = ('In stock: %d · needs %s'):format(it.have, table.concat(parts, ', '))
        end
        options[#options + 1] = {
            title = it.label, description = desc, image = ('nui://ox_inventory/web/images/%s.png'):format(it.item),
            onSelect = function()
                local input = lib.inputDialog(it.label, { { type = 'number', label = 'How many', default = 1, min = 1, max = kind == 'recycle' and 50 or 20, required = true } })
                if input then notify(lib.callback.await('mars_toolmaster:server:' .. kind, false, it.item, input[1])) end
            end,
        }
    end
    lib.registerContext({ id = 'mars_tm_machine', title = kind == 'recycle' and 'Recycler – parts to materials' or 'Workbench – make kits', options = options })
    lib.showContext('mars_tm_machine')
end

-- flatbed
local function takeFlatbed()
    local ok, msg, net = lib.callback.await('mars_toolmaster:server:takeFlatbed', false)
    notify(ok, msg)
    if ok then
        local t = GetGameTimer()
        while not NetworkDoesNetworkIdExist(net) and GetGameTimer() - t < 3000 do Wait(50) end
        myFlatbed = NetworkGetEntityFromNetworkId(net)
    end
end

local function returnFlatbed()
    if onFlatbed and DoesEntityExist(onFlatbed) then DetachEntity(onFlatbed, true, true) end
    notify(lib.callback.await('mars_toolmaster:server:returnFlatbed', false))
    myFlatbed, onFlatbed = nil, nil
end

local function control(ent)
    local t = GetGameTimer()
    NetworkRequestControlOfEntity(ent)
    while not NetworkHasControlOfEntity(ent) and GetGameTimer() - t < 2000 do Wait(50); NetworkRequestControlOfEntity(ent) end
    return NetworkHasControlOfEntity(ent)
end

local function loadCar(car)
    if not myFlatbed or not DoesEntityExist(myFlatbed) then return notify(false, 'You need your yard flatbed.') end
    local ok, msg = lib.callback.await('mars_toolmaster:server:load', false, NetworkGetNetworkIdFromEntity(car))
    if not ok then return notify(false, msg) end
    if not lib.progressBar({ duration = 6000, label = 'Winching the car onto the flatbed...', canCancel = false,
        disable = { move = true, car = true, combat = true }, anim = { scenario = 'PROP_HUMAN_BUM_BIN' } }) then return end
    if not control(car) then return notify(false, 'Could not grab the car, try again.') end
    local bone = GetEntityBoneIndexByName(myFlatbed, 'bodyshell')
    AttachEntityToEntity(car, myFlatbed, bone, 0.0, -2.0, 1.0, 0.0, 0.0, 0.0, false, false, true, false, 20, true)
    onFlatbed = car
    notify(true, msg)
end

local function unloadOrder()
    if not onFlatbed or not DoesEntityExist(onFlatbed) then return notify(false, 'Nothing on your flatbed.') end
    local ok, msg = lib.callback.await('mars_toolmaster:server:unload', false, GetVehicleClass(onFlatbed))
    notify(ok, msg)
    if ok then onFlatbed = nil end
end

-- ─────────────────────────────────────────────────────────────
-- the yard in the world
-- ─────────────────────────────────────────────────────────────
local function clearYard()
    for _, id in ipairs(zones) do exports.ox_target:removeZone(id) end
    zones = {}
    if counterPed and DoesEntityExist(counterPed) then exports.ox_target:removeLocalEntity(counterPed); DeleteEntity(counterPed) end
    counterPed = nil
    if blip then RemoveBlip(blip) end
end

local function zone(name, radius, options)
    local p = point(name)
    zones[#zones + 1] = exports.ox_target:addSphereZone({ coords = vec3(p.x, p.y, p.z + 1.0), radius = radius, options = options })
end

local function buildYard()
    clearYard()
    local c = point('center')
    blip = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(blip, 527); SetBlipColour(blip, 47); SetBlipScale(blip, 0.8); SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING'); AddTextComponentSubstringPlayerName('Tool Master Scrapyard'); EndTextCommandSetBlipName(blip)

    zone('dropoff', 3.0, {
        { name = 'tm_sell_car', icon = 'fa-solid fa-car-burst', label = 'Sell vehicle for scrap', onSelect = sellVehicle },
        { name = 'tm_unload', icon = 'fa-solid fa-truck-ramp-box', label = 'Unload pickup order',
          canInteract = function() return onFlatbed ~= nil and staff(0) end, onSelect = unloadOrder },
    })
    zone('bay', 2.5, { { name = 'tm_dismantle', icon = 'fa-solid fa-screwdriver-wrench', label = 'Dismantle next car',
        canInteract = function() return staff(0) end, onSelect = dismantle } })
    zone('recycler', 2.0, { { name = 'tm_recycle', icon = 'fa-solid fa-recycle', label = 'Recycler: parts to materials',
        canInteract = function() return staff(0) end, onSelect = function() machineMenu('recycle') end } })
    zone('workbench', 2.0, { { name = 'tm_craft', icon = 'fa-solid fa-hammer', label = 'Workbench: make kits',
        canInteract = function() return staff(0) end, onSelect = function() machineMenu('craft') end } })
    zone('parking', 3.0, {
        { name = 'tm_flatbed_take', icon = 'fa-solid fa-truck-pickup', label = 'Take a flatbed',
          canInteract = function() return staff(0) and not myFlatbed end, onSelect = takeFlatbed },
        { name = 'tm_flatbed_return', icon = 'fa-solid fa-square-parking', label = 'Return the flatbed',
          canInteract = function() return myFlatbed ~= nil end, onSelect = returnFlatbed },
    })
end

-- counter NPC (spawned when close)
CreateThread(function()
    local saved = lib.callback.await('mars_toolmaster:server:points', false) or {}
    for name, p in pairs(saved) do points[name] = p.w and vec4(p.x, p.y, p.z, p.w) or vec3(p.x, p.y, p.z) end
    buildYard()
    while true do
        local c = point('counter')
        local near = #(GetEntityCoords(PlayerPedId()) - vec3(c.x, c.y, c.z)) < 60.0
        if near and not counterPed then
            local model = `s_m_m_autoshop_01`
            lib.requestModel(model, 10000)
            counterPed = CreatePed(4, model, c.x, c.y, c.z, c.w or 0.0, false, true)
            FreezeEntityPosition(counterPed, true)
            SetEntityInvincible(counterPed, true)
            SetBlockingOfNonTemporaryEvents(counterPed, true)
            TaskStartScenarioInPlace(counterPed, 'WORLD_HUMAN_CLIPBOARD', 0, true)
            SetModelAsNoLongerNeeded(model)
            exports.ox_target:addLocalEntity(counterPed, {
                { name = 'tm_counter', icon = 'fa-solid fa-store', label = 'Tool Master counter', onSelect = counterMenu },
                { name = 'tm_duty', icon = 'fa-solid fa-clock', label = 'Go on / off duty (staff)',
                  canInteract = function() local d = exports.qbx_core:GetPlayerData(); return d and d.job and d.job.name == TM.Job end,
                  onSelect = function() notify(lib.callback.await('mars_toolmaster:server:duty', false)) end },
            })
        elseif not near and counterPed then
            exports.ox_target:removeLocalEntity(counterPed); DeleteEntity(counterPed); counterPed = nil
        end
        Wait(2000)
    end
end)

RegisterNetEvent('mars_toolmaster:client:points', function(saved)
    points = {}
    for name, p in pairs(saved or {}) do points[name] = p.w and vec4(p.x, p.y, p.z, p.w) or vec3(p.x, p.y, p.z) end
    buildYard()
end)

-- staff: load any car near your flatbed
exports.ox_target:addGlobalVehicle({
    { name = 'tm_load', icon = 'fa-solid fa-truck-ramp-box', label = 'Load onto flatbed', distance = 3.0,
      canInteract = function(entity)
          return staff(0) and myFlatbed and DoesEntityExist(myFlatbed) and entity ~= myFlatbed and not onFlatbed
              and #(GetEntityCoords(entity) - GetEntityCoords(myFlatbed)) < 15.0 and GetPedInVehicleSeat(entity, -1) == 0
      end,
      onSelect = function(data) loadCar(data.entity) end },
})

RegisterNetEvent('mars_toolmaster:client:gps', function(c, where)
    SetNewWaypoint(c.x, c.y)
    lib.notify({ title = TM.Label, description = ('Pickup: %s. GPS set.'):format(where), type = 'inform', duration = 8000 })
end)

-- hiring needs the new employee's yes
lib.callback.register('mars_toolmaster:client:offer', function(boss)
    return lib.alertDialog({ header = 'Job offer', content = ('%s wants to hire you at Tool Master (scrapyard) as Apprentice. Your current job will be replaced.'):format(boss),
        centered = true, cancel = true, labels = { confirm = 'Accept', cancel = 'Decline' } }) == 'confirm'
end)

-- ─────────────────────────────────────────────────────────────
-- /tmadmin
-- ─────────────────────────────────────────────────────────────
local function adminAction(action, arg)
    notify(lib.callback.await('mars_toolmaster:admin:action', false, action, arg))
end

RegisterNetEvent('mars_toolmaster:client:admin', function(info)
    local options = {
        { title = ('Yard account: $%d'):format(info.balance), icon = 'fa-solid fa-sack-dollar', readOnly = true },
        { title = 'Set all positions around me (rough)', description = 'Then move each point exactly with the options below',
          icon = 'fa-solid fa-map-location-dot', onSelect = function() adminAction('all') end },
    }
    for _, name in ipairs({ 'center', 'counter', 'dropoff', 'bay', 'recycler', 'workbench', 'parking' }) do
        options[#options + 1] = { title = ('Move %s here'):format(name), icon = 'fa-solid fa-location-dot', onSelect = function() adminAction('move', name) end }
    end
    options[#options + 1] = { title = 'Add pickup spot here', icon = 'fa-solid fa-car-side', onSelect = function()
        local input = lib.inputDialog('Pickup spot', { { type = 'input', label = 'Short name (e.g. Behind the 24/7 in Davis)', required = true } })
        if input then adminAction('spot', input[1]) end
    end }
    options[#options + 1] = { title = 'Make a player the owner', icon = 'fa-solid fa-crown', onSelect = function()
        local input = lib.inputDialog('Owner', { { type = 'number', label = 'Player id', required = true } })
        if input then adminAction('owner', input[1]) end
    end }
    options[#options + 1] = { title = ('NPC daily car limit: %d'):format(info.npcDailyCars), icon = 'fa-solid fa-robot', onSelect = function()
        local input = lib.inputDialog('NPC limit', { { type = 'number', label = 'Cars per player per day', default = info.npcDailyCars, min = 0, max = 50, required = true } })
        if input then adminAction('npcDaily', input[1]) end
    end }
    options[#options + 1] = { title = 'New pickup order now (test)', icon = 'fa-solid fa-clipboard-list', onSelect = function() adminAction('order') end }
    lib.registerContext({ id = 'mars_tm_admin', title = 'Tool Master – admin', options = options })
    lib.showContext('mars_tm_admin')
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then clearYard() end
end)
