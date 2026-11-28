-- mars_ops (client): copies this player's F8 console to the server's logs folder
-- (logs\game-<name>-DATE.log). Only accepted for admins; for others the server
-- answers "stop" and nothing more is sent.
if type(RegisterConsoleListener) ~= 'function' then return end

local buffer, enabled = {}, true

RegisterConsoleListener(function(channel, message)
    if not enabled then return end
    message = tostring(message or ''):gsub('%^%d', ''):gsub('[\r\n]+$', '')
    if message == '' or #buffer > 500 then return end
    buffer[#buffer + 1] = ('[%s] [%s] %s'):format(GetGameTimer() // 1000, channel or '?', message)
end)

RegisterNetEvent('mars_ops:client:stopLog', function() enabled = false; buffer = {} end)

CreateThread(function()
    while enabled do
        Wait(5000)
        if #buffer > 0 then
            local batch = buffer
            buffer = {}
            TriggerServerEvent('mars_ops:server:clientLog', batch)
        end
    end
end)
