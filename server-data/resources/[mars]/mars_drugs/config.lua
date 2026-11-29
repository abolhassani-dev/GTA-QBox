Config = {}

-- ─────────────────────────────────────────────────────────────
--  Mars Drugs v2 – weed, magic mushrooms, coca / cocaine
--  Most numbers here can also be changed in game with /drugadmin
--  (changes are saved in the database and override this file).
-- ─────────────────────────────────────────────────────────────

Config.Debug = false

-- ── Planting ──
Config.MaxPlantsPerPlayer = 8
Config.PlantSpacing = 1.2
Config.PlantAnimMs = 5000

-- ── Growing ──
Config.TickSeconds = 10              -- server update interval
Config.GrowthMinutes = 2             -- minutes to 100% for a strain with growthMult 1.0
Config.WaterDecayPerMinute = 18      -- water lost per minute (x strain thirst)
Config.FoodDecayPerMinute = 12       -- fertilizer lost per minute
Config.HealthLossPerMinute = 40      -- while dry or hungry
Config.HealthGainPerMinute = 10      -- while cared for
Config.WaterPerUse = 45
Config.FoodPerUse = 55
Config.AllowHarvestByOthers = true
Config.PoliceJobType = 'leo'

Config.Yield = { min = 3, max = 10 } -- base harvest, x strain yieldMult, scaled by quality

-- ── Plant categories: what a plant turns into and how it is processed ──
Config.Categories = {
    weed = {
        label = 'Cannabis',
        harvest = 'mars_weed_wet',        -- item from the plant
        dried = 'mars_weed_dry',          -- after the drying rack (nil = no drying step)
        product = 'mars_weed_bag',        -- packed for sale
        perProduct = 2,                   -- harvested/dried units per packed product
        container = 'empty_weed_bag',
        extra = nil,                      -- extra item needed per product
        consumable = 'mars_joint',        -- item that is used (smoked)
        props = { `bkr_prop_weed_01_small_01b`, `bkr_prop_weed_med_01b`, `bkr_prop_weed_lrg_01b` },
        priceMult = 1.0,
    },
    shroom = {
        label = 'Magic Mushrooms',
        harvest = 'mars_shroom_fresh',
        dried = 'mars_shroom_dry',
        product = 'mars_shroom_bag',
        perProduct = 3,
        container = 'empty_weed_bag',
        extra = nil,
        consumable = 'mars_shroom_bag',
        props = { `prop_stoneshroom1`, `prop_stoneshroom1`, `prop_stoneshroom2` },
        priceMult = 1.4,
    },
    coca = {
        label = 'Coca',
        harvest = 'mars_coca_leaf',
        dried = nil,
        product = 'mars_cocaine_bag',
        perProduct = 4,
        container = 'empty_weed_bag',
        extra = { item = 'mars_chemicals', count = 1 },
        consumable = 'mars_cocaine_bag',
        props = { `prop_plant_fern_02a`, `prop_plant_fern_02a`, `prop_plant_fern_01a` },
        priceMult = 2.2,
    },
}

-- fallback props if a model is missing from the game files
Config.FallbackProps = { `bkr_prop_weed_01_small_01b`, `bkr_prop_weed_med_01b`, `bkr_prop_weed_lrg_01b` }

