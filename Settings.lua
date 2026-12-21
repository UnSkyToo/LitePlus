local _, ns = ...
local L = ns.L
local categoryID

local function characterListHeight(count)
    return 30 + math.max(3, math.min(6, count)) * 20
end

LitePlusSettingsNoteMixin = {}

function LitePlusSettingsNoteMixin:Init(initializer)
    self.Text:SetText(initializer:GetName())
end

local deleteDialog = "LitePlusDeleteInventoryCharacter"
StaticPopupDialogs[deleteDialog] = {
    text = L.DELETE_CHARACTER_CONFIRM,
    button1 = DELETE,
    button2 = CANCEL,
    OnAccept = function(_, guid) ns.Inventory.DeleteCharacter(guid) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

local function confirmDelete(button)
    local data = button:GetParent():GetElementData()
    if data and data.canDelete then StaticPopup_Show(deleteDialog, data.label, nil, data.guid) end
end

local function showDeleteHint(button)
    local data = button:GetParent():GetElementData()
    if not data then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.DELETE_CHARACTER_RECORD)
    GameTooltip:AddLine(data.label, 1, 1, 1)
    GameTooltip:Show()
end

local function hideDeleteHint(button)
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

LitePlusCharacterListMixin = {}

function LitePlusCharacterListMixin:OnListLoad()
    self:OnLoad_Intrinsic()
    self.Title:SetText(L.CHARACTER_RECORDS)
    self.Inset.Empty:SetText(L.NO_CHARACTER_RECORDS)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(20)
    view:SetElementInitializer("LitePlusCharacterRowTemplate", function(row, data)
        local color = RAID_CLASS_COLORS[data.classFile] or WHITE_FONT_COLOR
        row.Label:SetText(data.isPlayer and L.CURRENT_CHARACTER:format(data.label) or data.label)
        row.Label:SetTextColor(color.r, color.g, color.b)
        row.DeleteButton:SetShown(data.canDelete)
        row.DeleteButton:SetScript("OnClick", confirmDelete)
        row.DeleteButton:SetScript("OnEnter", showDeleteHint)
        row.DeleteButton:SetScript("OnLeave", hideDeleteHint)
        row.DeleteButton:SetScript("OnHide", hideDeleteHint)
    end)
    local scrollBox, scrollBar = self.Inset.ScrollBox, self.Inset.ScrollBar
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    -- Let the surrounding settings page receive the wheel when all rows fit.
    local function updateMouseWheel()
        local canScroll = scrollBox:HasScrollableExtent()
        scrollBox:EnableMouseWheel(canScroll)
        scrollBar:EnableMouseWheel(canScroll)
    end
    scrollBox:RegisterCallback(BaseScrollBoxEvents.OnLayout, updateMouseWheel)
    scrollBox:RegisterCallback(BaseScrollBoxEvents.OnSizeChanged, updateMouseWheel)
    updateMouseWheel()
end

function LitePlusCharacterListMixin:Refresh()
    local rows = ns.Inventory.GetCharacterRows()
    self:SetHeight(characterListHeight(#rows))
    self.Inset.Empty:SetShown(#rows == 0)
    self.Inset.ScrollBox:SetDataProvider(CreateDataProvider(rows), true)
end

function LitePlusCharacterListMixin:Init()
    EventRegistry:RegisterCallback("LitePlus.InventoryCharactersChanged", self.Refresh, self)
    self:Refresh()
end

function LitePlusCharacterListMixin:Release()
    EventRegistry:UnregisterCallback("LitePlus.InventoryCharactersChanged", self)
end

function ns.OpenSettings()
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1)
        return
    end
    Settings.OpenToCategory(categoryID)
end

local function registerCombatAlerts(category, layout)
    local alerts = ns.SpellAlerts
    local function setting(key, label, kind)
        return Settings.RegisterProxySetting(category, "LitePlus_Proc_" .. key, kind, label, alerts.defaults[key],
            function() return alerts.GetOption(key) end, function(value) alerts.SetOption(key, value) end)
    end
    local function slider(key, label, minimum, maximum)
        local options = Settings.CreateSliderOptions(minimum, maximum, 5)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
            return ("%d%%"):format(value)
        end)
        Settings.CreateSlider(category, setting(key, label, Settings.VarType.Number), options)
    end
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.COMBAT_ALERTS))
    local overlays = setting("overlays", L.PROC_OVERLAYS, Settings.VarType.Boolean)
    local row = CreateSettingsCheckboxWithButtonInitializer(overlays, L.PROC_PREVIEW,
        alerts.Preview, nil, false, L.PROC_OVERLAYS_HINT)
    layout:AddInitializer(row)
    Settings.CreateCheckbox(category, setting("buttons", L.PROC_BUTTONS, Settings.VarType.Boolean), L.PROC_BUTTONS_HINT)
    local function countdown(key, label, hint)
        local toggle = Settings.CreateCheckbox(category, setting(key, label, Settings.VarType.Boolean), hint)
        toggle:SetParentInitializer(row, function() return alerts.GetOption("overlays") end)
    end
    countdown("visualTimer", L.PROC_VISUAL_TIMER, L.PROC_VISUAL_TIMER_HINT)
    countdown("textTimer", L.PROC_TEXT_TIMER, L.PROC_TEXT_TIMER_HINT)
    slider("scale", L.PROC_SCALE, 50, 150)
    slider("opacity", L.PROC_OPACITY, 10, 100)
