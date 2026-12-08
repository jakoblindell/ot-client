-- Mock test for mods/client_classic/corpses.lua + the automation's use of it
-- (the server's corpse marks, extended opcode 101, in the old "opened x y z"
-- form and the newer one with the item id and stack position)
-- usage: luajit classic_corpses_test.lua <repository root>   (or tests/lua/run.sh)
local now = 0
g_clock = { millis = function() return now end }
local tiles = {}
local opened = {} -- items g_game.open was called with
local textHandler, opcodeHandler
local Item = {}
Item.__index = Item
Item.__eq = function(a, b) return rawequal(a, b) end
local function item(id, container, owner) return setmetatable({ id = id, container = container, owner = owner }, Item) end
function Item:getId() return self.id end
function Item:isContainer() return self.container end
function Item:isItem() return true end
function Item:setHighlight(c) self.hl = c end
function Item:getStackPos() return self.tile:indexOf(self) end
local Tile = {}
Tile.__index = Tile
function Tile:getItems() local r = {} for _, t in ipairs(self.things) do if t.isItem then r[#r + 1] = t end end return r end
function Tile:getThing(i) return self.things[i + 1] end
function Tile:indexOf(it) for i, t in ipairs(self.things) do if t == it then return i - 1 end end end
-- stack: ground, creatures, then down items newest first
function Tile:addTop(it) it.tile = self table.insert(self.things, 2 + self.creatures, it) end
function Tile:replace(old, new) new.tile = self self.things[self:indexOf(old) + 1] = new end
function Tile:remove(it) table.remove(self.things, self:indexOf(it) + 1) end
local function newTile(key) local t = setmetatable({ things = { item(100, false) }, creatures = 0 }, Tile) tiles[key] = t return t end
g_map = { getTile = function(pos) return tiles[pos.x .. ',' .. pos.y .. ',' .. pos.z] end }
g_game = { isOnline = function() return true end, open = function(it) table.insert(opened, it) end }
ProtocolGame = { registerExtendedOpcode = function(_, f) opcodeHandler = f end, unregisterExtendedOpcode = function() end }
function connect(_, t) textHandler = t.onTextMessage or textHandler end
function disconnect() end
function cycleEvent() return 1 end
function removeEvent() end
modules = {}
dofile(arg[1] .. '/mods/client_classic/corpses.lua')
initCorpseShine()

local ME = 'A'
-- the server side of an open: refuse protected corpses of others
local function serverOpen(tile, it)
	local sp = tile:indexOf(it)
	if it.owner ~= ME and it.protected then
		if textHandler then textHandler(1, 'You are not the owner. You may open it in 5 seconds.') end
	else
		opcodeHandler(nil, 101, OLD and 'opened 1 1 7' or ('opened 1 1 7 ' .. it.id .. ' ' .. sp))
	end
end
local function step() -- what the automation does every 500 ms (no 3 s wait here)
	local list = getMyCorpses()
	if list[1] then
		openMyCorpse(list[1])
		local it = opened[#opened]
		now = now + 100
		serverOpen(it.tile, it)
		return it
	end
end
local fails = 0
local function check(name, ok) print((ok and 'PASS ' or 'FAIL ') .. name) if not ok then fails = fails + 1 end end

for _, old in ipairs({ false, true }) do
	OLD = old
	terminateCorpseShine()
	initCorpseShine()
	local tag = old and ' (server without stack positions)' or ''
	tiles = {}
	opened = {}
	-- 1. my corpse, then someone else's protected corpse on top
	local t = newTile('1,1,7')
	local mine = item(5967, true, 'A')
	t:addTop(mine)
	opcodeHandler(nil, 101, 'new 1 1 7 5967' .. (old and '' or (' ' .. t:indexOf(mine))))
	local theirs = item(5967, true, 'B')
	theirs.protected = true
	t:addTop(theirs)
	now = now + 500
	local it = step()
	check('opens my corpse below the other one' .. tag, it == mine and #getMyCorpses() == 0)
	check('no refusal tried' .. tag, #opened == 1)

	-- 2. the mark lost its item (tile seen again): the other corpse is tried once, then mine
	tiles = {}
	opened = {}
	t = newTile('1,1,7')
	mine = item(5967, true, 'A')
	t:addTop(mine)
	opcodeHandler(nil, 101, 'new 1 1 7 5967' .. (old and '' or (' ' .. t:indexOf(mine))))
	theirs = item(5967, true, 'B')
	theirs.protected = true
	t:addTop(theirs)
	-- the tile comes into view again: new item objects in the same order
	local mine2, theirs2 = item(5967, true, 'A'), item(5967, true, 'B')
	theirs2.protected = true
	t.things = { t.things[1], theirs2, mine2 }
	theirs2.tile, mine2.tile = t, t
	now = now + 3000
	local tries = {}
	for _ = 1, 5 do
		now = now + 3000
		local x = step()
		if x then tries[#tries + 1] = x end
	end
	check('after the tile came back: at most one refused try, then mine' .. tag, #tries <= 2 and tries[#tries] == mine2 and #getMyCorpses() == 0)
	local refusedTries = 0
	for _, x in ipairs(tries) do if x == theirs2 then refusedTries = refusedTries + 1 end end
	check('the other corpse tried at most once' .. tag, refusedTries <= 1)

	-- 3. my corpse decays (a new item in the same place) under a newer one of the same kind
	tiles = {}
	opened = {}
	t = newTile('1,1,7')
	mine = item(5967, true, 'A')
	t:addTop(mine)
	opcodeHandler(nil, 101, 'new 1 1 7 5967' .. (old and '' or (' ' .. t:indexOf(mine))))
	theirs = item(5967, true, 'B')
	theirs.protected = true
	t:addTop(theirs)
	getMyCorpses() -- a scan keeps the stack position
	local decayed = item(4005, true, 'A')
	t:replace(mine, decayed)
	now = now + 3000
	it = step()
	check('a decayed corpse of mine is found in its place' .. tag, it == decayed and #getMyCorpses() == 0)

	-- 4. two corpses of mine and one of someone else's between them, opened by hand
	tiles = {}
	opened = {}
	t = newTile('1,1,7')
	local m1 = item(5967, true, 'A')
	t:addTop(m1)
	opcodeHandler(nil, 101, 'new 1 1 7 5967' .. (old and '' or (' ' .. t:indexOf(m1))))
	theirs = item(5967, true, 'B')
	t:addTop(theirs)
	local m2 = item(5967, true, 'A')
	t:addTop(m2)
	opcodeHandler(nil, 101, 'new 1 1 7 5967' .. (old and '' or (' ' .. t:indexOf(m2))))
	-- someone else's (protection over) opened by hand: my marks stay (new server)
	now = now + 5000
	if not old then
		opcodeHandler(nil, 101, 'opened 1 1 7 5967 ' .. t:indexOf(theirs))
	end
	if not old then
		check('opening someone else\'s corpse keeps my marks', #getMyCorpses() == 2)
	end
	-- the shine is on my corpses
	check('two corpses listed or fewer' .. tag, #getMyCorpses() <= 2)
end
-- 5. party: "opened" for every open, also repeated, clears only that corpse
terminateCorpseShine() initCorpseShine()
OLD = false
tiles = {}
local t = newTile('1,1,7')
local c1 = item(5967, true, 'A') t:addTop(c1)
opcodeHandler(nil, 101, 'new 1 1 7 5967 ' .. t:indexOf(c1))
local c2 = item(5967, true, 'A') t:addTop(c2)
opcodeHandler(nil, 101, 'new 1 1 7 5967 ' .. t:indexOf(c2))
check('party: two marks', #getMyCorpses() == 2)
opcodeHandler(nil, 101, 'opened 1 1 7 5967 ' .. t:indexOf(c2)) -- a party member opens c2
local left = getMyCorpses()
check('party: opened by a member clears that corpse only', #left == 1 and left[1].item == c1)
opcodeHandler(nil, 101, 'opened 1 1 7 5967 ' .. t:indexOf(c2)) -- another member opens c2 again
check('party: a repeated opened keeps the other mark', #getMyCorpses() == 1)
-- c1 decayed into a new item; a member opens the new one
local d1 = item(4005, true, 'A') t:replace(c1, d1)
opcodeHandler(nil, 101, 'opened 1 1 7 4005 ' .. t:indexOf(d1))
check('party: opened on the decayed corpse clears its mark', #getMyCorpses() == 0)
-- out of view: cleared by id
local t2 = newTile('2,2,7')
local c3 = item(5967, true, 'A') t2:addTop(c3)
opcodeHandler(nil, 101, 'new 2 2 7 5967 ' .. t2:indexOf(c3))
tiles['2,2,7'] = nil
opcodeHandler(nil, 101, 'opened 2 2 7 5967 1')
tiles['2,2,7'] = t2
check('party: opened out of view clears the mark with that id', #getMyCorpses() == 0)
print(fails == 0 and 'ALL PASS' or (fails .. ' FAILED'))
os.exit(fails == 0 and 0 or 1)
