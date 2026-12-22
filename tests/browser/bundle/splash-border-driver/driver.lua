-- Test driver for tests/browser/bundle/splash-border.test.js (ot-client#215),
-- added to a copy of the bundle by the test, never shipped. Loads a small
-- made-up 7.92 dat (the game's own is not in the build), puts things on tiles
-- the way the server's "add tile item" packet does (no stack position) and
-- logs each tile's order as "[splash-border-test] {...}".
local GROUND, BORDER, SPLASH, PLAIN_SPLASH = 100, 101, 102, 103

-- dat flags: 0 ground (with a speed), 1 ground border, 2 on bottom, 12 splash
-- (11 before 7.80 made room for 8, charges); 255 ends the list
local FLAGS = {
    [GROUND] = '\0\150\0',
    [BORDER] = '\1',
    [SPLASH] = '\2\12',
    [PLAIN_SPLASH] = '\12',
}
local function dat()
    -- signature, then the last id of items, creatures, effects and missiles
    local parts = { '\1\0\0\0', string.char(PLAIN_SPLASH, 0), '\0\0', '\0\0', '\0\0' }
    for id = GROUND, PLAIN_SPLASH do
        -- 1x1, one layer, one pattern each way, one phase; no sprite (id 0)
        parts[#parts + 1] = FLAGS[id] .. '\255' .. '\1\1\1\1\1\1\1' .. '\0\0'
    end
    return table.concat(parts)
end

local function ids(tile)
    local list = {}
    for _, thing in ipairs(tile:getThings()) do list[#list + 1] = thing:getId() end
    return '[' .. table.concat(list, ',') .. ']'
end

local x = 100
local function tileWith(...)
    x = x + 1
    local pos = { x = x, y = 100, z = 7 }
    for _, id in ipairs({ ... }) do g_map.addThing(Item.create(id, 1), pos, -1) end
    return g_map.getTile(pos)
end

local function run()
    -- (where the client looks for them when its version is set; without them
    -- it goes back to no version)
    g_resources.makeDir('/data')
    g_resources.makeDir('/data/things')
    g_resources.makeDir('/data/things/792')
    g_resources.writeFileContents('/data/things/792/Tibia.dat', dat())
    g_resources.writeFileContents('/data/things/792/Tibia.spr', '\1\0\0\0' .. '\0\0')
    g_game.setClientVersion(792)
    assert(g_things.isDatLoaded(), 'the dat did not load')
    assert(g_game.getClientVersion() == 792, 'the client is not 7.92')

    local bordered = ids(tileWith(GROUND, BORDER, SPLASH))
    -- new blood over old: the server removes the old by its stack position,
    -- the third thing on the tile
    local tile = tileWith(GROUND, BORDER, SPLASH)
    tile:removeThing(tile:getThing(2))
    local removed = ids(tile)
    local plain = ids(tileWith(GROUND, BORDER, PLAIN_SPLASH))
    g_logger.info(string.format('[splash-border-test] {"bordered":%s,"removed":%s,"plain":%s}', bordered, removed, plain))
end

function init()
    if (g_platform.getBrowserConfigString('splashBorderTest') or '') == '' then
        return
    end
    scheduleEvent(function()
        local ok, err = pcall(run)
        if not ok then g_logger.error('[splash-border-test] error ' .. tostring(err)) end
    end, 1000)
end
