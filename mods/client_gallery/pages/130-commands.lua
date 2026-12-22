return function(G)
    -- The command hint above the chat line (client_commands): "/town " typed
    -- out, with the towns the server sent to choose from (ot-client#218)
    G.page('commands', { about = 'the command hint above the chat line: /town with the towns to choose from' }, function(page)
        local commands = modules.client_commands
        G.receive(104, { commands = {
            { words = '/town', params = { 'town name or id' }, text = "Teleport to a town's temple.",
              values = { "Ab'Dendriel", 'Ankrahmun', 'Carlin', 'Darashia', 'Edron', 'Kazordoon', 'Port Hope', 'Rookgaard', 'Thais', 'Venore' } },
        } })
        local edit = G.widget('TextEdit', page, function(w)
            w:addAnchor(AnchorBottom, 'parent', AnchorBottom)
            w:addAnchor(AnchorLeft, 'parent', AnchorLeft)
            w:setHeight(22)
            w:setWidth(math.min(420, g_ui.getRootWidget():getWidth() - 40))
            w:setText('/town ')
        end)
        local list = commands.showFor(edit)
        -- (again once the field has its place)
        scheduleEvent(function()
            commands.showFor(edit)
        end, 100)
        return { list }
    end)
end
