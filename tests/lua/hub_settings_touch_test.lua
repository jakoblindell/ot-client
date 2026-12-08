-- Mock test of the three hub settings on touch (#137):
--   Move whole stacks  mods/client_containers/containers.lua (drop of a stack)
--   Walk delay         modules/game_walk/walk.lua (controllerWalk)
--   Volume             mods/client_automations/automations.lua (mana sound)
-- usage: luajit hub_settings_touch_test.lua <repository root>   (or tests/lua/run.sh)
local root = arg[1]
local now = 100000
local fails = 0
local function check(name, ok) print((ok and 'PASS ' or 'FAIL ') .. name) if not ok then fails = fails + 1 end end
local function loadInto(file)
	local env = setmetatable({}, { __index = _G })
	local f = assert(loadfile(root .. file))
	setfenv(f, env)
	f()
	return env
end

-- a widget that takes any call
local function W()
	return setmetatable({}, { __index = function(t, k) return function() return W() end end })
end
local created = {}
g_ui = { importStyle = function() end, createWidget = function(style) created[#created + 1] = style return W() end }
rootWidget = W()
g_clock = { millis = function() return now end }
local settings = {}
g_settings = {
	exists = function(k) return settings[k] ~= nil end,
	getNumber = function(k) return tonumber(settings[k]) or 0 end,
	getString = function(k) return settings[k] or '' end,
	getBoolean = function(k) return settings[k] == true end,
	getNode = function() return nil end,
	set = function(k, v) settings[k] = v end, setNode = function() end, save = function() end,
}
g_platform = { isMobile = function() return true end }
local options = { moveStack = false, walkFirstStepDelay = 200, soundMaster = 0 }
local moves, walks = {}, {}
g_game = {
	isOnline = function() return true end,
	getContainers = function() return {} end,
	move = function(item, to, count) moves[#moves + 1] = { item = item, count = count } end,
	use = function() end, open = function() end,
	walk = function(dir) walks[#walks + 1] = { dir = dir, at = now } end,
	isDead = function() return false end, isFollowing = function() return false end,
	getFeature = function() return false end, getCharacterName = function() return 'Tester' end,
	getLocalPlayer = function() return nil end,
}
modules = {
	client_options = { getOption = function(k) return options[k] end, setOption = function(k, v) options[k] = v end },
	game_interface = { getRootPanel = function() return W() end },
}
ProtocolGame = { registerExtendedOpcode = function() end, unregisterExtendedOpcode = function() end }
function connect() end
function disconnect() end
function addEvent() end
function scheduleEvent() end
function cycleEvent() return 1 end
function removeEvent() end
function tr(s) return s end

-- 1. Move whole stacks ---------------------------------------------------------
modules.game_interface.moveStackableItem = function() error('the desktop count window') end
local containers = loadInto('/mods/client_containers/containers.lua')
containers.init()
local stack = setmetatable({}, { __index = function(_, k)
	if k == 'getCount' then return function() return 37 end end
	if k == 'getPosition' then return function() return { x = 65535, y = 64, z = 0 } end end
	if k == 'getName' then return function() return 'gold coin' end end
	return function() return W() end
end })
local to = { x = 65535, y = 65, z = 0 }
options.moveStack = true
moves, created = {}, {}
pcall(modules.game_interface.moveStackableItem, stack, to)
check('Move whole stacks on: a dropped stack moves all of it, no sheet',
	#moves == 1 and moves[1].count == 37 and #created == 0)
options.moveStack = false
moves, created = {}, {}
pcall(modules.game_interface.moveStackableItem, stack, to)
local sheet = false
for _, s in ipairs(created) do if s == 'ContainersMoveSheet' then sheet = true end end
check('Move whole stacks off: the move sheet asks how many', #moves == 0 and sheet)

-- 2. Walk delay after first step --------------------------------------------------
Controller = { new = function() return {} end }
North, East, South, West = 0, 1, 2, 3
NorthEast, SouthEast, SouthWest, NorthWest = 4, 5, 6, 7
KeyboardNoModifier = 0
g_keyboard = { getModifiers = function() return 0 end }
table.removevalue = function(t, v) for i, x in ipairs(t) do if x == v then table.remove(t, i) return true end end return false end
local player = {
	isWalkLocked = function() return false end, isAutoWalking = function() return false end,
	isServerWalking = function() return false end, canWalk = function() return true end,
	isDead = function() return false end,
}
g_game.getLocalPlayer = function() return player end
local walk = loadInto('/modules/game_walk/walk.lua')
-- the joystick calls every 20 ms while held
local function hold(dir, ms)
	local stop = now + ms
	while now < stop do
		walk.controllerWalk(dir)
		now = now + 20
	end
end
for _, delay in ipairs({ 200, 500 }) do
	options.walkFirstStepDelay = delay
	walks = {}
	local start = now
	hold(North, delay - 20)
	check(string.format('delay %d: one step at once, then none while the delay runs', delay),
		#walks == 1 and walks[1].at == start)
	hold(North, 100)
	check(string.format('delay %d: walks on once the delay has passed', delay),
		#walks > 1 and walks[2].at - start >= delay)
	walk.controllerWalk(nil)
	walks = {}
	hold(East, 40)
	check(string.format('delay %d: a new hold steps at once again', delay), #walks == 1 and walks[1].dir == East)
	walk.controllerWalk(nil)
end

-- 3. Volume ------------------------------------------------------------------------
local played = {}
g_sounds = {
	isAudioEnabled = function() return true end, setAudioEnabled = function() end,
	getChannel = function()
		return { setEnabled = function() end, setGain = function(_, g) played.gain = g end,
			play = function() played[#played + 1] = played.gain end }
	end,
}
SoundChannels = { Bot = 11 }
InventorySlotFirst, InventorySlotLast = 1, 10
local manaHandler
function connect(_, t) manaHandler = t.onManaChange or manaHandler end
json = { decode = function() return { manaSound = true } end, encode = function() return '{}' end }
g_game.talk, g_game.talkChannel = function() end, function() end
g_game.isOnline = function() return false end
local auto = loadInto('/mods/client_automations/automations.lua')
modules.client_automations = auto
auto.init()
auto.onGameStart = nil
check('Volume: available, 100% at first (as loud as before)', auto.getVolume and auto.getVolume() == 100)
-- (options load at login)
g_game.getLocalPlayer = function() return { getName = function() return 'Tester' end } end
g_game.isOnline = function() return true end
auto.terminate() auto.init()
played = {}
auto.setVolume(30)
check('Volume: a change plays the sound once at the new volume', #played == 1 and math.abs(played[1] - 0.3) < 1e-9)
played = {}
manaHandler(nil, 100, 100, 90)
check('Volume: the mana sound plays at 30%', #played == 1 and math.abs(played[1] - 0.3) < 1e-9)
-- a new login (classic sets soundMaster to 0 again): the volume stays
options.soundMaster = 0
auto.terminate() auto.init()
played = {}
manaHandler(nil, 100, 100, 90)
check('Volume: kept after a new login', auto.getVolume() == 30 and #played == 1 and math.abs(played[1] - 0.3) < 1e-9)
auto.setVolume(0)
played = {}
manaHandler(nil, 100, 100, 90)
check('Volume: 0% is muted', #played == 0)

print(fails == 0 and 'ALL PASS' or (fails .. ' FAILED'))
os.exit(fails == 0 and 0 or 1)
