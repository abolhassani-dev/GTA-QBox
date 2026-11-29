-- Tool Master (server). Spec: docs/specs/T-1-toolmaster.md
-- Everything that touches money or stock happens here, in memory first (no waiting between the
-- check and the change, so nothing can be paid or taken twice), then saved to the database.

local balance = 0
local prices = {}          -- [item] = { buy, sell }
local commission = { dismantle = TM.Commission.dismantle, pickup = TM.Commission.pickup }
local stock = {}           -- [item] = count
local queue = {}           -- { id, class, label, at }
local jobs = {}            -- machine jobs: { id, kind = 'recycle'|'craft', item, count, readyAt, by }
local orders = {}          -- [id] = { id, spot, model, status, by, car, at }
local flatbeds = {}        -- [src] = entity
local loaded = {}          -- [src] = car entity on the flatbed
local busy = {}            -- [src] = { what, at, ... } for timed actions
local npcDaily = {}        -- [citizenid] = { day, count }
local extraSpots = {}
local points = {}
local settings = { npcDailyCars = TM.NpcDailyCars }
local nextId, lastOrder = 1, 0

-- ─────────────────────────────────────────────────────────────
-- helpers
-- ─────────────────────────────────────────────────────────────
local function getPlayer(src) return exports.qbx_core:GetPlayer(src) end
local function isAdmin(src) return IsPlayerAceAllowed(src, 'admin') end
local function pos(src) return GetEntityCoords(GetPlayerPed(src)) end
local function dist(a, b) return #(vec3(a.x, a.y, a.z) - vec3(b.x, b.y, b.z)) end
local function label(item)
    if TM.Items[item] and TM.Items[item].label then return TM.Items[item].label end
    local it = exports.ox_inventory:Items(item)
    return it and it.label or item
end
local function charName(src)
    local p = getPlayer(src)
    local c = p and p.PlayerData.charinfo
    return c and (c.firstname .. ' ' .. c.lastname) or GetPlayerName(src) or '?'
end
local function cid(src) local p = getPlayer(src) return p and p.PlayerData.citizenid end
local function point(name) return points[name] or TM.Points[name] end
local function newId() nextId = nextId + 1 return nextId end

-- the player's rank in the yard (nil = not staff); second value: on duty
local function rank(src)
    local p = getPlayer(src)
    local job = p and p.PlayerData.job
    if not job or job.name ~= TM.Job then return nil, false end
    return job.grade and job.grade.level or 0, job.onduty
end

local function onDutyStaff(src, minRank)
    local r, duty = rank(src)
    return r ~= nil and duty and r >= (minRank or 0)
end

-- someone from the yard is on duty in the yard
local function staffed()
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        local r, duty = rank(s)
        if r and duty and dist(pos(s), point('center')) <= TM.StaffRadius then return true end
    end
    return false
end

local function price(item, side)
    local p = prices[item]
    if p and p[side] ~= nil then return p[side] end
    return TM.Items[item] and TM.Items[item][side]
end

local function saveState(key, value)
    MySQL.query('REPLACE INTO mars_tm_state (k, v) VALUES (?, ?)', { key, json.encode(value) })
end

local function saveStock(item)
    MySQL.query('REPLACE INTO mars_tm_stock (item, count) VALUES (?, ?)', { item, stock[item] or 0 })
end

local function addStock(item, n)
    stock[item] = (stock[item] or 0) + n
    saveStock(item)
end

local function takeStock(item, n)
    if (stock[item] or 0) < n then return false end
    stock[item] = stock[item] - n
    saveStock(item)
    return true
end

local function setBalance(v)
    balance = math.max(0, math.floor(v))
    saveState('balance', balance)
end

-- the account never goes below zero
local function pay(amount)
    if amount <= 0 then return true end
    if balance < amount then return false end
    setBalance(balance - amount)
    return true
end

local function ledger(kind, src, text, amount)
    MySQL.insert('INSERT INTO mars_tm_ledger (time, kind, who, citizenid, text, amount) VALUES (?, ?, ?, ?, ?, ?)',
        { os.time(), kind, type(src) == 'number' and charName(src) or tostring(src or ''), type(src) == 'number' and cid(src) or nil, text, amount or 0 })
end

local function notify(src, msg, kind)
    TriggerClientEvent('ox_lib:notify', src, { title = TM.Label, description = msg, type = kind or 'inform' })
end

local function cash(src, amount, reason)
    local p = getPlayer(src)
    if p and amount > 0 then p.Functions.AddMoney('cash', amount, reason) end
end

