-- Unopened corpses shine for the players who may loot them: the killer and
-- their party. The server says which corpses are the player's (extended
-- opcode 101):
--   new x y z itemId [stackpos]      a corpse of yours (or your party's) was dropped
--   opened x y z [itemId [stackpos]] you (or a party member) opened it
-- (older servers leave out the stack position, or both fields).
--
-- Several corpses can lie on one tile, and someone else's protected corpse
-- can be on top of yours. So each mark remembers the very item it was given
-- for (the item at that stack position when the message arrives, or else
-- the top container with that id). The item changes when the corpse decays
-- or the tile comes back into view; the mark then takes another container
-- on the tile that no other mark has, skipping the ones the server refused
-- ("You are not the owner."). The shine is put back twice a second.
--
-- A refusal that says when the protection ends ("You may skin it in N
-- seconds.", for the knife or stake) of the very item the server named in
-- "new" is still yours or your party's kill (you left the party since): the
-- mark keeps it, rests until then, and it is tried once more.

local CORPSE_OPCODE = 101
local SHINE_COLOR = '#ffe8a0'
local SCAN_INTERVAL = 500
-- a mark whose tile is out of view is dropped after this long (corpses are
-- gone by then)
local MARK_LIFETIME = 30 * 60 * 1000
-- a refusal belongs to the last open (or knife, stake) tried this recently
local REFUSAL_WINDOW = 2000
local NOT_OWNER = '^You are not the owner%.'
-- "You are not the owner. You may skin it in 8 seconds."
local PROTECTION_LEFT = 'in (%d+) seconds?%.$'

-- "x,y,z" -> { pos = Position, refused = { Item }, at = millis,
--              corpses = { { id = n, item = Item|nil, stackpos = n,
--                            exact = the item the server named in "new",
--                            restUntil = millis, rested = bool } } }
local marks = {}
local shining = {} -- items currently highlighted
local lastTry -- { key = "x,y,z", item = Item, at = millis }
local scanEvent

local function key(pos)
    return pos.x .. ',' .. pos.y .. ',' .. pos.z
end

local function enabled()
    local options = modules.client_options
    return not options or not options.getOption or options.getOption('showUnopenedCorpses') ~= false
end

local function clearShine()
    for _, item in ipairs(shining) do
        item:setHighlight('#ffffff') -- white: no highlight
    end
    shining = {}
end

-- The containers on a tile, the top one first
local function corpsesOn(tile)
    local found = {}
    for _, item in ipairs(tile:getItems()) do
        if item:isContainer() then
            table.insert(found, item)
        end
    end
    return found
end

local function contains(list, item)
    for _, other in ipairs(list) do
        if other == item then
            return true
        end
    end
    return false
end

-- The container at a stack position the server named, if it is one
local function containerAt(tile, stackpos, id)
    local thing = stackpos and tile:getThing(stackpos)
    if thing and thing:isItem() and thing:isContainer() and (not id or thing:getId() == id) then
        return thing
    end
end

-- Keeps each corpse of a mark on an item that is on the tile: the one it
-- has, or else a container no other corpse of the mark has and the server
-- did not refuse: first the one at the corpse's last stack position (a
-- decaying corpse becomes a new item in the same place), then one with its
-- last id, then any
local function resolve(mark, tile)
    local onTile = corpsesOn(tile)
    local taken = {}
    for _, corpse in ipairs(mark.corpses) do
        if corpse.item and not contains(onTile, corpse.item) then
            corpse.item = nil
            corpse.exact = false
        end
        if corpse.item then
            corpse.stackpos = corpse.item:getStackPos()
            table.insert(taken, corpse.item)
        end
    end
    local refused = {}
    for _, item in ipairs(mark.refused) do
        if contains(onTile, item) then
            table.insert(refused, item)
        end
    end
    mark.refused = refused
    for _, corpse in ipairs(mark.corpses) do
        local same = not corpse.item and containerAt(tile, corpse.stackpos)
        if same and not contains(taken, same) and not contains(refused, same) then
            corpse.item = same
            corpse.id = same:getId()
            table.insert(taken, same)
        end
        if not corpse.item then
            local fallback
            for _, item in ipairs(onTile) do
                if not contains(taken, item) and not contains(refused, item) then
                    if item:getId() == corpse.id then
                        corpse.item = item
                        break
                    end
                    fallback = fallback or item
                end
            end
            corpse.item = corpse.item or fallback
            if corpse.item then
                corpse.id = corpse.item:getId()
                table.insert(taken, corpse.item)
            end
        end
    end
    return onTile
end

local function scan()
    clearShine()
    if not g_game.isOnline() then
        return
    end
    local now = g_clock.millis()
    for id, mark in pairs(marks) do
        local tile = g_map.getTile(mark.pos)
        if tile then
            if #resolve(mark, tile) == 0 then
                -- the corpse decayed away or was moved
                marks[id] = nil
            else
                mark.at = now
                if enabled() then
                    for _, corpse in ipairs(mark.corpses) do
                        if corpse.item then
                            corpse.item:setHighlight(SHINE_COLOR)
                            table.insert(shining, corpse.item)
                        end
                    end
                end
            end
        elseif now - mark.at > MARK_LIFETIME then
            marks[id] = nil
        end
    end
end

local function onNew(pos, itemId, stackpos)
    local id = key(pos)
    local mark = marks[id] or { pos = pos, corpses = {}, refused = {} }
    mark.at = g_clock.millis()
    marks[id] = mark
    local tile = g_map.getTile(pos)
    local item = tile and containerAt(tile, stackpos, itemId)
    -- (the very item the server named)
    local exact = item and true or false
    if tile and not item then
        -- an older server: the top container with this id that no other
        -- corpse of the mark has (a new corpse lies on top)
        local taken = {}
        for _, corpse in ipairs(mark.corpses) do
            table.insert(taken, corpse.item)
        end
        for _, candidate in ipairs(corpsesOn(tile)) do
            if candidate:getId() == itemId and not contains(taken, candidate) then
                item = candidate
                break
            end
        end
    end
    table.insert(mark.corpses, { id = itemId, item = item, stackpos = item and item:getStackPos(), exact = exact })
end

-- "opened" comes to the killer and every party member when any of them
-- opens the corpse, and again each time someone opens it: it clears the mark
-- of that very corpse only
local function onOpened(pos, itemId, stackpos)
    local mark = marks[key(pos)]
    if not mark then
        return
    end
    local tile = g_map.getTile(pos)
    local index
    if stackpos then
        if tile then
            local opened = containerAt(tile, stackpos, itemId)
            if opened then
                -- (a mark whose corpse decayed finds it again first)
                resolve(mark, tile)
                for i, corpse in ipairs(mark.corpses) do
                    if corpse.item == opened then
                        index = i
                        break
                    end
                end
            end
        else
            -- opened by a party member out of our view
            for i, corpse in ipairs(mark.corpses) do
                if corpse.id == itemId then
                    index = i
                    break
                end
            end
        end
    else
        -- an older server does not say which: the one we just tried, else
        -- one that lost its item (a decayed corpse, a tile seen again),
        -- else the first
        local opened = lastTry and lastTry.key == key(pos) and g_clock.millis() - lastTry.at < REFUSAL_WINDOW and lastTry.item
        for i, corpse in ipairs(mark.corpses) do
            if opened and corpse.item == opened then
                index = i
                break
            end
        end
        if not index then
            for i, corpse in ipairs(mark.corpses) do
                if not corpse.item or (tile and not contains(corpsesOn(tile), corpse.item)) then
                    index = i
                    break
                end
            end
        end
        index = index or 1
    end
    if index then
        table.remove(mark.corpses, index)
    end
    if #mark.corpses == 0 then
        marks[key(pos)] = nil
    end
end

local function onCorpseMessage(protocol, opcode, buffer)
    local kind, x, y, z, rest = buffer:match('^(%a+) (%d+) (%d+) (%d+) ?(.*)$')
    if not kind then
        return
    end
    local pos = { x = tonumber(x), y = tonumber(y), z = tonumber(z) }
    local itemId, stackpos = rest:match('^(%d+) ?(%d*)')
    itemId = tonumber(itemId)
    stackpos = tonumber(stackpos)
    if itemId == 0 then
        itemId = nil
    end
    if kind == 'new' and itemId then
        onNew(pos, itemId, stackpos)
    elseif kind == 'opened' then
        onOpened(pos, itemId, stackpos)
    end
    scan()
end

-- The server refused the last corpse tried: it is someone else's (still
-- protected); the mark takes another container on that tile. Unless it is
-- the very item of the mark and the server says when the protection ends:
-- then the mark waits for that, once
local function onTextMessage(mode, text)
    if not lastTry or not text:find(NOT_OWNER) or g_clock.millis() - lastTry.at > REFUSAL_WINDOW then
        return
    end
    local mark = marks[lastTry.key]
    if mark then
        local left = tonumber(text:match(PROTECTION_LEFT))
        for _, corpse in ipairs(mark.corpses) do
            if corpse.item == lastTry.item then
                if corpse.exact and left and not corpse.rested then
                    -- (a second more, for the rounding and the trip to the server)
                    corpse.restUntil = g_clock.millis() + (left + 1) * 1000
                    corpse.rested = true
                else
                    table.insert(mark.refused, lastTry.item)
                    corpse.item = nil
                    corpse.exact = false
                end
            end
        end
    end
    lastTry = nil
    scan()
