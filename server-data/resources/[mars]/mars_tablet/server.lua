-- Mars Tablet (server): which apps a player may open
-- on VMP qbx_core's exports are not always ready when this starts: retry for up to 60 s
CreateThread(function()
    for _ = 1, 60 do
        local ok = pcall(function()
            exports.qbx_core:CreateUseableItem(TabletConfig.Item, function(source)
                TriggerClientEvent('mars_tablet:client:open', source)
            end)
        end)
        if ok then return end
        Wait(1000)
    end
    print('^1[mars_tablet] could not make the tablet usable (qbx_core not ready)^0')
end)

lib.callback.register('mars_tablet:server:apps', function(src)
    local p = exports.qbx_core:GetPlayer(src)
    if not p then return end
    local job = p.PlayerData.job or {}
    local c = p.PlayerData.charinfo or {}
    local apps = {}
    for _, a in ipairs(TabletConfig.Apps) do
        local open = a.jobs ~= nil and a.jobs[job.name] == true and a.resource ~= nil and GetResourceState(a.resource) == 'started'
        apps[#apps + 1] = { id = a.id, label = a.label, color = a.color, icon = a.icon, open = open,
            note = open and nil or (a.note or (a.jobs and 'Not your job') or nil) }
    end
    return { name = c.firstname or GetPlayerName(src), job = job.label, grade = job.grade and job.grade.name, apps = apps }
end)
