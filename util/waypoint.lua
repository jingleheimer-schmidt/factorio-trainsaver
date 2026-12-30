
local message_util = require("util.message")
local get_chatty_name = message_util.get_chatty_name
local chatty_print = message_util.chatty_print

local math_util = require("util.math")
local calculate_distance = math_util.calculate_distance
local convert_speed_into_time = math_util.convert_speed_into_time

local target_util = require("util.target")
local target_is_spider = target_util.target_is_spider
local target_is_unit_group = target_util.target_is_unit_group

-- Choose the surface named by the most waypoints, defaulting to Nauvis if none specify one.
---@param waypoints CutsceneWaypoint[]
---@return string
local function get_intended_cutscene_surface(waypoints)
    local surface_names = {}
    for _, waypoint in pairs(waypoints) do
        if waypoint.surface then
            surface_names[waypoint.surface] = (surface_names[waypoint.surface] or 0) + 1
        end
    end
    local max_count, surface_name = 0, "nauvis"
    for name, count in pairs(surface_names) do
        if count > max_count then
            max_count = count
            surface_name = name
        end
    end
    return surface_name
end

-- Calculate camera travel in ticks from the player's settings. Cross-surface moves are instant.
---@param player LuaPlayer
---@param start_position MapPosition
---@param start_surface_index uint
---@param end_position MapPosition
---@param end_surface_index uint
---@return number
local function calculate_transition_time(player, start_position, start_surface_index, end_position, end_surface_index)
    if start_surface_index ~= end_surface_index then return 0 end

    local mod_settings = player.mod_settings
    local transition_speed = mod_settings["ts-transition-speed"].value --[[@as number]] -- km/h
    if transition_speed > 0 then
        local distance_in_meters = calculate_distance(start_position, end_position)
        return convert_speed_into_time(transition_speed, distance_in_meters)
    end

    local transition_time = mod_settings["ts-transition-time"].value --[[@as number]] -- seconds
    return transition_time * 60
end

-- Reuse the original zoom only if the session began in this character's view.
-- Read the live player on entry because the first waypoints precede the saved view.
---@param player LuaPlayer
---@param target LuaEntity
---@param fallback number
---@return number
local function character_return_zoom(player, target, fallback)
    local origin = (storage.player_data and storage.player_data[player.index]) or player
    if origin.controller_type == defines.controllers.character and target.valid and origin.character == target then
        local zoom = origin.zoom
        if type(zoom) == "number" and zoom > 0 then return zoom end
    end
    return fallback
end

-- Build the approach and wait at the player's chosen zoom, with an optional return to their character.
---@param waypoint_target LuaEntity|LuaCommandable
---@param player_index uint
---@return CutsceneWaypoint[]
local function create_waypoint(waypoint_target, player_index)
    local player = game.get_player(player_index) --[[@as LuaPlayer]]
    local mod_settings = player.mod_settings
    local chatty_name = get_chatty_name(player)
    local variable_zoom = mod_settings["ts-variable-zoom"].value --[[@as boolean]]
    local zoom = mod_settings["ts-zoom"].value --[[@as number]]
    local time_to_wait = mod_settings["ts-time-wait"].value * 60 * 60 --[[@as number]] -- minutes to ticks

    local transition_time = calculate_transition_time(
        player,
        player.position,
        player.surface_index,
        waypoint_target.position,
        waypoint_target.surface_index
    )

    -- Variable zoom samples within 20% of the configured zoom in either direction.
    if variable_zoom == true then
        zoom = (math.random(((zoom - (zoom * .20)) * 1000), (((zoom + (zoom * .20))) * 1000))) / 1000
    end

    -- Estimate the return distance from the target's destination when known.
    local waypoint_2_start_entity = {} ---@type LuaEntity
    local train = target_util.target_train(waypoint_target)
    if train then
        waypoint_2_start_entity = train.path_end_stop or train.path_end_rail or {}
    elseif target_is_spider(waypoint_target) then
        if waypoint_target.autopilot_destinations then
            waypoint_2_start_entity = {
                position = waypoint_target.autopilot_destinations[#waypoint_target.autopilot_destinations] } or {}
        end
    elseif target_is_unit_group(waypoint_target) then
        waypoint_2_start_entity = waypoint_target.command and waypoint_target.command.target or {}
    end
    local waypoint_2_end_entity = player.cutscene_character or player.character or {}
    local waypoint_2_end_entity_name = waypoint_2_end_entity.name
    if player.cutscene_character then waypoint_2_end_entity_name = "cutscene character" end
    local waypoint_2_start_position = waypoint_2_start_entity.position or waypoint_target.position
    local waypoint_2_start_surface_index = waypoint_2_start_entity.surface_index or waypoint_target.surface_index
    local waypoint_2_end_position = waypoint_2_end_entity.position or player.position
    local waypoint_2_end_surface_index = waypoint_2_end_entity.surface_index or player.surface_index
    local transition_time_2 = calculate_transition_time(
        player,
        waypoint_2_start_position,
        waypoint_2_start_surface_index,
        waypoint_2_end_position,
        waypoint_2_end_surface_index
    )

    local created_waypoints = {
        {
            target = waypoint_target,
            transition_time = transition_time,
            time_to_wait = time_to_wait,
            zoom = zoom,
            surface = waypoint_target.surface.name,
        },
    }
    local message = chatty_name .. "created waypoint to [" .. get_chatty_name(waypoint_target) .. "] with no return waypoint"

    -- When the wait expires, return to the character's current position even if they moved.
    -- Only add this waypoint for a valid character on the target's surface.
    if waypoint_2_end_entity.valid and (waypoint_2_end_entity.surface_index == waypoint_target.surface_index) then
        local waypoint_2 = {
            target = waypoint_2_end_entity,
            transition_time = transition_time_2,
            time_to_wait = 60,
            zoom = character_return_zoom(player, waypoint_2_end_entity, zoom),
            surface = waypoint_2_end_entity.surface.name,
        }
        table.insert(created_waypoints, waypoint_2)
        message = chatty_name .. "created waypoint to [" .. get_chatty_name(waypoint_target) .. "] with return waypoint to " .. waypoint_2_end_entity_name
    end
    chatty_print(message)
    return created_waypoints
end

return {
    create_waypoint = create_waypoint,
    character_return_zoom = character_return_zoom,
    get_intended_cutscene_surface = get_intended_cutscene_surface,
    calculate_transition_time = calculate_transition_time,
}
