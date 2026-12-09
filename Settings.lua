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

    local inventory = ns.Inventory
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.CHARACTER_INVENTORY))
    local tracking = Settings.RegisterProxySetting(category, "LitePlus_Inventory", Settings.VarType.Boolean,
        L.TRACK_INVENTORY, inventory.defaultEnabled, inventory.IsEnabled, inventory.SetEnabled)
    Settings.CreateCheckbox(category, tracking, L.TRACK_INVENTORY_TOOLTIP)
    layout:AddInitializer(CreateSettingsButtonInitializer(L.CHARACTER_GOLD, L.SHOW_GOLD, inventory.ShowGold, nil, true))
    Settings.RegisterAddOnCategory(category)
end