-- ── Strains ──
-- type:       indica (calm, bigger harvest) / sativa (energetic, faster) / hybrid
-- growthMult: >1 grows faster      yieldMult: >1 bigger harvest
-- thirst:     >1 needs more water  effect: key in Config.Effects
Config.Strains = {
    -- cannabis
    og_kush         = { category = 'weed', label = 'OG Kush',         type = 'hybrid', seedPrice = 120, basePrice = 95,  growthMult = 1.0,  yieldMult = 1.0,  thirst = 1.0, effect = 'weed_hybrid', enabled = true },
    northern_lights = { category = 'weed', label = 'Northern Lights', type = 'indica', seedPrice = 140, basePrice = 105, growthMult = 0.85, yieldMult = 1.3,  thirst = 0.9, effect = 'weed_indica', enabled = true },
    purple_haze     = { category = 'weed', label = 'Purple Haze',     type = 'sativa', seedPrice = 160, basePrice = 120, growthMult = 1.2,  yieldMult = 0.85, thirst = 1.2, effect = 'weed_sativa', enabled = true },
    amnesia         = { category = 'weed', label = 'Amnesia Haze',    type = 'sativa', seedPrice = 200, basePrice = 150, growthMult = 1.1,  yieldMult = 0.9,  thirst = 1.3, effect = 'weed_sativa', enabled = true },
    white_widow     = { category = 'weed', label = 'White Widow',     type = 'hybrid', seedPrice = 170, basePrice = 130, growthMult = 1.0,  yieldMult = 1.1,  thirst = 1.0, effect = 'weed_hybrid', enabled = true },
    blue_dream      = { category = 'weed', label = 'Blue Dream',      type = 'hybrid', seedPrice = 190, basePrice = 140, growthMult = 0.95, yieldMult = 1.15, thirst = 1.1, effect = 'weed_hybrid', enabled = true },
    gelato          = { category = 'weed', label = 'Gelato',          type = 'indica', seedPrice = 240, basePrice = 175, growthMult = 0.8,  yieldMult = 1.2,  thirst = 1.0, effect = 'weed_indica', enabled = true },
    sour_diesel     = { category = 'weed', label = 'Sour Diesel',     type = 'sativa', seedPrice = 210, basePrice = 160, growthMult = 1.25, yieldMult = 0.8,  thirst = 1.4, effect = 'weed_sativa', enabled = true },
    -- mushrooms
    liberty_cap     = { category = 'shroom', label = 'Liberty Cap',    type = 'psilocybin', seedPrice = 220, basePrice = 160, growthMult = 0.9,  yieldMult = 1.0, thirst = 1.5, effect = 'shroom_mild',   enabled = true },
    golden_teacher  = { category = 'shroom', label = 'Golden Teacher', type = 'psilocybin', seedPrice = 300, basePrice = 230, growthMult = 0.75, yieldMult = 0.9, thirst = 1.6, effect = 'shroom_strong', enabled = true },
    -- coca
    bolivian_coca   = { category = 'coca', label = 'Bolivian Coca',  type = 'stimulant', seedPrice = 350, basePrice = 260, growthMult = 0.7, yieldMult = 1.0, thirst = 1.2, effect = 'cocaine', enabled = true },
    colombian_coca  = { category = 'coca', label = 'Colombian Coca', type = 'stimulant', seedPrice = 450, basePrice = 330, growthMult = 0.6, yieldMult = 1.1, thirst = 1.3, effect = 'cocaine', enabled = true },
}

-- display order in menus and in the shop
Config.StrainOrder = {
    'og_kush', 'northern_lights', 'purple_haze', 'amnesia', 'white_widow', 'blue_dream', 'gelato', 'sour_diesel',
    'liberty_cap', 'golden_teacher', 'bolivian_coca', 'colombian_coca',
}

-- ── Quality tiers (best first) ──
Config.Qualities = {
    { key = 'exotic', label = 'Exotic', min = 90, priceMult = 2.2, effectMult = 1.35 },
    { key = 'high',   label = 'High',   min = 70, priceMult = 1.5, effectMult = 1.15 },
    { key = 'medium', label = 'Medium', min = 40, priceMult = 1.0, effectMult = 1.0 },
    { key = 'low',    label = 'Low',    min = 0,  priceMult = 0.6, effectMult = 0.7 },
}

