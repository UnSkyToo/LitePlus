local _, ns = ...
local L = ns.L
local categoryID

function ns.OpenSettings()
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1)
        return
    end
    Settings.OpenToCategory(categoryID)
end

function ns.RegisterSettings()
    local category, layout = Settings.RegisterVerticalLayoutCategory(ns.addonName)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.MINIMAP))
    local minimap = ns.MinimapButton
    local showButton = Settings.RegisterProxySetting(category, "LitePlus_ShowMinimapButton", Settings.VarType.Boolean,
        L.SHOW_MINIMAP_BUTTON, minimap.defaultEnabled, minimap.IsEnabled, minimap.SetEnabled)
    Settings.CreateCheckbox(category, showButton, L.MINIMAP_BUTTON_HINT .. "\n" .. L.MINIMAP_DRAG_HINT)

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.LEVELING_ZONES))
    local zones = ns.LevelingWindow
    local showZones = Settings.RegisterProxySetting(category, "LitePlus_LevelingZones", Settings.VarType.Boolean,
        L.SHOW_LEVELING_ZONES, zones.defaultEnabled, zones.IsEnabled, zones.SetEnabled)
    Settings.CreateCheckbox(category, showZones, L.ZONE_BUTTON_HINT)

    local pins = ns.QuestPins
    local showPins = Settings.RegisterProxySetting(category, "LitePlus_QuestPins", Settings.VarType.Boolean,
        L.SHOW_QUEST_PINS, pins.defaultEnabled, pins.IsEnabled, pins.SetEnabled)
    Settings.CreateCheckbox(category, showPins, L.QUEST_PINS_HINT)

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
    Settings.RegisterAddOnCategory(category)
    categoryID = category:GetID()
end
