-- Test driver for tests/browser/bundle/text-marker.test.js, added to a copy
-- of the bundle by the test, never shipped. Types a text one character at a
-- time into a wrapping text field (as a board's or book's window has) and
-- logs, after each, how long the text and the text drawn are, as
-- "[text-marker-test] {...}". The two only differ by the line breaks added.
local function run()
    local field = g_ui.createWidget('MultilineTextEdit', rootWidget)
    field:setTextWrap(true)
    field:setSize({ width = 280, height = 200 })
    local results = {}
    -- (Latin-1, as the client has its text: Hl, then a-ring, o and a with dots)
    for char in ('Hl\229pl\228\246\228\246\228\229\228\246\229\246\228\220x'):gmatch('.') do
        field:appendText(char)
        results[#results + 1] = string.format('[%d,%d]', #field:getText(), #field:getDisplayedText())
    end
    field:destroy()
    g_logger.info('[text-marker-test] {"lengths":[' .. table.concat(results, ',') .. ']}')
end

function init()
    if (g_platform.getBrowserConfigString('textMarkerTest') or '') == '' then
        return
    end
    scheduleEvent(function()
        local ok, err = pcall(run)
        if not ok then g_logger.error('[text-marker-test] error ' .. tostring(err)) end
    end, 1000)
end
