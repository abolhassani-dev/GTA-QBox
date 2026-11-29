Config = {}

-- ─────────────────────────────────────────────────────────────
--  Mars Jobs
--  * /jobadmin – manage players' jobs, create/edit jobs and pay, tune work jobs
--  * Legal work jobs below. Players take them at City Hall, then talk to the
--    job NPC to start a shift. Everything marked (editable) can be changed in
--    game; positions can be set to "where I stand" from the panel.
-- ─────────────────────────────────────────────────────────────

-- jobs that can never be deleted from the panel (their pay can still be edited)
Config.ProtectedJobs = { unemployed = true, police = true, ambulance = true }

-- kind = 'delivery': drive to a random customer on the street and hand over the order
-- kind = 'area':     walk to random spots in an area and work there (no vehicle)
Config.WorkJobs = {
    pizza = {
        label = 'Pizza Delivery', kind = 'delivery',
        npc = vec4(-1285.30, -1387.20, 4.45, 290.0),     -- (editable: set here)
        vehicle = `faggio`,
        tier = 'medium', pay = 135, bonus = 320, tasksPerShift = 8, minSeconds = 30,  -- (editable)
        minDistance = 300.0, maxDistance = 1400.0,          -- customer distance from you
        prop = `prop_pizza_box_01`,
        action = { label = 'Handing over the pizza...', ms = 3000, dict = 'mp_common', clip = 'givetake1_a' },
        blip = { sprite = 267, color = 5 },
    },
    postal = {
        label = 'GoPostal Courier', kind = 'delivery',
        npc = vec4(-232.16, -915.15, 32.31, 340.0),
        vehicle = `boxville2`,
        tier = 'medium', pay = 170, bonus = 580, tasksPerShift = 6, minSeconds = 35,
        minDistance = 400.0, maxDistance = 2000.0,
        prop = `prop_cs_cardbox_01`,
        action = { label = 'Delivering the package...', ms = 3500, dict = 'mp_common', clip = 'givetake1_a' },
        blip = { sprite = 478, color = 46 },
    },
    electrician = {
        label = 'Electrician', kind = 'delivery',
        npc = vec4(734.00, -1083.00, 22.17, 90.0),
        vehicle = `burrito`,
        tier = 'hard', requiresLevel = 2, pay = 180, bonus = 475, tasksPerShift = 5, minSeconds = 40,
        minDistance = 300.0, maxDistance = 1800.0,
        object = `prop_elecbox_10`,                         -- spawned at the job spot instead of a customer
        action = { label = 'Repairing the power box...', ms = 9000, scenario = 'WORLD_HUMAN_WELDING' },
        blip = { sprite = 354, color = 5 },
    },
    vineyard = {
        label = 'Vineyard Picker', kind = 'area',
        npc = vec4(-1888.00, 2050.00, 140.95, 160.0),
        center = vec3(-1870.00, 2090.00, 136.00), radius = 40.0,   -- (editable: set here)
        tier = 'easy', pay = 22, bonus = 190, tasksPerShift = 15, minSeconds = 12,
        action = { label = 'Picking grapes...', ms = 5000, dict = 'amb@prop_human_bum_bin@base', clip = 'base' },
        blip = { sprite = 85, color = 27 },
    },
    miner = {
        label = 'Quarry Miner', kind = 'area',
        npc = vec4(2944.00, 2746.00, 43.40, 280.0),
        center = vec3(2955.00, 2790.00, 41.00), radius = 35.0,
        tier = 'easy', pay = 25, bonus = 150, tasksPerShift = 12, minSeconds = 14,
        action = { label = 'Mining...', ms = 7000, dict = 'melee@large_wpn@streamed_core', clip = 'ground_attack_on_spot',
                   prop = { model = `prop_tool_pickaxe`, bone = 57005, pos = vec3(0.08, -0.4, -0.1), rot = vec3(80.0, 0.0, 175.0) } },
        blip = { sprite = 618, color = 47 },
    },
    lumberjack = {
        label = 'Lumberjack', kind = 'area',
        npc = vec4(-552.38, 5348.54, 74.74, 70.0),
        center = vec3(-575.00, 5410.00, 60.00), radius = 45.0,
        tier = 'easy', pay = 25, bonus = 150, tasksPerShift = 12, minSeconds = 14,
        action = { label = 'Chopping wood...', ms = 7000, dict = 'melee@large_wpn@streamed_core', clip = 'ground_attack_on_spot',
                   prop = { model = `prop_w_me_hatchet`, bone = 57005, pos = vec3(0.1, -0.1, -0.02), rot = vec3(80.0, 0.0, 175.0) } },
        blip = { sprite = 285, color = 21 },
    },
}

