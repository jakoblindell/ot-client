-- Test driver for tests/browser/bundle/ui-setup-rotation.test.js (ot-client#111),
-- added to a copy of the bundle by the test, never shipped: a fake online
-- character over the touch layout preview. Does nothing unless the page sets
-- otclientConfig.uiSetupTest. Commands come from the page
-- (otclientConfig.uiSetupTestCmd = "<seq>:<cmd>"); the state after each is
-- logged as "[ui-setup-test] {...}".
local lastSeq = ''
local function mobile() return modules.client_mobile end
local function findSheet()
    for _, child in ipairs(rootWidget:getChildren()) do
        local panel = child:getChildById('panel')
        if panel and panel:getChildById('title') and panel:getChildById('start') then
            return child, panel
        end
    end
end
local function state(tag)
    local _, panel = findSheet()
    local r = modules.game_interface.getRootPanel()
    local done = g_settings.getNode('client_mobile_setup') or {}
    local d = done.Tester or {}
    local s = string.format('{"tag":"%s","screen":"%dx%d","orient":"%s","sheet":%s,"skipVisible":%s,"done":{"portrait":%s,"landscape":%s},"running":%s}',
        tag or '', r:getWidth(), r:getHeight(), r:getHeight() > r:getWidth() and 'portrait' or 'landscape',
        panel and ('"' .. panel.title:getText() .. '"') or 'null',
        panel and tostring(panel.skip:isVisible()) or 'false',
        tostring(d.portrait == true), tostring(d.landscape == true),
        tostring(mobile().isUiSetupRunning()))
    g_logger.info('[ui-setup-test] ' .. s)
end
local realOnline, realName = g_game.isOnline, g_game.getCharacterName
local run0
local function run(cmd)
    -- (online with a character only while a command runs: the rest of the
    -- client stays as it is without a game)
    g_game.isOnline = function() return true end
    g_game.getCharacterName = function() return 'Tester' end
    local ok, err = pcall(run0, cmd)
    g_game.isOnline, g_game.getCharacterName = realOnline, realName
    if not ok then g_logger.error('[ui-setup-test] error ' .. tostring(err)) end
    state(cmd)
end
run0 = function(cmd)
    local _, panel = findSheet()
    if cmd == 'offer' then
        mobile().offerUiSetup()
    elseif cmd == 'skip' then
        if panel then panel.skip:onClick() end
    elseif cmd == 'start' then
        if panel then panel.start:onClick() end
    elseif cmd == 'markportrait' or cmd == 'marklandscape' then
        local all = g_settings.getNode('client_mobile_setup') or {}
        all.Tester = all.Tester or {}
        all.Tester[cmd:sub(5)] = true
        g_settings.setNode('client_mobile_setup', all)
    elseif cmd == 'relayout' then
        mobile().relayout()
    end
end
local function poll()
    local v = g_platform.getBrowserConfigString('uiSetupTestCmd') or ''
    local seq, cmd = v:match('^(%d+):(.*)$')
    if seq and seq ~= lastSeq then
        lastSeq = seq
        run(cmd)
    end
    scheduleEvent(poll, 50)
end
function init()
    if (g_platform.getBrowserConfigString('uiSetupTest') or '') == '' then
        return
    end
    g_settings.setNode('client_mobile_setup', {})
    scheduleEvent(function()
        pcall(modules.client_entergame.EnterGame.hidePanels)
        mobile().startLayoutPreview({})
        scheduleEvent(function() state('ready'); poll() end, 1500)
    end, 1000)
end
