-- The hub's Party page (ot-client#279): who is in the party, whether it
-- shares experience and, if not, why. The leader switches sharing on and off
-- here.
--
-- The 7.92 protocol only has the shields over the characters. The server
-- sends the rest when it changes (extended opcode 106, ot-server#25), and
-- once when asked at login; client_tasks passes it on (onPartyData):
--   {"party":{"sharing":"off|on|waiting","reason":"...","bonus":10,
--    "members":[{"name":"...","level":80,"problem":"level|range|inactive"}],
--    "invited":["..."]}}
-- The first member is the leader; no members: not in a party. A server
-- without it never answers, and the hub's button stays "Soon".

local PROBLEMS = {
    level = 'Level too low to share',
    range = 'Too far from the leader',
    inactive = 'Not fighting or healing',
}

local party -- the last answer; nil: none yet
local content -- the open page's list

-- The server sends the party (the hub's button works)
function hasParty()
    return party ~= nil
end

local function isOpen()
    return content ~= nil and not content:isDestroyed()
end

local function text(list, value, style)
    local widget = g_ui.createWidget(style or 'OtText', list)
    widget:setText(value)
    widget:setMarginBottom(6)
    return widget
end

local function heading(list, value)
    g_ui.createWidget('OtHeading', list).text:setText(value)
end

local function isLeader()
    local player = g_game.getLocalPlayer()
    local leader = party.members[1]
    return player ~= nil and leader ~= nil and player:getName() == leader.name
end

-- The server refuses to switch sharing or to leave in a fight, and its message
-- is behind this page: say it here
local function refusedInFight(message)
    local player = g_game.getLocalPlayer()
    if player and bit.band(player:getStates(), PlayerStates.Swords) ~= 0 then
        showHelp(message)
        return true
    end
    return false
end

local function renderSharing(list)
    local on = party.sharing ~= 'off'
    heading(list, tr('Shared experience'))
    if isLeader() then
        local row = g_ui.createWidget('OtSettingRow', list)
        row.title:setText(tr('Share experience'))
        row.help.onClick = function()
            showHelp(tr('Everyone in the party gets an equal part of every monster\'s experience, with a bonus for each member. You can switch it when you are not in a fight.'))
        end
        row.controls:setWidth(40)
        local check = g_ui.createWidget('OtCheck', row.controls)
        check:setId('share')
        check:setChecked(on)
        -- (the tick follows the server's answer: it refuses in a fight)
        check.onClick = function()
            if not refusedInFight(tr('You can switch shared experience when your fight is over.')) then
                g_game.partyShareExperience(not on)
            end
        end
    end
    if party.sharing == 'on' then
        text(list, tr('Active: +%d%% experience, shared equally.', party.bonus or 0), 'PartySharing'):setOn(true)
    elseif on then
        text(list, tr('On, but waiting. %s', party.reason or ''), 'PartySharing')
    elseif isLeader() then
        text(list, tr('Off: everyone gets experience for their own damage.'), 'OtHint')
    else
        text(list, tr('Off. %s can switch it on.', party.members[1].name), 'OtHint')
    end
end

local function renderMembers(list)
    heading(list, tr('Members'))
    for index, member in ipairs(party.members) do
        local row = g_ui.createWidget('PartyMember', list)
        row.name:setText(member.name or '')
        local level = tr('Level %d', member.level or 0)
        row.level:setText(index == 1 and (tr('Leader') .. '  -  ' .. level) or level)
        local problem = PROBLEMS[member.problem]
        if problem then
            row.problem:setText(tr(problem))
            row.problem:setVisible(true)
            row:setOn(true)
        end
    end
    local invited = party.invited or {}
    if #invited > 0 then
        text(list, tr('Invited: %s', table.concat(invited, ', ')), 'OtHint'):setMarginTop(6)
    end
end

local function render()
    local scroll = isOpen() and content:getParent():getParent().listScroll:getValue() or 0
    local list, panel = hubPage(tr('Party'))
    content = nil
    if not list then
        return
    end
    -- (the page is open for as long as this widget lives)
    content = g_ui.createWidget('PartyPage', list)
    if not party or #party.members == 0 then
        text(content, tr('You are not in a party.'))
        text(content, tr('Open a player\'s menu in the game and choose Invite to Party, or Join when they invited you.'), 'OtHint')
        return
    end
    renderSharing(content)
    renderMembers(content)
    local leave = g_ui.createWidget('OtButtonDanger', content)
    leave:setText(tr('Leave party'))
    leave:setMarginTop(12)
    leave.onClick = function()
        if not refusedInFight(tr('You can leave the party when your fight is over.')) then
            g_game.partyLeave()
        end
    end
    -- keep the place in the list when the party changed
    addEvent(function()
        if isOpen() then
            panel.listScroll:setValue(scroll)
        end
    end)
end

-- The server's news (client_tasks passes it on)
function onPartyData(data)
    data.members = type(data.members) == 'table' and data.members or {}
    party = data
    if isOpen() then
        render()
    end
end

-- Another character, maybe another server
function resetParty()
    party = nil
end

-- From the hub's Party button
function showParty()
    render()
end
