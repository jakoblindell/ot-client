-- The hub's Party page (ot-client#279), with sample parties sent as the
-- server would
return function(G)
    local function show(party)
        G.receive(106, { party = party })
        G.openHub()
        G.tap(tr('Party'))
    end

    G.page('party', { about = 'Party: shared experience active' }, function()
        show({ sharing = 'on', bonus = 15, invited = {}, members = {
            { name = 'Frodo', level = 120 }, { name = 'Gandalf', level = 96 }, { name = 'Samwise', level = 81 },
        } })
    end)

    G.page('party-waiting', { about = 'Party: shared experience on but not active, and why; someone invited' }, function()
        show({ sharing = 'waiting', bonus = 15, invited = { 'Meriadoc Brandybuck' },
            reason = 'Level span: Gandalf is too low (level 79, needs 80).', members = {
            { name = 'Frodo', level = 120 }, { name = 'Gandalf', level = 79, problem = 'level' },
            { name = 'Samwise', level = 81, problem = 'range' },
        } })
    end)
end
