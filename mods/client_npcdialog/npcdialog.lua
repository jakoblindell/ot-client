-- Tap-to-talk NPC dialog. The server (extended opcode 103, JSON) describes
-- the NPC the player talks to after each answer: what it said, every word it
-- takes now (the answers to what it said first, then its keywords), whether
-- it asked a yes/no question, and its shop and travel offers as this player
-- gets them. Buttons say the words for the player (the NPC's own rules do
-- the trading); after a shop or travel choice the NPC's "Do you want...?" is
-- answered "yes" automatically. Typing still works.
-- A dialog over 8 KB comes in parts that gamelib's
-- registerExtendedJSONOpcode joins before decoding (ot-server#66).

local NPC_DIALOG_OPCODE = 103
local TEXT_COLOR = '#e8e8e8'
local KEYWORD_COLOR = '#e0b84c' -- $ot-gold
local AUTO_YES_TIMEOUT = 4000
local WORD_ROWS = 4 -- rows of words in view; more scroll
local AFFORD_COLOR = '#70d070'
local SHORT_COLOR = '#e05050'
-- Buy without asking when the goods weigh more than the free capacity
local SKIP_CAPACITY_SETTING = 'npcDialogSkipCapacityCheck'

local window
local dialog -- the last message from the server
local view = 'talk' -- 'talk', 'trade' or 'travel'
local tradeTab = 'buy'
local selected -- the chosen offer (shop or travel)
local autoYesUntil = 0
local askingCapacity = false -- Confirm asked whether to buy what cannot be carried

local function say(text)
    if g_game.isOnline() then
        g_game.talk(text)
    end
end

local function shortGold(value)
    if value >= 10000 and value % 1000 == 0 then
        return (value / 1000) .. 'k'
    end
    return tostring(value)
end

-- "{text, #color}" segments with the keywords in gold
local function coloredAnswer(text, keywords)
    text = text:gsub('[{}]', '')
    local lower = text:lower()
    local marks = {}
    for _, keyword in ipairs(keywords) do
        -- the first time it stands as a whole word
        local from, to = 0, 0
        repeat
            from, to = lower:find(keyword:lower(), to + 1, true)
        until not from or ((from == 1 or not lower:sub(from - 1, from - 1):match('%a')) and not lower:sub(to + 1, to + 1):match('%a'))
        if from then
            table.insert(marks, { from = from, to = to })
        end
    end
    table.sort(marks, function(a, b) return a.from < b.from end)
    local out, at = '', 1
    for _, mark in ipairs(marks) do
        if mark.from >= at then
            if mark.from > at then
                out = out .. '{' .. text:sub(at, mark.from - 1) .. ', ' .. TEXT_COLOR .. '}'
            end
            out = out .. '{' .. text:sub(mark.from, mark.to) .. ', ' .. KEYWORD_COLOR .. '}'
            at = mark.to + 1
        end
    end
    if at <= #text then
        out = out .. '{' .. text:sub(at) .. ', ' .. TEXT_COLOR .. '}'
    end
    return out
end

-- The shop's offers: three rows in view; fewer on a low screen (a phone held
-- sideways), so Confirm stays on it. More offers scroll. With no room for a
-- row's items (the capacity warning is long), the chosen offer alone.
local OFFERS_HEIGHT, OFFERS_LEAST = 174, 40
-- the spacing of the layouts in npcdialog.otui
local CONTENT_SPACING, TRADE_SPACING = 10, 6

-- The height of a panel's visible children in a column. known: heights of
-- children (by id) that the layout has not set yet (it does so an event later).
local function columnHeight(panel, spacing, known)
    local height = -spacing
    for _, child in ipairs(panel:getChildren()) do
        if child:isVisible() then
            height = height + (known[child:getId()] or child:getHeight()) + child:getMarginTop() + child:getMarginBottom() + spacing
        end
    end
    return math.max(0, height)
end

