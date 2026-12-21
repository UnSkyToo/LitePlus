-- Lua 5.1 model for a trusted Forever Interface/AddOns checkout. The client controls,
-- settings registration, callback handles and search run from that checkout.
local addOns, mock = ...
local methods = mock.methods
local function noop() end

local function loadUI(path)
    dofile(addOns .. "/" .. path .. ".lua")
end

function securecallfunction(fn, ...) return fn(...) end
function secureexecuterange(t, fn, ...)
    for key, value in pairs(t) do fn(key, value, ...) end
end
function Mixin(target, ...)
    for i = 1, select("#", ...) do
        local source = select(i, ...)
        for key, value in pairs(source) do target[key] = value end
    end
    return target
end
function CreateFromMixins(...) return Mixin({}, ...) end

function methods:SetAttribute(key, value)
    self[key] = value
    if self.scripts.OnAttributeChanged then self.scripts.OnAttributeChanged(self, key, value) end
end
function methods:GetAttribute(key) return self[key] end
function methods:SetMinMaxValues(low, high) self.low, self.high = low, high end
function methods:GetMinMaxValues() return self.low, self.high end
function methods:SetValue(value) self.value = value end
function methods:GetValue() return self.value end
function methods:SetValueStep(step) self.step = step end
function methods:GetValueStep() return self.step end
function methods:SetFrameLevel(level) self.level = level end
function methods:GetFrameLevel() return self.level or 1 end
function methods:EnableMouseWheel(value) self.wheel = value end
function methods:HasText() return self:GetText() ~= "" end
function methods:SetHeight(value)
    if self.height == value then return end
    self.height = value
    if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, self.width, value) end
end
methods.SetTextToFit = methods.SetText
for _, name in ipairs({ "SetForbidden", "SetFontObject", "DesaturateHierarchy", "SetAlpha", "SetScale",
    "SetNarrationLabelRegion", "SetNarrationValueFormatter", "SetObeyStepOnDrag" }) do methods[name] = noop end

-- No sound, art, controller navigation or narration in the replay.
Kiosk, InputUtil = { IsEnabled = noop }, { IsGamepadUIEnabled = noop }
NORMAL_FONT_COLOR = { GetRGB = function() return 1, 1, 1 end }
GRAY_FONT_COLOR = NORMAL_FONT_COLOR
TextureKitConstants, ColorSwatchMixin = {}, {}
ButtonStateBehaviorMixin = { OnLoad = noop, SetDisplacedRegions = noop, DesaturateIfDisabled = noop }
SMART_NAV_INPUT_DIRECTION, CreateAnchor = {}, noop
for _, name in ipairs({ "SetButtonFrame", "MarkFrameIgnored", "ClearIgnoreStatus", "ResetData",
    "AddIgnoreInputNavigationOverride", "SetCustomCursorAnchorPointForFrame", "MarkFrameFocusable",
    "AddBidirectionalJumpNavigationOverride", "AddJumpNavigationOverride" }) do
    _G["SmartNavigation_" .. name] = noop
end
GamepadSharedUtility = { CreatePromptedBindingFooter = function()
    return { AddFunctionBinding = noop, Finalize = noop }
end }
NarrationUtil = { SetStaticDescription = noop }
for _, name in ipairs({ "SkipTooltips", "ForwardToParent", "ForwardNameToParent", "ForwardDescriptionToParent", "Slider" }) do
    _G["Narration" .. name .. "Mixin"] = {}
end
SETTINGS_SUBCATEGORY_FMT, SETTINGS_SEARCH_RESULTS, SETTINGS_SEARCH_NOTHING_FOUND = "%s (%s)", "Results", "No results"
ERR_NOT_IN_COMBAT = "In combat"
SettingsTooltip, GameTooltip = CreateFrame("GameTooltip"), CreateFrame("GameTooltip")
function GameTooltip_AddHighlightLine(tooltip, text)
    tooltip:ClearLines()
    tooltip:SetText(text)
end
function GameTooltip_AddNormalLine(tooltip, text) tooltip:AddLine(text) end

-- The addon registers ordinary proxy settings with no commit flags or new-feature tags.
bit = {
    lshift = function(n, bits) return n * 2 ^ bits end,
    band = function(mask) assert(mask == 0); return 0 end,
}
IsNewSettingInCurrentVersion = noop
tinsert = table.insert
for _, file in ipairs({ "Mixin", "FunctionUtil", "TableUtil", "EnumUtil", "Flags", "MathUtil", "CallbackRegistry" }) do
    loadUI("Blizzard_SharedXMLBase/" .. file)
