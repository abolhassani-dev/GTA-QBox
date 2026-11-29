fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'mars_guard'
author 'Mars Community 2'
description 'Mars Guard: server-side anti-cheat (blocks known cheat actions, watches movement and money, reports to admins). Spec 00-9.'
version '1.0.0'

shared_scripts { '@ox_lib/init.lua', 'config.lua' }
client_script 'client.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', 'server.lua' }

dependencies { 'ox_lib', 'oxmysql', 'qbx_core' }
