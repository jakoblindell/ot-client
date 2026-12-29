return function(G)
    local widget = G.widget

    -- The chat's unread markers (ot-client#277): the badges on tabs and on the
    -- chat button, and the notice of a private message on the touch layout.
    G.page('chat', { about = 'chat tabs with unread counts (red: channels, purple: a private message), the ' ..
        'badges, and the notice of a private message' }, function(page)
        local c = G.column(page, 360)
        local bar = widget('ConsoleTabBar', G.section(c, 'Tabs', 40), function(w) w:setWidth(330) end)
        for _, tab in ipairs({ { 'Trade', 3 }, { 'Sorcerer Test', 12, true }, { 'Local Chat' } }) do
            local button = bar:addTab(tab[1])
            if tab[2] then
                button:setOn(true)
                modules.game_console.updateBadge(button:getChildById('unread'), tab[2], tab[3] == true, 9)
            end
        end
        for _, badge in ipairs({ { 'OtBadge', 24, 99 }, { 'OtBadgeSmall', 18, 9 } }) do
            -- (as high as the badges: the row stretches what is in it)
            local row = G.section(c, badge[1], badge[2])
            for i, count in ipairs({ 7, 120 }) do
                widget(badge[1], row, function(w)
                    modules.game_console.updateBadge(w, count, i == 2, badge[3])
                end)
            end
        end
        if g_platform.isMobile() then
            widget('MobileMessageNotice', G.section(c, 'Notice', 56), function(w)
                w:setSize({ width = 330, height = 56 })
                w:getChildById('name'):setText('Sorcerer Test')
                w:getChildById('text'):setText('Hi! Do you want to hunt trolls south of the city?')
                w:show()
            end)
        end
    end)
end
