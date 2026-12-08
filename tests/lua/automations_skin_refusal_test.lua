-- Loads client_automations with a mocked client and checks auto stake/skin
-- against skin refusals for capacity or room (ot-client#200)
-- usage: luajit automations_skin_refusal_test.lua <repository root>   (or tests/lua/run.sh)
local path = arg[1] .. '/mods/client_automations/automations.lua'
local dummy
dummy = setmetatable({}, { __index = function() return dummy end, __call = function() return dummy end })

local now = 100000
local handlers = { g_game = {}, Container = {}, LocalPlayer = {} }
local cycles = {}
local sent = {} -- what the automation did: 'use' / 'open'

local function newItem(id) return { getId = function() return id end, getCount = function() return 1 end } end
local knife = newItem(5908)
local freeCap = 100
local player = {
    getFreeCapacity = function() return freeCap end,
    getPosition = function() return { x = 100, y = 100, z = 7 } end,
    getInventoryItem = function(self, slot) return nil end,
    getName = function() return 'Tester' end,
}
local bag = { getItems = function() return { knife } end, hasParent = function() return false end,
    getContainerItem = function() return newItem(2854) end }

local corpses = {}
local function newCorpse(id)
    local c = { pos = { x = 101, y = 100, z = 7 }, item = newItem(id), mark = {} }
    table.insert(corpses, c)
    return c
end

local env = setmetatable({
    g_clock = { millis = function() return now end },
    g_game = {
        isOnline = function() return true end,
        getLocalPlayer = function() return player end,
        getContainers = function() return { bag } end,
        getCharacterName = function() return 'Tester' end,
        talk = function() end, talkChannel = function() end,
    },
    g_settings = { getString = function(key) return key == 'automations_lootFilters' and '' or 'OPTS' end,
        set = function() end, save = function() end, getNode = function() end },
    json = { decode = function(s) if s == 'OPTS' then return { openCorpse = true, stakeSkin = true } end error('no') end,
        encode = function() return '' end },
    g_platform = { isMobile = function() return true end },
    g_ui = { importStyle = function() end },
    modules = {
        client_containers = { isGroundContainer = function(c) return c.ground == true end },
        client_classic = {
            getMyCorpses = function() return corpses end,
            openMyCorpse = function(c) table.insert(sent, 'open') end,
            useOnMyCorpse = function(tool, c) table.insert(sent, 'use') end,
        },
    },
    connect = function(obj, t)
        local name = obj == env_g_game and 'g_game' or obj == env_Container and 'Container' or 'LocalPlayer'
        for k, f in pairs(t) do handlers[name][k] = f end
    end,
    disconnect = function() end,
    cycleEvent = function(f, ms) table.insert(cycles, f); return f end,
    scheduleEvent = function() return {} end,
    removeEvent = function() end,
    tr = function(s) return s end,
    Container = {}, LocalPlayer = {},
    InventorySlotFirst = 1, InventorySlotLast = 10, InventorySlotAmmo = 10,
    MessageModes = { Failure = 17, Say = 1 },
}, { __index = function(_, k) local v = _G[k]; if v ~= nil then return v end return dummy end })
env_g_game, env_Container = env.g_game, env.Container
local chunk = assert(loadfile(path))
setfenv(chunk, env)
chunk()
env.init()

local step = cycles[#cycles] -- openCorpseStep (the last cycle started)
local function tick(ms) now = now + ms; step() end
local function msg(text) return handlers.g_game.onTextMessage(17, text) end
local fails = 0
local function check(label, cond)
    print((cond and 'ok   ' or 'FAIL ') .. label)
    if not cond then fails = fails + 1 end
end
local function last() return sent[#sent] end

-- 1. skinned when it fits: a use, nothing else while waiting
local dragon = newCorpse(4025)
tick(500)
check('first try is the knife', last() == 'use' and #sent == 1)
for i = 1, 7 do tick(500) end -- 3.5 s: retried once (answer never came), never opened
check('no answer: retried after 3 s, not opened', #sent == 2 and sent[2] == 'use')

-- 2. refused for capacity within 1 s of the try
sent = {}
now = now + 3100; step() -- a try
check('try', last() == 'use')
now = now + 300
msg('This object is too heavy for you to carry.')
tick(500)
check('after a capacity refusal: opened, not skinned', last() == 'open')
local before = #sent
for i = 1, 20 do tick(500) end -- 10 s: no more knife uses
local uses = 0
for i = before + 1, #sent do if sent[i] == 'use' then uses = uses + 1 end end
check('refused: no knife use in 10 s', uses == 0)

-- 3. free capacity rises: tried again
freeCap = 101
sent = {}
tick(500)
check('free capacity rose: the knife again', last() == 'use')

-- 4. room refusal; a bag change (an item leaves your bag) allows a retry
now = now + 200
msg('There is not enough room.')
sent = {}
for i = 1, 8 do tick(500) end
local u = 0 for _, s in ipairs(sent) do if s == 'use' then u = u + 1 end end
check('room refusal: no knife use, corpse opened', u == 0 and sent[1] == 'open')
handlers.Container.onRemoveItem({ ground = true }, 1, newItem(3031)) -- from a corpse: no
sent = {}
tick(500)
check('an item leaving a corpse does not count', sent[1] ~= 'use')
handlers.Container.onRemoveItem(bag, 1, newItem(3031)) -- from your bag: yes
sent = {}
tick(500)
check('an item leaving your bag: the knife again', sent[1] == 'use')
now = now + 200
msg('You cannot put more objects in this container.')
sent = {}
for i = 1, 8 do tick(500) end
u = 0 for _, s in ipairs(sent) do if s == 'use' then u = u + 1 end end
check('container-full refusal: no knife use, corpse opened', u == 0 and sent[1] == 'open')
handlers.LocalPlayer.onInventoryChange(player, 5, nil)
sent = {}
tick(500)
check('a slot change: the knife again', sent[1] == 'use')

-- 5. a matching message later than 1 s after the try is not a refusal
now = now + 1500
msg('This object is too heavy for you to carry.')
sent = {}
for i = 1, 4 do tick(500) end
check('late message: corpse not opened, still waiting on the knife', #sent == 0 or sent[1] == 'use')

-- 6. another message right after the try is not a refusal
dragon.mark = {}
sent = {}
tick(500)
check('new corpse mark: knife', sent[1] == 'use')
now = now + 100
msg('You are not the owner. You may skin it in 3 seconds.')
sent = {}
tick(500)
check('other message: not opened', sent[1] ~= 'open')

print(fails == 0 and 'ALL OK' or (fails .. ' FAILED'))
os.exit(fails == 0 and 0 or 1)
