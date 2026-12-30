-- Start two ticks before each boundary. Exercise the mod's normal tick handler
-- before, on and after it, then verify interruption clears only the streak.
local thresholds = {
    {36000, 216000, "continuous-10-minutes", "1-hours-total"},
    {108000, 432000, "continuous-30-minutes", "2-hours-total"},
    {216000, 1080000, "continuous-60-minutes", "5-hours-total"},
}

script.on_event(defines.events.on_tick, function()
    storage.step = (storage.step or 0) + 1
    local n, p = storage.step, game.connected_players[1]
    if n == 1 then
        storage.body = p.character
        p.force = game.create_force("ts-qa")
        storage.spider = assert(p.surface.create_entity{name="spidertron", position=p.position, force=p.force})
        remote.call("trainsaver", "start_trainsaver", p.index)
    end
    local state = remote.call("ts_watch", "read", p.index)
    if n == 13 then
        assert(state.streak == 0 and state.total == 1080001)
        remote.call("trainsaver", "start_trainsaver", p.index)
    elseif n == 14 then
        assert(state.streak == 1 and state.total == 1080002)
        remote.call("trainsaver", "end_trainsaver", p.index)
        assert(p.character == storage.body)
        log("TS-QA PASS 10/30/60 min continuous, 1/2/5 h cumulative and restart")
    elseif n < 13 then
        assert(remote.call("trainsaver", "trainsaver_target", p.index) == storage.spider)
        local round, offset = math.ceil(n / 4), (n - 1) % 4 - 2
        local t = thresholds[round]
        if offset == -2 then
            remote.call("ts_watch", "seed", p.index, t[1]-2, t[2]-2)
        else
            assert(state.streak == t[1] + offset and state.total == t[2] + offset)
        end
        for i, pair in ipairs(thresholds) do
            local expected = (i < round or (i == round and offset >= 0)) and 1 or 0
            for j = 3, 4 do assert((state.awards["trainsaver-" .. pair[j]] or 0) == expected) end
        end
        if n == 12 then remote.call("trainsaver", "end_trainsaver", p.index) end
    end
end)