-- ── Effects when consuming ──
-- duration in seconds (x quality effectMult). All visual names are base-game.
Config.Effects = {
    weed_indica = {
        label = 'Relaxed', duration = 90, intensity = 1.0,
        postfx = 'DrugsMichaelAliensFightIn', timecycle = 'spectator5', timecycleStrength = 0.45,
        shake = 'DRUNK_SHAKE', shakeAmp = 0.35, walk = 'move_m@drunk@slightlydrunk',
        stress = 35, armor = 10, health = 10, runSpeed = 1.0, hunger = 0,
        cough = true,
    },
    weed_sativa = {
        label = 'Uplifted', duration = 75, intensity = 1.0,
        postfx = 'DrugsDrivingIn', timecycle = 'drug_drive_blend01', timecycleStrength = 0.35,
        shake = 'HAND_SHAKE', shakeAmp = 0.25, walk = 'move_m@hipster@a',
        stress = 25, armor = 0, health = 0, runSpeed = 1.08,
        cough = true,
    },
    weed_hybrid = {
        label = 'Balanced high', duration = 80, intensity = 1.0,
        postfx = 'DrugsMichaelAliensFightIn', timecycle = 'drug_flying_base', timecycleStrength = 0.3,
        shake = 'DRUNK_SHAKE', shakeAmp = 0.25, walk = 'move_m@drunk@slightlydrunk',
        stress = 30, armor = 5, health = 5, runSpeed = 1.03,
        cough = true,
    },
    shroom_mild = {
        label = 'Tripping', duration = 120, intensity = 1.0,
        postfx = 'DrugsTrevorClownsFight', timecycle = 'drug_wobbly', timecycleStrength = 0.6,
        shake = 'FAMILY5_DRUG_TRIP_SHAKE', shakeAmp = 0.5, walk = 'move_m@drunk@moderatedrunk',
        stress = 20, armor = 0, health = 0, runSpeed = 0.95,
        hallucinate = true,
    },
    shroom_strong = {
        label = 'Heavy trip', duration = 160, intensity = 1.2,
        postfx = 'DrugsTrevorClownsFight', timecycle = 'drug_wobbly', timecycleStrength = 0.9,
        shake = 'FAMILY5_DRUG_TRIP_SHAKE', shakeAmp = 0.9, walk = 'move_m@drunk@verydrunk',
        stress = 15, armor = 0, health = 0, runSpeed = 0.9,
        hallucinate = true,
    },
    cocaine = {
        label = 'Rush', duration = 60, intensity = 1.0,
        postfx = 'DrugsDrivingIn', timecycle = 'drug_drive_blend01', timecycleStrength = 0.25,
        shake = 'HAND_SHAKE', shakeAmp = 0.6, walk = 'move_m@quick',
        stress = 10, armor = 20, health = 0, runSpeed = 1.25,
        stamina = true,
    },
}

-- taking too much in a short time
Config.Overdose = {
    windowSeconds = 300,   -- doses counted in this window
    threshold = 4,         -- more doses than this -> overdose
    damage = 60,
}

-- ── Processing ──
Config.Processing = {
    dryMsPerItem = 1200,
    packMsPerItem = 1800,
    rollMsPerItem = 1500,
    jointsPerBud = 2,      -- 1 dry bud + 1 rolling paper = 2 joints
    maxMs = 45000,
}

Config.Lab = {
    rack  = vec4(2224.30, 5577.10, 53.85, 90.0),
    table = vec4(2222.40, 5574.60, 53.80, 90.0),
    blip  = true,
}

Config.Shop = {
    ped    = `a_m_y_hippy_01`,
    coords = vec4(-1171.42, -1571.00, 4.66, 124.0),
    blip   = { sprite = 140, color = 25, label = 'Garden Supplies' },
    extra  = {
        { name = 'water',          price = 10 },
        { name = 'weed_nutrition', price = 60 },
        { name = 'empty_weed_bag', price = 5 },
        { name = 'rolling_paper',  price = 3 },
        { name = 'mars_grow_lamp', price = 250 },
    },
}

Config.Selling = {
    acceptChance = 70,
    policeAlertChance = 25,
    maxPerDeal = 3,
    cooldownSeconds = 8,
    animMs = 4000,
    jointPriceMult = 0.35, -- a joint sells for this share of a bag
}

