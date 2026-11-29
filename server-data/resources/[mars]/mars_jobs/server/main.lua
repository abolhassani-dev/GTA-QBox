local overrides, defaults = {}, {}     -- work job settings edited in game
local customJobs = {}                  -- [name] = job table saved from the panel
local builtinJobs = {}                 -- job names that existed before Mars added any
local shifts = {}                      -- [source] = active work shift

-- ─────────────────────────────────────────────────────────────
-- helpers
-- ─────────────────────────────────────────────────────────────

local function notify(src, msg, kind)
    TriggerClientEvent('ox_lib:notify', src, { title = 'Jobs', description = msg, type = kind or 'inform' })
end

local function isAdmin(src) return IsPlayerAceAllowed(src, 'admin') end
local function getPlayer(src) return exports.qbx_core:GetPlayer(src) end
local function pedCoords(src) return GetEntityCoords(GetPlayerPed(src)) end

local function dist2d(a, b) return #(vec2(a.x, a.y) - vec2(b.x, b.y)) end

local function toPlain(v)
    local t = type(v)
    if t == 'vector4' then return { x = v.x, y = v.y, z = v.z, w = v.w } end
    if t == 'vector3' then return { x = v.x, y = v.y, z = v.z } end
    return v
end

-- grades use integer keys; JSON needs string keys and back
local function gradesToJson(job)
    local copy = {}
    for k, v in pairs(job) do copy[k] = v end
    copy.grades = {}
    for g, data in pairs(job.grades or {}) do copy.grades[tostring(g)] = data end
    return json.encode(copy)
end

local function jobFromJson(text)
    local job = json.decode(text)
    if not job then return end
    local grades = {}
    for g, data in pairs(job.grades or {}) do grades[tonumber(g)] = data end
    job.grades = grades
    return job
end

local function applyOverride(path, value)
    if defaults[path] == nil then defaults[path] = Config.GetPath(path) end
    if Config.SetPath(path, value) then
        overrides[path] = Config.GetPath(path)
        return true
    end
end

