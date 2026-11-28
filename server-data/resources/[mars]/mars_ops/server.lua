-- Console-only commands used by tools\hotupdate.ps1 through the remote console (rcon).
-- They are restricted, so players cannot run them.

local function notifyAll(title, text, kind, duration)
    TriggerClientEvent('ox_lib:notify', -1, {
        title = title, description = text, type = kind or 'inform',
        duration = duration or 8000, position = 'top',
    })
end

-- mars_resstate <resource>  ->  STATE:<resource>:<started|stopped|missing|...>
RegisterCommand('mars_resstate', function(src, args)
    if src ~= 0 or not args[1] then return end
    print(('STATE:%s:%s'):format(args[1], GetResourceState(args[1])))
end, true)

-- mars_playercount  ->  PLAYERS:<n>
RegisterCommand('mars_playercount', function(src)
    if src ~= 0 then return end
    print(('PLAYERS:%d'):format(#GetPlayers()))
end, true)

-- mars_update start <seconds> | now | done | failed
RegisterCommand('mars_update', function(src, args)
    if src ~= 0 then return end
    local step = args[1]
    if step == 'start' then
        local secs = tonumber(args[2]) or 0
        notifyAll('City update', ('Some city services will restart in %d seconds. Finish what you are doing (selling, crafting, menus).'):format(secs), 'warning', math.max(6000, secs * 1000))
    elseif step == 'now' then
        notifyAll('City update', 'Restarting services now – things may disappear for a few seconds.', 'inform', 6000)
    elseif step == 'done' then
        notifyAll('City update', 'Update finished. Thanks for your patience!', 'success', 6000)
    end
    print(('UPDATE:%s'):format(step or '?'))
end, true)