-- ── Selling areas (phase C) ──
-- zone codes come from the game map (GetNameOfZone). Near a police
-- station / hospital (policeRadius) always wins over the zone.
Config.Areas = {
    policeRadius = 150.0,
    classes = {
        -- risk ladder: every step riskier pays clearly more (spec 00-2 section 11, rebalanced after the first test)
        uptown   = { label = 'Uptown – safe, cheap',                 priceMult = 0.80, acceptBonus = 10, snatch = 0,  alertMult = 0.8 },
        normal   = { label = 'City',                                 priceMult = 1.00, acceptBonus = 0,  snatch = 3,  alertMult = 1.0 },
        downtown = { label = 'Downtown – risky, pays well',          priceMult = 1.30, acceptBonus = 0,  snatch = 12, alertMult = 0.6 },
        police   = { label = 'Near the police – very risky, pays the most', priceMult = 1.80, acceptBonus = 0, snatch = 0, alertMult = 1.0, alwaysAlert = 45 },
    },
    zones = {
        ROCKF = 'uptown', RICHM = 'uptown', DELPE = 'uptown', CHIL = 'uptown', WVINE = 'uptown', GOLF = 'uptown', BHAMCA = 'uptown',
        DAVIS = 'downtown', STRAW = 'downtown', RANCHO = 'downtown', CHAMH = 'downtown',
    },
    -- police stations and hospitals
    police = {
        vec3(441.0, -982.0, 30.7),    -- Mission Row PD
        vec3(-1095.0, -834.0, 19.0),  -- Vespucci PD
        vec3(360.0, -1584.0, 29.3),   -- Davis sheriff
        vec3(1853.0, 3686.0, 34.3),   -- Sandy Shores sheriff
        vec3(-448.0, 6012.0, 31.7),   -- Paleto Bay sheriff
        vec3(298.0, -584.0, 43.3),    -- Pillbox hospital
        vec3(-449.0, -340.0, 34.5),   -- Mount Zonah hospital
        vec3(-247.0, 6331.0, 32.4),   -- Paleto hospital
    },
    snatchSeconds = 90,   -- time to catch a thief and take your product back
}

-- market saturation: every sale in an area lowers its price
Config.Saturation = {
    perSale = 3,          -- % lower per sale
    max = 40,             -- never more than this % lower
    recover = 5,          -- % back ...
    recoverMinutes = 10,  -- ... every this many minutes
}

-- lab risk: each dry / pack / roll can make neighbours report a smell
Config.LabRisk = {
    chance = 5,           -- %
    heat = 5,
    radius = 150.0,       -- rough circle on the police map
}

-- returns class key, class table, saturation key
function Config.AreaFor(coords, zone)
    local A = Config.Areas
    for i, p in ipairs(A.police) do
        if #(vec3(coords.x, coords.y, coords.z) - p) <= A.policeRadius then
            -- near the police, but thieves of the neighbourhood are still there (downtown station = snatch risk too)
            local base = A.classes[A.zones[zone or ''] or 'normal']
            local c = setmetatable({ snatch = math.max(A.classes.police.snatch or 0, base.snatch or 0) }, { __index = A.classes.police })
            return 'police', c, 'police_' .. i
        end
    end
    local key = A.zones[zone or ''] or 'normal'
    return key, A.classes[key], 'zone_' .. tostring(zone or '?')
end

Config.Props = {
    rack  = `bkr_prop_weed_drying_02a`,
    table = `bkr_prop_weed_table_01a`,
    rackFallback  = `prop_rub_table_02`,
    tableFallback = `prop_table_03`,
}

Config.SpawnDistance = 60.0

-- ─────────────────────────────────────────────────────────────
-- In-game editable settings (/drugadmin). Each entry: path in Config,
-- label, min, max. Strain and effect fields are added automatically.
-- ─────────────────────────────────────────────────────────────
-- ── Grow pots (single use, from the black market) ──
-- waterMult: <1 = water lasts longer      yieldMult: >1 = bigger harvest
Config.Pots = {
    mars_pot_plastic = { label = 'Plastic Pot', waterMult = 1.0, yieldMult = 1.0,  price = 80 },
    mars_pot_fabric  = { label = 'Fabric Pot',  waterMult = 0.7, yieldMult = 1.0,  price = 200 },
    mars_pot_smart   = { label = 'Smart Pot',   waterMult = 0.7, yieldMult = 1.15, price = 450 },
}
Config.PotOrder = { 'mars_pot_plastic', 'mars_pot_fabric', 'mars_pot_smart' }

