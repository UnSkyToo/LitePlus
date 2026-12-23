-- Exercise the real auction and profession pages in TOC order.
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")
local fire, methods = mock.fire, mock.methods
clock.now = 10000
local locale, combat, guid, faction = arg[1] or "zhCN", false, "crafter", "Alliance"
local ns, bag, names, replicate, results = {}, {}, {}, {}, {}
local calls, ready, full = 0, true, true
local cloth, bolt, recipe = 2589, 2996, 2963
names[cloth], names[bolt] = "Linen", "Bolt"
function GetLocale() return locale end
function GetCurrentRegion() return 1 end
function GetRealmName() return "Test" end
function RegionalUniqueNamesEnabled() return false end
function UnitName() return "Crafter" end
function UnitGUID() return guid end
function UnitFactionGroup() return faction end
function InCombatLockdown() return combat end
function time() return math.floor(clock.now) end
function date(_, stamp) return tostring(stamp) end
function GetMoneyString(value)
    assert(value >= 0 and value % 1 == 0)
    return value .. "c"
end
function GetKeyRingSize() return 0 end
for _, name in ipairs({ "RegisterForClicks", "RegisterForDrag", "SetupMenu", "GenerateMenu", "ClearAllPoints",
    "SetFocus", "HighlightText", "SetNumeric", "SetJustifyV", "RegisterCallback", "UnregisterCallback" }) do
    methods[name] = noop
end
function methods:IsForbidden() return false end
function methods:IsOwned() return false end
function methods:IsEnabled() return self.enabled ~= false end
methods.IsVisible = methods.IsShown
function PanelTemplates_SelectTab(tab) tab.selected = true end
function PanelTemplates_DeselectTab(tab) tab.selected = false end
PanelTemplates_TabResize = noop
UIParent, UISpecialFrames, SlashCmdList = CreateFrame("Frame"), {}, {}
GameTooltip = CreateFrame("GameTooltip")
GameTooltip:Hide()
local native = CreateFrame("Frame", "AuctionHouseFrame")
native:Hide()
native.Tabs = { CreateFrame(), CreateFrame(), CreateFrame() }
native.AuctionsTab, native.SearchBar = native.Tabs[3], CreateFrame()
AuctionHouseFrameDisplayMode = { Buy = { "SearchBar" }, ItemBuy = {} }
function native:SetDisplayMode(mode)
    self.displayMode = mode
    for _, key in ipairs(mode) do self[key]:Show() end
end
function native:GetCategoriesList()
    return { SetSelectedCategory = function() native:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy) end }
end
function native:SetSearchText(name) self.query = name; return true end
function native.SearchBar:StartSearch() assert(native.query) end
local function click(frame, key)
    assert(frame and frame.shown and frame.enabled ~= false)
    frame.scripts.OnClick(frame, key or "LeftButton")
end
local function find(template, label)
    for _, f in ipairs(mock.frames) do
        if f.template == template and f.text == label then return f end
    end
    error("missing " .. (label or template))
end

ItemLocation = {}
function ItemLocation:CreateFromBagAndSlot(id, index)
    return { bagID = id, slotIndex = index, IsValid = function() return bag[index] ~= nil end }
end
function ItemLocation:CreateFromEquipmentSlot(index) return { slotIndex = index } end
C_Container = {
    GetContainerNumSlots = function(id) return id == 0 and 8 or 0 end,
    GetContainerItemInfo = function(_, slot) return bag[slot] end,
    HasContainerItem = function(_, slot) return bag[slot] ~= nil end,
    ContainerIDToInventoryID = function(id) return 20 + id end,
}
local function itemID(value)
    return type(value) == "number" and value or tonumber(value:match("item:(%d+)"))
end
C_Item = {
    DoesItemExist = function(loc) return loc.bagID ~= nil and bag[loc.slotIndex] ~= nil end,
    DoesItemExistByID = function() return true end,
    IsItemDataCachedByID = function() return true end,
    GetItemNameByID = function(value) return names[itemID(value)] end,
    GetItemInfoInstant = function(value) return itemID(value), "Trade Goods", "", "", 1, 7, 0 end,
    GetItemInfo = function(value) return names[itemID(value)], value, 1, 1, 1, "Trade Goods", "", 20, "", 1, 4, 7 end,
    GetItemIconByID = function() return 1 end,
}
bag[1] = { itemID = cloth, hyperlink = "item:2589", itemName = names[cloth], stackCount = 8,
    isLocked = false, isBound = false, hasNoValue = false }
C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return ready end,
    IsSellItemValid = function(loc, display) assert(display == false); return loc:IsValid() end,
    ReplicateItems = function() calls = calls + 1 end,
    GetNumReplicateItems = function() return #replicate end,
    GetReplicateItemInfo = function(index) return unpack(replicate[index+1], 1, 18) end,
    GetReplicateItemLink = noop,
    HasFullCommoditySearchResults = function() return full end,
    GetNumCommoditySearchResults = function() return #results end,
    GetCommoditySearchResultInfo = function(_, i) return results[i] end,
    HasFullItemSearchResults = function() return full end,
    GetNumItemSearchResults = function() return #results end,
    GetItemSearchResultInfo = function(_, i) return results[i] end,
    MakeItemKey = function(id, level, suffix)
        return { itemID = id, itemLevel = level, itemSuffix = suffix, battlePetSpeciesID = 0 }
    end,
}
local function lot(id, quantity, cost, owner)
    return { [3] = quantity, [10] = cost, [14] = owner or "Seller", [17] = id, [18] = true }
end
local function tiers(id, ...)
    results = { ... }
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", id)
end
local function tier(n, p, own)
    return { quantity = n, unitPrice = p, numOwnerItems = own or 0 }
end

local gearVisible
ns.GearFinder = {
    Refresh = noop, Show = function() gearVisible = true end, Hide = function() gearVisible = false end,
}
ns.ItemTips = { Initialize = noop, RefreshPrices = noop, RefreshTooltips = noop }
for _, name in ipairs({ "Inventory", "Backpack", "Bank", "MinimapButton", "LevelingWindow",
    "QuestPins", "QuestDots", "SpellAlerts" }) do ns[name] = { Initialize = noop } end
