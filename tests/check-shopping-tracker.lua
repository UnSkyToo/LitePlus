-- Optionally pass a Forever Mainline/MerchantFrame.lua after the locale.
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")
local methods, fire = mock.methods, mock.fire
local locale, native = arg[1] or "zhCN", arg[2]
local combat, guid, scans, reads = false, "Tailor", 0, 0
local bag, stock, names, loads = {}, {}, {}, {}
local thread, bolts, robe = 2321, 2997, 10000
names[thread], names[bolts], names[robe] = "Thread", "Bolts", "Robe"
function GetLocale() return locale end
function GetCurrentRegion() return 1 end
function GetRealmName() return "Test" end
function RegionalUniqueNamesEnabled() return false end
function UnitFactionGroup() return "Alliance" end
function UnitGUID() return guid end
function InCombatLockdown() return combat end
function time() return 5000 end
function GetMoneyString(value)
    assert(value >= 0 and value % 1 == 0)
    return value .. "c"
end
local function prohibited() error("unexpected purchase, auction request or price lookup") end
BuyMerchantItem, PickupMerchantItem = prohibited, prohibited
C_AuctionHouse = { ReplicateItems = prohibited, SendSearchQuery = prohibited }
C_Container = {
    GetContainerNumSlots = function(id)
        assert(not combat and id == 0)
        scans = scans + 1
        return 4
    end,
    GetContainerItemInfo = function(_, slot) return bag[slot] end,
    HasContainerItem = function(_, slot) return bag[slot] ~= nil end,
}
C_Item = {
    GetItemIconByID = function(id) return id end,
    GetItemNameByID = function(id) return names[id] end,
    RequestLoadItemDataByID = function(id) loads[id] = (loads[id] or 0) + 1 end,
}
function methods:IsForbidden() return self.forbidden or false end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:SetID(id) self.id = id end
function methods:GetID() return self.id end
function methods:click() assert(self.enabled ~= false); self.scripts.OnClick(self) end
UIParent, UISpecialFrames, SlashCmdList = CreateFrame("Frame"), {}, {}
GameTooltip = CreateFrame("GameTooltip")
function GameTooltip:SetOwner(row) self.owner = row end
function GameTooltip:IsOwned(row) return self.owner == row end
function GameTooltip:SetItemByID(id) self.item = id end
function GameTooltip:Hide() self.owner = nil end

local ns = { GearFinder = { Refresh = noop }, ItemTips = { RefreshPrices = noop } }
loadAddon(ns, "Core", "Locales", "AuctionScanner", "AuctionMarket", "AuctionRefresh", "AuctionQuotes",
    "AuctionSearch", "AuctionPrices", "AuctionHelper", "ShoppingList", "ShoppingTracker", "CraftingCosts")
