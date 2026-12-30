
local constants = require("util.constants")
local idle_states = constants.idle_states

-- Return the player's camera target, or nil if it is missing or no longer valid.
---@param player LuaPlayer
---@return LuaEntity|LuaCommandable|nil
local function current_trainsaver_target(player)
    storage.current_target = storage.current_target or {}
    local target = storage.current_target[player.index]
    if target and target.valid then
        return target
    end
end

-- returns true if the provided cutscene waypoint target is a valid entity
---@param target LuaEntity|LuaCommandable|nil
---@return boolean
local function target_is_entity(target)
    local entity = target and target.valid and (target.object_name == "LuaEntity")
    return entity and true or false
end

-- returns true if the given target is a valid locomotive
---@param target LuaEntity|LuaCommandable|nil
---@return boolean
local function target_is_locomotive(target)
    local locomotive = target and target_is_entity(target) and (target.type == "locomotive")
    return locomotive and true or false
end

-- Return the target's current train. When matching an event, require the same valid train ID.
---@param target LuaEntity|LuaCommandable|nil
---@param expected LuaTrain?
---@return LuaTrain?
local function target_train(target, expected)
    if not target_is_entity(target) then return end
    local train = target.train
    if train and train.valid and (not expected or (expected.valid and train.id == expected.id)) then return train end
end

-- Track a locomotive on the same train as the camera. Prefer the engine in view,
-- then a mover facing the direction of travel, then one facing the other way.
---@param train LuaTrain
---@param stock LuaEntity?
---@return LuaEntity?
local function train_locomotive(train, stock)
    if target_is_locomotive(stock) and target_train(stock, train) then return stock end
    local movers = train.locomotives
    local first, second = movers.front_movers, movers.back_movers
    if train.speed < 0 then first, second = second, first end
    for _, group in ipairs({ first, second }) do
        for _, loco in ipairs(group) do
            if target_is_locomotive(loco) and target_train(loco, train) then return loco end
        end
    end
end

-- Follow the leading carriage, even a wagon. Use the front at rest and skip trains without a locomotive.
---@param train LuaTrain?
---@param mover LuaEntity? Directional mover selected by the queued acquisition handler.
---@return LuaEntity?
local function train_camera_target(train, mover)
    if not (train and train.valid) then return end
    if mover and not (target_is_locomotive(mover) and target_train(mover, train)) then return end
    local reverse = train.speed < 0
    local stock = train.front_stock
    if reverse then stock = train.back_stock end
    if not (stock and stock.valid) then
        local carriages = train.carriages
        if carriages then stock = carriages[reverse and #carriages or 1] end
    end
    if not target_train(stock, train) then stock = nil end
    local loco = mover or train_locomotive(train, stock)
    if loco then return stock or loco end
end

-- returns true if the given target is a valid spidertron
---@param target LuaEntity|LuaCommandable|nil
---@return boolean
local function target_is_spider(target)
    local spider = target and target_is_entity(target) and (target.type == "spider-vehicle")
    return spider and true or false
end

-- returns true if the given target is a valid rocket silo
---@param target LuaEntity|LuaCommandable|nil
---@return boolean
local function target_is_rocket_silo(target)
    local silo = target and target_is_entity(target) and (target.type == "rocket-silo")
    return silo and true or false
end

-- returns true if the given target is a valid unit group
---@param target LuaEntity|LuaCommandable|nil
---@return boolean
local function target_is_unit_group(target)
    local group = target and target.valid and (target.object_name == "LuaUnitGroup")
    return group and true or false
end

-- return true if the current trainsaver target is a locomotive and the train has an idle state, or the current target is a spidertron and it is not moving
---@param player LuaPlayer
---@return boolean
local function waypoint_target_has_idle_state(player)
    local bool = false
    local current_target = current_trainsaver_target(player)
    if current_target and target_is_locomotive(current_target) then
        local locomotive = current_target --[[@as LuaEntity]]
        local state = locomotive.train.state
        if idle_states[state] then
            bool = true
        end
    elseif current_target and target_is_spider(current_target) then
        local spider = current_target --[[@as LuaEntity]]
        local speed = spider.speed
        if speed == 0 then
            bool = true
        end
    elseif current_target and target_is_rocket_silo(current_target) then
        bool = false
    end
    return bool
end

return {
    current_trainsaver_target = current_trainsaver_target,
    target_is_entity = target_is_entity,
    target_is_locomotive = target_is_locomotive,
    target_train = target_train,
    train_locomotive = train_locomotive,
    train_camera_target = train_camera_target,
    target_is_spider = target_is_spider,
    target_is_rocket_silo = target_is_rocket_silo,
    target_is_unit_group = target_is_unit_group,
    waypoint_target_has_idle_state = waypoint_target_has_idle_state
}