local settings, _, categories = dofile("tests/support/settings.lua")
StaticPopupDialogs = {}
ns.SpellAlerts.defaults = {}
local feedback
ERR_NOT_IN_COMBAT = "Combat"
UIErrorsFrame = { AddMessage = function(_, message) feedback = message end }
local addOns = arg[2] and arg[2]:gsub("\\", "/"):match("^(.*)/Blizzard_AuctionHouseUI/Shared/")
dofile("tests/support/settings-panel.lua")(addOns)
loadAddon(ns, "Core", "Locales", "VendorRejections", "AuctionScanner", "AuctionMarket", "AuctionRefresh",
    "AuctionQuotes", "AuctionSearch", "AuctionPrices", "AuctionHelper", "ShoppingList", "ShoppingTracker", "CraftingCosts",
    "CraftingPlan", "ShoppingFinder", "BagValuationData", "BagValuation", "Settings")
LitePlusDB = { auctionPrices = { vendorFinder = true, craftingCosts = false } }
fire("ADDON_LOADED", "LitePlus")
local list, prices, market, L = ns.ShoppingList, ns.AuctionPrices, ns.AuctionMarket, ns.L
assert(prices.GetShoppingList() and prices.GetBagValuation() and not settings.LitePlus_VendorFinder)
assert(LitePlusDB.auctionPrices.craftingCosts == false and LitePlusDB.auctionPrices.vendorFinder)
assert(prices.Money(61/7*7) == "61c" and prices.Money(0.2) == "<1c")

-- Adding a plan uses the active schematic, even with tooltip costs disabled.
local form, quantity = CreateFrame(), CreateFrame()
ProfessionsFrame = { CraftingPage = { SchematicForm = form, CreateMultipleInputBox = quantity,
    IsForbidden = methods.IsForbidden } }
ProfessionsRecipeSchematicFormMixin = { Event = { AllocationsModified = 1 } }
Enum.TradeskillRecipeType = { Item = 1 }
Enum.CraftingReagentType = { Basic = 1 }
Professions = { InLocalCraftingMode = function() return true end }
local schematic = { recipeID = recipe, recipeType = 1, outputItemID = bolt, quantityMin = 1, quantityMax = 1,
    reagentSlotSchematics = { { slotIndex = 1, reagentType = 1, required = true, variableQuantities = {},
        reagents = { { itemID = cloth } }, GetQuantityRequired = function() return 2 end } } }
ProfessionsUtil = { GetRecipeSchematic = function() return schematic end, IsReagentSlotRequired = function() return true end }
C_TradeSkillUI = {
    IsTradeSkillReady = function() return true end, IsDataSourceChanging = function() return false end,
    GetRecipeInfo = function() return { recipeID = recipe, learned = true, canCreateMultiple = true } end,
}
form.Init, form.GetRecipeInfo, form.GetCurrentRecipeLevel = noop, C_TradeSkillUI.GetRecipeInfo, noop
function form:GetTransaction()
    return { GetRecipeID = function() return recipe end, IsRecraft = function() return false end }
end
function quantity:GetValue() return 12 end
fire("ADDON_LOADED", "Blizzard_Professions")
click(find("SharedButtonSmallTemplate", L.CRAFT_PLAN_VIEW))
assert(LitePlusShoppingWindow:IsShown() and LitePlusShoppingWindow.empty:IsShown())
click(find("SharedButtonSmallTemplate", L.CRAFT_PLAN_ADD))
assert(LitePlusShoppingWindow.items.rows[1].cells[5].text == "16")
assert(list.GetReserved(cloth) == 24 and list.SetKeep(cloth, 4))
assert(list.GetReserved(cloth) == 28 and list.GetReserved(bolt) == 0)
assert(LitePlusShoppingWindow.items.rows[1].cells[5].text == "20" and calls == 0)
SlashCmdList.LITEPLUSSHOP()
assert(not LitePlusShoppingWindow:IsShown())
fire("TRADE_SKILL_CLOSE")
local home = categories[1]
local portable = home.children[1]:FindAction(L.CRAFT_PLAN_VIEW)
do
    local view = home:FindAction(L.CRAFT_PLAN_VIEW)
    ns.OpenSettings()
    assert(view.allowed() and portable.allowed() and SettingsPanel:IsShown())
    SettingsPanel.search = "/lpshop"
    combat = true
    view.click()
    assert(not view.allowed() and not portable.allowed() and feedback == ERR_NOT_IN_COMBAT and SettingsPanel:IsShown())
    combat = false
    SettingsPanel.pending = true
    ns.OpenSettings()
    view.click()
    assert(feedback == L.SETTINGS_PENDING and not LitePlusShoppingWindow:IsShown() and SettingsPanel:IsShown())
    assert(SettingsPanel.search == "/lpshop")
    SettingsPanel.pending, SettingsPanel.blocked = false, true
    ns.OpenSettings()
    assert(SettingsPanel.category == home:GetID() and SettingsPanel.search == "")
    view.click()
    assert(not LitePlusShoppingWindow:IsShown(), "keep the destination closed if Settings cannot close")
    SettingsPanel.blocked = false
    view.click()
    assert(not SettingsPanel:IsShown() and LitePlusShoppingWindow:IsShown())
    ns.OpenSettings()
    assert(SettingsPanel:IsShown() and not LitePlusShoppingWindow:IsShown(), "Settings closes special windows")
    portable.click()
    assert(not SettingsPanel:IsShown() and LitePlusShoppingWindow:IsShown() and calls == 0)
    SlashCmdList.LITEPLUSSHOP()
    -- The native auction frame ends its interaction when hidden by Settings.
    native:SetScript("OnHide", function() fire("AUCTION_HOUSE_CLOSED") end)
    native:Show()
    fire("AUCTION_HOUSE_SHOW")
    ns.OpenSettings()
    assert(SettingsPanel:IsShown() and not native:IsShown() and not LitePlusAuctionHelperTab:IsShown())
    SettingsPanel:Close(true)
    native:SetScript("OnHide", nil)
