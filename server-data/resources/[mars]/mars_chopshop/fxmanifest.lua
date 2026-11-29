fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'mars_chopshop'
author 'Mars Community 2'
description 'Chop Shop (spec T-2): Fixer contracts, key signal scanner, frequency hack, rotating hidden garage, part stripping.'
version '1.0.0'

shared_scripts { '@ox_lib/init.lua', 'config.lua' }
client_script 'client.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', 'server.lua' }

ui_page 'html/index.html'
files { 'html/index.html' }

dependencies { 'ox_lib', 'oxmysql', 'qbx_core', 'ox_inventory', 'ox_target', 'mars_heat' }
