-- Test of the hotbar cooldowns the server sends (ot-client#30):
-- modules/game_actionbar/logics/ServerCooldowns.lua with a mocked action bar.
-- usage: luajit actionbar_server_cooldowns_test.lua <repository root>   (or tests/lua/run.sh)
local root = arg[1]
local fails = 0
local function check(name, ok) print((ok and 'PASS ' or 'FAIL ') .. name) if not ok then fails = fails + 1 end end

local now, events = 1000, {}
g_clock = { millis = function() return now end }
function scheduleEvent(f, delay) local e = { f = f, at = now + delay } table.insert(events, e) return e end
function removeEvent(e) if e then e.f = nil end end
local function advance(ms)
	now = now + ms
	for _, e in ipairs(events) do
		if e.f and e.at <= now then local f = e.f e.f = nil f() end
	end
end
g_effects = { cancelFade = function() end, fadeOut = function(w) w.flashes = w.flashes + 1 end }
local options = { graphicalCooldown = true, cooldownSecond = true }
modules = { client_options = { getOption = function(name) return options[name] end } }
UseTypes = { Use = 5, Equip = 4 }

-- the parts of the action bar that the file uses
function updateCooldown(button, ms) button.shown = ms end
function removeCooldown(button) button.shown = nil button.cache.removeCooldownEvent = nil end
function hasMultiActions(actions) return actions ~= nil end
local multiUpdates, multiEvents = 0, {}
function updateMultiButtonState() multiUpdates = multiUpdates + 1 end
function scheduleMultiActionCooldownEvent(_, key, ms) multiEvents[key] = ms end

local function button(cache, multiUse)
	cache.itemId = cache.itemId or 0
	return { cache = cache, cooldown = {}, isDestroyed = function() return false end,
		item = { getItem = function() return { isMultiUse = function() return multiUse end } end },
		ready = { flashes = 0, setOpacity = function() end } }
end
local spell = button({ isSpell = true })
local rune = button({ isRuneSpell = true, itemId = 3155 }, true)
local fluid = button({ itemId = 2874, actionType = 1 }, true)
local food = button({ itemId = 3577, actionType = 5 }, false)
local equip = button({ itemId = 3031, actionType = 4 }, true)
local multi = button({ isSpell = true, multiActions = { {} } })
local empty = button({})
local placeholder = {}
local all = { spell, rune, fluid, food, equip, multi, empty, placeholder }
activeActionBars = { { tabBar = { getChildren = function() return all end } } }

dofile(root .. '/modules/game_actionbar/logics/ServerCooldowns.lua')

onServerCooldown({ kind = 'spell', ms = 2000 })
check('spell and rune slots show the exhaust together', spell.shown == 2000 and rune.shown == 2000)
check('fluid, food, equip and empty slots do not', not (fluid.shown or food.shown or equip.shown or empty.shown))
check('a multi-action slot is updated, now and at the end', multiUpdates == 1 and multiEvents.server_spell == 2000)
onServerCooldown({ kind = 'item', ms = 1000 })
check('fluid slots show the item delay, others do not', fluid.shown == 1000 and not (food.shown or equip.shown))
check('the item delay leaves the exhaust alone', spell.shown == 2000 and rune.shown == 2000)

advance(500)
onServerCooldown({ kind = 'spell', ms = 1000 })
check('a shorter wait does not cut a longer one', spell.shown == 2000 and getServerCooldownRemaining('spell') == 1500)
local late = button({ isSpell = true })
restoreServerCooldown(late)
check('a slot filled meanwhile shows what is left', late.shown == 1500)

advance(500)
check('the fluid slot is ready first, with one flash', not fluid.shown and fluid.ready.flashes == 1 and spell.shown == 2000)
advance(1000)
check('then spells and runes', not (spell.shown or rune.shown) and spell.ready.flashes == 1 and rune.ready.flashes == 1)
check('nothing left', getServerCooldownRemaining('spell') == 0)

onServerCooldown({ kind = 'spell', ms = 1000 })
advance(990)
onServerCooldown({ kind = 'spell', ms = 1000 })
advance(20)
check('a new cast just before the end starts again, without a flash', spell.shown == 1000 and spell.ready.flashes == 1)
resetServerCooldowns()
check('a new game starts without waits', getServerCooldownRemaining('spell') == 0)
advance(5000)

options.graphicalCooldown, options.cooldownSecond = false, false
onServerCooldown({ kind = 'spell', ms = 1000 })
advance(1000)
check('both options off: nothing shown, no flash', not spell.shown and spell.ready.flashes == 2)
options.graphicalCooldown = true

for _, bad in ipairs({ {}, { kind = 'spell' }, { kind = 'spell', ms = 'x' }, { kind = 'spell', ms = 0 }, { ms = 5 }, { kind = 'new', ms = 5 } }) do
	onServerCooldown(bad)
end
check('incomplete or unknown messages do nothing', not (spell.shown or fluid.shown))

os.exit(fails == 0 and 0 or 1)
