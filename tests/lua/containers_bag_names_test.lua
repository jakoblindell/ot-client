-- Mock test of the bag names in mods/client_containers/containers.lua (#138),
-- with a fake server that sends the container ids (opcode 108) the way
-- ot-server's ProtocolGame::sendContainerIds does, or none (older server).
-- usage: luajit containers_bag_names_test.lua <repository root>   (or tests/lua/run.sh)
local root = arg[1]
local fails = 0
local function check(name, ok) print((ok and 'PASS ' or 'FAIL ') .. name) if not ok then fails = fails + 1 end end

-- widgets: any call works; getters of sizes give 0, children are kept by id
local W
local function method(name)
	if name == 'getChildById' or name == 'recursiveGetChildById' then
		return function(self, id) self._c[id] = self._c[id] or W() return self._c[id] end
	elseif name == 'setText' then return function(self, v) self._text = v end
	elseif name == 'getText' then return function(self) return self._text or '' end
	elseif name == 'getChildren' then return function() return {} end
	elseif name == 'getTextSize' or name == 'getSize' or name == 'getPaddingRect' then return function() return { width = 0, height = 0 } end
	elseif name == 'getPosition' then return function() return { x = 0, y = 0 } end
	elseif name:match('^is') or name == 'containsPoint' then return function() return false end
	elseif name:match('^get.*[WHXYV]') or name:match('^getPadding') or name:match('^getMargin') then return function() return 0 end
	end
	return function() return W() end
end
W = function()
	return setmetatable({ _c = {} }, { __index = function(t, k)
		if type(k) == 'string' and k:match('^[a-z]+[A-Z]') or k == 'raise' or k == 'show' or k == 'hide' or k == 'focus' or k == 'destroy' or k == 'lower' then
			return method(k)
		end
		return nil
	end })
end
local slotNames = {} -- text of the name labels on slots
g_ui = { importStyle = function() end, createWidget = function(style)
	local w = W()
	if style == 'ContainersSlotName' then
		w.setText = function(self, v) table.insert(slotNames, v) end
	end
	lastWidget = lastWidget or {}
	lastWidget[style] = w
	return w
end, getDraggingWidget = function() return nil end }
rootWidget = W()
function string.trim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end
g_clock = { millis = function() return 0 end }
local store = {}
g_settings = {
	getNode = function(k) return store[k] end, setNode = function(k, v) store[k] = v end,
	save = function() end, getBoolean = function() return false end, getString = function() return '' end,
	exists = function() return false end,
}
g_platform = { isMobile = function() return true end }
g_window = { getMousePosition = function() return { x = 0, y = 0 } end }
modules = {
	client_options = { getOption = function() return false end },
	game_interface = { getRootPanel = function() return W() end },
}
local handlers = {}
function connect(_, t) for k, f in pairs(t) do handlers[k] = f end end
function disconnect() end
function addEvent(f) f() end
function scheduleEvent() end
function tr(s) return s end
local opcodeHandler
ProtocolGame = { registerExtendedOpcode = function(op, f) if op == 108 then opcodeHandler = f end end,
	unregisterExtendedOpcode = function() end }

-- items and containers
local Item = {}
Item.__index = Item
local function bag(uid) return setmetatable({ id = 2853, uid = uid }, Item) end
local function thing(id) return setmetatable({ id = id }, Item) end
function Item:getId() return self.id end
function Item:isContainer() return self.uid ~= nil end
function Item:getCount() return 1 end
function Item:getPosition() return self.pos end
function Item:isPickupable() return true end
function Item:isMultiUse() return false end
local C = {}
C.__index = C
function C:getId() return self.cid end
function C:getItems() return self.items end
function C:getItem(slot) return self.items[slot + 1] end
function C:getItemsCount() return #self.items end
function C:getCapacity() return 20 end
function C:getName() return 'bag' end
function C:isClosed() return self.closed end
function C:getContainerItem() return self.item end
function C:getSlotPosition(slot) return { x = 65535, y = 64 + self.cid, z = slot } end
local open = {} -- cid -> container
g_game = {
	getContainers = function() return open end, getCharacterName = function() return 'Tester' end,
	use = function() end, open = function() end, close = function() end, move = function() end,
	isOnline = function() return true end,
}

local env = setmetatable({}, { __index = _G })
local f = assert(loadfile(root .. '/mods/client_containers/containers.lua'))
setfenv(f, env)
f()
env.init()
-- the module's own functions, to rename a tab as the Rename sheet does
local function upvalue(fn, name, seen)
	seen = seen or {}
	if seen[fn] then return nil end
	seen[fn] = true
	for i = 1, 200 do
		local n, v = debug.getupvalue(fn, i)
		if not n then break end
		if n == name then return v end
		if type(v) == 'function' then
			local found = upvalue(v, name, seen)
			if found then return found end
		end
	end
end
local function find(name)
	for _, fn in pairs(env) do
		if type(fn) == 'function' then
			local v = upvalue(fn, name)
			if v then return v end
		end
	end
end
local openRename, displayName, slotKey, nameAt = find('openRename'), find('displayName'), find('slotKey'), find('nameAt')
-- (before this change: names by place only)
nameAt = nameAt or function(n, k) local v = n and k and n[k] return v ~= nil and tostring(v) or nil end
slotKey = slotKey or function(tab, slot) return tab.key and (tab.key .. '/' .. slot) end
assert(openRename and displayName and nameAt, 'module functions not found')
local function tabOf(container)
	for _, tab in ipairs(find('tabs')) do if tab.container == container then return tab end end
	for _, tab in ipairs(find('quietTabs')) do if tab.container == container then return tab end end
end
local function names() return (store.client_containers_names or {}).Tester or {} end
local function rename(container, text)
	openRename(tabOf(container))
	local panel = lastWidget.ContainersRenameSheet:getChildById('panel')
	panel:getChildById('name'):setText(text)
	pcall(panel:getChildById('ok').onClick)
end
local function labelOf(container, slot)
	local tab = tabOf(container)
	return nameAt(names(), slotKey(tab, slot))
end
local function named(name)
	for _, e in ipairs(env.getNamedContainers()) do if e.name == name then return e.container end end
end

-- the fake server --------------------------------------------------------------
local withIds = true
local function sendIds(c)
	if not withIds then return end
	local parts = { tostring(c.cid), tostring(c.item.uid or 0) }
	for i, it in ipairs(c.items) do if it.uid then parts[#parts + 1] = (i - 1) .. ':' .. it.uid end end
	pcall(opcodeHandler, nil, 108, table.concat(parts, ' '))
end
-- the player opens a container item (from a slot or the inventory)
local function openItem(item, cid, items)
	local c = setmetatable({ cid = cid, items = items or {}, item = item }, C)
	open[cid] = c
	pcall(env.g_game and g_game.open or function() end, item) -- (containers wraps g_game.open)
	pcall(handlers.onOpen, c)
	sendIds(c)
	return c
end
local function add(c, it)
	table.insert(c.items, 1, it)
	pcall(handlers.onAddItem, c)
	sendIds(c)
end
local function remove(c, it)
	for i, x in ipairs(c.items) do if x == it then table.remove(c.items, i) end end
	pcall(handlers.onRemoveItem, c)
	sendIds(c)
end
local function closeAll()
	for cid in pairs(open) do open[cid] = nil end
	pcall(handlers.onGameEnd)
end

for _, ids in ipairs({ true, false }) do
	withIds = ids
	local tag = ids and '' or ' (server without ids)'
	store = {}
	local backpackItem = bag(1000)
	backpackItem.pos = { x = 65535, y = 3, z = 0 }
	local loot = bag(2000)
	local bp = openItem(backpackItem, 0, { thing(3031), loot })
	loot.pos = { x = 65535, y = 64, z = 1 }
	local lootC = openItem(loot, 1)
	rename(lootC, 'Loot')
	check('named bag shows its name' .. tag, displayName(tabOf(lootC)) == 'Loot' and labelOf(bp, 1) == 'Loot')
	-- an item picked up: every slot moves one down
	add(bp, thing(3577))
	if ids then
		check('after a pick-up the name stays on the bag (label on its new slot)' .. tag,
			labelOf(bp, 2) == 'Loot' and labelOf(bp, 1) == nil and named('Loot') == lootC)
	else
		check('server without ids: the label stays on the old slot, as before' .. tag, labelOf(bp, 1) == 'Loot')
	end
	-- relog: the bag is now at slot 2
	closeAll()
	backpackItem.pos = { x = 65535, y = 3, z = 0 }
	bp = openItem(backpackItem, 0, { thing(3577), thing(3031), loot })
	loot.pos = { x = 65535, y = 64, z = 2 }
	lootC = openItem(loot, 1)
	if ids then
		check('after relogging the bag keeps its name in its new slot' .. tag,
			displayName(tabOf(lootC)) == 'Loot' and labelOf(bp, 2) == 'Loot' and named('Loot') == lootC)
	end
	-- the bag moved into another bag, opened from there
	if ids then
		local other = bag(3000)
		add(bp, other)
		other.pos = { x = 65535, y = 64, z = 0 }
		local otherC = openItem(other, 2, {})
		remove(bp, loot)
		add(otherC, loot)
		check('moved into another bag: its slot there shows the name' .. tag, labelOf(otherC, 0) == 'Loot')
		loot.pos = { x = 65535, y = 64 + 2, z = 0 }
		pcall(handlers.onClose, lootC) open[1] = nil
		lootC = openItem(loot, 1)
		check('opened from there: still named' .. tag, displayName(tabOf(lootC)) == 'Loot' and named('Loot') == lootC)
		-- a second, unnamed bag of the same kind takes no name
		local plain = bag(4000)
		add(bp, plain)
		check('another bag of the same kind is not named' .. tag, labelOf(bp, 0) == nil)
	end
end

-- migration of names kept by place (before this change)
withIds = true
closeAll()
store = { client_containers_names = { Tester = { inv3 = 'Main', ['inv3/1'] = 'Loot', ['inv3/1/0'] = 'Deep' } } }
local backpackItem = bag(1000)
backpackItem.pos = { x = 65535, y = 3, z = 0 }
local loot = bag(2000)
local deep = bag(2500)
local bp = openItem(backpackItem, 0, { thing(3031), loot })
local n = names()
check('migration: the backpack and the bag in its slot get their names by id',
	n['id:1000'] == 'Main' and n['id:2000'] == 'Loot' and n.inv3 == nil and n['inv3/1'] == nil)
loot.pos = { x = 65535, y = 64, z = 1 }
local lootC = openItem(loot, 1, { deep })
check('migration: a bag inside it gets its name when its parent opens',
	names()['id:2500'] == 'Deep' and names()['inv3/1/0'] == nil and labelOf(lootC, 0) == 'Deep')
-- a name already kept by id wins over an old one by place
store.client_containers_names.Tester['inv3/1'] = 'Stale'
closeAll()
bp = openItem(backpackItem, 0, { thing(3031), loot })
check('migration: an old name by place does not replace a name by id',
	names()['id:2000'] == 'Loot' and names()['inv3/1'] == nil)

-- a bag opened for the loot (client_automations.openQuietly) takes the name
closeAll()
store = { client_containers_names = { Tester = { ['id:2000'] = 'Loot' } } }
bp = openItem(backpackItem, 0, { loot })
loot.pos = { x = 65535, y = 64, z = 0 }
lootC = openItem(loot, 1, { bag(5000) })
local inner = lootC.items[1]
inner.pos = { x = 65535, y = 65, z = 0 }
env.openQuietly(inner, 'Loot')
local innerC = openItem(inner, 2, {})
check('opened for the loot: named by its id', names()['id:5000'] == 'Loot' and names()['inv3/0/0'] == nil)
local both = 0
for _, e in ipairs(env.getNamedContainers()) do if e.name == 'Loot' then both = both + 1 end end
check('both Loot bags are in the loot chain', both == 2)

print(fails == 0 and 'ALL PASS' or (fails .. ' FAILED'))
os.exit(fails == 0 and 0 or 1)
