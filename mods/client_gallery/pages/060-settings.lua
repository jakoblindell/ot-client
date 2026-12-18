return function(G)
    local tap, openHub = G.tap, G.openHub

    -- The hub's Settings, one page per tab. The Layout tab is the touch
    -- layout's: desktop (ot-client#211) has none, and shows a note.
    for _, tab in ipairs({ 'Gameplay', 'Display', 'Controls', 'Layout', 'Optimization' }) do
        G.page('settings-' .. tab:lower(), { about = "the hub's Settings, " .. tab .. ' tab' }, function(page)
            if tab == 'Layout' and not g_platform.isMobile() then
                G.widget('OtHint', G.section(G.column(page, 560), 'Settings: Layout', 40), function(w)
                    w:setWidth(500)
                    w:setText('The Layout tab is for the touch layout; the desktop hub has none.')
                end)
                return
            end
            openHub()
            tap(tr('Settings'))
            tap(tr(tab))
        end)
    end
end
