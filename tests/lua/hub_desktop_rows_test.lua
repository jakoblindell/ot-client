-- Mock test of the hub's settings rows on desktop and touch (#211): on
-- desktop the touch layout's rows and the Layout tab are left out, on touch
-- every row stays.
-- usage: luajit hub_desktop_rows_test.lua <repository root>   (or tests/lua/run.sh)
local root = arg[1]
local fails = 0
local function check(name, ok, detail)
	print((ok and 'PASS ' or 'FAIL ') .. name .. (ok and '' or ('  ' .. tostring(detail))))
	if not ok then fails = fails + 1 end
end

local mobile = true
local function W()
	return setmetatable({}, { __index = function() return function() return W() end end })
end
g_ui = { importStyle = function() end, createWidget = function() return W() end }
rootWidget = W()
g_settings = { getBoolean = function() return false end, set = function() end, getString = function() return '' end }
g_platform = { isMobile = function() return mobile end, isBrowser = function() return true end }
g_game = { getLocalPlayer = function() return nil end }
modules = {
	client_options = { getOption = function() return 1 end, setOption = function() end },
	game_joystick = { STYLES = {}, getTurnFromCentre = function() return false end },
	client_gamepad = { openBindWindow = function() end },
	client_typing = { isEnabled = function() return true end },
	client_automations = { getVolume = function() return 100 end },
	client_updates = { getBuildText = function() return 'test' end },
}
function tr(s) return s end
function addEvent() end

local env = setmetatable({}, { __index = _G })
local f = assert(loadfile(root .. '/mods/client_mobile/hub.lua'))
setfenv(f, env)
f()

local function has(list, id)
	for _, v in ipairs(list) do if v == id then return true end end
	return false
end

local TOUCH_ONLY = {
	controls = { 'movement', 'turnFromCentre' },
	layout = { 'viewSize', 'editLayout', 'setupUi', 'hotbar', 'typing', 'clearWords', 'resetUi' },
}
local KEPT = {
	gameplay = { 'autoChaseOverride', 'smartWalk', 'moveStack', 'walkFirstStepDelay', 'clientBuild' },
	display = { 'hudScale', 'displayNames', 'volume' },
	controls = { 'controller', 'layoutMode' },
	optimization = { 'sharpness', 'lowPowerMode', 'backgroundFrameRate' },
}

for _, layout in ipairs({ 'touch', 'desktop' }) do
	mobile = layout == 'touch'
	for page, ids in pairs(TOUCH_ONLY) do
		local rows = env.shownRows(page)
		for _, id in ipairs(ids) do
			check(string.format('%s: %s / %s %s', layout, page, id, mobile and 'shown' or 'hidden'),
				has(rows, id) == mobile, table.concat(rows, ','))
		end
	end
	for page, ids in pairs(KEPT) do
		local rows = env.shownRows(page)
		for _, id in ipairs(ids) do
			check(string.format('%s: %s / %s shown', layout, page, id), has(rows, id), table.concat(rows, ','))
		end
	end
end
mobile = false
check('desktop: the Layout tab has no rows (so no tab)', #env.shownRows('layout') == 0)

if fails > 0 then
	print(fails .. ' failed')
	os.exit(1)
end