-- ─────────────────────────────────────────────────────────────
-- database
-- ─────────────────────────────────────────────────────────────
MySQL.ready(function()
    MySQL.query.await('CREATE TABLE IF NOT EXISTS `mars_tm_state` (`k` VARCHAR(40) NOT NULL PRIMARY KEY, `v` LONGTEXT NOT NULL)')
    MySQL.query.await('CREATE TABLE IF NOT EXISTS `mars_tm_stock` (`item` VARCHAR(60) NOT NULL PRIMARY KEY, `count` INT NOT NULL DEFAULT 0)')
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `mars_tm_ledger` (`id` INT NOT NULL AUTO_INCREMENT, `time` INT NOT NULL,
        `kind` VARCHAR(20) NOT NULL, `who` VARCHAR(100) NULL, `citizenid` VARCHAR(50) NULL, `text` VARCHAR(255) NULL,
        `amount` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`), KEY `time` (`time`))]])

    for _, r in ipairs(MySQL.query.await('SELECT * FROM mars_tm_state') or {}) do
        local v = json.decode(r.v)
        if r.k == 'balance' then balance = tonumber(v) or 0
        elseif r.k == 'prices' and type(v) == 'table' then prices = v
        elseif r.k == 'commission' and type(v) == 'table' then commission = v
        elseif r.k == 'queue' and type(v) == 'table' then queue = v
        elseif r.k == 'jobs' and type(v) == 'table' then jobs = v
        elseif r.k == 'npcDaily' and type(v) == 'table' then npcDaily = v
        elseif r.k == 'spots' and type(v) == 'table' then extraSpots = v
        elseif r.k == 'settings' and type(v) == 'table' then for k2, v2 in pairs(v) do settings[k2] = v2 end
        elseif r.k == 'points' and type(v) == 'table' then
            for name, p in pairs(v) do points[name] = p.w and vec4(p.x, p.y, p.z, p.w) or vec3(p.x, p.y, p.z) end
        end
    end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM mars_tm_stock') or {}) do stock[r.item] = r.count end
    for _, q in ipairs(queue) do nextId = math.max(nextId, q.id or 0) end
    for _, j in ipairs(jobs) do nextId = math.max(nextId, j.id or 0) end

    -- the job must exist in qbx_core
    if not exports.qbx_core:GetJob(TM.Job) then
        exports.qbx_core:CreateJobs({ [TM.Job] = { label = TM.Label, defaultDuty = false, offDutyPay = false, grades = TM.Grades } })
    end
    print(('^2[mars_toolmaster] account $%d, %d cars waiting^0'):format(balance, #queue))
end)

local function plainPoints()
    local out = {}
    for name, p in pairs(points) do out[name] = { x = p.x, y = p.y, z = p.z, w = p.w } end
    return out
end
lib.callback.register('mars_toolmaster:server:points', function() return plainPoints() end)

-- ─────────────────────────────────────────────────────────────
-- machines: finished recycler / workbench jobs go straight into the stock
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(5000)
        local now, changed = os.time(), false
        for i = #jobs, 1, -1 do
            local j = jobs[i]
            if now >= j.readyAt then
                table.remove(jobs, i)
                changed = true
                if j.kind == 'recycle' then
                    for mat, n in pairs(TM.Recycle[j.item].out) do addStock(mat, n * j.count) end
                else
                    addStock(j.item, j.count)
                end
            end
        end
        if changed then saveState('jobs', jobs) end

        -- new pickup order
        local open = 0
        for _, o in pairs(orders) do if o.status ~= 'done' then open = open + 1 end end
        if now - lastOrder >= TM.Orders.everyMinutes * 60 and open < TM.Orders.maxOpen then
            lastOrder = now
            local spots = {}
            for _, s in ipairs(TM.PickupSpots) do spots[#spots + 1] = s end
            for _, s in ipairs(extraSpots) do spots[#spots + 1] = { label = s.label, coords = vec4(s.x, s.y, s.z, s.w or 0.0) } end
            local spot = spots[math.random(#spots)]
            local id = newId()
            orders[id] = { id = id, spot = spot, model = TM.Orders.junkModels[math.random(#TM.Orders.junkModels)], status = 'open', at = now }
        end
        -- taken orders that were never delivered (30 min) go back on the board
        for _, o in pairs(orders) do
            if o.status == 'taken' and now - o.takenAt > 1800 then
                if o.car and DoesEntityExist(o.car) then DeleteEntity(o.car) end
                o.status, o.by, o.car = 'open', nil, nil
            end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- counter (customers)
-- ─────────────────────────────────────────────────────────────
local function nearPoint(src, name, radius)
    return dist(pos(src), point(name)) <= (radius or 6.0)
end

lib.callback.register('mars_toolmaster:server:counter', function(src)
    if not nearPoint(src, 'counter') then return end
    local isStaffed = staffed()
    local sell, buy = {}, {}
    for _, item in ipairs(TM.ItemOrder) do
        local def = TM.Items[item]
        if def.cat ~= 'car' then
            local have = exports.ox_inventory:GetItemCount(src, item)
            local p = isStaffed and price(item, 'buy') or def.npc
            if have > 0 and p then sell[#sell + 1] = { item = item, label = label(item), price = p, have = have } end
            local s = price(item, 'sell')
            if isStaffed and s and (stock[item] or 0) > 0 then buy[#buy + 1] = { item = item, label = label(item), price = s, stock = stock[item] } end
        end
    end
    return { staffed = isStaffed, sell = sell, buy = buy }
end)

lib.callback.register('mars_toolmaster:server:duty', function(src)
    local r, duty = rank(src)
    if r == nil or not nearPoint(src, 'counter') then return false, 'Only yard staff, at the counter.' end
    getPlayer(src).Functions.SetJobDuty(not duty)
    if duty then dropFlatbed(src, true) end
    return true, duty and 'You are off duty.' or 'You are on duty. The counter uses your prices now.'
end)

lib.callback.register('mars_toolmaster:server:counterSell', function(src, item, count)
    count = math.floor(tonumber(count) or 0)
    local def = TM.Items[item]
    if not def or def.cat == 'car' or count < 1 or not nearPoint(src, 'counter') then return false, 'Not here.' end
    local isStaffed = staffed()
    local p = isStaffed and price(item, 'buy') or def.npc
    if not p then return false, isStaffed and 'The yard does not buy this.' or 'The NPC does not buy this. Come back when staff is here.' end
    if exports.ox_inventory:GetItemCount(src, item) < count then return false, 'You do not have that many.' end
    local total = p * count
    if isStaffed and not pay(total) then return false, 'The yard has no cash right now.' end
    if not exports.ox_inventory:RemoveItem(src, item, count) then
        if isStaffed then setBalance(balance + total) end
        return false, 'Sale failed.'
    end
    addStock(item, count)
    cash(src, total, 'toolmaster-sell')
    ledger(isStaffed and 'buy' or 'npc', src, ('Bought %d × %s from %s'):format(count, label(item), charName(src)), isStaffed and -total or 0)
    return true, ('Sold %d × %s for $%d.'):format(count, label(item), total)
end)

lib.callback.register('mars_toolmaster:server:counterBuy', function(src, item, count)
    count = math.floor(tonumber(count) or 0)
    local p = price(item, 'sell')
    if not TM.Items[item] or not p or count < 1 or not nearPoint(src, 'counter') then return false, 'Not here.' end
    if not staffed() then return false, 'Nobody from the yard is here to sell to you.' end
    if (stock[item] or 0) < count then return false, 'Not enough in stock.' end
    local total = p * count
    if not exports.ox_inventory:CanCarryItem(src, item, count) then return false, 'You cannot carry that.' end
    local player = getPlayer(src)
    if (player.PlayerData.money.cash or 0) < total then return false, ('You need $%d cash.'):format(total) end
    if not takeStock(item, count) then return false, 'Not enough in stock.' end
    player.Functions.RemoveMoney('cash', total, 'toolmaster-buy')
    exports.ox_inventory:AddItem(src, item, count)
    setBalance(balance + total)
    ledger('sale', src, ('Sold %d × %s to %s'):format(count, label(item), charName(src)), total)
    return true, ('Bought %d × %s for $%d.'):format(count, label(item), total)
end)

-- ─────────────────────────────────────────────────────────────
-- scrap cars (drop-off)
-- ─────────────────────────────────────────────────────────────
local noScrap = {}
for _, m in ipairs(TM.NoScrapModels) do noScrap[GetHashKey(m)] = true end

local function playerOwned(veh)
    local plate = (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if plate == '' then return false end
    return MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ? LIMIT 1', { plate }) ~= nil
end

-- checks shared by "sell" and "unload": returns scrap class or nil + reason
local function scrapClass(veh, gtaClass)
    if veh == 0 or not DoesEntityExist(veh) then return nil, 'No vehicle here.' end
    if dist(GetEntityCoords(veh), point('dropoff')) > 15.0 then return nil, 'Bring the vehicle to the drop-off.' end
    local st = Entity(veh).state
    if st.marsWork or st.marsYardFlatbed then return nil, 'Work vehicles cannot be scrapped.' end
    if st.marsChop then return nil, 'The yard does not take this car. Too hot.' end
    if noScrap[GetEntityModel(veh)] then return nil, 'This vehicle cannot be scrapped.' end
    local vtype = GetVehicleType(veh)
    if vtype ~= 'automobile' and vtype ~= 'bike' then return nil, 'The yard only takes cars and motorbikes.' end
    local class = TM.ClassMap[tonumber(gtaClass) or -1]
    if vtype == 'bike' then class = 'moto' elseif class == 'moto' or not class then class = class and 'compact' or nil end
    if not class then return nil, 'The yard does not take this kind of vehicle.' end
    if playerOwned(veh) then return nil, 'This car is registered to someone. The yard only takes junk.' end
    if #queue >= TM.QueueMax then return nil, 'The yard is full. Wait until cars are dismantled.' end
    return class
end

local function enqueue(class, model)
    queue[#queue + 1] = { id = newId(), class = class, label = model, at = os.time() }
    saveState('queue', queue)
end

lib.callback.register('mars_toolmaster:server:sellVehicle', function(src, netId, gtaClass, modelName)
    if not nearPoint(src, 'dropoff', 20.0) then return false, 'Go to the drop-off.' end
    local veh = NetworkGetEntityFromNetworkId(netId or 0)
    local class, why = scrapClass(veh, gtaClass)
    if not class then return false, why end
    for _, o in pairs(orders) do if o.car == veh then return false, 'This is a pickup order: unload it from the flatbed.' end end

    local isStaffed = staffed()
    local item = 'scrap_' .. class
    local amount
    if isStaffed then
        amount = price(item, 'buy')
        if not pay(amount) then return false, 'The yard has no cash right now.' end
    else
        local c, day = cid(src), os.date('%Y-%m-%d')
        local d = npcDaily[c]
        if not d or d.day ~= day then d = { day = day, count = 0 }; npcDaily[c] = d end
        if d.count >= settings.npcDailyCars then return false, ('The NPC only takes %d cars a day from you. Come back when staff is here.'):format(settings.npcDailyCars) end
        d.count = d.count + 1
        saveState('npcDaily', npcDaily)
        amount = TM.Items[item].npc
    end
    DeleteEntity(veh)
    enqueue(class, tostring(modelName or TM.ClassLabels[class]))
    cash(src, amount, 'toolmaster-scrap')
    ledger(isStaffed and 'buy' or 'npc', src, ('Bought a scrap %s (%s) from %s'):format(TM.ClassLabels[class], tostring(modelName or '?'), charName(src)), isStaffed and -amount or 0)
    return true, ('The yard paid $%d for the %s.'):format(amount, TM.ClassLabels[class])
end)

-- ─────────────────────────────────────────────────────────────
-- staff work: dismantle (timed), recycler, workbench
-- ─────────────────────────────────────────────────────────────
lib.callback.register('mars_toolmaster:server:dismantleStart', function(src)
    if not onDutyStaff(src, TM.Rank.apprentice) then return false, 'Only yard staff on duty.' end
    if not nearPoint(src, 'bay') then return false, 'Go to the dismantle bay.' end
    if #queue == 0 then return false, 'No cars waiting.' end
    busy[src] = { what = 'dismantle', id = queue[1].id, at = os.time() }
    return true, queue[1]
end)

lib.callback.register('mars_toolmaster:server:dismantleFinish', function(src)
    local b = busy[src]
    busy[src] = nil
    if not b or b.what ~= 'dismantle' or os.time() - b.at < TM.DismantleSeconds - 3 then return false, 'Too fast.' end
    if not queue[1] or queue[1].id ~= b.id or not nearPoint(src, 'bay') then return false, 'That car is gone.' end
    local car = table.remove(queue, 1)
    saveState('queue', queue)
    local got = {}
    for part, n in pairs(TM.Parts[car.class] or {}) do addStock(part, n); got[#got + 1] = ('%d %s'):format(n, label(part)) end
    local fee = commission.dismantle or 0
    local paid = fee > 0 and pay(fee)
    if paid then exports.qbx_core:GetPlayer(src).Functions.AddMoney('bank', fee, 'toolmaster-commission') end
    ledger('commission', src, ('Dismantled %s → %s'):format(car.label, table.concat(got, ', ')), paid and -fee or 0)
    return true, ('Dismantled: %s.%s'):format(table.concat(got, ', '), paid and (' +$%d commission.'):format(fee) or (fee > 0 and ' (no cash in the account for your commission)' or ''))
end)

lib.callback.register('mars_toolmaster:server:recycle', function(src, item, count)
    count = math.floor(tonumber(count) or 0)
    if not onDutyStaff(src, TM.Rank.apprentice) or not nearPoint(src, 'recycler') then return false, 'Only yard staff at the recycler.' end
    if not TM.Recycle[item] or count < 1 or count > 50 then return false, 'Invalid.' end
    local used = 0
    for _, j in ipairs(jobs) do if j.kind == 'recycle' then used = used + 1 end end
    if used >= TM.RecyclerSlots then return false, 'The recycler is full. Wait for a slot.' end
    if not takeStock(item, count) then return false, 'Not enough in stock.' end
    jobs[#jobs + 1] = { id = newId(), kind = 'recycle', item = item, count = count, readyAt = os.time() + TM.Recycle[item].seconds * count, by = charName(src) }
    saveState('jobs', jobs)
    ledger('work', src, ('Recycler: %d × %s'):format(count, label(item)), 0)
    return true, ('%d × %s in the recycler. The materials go to the stock when ready.'):format(count, label(item))
end)

lib.callback.register('mars_toolmaster:server:craft', function(src, kit, count)
    count = math.floor(tonumber(count) or 0)
    local recipe = TM.Craft[kit]
    if not onDutyStaff(src, TM.Rank.apprentice) or not nearPoint(src, 'workbench') then return false, 'Only yard staff at the workbench.' end
    if not recipe or count < 1 or count > 20 then return false, 'Invalid.' end
    for mat, n in pairs(recipe) do if (stock[mat] or 0) < n * count then return false, ('Not enough %s in stock.'):format(label(mat)) end end
    for mat, n in pairs(recipe) do takeStock(mat, n * count) end
    jobs[#jobs + 1] = { id = newId(), kind = 'craft', item = kit, count = count, readyAt = os.time() + (TM.CraftSeconds[kit] or 20) * count, by = charName(src) }
    saveState('jobs', jobs)
    ledger('work', src, ('Workbench: %d × %s'):format(count, label(kit)), 0)
    return true, ('Making %d × %s. They go to the stock when ready.'):format(count, label(kit))
end)

lib.callback.register('mars_toolmaster:server:stockList', function(src, kind)
    if not onDutyStaff(src, TM.Rank.apprentice) then return {} end
    local list = {}
    local source = kind == 'recycle' and TM.Recycle or TM.Craft
    for item in pairs(source) do list[#list + 1] = { item = item, label = label(item), have = stock[item] or 0 } end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end)

-- ─────────────────────────────────────────────────────────────
-- flatbeds and pickup orders
-- ─────────────────────────────────────────────────────────────
local function chargeFlatbed(src, why)
    if pay(TM.Flatbed.repairCost) then
        ledger('repair', src, ('Flatbed %s (%s)'):format(why, charName(src)), -TM.Flatbed.repairCost)
    else
        ledger('repair', src, ('Flatbed %s (%s) – no cash to pay the $%d repair'):format(why, charName(src), TM.Flatbed.repairCost), 0)
    end
end

local function dropFlatbed(src, charge)
    local f = flatbeds[src]
    flatbeds[src], loaded[src] = nil, nil
    if not f then return end
    local fine = f ~= 0 and DoesEntityExist(f) and dist(GetEntityCoords(f), point('parking')) <= 30.0 and GetVehicleBodyHealth(f) >= 500
    if f ~= 0 and DoesEntityExist(f) then DeleteEntity(f) end
    if charge and not fine then chargeFlatbed(src, 'not returned or damaged') end
end

lib.callback.register('mars_toolmaster:server:takeFlatbed', function(src)
    if not onDutyStaff(src, TM.Rank.apprentice) then return false, 'Only yard staff on duty.' end
    if not nearPoint(src, 'parking', 10.0) then return false, 'Go to the yard parking.' end
    if flatbeds[src] then return false, 'You already have a flatbed.' end
    local n = 0
    for _ in pairs(flatbeds) do n = n + 1 end
    if n >= TM.Flatbed.max then return false, 'All flatbeds are out.' end
    local p = point('parking')
    local veh = CreateVehicleServerSetter(GetHashKey(TM.Flatbed.model), 'automobile', p.x, p.y, p.z, p.w or 0.0)
    local t = GetGameTimer()
    while not DoesEntityExist(veh) and GetGameTimer() - t < 3000 do Wait(50) end
    if not DoesEntityExist(veh) then return false, 'Could not bring a flatbed.' end
    SetVehicleNumberPlateText(veh, 'TMYARD')
    Entity(veh).state:set('marsYardFlatbed', src, true)
    flatbeds[src] = veh
    pcall(function() exports.qbx_vehiclekeys:GiveKeys(src, veh) end)
    return true, 'Your flatbed is in the parking. Bring it back when you are done.', NetworkGetNetworkIdFromEntity(veh)
end)

lib.callback.register('mars_toolmaster:server:returnFlatbed', function(src)
    if not flatbeds[src] then return false, 'You have no flatbed.' end
    if not nearPoint(src, 'parking', 30.0) then return false, 'Bring it back to the yard parking.' end
    local f = flatbeds[src]
    local damaged = not (f ~= 0 and DoesEntityExist(f)) or GetVehicleBodyHealth(f) < 500 or dist(GetEntityCoords(f), point('parking')) > 30.0
    dropFlatbed(src, true)
    return true, damaged and ('Flatbed returned, but damaged or missing: $%d repair from the yard account.'):format(TM.Flatbed.repairCost) or 'Flatbed returned.'
end)

-- the client attaches the car; the server only remembers which car is on which flatbed
lib.callback.register('mars_toolmaster:server:load', function(src, carNet)
    local f = flatbeds[src]
    local car = NetworkGetEntityFromNetworkId(carNet or 0)
    if not f or not DoesEntityExist(f) then return false, 'You need your yard flatbed.' end
    if car == 0 or car == f or not DoesEntityExist(car) then return false, 'No car.' end
    if dist(GetEntityCoords(car), GetEntityCoords(f)) > 15.0 then return false, 'Bring the flatbed closer.' end
    if loaded[src] then return false, 'The flatbed is already loaded.' end
    loaded[src] = car
    return true, 'Car loaded.'
end)

lib.callback.register('mars_toolmaster:server:unload', function(src, gtaClass)
    local f, car = flatbeds[src], loaded[src]
    if not f or not car or not DoesEntityExist(car) then return false, 'Nothing on your flatbed.' end
    if not nearPoint(src, 'dropoff', 25.0) then return false, 'Go to the drop-off.' end
    local order
    for _, o in pairs(orders) do if o.car == car and o.status == 'taken' then order = o end end
    if not order then return false, 'This car has no pickup order. Sell it at the drop-off like everyone else.' end
    local class = scrapClass(car, gtaClass) or 'compact'
    loaded[src] = nil
    DeleteEntity(car)
    order.status, order.car = 'done', nil
    enqueue(class, order.model)
    local fee = commission.pickup or 0
    local paid = fee > 0 and pay(fee)
    if paid then exports.qbx_core:GetPlayer(src).Functions.AddMoney('bank', fee, 'toolmaster-commission') end
    ledger('commission', src, ('Pickup order: %s from %s delivered'):format(order.model, order.spot.label), paid and -fee or 0)
    orders[order.id] = nil
    return true, ('Pickup delivered.%s'):format(paid and (' +$%d commission.'):format(fee) or '')
end)

local function takeOrder(src, id)
    if not onDutyStaff(src, TM.Rank.apprentice) then return false, 'Only yard staff on duty.' end
    local o = orders[tonumber(id)]
    if not o or o.status ~= 'open' then return false, 'Order is not available.' end
    for _, x in pairs(orders) do if x.by == src and x.status == 'taken' then return false, 'Finish your current order first.' end end
    local c = o.spot.coords
    local car = CreateVehicleServerSetter(GetHashKey(o.model), 'automobile', c.x, c.y, c.z, c.w or 0.0)
    local t = GetGameTimer()
    while not DoesEntityExist(car) and GetGameTimer() - t < 3000 do Wait(50) end
    if not DoesEntityExist(car) then return false, 'Could not find the car. Try again.' end
    SetVehicleNumberPlateText(car, 'JUNK' .. math.random(100, 999))
    Entity(car).state:set('marsJunkOrder', o.id, true)
    o.status, o.by, o.car, o.takenAt = 'taken', src, car, os.time()
    TriggerClientEvent('mars_toolmaster:client:gps', src, { x = c.x, y = c.y }, o.spot.label)
    return true, ('Order taken: %s at %s. GPS set. Take a flatbed from the yard.'):format(o.model, o.spot.label)
end

AddEventHandler('playerDropped', function()
    local src = source
    busy[src] = nil
    dropFlatbed(src, true)
    for _, o in pairs(orders) do
        if o.by == src and o.status == 'taken' then
            if o.car and DoesEntityExist(o.car) then DeleteEntity(o.car) end
            o.status, o.by, o.car = 'open', nil, nil
        end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(flatbeds) do dropFlatbed(src, false) end
    for _, o in pairs(orders) do if o.car and DoesEntityExist(o.car) then DeleteEntity(o.car) end end
end)

-- ─────────────────────────────────────────────────────────────
-- tablet app (mars_tablet calls 'mars_toolmaster:tablet:<action>')
-- ─────────────────────────────────────────────────────────────
-- minimum rank per page (spec T-1 section 8)
local need = { dashboard = 1, prices = 2, savePrices = 2, stock = 1, stockTake = 2, workshop = 0, orders = 0, takeOrder = 0,
    staff = 3, hire = 3, setGrade = 3, fire = 3, commission = 3, bank = 3, deposit = 3, withdraw = 3, activity = 2, nearby = 3 }

local handlers = {}

local function dayStart(offset) local t = os.date('*t'); t.hour, t.min, t.sec = 0, 0, 0; return os.time(t) - (offset or 0) * 86400 end

handlers.me = function(src)
    local r, duty = rank(src)
    return { rank = r, rankName = TM.Grades[r] and TM.Grades[r].name, onduty = duty, name = charName(src), need = need }
end

handlers.dashboard = function()
    local today = dayStart()
    local rows = MySQL.query.await('SELECT kind, SUM(amount) AS s, COUNT(*) AS n FROM mars_tm_ledger WHERE time >= ? GROUP BY kind', { today }) or {}
    local sums = {}
    for _, r in ipairs(rows) do sums[r.kind] = { s = tonumber(r.s) or 0, n = tonumber(r.n) or 0 } end
    local week = {}
    for i = 6, 0, -1 do
        local from, to = dayStart(i), dayStart(i) + 86400
        local v = MySQL.scalar.await("SELECT COALESCE(SUM(amount),0) FROM mars_tm_ledger WHERE time >= ? AND time < ? AND kind IN ('sale','buy','commission','repair')", { from, to })
        week[#week + 1] = { day = os.date('%a', from), profit = tonumber(v) or 0 }
    end
    local staffOn = 0
    for _, id in ipairs(GetPlayers()) do local r, d = rank(tonumber(id)); if r and d then staffOn = staffOn + 1 end end
    local recyc = 0
    for _, j in ipairs(jobs) do if j.kind == 'recycle' then recyc = recyc + 1 end end
    local openOrders = 0
    for _, o in pairs(orders) do if o.status ~= 'done' then openOrders = openOrders + 1 end end
    local low = {}
    for _, item in ipairs({ 'repairkit', 'advancedrepairkit', 'mechanic_toolbox' }) do
        if (stock[item] or 0) < 5 then low[#low + 1] = ('%s (%d)'):format(label(item), stock[item] or 0) end
    end
    local sales = sums.sale and sums.sale.s or 0
    local bought = sums.buy and -sums.buy.s or 0
    local comm = (sums.commission and -sums.commission.s or 0) + (sums.repair and -sums.repair.s or 0)
    return {
        sales = sales, bought = bought, deals = sums.buy and sums.buy.n or 0, commissions = comm,
        profit = sales - bought - comm, balance = balance, staffOn = staffOn, staffed = staffed(),
        queue = #queue, queueMax = TM.QueueMax, recycler = recyc, recyclerMax = TM.RecyclerSlots,
        orders = openOrders, low = low, week = week,
    }
end

handlers.prices = function()
    local list = {}
    for _, item in ipairs(TM.ItemOrder) do
        local def = TM.Items[item]
        list[#list + 1] = { item = item, label = label(item), cat = def.cat, buy = def.buy and price(item, 'buy'),
            sell = def.sell and price(item, 'sell'), cap = def.cap }
    end
    return list
end

handlers.savePrices = function(src, data)
    if type(data) ~= 'table' then return { ok = false, msg = 'Nothing to save.' } end
    local new, errors = {}, {}
    for item, p in pairs(data) do
        local def = TM.Items[item]
        if def and type(p) == 'table' then
            local buy = def.buy and math.floor(tonumber(p.buy) or def.buy) or nil
            local sell = def.sell and math.floor(tonumber(p.sell) or def.sell) or nil
            if (buy and (buy < 0 or buy > def.cap)) or (sell and (sell < 0 or sell > def.cap)) then
                errors[#errors + 1] = ('%s: max $%d'):format(label(item), def.cap)
            elseif buy and sell and sell < buy then
                errors[#errors + 1] = ('%s: sell must be at least buy'):format(label(item))
            else
                new[item] = { buy = buy, sell = sell }
            end
        end
    end
    if #errors > 0 then return { ok = false, msg = table.concat(errors, ' · ') } end
    for item, p in pairs(new) do prices[item] = p end
    saveState('prices', prices)
    ledger('admin', src, 'Prices changed', 0)
    return { ok = true, msg = 'Prices saved.' }
end

handlers.stock = function()
    local list = {}
    for _, item in ipairs(TM.ItemOrder) do
        local def = TM.Items[item]
        if def.cat ~= 'car' then
            list[#list + 1] = { item = item, label = label(item), cat = def.cat, count = stock[item] or 0,
                value = (stock[item] or 0) * (price(item, 'sell') or price(item, 'buy') or 0) }
        end
    end
    return list
end

handlers.stockTake = function(src, data)
    local item, count = data and data.item, math.floor(tonumber(data and data.count) or 0)
    if not TM.Items[item] or count < 1 then return { ok = false, msg = 'Invalid.' } end
    if dist(pos(src), point('center')) > TM.StaffRadius then return { ok = false, msg = 'You must be at the yard.' } end
    if not exports.ox_inventory:CanCarryItem(src, item, count) then return { ok = false, msg = 'You cannot carry that.' } end
    if not takeStock(item, count) then return { ok = false, msg = 'Not enough in stock.' } end
    exports.ox_inventory:AddItem(src, item, count)
    ledger('stock', src, ('Took %d × %s from the stock'):format(count, label(item)), 0)
    return { ok = true, msg = ('Took %d × %s.'):format(count, label(item)) }
end

handlers.workshop = function()
    local now = os.time()
    local js = {}
    for _, j in ipairs(jobs) do
        local gives
        if j.kind == 'recycle' then
            local parts = {}
            for mat, n in pairs(TM.Recycle[j.item].out) do parts[#parts + 1] = ('%d %s'):format(n * j.count, label(mat)) end
            gives = table.concat(parts, ' · ')
        else
            gives = ('%d %s'):format(j.count, label(j.item))
        end
        js[#js + 1] = { kind = j.kind, label = ('%d × %s'):format(j.count, label(j.item)), gives = gives, by = j.by, left = math.max(0, j.readyAt - now) }
    end
    local q = {}
    for _, c in ipairs(queue) do q[#q + 1] = ('%s (%s)'):format(c.label, TM.ClassLabels[c.class] or c.class) end
    return { queue = q, queueMax = TM.QueueMax, jobs = js, recyclerMax = TM.RecyclerSlots }
end

handlers.orders = function()
    local list = {}
    for _, o in pairs(orders) do
        if o.status ~= 'done' then
            list[#list + 1] = { id = o.id, car = o.model, where = o.spot.label, status = o.status,
                by = o.by and charName(o.by) or nil, pay = commission.pickup, x = o.spot.coords.x, y = o.spot.coords.y }
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return { list = list, nextIn = math.max(0, TM.Orders.everyMinutes * 60 - (os.time() - lastOrder)) }
end

handlers.takeOrder = function(src, data)
    local ok, msg = takeOrder(src, data and data.id)
    return { ok = ok, msg = msg }
end

handlers.staff = function()
    local ok, rows = pcall(function()
        return MySQL.query.await([[SELECT pg.citizenid, pg.grade, p.charinfo FROM player_groups pg
            LEFT JOIN players p ON p.citizenid = pg.citizenid WHERE pg.`group` = ? AND pg.type = 'job']], { TM.Job })
    end)
    rows = ok and rows or {}
    local online = {}
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        local c = cid(s)
        if c then online[c] = s end
    end
    local today = dayStart()
    local list = {}
    for _, r in ipairs(rows) do
        local info = r.charinfo and json.decode(r.charinfo) or {}
        local s = online[r.citizenid]
        local duty = false
        if s then local _, d = rank(s); duty = d end
        local work = MySQL.scalar.await("SELECT COUNT(*) FROM mars_tm_ledger WHERE citizenid = ? AND kind = 'commission' AND time >= ?", { r.citizenid, today }) or 0
        list[#list + 1] = { cid = r.citizenid, name = ((info.firstname or '?') .. ' ' .. (info.lastname or '')), grade = r.grade,
            rank = TM.Grades[r.grade] and TM.Grades[r.grade].name or '?', online = s ~= nil, onduty = duty == true, today = work }
    end
    table.sort(list, function(a, b) return a.grade > b.grade end)
    return { list = list, commission = commission, max = TM.CommissionMax }
end

handlers.nearby = function(src)
    local me = pos(src)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        if s ~= src and dist(pos(s), me) <= 5.0 then list[#list + 1] = { id = s, name = charName(s) } end
    end
    return list
end

handlers.hire = function(src, data)
    local target = tonumber(data and data.id)
    if not target or not GetPlayerName(target) or dist(pos(target), pos(src)) > 5.0 then return { ok = false, msg = 'Stand next to the person you want to hire.' } end
    local tp = getPlayer(target)
    local job = tp and tp.PlayerData.job
    if job and job.name == TM.Job then return { ok = false, msg = 'Already working here.' } end
    if job and (job.name == 'police' or job.name == 'bcso' or job.name == 'sasp' or job.name == 'ambulance' or job.name == 'mechanic') then
        return { ok = false, msg = 'They already have a hired job.' }
    end
    local accepted = lib.callback.await('mars_toolmaster:client:offer', target, charName(src))
    if not accepted then return { ok = false, msg = 'They said no.' } end
    tp.Functions.SetJob(TM.Job, 0)
    ledger('staff', src, ('Hired %s'):format(charName(target)), 0)
    notify(target, 'You now work at Tool Master. Your boss will tell you what to do.', 'success')
    return { ok = true, msg = ('%s is hired as Apprentice.'):format(charName(target)) }
end

handlers.setGrade = function(src, data)
    local target, grade = data and data.cid, math.floor(tonumber(data and data.grade) or -1)
    if not target or grade < 0 or grade > TM.Rank.manager then return { ok = false, msg = 'Invalid rank.' } end
    if target == cid(src) then return { ok = false, msg = 'You cannot change your own rank.' } end
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        if cid(s) == target then
            local r = rank(s)
            if r == TM.Rank.owner then return { ok = false, msg = 'Only an admin can change the owner.' } end
            getPlayer(s).Functions.SetJob(TM.Job, grade)
            ledger('staff', src, ('%s is now %s'):format(charName(s), TM.Grades[grade].name), 0)
            return { ok = true, msg = 'Rank changed.' }
        end
    end
    exports.qbx_core:AddPlayerToJob(target, TM.Job, grade)
    ledger('staff', src, ('Rank of %s set to %s'):format(target, TM.Grades[grade].name), 0)
    return { ok = true, msg = 'Rank changed.' }
end

handlers.fire = function(src, data)
    local target = data and data.cid
    if not target or target == cid(src) then return { ok = false, msg = 'Invalid.' } end
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        if cid(s) == target then
            if rank(s) == TM.Rank.owner then return { ok = false, msg = 'Only an admin can change the owner.' } end
            getPlayer(s).Functions.SetJob('unemployed', 0)
            notify(s, 'You no longer work at Tool Master.', 'error')
            dropFlatbed(s, true)
        end
    end
    pcall(function() exports.qbx_core:RemovePlayerFromJob(target, TM.Job) end)
    ledger('staff', src, ('Fired %s'):format(target), 0)
    return { ok = true, msg = 'Fired.' }
end

handlers.commission = function(src, data)
    local d, p = math.floor(tonumber(data and data.dismantle) or -1), math.floor(tonumber(data and data.pickup) or -1)
    if d < 0 or p < 0 or d > TM.CommissionMax or p > TM.CommissionMax then return { ok = false, msg = ('Between $0 and $%d.'):format(TM.CommissionMax) } end
    commission = { dismantle = d, pickup = p }
    saveState('commission', commission)
    ledger('admin', src, ('Commission: $%d per car, $%d per pickup'):format(d, p), 0)
    return { ok = true, msg = 'Commission saved.' }
end

handlers.bank = function()
    local since = dayStart(6)
    local rows = MySQL.query.await('SELECT kind, SUM(amount) AS s FROM mars_tm_ledger WHERE time >= ? GROUP BY kind', { since }) or {}
    local sums = {}
    for _, r in ipairs(rows) do sums[r.kind] = tonumber(r.s) or 0 end
    return { balance = balance, sales = sums.sale or 0, bought = sums.buy or 0, commissions = sums.commission or 0, repairs = sums.repair or 0,
        profit = (sums.sale or 0) + (sums.buy or 0) + (sums.commission or 0) + (sums.repair or 0) }
end

handlers.deposit = function(src, data)
    local amount = math.floor(tonumber(data and data.amount) or 0)
    if amount < 1 then return { ok = false, msg = 'Enter an amount.' } end
    local p = getPlayer(src)
    if not p.Functions.RemoveMoney('bank', amount, 'toolmaster-deposit') then return { ok = false, msg = 'Not enough money in your bank.' } end
    setBalance(balance + amount)
    ledger('deposit', src, ('Deposit by %s'):format(charName(src)), 0)
    return { ok = true, msg = ('Deposited $%d.'):format(amount) }
end

handlers.withdraw = function(src, data)
    local amount = math.floor(tonumber(data and data.amount) or 0)
    if amount < 1 then return { ok = false, msg = 'Enter an amount.' } end
    if not pay(amount) then return { ok = false, msg = 'Not enough money in the yard account.' } end
    getPlayer(src).Functions.AddMoney('bank', amount, 'toolmaster-withdraw')
    ledger('withdraw', src, ('Withdrawal by %s'):format(charName(src)), 0)
    return { ok = true, msg = ('Withdrew $%d.'):format(amount) }
end

handlers.activity = function()
    local rows = MySQL.query.await('SELECT time, who, text, amount, kind FROM mars_tm_ledger ORDER BY id DESC LIMIT 50') or {}
    for _, r in ipairs(rows) do r.when = os.date('%d/%m %H:%M', r.time) end
    return rows
end

-- one entry point; the rank is checked here for every action
for action in pairs(handlers) do
    lib.callback.register('mars_toolmaster:tablet:' .. action, function(src, data)
        local r = rank(src)
        if r == nil then return { ok = false, msg = 'You do not work at Tool Master.' } end
        if need[action] and r < need[action] then return { ok = false, msg = 'Your rank cannot do this.' } end
        return handlers[action](src, data)
    end)
end

-- keep the ledger small
CreateThread(function()
    while true do
        Wait(3600000)
        MySQL.query('DELETE FROM mars_tm_ledger WHERE id < (SELECT id FROM (SELECT id FROM mars_tm_ledger ORDER BY id DESC LIMIT 1 OFFSET ?) t)', { TM.LedgerKeep })
    end
end)

-- ─────────────────────────────────────────────────────────────
-- admin (/tmadmin)
-- ─────────────────────────────────────────────────────────────
lib.addCommand('tmadmin', { help = 'Tool Master admin', restricted = 'group.admin' }, function(src)
    TriggerClientEvent('mars_toolmaster:client:admin', src, { npcDailyCars = settings.npcDailyCars, balance = balance })
end)

local function setPoint(name, c, heading)
    points[name] = (name == 'counter' or name == 'parking') and vec4(c.x, c.y, c.z, heading or 0.0) or vec3(c.x, c.y, c.z)
    saveState('points', plainPoints())
end

lib.callback.register('mars_toolmaster:admin:action', function(src, action, arg)
    if not isAdmin(src) then return false, 'No permission.' end
    local here = pos(src)
    local heading = GetEntityHeading(GetPlayerPed(src))
    if action == 'all' then
        -- rough setup around the admin; then fine-tune each point
        local f = { counter = { 0, 4 }, dropoff = { -12, -6 }, bay = { -6, 8 }, recycler = { 6, 8 }, workbench = { 8, 2 }, parking = { -14, 6 } }
        setPoint('center', here)
        for name, o in pairs(f) do setPoint(name, vec3(here.x + o[1], here.y + o[2], here.z - 1.0), heading) end
    elseif action == 'move' and TM.Points[arg] then
        setPoint(arg, vec3(here.x, here.y, here.z - 1.0), heading)
    elseif action == 'spot' then
        extraSpots[#extraSpots + 1] = { label = tostring(arg or 'Junk spot'), x = here.x, y = here.y, z = here.z, w = heading }
        saveState('spots', extraSpots)
        return true, 'Pickup spot added.'
    elseif action == 'owner' then
        local target = tonumber(arg)
        if not target or not getPlayer(target) then return false, 'Player not online.' end
        getPlayer(target).Functions.SetJob(TM.Job, TM.Rank.owner)
        ledger('staff', src, ('Admin made %s the owner'):format(charName(target)), 0)
        return true, ('%s is now the owner.'):format(charName(target))
    elseif action == 'npcDaily' then
        settings.npcDailyCars = math.max(0, math.min(50, math.floor(tonumber(arg) or TM.NpcDailyCars)))
        saveState('settings', settings)
        return true, ('NPC takes %d cars per player per day.'):format(settings.npcDailyCars)
    elseif action == 'order' then
        lastOrder = 0
        return true, 'A new pickup order will appear within a few seconds.'
    else
        return false, 'Unknown.'
    end
    TriggerClientEvent('mars_toolmaster:client:points', -1, plainPoints())
    return true, 'Saved.'
end)

-- is the yard open (staff on duty)? used by mars_chopshop for the smuggler
exports('IsOpen', function() return staffed() end)
