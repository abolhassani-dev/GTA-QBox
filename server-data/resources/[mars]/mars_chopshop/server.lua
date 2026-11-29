-- mars_chopshop – server (spec T-2)
-- Everything that matters is decided here: the target window is never sent to the client,
-- hacks and part removals are checked (distance, time, tools), money is paid only here.

local places            -- { fixer, smuggler, houses = {}, garages = {} }
local contracts = {}    -- [citizenid] = contract
local byId = {}         -- [contract id] = contract
local cooldowns = {}    -- [citizenid] = os.time() when a new contract is allowed
local lastGarage = 0
local nextId = 0
local signalAt = {}     -- [src] = GetGameTimer() of the last signal request
local hackTokens = {}   -- [src] = { token, at, cid }
local chopJobs = {}     -- [src] = { netId, part, at }
local pendingDelete = {} -- { veh, at }

-- ─────────────────────────────────────────────────────────────
-- helpers
-- ─────────────────────────────────────────────────────────────
local function getPlayer(src) return exports.qbx_core:GetPlayer(src) end
local function cid(src) local p = getPlayer(src) return p and p.PlayerData.citizenid end
local function isAdmin(src) return IsPlayerAceAllowed(src, 'admin') end
local function pos(src) return GetEntityCoords(GetPlayerPed(src)) end
local function v3(t) return vec3(t.x + 0.0, t.y + 0.0, t.z + 0.0) end
local function dist(a, b) return #(vec3(a.x, a.y, a.z) - vec3(b.x, b.y, b.z)) end
local function notify(src, msg, kind) if src then exports.qbx_core:Notify(src, msg, kind or 'inform', 7000) end end
local function now() return os.time() end
local function inVehicle(src) return GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 end

local function itemLabel(name)
    local it = exports.ox_inventory:Items(name)
    return it and it.label or name
end

local function addCash(src, amount, reason)
    local p = getPlayer(src)
    if p and amount > 0 then p.Functions.AddMoney('cash', amount, reason) end
end

local function takeCash(src, amount, reason)
    local p = getPlayer(src)
    if not p then return false end
    if (p.PlayerData.money.cash or 0) < amount then return false end
    return p.Functions.RemoveMoney('cash', amount, reason)
end

local function heat(src, amount, reason)
    pcall(function() exports.mars_heat:AddHeat(src, amount, reason) end)
end

local function policeAlert(coords, title, text, radius)
    pcall(function() exports.mars_heat:PoliceAlert(coords, title, text, radius) end)
end

local function save(key, value)
    MySQL.prepare('INSERT INTO mars_chop_state (k, v) VALUES (?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)', { key, json.encode(value) })
end

local function houseCenter(h)
    local x, y, z, n = 0, 0, 0, 0
    for _, w in ipairs(h.windows) do x, y, z, n = x + w.x, y + w.y, z + w.z, n + 1 end
    if n == 0 then return nil end
    return { x = x / n, y = y / n, z = z / n }
end

local function usableHouse(h) return #h.windows >= 2 and #h.parking >= 1 end

-- tool / scanner charges live in the item metadata ("uses"); durability shows the bar in the inventory
local function findCharged(src, item, max)
    local slots = exports.ox_inventory:Search(src, 'slots', item) or {}
    for _, s in ipairs(slots) do
        local uses = s.metadata and s.metadata.uses
        if uses == nil then uses = max end
        if uses > 0 then return s, uses end
    end
    return nil, slots[1] and 0 or nil   -- nil, 0 = has the item but worn out; nil, nil = has none
end

local function useCharge(src, slot, uses, max, label)
    uses = uses - 1
    if uses <= 0 then
        exports.ox_inventory:RemoveItem(src, slot.name, 1, nil, slot.slot)
        notify(src, ('Your %s is worn out.'):format(label), 'error')
        return
    end
    local meta = slot.metadata or {}
    meta.uses = uses
    meta.durability = math.floor(uses / max * 100)
    exports.ox_inventory:SetMetadata(src, slot.slot, meta)
end

local function removeKeys(src)
    if not src then return end
    local n = exports.ox_inventory:Search(src, 'count', CS.KeyItem) or 0
    if n > 0 then exports.ox_inventory:RemoveItem(src, CS.KeyItem, n) end
end

local function hasContractKey(src, c)
    for _, s in ipairs(exports.ox_inventory:Search(src, 'slots', CS.KeyItem) or {}) do
        if s.metadata and s.metadata.contract == c.id then return true end
    end
    return false
end

local function occupied(veh)
    for seat = -1, 6 do
        if GetPedInVehicleSeat(veh, seat) ~= 0 then return true end
    end
    return false
end

