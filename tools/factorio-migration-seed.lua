-- Appended only to a disposable checkout of 0.1.1. Use its actual setting owner,
-- command handler and history writer before the headless server disconnects the player.
remote.add_interface("ts_migration", {
    seed = function(p, first, second, stop)
        p.mod_settings["ts-wait-at-signal"] = {value=13}
        p.mod_settings["ts-station-minimum"] = {value=7}
        p.mod_settings["ts-driving-minimum"] = {value=3}
        p.mod_settings["ts-zoom"] = {value=0.55}
        p.mod_settings["ts-transition-speed"] = {value=92.5}
        p.mod_settings["ts-secrets"] = {value=true}
        ignore_stations{player_index=p.index, parameter="[train-stop=" .. stop.unit_number .. "]"}
        play_cutscene(create_waypoint(first, p.index), p.index, true)
        play_cutscene(create_waypoint(second, p.index), p.index, true)
        assert(storage.ignored_station_names[stop.backer_name])
        assert(storage.player_history_index[p.index] == 2)
    end
})
