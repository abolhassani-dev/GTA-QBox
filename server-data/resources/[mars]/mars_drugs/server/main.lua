local plants = {}          -- [id] = plant
local lamps = {}           -- [id] = { id, owner, coords }
local sellCooldown = {}

-- ─────────────────────────────────────────────────────────────
-- helpers
-- ─────────────────────────────────────────────────────────────

local function notify(src, msg, kind)
    TriggerClientEvent('ox_lib:notify', src, { title = 'Mars', description = msg, type = kind or 'inform' })
end

local function getPlayer(src) return exports.qbx_core:GetPlayer(src) end

local function citizenId(src)
    local player = getPlayer(src)
    return player and player.PlayerData.citizenid
end

local function isPolice(src)
    local player = getPlayer(src)
    local job = player and player.PlayerData.job
    return job and job.type == Config.PoliceJobType and job.onduty
end

local function playerCoords(src) return GetEntityCoords(GetPlayerPed(src)) end
local labRisk -- defined in the selling section

-- horizontal distance only: the lab props and plants are placed on the real
-- ground, which can be a few metres above/below the height in config.lua
local function near(src, coords, maxDist)
    local p = playerCoords(src)
    return #(vec2(p.x, p.y) - vec2(coords.x, coords.y)) <= maxDist
end

local function publicPlant(p)
    return {
        id = p.id, owner = p.owner, strain = p.strain, coords = p.coords,
        growth = p.growth, water = p.water, food = p.food, health = p.health,
        score = p.score, dead = p.dead, failed = p.failed, pot = p.pot,
        light = p.light or 100, lightSource = p.lightSource or 'sun',
    }
end

local function syncPlant(p) TriggerClientEvent('mars_drugs:client:plantUpdated', -1, publicPlant(p)) end

local function removePlant(id)
    plants[id] = nil
    MySQL.query('DELETE FROM mars_drug_plants WHERE id = ?', { id })
    TriggerClientEvent('mars_drugs:client:plantRemoved', -1, id)
end

local function savePlant(p)
    MySQL.update('UPDATE mars_drug_plants SET growth = ?, water = ?, food = ?, health = ?, score = ?, ticks = ?, dead = ?, failed = ? WHERE id = ?',
        { p.growth, p.water, p.food, p.health, p.score, p.ticks, p.dead and 1 or 0, p.failed and 1 or 0, p.id })
end

-- ─────────────────────────────────────────────────────────────
-- settings (editable in game, stored in the database)
-- ─────────────────────────────────────────────────────────────

local overrides = {}  -- [path] = value
local defaults = {}   -- [path] = original value from config.lua

local function applyOverride(path, value)
    if defaults[path] == nil then defaults[path] = Config.GetPath(path) end
    if Config.SetPath(path, value) then
        overrides[path] = value
        return true
    end
    return false
end

lib.callback.register('mars_drugs:server:getSettings', function() return overrides end)

-- shared with server/admin.lua
MarsDrugs = {
    plants = plants,
    isPolice = isPolice,
    getPlayer = getPlayer,
    citizenId = citizenId,
    applyOverride = applyOverride,
    overrides = overrides,
    defaults = defaults,
    syncPlant = syncPlant,
    savePlant = savePlant,
    near = near,
    notify = notify,
}

-- ─────────────────────────────────────────────────────────────
-- database
-- ─────────────────────────────────────────────────────────────

MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `mars_drug_plants` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `owner` VARCHAR(50) NOT NULL,
            `strain` VARCHAR(50) NOT NULL,
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL,
            `growth` FLOAT NOT NULL DEFAULT 0,
            `water` FLOAT NOT NULL DEFAULT 50,
            `food` FLOAT NOT NULL DEFAULT 50,
            `health` FLOAT NOT NULL DEFAULT 100,
            `score` FLOAT NOT NULL DEFAULT 100,
            `ticks` INT NOT NULL DEFAULT 0,
            `dead` TINYINT(1) NOT NULL DEFAULT 0,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `owner` (`owner`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `mars_drugs_settings` (
            `path` VARCHAR(100) NOT NULL,
            `value` VARCHAR(255) NOT NULL,
            PRIMARY KEY (`path`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])

    -- v3 columns: pot, genetics, bad seed, failed sprout
    for _, col in ipairs({
        "ADD COLUMN IF NOT EXISTS `pot` VARCHAR(40) NULL",
        "ADD COLUMN IF NOT EXISTS `genetics` INT NOT NULL DEFAULT 60",
        "ADD COLUMN IF NOT EXISTS `bad` TINYINT(1) NOT NULL DEFAULT 0",
        "ADD COLUMN IF NOT EXISTS `failed` TINYINT(1) NOT NULL DEFAULT 0",
    }) do MySQL.query.await('ALTER TABLE `mars_drug_plants` ' .. col) end
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `mars_drug_lamps` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `owner` VARCHAR(50) NOT NULL,
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `h` FLOAT NOT NULL DEFAULT 0,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    for _, r in ipairs(MySQL.query.await('SELECT * FROM mars_drug_lamps') or {}) do
        lamps[r.id] = { id = r.id, owner = r.owner, coords = vec3(r.x, r.y, r.z), heading = r.h }
    end

    local settingCount = 0
    for _, r in ipairs(MySQL.query.await('SELECT * FROM mars_drugs_settings') or {}) do
        local value = json.decode(r.value)
        -- paths starting with _ are internal state (e.g. the black market), not settings
        if value ~= nil and r.path:sub(1, 1) ~= '_' and applyOverride(r.path, value) then settingCount = settingCount + 1 end
    end

    local rows = MySQL.query.await('SELECT * FROM mars_drug_plants') or {}
    for _, r in ipairs(rows) do
        if Config.Strains[r.strain] then
            plants[r.id] = {
                id = r.id, owner = r.owner, strain = r.strain, coords = vec3(r.x, r.y, r.z),
                growth = r.growth, water = r.water, food = r.food, health = r.health,
                score = r.score, ticks = r.ticks, dead = r.dead == 1 or r.dead == true,
                pot = r.pot, genetics = r.genetics or Config.Genetics.default,
                bad = r.bad == 1 or r.bad == true, failed = r.failed == 1 or r.failed == true,
            }
        end
    end
    print(('[mars_drugs] loaded %d plants, %d custom settings'):format(#rows, settingCount))
end)

-- ─────────────────────────────────────────────────────────────
-- growth loop
-- ─────────────────────────────────────────────────────────────

-- light from the in-game time and weather (Renewed-Weathersync GlobalStates)
local lightOverride = nil -- admin test: 'day', 'night', 'rain' or nil

local function sunlight()
    local L = Config.Light
    if lightOverride == 'night' then return L.night, 'night', false end
    if lightOverride == 'rain' then return L.rain, 'rain', true end
    if lightOverride == 'day' then return L.sunny, 'sun', false end
    local t = GlobalState.currentTime
    local hour = t and t.hour or tonumber(os.date('%H'))
    local day = L.dayStart <= L.dayEnd and (hour >= L.dayStart and hour < L.dayEnd)
        or (hour >= L.dayStart or hour < L.dayEnd)
    local w = GlobalState.weather
    local weather = (type(w) == 'table' and w.weather or 'CLEAR'):upper()
    -- only real rain fills the water (CLEARING = rain stopping, counts as cloudy)
    local raining = (type(w) == 'table' and w.isRain == true) or weather == 'RAIN' or weather == 'THUNDER'
    if not day then return L.night, 'night', raining end
    if raining then return L.rain, 'rain', true end
    if weather:find('SNOW') or weather == 'BLIZZARD' or weather == 'XMAS' then return L.snow, 'snow', false end
    if weather == 'CLOUDS' or weather == 'OVERCAST' or weather == 'FOGGY' or weather == 'SMOG' or weather == 'CLEARING' then return L.cloudy, 'cloudy', false end
    return L.sunny, 'sun', false
end

-- which plants get lamp light (each lamp lights its nearest N plants)
local function lampLitPlants()
    local lit = {}
    local L = Config.Light
    for _, lamp in pairs(lamps) do
        local near = {}
        for id, p in pairs(plants) do
            if not p.dead and not lit[id] then
                local d = #(p.coords - lamp.coords)
                if d <= L.lampRadius then near[#near + 1] = { id = id, d = d } end
            end
        end
        table.sort(near, function(x, y) return x.d < y.d end)
        for i = 1, math.min(#near, L.lampMaxPlants) do lit[near[i].id] = true end
    end
    return lit
end

local function notifyOwner(p, msg, kind)
    local owner = exports.qbx_core:GetPlayerByCitizenId(p.owner)
    if owner then notify(owner.PlayerData.source, msg, kind) end
end

CreateThread(function()
    while true do
        Wait(Config.TickSeconds * 1000)
        local perMin = Config.TickSeconds / 60
        local baseGrowth = 100 / math.max(0.1, Config.GrowthMinutes) * perMin
        local sun, sunSource, raining = sunlight()
        local lit = sun < Config.Light.lamp and lampLitPlants() or {}

        for id, p in pairs(plants) do
            local strain = Config.Strains[p.strain]
            if strain and not p.dead and p.growth < 100 then
                local pot = Config.Pots[p.pot or ''] or Config.Pots.mars_pot_plastic
                local light, source = sun, sunSource
                if lit[id] then light, source = Config.Light.lamp, 'lamp' end
                p.light, p.lightSource = light, source

                local waterUse = Config.WaterDecayPerMinute * perMin * (strain.thirst or 1) * (pot.waterMult or 1)
                if sunSource == 'night' then waterUse = waterUse * Config.Light.nightWaterMult end
                p.water = math.max(0, p.water - waterUse)
                if raining then p.water = math.min(100, p.water + Config.Light.rainWaterPerMinute * perMin) end
                p.food = math.max(0, p.food - Config.FoodDecayPerMinute * perMin)

                if p.water > 0 and p.food > 0 then
                    p.health = math.min(100, p.health + Config.HealthGainPerMinute * perMin)
                else
                    p.health = math.max(0, p.health - Config.HealthLossPerMinute * perMin)
                end

                local tickScore = p.health * (p.water >= 30 and 1.0 or 0.6) * (p.food >= 30 and 1.0 or 0.6)
                p.score = (p.score * p.ticks + tickScore) / (p.ticks + 1)
                p.ticks = p.ticks + 1

                if p.health <= 0 then
                    p.dead = true
                    notifyOwner(p, ('Your %s plant died (no water or fertilizer).'):format(strain.label), 'error')
                else
                    p.growth = math.min(100, p.growth + baseGrowth * (strain.growthMult or 1) * (p.health / 100) * (light / 100))
                end

                -- a bad seed shows itself early
                if p.bad and not p.dead and p.growth >= Config.Genetics.badCheckGrowth then
                    p.dead, p.failed = true, true
                    notifyOwner(p, ('Your %s seed did not sprout. Remove it to get your pot back.'):format(strain.label), 'error')
                end

                savePlant(p)
                syncPlant(p)
            elseif strain and not p.dead then
                -- fully grown: keep the light value fresh for the status text
                local light, source = sun, sunSource
                if lit[id] then light, source = Config.Light.lamp, 'lamp' end
                if light ~= p.light then p.light, p.lightSource = light, source; syncPlant(p) end
            end
        end
    end
end)

lib.callback.register('mars_drugs:server:getPlants', function()
    local list = {}
    for _, p in pairs(plants) do list[#list + 1] = publicPlant(p) end
    return list
end)

-- ─────────────────────────────────────────────────────────────
-- usable items: seeds and consumables
-- ─────────────────────────────────────────────────────────────

local doses = {} -- [src] = { timestamps }

local function useSeed(source, item)
    local strain = item and item.metadata and item.metadata.strain
    if not strain or not Config.Strains[strain] then return notify(source, 'This seed is broken.', 'error') end
    TriggerClientEvent('mars_drugs:client:startPlanting', source, strain, item.slot)
end

local function useConsumable(itemName)
    return function(source, item)
        local m = item and item.metadata or {}
        local strain = Config.Strains[m.strain]
        if not strain or not Config.Effects[strain.effect] then return notify(source, 'This item cannot be used.', 'error') end
        if not exports.ox_inventory:RemoveItem(source, itemName, 1, nil, item.slot) then return end

        local now = os.time()
        local recent = {}
        for _, t in ipairs(doses[source] or {}) do
            if now - t < Config.Overdose.windowSeconds then recent[#recent + 1] = t end
        end
        recent[#recent + 1] = now
        doses[source] = recent

        TriggerClientEvent('mars_drugs:client:consume', source, {
            item = itemName,
            category = strain.category,
            strain = m.strain,
            quality = m.quality or 'medium',
            effect = strain.effect,
            overdose = #recent > Config.Overdose.threshold,
        })
    end
end

CreateThread(function()
    Wait(1000)
    exports.qbx_core:CreateUseableItem('mars_seed', useSeed)
    exports.qbx_core:CreateUseableItem('mars_weed_seed', useSeed) -- items from v1
    local done = {}
    for _, cat in pairs(Config.Categories) do
        if cat.consumable and not done[cat.consumable] then
            done[cat.consumable] = true
            exports.qbx_core:CreateUseableItem(cat.consumable, useConsumable(cat.consumable))
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- planting
-- ─────────────────────────────────────────────────────────────

lib.callback.register('mars_drugs:server:plant', function(src, strain, slot, coords, potName)
    local cid = citizenId(src)
    local s = Config.Strains[strain]
    if not cid or not s or type(coords) ~= 'vector3' and type(coords) ~= 'table' then return false, 'Could not plant.' end
    if s.enabled == false then return false, 'This strain is disabled.' end
    coords = vec3(coords.x, coords.y, coords.z)
    if not near(src, coords, 3.0) then return false, 'You are too far away.' end

    local owned = 0
    for _, p in pairs(plants) do
        if p.owner == cid and not p.dead then owned = owned + 1 end
        if #(p.coords - coords) < Config.PlantSpacing then return false, 'Too close to another plant.' end
    end
    if owned >= Config.MaxPlantsPerPlayer then
        return false, ('You can only have %d plants.'):format(Config.MaxPlantsPerPlayer)
    end

    if not Config.Pots[potName or ''] then return false, 'You need an empty grow pot to plant this seed.' end
    if exports.ox_inventory:GetItemCount(src, potName) < 1 then
        return false, 'You need an empty grow pot to plant this seed. Ask around for the black market.'
    end

    local item = exports.ox_inventory:GetSlot(src, slot)
    if not item or (item.name ~= 'mars_seed' and item.name ~= 'mars_weed_seed') or not item.metadata or item.metadata.strain ~= strain then
        return false, 'Seed not found.'
    end
    local genetics = tonumber(item.metadata.genetics) or Config.Genetics.default
    if not exports.ox_inventory:RemoveItem(src, item.name, 1, nil, slot) then return false, 'Seed not found.' end
    if not exports.ox_inventory:RemoveItem(src, potName, 1) then
        exports.ox_inventory:AddItem(src, item.name, 1, item.metadata)
        return false, 'You need an empty grow pot to plant this seed.'
    end
    local bad = math.random() * 100 < Config.BadSeedChance(genetics)

    local id = MySQL.insert.await('INSERT INTO mars_drug_plants (owner, strain, x, y, z, pot, genetics, bad) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { cid, strain, coords.x, coords.y, coords.z, potName, genetics, bad and 1 or 0 })
    local p = { id = id, owner = cid, strain = strain, coords = coords, pot = potName, genetics = genetics, bad = bad,
        growth = 0, water = 50, food = 50, health = 100, score = 100, ticks = 0, dead = false }
    plants[id] = p
    syncPlant(p)
    return true, ('%s planted. Keep it watered and fertilized!'):format(s.label)
end)

-- ─────────────────────────────────────────────────────────────
-- plant care
-- ─────────────────────────────────────────────────────────────

local function getNearPlant(src, id)
    local p = plants[id]
    if not p then return nil, 'Plant not found.' end
    if not near(src, p.coords, 3.0) then return nil, 'You are too far away.' end
    return p
end

lib.callback.register('mars_drugs:server:water', function(src, id)
    local p, err = getNearPlant(src, id)
    if not p then return false, err end
    if p.dead then return false, 'This plant is dead.' end
    if not exports.ox_inventory:RemoveItem(src, 'water', 1) then return false, 'You have no water.' end
    p.water = math.min(100, p.water + Config.WaterPerUse)
    savePlant(p); syncPlant(p)
    return true, 'You watered the plant.'
end)

lib.callback.register('mars_drugs:server:feed', function(src, id)
    local p, err = getNearPlant(src, id)
    if not p then return false, err end
    if p.dead then return false, 'This plant is dead.' end
    if not exports.ox_inventory:RemoveItem(src, 'weed_nutrition', 1) then return false, 'You have no fertilizer.' end
    p.food = math.min(100, p.food + Config.FoodPerUse)
    savePlant(p); syncPlant(p)
    return true, 'You fertilized the plant.'
end)

lib.callback.register('mars_drugs:server:harvest', function(src, id)
    local p, err = getNearPlant(src, id)
    if not p then return false, err end
    if p.dead then return false, 'This plant is dead.' end
    if p.growth < 100 then return false, 'The plant is not fully grown yet.' end
    if p.owner ~= citizenId(src) and not Config.AllowHarvestByOthers then return false, 'This plant is not yours.' end

    local strain = Config.Strains[p.strain]
    local cat = Config.Categories[strain.category]
    local G = Config.Genetics
    local genetics = p.genetics or G.default
    local score = p.score
    if genetics < G.lowCap then score = math.min(score, G.lowCapScore) end -- weak genetics: never Exotic
    local quality = Config.QualityFor(score)
    local pot = Config.Pots[p.pot or ''] or Config.Pots.mars_pot_plastic
    local base = Config.Yield.min + (Config.Yield.max - Config.Yield.min) * (score / 100)
    local mult = (strain.yieldMult or 1) * (pot.yieldMult or 1) * (1 + G.yieldBonus * genetics / 100)
    local amount = math.max(1, math.floor(base * mult + 0.5))
    local meta = Config.ProductMeta(p.strain, quality.key)

    if not exports.ox_inventory:CanCarryItem(src, cat.harvest, amount, meta) then
        return false, 'Not enough space in your inventory.'
    end
    exports.ox_inventory:AddItem(src, cat.harvest, amount, meta)

    -- good plants can give seeds with similar genetics (breeding)
    local seedText = ''
    if (quality.key == 'high' or quality.key == 'exotic') and math.random(100) <= G.breedChance then
        local count = math.random(G.breedMin, G.breedMax)
        for _ = 1, count do
            local child = genetics + math.random(-G.breedSpread, G.breedSpread)
            if math.random(100) <= G.mutationChance then child = child + G.mutationBonus end
            child = math.max(0, math.min(100, child))
            exports.ox_inventory:AddItem(src, 'mars_seed', 1, Config.SeedMeta(p.strain, child, 'bred'))
        end
        seedText = (' You also got %d seed%s!'):format(count, count > 1 and 's' or '')
    end
    removePlant(id) -- the pot is used up
    local nextStep = cat.dried and ' Dry it on the drying rack at the lab (/druglab), then pack it at the table.'
        or ' Take it to the processing table at the lab.'
    return true, ('Harvested %d × %s (%s quality).%s%s'):format(amount, strain.label, quality.label, seedText, nextStep)
end)

lib.callback.register('mars_drugs:server:destroy', function(src, id)
    local p, err = getNearPlant(src, id)
    if not p then return false, err end
    if not (p.dead or p.owner == citizenId(src) or isPolice(src)) then
        return false, 'Only the owner or the police can destroy this plant.'
    end
    removePlant(id)
    -- a seed that did not sprout: the pot is still good
    if p.failed and Config.Pots[p.pot or ''] then
        exports.ox_inventory:AddItem(src, p.pot, 1)
        return true, ('Removed the dead sprout. You got your %s back.'):format(Config.Pots[p.pot].label)
    end
    return true, isPolice(src) and 'Plant destroyed and pot seized.' or 'Plant destroyed.'
end)

-- ─────────────────────────────────────────────────────────────
-- grow lamps
-- ─────────────────────────────────────────────────────────────

local function publicLamp(l) return { id = l.id, coords = l.coords, heading = l.heading or 0.0 } end

lib.callback.register('mars_drugs:server:getLamps', function()
    local list = {}
    for _, l in pairs(lamps) do list[#list + 1] = publicLamp(l) end
    return list
end)

CreateThread(function()
    Wait(1000)
    exports.qbx_core:CreateUseableItem('mars_grow_lamp', function(source)
        TriggerClientEvent('mars_drugs:client:placeLamp', source)
    end)
end)

lib.callback.register('mars_drugs:server:placeLamp', function(src, coords, heading)
    local cid = citizenId(src)
    if not cid or type(coords) ~= 'vector3' and type(coords) ~= 'table' then return false, 'Could not place the lamp.' end
    coords = vec3(coords.x, coords.y, coords.z)
    if not near(src, coords, 3.0) then return false, 'You are too far away.' end
    for _, l in pairs(lamps) do
        if #(l.coords - coords) < 1.0 then return false, 'There is already a lamp here.' end
    end
    if not exports.ox_inventory:RemoveItem(src, 'mars_grow_lamp', 1) then return false, 'You have no grow lamp.' end
    local id = MySQL.insert.await('INSERT INTO mars_drug_lamps (owner, x, y, z, h) VALUES (?, ?, ?, ?, ?)',
        { cid, coords.x, coords.y, coords.z, tonumber(heading) or 0.0 })
    lamps[id] = { id = id, owner = cid, coords = coords, heading = tonumber(heading) or 0.0 }
    TriggerClientEvent('mars_drugs:client:lampAdded', -1, publicLamp(lamps[id]))
    return true, ('Grow lamp placed. It lights up to %d plants at night.'):format(Config.Light.lampMaxPlants)
end)

local function removeLamp(id)
    lamps[id] = nil
    MySQL.query('DELETE FROM mars_drug_lamps WHERE id = ?', { id })
    TriggerClientEvent('mars_drugs:client:lampRemoved', -1, id)
end

-- anyone can take a lamp (it can be stolen); on-duty police seize it instead
lib.callback.register('mars_drugs:server:takeLamp', function(src, id)
    local l = lamps[id]
    if not l then return false, 'Lamp not found.' end
    if not near(src, l.coords, 3.0) then return false, 'You are too far away.' end
    if isPolice(src) then
        removeLamp(id)
        return true, 'Grow lamp seized.'
    end
    if not exports.ox_inventory:CanCarryItem(src, 'mars_grow_lamp', 1) then return false, 'Not enough space in your inventory.' end
    removeLamp(id)
    exports.ox_inventory:AddItem(src, 'mars_grow_lamp', 1)
    return true, 'You took the grow lamp.'
end)

-- ─────────────────────────────────────────────────────────────
-- processing
-- ─────────────────────────────────────────────────────────────

local function validStrainQuality(strain, quality)
    return Config.Strains[strain] and Config.QualityByKey(quality)
end

-- drying rack: harvest item -> dried item
lib.callback.register('mars_drugs:server:dry', function(src, strain, quality, count)
    if not near(src, Config.Lab.rack, 6.0) then return false, 'You must be at the drying rack.' end
    if not validStrainQuality(strain, quality) then return false, 'Error.' end
    local cat = Config.CategoryOf(strain)
    if not cat.dried then return false, 'This does not need drying.' end
    count = math.floor(tonumber(count) or 0)
    if count < 1 then return false, 'Invalid amount.' end

    local meta = Config.ProductMeta(strain, quality)
    if exports.ox_inventory:GetItemCount(src, cat.harvest, meta, true) < count then return false, 'You do not have that many.' end
    exports.ox_inventory:RemoveItem(src, cat.harvest, count, meta)
    exports.ox_inventory:AddItem(src, cat.dried, count, meta)
    labRisk(src)
    return true, ('%d dried.'):format(count)
end)

-- packing table: (dried or harvest) x perProduct + container (+ extra) -> product
lib.callback.register('mars_drugs:server:pack', function(src, strain, quality, products)
    if not near(src, Config.Lab.table, 6.0) then return false, 'You must be at the packing table.' end
    if not validStrainQuality(strain, quality) then return false, 'Error.' end
    local cat = Config.CategoryOf(strain)
    products = math.floor(tonumber(products) or 0)
    if products < 1 then return false, 'Invalid amount.' end

    local input = cat.dried or cat.harvest
    local meta = Config.ProductMeta(strain, quality)
    local need = products * cat.perProduct
    if exports.ox_inventory:GetItemCount(src, input, meta, true) < need then
        return false, ('%d products need %d units.'):format(products, need)
    end
    if exports.ox_inventory:GetItemCount(src, cat.container) < products then
        return false, ('You need %d empty bags.'):format(products)
    end
    if cat.extra and exports.ox_inventory:GetItemCount(src, cat.extra.item) < products * cat.extra.count then
        return false, ('You need %d × chemicals.'):format(products * cat.extra.count)
    end
    if not exports.ox_inventory:CanCarryItem(src, cat.product, products, meta) then
        return false, 'Not enough space in your inventory.'
    end

    exports.ox_inventory:RemoveItem(src, input, need, meta)
    exports.ox_inventory:RemoveItem(src, cat.container, products)
    if cat.extra then exports.ox_inventory:RemoveItem(src, cat.extra.item, products * cat.extra.count) end
    exports.ox_inventory:AddItem(src, cat.product, products, meta)
    labRisk(src)
    return true, ('%d packed.'):format(products)
end)

-- rolling joints: 1 dry bud + 1 rolling paper -> jointsPerBud joints
lib.callback.register('mars_drugs:server:roll', function(src, strain, quality, buds)
    if not near(src, Config.Lab.table, 6.0) then return false, 'You must be at the table.' end
    if not validStrainQuality(strain, quality) then return false, 'Error.' end
    local cat, catKey = Config.CategoryOf(strain)
    if catKey ~= 'weed' then return false, 'Only cannabis can be rolled.' end
    buds = math.floor(tonumber(buds) or 0)
    if buds < 1 then return false, 'Invalid amount.' end

    local meta = Config.ProductMeta(strain, quality)
    if exports.ox_inventory:GetItemCount(src, cat.dried, meta, true) < buds then return false, 'Not enough dry buds.' end
    if exports.ox_inventory:GetItemCount(src, 'rolling_paper') < buds then return false, 'Not enough rolling papers.' end
    local joints = buds * Config.Processing.jointsPerBud
    if not exports.ox_inventory:CanCarryItem(src, 'mars_joint', joints, meta) then return false, 'Not enough space in your inventory.' end

    exports.ox_inventory:RemoveItem(src, cat.dried, buds, meta)
    exports.ox_inventory:RemoveItem(src, 'rolling_paper', buds)
    exports.ox_inventory:AddItem(src, 'mars_joint', joints, meta)
    labRisk(src)
    return true, ('Rolled %d joints.'):format(joints)
end)

-- ─────────────────────────────────────────────────────────────
-- selling to NPCs (any packed product or joints)
-- ─────────────────────────────────────────────────────────────

local function sellableItems()
    local list, seen = {}, {}
    for _, cat in pairs(Config.Categories) do
        if not seen[cat.product] then seen[cat.product] = true; list[#list + 1] = cat.product end
    end
    list[#list + 1] = 'mars_joint'
    return list
end

local function alertPolice(coords)
    -- one alert style for every script: mars_heat sends it (on-duty police only)
    if GetResourceState('mars_heat') == 'started' then
        exports.mars_heat:PoliceAlert(coords, 'Drug deal', 'A citizen reported a drug deal.', 80.0)
        return
    end
    for _, playerId in ipairs(GetPlayers()) do
        local id = tonumber(playerId)
        if isPolice(id) then TriggerClientEvent('mars_drugs:client:policeAlert', id, coords) end
    end
end

-- optional: mars_heat (heat + reputation)
local function heatApi() return GetResourceState('mars_heat') == 'started' and exports.mars_heat or nil end

-- market saturation per area: { drop = %, t = last update }
local saturation = {}
local function satGet(key)
    local S = Config.Saturation
    local e = saturation[key]
    if not e then return 0 end
    local steps = math.floor((os.time() - e.t) / (S.recoverMinutes * 60))
    if steps > 0 then
        e.drop = math.max(0, e.drop - steps * S.recover)
        e.t = e.t + steps * S.recoverMinutes * 60
    end
    return e.drop
end
local function satAdd(key)
    local S = Config.Saturation
    local drop = satGet(key)
    saturation[key] = { drop = math.min(S.max, drop + S.perSale), t = saturation[key] and saturation[key].t or os.time() }
end

-- stolen product waiting to be taken back: [src] = { id, item, amount, metadata, expires }
local snatches = {}
local snatchSeq = 0

local function areaOf(src, zone)
    if type(zone) ~= 'string' or #zone > 12 then zone = nil end
    return Config.AreaFor(playerCoords(src), zone)
end

local function alertNear(src, title, text, radius)
    local heat = heatApi()
    if heat then heat:PoliceAlert(playerCoords(src), title, text, radius) else alertPolice(playerCoords(src)) end
end

lib.callback.register('mars_drugs:server:sell', function(src, zone)
    local now = os.time()
    if sellCooldown[src] and now - sellCooldown[src] < Config.Selling.cooldownSeconds then return false, 'Wait a moment...' end
    sellCooldown[src] = now

    local candidates = {}
    for _, itemName in ipairs(sellableItems()) do
        for _, slot in pairs(exports.ox_inventory:Search(src, 'slots', itemName) or {}) do
            candidates[#candidates + 1] = slot
        end
    end
    if #candidates == 0 then return false, 'You have nothing to sell.' end
    local slot = candidates[math.random(#candidates)]

    local areaKey, area, satKey = areaOf(src, zone)
    local heat = heatApi()
    local rep = heat and heat:GetRep(src, 'drugs')

    -- near the police: someone calls 911 on most deals, sold or not
    local called = false
    if area.alwaysAlert and math.random(100) <= (heat and heat:AlertChance(src, area.alwaysAlert) or area.alwaysAlert) then
        called = true
        alertNear(src, 'Drug deal', 'A citizen reported a drug deal near the station.', 80.0)
        if heat then heat:Crime(src, 'drug_snitch') end
    end

    if math.random(100) > Config.Selling.acceptChance + area.acceptBonus + (rep and rep.acceptBonus or 0) then
        if called then return false, 'The customer refused.' end
        local base = Config.Selling.policeAlertChance * area.alertMult
        local chance = heat and heat:AlertChance(src, base) or base
        if math.random(100) <= chance then
            alertPolice(playerCoords(src))
            if heat then heat:Crime(src, 'drug_snitch') end
            return false, 'The customer refused.'
        end
        return false, 'The customer refused.'
    end

    local strain, q = Config.Strains[slot.metadata.strain], Config.QualityByKey(slot.metadata.quality)
    if not strain or not q then return false, 'This product cannot be sold.' end
    local cat = Config.Categories[strain.category]
    local amount = math.random(1, math.min(Config.Selling.maxPerDeal, slot.count))

    -- snatch and run: the customer grabs the product and runs without paying
    if snatches[src] and now > snatches[src].expires + 30 then snatches[src] = nil end
    if area.snatch > 0 and math.random(100) <= area.snatch and not snatches[src] then
        local meta = slot.metadata
        if not exports.ox_inventory:RemoveItem(src, slot.name, amount, nil, slot.slot) then return false, 'Sale failed.' end
        snatchSeq = snatchSeq + 1
        snatches[src] = { id = snatchSeq, item = slot.name, amount = amount, metadata = meta,
            expires = now + Config.Areas.snatchSeconds }
        return 'snatch', ('The customer grabbed %d × %s and ran! Knock him down and take it back.'):format(amount, strain.label), snatchSeq
    end

    local drop = satGet(satKey)
    local unit = strain.basePrice * q.priceMult * (cat.priceMult or 1)
    if slot.name == 'mars_joint' then unit = unit * Config.Selling.jointPriceMult end
    local price = math.floor(unit * amount * (math.random(90, 110) / 100) * (rep and rep.priceMult or 1)
        * area.priceMult * (1 - drop / 100))
    price = math.max(1, price)

    if not exports.ox_inventory:RemoveItem(src, slot.name, amount, nil, slot.slot) then return false, 'Sale failed.' end
    getPlayer(src).Functions.AddMoney('cash', price, 'mars-drugs-sale')
    satAdd(satKey)
    if heat then heat:Crime(src, 'drug_sale', nil, price) end
    local extra = ''
    if drop >= 10 then extra = (' Too many dealers here: prices are %d%% lower.'):format(drop) end
    return true, ('Sold %d × %s (%s) for $%d ($%d each).%s'):format(amount, strain.label, q.label, price, math.floor(price / amount + 0.5), extra)
end)

-- catching a thief: give the product back
lib.callback.register('mars_drugs:server:takeBack', function(src, id)
    local s = snatches[src]
    if not s or s.id ~= id then return false, 'He has nothing of yours.' end
    snatches[src] = nil
    if os.time() > s.expires then return false, 'Too late, he already got rid of it.' end
    if not exports.ox_inventory:CanCarryItem(src, s.item, s.amount, s.metadata) then
        snatches[src] = s
        return false, 'Not enough space in your inventory.'
    end
    exports.ox_inventory:AddItem(src, s.item, s.amount, s.metadata)
    return true, ('You took back %d items.'):format(s.amount)
end)

lib.callback.register('mars_drugs:server:snatchLost', function(src, id)
    if snatches[src] and snatches[src].id == id then snatches[src] = nil end
    return true
end)

-- what the seller sees while dealing (area + saturation)
lib.callback.register('mars_drugs:server:areaInfo', function(src, zone)
    local key, area, satKey = areaOf(src, zone)
    return { key = key, label = area.label, drop = satGet(satKey) }
end)

-- lab risk: neighbours smell something
labRisk = function(src)
    if math.random(100) > Config.LabRisk.chance then return end
    local heat = heatApi()
    if heat then heat:AddHeat(src, Config.LabRisk.heat, 'Suspicious smell') end
    local c = Config.Lab.table
    if heat then
        heat:PoliceAlert(vec3(c.x + math.random(-60, 60), c.y + math.random(-60, 60), c.z), 'Suspicious smell',
            'Neighbours report a strange chemical smell in this area.', Config.LabRisk.radius)
    else
        alertPolice(c.xyz)
    end
    TriggerClientEvent('ox_lib:notify', src, { title = 'Mars', description = 'Someone noticed the smell coming from the lab...', type = 'warning' })
end

AddEventHandler('playerDropped', function()
    sellCooldown[source] = nil
    snatches[source] = nil
    doses[source] = nil
end)

-- ─────────────────────────────────────────────────────────────
-- seed shop
-- ─────────────────────────────────────────────────────────────

function MarsDrugs.registerShop()
    local inventory = {}
    for _, key in ipairs(Config.StrainOrder) do
        local s = Config.Strains[key]
        if s and s.enabled ~= false then
            inventory[#inventory + 1] = { name = 'mars_seed', price = s.seedPrice, metadata = Config.SeedMeta(key) }
        end
    end
    for _, item in ipairs(Config.Shop.extra) do inventory[#inventory + 1] = item end

    for _ = 1, 60 do
        local ok = pcall(function()
            exports.ox_inventory:RegisterShop('mars_drugs_shop', { name = Config.Shop.blip.label, inventory = inventory })
        end)
        if ok then return true end
        Wait(1000)
    end
    print('^1[mars_drugs] could not register the seed shop (ox_inventory not ready)^0')
end

CreateThread(function()
    Wait(2000) -- let the database settings load first
    MarsDrugs.registerShop()
end)

-- our own shop menu (the NPC talks to these, no ox_inventory shop needed)
local function shopItems()
    local list = {}
    for _, key in ipairs(Config.StrainOrder) do
        local s = Config.Strains[key]
        -- Garden Supplies only sells cannabis seeds; the rest is black market
        if s and s.enabled ~= false and s.category == 'weed' then
            local meta = Config.SeedMeta(key, nil, 'shop')
            list[#list + 1] = { name = 'mars_seed', label = meta.label, description = meta.description,
                                price = s.seedPrice, metadata = meta, seed = true }
        end
    end
    for _, item in ipairs(Config.Shop.extra) do
        local def = exports.ox_inventory:Items(item.name)
        list[#list + 1] = { name = item.name, label = def and def.label or item.name, price = item.price }
    end
    return list
end

lib.callback.register('mars_drugs:server:shopList', function()
    local list = shopItems()
    for _, it in ipairs(list) do it.metadata = nil end
    return list
end)

lib.callback.register('mars_drugs:server:shopBuy', function(src, index, amount)
    if not near(src, Config.Shop.coords.xyz, 6.0) then return false, 'You are too far from the shop.' end
    local item = shopItems()[tonumber(index) or 0]
    amount = math.floor(tonumber(amount) or 0)
    if not item or amount < 1 or amount > 50 then return false, 'Invalid amount.' end
    if not exports.ox_inventory:CanCarryItem(src, item.name, amount, item.metadata) then
        return false, 'You cannot carry that much.'
    end
    local player = getPlayer(src)
    if not player then return false, 'Try again.' end
    local cost = item.price * amount
    local paid = player.Functions.RemoveMoney('cash', cost, 'garden-supplies')
        or player.Functions.RemoveMoney('bank', cost, 'garden-supplies')
    if not paid then return false, ('You need $%d (cash or bank).'):format(cost) end
    exports.ox_inventory:AddItem(src, item.name, amount, item.metadata)
    return true, ('Bought %d × %s for $%d.'):format(amount, item.label, cost)
end)

-- ─────────────────────────────────────────────────────────────
-- admin test commands
-- ─────────────────────────────────────────────────────────────

-- /druglight day|night|rain|auto  – force the plant light for testing (auto = real time/weather)
lib.addCommand('druglight', {
    help = 'Mars drugs test: force plant light (day / night / rain / auto)',
    restricted = 'group.admin',
    params = { { name = 'mode', type = 'string', help = 'day, night, rain or auto' } },
}, function(src, args)
    local mode = tostring(args.mode or ''):lower()
    if mode ~= 'day' and mode ~= 'night' and mode ~= 'rain' and mode ~= 'auto' then
        return notify(src, 'Use: /druglight day | night | rain | auto', 'error')
    end
    lightOverride = mode ~= 'auto' and mode or nil
    GlobalState.marsDrugLight = lightOverride
    local t = GlobalState.currentTime
    local w = GlobalState.weather
    notify(src, ('Plant light: %s. Server time %s, weather %s. Plants update within %d seconds.'):format(
        mode, t and ('%02d:%02d'):format(t.hour, t.minute) or '?', type(w) == 'table' and tostring(w.weather) or '?', Config.TickSeconds), 'success')
end)

lib.addCommand('drugkit', { help = 'Mars drugs: give test items', restricted = 'group.admin' }, function(src)
    for _, key in ipairs(Config.StrainOrder) do
        exports.ox_inventory:AddItem(src, 'mars_seed', 1, Config.SeedMeta(key, nil, 'black'))
    end
    exports.ox_inventory:AddItem(src, 'water', 15)
    exports.ox_inventory:AddItem(src, 'weed_nutrition', 8)
    exports.ox_inventory:AddItem(src, 'empty_weed_bag', 30)
    exports.ox_inventory:AddItem(src, 'rolling_paper', 20)
    exports.ox_inventory:AddItem(src, 'mars_chemicals', 5)
    exports.ox_inventory:AddItem(src, 'mars_pot_plastic', 4)
    exports.ox_inventory:AddItem(src, 'mars_pot_fabric', 4)
    exports.ox_inventory:AddItem(src, 'mars_pot_smart', 4)
    exports.ox_inventory:AddItem(src, 'mars_grow_lamp', 2)
    notify(src, 'Test items given.', 'success')
end)

-- ready-made product for testing the selling areas and the lab (phase C)
lib.addCommand('drugsellkit', { help = 'Mars drugs: give packed product to test selling', restricted = 'group.admin' }, function(src)
    local cat = Config.Categories.weed
    local meta = Config.ProductMeta('og_kush', 'medium')
    exports.ox_inventory:AddItem(src, cat.product, 30, meta)
    exports.ox_inventory:AddItem(src, cat.harvest, 10, meta)
    exports.ox_inventory:AddItem(src, 'empty_weed_bag', 10)
    notify(src, '30 bags of OG Kush and 10 wet buds given.', 'success')
end)

lib.addCommand('druggrow', { help = 'Mars drugs: fully grow plants near you', restricted = 'group.admin' }, function(src)
    local n = 0
    for _, p in pairs(plants) do
        if not p.dead and near(src, p.coords, 15.0) then
            p.growth = 100; savePlant(p); syncPlant(p); n = n + 1
        end
    end
    notify(src, ('%d plants fully grown.'):format(n), 'success')
end)

lib.addCommand('drugmarketreset', { help = 'Mars drugs: reset market saturation everywhere', restricted = 'group.admin' }, function(src)
    saturation = {}
    TriggerClientEvent('ox_lib:notify', src, { title = 'Mars', description = 'Market prices reset in every area.', type = 'success' })
end)

lib.addCommand('druglab', { help = 'Mars drugs: teleport to the lab', restricted = 'group.admin' }, function(src)
    local c = Config.Lab.table
    SetEntityCoords(GetPlayerPed(src), c.x + 2.0, c.y, c.z + 1.0, false, false, false, false)
end)

lib.addCommand('drugshop', { help = 'Mars drugs: teleport to the seed shop', restricted = 'group.admin' }, function(src)
    local c = Config.Shop.coords
    SetEntityCoords(GetPlayerPed(src), c.x + 1.5, c.y, c.z + 1.0, false, false, false, false)
end)

-- ─────────────────────────────────────────────────────────────
-- /give support (mars_give): drug items need a strain (and quality) to work
-- ─────────────────────────────────────────────────────────────
local function strainOptions(category)
    local list = {}
    for _, key in ipairs(Config.StrainOrder) do
        local s = Config.Strains[key]
        if s and (not category or s.category == category) then list[#list + 1] = { value = key, label = s.label } end
    end
    return list
end

local function productCategory(item)
    if item == 'mars_joint' then return 'weed' end
    for key, cat in pairs(Config.Categories) do
        if item == cat.harvest or item == cat.dried or item == cat.product then return key end
    end
end

-- returns nil (no metadata needed) or { strains = {...}, qualities = {...}|nil }
exports('GiveOptions', function(item)
    if item == 'mars_seed' then return { strains = strainOptions() } end
    local cat = productCategory(item)
    if not cat then return nil end
    local q = {}
    for _, x in ipairs(Config.Qualities) do q[#q + 1] = { value = x.key, label = x.label } end
    return { strains = strainOptions(cat), qualities = q }
end)

exports('GiveMeta', function(item, strain, quality)
    if not Config.Strains[strain] then return nil end
    if item == 'mars_seed' then return Config.SeedMeta(strain, nil, 'shop') end
    local cat = productCategory(item)
    if not cat or Config.Strains[strain].category ~= cat or not Config.QualityByKey(quality) then return nil end
    return Config.ProductMeta(strain, quality)
end)
