-- Mock test for modules/corelib/ui/uimovabletabbar.lua (ot-client#277): tabs
-- that do not fit wait off the bar, and a new one never moves the player off
-- the tab they are on
-- usage: luajit chat_tabbar_test.lua <repository root>   (or tests/lua/run.sh)
MouseFocusReason, MouseRightButton = 1, 2
function table.find(t, value) for k, v in pairs(t) do if v == value then return k end end end
function signalcall(f, ...) if f then f(...) end end
function removeEvent() end
local Widget = {}
Widget.__index = function(_, key)
    return Widget[key] or function() end
end
function Widget:getWidth() return self.width or 0 end
function Widget:setWidth(width) self.width = width end
function Widget:setVisible(visible) self.visible = visible end
function Widget:setText(text) self.text = text end
function Widget:getText() return self.text end
function Widget:getTextSize() return { width = #self.text * 6 } end
function Widget:isDestroyed() return false end
function Widget:getStyleName() return 'Bar' end
function Widget:getParent() return self.parent end
local function new(fields) return setmetatable(fields or {}, Widget) end
g_ui = { createWidget = function(_, parent) return new({ parent = parent or false, tabWidth = 95, textRoom = 42, blinkEvent = false }) end }
UIWidget = {}
function extends() return setmetatable({ internalCreate = function() return new() end }, { __index = Widget }) end
dofile(arg[1] .. '/modules/corelib/ui/uimovabletabbar.lua')

local fails = 0
local function check(name, ok) print((ok and 'PASS ' or 'FAIL ') .. name) if not ok then fails = fails + 1 end end

local bar = UIMoveableTabBar.create()
for name, method in pairs(UIMoveableTabBar) do bar[name] = method end
bar.width, bar.currentTab, bar.prevNavigation, bar.nextNavigation, bar.contentWidget = 230, false, false, false, false
local changes = {}
bar.onTabChange = function(_, tab) table.insert(changes, tab.text) end
local function shown()
    local names = {}
    for _, tab in ipairs(bar.tabs) do table.insert(names, tab.text) end
    return table.concat(names, ',')
end

local chat, log = bar:addTab('Chat'), bar:addTab('Log')
check('two tabs fit', shown() == 'Chat,Log' and bar:getCurrentTab() == chat)
bar:selectTab(log)
changes = {}
local private = bar:addTab('Someone')
check('a new tab that does not fit waits off the bar', shown() == 'Chat,Log' and private.visible == false)
check('the player stays on their tab', bar:getCurrentTab() == log and #changes == 0)
bar:selectTab(private)
check('selected, it comes on the bar', shown():find('Someone') and private.visible == true)
check('no other tab is selected on the way', table.concat(changes, ',') == 'Someone')
bar.width = 100
bar.onGeometryChange()
check('a narrower bar keeps the current tab', shown() == 'Someone' and bar:getCurrentTab() == private)
local all = {}
bar:forEachTab(function(tab, hidden) all[tab.text] = hidden end)
check('every tab is counted, hidden ones with their side', all.Someone == 0 and all.Chat and all.Chat ~= 0 and all.Log and all.Log ~= 0)
os.exit(fails == 0 and 0 or 1)
