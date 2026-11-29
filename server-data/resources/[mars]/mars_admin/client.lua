-- mars_admin client: noclip on one key.
-- Press the key: noclip turns on and a message says so. Press again: off.
-- Controls while flying: W/S forward/back, A/D sideways, SPACE up, CTRL down,
-- SHIFT fast, ALT slow. In a vehicle, the vehicle flies with you.

local active = false
local speeds = { slow = 0.15, normal = 1.0, fast = 4.0 }

local function target()
    local veh = GetVehiclePedIsIn(cache.ped, false)
    if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == cache.ped then return veh end
    return cache.ped
end

local function setFlying(entity, on)
    SetEntityCollision(entity, not on, not on)
    FreezeEntityPosition(entity, on)
    SetEntityInvincible(entity, on)
    SetEntityVisible(entity, not on, false)
    NetworkSetEntityInvisibleToNetwork(entity, on)   -- others must not see the admin at all
    if entity ~= cache.ped then
        NetworkSetEntityInvisibleToNetwork(cache.ped, on)
        SetEntityVisible(cache.ped, not on, false)
        SetEntityInvincible(cache.ped, on)
    end
end

local function stop()
    if not active then return end
    active = false
    local e = target()
    setFlying(e, false)
    if e ~= cache.ped then setFlying(cache.ped, false) end
    lib.hideTextUI()
    lib.notify({ title = 'Admin', description = 'Noclip OFF', type = 'inform' })
    lib.callback.await('mars_admin:server:noclip', false, false)
end

local function start()
    if not lib.callback.await('mars_admin:server:noclip', false, true) then
        return lib.notify({ title = 'Admin', description = 'Only admins can use noclip.', type = 'error' })
    end
    active = true
    lib.notify({ title = 'Admin', description = 'Noclip ON', type = 'success' })
    lib.showTextUI('NOCLIP  ·  W/S/A/D move  ·  SPACE up  ·  CTRL down  ·  SHIFT fast  ·  ALT slow', { position = 'top-center', icon = 'fa-solid fa-ghost' })
    CreateThread(function()
        local entity = target()
        setFlying(entity, true)
        while active do
            -- leaving or entering a vehicle while flying switches what flies
            local now = target()
            if now ~= entity then setFlying(entity, false); entity = now; setFlying(entity, true) end

            DisableControlAction(0, 30, true); DisableControlAction(0, 31, true)   -- move
            DisableControlAction(0, 21, true); DisableControlAction(0, 19, true)   -- sprint, alt
            DisableControlAction(0, 22, true); DisableControlAction(0, 36, true)   -- jump, duck
            DisableControlAction(0, 24, true); DisableControlAction(0, 25, true)   -- attack, aim
            DisableControlAction(0, 71, true); DisableControlAction(0, 72, true)   -- vehicle gas/brake

            local speed = IsDisabledControlPressed(0, 21) and speeds.fast or (IsDisabledControlPressed(0, 19) and speeds.slow or speeds.normal)
            local rot = GetGameplayCamRot(2)
            local pitch, yaw = math.rad(rot.x), math.rad(rot.z)
            local forward = vec3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch))
            local right = vec3(math.cos(yaw), math.sin(yaw), 0.0)
            local move = vec3(0.0, 0.0, 0.0)
            if IsDisabledControlPressed(0, 32) then move = move + forward end      -- W
            if IsDisabledControlPressed(0, 33) then move = move - forward end      -- S
            if IsDisabledControlPressed(0, 35) then move = move + right end        -- D
            if IsDisabledControlPressed(0, 34) then move = move - right end        -- A
            if IsDisabledControlPressed(0, 22) then move = move + vec3(0.0, 0.0, 1.0) end  -- SPACE
            if IsDisabledControlPressed(0, 36) then move = move - vec3(0.0, 0.0, 1.0) end  -- CTRL

            local pos = GetEntityCoords(entity)
            local nextPos = pos + move * speed
            SetEntityCoordsNoOffset(entity, nextPos.x, nextPos.y, nextPos.z, true, true, true)
            SetEntityHeading(entity, rot.z)
            SetLocalPlayerVisibleLocally(true)
            Wait(0)
        end
    end)
end

RegisterCommand('+mars_noclip', function()
    if active then stop() else start() end
end, false)
RegisterCommand('-mars_noclip', function() end, false)
RegisterKeyMapping('+mars_noclip', 'Admin: noclip on/off', 'keyboard', 'F2')

-- every client also hides admins in noclip itself (state bag "marsNoclip"), so the admin
-- stays invisible even if the game's own visibility sync is late or does not work on VMP
local hidden = {}
AddStateBagChangeHandler('marsNoclip', nil, function(bagName, _, value)
    local ply = GetPlayerFromStateBagName(bagName)
    if ply == 0 or ply == PlayerId() then return end
    hidden[GetPlayerServerId(ply)] = value == true or nil
end)
CreateThread(function()
    while true do
        if next(hidden) then
            for sid in pairs(hidden) do
                local ply = GetPlayerFromServerId(sid)
                if ply ~= -1 then
                    local ped = GetPlayerPed(ply)
                    SetEntityLocallyInvisible(ped)
                    SetEntityNoCollisionEntity(cache.ped, ped, true)
                    local veh = GetVehiclePedIsIn(ped, false)
                    if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then SetEntityLocallyInvisible(veh) end
                end
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- the resource stopping always ends noclip (you cannot die while flying: invincible)
AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() and active then
        active = false
        setFlying(target(), false); setFlying(cache.ped, false); lib.hideTextUI()
    end
end)