end
native:Show()
fire("AUCTION_HOUSE_SHOW")
click(LitePlusAuctionHelperTab)
assert(gearVisible and calls == 0)
local function tab(name) return find("AuctionHouseFrameTopTabTemplate", name) end
click(tab(L.SHOP_TITLE))
assert(not gearVisible and tab(L.SHOP_TITLE).selected)
click(tab(L.VALUATION_TITLE))
assert(tab(L.VALUATION_TITLE).selected and calls == 0)
ns.AuctionHelper.ToggleGear(true)
ns.AuctionHelper.ToggleGear(true)
assert(gearVisible and tab(L.FINDER_TITLE).selected)
ns.AuctionHelper.ToggleGear()
assert(not gearVisible and native.displayMode == AuctionHouseFrameDisplayMode.Buy)
click(LitePlusAuctionHelperTab)
click(tab(L.SHOP_TITLE))
assert(tab(L.SHOP_TITLE).selected and LitePlusShoppingFinder:IsShown() and calls == 0)
local function checkBusy(task)
    local before, deadline = calls, LitePlusDB.auctionPrices.nextScanAt
    assert(task.IsActive() and native:IsShown())
    feedback = nil
    ns.OpenSettings()
    assert(feedback == L.SETTINGS_AUCTION_BUSY and not SettingsPanel:IsShown() and native:IsShown())
    assert(task.IsActive() and calls == before and deadline == LitePlusDB.auctionPrices.nextScanAt)
end
local function scan(rows)
    replicate = rows
    click(LitePlusAuctionScanButton)
    checkBusy(ns.AuctionScanner)
    fire("REPLICATE_ITEM_LIST_UPDATE")
end
scan({ lot(cloth, 2, 100, "Crafter"), lot(cloth, 2, 200), lot(cloth, 15, 4500),
    lot(cloth, 11, 3300), lot(bolt, 12, 6000) })
