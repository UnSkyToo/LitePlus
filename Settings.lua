local _, ns = ...
local L = ns.L

function ns.RegisterSettings()
    local category, layout = Settings.RegisterVerticalLayoutCategory(ns.addonName)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.DEFAULT_WINDOWS))
    local bags = ns.MovableBags
    local toggle = Settings.RegisterProxySetting(category, "LitePlus_MovableBags", Settings.VarType.Boolean,
        L.MOVE_BAGS, bags.defaultEnabled, bags.IsEnabled, bags.SetEnabled)
    Settings.CreateCheckbox(category, toggle, L.MOVE_BAGS_TOOLTIP)
    layout:AddInitializer(CreateSettingsButtonInitializer(L.BAG_POSITIONS, L.RESET_POSITIONS, bags.ResetPositions, nil, true))
    Settings.RegisterAddOnCategory(category)
end
