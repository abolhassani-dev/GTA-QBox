-- /testlist – tick off what you have tested. Progress is saved on this PC.
-- The test sheets are Persian (owner's request). The ox_lib menu is left-to-right,
-- so every Persian text is wrapped in a right-to-left embedding and every English
-- run (commands, menu names) in a left-to-right isolate. That keeps the word order
-- correct when Persian and English are mixed.

local KVP = 'mars_testlist:'

-- ─────────────────────────────────────────────────────────────
-- right-to-left text
-- ─────────────────────────────────────────────────────────────
local RLE, PDF = utf8.char(0x202B), utf8.char(0x202C)
local LRI, PDI = utf8.char(0x2066), utf8.char(0x2069)
local ARROW_L, ARROW_R = 0x2190, 0x2192

-- characters that may sit inside an English run ("Uptown – safe"). Arrows split runs, so a
-- path like "/drugadmin ← Black market ← Settings" reads right to left step by step.
local inner = { [0x2013] = true, [0x2014] = true, [0x2026] = true, [0xB7] = true, [0xD7] = true }
-- characters that stay outside the English run (sentence punctuation, the arrow between steps)
local edge = { [32] = true, [9] = true, [10] = true, [46] = true, [44] = true, [58] = true, [59] = true, [33] = true, [63] = true }

local function isLatin(cp) return (cp < 128 or inner[cp]) and cp ~= ARROW_L and cp ~= ARROW_R end
local function hasWord(cps)
    for _, cp in ipairs(cps) do
        if (cp >= 48 and cp <= 57) or (cp >= 65 and cp <= 90) or (cp >= 97 and cp <= 122) then return true end
    end
end

local function flush(out, run)
    if #run == 0 then return end
    if not hasWord(run) then
        for _, cp in ipairs(run) do out[#out + 1] = utf8.char(cp) end
        return
    end
    local a, b = 1, #run
    local function has(cp) for i = a, b do if run[i] == cp then return true end end end
    repeat
        local a0, b0 = a, b
        while a <= b and edge[run[a]] do a = a + 1 end
        while b >= a and edge[run[b]] do b = b - 1 end
        -- a bracket that belongs to the Persian text stays outside
        if a <= b and (run[a] == 41 or (run[a] == 40 and not has(41))) then a = a + 1 end
        if b >= a and (run[b] == 40 or (run[b] == 41 and not has(40))) then b = b - 1 end
    until a == a0 and b == b0
    if a > b then
        for _, cp in ipairs(run) do out[#out + 1] = utf8.char(cp) end
        return
    end
    for i = 1, a - 1 do out[#out + 1] = utf8.char(run[i]) end
    out[#out + 1] = LRI
    for i = a, b do out[#out + 1] = utf8.char(run[i]) end
    out[#out + 1] = PDI
    for i = b + 1, #run do out[#out + 1] = utf8.char(run[i]) end
end

local cache = {}
local function rtl(s)
    if type(s) ~= 'string' or s == '' then return s end
    if cache[s] then return cache[s] end
    local out, run = { RLE }, {}
    for _, cp in utf8.codes(s) do
        if isLatin(cp) then
            run[#run + 1] = cp
        else
            flush(out, run); run = {}
            out[#out + 1] = utf8.char(cp)
        end
    end
    flush(out, run)
    out[#out + 1] = PDF
    cache[s] = table.concat(out)
    return cache[s]
end

-- ─────────────────────────────────────────────────────────────
-- ticks
-- ─────────────────────────────────────────────────────────────
local function isDone(id) return GetResourceKvpInt(KVP .. id) == 1 end
local function setDone(id, v) SetResourceKvpInt(KVP .. id, v and 1 or 0) end
local function isFailed(id) return GetResourceKvpInt(KVP .. 'fail:' .. id) == 1 end
local function setFailed(id, v) SetResourceKvpInt(KVP .. 'fail:' .. id, v and 1 or 0) end

local function counts(tests)
    local done = 0
    for _, t in ipairs(tests) do if isDone(t.id) then done = done + 1 end end
    return done, #tests
end

local openMain, openSection

local function openTest(section, t)
    local done = isDone(t.id)
    local options = {
        { title = rtl('چه کار کنید'), description = rtl(t.how), icon = 'fa-solid fa-circle-info', readOnly = true },
    }
    if t.ok then
        options[#options + 1] = { title = rtl('✅ درست یعنی'), description = rtl(t.ok), icon = 'fa-solid fa-circle-check', iconColor = '#22c55e', readOnly = true }
    end
    if t.bad then
        options[#options + 1] = { title = rtl('❌ خراب یعنی'), description = rtl(t.bad), icon = 'fa-solid fa-circle-xmark', iconColor = '#ef4444', readOnly = true }
    end
    options[#options + 1] = {
        title = rtl(done and 'برداشتن تیک (هنوز تست نشده)' or 'تیک بزن: درست کار کرد'),
        icon = done and 'fa-solid fa-rotate-left' or 'fa-solid fa-check', iconColor = done and '#eab308' or '#22c55e',
        onSelect = function() setDone(t.id, not done); setFailed(t.id, false); openSection(section) end,
    }
    options[#options + 1] = {
        title = rtl('خراب بود'), description = rtl('علامت قرمز می‌خورد. شماره‌ی تست را با عکس یا لاگ F8 برای Claude بفرستید.'),
        icon = 'fa-solid fa-bug', iconColor = '#ef4444',
        onSelect = function()
            setDone(t.id, false); setFailed(t.id, true)
            lib.notify({ title = rtl('برگه‌ی تست'), description = rtl(('«%s» خراب علامت خورد. عکس و لاگ را بفرستید.'):format(t.title)), type = 'error', duration = 7000 })
            openSection(section)
        end,
    }
    lib.registerContext({ id = 'mars_testlist_test', title = rtl(t.title), menu = 'mars_testlist_section', options = options })
    lib.showContext('mars_testlist_test')
end

openSection = function(section)
    local options = {}
    if section.note then
        options[1] = { title = rtl('قبل از شروع'), description = rtl(section.note), icon = 'fa-solid fa-triangle-exclamation', iconColor = '#eab308', readOnly = true }
    end
    for _, t in ipairs(section.tests) do
        local done, failed = isDone(t.id), isFailed(t.id)
        options[#options + 1] = {
            title = rtl(t.title), description = rtl(t.how),
            icon = done and 'fa-solid fa-square-check' or (failed and 'fa-solid fa-triangle-exclamation' or 'fa-regular fa-square'),
            iconColor = done and '#22c55e' or (failed and '#ef4444' or '#9ca3af'),
            arrow = true, onSelect = function() openTest(section, t) end,
        }
    end
    local d, n = counts(section.tests)
    lib.registerContext({ id = 'mars_testlist_section', title = rtl(('%s  (%d از %d)'):format(section.section, d, n)), menu = 'mars_testlist', options = options })
    lib.showContext('mars_testlist_section')
end

openMain = function()
    local options, allDone, all = {}, 0, 0
    for _, section in ipairs(TestList) do
        local d, n = counts(section.tests)
        local failed = 0
        for _, t in ipairs(section.tests) do if isFailed(t.id) and not isDone(t.id) then failed = failed + 1 end end
        allDone, all = allDone + d, all + n
        local desc = ('%d از %d تست شده'):format(d, n)
        if failed > 0 then desc = desc .. (' · %d خراب'):format(failed) end
        if section.info then desc = desc .. ' · ' .. section.info end
        options[#options + 1] = {
            title = rtl(section.section), description = rtl(desc),
            icon = section.icon, iconColor = d == n and '#22c55e' or (failed > 0 and '#ef4444' or nil),
            progress = math.floor(d / n * 100), colorScheme = d == n and 'green' or 'violet',
            arrow = true, onSelect = function() openSection(section) end,
        }
    end
    table.insert(options, 1, {
        title = rtl(('پیشرفت کل: %d از %d'):format(allDone, all)), progress = math.floor(allDone / math.max(all, 1) * 100),
        description = rtl('بخش‌ها را به ترتیب از بالا به پایین تست کنید.'),
        colorScheme = 'green', icon = 'fa-solid fa-list-check', readOnly = true,
    })
    options[#options + 1] = {
        title = rtl('پاک کردن همه‌ی تیک‌ها'), icon = 'fa-solid fa-rotate-left',
        onSelect = function()
            if lib.alertDialog({ header = rtl('پاک کردن'), content = rtl('همه‌ی تیک‌ها و علامت‌های خراب پاک شوند؟'), centered = true, cancel = true }) ~= 'confirm' then return openMain() end
            for _, section in ipairs(TestList) do
                for _, t in ipairs(section.tests) do setDone(t.id, false); setFailed(t.id, false) end
            end
            openMain()
        end,
    }
    lib.registerContext({ id = 'mars_testlist', title = rtl('Mars – برگه‌ی تست'), options = options })
    lib.showContext('mars_testlist')
end

RegisterCommand('testlist', function() openMain() end, false)
TriggerEvent('chat:addSuggestion', '/testlist', 'Open the test checklist')
