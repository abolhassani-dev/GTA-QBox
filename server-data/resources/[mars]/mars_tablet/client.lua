-- Mars Tablet (client): opens the tablet and passes app calls to the app's resource
local isOpen, prop = false, nil
local resources = {}
for _, a in ipairs(TabletConfig.Apps) do if a.resource then resources[a.id] = a.resource end end

local function startAnim()
    local ped = PlayerPedId()
    local a, p = TabletConfig.Anim, TabletConfig.Prop
    lib.requestAnimDict(a.dict, 5000)
    TaskPlayAnim(ped, a.dict, a.clip, 3.0, 3.0, -1, 49, 0, false, false, false)
    lib.requestModel(p.model, 5000)
    prop = CreateObject(joaat(p.model), 0.0, 0.0, 0.0, true, true, false)
    AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, p.bone), p.pos.x, p.pos.y, p.pos.z, p.rot.x, p.rot.y, p.rot.z, true, true, false, true, 1, true)
end

local function stopAnim()
    ClearPedTasks(PlayerPedId())
    if prop and DoesEntityExist(prop) then DeleteEntity(prop) end
    prop = nil
end

local function close()
    if not isOpen then return end
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'close' })
    stopAnim()
end

RegisterNetEvent('mars_tablet:client:open', function()
    if isOpen or IsPedInAnyVehicle(PlayerPedId(), false) and GetPedInVehicleSeat(GetVehiclePedIsIn(PlayerPedId(), false), -1) == PlayerPedId() then return end
    local data = lib.callback.await('mars_tablet:server:apps', false)
    if not data then return end
    isOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ type = 'open', data = data, images = 'nui://ox_inventory/web/images/' })
    startAnim()
end)

RegisterNUICallback('close', function(_, cb) cb('ok'); close() end)

-- every app action: '<resource>:tablet:<action>' (the server checks the rank again)
RegisterNUICallback('call', function(req, cb)
    local res = resources[req.app]
    if not res then return cb({ ok = false, msg = 'This app is not installed.' }) end
    local result = lib.callback.await(('%s:tablet:%s'):format(res, req.action), false, req.data)
    cb(result == nil and { ok = false, msg = 'No answer.' } or result)
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then close() end
end)
