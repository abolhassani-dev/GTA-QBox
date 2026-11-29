-- Mars drugs – black market dealer (night only, moves every day, no map blip)
-- and the informant who sells a rough map area for the dealer.
-- The dealer's real position is never sent to players who are far away.

local BM = Config.BlackMarket
local spots = {}            -- [id] = { id, coords = vec4 }
local state = { spot = nil, prev = nil, rotation = 0, history = {}, rotatedAt = 0 }
local tipsBought = {}       -- [citizenid] = rotation number
local forceOpen = nil       -- admin test: true / false / nil (= real time)
local shown = {}            -- [src] = true when the dealer is spawned for that player

local function notify(src, msg, kind)
    TriggerClientEvent('ox_lib:notify', src, { title = 'Mars', description = msg, type = kind or 'inform' })
end

local function gameHour()
    local t = GlobalState.currentTime
    return t and t.hour or tonumber(os.date('%H'))
end

local function isNight(openHour, closeHour)
    local h = gameHour()
    if openHour > closeHour then return h >= openHour or h < closeHour end
    return h >= openHour and h < closeHour
end

local function isOpen()
    if forceOpen ~= nil then return forceOpen end
    return isNight(BM.openHour, BM.closeHour)
end

local function saveState()
    MySQL.query('REPLACE INTO mars_drugs_settings (path, value) VALUES (?, ?)',
        { '_blackmarket_state', json.encode({ spot = state.spot, prev = state.prev, rotation = state.rotation,
          history = state.history, rotatedAt = state.rotatedAt }) })
end

local function spotCoords(id)
    local s = spots[id]
    return s and s.coords
end