ns.CarriedBagIDs = { 0 }
local list, prices, L = ns.ShoppingList, ns.AuctionPrices, ns.L
local saved = { auctionPrices = { craftingCosts = false } }
list.Initialize(saved)
prices.Initialize(saved)
prices.GetPrice, ns.AuctionMarket.Cost = prohibited, prohibited
local toggle = SlashCmdList.LITEPLUSSHOP
assert(SLASH_LITEPLUSSHOP1 == "/lpshop" and not LitePlusShoppingWindow)
toggle()
local window = assert(LitePlusShoppingWindow)
assert(window.empty:IsShown() and window.empty.text == L.SHOP_TRACKER_EMPTY and scans == 0)
assert(not window.pendingHint:IsShown())
assert(window.missing:GetChecked() and UISpecialFrames[1] == "LitePlusShoppingWindow")
ns.ShoppingTracker.Open()
assert(window:IsShown() and window.raised and #UISpecialFrames == 1 and scans == 0)
window.scripts.OnDragStart(window)
assert(window.moving)
window.scripts.OnDragStop(window)
assert(not window.moving)
local plan = { recipeID = 77, id = robe, name = names[robe], low = 1, high = 1, crafts = 1,
    materials = { { id = bolts, quantity = 3 }, { id = thread, quantity = 1 } } }
assert(list.AddPlan(plan))
local first = window.items.rows[1]
assert(first.id == thread and first.cells[5].text == "1" and window.items.rows[2].cells[5].text == "3")
assert(window.plans:IsShown() and window.plans.rows[1].cells[2].text == L.SHOP_MAKE)
assert(list.UpdatePlan(list.GetState().plans[1], 2, true))
assert(first.id == robe and first.cells[5].text == "2" and not window.items.rows[2]:IsShown())
assert(window.plans.rows[1].cells[2].text == L.SHOP_BUY and window.plans.rows[1].cells[4].text == "2")
assert(list.UpdatePlan(list.GetState().plans[1], 1, false))
assert(list.SetItem(thread, 1, 2, 2))
bag[1] = { itemID = thread, stackCount = 1 }
fire("BAG_UPDATE_DELAYED")
clock.advance()
assert(first.cells[2].text == "4" and first.cells[3].text == "1" and first.cells[4].text == "2"
    and first.cells[5].text == "1", "shared stock and pending count must each be deducted once")
first.scripts.OnEnter(first)
assert(GameTooltip.item == thread)
toggle()
assert(not window:IsShown())
local before = scans
fire("BAG_UPDATE_DELAYED")
clock.advance()
assert(scans == before)
print("PASS: " .. locale .. " portable list, plans, bag and pending deductions")

-- Load the merchant UI after the addon. Keep native page, item ID and tab
-- handling when a checkout is available, mocking only unrelated controls.
MerchantFrame = CreateFrame("Frame", "MerchantFrame", UIParent)
MerchantFrame:Hide()
MerchantFrame.selectedTab, MerchantFrame.page = 1, 1
function GetMerchantNumItems() return #stock end
function GetMerchantItemID(i) reads = reads + 1; return stock[i].id end
C_MerchantFrame = {
    GetItemInfo = function(i) return stock[i] end,
    GetNumJunkItems = function() return 0 end, IsSellAllJunkEnabled = noop, IsMerchantItemRefundable = noop,
}
for i = 1, 12 do
    local name = "MerchantItem" .. i
    local frame = CreateFrame("Frame", name, MerchantFrame)
    frame.ItemButton = CreateFrame("Button", name .. "ItemButton", frame)
    frame.ItemButton.IconQuestTexture = CreateFrame("Texture")
    for _, key in ipairs({ "MoneyFrame", "AltCurrencyFrame", "Name" }) do CreateFrame("Frame", name .. key, frame) end
end
if native then
    RegisterPlayerInteraction, Enum.PlayerInteractionType = noop, { Merchant = 1 }
    dofile(native)
    for _, key in ipairs({ "MerchantBuyBackItem", "MerchantBuyBackItemName", "MerchantBuyBackItemItemButton",
        "MerchantPrevPageButton", "MerchantNextPageButton", "MerchantPageText", "MerchantFrameBottomLeftBorder",
        "MerchantSellAllJunkButton", "BuybackBG", "MerchantRepairAllButton", "MerchantRepairItemButton",
        "MerchantGuildBankRepairButton", "StackSplitFrame" }) do CreateFrame("Frame", key) end
    StackSplitFrame:Hide()
    MerchantFrame.FilterDropdown, MerchantSellAllJunkButton.Icon = CreateFrame("Frame"), CreateFrame("Texture")
    methods.SetDesaturated, methods.SetPortraitToUnit, methods.SetPortraitToAsset, methods.SetFormattedText = noop, noop, noop, noop
    function methods:GetName() return self.name end
    function methods:Enable() self:SetEnabled(true) end
    function methods:Disable() self:SetEnabled(false) end
    function methods:IsEnabled() return self.enabled ~= false end
    C_GameRules, Enum.GameRule = { IsGameRuleActive = function() return true end }, {}
    InputUtil, SOUNDKIT, C_Heirloom = { IsGamepadUIEnabled = noop }, {}, { IsItemHeirloom = noop }
    PlaySound, UnitName, CanAffordMerchantItem, ceil = noop, noop, noop, math.ceil
    GetNumBuybackItems, GetBuybackItemInfo, GetMerchantItemLink = function() return 0 end, noop, noop
    SetItemButtonCount, SetItemButtonStock, SetItemButtonTexture, SetMoneyFrameColor = noop, noop, noop, noop
    MoneyFrame_SetMaxDisplayWidth, MoneyFrame_Update, MerchantFrame_UpdateRepairButtons = noop, noop, noop
    MerchantFrameItem_UpdateQuality, MerchantFrame_UpdateAltCurrency = noop, function() return 0 end
    SetItemButtonNameFrameVertexColor, SetItemButtonSlotVertexColor, SetItemButtonDesaturated = noop, noop, noop
    SetItemButtonTextureVertexColor, SetItemButtonNormalTextureVertexColor = noop, noop
else
    MERCHANT_ITEMS_PER_PAGE = 10
    function MerchantFrame_Update()
        for i = 1, MERCHANT_ITEMS_PER_PAGE do
            local index = (MerchantFrame.page - 1) * MERCHANT_ITEMS_PER_PAGE + i
            local icon = _G["MerchantItem" .. i .. "ItemButton"]
            icon:SetID(index)
            icon:SetShown(stock[index] ~= nil)
        end
    end
    function MerchantNextPageButton_OnClick() MerchantFrame.page = MerchantFrame.page + 1; MerchantFrame_Update() end
end
local function offer(id, price, stack)
    return { id = id, name = names[id], price = price, stackCount = stack or 1, numAvailable = -1,
        isPurchasable = true, isUsable = true, hasExtendedCost = false }
end
local function badge(slot)
    for _, f in ipairs(mock.frames) do
        if f.parent == slot and f.need and f:IsVisible() then return f.need.text end
    end
end
local function redraw()
    MerchantFrame_Update()
    clock.advance(0)
end
for i = 1, 10 do stock[i] = offer(8000 + i, 5) end
stock[1].name = names[thread]
before = scans
MerchantFrame:Show()
fire("MERCHANT_SHOW")
redraw()
assert(not LitePlusMerchantShopping, "same name with another ID is not a match")
fire("BAG_UPDATE_DELAYED")
clock.advance()
assert(scans == before, "an unrelated shop must not scan bags")
toggle()
assert(scans == before + 1 and first.id == thread, "the portable list still needs live bag counts")
toggle()
stock[11] = offer(thread, 10)
redraw()
local shop = assert(LitePlusMerchantShopping)
local line = shop.items.rows[1]
assert(shop:IsVisible() and line.id == thread and line.cells[2].text == "2" and line.cells[3].text == "1")
assert(line.cells[4].text == "10c" and not badge(MerchantItem1ItemButton))
MerchantNextPageButton_OnClick()
clock.advance(0)
assert(badge(MerchantItem1ItemButton) == "1" and shop.total.text == L.SHOP_MERCHANT_TOTAL:format(1, "10c"))
MerchantFrame.selectedTab = 2
redraw()
assert(not shop:IsShown() and not badge(MerchantItem1ItemButton))
MerchantFrame.selectedTab = 1
redraw()
toggle()
before = scans
bag[1].stackCount = 2
MerchantFrame_Update()
MerchantFrame_Update()
fire("BAG_CONTAINER_UPDATE")
fire("BAG_UPDATE_DELAYED")
clock.advance()
assert(scans == before + 1 and not shop:IsShown() and not badge(MerchantItem1ItemButton))
assert(first.id == bolts and list.GetReserved(thread) == 4, "buying must not edit plans or targets")
assert(window.pendingHint:IsShown() and window.pendingHint.text == L.SHOP_TRACKER_PENDING:format(2))
assert(saved.shoppingList.Tailor.items[thread].pending == 2, "bag changes must not clear pending purchases")
assert(list.SetItem(bolts, 0, 0, 3))
assert(#window.items.data == 0 and window.empty.text == L.SHOP_MET and window.plans:IsShown())
assert(window.pendingHint:IsShown() and window.pendingHint.text == L.SHOP_TRACKER_PENDING:format(5),
    "count all pending units even when Missing only hides every item")
assert(list.SetItem(bolts, 0, 0, 0))
assert(list.SetItem(thread, 1, 2, 0))
assert(not window.pendingHint:IsShown() and first.id == thread and first.cells[5].text == "2")
assert(list.SetItem(thread, 1, 2, 2))
window.missing:SetChecked(false)
window.missing:click()
assert(first.id == thread and first.cells[5].text == "0")
assert(window.pendingHint:IsShown() and window.pendingHint.text == L.SHOP_TRACKER_PENDING:format(2))
print("PASS: merchant open, matching, paging, buyback, highlights and one bag read per purchase burst")

MerchantFrame.page = 1
stock = { offer(bolts, 25, 2), offer(thread, 10), offer(bolts, 25, 2) }
redraw()
assert(badge(MerchantItem1ItemButton) == "3" and badge(MerchantItem3ItemButton) == "3")
assert(#shop.items.data == 1 and line.cells[4].text == L.SHOP_MERCHANT_PACK:format("25c", 2))
assert(shop.total.text == L.SHOP_MERCHANT_TOTAL:format(3, "50c"), "one deficit, two whole packs")
stock[3] = nil
stock[1].numAvailable = 0
redraw()
assert(not shop:IsShown() and not badge(MerchantItem1ItemButton))
stock[1].numAvailable, stock[1].stackCount = 2, 1
redraw()
assert(line.cells[4].text == L.SHOP_SHORT:format(2))
assert(shop.total.text == L.SHOP_MERCHANT_TOTAL:format(3, L.AUCTION_UNKNOWN))
stock[1].numAvailable, stock[1].hasExtendedCost = -1, true
redraw()
assert(line.cells[4].text == L.SHOP_MERCHANT_EXTRA and shop.total.text:find(L.AUCTION_UNKNOWN, 1, true))
stock[1].isPurchasable = false
redraw()
assert(not shop:IsShown())
stock[1] = offer(bolts, 10)
redraw()
stock[1].price = secret
fire("BAG_UPDATE_DELAYED")
clock.advance()
assert(line.cells[4].text == L.AUCTION_UNKNOWN and shop.total.text:find(L.AUCTION_UNKNOWN, 1, true))
stock[1].price, stock[1].id = 10, secret
fire("BAG_UPDATE_DELAYED")
clock.advance()
assert(not shop:IsShown())
stock[1].id, bag[1].stackCount = bolts, secret
redraw()
assert(not shop:IsShown() and first.cells[5].text == "?")
assert(window.pendingHint:IsShown() and window.pendingHint.text == L.SHOP_TRACKER_PENDING:format(2))
bag[1].stackCount = 2
clock.advance(0.5)
assert(shop:IsShown() and first.cells[5].text == "0")
bag[1].stackCount = secret
redraw()
before = scans
clock.advance()
assert(scans == before + 8 and not shop:IsShown())
bag[1].stackCount = 2
fire("BAG_CONTAINER_UPDATE")
clock.advance()
assert(shop:IsShown())
print("PASS: duplicate offers, pack prices, limited stock, extra costs, restricted data and bag recovery")

local count = #mock.frames
for i = 1, 5 do redraw() end
assert(#mock.frames == count)
combat = true
fire("PLAYER_REGEN_DISABLED")
assert(not window:IsShown() and not shop:IsShown() and not badge(MerchantItem1ItemButton))
before = scans
toggle()
MerchantFrame_Update()
fire("BAG_UPDATE_DELAYED")
clock.advance()
assert(before == scans and not window:IsShown())
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(window:IsShown() and shop:IsShown() and #UISpecialFrames == 1)
prices.SetShoppingList(false)
assert(not window:IsShown() and not shop:IsShown() and not badge(MerchantItem1ItemButton))
before = scans
redraw()
fire("BAG_CONTAINER_UPDATE")
clock.advance()
assert(scans == before and list.GetReserved(bolts) == 3)
prices.SetShoppingList(true)
assert(not window:IsShown() and shop:IsShown() and badge(MerchantItem1ItemButton) == "3")
bag[1].stackCount = secret
redraw()
prices.SetEnabled(false)
bag[1].stackCount = 2
before = scans
clock.advance()
assert(scans == before and not shop:IsShown())
prices.SetEnabled(true)
assert(shop:IsShown())
MerchantFrame_Update()
MerchantFrame:Hide()
assert(not shop:IsShown() and not badge(MerchantItem1ItemButton))
before = scans
clock.advance()
assert(scans == before, "close must cancel the queued inventory read")
MerchantFrame_Update()
assert(not clock.pending[1], "a hidden native merchant redraw must not wake the tracker")
fire("BAG_UPDATE_DELAYED")
clock.advance()
assert(scans == before)

guid = "Other"
toggle()
assert(window.empty:IsShown() and not window.plans:IsShown() and not first.id)
assert(not window.pendingHint:IsShown(), "the previous character's pending total must not leak")
assert(list.SetKeep(44, 1) and first.cells[1].text == "#44" and loads[44] == 1)
fire("BAG_UPDATE_DELAYED")
clock.advance(0.1)
assert(loads[44] == 1)
names[44] = "Late name"
clock.advance()
assert(first.cells[1].text == "Late name")
for id = 45, 57 do
    names[id] = "Item " .. id
    assert(list.SetKeep(id, 1))
end
window.items.next:click()
assert(first.id == 52 and window.items.nav:IsShown())
window.items.scripts.OnMouseWheel(window.items, 1)
assert(first.id == 44)
stock = {}
for id = 44, 57 do stock[#stock + 1] = offer(id, 5) end
MerchantFrame:Show()
redraw()
assert(shop.items.nav:IsShown() and shop.total.text == L.SHOP_MERCHANT_TOTAL:format(14, "70c"))
shop.items.next:click()
assert(line.id == 54)
for id = 54, 57 do assert(list.SetKeep(id, 0)) end
assert(line.id == 44 and not shop.items.nav:IsShown())
for i = 1, 4 do
    plan.recipeID = i
    assert(list.AddPlan(plan))
end
assert(window.plans.nav:IsShown())
window.plans.next:click()
assert(window.plans.page == 2 and not window.plans.rows[2]:IsShown())
assert(list.RemovePlan(list.GetState().plans[4]))
assert(window.plans.page == 1 and not window.plans.nav:IsShown())
assert(saved.shoppingList.Tailor.plans["77:0"].crafts == 1)
print("PASS: settings, combat, close, character isolation, delayed names, reuse and overflow")

-- A confirmed sale and a second matching ID with no readable offer must
-- not turn the first item's subtotal into a complete estimate.
MerchantFrame:Hide()
guid, bag = "Materials", {}
assert(list.SetKeep(thread, 2) and list.SetKeep(bolts, 3))
stock = { offer(thread, 10), offer(bolts, 25) }
MerchantFrame.page = 1
MerchantFrame:Show()
redraw()
local both = L.SHOP_MERCHANT_TOTAL:format(5, "95c")
local onlyThread = L.SHOP_MERCHANT_TOTAL:format(2, "20c")
assert(shop.total.text == both and badge(MerchantItem2ItemButton) == "3")
local function checkIncomplete()
    assert(shop:IsVisible() and #shop.items.data == 1 and line.id == thread)
    assert(shop.total.text == L.SHOP_MERCHANT_INCOMPLETE, "incomplete merchant estimate: " .. shop.total.text)
    assert(badge(MerchantItem1ItemButton) == "2" and not badge(MerchantItem2ItemButton))
end
local getInfo = C_MerchantFrame.GetItemInfo
C_MerchantFrame.GetItemInfo = function(index)
    if index ~= 2 then return getInfo(index) end
end
redraw()
checkIncomplete()
C_MerchantFrame.GetItemInfo = getInfo
for _, field in ipairs({ "numAvailable", "isPurchasable" }) do
    local value = stock[2][field]
    stock[2][field] = secret
    fire("BAG_UPDATE_DELAYED")
    clock.advance()
    checkIncomplete()
    stock[2][field] = value
end
stock[2].numAvailable = 0
redraw()
assert(shop.total.text == onlyThread)
stock[2].numAvailable, stock[2].isPurchasable = -1, false
redraw()
assert(shop.total.text == onlyThread)
stock[2].isPurchasable = true
redraw()
assert(shop.total.text == both and badge(MerchantItem2ItemButton) == "3")

-- Entering the world and a later bag update can each be the first event
-- with a readable character. Neither should require reopening the list.
MerchantFrame:Hide()
toggle()
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_CONTAINER_UPDATE", "BAG_UPDATE_DELAYED" }) do
    before = scans
    guid = nil
    toggle()
    assert(window.empty:IsShown() and window.empty.text == L.SHOP_TRACKER_WAIT)
    guid = secret
    fire(event)
    clock.advance()
    assert(not first.id and scans == before and window.empty.text == L.SHOP_TRACKER_WAIT)
    guid = "Materials"
    fire(event)
    clock.advance()
    assert(not window.empty:IsShown() and first.id == thread and scans == before + 1, event)
    toggle()
end
before = scans
guid = nil
toggle()
toggle()
guid = "Materials"
fire("PLAYER_ENTERING_WORLD")
fire("BAG_UPDATE_DELAYED")
clock.advance()
assert(not window:IsShown() and scans == before)
print("PASS: incomplete merchant estimates and delayed character readiness")
