fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'mars_admin'
author 'Mars Community 2'
description 'Mars admin tools: noclip on a key (F2 by default, changeable in Settings > Key Bindings)'
version '1.0.0'

shared_script '@ox_lib/init.lua'
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'ox_lib' }
