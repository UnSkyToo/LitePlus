-- Run with Lua 5.1 from the repository root. Supply enUS for English tooltips.
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")
local ns = { Inventory = { IsEnabled = function() return false end, AddItemTooltip = noop },
    AuctionHelper = { Refresh = noop, RefreshPage = noop, GetGearTarget = noop } }
local locale = arg[1] or "zhCN"
function GetLocale() return locale end
function GetCurrentRegion() return 1 end
function UnitFactionGroup() return "Alliance" end
function RegionalUniqueNamesEnabled() return false end
function GetRealmName() return "Test" end
function time() return 1000 end
function date() return "10:00" end
function GetMoneyString(amount)
    assert(amount >= 0 and amount % 1 == 0)
    return amount .. "c"
end
local gold, silver, copper = "|Tgold|t", "|Tsilver|t", "|TInterface\\MoneyFrame\\UI-CopperIcon:0|t"
local coinCalls = 0
C_CurrencyInfo = { GetCoinTextureString = function(amount)
    assert(amount >= 0 and amount % 1 == 0)
    coinCalls = coinCalls + 1
    local coins = {}
    if amount >= 10000 then coins[#coins + 1] = math.floor(amount / 10000) .. gold end
    if amount % 10000 >= 100 then coins[#coins + 1] = math.floor(amount / 100) % 100 .. silver end
    if amount % 100 > 0 or amount == 0 then coins[#coins + 1] = amount % 100 .. copper end
    return table.concat(coins, " ")
end }
local function color(r, g, b) return { GetRGB = function() return r, g, b end } end
GREEN_FONT_COLOR, RED_FONT_COLOR, LIGHTGRAY_FONT_COLOR = color(0, 1, 0), color(1, 0, 0), color(0.75, 0.75, 0.75)
Enum.ItemBind = { None = 0, OnPickup = 1, OnEquip = 2, OnUse = 3 }
Enum.CraftingReagentType = { Basic = 1, Optional = 2 }
Enum.TradeskillRecipeType = { Item = 1, Enchant = 3 }
C_AuctionHouse = { ReplicateItems = function() error("crafting must not request a scan") end }
local prices = {}
local saved = { showGearScore = false, auctionPrices = { markets = {
    ["1:Test:Alliance:" .. locale] = { prices = prices },
} } }
local function price(id, amount)
    prices[tostring(id)] = amount and { price = amount, updated = time() }
    ns.ItemTips.RefreshPrices({ [tostring(id)] = true })
end

local names = { [2589] = "Linen", [2996] = "Bolt", [10] = "Thread", [11] = "Robe",
    [12] = "Powder", [13] = "Ore", [14] = "Bar", [15] = "Bound" }
local function itemID(link) return type(link) == "number" and link or tonumber(link:match("item:(%d+)")) end
local loaded, requests, immediate, nameReads = {}, {}, {}, 0
Item = { CreateFromItemID = function(_, id)
    local function request(_, callback)
        requests[id] = (requests[id] or 0) + 1
        loaded[id] = callback
        if immediate[id] then immediate[id](callback) end
        return function() if loaded[id] == callback then loaded[id] = nil end end
    end
    return { ContinueWithCancelOnItemLoad = request }
end }
C_Item = {
    DoesItemExistByID = function() return true end,
    GetItemInfoInstant = function(link) return itemID(link), nil, nil, "", nil, 7, 0 end,
    GetItemInfo = function(link)
        local id = itemID(link)
        return names[id], link, 1, 1, 1, nil, nil, 20, nil, nil, 5, 7, 0, id == 15 and 1 or 0
    end,
    IsItemDataCachedByID = function() return true end,
    GetItemNameByID = function(id)
        if id == 12803 then nameReads = nameReads + 1 end
        return names[id]
    end,
}
C_Container = { GetContainerItemInfo = function() return { stackCount = 20 } end }

local shift, render
function IsShiftKeyDown() return shift end
TooltipDataProcessor = { AddLinePreCall = noop, AddLinePostCall = noop,
    AddTooltipPostCall = function(_, callback) render = callback end }
GameTooltip = CreateFrame("GameTooltip")
function GameTooltip:IsForbidden() return false end
function GameTooltip:GetPrimaryTooltipInfo() return self.info end
GameTooltip.GetProcessingTooltipInfo = GameTooltip.GetPrimaryTooltipInfo
function GameTooltip:GetPrimaryTooltipData() return self.info and self.info.tooltipData end
local refreshes = 0
function GameTooltip:RefreshDataNextUpdate()
    refreshes = refreshes + 1
    self.pending = true
end
function GameTooltip:RebuildFromTooltipInfo()
    self.pending = nil
    self:ClearLines()
    render(self, self.info.tooltipData)
end
local function show(getter, id, ...)
    GameTooltip.info = { getterName = getter, getterArgs = { ... },
        tooltipData = { type = Enum.TooltipDataType.Item, id = id, hyperlink = "item:" .. id } }
    GameTooltip:RebuildFromTooltipInfo()
end
local function row(label)
    for _, line in ipairs(GameTooltip.lines) do if line[1] == label then return line end end
end
local function check(label, text, expectedColor)
    local line = assert(row(label), "missing " .. label)
    assert(line[2] == text, label .. " expected " .. text .. ", got " .. tostring(line[2]))
    if expectedColor then
        local r, g, b = expectedColor:GetRGB()
        assert(line[6] == r and line[7] == g and line[8] == b, "wrong color for " .. label)
    end
end
loadAddon(ns, "Core", "Locales", "VendorRejections", "AuctionScanner", "AuctionMarket", "AuctionRefresh",
    "AuctionQuotes", "AuctionSearch", "AuctionPrices", "CraftingCosts", "GearScore", "ItemTips")
local L, auction = ns.L, ns.AuctionPrices
local profit, neutralProfit = L.CRAFT_PROFIT:format(5), L.CRAFT_PROFIT:format(15)
local function checkMaterial(label, unit, quantity, subtotal, operator)
    local line = assert(row(label), "missing " .. label)
    local calculation = unit .. " × " .. quantity .. " " .. (operator or "=")
    check(label, "|cffbfbfbf" .. calculation .. "|r " .. subtotal)
    assert(line[6] == 1 and line[7] == 1 and line[8] == 1, "subtotal must return to white")
end
local function checkPriceRows(...)
    for index = 1, select("#", ...) do
        local line = GameTooltip.lines[index]
        assert(line and line[1] == select(index, ...), "unexpected price row " .. index)
    end
end
local function checkShiftHint()
    local lines = GameTooltip.lines
    local hint = assert(row(L.CRAFT_SHIFT_HINT), "missing crafting Shift hint")
    assert(lines[#lines] == hint and lines[#lines - 1][1] == " ", "one hint after a blank line at the bottom")
    assert(hint[2] == 0 and hint[3] == 1 and hint[4] == 0, "match the green backpack gold hint")
end
auction.Initialize(saved)
ns.ItemTips.Initialize(saved)
assert(auction.GetCraftingCosts() and not ns.ItemTips.IsEnabled())
assert(not auction.GetNeutralCut() and auction.GetCutPercent() == 5)
assert(auction.SaleProceeds(198) == 189 and auction.SaleProceeds(20 - 1e-12) == 19)

-- Blizzard_Professions is load-on-demand. Recipe IDs and item IDs are distinct.
local function slot(id, count)
    return { reagentType = 1, required = true, quantityRequired = count, variableQuantities = {},
        reagents = { { itemID = id } } }
end
local function recipe(id, product, low, high, ...)
    return { recipeID = id, outputItemID = product, quantityMin = low, quantityMax = high, reagentSlotSchematics = { ... } }
end
local book = {
    [2963] = recipe(2963, 2996, 1, 1, slot(2589, 2)),
    [101] = recipe(101, 11, 1, 1, slot(2996, 3), slot(10, 1), { reagentType = 2, required = false }),
    [102] = recipe(102, 12, 4, 4, slot(13, 2)),
    [103] = recipe(103, 14, 1, 2, slot(13, 1)),
    [104] = recipe(104, 15, 1, 1, slot(2996, 1)),
    [105] = recipe(105, 2996, 1, 1, slot(13, 1)),
    [106] = { recipeID = 106, recipeType = Enum.TradeskillRecipeType.Enchant },
    [17560] = recipe(17560, 7076, 1, 1, slot(7078, 1)),
    [17561] = recipe(17561, 7080, 1, 1, slot(7076, 1)),
    [17565] = recipe(17565, 7076, 1, 1, slot(12803, 1)),
    [3920] = recipe(3920, 8067, 200, 200, slot(2840, 1), slot(4357, 1)),
}
local visible, own, ready, changing = true, true, false, false
local ids, learned, reads = { 2963, 101 }, { [2963] = true, [101] = true }, 0
ProfessionsFrame = { CraftingPage = { IsVisible = function() return visible end } }
Professions = { InLocalCraftingMode = function() return own end }
C_TradeSkillUI = {
    IsTradeSkillReady = function() return ready end,
    IsDataSourceChanging = function() return changing end,
    GetFilteredRecipeIDs = function() assert(ready and not changing and own); return ids end,
    GetRecipeInfo = function(id) return { recipeID = id, learned = learned[id] } end,
    GetRecipeSchematic = function(id, recraft)
        assert(recraft == false)
        reads = reads + 1
        return book[id]
    end,
    GetRecipeOutputItemData = function(id)
        if id == 2963 then return {} end -- the schematic still supplies the bolt ID
        if id == 105 then return { hyperlink = "item:2996" } end
        return { itemID = book[id].outputItemID }
    end,
}
if arg[2] then
    assert(loadfile(arg[2]))() -- Optional pinned Blizzard_FrameXMLUtil/ProfessionsUtil.lua
else
    local function quantityForItem(self, item)
        for _, override in ipairs(self.variableQuantities) do
            if override.reagent.itemID == item.itemID then return override.quantity end
        end
        return self.quantityRequired
    end
    ProfessionsUtil = {
        IsReagentSlotRequired = function(s) return s.required end,
        GetRecipeSchematic = function(...)
            local schema = C_TradeSkillUI.GetRecipeSchematic(...)
            for _, s in ipairs(schema.reagentSlotSchematics) do s.GetQuantityRequired = quantityForItem end
            return schema
        end,
    }
end
local result, reagent = "GetRecipeResultItem", "GetRecipeReagentItem"
local cloth = L.CRAFT_MATERIAL:format("Linen", 2)
price(2589, 20); price(2996, 50); price(11, 200)
mock.fire("TRADE_SKILL_SHOW")
show(result, 2996, 2963)
assert(not row(L.CRAFT_COST))
ready = true
mock.fire("TRADE_SKILL_LIST_UPDATE")
assert(GameTooltip.pending)
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_COST, "40c")
check(L.CRAFT_DIFFERENCE, "+10c", GREEN_FONT_COLOR)
check(profit, "+8c", GREEN_FONT_COLOR)
checkPriceRows(" ", L.AUCTION_PRICE, " ", L.CRAFT_COST, L.CRAFT_DIFFERENCE, profit)
assert(not row(cloth))
checkShiftHint()
local before = reads
for i = 1, 50 do show(result, 2996, 2963) end
assert(reads == before, "output OnUpdate must not reread the schematic")

-- Saving three silver on a personal craft can still mean a loss on a sale.
price(2589, 4850); price(2996, 10000)
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_DIFFERENCE, "+300c", GREEN_FONT_COLOR)
check(profit, "-200c", RED_FONT_COLOR)
auction.SetNeutralCut(true)
assert(saved.auctionPrices.neutralCut and not row(profit))
check(L.CRAFT_DIFFERENCE, "+300c", GREEN_FONT_COLOR)
check(neutralProfit, "-1200c", RED_FONT_COLOR)
auction.SetNeutralCut(false)
price(2589, 4750)
GameTooltip:RebuildFromTooltipInfo()
check(profit, "0c", LIGHTGRAY_FONT_COLOR)
price(2589, 20); price(2996, 50)
ids = { 101 }
mock.fire("TRADE_SKILL_LIST_UPDATE")
show(reagent, 2996, 101, 1)
check(L.CRAFT_COST, "40c")
checkShiftHint()
shift = true
mock.fire("MODIFIER_STATE_CHANGED", "LSHIFT")
checkMaterial(cloth, "20" .. copper, 2, "40" .. copper)
local calls = coinCalls
GameTooltip:RebuildFromTooltipInfo()
assert(coinCalls == calls, "unchanged material prices should reuse the formatted amounts")
checkPriceRows(" ", L.AUCTION_PRICE, L.AUCTION_PRICE_TIME:format("10:00"), " ", L.CRAFT_COST, cloth,
    L.CRAFT_DIFFERENCE, profit)
assert(not row(L.CRAFT_SHIFT_HINT))
shift = false
mock.fire("MODIFIER_STATE_CHANGED", "LSHIFT")
assert(not row(cloth))
checkShiftHint()
shift = true
mock.fire("MODIFIER_STATE_CHANGED", "LSHIFT")
price(2589, 30)
assert(GameTooltip.pending, "a material-only quote must update the open recipe")
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_DIFFERENCE, "-10c", RED_FONT_COLOR)
checkMaterial(cloth, "30" .. copper, 2, "60" .. copper)
price(2589, 25)
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_DIFFERENCE, "0c", LIGHTGRAY_FONT_COLOR)
price(2589, 20)
show(result, 11, 101)
check(L.CRAFT_COST, L.AUCTION_UNKNOWN)
check(L.CRAFT_MATERIAL:format("Thread", 1), L.AUCTION_UNKNOWN)
assert(not row(L.CRAFT_DIFFERENCE) and not row(profit))
price(10, 5)
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_COST, "155c") -- three bought bolts, never six cloth
local bolts = L.CRAFT_MATERIAL:format("Bolt", 3)
checkMaterial(bolts, "50" .. copper, 3, "1" .. silver .. " 50" .. copper)
check(L.CRAFT_MATERIAL:format("Thread", 1), "5" .. copper)
check(L.CRAFT_DIFFERENCE, "+45c", GREEN_FONT_COLOR)
assert(not row(cloth))
price(11, nil)
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_COST, "155c")
assert(not row(L.CRAFT_DIFFERENCE) and not row(profit))
-- A divided buyout can leave the sum one floating-point step below 27 copper.
price(2996, 71 / 10); price(10, 57 / 10); price(11, 27)
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_COST, "27c")
check(L.CRAFT_DIFFERENCE, "0c", LIGHTGRAY_FONT_COLOR)
checkMaterial(bolts, "7.1" .. copper, 3, "21.3" .. copper)
price(2996, 10)
GameTooltip:RebuildFromTooltipInfo()
checkMaterial(bolts, "10" .. copper, 3, "30" .. copper)
price(2996, 1 / 3)
GameTooltip:RebuildFromTooltipInfo()
checkMaterial(bolts, "0.33" .. copper, 3, "1" .. copper, "≈")
price(2996, 1 / 1000)
GameTooltip:RebuildFromTooltipInfo()
checkMaterial(bolts, "<0.01" .. copper, 3, "<0.01" .. copper, "≈")
price(2996, 10203)
GameTooltip:RebuildFromTooltipInfo()
checkMaterial(bolts, "1" .. gold .. " 2" .. silver .. " 3" .. copper, 3,
    "3" .. gold .. " 6" .. silver .. " 9" .. copper)
