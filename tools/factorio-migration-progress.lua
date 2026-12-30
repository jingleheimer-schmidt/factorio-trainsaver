-- Test-only access to the setting owner and private progress counters.
remote.add_interface("ts_progress", {
    update = function(p)
        p.mod_settings["ts-wait-at-signal"] = {value=1.5}
        p.mod_settings["ts-station-minimum"] = {value=2.25}
        p.mod_settings["ts-driving-minimum"] = {value=0.05}
        -- Disconnected players do not accrue time. Seed distinct, nonzero
        -- counters to check persistence only. Train IDs come from navigation.
        storage.current_continuous_duration[p.index] = 321
        storage.total_duration = storage.total_duration or {}
        storage.total_duration[p.index] = 765
    end,
    verify = function(p, first, second)
        local viewed = storage.unique_trains_viewed[p.index]
        assert(table_size(viewed) == 2 and viewed[first.train.id] and viewed[second.train.id])
        assert(storage.current_continuous_duration[p.index] == 321)
        assert(storage.total_duration[p.index] == 765)
    end
})
