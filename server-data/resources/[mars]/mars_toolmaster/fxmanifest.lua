fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'mars_toolmaster'
author 'Mars Community 2'
description 'Tool Master: player-run scrapyard (spec T-1). Managed in the Mars Tablet.'
version '1.0.0'

shared_scripts { '@ox_lib/init.lua', 'config.lua' }
client_script 'client.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', 'server.lua' }

dependencies { 'ox_lib', 'oxmysql', 'qbx_core', 'ox_inventory', 'ox_target' }