price(2996, 120.5)
GameTooltip:RebuildFromTooltipInfo()
checkMaterial(bolts, "1" .. silver .. " 20.5" .. copper, 3, "3" .. silver .. " 61.5" .. copper)
price(2996, nil)
GameTooltip:RebuildFromTooltipInfo()
check(bolts, L.AUCTION_UNKNOWN)
price(2996, 50)

for _, entry in ipairs({ { "GetBagItem", 0, 1 }, { "GetHyperlink", "item:2996" }, { "GetItemKey", 2996 },
    { "GetInventoryItem", "player", 1 }, { "GetRecipeResultItemForOrder", 2963 } }) do
    shift = entry[1] == "GetBagItem"
    show(entry[1], 2996, entry[2], entry[3])
    assert(not row(L.CRAFT_COST) and not row(L.CRAFT_DIFFERENCE) and not row(profit) and not row(L.CRAFT_SHIFT_HINT))
    if shift then check(L.AUCTION_STACK:format(L.AUCTION_PRICE, 20), "1000c") end
end
visible = false
show(result, 2996, 2963)
assert(not row(L.CRAFT_COST))
visible, own = true, false
show(reagent, 2996, 101, 1)
assert(not row(L.CRAFT_COST))
own, changing = true, true
mock.fire("TRADE_SKILL_LIST_UPDATE")
show(result, 2996, 2963)
assert(not row(L.CRAFT_COST))
changing, learned[2963] = false, false
mock.fire("SKILL_LINES_CHANGED")
for _, kind in ipairs({ result, reagent }) do
    show(kind, 2996, kind == result and 2963 or 101, 1)
    assert(not row(L.CRAFT_COST))
