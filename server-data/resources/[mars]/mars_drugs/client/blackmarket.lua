-- Mars drugs – black market dealer + informant (client side)

local dealer, barrel, fxHandle, dealerCoords
local informant

local function notify(ok, msg)
    lib.notify({ title = 'Mars', description = msg, type = ok and 'success' or 'error' })
end

local function loadModel(model)
    if not IsModelInCdimage(model) then return false end
    RequestModel(model)
    local t = GetGameTimer()
    while not HasModelLoaded(model) and GetGameTimer() - t < 5000 do Wait(20) end
    return HasModelLoaded(model)
end

local function groundZ(x, y, z)
    RequestCollisionAtCoord(x, y, z)
    for _ = 1, 25 do
        local found, gz = GetGroundZFor_3dCoord(x, y, z + 1.0, false)
        if found then return gz end
        found, gz = GetGroundZFor_3dCoord(x, y, z + 50.0, false)
        if found then return gz end
        Wait(40)
    end
    return z
end

-- ─────────────────────────────────────────────────────────────
-- dealer shop menu
-- ─────────────────────────────────────────────────────────────

local function openDealer()
    local data = lib.callback.await('mars_drugs:server:bmList', false)
    -- closed, or police around: he acts like a normal guy (nothing tells a cop he is the dealer)
    if not data or data.refuse then
        local lines = { '"What? I am just having a smoke."', '"Do I know you? Move along."', '"Not tonight, man."' }
        return lib.notify({ title = 'Stranger', description = lines[math.random(#lines)], type = 'inform' })
    end
    local options = {}
    if data.discount > 0 then
        options[#options + 1] = { title = ('Street reputation discount: -%d%%'):format(data.discount), icon = 'fa-solid fa-star', readOnly = true }
    end
    for i, it in ipairs(data.items) do
        options[#options + 1] = {
            title = ('%s  –  $%d'):format(it.label, it.price), description = it.description,
            icon = it.seed and 'fa-solid fa-seedling' or 'fa-solid fa-box',
            image = ('nui://ox_inventory/web/images/%s.png'):format(it.name),
            onSelect = function()
                local input = lib.inputDialog(it.label, {
                    { type = 'number', label = ('Amount ($%d each, cash only)'):format(it.price), default = 1, min = 1, max = 50, required = true },
                })
                if input then notify(lib.callback.await('mars_drugs:server:bmBuy', false, i, input[1])) end
                openDealer()
            end,
        }
    end
    lib.registerContext({ id = 'mars_bm_shop', title = 'Black market', options = options })
    lib.showContext('mars_bm_shop')
end

-- ─────────────────────────────────────────────────────────────
-- dealer + fire barrel (only spawned when the server says we are close)
-- ─────────────────────────────────────────────────────────────

local function hideDealer()
    if dealer then exports.ox_target:removeLocalEntity(dealer); DeleteEntity(dealer); dealer = nil end
    if barrel then DeleteEntity(barrel); barrel = nil end
    if fxHandle then StopParticleFxLooped(fxHandle, false); fxHandle = nil end
    dealerCoords = nil
end

RegisterNetEvent('mars_drugs:client:bmHide', hideDealer)

RegisterNetEvent('mars_drugs:client:bmShow', function(c)
    hideDealer()
    local BM = Config.BlackMarket
    local model = loadModel(BM.ped) and BM.ped or (loadModel(BM.pedFallback) and BM.pedFallback)
    if not model then return end
    local z = groundZ(c.x, c.y, c.z)
    dealerCoords = vec3(c.x, c.y, z)
    dealer = CreatePed(4, model, c.x, c.y, z, c.w, false, true)
    FreezeEntityPosition(dealer, true)
    SetEntityInvincible(dealer, true)
    SetBlockingOfNonTemporaryEvents(dealer, true)
    TaskStartScenarioInPlace(dealer, 'WORLD_HUMAN_SMOKING', 0, true)
    SetModelAsNoLongerNeeded(model)
    exports.ox_target:addLocalEntity(dealer, {
        { name = 'mars_bm_talk', icon = 'fa-solid fa-comment', label = 'Talk', onSelect = openDealer },
    })

    -- burning barrel next to him: the only sign you can see from far away
    local bx, by = c.x + math.cos(math.rad(c.w)) * 1.6, c.y + math.sin(math.rad(c.w)) * 1.6
    local barrelModel = `prop_barrel_02a`
    if loadModel(barrelModel) then
        local bz = groundZ(bx, by, z)
        barrel = CreateObject(barrelModel, bx, by, bz, false, false, false)
        PlaceObjectOnGroundProperly(barrel)
        FreezeEntityPosition(barrel, true)
        SetModelAsNoLongerNeeded(barrelModel)
        RequestNamedPtfxAsset('core')
        local t = GetGameTimer()
        while not HasNamedPtfxAssetLoaded('core') and GetGameTimer() - t < 3000 do Wait(20) end
        UseParticleFxAssetNextCall('core')
        fxHandle = StartParticleFxLoopedAtCoord('ent_amb_torch_fire', bx, by, bz + 1.0, 0.0, 0.0, 0.0, 2.0, false, false, false, false)
    end
end)

-- warm fire light (visible from a distance at night)
CreateThread(function()
    while true do
        if barrel and DoesEntityExist(barrel) then
            local p = GetEntityCoords(barrel)
            local flicker = 0.85 + math.random() * 0.3
            DrawLightWithRange(p.x, p.y, p.z + 1.3, 255, 120, 30, 12.0, 6.0 * flicker)
            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- informant (fixed place, only at night)
-- ─────────────────────────────────────────────────────────────

local tipBlips = {}

local function askInformant()
    if lib.alertDialog({ header = 'Informant', content = ('"You looking for the dealer? Information costs $%d. Cash."'):format(Config.Informant.price),
        centered = true, cancel = true, labels = { confirm = 'Pay', cancel = 'Leave' } }) ~= 'confirm' then return end
    local ok, msg, center, radius, seconds = lib.callback.await('mars_drugs:server:informantTip', false)
    notify(ok, msg)
    if not ok then return end
    for _, b in ipairs(tipBlips) do RemoveBlip(b) end
    local area = AddBlipForRadius(center.x, center.y, center.z, radius)
    SetBlipColour(area, 1); SetBlipAlpha(area, 110)
    tipBlips = { area }
    lib.notify({ title = 'Informant', description = ('The area is marked on your map (M) for %d minutes.'):format(math.floor(seconds / 60)), type = 'inform', duration = 8000 })
    SetTimeout(seconds * 1000, function() RemoveBlip(area) end)
end

local function hideInformant()
    if informant then exports.ox_target:removeLocalEntity(informant); DeleteEntity(informant); informant = nil end
end

CreateThread(function()
    while true do
        local I = Config.Informant
        local c = I.coords
        local near = #(GetEntityCoords(cache.ped) - c.xyz) < 80.0
        local open = GlobalState.marsInformantOpen == true
        if near and open and not informant then
            if loadModel(I.ped) then
                local z = groundZ(c.x, c.y, c.z)
                informant = CreatePed(4, I.ped, c.x, c.y, z, c.w, false, true)
                FreezeEntityPosition(informant, true)
                SetEntityInvincible(informant, true)
                SetBlockingOfNonTemporaryEvents(informant, true)
                TaskStartScenarioInPlace(informant, 'WORLD_HUMAN_BUM_STANDING', 0, true)
                SetModelAsNoLongerNeeded(I.ped)
                exports.ox_target:addLocalEntity(informant, {
                    { name = 'mars_informant', icon = 'fa-solid fa-map', label = 'Ask about the dealer', onSelect = askInformant },
                })
            end
        elseif (not near or not open) and informant then
            hideInformant()
        end
        Wait(2000)
    end
end)

RegisterNetEvent('mars_drugs:client:setting', function(path)
    if path == 'Informant.coords' then hideInformant() end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    hideDealer()
    hideInformant()
    for _, b in ipairs(tipBlips) do RemoveBlip(b) end
end)