end

-- Your unopened corpses that are in view (not those waiting for their
-- protection to end):
-- { { pos = Position, item = Item, mark = table } } (mark: the same table for
-- the same corpse while it is marked; client_automations opens them)
function getMyCorpses()
    local list = {}
    local now = g_clock.millis()
    for _, mark in pairs(marks) do
        local tile = g_map.getTile(mark.pos)
        if tile then
            resolve(mark, tile)
            for _, corpse in ipairs(mark.corpses) do
                if corpse.item and not (corpse.restUntil and now < corpse.restUntil) then
                    table.insert(list, { pos = mark.pos, item = corpse.item, mark = corpse })
                end
            end
        end
    end
    return list
end

-- Opens one of getMyCorpses(); a refusal moves that mark to another corpse
function openMyCorpse(corpse)
    lastTry = { key = key(corpse.pos), item = corpse.item, at = g_clock.millis() }
    g_game.open(corpse.item)
end

-- Uses a tool (knife, stake) on one of getMyCorpses(); a refusal is handled
-- as for an open
function useOnMyCorpse(tool, corpse)
    lastTry = { key = key(corpse.pos), item = corpse.item, at = g_clock.millis() }
    g_game.useWith(tool, corpse.item)
end

local function onGameEnd()
    clearShine()
    marks = {}
    lastTry = nil
end

function initCorpseShine()
    ProtocolGame.registerExtendedOpcode(CORPSE_OPCODE, onCorpseMessage)
    connect(g_game, { onGameEnd = onGameEnd, onTextMessage = onTextMessage })
    scanEvent = cycleEvent(scan, SCAN_INTERVAL)
end

function terminateCorpseShine()
    ProtocolGame.unregisterExtendedOpcode(CORPSE_OPCODE)
    disconnect(g_game, { onGameEnd = onGameEnd, onTextMessage = onTextMessage })
    if scanEvent then
        removeEvent(scanEvent)
        scanEvent = nil
    end
    onGameEnd()
end