end
learned[2963] = true
mock.fire("NEW_RECIPE_LEARNED", 2963)
show(reagent, 2996, 101, 1)
check(L.CRAFT_COST, "40c")

mock.fire("TRADE_SKILL_CLOSE")
ids = { 102, 103, 104, 105, 106 }
for _, id in ipairs(ids) do learned[id] = true end
mock.fire("TRADE_SKILL_DATA_SOURCE_CHANGED")
before = reads
mock.fire("TRADE_SKILL_LIST_UPDATE")
assert(reads == before, "filter changes should reuse the index and skip known non-item enchants")
price(13, 30); price(12, 20)
show(result, 12, 102)
check(L.CRAFT_COST, "15c")
check(L.CRAFT_DIFFERENCE, "+5c")
check(profit, "+4c", GREEN_FONT_COLOR)
shift = true
mock.fire("MODIFIER_STATE_CHANGED", "RSHIFT")
check(L.AUCTION_STACK:format(L.AUCTION_PRICE, 4), "80c")
check(L.AUCTION_STACK:format(L.CRAFT_COST, 4), "60c")
check(L.AUCTION_STACK:format(L.CRAFT_DIFFERENCE, 4), "+20c")
check(L.AUCTION_STACK:format(profit, 4), "+16c", GREEN_FONT_COLOR)
checkMaterial(L.CRAFT_MATERIAL:format("Ore", 2), "30" .. copper, 2, "60" .. copper)
show(result, 14, 103)
check(L.CRAFT_VARIABLE_COST:format(1, 2), "30c")
assert(not row(L.CRAFT_DIFFERENCE) and not row(profit))
shift = false
mock.fire("MODIFIER_STATE_CHANGED", "RSHIFT")
checkShiftHint()
shift = true
mock.fire("MODIFIER_STATE_CHANGED", "RSHIFT")
assert(not row(L.CRAFT_SHIFT_HINT))
show(result, 15, 104)
check(L.CRAFT_COST, "50c")
checkPriceRows(" ", L.CRAFT_COST)
assert(not row(L.AUCTION_PRICE) and not row(L.CRAFT_DIFFERENCE) and not row(profit))
show(reagent, 2996, 104, 1)
check(L.CRAFT_COST, "30c")
price(10, 6)
assert(not GameTooltip.pending, "unrelated inputs should leave the tooltip alone")
price(2589, 12)
assert(GameTooltip.pending, "a cheaper alternative recipe must become visible")
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_COST, "24c")
price(2589, 20)
show(result, 2996, 2963)
check(L.CRAFT_COST, "40c") -- explicit recipe always wins for an output

