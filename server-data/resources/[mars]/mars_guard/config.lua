GuardConfig = {}

-- 'watch'  = only report (the first two weeks)
-- 'active' = also kick for the sure cheats (S-1 .. S-5). Changed in /guard, saved.
GuardConfig.DefaultMode = 'watch'

-- movement (checked every second on the server)
GuardConfig.TeleportMeters = 150.0     -- a jump this far in one second, on foot ...
GuardConfig.TeleportStrikes = 2        -- ... this many times in a row = report
GuardConfig.FootSpeed = 15.0           -- m/s on foot (a car-like speed) ...
GuardConfig.FootSpeedStrikes = 3       -- ... this many seconds in a row = report
GuardConfig.FlySeconds = 8             -- in the air on foot, not falling, not parachuting
GuardConfig.GraceSeconds = 15          -- no movement checks after join, death, revive, jail, apartment

-- money (from qbx_core money changes)
GuardConfig.MoneyOnce = 50000          -- one single gain this big = report
GuardConfig.MoneyHour = 200000         -- gains in one hour this big = report

-- explosions
GuardConfig.ExplosionBurst = 5         -- more than this many ...
GuardConfig.ExplosionWindow = 10       -- ... in this many seconds = report (spam)

GuardConfig.HeartbeatSeconds = 30      -- the client says "I'm here" this often
GuardConfig.AlertCooldown = 30         -- same player + same thing: one admin alert per this many seconds

-- weapons nobody on this server should ever hold (admins excepted)
GuardConfig.BlockedWeapons = {
    'WEAPON_MINIGUN', 'WEAPON_RPG', 'WEAPON_RAILGUN', 'WEAPON_RAILGUNXM3', 'WEAPON_GRENADELAUNCHER',
    'WEAPON_GRENADELAUNCHER_SMOKE', 'WEAPON_HOMINGLAUNCHER', 'WEAPON_COMPACTLAUNCHER', 'WEAPON_RAYMINIGUN',
    'WEAPON_RAYPISTOL', 'WEAPON_RAYCARBINE', 'WEAPON_FIREWORK', 'WEAPON_EMPLAUNCHER', 'WEAPON_STINGER',
}

-- vehicles / props a player's PC may not create (admins excepted)
GuardConfig.BlockedModels = {
    'rhino', 'khanjali', 'lazer', 'hydra', 'strikeforce', 'starling', 'pyro', 'molotok', 'nokota', 'rogue',
    'oppressor', 'oppressor2', 'deluxo', 'scramjet', 'vigilante', 'ruiner2', 'cargoplane', 'cargoplane2', 'jet',
    'titan', 'volatol', 'bombushka', 'avenger', 'avenger2', 'kosatka', 'tug', 'apc', 'halftrack', 'chernobog',
    'thruster', 'akula', 'hunter', 'savage', 'annihilator', 'annihilator2', 'valkyrie', 'valkyrie2', 'minitank',
    'trailerlarge', 'trailersmall2', 'barrage', 'menacer', 'insurgent', 'insurgent3', 'tampa3', 'dune3', 'nightshark',
}

-- AI hook (not used yet, spec 00-9 + roadmap I-7). Every report is also written as one JSON
-- line to logs/guard-events.jsonl and sent as the server event 'mars_guard:report', so an AI
-- helper can read reports later without changing this script.
GuardConfig.AI = { enabled = false }

-- the sure cheats, by report kind
GuardConfig.Strong = {
    give_weapon = true, blocked_weapon = true, blocked_model = true, kick_from_vehicle = true,
    explosion = true, explosion_spam = true,
}

GuardConfig.Labels = {
    give_weapon = 'Gave a weapon with a cheat', blocked_weapon = 'Holding a blocked weapon',
    blocked_model = 'Spawned a blocked vehicle/object', kick_from_vehicle = 'Pulled another player out of a vehicle',
    explosion = 'Abnormal explosion', explosion_spam = 'Explosion spam', no_heartbeat = 'Guard stopped answering',
    teleport = 'Teleport', speed = 'Running at car speed', flying = 'Flying on foot',
    money_once = 'Large money gain', money_hour = 'Too much money in one hour',
}