local function fitWindow()
    addEvent(function()
        if not window then
            return
        end
        local content = window:getChildById('content')
        local trade = window:recursiveGetChildById('trade')
        local answerBox = window:recursiveGetChildById('answerBox')
        local function heightWith(offers)
            trade:getChildById('offersBox'):setVisible(offers >= OFFERS_LEAST)
            trade:getChildById('offersBox'):setHeight(offers)
            local tradeHeight = columnHeight(trade, TRADE_SPACING, { offersBox = offers })
            return columnHeight(content, CONTENT_SPACING, { trade = tradeHeight }) +
                window:getPaddingTop() + window:getPaddingBottom() + 4
        end
        -- on a low screen: fewer rows of offers, then without the NPC's line
        local room = window:getParent():getHeight()
        answerBox:setVisible(true)
        local height = heightWith(OFFERS_HEIGHT)
        if trade:isVisible() and height > room then
            if height - room > OFFERS_HEIGHT - OFFERS_LEAST then
                answerBox:setVisible(false)
                height = heightWith(OFFERS_HEIGHT)
            end
            height = heightWith(math.max(0, OFFERS_HEIGHT - math.max(0, height - room)))
        end
        trade:getLayout():update()
        content:getLayout():update()
        window:setHeight(height)
        -- a list that just became lower must not hide the chosen offer (its
        -- own height and the bar follow an event later)
        addEvent(function()
            if not window then
                return
            end
            local offers = window:recursiveGetChildById('offers')
            local lower = offers.shownHeight and offers:getHeight() < offers.shownHeight
            offers.shownHeight = offers:getHeight()
            offers:updateScrollBars()
            for _, cell in ipairs(lower and offers:getChildren() or {}) do
                if cell:isOn() then
                    offers:ensureChildVisible(cell)
                end
            end
        end)
    end)
end

