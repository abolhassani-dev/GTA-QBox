-- Mars Guard (server). Spec: docs/specs/00-9-anticheat.md
-- Sure cheats (S-1..S-5) are blocked always and kicked in 'active' mode.
-- Suspicious things (teleport, speed, flying, money) are only reported.

local mode = GuardConfig.DefaultMode
local state = {}         -- [src] = { pos, tp, speed, graceUntil, bucket, dead, jail, lastHb, joined, moneyHour = { t, sum } }
local lastAlert = {}     -- [src..kind] = os.time()
local explosions = {}    -- [src] = { times }
local seenEvents = {}    -- which game events this server build actually sends (spec 00-9 b-5)
local blockedWeapons, blockedModels = {}, {}

for _, w in ipairs(GuardConfig.BlockedWeapons) do blockedWeapons[GetHashKey(w)] = w end
for _, m in ipairs(GuardConfig.BlockedModels) do blockedModels[GetHashKey(m)] = m end

local function isAdmin(src) return IsPlayerAceAllowed(src, 'admin') end
local function getPlayer(src) return exports.qbx_core:GetPlayer(src) end

local function license(src)
    for _, id in ipairs(GetPlayerIdentifiers(src)) do if id:find('^license:') then return id end end
    return GetPlayerIdentifiers(src)[1] or ('src:' .. src)
end

local function charName(src)
    local p = getPlayer(src)
    local c = p and p.PlayerData.charinfo
    return c and (c.firstname .. ' ' .. c.lastname) or '?'
end

local function logsDir()
    local base = GetResourcePath(GetCurrentResourceName()):gsub('\\', '/')
    return (base:match('^(.*)/server%-data/') or base) .. '/logs/'
end

local function writeFile(name, line)
    if type(io) ~= 'table' then return end
    local f = io.open(logsDir() .. name, 'a')
    if f then f:write(line, '\n'); f:close() end
end

-- ─────────────────────────────────────────────────────────────
-- reports
-- ─────────────────────────────────────────────────────────────

local function report(src, kind, details)
    src = tonumber(src)
    if not src or not GetPlayerName(src) then return end
    local strong = GuardConfig.Strong[kind] == true
    local ped = GetPlayerPed(src)
    local c = ped ~= 0 and GetEntityCoords(ped) or vec3(0, 0, 0)
    local record = {
        time = os.time(), kind = kind, label = GuardConfig.Labels[kind] or kind, strong = strong, mode = mode,
        src = src, name = GetPlayerName(src), char = charName(src), license = license(src),
        details = details or {}, coords = { x = math.floor(c.x), y = math.floor(c.y), z = math.floor(c.z) },
    }

    MySQL.insert('INSERT INTO mars_guard_reports (time, license, name, charname, kind, strong, details, x, y, z) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { record.time, record.license, record.name, record.char, kind, strong and 1 or 0, json.encode(record.details), record.coords.x, record.coords.y, record.coords.z },
        function(id) record.id = id end)

    local text = ('%s (id %d, %s): %s %s'):format(record.name, src, record.char, record.label, json.encode(record.details))
    writeFile('guard-' .. os.date('%Y-%m-%d') .. '.log', os.date('%H:%M:%S ') .. (strong and '[SURE] ' or '[SUSPECT] ') .. text)
    -- AI-ready: one JSON object per line (not used yet, GuardConfig.AI)
    writeFile('guard-events.jsonl', json.encode(record))
    TriggerEvent('mars_guard:report', record)
    print(('^1[mars_guard] %s^0'):format(text))

    -- live alert to online admins (not more than once per AlertCooldown per player+kind)
    local key = src .. kind
    if not lastAlert[key] or os.time() - lastAlert[key] >= GuardConfig.AlertCooldown then
        lastAlert[key] = os.time()
        for _, id in ipairs(GetPlayers()) do
            local pid = tonumber(id)
            if isAdmin(pid) then
                TriggerClientEvent('chat:addMessage', pid, { color = { 255, 70, 70 }, args = { '[Guard]', text } })
            end
        end
    end

    if strong and mode == 'active' then
        writeFile('guard-' .. os.date('%Y-%m-%d') .. '.log', os.date('%H:%M:%S ') .. ('KICKED %s (id %d)'):format(record.name, src))
        DropPlayer(src, ('Mars Guard: %s. If this is a mistake, contact an admin.'):format(record.label))
    end
end

exports('Report', report)
-- other Mars scripts call this right before they move a player far away on purpose
exports('AllowTeleport', function(src, seconds)
    local s = state[tonumber(src)]
    if s then s.graceUntil = os.time() + (seconds or 10) end
end)
exports('GetReports', function(since, limit)
    return MySQL.query.await('SELECT * FROM mars_guard_reports WHERE time >= ? ORDER BY time DESC LIMIT ?', { since or 0, limit or 100 }) or {}
end)
exports('GetMode', function() return mode end)

