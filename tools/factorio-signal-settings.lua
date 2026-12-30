-- Constrain only the QA profile, even when the copied player has saved other values.
local function minimum(name, value)
    local setting = data.raw["double-setting"][name]
    setting.default_value, setting.allowed_values = value, {value}
end
minimum("ts-wait-at-signal", 1.5) -- seconds
minimum("ts-station-minimum", 2.25) -- seconds
minimum("ts-driving-minimum", 0.05) -- minutes
