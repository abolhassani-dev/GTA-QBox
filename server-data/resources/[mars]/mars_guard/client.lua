-- Mars Guard (client): heartbeat + /guard panel. Nothing here is trusted by the server
-- except "I'm still running" (a cheat that stops this script stops the heartbeat too).

local airSeconds = 0

CreateThread(function()
    local sinceHb = 0
    while true do
        Wait(1000)
        local ped = PlayerPedId()
        -- seconds in the air on foot: not falling, no parachute, high above the ground
        local flying = not IsPedInAnyVehicle(ped, false) and IsEntityInAir(ped) and not IsPedFalling(ped)
            and not IsPedInParachuteFreeFall(ped) and GetPedParachuteState(ped) < 0 and not IsPedRagdoll(ped)
            and GetEntityHeightAboveGround(ped) > 5.0 and not LocalPlayer.state.marsNoclip
        airSeconds = flying and airSeconds + 1 or 0
        sinceHb = sinceHb + 1
        if sinceHb >= GuardConfig.HeartbeatSeconds or airSeconds == GuardConfig.FlySeconds then
            sinceHb = 0
            TriggerServerEvent('mars_guard:server:hb', { air = airSeconds })
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- /guard panel (admins)
-- ─────────────────────────────────────────────────────────────
local openMain

local function result(ok, msg) lib.notify({ title = 'Mars Guard', description = msg, type = ok and 'success' or 'error' }) end

local function openPlayer(row)
    local reports = lib.callback.await('mars_guard:server:player', false, row.license) or {}
    local options = {}
    if row.online then
        options[#options + 1] = { title = 'Teleport to player', icon = 'fa-solid fa-location-arrow',
            onSelect = function() result(lib.callback.await('mars_guard:server:action', false, 'goto', row.online)) end }
        options[#options + 1] = { title = 'Kick', icon = 'fa-solid fa-user-xmark', iconColor = '#ef4444',
            onSelect = function()
                if lib.alertDialog({ header = 'Kick', content = ('Kick %s?'):format(row.name), centered = true, cancel = true }) == 'confirm' then
                    result(lib.callback.await('mars_guard:server:action', false, 'kick', row.online))
                end
            end }
    end
    for _, r in ipairs(reports) do
        local details = r.details and r.details ~= '[]' and r.details ~= '{}' and r.details or ''
        options[#options + 1] = {
            title = ('%s%s'):format(r.strong == 1 and '⛔ ' or '⚠ ', r.label),
            description = ('%s  ·  %s%s'):format(r.when, details, r.false_alarm and ('  ·  false alarm (' .. r.false_alarm .. ')') or ''),
            icon = 'fa-solid fa-flag', iconColor = r.false_alarm and '#9ca3af' or (r.strong == 1 and '#ef4444' or '#f59e0b'),
            metadata = { { label = 'Where', value = ('%d, %d, %d'):format(r.x or 0, r.y or 0, r.z or 0) } },
            onSelect = function()
                if r.false_alarm then return end
                if lib.alertDialog({ header = 'False alarm?', content = 'Mark this report as a false alarm?', centered = true, cancel = true }) == 'confirm' then
                    result(lib.callback.await('mars_guard:server:action', false, 'falseAlarm', r.id))
                    openPlayer(row)
                end
            end,
        }
    end
    lib.registerContext({ id = 'mars_guard_player', title = ('%s (%s)'):format(row.name, row.charname or '?'), menu = 'mars_guard', options = options })
    lib.showContext('mars_guard_player')
end

openMain = function()
    local data = lib.callback.await('mars_guard:server:overview', false, 24)
    if not data then return end
    local options = {
        { title = ('Mode: %s'):format(data.mode:upper()), icon = data.mode == 'active' and 'fa-solid fa-shield-halved' or 'fa-solid fa-eye',
          iconColor = data.mode == 'active' and '#22c55e' or '#f59e0b',
          description = data.mode == 'active' and 'Sure cheats are kicked. Click to switch to WATCH (report only).'
              or 'Only reporting, nobody is kicked. Click to switch to ACTIVE.',
          onSelect = function()
              local new = data.mode == 'active' and 'watch' or 'active'
              if lib.alertDialog({ header = 'Change mode', content = ('Switch Mars Guard to %s?'):format(new:upper()), centered = true, cancel = true }) == 'confirm' then
                  result(lib.callback.await('mars_guard:server:action', false, 'mode', new))
              end
              openMain()
          end },
    }
    if #data.rows == 0 then options[#options + 1] = { title = 'No reports in the last 24 hours 👍', readOnly = true } end
    for _, r in ipairs(data.rows) do
        options[#options + 1] = {
            title = ('%s%s'):format(r.name or '?', r.online and (' (id %d)'):format(r.online) or ' (offline)'),
            description = ('%s  ·  %d reports, %d sure  ·  last %s'):format(r.charname or '?', r.total, r.sure or 0, r.lastText),
            icon = 'fa-solid fa-user', iconColor = (r.sure or 0) > 0 and '#ef4444' or '#f59e0b', arrow = true,
            onSelect = function() openPlayer(r) end,
        }
    end
    lib.registerContext({ id = 'mars_guard', title = 'Mars Guard – last 24 hours', options = options })
    lib.showContext('mars_guard')
end

RegisterNetEvent('mars_guard:client:open', function() openMain() end)
