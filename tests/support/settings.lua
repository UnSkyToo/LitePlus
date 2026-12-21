local settings, actions, categories = {}, {}, {}
local function noop() end

MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
Settings = {
    VarType = { Boolean = "boolean", Number = "number" },
    RegisterVerticalLayoutCategory = function(name)
        local category = { name = name, count = 0, GetID = function() return 1 end }
        return category, { AddInitializer = noop }
    end,
    RegisterProxySetting = function(category, key, kind, label, default, get, set)
        category.count = category.count + 1
        settings[key] = { category = category, kind = kind, label = label, default = default, get = get, set = set }
        return settings[key]
    end,
    CreateCheckbox = function(_, setting)
        local row = {}
        function row:SetParentInitializer(parent, predicate)
            self.parent, self.allowed = parent, predicate
        end
        setting.row = row
        return row
    end,
    CreateSliderOptions = function(min, max, step)
        return { min = min, max = max, step = step,
            SetLabelFormatter = function(self, _, format) self.format = format end }
    end,
    CreateSlider = function(_, setting, options) setting.options = options end,
    RegisterAddOnCategory = function(category) categories[#categories + 1] = category end,
    CreateElementInitializer = function() return {} end,
}

function CreateSettingsListSectionHeaderInitializer() return {} end
function CreateSettingsCheckboxWithButtonInitializer(setting, caption, callback)
    actions[caption] = callback
    setting.row = {}
    return setting.row
end

return settings, actions, categories