names[2589] = nil
mock.fire("TRADE_SKILL_LIST_UPDATE")
show(result, 2996, 2963)
checkMaterial(L.CRAFT_MATERIAL:format("#2589", 2), "20" .. copper, 2, "40" .. copper)
names[2589] = "Linen"
loaded[2589](2589, true)
assert(GameTooltip.pending)
GameTooltip:RebuildFromTooltipInfo()
checkMaterial(cloth, "20" .. copper, 2, "40" .. copper)
show(result, 2996, secret)
assert(not row(L.CRAFT_COST))
book[2963].reagentSlotSchematics[1].quantityRequired = secret
mock.fire("TRADE_SKILL_LIST_UPDATE")
show(result, 2996, 2963)
assert(not row(L.CRAFT_COST))
book[2963].reagentSlotSchematics[1].quantityRequired = 2
shift = false
show(result, 2996, 2963)
check(L.CRAFT_COST, "40c")
checkShiftHint()
auction.SetCraftingCosts(false)
assert(not row(L.CRAFT_COST) and not row(L.CRAFT_SHIFT_HINT) and row(L.AUCTION_PRICE))
auction.Initialize(saved)
assert(not auction.GetCraftingCosts(), "preserve a saved off setting")
auction.SetCraftingCosts(true)
check(L.CRAFT_COST, "40c")
auction.SetEnabled(false)
assert(not row(L.CRAFT_COST) and not row(L.AUCTION_PRICE))
auction.SetEnabled(true)
check(L.CRAFT_COST, "40c")

