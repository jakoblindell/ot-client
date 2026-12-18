return function(G)
    local widget, section, column = G.widget, G.section, G.column

    -- The hub on desktop (ot-client#211): the game screen without a game, the
    -- classic right panel with its Hub button lit, and the hub as a window
    -- over the game. Touch devices show a note: there the toolbar's menu
    -- button opens the hub (the hub page).
    G.page('desktop-hub', { about = 'desktop: the game screen with the Hub button (classic right panel, under Stop) ' ..
        'and the hub open as a window over the game' }, function(page)
        if g_platform.isMobile() then
            local c = column(page, 560)
            widget('OtHint', section(c, 'Desktop hub', 40), function(w)
                w:setWidth(500)
                w:setText('The hub opens as a window on desktop only; the touch layout opens it from its toolbar.')
            end)
            return
        end
        -- nothing of the gallery's own behind the game screen
        page:setBackgroundColor('#00000000')
        local gi = modules.game_interface
        local screen = gi.getRootPanel()
        screen:show()
        local classic = modules.client_classic
        if classic and classic.setClassicPanel then
            pcall(classic.setClassicPanel)
        end
        -- The empty game view draws an animation whose phase depends on
        -- timing: covered with plain black, so the screenshots repeat
        local map = gi.getMapPanel()
        local cover = g_ui.createWidget('UIWidget', screen)
        cover:setId('galleryMapCover')
        cover:setBackgroundColor('#000000')
        cover:setPhantom(true)
        cover:fill(map:getId())
        screen:moveChildToIndex(cover, screen:getChildIndex(map) + 1)
        G.openHub()
        -- (the panel's buttons follow the hub a moment later)
        return { screen }, true
    end)
end