local total, covered, subtotal, levels = market.Cost(cloth, 20, 150)
assert(not total and covered == 2 and subtotal == 200 and #levels == 2 and levels[2].count == 26)
assert(prices.GetPrice(cloth).price == 50 and market.Cost(cloth, 20) == 5600)
assert(LitePlusShoppingFinder.total:GetText() == L.SHOP_TOTAL:format("5600c"))
local rows, plans, cash = list.Summary(list.GetState(), list.ReadBags(), true)
assert(rows[cloth].need == 20 and cash == 5600)
assert(plans[1].materials == 6800 and plans[1].product == 6000 and plans[1].cash == cash)
click(LitePlusShoppingFinder.plans)
click(LitePlusShoppingFinder.recipe.switch)
assert(LitePlusShoppingFinder.total:GetText() == L.SHOP_TOTAL:format("6000c"))
assert(list.GetReserved(cloth) == 4 and list.GetReserved(bolt) == 12)
click(tab(L.VALUATION_TITLE))
local valuation = LitePlusBagValuation
assert(valuation:IsShown() and valuation.rows[1].item.surplus == 4 and valuation.rows[1].item.value == 200)
click(valuation.rows[1], "RightButton")
valuation.editor.input:SetText(6)
click(valuation.editor.save)
assert(list.GetKeep(cloth) == 6 and valuation.rows[1].item.surplus == 2)
assert(list.SetKeep(cloth, 4))
click(valuation.rows[1])
assert(native.query == names[cloth] and not valuation:IsShown())
click(LitePlusAuctionHelperTab)
assert(valuation:IsShown() and tab(L.VALUATION_TITLE).selected)
tiers(cloth, tier(2, 100, 2), tier(18, 300))
total, covered, subtotal = market.Cost(cloth, 20)
assert(not total and covered == 18 and subtotal == 5400)
assert(valuation.rows[1].item.value == 400)
tiers(cloth)
assert(select(2,market.Cost(cloth, 1)) == 0 and not valuation.rows[1].item.value)
assert(prices.GetPrice(cloth).price == 100, "empty result keeps the historical quote")
tiers(cloth, tier(2, 100, secret))
assert(not select(2,market.Cost(cloth, 1)), "unknown seller quantity cannot prove availability")
tiers(cloth, tier(2, 100))
fire("COMMODITY_PURCHASED", cloth, 1)
assert(not market.Cost(cloth, 1) and not market.GetCurrentPrice(cloth))
assert(calls == 1)

-- The full scan is still on cooldown. No requests until an explicit click.
do
    local shop, ah = LitePlusShoppingFinder, C_AuctionHouse
    local refresh = ns.AuctionRefresh
    local deadline, snapshot, last = LitePlusDB.auctionPrices.nextScanAt, prices.GetGearSnapshot(), market.GetLastScan()
    local queries, batches, browse = {}, {}, {}
    local cold, itemPages, commodityPages, browsePages, has = nil, 0, 0, 0, true
    local gear = 71001
    local variants = { "Helm of the Bear", "Helm of the Tiger" }
    names[gear] = "Helm"
    Enum.AuctionHouseSortOrder = { Price = 0, Buyout = 4 }
    function ah.GetItemKeyInfo(k)
        if k.itemID == cold then return end
        return { itemName = k.itemID == gear and variants[k.itemSuffix] or names[k.itemID],
            isCommodity = k.itemID == cloth, isEquipment = k.itemID == gear }
    end
    function ah.HasSearchResults() return has end
    function ah.SendSearchQuery(k, sorts, separate)
        assert(ready and not combat and separate and k.itemLevel == 0 and k.itemSuffix == 0)
        assert(sorts[1].sortOrder == (k.itemID == cloth and 0 or 4))
        assert(k.itemID ~= gear)
        queries[#queries + 1] = k.itemID
    end
    function ah.SendSellSearchQuery(k, sorts, separate)
        assert(k.itemID == gear and k.itemLevel == 0 and k.itemSuffix == 0 and separate)
        queries[#queries + 1] = gear
    end
    function ah.RequestMoreItemSearchResults(k)
        assert(ready and not full and k.itemID == bolt)
        itemPages = itemPages + 1
        return false
    end
    function ah.RequestMoreCommoditySearchResults(id)
        assert(ready and not full and id == cloth)
        commodityPages = commodityPages + 1
        results[2], full = tier(22, 30), true
        return true
    end
    function ah.SearchForItemKeys(keys, sorts)
        assert(ready and not combat and not next(sorts) and #keys <= 100)
        batches[#batches + 1] = keys
    end
    function ah.SendBrowseQuery() end
    function ah.GetBrowseResults() return browse end
    function ah.HasFullBrowseResults() return full end
    function ah.RequestMoreBrowseResults() browsePages = browsePages + 1 end
    local function summary(k, price)
        return { itemKey = k, minPrice = price, totalQuantity = 30 }
    end
    local function listing(k, count, price, owner)
        return { itemKey = k, buyoutAmount = price, quantity = count, containsOwnerItem = owner,
            containsAccountItem = owner, totalNumberOfOwners = 1 }
    end
    local function start(button)
        click(button)
        clock.advance(1)
        assert(refresh.IsActive())
    end
    click(tab(L.SHOP_TITLE))
    click(shop.items)
    assert(#queries == 0 and #batches == 0 and shop.refresh:GetText() == L.SHOP_REFRESH)
    ready, cold = false, bolt
    start(shop.refresh)
    checkBusy(refresh)
    ready = true
    fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    fire("ITEM_KEY_ITEM_INFO_RECEIVED", cloth)
    assert(#queries == 0)
    cold = nil
    fire("ITEM_KEY_ITEM_INFO_RECEIVED", bolt)
    clock.advance(0.1)
    assert(#queries == 1 and queries[1] == bolt and shop.refresh:GetText() == L.REFRESH_PROGRESS:format(0, 1))
    local boltKey = ah.MakeItemKey(bolt, 0, 0)
    full, ready = false, false
    results = { listing(boltKey, 2, 90, false) }
    fire("ITEM_SEARCH_RESULTS_UPDATED", boltKey)
    clock.advance(1)
    assert(itemPages == 0 and market.Cost(bolt, 12) == 6000)
    ready = true
    fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    assert(itemPages == 1)
    results[2], results[3], full = listing(boltKey, 4, 95, true), listing(boltKey, 10, 100, false), true
    fire("ITEM_SEARCH_RESULTS_ADDED", ah.MakeItemKey(bolt, 0, 0))
    assert(not refresh.IsActive() and market.Cost(bolt, 12) == 1180 and shop.total:GetText() == L.SHOP_TOTAL:format("1180c"))
    assert(shop.hint:GetText() == L.REFRESH_DONE:format(1))
    click(shop.plans)
    -- An older passive search can still be waiting for its last page when
    -- the user requests a new quote for the same material.
    full = false
    tiers(cloth, tier(100, 999))
    start(shop.refresh)
    assert(queries[2] == cloth and #queries == 2, "price the alternative materials even with zero shortfall")
    full = true
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(refresh.IsActive() and not market.Cost(cloth, 1) and shop.refresh:GetText() == L.REFRESH_PROGRESS:format(0, 2))
    full = false
    tiers(cloth, tier(5, 10, 3))
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    clock.advance(0.65)
    assert(commodityPages == 1 and market.Cost(cloth, 24) == 680 and #queries == 2)
    assert(shop.refresh:GetText() == L.REFRESH_PROGRESS:format(1, 2))
    clock.advance(1)
    assert(queries[3] == bolt)
    has = false
    fire("ITEM_SEARCH_RESULTS_UPDATED", boltKey)
    has = true
    assert(not refresh.IsActive() and market.Cost(bolt, 12) == 1180 and shop.hint:GetText() == L.REFRESH_PARTIAL)
    start(shop.refresh)
    tiers(cloth, tier(40, 14))
    local before = #queries
    click(shop.refresh)
    clock.advance(2)
    assert(not refresh.IsActive() and #queries == before and market.Cost(cloth, 24) == 336)
    start(shop.refresh)
    clock.advance(16)
    assert(not refresh.IsActive() and shop.hint:GetText() == L.REFRESH_TIMEOUT and market.Cost(cloth, 24) == 336)
    start(shop.refresh)
    local n = #queries
    click(tab(L.VALUATION_TITLE))
    clock.advance(2)
    assert(not refresh.IsActive() and #queries == n and #batches == 0)
    print("PASS: manual shortages and plan comparison, throttle, key loading, complete pages, stop and timeout")

    local instant, nameOf, infoOf = C_Item.GetItemInfoInstant, C_Item.GetItemNameByID, C_Item.GetItemInfo
    function C_Item.GetItemInfoInstant(value)
        if itemID(value) == gear then return gear, "Armor", "", "", 1, Enum.ItemClass.Armor end
        return instant(value)
    end
    function C_Item.GetItemNameByID(value)
        if type(value) == "string" and itemID(value) == gear then return variants[tonumber(value:match(":(%d+)$"))] end
        return nameOf(value)
    end
    function C_Item.GetItemInfo(value)
        if itemID(value) == gear then return C_Item.GetItemNameByID(value), value, 2, 3, 1, "Armor", "", 1, "", 1, 3, 4 end
        return infoOf(value)
    end
    function ah.GetItemKeyFromItem(loc)
        local data = bag[loc.slotIndex]
        return ah.MakeItemKey(data.itemID, 3, data.suffix)
    end
    local function stack(id, count, suffix)
        return { itemID = id, hyperlink = "item:" .. id .. ":" .. (suffix or 0),
            itemName = suffix and variants[suffix] or names[id], stackCount = count, suffix = suffix,
            isLocked = false, isBound = false, hasNoValue = false }
    end
    bag[2], bag[3], bag[4], bag[5] = stack(cloth, 2), stack(bolt, 12), stack(gear, 1, 1), stack(gear, 1, 2)
    bag[6], bag[7] = stack(70001, 1), stack(70002, 1)
    bag[6].isLocked, bag[7].isBound = true, true
    fire("BAG_UPDATE_DELAYED"); clock.advance(0.1)
    valuation.priced:SetChecked(true)
    click(valuation.priced)
    assert(#batches == 0 and valuation.refresh:GetText() == L.VALUATION_REFRESH)
    start(valuation.refresh)
    checkBusy(refresh)
    local keys = batches[1]
    assert(#keys == 3 and keys[1].itemID == cloth and keys[2].itemSuffix == 1 and keys[3].itemSuffix == 2,
        "merge cloth, omit reserved bolts and ineligible stacks, query both filtered variants")
    full, browse = false, { summary(keys[1], 25) }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    clock.advance(1)
    assert(browsePages == 1 and market.GetCurrentPrice(cloth).price == 14)
    full, browse[2], browse[3] = true, summary(keys[2], 150), summary(keys[3], 400)
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { browse[2], browse[3] })
    assert(not refresh.IsActive() and market.GetCurrentPrice(cloth).price == 25 and market.Cost(cloth, 24) == 336)
    assert(market.GetCurrentPrice(gear, variants[1]).price == 150 and market.GetCurrentPrice(gear, variants[2]).price == 400)
    assert(valuation.total:GetText() == L.VALUATION_TOTAL:format("700c"))
    assert(valuation.proceeds:GetText() == L.VALUATION_NET:format(5) .. "  666c")
    prices.SetNeutralCut(true)
    assert(valuation.total:GetText() == L.VALUATION_TOTAL:format("700c"))
    assert(valuation.proceeds:GetText() == L.VALUATION_NET:format(15) .. "  596c")
    prices.SetNeutralCut(false)
    assert(valuation.proceeds:GetText() == L.VALUATION_NET:format(5) .. "  666c" and #batches == 1)
    local previous = prices.GetPrice(cloth)
    start(valuation.refresh)
    browse = { summary(keys[1], secret), summary(keys[2], 160), summary(keys[3], 401) }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(not refresh.IsActive() and valuation.hint:GetText() == L.REFRESH_PARTIAL)
    assert(market.GetCurrentPrice(cloth) == previous and market.GetCurrentPrice(gear, variants[1]).price == 160)
    start(valuation.refresh)
    fire("AUCTION_HOUSE_BROWSE_FAILURE")
    assert(not refresh.IsActive() and market.GetCurrentPrice(cloth) == previous and valuation.hint:GetText() == L.REFRESH_FAILED)
    start(valuation.refresh)
    ah.SendBrowseQuery({})
    browse = {}
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(not refresh.IsActive() and market.GetCurrentPrice(cloth) == previous, "a different empty browse cannot retire surplus")
    start(valuation.refresh)
    browse = { summary(keys[3], 410) }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(not market.GetCurrentPrice(gear, variants[1]) and market.GetCurrentPrice(gear, variants[2]).price == 410)
    assert(not market.GetCurrentPrice(cloth) and prices.GetPrice(cloth) == previous and market.Cost(cloth, 24) == 336)
    assert(valuation.total:GetText() == L.VALUATION_TOTAL:format("410c"))
    assert(valuation.proceeds:GetText() == L.VALUATION_NET:format(5) .. "  390c")
    valuation.priced:SetChecked(false)
    for i = 2, 7 do bag[i] = nil end
    fire("BAG_UPDATE_DELAYED"); clock.advance(0.1)
    assert(list.SetKeep(gear, 2))
    click(tab(L.SHOP_TITLE)); click(shop.items)
    start(shop.refresh)
    assert(queries[#queries] == bolt)
    results = {}
    fire("ITEM_SEARCH_RESULTS_UPDATED", boltKey)
    assert(select(2, market.Cost(bolt, 1)) == 0)
    clock.advance(1)
    assert(queries[#queries] == gear)
    results = { listing(keys[2], 1, 55, false), listing(keys[3], 1, 65, false) }
    fire("ITEM_SEARCH_RESULTS_UPDATED", ah.MakeItemKey(gear, 0, 0))
    assert(market.Cost(gear, 2) == 120 and not refresh.IsActive())
    assert(list.SetKeep(gear, 0))

    -- With two missing cloth, twelve bolts and eighteen singles, the last
    -- reply affects the total even while the first page is still visible.
    do
        local read, reads = list.ReadBags, 0
        list.ReadBags = function() reads = reads + 1; return read() end
        for id = 90001, 90018 do
            names[id] = "Item " .. id
            assert(list.SetKeep(id, 1))
        end
        fire("BAG_CONTAINER_UPDATE", 0)
        fire("BAG_UPDATE_DELAYED")
        bag[1].stackCount = 2
        local before = #queries
        click(shop.refresh)
        assert(shop.rows[1].cells[5].text == "2", "manual refresh must read current stock immediately")
        clock.advance(1)
        click(shop.rows[1].edit)
        shop.edit.keep:SetText("17")
        local cost, costCalls = market.Cost, 0
        market.Cost = function(...) costCalls = costCalls + 1; return cost(...) end
        for i = 1, 20 do
            local id = queries[before + i]
            assert(id == (i == 1 and cloth or i == 2 and bolt or 90000 + i - 2))
            if id == cloth then
                tiers(id, tier(2, i))
            else
                local key = ah.MakeItemKey(id, 0, 0)
                results = { listing(key, 12, i, false) }
                fire("ITEM_SEARCH_RESULTS_UPDATED", key)
            end
            if shop.rows[i] then assert(shop.rows[i].cells[6].text == i .. "c") end
            if i < 20 then assert(shop.total.text == L.SHOP_TOTAL:format(L.AUCTION_UNKNOWN)) end
            clock.advance(0.65)
        end
        market.Cost = cost
        assert(#queries == before + 20 and not refresh.IsActive() and shop.hint.text == L.REFRESH_DONE:format(20))
        assert(shop.total.text == L.SHOP_TOTAL:format("233c") and shop.edit.keep.text == "17")
        assert(costCalls == 20, "20 detail replies made " .. costCalls .. " local pricing calls")
        click(shop.next); click(shop.next)
        assert(shop.rows[4].cells[7].text == "20c")
        for id = 90001, 90018 do assert(list.SetKeep(id, 0)) end
        bag[1].stackCount = 8
        fire("BAG_UPDATE_DELAYED")
        click(tab(L.VALUATION_TITLE))
        clock.advance(0)
        list.ReadBags = read
        assert(reads == 1, "a click or tab switch must not leave an extra shopping bag read")
        print("PASS: 20 manual replies, 20 local pricing calls, one bag read and a three-page total")
    end
    local oldSize = C_Container.GetContainerNumSlots
    C_Container.GetContainerNumSlots = function(id) return id == 0 and 101 or 0 end
    for i = 2, 101 do
        names[80000 + i] = "Item" .. i
        bag[i] = stack(80000 + i, 1)
    end
    fire("BAG_UPDATE_DELAYED"); clock.advance(0.1)
    start(valuation.refresh)
    local batchCount = #batches
    assert(#batches[batchCount] == 100)
    browse = {}
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    clock.advance(1)
    assert(#batches == batchCount + 1 and #batches[#batches] == 1 and batches[#batches][1].itemID == 80101)
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(not refresh.IsActive())
    start(valuation.refresh)
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    combat = true; fire("PLAYER_REGEN_DISABLED"); clock.advance(2)
    combat = false; fire("PLAYER_REGEN_ENABLED")
    assert(not refresh.IsActive() and #batches == batchCount + 2)
    C_Container.GetContainerNumSlots = oldSize
    for i = 2, 101 do bag[i] = nil end
    fire("BAG_UPDATE_DELAYED"); clock.advance(0.1)
    prices.SetShowScanButton(false)
    start(valuation.refresh)
    assert(not LitePlusAuctionScanButton:IsShown())
    click(valuation.rows[1])
    assert(not refresh.IsActive() and native.query == names[cloth])
    click(LitePlusAuctionHelperTab)
    start(valuation.refresh)
    fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    assert(not refresh.IsActive() and valuation.hint:GetText() == L.REFRESH_FAILED)
    start(valuation.refresh)
    fire("AUCTION_HOUSE_CLOSED")
    native:Hide()
    assert(not refresh.IsActive())
    clock.advance(16)
    native:Show()
    fire("AUCTION_HOUSE_SHOW")
    click(LitePlusAuctionHelperTab)
    prices.SetShowScanButton(true)
    assert(calls == 1 and market.GetLastScan() == last and prices.GetGearSnapshot() == snapshot
        and LitePlusDB.auctionPrices.nextScanAt == deadline and time() < deadline)
    print("PASS: manual surplus batches, suffix scope, no stock vs failure, combat, cooldown and Gear Finder isolation")
end

-- A later detail search wins over an earlier full scan, even within one second.
clock.advance(901)
click(LitePlusAuctionScanButton)
tiers(cloth, tier(20, 250))
replicate = { lot(cloth, 30, 1200) }
fire("REPLICATE_ITEM_LIST_UPDATE")
assert(market.Cost(cloth, 20) == 5000 and market.GetCurrentPrice(cloth).price == 250)
assert(select(2, market.Cost(bolt, 1)) == 0 and not market.GetCurrentPrice(bolt))

-- Do not publish half a scan to an item that was added while scanning.
local herb = 765
names[herb] = "Herb"
clock.advance(901)
click(LitePlusAuctionScanButton)
assert(list.SetKeep(herb, 2))
replicate = { lot(herb, 3, 90), lot(cloth, 10, 100), lot(cloth, secret, 100) }
fire("REPLICATE_ITEM_LIST_UPDATE")
clock.advance(3)
assert(not select(2, market.Cost(herb, 1)) and market.GetCurrentPrice(herb).price == 30)
assert(not select(2, market.Cost(cloth, 1)) and not market.GetCurrentPrice(cloth))
assert(not valuation.rows[1].item.value and prices.GetPrice(cloth).price == 250)
-- A multipart commodity lookup started before a new scan cannot replace it.
full = false
tiers(herb, tier(1, 12))
clock.advance(901)
scan({ lot(herb, 7, 61), lot(cloth, 1, 200) })
full = true
fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
assert(market.Cost(herb, 7) == 61)
local key = C_AuctionHouse.MakeItemKey(bolt, 0, 0)
local function item(price, own, account, quantity)
    return { itemKey = key, buyoutAmount = price, quantity = quantity or 1, containsOwnerItem = own, containsAccountItem = account }
end
-- A Forever item search can group several listings at one unit buyout.
bag[2] = { itemID = bolt, hyperlink = "item:2996", itemName = names[bolt], stackCount = 15,
    isLocked = false, isBound = false, hasNoValue = false }
fire("BAG_UPDATE_DELAYED"); clock.advance(0.1)
results = { item(9999, false, false, 3) }
fire("ITEM_SEARCH_RESULTS_UPDATED", key)
assert(prices.GetPrice(bolt).price == 9999 and market.GetCurrentPrice(bolt).price == 9999)
assert(valuation.rows[1].item.id == bolt and valuation.rows[1].item.surplus == 3 and valuation.rows[1].item.value == 29997)
total, covered, subtotal, levels = market.Cost(bolt, 3)
assert(total == 29997 and covered == 3 and subtotal == total and #levels == 1 and levels[1].count == 3)
full = false
results = { item(9999, false, false, 3) }
fire("ITEM_SEARCH_RESULTS_UPDATED", key)
assert(market.Cost(bolt, 3) == 29997)
full = true
results[2] = item(12000, false, false, 2)
fire("ITEM_SEARCH_RESULTS_ADDED", C_AuctionHouse.MakeItemKey(bolt, 0, 0))
total, covered, subtotal, levels = market.Cost(bolt, 6)
assert(not total and covered == 5 and subtotal == 53997 and #levels == 2 and levels[2].count == 2,
    "each page contributes its full quantity at the displayed unit price")
assert(prices.GetPrice(bolt).price == 9999 and market.Cost(bolt, 5) == 53997)
for _, mixed in ipairs({ item(4, true, true, 3), item(6, false, true, 4), item(9000, secret, false, 3) }) do
    results = { mixed, item(9999, false, false, 3) }
    fire("ITEM_SEARCH_RESULTS_UPDATED", key)
    assert(not select(2, market.Cost(bolt, 1)), "unknown owner shares cannot prove a more expensive tier")
    assert(market.GetCurrentPrice(bolt).price == mixed.buyoutAmount and prices.GetPrice(bolt).price == mixed.buyoutAmount)
end
local owned = item(5, true, true, 3)
owned.totalNumberOfOwners = 1
results = { owned, item(9999, false, false, 3) }
fire("ITEM_SEARCH_RESULTS_UPDATED", key)
assert(market.Cost(bolt, 3) == 29997 and select(2, market.Cost(bolt, 4)) == 3)
owned.totalNumberOfOwners = 2
fire("ITEM_SEARCH_RESULTS_UPDATED", key)
assert(not select(2, market.Cost(bolt, 1)) and market.GetCurrentPrice(bolt).price == 5)
-- A full result set does not prove a minimum if a cheaper row is unreadable.
-- Only missing owner counts leave a reliable unit price with unknown depth.
for _, bad in ipairs({ tier(5, secret), tier(secret, 12) }) do
    tiers(cloth, tier(9, 100))
    local old = prices.GetPrice(cloth)
    assert(old.price == 100 and market.GetCurrentPrice(cloth) == old and market.Cost(cloth, 1) == 100)
    tiers(cloth, bad, tier(30, 900))
    assert(prices.GetPrice(cloth) == old and not market.GetCurrentPrice(cloth) and not select(2, market.Cost(cloth, 1)))
    tiers(cloth, tier(30, 900), bad)
    assert(prices.GetPrice(cloth) == old and not market.GetCurrentPrice(cloth) and not select(2, market.Cost(cloth, 1)))
end
tiers(cloth, tier(15, 110, secret))
assert(prices.GetPrice(cloth).price == 110 and market.GetCurrentPrice(cloth).price == 110 and not select(2, market.Cost(cloth, 1)))
full = false
tiers(cloth, tier(9, secret))
full = true
tiers(cloth, tier(12, 120))
assert(market.Cost(cloth, 3) == 360 and market.GetCurrentPrice(cloth).price == 120)
for _, bad in ipairs({ item(secret, false, false), item(2, false, false, secret) }) do
    results = { item(10, false, false), item(1500, false, false), item(nil, false, false, secret) }
    fire("ITEM_SEARCH_RESULTS_UPDATED", key)
    local old = prices.GetPrice(bolt)
    assert(old.price == 10 and market.GetCurrentPrice(bolt) == old and market.Cost(bolt, 1) == 10)
    results = { bad, item(1500, false, false) }
    fire("ITEM_SEARCH_RESULTS_UPDATED", key)
    assert(prices.GetPrice(bolt) == old and not market.GetCurrentPrice(bolt) and not select(2, market.Cost(bolt, 1)))
    results = { item(1500, false, false), bad }
    fire("ITEM_SEARCH_RESULTS_UPDATED", key)
    assert(prices.GetPrice(bolt) == old and not market.GetCurrentPrice(bolt) and not select(2, market.Cost(bolt, 1)))
end
do
    local sizes = C_AuctionHouse.GetNumItemSearchResults
    local counts = C_AuctionHouse.GetNumCommoditySearchResults
    C_AuctionHouse.GetNumItemSearchResults = function() return secret end
    C_AuctionHouse.GetNumCommoditySearchResults = C_AuctionHouse.GetNumItemSearchResults
    full = secret
    fire("ITEM_SEARCH_RESULTS_UPDATED", key)
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", cloth)
    assert(market.Cost(cloth, 3) == 360)
    full = true
    fire("ITEM_SEARCH_RESULTS_ADDED", key)
    fire("COMMODITY_SEARCH_RESULTS_ADDED", cloth)
    assert(not select(2, market.Cost(cloth, 1)) and not select(2, market.Cost(bolt, 1)))
    assert(not market.GetCurrentPrice(cloth) and prices.GetPrice(cloth).price == 120)
    assert(not market.GetCurrentPrice(bolt) and prices.GetPrice(bolt).price == 10)
    C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.GetNumCommoditySearchResults = sizes, counts
end
print("PASS: grouped non-commodity buyouts, mixed sellers, partial price fields and bid-only items")
bag[2] = nil
fire("BAG_UPDATE_DELAYED"); clock.advance(0.1)
results = { item(5, true, true), item(10, false, true), item(48, false, false), item(nil, false, false) }
fire("ITEM_SEARCH_RESULTS_UPDATED", key)
assert(market.Cost(bolt, 1) == 48 and select(2, market.Cost(bolt, 2)) == 1)
assert(prices.GetPrice(bolt).price == 5)
fire("ITEM_PURCHASED", bolt)
assert(not market.Cost(bolt, 1) and not market.GetCurrentPrice(bolt))
-- A fresh itemKey table on page two still belongs to the old query.
full = false
results = { item(1, false, false) }
fire("ITEM_SEARCH_RESULTS_UPDATED", key)
clock.advance(901)
scan({ lot(bolt, 1, 500), lot(herb, 7, 61) })
full = true
fire("ITEM_SEARCH_RESULTS_ADDED", C_AuctionHouse.MakeItemKey(bolt, 0, 0))
assert(market.Cost(bolt, 1) == 500 and prices.GetPrice(bolt).price == 500)
local stamp = market.GetLastScan()
clock.advance(901)
scan({})
assert(market.Cost(bolt, 1) == 500 and market.GetLastScan() == stamp, "a failed scan cannot prove no stock")

-- A completed purchase can be reported after the player closes the
-- auction house. Retire only the affected stock without touching hidden UI.
do
    tiers(cloth, tier(20, 280))
    local oldCloth, oldBolt, requests = prices.GetPrice(cloth), prices.GetPrice(bolt), calls
    assert(market.Cost(cloth, 20) == 5600 and market.Cost(bolt, 1) == 500)
    fire("AUCTION_HOUSE_CLOSED")
    native:Hide()
    local page, tips = ns.AuctionHelper.RefreshPage, ns.ItemTips.RefreshPrices
    local function hidden() error("purchase while closed must not refresh the UI") end
    ns.AuctionHelper.RefreshPage, ns.ItemTips.RefreshPrices = hidden, hidden
    fire("ITEM_PURCHASED", secret)
    fire("COMMODITY_PURCHASED", 0, 1)
    assert(market.Cost(cloth, 20) == 5600 and market.Cost(bolt, 1) == 500)
    fire("COMMODITY_PURCHASED", cloth, 1)
    assert(not select(2, market.Cost(cloth, 1)) and not market.GetCurrentPrice(cloth))
    assert(market.Cost(bolt, 1) == 500 and market.GetCurrentPrice(bolt) == oldBolt)
    fire("ITEM_PURCHASED", bolt)
    ns.AuctionHelper.RefreshPage, ns.ItemTips.RefreshPrices = page, tips
    native:Show()
    fire("AUCTION_HOUSE_SHOW")
    click(LitePlusAuctionHelperTab)
    assert(not select(2, market.Cost(cloth, 1)) and not select(2, market.Cost(bolt, 1)))
    assert(not market.GetCurrentPrice(cloth) and not market.GetCurrentPrice(bolt) and not valuation.rows[1].item.value)
    assert(prices.GetPrice(cloth) == oldCloth and prices.GetPrice(bolt) == oldBolt)
    assert(calls == requests and market.Cost(herb, 7) == 61)
    print("PASS: late commodity and item purchase events after close, retained history and unrelated depth")
end

-- Optionally compare both aggregation modes with the pinned client code.
-- Only these two functions are independent of the live UI and its atlases.
if arg[2] then
    local file = assert(io.open(arg[2], "r"))
    local source = file:read("*a")
    file:close()
    local start = assert(source:find("function AuctionHouseUtil.AggregateSearchResultsByQuantity", 1, true))
    local finish = assert(source:find("function AuctionHouseUtil.GetTimeLeftBandText", start, true))
    AuctionHouseUtil = {}
    assert(loadstring(source:sub(start, finish - 1), "@AuctionHouseUtil"))()
    math.randomseed(123456)
    for i = 1, 100 do
        results = {}
        local price = 0
        for j = 1, math.random(0, 35) do
            local quantity = math.random(1, 25)
            price = math.max(1, price + math.random(0, 20))
            results[j] = tier(quantity, price, math.random(0, quantity))
        end
        fire("COMMODITY_SEARCH_RESULTS_UPDATED", cloth)
        for n = 1, 300, 3 do
            local count, cost = AuctionHouseUtil.AggregateSearchResultsByQuantity(cloth, n)
            total, covered, subtotal = market.Cost(cloth, n)
            assert(count == covered and cost == subtotal and total == (count == n and cost or nil))
            count, cost = AuctionHouseUtil.AggregateCommoditySearchResultsByMaxPrice(cloth, n)
            total, covered, subtotal = market.Cost(cloth, 10000, n)
            assert(not total and count == covered and cost == subtotal)
        end
    end
    print("PASS: 20,000 native comparisons across 100 commodity markets")
end

-- A cancelled scan should not disclose staged quantities or erase good ones.
clock.advance(901)
do
    local before = calls
    click(valuation.refresh)
    assert(ns.AuctionRefresh.IsActive() and not LitePlusAuctionScanButton:IsEnabled())
    prices.StartScan()
    assert(calls == before and not ns.AuctionScanner.IsActive())
    prices.SetBagValuation(false)
    assert(not ns.AuctionRefresh.IsActive() and LitePlusAuctionScanButton:IsEnabled())
    prices.SetBagValuation(true)
    click(tab(L.VALUATION_TITLE))
end
click(LitePlusAuctionScanButton)
assert(not valuation.refresh:IsEnabled())
replicate = {}
for i = 1, 1001 do replicate[i] = lot(herb, 2, 4) end
fire("REPLICATE_ITEM_LIST_UPDATE")
assert(ns.AuctionScanner.IsActive() and market.Cost(herb, 7) == 61)
fire("AUCTION_HOUSE_CLOSED")
native:Hide()
native:Show()
fire("AUCTION_HOUSE_SHOW")
click(LitePlusAuctionHelperTab)
assert(market.Cost(herb, 7) == 61 and not ns.AuctionScanner.IsActive())
faction = "Horde"
fire("PLAYER_ENTERING_WORLD")
fire("AUCTION_HOUSE_SHOW")
click(LitePlusAuctionHelperTab)
assert(not market.Cost(herb, 1) and not market.GetCurrentPrice(herb) and not prices.GetPrice(herb))
combat = true; fire("PLAYER_REGEN_DISABLED")
assert(not valuation:IsShown() and not next(valuation.events))
combat = false; fire("PLAYER_REGEN_ENABLED")
assert(valuation:IsShown())
prices.SetBagValuation(false)
assert(not valuation:IsShown() and gearVisible)
assert(not tab(L.VALUATION_TITLE):IsShown())
prices.SetGearFinder(false)
assert(tab(L.SHOP_TITLE).selected)
local function checkShoppingClosed()
    assert(not LitePlusShoppingFinder:IsShown() and not next(LitePlusShoppingFinder.events))
    for _, timer in ipairs(clock.pending) do
        assert(timer.cancelled or timer.at > clock.now, "a pending bag update survived closing Shopping List")
    end
end
fire("BAG_CONTAINER_UPDATE", 0)
combat = true; fire("PLAYER_REGEN_DISABLED")
checkShoppingClosed()
combat = false; fire("PLAYER_REGEN_ENABLED")
ready = false
click(LitePlusShoppingFinder.refresh)
assert(ns.AuctionRefresh.IsActive())
fire("BAG_UPDATE_DELAYED")
prices.SetShoppingList(false)
checkShoppingClosed()
assert(not portable.allowed() and not home:FindAction(L.CRAFT_PLAN_VIEW).allowed())
ready = true
fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
assert(not ns.AuctionRefresh.IsActive())
assert(not market.Cost(cloth, 1) and list.GetReserved(cloth) == 4)
prices.SetShowScanButton(false)
assert(not LitePlusAuctionHelperTab:IsShown() and native.displayMode == AuctionHouseFrameDisplayMode.Buy)
prices.SetShoppingList(true)
assert(portable.allowed() and home:FindAction(L.CRAFT_PLAN_VIEW).allowed())
click(LitePlusAuctionHelperTab)
assert(tab(L.SHOP_TITLE).selected and not LitePlusAuctionScanButton:IsShown())
click(LitePlusShoppingFinder.refresh)
assert(ns.AuctionRefresh.IsActive())
fire("BAG_UPDATE_DELAYED")
prices.SetEnabled(false)
checkShoppingClosed()
assert(not portable.allowed() and portable.tooltip() == L.PRICES_REQUIRED)
assert(settings.LitePlus_ShoppingList.get() and not settings.LitePlus_ShoppingList.row.allowed())
assert(not ns.AuctionRefresh.IsActive())
assert(not market.GetCurrentPrice(cloth) and not LitePlusAuctionHelperTab:IsShown())
assert(LitePlusDB.auctionPrices.vendorFinder and list.GetReserved(bolt) == 12)
prices.SetEnabled(true)
assert(portable.allowed() and settings.LitePlus_ShoppingList.row.allowed())
assert(not home:FindAction(L.OPEN_FINDER).allowed(), "restore only the features that were enabled")
prices.SetEnabled(false)
prices.SetShoppingList(false)
prices.Initialize(LitePlusDB)
assert(not prices.GetShoppingList() and not prices.GetBagValuation() and not prices.IsEnabled())
assert(list.GetReserved(bolt) == 12 and not market.Cost(bolt, 1))
ns.OpenSettings()
assert(SettingsPanel:IsShown() and not native:IsShown(), "a completed or stopped job must not block Settings")
print("PASS: " .. locale .. " profession to shopping, actual tiers, reserves, valuation, handoff, combat and settings")