-- The cheaper recipe may be known only by a legacy name-keyed quote.
shift = false
names[7076], names[7078], names[7080] = "Earth", "Fire", "Water"
price(7076, 50); price(7078, 80)
prices["12803:Living Essence"] = { price = 40, updated = time() }
ids = { 17560, 17561, 17565, 3920 }
for _, id in ipairs(ids) do learned[id] = true end
mock.fire("TRADE_SKILL_DATA_SOURCE_CHANGED")
show(reagent, 7076, 17561, 1)
check(L.CRAFT_DIFFERENCE, "-30c", RED_FONT_COLOR)
for i = 1, 10 do GameTooltip:RebuildFromTooltipInfo() end
assert(requests[12803] == 1, "load the other candidate's material name once without Shift")
names[12803] = "Living Essence"
loaded[12803](12803, true)
assert(GameTooltip.pending, "the non-selected recipe must compete once its name is ready")
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_COST, "40c")
check(L.CRAFT_DIFFERENCE, "+10c", GREEN_FONT_COLOR)

names[12803] = nil
show(result, 7076, 17565)
check(L.CRAFT_COST, L.AUCTION_UNKNOWN)
for i = 1, 10 do show(result, 7076, 17565) end
assert(requests[12803] == 2, "the cached output must not issue a request per frame")
names[12803] = "Living Essence"
loaded[12803](12803, true)
assert(GameTooltip.pending, "a direct result must recover without Shift")
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_DIFFERENCE, "+10c", GREEN_FONT_COLOR)

