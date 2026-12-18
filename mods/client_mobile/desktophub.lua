-- The hub on desktop (ot-client#211): a "Hub" button in the top menu (an
-- icon button; the classic right panel, client_classic, has a Hub text
-- button under Stop) and a key (Alt+H by default, in the key bindings under
-- Windows) open the same hub as on touch screens (hub.lua) as a window over
-- the game; the button or the key again, or Escape, closes it. Only the
-- hub's styles are loaded, not the rest of the touch layout.

local KEYBIND_CATEGORY = 'Windows'
local KEYBIND_ACTION = 'Show/hide Hub'
local DEFAULT_KEY = 'Alt+H'

local button

function toggleHub()
    if isHubOpen() then
        closeHub()
    else
        openHub()
    end
end

-- The key of the hub as set now (the player may have changed it), also on
-- the hub's window: there it closes the hub (the game screen, where the
-- key binding is, has not the keyboard then)
local function bindKeyOnHub(window)
    if not Keybind then
        return
    end
    local keys = Keybind.getKeybindKeys(KEYBIND_CATEGORY, KEYBIND_ACTION)
    for _, key in ipairs({ keys.primary, keys.secondary }) do
        key = key and tostring(key) or ''
        if key ~= '' then
            g_keyboard.bindKeyDown(key, closeHub, window.panel)
        end
    end
end

local function onHubChange(open, window)
    if button and not button:isDestroyed() then
        button:setOn(open)
    end
    if open then
        bindKeyOnHub(window)
    end
end

-- The top menu's icon button: the stone frame of the other icon buttons
-- with the touch toolbar's menu icon on it (the icon is 64 px: drawn at the
-- button's size, not cut to it)
local function styleButton()
    if button and not button:isDestroyed() then
        button:setIcon('/images/ui/ot/icons/menu')
        button:setIconSize({ width = 16, height = 16 })
        button:setOn(isHubOpen())
    end
end

-- The top menu's game buttons may come a moment after this module
local function findButton()
    if button and not button:isDestroyed() then
        return
    end
    local mainPanel = modules.game_mainpanel
    button = mainPanel and mainPanel.getButton and mainPanel.getButton('hubButton') or nil
    styleButton()
end

function initDesktopHub()
    if g_platform.isMobile() then
        return
    end
    g_ui.importStyle('hub')
    setHubChangeCallback(onHubChange)
    if modules.client_topmenu then
        button = modules.client_topmenu.addRightGameButton('hubButton', tr('Hub'), '/images/options/button_empty',
            toggleHub, true)
        if button then
            styleButton()
        else
            scheduleEvent(findButton, 200)
        end
    end
    if Keybind and modules.game_interface then
        Keybind.new(KEYBIND_CATEGORY, KEYBIND_ACTION, DEFAULT_KEY, '')
        Keybind.bind(KEYBIND_CATEGORY, KEYBIND_ACTION, {
            {
                type = KEY_DOWN,
                callback = toggleHub,
            }
        }, modules.game_interface.getRootPanel())
    end
    connect(g_game, { onGameEnd = closeHub })
end

function terminateDesktopHub()
    if g_platform.isMobile() then
        return
    end
    disconnect(g_game, { onGameEnd = closeHub })
    closeHub()
    setHubChangeCallback(nil)
    if Keybind then
        Keybind.delete(KEYBIND_CATEGORY, KEYBIND_ACTION)
    end
    if button and not button:isDestroyed() then
        button:destroy()
    end
    button = nil
end