-- The talk view's buttons, as wide as their words, packed into centred rows
-- (ot-client#51). entries: { text, onClick, on (gold edge), keyword (gold text) }.
-- Returns the number of rows.
local function layoutButtons(parent, entries)
    parent:destroyChildren()
    local room = window:getWidth() - window:getPaddingLeft() - window:getPaddingRight()
    local spacing = 8
    -- measure each button, then fill rows left to right
    local rows, row, used = {}, nil, 0
    for _, entry in ipairs(entries) do
        local button = g_ui.createWidget(entry.keyword and 'NpcDialogKeyword' or 'NpcDialogButton')
        button:setText(entry.text)
        button:setOn(entry.on == true)
        button.onClick = entry.onClick
        local width = math.max(72, button:getTextSize().width + 36)
        button:resize(width, 40)
        if not row or used + spacing + width > room then
            row = { buttons = {}, width = -spacing }
            table.insert(rows, row)
            used = -spacing
        end
        table.insert(row.buttons, button)
        used = used + spacing + width
        row.width = used
    end
    -- each row centred, its buttons side by side
    for _, entry in ipairs(rows) do
        local widget = g_ui.createWidget('NpcDialogRow', parent)
        local inner = widget:getChildById('inner')
        inner:setWidth(entry.width)
        local x = 0
        for _, button in ipairs(entry.buttons) do
            inner:addChild(button)
            button:addAnchor(AnchorLeft, 'parent', AnchorLeft)
            button:addAnchor(AnchorVerticalCenter, 'parent', AnchorVerticalCenter)
            button:setMarginLeft(x)
            x = x + button:getWidth() + spacing
        end
    end
    return #rows
end

local CONTRAST_SETTING = 'client_mobile_hubContrast' -- the hub's contrast (client_mobile)

local function applyContrast()
    if window then
        local on = g_settings.getBoolean(CONTRAST_SETTING)
        window:setOn(on)
        window:recursiveGetChildById('contrast'):setOn(on)
        window:recursiveGetChildById('contrast'):getChildById('icon'):setImageSource(
            on and '/images/ui/ot/icons/contrast_on' or '/images/ui/ot/icons/contrast')
    end
end

function toggleContrast()
    g_settings.set(CONTRAST_SETTING, not g_settings.getBoolean(CONTRAST_SETTING))
    applyContrast()
end

-- The NPC's outfit in the header, facing the player
local function updatePortrait()
    local portrait = window:recursiveGetChildById('portrait')
    local creature = dialog and dialog.id and g_map.getCreatureById(dialog.id)
    if creature then
        local outfit = creature:getOutfit()
        portrait:setOutfit(outfit)
        portrait:setVisible(true)
    else
        portrait:setVisible(false)
    end
end

local render

local function setView(name)
    view = name
    selected = nil
    askingCapacity = false
    render()
end

-- The most the server takes in one sentence ("sell 500 torch"), and the most
-- the shop buys at once
local MOST_SOLD, MOST_BOUGHT = 500, 100

-- Selling: how many the player carries, and how many of them are in the bags
-- (the rest is worn; the NPC takes those last). nil: the server does not say.
local function carried()
    if tradeTab ~= 'sell' or not selected or not selected.have then
        return nil
    end
    return selected.have, selected.have - (selected.worn or 0)
end

-- The amount's range for the chosen offer; the amount itself stays when it fits
local function setupAmount(value)
    local chosen = window:recursiveGetChildById('chosen')
    local have, inBags = carried()
    local most = have and math.min(have, MOST_SOLD) or MOST_BOUGHT
    local shown = selected.amounts == true and most > 1
    local scroll = chosen:getChildById('amount')
    scroll:setMaximum(math.max(1, most))
    scroll:setValue(math.min(value or scroll:getValue(), math.max(1, most)))
    for _, id in ipairs({ 'less', 'amount', 'more' }) do
        chosen:getChildById(id):setVisible(shown)
    end
    local all = chosen:getChildById('all')
    local some = shown and have ~= nil and inBags > 0
    all:setVisible(some)
    all:setWidth(some and 90 or 0)
    chosen:getChildById('more'):setMarginRight(some and 6 or 0)
    if some then
        all:setText(inBags > MOST_SOLD and string.format('%s (%d)', tr('Most'), MOST_SOLD) or
            string.format('%s (%d)', tr('All'), inBags))
        all.amount = math.min(inBags, MOST_SOLD)
    end
end

local function offerAmount()
    local chosen = window:recursiveGetChildById('chosen')
    local scroll = chosen:getChildById('amount')
    return scroll:isVisible() and scroll:getValue() or 1
end

-- Weight of the chosen amount (oz) and the player's free capacity, when it
-- does not fit
local function overweight()
    local player = g_game.getLocalPlayer()
    if view ~= 'trade' or tradeTab ~= 'buy' or not selected or not player or not selected.weight or selected.weight <= 0 then
        return nil
    end
    local weight = selected.weight * offerAmount() / 100
    local free = player:getFreeCapacity()
    if weight > free then
        return weight, free
    end
    return nil
end

local function updateChosen()
    local chosen = window:recursiveGetChildById('chosen')
    chosen:setVisible(selected ~= nil and view == 'trade')
    if not selected or view ~= 'trade' then
        return
    end
    chosen:getChildById('item'):setItemId(selected.item)
    chosen:getChildById('name'):setText(selected.name)
    local weight = selected.weight and selected.weight > 0 and string.format(', %.2f oz', selected.weight / 100) or ''
    chosen:getChildById('each'):setText(string.format('%d gold each%s', selected.price, weight))
    local amount = offerAmount()
    local cost = selected.price * amount
    local total = chosen:getChildById('total')
    local have = carried()
    if have == 0 then
        total:setText(tr('You carry none'))
    elseif chosen:getChildById('amount'):isVisible() then
        total:setText(string.format('%d for %d gold', amount, cost))
    else
        total:setText(string.format('%s: %d gold', tr('Total'), cost))
    end
    -- Green when the gold the player carries pays for it, red when not
    if tradeTab == 'buy' and dialog.money then
        total:setColor(cost <= dialog.money and AFFORD_COLOR or SHORT_COLOR)
    else
        total:setColor(KEYWORD_COLOR)
    end

    -- What does not fit the player's capacity lands at their feet
    local warningLabel = chosen:getChildById('warning')
    local skip = chosen:getChildById('skipCapacity')
    local weight, free = overweight()
    if weight then
        local text = string.format('Weighs %.2f oz, you can carry %d oz. The rest will be put at your feet.', weight, free)
        if askingCapacity then
            text = 'Not enough capacity: what you cannot carry will land under you. Buy anyway?'
        end
        warningLabel:setText(text)
        skip:setChecked(g_settings.getBoolean(SKIP_CAPACITY_SETTING))
    else
        askingCapacity = false
    end
    warningLabel:setVisible(weight ~= nil)
    skip:setVisible(weight ~= nil)
    chosen:setHeight(48 + (chosen:getChildById('amount'):isVisible() and 46 or 0) + (weight and 54 or 0))

    local confirmButton = window:recursiveGetChildById('confirm')
    confirmButton:setEnabled(have ~= 0)
    confirmButton:setText(askingCapacity and tr('Proceed') or tr('Confirm'))
    window:recursiveGetChildById('back'):setText(askingCapacity and tr('Cancel') or tr('Back'))
    fitWindow()
end

local function confirm()
    if not selected then
        return
    end
    -- Too heavy: ask once before buying (unless the player said not to)
    if not askingCapacity and overweight() and not g_settings.getBoolean(SKIP_CAPACITY_SETTING) then
        askingCapacity = true
        updateChosen()
        return
    end
    askingCapacity = false
    local words = selected.words
    if view == 'trade' then
        local amount = offerAmount()
        if amount > 1 then
            -- the NPC's amount rules: "5 torch", "sell 5 rope", or how the
            -- server says this NPC takes them ("5 throwing kni")
            if selected.amountWords then
                words = (selected.amountWords:gsub('{n}', tostring(amount)))
            elseif tradeTab == 'sell' then
                words = 'sell ' .. amount .. ' ' .. words:gsub('^sell ', '')
            else
                words = amount .. ' ' .. words
            end
        end
    end
    autoYesUntil = g_clock.millis() + AUTO_YES_TIMEOUT
    say(words)
end

-- Choosing an offer or buying one shows the same list again: its cells stay,
-- so it does not jump back to the top
local function showOffers(list)
    local offers = window:recursiveGetChildById('offers')
    local bar = window:recursiveGetChildById('offersScroll')
    local shop = dialog.id .. tradeTab
    local place = offers.shop == shop and bar:getValue() or 0
    offers.shop = shop
    if offers:getChildCount() ~= #list then
        offers:destroyChildren()
        for _ = 1, #list do
            g_ui.createWidget('NpcOfferCell', offers)
        end
    end
    for index, offer in ipairs(list) do
        local cell = offers:getChildByIndex(index)
        cell:getChildById('item'):setItemId(offer.item)
        cell:getChildById('price'):setText(shortGold(offer.price))
        cell:setTooltip(string.format('%s: %d gold', offer.name, offer.price))
        cell:setOn(selected == offer)
        cell.onClick = function()
            askingCapacity = false
            selected = offer
            setupAmount(1)
            render()
        end
    end
    -- (the bar knows a new list's length once it is laid out)
    offers:getLayout():update()
    offers:updateScrollBars()
    bar:setValue(place)
end

local function renderTrade()
    local trade = window:recursiveGetChildById('trade')
    local list = (dialog[tradeTab] or {})
    trade:recursiveGetChildById('buyTab'):setOn(tradeTab == 'buy')
    trade:recursiveGetChildById('buyTab'):setEnabled(#(dialog.buy or {}) > 0)
    trade:recursiveGetChildById('sellTab'):setOn(tradeTab == 'sell')
    trade:recursiveGetChildById('sellTab'):setEnabled(#(dialog.sell or {}) > 0)
    trade:getChildById('money'):setText(dialog.money and string.format('%s: %d gold', tr('You carry'), dialog.money) or '')
    trade:getChildById('money'):setVisible(dialog.money ~= nil)
    showOffers(list)
    updateChosen()
end

local function renderTravel()
    local travel = window:recursiveGetChildById('travel')
    travel:destroyChildren()
    for _, offer in ipairs(dialog.travel or {}) do
        local row = g_ui.createWidget('NpcTravelRow', travel)
        row:getChildById('name'):setText(offer.name)
        row:getChildById('price'):setText(string.format('%d gold', offer.price))
        row:setOn(selected == offer)
        row.onClick = function()
            selected = offer
            render()
        end
    end
end

render = function()
    if not window or not dialog then
        return
    end
    window:recursiveGetChildById('name'):setText(dialog.npc or '')
    updatePortrait()
    local answer = window:recursiveGetChildById('answer')
    answer:setColoredText(coloredAnswer(dialog.text or '', dialog.keywords or {}))

    local buttons = window:recursiveGetChildById('buttons')
    local words = window:recursiveGetChildById('words')
    local entries, wordEntries = {}, {}
    if view == 'talk' then
        if dialog.question then
            table.insert(entries, { text = tr('Yes'), onClick = function() say('yes') end, on = true })
            table.insert(entries, { text = tr('No'), onClick = function() say('no') end })
        end
        local hasShop = #(dialog.buy or {}) + #(dialog.sell or {}) > 0
        local hasTravel = #(dialog.travel or {}) > 0
        for _, keyword in ipairs(dialog.keywords or {}) do
            -- the Trade and Travel buttons below already do these (the word
            -- stays highlighted in the text)
            local word = keyword:lower()
            local covered = (hasShop and (word == 'trade' or word == 'offer' or word == 'offers'))
                or (hasTravel and (word == 'travel' or word == 'passage'))
            if not covered then
                table.insert(wordEntries, { text = keyword, onClick = function() say(keyword) end, keyword = true })
            end
        end
        if hasShop then
            table.insert(entries, { text = tr('Trade'), on = true, onClick = function()
                tradeTab = #(dialog.buy or {}) > 0 and 'buy' or 'sell'
                setView('trade')
            end })
        end
        if hasTravel then
            table.insert(entries, { text = tr('Travel'), onClick = function() setView('travel') end, on = true })
        end
        table.insert(entries, { text = tr('Bye'), onClick = function() say('bye') end })
    end
    layoutButtons(buttons, entries)
    buttons:setVisible(#entries > 0)
    local rows = layoutButtons(words, wordEntries)
    local shown = math.min(rows, WORD_ROWS)
    words:setHeight(shown > 0 and shown * 40 + (shown - 1) * 6 or 0)
    words:setVisible(rows > 0)
    window:recursiveGetChildById('wordsScroll'):setValue(0)

    window:recursiveGetChildById('trade'):setVisible(view == 'trade')
    window:recursiveGetChildById('travel'):setVisible(view == 'travel')
    if view == 'trade' then
        renderTrade()
    elseif view == 'travel' then
        renderTravel()
    end
    local confirmButton = window:recursiveGetChildById('confirm')
    confirmButton:setText(askingCapacity and tr('Proceed') or tr('Confirm'))
    window:recursiveGetChildById('back'):setText(askingCapacity and tr('Cancel') or tr('Back'))
    confirmButton:setVisible(view ~= 'talk')
    confirmButton:setEnabled(selected ~= nil and carried() ~= 0)
    window:recursiveGetChildById('back'):setVisible(view ~= 'talk')
    window:recursiveGetChildById('actions'):setVisible(view ~= 'talk')
    fitWindow()
end

local function onDialog(protocol, opcode, data)
    if type(data) ~= 'table' then
        return
    end
    if data.close then
        if dialog and dialog.id == data.id then
            close()
        end
        return
    end
    -- A shop or travel choice was just made: answer the NPC's question
    if data.question and autoYesUntil > g_clock.millis() then
        autoYesUntil = 0
        say('yes')
        return
    end
    autoYesUntil = 0
    local sameNpc = dialog and dialog.id == data.id
    dialog = data
    if not sameNpc then
        -- Captains and other travel NPCs open on their destinations, unless
        -- they asked something or also run a shop
        local travelOnly = #(data.travel or {}) > 0 and #(data.buy or {}) + #(data.sell or {}) == 0
        view = (travelOnly and not data.question) and 'travel' or 'talk'
        selected = nil
    elseif data.question then
        -- a question the automatic "yes" did not answer (slow reply, or typed
        -- words): Yes and No are in the talk view
        view = 'talk'
        selected = nil
    elseif view == 'trade' or view == 'travel' then
        -- after a purchase, the shop stays open with the same choice
        local list = view == 'travel' and (data.travel or {}) or (data[tradeTab] or {})
        local still
        for _, offer in ipairs(list) do
            if selected and offer.words == selected.words then
                still = offer
            end
        end
        selected = still
        if selected and view == 'trade' then
            setupAmount()
        end
    end
    render()
    applyContrast()
    window:show()
    window:raise()
end

-- What the player can say to the NPC now (client_typing's suggestions), or
-- nil when no NPC is talking to the player
function getWords()
    if not dialog then
        return nil
    end
    local words = {}
    if dialog.question then
        table.insert(words, 'yes')
        table.insert(words, 'no')
    end
    for _, keyword in ipairs(dialog.keywords or {}) do
        table.insert(words, keyword)
    end
    if #(dialog.buy or {}) + #(dialog.sell or {}) > 0 then
        table.insert(words, 'trade')
    end
    table.insert(words, 'bye')
    return words
end

-- The player closed the window: say goodbye so the NPC is free again
function dismiss()
    if dialog then
        say('bye')
    end
    close()
end

function close()
    if window then
        window:hide()
    end
    askingCapacity = false
    dialog = nil
    view = 'talk'
    selected = nil
end

function init()
    g_ui.importStyle('npcdialog')
    window = g_ui.createWidget('NpcDialogWindow', rootWidget)
    window:hide()

    -- the bar only when there is more than fits
    local offers = window:recursiveGetChildById('offers')
    offers.onScrollHeightChange = function()
        local bar = offers.verticalScrollBar
        bar:setVisible(bar:getMaximum() > 0)
    end

    local trade = window:recursiveGetChildById('trade')
    trade:recursiveGetChildById('buyTab').onClick = function() tradeTab = 'buy'; selected = nil; render() end
    trade:recursiveGetChildById('sellTab').onClick = function() tradeTab = 'sell'; selected = nil; render() end
    local amount = trade:recursiveGetChildById('amount')
    amount.onValueChange = function() askingCapacity = false; updateChosen() end
    -- (its own arrows repeat while held, which skips numbers: - and + instead)
    for _, id in ipairs({ 'decrementButton', 'incrementButton' }) do
        amount:getChildById(id):setWidth(0)
        amount:getChildById(id):hide()
    end
    trade:recursiveGetChildById('less').onClick = function() amount:setValue(amount:getValue() - 1) end
    trade:recursiveGetChildById('more').onClick = function() amount:setValue(amount:getValue() + 1) end
    trade:recursiveGetChildById('all').onClick = function(all) amount:setValue(all.amount) end
    trade:recursiveGetChildById('skipCapacity').onCheckChange = function(widget, checked)
        g_settings.set(SKIP_CAPACITY_SETTING, checked)
    end
    window:recursiveGetChildById('confirm').onClick = confirm
    window:recursiveGetChildById('back').onClick = function()
        if askingCapacity then
            askingCapacity = false
            updateChosen()
        else
            setView('talk')
        end
    end

    ProtocolGame.registerExtendedJSONOpcode(NPC_DIALOG_OPCODE, onDialog)
    connect(g_game, { onGameEnd = close })
end

function terminate()
    ProtocolGame.unregisterExtendedJSONOpcode(NPC_DIALOG_OPCODE)
    disconnect(g_game, { onGameEnd = close })
    if window then
        window:destroy()
        window = nil
    end
end