-- Late callbacks must not repaint a different recipe or replace a newer request.
names[12803] = nil
mock.fire("TRADE_SKILL_LIST_UPDATE")
show(result, 7076, 17565)
local previous = loaded[12803]
show(result, 7076, 17560)
names[12803] = "Living Essence"
previous(12803, true)
assert(not GameTooltip.pending, "another recipe with the same output must stay untouched")
check(L.CRAFT_DIFFERENCE, "-30c", RED_FONT_COLOR)
names[12803] = nil
show(result, 7076, 17565)
previous = loaded[12803]
auction.SetCraftingCosts(false)
assert(not loaded[12803] and not row(L.CRAFT_COST))
auction.SetCraftingCosts(true)
local latest = assert(loaded[12803])
names[12803] = "Living Essence"
previous(12803, true)
assert(not GameTooltip.pending and loaded[12803] == latest)
latest(12803, true)
assert(GameTooltip.pending)
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_COST, "40c")

-- A failed load or a success without a readable name must not stick across hovers.
for _, kind in ipairs({ reagent, result }) do
    local spell = kind == result and 17565 or 17561
    for _, success in ipairs({ false, true }) do
        GameTooltip:Hide()
        names[12803] = nil
        before = requests[12803]
        GameTooltip:Show()
        show(kind, 7076, spell, 1)
        assert(requests[12803] == before + 1)
        loaded[12803](12803, success)
        assert(not GameTooltip.pending)
        for i = 1, 10 do show(kind, 7076, spell, 1) end
        assert(requests[12803] == before + 1, "unreadable names must not start a loop")
        if kind == result then check(L.CRAFT_COST, L.AUCTION_UNKNOWN)
        else check(L.CRAFT_DIFFERENCE, "-30c", RED_FONT_COLOR) end
        GameTooltip:Hide()
        names[12803] = "Living Essence"
        GameTooltip:Show()
        show(kind, 7076, spell, 1)
        check(L.CRAFT_DIFFERENCE, "+10c", GREEN_FONT_COLOR)
        assert(requests[12803] == before + 1)
    end
