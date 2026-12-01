-- Free capacity above 655 oz (ot-client#187, ot-server#70). The 7.92 stats
-- packet has 16 bits for free capacity in hundredths of an oz, so anything
-- above 655.35 oz does not fit. At game start the client asks our server for
-- 32 bits (extended opcode 107). The server answers with the same opcode, and
-- every stats packet after the answer has 32 bits, so the client reads 32 bits
-- (GameDoubleFreeCapacity) only from the answer on. A server that does not
-- know the opcode never answers, and the client keeps reading 16 bits.

local FREE_CAPACITY_OPCODE = 107
-- from 8.40 on the protocol itself has 32 bits (game_features turns it on)
local NATIVE_FROM_VERSION = 840

local function managed()
    return g_game.getClientVersion() < NATIVE_FROM_VERSION
end

local function onFreeCapacityAnswer(protocol, opcode, buffer)
    if managed() then
        g_game.enableFeature(GameDoubleFreeCapacity)
    end
end

local function askForFreeCapacity32()
    if not managed() then
        return
    end
    local protocol = g_game.getProtocolGame()
    if protocol then
        protocol:sendExtendedOpcode(FREE_CAPACITY_OPCODE, '32')
    end
end

local function onCapacityGameEnd()
    if managed() then
        g_game.disableFeature(GameDoubleFreeCapacity)
    end
end

local function onCapacityGameStart()
    -- each connection starts with 16 bits until the server answers
    onCapacityGameEnd()
    askForFreeCapacity32()
end

function initFreeCapacity()
    ProtocolGame.registerExtendedOpcode(FREE_CAPACITY_OPCODE, onFreeCapacityAnswer)
    connect(g_game, { onGameStart = onCapacityGameStart, onGameEnd = onCapacityGameEnd })
    -- loaded in the middle of a game: the server answers again (the feature
    -- stays as it is until then)
    if g_game.isOnline() then
        askForFreeCapacity32()
    end
end

function terminateFreeCapacity()
    ProtocolGame.unregisterExtendedOpcode(FREE_CAPACITY_OPCODE)
    disconnect(g_game, { onGameStart = onCapacityGameStart, onGameEnd = onCapacityGameEnd })
    -- in a game the feature stays: the server keeps sending 32 bits on this
    -- connection
    if not g_game.isOnline() then
        onCapacityGameEnd()
    end
end