end

function ns.RegisterSettings()
    local category, layout = Settings.RegisterVerticalLayoutCategory(ns.addonName)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.MAPS_AND_LEVELING))
    local minimap = ns.MinimapButton
    local showButton = Settings.RegisterProxySetting(category, "LitePlus_ShowMinimapButton", Settings.VarType.Boolean,
        L.SHOW_MINIMAP_BUTTON, minimap.defaultEnabled, minimap.IsEnabled, minimap.SetEnabled)
    Settings.CreateCheckbox(category, showButton, L.MINIMAP_BUTTON_HINT .. "\n" .. L.MINIMAP_DRAG_HINT)

    local zones = ns.LevelingWindow
    local showZones = Settings.RegisterProxySetting(category, "LitePlus_LevelingZones", Settings.VarType.Boolean,
        L.SHOW_LEVELING_ZONES, zones.defaultEnabled, zones.IsEnabled, zones.SetEnabled)
    Settings.CreateCheckbox(category, showZones, L.ZONE_BUTTON_HINT)

    local pins = ns.QuestPins
    local showPins = Settings.RegisterProxySetting(category, "LitePlus_QuestPins", Settings.VarType.Boolean,
        L.SHOW_QUEST_PINS, pins.defaultEnabled, pins.IsEnabled, pins.SetEnabled)
    Settings.CreateCheckbox(category, showPins, L.QUEST_PINS_HINT)

    local dots = ns.QuestDots
    local showDots = Settings.RegisterProxySetting(category, "LitePlus_QuestDots", Settings.VarType.Boolean,
        L.SHOW_QUEST_DOTS, dots.defaultEnabled, dots.IsEnabled, dots.SetEnabled)
    Settings.CreateCheckbox(category, showDots, L.QUEST_DOTS_HINT)

    registerCombatAlerts(category, layout)

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.BAGS_AND_BANK))
    local backpack = ns.Backpack
    local preview = Settings.RegisterProxySetting(category, "LitePlus_BackpackPreview", Settings.VarType.Boolean,
        L.BACKPACK_PREVIEW, backpack.defaultEnabled, backpack.IsEnabled, backpack.SetEnabled)
    layout:AddInitializer(CreateSettingsCheckboxWithButtonInitializer(preview, L.OPEN_BACKPACK_PREVIEW,
        backpack.Toggle, nil, false, L.BACKPACK_PREVIEW_HINT))

    local bank = ns.Bank
    local unifiedBank = Settings.RegisterProxySetting(category, "LitePlus_UnifiedBank", Settings.VarType.Boolean,
        L.UNIFIED_BANK, bank.defaultEnabled, bank.IsEnabled, bank.SetEnabled)
    Settings.CreateCheckbox(category, unifiedBank, L.UNIFIED_BANK_HINT)

    local bags = ns.MovableBags
    local toggle = Settings.RegisterProxySetting(category, "LitePlus_MovableBags", Settings.VarType.Boolean,
        L.MOVE_BAGS, bags.defaultEnabled, bags.IsEnabled, bags.SetEnabled)
    layout:AddInitializer(CreateSettingsCheckboxWithButtonInitializer(toggle, L.RESET_POSITIONS,
        bags.ResetPositions, nil, false, L.MOVE_BAGS_TOOLTIP .. "\n" .. L.BAG_POSITIONS_HINT))
    layout:AddInitializer(Settings.CreateElementInitializer("LitePlusSettingsNoteTemplate", { name = L.BAG_POSITIONS_HINT }))

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.ITEM_TOOLTIPS))
    local tips = ns.ItemTips
    local itemTips = Settings.RegisterProxySetting(category, "LitePlus_ItemTips", Settings.VarType.Boolean,
        L.ITEM_TIPS, tips.defaultEnabled, tips.IsEnabled, tips.SetEnabled)
    Settings.CreateCheckbox(category, itemTips, L.ITEM_TIPS_HINT)

    local auctions = ns.AuctionPrices
    local auctionPrices = Settings.RegisterProxySetting(category, "LitePlus_AuctionPrices", Settings.VarType.Boolean,
        L.AUCTION_PRICES, auctions.defaultEnabled, auctions.IsEnabled, auctions.SetEnabled)
    Settings.CreateCheckbox(category, auctionPrices, L.AUCTION_PRICES_HINT)

    local craftingCosts = Settings.RegisterProxySetting(category, "LitePlus_CraftingCosts", Settings.VarType.Boolean,
        L.CRAFTING_COSTS, auctions.defaultCraftingCosts, auctions.GetCraftingCosts, auctions.SetCraftingCosts)
    Settings.CreateCheckbox(category, craftingCosts, L.CRAFTING_COSTS_HINT)

    local neutralCut = Settings.RegisterProxySetting(category, "LitePlus_NeutralCut", Settings.VarType.Boolean,
        L.NEUTRAL_CUT, auctions.defaultNeutralCut, auctions.GetNeutralCut, auctions.SetNeutralCut)
    Settings.CreateCheckbox(category, neutralCut, L.NEUTRAL_CUT_HINT)

    local scanButton = Settings.RegisterProxySetting(category, "LitePlus_ShowAuctionScanButton", Settings.VarType.Boolean,
        L.SHOW_AUCTION_SCAN_BUTTON, auctions.defaultShowScanButton, auctions.GetShowScanButton, auctions.SetShowScanButton)
    Settings.CreateCheckbox(category, scanButton, L.AUCTION_SCAN_BUTTON_HINT)

    local finder = Settings.RegisterProxySetting(category, "LitePlus_GearFinder", Settings.VarType.Boolean,
        L.FINDER_SETTING, auctions.defaultGearFinder, auctions.GetGearFinder, auctions.SetGearFinder)
    Settings.CreateCheckbox(category, finder, L.FINDER_HINT)

    local shopping = Settings.RegisterProxySetting(category, "LitePlus_ShoppingList", Settings.VarType.Boolean,
        L.AUCTION_SHOPPING, auctions.defaultShoppingList, auctions.GetShoppingList, auctions.SetShoppingList)
    Settings.CreateCheckbox(category, shopping, L.AUCTION_SHOPPING_HINT)

    local valuation = Settings.RegisterProxySetting(category, "LitePlus_BagValuation", Settings.VarType.Boolean,
        L.AUCTION_VALUATION, auctions.defaultBagValuation, auctions.GetBagValuation, auctions.SetBagValuation)
    Settings.CreateCheckbox(category, valuation, L.AUCTION_VALUATION_HINT)

    if auctions.HasVendorFinder() then
        local vendor = Settings.RegisterProxySetting(category, "LitePlus_VendorFinder", Settings.VarType.Boolean,
            L.VENDOR_SETTING, auctions.defaultVendorFinder, auctions.GetVendorFinder, auctions.SetVendorFinder)
        Settings.CreateCheckbox(category, vendor, L.VENDOR_HINT)
    end

    local inventory = ns.Inventory
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.CHARACTER_INVENTORY))
    local tracking = Settings.RegisterProxySetting(category, "LitePlus_Inventory", Settings.VarType.Boolean,
        L.TRACK_INVENTORY, inventory.defaultEnabled, inventory.IsEnabled, inventory.SetEnabled)
    Settings.CreateCheckbox(category, tracking, L.TRACK_INVENTORY_TOOLTIP)
    local characters = Settings.CreateElementInitializer("LitePlusCharacterListTemplate", { name = L.CHARACTER_RECORDS })
    function characters:GetExtent()
        return characterListHeight(#inventory.GetCharacterRows())
    end
    layout:AddInitializer(characters)
    layout:AddInitializer(Settings.CreateElementInitializer("LitePlusSettingsNoteTemplate", { name = L.CHARACTER_RECORDS_HINT }))
    Settings.RegisterAddOnCategory(category)
    categoryID = category:GetID()
end