end
function Saturate(value) return math.min(1, math.max(0, value)) end
function GetKeysArray(t)
    local keys = {}
    for key in pairs(t) do keys[#keys + 1] = key end
    return keys
end
function tDeleteItem(t, value)
    for i, v in ipairs(t) do if v == value then return table.remove(t, i) end end
end

EventRegistry = CreateFromMixins(CallbackRegistryMixin)
EventRegistry:OnLoad()
EventRegistry:SetUndefinedEventsAllowed(true)
EventRegistry.RegisterFrameEventAndCallbackWithHandle = EventRegistry.RegisterCallbackWithHandle
loadUI("Blizzard_SharedXML/EventUtil")
loadUI("Blizzard_SharedXML/DataProvider")
for _, file in ipairs({ "Frame/EventFrame", "Frame/EventButton", "Slider/MinimalSlider",
    "Scroll/ScrollController", "Scroll/ScrollBox", "Scroll/ScrollBar", "Scroll/ScrollBoxView",
    "Scroll/ScrollBoxListView", "Scroll/ScrollUtil", "Scroll/MinimalScrollBar", "Scroll/ScrollBoxStride",
    "Scroll/ScrollBoxPadding", "Scroll/ScrollBoxLinearView" }) do
    loadUI("Blizzard_SharedXML/Shared/" .. file)
end
for _, file in ipairs({ "Settings", "Category", "SettingsLayouts", "Setting", "SettingControls",
    "SettingsList", "SettingsPanel", "SettingsInbound" }) do
    loadUI("Blizzard_Settings_Shared/Blizzard_" .. file)
end

-- Construct children and mixins before dispatching the effective XML OnLoad.
-- Button, Checkbox, SliderWithSteppers and cbrHandles must be created by the client.
local templates = dofile("tests/support/settings-templates.lua")(addOns)
local function build(spec, parent, template, kind)
    kind = kind or spec.tag
    local frame = mock.create(kind, nil, parent, template)
    if spec.parentKey then parent[spec.parentKey] = frame end
    if spec.parentArray then table.insert(GetOrCreateTableEntry(parent, spec.parentArray), frame) end

    local onLoad
    local function apply(node)
        local base = templates[node.inherits]
        if base then apply(base) end
        for name in (node.mixin or ""):gmatch("[%w_]+") do
            local mixin = assert(_G[name], "missing mixin " .. name)
            Mixin(frame, mixin)
        end
        for _, child in ipairs(node) do build(child, frame, child.inherits) end
        if node.sizeMethod then frame:SetScript("OnSizeChanged", assert(frame[node.sizeMethod], node.sizeMethod)) end
        onLoad = node.onLoad or onLoad
    end

    local intrinsic = templates[kind]
    if intrinsic then Mixin(frame, _G[intrinsic.mixin]) end
    apply(spec)
    if intrinsic then intrinsic.onLoad(frame) end
    if onLoad then onLoad(frame) end
    return frame
end

function CreateFrame(kind, name, parent, template)
    if templates[template] then return build(templates[template], parent, template, kind) end
    return mock.create(kind, name, parent, template)
end

-- One pool per template per list view. Retain the frame's state across releases.
function CreateFrameFactory()
    local factory, pools = {}, {}
    function factory:GetTemplateInfoCache() return self end
    function factory:GetTemplateInfo(name)
        local spec = assert(templates[name], name)
        while not spec.height and spec.inherits do spec = assert(templates[spec.inherits], name) end
        return { height = assert(spec.height, name) }
    end
    function factory:Create(parent, name)
        local pool = GetOrCreateTableEntry(pools, name)
        local frame = table.remove(pool)
        if frame then return frame, false end
        local spec = assert(templates[name], "missing row template " .. name)
        return build(spec, parent, name), true
    end
    function factory:Release(frame)
        frame:Hide()
        table.insert(pools[frame.template], frame)
    end
    return factory
end

-- Display the entire provider synchronously. Only layout/viewport geometry is simulated.
ScrollBarMixin.Update = noop
ScrollUtil.AddManagedScrollBarVisibilityBehavior = noop
ScrollBoxListMixin.FullUpdate = noop
function ScrollBoxListMixin:CalculatePanExtentPercentage() return 0.1 end
function ScrollBoxListMixin:GetVisibleExtentPercentage()
    local view = self:GetView()
    if not view or not view.elementExtent or #view.frames == 0 then return 1 end
    -- The nested list reserves 30 pixels for its title and inset.
    local height = self:GetParent():GetParent():GetHeight()
    return math.min(1, (height - 30) / (view.elementExtent * #view.frames))
end
function ScrollBoxListMixin:SetDataProvider(provider)
    local view = self:GetView()
    for i = #view.frames, 1, -1 do view:Release(view.frames[i]) end
    for i, data in ipairs(provider:GetCollection()) do view:AcquireInternal(i, data) end
    view:InvokeInitializers()
    self:TriggerEvent(BaseScrollBoxEvents.OnLayout)
end

local categories = {}
SettingsPanel = Mixin(CreateFrame("Frame"), SettingsPanelMixin)
SettingsPanel.settings, SettingsPanel.categoryLayouts = {}, {}
SettingsPanel.CategoryList = {}
function SettingsPanel.CategoryList:AddCategory(category) table.insert(categories, category) end
function SettingsPanel.CategoryList:GetAllCategories() return categories end
function SettingsPanel.CategoryList:GetCurrentCategory() return self.current end
SettingsPanel.Container = {
    SettingsList = CreateFrame("Frame", nil, SettingsPanel, "SettingsListTemplate"),
    SettingsCanvas = CreateFrame("Frame", nil, SettingsPanel),
}
SettingsPanel.SearchBox = CreateFrame("EditBox", nil, SettingsPanel)
SettingsPanel.SearchBox:SetScript("OnTextChanged", function() SettingsPanel:OnSearchTextChanged() end)
SettingsPanel:ClearSearchBox()
return categories