-- ─────────────────────────────────────────────────────────────
-- database
-- ─────────────────────────────────────────────────────────────

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `mars_guard_reports` (
        `id` INT NOT NULL AUTO_INCREMENT, `time` INT NOT NULL, `license` VARCHAR(80) NOT NULL, `name` VARCHAR(100) NULL,
        `charname` VARCHAR(100) NULL, `kind` VARCHAR(40) NOT NULL, `strong` TINYINT NOT NULL DEFAULT 0, `details` LONGTEXT NULL,
        `x` INT NULL, `y` INT NULL, `z` INT NULL, `false_alarm` VARCHAR(100) NULL,
        PRIMARY KEY (`id`), KEY `time` (`time`), KEY `license` (`license`))]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `mars_guard_settings` (
        `name` VARCHAR(40) NOT NULL PRIMARY KEY, `value` VARCHAR(100) NOT NULL)]])
    local saved = MySQL.scalar.await("SELECT value FROM mars_guard_settings WHERE name = 'mode'")
    if saved == 'watch' or saved == 'active' then mode = saved end
    print(('^2[mars_guard] running in %s mode^0'):format(mode:upper()))
end)

-- ─────────────────────────────────────────────────────────────
-- player state
-- ─────────────────────────────────────────────────────────────

local function grace(src, seconds)
    local s = state[src]
    if s then s.graceUntil = math.max(s.graceUntil or 0, os.time() + (seconds or GuardConfig.GraceSeconds)) end
end

local function newState(src)
    state[src] = { tp = 0, speed = 0, graceUntil = os.time() + 60, lastHb = os.time(), joined = os.time(), moneyHour = { t = os.time(), sum = 0 } }
end

AddEventHandler('playerJoining', function() newState(source) end)
AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src = player.PlayerData.source
    if not state[src] then newState(src) end
    grace(src, 60)
end)
AddEventHandler('playerDropped', function()
    state[source] = nil
    explosions[source] = nil
end)
AddEventHandler('onResourceStart', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, id in ipairs(GetPlayers()) do newState(tonumber(id)) end
end)

-- ─────────────────────────────────────────────────────────────
-- S-1..S-5: game events cheats abuse (blocked in every mode)
-- ─────────────────────────────────────────────────────────────

local function ownerOf(netId)
    local ent = NetworkGetEntityFromNetworkId(netId or 0)
    return ent ~= 0 and NetworkGetEntityOwner(ent) or nil, ent
end

-- S-1: weapons only come from the inventory; nobody "gives" a weapon to another ped
AddEventHandler('giveWeaponEvent', function(sender, data)
    seenEvents.giveWeaponEvent = true
    local _, ent = ownerOf(data.pedId)
    if ent ~= 0 and ent ~= GetPlayerPed(sender) then
        CancelEvent()
        if not isAdmin(sender) then report(sender, 'give_weapon', { weapon = data.weaponType, ammo = data.ammo }) end
    end
end)

-- S-4: pulling another player out of a vehicle / freezing them
AddEventHandler('clearPedTasksEvent', function(sender, data)
    seenEvents.clearPedTasksEvent = true
    local _, ent = ownerOf(data.pedId)
    if ent ~= 0 and ent ~= GetPlayerPed(sender) and IsPedAPlayer(ent) and data.immediately then
        CancelEvent()
        if not isAdmin(sender) then report(sender, 'kick_from_vehicle', {}) end
    end
end)

