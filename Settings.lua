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

local auctions = ns.AuctionPrices

-- Opening a category again clears Blizzard's list of pending changes.
local function canNavigate(combatHint)
    local message
    if InCombatLockdown() then
        message = combatHint or ERR_NOT_IN_COMBAT
    elseif SettingsPanel and SettingsPanel:IsShown() and SettingsPanel:HasUnappliedSettings() then
        message = L.SETTINGS_PENDING
    end
    if not message then return true end
    UIErrorsFrame:AddMessage(message, 1, 0.1, 0.1)
    return false
end

function ns.OpenSettings()
    if not canNavigate() then return end
    -- Opening Blizzard's center panel closes the auction house and cancels ongoing work.
    if ns.AuctionScanner.IsActive() or ns.AuctionRefresh.IsActive() then
        UIErrorsFrame:AddMessage(L.SETTINGS_AUCTION_BUSY, 1, 0.1, 0.1)
        return
    end
    -- OpenToCategory skips selection (and clearing the search) on the current page.
    if SettingsPanel and SettingsPanel:IsShown() then SettingsPanel:ClearSearchBox() end
    Settings.OpenToCategory(categoryID)
end

local function note(layout, text, show)
    local row = Settings.CreateElementInitializer("LitePlusSettingsNoteTemplate", { name = text })
    if show then row:AddShownPredicate(show) end
    layout:AddInitializer(row)
end

local function pricesOff()
    return not auctions.IsEnabled()
end

local function shoppingDisabled()
    if pricesOff() then return L.PRICES_REQUIRED end
    if not auctions.GetShoppingList() then return L.SHOP_DISABLED end
end

local function finderDisabled()
    if pricesOff() then return L.PRICES_REQUIRED end
    if not auctions.GetGearFinder() then return L.FINDER_DISABLED end
end

local function backpackDisabled()
    if not ns.Backpack.IsEnabled() then return L.BACKPACK_PREVIEW_DISABLED end
end

local function zonesDisabled()
    if not ns.LevelingWindow.IsEnabled() then return L.ZONES_DISABLED end
end

-- Dismiss Settings without returning to the game menu or covering the destination.
local function openWindow(open, disabled, combatHint)
    return function()
        if not canNavigate(combatHint) then return end
        local reason = disabled()
        if reason then
            UIErrorsFrame:AddMessage(reason, 1, 0.1, 0.1)
            return
        end
        if SettingsPanel and SettingsPanel:IsShown() then
            SettingsPanel:Close(true)
            if SettingsPanel:IsShown() then return end
        end
        open()
    end
end

local function action(layout, name, caption, open, disabled, hint, combatHint)
    local function reason()
        if InCombatLockdown() then return combatHint or ERR_NOT_IN_COMBAT end
        return disabled()
    end
    local row = CreateSettingsButtonInitializer(name, caption, openWindow(open, disabled, combatHint),
        function() return reason() or hint end, false)
    row:AddModifyPredicate(function() return not reason() end)
    row:AddEvaluateStateFrameEvent("PLAYER_REGEN_DISABLED")
    row:AddEvaluateStateFrameEvent("PLAYER_REGEN_ENABLED")
    layout:AddInitializer(row)
    return row
end

-- Settings occupies the center panel, so even a prepared backpack must wait for it to close.
local function backpackAction(layout, checkbox)
    local name = checkbox and "/lpbags" or L.BACKPACK_PREVIEW .. "  /lpbags"
    local row = action(layout, name, L.OPEN_BACKPACK_PREVIEW, ns.Backpack.Open, backpackDisabled,
        L.BACKPACK_PREVIEW_HINT, L.BACKPACK_SETTINGS_COMBAT)
    -- Keep disabled-button tooltips local to these rows when Blizzard recycles controls.
    function row:GetTemplate() return "LitePlusBackpackActionTemplate" end
    if checkbox then
        row:SetParentInitializer(checkbox)
        row:AddSearchTags("/lpbags", L.BACKPACK_PREVIEW, L.OPEN_BACKPACK_PREVIEW)
    end
end

-- The combined control doesn't reset its checkbox when recycled. Use a standard
-- checkbox for price dependencies and let the separate action follow both settings.
local function priceAction(layout, checkbox, name, caption, open, disabled, hint)
    local row = action(layout, name, caption, open, disabled, hint)
    row:SetParentInitializer(checkbox)
    row:AddEvaluateStateCVar("LitePlus_AuctionPrices")
    row:AddSearchTags(name, caption)
    return row
end

