local lastMessage = {}
local mutes = {}          -- [license] = unix time the mute ends

-- ─────────────────────────────────────────────────────────────
-- helpers
-- ─────────────────────────────────────────────────────────────

-- cut by characters, never in the middle of a Persian (multi-byte) letter
local function clean(text)
    text = tostring(text or ''):gsub('[%c]', ' ')
    text = text:gsub('^%s+', ''):gsub('%s+$', '')
    local n = utf8.len(text)
    if not n then
        -- broken UTF-8 from a client: keep only the valid part
        local valid = {}
        for _, cp in utf8.codes(text, true) do valid[#valid + 1] = utf8.char(cp) end
        text, n = table.concat(valid), #valid
    end
    if n > ChatConfig.MaxLength then text = text:sub(1, utf8.offset(text, ChatConfig.MaxLength + 1) - 1) end
    return text
end

local function notify(src, msg, kind)
    TriggerClientEvent('chat:addMessage', src, { color = kind == 'error' and { 255, 110, 110 } or { 170, 170, 170 }, args = { 'System', msg } })
end

local function spam(src)
    local now = GetGameTimer()
    if lastMessage[src] and now - lastMessage[src] < ChatConfig.SpamSeconds * 1000 then
        notify(src, 'Slow down.', 'error')
        return true
    end
    lastMessage[src] = now
    return false
end

local function isAdmin(src) return src == 0 or IsPlayerAceAllowed(src, 'admin') end

local function license(src)
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        if id:find('^license:') then return id end
    end
    return GetPlayerIdentifiers(src)[1] or ('src:' .. src)
end

local function characterName(src)
    local ok, player = pcall(function() return exports.qbx_core:GetPlayer(src) end)
    local info = ok and player and player.PlayerData and player.PlayerData.charinfo
    if info and info.firstname then
        return ('%s %s'):format(info.firstname, info.lastname or '')
    end
    return GetPlayerName(src) or ('#' .. src)
end

-- chat log: <project>/logs/chat-YYYY-MM-DD.log (for handling complaints)
local logBuffer = {}
local function logLine(kind, src, text)
    logBuffer[#logBuffer + 1] = ('%s [%s] %s (id %d, %s): %s'):format(os.date('%H:%M:%S'), kind, GetPlayerName(src) or '?', src, characterName(src), text)
end
CreateThread(function()
    if type(io) ~= 'table' then return end
    local base = GetResourcePath(GetCurrentResourceName()):gsub('\\', '/')
    local root = base:match('^(.*)/server%-data/') or base
    while true do
        Wait(5000)
        if #logBuffer > 0 then
            local f = io.open(('%s/logs/chat-%s.log'):format(root, os.date('%Y-%m-%d')), 'a')
            if f then f:write(table.concat(logBuffer, '\n'), '\n'); f:close() end
            logBuffer = {}
        end
    end
end)

-- a muted player cannot write (admins never are)
local function muted(src)
    local untilAt = mutes[license(src)]
    if not untilAt then return false end
    local left = untilAt - os.time()
    if left <= 0 then mutes[license(src)] = nil; return false end
    notify(src, ('You are muted for %d more minute(s).'):format(math.ceil(left / 60)), 'error')
    return true
end

local function send(target, author, text, color)
    TriggerClientEvent('chat:addMessage', target, { color = color, args = { author, text } })
end

-- people near src, in the same world (apartments/houses are separate worlds)
local function nearby(src, radius)
    local origin = GetEntityCoords(GetPlayerPed(src))
    local bucket = GetPlayerRoutingBucket(src)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local pid = tonumber(id)
        if GetPlayerRoutingBucket(pid) == bucket and #(GetEntityCoords(GetPlayerPed(pid)) - origin) <= radius then
            list[#list + 1] = pid
        end
    end
    return list
end

local function sendNear(src, radius, author, text, color)
    for _, pid in ipairs(nearby(src, radius)) do send(pid, author, text, color) end
end

-- ─────────────────────────────────────────────────────────────
-- plain text from the chat box -> people nearby
-- ─────────────────────────────────────────────────────────────

RegisterNetEvent('mars_chat:server:say', function(text)
    local src = source
    text = clean(text)
    if text == '' or muted(src) or spam(src) then return end

    -- legacy hook used by some resources
    TriggerEvent('chatMessage', src, GetPlayerName(src), text)
    if WasEventCanceled() then return end

    logLine('local', src, text)
    sendNear(src, ChatConfig.LocalRadius, characterName(src), text, { 255, 255, 255 })
end)

-- ─────────────────────────────────────────────────────────────
-- roleplay commands
-- ─────────────────────────────────────────────────────────────

for name, cmd in pairs(ChatConfig.Commands) do
    RegisterCommand(name, function(src, args)
        if src == 0 then return end
        local text = clean(table.concat(args, ' '))
        if text == '' or muted(src) or spam(src) then return end

        local author
        if cmd.ooc then
            author = ('[%s] %s (%d)'):format(cmd.label, GetPlayerName(src), src)
        elseif cmd.action then
            author = ('%s %s'):format(cmd.label, characterName(src))
        else
            author = ('[%s] %s'):format(cmd.label, characterName(src))
        end

        logLine(name, src, text)
        if cmd.radius then
            sendNear(src, cmd.radius, author, text, cmd.color)
            -- /me and /do also float above the head for a few seconds
            if cmd.action and ChatConfig.Overhead then
                local list = nearby(src, cmd.radius)
                for _, pid in ipairs(list) do
                    TriggerClientEvent('mars_chat:client:overhead', pid, src, name, text)
                end
            end
        else
            send(-1, author, text, cmd.color)
        end
    end, false)
end

-- ─────────────────────────────────────────────────────────────
-- staff: /a (admin chat), /mute, /unmute
-- ─────────────────────────────────────────────────────────────

RegisterCommand('a', function(src, args)
    if not isAdmin(src) then return notify(src, 'Admins only.', 'error') end
    local text = clean(table.concat(args, ' '))
    if text == '' then return end
    logLine('admin', src, text)
    for _, id in ipairs(GetPlayers()) do
        local pid = tonumber(id)
        if isAdmin(pid) then send(pid, ('[Staff] %s'):format(GetPlayerName(src)), text, { 255, 80, 80 }) end
    end
end, false)

RegisterCommand('mute', function(src, args)
    if not isAdmin(src) then return notify(src, 'Admins only.', 'error') end
    local target, minutes = tonumber(args[1]), tonumber(args[2]) or 10
    if not target or not GetPlayerName(target) then return notify(src, 'Usage: /mute [id] [minutes]', 'error') end
    minutes = math.max(1, math.min(1440, math.floor(minutes)))
    mutes[license(target)] = os.time() + minutes * 60
    MySQL.query('REPLACE INTO mars_chat_mutes (identifier, until_at, muted_by) VALUES (?, ?, ?)',
        { license(target), mutes[license(target)], GetPlayerName(src) or 'console' })
    notify(target, ('You were muted for %d minute(s) by an admin.'):format(minutes), 'error')
    notify(src, ('%s is muted for %d minute(s).'):format(GetPlayerName(target), minutes))
    logLine('mute', src, ('muted %s (id %d) for %d min'):format(GetPlayerName(target), target, minutes))
end, false)

RegisterCommand('unmute', function(src, args)
    if not isAdmin(src) then return notify(src, 'Admins only.', 'error') end
    local target = tonumber(args[1])
    if not target or not GetPlayerName(target) then return notify(src, 'Usage: /unmute [id]', 'error') end
    mutes[license(target)] = nil
    MySQL.query('DELETE FROM mars_chat_mutes WHERE identifier = ?', { license(target) })
    notify(target, 'You can write in the chat again.')
    notify(src, ('%s is no longer muted.'):format(GetPlayerName(target)))
    logLine('mute', src, ('unmuted %s (id %d)'):format(GetPlayerName(target), target))
end, false)

-- mutes survive a restart or a reconnect
MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `mars_chat_mutes` (
        `identifier` VARCHAR(80) NOT NULL PRIMARY KEY, `until_at` INT NOT NULL, `muted_by` VARCHAR(100) NULL)]])
    for _, r in ipairs(MySQL.query.await('SELECT identifier, until_at FROM mars_chat_mutes WHERE until_at > ?', { os.time() }) or {}) do
        mutes[r.identifier] = r.until_at
    end
end)

-- ─────────────────────────────────────────────────────────────
-- command suggestions (only commands the player may use)
-- ─────────────────────────────────────────────────────────────

local staffHelp = { a = 'Admin chat (admins only)', mute = 'Mute a player: /mute [id] [minutes]', unmute = 'Unmute a player: /unmute [id]' }

local function sendSuggestions(src)
    local list = {}
    for _, c in ipairs(GetRegisteredCommands()) do
        local staff = staffHelp[c.name]
        if (staff and isAdmin(src)) or (not staff and IsPlayerAceAllowed(src, ('command.%s'):format(c.name))) then
            local cfg = ChatConfig.Commands[c.name]
            list[#list + 1] = { name = '/' .. c.name, help = staff or (cfg and cfg.help) or '' }
        end
    end
    TriggerClientEvent('chat:addSuggestions', src, list)
end

RegisterNetEvent('mars_chat:server:ready', function() sendSuggestions(source) end)

AddEventHandler('playerDropped', function() lastMessage[source] = nil end)