-- S-5: abnormal explosions and explosion spam
AddEventHandler('explosionEvent', function(sender, ev)
    seenEvents.explosionEvent = true
    if isAdmin(sender) then return end
    if (ev.damageScale or 1.0) > 1.0 or ev.isInvisible then
        CancelEvent()
        return report(sender, 'explosion', { type = ev.explosionType, scale = ev.damageScale, invisible = ev.isInvisible })
    end
    local now = os.time()
    local list = explosions[sender] or {}
    local keep = {}
    for _, t in ipairs(list) do if now - t < GuardConfig.ExplosionWindow then keep[#keep + 1] = t end end
    keep[#keep + 1] = now
    explosions[sender] = keep
    if #keep > GuardConfig.ExplosionBurst then
        CancelEvent()
        report(sender, 'explosion_spam', { count = #keep, seconds = GuardConfig.ExplosionWindow })
    end
end)

-- S-3: vehicles/objects a player's PC may not create
AddEventHandler('entityCreating', function(entity)
    seenEvents.entityCreating = true
    local name = blockedModels[GetEntityModel(entity)]
    if not name then return end
    local owner = NetworkGetEntityOwner(entity)
    if owner and owner > 0 and isAdmin(owner) then return end
    CancelEvent()
    if owner and owner > 0 then report(owner, 'blocked_model', { model = name }) end
end)

-- ─────────────────────────────────────────────────────────────
-- S-2 weapons in hand, S-6 heartbeat, M-1..M-3 movement (every second)
-- ─────────────────────────────────────────────────────────────

RegisterNetEvent('mars_guard:server:hb', function(info)
    local s = state[source]
    if not s then return end
    s.lastHb = os.time()
    s.hbSeen = true
    -- M-3 flying: the client counts seconds "in the air, on foot, not falling, no parachute"
    if type(info) == 'table' and tonumber(info.air) and tonumber(info.air) >= GuardConfig.FlySeconds
        and os.time() > (s.graceUntil or 0) and not Player(source).state.marsNoclip and not isAdmin(source) then
        report(source, 'flying', { seconds = math.floor(tonumber(info.air)) })
    end
end)

local tick = 0
CreateThread(function()
    while true do
        Wait(1000)
        tick = tick + 1
        local now = os.time()
        for _, id in ipairs(GetPlayers()) do
            local src = tonumber(id)
            local s = state[src]
            if not s then newState(src); s = state[src] end
            local ped = GetPlayerPed(src)
            local admin = isAdmin(src)

            -- events that move a player legally: death, revive, jail, apartment (routing bucket)
            local p = getPlayer(src)
            local meta = p and p.PlayerData.metadata or {}
            local dead = (meta.isdead or meta.inlaststand) and true or false
            local jail = (tonumber(meta.injail) or 0) > 0
            local bucket = GetPlayerRoutingBucket(src)
            if s.dead ~= dead or s.jail ~= jail or s.bucket ~= bucket then grace(src) end
            s.dead, s.jail, s.bucket = dead, jail, bucket

            if ped ~= 0 then
                local pos = GetEntityCoords(ped)
                local exempt = admin or Player(src).state.marsNoclip or now < (s.graceUntil or 0) or dead
                local inVehicle = GetVehiclePedIsIn(ped, false) ~= 0
                if s.pos and not exempt and not inVehicle then
                    local d = #(pos - s.pos)
                    -- M-1 teleport
                    if d >= GuardConfig.TeleportMeters then
                        s.tp = s.tp + 1
                        if s.tp >= GuardConfig.TeleportStrikes then
                            report(src, 'teleport', { meters = math.floor(d) }); s.tp = 0
                        end
                    else
                        s.tp = 0
                        -- M-2 speed on foot
                        local horizontal = #(vec2(pos.x, pos.y) - vec2(s.pos.x, s.pos.y))
                        if horizontal >= GuardConfig.FootSpeed and math.abs(pos.z - s.pos.z) < horizontal * 0.5 then
                            s.speed = s.speed + 1
                            if s.speed >= GuardConfig.FootSpeedStrikes then
                                report(src, 'speed', { mps = math.floor(horizontal) }); s.speed = 0
                            end
                        else
                            s.speed = 0
                        end
                    end
                else
                    s.tp, s.speed = 0, 0
                end
                s.pos = pos

                -- S-2 blocked weapons (every 3 seconds)
                if tick % 3 == 0 and not admin then
                    local weapon = GetSelectedPedWeapon(ped)
                    if blockedWeapons[weapon] then
                        RemoveWeaponFromPed(ped, weapon)
                        report(src, 'blocked_weapon', { weapon = blockedWeapons[weapon] })
                    end
                end
            end

            -- S-6 the guard on the player's PC stopped answering (cheats switch it off first)
            if s.hbSeen and now - s.lastHb > GuardConfig.HeartbeatSeconds * 2 + 15 and now - (s.hbReported or 0) > 300 then
                s.hbReported = now
                report(src, 'no_heartbeat', { silentSeconds = now - s.lastHb })
            end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- M-4 money (qbx_core tells every change)
-- ─────────────────────────────────────────────────────────────

AddEventHandler('QBCore:Server:OnMoneyChange', function(src, moneyType, amount, action, reason)
    if action ~= 'add' or isAdmin(src) then return end
    amount = tonumber(amount) or 0
    local s = state[src]
    if not s or amount <= 0 then return end
    if amount >= GuardConfig.MoneyOnce then
        report(src, 'money_once', { amount = amount, account = moneyType, reason = reason })
    end
    local now = os.time()
    if now - s.moneyHour.t > 3600 then s.moneyHour = { t = now, sum = 0 } end
    s.moneyHour.sum = s.moneyHour.sum + amount
    if s.moneyHour.sum >= GuardConfig.MoneyHour and not s.moneyHour.reported then
        s.moneyHour.reported = true
        report(src, 'money_hour', { amount = s.moneyHour.sum })
    end
end)

-- b-5: after a while, say which game events this server build sends
SetTimeout(10 * 60 * 1000, function()
    local list = {}
    for _, e in ipairs({ 'giveWeaponEvent', 'clearPedTasksEvent', 'explosionEvent', 'entityCreating' }) do
        list[#list + 1] = ('%s=%s'):format(e, seenEvents[e] and 'seen' or 'not seen yet')
    end
    print('^3[mars_guard] game events so far: ' .. table.concat(list, ', ') .. '^0')
end)

-- ─────────────────────────────────────────────────────────────
-- /guard admin panel
-- ─────────────────────────────────────────────────────────────

lib.addCommand('guard', { help = 'Mars Guard: anti-cheat reports', restricted = 'group.admin' }, function(src)
    TriggerClientEvent('mars_guard:client:open', src)
end)

lib.callback.register('mars_guard:server:overview', function(src, hours)
    if not isAdmin(src) then return end
    local since = os.time() - (tonumber(hours) or 24) * 3600
    local rows = MySQL.query.await([[SELECT license, MAX(name) AS name, MAX(charname) AS charname, COUNT(*) AS total,
        SUM(strong) AS sure, MAX(time) AS last FROM mars_guard_reports WHERE time >= ? AND false_alarm IS NULL
        GROUP BY license ORDER BY sure DESC, total DESC LIMIT 50]], { since }) or {}
    local online = {}
    for _, id in ipairs(GetPlayers()) do online[license(tonumber(id))] = tonumber(id) end
    for _, r in ipairs(rows) do r.online = online[r.license]; r.lastText = os.date('%H:%M', r.last) end
    return { mode = mode, rows = rows }
end)

lib.callback.register('mars_guard:server:player', function(src, lic)
    if not isAdmin(src) then return end
    local rows = MySQL.query.await('SELECT * FROM mars_guard_reports WHERE license = ? ORDER BY time DESC LIMIT 40', { lic }) or {}
    for _, r in ipairs(rows) do
        r.when = os.date('%d/%m %H:%M:%S', r.time)
        r.label = GuardConfig.Labels[r.kind] or r.kind
    end
    return rows
end)

lib.callback.register('mars_guard:server:action', function(src, action, arg)
    if not isAdmin(src) then return false, 'No permission.' end
    local me = GetPlayerName(src)
    if action == 'mode' and (arg == 'watch' or arg == 'active') then
        mode = arg
        MySQL.query('REPLACE INTO mars_guard_settings (name, value) VALUES (?, ?)', { 'mode', mode })
        writeFile('guard-' .. os.date('%Y-%m-%d') .. '.log', os.date('%H:%M:%S ') .. ('MODE %s by %s'):format(mode:upper(), me))
        return true, ('Mars Guard is now in %s mode.'):format(mode:upper())
    elseif action == 'falseAlarm' then
        MySQL.update.await('UPDATE mars_guard_reports SET false_alarm = ? WHERE id = ?', { me, tonumber(arg) })
        writeFile('guard-' .. os.date('%Y-%m-%d') .. '.log', os.date('%H:%M:%S ') .. ('FALSE ALARM #%s marked by %s'):format(tostring(arg), me))
        return true, 'Marked as a false alarm.'
    elseif action == 'kick' then
        local target = tonumber(arg)
        if not target or not GetPlayerName(target) then return false, 'Player is not online.' end
        writeFile('guard-' .. os.date('%Y-%m-%d') .. '.log', os.date('%H:%M:%S ') .. ('KICKED %s (id %d) by %s'):format(GetPlayerName(target), target, me))
        DropPlayer(target, 'Kicked by an admin (Mars Guard).')
        return true, 'Player kicked.'
    elseif action == 'goto' then
        local target = tonumber(arg)
        if not target or not GetPlayerName(target) then return false, 'Player is not online.' end
        local c = GetEntityCoords(GetPlayerPed(target))
        SetEntityCoords(GetPlayerPed(src), c.x, c.y, c.z + 1.0, false, false, false, false)
        return true, 'Teleported.'
    end
    return false, 'Unknown action.'
end)

-- testing without a real cheat: /guardtest [id] [kind]  (e.g. /guardtest 2 blocked_weapon)
lib.addCommand('guardtest', { help = 'Mars Guard: create a test report', restricted = 'group.admin',
    params = { { name = 'id', type = 'playerId', help = 'player id' }, { name = 'kind', type = 'string', help = 'teleport / blocked_weapon / ...', optional = true } } },
function(src, args)
    local kind = args.kind or 'teleport'
    if not GuardConfig.Labels[kind] then
        return TriggerClientEvent('ox_lib:notify', src, { title = 'Mars Guard', description = 'Unknown kind.', type = 'error' })
    end
    report(args.id, kind, { test = true, by = GetPlayerName(src) })
end)
