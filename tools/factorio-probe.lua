-- Loaded only inside an extracted, disposable TrainSaver copy. Observe the
-- actual calls made to the engine without assuming it awards in benchmarks.
local function read(i)
    local history = storage.watch_history and storage.watch_history[i] or {}
    local seen = storage.unique_trains_viewed and storage.unique_trains_viewed[i] or {}
    return {
        streak = storage.current_continuous_duration and storage.current_continuous_duration[i] or 0,
        total = storage.total_duration and storage.total_duration[i] or 0,
        awards = storage.qa_requests and storage.qa_requests[i] or {},
        distinct = table_size(seen), history = #history,
        cursor = storage.player_history_index and storage.player_history_index[i],
        first = history[1],
    }
end

remote.add_interface("ts_watch", {
    read = read,
    seed = function(i, streak, total)
        assert(storage.trainsaver_status[i] == "active")
        storage.current_continuous_duration[i] = streak
        storage.total_duration = storage.total_duration or {}
        storage.total_duration[i] = total
    end,
})

return function(player, name)
    storage.qa_requests = storage.qa_requests or {}
    local by_player = storage.qa_requests
    by_player[player.index] = by_player[player.index] or {}
    local counts = by_player[player.index]
    counts[name] = (counts[name] or 0) + 1
    player.unlock_achievement(name)
end