-- choose a new spot, never one of the last BM.noRepeat
local function rotate(reason)
    local recent = {}
    for _, id in ipairs(state.history) do recent[id] = true end
    local pool, fallback = {}, {}
    for id in pairs(spots) do
        if id ~= state.spot then
            fallback[#fallback + 1] = id
            if not recent[id] then pool[#pool + 1] = id end
        end
    end
    if #pool == 0 then pool = fallback end
    if #pool == 0 then return end
    state.prev = state.spot
    state.spot = pool[math.random(#pool)]
    table.insert(state.history, 1, state.spot)
    while #state.history > BM.noRepeat do table.remove(state.history) end
    state.rotation = state.rotation + 1
    state.rotatedAt = os.time()
    saveState()
    -- everyone who could see the old dealer loses him
    for src in pairs(shown) do TriggerClientEvent('mars_drugs:client:bmHide', src) end
    shown = {}
    print(('[mars_drugs] black market moved to spot #%d (%s)'):format(state.spot, reason or 'schedule'))
end

MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `mars_bm_spots` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `h` FLOAT NOT NULL DEFAULT 0,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    local rows = MySQL.query.await('SELECT * FROM mars_bm_spots') or {}
    if #rows == 0 then
        for _, c in ipairs(BM.spots) do
            MySQL.insert.await('INSERT INTO mars_bm_spots (x, y, z, h) VALUES (?, ?, ?, ?)', { c.x, c.y, c.z, c.w })
        end
        rows = MySQL.query.await('SELECT * FROM mars_bm_spots') or {}
    end
    for _, r in ipairs(rows) do spots[r.id] = { id = r.id, coords = vec4(r.x, r.y, r.z, r.h) } end

    local saved = MySQL.scalar.await('SELECT value FROM mars_drugs_settings WHERE path = ?', { '_blackmarket_state' })
    saved = saved and json.decode(saved)
    if type(saved) == 'table' then
        state.spot, state.prev = saved.spot, saved.prev
        state.rotation, state.history, state.rotatedAt = saved.rotation or 0, saved.history or {}, saved.rotatedAt or 0
    end
    if not spots[state.spot or -1] then rotate('first start') end
    print(('[mars_drugs] black market: %d spots, dealer at spot #%s'):format(#rows, tostring(state.spot)))
end)

-- schedule + police + who is close enough to see the dealer
CreateThread(function()
    while true do
        Wait(2000)
        if state.spot then
            -- the daily move waits until nobody is watching (at most 1 extra hour)
            local due = os.time() - state.rotatedAt >= BM.rotateHours * 3600
            if due and (next(shown) == nil or os.time() - state.rotatedAt >= (BM.rotateHours + 1) * 3600) then rotate('schedule') end

            local c = spotCoords(state.spot)
            local open = isOpen()
            if c then
                local spooked = false
                for _, id in ipairs(GetPlayers()) do
                    local src = tonumber(id)
                    local d = #(GetEntityCoords(GetPlayerPed(src)) - c.xyz)
                    if open and d < BM.policeRadius and MarsDrugs.isPolice(src) then spooked = true end
                    -- at closing time he stays for players who can already see him, until they leave
                    local should = d < BM.showDistance and (open or shown[src])
                    if should and not shown[src] then
                        shown[src] = true
                        TriggerClientEvent('mars_drugs:client:bmShow', src, c)
                    elseif not should and shown[src] then
                        shown[src] = nil
                        TriggerClientEvent('mars_drugs:client:bmHide', src)
                    end
                end
                -- police close: the dealer does NOT vanish in front of anyone (that gave him away).
                -- He acts like a normal guy and refuses to sell; he moves to a new spot later,
                -- when no player is close enough to see him go.
                if spooked then
                    state.spookedUntil = os.time() + BM.spookMinutes * 60
                    state.mustMove = true
                end
                if state.mustMove and not spooked and next(shown) == nil then
                    state.mustMove = false
                    rotate('police were nearby')
                end
            end
            GlobalState.marsInformantOpen = open
        end
    end
end)

AddEventHandler('playerDropped', function() shown[source] = nil end)

-- ─────────────────────────────────────────────────────────────
-- dealer shop
-- ─────────────────────────────────────────────────────────────

local function streetDiscount(src)
    if GetResourceState('mars_heat') ~= 'started' then return 0 end
    local ok, rep = pcall(function() return exports.mars_heat:GetRep(src, 'street') end)
    return (ok and rep and (rep.level or 1) >= 2) and BM.repDiscount or 0
end

local function dealerItems(src)
    local discount = streetDiscount(src)
    local function price(p) return math.floor(p * (100 - discount) / 100 + 0.5) end
    local list = {}
    for _, it in ipairs(BM.items) do
        local def = exports.ox_inventory:Items(it.name)
        list[#list + 1] = { name = it.name, label = def and def.label or it.name, price = price(it.price) }
    end
    for _, key in ipairs(Config.StrainOrder) do
        local s = Config.Strains[key]
        if s and s.enabled ~= false then
            local mult = s.category == 'weed' and BM.weedSeedMult or 1
            list[#list + 1] = { name = 'mars_seed', strain = key, seed = true, label = ('%s Seed'):format(s.label),
                description = ('%s • better genetics'):format(Config.Categories[s.category].label),
                price = price(s.seedPrice * mult) }
        end
    end
    return list, discount
end

local function spookedNow() return (state.spookedUntil or 0) > os.time() end

local function nearDealer(src)
    local c = spotCoords(state.spot)
    return c and isOpen() and #(GetEntityCoords(GetPlayerPed(src)) - c.xyz) < 5.0
end

lib.callback.register('mars_drugs:server:bmList', function(src)
    if not nearDealer(src) then return nil end
    if spookedNow() or MarsDrugs.isPolice(src) then return { refuse = true } end
    local list, discount = dealerItems(src)
    return { items = list, discount = discount }
end)

lib.callback.register('mars_drugs:server:bmBuy', function(src, index, amount)
    if not nearDealer(src) then return false, 'The dealer is gone.' end
    if spookedNow() or MarsDrugs.isPolice(src) then return false, '"Not now. Walk away."' end
    local item = dealerItems(src)[tonumber(index) or 0]
    amount = math.floor(tonumber(amount) or 0)
    if not item or amount < 1 or amount > 50 then return false, 'Invalid amount.' end
    local meta = item.seed and Config.SeedMeta(item.strain, nil, 'black') or nil
    if not exports.ox_inventory:CanCarryItem(src, item.name, amount, meta) then return false, 'You cannot carry that much.' end
    local player = MarsDrugs.getPlayer(src)
    local cost = item.price * amount
    -- the black market only takes cash
    if not player or not player.Functions.RemoveMoney('cash', cost, 'black-market') then
        return false, ('The dealer wants $%d in cash.'):format(cost)
    end
    exports.ox_inventory:AddItem(src, item.name, amount, meta)
    return true, ('Bought %d × %s for $%d.'):format(amount, item.label, cost)
end)

-- ─────────────────────────────────────────────────────────────
-- informant
-- ─────────────────────────────────────────────────────────────

lib.callback.register('mars_drugs:server:informantTip', function(src)
    local I = Config.Informant
    if not isOpen() then return false, 'Nobody is here during the day.' end
    if #(GetEntityCoords(GetPlayerPed(src)) - I.coords.xyz) > 5.0 then return false, 'You are too far away.' end
    local cid = MarsDrugs.citizenId(src)
    if not cid then return false, 'Try again.' end
    if tipsBought[cid] == state.rotation then return false, '"I already told you everything I know. Come back another day."' end
    local player = MarsDrugs.getPlayer(src)
    if not player or not player.Functions.RemoveMoney('cash', I.price, 'informant') then
        return false, ('"Information costs $%d. Cash."'):format(I.price)
    end
    tipsBought[cid] = state.rotation

    -- sometimes the tip is old: the circle is around the previous spot
    local target = spotCoords(state.spot)
    if state.prev and spotCoords(state.prev) and math.random(100) <= I.staleChance then target = spotCoords(state.prev) end
    -- the circle's centre is NOT the spot: random point inside 60% of the radius
    local a, r = math.random() * math.pi * 2, math.sqrt(math.random()) * I.radius * 0.6
    local center = vec3(target.x + math.cos(a) * r, target.y + math.sin(a) * r, target.z)
    return true, '"Somewhere around here, after dark. Look for the fire barrel."', center, I.radius, I.seconds
end)

-- ─────────────────────────────────────────────────────────────
-- admin (used by /drugadmin -> Black market)
-- ─────────────────────────────────────────────────────────────

local function isAdmin(src) return IsPlayerAceAllowed(src, 'admin') end

lib.callback.register('mars_drugs:admin:bmInfo', function(src)
    if not isAdmin(src) then return nil end
    local list = {}
    for id, s in pairs(spots) do list[#list + 1] = { id = id, coords = s.coords, current = id == state.spot } end
    table.sort(list, function(a, b) return a.id < b.id end)
    local t = GlobalState.currentTime
    return { spots = list, current = state.spot, open = isOpen(), forced = forceOpen,
             time = t and ('%02d:%02d'):format(t.hour, t.minute) or '?',
             nextMove = math.max(0, math.floor((state.rotatedAt + BM.rotateHours * 3600 - os.time()) / 60)) }
end)

lib.callback.register('mars_drugs:admin:bmAddSpot', function(src)
    if not isAdmin(src) then return false, 'No permission.' end
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local id = MySQL.insert.await('INSERT INTO mars_bm_spots (x, y, z, h) VALUES (?, ?, ?, ?)', { c.x, c.y, c.z - 1.0, h })
    spots[id] = { id = id, coords = vec4(c.x, c.y, c.z - 1.0, h) }
    return true, ('Black market spot #%d added here.'):format(id)
end)

lib.callback.register('mars_drugs:admin:bmDeleteSpot', function(src, id)
    if not isAdmin(src) then return false, 'No permission.' end
    id = tonumber(id)
    if not spots[id] then return false, 'Spot not found.' end
    spots[id] = nil
    MySQL.query('DELETE FROM mars_bm_spots WHERE id = ?', { id })
    if state.spot == id then rotate('spot deleted') end
    return true, ('Spot #%d deleted.'):format(id)
end)

lib.callback.register('mars_drugs:admin:bmMove', function(src)
    if not isAdmin(src) then return false, 'No permission.' end
    rotate('admin')
    return true, ('The dealer moved to spot #%d.'):format(state.spot or 0)
end)

lib.callback.register('mars_drugs:admin:bmGoto', function(src, id)
    if not isAdmin(src) then return false, 'No permission.' end
    local c = spotCoords(tonumber(id) or state.spot)
    if not c then return false, 'Spot not found.' end
    SetEntityCoords(GetPlayerPed(src), c.x, c.y, c.z + 1.0, false, false, false, false)
    return true, 'Teleported.'
end)

lib.callback.register('mars_drugs:admin:bmForce', function(src, mode)
    if not isAdmin(src) then return false, 'No permission.' end
    if mode == 'open' then forceOpen = true elseif mode == 'closed' then forceOpen = false else forceOpen = nil end
    return true, ('Black market & informant: %s'):format(mode == 'open' and 'always open (test)' or mode == 'closed' and 'always closed (test)' or 'real night hours')
end)

lib.callback.register('mars_drugs:admin:gotoInformant', function(src)
    if not isAdmin(src) then return false, 'No permission.' end
    local c = Config.Informant.coords
    SetEntityCoords(GetPlayerPed(src), c.x + 1.5, c.y + 1.5, c.z + 1.0, false, false, false, false)
    return true, isOpen() and 'Teleported next to the informant.' or 'Teleported. The informant only comes out at night (use "Test: always open").'
end)

lib.callback.register('mars_drugs:admin:moveInformant', function(src)
    if not isAdmin(src) then return false, 'No permission.' end
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local value = { x = c.x, y = c.y, z = c.z - 1.0, w = h }
    MarsDrugs.applyOverride('Informant.coords', value)
    MySQL.query('REPLACE INTO mars_drugs_settings (path, value) VALUES (?, ?)', { 'Informant.coords', json.encode(value) })
    TriggerClientEvent('mars_drugs:client:setting', -1, 'Informant.coords', value)
    return true, 'Informant moved here.'
end)
