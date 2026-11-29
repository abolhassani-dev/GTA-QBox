CS = {}

-- ─────────────────────────────────────────────────────────────
-- contract rules (spec T-2)
-- ─────────────────────────────────────────────────────────────
CS.ContractFee      = 150     -- paid to the Fixer when taking a contract
CS.MaxActive        = 4       -- contracts active on the whole server at the same time
CS.CooldownMinutes  = 20      -- after a contract ends (done or failed)
CS.CancelCooldown   = 10      -- after cancelling at the Fixer
CS.ToGarageMinutes  = 45      -- from taking the contract until the car is in the garage
CS.ChopMinutes      = 20      -- in the garage, to strip all parts
CS.OfflineMinutes   = 10      -- the owner may log back in within this time
CS.MaxHackFails     = 3
CS.HackAlertChance  = 25      -- % a failed hack wakes the house owner (police alert)
CS.StolenReportMinutes = 5    -- after the car is unlocked, police get model + plate (no location)
CS.SpawnDistance    = 250.0   -- the contract car is created when the owner comes this close
CS.GarageRadius     = 10.0    -- the car counts as "in the garage" within this distance
CS.BodyDeleteMinutes = 3      -- the empty shell is removed this long after the last part

-- ─────────────────────────────────────────────────────────────
-- items (the real items are in tools/ox_items.lua)
-- ─────────────────────────────────────────────────────────────
CS.Scanner = { item = 'signal_scanner', price = 600, charges = 5 }
CS.KeyItem = 'chop_key'
CS.Tools = {
    toolbox = { item = 'mechanic_toolbox', uses = 20, label = 'Mechanic Toolbox' },
    grinder = { item = 'angle_grinder',    uses = 10, label = 'Angle Grinder' },
}

-- ─────────────────────────────────────────────────────────────
-- signal scanner (the server works out the % – the target window is never sent to the client)
-- ─────────────────────────────────────────────────────────────
CS.Signal = {
    farRange   = 80.0,  -- far part of the signal (direction): 0..60 %
    nearRange  = 6.0,   -- near part: +0..40 %
    readyAt    = 1.5,   -- metres from the right window = 100 %, "Clone key signal" shows
    decoyRange = 3.0,   -- other windows of the house give a fake peak up to decoyMax %
    decoyMax   = 70,
    noise      = 4,     -- +/- random %
    raiseAt    = 70,    -- above this the ped raises the scanner (animation)
}

-- frequency hack: rounds, needle speed (sweeps per second), green zone width (% of bar)
CS.Hack = {
    rounds = { { speed = 0.55, zone = 18 }, { speed = 0.75, zone = 15 }, { speed = 0.95, zone = 12 }, { speed = 1.2, zone = 10 } },
    minSeconds = 6,   -- the server refuses a "success" faster than this
    maxSeconds = 90,
}

-- ─────────────────────────────────────────────────────────────
-- cars: house area -> classes -> models (4-door models for sedans/SUVs = 4 doors to strip)
-- ─────────────────────────────────────────────────────────────
CS.AreaClasses = {
    downtown = { 'compact', 'compact', 'sedan' },
    normal   = { 'sedan', 'sedan', 'suv' },
    uptown   = { 'suv', 'sport', 'sport' },
}
CS.AreaLabels = { downtown = 'Downtown (cheap cars)', normal = 'Normal', uptown = 'Uptown (expensive cars)' }
CS.Models = {
    compact = { 'blista', 'issi2', 'prairie', 'brioso', 'panto' },
    sedan   = { 'asea', 'premier', 'fugitive', 'tailgater', 'intruder', 'stanier', 'washington' },
    suv     = { 'baller', 'granger', 'cavalcade', 'landstalker', 'huntley', 'rocoto' },
    sport   = { 'comet2', 'elegy2', 'feltzer2', 'carbonizzare', 'ninef', 'banshee' },
}
CS.ClassLabels = { compact = 'Compact', sedan = 'Sedan', suv = 'SUV', sport = 'Sports car' }
CS.Bonus = { compact = 700, sedan = 900, suv = 1100, sport = 1400 }   -- Fixer pays this when all parts are off
CS.StreetRep = 3                                                      -- street reputation per finished contract

