local settings, actions, categories = {}, {}, {}
local function noop() end

Settings = {
    VarType = { Boolean = "boolean" },
    RegisterVerticalLayoutCategory = function(name)
        local category = { name = name, count = 0, GetID = function() return 1 end }
        return category, { AddInitializer = noop }
    end,
    RegisterProxySetting = function(category, key, kind, label, default, get, set)
        category.count = category.count + 1
        settings[key] = { category = category, kind = kind, label = label, default = default, get = get, set = set }
        return settings[key]
    end,
    CreateCheckbox = noop,
    RegisterAddOnCategory = function(category) categories[#categories + 1] = category end,
    CreateElementInitializer = function() return {} end,
}

function CreateSettingsListSectionHeaderInitializer() return {} end
function CreateSettingsCheckboxWithButtonInitializer(_, caption, callback)
    actions[caption] = callback
    return {}
end

return settings, actions, categories
