---@type data.CustomInputPrototype
local toggle_trainsaver_key = {
    type = "custom-input",
    name = "toggle-trainsaver",
    key_sequence = "COMMAND + T",
    alternative_key_sequence = "CONTROL + T",
    enabled_while_in_cutscene = true,
    action = "lua",
    order = "[1][A]",
}

---@type data.CustomInputPrototype
local start_trainsaver_key = {
    type = "custom-input",
    name = "start-trainsaver",
    key_sequence = "",
    alternative_key_sequence = "",
    enabled_while_in_cutscene = true,
    action = "lua",
    order = "[2][A]",
}

---@type data.CustomInputPrototype
local end_trainsaver_key = {
    type = "custom-input",
    name = "end-trainsaver",
    key_sequence = "",
    alternative_key_sequence = "",
    enabled_while_in_cutscene = true,
    action = "lua",
    order = "[1][B]",
}

---@type data.CustomInputPrototype
local open_inventory_trainsaver_key = {
    type = "custom-input",
    name = "open-inventory-trainsaver",
    key_sequence = "",
    linked_game_control = "open-character-gui",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local open_technology_gui_trainsaver_key = {
    type = "custom-input",
    name = "open-research-trainsaver",
    key_sequence = "",
    linked_game_control = "open-technology-gui",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local open_production_stats_gui_trainsaver_key = {
    type = "custom-input",
    name = "open-production-stats-trainsaver",
    key_sequence = "",
    linked_game_control = "production-statistics",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local open_logistic_network_gui_trainsaver_key = {
    type = "custom-input",
    name = "open-logistic-netowrk-trainsaver",
    key_sequence = "",
    linked_game_control = "logistic-networks",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local toggle_menu_trainsaver_key = {
    type = "custom-input",
    name = "toggle-menu-trainsaver",
    key_sequence = "",
    linked_game_control = "toggle-menu",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local open_train_gui_trainsaver_key = {
    type = "custom-input",
    name = "open-train-gui-trainsaver",
    key_sequence = "",
    linked_game_control = "open-trains-gui",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local toggle_driving_trainsaver_key = {
    type = "custom-input",
    name = "toggle-driving-trainsaver",
    key_sequence = "",
    linked_game_control = "toggle-driving",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local move_up_trainsaver_key = {
    type = "custom-input",
    name = "move-up-trainsaver",
    key_sequence = "",
    linked_game_control = "move-up",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local move_down_trainsaver_key = {
    type = "custom-input",
    name = "move-down-trainsaver",
    key_sequence = "",
    linked_game_control = "move-down",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local move_right_trainsaver_key = {
    type = "custom-input",
    name = "move-right-trainsaver",
    key_sequence = "",
    linked_game_control = "move-right",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local move_left_trainsaver_key = {
    type = "custom-input",
    name = "move-left-trainsaver",
    key_sequence = "",
    linked_game_control = "move-left",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local toggle_map_trainsaver_key = {
    type = "custom-input",
    name = "toggle-map-trainsaver",
    key_sequence = "",
    linked_game_control = "toggle-map",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local shoot_enemy_trainsaver_key = {
    type = "custom-input",
    name = "shoot-enemy-trainsaver",
    key_sequence = "",
    linked_game_control = "shoot-enemy",
    enabled_while_in_cutscene = true,
    action = "lua",
}

---@type data.CustomInputPrototype
local next_target_trainsaver_key = {
    type = "custom-input",
    name = "next-target-trainsaver",
    key_sequence = "RIGHT",
    linked_game_control = "",
    enabled_while_in_cutscene = true,
    action = "lua",
    order = "[3][A]",
}

---@type data.CustomInputPrototype
local previous_target_trainsaver_key = {
    type = "custom-input",
    name = "previous-target-trainsaver",
    key_sequence = "LEFT",
    linked_game_control = "",
    enabled_while_in_cutscene = true,
    action = "lua",
    order = "[3][B]",
}

local achievements = {
    -- section a: start methods --
    {
        name = "trainsaver-toggled-command",
        order = "t[trainsaver]-a[1]-[toggled-command]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-toggled-command.png",
    },
    {
        name = "trainsaver-toggled-hotkey",
        order = "t[trainsaver]-a[2]-[toggled-hotkey]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-toggled-hotkey.png",
    },
    {
        name = "trainsaver-afk-auto-start",
        order = "t[trainsaver]-a[3]-[afk-auto-start]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-afk-auto-start.png",
    },
    -- section b: time flies --
    {
        name = "trainsaver-continuous-10-minutes",
        order = "t[trainsaver]-ba[1]-[continuous-10-minutes]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-continuous-10-minutes.png",
    },
    {
        name = "trainsaver-continuous-30-minutes",
        order = "t[trainsaver]-ba[2]-[continuous-30-minutes]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-continuous-30-minutes.png",
    },
    {
        name = "trainsaver-continuous-60-minutes",
        order = "t[trainsaver]-ba[3]-[continuous-60-minutes]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-continuous-60-minutes.png",
    },
    {
        name = "trainsaver-1-hours-total",
        order = "t[trainsaver]-bb[1]-[1-hours-total]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-1-hours-total.png",
    },
    {
        name = "trainsaver-2-hours-total",
        order = "t[trainsaver]-bb[2]-[2-hours-total]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-2-hours-total.png",
    },
    {
        name = "trainsaver-5-hours-total",
        order = "t[trainsaver]-bb[3]-[5-hours-total]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-5-hours-total.png",
    },
    -- section c: statistics --
    {
        name = "trainsaver-view-25-trains",
        order = "t[trainsaver]-c[1]-[view-25-trains]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-view-25-trains.png",
    },
    {
        name = "trainsaver-view-50-trains",
        order = "t[trainsaver]-c[2]-[view-50-trains]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-view-50-trains.png",
    },
    {
        name = "trainsaver-view-100-trains",
        order = "t[trainsaver]-c[3]-[view-100-trains]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-view-100-trains.png",
    },
    -- section d: eye spy --
    {
        name = "trainsaver-find-a-friend",
        order = "t[trainsaver]-d[1]-[find-a-friend]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-find-a-friend.png",
    },
    {
        name = "trainsaver-long-haul",
        order = "t[trainsaver]-d[2]-[long-haul]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-long-haul.png",
    },
    {
        name = "trainsaver-spidertron-viewed",
        order = "t[trainsaver]-d[3]-[spidertron-viewed]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-spidertron-viewed.png",
    },
    {
        name = "trainsaver-a-spectacular-view",
        order = "t[trainsaver]-d[4]-[a-spectacular-view]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-a-spectacular-view.png",
        hidden = true,
    },
    -- section e: contingency plan --
    {
        name = "trainsaver-character-damaged",
        order = "t[trainsaver]-e[1]-[character-damaged]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-character-damaged.png",
        hidden = true,
    },
    {
        name = "trainsaver-damaged-by-followed-train",
        order = "t[trainsaver]-e[2]-[damaged-by-followed-train]",
        icon = "__trainsaver__/graphics/achievement/trainsaver-damaged-by-followed-train.png",
        hidden = true,
    }
}

for _, achievement in pairs(achievements) do
    data:extend({
        {
            type = "achievement",
            name = achievement.name,
            order = achievement.order,
            icon = achievement.icon,
            icon_size = 128,
            hidden = achievement.hidden or false,
        }
    })
end

data:extend({
    toggle_trainsaver_key,
    start_trainsaver_key,
    end_trainsaver_key,
    open_inventory_trainsaver_key,
    open_technology_gui_trainsaver_key,
    open_production_stats_gui_trainsaver_key,
    open_logistic_network_gui_trainsaver_key,
    toggle_menu_trainsaver_key,
    open_train_gui_trainsaver_key,
    toggle_driving_trainsaver_key,
    move_up_trainsaver_key,
    move_down_trainsaver_key,
    move_right_trainsaver_key,
    move_left_trainsaver_key,
    toggle_map_trainsaver_key,
    shoot_enemy_trainsaver_key,
    next_target_trainsaver_key,
    previous_target_trainsaver_key,
})