local function randomPlate()
    local letters = 'ABCDEFGHJKLMNPRSTUVWXYZ'
    for _ = 1, 20 do
        local l = ''
        for _ = 1, 3 do local i = math.random(#letters); l = l .. letters:sub(i, i) end
        local plate = ('%d%s %03d'):format(math.random(1, 9), l, math.random(0, 999))
        local taken = MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ? LIMIT 1', { plate })
        if not taken then
            local inUse = false
            for _, c in pairs(contracts) do if c.plate == plate then inUse = true end end
            if not inUse then return plate end
        end
    end
    return ('%dCH %03d'):format(math.random(1, 9), math.random(0, 999))
end

local function stat(c, field, amount)
    MySQL.prepare(('INSERT INTO mars_chop_stats (citizenid, %s) VALUES (?, ?) ON DUPLICATE KEY UPDATE %s = %s + VALUES(%s)')
        :format(field, field, field, field), { c, amount or 1 })
end

-- ─────────────────────────────────────────────────────────────
-- client info about a contract (never the target window)
-- ─────────────────────────────────────────────────────────────
local function clientInfo(c)
    local h = places.houses[c.house]
    local info = {
        id = c.id, phase = c.phase, plate = c.plate, model = c.model, modelLabel = c.modelLabel,
        class = CS.ClassLabels[c.class], address = h and h.address or '?', area = h and houseCenter(h),
        deadline = c.phase == 'chop' and c.chopDeadline or c.deadline, now = now(), fails = c.fails,
    }
    if (c.phase == 'drive' or c.phase == 'chop') and c.garage then
        local g = places.garages[c.garage]
        if g then info.garage = { label = g.label, x = g.x, y = g.y, z = g.z } end
    end
    return info
end

local function push(c) if c.src then TriggerClientEvent('mars_chopshop:client:contract', c.src, clientInfo(c)) end end

-- ─────────────────────────────────────────────────────────────
-- end of a contract
-- ─────────────────────────────────────────────────────────────
local endTexts = {
    time = 'Time is up. The Fixer cancelled the job.',
    hack = 'Too many failed hacks. The key signal is gone – the job is off.',
    destroyed = 'The car is wrecked. The job is off.',
    lost = 'The car is gone. The job is off.',
    offline = 'You disappeared for too long. The job is off.',
    jail = 'You got locked up. The job is off.',
    cancel = 'You cancelled the job.',
    admin = 'An admin cancelled the job.',
    done = 'Clean work. The Fixer paid you.',
}

local function endContract(c, reason)
    if not contracts[c.cid] then return end
    contracts[c.cid] = nil
    byId[c.id] = nil
    local cool = reason == 'cancel' and CS.CancelCooldown or CS.CooldownMinutes
    if reason ~= 'admin' then cooldowns[c.cid] = now() + cool * 60 end

    if c.src then
        removeKeys(c.src)
        TriggerClientEvent('mars_chopshop:client:ended', c.src, reason, endTexts[reason] or 'The job is over.')
        hackTokens[c.src] = nil
    end
    if c.veh and DoesEntityExist(c.veh) then
        local st = Entity(c.veh).state
        st:set('marsChopStrip', false, true)
        pendingDelete[#pendingDelete + 1] = { veh = c.veh, at = now() + (reason == 'done' and CS.BodyDeleteMinutes * 60 or 0) }
    end
    if reason ~= 'done' then stat(c.cid, 'failed', 1) end
end

local function finishContract(c)
    local bonus = CS.Bonus[c.class] or 0
    if c.src then
        addCash(c.src, bonus, 'chopshop-bonus')
        pcall(function() exports.mars_heat:AddRep(c.src, 'street', CS.StreetRep) end)
    else
        stat(c.cid, 'owed', bonus)   -- paid when the owner logs back in
    end
    stat(c.cid, 'done', 1)
    stat(c.cid, 'earned', bonus)
    endContract(c, 'done')
    if c.src then notify(c.src, ('The Fixer sent you $%d. The shell will be gone in a few minutes.'):format(bonus), 'success') end
end

-- ─────────────────────────────────────────────────────────────
-- places (database, falls back to config defaults)
-- ─────────────────────────────────────────────────────────────
local function npcs() return { fixer = places.fixer, smuggler = places.smuggler } end
local function savePlaces()
    save('places', places)
    TriggerClientEvent('mars_chopshop:client:npcs', -1, npcs())
end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS mars_chop_state (k VARCHAR(32) NOT NULL PRIMARY KEY, v LONGTEXT NOT NULL)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS mars_chop_stats (
        citizenid VARCHAR(50) NOT NULL PRIMARY KEY, done INT NOT NULL DEFAULT 0, failed INT NOT NULL DEFAULT 0,
        earned INT NOT NULL DEFAULT 0, owed INT NOT NULL DEFAULT 0)]])
    local raw = MySQL.scalar.await('SELECT v FROM mars_chop_state WHERE k = ?', { 'places' })
    places = raw and json.decode(raw) or json.decode(json.encode(CS.Default))
    places.houses = places.houses or {}
    places.garages = places.garages or {}
    local lg = MySQL.scalar.await('SELECT v FROM mars_chop_state WHERE k = ?', { 'lastGarage' })
    lastGarage = lg and tonumber(json.decode(lg)) or 0
    TriggerClientEvent('mars_chopshop:client:npcs', -1, npcs())
