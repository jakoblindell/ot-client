UIGameMap = extends(UIMap, 'UIGameMap')

function UIGameMap.create()
    local gameMap = UIGameMap.internalCreate()
    gameMap:setKeepAspectRatio(true)
    gameMap:setVisibleDimension({
        width = 15,
        height = 11
    })
    gameMap:setDrawLights(true)
    return gameMap
end

function UIGameMap:onDragEnter(mousePos)
    local tile = self:getTile(mousePos)
    if not tile then
        return false
    end

    local thing = tile:getTopMoveThing()
    if not thing then
        return false
    end

    if thing:isItem() and not thing:isNotMoveable() then
        UIDragIcon:display(thing)
    end

    self.currentDragThing = thing

    -- Use native cursor when enabled, otherwise use custom cursor
    if modules.client_options and modules.client_options.getOption('nativeCursor') then
        g_window.setSystemCursor('cross')
    else
        g_mouse.pushCursor('target')
    end
    self.allowNextRelease = false
    return true
end

function UIGameMap:onDragLeave(droppedWidget, mousePos)
    self.currentDragThing = nil
    self.hoveredWho = nil
    -- Restore cursor
    if modules.client_options and modules.client_options.getOption('nativeCursor') then
        g_window.restoreMouseCursor()
    else
        g_mouse.popCursor('target')
    end
    UIDragIcon:hide()
    return true
end

function UIGameMap:onDrop(widget, mousePos)
    if not self:canAcceptDrop(widget, mousePos) then
        return false
    end

    local tile = self:getTile(mousePos)
    if not tile then
        return false
    end

    local thing = widget.currentDragThing
    local thingPos = thing:getPosition()
    if not thingPos then
        return false
    end

    local thingTile = thing:getTile()
    if thingPos.x ~= 65535 then
        if not thingTile then
            return false
        end
        if thingTile:getThingStackPos(thing) == -1 then
            return false
        end
    end

    local toPos = tile:getPosition()
    if thingPos.x == toPos.x and thingPos.y == toPos.y and thingPos.z == toPos.z then
        return false
    end

    if thing:isItem() and thing:getCount() > 1 then
        modules.game_interface.moveStackableItem(thing, toPos)
    else
        g_game.move(thing, toPos, 1)
    end

    UIDragIcon:hide()
    return true
end

-- A creature is drawn one square large, up to 8 pixels up and to the left of
-- the square it stands on, and between two squares while it walks
local SPRITE = 32
local DISPLACEMENT = 8

local function drawnOffset(creature)
    if not creature:isWalking() then
        return 0, 0
    end
    local duration = creature:getStepDuration(true)
    if duration < 1 then
        return 0, 0
    end
    local left = SPRITE * (1 - math.min(1, creature:getWalkTicksElapsed() / duration))
    local direction = creature:getDirection()
    local x, y = 0, 0
    if direction == East or direction == NorthEast or direction == SouthEast then
        x = -left
    elseif direction == West or direction == NorthWest or direction == SouthWest then
        x = left
    end
    if direction == North or direction == NorthEast or direction == NorthWest then
        y = left
    elseif direction == South or direction == SouthEast or direction == SouthWest then
        y = -left
    end
    return x, y
end

-- Ground that nothing happens with when it is used. The client data does not
-- tell; the list of things with a use comes from the server's item file.
function UIGameMap.isBareGround(thing)
    if not thing or not (thing:isGround() or thing:isGroundBorder()) or thing:isForceUse() then
        return false
    end
    local data = modules.client_mobile and modules.client_mobile.Data792
    return data ~= nil and not data.usable[thing:getId()]
end

