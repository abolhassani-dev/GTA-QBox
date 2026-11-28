-- mars_ops: lets tools\hotupdate.ps1 restart scripts while the server runs.
-- VMP locks the remote console (rcon_password is read-only), so the update tool
-- talks to the server through two small files inside this resource folder:
--   request.txt  (written by hotupdate.ps1)  id / countdown / restart / stop
--   status.txt   (written here every 3 s)    alive time + players online
--   result.txt   (written here)              what happened
-- Needs in server.cfg:  add_ace resource.mars_ops command allow

local RES = GetCurrentResourceName()
local lastId = nil

local function notifyAll(text, kind, duration)
    TriggerClientEvent('ox_lib:notify', -1, { title = 'City update', description = text,
        type = kind or 'inform', duration = duration or 7000, position = 'top' })
end

local function parse(text)
    local t = {}
    for line in (text or ''):gmatch('[^\r\n]+') do
        local k, v = line:match('^%s*([%w_]+)%s*=%s*(.-)%s*$')
        if k then t[k] = v end
    end
    return t
end

local function list(v)
    local out = {}
    for name in (v or ''):gmatch('[^,%s]+') do out[#out + 1] = name end
    return out
end

local function writeResult(lines)
    SaveResourceFile(RES, 'result.txt', table.concat(lines, '\n') .. '\n', -1)
end

local function handle(req)
    local players = #GetPlayers()
    local countdown = tonumber(req.countdown) or 0
    -- only removing old scripts: nothing players can notice, so no countdown and no messages
    local silent = #list(req.restart) == 0
    if silent then players = 0 end
    writeResult({ 'id=' .. req.id, 'state=working' })
    print(('[mars_ops] live update %s: restart=%s stop=%s'):format(req.id, req.restart or '', req.stop or ''))

    if countdown > 0 and players > 0 then
        notifyAll(('Some city services will restart in %d seconds. Finish what you are doing (selling, crafting, menus).'):format(countdown),
            'warning', math.max(6000, countdown * 1000))
        Wait(countdown * 1000)
    end
    if players > 0 then notifyAll('Restarting services now – things may disappear for a few seconds.') end

    ExecuteCommand('refresh')
    Wait(500)

    local ok, failed, stopped = {}, {}, {}
    for _, name in ipairs(list(req.stop)) do
        ExecuteCommand('stop ' .. name)
        stopped[#stopped + 1] = name
    end
    for _, name in ipairs(list(req.restart)) do
        if name ~= RES then
            ExecuteCommand('ensure ' .. name)
            Wait(1500)
            local state = GetResourceState(name)
            if state == 'started' then ok[#ok + 1] = name else failed[#failed + 1] = name .. ':' .. state end
        end
    end

    if players > 0 then notifyAll('Update finished. Thanks for your patience!', 'success') end
    writeResult({ 'id=' .. req.id, 'state=done', 'players=' .. #GetPlayers(),
        'ok=' .. table.concat(ok, ','), 'failed=' .. table.concat(failed, ','), 'stopped=' .. table.concat(stopped, ',') })
    print(('[mars_ops] live update %s done. ok=%s failed=%s'):format(req.id, table.concat(ok, ','), table.concat(failed, ',')))
end

-- ignore a request that was already there when the server started
CreateThread(function()
    lastId = parse(LoadResourceFile(RES, 'request.txt')).id
    while true do
        local req = parse(LoadResourceFile(RES, 'request.txt'))
        if req.id and req.id ~= lastId then
            lastId = req.id
            local okCall, err = pcall(handle, req)
            if not okCall then writeResult({ 'id=' .. req.id, 'state=done', 'error=' .. tostring(err) }) end
        end
        Wait(1000)
    end
end)

CreateThread(function()
    while true do
        SaveResourceFile(RES, 'status.txt', ('alive=%d\nplayers=%d\n'):format(os.time(), #GetPlayers()), -1)
        Wait(3000)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- console log: every line of the server window is also saved to
-- <project>\logs\console-YYYY-MM-DD.log (works with start-console.bat too)
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    if type(RegisterConsoleListener) ~= 'function' or type(io) ~= 'table' then
        print('^3[mars_ops] console log not available on this server build^0')
        return
    end
    local base = GetResourcePath(RES):gsub('\\', '/')
    local root = base:match('^(.*)/server%-data/') or base
    local dir = root .. '/logs/'
    local buffer = {}

    RegisterConsoleListener(function(channel, message)
        message = tostring(message or ''):gsub('%^%d', ''):gsub('\27%[[%d;]*m', '')
        if message == '' then return end
        buffer[#buffer + 1] = ('[%s] [%s] %s'):format(os.date('%H:%M:%S'), channel or '?', message:gsub('[\r\n]+$', ''))
    end)

    while true do
        Wait(2000)
        if #buffer > 0 then
            local f = io.open(dir .. 'console-' .. os.date('%Y-%m-%d') .. '.log', 'a')
            if f then
                f:write(table.concat(buffer, '\n'), '\n')
                f:close()
            end
            buffer = {}
        end
    end
end)

-- F8 console of admins (sent by client.lua) -> logs\game-<name>-DATE.log
RegisterNetEvent('mars_ops:server:clientLog', function(lines)
    local src = source
    if not IsPlayerAceAllowed(src, 'admin') then
        TriggerClientEvent('mars_ops:client:stopLog', src)
        return
    end
    if type(lines) ~= 'table' or type(io) ~= 'table' then return end
    local base = GetResourcePath(RES):gsub('\\', '/')
    local root = base:match('^(.*)/server%-data/') or base
    local name = (GetPlayerName(src) or tostring(src)):gsub('[^%w_%-]', '_')
    local f = io.open(('%s/logs/game-%s-%s.log'):format(root, name, os.date('%Y-%m-%d')), 'a')
    if not f then return end
    local stamp = os.date('%H:%M:%S')
    for i = 1, math.min(#lines, 500) do
        f:write(stamp, ' ', tostring(lines[i]), '\n')
    end
    f:close()
end)