-- ─────────────────────────────────────────────────────────────
-- parts: id -> item, bone (ox_target), seconds, tool, needs (part that must come off first)
-- ─────────────────────────────────────────────────────────────
CS.Parts = {
    door_0  = { item = 'car_door',  label = 'Front left door',  bone = 'door_dside_f', door = 0, seconds = 15, tool = 'toolbox' },
    door_1  = { item = 'car_door',  label = 'Front right door', bone = 'door_pside_f', door = 1, seconds = 15, tool = 'toolbox' },
    door_2  = { item = 'car_door',  label = 'Rear left door',   bone = 'door_dside_r', door = 2, seconds = 15, tool = 'toolbox' },
    door_3  = { item = 'car_door',  label = 'Rear right door',  bone = 'door_pside_r', door = 3, seconds = 15, tool = 'toolbox' },
    wheel_0 = { item = 'car_wheel', label = 'Front left wheel', bone = 'wheel_lf', wheel = 0, seconds = 12, tool = 'toolbox' },
    wheel_1 = { item = 'car_wheel', label = 'Front right wheel', bone = 'wheel_rf', wheel = 1, seconds = 12, tool = 'toolbox' },
    wheel_2 = { item = 'car_wheel', label = 'Rear left wheel',  bone = 'wheel_lr', wheel = 2, seconds = 12, tool = 'toolbox' },
    wheel_3 = { item = 'car_wheel', label = 'Rear right wheel', bone = 'wheel_rr', wheel = 3, seconds = 12, tool = 'toolbox' },
    hood    = { item = 'car_hood',  label = 'Hood',             bone = 'bonnet', door = 4, seconds = 15, tool = 'toolbox' },
    battery = { item = 'car_battery', label = 'Battery',        bone = 'engine', seconds = 10, tool = 'toolbox', needs = 'hood' },
    catalytic = { item = 'catalytic_converter', label = 'Catalytic converter', bone = 'chassis', seconds = 25, tool = 'grinder', loud = true },
}
CS.ClassParts = {
    compact = { 'door_0', 'door_1', 'wheel_0', 'wheel_1', 'wheel_2', 'wheel_3', 'hood', 'battery', 'catalytic' },
    sedan   = { 'door_0', 'door_1', 'door_2', 'door_3', 'wheel_0', 'wheel_1', 'wheel_2', 'wheel_3', 'hood', 'battery', 'catalytic' },
    suv     = { 'door_0', 'door_1', 'door_2', 'door_3', 'wheel_0', 'wheel_1', 'wheel_2', 'wheel_3', 'hood', 'battery', 'catalytic' },
    sport   = { 'door_0', 'door_1', 'wheel_0', 'wheel_1', 'wheel_2', 'wheel_3', 'hood', 'battery', 'catalytic' },
}
CS.PartHeat = { 2, 4 }        -- random heat per part
CS.UnlockHeat = 5
CS.GrinderAlertChance = 20    -- % (mars_heat makes it higher with high heat)

-- smuggler: buys parts when Tool Master is closed (about half of the yard price)
CS.Smuggler = {
    car_door = 30, car_wheel = 20, car_hood = 25, car_battery = 18, car_engine = 80, catalytic_converter = 110,
}

-- ─────────────────────────────────────────────────────────────
-- places. These are only first defaults: set the real ones in game with /chopadmin.
-- Once saved in game, the database copy is used.
-- ─────────────────────────────────────────────────────────────
CS.Default = {
    fixer    = { x = 717.0, y = -1060.0, z = 22.2, w = 90.0 },
    smuggler = { x = 720.0, y = -1064.0, z = 22.2, w = 90.0 },
    houses = {
        { label = 'Grove Street house', address = 'Davis, Grove Street', area = 'downtown',
          windows = { { x = -11.0, y = -1440.0, z = 31.1 }, { x = -17.0, y = -1437.0, z = 31.1 }, { x = -19.0, y = -1443.0, z = 31.1 } },
          parking = { { x = -24.0, y = -1438.0, z = 30.6, w = 180.0 } } },
        { label = 'Rockford Hills villa', address = 'Rockford Hills, Portola Dr', area = 'uptown',
          windows = { { x = -812.0, y = 177.0, z = 72.2 }, { x = -818.0, y = 182.0, z = 72.2 }, { x = -823.0, y = 175.0, z = 72.2 } },
          parking = { { x = -811.0, y = 187.0, z = 72.4, w = 110.0 } } },
    },
    garages = {
        { label = 'Old hangar, LSIA', x = -1146.0, y = -2003.0, z = 13.2, w = 0.0 },
        { label = 'Docks warehouse', x = 1190.0, y = -3110.0, z = 5.9, w = 0.0 },
    },
}

CS.FixerModel = 'g_m_m_armboss_01'
CS.SmugglerModel = 's_m_y_dealer_01'
CS.ScannerProp = 'w_am_digiscanner'