local function registerHome(category, layout)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.QUICK_OPEN))
    action(layout, L.PORTABLE_LIST .. "  /lpshop", L.CRAFT_PLAN_VIEW,
        ns.ShoppingTracker.Open, shoppingDisabled, L.SHOP_VIEW_HINT)
    action(layout, L.FINDER_TITLE .. "  /lpgear", L.OPEN_FINDER,
        ns.GearFinder.Open, finderDisabled, L.FINDER_HINT)
    backpackAction(layout)
    action(layout, L.LEVELING_ZONES, L.OPEN_ZONES, ns.LevelingWindow.Open, zonesDisabled, L.ZONE_BUTTON_HINT)
    note(layout, L.PRICES_REQUIRED, pricesOff)

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.GENERAL_SETTINGS))
    local minimap = ns.MinimapButton
    local showButton = Settings.RegisterProxySetting(category, "LitePlus_ShowMinimapButton", Settings.VarType.Boolean,
        L.SHOW_MINIMAP_BUTTON, minimap.defaultEnabled, minimap.IsEnabled, minimap.SetEnabled)
    Settings.CreateCheckbox(category, showButton, L.MINIMAP_BUTTON_HINT .. "\n" .. L.MINIMAP_DRAG_HINT)
    note(layout, L.HOME_HINT)
end

local function registerAuctions(category, layout)
    local auctionPrices = Settings.RegisterProxySetting(category, "LitePlus_AuctionPrices", Settings.VarType.Boolean,
        L.AUCTION_PRICES, auctions.defaultEnabled, auctions.IsEnabled, auctions.SetEnabled)
    local parent = Settings.CreateCheckbox(category, auctionPrices, L.AUCTION_PRICES_HINT)
    parent:AddSearchTags(L.ITEM_TOOLTIPS, L.AUCTION_HELPER)
    note(layout, L.PRICES_SCOPE)

    local scanButton = Settings.RegisterProxySetting(category, "LitePlus_ShowAuctionScanButton", Settings.VarType.Boolean,
        L.SHOW_AUCTION_SCAN_BUTTON, auctions.defaultShowScanButton, auctions.GetShowScanButton, auctions.SetShowScanButton)
    Settings.CreateCheckbox(category, scanButton, L.AUCTION_SCAN_BUTTON_HINT):SetParentInitializer(parent, auctions.IsEnabled)

    local valuation = Settings.RegisterProxySetting(category, "LitePlus_BagValuation", Settings.VarType.Boolean,
        L.AUCTION_VALUATION, auctions.defaultBagValuation, auctions.GetBagValuation, auctions.SetBagValuation)
    Settings.CreateCheckbox(category, valuation, L.AUCTION_VALUATION_HINT):SetParentInitializer(parent, auctions.IsEnabled)

    local neutralCut = Settings.RegisterProxySetting(category, "LitePlus_NeutralCut", Settings.VarType.Boolean,
        L.NEUTRAL_CUT, auctions.defaultNeutralCut, auctions.GetNeutralCut, auctions.SetNeutralCut)
    Settings.CreateCheckbox(category, neutralCut, L.NEUTRAL_CUT_HINT):SetParentInitializer(parent, auctions.IsEnabled)

    if auctions.HasVendorFinder() then
        local vendor = Settings.RegisterProxySetting(category, "LitePlus_VendorFinder", Settings.VarType.Boolean,
            L.VENDOR_SETTING, auctions.defaultVendorFinder, auctions.GetVendorFinder, auctions.SetVendorFinder)
        Settings.CreateCheckbox(category, vendor, L.VENDOR_HINT):SetParentInitializer(parent, auctions.IsEnabled)
    end

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.AT_AUCTION))
    note(layout, L.AUCTION_HELPER_GUIDE)
    note(layout, L.VALUATION_GUIDE)
    return parent
end

local function registerShopping(category, layout, parent)
    note(layout, L.PRICES_REQUIRED, pricesOff)
    local shopping = Settings.RegisterProxySetting(category, "LitePlus_ShoppingList", Settings.VarType.Boolean,
        L.AUCTION_SHOPPING, auctions.defaultShoppingList, auctions.GetShoppingList, auctions.SetShoppingList)
    local row = Settings.CreateCheckbox(category, shopping, L.AUCTION_SHOPPING_HINT)
    row:SetParentInitializer(parent, auctions.IsEnabled)
    row:AddSearchTags("/lpshop", L.PORTABLE_LIST, unpack(L.SHOP_SEARCH_TAGS))
    local view = priceAction(layout, row, L.PORTABLE_LIST, L.CRAFT_PLAN_VIEW,
        ns.ShoppingTracker.Open, shoppingDisabled, L.SHOP_VIEW_HINT)
    view:AddSearchTags("/lpshop", unpack(L.SHOP_SEARCH_TAGS))
    note(layout, L.SHOP_VIEW_HINT)
    note(layout, L.SHOP_PLAN_HINT)
    note(layout, L.SHOP_MERCHANT_HINT)

    local craftingCosts = Settings.RegisterProxySetting(category, "LitePlus_CraftingCosts", Settings.VarType.Boolean,
        L.CRAFTING_COSTS, auctions.defaultCraftingCosts, auctions.GetCraftingCosts, auctions.SetCraftingCosts)
    local costs = Settings.CreateCheckbox(category, craftingCosts, L.CRAFTING_COSTS_HINT)
    costs:SetParentInitializer(parent, auctions.IsEnabled)
    costs:AddSearchTags(L.ITEM_TOOLTIPS, unpack(L.CRAFTING_SEARCH_TAGS))

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.AT_AUCTION))
    note(layout, L.SHOP_MANAGE_HINT)
