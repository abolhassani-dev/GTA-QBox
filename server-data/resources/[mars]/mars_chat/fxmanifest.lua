fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'mars_chat'
author 'Mars Community 2'
description 'Mars chat: RTL/Persian-friendly chat with roleplay commands (/ooc /looc /me /do /f /w), /me above the head, staff chat, mute, chat log'
version '1.2.0'

-- other resources talk to "chat" (chat:addMessage, chat:addSuggestion, ...)
provide 'chat'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

shared_script 'config.lua'
client_script 'client.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', 'server.lua' }