-- ── Seed genetics (hidden 0-100) ──
Config.Genetics = {
    shop   = { min = 30, max = 70 },   -- Garden Supplies seeds
    black  = { min = 50, max = 85 },   -- black market seeds
    default = 60,                      -- old seeds / plants without genetics
    -- chance (%) that a seed does not sprout = badBase - genetics x badPerPoint (min badMin)
    badBase = 25, badPerPoint = 0.2, badMin = 2,
    badCheckGrowth = 10,               -- a bad seed fails at this growth %
    lowCap = 40, lowCapScore = 89,     -- genetics below lowCap: quality never above "High"
    yieldBonus = 0.20,                 -- genetics 100 = +20% harvest
    breedChance = 30,                  -- % chance to get seeds when harvesting High/Exotic
    breedMin = 1, breedMax = 2,
    breedSpread = 10,                  -- child genetics = parent +- this
    mutationChance = 5, mutationBonus = 15,
}

-- ── Light ──
Config.Light = {
    dayStart = 6, dayEnd = 20,         -- in-game hours with sunlight
    sunny = 100, cloudy = 70, rain = 60, snow = 50, night = 0,
    lamp = 80,                         -- light at night next to a grow lamp
    lampRadius = 3.0, lampMaxPlants = 4,
    nightWaterMult = 0.5,              -- plants use less water at night
    rainWaterPerMinute = 20,           -- rain fills the water
}
Config.LampProp = `prop_worklight_03b`
Config.LampPropFallback = `prop_worklight_04a`

-- ── Black market (secret dealer, night only, moves every day) ──
Config.BlackMarket = {
    ped = `s_m_y_dealer_01`, pedFallback = `g_m_y_mexgoon_01`,
    openHour = 22, closeHour = 5,      -- in-game hours (22:00 - 05:00)
    rotateHours = 24,                  -- real hours between moves
    noRepeat = 5,                      -- the last N spots are never used again right away
    policeRadius = 60.0,               -- on-duty police this close = the dealer stops selling (acts normal)
    spookMinutes = 10,                 -- ...for this long; then he moves when nobody can see it
    showDistance = 120.0,              -- the dealer (and his fire barrel) appear within this distance
    repDiscount = 10,                  -- % cheaper from Street reputation "Hustler" (level 2) up
    weedSeedMult = 1.5,                -- black market weed seeds cost x this (better genetics)
    items = {                          -- pots + chemicals; seeds are added from the strains
        { name = 'mars_pot_plastic', price = 80 },
        { name = 'mars_pot_fabric',  price = 200 },
        { name = 'mars_pot_smart',   price = 450 },
        { name = 'mars_chemicals',   price = 150 },
    },
    -- default spots (admins can add / remove spots in game: /drugadmin -> Black market)
    spots = {
        vec4(171.6, -3091.2, 5.9, 90.0),     -- Elysian Island docks
        vec4(1016.4, -3105.6, 5.9, 0.0),     -- port containers
        vec4(-129.4, -2526.8, 6.0, 230.0),   -- terminal warehouses
        vec4(899.1, -2286.2, 30.5, 175.0),   -- Cypress Flats
        vec4(1380.2, -2080.4, 52.0, 40.0),   -- El Burro Heights
        vec4(500.2, -640.4, 24.8, 260.0),    -- La Mesa rail yard
        vec4(1186.3, -735.2, 57.6, 90.0),    -- Mirror Park railway
        vec4(105.4, -1940.6, 20.8, 50.0),    -- Grove Street back alley
        vec4(476.8, -1784.4, 28.6, 320.0),   -- Rancho
        vec4(-1650.2, -1080.6, 13.1, 50.0),  -- under Del Perro pier
        vec4(-3180.4, 1090.6, 20.8, 250.0),  -- Chumash
        vec4(590.6, 2744.2, 42.0, 0.0),      -- Harmony
        vec4(2549.4, 2604.6, 37.9, 290.0),   -- Route 68 diner
        vec4(66.2, 3705.4, 39.7, 330.0),     -- Stab City
        vec4(2340.4, 3130.2, 48.2, 80.0),    -- Sandy scrapyard
        vec4(1388.6, 3606.4, 34.9, 200.0),   -- Sandy Shores trailers
        vec4(1734.2, 3290.6, 41.1, 190.0),   -- Sandy airfield
        vec4(1300.4, 4318.2, 38.2, 160.0),   -- Alamo Sea shore
        vec4(2416.6, 4993.2, 46.2, 45.0),    -- Grapeseed farm
        vec4(2950.4, 2790.2, 41.0, 300.0),   -- Davis Quartz quarry
        vec4(3434.2, 3762.6, 30.5, 80.0),    -- road to Humane Labs
        vec4(-570.4, 5345.6, 70.2, 70.0),    -- Paleto sawmill
        vec4(-447.2, 5980.4, 31.3, 135.0),   -- Paleto forest
        vec4(-740.6, 5594.2, 41.6, 90.0),    -- Chiliad cable car base
        vec4(1470.6, -1910.4, 71.0, 20.0),   -- Murrieta oil fields
    },
}