end

local function registerGear(category, layout, parent)
    local tips = ns.ItemTips
    local itemTips = Settings.RegisterProxySetting(category, "LitePlus_ItemTips", Settings.VarType.Boolean,
        L.ITEM_TIPS, tips.defaultEnabled, tips.IsEnabled, tips.SetEnabled)
    Settings.CreateCheckbox(category, itemTips, L.ITEM_TIPS_HINT):AddSearchTags(L.ITEM_TOOLTIPS)

    local finder = Settings.RegisterProxySetting(category, "LitePlus_GearFinder", Settings.VarType.Boolean,
        L.FINDER_SETTING, auctions.defaultGearFinder, auctions.GetGearFinder, auctions.SetGearFinder)
    local row = Settings.CreateCheckbox(category, finder, L.FINDER_HINT)
    row:SetParentInitializer(parent, auctions.IsEnabled)
    row:AddSearchTags("/lpgear", unpack(L.GEAR_SEARCH_TAGS))
    local view = priceAction(layout, row, L.FINDER_TITLE, L.OPEN_FINDER, ns.GearFinder.Open, finderDisabled, L.FINDER_HINT)
    view:AddSearchTags("/lpgear", unpack(L.GEAR_SEARCH_TAGS))
    note(layout, L.PRICES_REQUIRED, pricesOff)
    note(layout, L.FINDER_OPEN_HINT)
end

local function registerBags(category, layout)
    local backpack = ns.Backpack
    local preview = Settings.RegisterProxySetting(category, "LitePlus_BackpackPreview", Settings.VarType.Boolean,
        L.BACKPACK_PREVIEW, backpack.defaultEnabled, backpack.IsEnabled, backpack.SetEnabled)
    local row = Settings.CreateCheckbox(category, preview, L.BACKPACK_PREVIEW_HINT)
    row:AddSearchTags("/lpbags")
    backpackAction(layout, row)

    local bank = ns.Bank
    local unifiedBank = Settings.RegisterProxySetting(category, "LitePlus_UnifiedBank", Settings.VarType.Boolean,
        L.UNIFIED_BANK, bank.defaultEnabled, bank.IsEnabled, bank.SetEnabled)
    Settings.CreateCheckbox(category, unifiedBank, L.UNIFIED_BANK_HINT)

    local bags = ns.MovableBags
    local toggle = Settings.RegisterProxySetting(category, "LitePlus_MovableBags", Settings.VarType.Boolean,
        L.MOVE_BAGS, bags.defaultEnabled, bags.IsEnabled, bags.SetEnabled)
    layout:AddInitializer(CreateSettingsCheckboxWithButtonInitializer(toggle, L.RESET_POSITIONS,
        bags.ResetPositions, nil, false, L.MOVE_BAGS_TOOLTIP .. "\n" .. L.BAG_POSITIONS_HINT))
    note(layout, L.BAG_POSITIONS_HINT)
end