-- The creature drawn at a point of the game view, the nearest one if several
-- are. The own character only counts with withSelf, otherwise it is skipped.
function UIGameMap:getCreatureAt(mousePos, withSelf)
    local player = g_game.getLocalPlayer()
    local position = player and player:getPosition()
    local tile = self:getTile(mousePos)
    if not position or not tile or tile:getPosition().z ~= position.z then
        return nil
    end

    local bare = UIGameMap.isBareGround(tile:getTopUseThing())
    local best, bestDistance
    for _, creature in ipairs(g_map.getSpectators(position, false)) do
        if creature:canBeSeen() and (withSelf or creature ~= player) then
            local rect = self:getTileRect(creature:getPosition())
            if rect and rect.width > 0 then
                local x, y = drawnOffset(creature)
                x = (mousePos.x - rect.x) * SPRITE / rect.width - x
                y = (mousePos.y - rect.y) * SPRITE / rect.height - y
                -- the part that sticks out of the square does not cover things
                -- to use beside a creature that stands
                local out = (bare or creature:isWalking()) and DISPLACEMENT or 0
                if x >= -out and y >= -out and x < SPRITE and y < SPRITE then
                    local middle = (SPRITE - DISPLACEMENT) / 2
                    local distance = (x - middle) ^ 2 + (y - middle) ^ 2
                    if not best or distance < bestDistance then
                        best, bestDistance = creature, distance
                    end
                end
            end
        end
    end
    return best
end

-- What is under the mouse counts when the button goes down: while walking,
-- the view moves on before it comes up again
function UIGameMap:onMousePress(mousePosition, mouseButton)
    if not self:isDragging() then
        self.allowNextRelease = true
    end
    local tile = self:getTile(mousePosition)
    self.pressed = self.pressed or {}
    self.pressed[mouseButton] = {
        creature = self:getCreatureAt(mousePosition),
        walkPosition = self:getPosition(mousePosition),
        tilePosition = tile and tile:getPosition()
    }
end

function UIGameMap:onMouseMove()
    return false
end

function UIGameMap:onMouseRelease(mousePosition, mouseButton)
    if not self.allowNextRelease then
        return true
    end

    local pressed = self.pressed and self.pressed[mouseButton] or {}
    if self.pressed then
        self.pressed[mouseButton] = nil
    end
    local autoWalkPos = pressed.walkPosition or self:getPosition(mousePosition)

    -- happens when clicking outside of map boundaries
    if not autoWalkPos then
        return false
    end

    local localPlayerPos = g_game.getLocalPlayer():getPosition()
    if autoWalkPos.z ~= localPlayerPos.z then
        local dz = autoWalkPos.z - localPlayerPos.z
        autoWalkPos.x = autoWalkPos.x + dz
        autoWalkPos.y = autoWalkPos.y + dz
        autoWalkPos.z = localPlayerPos.z
    end

    local lookThing
    local useThing
    local creatureThing
    local multiUseThing
    local attackCreature

    local tile
    if pressed.tilePosition then
        tile = g_map.getTile(pressed.tilePosition)
    else
        tile = self:getTile(mousePosition)
    end
    if tile then
        lookThing = tile:getTopLookThing()
        useThing = tile:getTopUseThing()
        creatureThing = tile:getTopCreature()
    end

    local autoWalkTile = g_map.getTile(autoWalkPos)
    if autoWalkTile then
        attackCreature = autoWalkTile:getTopCreature()
    end

    local creature = pressed.creature
    if creature and not g_map.getCreatureById(creature:getId()) then
        return true -- it died or left the view while the button was down
    end
    if not pressed.walkPosition then
        creature = self:getCreatureAt(mousePosition)
    end
    if creature then
        lookThing, creatureThing, attackCreature = creature, creature, creature
    end

    local ret = modules.game_interface.processMouseAction(mousePosition, mouseButton, autoWalkPos, lookThing, useThing,
        creatureThing, attackCreature)
    if ret then
        self.allowNextRelease = false
    end

    return ret
end

function UIGameMap:canAcceptDrop(widget, mousePos)
    if not widget or not widget.currentDragThing then
        return false
    end

    local children = rootWidget:recursiveGetChildrenByPos(mousePos)
    for i = 1, #children do
        local child = children[i]
        if child == self then
            return true
        elseif not child:isPhantom() then
            return false
        end
    end

    error('Widget ' .. self:getId() .. ' not in drop list.')
    return false
end
