-- Touch layout for phones and tablets (mobile mode only).
--
-- The game view fills the screen and keeps its 15x11 tiles. Everything else
-- is a separate piece placed around it:
--   - a toolbar along the bottom that shows and hides the panels
--     (equipment, map, skills, battle, VIP, hunt analyzer, containers),
--     each a piece of its own (panels.lua), and opens the hub
--   - health and mana bars
--   - the first action bar as a grid of twelve buttons
--   - a chat button that opens the console over the game view
-- The panels are the existing windows (inventory, minimap, skill window and
-- so on), moved into their pieces, so their modules keep working as usual.

local TOOLBAR_HEIGHT = 44
local TOOLBAR_DIVIDER = 1 + 2 * 2 -- (a divider and its margins)
local GRID_CELL = 44
local GRID_SPACING = 4
-- Round buttons (hotbar slots, chat, P1 and the pencil): the face is made
-- by the engine at the button's exact size ("/generated/circle/..."), so the
-- ring stays smooth at any size (ot-client#66). Gold for the hotbar and
-- chat, silver for the preset and edit buttons; brighter while pressed.
local ROUND_FACES = {
    gold = { ring = 'b08c3c', pressed = 'ffd470' },
    silver = { ring = '9ea3ab', pressed = 'e6e9ee' },
    -- only a ring, a little wider: a slot is ready again (OtReadyFlash)
    ready = { ring = 'ffd470', pressed = 'ffd470', fill = '0', width = 5 },
}
local ROUND_FILL = '141414d7'

-- Real pixels per UI pixel: the interface is drawn at the screen's pixel size
-- on Sharpness High (ot-client#69), so the faces are made that much bigger
local function uiPixelScale()
    local ratio = g_window.getPixelRatio and g_window.getPixelRatio() or 1
    return math.max(1, math.floor(ratio + 0.01))
end

local function roundFacePath(size, face, ring)
    size = size * uiPixelScale()
    -- the ring is 3/48 of the size, as in the old 48 px image
    return string.format('/generated/circle/%d/%.1f/%s/%s', size, size * (face.width or 3) / 48, ring,
        face.fill or ROUND_FILL)
end

-- every button with a round face (to remake them when Sharpness changes)
local roundFaced = setmetatable({}, { __mode = 'k' })

-- Gives a button the round face of the kind ('gold' or 'silver'), and keeps
-- it matched to the button's size when that changes
function setRoundFace(widget, kind)
    widget.roundFace = ROUND_FACES[kind] and kind or 'gold'
    widget.roundFaceSize = nil
    local function apply()
        local size = math.min(widget:getWidth(), widget:getHeight())
        local key = size .. 'x' .. uiPixelScale()
        if size <= 0 or widget.roundFaceSize == key then
            return
        end
        widget.roundFaceSize = key
        local face = ROUND_FACES[widget.roundFace]
        local normal = roundFacePath(size, face, face.ring)
        widget:mergeStyle({ ['image-source'] = normal, ['$pressed'] = { ['image-source'] = roundFacePath(size, face, face.pressed) } })
        widget:setImageSource(normal)
    end
    if not widget.roundFaceHooked then
        widget.roundFaceHooked = true
        connect(widget, { onGeometryChange = apply })
    end
    widget.roundFaceApply = apply
    roundFaced[widget] = true
    apply()
end

-- Remakes the round faces for the screen's pixel size as it is now
local function refreshRoundFaces()
    for widget in pairs(roundFaced) do
        if widget:isDestroyed() then
            roundFaced[widget] = nil
        elseif widget.roundFaceApply then
            widget.roundFaceApply()
        end
    end
end

-- Toolbar entries, left to right: the menu (the hub), then one button per
-- panel (panels.lua), which shows or hides it
local TABS = {
    { id = 'menu', icon = 'menu', tooltip = 'Menu' },
    { id = 'equipment', icon = 'equipment', tooltip = 'Equipment', panel = true },
    { id = 'map', icon = 'map', tooltip = 'Map', panel = true },
    { id = 'skills', icon = 'skills', tooltip = 'Skills', panel = true },
    { id = 'battle', icon = 'battle', tooltip = 'Battle', panel = true },
    { id = 'vip', icon = 'vip', tooltip = 'VIP', panel = true },
    -- the hunt analyzer (client_hunt)
    { id = 'hunt', icon = 'hunt', tooltip = 'Hunt analyzer', panel = true },
    -- the containers window (client_containers)
    { id = 'bag', icon = 'containers', tooltip = 'Containers', panel = true },
}

-- Desktop pieces the touch layout replaces or has no room for
local HIDDEN_WIDGETS = {
    'gameLeftPanel', 'gameLeftExtraPanel', 'gameRightExtraPanel',
    'gameLeftActionPanel', 'gameRightActionPanel', 'lockLeftPanel', 'lockRightPanel', 'lockPanel',
    'gameBottomCooldownPanel', 'bottomSplitter', 'gameTopPanel', 'gameBottomStatsBarPanel',
    'gameSelectLeftColumn', 'gameSelectRightColumn', 'gameSelectRightExtraColumn', 'gameSelectLeftExtraColumn',
    'leftIncreaseSidePanels', 'leftDecreaseSidePanels', 'rightIncreaseSidePanels', 'rightDecreaseSidePanels',
}

-- Interface scale for the screen's shorter side, applied once per profile so
-- it can still be changed in the options: phones 1x, small tablets 1.5x,
-- large tablets 2x (the client's own mobile default is 1.5x everywhere)
local SCALE_KEY = 'client_mobile_scale_applied'
-- Sharpness (ot-client#66): how many screen pixels per CSS pixel the client
-- draws. Normal (1) is the lightest for battery; High follows the screen,
-- up to 2.
local SHARPNESS_KEY = 'sharpness'

function getSharpness()
    local value = tonumber(g_settings.getString(SHARPNESS_KEY))
    if not value and g_platform.getBrowserConfigString then
        -- the deployment's default (client-config.js: sharpness: 2)
        value = tonumber(g_platform.getBrowserConfigString('sharpness'))
    end
    return value == 2 and 2 or 1
end

function setSharpness(value)
    g_settings.set(SHARPNESS_KEY, tostring(value))
    g_settings.save()
    if g_window.setMaxPixelRatio then
        g_window.setMaxPixelRatio(value)
    end
    -- the new pixel ratio applies with the next frame: then remake the faces
    scheduleEvent(refreshRoundFaces, 300)
end

local function applyDefaultScale()
    if g_settings.getBoolean(SCALE_KEY) then
        return
    end
    local options = modules.client_options
    if not options or not options.setOption then
        return
    end
    -- in CSS pixels (the canvas has the Sharpness setting's pixel ratio)
    local ratio = g_window.getPixelRatio and g_window.getPixelRatio() or 1
    local shortSide = math.min(g_window.getWidth(), g_window.getHeight()) / ratio
    -- hudScale option value v gives a scale of max(v / 2 + 0.5, 1)
    local value = shortSide >= 800 and 3 or shortSide >= 600 and 2 or 0
    options.setOption('hudScale', value, true)
    g_settings.set(SCALE_KEY, true)
    g_settings.save()
end

local toolbar, stats, chatButton, editLayoutButton
local presetRow -- the P (hotbar preset) and pencil buttons
local chatVisible = false
local messageNotice
local NOTICE_TIME = 6000 -- ms
local NOTICE_HEIGHT = { portrait = 56, landscape = 84 }
local menuVisible = false
-- The touch layout without a game, as the UI gallery shows it
local previewing = false

function isLayoutPreview()
    return previewing
end

local function gameInterface()
    return modules.game_interface
end

local function findTab(id)
    for _, tab in ipairs(TABS) do
        if tab.id == id then
            return tab
        end
    end
end

-- Equipment as a piece (#124, #273): as on desktop, the slots in the shape of
-- the character with Soul and Cap in the corners, and beside them the fight
-- mode, chase and secure buttons, bigger than a mouse needs.
-- Column by column: how much lower than the helmet it starts, and its slots
local EQUIPMENT_COLUMNS = {
    { top = 15, 'amulet', 'sword', 'ring', 'soulPanel' },
    { top = 0, 'helmet', 'armor', 'legs', 'boots' },
    { top = 15, 'backpack', 'shield', 'tools', 'capacityPanel' },
}
local EQUIPMENT_GAP = 3
local EQUIPMENT_MODE_COLUMNS = { { 'attack', 'balanced', 'defense' }, { 'standPosture', 'followPosture', 'pvp' } }
-- Where that is too tall for the areas beside the game view (a browser's
-- bars take a part of the screen): the slots in two rows of five, touching
-- (compact, see docs/design-language.md), Cap and Soul under them and the
-- buttons in a row at the bottom.
local EQUIPMENT_ROWS = {
    { 'helmet', 'amulet', 'backpack', 'armor', 'sword' },
    { 'shield', 'legs', 'ring', 'tools', 'boots' },
}
local EQUIPMENT_MODES = { 'attack', 'balanced', 'defense', 'standPosture', 'followPosture', 'pvp' }
-- what the side panel shows besides: the size toggle, blessings, purse,
-- the newer servers' PvP modes and stop
local EQUIPMENT_HIDDEN = { 'changeSize', 'blessings', 'purseButton', 'expert', 'whiteHandBox', 'redFistBox',
    'whiteDoveBox', 'yellowHandBox', 'stop' }
local EQUIPMENT_ICONS = {
    attack = 'fightOffensive', balanced = 'fightBalanced', defense = 'fightDefensive',
    standPosture = 'stand', followPosture = 'chase', pvp = 'secure',
}
local EQUIPMENT_PADDING = 4
local EQUIPMENT_LINE = 16 -- the Cap and Soul row
local EQUIPMENT_BUTTON = 20
local EQUIPMENT_FRAME = 17 -- the piece around it: its title bar and edges

local function place(widget, x, y)
    widget:breakAnchors()
    widget:setMargin(0)
    widget:addAnchor(AnchorTop, 'parent', AnchorTop)
    widget:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    widget:setMarginTop(y)
    widget:setMarginLeft(x)
end

-- Soul and Cap: a label over its number (on two lines), or beside it
local function placeEquipmentNumber(box, twoLines)
    local children = box:getChildren()
    local title, value = children[1], children[2]
    if not title or not value then
        return
    end
    title:breakAnchors()
    title:setMargin(0)
    value:breakAnchors()
    value:setMargin(0)
    -- (each as big as its text: a label is taller, and its text sits at the top)
    for _, label in ipairs({ title, value }) do
        label:setTextAlign(AlignCenter)
        label:setTextAutoResize(true)
    end
    if twoLines then
        title:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
        title:addAnchor(AnchorTop, 'parent', AnchorTop)
        title:setMarginTop(1)
        value:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
        value:addAnchor(AnchorBottom, 'parent', AnchorBottom)
    else
        title:addAnchor(AnchorLeft, 'parent', AnchorLeft)
        title:addAnchor(AnchorVerticalCenter, 'parent', AnchorVerticalCenter)
        title:setMarginLeft(4)
        value:addAnchor(AnchorRight, 'parent', AnchorRight)
        value:addAnchor(AnchorVerticalCenter, 'parent', AnchorVerticalCenter)
        value:setMarginRight(4)
    end
end

-- The inventory's widgets the phone does not use, and the look of its
-- buttons in the icon set (#28): white, gold for the one chosen (the
-- inventory disables the chosen mode; the secure button is checked when on)
local function styleEquipment(inventory, slots)
    -- (the large view: the small one shows nothing but conditions)
    inventory:setOn(true)
    local offPanel = inventory:getChildById('offPanel')
    if offPanel then
        offPanel:setVisible(false)
    end
    slots:setVisible(true)
    for _, id in ipairs(EQUIPMENT_HIDDEN) do
        local widget = slots:getChildById(id)
        if widget then
            widget:setVisible(false)
            -- (shown again by its module: kept out of sight)
            widget:setWidth(0)
        end
    end
    for _, id in ipairs(EQUIPMENT_MODES) do
        local button = slots:getChildById(id)
        if button then
            local path = '/images/ui/ot/icons/' .. EQUIPMENT_ICONS[id]
            local chosen = { ['icon-source'] = path .. '_on', ['border-color'] = '#e0b84c' }
            button:mergeStyle({
                ['image-source'] = '', ['background-color'] = '#1c1c1c', ['border-width'] = 1,
                ['border-color'] = '#555555', ['icon-source'] = path, ['icon-size'] = '16 16', ['icon-align'] = 'center',
                ['$pressed'] = { ['image-source'] = '' }, ['$disabled'] = chosen, ['$checked'] = chosen,
            })
        end
    end
end

-- As on desktop. Returns the height.
local function desktopEquipment(slots, cell)
    local x0, y0 = EQUIPMENT_PADDING, EQUIPMENT_PADDING
    local step = cell + EQUIPMENT_GAP
    local height = 4 * step - EQUIPMENT_GAP
    for column, ids in ipairs(EQUIPMENT_COLUMNS) do
        for row, id in ipairs(ids) do
            local widget = slots:getChildById(id)
            if widget then
                local top = ids.top + (row - 1) * step
                place(widget, x0 + (column - 1) * step, y0 + top)
                if id == 'soulPanel' or id == 'capacityPanel' then
                    widget:setSize({ width = cell, height = height - top })
                    placeEquipmentNumber(widget, true)
                end
            end
        end
    end
    -- the buttons in the rest of the width, and under them the status
    -- symbols (hungry, poisoned, in a fight, ...), beside Cap
    local left = x0 + 3 * step + 1
    local room = x0 + 5 * cell - left
    local buttonWidth = math.floor((room - EQUIPMENT_GAP) / 2)
    local symbolsTop = EQUIPMENT_COLUMNS[1].top + 3 * step
    local buttonHeight = math.floor((symbolsTop - 3 * EQUIPMENT_GAP) / 3)
    for column, ids in ipairs(EQUIPMENT_MODE_COLUMNS) do
        for row, id in ipairs(ids) do
            local button = slots:getChildById(id)
            if button then
                place(button, left + (column - 1) * (buttonWidth + EQUIPMENT_GAP), y0 + (row - 1) * (buttonHeight + EQUIPMENT_GAP))
                button:setSize({ width = buttonWidth, height = buttonHeight })
            end
        end
    end
    local symbols = slots:getChildById('icons')
    if symbols then
        place(symbols, left, y0 + symbolsTop)
        symbols:setSize({ width = room, height = height - symbolsTop })
    end
    return y0 + height + EQUIPMENT_PADDING
end

local function compactEquipment(slots, cell)
    local x0, y = EQUIPMENT_PADDING, EQUIPMENT_PADDING
    for _, row in ipairs(EQUIPMENT_ROWS) do
        for column, id in ipairs(row) do
            local widget = slots:getChildById(id)
            if widget then
                place(widget, x0 + (column - 1) * cell, y)
            end
        end
        y = y + cell
    end
    local width = 5 * cell
    -- Cap and Soul side by side, each a label and its number on one line, and
    -- the status symbols (hungry, poisoned, in a fight, ...) in the rest of the
    -- row: a row of their own would not fit above the hotbar
    y = y + 2
    local capWidth, soulWidth = 60, 48
    local symbols = slots:getChildById('icons')
    if symbols then
        place(symbols, x0 + capWidth + soulWidth + 4, y)
        symbols:setSize({ width = width - capWidth - soulWidth - 4, height = EQUIPMENT_LINE })
    end
    for index, id in ipairs({ 'capacityPanel', 'soulPanel' }) do
        local box = slots:getChildById(id)
        if box then
            place(box, x0 + (index - 1) * (capWidth + 2), y)
            box:setSize({ width = index == 1 and capWidth or soulWidth, height = EQUIPMENT_LINE })
            placeEquipmentNumber(box, false)
        end
    end
    y = y + EQUIPMENT_LINE + 3
    local x = x0
    for _, id in ipairs(EQUIPMENT_MODES) do
        local button = slots:getChildById(id)
        if button then
            place(button, x, y)
            button:setSize({ width = EQUIPMENT_BUTTON + 4, height = EQUIPMENT_BUTTON })
            x = x + EQUIPMENT_BUTTON + 4 + 2
        end
    end
    return y + EQUIPMENT_BUTTON + EQUIPMENT_PADDING
end

-- regions: the free areas beside the game view (as for placePanels)
local function layoutEquipment(regions)
    local inventory = gameInterface().getRootPanel():recursiveGetChildById('maininventorypanel')
    local slots = inventory and inventory:getChildById('onPanel')
    if not slots then
        return
    end
    local first = slots:getChildById('helmet')
    local cell = first and first:getWidth() or 34
    local needed = 4 * cell + 3 * EQUIPMENT_GAP + 2 * EQUIPMENT_PADDING + EQUIPMENT_FRAME
    local shape = 'compact'
    for _, region in ipairs(regions) do
        if region.height >= needed then
            shape = 'desktop'
        end
    end
    if inventory.mobileShape == shape then
        return
    end
    if not inventory.mobileShape then
        styleEquipment(inventory, slots)
    end
    inventory.mobileShape = shape
    local height = shape == 'desktop' and desktopEquipment(slots, cell) or compactEquipment(slots, cell)
    inventory.panelHeight = height
    inventory.mobileWidth = 5 * cell + 2 * EQUIPMENT_PADDING
    inventory:mergeStyle({ ['$on'] = { height = height }, ['$!on'] = { height = height } })
    inventory:setHeight(height)
end

-- The bottom bar: a panel's button is boxed while the panel is on the
-- screen, the menu's while the desktop menu is open
local function updateToolbar()
    if not toolbar then
        return
    end
    for _, button in ipairs(toolbar.buttons:getChildren()) do
        local id = button:getId()
        local tab = findTab(id)
        if tab and tab.panel then
            button:setChecked(isPanelShown(id))
        elseif id == 'menu' then
            button:setChecked(menuVisible)
        end
    end
end

-- The top menu (options, logout and the other menu buttons) is hidden
-- unless opened from the toolbar
local function setMenuVisible(visible)
    menuVisible = visible
    local topMenu = modules.client_topmenu
    if not topMenu or not topMenu.getTopMenu then
        return
    end
    if topMenu.getTopMenu():isVisible() == visible then
        return
    end
    if visible then
        topMenu.show()
    else
        topMenu.hide()
    end
end

-- The desktop top menu with every option (the hub's "All options")
function showTopMenu()
    setMenuVisible(true)
    updateToolbar()
end

function selectTab(id)
    if id == 'menu' then
        -- the menu button opens the hub (hub.lua); a second tap closes the
        -- hub or the desktop menu
        if menuVisible then
            setMenuVisible(false)
        elseif isHubOpen() then
            closeHub()
        else
            openHub()
        end
        updateToolbar()
        return
    end
    -- a panel's button shows or hides it
    togglePanel(id)
    -- (a panel opens over the console; the chat button stays on top)
    if chatVisible and chatButton then
        chatButton:raise()
    end
end

-- Unread badge on the chat button, while the chat is closed: what players
-- and channels wrote in tabs not read yet (game_console counts them)
function updateChatBadge()
    local console = modules.game_console
    if not chatButton or not (console and console.getUnread) then
        return
    end
    local count, private = console.getUnread()
    console.updateBadge(chatButton:getChildById('badge'), chatVisible and 0 or count, private, 99)
end

-- The console raises itself when a message arrives or is sent; the chat
-- button sits over it and has to stay on top (it closes the chat)
local function keepChatButtonOnTop()
    if chatVisible and chatButton then
        addEvent(function()
            if chatButton then
                chatButton:raise()
            end
        end)
    end
end

local function hideMessageNotice()
    if messageNotice then
        removeEvent(messageNotice.hideEvent)
        messageNotice:hide()
    end
end

local function setChatVisible(visible)
    chatVisible = visible
    if visible then
        hideMessageNotice()
    end
    -- (showing it marks the tab in front as read)
    gameInterface().getBottomPanel():setVisible(visible)
    updateChatBadge()
    chatButton:setChecked(visible)
    chatButton.icon:setImageSource(visible and '/images/ui/ot/icons/chat_on' or '/images/ui/ot/icons/chat')
    -- The joystick would cover the console
    for _, name in ipairs({ 'game_joystick' }) do
        local module = modules[name]
        if module and module.show and module.hide then
            if visible then
                module.hide()
            else
                module.show()
            end
        end
    end
    if visible then
        local console = gameInterface().getBottomPanel()
        console:raise()
        chatButton:raise()
        -- a window raises itself when it takes the focus (a tap in the
        -- chat): the chat button goes back on top
        if not console.mobileKeepsChatButton then
            console.mobileKeepsChatButton = true
            connect(console, { onFocusChange = function(widget, focused)
                if focused then
                    keepChatButtonOnTop()
                end
            end })
        end
    end
end

-- The message on as many lines as the notice has, then "..."
local function fitNoticeText(message)
    local label = messageNotice:getChildById('text')
    local text = message
    label:setText(text)
    while label:getTextSize().height > label:getHeight() and #text > 3 do
        text = text:sub(1, -4)
        label:setText(text .. '...')
    end
end

-- A private message: a short notice off the game view while the chat is
-- closed, at the top (portrait: the panels' strip; landscape: the left
-- column). While it is open its tabs show it. False without the touch layout.
function showMessageNotice(name, message)
    if not messageNotice then
        return false
    end
    if chatVisible then
        return true
    end
    messageNotice:getChildById('name'):setText(name)
    messageNotice.onClick = function()
        setChatVisible(true)
        modules.game_console.showPrivateMessages(name)
    end
    messageNotice:show()
    messageNotice:raise()
    fitNoticeText((message:gsub('%s+', ' ')))
    removeEvent(messageNotice.hideEvent)
    messageNotice.hideEvent = scheduleEvent(hideMessageNotice, NOTICE_TIME)
    return true
end

local function updateStats()
    local player = g_game.getLocalPlayer()
    if not player or not stats then
        return
    end
    local function set(bar, value, max)
        local width = bar:getWidth() - 2
        local filled = max > 0 and math.floor(width * math.min(value, max) / max) or 0
        bar.fill:setWidth(filled)
        -- (a fill narrower than its rounded ends cannot be drawn)
        bar.fill:setVisible(filled >= 10)
        bar.text:setText(value .. ' / ' .. max)
    end
    set(stats.health, player:getHealth(), player:getMaxHealth())
    set(stats.mana, player:getMana(), player:getMaxMana())
end

-- The first action bar becomes a grid (four columns) beside the game view
-- Round touch buttons: the slot frame becomes a circle and the item, spell
-- or action icon sits in its middle
function makeRound(button)
    if button.mobileRound then
        return
    end
    button.mobileRound = true
    setRoundFace(button, 'gold')
    -- the cooldown's sweep and its flash at the end follow the circle
    if button.cooldown then
        button.cooldown:setRound(true)
    end
    if button.ready then
        button.ready:setOn(true)
        setRoundFace(button.ready, 'ready')
    end
    local item = button.item or button:getChildById('item')
    if item then
        -- The square slot frame of the item widget is replaced by the circle
        item:mergeStyle({ ['$on'] = { ['image-source'] = '' }, ['$!on'] = { ['image-source'] = '' } })
        item:setImageSource('')
        item:breakAnchors()
        item:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
        item:addAnchor(AnchorVerticalCenter, 'parent', AnchorVerticalCenter)
        item:setSize({ width = 34, height = 34 })
    end
end

local PRESET_ROW_HEIGHT = 40

-- An action bar as a grid of round buttons showing `slots` slots, `cell`
-- pixels each (GRID_CELL by default)
local function gridBar(bar, columns, slots, cell)
    cell = cell or GRID_CELL
    local tabBar = bar.tabBar
    if not tabBar.mobileGrid then
        tabBar.mobileGrid = true
        bar.showAllButtons = true
        local layout = UIGridLayout.create(tabBar)
        layout:setCellSize({ width = GRID_CELL, height = GRID_CELL })
        layout:setCellSpacing(GRID_SPACING)
        tabBar:setLayout(layout)
        tabBar:breakAnchors()
        tabBar:fill('parent')
        tabBar:setMargin(3)
        bar:setImageSource('')
        for _, id in ipairs({ 'prevPanel', 'nextPanel' }) do
            local slider = bar:getChildById(id)
            if slider then
                slider:setVisible(false)
            end
        end
    end
    tabBar:getLayout():setNumColumns(columns)
    tabBar:getLayout():setCellSize({ width = cell, height = cell })
    bar.gridSlots = slots
    -- Empty slots are placeholders until shown: make the shown ones real
    -- buttons first, so they get the round look too
    for index = 1, slots do
        local button = tabBar:getChildByIndex(index)
        if button and not button.item then
            modules.game_actionbar.updateButton(button)
        end
    end
    local iconSize = math.min(34, cell - 8)
    for _, button in ipairs(tabBar:getChildren()) do
        if button.item then
            makeRound(button)
            button.item:setSize({ width = iconSize, height = iconSize })
        end
    end
    local rows = math.max(1, math.ceil(slots / columns))
    -- (the bar's own padding too: without it the last row's bottom is cut)
    local height = rows * (cell + GRID_SPACING) - GRID_SPACING + 6 + bar:getPaddingTop() + bar:getPaddingBottom()
    -- The bar style sets its height whenever it is switched on
    bar:mergeStyle({ ['$on'] = { height = height } })
    bar:setHeight(height)
    return height
end

-- The hotbar beside (landscape) or below (portrait) the game view: the main
-- hotbar (action bar 1) is always 9 slots, 3x3, with the extra rows of 3
-- (action bars 2 and 3, Hotbar settings) on top of it. The slots get
-- smaller to fit the room, never fewer.
local HOTBAR_COLUMNS = 3
local HOTBAR_SLOTS = 9
local MIN_CELL = 28

-- The extra rows the player turned on
local function wantedExtraRows()
    local actionBars = modules.game_actionbar and modules.game_actionbar.actionBars
    local settings = hotbarSettings()
    local count = 0
    for _, n in ipairs({ 2, 3 }) do
        local extra = actionBars and actionBars[n]
        if extra and extra.tabBar and ((n == 2 and settings.extra1) or (n == 3 and settings.extra2)) then
            count = count + 1
        end
    end
    return count
end

-- The size of the hotbar with slots of `cell` pixels: width and height
-- (the grid, the extra rows and the gaps between them)
local function hotbarSize(cell)
    local actionBars = modules.game_actionbar and modules.game_actionbar.actionBars
    local bar = actionBars and actionBars[1]
    local padding = bar and bar:getPaddingTop() + bar:getPaddingBottom() or 0
    local extras = wantedExtraRows()
    local frame = 6 + padding
    local rows = math.ceil(HOTBAR_SLOTS / HOTBAR_COLUMNS)
    local width = HOTBAR_COLUMNS * (cell + GRID_SPACING) - GRID_SPACING + 6
    local height = rows * (cell + GRID_SPACING) - GRID_SPACING + frame + extras * (cell + frame + 4)
    return width, height
end

-- The largest slot (up to the normal size) with which the hotbar fits
-- width x height
local function fittingCell(width, height)
    local cell = GRID_CELL
    while cell > MIN_CELL do
        local w, h = hotbarSize(cell)
        if w <= width and h <= height then
            break
        end
        cell = cell - 1
    end
    return cell
end

-- Lays out the hotbar to fit width x height (at the player's size, + and -
-- in the layout editor). Returns its width.
local function setActionGrid(availableWidth, availableHeight)
    local actionBars = modules.game_actionbar and modules.game_actionbar.actionBars
    local bar = actionBars and actionBars[1]
    if not bar or not bar.tabBar then
        return 0
    end
    local settings = hotbarSettings()
    local cell = math.max(MIN_CELL, math.floor(fittingCell(availableWidth, availableHeight) * getPieceScale('grid')))
    local panel = bar:getParent()

    -- Extra hotbars: bars 2 and 3, 3 slots each, above the main one
    for index, n in ipairs({ 2, 3 }) do
        local extra = actionBars[n]
        local wanted = (n == 2 and settings.extra1) or (n == 3 and settings.extra2)
        if extra and extra.tabBar then
            if wanted then
                if not extra.mobileShown then
                    -- Shown here only; the desktop setting stays as it was
                    modules.game_actionbar.setupActionBar(n)
                    extra.mobileShown = true
                end
                extra:setVisible(true)
                extra:setOn(true)
                modules.game_actionbar.addActiveActionBar(extra)
                gridBar(extra, HOTBAR_COLUMNS, HOTBAR_COLUMNS, cell)
                panel:moveChildToIndex(extra, index)
            elseif extra.mobileShown then
                extra.mobileShown = nil
                extra:setVisible(false)
                extra:setOn(false)
                modules.game_actionbar.removeActiveActionBar(extra)
            end
        end
    end
    panel:moveChildToIndex(bar, #panel:getChildren())

    -- (slots 10 and up keep what is assigned to them, not shown)
    gridBar(bar, HOTBAR_COLUMNS, math.min(HOTBAR_SLOTS, #bar.tabBar:getChildren()), cell)
    return (hotbarSize(cell)), cell
end

-- Portrait (ot-client#172): P, the pencil and the chat button in a column
-- between the joystick and the hotbar, so the area below the game view
-- needs no row above the hotbar. Used when the joystick and the hotbar (its
-- slots at least MIN_CELL) fit beside it; otherwise they stay in a row
-- above the hotbar. A hotbar the player placed keeps the arrangement it was
-- placed with (`col` in its saved entry: edit.lua).
local COLUMN_BUTTON = 40 -- (P, the pencil and chat)
local COLUMN_GAP = 8 -- the least room on each side of it
local middleColumn = false

function isHotbarColumn()
    return presetRow ~= nil and presetRow.besideHotbar == true
end

local function wantMiddleColumn(portrait, width, keypad)
    if not portrait then
        return false
    end
    local saved = getSavedPiece('grid')
    if saved and saved.x and not saved.col then
        return false
    end
    local joystickWidth = keypad and keypad:isVisible() and keypad:getWidth() or 0
    local hotbarWidth = hotbarSize(MIN_CELL)
    return joystickWidth + 2 * COLUMN_GAP + COLUMN_BUTTON + hotbarWidth + 6 <= width
end

-- The gap between the column's buttons: lined up with the
-- 3x3's rows when they are far enough apart
local function columnSpacing(cell)
    return math.max(4, cell + GRID_SPACING - COLUMN_BUTTON)
end

-- Game view size (ot-client#26): the default layout keeps the game view
-- clear, with the pieces in the areas around it (the player may put them
-- over it: edit.lua). Landscape: the view fills the height
-- and each side column gets at least `column` of the width (the view
-- shrinks if needed). Portrait: the view's share of the width.
local setupOfferReady = false -- (the UI setup may be offered: logged in a while)
local VIEW_SIZE_SETTING = 'client_mobile_view_size'
local moduleColumnWidth -- (getModuleColumnWidth)
-- `panels`: the columns are at least a side panel wide (equipment, battle
-- list), so panels open beside the view; Large lets them cover its edges
VIEW_SIZES = {
    { id = 'large', text = 'Large', column = 0.14, width = 1 },
    { id = 'medium', text = 'Medium', column = 0.22, width = 1, panels = true },
    { id = 'small', text = 'Small', column = 0.28, width = 0.85, panels = true },
}
local SIDE_PANEL_WIDTH = 176
-- Landscape: the room kept for panels at the top of the right column, above
-- the hotbar; the gap between the panels and the screen's edges
LANDSCAPE_PANEL_ROOM = 140
-- Portrait: the strip above the game view for panels, and the least the
-- joystick and hotbar below it keep
local PORTRAIT_STRIP = 174
local PORTRAIT_CONTROLS = 150
local PANEL_MARGIN = 2

local function viewSize()
    local id = g_settings.getString(VIEW_SIZE_SETTING)
    for _, size in ipairs(VIEW_SIZES) do
        if size.id == id then
            return size
        end
    end
    return VIEW_SIZES[2]
end

function getViewSize()
    return viewSize().id
end

function setViewSize(id)
    g_settings.set(VIEW_SIZE_SETTING, id)
    g_settings.save()
    relayout()
end

local function layout()
    local gi = gameInterface()
    local root = gi.getRootPanel()
    if not toolbar or not root then
        return
    end
    local width, height = root:getWidth(), root:getHeight()
    local portrait = height > width

    if not menuVisible then
        setMenuVisible(false)
    end

    for _, id in ipairs(HIDDEN_WIDGETS) do
        local widget = root:getChildById(id)
        if widget then
            widget:setVisible(false)
        end
    end

    -- Game view: the whole 15x11 view, clear of the pieces in their default
    -- places (ot-client#26).
    -- Landscape: between the two side columns. Portrait: centred
    -- between the top and the toolbar, with the areas above and below it.
    -- The widget is exactly the view, so its rect is the area to keep clear.
    local map = gi.getMapPanel()
    local size = viewSize()
    map:breakAnchors()
    map:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
    map:addAnchor(AnchorTop, 'parent', AnchorTop)
    map:setMarginLeft(0)
    map:setMarginRight(0)
    map:setMarginBottom(0)
    local available = height - TOOLBAR_HEIGHT
    local statsRow = stats:getHeight() + 12
    local mapWidth, mapHeight, mapTop
    if portrait then
        mapWidth = math.floor(width * size.width)
        mapHeight = math.floor(mapWidth * 11 / 15)
        local room = available - mapHeight - statsRow
        -- the area above (containers, equipment) a little smaller than the
        -- one below (bars, joystick, hotbar)
        mapTop = math.max(0, math.floor(room * 0.45))
        -- room for the panels' strip (equipment is the tallest), unless the
        -- controls below would get too little
        mapTop = math.max(mapTop, math.min(PORTRAIT_STRIP, room - PORTRAIT_CONTROLS))
        -- the joystick and the whole hotbar (3x3 and its extra rows, at the
        -- normal slot size) under the bars come first: the strip gives way
        local keypad = modules.game_joystick and modules.game_joystick.getPanel and modules.game_joystick.getPanel()
        local joystickHeight = keypad and keypad:isVisible() and keypad:getHeight() or 0
        local _, hotbarHeight = hotbarSize(GRID_CELL)
        local controls
        middleColumn = wantMiddleColumn(portrait, width, keypad)
        if middleColumn then
            -- (P, the pencil and chat beside the hotbar: no row above it)
            local columnHeight = 3 * COLUMN_BUTTON + 2 * columnSpacing(GRID_CELL)
            controls = math.max(joystickHeight, hotbarHeight, columnHeight) + 6
        else
            controls = math.max(joystickHeight + 6, PRESET_ROW_HEIGHT + 4 + hotbarHeight + 6)
        end
        mapTop = math.max(0, math.min(mapTop, room - controls))
    else
        middleColumn = false
        local column = math.floor(width * size.column)
        if size.panels then
            -- room for a side panel (equipment, battle list), within reason
            column = math.max(column, math.min(SIDE_PANEL_WIDTH + 6, math.floor(width * 0.32)))
        end
        column = math.max(column, math.ceil((width - available * 15 / 11) / 2))
        mapWidth = width - 2 * column
        mapHeight = math.min(available, math.floor(mapWidth * 11 / 15))
        mapWidth = math.floor(mapHeight * 15 / 11)
        -- (centred when the columns, not the height, set its size)
        mapTop = math.floor((available - mapHeight) / 2)
    end
    map:setMarginTop(mapTop)
    map:setSize({ width = mapWidth, height = mapHeight })
    -- What it shows comes after its place: each of these measures the view
    -- again where the widget is now. Set while it is elsewhere, the view is
    -- drawn there until the next change (ot-client#269).
    -- (the mobile default crops the view)
    map:setKeepAspectRatio(true)
    map:setLimitVisibleRange(false)
    map:setZoom(11)
    map:setVisibleDimension({ width = 15, height = 11 })
    -- The side columns in landscape
    local side = portrait and width or math.floor((width - mapWidth) / 2)
    moduleColumnWidth = side

    -- Bottom bar: its buttons centred in portrait, on the right in landscape
    -- with the health and mana bars on their left
    local buttons = toolbar:getChildById('buttons')
    -- narrower buttons when they do not all fit (portrait at a big
    -- interface size)
    local buttonWidth = math.min(46, math.floor((width - 8 - (#TABS - 1) * TOOLBAR_DIVIDER) / #TABS) - 4)
    local buttonsWidth = 0
    for _, button in ipairs(buttons:getChildren()) do
        if button:getStyleName() ~= 'MobileToolbarDivider' then
            button:setWidth(buttonWidth)
        end
        buttonsWidth = buttonsWidth + button:getWidth() + button:getMarginLeft() + button:getMarginRight()
    end
    buttons:breakAnchors()
    buttons:addAnchor(AnchorVerticalCenter, 'parent', AnchorVerticalCenter)
    if portrait then
        buttons:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
        buttons:setMarginRight(0)
    else
        buttons:addAnchor(AnchorRight, 'parent', AnchorRight)
        buttons:setMarginRight(8)
    end

    -- Health and mana side by side: in the bottom bar (landscape) or right
    -- under the game view (portrait)
    stats:breakAnchors()
    stats:setMargin(0)
    stats:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    stats:setMarginLeft(8)
    if portrait then
        stats:addAnchor(AnchorTop, 'parent', AnchorTop)
        stats:addAnchor(AnchorRight, 'parent', AnchorRight)
        stats:setMarginTop(mapTop + mapHeight + 6)
        stats:setMarginRight(8)
    else
        stats:addAnchor(AnchorVerticalCenter, 'mobileToolbar', AnchorVerticalCenter)
        stats:setWidth(math.max(120, math.min(460, width - buttonsWidth - 24)))
    end
    updateStats()

    -- Joystick: bottom left, above the toolbar. Look/use/attack/follow are
    -- not shown (ot-client#26): a tap on the game does the obvious thing and
    -- a long press opens the menu with the rest
    local keypad = modules.game_joystick and modules.game_joystick.getPanel and modules.game_joystick.getPanel()
    -- (anchored again each time: the layout editor moves them by position,
    -- and a reset puts them back here)
    if keypad then
        -- as wide as its column at most (unless the player sized it)
        local fit = (side - 8) / getPieceBaseSize(keypad).width
        pieceDefaultScales.joystick = (not portrait and fit < 1) and math.floor(fit * 20) / 20 or nil
        keypad:breakAnchors()
        keypad:addAnchor(AnchorBottom, 'parent', AnchorBottom)
        keypad:addAnchor(AnchorLeft, 'parent', AnchorLeft)
        keypad:setMarginBottom(TOOLBAR_HEIGHT)
    end
    if modules.game_shortcuts and modules.game_shortcuts.hide then
        modules.game_shortcuts.hide()
    end

    -- Hotbar: bottom right, above the bottom bar, with P (presets), the
    -- pencil and the chat button in a row above it. Landscape: in the right
    -- column, below the place the equipment opens in. Portrait: in the area
    -- below the game view, right of the joystick, with P, the pencil and
    -- chat in a column between them (or in the row when it does not fit).
    local actionPanel = root:getChildById('gameBottomActionPanel')
    local chatBeside = true
    if actionPanel then
        local topRow = math.max(PRESET_ROW_HEIGHT, chatButton:getHeight()) + 4
        local joystickWidth = keypad and keypad:isVisible() and keypad:getWidth() or 0
        local gridWidth, gridHeight, cell
        if middleColumn then
            gridWidth = width - joystickWidth - 2 * COLUMN_GAP - COLUMN_BUTTON - 6
            gridHeight = available - (mapTop + mapHeight + statsRow) - 6
        elseif portrait then
            gridWidth = width - joystickWidth - 16
            gridHeight = available - (mapTop + mapHeight + statsRow) - topRow - 6
        else
            -- (the top of the column is kept for panels)
            gridWidth = side - 6
            gridHeight = available - LANDSCAPE_PANEL_ROOM - topRow - 6
        end
        gridWidth, cell = setActionGrid(gridWidth, gridHeight)
        -- the chat button fits beside P and the pencil
        chatBeside = gridWidth >= 84 + 3 + 6 + chatButton:getWidth()
        actionPanel:breakAnchors()
        actionPanel:addAnchor(AnchorRight, 'parent', AnchorRight)
        actionPanel:addAnchor(AnchorBottom, 'mobileToolbar', AnchorTop)
        actionPanel:setMarginRight(6)
        actionPanel:setMarginBottom(6)
        actionPanel:setWidth(gridWidth)

        if not presetRow then
            presetRow = createHotbarPresetRow(root, actionPanel)
        end
        presetRow:breakAnchors()
        presetRow:setMargin(0)
        presetRow.besideHotbar = middleColumn and cell ~= nil
        if presetRow.besideHotbar then
            -- P over the pencil, left of the hotbar: centred between the
            -- joystick and the slots (inside the bar's 3 px frame), with
            -- chat under them, the three lined up with the 3x3's rows
            local spacing = columnSpacing(cell)
            presetRow.columnSpacing = spacing
            presetRow:setLayout(UIVerticalLayout.create(presetRow))
            presetRow:getLayout():setSpacing(spacing)
            presetRow:setSize({ width = COLUMN_BUTTON, height = 2 * COLUMN_BUTTON + spacing })
            local gap = (width - 6 - gridWidth + 3) - joystickWidth
            presetRow:addAnchor(AnchorRight, actionPanel:getId(), AnchorLeft)
            presetRow:setMarginRight(math.ceil((gap - COLUMN_BUTTON) / 2) - 3)
            -- the column's middle on the 3x3's middle (the extra rows are
            -- above it)
            local actionBars = modules.game_actionbar.actionBars
            local bar = actionBars and actionBars[1]
            local barHeight = bar and bar:getHeight() or 0
            local columnHeight = 3 * COLUMN_BUTTON + 2 * spacing
            presetRow:addAnchor(AnchorBottom, actionPanel:getId(), AnchorBottom)
            presetRow:setMarginBottom(math.floor((barHeight - columnHeight) / 2) + COLUMN_BUTTON + spacing)
        else
            presetRow:setLayout(UIHorizontalLayout.create(presetRow))
            presetRow:getLayout():setSpacing(4)
            presetRow:setSize({ width = 84, height = 40 })
            presetRow:addAnchor(AnchorBottom, actionPanel:getId(), AnchorTop)
            presetRow:addAnchor(AnchorLeft, actionPanel:getId(), AnchorLeft)
            presetRow:setMarginBottom(4)
            presetRow:setMarginLeft(3)
        end
        presetRow:raise()
        actionPanel:setVisible(true)
        actionPanel:raise()
        if modules.game_actionbar.updateVisibleWidgets then
            modules.game_actionbar.updateVisibleWidgets()
        end
    end

    -- Chat button: right of P and the pencil, above the hotbar; the console
    -- opens over the game view
    chatButton:breakAnchors()
    chatButton:setMargin(0)
    if actionPanel and presetRow and presetRow.besideHotbar then
        -- (under P and the pencil, in the column beside the hotbar)
        chatButton:addAnchor(AnchorTop, presetRow:getId(), AnchorBottom)
        chatButton:addAnchor(AnchorHorizontalCenter, presetRow:getId(), AnchorHorizontalCenter)
        chatButton:setMarginTop(presetRow.columnSpacing)
    elseif actionPanel and presetRow and not chatBeside and portrait then
        -- (a narrow hotbar has no room beside P and the pencil: left of
        -- them, in the room beside the joystick; above them it would reach
        -- the health and mana bars)
        chatButton:addAnchor(AnchorRight, presetRow:getId(), AnchorLeft)
        chatButton:addAnchor(AnchorVerticalCenter, presetRow:getId(), AnchorVerticalCenter)
        chatButton:setMarginRight(6)
    elseif actionPanel and presetRow and not chatBeside then
        -- (above P and the pencil, at the right edge: a narrow hotbar has
        -- no room beside them)
        chatButton:addAnchor(AnchorRight, 'parent', AnchorRight)
        chatButton:addAnchor(AnchorBottom, presetRow:getId(), AnchorTop)
        chatButton:setMarginRight(8)
        chatButton:setMarginBottom(4)
    elseif actionPanel and presetRow then
        -- (beside the pencil)
        chatButton:addAnchor(AnchorLeft, presetRow:getId(), AnchorRight)
        chatButton:addAnchor(AnchorBottom, actionPanel:getId(), AnchorTop)
        chatButton:setMarginLeft(6)
        chatButton:setMarginBottom(4)
    else
        chatButton:addAnchor(AnchorRight, 'parent', AnchorRight)
        chatButton:addAnchor(AnchorBottom, 'mobileToolbar', AnchorTop)
        chatButton:setMarginBottom(6)
    end

    local console = gi.getBottomPanel()
    console:breakAnchors()
    console:addAnchor(AnchorBottom, 'mobileToolbar', AnchorTop)
    console:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    console:addAnchor(AnchorRight, 'parent', AnchorRight)
    console:setMargin(0)
    console:setHeight(math.floor((height - TOOLBAR_HEIGHT) * (portrait and 0.4 or 0.5)))
    console:setVisible(chatVisible)
    -- the tabs get the room of the buttons that do nothing here (the chat
    -- button shows and hides the chat; there is no room for a second pane)
    local chat = modules.game_console.consolePanel
    for _, id in ipairs({ 'extendedViewDraggable', 'extendedViewHide', 'exivaOption', 'readOnlyButton' }) do
        local button = chat:getChildById(id)
        button:setWidth(0)
        button:hide()
    end

    -- The panels (panels.lua): in the free areas off the game view. Portrait:
    -- the strip above it. Landscape: the tops of the side columns, above
    -- the joystick (left) and the hotbar (right).
    local rootRect = root:getRect()
    local regions = {}
    if portrait then
        table.insert(regions, { x = rootRect.x + PANEL_MARGIN, y = rootRect.y + PANEL_MARGIN,
            width = width - 2 * PANEL_MARGIN, height = mapTop - 2 * PANEL_MARGIN })
    else
        local mapLeft = math.floor((width - mapWidth) / 2)
        local joystickHeight = 0
        if keypad and keypad:isVisible() then
            joystickHeight = math.floor(getPieceBaseSize(keypad).height * getPieceScale('joystick'))
        end
        table.insert(regions, { x = rootRect.x + PANEL_MARGIN, y = rootRect.y + PANEL_MARGIN,
            width = mapLeft - 2 * PANEL_MARGIN, height = available - joystickHeight - 3 * PANEL_MARGIN })
        table.insert(regions, { x = rootRect.x + mapLeft + mapWidth + PANEL_MARGIN, y = rootRect.y + PANEL_MARGIN,
            width = width - mapLeft - mapWidth - 2 * PANEL_MARGIN, height = LANDSCAPE_PANEL_ROOM - PANEL_MARGIN })
    end
    -- the notice of a private message: at the top of the first of them, over
    -- the toolbar when a tall hotbar left no strip
    local noticeHeight = portrait and NOTICE_HEIGHT.portrait or NOTICE_HEIGHT.landscape
    messageNotice:breakAnchors()
    messageNotice:setMargin(0)
    messageNotice:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    messageNotice:setMarginLeft(PANEL_MARGIN)
    messageNotice:setSize({ width = regions[1].width, height = noticeHeight })
    if regions[1].height >= noticeHeight then
        messageNotice:addAnchor(AnchorTop, 'parent', AnchorTop)
        messageNotice:setMarginTop(PANEL_MARGIN)
    else
        messageNotice:addAnchor(AnchorBottom, 'parent', AnchorBottom)
    end
    layoutEquipment(regions)
    placePanels(regions)
    updateToolbar()
    if chatVisible then
        console:raise()
    end
    chatButton:raise()
    toolbar:raise()
    stats:raise()
    -- the hotbar and P and the pencil on top of it are never under the bars
    -- (a player may put them next to each other)
    if actionPanel then
        actionPanel:raise()
    end
    if presetRow then
        presetRow:raise()
    end
    -- (the containers window fits its columns to the area's width)
    if modules.client_containers and modules.client_containers.relayout then
        modules.client_containers.relayout()
    end

    -- Positions the player chose in edit mode (edit.lua)
    applySavedLayout()
    -- the first-login setup (setup.lua): pieces still to place stay hidden,
    -- and a new orientation is offered the setup
    applySetupVisibility()
    if setupOfferReady then
        addEvent(offerUiSetup)
    end
end

-- A button another mod puts on the toolbar (client_updates): an icon from
-- /images/ui/ot/icons/, drawn gold. Returns nil without the touch layout.
function addToolbarButton(id, icon, tooltip, onClick)
    if not toolbar then
        return nil
    end
    local button = toolbar.buttons:getChildById(id) or g_ui.createWidget('MobileToolbarButton', toolbar.buttons)
    button:setId(id)
    button:setIcon('/images/ui/ot/icons/' .. icon .. '_on')
    button:setTooltip(tooltip)
    button.onClick = onClick
    relayout()
    return button
end

function removeToolbarButton(id)
    local button = toolbar and toolbar.buttons:getChildById(id)
    if button then
        button:destroy()
        relayout()
    end
end

function relayout()
    layout()
end

-- The width of the areas beside the game view (landscape) or of the screen
-- (portrait): pieces such as the containers window fit themselves to it
function getModuleColumnWidth()
    return moduleColumnWidth
end

-- The pieces edit mode can move, by name (the health and mana bars are
-- not one: they stay where the layout puts them)
function getMovableWidgets()
    local root = gameInterface().getRootPanel()
    local widgets = { chat = chatButton }
    widgets.grid = root and root:getChildById('gameBottomActionPanel')
    widgets.joystick = modules.game_joystick and modules.game_joystick.getPanel and modules.game_joystick.getPanel()
    -- the panels on the screen (panels.lua; the containers window among them)
    for _, piece in ipairs(getPanelPieces()) do
        widgets[piece.key] = getPanelWidget(piece.panel)
    end
    -- (the first-login setup places the containers window, shown or not)
    if not widgets.containers and isUiSetupRunning() then
        widgets.containers = modules.client_containers and modules.client_containers.getWindow
            and modules.client_containers.getWindow()
    end
    return widgets
end

function refreshStats()
    updateStats()
end

-- Edit mode needs the pieces in view: no menu or chat over them (the
-- panels on the screen are pieces too)
function onEditLayoutChange(active)
    if editLayoutButton then
        editLayoutButton:setOn(active)
    end
    if active then
        setMenuVisible(false)
        updateToolbar()
        setChatVisible(false)
    end
end

local function onGameEnd()
    stopGameInfo()
    hideMessageNotice()
    setupOfferReady = false
    -- (a dropped connection being reconnected takes the setup up again)
    stopUiSetup(modules.client_reconnect and modules.client_reconnect.willReconnect())
    closeOutfitSheet()
    stopEditLayout()
    setHotbarEditing(false)
end

local function onGameStart()
    setMenuVisible(false)
    -- the panels this character had open
    loadOpenedPanels()
    settlePanels(1200)
    startGameInfo()
    if modules.game_actionbar then
        modules.game_actionbar.ActionBarAssignSheet = openHotbarSheet
    end
    -- The console module adds its own chat toggles over the game view
    if modules.game_console and modules.game_console.destroyButtonChat then
        modules.game_console.destroyButtonChat()
    end
    setChatVisible(false)
    -- Presets and hotbar settings are per character
    refreshHotbarPresetRow()
    hideMessageNotice()
    updateChatBadge()
    -- The other modules lay themselves out on game start as well (the
    -- action bar rebuilds its buttons a little later)
    scheduleEvent(layout, 200)
    scheduleEvent(layout, 800)
    -- once the pieces are in place: the UI setup, the first time
    setupOfferReady = false
    scheduleEvent(function()
        setupOfferReady = true
        offerUiSetup()
    end, 1500)
end


function init()
    initTouchMode()
    -- every browser, touch or not
    if g_window.setMaxPixelRatio then
        g_window.setMaxPixelRatio(getSharpness())
    end
    if not g_platform.isMobile() then
        -- desktop: only the hub, from the top menu (desktophub.lua)
        initDesktopHub()
        return
    end
    applyDefaultScale()
    g_ui.importStyle('mobile')
    g_ui.importStyle('hotbar_sheet')
    g_ui.importStyle('hub')
    g_ui.importStyle('outfit')
    initTap()
    -- Long press on a hotbar slot opens the touch sheet instead of the menu
    if modules.game_actionbar then
        modules.game_actionbar.ActionBarAssignSheet = openHotbarSheet
    end
    local root = gameInterface().getRootPanel()
    -- The areas around the game view: the dark stone of the panels, tiled
    -- (the game view draws over it)
    root:setImageSource('/images/ui/background_dark')
    root:setImageRepeated(true)

    toolbar = g_ui.createWidget('MobileToolbar', root)
    toolbar:setId('mobileToolbar')
    toolbar:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    toolbar:addAnchor(AnchorRight, 'parent', AnchorRight)
    toolbar:addAnchor(AnchorBottom, 'parent', AnchorBottom)
    toolbar:setHeight(TOOLBAR_HEIGHT)
    for _, tab in ipairs(TABS) do
        -- the menu: a stone button; the panels' buttons with a thin line
        -- between them
        if tab.id ~= 'menu' then
            g_ui.createWidget('MobileToolbarDivider', toolbar.buttons)
        end
        local button = g_ui.createWidget(tab.id == 'menu' and 'MobileToolbarMenuButton' or 'MobileToolbarButton',
            toolbar.buttons)
        button:setId(tab.id)
        -- (white; boxed while its panel is on the screen)
        button:setIcon('/images/ui/ot/icons/' .. tab.icon)
        button:setTooltip(tr(tab.tooltip))
        button.onClick = function()
            selectTab(tab.id)
        end
    end

    stats = g_ui.createWidget('MobileStats', root)
    stats:setId('mobileStats')

    chatButton = g_ui.createWidget('MobileChatButton', root)
    setRoundFace(chatButton, 'gold')
    chatButton:setId('mobileChatButton')
    chatButton.onClick = function()
        setChatVisible(not chatVisible)
    end

    messageNotice = g_ui.createWidget('MobileMessageNotice', root)
    messageNotice:setId('mobileMessageNotice')

    -- In the menu (top menu): move and resize the pieces of this layout
    editLayoutButton = modules.client_topmenu.addTopRightToggleButton('mobileEditLayoutButton',
        tr('Edit layout'), '/mods/client_mobile/images/edit_layout', toggleEditLayout)

    connect(root, { onGeometryChange = layout })
    connect(g_game, { onGameStart = onGameStart, onGameEnd = onGameEnd, onTalk = keepChatButtonOnTop })
    connect(LocalPlayer, { onHealthChange = updateStats, onManaChange = updateStats })
    if g_game.isOnline() then
        onGameStart()
    end
end

function terminate()
    terminateTouchMode()
    terminateDesktopHub()
    if not toolbar then
        return
    end
    local root = gameInterface().getRootPanel()
    root:setImageSource('')
    disconnect(root, { onGeometryChange = layout })
    disconnect(g_game, { onGameStart = onGameStart, onGameEnd = onGameEnd, onTalk = keepChatButtonOnTop })
    stopEditLayout()
    if editLayoutButton then
        editLayoutButton:destroy()
        editLayoutButton = nil
    end
    disconnect(LocalPlayer, { onHealthChange = updateStats, onManaChange = updateStats })
    if modules.game_actionbar then
        modules.game_actionbar.ActionBarAssignSheet = nil
    end
    closeHotbarSheet()
    closeHub()
    destroyHotbarPresetRow()
    presetRow = nil
    terminateTap()
    stopGameInfo()
    terminatePanels()
    toolbar:destroy()
    stats:destroy()
    chatButton:destroy()
    hideMessageNotice()
    messageNotice:destroy()
    toolbar, stats, chatButton, messageNotice = nil, nil, nil, nil
end

-- The touch layout without a game (the UI gallery, tools/ui-gallery): the
-- game screen with the pieces in their places, panels open (ids) and, with
-- edit, in Edit layout; with setup ('placing' or 'held'), at the UI setup's
-- first step; hotbar: hotbar settings to show (extra rows). Nothing of it
-- is saved.
function startLayoutPreview(panelIds, edit, setup, hotbar)
    if not toolbar then
        return false
    end
    previewing = true
    setHotbarPreviewSettings(hotbar)
    gameInterface().show()
    -- what a game start sets up: the hotbar, P and the pencil, the joystick
    -- (as far as they work without a character)
    pcall(function() modules.game_actionbar.ActionBarController:onGameStart() end)
    pcall(refreshHotbarPresetRow)
    if modules.game_joystick and modules.game_joystick.onGameStart then
        modules.game_joystick.onGameStart()
    end
    setChatVisible(false)
    setOpenedPanels(panelIds)
    settlePanels(700)
    layout()
    -- (the action bar, the joystick and the screen settle a little later)
    scheduleEvent(layout, 200)
    scheduleEvent(layout, 600)
    if edit then
        startEditLayout()
    elseif setup then
        startUiSetupPreview(setup == 'held')
    end
    return true
end
