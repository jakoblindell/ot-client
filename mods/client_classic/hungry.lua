-- The hunger symbol under the equipment. The 7.92 protocol does not say when
-- the character has no food left; our server does (jakoblindell/ot-server,
-- sendHungry): extended opcode 109, "1" hungry, "0" not, at login and when it
-- changes.

local HUNGRY_OPCODE = 109

local function onHungry(protocol, opcode, buffer)
    modules.game_interface.StatsBar.onHungryChange(buffer == '1' and 0 or 1, 0)
end

function initHungry()
    ProtocolGame.registerExtendedOpcode(HUNGRY_OPCODE, onHungry)
end

function terminateHungry()
    ProtocolGame.unregisterExtendedOpcode(HUNGRY_OPCODE)
end
