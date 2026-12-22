-- Test driver for tests/browser/bundle/numpad-enter.test.js, added to a copy
-- of the bundle by the test, never shipped: logs each Enter a widget gets
-- that holds the keyboard, bound as the chat binds it.
function init()
    if (g_platform.getBrowserConfigString('numpadEnterTest') or '') == '' then
        return
    end
    scheduleEvent(function()
        local widget = g_ui.createWidget('UIWidget', rootWidget)
        g_keyboard.bindKeyDown('Enter', function() g_logger.info('[numpad-enter-test] enter') end, widget)
        -- (else the login window gets the keys)
        widget:grabKeyboard()
        g_logger.info('[numpad-enter-test] ready')
    end, 1000)
end
