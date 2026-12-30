
-- Call any method below with a player index, e.g. remote.call("trainsaver", "trainsaver_status", player_index).
local controls_util = require("util.controls")
local focus_next_target = controls_util.focus_next_target
local focus_previous_target = controls_util.focus_previous_target
local start_trainsaver = controls_util.start_trainsaver
local end_trainsaver = controls_util.end_trainsaver_on_command
local toggle_trainsaver = controls_util.start_or_end_trainsaver
local reset_player_history = controls_util.reset_player_history

local interface_functions = {}

-- Return the player's stored session status, either "active" or "inactive".
interface_functions.trainsaver_status = function(player_index)
    if storage.trainsaver_status and storage.trainsaver_status[player_index] then
        return storage.trainsaver_status[player_index]
    else
        return "inactive"
    end
end

-- Return the stored camera target or nil.
interface_functions.trainsaver_target = function(player_index)
    if storage.current_target and storage.current_target[player_index] then
        return storage.current_target[player_index]
    else
        return nil
    end
end

-- Advance through watch history or find a new target.
interface_functions.focus_next_target = function(player_index)
    local mock_event_data = { name = "trainsaver", player_index = player_index }
    focus_next_target(mock_event_data)
end

-- Go back through watch history.
interface_functions.focus_previous_target = function(player_index)
    local mock_event_data = { name = "trainsaver", player_index = player_index }
    focus_previous_target(mock_event_data)
end

-- Request a new view using the same target selection as /ts-start.
interface_functions.start_trainsaver = function(player_index)
    local mock_event_data = { name = "trainsaver", player_index = player_index }
    start_trainsaver(mock_event_data)
end

-- Exit immediately or cancel a queued start, as with /ts-end.
interface_functions.end_trainsaver = function(player_index)
    local mock_event_data = { name = "trainsaver", player_index = player_index }
    end_trainsaver(mock_event_data)
end

-- Toggle the session without attributing the start to a command or hotkey.
interface_functions.toggle_trainsaver = function(player_index)
    local mock_event_data = { player_index = player_index }
    toggle_trainsaver(mock_event_data)
end

-- Clear the player's navigation history without resetting achievement progress.
interface_functions.reset_player_history = function(player_index)
    local mock_event_data = { player_index = player_index }
    reset_player_history(mock_event_data)
end

return {
    interface_functions = interface_functions,
}