end
names[12803] = nil
show(reagent, 7076, 17561, 1)
previous = loaded[12803]
GameTooltip:Hide()
assert(not loaded[12803], "leaving a recipe cancels the outstanding load")
GameTooltip:Show()
show(reagent, 7076, 17561, 1)
previous(12803, true)
assert(not GameTooltip.pending and loaded[12803] ~= previous)
previous = loaded[12803]
mock.fire("TRADE_SKILL_CLOSE")
assert(not loaded[12803])
names[12803] = "Living Essence"
previous(12803, true)
assert(not GameTooltip.pending)
names[12803] = nil
immediate[12803] = function(callback)
    names[12803] = "Living Essence"
    callback(12803, true)
end
mock.fire("TRADE_SKILL_SHOW")
show(reagent, 7076, 17561, 1)
check(L.CRAFT_COST, "40c")
assert(not GameTooltip.pending, "a synchronous callback must resolve in the same render")
immediate[12803] = nil

-- A load can succeed before a legacy quote's material name is readable. Keep
-- the tooltip open and never send a second load notification.
local function earlySuccess(kind, synchronous)
    GameTooltip:Hide()
    GameTooltip:Show()
    names[12803] = nil
    if synchronous then immediate[12803] = function(callback) callback(12803, true) end end
    local count = requests[12803]
    show(kind, 7076, kind == result and 17565 or 17561, 1)
    immediate[12803] = nil
    if not synchronous then loaded[12803](12803, true) end
    assert(requests[12803] == count + 1 and not GameTooltip.pending)
    if kind == result then check(L.CRAFT_COST, L.AUCTION_UNKNOWN)
    else check(L.CRAFT_DIFFERENCE, "-30c", RED_FONT_COLOR) end
end
for _, kind in ipairs({ reagent, result }) do
    for _, synchronous in ipairs({ false, true }) do
        earlySuccess(kind, synchronous)
        local count, scheduled, schematics = requests[12803], refreshes, reads
        for i = 1, 10 do GameTooltip:RebuildFromTooltipInfo() end
        clock.advance(1)
        assert(not GameTooltip.pending and refreshes == scheduled and reads == schematics)
        names[12803] = "Living Essence"
        clock.advance(3)
        assert(GameTooltip.pending and refreshes == scheduled + 1 and requests[12803] == count)
        GameTooltip:RebuildFromTooltipInfo()
        check(L.CRAFT_COST, "40c")
        check(L.CRAFT_DIFFERENCE, "+10c", GREEN_FONT_COLOR)
        assert(not next(clock.pending))
    end
end

earlySuccess(reagent)
local count, probes, scheduled = requests[12803], nameReads, refreshes
clock.advance(20)
assert(not next(clock.pending) and nameReads == probes + 8 and refreshes == scheduled)
for i = 1, 10 do GameTooltip:RebuildFromTooltipInfo() end
assert(requests[12803] == count and nameReads == probes + 8)

-- After a successful callback the extra name checks must be cancellable too.
for _, action in ipairs({ "hide", "recipe", "bag", "close", "disable" }) do
    earlySuccess(result)
    previous = loaded[12803]
    if action == "hide" then GameTooltip:Hide()
    elseif action == "recipe" then show(result, 7076, 17560)
    elseif action == "bag" then show("GetBagItem", 7076, 0, 1)
    elseif action == "close" then mock.fire("TRADE_SKILL_CLOSE")
    else auction.SetCraftingCosts(false) end
    probes, scheduled = nameReads, refreshes
    names[12803] = "Living Essence"
    previous(12803, true)
    clock.advance(5)
    assert(nameReads == probes and refreshes == scheduled and not next(clock.pending), action)
    if action == "close" then mock.fire("TRADE_SKILL_SHOW")
    elseif action == "disable" then auction.SetCraftingCosts(true) end
