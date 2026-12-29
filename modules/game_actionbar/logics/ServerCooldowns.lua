-- Cooldowns the server tells us about (ot-client#30). The 7.92 protocol has
-- no cooldown messages, so our server sends them on extended opcode 106
-- (client_tasks passes them on) when a wait starts:
--   {"cooldown":{"kind":"spell","ms":2000}}
-- Kinds: "spell", the one exhaust that all spells and runes share, and
-- "item", the delay after using an item with something (fluids, tools).
-- Servers that don't send them leave the slots as they are.

-- kind -> { startTime, exhaustion }
local serverCooldowns = {}

function resetServerCooldowns()
    serverCooldowns = {}
end

-- Milliseconds left of the kind's wait, 0 when there is none
function getServerCooldownRemaining(kind)
    local cooldown = serverCooldowns[kind]
    if not cooldown then
        return 0
    end
    return math.max(0, cooldown.startTime + cooldown.exhaustion - g_clock.millis())
end

-- Which wait the button's action has to sit out, if any
local function getCooldownKind(button)
    local cache = button.cache
    if not cache or not button.cooldown then
        return nil
    end
    if cache.isSpell or cache.isRuneSpell then
        return 'spell'
    end
    if (cache.itemId or 0) == 0 or cache.actionType == UseTypes["Equip"] then
        return nil
    end
    local item = button.item and button.item:getItem()
    return item and item:isMultiUse() and 'item' or nil
end

local function hideReadyFlash(button)
    if button.ready then
        g_effects.cancelFade(button.ready)
        button.ready:setOpacity(0)
    end
end

local function showReadyFlash(button)
    if button.ready then
        button.ready:setOpacity(1)
        g_effects.fadeOut(button.ready, 400)
    end
end

-- Shows what is left of the wait on the button, then the flash
local function showCooldown(button, remaining)
    local options = modules.client_options
    if not options.getOption("graphicalCooldown") and not options.getOption("cooldownSecond") then
        return
    end
    hideReadyFlash(button)
    updateCooldown(button, remaining)
    removeEvent(button.cache.removeCooldownEvent)
    button.cache.removeCooldownEvent = scheduleEvent(function()
        if button:isDestroyed() then
            return
        end
        removeCooldown(button)
        showReadyFlash(button)
    end, remaining)
end

-- After a button got its action (again): the wait that is still running
function restoreServerCooldown(button)
    local kind = getCooldownKind(button)
    local remaining = kind and getServerCooldownRemaining(kind) or 0
    if remaining > 0 then
        showCooldown(button, remaining)
    end
end

function onServerCooldown(data)
    local kind, ms = data.kind, tonumber(data.ms)
    if type(kind) ~= 'string' or not ms or ms <= 0 then
        return
    end
    -- a longer wait that is already running stays, as on the server
    if getServerCooldownRemaining(kind) >= ms then
        return
    end
    serverCooldowns[kind] = { startTime = g_clock.millis(), exhaustion = ms }

    for _, actionbar in pairs(activeActionBars) do
        for _, button in pairs(actionbar.tabBar:getChildren()) do
            local cache = button.cache
            if cache and hasMultiActions(cache.multiActions) then
                -- (the slot may show another of its actions meanwhile)
                updateMultiButtonState(button)
                scheduleMultiActionCooldownEvent(button, 'server_' .. kind, ms)
            end
            if getCooldownKind(button) == kind then
                showCooldown(button, ms)
            end
        end
    end
end