Config.WorkOrder = { 'pizza', 'postal', 'electrician', 'vineyard', 'miner', 'lumberjack' }

Config.NpcModel = `s_m_m_gentransport`
Config.PayTo = 'bank'          -- 'bank' or 'cash'
Config.MaxTaskDistance = 12.0  -- server check: player must be this close to the task spot
Config.MaxSpeed = 75.0         -- m/s between two deliveries (~270 km/h); faster = teleport, no pay
Config.AreaMinGap = 8.0        -- next work spot in an area is at least this far from the last one
Config.SkipAfterSeconds = 60   -- an unreachable area spot can be skipped after this long
Config.VehicleDeposit = 250    -- taken at shift start, paid back when the vehicle comes back in one piece
Config.ReturnDistance = 40.0   -- vehicle must be this close to the job NPC to get the deposit back
Config.ReturnMinBody = 600.0   -- vehicle body health (0-1000) needed for the deposit back

-- ─────────────────────────────────────────────────────────────
-- Guilds (spec 00-7). A player belongs to the guild of his current job.
-- hired jobs: only an admin/boss gives or takes them (no switching at NPCs).
-- ─────────────────────────────────────────────────────────────
Config.Guilds = {
    { key = 'law',       label = 'Law Enforcement',       jobs = { 'police', 'bcso', 'sasp' } },
    { key = 'ems',       label = 'Emergency Services',    jobs = { 'ambulance' } },
    { key = 'auto',      label = 'Auto Guild',            jobs = { 'mechanic', 'tow', 'toolmaster' } },
    { key = 'transport', label = 'Transport & Logistics', jobs = { 'pizza', 'postal', 'taxi', 'bus', 'trucker' } },
    { key = 'food',      label = 'Food & Agriculture',    jobs = { 'vineyard' } },
    { key = 'industry',  label = 'Industry & Resources',  jobs = { 'miner', 'lumberjack', 'electrician', 'garbage' } },
    { key = 'media',     label = 'Media & Entertainment', jobs = { 'reporter' } },
}
Config.HiredJobs = { police = true, bcso = true, sasp = true, ambulance = true, mechanic = true, toolmaster = true }

-- levels per guild: xp needed, pay bonus. XP = base pay x XpPerDollar (Mars work jobs only for now)
Config.GuildLevels = {
    { xp = 0,     label = 'Trainee', bonus = 0.00 },
    { xp = 500,   label = 'Worker',  bonus = 0.05 },
    { xp = 1500,  label = 'Skilled', bonus = 0.10 },
    { xp = 4000,  label = 'Expert',  bonus = 0.15 },
    { xp = 10000, label = 'Master',  bonus = 0.20 },
}
Config.XpPerDollar = 0.1
Config.TierLabels = { easy = 'Easy', medium = 'Medium', hard = 'Hard' }

function Config.GuildOf(job)
    for _, g in ipairs(Config.Guilds) do
        for _, j in ipairs(g.jobs) do if j == job then return g end end
    end
end

function Config.LevelFor(xp)
    local idx = 1
    for i, l in ipairs(Config.GuildLevels) do if xp >= l.xp then idx = i end end
    return idx, Config.GuildLevels[idx], Config.GuildLevels[idx + 1]
end

-- fields of a work job editable in /jobadmin
Config.EditableWorkFields = {
    { key = 'pay',           label = 'Pay per task ($)',      min = 0,   max = 100000 },
    { key = 'bonus',         label = 'Shift bonus ($)',       min = 0,   max = 100000 },
    { key = 'tasksPerShift', label = 'Tasks per shift',       min = 1,   max = 100 },
    { key = 'minSeconds',    label = 'Fastest time per task (s)', min = 5, max = 600 },
    { key = 'requiresLevel', label = 'Guild level needed (1-5)', min = 1, max = 5 },
    { key = 'minDistance',   label = 'Min. delivery distance', min = 50,  max = 5000, kinds = { delivery = true } },
    { key = 'maxDistance',   label = 'Max. delivery distance', min = 100, max = 8000, kinds = { delivery = true } },
    { key = 'radius',        label = 'Work area radius',       min = 5,   max = 200,  kinds = { area = true } },
}

-- ── helpers ──
function Config.SetPath(path, value)
    local node, keys = Config, {}
    for k in path:gmatch('[^%.]+') do keys[#keys + 1] = k end
    for i = 1, #keys - 1 do
        node = node[keys[i]]
        if type(node) ~= 'table' then return false end
    end
    -- positions are stored as plain tables in the database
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