-- ── Informant (sells a rough map area of the dealer) ──
Config.Informant = {
    ped = `a_m_o_tramp_01`,
    coords = vec4(-225.4, -1696.2, 33.9, 230.0), -- under the freeway, Davis
    price = 250,
    radius = 400.0,          -- circle radius on the map (diameter 800 m)
    seconds = 300,           -- the circle stays 5 minutes
    staleChance = 15,        -- % chance the tip is old (the previous spot)
}

Config.Editable = {
    { path = 'GrowthMinutes',             label = 'Growth time (minutes)',          min = 0.5, max = 240 },
    { path = 'MaxPlantsPerPlayer',        label = 'Max plants per player',          min = 1,   max = 100 },
    { path = 'WaterDecayPerMinute',       label = 'Water loss per minute',          min = 0,   max = 100 },
    { path = 'FoodDecayPerMinute',        label = 'Fertilizer loss per minute',     min = 0,   max = 100 },
    { path = 'Yield.min',                 label = 'Harvest minimum',                min = 1,   max = 100 },
    { path = 'Yield.max',                 label = 'Harvest maximum',                min = 1,   max = 200 },
    { path = 'Selling.acceptChance',      label = 'NPC buy chance (%)',             min = 0,   max = 100 },
    { path = 'Selling.policeAlertChance', label = 'Police alert chance (%)',        min = 0,   max = 100 },
    { path = 'Selling.maxPerDeal',        label = 'Max items per deal',             min = 1,   max = 20 },
    { path = 'Overdose.threshold',        label = 'Overdose after this many doses', min = 1,   max = 20 },
    { path = 'Light.lamp',                label = 'Grow lamp light at night (%)',   min = 0,   max = 100 },
    { path = 'Light.dayStart',            label = 'Sunrise (game hour)',            min = 0,   max = 23 },
    { path = 'Light.dayEnd',              label = 'Sunset (game hour)',             min = 0,   max = 23 },
    { path = 'Genetics.breedChance',      label = 'Chance to get seeds (%)',        min = 0,   max = 100 },
    { path = 'Genetics.badBase',          label = 'Bad seed chance base (%)',       min = 0,   max = 100 },
    { path = 'Informant.price',           label = 'Informant tip price ($)',        min = 0,   max = 100000 },
    { path = 'Informant.staleChance',     label = 'Informant old tip chance (%)',   min = 0,   max = 100 },
    { path = 'BlackMarket.rotateHours',   label = 'Black market moves every (hours)', min = 1, max = 168 },
    { path = 'BlackMarket.repDiscount',   label = 'Black market rep discount (%)',  min = 0,   max = 90 },
    { path = 'Areas.classes.uptown.priceMult',   label = 'Uptown price (x)',            min = 0.1, max = 5 },
    { path = 'Areas.classes.downtown.priceMult', label = 'Downtown price (x)',          min = 0.1, max = 5 },
    { path = 'Areas.classes.downtown.snatch',    label = 'Downtown snatch chance (%)',  min = 0,   max = 100 },
    { path = 'Areas.classes.police.priceMult',   label = 'Near police price (x)',       min = 0.1, max = 5 },
    { path = 'Areas.classes.police.alwaysAlert', label = 'Near police 911 chance (%)',  min = 0,   max = 100 },
    { path = 'Saturation.perSale',        label = 'Market drop per sale (%)',       min = 0,   max = 50 },
    { path = 'Saturation.max',            label = 'Market max drop (%)',            min = 0,   max = 90 },
    { path = 'LabRisk.chance',            label = 'Lab smell report chance (%)',    min = 0,   max = 100 },
}
Config.EditableStrainFields = {
    { key = 'seedPrice',  label = 'Seed price',            min = 0,    max = 100000 },
    { key = 'basePrice',  label = 'Base sell price',       min = 0,    max = 100000 },
    { key = 'growthMult', label = 'Growth speed (x)',      min = 0.1,  max = 10 },
    { key = 'yieldMult',  label = 'Harvest size (x)',      min = 0.1,  max = 10 },
    { key = 'thirst',     label = 'Water need (x)',        min = 0.1,  max = 5 },
}
Config.EditableEffectFields = {
    { key = 'duration',  label = 'Duration (seconds)', min = 5,   max = 1800 },
    { key = 'intensity', label = 'Intensity (x)',      min = 0.1, max = 3 },
    { key = 'stress',    label = 'Stress relief',      min = 0,   max = 100 },
    { key = 'armor',     label = 'Armor given',        min = 0,   max = 100 },
    { key = 'runSpeed',  label = 'Run speed (x)',      min = 0.5, max = 1.49 },
}

