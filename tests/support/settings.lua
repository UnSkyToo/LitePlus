local settings, actions, categories = {}, {}, {}
local nextID = 0

local function category(name, parent)
    nextID = nextID + 1
    local page = { name = name, id = nextID, count = 0, parent = parent, children = {}, rows = {} }
    function page:GetID() return self.id end
    function page:FindAction(caption)
        for _, row in ipairs(self.rows) do if row.caption == caption then return row end end
        error("missing action " .. caption)
    end
    if parent then parent.children[#parent.children + 1] = page end
    local function add(_, row)
        page.rows[#page.rows + 1] = row
        if row.setting then row.setting.row = row end
        if row.caption then actions[row.caption] = row.click end
    end
    page.layout = { AddInitializer = add }
    return page, page.layout
end

local function initializer(name, setting, hint)
    local row = { name = name, setting = setting, tooltip = hint, tags = {}, events = {}, variables = {} }
    function row:AddSearchTags(...)
        for i = 1, select("#", ...) do self.tags[select(i, ...)] = true end
    end
    function row:SetParentInitializer(parent, predicate)
        self.parent = assert(parent)
        if predicate then self:AddModifyPredicate(predicate) end
    end
    function row:AddModifyPredicate(predicate) self.allowed = predicate end
    function row:AddShownPredicate(predicate) self.visible = predicate end
    function row:AddEvaluateStateFrameEvent(event) self.events[event] = true end
    function row:AddEvaluateStateCVar(variable) self.variables[variable] = true end
    if setting then row:AddSearchTags(setting.label) end
    return row
end

local function control(page, setting, hint)
    local row = initializer(setting.label, setting, hint)
    row.template = setting.kind == "boolean" and "SettingsCheckboxControlTemplate" or "SettingsSliderControlTemplate"
    page.layout:AddInitializer(row)
    return row
end

MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
Settings = {
    VarType = { Boolean = "boolean", Number = "number" },
    RegisterVerticalLayoutCategory = function(name) return category(name) end,
    RegisterVerticalLayoutSubcategory = function(parent, name) return category(name, parent) end,
    RegisterProxySetting = function(page, key, kind, label, default, get, set)
        assert(not settings[key], "duplicate setting " .. key)
        page.count = page.count + 1
        settings[key] = { category = page, kind = kind, label = label, default = default, get = get, set = set }
        return settings[key]
    end,
    CreateCheckbox = control,
    CreateSliderOptions = function(min, max, step)
        return { min = min, max = max, step = step,
            SetLabelFormatter = function(self, _, format) self.format = format end }
    end,
    CreateSlider = function(page, setting, options)
        setting.options = options
        return control(page, setting)
    end,
    RegisterAddOnCategory = function(page) categories[#categories + 1] = page end,
    CreateElementInitializer = function(template, data)
        local row = initializer(data.name)
        row.template = template
        return row
    end,
}

function CreateSettingsListSectionHeaderInitializer(name) return initializer(name) end
function CreateSettingsButtonInitializer(name, caption, callback, hint, searchable)
    local row = initializer(name, nil, hint)
    row.template = "SettingButtonControlTemplate"
    row.caption, row.click = caption, callback
    if searchable then row:AddSearchTags(name, caption) end
    return row
end

function CreateSettingsCheckboxWithButtonInitializer(setting, caption, callback, evaluate, requiresSet, hint)
    local row = initializer(setting.label, setting, hint)
    row.template = "SettingsCheckboxWithButtonControlTemplate"
    row.caption, row.click, row.evaluate, row.requiresSet = caption, callback, evaluate, requiresSet
    row:AddSearchTags(caption)
    return row
end

return settings, actions, categories
