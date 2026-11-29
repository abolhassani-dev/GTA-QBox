TM = {}

TM.Job = 'toolmaster'
TM.Label = 'Tool Master'
-- grade levels: 0 Apprentice, 1 Worker, 2 Manager, 3 Owner
TM.Grades = {
    [0] = { name = 'Apprentice', payment = 0 },
    [1] = { name = 'Worker', payment = 0 },
    [2] = { name = 'Manager', payment = 0 },
    [3] = { name = 'Owner', payment = 0, isboss = true },
}
TM.Rank = { apprentice = 0, worker = 1, manager = 2, owner = 3 }

-- Positions: LS South Side, the yard behind the garbage depot. They are set in game the
-- first time with /tmadmin (Set all positions around me, then Move ... here).
TM.Points = {
    center    = vec3(-350.0, -1560.0, 25.0),   -- the yard (staff on duty within StaffRadius = "staffed")
    counter   = vec4(-345.0, -1555.0, 25.0, 0.0),   -- counter NPC
    dropoff   = vec3(-355.0, -1570.0, 25.0),   -- bring cars here
    bay       = vec3(-360.0, -1560.0, 25.0),   -- dismantle bay
    recycler  = vec3(-340.0, -1565.0, 25.0),   -- recycler machine
    workbench = vec3(-338.0, -1558.0, 25.0),   -- workbench
    parking   = vec4(-365.0, -1575.0, 25.0, 0.0),   -- flatbeds come out here
}
TM.StaffRadius = 120.0

TM.QueueMax = 10            -- cars waiting to be dismantled
TM.DismantleSeconds = 45
TM.RecyclerSlots = 5
TM.CraftSeconds = { repairkit = 20, advancedrepairkit = 40 }
TM.LedgerKeep = 2000        -- ledger lines kept in the database

-- what comes out of a dismantled car, by class
-- classes: compact, sedan (sedans/coupes/muscle), suv (SUV/offroad/vans/utility), sport, moto
TM.Parts = {
    compact = { car_door = 2, car_wheel = 4, car_hood = 1, car_battery = 1, catalytic_converter = 1 },
    sedan   = { car_door = 2, car_wheel = 4, car_hood = 1, car_battery = 1, catalytic_converter = 1 },
    suv     = { car_door = 4, car_wheel = 4, car_hood = 1, car_battery = 1, car_engine = 1, catalytic_converter = 1 },
    sport   = { car_door = 2, car_wheel = 4, car_hood = 1, car_battery = 1, car_engine = 1, catalytic_converter = 1 },
    moto    = { car_wheel = 2, car_battery = 1, car_engine = 1 },
}
-- GTA vehicle class -> scrap class (nil = not accepted)
TM.ClassMap = { [0] = 'compact', [1] = 'sedan', [3] = 'sedan', [4] = 'sedan', [5] = 'sedan', [2] = 'suv', [9] = 'suv',
    [11] = 'suv', [12] = 'suv', [6] = 'sport', [7] = 'sport', [22] = 'sport', [8] = 'moto' }
TM.ClassLabels = { compact = 'Compact', sedan = 'Sedan / coupe', suv = 'SUV / van', sport = 'Sports car', moto = 'Motorbike' }
-- never accepted, whatever the client says
TM.NoScrapModels = { 'police', 'police2', 'police3', 'police4', 'policeb', 'policet', 'sheriff', 'sheriff2', 'fbi', 'fbi2',
    'ambulance', 'firetruk', 'riot', 'pranger', 'lguard', 'flatbed', 'towtruck', 'towtruck2' }

-- recycler: part -> materials, seconds
TM.Recycle = {
    car_door            = { out = { metalscrap = 6, glass = 2, plastic = 1 }, seconds = 20 },
    car_wheel           = { out = { rubber = 4, steel = 2 }, seconds = 15 },
    car_hood            = { out = { metalscrap = 5, aluminum = 2 }, seconds = 15 },
    car_battery         = { out = { copper = 2, plastic = 2 }, seconds = 10 },
    car_engine          = { out = { steel = 8, aluminum = 4, copper = 2 }, seconds = 40 },
    catalytic_converter = { out = { steel = 3, platinum_dust = 1 }, seconds = 30 },
}

-- workbench: kit <- materials
TM.Craft = {
    repairkit         = { metalscrap = 8, plastic = 4, copper = 2 },
    advancedrepairkit = { steel = 15, aluminum = 8, copper = 5, rubber = 2 },
}

