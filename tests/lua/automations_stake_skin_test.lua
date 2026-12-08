-- Mock test of the stake/skin automation (ot-client#136; mods/client_automations/automations.lua)
-- with the corpse marks (mods/client_classic/corpses.lua).
-- usage: luajit automations_stake_skin_test.lua <repository root>   (or tests/lua/run.sh)
local root = arg[1]
local now = 100000 -- (the client has been running a while)
local ME = 'A'
local handlers = { text = {}, start = {}, stop = {} }
local events = {} -- cycleEvent callbacks by interval
local log = { use = {}, open = {}, refusals = 0 }

json = { decode = function() return {} end, encode = function() return '{}' end }
g_clock = { millis = function() return now end }
g_settings = { getString = function() return '' end, set = function() end, save = function() end }
g_ui = { importStyle = function() end }
g_platform = { isMobile = function() return true end }
g_sounds = nil
SoundChannels = {}
InventorySlotFirst, InventorySlotLast, InventorySlotBack, InventorySlotAmmo = 1, 10, 3, 10
MessageModes = { Say = 1 }
Container, LocalPlayer = {}, {}
function tr(s) return s end
function cycleEvent(f, ms) events[#events + 1] = { f = f, ms = ms } return #events end
function removeEvent(id) if events[id] then events[id].dead = true end end
function scheduleEvent() end
function connect(_, t)
	if t.onTextMessage then table.insert(handlers.text, t.onTextMessage) end
	if t.onGameStart then table.insert(handlers.start, t.onGameStart) end
	if t.onGameEnd then table.insert(handlers.stop, t.onGameEnd) end
end
function disconnect() end

-- map, tiles and items (OTClient stack order: ground, creatures, then the newest item first)
local tiles = {}
local Item = {}
Item.__index = Item
local function item(id, owner) return setmetatable({ id = id, owner = owner }, Item) end
function Item:getId() return self.id end
function Item:isContainer() return true end
function Item:isItem() return true end
function Item:setHighlight() end
function Item:getStackPos() return self.tile:indexOf(self) end
local Tile = {}
Tile.__index = Tile
function Tile:getItems() local r = {} for i = 2, #self.things do r[#r + 1] = self.things[i] end return r end
function Tile:getThing(i) return self.things[i + 1] end
function Tile:indexOf(it) for i, t in ipairs(self.things) do if t == it then return i - 1 end end end
function Tile:addTop(it) it.tile = self table.insert(self.things, 2, it) end
function Tile:replace(old, new) new.tile = self self.things[self:indexOf(old) + 1] = new end
local function newTile(key)
	local ground = setmetatable({ id = 100 }, Item)
	ground.isContainer = function() return false end
	local t = setmetatable({ things = { ground } }, Tile)
	tiles[key] = t
	return t
end
g_map = { getTile = function(pos) return tiles[pos.x .. ',' .. pos.y .. ',' .. pos.z] end }

local knife = item(5908)
local player = {
	getName = function() return 'Tester' end,
	getPosition = function() return { x = 1, y = 2, z = 7 } end,
	getInventoryItem = function(_, slot) return slot == 6 and knife or nil end,
}
local opcodeHandler
ProtocolGame = { registerExtendedOpcode = function(_, f) opcodeHandler = f end, unregisterExtendedOpcode = function() end }

-- the server: refuses the knife on a protected corpse of someone else,
-- else the corpse becomes id + 1 in the same place
local function say(text) for _, h in ipairs(handlers.text) do if h(4, text) then break end end end
local function serverUseWith(tool, target)
	local left = target.owner ~= ME and target.protectedUntil and math.ceil((target.protectedUntil - now) / 1000) or 0
	if left > 0 then
		log.refusals = log.refusals + 1
		say(string.format('You are not the owner. You may skin it in %d %s.', left, left == 1 and 'second' or 'seconds'))
		return
	end
	local skinned = item(target.id + 1, target.owner)
	target.tile:replace(target, skinned)
end
local answerUse = true
g_game = {
	isOnline = function() return true end,
	getLocalPlayer = function() return player end,
	getContainers = function() return {} end,
	open = function(it) table.insert(log.open, it) end,
	useWith = function(tool, target)
		table.insert(log.use, target)
		if answerUse then serverUseWith(tool, target) end
	end,
	talk = function() end, talkChannel = function() end,
}

local function loadInto(env, file)
	setmetatable(env, { __index = _G })
	local f = assert(loadfile(file))
	setfenv(f, env)
	f()
	return env
end
modules = {}
modules.client_classic = loadInto({}, root .. '/mods/client_classic/corpses.lua')
modules.client_automations = loadInto({}, root .. '/mods/client_automations/automations.lua')
local classic, auto = modules.client_classic, modules.client_automations
classic.initCorpseShine()
auto.init()

local function login()
	for _, h in ipairs(handlers.start) do h() end
end
local function logout()
	for _, h in ipairs(handlers.stop) do h() end
end
local function automationStep()
	-- the last live 500 ms event is openCorpseStep
	for i = #events, 1, -1 do
		local e = events[i]
		if not e.dead and e.ms == 500 and e.f ~= nil then
			-- (corpses.lua's scan is the first 500 ms event)
			if i ~= 1 then e.f() return end
		end
	end
end
local function run(ms)
	local stop = now + ms
	while now < stop do
		now = now + 500
		automationStep()
	end
end
local function kill(t, key, id, withStackpos)
	local c = item(id, ME)
	t:addTop(c)
	local x, y, z = key:match('(%d+),(%d+),(%d+)')
	opcodeHandler(nil, 101, string.format('new %s %s %s %d', x, y, z, id) .. (withStackpos and (' ' .. t:indexOf(c)) or ''))
	return c
end
local fails = 0
local function check(name, ok) print((ok and 'PASS ' or 'FAIL ') .. name) if not ok then fails = fails + 1 end end
local function count(list, pred) local n = 0 for _, v in ipairs(list) do if pred(v) then n = n + 1 end end return n end

auto.options = nil
-- switch on Stake/skin only (options are local: through the sheet's saved
-- options, loaded from json at login)
json.decode = function() return { stakeSkin = true } end
login()

for _, withStackpos in ipairs({ true, false }) do
	local tag = withStackpos and '' or ' (server without stack positions)'
	log.use, log.refusals = {}, 0
	tiles = {}
	-- 1. two minotaurs die one after the other on the same tile: both skinned
	local t = newTile('1,1,7')
	local m1 = kill(t, '1,1,7', 4011, withStackpos)
	run(1000)
	check('first minotaur skinned' .. tag, t:getItems()[1]:getId() == 4012)
	local m2 = kill(t, '1,1,7', 4011, withStackpos)
	run(1000)
	check('second minotaur on the same tile skinned' .. tag, t:getItems()[1]:getId() == 4012 and t:getItems()[2]:getId() == 4012)
	check('one knife use per corpse' .. tag, #log.use == 2)

	-- 2. after a new login, a corpse on that tile is skinned too
	logout() login()
	log.use = {}
	local m3 = kill(t, '1,1,7', 4011, withStackpos)
	run(1000)
	check('skinned after relogging' .. tag, t:getItems()[1]:getId() == 4012 and #log.use == 1)

	-- 3. someone else's protected minotaur lies on mine: mine is skinned,
	-- theirs is refused at most once and never tried again
	tiles = {}
	log.use, log.refusals = {}, 0
	t = newTile('1,1,7')
	local mine = kill(t, '1,1,7', 4011, withStackpos)
	local theirs = item(4011, 'B')
	theirs.protectedUntil = now + 8000
	t:addTop(theirs)
	if not withStackpos then
		-- (an older server: the mark arrives after theirs fell on top and binds the top one)
		tiles = {} t = newTile('1,1,7') mine = item(4011, ME) t:addTop(mine) t:addTop(theirs)
		opcodeHandler(nil, 101, 'new 1 1 7 4011')
	end
	run(20000)
	local mineNow = t:getItems()[2]
	check('my corpse under a stranger\'s is skinned' .. tag, mineNow.owner == ME and mineNow:getId() == 4012)
	check('the stranger\'s corpse: at most one refusal, never skinned' .. tag,
		log.refusals <= 1 and t:getItems()[1]:getId() == 4011)

	-- 4. a corpse of my party's (marked for me) that the server still
	-- protects (I left the party): one try, then once more when it ends
	tiles = {}
	log.use, log.refusals = {}, 0
	t = newTile('1,1,7')
	local party = item(4011, 'C')
	party.protectedUntil = now + 6000
	t:addTop(party)
	opcodeHandler(nil, 101, 'new 1 1 7 4011' .. (withStackpos and (' ' .. t:indexOf(party)) or ''))
	run(5000)
	check('protected party corpse: one try while protected' .. tag, #log.use == 1 and log.refusals == 1)
	run(5000)
	if withStackpos then
		check('protected party corpse: skinned once the protection ended' .. tag,
			#log.use == 2 and log.refusals == 1 and t:getItems()[1]:getId() == 4012)
	else
		-- (the client cannot tell it from a stranger's corpse: left alone)
		check('protected corpse the mark is not sure of: never tried again' .. tag,
			#log.use == 1 and log.refusals == 1 and t:getItems()[1]:getId() == 4011)
	end

	-- 5. my skinned corpse decays away; a stranger's protected corpse lies
	-- on that tile: refused at most once, never skinned once it is free
	tiles = {}
	log.use, log.refusals = {}, 0
	t = newTile('1,1,7')
	kill(t, '1,1,7', 4011, withStackpos)
	run(1000)
	local stranger = item(4011, 'B')
	stranger.protectedUntil = now + 4000
	t:addTop(stranger)
	table.remove(t.things, 3) -- my skinned corpse is gone
	run(15000)
	check('stranger\'s corpse after mine decayed: at most one refusal, never skinned' .. tag,
		log.refusals <= 1 and t:getItems()[1]:getId() == 4011 and #log.use <= 2)
end

-- 5. no answer from the server: tried again after 3 s, not every tick
tiles = {}
log.use = {}
answerUse = false
local t = newTile('1,1,7')
kill(t, '1,1,7', 4011, true)
run(2500)
check('unanswered use: not repeated within 3 s', #log.use == 1)
run(1500)
check('unanswered use: tried again after 3 s', #log.use == 2)
answerUse = true

-- 6. with Open corpse on too: skinned first, then the skinned corpse opened
json.decode = function() return { stakeSkin = true, openCorpse = true } end
logout() login()
tiles = {}
log.use, log.open = {}, {}
t = newTile('1,1,7')
kill(t, '1,1,7', 4011, true)
answerUse = false
run(500)
check('open waits while the knife\'s answer is on its way', #log.use == 1 and #log.open == 0)
serverUseWith(knife, t:getItems()[1])
answerUse = true
run(500)
check('then the skinned corpse is opened', #log.open == 1 and log.open[1]:getId() == 4012)

print(fails == 0 and 'ALL PASS' or (fails .. ' FAILED'))
os.exit(fails == 0 and 0 or 1)