-- ─────────────────────────────────────────────────────────────
-- startup: database, work jobs in qbx_core, custom jobs
-- ─────────────────────────────────────────────────────────────

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `mars_jobs_custom` (
        `name` VARCHAR(50) NOT NULL, `data` LONGTEXT NOT NULL, PRIMARY KEY (`name`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `mars_jobs_settings` (
        `path` VARCHAR(100) NOT NULL, `value` VARCHAR(255) NOT NULL, PRIMARY KEY (`path`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])

    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `mars_guild_xp` (
        `citizenid` VARCHAR(50) NOT NULL, `guild` VARCHAR(30) NOT NULL, `xp` FLOAT NOT NULL DEFAULT 0,
        PRIMARY KEY (`citizenid`, `guild`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])
    -- guilds (00-7): new pay numbers per difficulty replace pay edited before, once
    if not MySQL.scalar.await("SELECT 1 FROM mars_jobs_settings WHERE path = '_migration_guilds_v1'") then
        MySQL.query.await("DELETE FROM mars_jobs_settings WHERE path LIKE 'WorkJobs.%.pay' OR path LIKE 'WorkJobs.%.bonus' OR path LIKE 'WorkJobs.%.tasksPerShift'")
        MySQL.query.await("REPLACE INTO mars_jobs_settings (path, value) VALUES ('_migration_guilds_v1', 'true')")
    end

    for _, r in ipairs(MySQL.query.await('SELECT * FROM mars_jobs_settings') or {}) do
        local v = json.decode(r.value)
        if v ~= nil and r.path:sub(1, 1) ~= '_' then applyOverride(r.path, v) end
    end

    for name in pairs(exports.qbx_core:GetJobs()) do builtinJobs[name] = true end

    -- work jobs must exist in qbx_core (vineyard already does; keep its grades)
    local newJobs = {}
    for key, w in pairs(Config.WorkJobs) do
        if not exports.qbx_core:GetJob(key) then
            newJobs[key] = { label = w.label, defaultDuty = true, offDutyPay = false, grades = { [0] = { name = 'Worker', payment = 0 } } }  -- paid per task only
        end
    end
    if next(newJobs) then exports.qbx_core:CreateJobs(newJobs) end

    -- jobs created or edited in /jobadmin
    for _, r in ipairs(MySQL.query.await('SELECT * FROM mars_jobs_custom') or {}) do
        local job = jobFromJson(r.data)
        if job then
            customJobs[r.name] = job
            local ok, err = exports.qbx_core:CreateJob(r.name, job)
            if not ok then print(('^1[mars_jobs] could not load job %s: %s^0'):format(r.name, err)) end
        end
    end
    print(('[mars_jobs] %d work jobs, %d custom/edited jobs'):format(#Config.WorkOrder, (function() local n = 0 for _ in pairs(customJobs) do n = n + 1 end return n end)()))
end)

lib.callback.register('mars_jobs:server:getSettings', function()
    local plain = {}
    for path, v in pairs(overrides) do plain[path] = toPlain(v) end
    return plain
end)

-- ─────────────────────────────────────────────────────────────
-- guilds: xp per character and guild
-- ─────────────────────────────────────────────────────────────

local guildXp = {}   -- [citizenid] = { [guild] = xp }

local function citizen(src) local p = getPlayer(src) return p and p.PlayerData.citizenid end

local function getXp(cid, guild)
    if not cid or not guild then return 0 end
    guildXp[cid] = guildXp[cid] or {}
    if guildXp[cid][guild] == nil then
        guildXp[cid][guild] = MySQL.scalar.await('SELECT xp FROM mars_guild_xp WHERE citizenid = ? AND guild = ?', { cid, guild }) or 0
    end
    return guildXp[cid][guild]
end

local function setXp(cid, guild, xp)
    guildXp[cid] = guildXp[cid] or {}
    guildXp[cid][guild] = math.max(0, math.floor(xp * 10 + 0.5) / 10)
    MySQL.query('REPLACE INTO mars_guild_xp (citizenid, guild, xp) VALUES (?, ?, ?)', { cid, guild, guildXp[cid][guild] })
end

local function addXp(src, guild, xp)
    local cid = citizen(src)
    if not cid or not guild or xp <= 0 then return end
    local before = getXp(cid, guild)
    setXp(cid, guild, before + xp)
    local oldIdx = Config.LevelFor(before)
    local newIdx, level = Config.LevelFor(before + xp)
    if newIdx > oldIdx then
        local g
        for _, x in ipairs(Config.Guilds) do if x.key == guild then g = x end end
        notify(src, ('Level up! You are now Lv %d · %s in %s (+%d%% pay).'):format(newIdx, level.label, g and g.label or guild, math.floor(level.bonus * 100 + 0.5)), 'success')
    end
end

local function levelOf(src, guild)
    local idx, level = Config.LevelFor(getXp(citizen(src), guild))
    return idx, level
end

-- ─────────────────────────────────────────────────────────────
-- work shifts (all checks on the server: spots, speed, time, job)
-- ─────────────────────────────────────────────────────────────
-- shifts[src] = { key, done, lastAt, lastPos, spot, spotAt, deposit, veh, freshVeh, complete }

local function payTo(src, amount, reason)
    local p = getPlayer(src)
    if p and amount > 0 then p.Functions.AddMoney(Config.PayTo, amount, reason) end
end

local function deleteVehicle(s)
    if s and s.veh and DoesEntityExist(s.veh) then DeleteEntity(s.veh) end
    if s then s.veh = nil end
end

-- the deposit comes back only for a vehicle that is near the NPC and not wrecked
local function vehicleBack(s)
    local w = Config.WorkJobs[s.key]
    if not s.veh or not DoesEntityExist(s.veh) then return false end
    if dist2d(GetEntityCoords(s.veh), w.npc) > Config.ReturnDistance then return false end
    return GetVehicleBodyHealth(s.veh) >= Config.ReturnMinBody
end

-- close a shift: reason 'stop' (player), 'restart' (server), 'drop' (left the game)
local function closeShift(src, reason)
    local s = shifts[src]
    if not s then return end
    shifts[src] = nil
    local w = Config.WorkJobs[s.key]
    local msgs = {}
    if reason == 'restart' then
        -- not the player's fault: fair share of the bonus and the deposit back
        if not s.complete and s.done > 0 then
            local share = math.floor(w.bonus * s.done / w.tasksPerShift)
            payTo(src, share, 'mars-job-restart-bonus')
        end
        if s.deposit then payTo(src, Config.VehicleDeposit, 'mars-job-deposit') end
    elseif reason == 'stop' and s.deposit then
        if vehicleBack(s) then
            payTo(src, Config.VehicleDeposit, 'mars-job-deposit')
            msgs[#msgs + 1] = ('Vehicle returned: $%d deposit back.'):format(Config.VehicleDeposit)
        else
            msgs[#msgs + 1] = 'The vehicle is not here or is wrecked: deposit lost.'
        end
    end
    deleteVehicle(s)
    return s, table.concat(msgs, ' ')
end

-- area jobs: the server picks the next spot (inside the area, away from the last one)
local function nextAreaSpot(w, last)
    for _ = 1, 30 do
        local angle, r = math.random() * math.pi * 2, math.sqrt(math.random()) * w.radius
        local p = vec3(w.center.x + math.cos(angle) * r, w.center.y + math.sin(angle) * r, w.center.z)
        if not last or dist2d(p, last) >= Config.AreaMinGap then return p end
    end
    return vec3(w.center.x, w.center.y, w.center.z)
end

local function newTask(s)
    local w = Config.WorkJobs[s.key]
    s.spotAt = os.time()
    if w.kind == 'area' then
        s.spot = nextAreaSpot(w, s.spot)
        return s.spot
    end
    s.spot = nil -- delivery: the client proposes a street spot, the server checks it
end

lib.callback.register('mars_jobs:server:startShift', function(src, key, confirmJoin)
    local w = Config.WorkJobs[key]
    local player = getPlayer(src)
    if not w or not player then return false, 'Unknown job.' end
    if dist2d(pedCoords(src), w.npc) > 15.0 then return false, 'You are too far away.' end

    -- an old finished shift waiting for the vehicle: close it first
    local old = shifts[src]
    if old then
        if not old.complete then return false, 'You are already working. End your shift first.' end
        local _, msg = closeShift(src, 'stop')
        if msg ~= '' then notify(src, msg) end
    end

    local guild = Config.GuildOf(key)
    local idx, level = levelOf(src, guild.key)
    if w.requiresLevel and idx < w.requiresLevel then
        local need = Config.GuildLevels[w.requiresLevel]
        return false, ('Requires Lv %d (%s) in %s. You are Lv %d · %s.'):format(w.requiresLevel, need.label, guild.label, idx, level.label)
    end

    local current = player.PlayerData.job.name
    if current ~= key then
        if Config.HiredJobs[current] then
            return false, ('You work as %s. Ask your boss to release you first.'):format(player.PlayerData.job.label)
        end
        local currentGuild = Config.GuildOf(current)
        if not (currentGuild and currentGuild.key == guild.key) and not confirmJoin then
            return 'confirm', ('Join %s as %s?'):format(guild.label, w.label)
        end
        player.Functions.SetJob(key, 0)
    end

    local s = { key = key, done = 0, lastAt = os.time(), lastPos = pedCoords(src) }
    if w.vehicle then
        if not player.Functions.RemoveMoney('bank', Config.VehicleDeposit, 'mars-job-deposit') then
            return false, ('You need $%d in the bank for the vehicle deposit.'):format(Config.VehicleDeposit)
        end
        s.deposit, s.freshVeh = true, true
    end
    shifts[src] = s
    local spot = newTask(s)
    local pay = math.floor(w.pay * (1 + level.bonus))
    return true, ('Shift started: %d tasks, $%d each, $%d bonus at the end (Lv %d · %s).%s'):format(
        w.tasksPerShift, pay, math.floor(w.bonus * (1 + level.bonus)), idx, level.label,
        s.deposit and (' $%d vehicle deposit taken from your bank.'):format(Config.VehicleDeposit) or ''), spot
end)

-- the work vehicle is known to the server (so it can be removed and checked later)
lib.callback.register('mars_jobs:server:registerVehicle', function(src, netId)
    local s = shifts[src]
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not s or not s.freshVeh or veh == 0 then return false end
    s.freshVeh = false
    deleteVehicle(s)
    s.veh = veh
    Entity(veh).state:set('marsWork', true, true)   -- the scrapyard won't take work vehicles
    pcall(function() exports.qbx_vehiclekeys:GiveKeys(src, veh) end)
    return true
end)

-- a new vehicle costs a new deposit (the old one is lost)
lib.callback.register('mars_jobs:server:replaceVehicle', function(src)
    local s = shifts[src]
    local player = getPlayer(src)
    if not s or s.complete or not s.deposit then return false, 'You have no work vehicle.' end
    if dist2d(pedCoords(src), Config.WorkJobs[s.key].npc) > 15.0 then return false, 'Go to the job NPC.' end
    if not player.Functions.RemoveMoney('bank', Config.VehicleDeposit, 'mars-job-deposit') then
        return false, ('You need $%d in the bank for a new deposit.'):format(Config.VehicleDeposit)
    end
    deleteVehicle(s)
    s.freshVeh = true
    return true, ('New vehicle on the road. New $%d deposit taken.'):format(Config.VehicleDeposit)
end)

-- delivery jobs: the client found a street spot; the server checks the distance and remembers it
lib.callback.register('mars_jobs:server:proposeSpot', function(src, spot)
    local s = shifts[src]
    if not s or s.complete or type(spot) ~= 'vector3' then return false end
    local w = Config.WorkJobs[s.key]
    if w.kind ~= 'delivery' then return false end
    local d = dist2d(spot, s.lastPos)
    if d < w.minDistance * 0.5 or d > w.maxDistance * 1.5 then return false end
    s.spot, s.spotAt = spot, os.time()
    return true
end)

-- area jobs: an unreachable spot can be skipped (no pay) after a while
lib.callback.register('mars_jobs:server:skipSpot', function(src)
    local s = shifts[src]
    if not s or s.complete or Config.WorkJobs[s.key].kind ~= 'area' then return false end
    if os.time() - (s.spotAt or 0) < Config.SkipAfterSeconds then
        return false, ('You can skip after %d seconds.'):format(Config.SkipAfterSeconds)
    end
    return true, 'New spot marked.', newTask(s)
end)

lib.callback.register('mars_jobs:server:stopShift', function(src)
    if not shifts[src] then return false, 'You are not working.' end
    local s, msg = closeShift(src, 'stop')
    return true, ('Shift ended. Tasks done: %d. %s'):format(s.done, msg)
end)

lib.callback.register('mars_jobs:server:completeTask', function(src, key)
    local s = shifts[src]
    local w = Config.WorkJobs[key]
    local player = getPlayer(src)
    if not s or s.complete or s.key ~= key or not w or not player then return false, 'You are not working.' end
    if player.PlayerData.job.name ~= key then
        closeShift(src, 'stop')
        return false, 'You changed your job. The shift is over.'
    end
    if not s.spot then return false, 'No task right now.' end

    local now = os.time()
    local here = pedCoords(src)
    if dist2d(here, s.spot) > Config.MaxTaskDistance then return false, 'You are too far from the job spot.' end
    if now - s.lastAt < (w.minSeconds or 20) then return false, 'Too fast... take your time.' end
    if w.kind == 'delivery' and dist2d(here, s.lastPos) / math.max(1, now - s.lastAt) > Config.MaxSpeed then
        return false, 'That was impossibly fast.'
    end

    s.done = s.done + 1
    s.lastAt, s.lastPos = now, here
    local guild = Config.GuildOf(key)
    local _, level = levelOf(src, guild.key)
    local base = w.pay
    local finished = s.done >= w.tasksPerShift
    if finished then base = base + w.bonus end
    local pay = math.floor(base * (1 + level.bonus))
    payTo(src, pay, ('mars-job-%s'):format(key))
    addXp(src, guild.key, base * Config.XpPerDollar)

    if finished then
        s.complete, s.spot = true, nil
        return true, ('Shift complete! +$%d to your bank including the bonus.%s'):format(pay,
            s.deposit and ' Bring the vehicle back to the NPC for your deposit.' or ''), true
    end
    local spot = newTask(s)
    return true, ('+$%d to your bank (%d/%d)'):format(pay, s.done, w.tasksPerShift), false, spot
end)

-- /guild and job info
lib.callback.register('mars_jobs:server:guildInfo', function(src)
    local player = getPlayer(src)
    if not player then return end
    local job = player.PlayerData.job
    local g = Config.GuildOf(job.name)
    local data = { job = job.name, jobLabel = job.label, hired = Config.HiredJobs[job.name] == true, inShift = shifts[src] ~= nil }
    if g then
        local xp = getXp(citizen(src), g.key)
        local idx, level, nextLevel = Config.LevelFor(xp)
        data.guild = { key = g.key, label = g.label, xp = math.floor(xp), level = idx, levelLabel = level.label,
            bonus = level.bonus, nextXp = nextLevel and nextLevel.xp, nextLabel = nextLevel and nextLevel.label }
        data.jobs = {}
        for _, name in ipairs(g.jobs) do
            local w = Config.WorkJobs[name]
            local qj = exports.qbx_core:GetJob(name)
            data.jobs[#data.jobs + 1] = {
                name = name, label = w and w.label or (qj and qj.label) or name, mars = w ~= nil,
                hired = Config.HiredJobs[name] == true, tier = w and w.tier,
                requires = w and w.requiresLevel, locked = w and w.requiresLevel and idx < w.requiresLevel or false,
                pay = w and math.floor(w.pay * (1 + level.bonus)), npc = w and { x = w.npc.x, y = w.npc.y },
            }
        end
    end
    data.guilds = {}
    for _, x in ipairs(Config.Guilds) do data.guilds[#data.guilds + 1] = x.label end
    return data
end)

-- switch to another job of the same guild (for jobs without a Mars NPC: taxi, trucker, garbage...)
lib.callback.register('mars_jobs:server:guildSwitch', function(src, name)
    local player = getPlayer(src)
    if not player then return false end
    local current = player.PlayerData.job.name
    local g, target = Config.GuildOf(current), Config.GuildOf(name)
    if Config.HiredJobs[current] or Config.HiredJobs[name] then return false, 'Hired jobs are given by a boss or an admin.' end
    if not g or not target or g.key ~= target.key then return false, 'That job is in another guild. Join it at its NPC or City Hall.' end
    if shifts[src] then return false, 'End your shift first.' end
    local w = Config.WorkJobs[name]
    if w and w.requiresLevel then
        local idx = levelOf(src, g.key)
        if idx < w.requiresLevel then return false, ('Requires Lv %d in %s.'):format(w.requiresLevel, g.label) end
    end
    if not exports.qbx_core:GetJob(name) then return false, 'This job is not installed.' end
    player.Functions.SetJob(name, 0)
    return true, ('You now work as %s.'):format(w and w.label or exports.qbx_core:GetJob(name).label)
end)

AddEventHandler('playerDropped', function()
    closeShift(source, 'drop')
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(shifts) do closeShift(src, 'restart') end
end)

-- ─────────────────────────────────────────────────────────────
-- admin panel
-- ─────────────────────────────────────────────────────────────

local function charName(player)
    local c = player.PlayerData.charinfo or {}
    return ('%s %s'):format(c.firstname or '?', c.lastname or '')
end

lib.callback.register('mars_jobs:admin:players', function(src)
    if not isAdmin(src) then return end
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local p = getPlayer(tonumber(id))
        if p then
            local j = p.PlayerData.job
            list[#list + 1] = {
                id = tonumber(id), name = GetPlayerName(id), char = charName(p), citizenid = p.PlayerData.citizenid,
                job = j.name, jobLabel = j.label, grade = j.grade and j.grade.level or 0,
                gradeName = j.grade and j.grade.name or '', onduty = j.onduty,
            }
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end)

lib.callback.register('mars_jobs:admin:jobs', function(src)
    if not isAdmin(src) then return end
    -- who is online in each job right now
    local online = {}
    for _, id in ipairs(GetPlayers()) do
        local p = getPlayer(tonumber(id))
        if p then
            local j = p.PlayerData.job
            online[j.name] = online[j.name] or { count = 0, duty = 0, names = {} }
            local o = online[j.name]
            o.count = o.count + 1
            if j.onduty then o.duty = o.duty + 1 end
            o.names[#o.names + 1] = ('[%s] %s – %s%s'):format(id, charName(p), j.grade and j.grade.name or '', j.onduty and ' (on duty)' or '')
        end
    end

    local out = {}
    for name, job in pairs(exports.qbx_core:GetJobs()) do
        local grades = {}
        for g, data in pairs(job.grades or {}) do
            grades[#grades + 1] = { level = g, name = data.name, payment = data.payment or 0, isboss = data.isboss == true }
        end
        table.sort(grades, function(a, b) return a.level < b.level end)
        out[#out + 1] = {
            name = name, label = job.label, type = job.type, grades = grades,
            custom = customJobs[name] ~= nil, builtin = builtinJobs[name] == true,
            protected = Config.ProtectedJobs[name] == true, work = Config.WorkJobs[name] ~= nil,
            online = online[name] or { count = 0, duty = 0, names = {} },
        }
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end)

lib.callback.register('mars_jobs:admin:setJob', function(src, target, job, grade)
    if not isAdmin(src) then return false, 'No permission.' end
    target, grade = tonumber(target), tonumber(grade) or 0
    if not target or not getPlayer(target) then return false, 'Player not online.' end
    local ok, err = exports.qbx_core:SetJob(target, job, grade)
    if not ok then return false, ('Failed: %s'):format(err or 'unknown error') end
    notify(target, ('Your job is now %s (grade %d).'):format(job, grade), 'success')
    return true, 'Job set.'
end)

lib.callback.register('mars_jobs:admin:setDuty', function(src, target, onduty)
    if not isAdmin(src) then return false, 'No permission.' end
    target = tonumber(target)
    if not target or not getPlayer(target) then return false, 'Player not online.' end
    exports.qbx_core:SetJobDuty(target, onduty == true)
    return true, onduty and 'Now on duty.' or 'Now off duty.'
end)

local function validName(name)
    return type(name) == 'string' and name:match('^[a-z][a-z0-9_]*$') and #name <= 40
end

-- create or replace a whole job definition (label, type, grades)
lib.callback.register('mars_jobs:admin:saveJob', function(src, name, job)
    if not isAdmin(src) then return false, 'No permission.' end
    if not validName(name) then return false, 'Job id must be lowercase letters, numbers or _.' end
    if type(job) ~= 'table' or type(job.label) ~= 'string' or job.label == '' then return false, 'Invalid job.' end

    local grades = {}
    for g, data in pairs(job.grades or {}) do
        local level = tonumber(g)
        if level and type(data) == 'table' and type(data.name) == 'string' then
            grades[level] = { name = data.name, payment = math.max(0, math.floor(tonumber(data.payment) or 0)),
                              isboss = data.isboss == true or nil, bankAuth = data.isboss == true or nil }
        end
    end
    if not grades[0] then return false, 'A job needs grade 0.' end

    local existing = exports.qbx_core:GetJob(name)
    local def = {
        label = job.label,
        type = (job.type ~= '' and job.type) or nil,
        defaultDuty = not existing or existing.defaultDuty ~= false,
        offDutyPay = existing and existing.offDutyPay == true or false,
        grades = grades,
    }
    local ok, err = exports.qbx_core:CreateJob(name, def)
    if not ok then return false, err end
    customJobs[name] = def
    MySQL.query('REPLACE INTO mars_jobs_custom (name, data) VALUES (?, ?)', { name, gradesToJson(def) })
    print(('[mars_jobs] %s saved job %s'):format(GetPlayerName(src), name))
    return true, ('Job %s saved.'):format(def.label)
end)

lib.callback.register('mars_jobs:admin:deleteJob', function(src, name)
    if not isAdmin(src) then return false, 'No permission.' end
    if Config.ProtectedJobs[name] or Config.WorkJobs[name] then return false, 'This job cannot be deleted.' end
    MySQL.query('DELETE FROM mars_jobs_custom WHERE name = ?', { name })
    customJobs[name] = nil
    if builtinJobs[name] then
        return true, 'Your changes to this job were removed. They disappear after the next restart.'
    end
    exports.qbx_core:RemoveJob(name)
    return true, 'Job deleted.'
end)

local function setWork(path, value)
    applyOverride(path, value)
    MySQL.query('REPLACE INTO mars_jobs_settings (path, value) VALUES (?, ?)', { path, json.encode(toPlain(value)) })
    TriggerClientEvent('mars_jobs:client:setting', -1, path, toPlain(Config.GetPath(path)))
end

lib.callback.register('mars_jobs:admin:setWork', function(src, key, field, value)
    if not isAdmin(src) then return false, 'No permission.' end
    local w = Config.WorkJobs[key]
    if not w then return false, 'Unknown work job.' end
    for _, f in ipairs(Config.EditableWorkFields) do
        if f.key == field and (not f.kinds or f.kinds[w.kind]) then
            value = tonumber(value)
            if not value then return false, 'Enter a number.' end
            value = math.min(f.max, math.max(f.min, value))
            setWork(('WorkJobs.%s.%s'):format(key, field), value)
            return true, ('%s = %s'):format(f.label, value)
        end
    end
    return false, 'This setting cannot be edited.'
end)

-- set the NPC or the work area to the admin's own position
lib.callback.register('mars_jobs:admin:setHere', function(src, key, what)
    if not isAdmin(src) then return false, 'No permission.' end
    local w = Config.WorkJobs[key]
    if not w then return false, 'Unknown work job.' end
    local c = pedCoords(src)
    if what == 'npc' then
        setWork(('WorkJobs.%s.npc'):format(key), vec4(c.x, c.y, c.z - 1.0, GetEntityHeading(GetPlayerPed(src))))
    elseif what == 'center' and w.kind == 'area' then
        setWork(('WorkJobs.%s.center'):format(key), vec3(c.x, c.y, c.z))
    else
        return false, 'Invalid option.'
    end
    return true, 'Position saved. The NPC/area moves for everyone now.'
end)

lib.callback.register('mars_jobs:admin:setGuildXp', function(src, target, guild, xp)
    if not isAdmin(src) then return false, 'No permission.' end
    local cid = citizen(tonumber(target))
    xp = tonumber(xp)
    local ok = false
    for _, g in ipairs(Config.Guilds) do if g.key == guild then ok = true end end
    if not cid or not ok or not xp then return false, 'Invalid.' end
    setXp(cid, guild, xp)
    local idx, level = Config.LevelFor(xp)
    return true, ('%s: %d XP (Lv %d · %s).'):format(guild, math.floor(xp), idx, level.label)
end)

lib.addCommand('jobadmin', { help = 'Job admin panel', restricted = 'group.admin' }, function(src)
    TriggerClientEvent('mars_jobs:client:openAdmin', src)
end)