-- prices: buy = the yard pays players, sell = players pay the yard, cap = highest allowed price,
-- npc = what the city pays when no staff is on duty (nil = the NPC does not buy it)
-- category: car, part, mat, kit
TM.Items = {
    scrap_compact = { cat = 'car', label = 'Scrap car – compact',      buy = 300, cap = 600,  npc = 150 },
    scrap_sedan   = { cat = 'car', label = 'Scrap car – sedan / coupe', buy = 350, cap = 700,  npc = 175 },
    scrap_suv     = { cat = 'car', label = 'Scrap car – SUV / van',    buy = 450, cap = 900,  npc = 220 },
    scrap_sport   = { cat = 'car', label = 'Scrap car – sports',       buy = 500, cap = 1000, npc = 250 },
    scrap_moto    = { cat = 'car', label = 'Scrap motorbike',          buy = 200, cap = 400,  npc = 100 },

    car_door            = { cat = 'part', buy = 55,  sell = 80,  cap = 150, npc = 30 },
    car_wheel           = { cat = 'part', buy = 40,  sell = 65,  cap = 120, npc = 20 },
    car_hood            = { cat = 'part', buy = 50,  sell = 75,  cap = 140, npc = 25 },
    car_battery         = { cat = 'part', buy = 35,  sell = 60,  cap = 100, npc = 18 },
    car_engine          = { cat = 'part', buy = 150, sell = 220, cap = 400, npc = 80 },
    catalytic_converter = { cat = 'part', buy = 220, sell = 320, cap = 500, npc = 110 },

    metalscrap    = { cat = 'mat', buy = 6,   sell = 9,   cap = 20,  npc = 3 },
    steel         = { cat = 'mat', buy = 9,   sell = 14,  cap = 30,  npc = 5 },
    aluminum      = { cat = 'mat', buy = 10,  sell = 15,  cap = 30,  npc = 5 },
    copper        = { cat = 'mat', buy = 12,  sell = 18,  cap = 40,  npc = 6 },
    rubber        = { cat = 'mat', buy = 6,   sell = 9,   cap = 20,  npc = 3 },
    glass         = { cat = 'mat', buy = 5,   sell = 8,   cap = 18,  npc = 2 },
    plastic       = { cat = 'mat', buy = 5,   sell = 8,   cap = 18,  npc = 2 },
    platinum_dust = { cat = 'mat', buy = 120, sell = 180, cap = 400, npc = 60 },

    repairkit         = { cat = 'kit', sell = 250, cap = 500 },
    advancedrepairkit = { cat = 'kit', sell = 600, cap = 1200 },
    mechanic_toolbox  = { cat = 'kit', sell = 400, cap = 800 },
    angle_grinder     = { cat = 'kit', sell = 900, cap = 1500 },
}
TM.ItemOrder = { 'scrap_compact', 'scrap_sedan', 'scrap_suv', 'scrap_sport', 'scrap_moto',
    'car_door', 'car_wheel', 'car_hood', 'car_battery', 'car_engine', 'catalytic_converter',
    'metalscrap', 'steel', 'aluminum', 'copper', 'rubber', 'glass', 'plastic', 'platinum_dust',
    'repairkit', 'advancedrepairkit', 'mechanic_toolbox', 'angle_grinder' }

TM.Commission = { dismantle = 40, pickup = 60 }     -- defaults; the owner changes them in the tablet
TM.CommissionMax = 500
TM.NpcDailyCars = 5        -- per player per day when no staff is on duty (changeable in /tmadmin)

-- flatbed + pickup orders
TM.Flatbed = { model = 'flatbed', repairCost = 500, max = 2 }
TM.Orders = { everyMinutes = 10, maxOpen = 3, junkModels = { 'emperor2', 'tornado3', 'voodoo2', 'regina', 'bodhi2', 'rebel', 'ingot', 'asea', 'surfer2' } }
-- pickup spots (south LS). Admins add more with /tmadmin -> Add pickup spot here
TM.PickupSpots = {
    { label = 'Behind the 24/7 on Grove Street', coords = vec4(-48.0, -1757.0, 29.4, 50.0) },
    { label = 'Davis parking lot', coords = vec4(105.0, -1940.0, 20.8, 140.0) },
    { label = 'Rancho, next to the canal', coords = vec4(400.0, -1890.0, 25.6, 230.0) },
    { label = 'Strawberry alley', coords = vec4(165.0, -1475.0, 29.2, 140.0) },
}
