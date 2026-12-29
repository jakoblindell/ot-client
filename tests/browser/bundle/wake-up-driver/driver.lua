-- Test driver for tests/browser/bundle/wake-up.test.js, added to a copy of
-- the bundle by the test, never shipped: writes the settings twice a second
-- with a rising number, as the game does when its page is hidden, and logs
-- the number after the write.
function init()
    if (g_platform.getBrowserConfigString('wakeUpTest') or '') == '' then
        return
    end
    local count = 0
    cycleEvent(function()
        count = count + 1
        g_settings.set('wakeUpTest', 'number-' .. count .. '-')
        g_settings.save()
        g_logger.info('[wake-up-test] ' .. count)
    end, 500)
end
