fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'mars_tablet'
author 'Mars Community 2'
description 'Mars Tablet: one tablet, an app per job (spec T-1 section 8). First app: Tool Master.'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html', 'html/style.css', 'html/app.js' }

shared_scripts { '@ox_lib/init.lua', 'config.lua' }
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'ox_lib', 'qbx_core' }
