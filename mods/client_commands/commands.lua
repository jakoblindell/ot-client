-- Chat command suggestions (ot-client#24). At login the server sends the
-- commands this character may use (extended opcode 104, JSON: words,
-- parameters, what it does; data/lib/core/commands.lua on the server).
-- Typing / or ! in the chat shows the matching ones above the chat line;
-- once a command is typed, its row stays with the parameter being typed
-- shown white. Tab or a tap completes the chosen one, Up/Down choose,
-- Escape closes. The server still checks every command when it runs.
-- A command can come with the values its first parameter can be (/town: the
-- towns): once it is typed, the ones that fit are listed under its row.

local COMMANDS_OPCODE = 104
local MAX_ROWS = 6
local ROW_HEIGHT = 46
local VALUE_HEIGHT = 28
local MAX_VALUES = 7

local commands = {}
local list
local textEdit
local matches = {}
local values = {} -- texts to choose from for the command being typed
local selected = 1
local dismissedText -- Escape hides the list until the text changes

local function hide()
    if list then
        list:hide()
    end
    matches = {}
    values = {}
end

-- "<x>, <y>, <z>" with the one being typed (index) white; the commas are
-- typed too. The ones already typed make room for the rest: "..., <y>, <z>"
local function paramsText(command, index)
    if #command.params == 0 then
        return ''
    end
    local first = index or 1
    local parts = { first > 1 and '{..., , #a8a8a8}' or nil }
    for i = first, #command.params do
        local param = command.params[i]
        local color = (i == index) and '#ffffff' or '#a8a8a8'
        table.insert(parts, '{<' .. param .. '>' .. (i < #command.params and ', ' or '') .. ', ' .. color .. '}')
    end
    return table.concat(parts)
end

-- The line under the rows: the keys, or how to type several parameters
local function setHint(currentParam)
    local separate = currentParam and #matches == 1 and #matches[1].params > 1
    list:getChildById('keys'):setText(separate and tr('Put a comma between the values')
        or tr('Tab: complete   Up/Down: choose   Esc: close'))
end

local function place()
    local rows = math.min(MAX_ROWS, #matches)
    list:setHeight(rows * ROW_HEIGHT + math.min(MAX_VALUES, #values) * VALUE_HEIGHT + 18 + list:getPaddingTop() + list:getPaddingBottom())
    list:setWidth(math.min(460, math.max(300, textEdit:getWidth())))
    local pos = textEdit:getPosition()
    list:setPosition({ x = pos.x, y = math.max(0, pos.y - list:getHeight() - 4) })
    list:raise()
end

local complete

local function render(currentParam)
    local rows = list:getChildById('rows')
    rows:destroyChildren()
    for i, command in ipairs(matches) do
        local row = g_ui.createWidget('CommandRow', rows)
        row:getChildById('words'):setText(command.words)
        local params = row:getChildById('params')
        if #command.params > 0 then
            params:setColoredText(paramsText(command, currentParam))
        else
            params:setText('')
        end
        row:getChildById('text'):setText(command.text)
        row:setOn(i == selected and currentParam == nil and #matches > 1)
        row.onClick = function()
            selected = i
            complete()
        end
    end
    for i, value in ipairs(values) do
        local row = g_ui.createWidget('CommandValueRow', rows)
        row:setText(value)
        row:setOn(i == selected)
        row.onClick = function()
            selected = i
            complete()
        end
    end
    place()
    setHint(currentParam)
    list:show()
    -- the chosen row in view
    local scroll = list:getChildById('rowsScroll')
    if #values > 0 then
        local top = (selected - 1) * VALUE_HEIGHT
        if selected == 1 then
            scroll:setValue(0)
        elseif ROW_HEIGHT + top < scroll:getValue() then
            scroll:setValue(ROW_HEIGHT + top)
        elseif top + VALUE_HEIGHT > scroll:getValue() + MAX_VALUES * VALUE_HEIGHT then
            scroll:setValue(top + VALUE_HEIGHT - MAX_VALUES * VALUE_HEIGHT)
        end
        return
    end
    local top = (selected - 1) * ROW_HEIGHT
    if top < scroll:getValue() then
        scroll:setValue(top)
    elseif top + ROW_HEIGHT > scroll:getValue() + MAX_ROWS * ROW_HEIGHT then
        scroll:setValue(top + ROW_HEIGHT - MAX_ROWS * ROW_HEIGHT)
    end
end

-- The values that fit what is typed: names that start with it, then names
-- with it in them; none once one is typed out
local function matchingValues(command, typed)
    typed = typed:lower()
    local starts, contain = {}, {}
    for _, value in ipairs(command.values) do
        local at = value:lower():find(typed, 1, true)
        if value:lower() == typed then
            return {}
        elseif at == 1 then
            table.insert(starts, value)
        elseif at then
            table.insert(contain, value)
        end
    end
    for _, value in ipairs(contain) do
        table.insert(starts, value)
    end
    return starts
end

local function update(text)
    if not textEdit or #commands == 0 then
        return
    end
    if text ~= dismissedText then
        dismissedText = nil
    end
    local first = text:sub(1, 1)
    if dismissedText or (first ~= '/' and first ~= '!') then
        hide()
        return
    end
    local typed, rest = text:match('^(%S+)(.*)$')
    typed = typed or text
    local lower = typed:lower()

    if rest and rest ~= '' then
        -- a command and its parameters: show its row, the current one white
        for _, command in ipairs(commands) do
            if command.words:lower() == lower then
                local previous = values[selected]
                matches = { command }
                values = matchingValues(command, rest:match('^%s*(.*)$'))
                selected = 1
                for i, value in ipairs(values) do
                    if value == previous then
                        selected = i
                    end
                end
                local _, commas = rest:gsub(',', '')
                render(math.min(#command.params, commas + 1))
                return
            end
        end
        hide()
        return
    end

    -- still typing the command: every one that starts with it
    local previous = matches[selected]
    matches = {}
    values = {}
    for _, command in ipairs(commands) do
        if command.words:lower():sub(1, #lower) == lower then
            table.insert(matches, command)
        end
    end
    if #matches == 0 then
        hide()
        return
    end
    selected = 1
    for i, command in ipairs(matches) do
        if command == previous then
            selected = i
        end
    end
    render(nil)
end

complete = function()
    local value = values[selected]
    local command = matches[value and 1 or selected]
    if not command or not textEdit then
        return
    end
    local text = command.words .. (#command.params > 0 and ' ' or '') .. (value or '')
    textEdit:setText(text)
    textEdit:setCursorPos(-1)
    textEdit:focus()
    update(text)
end

local function onKey(key)
    return function()
        if not list or not list:isVisible() then
            return false
        end
        if key == 'Escape' then
            dismissedText = textEdit:getText()
            hide()
            return true
        end
        if key == 'Tab' then
            local command = matches[selected]
            -- a command already typed out: Tab is the console's again
            if #values == 0 and #matches == 1 and textEdit:getText():lower():sub(1, #command.words) == command.words:lower()
                and textEdit:getText():find(' ') then
                return false
            end
            complete()
            return true
        end
        local count = #values > 0 and #values or #matches
        if count < 2 then
            return false
        end
        if key == 'Up' then
            selected = selected > 1 and selected - 1 or count
        else
            selected = selected < count and selected + 1 or 1
        end
        render(#values > 0 and 1 or nil)
        return true
    end
end

-- The texts in a list from the server
local function textList(list)
    local texts = {}
    for _, text in ipairs(type(list) == 'table' and list or {}) do
        if type(text) == 'string' then
            table.insert(texts, text)
        end
    end
    return texts
end

-- JSON, joined from parts when the server splits a long one (ot-server#66)
local function onCommands(protocol, opcode, data)
    if type(data) ~= 'table' or type(data.commands) ~= 'table' then
        return
    end
    commands = {}
    for _, command in ipairs(data.commands) do
        if type(command.words) == 'string' then
            table.insert(commands, {
                words = command.words,
                params = type(command.params) == 'table' and command.params or {},
                text = command.text or '',
                values = textList(command.values),
            })
        end
    end
end

local function onTextChange(widget, text)
    update(text)
end

local function attach()
    local console = modules.game_console
    textEdit = console and console.getConsole and console.getConsole()
    if not textEdit or textEdit.commandsAttached then
        return
    end
    textEdit.commandsAttached = true
    connect(textEdit, { onTextChange = onTextChange })
    for _, key in ipairs({ 'Tab', 'Up', 'Down', 'Escape' }) do
        g_keyboard.bindKeyPress(key, onKey(key), textEdit)
    end
end

-- The hint for what a text field holds; returns it (the UI gallery, which has
-- no chat)
function showFor(edit)
    textEdit = edit
    update(edit:getText())
    return list
end

local function onGameEnd()
    commands = {}
    hide()
end

function init()
    g_ui.importStyle('commands')
    list = g_ui.createWidget('CommandList', rootWidget)
    list:hide()
    ProtocolGame.registerExtendedJSONOpcode(COMMANDS_OPCODE, onCommands)
    connect(g_game, { onGameStart = attach, onGameEnd = onGameEnd })
    attach()
end

function terminate()
    ProtocolGame.unregisterExtendedJSONOpcode(COMMANDS_OPCODE)
    disconnect(g_game, { onGameStart = attach, onGameEnd = onGameEnd })
    if textEdit and textEdit.commandsAttached then
        disconnect(textEdit, { onTextChange = onTextChange })
        for _, key in ipairs({ 'Tab', 'Up', 'Down', 'Escape' }) do
            g_keyboard.unbindKeyPress(key, nil, textEdit)
        end
        textEdit.commandsAttached = nil
    end
    if list then
        list:destroy()
        list = nil
    end
end