local function registerInventory(category, layout)
    local inventory = ns.Inventory
    local tracking = Settings.RegisterProxySetting(category, "LitePlus_Inventory", Settings.VarType.Boolean,
        L.TRACK_INVENTORY, inventory.defaultEnabled, inventory.IsEnabled, inventory.SetEnabled)
    Settings.CreateCheckbox(category, tracking, L.TRACK_INVENTORY_TOOLTIP):AddSearchTags(L.ITEM_TOOLTIPS, unpack(L.INVENTORY_SEARCH_TAGS))
    local characters = Settings.CreateElementInitializer("LitePlusCharacterListTemplate", { name = L.CHARACTER_RECORDS })
    function characters:GetExtent()
        return characterListHeight(#inventory.GetCharacterRows())
    end
    layout:AddInitializer(characters)
    note(layout, L.CHARACTER_RECORDS_HINT)
end

local function registerLeveling(category, layout)
    local zones = ns.LevelingWindow
    local showZones = Settings.RegisterProxySetting(category, "LitePlus_LevelingZones", Settings.VarType.Boolean,
        L.SHOW_LEVELING_ZONES, zones.defaultEnabled, zones.IsEnabled, zones.SetEnabled)
    local row = CreateSettingsCheckboxWithButtonInitializer(showZones, L.OPEN_ZONES,
        openWindow(zones.Open, zonesDisabled), nil, true, L.ZONE_BUTTON_HINT)
    row:AddSearchTags(unpack(L.ZONE_SEARCH_TAGS))
    layout:AddInitializer(row)

    local pins = ns.QuestPins
    local showPins = Settings.RegisterProxySetting(category, "LitePlus_QuestPins", Settings.VarType.Boolean,
        L.SHOW_QUEST_PINS, pins.defaultEnabled, pins.IsEnabled, pins.SetEnabled)
    Settings.CreateCheckbox(category, showPins, L.QUEST_PINS_HINT)

    local dots = ns.QuestDots
    local showDots = Settings.RegisterProxySetting(category, "LitePlus_QuestDots", Settings.VarType.Boolean,
        L.SHOW_QUEST_DOTS, dots.defaultEnabled, dots.IsEnabled, dots.SetEnabled)
    Settings.CreateCheckbox(category, showDots, L.QUEST_DOTS_HINT)
end

local function registerCombatAlerts(category, layout)
    local alerts = ns.SpellAlerts
    local function setting(key, label, kind)
        return Settings.RegisterProxySetting(category, "LitePlus_Proc_" .. key, kind, label, alerts.defaults[key],
            function() return alerts.GetOption(key) end, function(value) alerts.SetOption(key, value) end)
    end
    local function slider(key, label, minimum, maximum, parent)
        local options = Settings.CreateSliderOptions(minimum, maximum, 5)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
            return ("%d%%"):format(value)
        end)
        local row = Settings.CreateSlider(category, setting(key, label, Settings.VarType.Number), options)
        row:SetParentInitializer(parent, function() return alerts.GetOption("overlays") end)
    end
    local overlays = setting("overlays", L.PROC_OVERLAYS, Settings.VarType.Boolean)
    local row = CreateSettingsCheckboxWithButtonInitializer(overlays, L.PROC_PREVIEW,
        alerts.Preview, nil, false, L.PROC_OVERLAYS_HINT)
    row:AddSearchTags("/lpproc test", L.COMBAT_ALERTS)
    layout:AddInitializer(row)
    Settings.CreateCheckbox(category, setting("buttons", L.PROC_BUTTONS, Settings.VarType.Boolean), L.PROC_BUTTONS_HINT)
    note(layout, L.PROC_PREVIEW_HINT)
    local function countdown(key, label, hint)
        local toggle = Settings.CreateCheckbox(category, setting(key, label, Settings.VarType.Boolean), hint)
        toggle:SetParentInitializer(row, function() return alerts.GetOption("overlays") end)
    end
    countdown("visualTimer", L.PROC_VISUAL_TIMER, L.PROC_VISUAL_TIMER_HINT)
    countdown("textTimer", L.PROC_TEXT_TIMER, L.PROC_TEXT_TIMER_HINT)
    slider("scale", L.PROC_SCALE, 50, 150, row)
    slider("opacity", L.PROC_OPACITY, 10, 100, row)
end

function ns.RegisterSettings()
    local category, layout = Settings.RegisterVerticalLayoutCategory(ns.addonName)
    registerHome(category, layout)

    local shop, shopLayout = Settings.RegisterVerticalLayoutSubcategory(category, L.SHOPPING_AND_CRAFTING)
    local prices = registerAuctions(Settings.RegisterVerticalLayoutSubcategory(category, L.AUCTIONS_AND_VALUE))
    registerShopping(shop, shopLayout, prices)
    local gear, gearLayout = Settings.RegisterVerticalLayoutSubcategory(category, L.GEAR_AND_SCORES)
    registerGear(gear, gearLayout, prices)
    registerBags(Settings.RegisterVerticalLayoutSubcategory(category, L.BAGS_AND_BANK))
    registerInventory(Settings.RegisterVerticalLayoutSubcategory(category, L.CHARACTER_INVENTORY))
    registerLeveling(Settings.RegisterVerticalLayoutSubcategory(category, L.MAPS_AND_LEVELING))
    registerCombatAlerts(Settings.RegisterVerticalLayoutSubcategory(category, L.COMBAT_ALERTS))

    Settings.RegisterAddOnCategory(category)
    categoryID = category:GetID()
end
