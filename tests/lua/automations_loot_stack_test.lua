-- Mock test of auto-loot (ot-client#132; mods/client_automations/automations.lua, lootAll):
-- a fake game server that applies moves like ot-server's
-- Game::internalMoveItem / Container::queryMaxCount, one after the other.
-- usage: luajit automations_loot_stack_test.lua <repository root>   (or tests/lua/run.sh)
local root = arg[1]
local now = 100000
local handlers = { open = {}, start = {} }
local sent = {} -- moves the client sent: { item, to, count }
local messages = {}
local options = { openCorpse = true, lootGold = true }
local weights = { [3031] = 0.10, [3357] = 120.0, [3035] = 0.10 } -- gold coin, plate armor
local freeCap = 400 -- oz (whole oz, as the client gets it)

json = { decode = function() return options end, encode = function() return '{}' end }
g_clock = { millis = function() return now end }
g_settings = { getString = function() return '' end, set = function() end, save = function() end }
g_ui = { importStyle = function() end }
g_platform = { isMobile = function() return true end }
InventorySlotFirst, InventorySlotLast, InventorySlotBack, InventorySlotAmmo = 1, 10, 3, 10
MessageModes = { Say = 1 }
Container, LocalPlayer = {}, {}
function tr(s) return s end
function cycleEvent() return 1 end
function removeEvent() end
function scheduleEvent(f) f() end
function connect(target, t)
	if t.onOpen then table.insert(handlers.open, t.onOpen) end
	if t.onGameStart then table.insert(handlers.start, t.onGameStart) end
end
function disconnect() end

-- items and containers
local Item = {}
Item.__index = Item
local function item(id, count, stackable) return setmetatable({ id = id, count = count or 1, stackable = stackable ~= false and count ~= nil }, Item) end
function Item:getId() return self.id end
function Item:getCount() return self.count end
function Item:isStackable() return self.stackable end
function Item:isContainer() return self.box ~= nil end
local C = {}
C.__index = C
local containers = {}
local function container(id, cap, list, ground)
	local c = setmetatable({ id = id, cap = cap, items = list or {}, ground = ground }, C)
	c.self = item(id == 0 and 2854 or 2853) -- backpack / bag
	c.self.box = c
	containers[id] = c
	return c
end
function C:getId() return self.id end
function C:getItems() return self.items end
function C:getItemsCount() return #self.items end
function C:getCapacity() return self.cap end
function C:isClosed() return false end
function C:hasParent() return self.id ~= 0 and not self.ground end
function C:getContainerItem() return self.self end
local function weightOf(it) return math.floor((weights[it.id] or 1) * 100 + 0.5) * (it.stackable and it.count or 1) end

-- the server: one move after the other (indexes are 0-based, the front is 0)
local function serverMove(it, to, count)
	local from
	for _, c in pairs(containers) do
		for i, x in ipairs(c.items) do if x == it then from = { c = c, i = i } end end
	end
	if not from then return 'gone' end
	if count > it.count then return 'notpossible' end
	local dest = containers[to.y - 64]
	local index = to.z
	if index >= dest.cap then index = nil end
	local toItem = index and dest.items[index + 1]
	if toItem and toItem.box then
		dest, toItem, index = toItem.box, nil, nil -- into the bag at that slot
	end
	-- capacity (Player::hasCapacity, for the whole count asked)
	local w = math.floor((weights[it.id] or 1) * 100 + 0.5) * (it.stackable and count or 1)
	if w > freeCap * 100 + 99 then return 'too heavy' end
	local freeSlots = math.max(dest.cap - #dest.items, 0)
	local n = 0
	if it.stackable and toItem and toItem.id == it.id and toItem.count < 100 then n = 100 - toItem.count end
	local maxCount = it.stackable and (freeSlots * 100 + n) or freeSlots
	if maxCount == 0 then return 'no room' end
	local m = it.stackable and math.min(count, maxCount) or 1
	-- remove m from the corpse
	it.count = it.count - m
	if it.count == 0 or not it.stackable then table.remove(from.c.items, from.i) end
	local merged = 0
	if it.stackable and toItem and toItem.id == it.id then
		merged = math.min(100 - toItem.count, m)
		toItem.count = toItem.count + merged
	end
	if m - merged > 0 then
		local moved = it.stackable and item(it.id, m - merged) or it
		table.insert(dest.items, 1, moved)
	end
	freeCap = freeCap - math.ceil(w / 100)
	return 'ok', m
end

local player = {
	getName = function() return 'Tester' end,
	getInventoryItem = function(_, slot) return slot == InventorySlotBack and containers[0].self or nil end,
	getFreeCapacity = function() return freeCap end,
}
g_game = {
	isOnline = function() return true end,
	getLocalPlayer = function() return player end,
	getContainers = function() return containers end,
	getContainer = function(id) return containers[id] end,
	move = function(it, to, count) table.insert(sent, { item = it, to = to, count = count }) end,
	use = function() end,
	talk = function() end, talkChannel = function() end,
}
local named = {} -- { name, container }
modules = {
	client_containers = {
		isGroundContainer = function(c) return c.ground == true end,
		getNamedContainers = function() local r = {} for _, e in ipairs(named) do r[#r + 1] = { name = e[1], container = e[2] } end return r end,
		openQuietly = function(bag, name) messages[#messages + 1] = 'open ' .. name end,
	},
	game_textmessage = { displayFailureMessage = function(text) messages[#messages + 1] = text end },
	client_itemdata = { getItem = function(id) return weights[id] and { w = weights[id] } or nil end },
}
local env = setmetatable({}, { __index = _G })
local f = assert(loadfile(root .. '/mods/client_automations/automations.lua'))
setfenv(f, env)
f()
modules.client_automations = env
env.init()

local results = {}
-- opens a corpse: the client sends its moves, then the server applies them in order
local function openCorpse(corpse)
	sent, messages, results = {}, {}, {}
	for _, h in ipairs(handlers.open) do h(corpse) end
	for _, m in ipairs(sent) do table.insert(results, (serverMove(m.item, m.to, m.count))) end
end
local function reset()
	containers, named = {}, {}
	freeCap = 400
	now = now + 20000
end
local function total(c, id) local n = 0 for _, x in ipairs(c.items) do if x.id == id then n = n + x.count end end return n end
local function stacks(c, id) local r = {} for _, x in ipairs(c.items) do if x.id == id then r[#r + 1] = x.count end end table.sort(r) return table.concat(r, ',') end
local function allOk() for _, r in ipairs(results) do if r ~= 'ok' then return false end end return true end
local fails = 0
local function check(name, ok) print((ok and 'PASS ' or 'FAIL ') .. name) if not ok then fails = fails + 1 end end

-- 1. 80 gold carried, 37 in the corpse: 20 fill the stack, 17 go to a free slot
reset()
local bp = container(0, 20, { item(3031, 80), item(3577) })
local corpse = container(5, 10, { item(3031, 37) }, true)
openCorpse(corpse)
check('80 + 37 gold: the backpack holds 100 and 17', stacks(bp, 3031) == '17,100')
check('80 + 37 gold: nothing left in the corpse', total(corpse, 3031) == 0 and allOk())

-- 2. two stacks with room (90, 95) and 37: 10 + 5, then 22 to a free slot
reset()
bp = container(0, 20, { item(3031, 90), item(3031, 95) })
corpse = container(5, 10, { item(3031, 37) }, true)
openCorpse(corpse)
check('90, 95 + 37 gold: 100, 100 and 22', stacks(bp, 3031) == '22,100,100' and total(corpse, 3031) == 0 and allOk())

-- 3. the loot bag has no free slot: the rest goes to the next bag of that name
reset()
bp = container(0, 20, {})
local loot1 = container(1, 2, { item(3031, 80), item(3577) })
local loot2 = container(2, 8, {})
named = { { 'Loot', loot1 }, { 'Loot', loot2 } }
options.lootTo = 'Loot'
corpse = container(5, 10, { item(3031, 37) }, true)
openCorpse(corpse)
check('full loot bag: 20 onto its stack, 17 into the next Loot bag',
	stacks(loot1, 3031) == '100' and stacks(loot2, 3031) == '17' and total(corpse, 3031) == 0 and allOk())
options.lootTo = nil

-- 4. no free slot anywhere: what fits is taken, and "bags are full" once
reset()
bp = container(0, 2, { item(3031, 80), item(3577) })
corpse = container(5, 10, { item(3031, 37) }, true)
openCorpse(corpse)
check('no free slot: 20 taken, 17 stay, one warning',
	stacks(bp, 3031) == '100' and total(corpse, 3031) == 17 and allOk() and #messages == 1 and messages[1]:find('full'))

-- 5. an item added first moves the stack one slot down: the coins still
-- land on the stack, not in the bag that is now at its old slot
reset()
options.lootFilter = nil
options.lootFood = true
local bag = container(3, 8, {})
bp = container(0, 20, { bag.self, item(3031, 80) })
corpse = container(5, 10, { item(3031, 37), item(3578) }, true) -- coins, then a fish (handled first)
openCorpse(corpse)
check('stack moved down by an added item: coins still on the stack',
	stacks(bp, 3031) == '17,100' and #bag.items == 0 and total(corpse, 3031) == 0 and allOk())
options.lootFood = nil

-- 6. capacity: 5 oz free, 80 coins (0.10 oz each): 50 taken, as the game allows
reset()
freeCap = 5
bp = container(0, 20, {})
corpse = container(5, 10, { item(3031, 80) }, true)
openCorpse(corpse)
check('capacity: 50 of 80 coins taken, never a refused move', stacks(bp, 3031) == '50' and total(corpse, 3031) == 30 and allOk())
check('capacity: one message', #messages == 1 and messages[1]:find('carry'))

-- 7. capacity across moves: 5 oz free, 80 carried, 70 in the corpse: 20 + 30
reset()
freeCap = 5
bp = container(0, 20, { item(3031, 80) })
corpse = container(5, 10, { item(3031, 70) }, true)
openCorpse(corpse)
check('capacity over two moves: 20 onto the stack and 30 more', stacks(bp, 3031) == '30,100' and total(corpse, 3031) == 20 and allOk())

-- 8. a heavy listed item does not stop the coins
reset()
freeCap = 50
options.lootFilter = 'L'
env.setListed(3357, true)
bp = container(0, 20, {})
corpse = container(5, 10, { item(3031, 37), item(3357) }, true)
openCorpse(corpse)
check('too heavy armor skipped, coins taken', stacks(bp, 3031) == '37' and #corpse.items == 1 and corpse.items[1].id == 3357 and allOk())

-- 9. no item data: no limit known, the server decides (old behaviour)
reset()
weights[3031] = nil
bp = container(0, 20, { item(3031, 80) })
corpse = container(5, 10, { item(3031, 37) }, true)
local getItem = modules.client_itemdata.getItem
modules.client_itemdata.getItem = function() return nil end
openCorpse(corpse)
check('without item data: the whole stack, 100 and 17', stacks(bp, 3031) == '17,100' and total(corpse, 3031) == 0)
modules.client_itemdata.getItem = getItem


-- looting needs Open corpse: nothing is taken while it is off, and the
-- switches are kept for when it is on again
reset()
options.lootFilter, options.lootTo = nil, nil
container(0, 20, { item(3577) })
options.openCorpse = false
corpse = container(5, 10, { item(3031, 37) }, true)
openCorpse(corpse)
check('Open corpse off: nothing is looted', #sent == 0 and total(corpse, 3031) == 37)
options.openCorpse = true
openCorpse(corpse)
check('Open corpse on again: the gold is looted', total(containers[0], 3031) == 37)

print(fails == 0 and 'ALL PASS' or (fails .. ' FAILED'))
os.exit(fails == 0 and 0 or 1)
