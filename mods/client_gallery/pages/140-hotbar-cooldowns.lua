-- Cooldowns on the hotbar's slots (ot-client#30), held still at a few moments
return function(G)
    local widget, section, column = G.widget, G.section, G.column

    local function slot(items, round, words, percent, text)
        local spell = Spells.getSpellDataByParamWords(words)
        widget('ActionButton', G.holder(items, 48), function(button)
            button:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
            button:addAnchor(AnchorVerticalCenter, 'parent', AnchorVerticalCenter)
            button.item:setOn(true)
            if round then
                button:setSize({ width = 44, height = 44 })
                modules.client_mobile.makeRound(button)
                button.item.text:setImageSource(Spells.ROUND_ICONS)
                button.item.text:setImageClip(Spells.getRoundImageClip(spell.clientId))
            else
                button.item.text:setImageSource(SpelllistSettings['Default'].iconFile)
                button.item.text:setImageClip(Spells.getImageClip(spell.clientId, 'Default'))
            end
            if percent then
                button.cooldown:setPercent(percent)
                button.cooldown:setText(text)
            else
                button.ready:setOpacity(1)
            end
        end)
    end

    G.page('hotbar-cooldowns', { about = 'cooldowns on the hotbar slots, touch (round) and desktop (square): just ' ..
        'cast, a third, half and most of the wait over, the flash when ready, and ready' }, function(page)
        g_ui.importStyle('/game_actionbar/otui/actionbar.otui')
        local c = column(page, 560)
        for _, round in ipairs({ true, false }) do
            local items = section(c, round and 'Touch' or 'Desktop', 48)
            slot(items, round, 'exura', 0, '2.0s')
            slot(items, round, 'exura gran', 33, '1.3s')
            slot(items, round, 'exori vis', 50, '1.0s')
            slot(items, round, 'exura vita', 80, '0.4s')
            slot(items, round, 'utani hur')
            slot(items, round, 'utamo vita', 100, '')
        end
    end)
end