-- ── Helpers shared by client and server ──

function Config.QualityFor(score)
    for _, q in ipairs(Config.Qualities) do
        if score >= q.min then return q end
    end
    return Config.Qualities[#Config.Qualities]
end

function Config.QualityByKey(key)
    for _, q in ipairs(Config.Qualities) do
        if q.key == key then return q end
    end
end

function Config.CategoryOf(strain)
    local s = Config.Strains[strain]
    return s and Config.Categories[s.category], s and s.category
end

local seedOrigins = { shop = 'Garden Supplies', black = 'Black market', bred = 'Bred from your own plant' }

-- genetics is stored in the item but never shown to the player
function Config.SeedMeta(strain, genetics, origin)
    local s = Config.Strains[strain]
    local g = genetics
    if not g then
        local range = Config.Genetics[origin or 'shop'] or Config.Genetics.shop
        g = math.random(range.min, range.max)
    end
    return {
        strain = strain,
        genetics = math.floor(g),
        origin = origin or 'shop',
        label = ('%s Seed'):format(s.label),
        description = ('%s • %s • %s'):format(Config.Categories[s.category].label, s.type, seedOrigins[origin or 'shop'] or ''),
    }
end

function Config.BadSeedChance(genetics)
    local G = Config.Genetics
    return math.max(G.badMin, G.badBase - genetics * G.badPerPoint)
end

function Config.ProductMeta(strain, quality)
    local s = Config.Strains[strain]
    local q = Config.QualityByKey(quality)
    return {
        strain = strain,
        quality = quality,
        description = ('%s • %s quality'):format(s and s.label or strain, q and q.label or quality),
    }
end

-- settings paths like 'Selling.acceptChance' or 'Strains.og_kush.seedPrice'
function Config.SetPath(path, value)
    local node = Config
    local keys = {}
    for k in path:gmatch('[^%.]+') do keys[#keys + 1] = k end
    for i = 1, #keys - 1 do
        node = node[keys[i]]
        if type(node) ~= 'table' then return false end
    end
    -- positions saved in the database come back as plain {x,y,z,w} tables
    if type(value) == 'table' and value.x and value.y and value.z then
        value = value.w and vec4(value.x, value.y, value.z, value.w) or vec3(value.x, value.y, value.z)
    end
    node[keys[#keys]] = value
    return true
end

function Config.GetPath(path)
    local node = Config
    for k in path:gmatch('[^%.]+') do
        if type(node) ~= 'table' then return nil end
        node = node[k]
    end
    return node
end