end)

lib.callback.register('mars_chopshop:server:npcs', function()
    while not places do Wait(100) end
    return npcs()
end)

local function nearNpc(src, which)
    local p = places and places[which]
    return p and dist(pos(src), p) <= 4.0
end

-- ─────────────────────────────────────────────────────────────
-- Fixer
-- ─────────────────────────────────────────────────────────────
local function activeCount() local n = 0 for _ in pairs(contracts) do n = n + 1 end return n end

local function pickHouse()
    local busy = {}
    for _, c in pairs(contracts) do busy[c.house] = true end
    local free = {}
    for i, h in ipairs(places.houses) do
        if usableHouse(h) and not busy[i] then free[#free + 1] = i end
    end
    if #free == 0 then return nil end
    return free[math.random(#free)]
end

lib.callback.register('mars_chopshop:server:fixer', function(src)
    if not nearNpc(src, 'fixer') then return nil end
    local c = contracts[cid(src)]
    local wait = (cooldowns[cid(src)] or 0) - now()
    return {
        contract = c and clientInfo(c), cooldown = wait > 0 and math.ceil(wait / 60) or 0,
        fee = CS.ContractFee, scannerPrice = CS.Scanner.price,
    }
end)

local function takeContract(src, free)
    local c0 = cid(src)
    if not c0 then return false, 'Your character is not loaded.' end
    if not free and not nearNpc(src, 'fixer') then return false, 'Talk to the Fixer.' end
    if contracts[c0] then return false, 'You already have a job. Finish it first.' end
    if not free and (cooldowns[c0] or 0) > now() then
        return false, ('Lay low for a while. Come back in %d minutes.'):format(math.ceil((cooldowns[c0] - now()) / 60))
    end
    if activeCount() >= CS.MaxActive then return false, 'Too many eyes on the street right now. Come back later.' end
    if #places.garages == 0 then return false, 'No work today. (Admin: no garage is set – /chopadmin)' end
    local house = pickHouse()
    if not house then return false, 'No work today. (Admin: no free house with 2+ windows and a parking spot – /chopadmin)' end

    local scanner, uses = findCharged(src, CS.Scanner.item, CS.Scanner.charges)
    if not scanner then
        return false, uses == 0 and 'Your Signal Scanner is dead. Buy a new one.' or 'Come back with a Signal Scanner.'
    end
    if not free and not takeCash(src, CS.ContractFee, 'chopshop-fee') then
        return false, ('The job costs $%d in cash.'):format(CS.ContractFee)
    end
    useCharge(src, scanner, uses, CS.Scanner.charges, 'Signal Scanner')

    local h = places.houses[house]
    local classes = CS.AreaClasses[h.area] or CS.AreaClasses.normal
    local class = classes[math.random(#classes)]
    local models = CS.Models[class]
    local model = models[math.random(#models)]
    nextId = nextId + 1
    local parts = {}
    for _, p in ipairs(CS.ClassParts[class]) do parts[p] = true end
    local c = {
        id = ('%d-%d'):format(now(), nextId), cid = c0, src = src, house = house,
        window = math.random(#h.windows), parking = math.random(#h.parking),
        class = class, model = model, modelLabel = model:sub(1, 1):upper() .. model:sub(2), plate = randomPlate(),
        phase = 'key', fails = 0, created = now(), deadline = now() + CS.ToGarageMinutes * 60,
        remaining = parts, busy = {},
    }
    contracts[c0] = c
    byId[c.id] = c
    push(c)
    local hasToolbox = (exports.ox_inventory:Search(src, 'count', CS.Tools.toolbox.item) or 0) > 0
    local msg = ('Your target is a %s, plate %s. The owner lives at %s. The key is somewhere in that house.')
        :format(c.modelLabel, c.plate, h.address)
    if not hasToolbox then msg = msg .. " You'll need a toolbox to strip it. Tool Master sells them." end
    return true, msg
end

lib.callback.register('mars_chopshop:server:take', function(src) return takeContract(src, false) end)

lib.callback.register('mars_chopshop:server:buyScanner', function(src)
    if not nearNpc(src, 'fixer') then return false, 'Talk to the Fixer.' end
    if not exports.ox_inventory:CanCarryItem(src, CS.Scanner.item, 1) then return false, 'Your pockets are full.' end
    if not takeCash(src, CS.Scanner.price, 'chopshop-scanner') then return false, ('The scanner costs $%d in cash.'):format(CS.Scanner.price) end
    exports.ox_inventory:AddItem(src, CS.Scanner.item, 1, { uses = CS.Scanner.charges, durability = 100 })
    return true, 'Here. Five jobs in it, if you do not mess up.'
end)

lib.callback.register('mars_chopshop:server:cancel', function(src)
    local c = contracts[cid(src)]
    if not c then return false, 'You have no job.' end
    if not nearNpc(src, 'fixer') then return false, 'Tell the Fixer in person.' end
    endContract(c, 'cancel')
    return true
end)

lib.callback.register('mars_chopshop:server:my', function(src)
    local c = contracts[cid(src)]
    return c and clientInfo(c)
end)

-- ─────────────────────────────────────────────────────────────
-- signal scanner + frequency hack
-- ─────────────────────────────────────────────────────────────
lib.callback.register('mars_chopshop:server:signal', function(src)
    local t = GetGameTimer()
    if signalAt[src] and t - signalAt[src] < 600 then return nil, 'wait' end
    signalAt[src] = t
    if (exports.ox_inventory:Search(src, 'count', CS.Scanner.item) or 0) == 0 then return nil, 'noscanner' end
    if inVehicle(src) then return nil, 'vehicle' end
    local c = contracts[cid(src)]
    if not c or c.phase ~= 'key' then return 0, false, c and c.plate end
    local h = places.houses[c.house]
    local p = pos(src)
    local S = CS.Signal
    local d = dist(p, h.windows[c.window])
    if d <= S.readyAt then return 100, true, c.plate end
    local s = 60 * math.max(0, 1 - d / S.farRange) + 40 * math.max(0, 1 - d / S.nearRange)
    for i, w in ipairs(h.windows) do
        if i ~= c.window then s = math.max(s, S.decoyMax * math.max(0, 1 - dist(p, w) / S.decoyRange)) end
    end
    s = s + math.random(-S.noise, S.noise)
    return math.floor(math.max(0, math.min(99, s))), false, c.plate
end)

lib.callback.register('mars_chopshop:server:hackStart', function(src)
    local c = contracts[cid(src)]
    if not c or c.phase ~= 'key' then return false, 'There is nothing to clone.' end
    if inVehicle(src) then return false, 'Get out of the vehicle.' end
    local h = places.houses[c.house]
    if dist(pos(src), h.windows[c.window]) > CS.Signal.readyAt + 1.0 then return false, 'The signal is too weak here.' end
    local scanner = findCharged(src, CS.Scanner.item, CS.Scanner.charges)
    if not scanner then return false, 'Your Signal Scanner is dead. Buy a new one from the Fixer.' end
    if not exports.ox_inventory:CanCarryItem(src, CS.KeyItem, 1) then return false, 'Your pockets are full.' end
    local token = math.random(100000, 999999999)
    hackTokens[src] = { token = token, at = GetGameTimer(), cid = c.cid }
    return true, token, CS.Hack.rounds
end)

lib.callback.register('mars_chopshop:server:hackResult', function(src, token, ok)
    local t = hackTokens[src]
    hackTokens[src] = nil
    local c = contracts[cid(src)]
    if not t or t.token ~= token or not c or c.cid ~= t.cid or c.phase ~= 'key' then return false, 'The hack timed out.' end
    local secs = (GetGameTimer() - t.at) / 1000
    local h = places.houses[c.house]
    local w = h.windows[c.window]
    if ok and (secs < CS.Hack.minSeconds or secs > CS.Hack.maxSeconds or dist(pos(src), w) > CS.Signal.readyAt + 2.0) then ok = false end

    if ok then
        exports.ox_inventory:AddItem(src, CS.KeyItem, 1, {
            plate = c.plate, contract = c.id, description = ('Cloned key – plate %s'):format(c.plate),
        })
        c.phase = 'car'
        push(c)
        return true, ('Key cloned. The %s (plate %s) is parked somewhere close.'):format(c.modelLabel, c.plate)
    end

    c.fails = c.fails + 1
    local scanner, uses = findCharged(src, CS.Scanner.item, CS.Scanner.charges)
    if scanner then useCharge(src, scanner, uses, CS.Scanner.charges, 'Signal Scanner') end
    if math.random(100) <= CS.HackAlertChance then
        policeAlert(w, 'Break-in attempt', 'A resident heard someone messing with a window.', 80.0)
    end
    if c.fails >= CS.MaxHackFails then
        endContract(c, 'hack')
        return false, endTexts.hack
    end
    push(c)
    return false, ('The signal slipped. %d tries left.'):format(CS.MaxHackFails - c.fails)
end)

-- ─────────────────────────────────────────────────────────────
-- the car
-- ─────────────────────────────────────────────────────────────
local function spawnCar(c)
    c.spawning = true
    local h = places.houses[c.house]
    local p = h.parking[c.parking]
    local veh = CreateVehicleServerSetter(GetHashKey(c.model), 'automobile', p.x + 0.0, p.y + 0.0, p.z + 0.0, (p.w or 0.0) + 0.0)
    for _ = 1, 50 do
        if veh and veh ~= 0 and DoesEntityExist(veh) then break end
        Wait(50)
    end
    c.spawning = false
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    if not contracts[c.cid] then DeleteEntity(veh) return end
    pcall(SetEntityOrphanMode, veh, 2)
    SetVehicleNumberPlateText(veh, c.plate)
    SetVehicleDoorsLocked(veh, 2)
    local st = Entity(veh).state
    st:set('marsChop', c.id, true)
    st:set('doorslockstate', 2, true)
    st:set('fuel', 100.0, true)
    st:set('marsChopPlate', c.plate, true)
    c.veh = veh
    c.netId = NetworkGetNetworkIdFromEntity(veh)
end

local function pickGarage()
    local inUse = {}
    for _, c in pairs(contracts) do if c.garage then inUse[c.garage] = true end end
    local list, fallback = {}, {}
    for i in ipairs(places.garages) do
        if i ~= lastGarage then
            fallback[#fallback + 1] = i
            if not inUse[i] then list[#list + 1] = i end
        end
    end
    if #list == 0 then list = fallback end
    if #list == 0 then list = { 1 } end
    local g = list[math.random(#list)]
    lastGarage = g
    save('lastGarage', g)
    return g
end

lib.callback.register('mars_chopshop:server:unlock', function(src, netId)
    local veh = NetworkGetEntityFromNetworkId(netId or 0)
    local c = contracts[cid(src)]
    if not c or veh == 0 or c.veh ~= veh then return false, 'This key does not fit.' end
    if c.phase ~= 'car' then return false, 'Not now.' end
    if not hasContractKey(src, c) then return false, 'You need the cloned key.' end
    if dist(pos(src), GetEntityCoords(veh)) > 4.0 then return false, 'Get closer.' end
    SetVehicleDoorsLocked(veh, 1)
    Entity(veh).state:set('doorslockstate', 1, true)
    pcall(function() exports.qbx_vehiclekeys:GiveKeys(src, veh, true) end)
    c.phase = 'drive'
    c.stolenAt = now()
    c.garage = pickGarage()
    heat(src, CS.UnlockHeat, 'chopshop-steal')
    push(c)
    local g = places.garages[c.garage]
    return true, ('Got it. Bring it to %s. It is marked on your GPS.'):format(g.label)
end)

-- ─────────────────────────────────────────────────────────────
-- stripping parts (anyone with the tool may help; the part goes to whoever takes it off)
-- ─────────────────────────────────────────────────────────────
local function leftList(c)
    local t = {}
    for p in pairs(c.remaining) do t[#t + 1] = p end
    return t
end

local function chopCar(netId)
    local veh = NetworkGetEntityFromNetworkId(netId or 0)
    if veh == 0 or not DoesEntityExist(veh) then return end
    local c = byId[Entity(veh).state.marsChop or '']
    if not c or c.veh ~= veh then return end
    return c, veh
end

lib.callback.register('mars_chopshop:server:chopStart', function(src, netId, part)
    local c, veh = chopCar(netId)
    local def = CS.Parts[part or '']
    if not c or not def then return false, 'Nothing to take here.' end
    if c.phase ~= 'chop' then return false, 'Bring it into the garage first.' end
    if not c.remaining[part] then return false, 'That part is already gone.' end
    if def.needs and c.remaining[def.needs] then return false, ('Take off the %s first.'):format(CS.Parts[def.needs].label:lower()) end
    local b = c.busy[part]
    if b and b.src ~= src and GetGameTimer() - b.at < (def.seconds + 10) * 1000 then return false, 'Someone is already on that part.' end
    if inVehicle(src) then return false, 'Get out of the vehicle.' end
    if dist(pos(src), GetEntityCoords(veh)) > 4.5 then return false, 'Get closer.' end
    local g = places.garages[c.garage]
    if not g or dist(GetEntityCoords(veh), g) > CS.GarageRadius then return false, 'The car has to stay in the garage.' end
    local tool = CS.Tools[def.tool]
    local slot, uses = findCharged(src, tool.item, tool.uses)
    if not slot then return false, uses == 0 and ('Your %s is worn out.'):format(tool.label) or ('You need a %s.'):format(tool.label) end
    if not exports.ox_inventory:CanCarryItem(src, def.item, 1) then return false, 'Your pockets are full.' end
    c.busy[part] = { src = src, at = GetGameTimer() }
    chopJobs[src] = { netId = netId, part = part, at = GetGameTimer(), contract = c.id }
    return true, def.seconds, def.tool
end)

lib.callback.register('mars_chopshop:server:chopFinish', function(src, netId, part, ok)
    local j = chopJobs[src]
    chopJobs[src] = nil
    local c, veh = chopCar(netId)
    if not j or not c or j.netId ~= netId or j.part ~= part or j.contract ~= c.id then return false end
    local def = CS.Parts[part]
    if c.busy[part] and c.busy[part].src == src then c.busy[part] = nil end
    if not ok then return false end
    if (GetGameTimer() - j.at) / 1000 < def.seconds - 1 then return false, 'Too fast.' end
    if not c.remaining[part] or c.phase ~= 'chop' then return false, 'That part is already gone.' end
    if dist(pos(src), GetEntityCoords(veh)) > 5.0 then return false, 'You walked away.' end
    local tool = CS.Tools[def.tool]
    local slot, uses = findCharged(src, tool.item, tool.uses)
    if not slot then return false, ('You need a %s.'):format(tool.label) end
    if not exports.ox_inventory:CanCarryItem(src, def.item, 1) then return false, 'Your pockets are full.' end

    useCharge(src, slot, uses, tool.uses, tool.label)
    exports.ox_inventory:AddItem(src, def.item, 1, { stolen = c.plate })   -- hidden tag for police work later (F-3)
    c.remaining[part] = nil
    local st = Entity(veh).state
    local off = st.marsChopOff or {}
    off[#off + 1] = part
    st:set('marsChopOff', off, true)
    st:set('marsChopLeft', leftList(c), true)
    heat(src, math.random(CS.PartHeat[1], CS.PartHeat[2]), 'chopshop-part')
    if def.loud then
        local chance = CS.GrinderAlertChance
        pcall(function() chance = exports.mars_heat:AlertChance(src, CS.GrinderAlertChance) end)
        if math.random(100) <= chance then
            policeAlert(GetEntityCoords(veh), 'Loud metal cutting', 'Neighbors hear an angle grinder in a garage.', 120.0)
        end
    end
    if next(c.remaining) == nil then finishContract(c) end
    return true, ('You took the %s.'):format(def.label:lower())
end)

-- ─────────────────────────────────────────────────────────────
-- smuggler (only while Tool Master is closed)
-- ─────────────────────────────────────────────────────────────
local function yardOpen()
    if GetResourceState('mars_toolmaster') ~= 'started' then return false end
    local ok, open = pcall(function() return exports.mars_toolmaster:IsOpen() end)
    return ok and open
end

lib.callback.register('mars_chopshop:server:smuggler', function(src)
    if not nearNpc(src, 'smuggler') then return nil end
    local items = {}
    for item, price in pairs(CS.Smuggler) do
        local n = exports.ox_inventory:Search(src, 'count', item) or 0
        items[#items + 1] = { item = item, label = itemLabel(item), price = price, count = n }
    end
    table.sort(items, function(a, b) return a.label < b.label end)
    return { open = yardOpen(), items = items }
end)

lib.callback.register('mars_chopshop:server:smugglerSell', function(src, item)
    if not nearNpc(src, 'smuggler') then return false, 'Too far.' end
    if yardOpen() then return false, 'Tool Master is open. Go sell there, I do not need the heat.' end
    local price = CS.Smuggler[item or '']
    if not price then return false, 'I do not buy that.' end
    local n = exports.ox_inventory:Search(src, 'count', item) or 0
    if n <= 0 then return false, 'You have none.' end
    if not exports.ox_inventory:RemoveItem(src, item, n) then return false, 'Something went wrong.' end
    addCash(src, n * price, 'chopshop-smuggler')
    return true, ('Sold %dx %s for $%d.'):format(n, itemLabel(item), n * price)
end)

-- ─────────────────────────────────────────────────────────────
-- main loop: spawn, timers, arrival, police report, cleanup
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(2000)
        if places then
            local t = now()
            for _, c in pairs(contracts) do
                local h = places.houses[c.house]
                if c.src and not GetPlayerName(c.src) then c.src = nil; c.offlineSince = t end
                if not c.src then
                    if t - (c.offlineSince or t) > CS.OfflineMinutes * 60 then endContract(c, 'offline') end
                elseif (c.phase ~= 'chop' and t > c.deadline) or (c.phase == 'chop' and t > c.chopDeadline) then
                    endContract(c, 'time')
                else
                    local p = getPlayer(c.src)
                    local meta = p and p.PlayerData.metadata or {}
                    if (tonumber(meta.injail) or 0) > 0 then
                        endContract(c, 'jail')
                    elseif c.veh then
                        if not DoesEntityExist(c.veh) then
                            endContract(c, 'lost')
                        elseif GetVehicleEngineHealth(c.veh) <= -3900.0 then
                            endContract(c, 'destroyed')
                        else
                            if (c.phase == 'drive' or c.phase == 'chop') and not c.reported and t - c.stolenAt >= CS.StolenReportMinutes * 60 then
                                c.reported = true
                                pcall(function()
                                    exports.mars_heat:PoliceNotice('Stolen vehicle', ('%s, plate %s. Reported stolen by the owner.'):format(c.modelLabel, c.plate))
                                end)
                            end
                            if c.phase == 'drive' then
                                local g = places.garages[c.garage]
                                if g and dist(GetEntityCoords(c.veh), g) <= CS.GarageRadius then
                                    c.phase = 'chop'
                                    c.chopDeadline = t + CS.ChopMinutes * 60
                                    local st = Entity(c.veh).state
                                    st:set('marsChopLeft', leftList(c), true)
                                    st:set('marsChopStrip', true, true)
                                    push(c)
                                    notify(c.src, ('Good. Now strip it: you have %d minutes.'):format(CS.ChopMinutes), 'success')
                                end
                            end
                        end
                    elseif (c.phase == 'key' or c.phase == 'car') and not c.spawning and h then
                        local park = h.parking[c.parking]
                        if park and dist(pos(c.src), park) <= CS.SpawnDistance then c.spawning = true; CreateThread(function() spawnCar(c) end) end
                    end
                end
            end
            for i = #pendingDelete, 1, -1 do
                local d = pendingDelete[i]
                if not DoesEntityExist(d.veh) then
                    table.remove(pendingDelete, i)
                elseif t >= d.at and not occupied(d.veh) then
                    DeleteEntity(d.veh)
                    table.remove(pendingDelete, i)
                end
            end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- players leaving / coming back
-- ─────────────────────────────────────────────────────────────
AddEventHandler('playerDropped', function()
    local src = source
    signalAt[src], hackTokens[src] = nil, nil
    local j = chopJobs[src]
    chopJobs[src] = nil
    if j then local c = byId[j.contract]; if c and c.busy[j.part] then c.busy[j.part] = nil end end
    for _, c in pairs(contracts) do
        if c.src == src then c.src = nil; c.offlineSince = now() end
    end
end)

AddEventHandler('QBCore:Server:OnPlayerLoaded', function()
    local src = source
    local c0 = cid(src)
    if not c0 then return end
    local c = contracts[c0]
    if c then
        c.src = src
        c.offlineSince = nil
        SetTimeout(3000, function() push(c) end)
    else
        removeKeys(src)   -- a key from a contract that is already over
    end
    local owed = MySQL.scalar.await('SELECT owed FROM mars_chop_stats WHERE citizenid = ?', { c0 })
    if owed and owed > 0 then
        MySQL.prepare.await('UPDATE mars_chop_stats SET owed = 0 WHERE citizenid = ?', { c0 })
        addCash(src, owed, 'chopshop-bonus')
        notify(src, ('The Fixer kept $%d for you from your last job.'):format(owed), 'success')
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, c in pairs(contracts) do
        if c.veh and DoesEntityExist(c.veh) and not occupied(c.veh) then DeleteEntity(c.veh) end
        if c.src then removeKeys(c.src) end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- /chopadmin
-- ─────────────────────────────────────────────────────────────
local function adminData()
    local houses = {}
    for i, h in ipairs(places.houses) do
        houses[i] = { label = h.label, address = h.address, area = h.area, windows = h.windows, parking = h.parking, usable = usableHouse(h) }
    end
    local list = {}
    for _, c in pairs(contracts) do
        list[#list + 1] = { owner = c.src and GetPlayerName(c.src) or ('offline ' .. c.cid), phase = c.phase, plate = c.plate,
            model = c.modelLabel, house = places.houses[c.house] and places.houses[c.house].label, window = c.window, garage = c.garage }
    end
    return { houses = houses, garages = places.garages, fixer = places.fixer, smuggler = places.smuggler, contracts = list }
end

local function here(src, withHeading)
    local c = pos(src)
    local t = { x = math.floor(c.x * 100) / 100, y = math.floor(c.y * 100) / 100, z = math.floor(c.z * 100) / 100 }
    if withHeading then t.w = math.floor(GetEntityHeading(GetPlayerPed(src)) * 10) / 10 end
    return t
end

local function houseInUse(i) for _, c in pairs(contracts) do if c.house == i then return true end end return false end
local function garageInUse(i) for _, c in pairs(contracts) do if c.garage == i then return true end end return false end

lib.callback.register('mars_chopshop:admin', function(src, action, arg)
    if not isAdmin(src) then return nil end
    if action == 'data' then return adminData() end
    local h = type(arg) == 'table' and places.houses[tonumber(arg.house) or 0]
    if action == 'addHouse' then
        if type(arg) ~= 'table' or not arg.label or arg.label == '' then return false, 'Name needed.' end
        places.houses[#places.houses + 1] = { label = tostring(arg.label), address = tostring(arg.address or arg.label),
            area = CS.AreaClasses[arg.area] and arg.area or 'normal', windows = {}, parking = {} }
        savePlaces()
        return true, ('House #%d added. Now add its windows and a parking spot.'):format(#places.houses), #places.houses
    elseif action == 'addWindow' or action == 'addParking' then
        if not h then return false, 'Pick a house.' end
        local list = action == 'addWindow' and h.windows or h.parking
        list[#list + 1] = here(src, action == 'addParking')
        savePlaces()
        return true, ('%s #%d saved.'):format(action == 'addWindow' and 'Window' or 'Parking spot', #list)
    elseif action == 'removeLastWindow' or action == 'removeLastParking' then
        if not h then return false, 'Pick a house.' end
        if houseInUse(tonumber(arg.house)) then return false, 'A contract uses this house right now.' end
        local list = action == 'removeLastWindow' and h.windows or h.parking
        if #list == 0 then return false, 'Nothing to remove.' end
        list[#list] = nil
        savePlaces()
        return true, 'Removed.'
    elseif action == 'removeHouse' then
        if not h then return false, 'Pick a house.' end
        if houseInUse(tonumber(arg.house)) then return false, 'A contract uses this house right now.' end
        table.remove(places.houses, tonumber(arg.house))
        -- shift house numbers of running contracts
        for _, c in pairs(contracts) do if c.house > tonumber(arg.house) then c.house = c.house - 1 end end
        savePlaces()
        return true, 'House removed.'
    elseif action == 'addGarage' then
        local g = here(src, true)
        g.label = tostring(type(arg) == 'table' and arg.label or 'Garage')
        places.garages[#places.garages + 1] = g
        savePlaces()
        return true, ('Garage #%d saved.'):format(#places.garages)
    elseif action == 'removeGarage' then
        local i = tonumber(type(arg) == 'table' and arg.garage) or 0
        if not places.garages[i] then return false, 'Unknown garage.' end
        if garageInUse(i) then return false, 'A contract uses this garage right now.' end
        table.remove(places.garages, i)
        for _, c in pairs(contracts) do if c.garage and c.garage > i then c.garage = c.garage - 1 end end
        if lastGarage == i then lastGarage = 0 elseif lastGarage > i then lastGarage = lastGarage - 1 end
        savePlaces()
        return true, 'Garage removed.'
    elseif action == 'moveFixer' or action == 'moveSmuggler' then
        places[action == 'moveFixer' and 'fixer' or 'smuggler'] = here(src, true)
        savePlaces()
        return true, 'Moved.'
    elseif action == 'testContract' then
        return takeContract(src, true)
    elseif action == 'resetCooldown' then
        cooldowns[cid(src)] = nil
        return true, 'Your cooldown is cleared.'
    elseif action == 'cancelAll' then
        for _, c in pairs(contracts) do endContract(c, 'admin') end
        return true, 'All contracts cancelled.'
    elseif action == 'giveTools' then
        exports.ox_inventory:AddItem(src, CS.Scanner.item, 1, { uses = CS.Scanner.charges, durability = 100 })
        exports.ox_inventory:AddItem(src, CS.Tools.toolbox.item, 1, { uses = CS.Tools.toolbox.uses, durability = 100 })
        exports.ox_inventory:AddItem(src, CS.Tools.grinder.item, 1, { uses = CS.Tools.grinder.uses, durability = 100 })
        return true, 'Scanner, toolbox and grinder added.'
    end
    return false, 'Unknown action.'
end)

-- the usable scanner item
-- (retry: on VMP qbx_core's exports are not always ready when this starts)
CreateThread(function()
    for _ = 1, 60 do
        local ok = pcall(function()
            exports.qbx_core:CreateUseableItem(CS.Scanner.item, function(source)
                TriggerClientEvent('mars_chopshop:client:toggleScanner', source)
            end)
        end)
        if ok then return end
        Wait(1000)
    end
    print('^1[mars_chopshop] could not make the scanner usable (qbx_core not ready)^0')
end)
