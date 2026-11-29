-- mars_admin server: only admins may noclip. The state "marsNoclip" is public so other
-- scripts (later: the anti-cheat) know this player is allowed to fly through walls.

local function isAdmin(src) return IsPlayerAceAllowed(src, 'admin') end

lib.callback.register('mars_admin:server:noclip', function(src, on)
    if not isAdmin(src) then return false end
    Player(src).state:set('marsNoclip', on == true, true)
    print(('[mars_admin] %s (%d) noclip %s'):format(GetPlayerName(src), src, on and 'ON' or 'OFF'))
    return true
end)

AddEventHandler('playerDropped', function()
    Player(source).state:set('marsNoclip', false, true)
end)