end

-- Batch totals are calculated from unrounded prices, including ordinary item tooltips.
names[8067], names[2840], names[4357] = "Crafted Light Shot", "Copper Bar", "Rough Blasting Powder"
price(8067, 201 / 200); price(2840, 151); price(4357, 50)
shift = true
show(result, 8067, 3920)
check(L.AUCTION_STACK:format(L.AUCTION_PRICE, 200), "201c")
check(L.AUCTION_STACK:format(L.CRAFT_COST, 200), "201c")
check(L.AUCTION_STACK:format(L.CRAFT_DIFFERENCE, 200), "0c", LIGHTGRAY_FONT_COLOR)
check(L.AUCTION_STACK:format(profit, 200), "-10c", RED_FONT_COLOR)
price(8067, 50 / 200); price(2840, 30); price(4357, 20)
shift = false
show(result, 8067, 3920)
check(L.AUCTION_PRICE, "<1c")
check(L.CRAFT_COST, "<1c")
check(L.CRAFT_DIFFERENCE, "0c", LIGHTGRAY_FONT_COLOR)
price(8067, 49 / 200)
GameTooltip:RebuildFromTooltipInfo()
check(L.CRAFT_DIFFERENCE, "-<1c", RED_FONT_COLOR)
check(profit, "-<1c", RED_FONT_COLOR)
price(8067, 50 / 200)
show("GetBagItem", 8067, 0, 1)
check(L.AUCTION_PRICE, "<1c")
assert(not row(L.CRAFT_COST))
shift = true
mock.fire("MODIFIER_STATE_CHANGED", "LSHIFT")
check(L.AUCTION_STACK:format(L.AUCTION_PRICE, 20), "5c")

-- Only mandatory slots count. An override can change the quantity even with one choice.
local primary = slot(2840, 9)
primary.variableQuantities = { { reagent = { itemID = 2840 }, quantity = 2 } }
local optional = slot(4357, 3)
optional.required = false
book[107] = recipe(107, 11, 1, 1, primary, optional)
learned[107] = true
show(result, 11, 107)
check(L.CRAFT_COST, "60c")
checkMaterial(L.CRAFT_MATERIAL:format(names[2840], 2), "30" .. copper, 2, "60" .. copper)
assert(not row(L.CRAFT_MATERIAL:format(names[4357], 3)))
primary.variableQuantities[1].reagent.itemID = 4357
mock.fire("TRADE_SKILL_LIST_UPDATE")
show(result, 11, 107)
check(L.CRAFT_COST, "270c")
optional.reagentType, optional.required = Enum.CraftingReagentType.Optional, true
mock.fire("TRADE_SKILL_LIST_UPDATE")
show(result, 11, 107)
check(L.CRAFT_COST, "330c")
local function skipUnsafeSlot(s)
    book[107] = recipe(107, 11, 1, 1, slot(2840, 1), s)
    mock.fire("TRADE_SKILL_LIST_UPDATE")
    show(result, 11, 107)
    assert(not row(L.CRAFT_COST) and not row(L.CRAFT_DIFFERENCE), "never show a partial cost")
end
primary.variableQuantities[1].reagent.itemID = secret
skipUnsafeSlot(primary)
primary.variableQuantities[1] = { reagent = { itemID = 2840 }, quantity = secret }
skipUnsafeSlot(primary)
primary.variableQuantities = {}
primary.required = secret
skipUnsafeSlot(primary)
primary.required = true
primary.reagents[2] = { itemID = 4357 }
skipUnsafeSlot(primary)
primary.reagents = { { currencyID = 1 } }
skipUnsafeSlot(primary)
primary.reagents = { { itemID = 2840, currencyID = 1 } }
skipUnsafeSlot(primary)
book[107].reagentSlotSchematics = nil
show(result, 11, 107)
assert(not row(L.CRAFT_COST), "an incomplete native schematic must leave the rest of the tooltip usable")
check(L.AUCTION_PRICE, "27c")
print("PASS: " .. locale .. " profession-only prices, reagent recipes, Shift, batches, refresh and toggles")
