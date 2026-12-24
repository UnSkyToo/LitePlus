-- Run from the repository root with Lua 5.1. No game connection or dependencies.
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")
mock.initiallyShown = false
clock.now, clock.maxCalls = 10000, 20000
local advance = clock.advance
local ns, messages = {}, {}
local faction, locale, combat = "Alliance", "enUS", false
local replicate, browse, commodities, itemResults, names, metadata = {}, {}, {}, {}, {}, {}
local itemClasses = { [1] = 7, [3] = 7, [5] = 7, [8] = 7, [10] = 7, [11] = 7,
    [5001] = 7, [6001] = 7, [6002] = 7, [6003] = 7, [6200] = 7, [7010] = 7, [7020] = 7, [7500] = 7, [4872] = 15 }
for id = 6004, 6009 do itemClasses[id] = 7 end
local fullItems, fullCommodities, requests, replicateCalls = true, true, {}, 0
local realPrint = print
function print(message) messages[#messages + 1] = message end
function time() return math.floor(GetTime()) end
function date(_, stamp) return tostring(stamp) end
function GetLocale() return locale end
function GetCurrentRegion() return 1 end
function GetRealmName() return "" end
function UnitFullName() return "Seller", "Test Realm" end
function UnitName() return "Seller", "Oak" end
NameUtil = { GetFullNameWithoutRealm = function(name, surname) return name .. " " .. surname end }
function UnitFactionGroup() return faction end
function InCombatLockdown() return combat end
Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 }
Enum.ItemBind = { None = 0, OnPickup = 1, OnEquip = 2, OnUse = 3 }
Enum.TooltipComparisonMethod = {}
C_GameRules = { IsGameRuleActive = function() return false end }

AuctionHouseFrame = CreateFrame()
local function fire(event, ...)
    if event == "COMMODITY_SEARCH_RESULTS_RECEIVED" then
        assert(select("#", ...) == 0, "Forever's commodity RECEIVED event has no payload")
    end
    mock.fire(event, ...)
end
local function key(id, level, suffix)
    assert(not issecretvalue(id) and not issecretvalue(level) and not issecretvalue(suffix))
    return { itemID = id, itemLevel = level or 0, itemSuffix = suffix or 0, battlePetSpeciesID = 0 }
end
C_AuctionHouse = {
    MakeItemKey = key,
    IsThrottledMessageSystemReady = function() return true end,
    ReplicateItems = function() replicateCalls = replicateCalls + 1 end,
    GetNumReplicateItems = function() return #replicate end,
    GetReplicateItemInfo = function(index) return unpack(replicate[index + 1], 1, 18) end,
    GetReplicateItemLink = function(index)
        local row = replicate[index + 1]
        if row.link then return row.link end
        if not row[1] then return end
        local link = "item:" .. row[17] .. ":" .. row[1]
        metadata[link] = { name = row[1] }
        return link
    end,
    GetBrowseResults = function() return browse end,
    GetItemKeyInfo = function(itemKey) return { itemName = names[itemKey.itemSuffix] or names[itemKey.itemID] } end,
    HasFullCommoditySearchResults = function(id)
        if type(fullCommodities) == "table" then return fullCommodities[id] == true end
        return fullCommodities
    end,
    GetNumCommoditySearchResults = function(id) return #(commodities[id] or {}) end,
    GetCommoditySearchResultInfo = function(id, index) return commodities[id][index] end,
    HasFullItemSearchResults = function() return fullItems end,
    GetNumItemSearchResults = function(id) return #(itemResults[id.itemID] or {}) end,
    GetItemSearchResultInfo = function(id, index) return itemResults[id.itemID][index] end,
}
C_Item = {
    DoesItemExistByID = function() return true end,
    RequestLoadItemDataByID = function(id) requests[id] = (requests[id] or 0) + 1 end,
    GetItemNameByID = function(id) return names[id] end,
    IsItemDataCachedByID = function() return true end,
    GetItemInfoInstant = function(link)
        local id = type(link) == "number" and link or tonumber(link:match("item:(%d+)"))
        return id, nil, nil, "", nil, itemClasses[id] or 4, 0
    end,
    GetItemInfo = function(link)
        local info = metadata[link]
        if not info then return end
        if type(link) == "number" then link = "item:" .. link end
        return info.name, link, 1, 1, 1, nil, nil, 20, nil, nil, info.vendor, 7, 0, info.binding or 0
    end,
}
local tooltipData, tooltipInfo, rows, shift, cachedCallback
GameTooltip = {
    IsOwned = function() return false end, IsForbidden = function() return false end,
    IsShown = function() return true end, Hide = function() end,
    GetPrimaryTooltipData = function() return tooltipData end,
    GetPrimaryTooltipInfo = function() return tooltipInfo end,
    GetProcessingTooltipInfo = function() return tooltipInfo end,
    RebuildFromTooltipInfo = function() end,
    RefreshDataNextUpdate = function(self) self.pending = true end,
    AddLine = function(_, value) rows[#rows + 1] = { value } end,
    AddDoubleLine = function(_, left, right) rows[#rows + 1] = { left, right } end,
}
ItemRefTooltip = { IsForbidden = function() return false end, IsShown = function() return false end }
ns.ItemTips = { RefreshPrices = function() end, GetShownItemID = function() end }
loadAddon(ns, "Core", "Locales", "VendorRejections", "AuctionScanner")
-- Run the scanner's unparented frame independently of the visible auction tab.
local driver, frameTime = mock.frames[#mock.frames], 1 / 60
driver:Show()
function driver:SetScript(event, fn)
    mock.methods.SetScript(self, event, fn)
    if event ~= "OnUpdate" then return end
    if self.ticker then self.ticker:Cancel(); self.ticker = nil end
    if fn then self.ticker = C_Timer.NewTicker(frameTime, function() fn(self, frameTime) end) end
end
loadAddon(ns, "AuctionMarket", "AuctionRefresh", "AuctionQuotes", "AuctionSearch", "AuctionPrices", "CraftingCosts")
-- Start with a selected helper tab; exercise the full tab lifecycle below.
loadAddon(ns, "AuctionHelper")
ns.AuctionHelper.IsShown = function() return AuctionHouseFrame:IsShown() end
ns.AuctionHelper.Refresh = ns.AuctionHelper.RefreshScanButton
ns.AuctionHelper.CreateScanButton(AuctionHouseFrame)
local saved = {}
ns.AuctionPrices.Initialize(saved)
assert(saved.auctionPrices.vendorFinder == nil, "a fresh install must not create the retired option")
saved.auctionPrices.vendorFinder = true
ns.AuctionPrices.Initialize(saved)
assert(saved.auctionPrices.vendorFinder == true, "preserve the old opt-in")
local function open() AuctionHouseFrame:Show(); fire("AUCTION_HOUSE_SHOW") end
local function close() fire("AUCTION_HOUSE_CLOSED"); AuctionHouseFrame:Hide() end
local function auction(id, name, count, buyout, ready)
    return { [1] = name, [3] = count, [10] = buyout, [17] = id, [18] = ready ~= false }
end
local function start()
    advance(901)
    open()
    LitePlusAuctionScanButton.scripts.OnClick()
end
local function price(id, name) return ns.AuctionPrices.GetPrice(id, name) end

open()
assert(replicateCalls == 0, "opening AH must not start a scan")
replicate = { auction(1, "Ore", 20, 500), auction(1, "Ore", 5, 200), auction(1, "Ore", 1, 0),
    auction(2, "Sword of the Bear", 1, 900), auction(2, "Sword of the Eagle", 1, 500), auction(9, "Empty", 0, 900) }
replicate[7] = auction(10, "Flagless ore", 2, 120)
replicate[7][18] = nil
replicate[8] = auction(11, "Partial metadata ore", 2, 140, false)
metadata["item:12:bear"] = { name = "Linked armor of the Bear" }
replicate[9] = auction(12, nil, 1, 800, false)
replicate[9].link = "item:12:bear"
LitePlusAuctionScanButton.scripts.OnClick()
assert(replicateCalls == 1 and not price(1, "Ore"), "manual scan stages data")
fire("REPLICATE_ITEM_LIST_UPDATE")
assert(price(10, "Flagless ore") and price(10, "Flagless ore").price == 60,
    "complete price fields must not wait for optional hasAllInfo")
assert(price(11, "Partial metadata ore").price == 70, "unneeded missing metadata must not block price collection")
assert(price(12, "Linked armor of the Bear").price == 800, "a loaded replicate link can supply the exact missing name")
assert(saved.auctionPrices.lastScanAttempt.status == "complete" and saved.auctionPrices.lastScanAttempt.read == #replicate,
    "a successful scan retains its outcome independently of the cooldown")
assert(price(1, "Ore").price == 25, "lowest buyout is divided by stack size; bid-only is skipped")
assert(price(2, "Sword of the Bear").price == 900 and price(2, "Sword of the Eagle").price == 500, "suffixes stay separate")
assert(ns.AuctionMarket.GetCurrentPrice(2, "Sword of the Bear").price == 900)
assert(not ns.AuctionMarket.GetCurrentPrice(2, "Sword of the Tiger") and not ns.AuctionMarket.GetCurrentPrice(2, "Sword"),
    "bag values cannot fall back to the base ID or a cheaper variant")
local baseSword, anySuffix = ns.AuctionPrices.GetPrice(2, "Sword")
assert(baseSword.price == 500 and anySuffix and not price(9, "Empty"), "gear base fallback is explicitly distinguished from an exact match")
assert(LitePlusAuctionScanButton.text:match("15:00") and not LitePlusAuctionScanButton.enabled, "button cooldown")
advance(61)
assert(LitePlusAuctionScanButton.text:match("13:59"), "cooldown ticks while open")
ns.AuctionPrices.Initialize(saved)
assert(LitePlusAuctionScanButton.text:match("13:59"), "cooldown survives initialization with saved data")
assert(saved.auctionPrices.lastScanAttempt.performance.reads == #replicate, "scan timings survive reinitialization")
names[1] = "Ore"
browse = { { itemKey = key(1), minPrice = 30, totalQuantity = 50 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); advance(0.2)
assert(price(1, "Ore").price == 30, "native browsing refreshes price")
do
    -- Optional fields use MakeItemKey's defaults. Reject unreadable fields
    -- and pet listings before passing arguments to the client.
    local make, calls = C_AuctionHouse.MakeItemKey, 0
    C_AuctionHouse.MakeItemKey = function(...)
        calls = calls + 1
        return make(...)
    end
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", {
        {itemKey={itemID=1}, minPrice=30, totalQuantity=1},
        {itemKey={itemID=1,itemLevel=secret}, minPrice=1, totalQuantity=1},
        {itemKey={itemID=1,itemSuffix=false}, minPrice=1, totalQuantity=1},
        {itemKey={itemID=1,itemLevel=-1}, minPrice=1, totalQuantity=1},
        {itemKey={itemID=1,battlePetSpeciesID=42}, minPrice=1, totalQuantity=1},
    })
    C_AuctionHouse.MakeItemKey = make
    assert(calls==1 and price(1,"Ore").price==30)
end
commodities[1] = { { quantity = 3, unitPrice = 40 }, { quantity = 10, unitPrice = 35 } }
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1); advance(0.2)
assert(price(1, "Ore").price == 35, "commodity search minimum ignores sort order")
commodities[1] = { { quantity = 1, unitPrice = 70 } }; fullCommodities = false
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1); advance(0.2)
assert(price(1, "Ore").price == 35, "partial detail results do not replace a known minimum")
fullCommodities = true
names[21], names[22] = "Sword of the Bear", "Sword of the Eagle"
itemResults[2] = { { itemKey = { itemID = 2, itemSuffix = 21 }, quantity = 1, buyoutAmount = 700 },
    { itemKey = { itemID = 2, itemSuffix = 22 }, quantity = 1, buyoutAmount = 400 },
    { itemKey = { itemID = 2, itemSuffix = 21 }, quantity = 1, bidAmount = 1 } }
fire("ITEM_SEARCH_RESULTS_UPDATED", key(2)); advance(0.2)
assert(price(2, "Sword of the Bear").price == 700, "native item detail updates the actual suffix, not bid-only rows")
do
    local records = saved.auctionPrices.markets["1:PvE:Alliance:enUS"].prices
    assert(records["2:Sword of the Bear"].price == 900, "an unconfirmed tooltip price must not replace the saved quote")
    names[2] = "Sword"
    fire("ITEM_DATA_LOAD_RESULT", 2, true)
    names[2] = nil
    assert(records["2:Sword of the Bear"].price == 700, "confirmed search prices survive the next close")
end

replicate = { auction(2, nil, 1, 1, false) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE")
close(); advance(70)
assert(price(1, "Ore").price == 35, "closing AH discards partial scan and pending callbacks")
assert(saved.auctionPrices.lastScanAttempt.status == "cancelled", "closing during a scan records the interruption")
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(61)
assert(price(1, "Ore").price == 35 and price(2, "Sword of the Bear").price == 700,
    "missing suffix data preserves unrelated prices and previous exact variants")
local attempt = saved.auctionPrices.lastScanAttempt
assert(attempt.status == "partial" and attempt.total == 1 and attempt.read == 0 and attempt.unread == 1
    and attempt.reason == "item_name" and attempt.itemID == 2 and attempt.baseItems == 1,
    "missing suffix data still saves the base quote and its diagnostic")
assert(attempt.phase == "item_names" and attempt.visited == 1 and attempt.pending == 0 and attempt.skipped == 1,
    "diagnostics identify unread names after the bounded final pass")
assert(LitePlusAuctionScanButton.text:match("Partly updated"), "partial variant coverage is visibly different from full coverage")
replicate = { auction(1, nil, 1, 80, false) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE")
replicate[1][1], replicate[1][18] = "Ore", true
advance(1)
assert(price(1, "Ore").price == 80, "cold item data is retried")

replicate = {}
frameTime = 1 / 144
for i = 1, 1001 do replicate[i] = auction(1, "Ore", 1, 90) end
start()
assert(not driver.scripts.OnUpdate, "waiting for the server does not need frame updates")
fire("REPLICATE_ITEM_LIST_UPDATE")
assert(ns.AuctionScanner.GetProgress() == 1000, "fast reads still have a fixed upper bound")
driver.scripts.OnUpdate(driver, frameTime)
assert(ns.AuctionScanner.GetProgress() == 1000, "reply and update in one frame share a single budget")
assert(price(1, "Ore").price == 80, "first batch does not publish partial snapshot")
advance(frameTime)
assert(price(1, "Ore").price == 90, "the next frame can publish before the old 10 ms delay")
assert(not driver.scripts.OnUpdate, "finish detaches the frame driver")
do
    local stats = saved.auctionPrices.lastScanAttempt.performance
    assert(stats.batches == 2 and stats.reads == 1001 and stats.firstPassBatches == 2 and stats.budgetBatches == 0)
    assert(math.abs(stats.firstPassMs - frameTime * 1000) < 0.01 and math.abs(stats.maxGapMs - frameTime * 1000) < 0.01)
    assert(stats.budgetMs == 6 and stats.sampleEvery == 97 and stats.sampleReads == 11 and stats.sampleListingCalls == 11)
    assert(stats.baseKeysBuilt == 1 and stats.listingCalls == 1001)
    assert(not stats.sampleLinkCalls and not stats.sampleTypeCalls, "cached materials skip link and type lookups")
    assert(stats.saveMs == 0 and stats.publishMs == 0 and stats.workMs == 0, "timer waits are not active work")
    for _, value in pairs(stats) do assert(type(value) == "number", "only aggregate numbers belong in saved statistics") end
end
frameTime = 1 / 60

-- Charge distinct costs to the real read path. Rows 1 and 98 sample gear,
-- row 2 is unsampled gear and row 195 is a sampled bid-only listing.
do
    local precise, micros, calls = GetTimePreciseSec, 0, {}
    local function measure(owner, method, cost)
        local original = owner[method]
        owner[method] = function(...)
            micros = micros + cost
            calls[method] = (calls[method] or 0) + 1
            return original(...)
        end
        return function() owner[method] = original end
    end
    local armor = auction(7115, "Sample armor", 1, 450)
    names[7115] = armor[1]
    replicate = {}
    for i = 1, 195 do replicate[i] = auction(1, "Ore", 1, 0) end
    replicate[1], replicate[2], replicate[98] = armor, armor, armor
    start()
    function GetTimePreciseSec() return GetTime() + micros / 1000000 end
    local restore = {
        measure(C_AuctionHouse, "GetReplicateItemInfo", 1), measure(C_AuctionHouse, "GetReplicateItemLink", 2),
        measure(C_Item, "GetItemInfoInstant", 3), measure(C_Item, "GetItemNameByID", 4),
        measure(C_Item, "GetItemInfo", 5), measure(ns.AuctionQuotes, "AddScanPrice", 6),
    }
    fire("REPLICATE_ITEM_LIST_UPDATE")
    for _, reset in ipairs(restore) do reset() end
    GetTimePreciseSec = precise
    local stats = saved.auctionPrices.lastScanAttempt.performance
    assert(calls.GetReplicateItemInfo == 195 and calls.GetReplicateItemLink == 3 and calls.GetItemInfoInstant == 4
        and calls.GetItemNameByID == 6 and calls.GetItemInfo == 3 and calls.AddScanPrice == 3, "sampling never rereads data")
    assert(stats.sampleReads == 3 and stats.sampleListingCalls == 3 and stats.sampleLinkCalls == 2
        and stats.sampleTypeCalls == 1 and stats.sampleLinkIDCalls == 2 and stats.sampleNameCalls == 4
        and stats.sampleInfoCalls == 2 and price(7115, armor[1]).price == 450)
    local function near(ms, us) return math.abs(ms * 1000 - us) < 0.01 end
    assert(near(stats.sampleListingMs, 3) and near(stats.sampleLinkMs, 4) and near(stats.sampleTypeMs, 3)
        and near(stats.sampleLinkIDMs, 6) and near(stats.sampleNameMs, 16) and near(stats.sampleInfoMs, 10))
    assert(near(stats.sampleApiMs, 42) and near(stats.sampleLuaMs, 12) and near(stats.sampleQuoteMs, 54))
    assert(stats.sampleBaseCalls == 2 and stats.sampleVariantCalls == 2 and stats.sampleOfferCalls == 2)
end

-- Only a matching full name, link and known seller can avoid rereading a
-- listing. A newly known seller or a different suffix needs fresh fields.
do
    local id, bear, owl = 7116, "Elmo of the Bear", "Elmo of the Owl"
    local first, second = "item:7116:bear", "item:7116:owl"
    names[id], names[first], names[second] = "Elmo", bear, owl
    local function pending(price, seller)
        local row = auction(id, bear, 1, price, false)
        row[15], row.link = seller, ""
        return row
    end
    local list, get, calls = ns.ShoppingList, C_AuctionHouse.GetReplicateItemInfo, 0
    ns.ShoppingList = { GetTrackedItems = function() return { [id] = true } end }
    C_AuctionHouse.GetReplicateItemInfo = function(index) calls = calls + 1; return get(index) end
    replicate = { pending(50), pending(80, "Other-TestRealm"), pending(60, "Seller-TestRealm"),
        pending(100, "Other-TestRealm") }
    for i = 5, 97 do replicate[i] = auction(1, "Ore", 1, 90) end
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(select(3, ns.AuctionScanner.GetProgress()) == 4)
    for i = 1, 4 do replicate[i].link, replicate[i][18] = first, true end
    replicate[1][15] = "Seller-TestRealm"
    replicate[2][1], replicate[2].link = owl, second
    fire("ITEM_DATA_LOAD_RESULT", id, true); advance(0.1)
    C_AuctionHouse.GetReplicateItemInfo = get
    local stats = saved.auctionPrices.lastScanAttempt.performance
    assert(calls == 99 and stats.listingCalls == calls and stats.reuseAttempts == 3 and stats.reusedListings == 2
        and stats.reads == 101 and stats.retryReads == 4)
    assert(stats.sampleReads == 2 and stats.sampleListingCalls == 1 and stats.sampleVariantCalls == 1)
    assert(price(id, bear).price == 50 and price(id, owl).price == 80)
    assert(ns.AuctionMarket.Cost(id, 2) == 180 and not ns.AuctionMarket.Cost(id, 3))
    local offers = {}
    for _, entry in ipairs(ns.AuctionPrices.GetGearSnapshot().rows) do offers[entry.link] = entry.price end
    assert(offers[first] == 100 and offers[second] == 80)
    local wrong = pending(20, "Other-TestRealm")
    replicate = { wrong, auction(id, bear, 1, 70) }
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    wrong.link, wrong[18] = "item:7117:bear", true
    names[wrong.link] = bear
    fire("ITEM_DATA_LOAD_RESULT", id, true); advance(2.1)
    local failed = saved.auctionPrices.lastScanAttempt
    assert(failed.status == "partial" and failed.performance.reusedListings == 0 and failed.performance.finalReads == 1)
    assert(price(id, bear).price == 50 and not ns.AuctionMarket.Cost(id, 1)
        and #ns.AuctionPrices.GetGearSnapshot().rows == 0, "a mismatched link cannot confirm this item's other offers")
    ns.ShoppingList = list
    ns.AuctionMarket.SyncTracked()
end

-- A fault in a later frame must surface once, without advancing past the
-- failed listing or publishing the partial snapshot.
do
    local get, previous = C_AuctionHouse.GetReplicateItemInfo, price(1, "Ore")
    replicate = {}
    for i = 1, 1002 do replicate[i] = auction(1, "Ore", 1, 1) end
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    C_AuctionHouse.GetReplicateItemInfo = function() error("simulated listing fault") end
    local ok, err = pcall(advance, 0.1)
    C_AuctionHouse.GetReplicateItemInfo = get
    assert(not ok and err:find("simulated listing fault", 1, true) and not driver.scripts.OnUpdate)
    advance(61)
    assert(not ns.AuctionScanner.IsActive() and saved.auctionPrices.lastScanAttempt.status == "timeout"
        and price(1, "Ore") == previous)
end

-- A large valid response can arrive late and still be making steady progress
-- when the old request-to-finish 60-second deadline would discard it.
replicate = {}
local largeRow = auction(7010, "Large scan ore", 1, 100)
for i = 1, 200000 do replicate[i] = largeRow end
do
    -- Simulate 16 microseconds of API work per listing, independent of the timer queue.
    local precise, get, reads = GetTimePreciseSec, C_AuctionHouse.GetReplicateItemInfo, 0
    local commit, publish, extra = ns.AuctionQuotes.Commit, ns.AuctionMarket.FinishScan, 0
    function GetTimePreciseSec() return GetTime() + reads / 62500 + extra end
    C_AuctionHouse.GetReplicateItemInfo = function(index)
        reads = reads + 1
        return get(index)
    end
    ns.AuctionQuotes.Commit = function(...) extra = extra + 0.012; return commit(...) end
    ns.AuctionMarket.FinishScan = function(...) extra = extra + 0.003; return publish(...) end
    start(); advance(55); fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(reads == 376, "stop at the first group crossing the 6 ms budget")
    advance(6)
    assert(ns.AuctionScanner.IsActive() and not price(7010, "Large scan ore"),
        "a large scan must continue beyond 60 seconds while batches are progressing")
    advance(10)
    GetTimePreciseSec, C_AuctionHouse.GetReplicateItemInfo = precise, get
    ns.AuctionQuotes.Commit, ns.AuctionMarket.FinishScan = commit, publish
    local stats = saved.auctionPrices.lastScanAttempt.performance
    assert(stats.reads == 200000 and stats.batches == math.ceil(200000 / 376) and stats.budgetBatches == stats.batches - 1)
    assert(math.abs(stats.workMs - 3200) < 0.01 and math.abs(stats.maxBatchMs - 6.016) < 0.01)
    assert(math.abs(stats.scanMs - stats.workMs - (stats.batches - 1) * frameTime * 1000) < 0.01)
    assert(stats.sampleReads == math.ceil(reads / 97) and stats.sampleListingCalls == stats.sampleReads)
    assert(math.abs(stats.sampleListingMs - stats.sampleReads * 0.016) < 0.001)
    assert(math.abs(stats.saveMs - 12) < 0.01 and math.abs(stats.publishMs - 3) < 0.01)
end
assert(price(7010, "Large scan ore") and price(7010, "Large scan ore").price == 100,
    "the complete large snapshot is committed after its last batch")
local largeAttempt = saved.auctionPrices.lastScanAttempt
assert(largeAttempt.received - largeAttempt.started == 55 and largeAttempt.visited == 200000 and largeAttempt.pending == 0,
    "diagnostics separate server wait from local work")
replicate = {}
local coldRow = auction(7011, nil, 1, 101)
for i = 1, 50000 do replicate[i] = coldRow end
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(1.5)
assert(ns.AuctionScanner.GetProgress() == #replicate, "names arrive during grace after all rows have been visited")
coldRow[1] = "Loaded large scan ore"
advance(7)
assert(saved.auctionPrices.lastScanAttempt.status == "complete"
    and saved.auctionPrices.lastScanAttempt.performance.finalReads == 50000)
assert(price(7011, coldRow[1]) and price(7011, coldRow[1]).price == 101,
    "large pending queues drain in batches as soon as their names become readable")
assert(not requests[7011], "a missing auction name alone must not request cached data")

do
    local cached, checks = C_Item.IsItemDataCachedByID, 0
    C_Item.IsItemDataCachedByID = function(id) checks=checks+1; return cached(id) end
    local armor = auction(7106,nil,1,211,false)
    replicate = {armor,armor,armor}
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    C_Item.IsItemDataCachedByID = cached
    assert(checks==1 and not requests[7106], "cached listings share a single check per ID")
    armor[1] = "Cached armor"
    fire("ITEM_DATA_LOAD_RESULT",7106,true)
    advance(0.1)
    assert(price(7106,"Cached armor").price==211, "cached listings still listen for late auction links")
end

local originalRequest = C_Item.RequestLoadItemDataByID
local originalCached = C_Item.IsItemDataCachedByID
-- Gear data can become available while the scan still has thousands of other
-- rows to visit. Read the matching rows while loaded, without publishing early.
do
    local id, other = 7101, 7102
    local get, reads = C_AuctionHouse.GetReplicateItemInfo, {}
    C_AuctionHouse.GetReplicateItemInfo = function(index)
        reads[index] = (reads[index] or 0) + 1
        return get(index)
    end
    C_Item.IsItemDataCachedByID = function() return false end
    local function listening()
        for _, frame in ipairs(mock.frames) do
            if frame.events.ITEM_DATA_LOAD_RESULT then return true end
        end
        return false
    end
    local ore = auction(1, "Ore", 1, 100)
    replicate = { auction(id, nil, 1, 900, false), auction(other, nil, 1, 80, false),
        auction(id, nil, 1, 300, false), auction(id, nil, 1, 700, false) }
    for i = 5, 25000 do replicate[i] = ore end
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(requests[id] == 1 and requests[other] == 1, "request a cold ID once, even with multiple listings")
    fire("ITEM_DATA_LOAD_RESULT", secret, true)
    fire("ITEM_DATA_LOAD_RESULT", other, secret)
    fire("ITEM_DATA_LOAD_RESULT", other, false)
    fire("ITEM_DATA_LOAD_RESULT", 200000, true)
    replicate[1][1], replicate[3][1], replicate[4][1] = "Bear", "Eagle", "Bear"
    fire("ITEM_DATA_LOAD_RESULT", id, true)
    fire("ITEM_DATA_LOAD_RESULT", id, true)
    advance(0.05)
    assert(reads[0] == 2 and reads[2] == 2 and reads[3] == 2 and reads[1] == 1,
        "a successful item event must promptly reread only its own listings, exactly once")
    local cursor, total, pending = ns.AuctionScanner.GetProgress()
    assert(cursor < total and pending == 1 and not price(id, "Bear"), "loaded rows stay staged until the scan finishes")
    replicate[1][1], replicate[3][1], replicate[4][1] = nil, nil, nil
    advance(1)
    assert(requests[id] == 1 and requests[other] > 1, "only unresolved IDs need load retries")
    replicate[2][1] = "Other"
    fire("ITEM_DATA_LOAD_RESULT", other, true)
    advance(0.05)
    local result = saved.auctionPrices.lastScanAttempt
    assert(not ns.AuctionScanner.IsActive() and result.status == "complete" and result.read == total
        and result.pending == 0 and result.skipped == 0 and not listening(), "the last event can finish the scan during grace")
    assert(price(id, "Bear").price == 700 and price(id, "Eagle").price == 300 and price(other, "Other").price == 80)
    advance(3)
    assert(reads[0] == 2 and reads[1] == 2 and reads[2] == 2 and reads[3] == 2, "resolved rows must skip the final pass")

    -- An event with hundreds of rows must neither run them in the callback
    -- nor displace any of the new rows in a cheap batch.
    reads, replicate = {}, {}
    local burst = auction(7107, nil, 1, 600, false)
    for i = 1, 5000 do replicate[i] = i <= 800 and burst or ore end
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(ns.AuctionScanner.GetProgress() == 1000)
    burst[1] = "Burst armor"
    fire("ITEM_DATA_LOAD_RESULT", 7107, true)
    assert(reads[799] == 1 and requests[7107] == 1)
    advance(0.02)
    local visited, _, waiting = ns.AuctionScanner.GetProgress()
    assert(visited == 2000 and waiting == 550 and not price(7107, burst[1]))
    advance(0.1)
    local mixed = saved.auctionPrices.lastScanAttempt.performance
    assert(mixed.firstPassBatches == 5 and mixed.batches == 5 and mixed.reads == 5800
        and mixed.retryReads == 800 and mixed.finalReads == 0 and price(7107, burst[1]).price == 600)
    assert(mixed.sampleReads == math.ceil(5800 / 97), "retries participate in the same sampling sequence")
    for i = 0, 4999 do assert(reads[i] == (i < 800 and 2 or 1)) end

    -- A cancelled grace-period retry still respects the retry cap.
    reads, replicate = {}, {}
    local many = auction(7103, nil, 1, 600, false)
    for i = 1, 800 do replicate[i] = many end
    start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(0.1)
    assert(not driver.scripts.OnUpdate, "waiting for names does not poll on each frame")
    many[1] = "Delayed armor"
    fire("ITEM_DATA_LOAD_RESULT", 7103, true)
    assert(select(3, ns.AuctionScanner.GetProgress()) == 800 and requests[7103] == 1)
    advance(0.02)
    assert(select(3, ns.AuctionScanner.GetProgress()) == 550 and not price(7103, many[1]))
    close(); advance(3); fire("ITEM_DATA_LOAD_RESULT", 7103, true)
    assert(not listening() and not price(7103, many[1]) and saved.auctionPrices.lastScanAttempt.pending == 550,
        "closing while loaded groups are queued discards the scan and its callbacks")
    assert(saved.auctionPrices.lastScanAttempt.performance.retryReads == 250)
    assert(not driver.scripts.OnUpdate, "a cancelled retry cannot keep the driver running")

    -- A large queue can straddle the grace deadline. Final reads only visit
    -- the remaining rows, even if they were already queued by a load event.
    reads = {}
    many[1] = nil
    start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(1.975)
    many[1] = "Late burst armor"
    fire("ITEM_DATA_LOAD_RESULT", 7103, true)
    advance(0.1)
    local late = saved.auctionPrices.lastScanAttempt.performance
    assert(late.retryReads == 250 and late.finalReads == 550 and late.reads == 1600)
    assert(price(7103, many[1]).price == 600 and not listening())
    for i = 0, 799 do assert(reads[i] == 2) end

    -- A synchronous success need not mean that replicate links are ready.
    -- Neither duplicate rows nor the notification may restart the retry clock.
    local early = auction(7104, nil, 1, 350, false)
    replicate = { early, early, early }
    C_Item.RequestLoadItemDataByID = function(itemID)
        originalRequest(itemID)
        fire("ITEM_DATA_LOAD_RESULT", itemID, true)
    end
    start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(0.1)
    assert(requests[7104] == 1 and select(3, ns.AuctionScanner.GetProgress()) == 3,
        "synchronous load events must not generate a request per listing")
    early[1] = "Late link"
    advance(1)
    assert(requests[7104] == 2 and not ns.AuctionScanner.IsActive(),
        "an early success cannot stop retries while the item is still uncached")
    assert(price(7104, early[1]).price == 350 and saved.auctionPrices.lastScanAttempt.read == 3 and not listening(),
        "a later load result must resolve every remaining listing once")
    C_Item.RequestLoadItemDataByID = originalRequest
    local tail = auction(7105, nil, 1, 500, false)
    replicate = { tail, tail, tail }
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    fire("ITEM_DATA_LOAD_RESULT", 7105, true); advance(0.1)
    tail[1] = "Final pass"
    advance(2)
    assert(price(7105, tail[1]).price == 500 and saved.auctionPrices.lastScanAttempt.read == 3,
        "unresolved rows still get a final pass without a second notification")
    C_AuctionHouse.GetReplicateItemInfo = get
    C_Item.IsItemDataCachedByID = originalCached
    realPrint("PASS: load events share a time budget with new rows and keep the final pass")
end

local retryRow = auction(7012, nil, 1, 102)
C_Item.IsItemDataCachedByID = function(id)
    if id == 7012 then return retryRow[1] ~= nil end
    return originalCached(id)
end
C_Item.RequestLoadItemDataByID = function(id)
    originalRequest(id)
    if id == 7012 and requests[id] >= 2 then retryRow[1] = "Retried item" end
end
replicate = { retryRow }
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(3)
assert(price(7012, "Retried item") and price(7012, "Retried item").price == 102,
    "missing item data requests are retried within the short grace period")
C_Item.RequestLoadItemDataByID = originalRequest
C_Item.IsItemDataCachedByID = originalCached

-- A late item behind a large unresolved queue must get its load retry before
-- its listing is reached by the final pass, rather than only during that pass.
local blockedRow = auction(7013, nil, 1, 103)
local lateRow = auction(7014, nil, 1, 104)
C_Item.IsItemDataCachedByID = function(id)
    if id == 7013 then return false end
    if id == 7014 then return lateRow[1] ~= nil end
    return originalCached(id)
end
C_Item.RequestLoadItemDataByID = function(id)
    originalRequest(id)
    if id == 7014 and requests[id] >= 2 then lateRow[1] = "Late queued item" end
end
replicate = {}
for i = 1, 50000 do replicate[i] = blockedRow end
replicate[50001] = lateRow
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(10)
assert(price(7014, "Late queued item") and price(7014, "Late queued item").price == 104,
    "load retries must reach items behind a large pending-listing queue")
local stoppedRequests = requests[7013]
advance(2)
assert(requests[7013] == stoppedRequests, "metadata retries stop after scan finalization")
replicate = { blockedRow }
do
    start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(0.2)
    local visited, total, pending = ns.AuctionScanner.GetProgress()
    assert(visited == 1 and total == 1 and pending == 1)
    close()
    assert(not ns.AuctionScanner.IsActive() and saved.auctionPrices.lastScanAttempt.pending == 1)
    for _, timer in ipairs(clock.pending) do assert(timer.cancelled, "closing must cancel all scan timers") end
end
stoppedRequests = requests[7013]
advance(1)
assert(requests[7013] == stoppedRequests, "closing the AH also stops active metadata retries")
C_Item.RequestLoadItemDataByID = originalRequest
C_Item.IsItemDataCachedByID = originalCached

replicate = { auction(7500, "Ready trickle item", 1, 120) }
for i = 1, 8 do
    local row, label = auction(7500 + i, nil, 1, 121), "Slow name " .. i
    replicate[#replicate + 1] = row
    -- Schedule after starting below, so the manual-scan cooldown advance does
    -- not load every name before the scan.
    row.readyName, row.delay = label, i * 0.5
end
start(); fire("REPLICATE_ITEM_LIST_UPDATE")
for _, row in ipairs(replicate) do
    if row.delay then C_Timer.NewTimer(row.delay, function() row[1] = row.readyName end) end
end
advance(3)
assert(saved.auctionPrices.lastScanAttempt.status == "partial"
    and saved.auctionPrices.lastScanAttempt.finished - saved.auctionPrices.lastScanAttempt.started <= 3,
    "a trickle of arriving names must not extend finalization indefinitely")

do
    local function missingNames(count)
        replicate = {}
        for i = 1, count do replicate[i] = auction(810000 + i, nil, 1, i + 100) end
        start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    end
    missingNames(63)
    advance(2.1)
    local stats = saved.auctionPrices.lastScanAttempt.performance
    assert(stats.nameIDsAtGrace == 63 and stats.extraGraceMs == 0 and stats.finalReads == 63)

    missingNames(64)
    replicate[1][1] = "Visible at two seconds"
    advance(2.1)
    assert(select(3, ns.AuctionScanner.GetProgress()) == 63 and not driver.scripts.OnUpdate)
    replicate[1][1] = nil
    for i = 2, 64 do
        replicate[i][1] = "Late armor " .. i
        fire("ITEM_DATA_LOAD_RESULT", 810000 + i, true)
    end
    advance(0.1)
    stats = saved.auctionPrices.lastScanAttempt.performance
    assert(stats.extraGraceMs == 1000 and stats.graceReads == 64 and stats.graceResolved == 1)
    assert(stats.lateResolved == 63 and stats.scanMs < 2300 and stats.finalReads == 0)
    assert(price(810001, "Visible at two seconds").price == 101 and not ns.AuctionScanner.IsActive())

    -- Links arriving silently during the extension are picked up once at
    -- the hard deadline. An unresolved item keeps its previous exact quote.
    missingNames(128)
    advance(3.8)
    assert(ns.AuctionScanner.IsActive() and not driver.scripts.OnUpdate)
    for i = 2, 128 do replicate[i][1] = "Silent armor " .. i end
    advance(0.3)
    local attempt = saved.auctionPrices.lastScanAttempt
    stats = attempt.performance
    assert(attempt.status == "partial" and attempt.skipped == 1 and attempt.missingVariants == 1)
    assert(stats.pendingAtGrace == 128 and stats.extraGraceMs == 2000 and math.abs(stats.scanMs - 4000) < 0.01)
    assert(stats.finalReads == 128 and stats.lateResolved == 127 and stats.graceReads == 128)
    assert(price(810002, "Silent armor 2").price == 102 and price(810001, "Visible at two seconds").price == 101)

    -- The extra check is frame-bounded. Item events may preempt unvisited
    -- groups, but no listing should be counted a second time.
    missingNames(355)
    advance(2.001)
    assert(driver.scripts.OnUpdate and ns.AuctionScanner.IsActive())
    for i = 1, 355 do
        replicate[i][1] = "Loaded armor " .. i
        fire("ITEM_DATA_LOAD_RESULT", 810000 + i, true)
    end
    advance(0.1)
    stats = saved.auctionPrices.lastScanAttempt.performance
    assert(stats.graceReads == 250 and stats.reads == 355 + 250 + 355 and stats.lateResolved == 355)
    assert(saved.auctionPrices.lastScanAttempt.status == "complete" and not driver.scripts.OnUpdate)
    missingNames(128)
    advance(2.2); close(); advance(3)
    assert(saved.auctionPrices.lastScanAttempt.status == "cancelled" and not driver.scripts.OnUpdate)
    assert(price(810002, "Loaded armor 2").price == 102)
    open()
    realPrint("PASS: distinct item grace, early completion, bounded silent retries and cancellation")
end

-- Reproduce the live market's shape: about 270k listings with tens of thousands
-- still missing names at the tail. The useful prices must not wait for minutes.
names[7021], names[70210] = "Base armor", "Preserved variant"
local preservedKey = key(7021)
preservedKey.itemSuffix = 70210
browse = { { itemKey = preservedKey, minPrice = 25, totalQuantity = 1 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
local lastFullScan = saved.auctionPrices.markets["1:PvE:Alliance:enUS"].lastScan
replicate = {}
local readyRow = auction(7020, "Ready ore", 1, 100)
local missingRow = auction(7021, nil, 1, 1)
for i = 1, 220000 do replicate[i] = readyRow end
replicate[220001] = auction(7021, "Preserved variant", 1, 999)
for i = 220002, 269382 do replicate[i] = missingRow end
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(30)
local partial = saved.auctionPrices.lastScanAttempt
assert(partial.status == "partial" and partial.visited == 269382 and partial.skipped == 49381,
    "large unresolved tails finish with an explicit partial result")
assert(partial.performance.extraGraceMs == 0, "one repeated item cannot extend the deadline")
assert(partial.saved == 2 and partial.baseItems == 2 and partial.excludedItems == 0 and partial.missingVariants == 1
    and price(7020, "Ready ore").price == 100, "both base minima survive missing suffix data")
assert(price(7021, "Preserved variant").price == 25,
    "an unread cheaper listing prevents replacing any old variants of the same itemID")
local unknownVariant, unclassified = ns.AuctionPrices.GetPrice(7021, "Another variant")
assert(unknownVariant.price == 1 and unclassified, "unresolved gear retains its ID-based reference quote")
assert(saved.auctionPrices.markets["1:PvE:Alliance:enUS"].lastScan == lastFullScan,
    "a partial scan does not claim to be the last complete scan")
assert(LitePlusAuctionScanButton.text:match("Partly updated"), "partial success is distinct from both complete and failed scans")
realPrint("Large unresolved-tail replay: " .. partial.visited .. " visited, " .. partial.skipped .. " skipped; other prices saved.")

start(); advance(61)
assert(saved.auctionPrices.lastScanAttempt.status == "timeout" and saved.auctionPrices.lastScanAttempt.phase == "response",
    "a server that never responds still times out")
assert(not saved.auctionPrices.lastScanAttempt.performance, "a missing response has no local scan timing")

replicate = { auction(1, nil, 1, 100, false) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE")
browse = { { itemKey = key(1), minPrice = 120, totalQuantity = 1 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); advance(1.1)
replicate[1][1], replicate[1][18] = "Ore", true
advance(1)
assert(price(1, "Ore").price == 120, "older snapshot does not overwrite concurrent native search")

local reviewFailures = {}
local function reviewCheck(condition, message)
    if not condition then reviewFailures[#reviewFailures + 1] = message end
end
local cooldownEnd = saved.auctionPrices.nextScanAt
C_AuctionHouse.ReplicateItems() -- A second addon can attempt a scan while throttled.
reviewCheck(saved.auctionPrices.nextScanAt == cooldownEnd, "a repeated request during cooldown must not restart its timer")

advance(901); open()
names[5] = "Same-second ore"
browse = { { itemKey = key(5), minPrice = 40, totalQuantity = 1 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); advance(0.1)
replicate = { auction(5, names[5], 1, 50) }
LitePlusAuctionScanButton.scripts.OnClick(); fire("REPLICATE_ITEM_LIST_UPDATE")
reviewCheck(price(5, names[5]).price == 50, "a newer scan must replace a search recorded earlier in the same second")

names[3] = "Quick ore"
browse = { { itemKey = key(3), minPrice = 333, totalQuantity = 1 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); close(); advance(0.2)
reviewCheck(price(3, names[3]) and price(3, names[3]).price == 333, "closing immediately after a response must retain that observed quote")
open()
itemResults[4] = { { itemKey = key(4), quantity = 1, buyoutAmount = 250 } }
fire("ITEM_SEARCH_RESULTS_UPDATED", key(4)); advance(0.2)
browse = { { itemKey = key(1), minPrice = 190, totalQuantity = 10 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); advance(0.2)
commodities[1] = { { quantity = 10, unitPrice = 200 } }
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1); advance(0.2)
local observedAt = price(1, "Ore").updated
advance(2)
names[4] = "Delayed recipe"
fire("ITEM_KEY_ITEM_INFO_RECEIVED", 4); advance(0.2)
reviewCheck(price(4, names[4]) and price(4, names[4]).price == 250, "delayed item names must finish the original detail-price update")
reviewCheck(price(1, "Ore").price == 200 and price(1, "Ore").updated == observedAt,
    "a metadata event must not replay stale browse prices or refresh their timestamps")
if #reviewFailures > 0 then error(table.concat(reviewFailures, "\n")) end

local feedbackFailures = {}
local function feedbackCheck(condition, message)
    if not condition then feedbackFailures[#feedbackFailures + 1] = message end
end
names[5001] = "Readable herb"
browse = { { itemKey = key(5001), minPrice = 100, totalQuantity = 1 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
browse = {
    { itemKey = key(5001), minPrice = 120, totalQuantity = 1 },
    { itemKey = key(5002), minPrice = 200, totalQuantity = 1 },
}
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
feedbackCheck(price(5001, names[5001]).price == 120, "one missing name must not block another item's ready quote")
close()
feedbackCheck(price(5001, names[5001]).price == 120, "ready quotes beside missing names must survive closing the AH")
open()
names[6001] = "Paged ore"
browse = { { itemKey = key(6001), minPrice = 30, totalQuantity = 1 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
commodities[6001] = { { quantity = 1, unitPrice = 50 } }
fullCommodities = false
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6001)
feedbackCheck(price(6001, names[6001]).price == 30, "incomplete commodity results retain the previous quote")
fullCommodities = true
fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
feedbackCheck(price(6001, names[6001]).price == 50, "payload-free RECEIVED must finish the observed commodity search")
commodities[6001] = { { quantity = 1, unitPrice = 55 } }
fullCommodities = false
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6001)
commodities[6001][2] = { quantity = 1, unitPrice = 60 }
fullCommodities = true
fire("COMMODITY_SEARCH_RESULTS_ADDED", 6001)
feedbackCheck(price(6001, names[6001]).price == 55, "commodity ADDED must save the newly complete minimum")

do
    local originalCount, reads = C_AuctionHouse.GetNumCommoditySearchResults, 0
    C_AuctionHouse.GetNumCommoditySearchResults = function(id)
        assert(type(id) == "number", "an unkeyed completion must resolve to an observed itemID")
        reads = reads + 1
        return originalCount(id)
    end
    commodities[6001] = { { quantity = 1, unitPrice = 999 } }
    local completed = price(6001, names[6001])
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(reads == 0 and price(6001, names[6001]) == completed, "completed searches leave the pending set")

    -- Two searches can have buffered results at once. A payload-free notification must not mix their IDs.
    names[6002], names[6003] = "Other ore", "Unobserved ore"
    commodities[6001] = { { quantity = 1, unitPrice = 70 } }
    commodities[6002] = { { quantity = 1, unitPrice = 80 } }
    commodities[6003] = { { quantity = 1, unitPrice = 90 } }
    fullCommodities = { [6003] = true }
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6001)
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6002)
    fullCommodities[6002] = true
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(price(6001, names[6001]).price == 55 and price(6002, names[6002]).price == 80 and not price(6003, names[6003]),
        "switching commodities only completes previously observed searches that are ready")
    local second = price(6002, names[6002])
    fullCommodities[6001] = true
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(price(6001, names[6001]).price == 70 and price(6002, names[6002]) == second)

    -- Keep the partial search's observation order across completion and missing-name callbacks.
    fullCommodities = false
    commodities[6001] = { { quantity = 1, unitPrice = 40 } }
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6001)
    advance(1)
    browse = { { itemKey = key(6001), minPrice = 95, totalQuantity = 1 } }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    local newer = price(6001, names[6001])
    fullCommodities = true
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(price(6001, names[6001]) == newer, "a delayed complete search cannot overwrite a newer browse quote")

    fullCommodities = false
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6001)
    replicate = { auction(6001, names[6001], 1, 110) }
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    fullCommodities = true
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(price(6001, names[6001]).price == 110, "a delayed complete search cannot overwrite a newer full scan")

    names[6004] = nil
    commodities[6004] = { { quantity = 1, unitPrice = 60 } }
    fullCommodities = false
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6004)
    fullCommodities = true
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(price(6004, "Late herb").price == 60, "completed commodities do not need a loaded name")
    names[6004] = "Late herb"
    browse = { { itemKey = key(6004), minPrice = 120, totalQuantity = 1 } }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    newer = price(6004, names[6004])
    fire("ITEM_KEY_ITEM_INFO_RECEIVED", 6004)
    assert(price(6004, names[6004]) == newer, "late metadata keeps the original commodity response serial")

    -- An UPDATED event replaces an earlier pending query of the same commodity; ADDED continues it.
    fullCommodities = false
    commodities[6002] = { { quantity = 1, unitPrice = 50 } }
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6002)
    commodities[6002] = { { quantity = 1, unitPrice = 90 } }
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6002)
    fullCommodities = true
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(price(6002, names[6002]).price == 90)
    commodities[6002][2] = { quantity = 1, unitPrice = 85 }
    fire("COMMODITY_SEARCH_RESULTS_ADDED", 6002)
    assert(price(6002, names[6002]).price == 85, "a new appended response can refresh a completed search")

    fullCommodities = false
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6002)
    close(); fullCommodities = true; reads = 0
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED"); open(); fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(reads == 0, "closing clears partial search IDs before another auction session")
    fullCommodities = false
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6002)
    ns.AuctionPrices.SetEnabled(false)
    fullCommodities = true; reads = 0
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    ns.AuctionPrices.SetEnabled(true); fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(reads == 0 and price(6002, names[6002]).price == 85, "disabled searches cannot resume after re-enabling")
    commodities[6002] = { { quantity = 1, unitPrice = 88 } }
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6002)
    assert(price(6002, names[6002]).price == 88)
    C_AuctionHouse.GetNumCommoditySearchResults = originalCount
    realPrint("Passed payload-free commodity completion, paging, switching, observation order and session cleanup.")
end

local getKeyInfo, nameLookups = C_AuctionHouse.GetItemKeyInfo, 0
C_AuctionHouse.GetItemKeyInfo = function(itemKey) nameLookups = nameLookups + 1; return getKeyInfo(itemKey) end
browse = {}
for i = 1, 100 do browse[i] = { itemKey = key(8000 + i), minPrice = i, totalQuantity = 1 } end
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
nameLookups = 0
for i = 1, 100 do names[8000 + i] = "Loaded " .. i; fire("ITEM_KEY_ITEM_INFO_RECEIVED", 8000 + i) end
feedbackCheck(nameLookups == 100, "100 name arrivals should retry only their own items, not reread the whole batch")
C_AuctionHouse.GetItemKeyInfo = getKeyInfo
if #feedbackFailures > 0 then error(table.concat(feedbackFailures, "\n")) end

-- Several auction item keys can map to one itemID/full-name price record.
-- Resolving another part of the same response must preserve its lowest price.
names[9101] = "Shared armor"
local knownKey, delayedKey = key(9100), key(9100)
knownKey.itemSuffix, delayedKey.itemSuffix = 9101, 9102
browse = {
    { itemKey = knownKey, minPrice = 100, totalQuantity = 1 },
    { itemKey = delayedKey, minPrice = 200, totalQuantity = 1 },
}
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(price(9100, "Shared armor").price == 100, "a ready variant is immediately usable")
local batchTime = price(9100, "Shared armor").updated
advance(1)
names[9102] = "Shared armor"
fire("ITEM_KEY_ITEM_INFO_RECEIVED", 9100)
assert(price(9100, "Shared armor").price == 100 and price(9100, "Shared armor").updated == batchTime,
    "a later higher quote from the same response must not replace its minimum")
names[9102], browse[2].minPrice = nil, 80
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
names[9102] = "Shared armor"
fire("ITEM_KEY_ITEM_INFO_RECEIVED", 9100)
assert(price(9100, "Shared armor").price == 80, "a delayed lower quote contributes to the same response minimum")
browse = { { itemKey = knownKey, minPrice = 150, totalQuantity = 1 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(price(9100, "Shared armor").price == 150, "a genuinely newer response can raise the cached price")
assert(not saved.auctionPrices.markets["1:PvE:Alliance:enUS"].prices["9100:Shared armor"],
    "a permanently missing base name permits tooltip references only")

-- An old unnamed response may resolve after a more recent full scan.
itemResults[7] = { { itemKey = key(7), quantity = 1, buyoutAmount = 600 } }
fire("ITEM_SEARCH_RESULTS_UPDATED", key(7))
replicate = { auction(7, "Late armor", 1, 700) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE")
names[7] = "Late armor"
fire("ITEM_KEY_ITEM_INFO_RECEIVED", 7)
assert(price(7, names[7]).price == 700, "late metadata cannot let an older response overwrite a newer scan")
replicate = {}
start(); fire("REPLICATE_ITEM_LIST_UPDATE")
assert(price(7, names[7]).price == 700, "a valid empty scan retains previous quotes with their original dates")
local retainedAt = price(1, "Ore").updated
names[8] = "Next browse page"
fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = key(8), minPrice = 80, totalQuantity = 1 } })
assert(price(8, names[8]).price == 80 and price(1, "Ore").updated == retainedAt,
    "added browse pages update only newly received quotes")
advance(1)
browse = { { itemKey = key(1), minPrice = 120, totalQuantity = 50 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); advance(0.2)

faction = "Horde"; close(); open()
assert(not price(1, "Ore"), "faction markets are separate")
faction = "Alliance"; locale = "zhCN"; close(); open()
assert(not price(1, "Ore"), "localized full names cannot cross locales")
do
    local zh = {}
    loadAddon(zh, "Locales")
    assert(zh.L.AUCTION_PRICE == "拍卖" and zh.L.AUCTION_ESTIMATE == "拍卖参考价")
end
locale = "enUS"; close(); open()
assert(price(1, "Ore").price == 120, "returning to same market restores cache")
ns.AuctionPrices.SetEnabled(false)
assert(not LitePlusAuctionScanButton.shown and not price(1, "Ore"), "disabled hides UI and prices")
ns.AuctionPrices.Initialize(saved)
assert(not ns.AuctionPrices.IsEnabled(), "saved false remains false")
ns.AuctionPrices.SetEnabled(true)
assert(price(1, "Ore").price == 120, "re-enabling preserves records")

-- Exercise the real ItemTips callbacks with scores disabled and prices enabled.
local beforeVendor, afterVendor, afterItem, afterName, afterLevel
local postCalls = 0
TooltipDataProcessor = {
    AddLinePreCall = function(kind, fn)
        assert(kind ~= Enum.TooltipDataLineType.ItemLevel, "native level must not be intercepted")
        beforeVendor = fn
    end,
    AddLinePostCall = function(kind, fn)
        if kind == Enum.TooltipDataLineType.ItemLevel then afterLevel = fn
        elseif kind == Enum.TooltipDataLineType.ItemName then afterName = fn
        else afterVendor = fn end
    end,
    AddTooltipPostCall = function(_, fn) afterItem = fn; postCalls = postCalls + 1 end,
}
ns.Inventory = { IsEnabled = function() return false end, AddItemTooltip = function() end }
function IsShiftKeyDown() return shift end
function GetMoneyString(amount) return tostring(amount) .. "c" end
C_Container = { GetContainerItemInfo = function() return { stackCount = 20 } end }
Item = { CreateFromItemLink = function() return { ContinueOnItemLoad = function(_, fn) cachedCallback = fn end } end }
metadata["item:1"] = { name = "Ore", vendor = 5 }
metadata["item:2:bear"] = { name = "Sword of the Bear", vendor = 10, binding = 2 }
metadata["item:3"] = { name = "Soulbound", vendor = 5, binding = 1 }
loadAddon(ns, "GearScore", "ItemTips")
saved.showGearScore = false
ns.ItemTips.Initialize(saved)
local replayedLevel
function GameTooltip:AddLineDataText(line)
    replayedLevel = line
    self:AddLine(line.leftText)
end
local function show(link, count, nativeLevel, maxVendor)
    rows = {}
    tooltipData = { type = 0, hyperlink = link, id = C_Item.GetItemInfoInstant(link) }
    tooltipInfo = { getterName = count and "GetBagItem" or "GetHyperlink", getterArgs = count and {0, 1} or {link}, tooltipData = tooltipData }
    tooltipData.lines = { { type = Enum.TooltipDataLineType.ItemName } }
    if nativeLevel then tooltipData.lines[2] = { type = Enum.TooltipDataLineType.ItemLevel } end
    afterName(GameTooltip)
    if nativeLevel then
        local line = type(nativeLevel) == "table" and nativeLevel or { leftText = ITEM_LEVEL:format(60) }
        GameTooltip:AddLineDataText(line)
        afterLevel(GameTooltip)
        GameTooltip:AddLine("Native stats")
    elseif saved.showGearScore then
        GameTooltip:AddLine("Native stats")
    end
    local nativePrice = { price = metadata[link] and metadata[link].vendor, maxPrice = maxVendor }
    local consumed = beforeVendor(GameTooltip, nativePrice)
    if not consumed then
        rows[#rows + 1] = { maxVendor and "Native vendor range" or "Native vendor" }
        afterVendor(GameTooltip, nativePrice)
    end
    afterItem(GameTooltip, tooltipData)
    return consumed
end
shift = false
do
    names[6200] = "Tooltip ore"
    metadata["item:6200"] = { name = names[6200], vendor = 1 }
    browse = { { itemKey = key(6200), minPrice = 30, totalQuantity = 1 } }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    show("item:6200")
    assert(rows[3][1] == "Auction" and rows[3][2] == "30c")
    commodities[6200] = { { quantity = 1, unitPrice = 50 } }
    fullCommodities = false
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6200)
    fullCommodities = true
    fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
    assert(GameTooltip.pending, "the matching tooltip should refresh next update")
    GameTooltip.pending = nil
    show("item:6200")
    assert(rows[3][1] == "Auction" and rows[3][2] == "50c", "the real item-tip callbacks show the completed commodity quote")
end
do
    local oldRef, oldRebuild = ItemRefTooltip, GameTooltip.RebuildFromTooltipInfo
    local function unexpected() error("a price update must not rebuild a tooltip immediately") end
    GameTooltip.RebuildFromTooltipInfo = unexpected
    ItemRefTooltip = {
        IsForbidden = function() return false end, IsShown = function() return true end,
        GetPrimaryTooltipData = function() return { type = 0, id = 6200 } end,
        GetPrimaryTooltipInfo = function() return { getterName = "GetHyperlink", getterArgs = {"item:77001"} } end,
        RebuildFromTooltipInfo = unexpected, RefreshDataNextUpdate = GameTooltip.RefreshDataNextUpdate,
    }
    local function browsePrice(id, amount)
        fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = key(id), minPrice = amount, totalQuantity = 1 } })
    end
    for i = 1, 100 do browsePrice(78000 + i, i) end
    assert(not GameTooltip.pending and not ItemRefTooltip.pending, "unrelated prices must not refresh either tooltip")
    browsePrice(6200, 50)
    assert(GameTooltip.pending and not ItemRefTooltip.pending, "a recipe link must ignore its crafted item's price")
    GameTooltip.pending = nil
    browsePrice(77001, 120)
    assert(not GameTooltip.pending and ItemRefTooltip.pending, "the recipe ID should refresh only the item link")
    ItemRefTooltip.pending = nil
    names[77001] = "Review armor of the Owl"
    fire("ITEM_KEY_ITEM_INFO_RECEIVED", 77001)
    assert(not GameTooltip.pending and ItemRefTooltip.pending, "deferred variant-only write should refresh the open link")
    ItemRefTooltip, GameTooltip.RebuildFromTooltipInfo = oldRef, oldRebuild
    realPrint("PASS: targeted delayed tooltip refresh, independent open links and variant-only writes")
end
assert(show("item:1", true), "native vendor is replaced only when data is readable")
assert(#rows == 3 and rows[1][1] == " " and rows[2][1] == "Vendor" and rows[2][2] == "5c"
    and rows[3][1] == "Auction" and rows[3][2] == "120c", "one spacer and two adjacent price rows")
shift = true; show("item:1", true)
assert(rows[2][2] == "100c" and rows[3][2] == "2400c" and #rows == 4, "Shift uses stack count and shows record time")
do
    -- Forever 71427: Blinding Powder reports 125c each but merchants refuse it.
    -- The observed buyout was 16 silver per stack of 20.
    local powder = {name="Blinding Powder", vendor=125}
    itemClasses[5530],metadata[5530],metadata["item:5530"] = 15,powder,powder
    replicate = {auction(5530,powder.name,20,1600)}
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(price(5530,powder.name).price==80, "a merchant refusal must not suppress the auction quote")
    for _, held in ipairs({false,true}) do
        shift=held
        for _, bag in ipairs({true,false}) do
            show("item:5530",bag)
            assert(rows[2][1]==ns.L.AUCTION_VENDOR and rows[2][2]==ns.L.AUCTION_REJECTED)
            assert(rows[3][2]==(held and bag and "1600c" or "80c"), "the auction quote stays available")
        end
    end
    rows={}
    tooltipData={type=0,hyperlink="item:5530",id=5530,lines={{type=Enum.TooltipDataLineType.ItemName}}}
    tooltipInfo={getterName="GetBagItem",getterArgs={0,1},tooltipData=tooltipData}
    afterItem(GameTooltip,tooltipData)
    assert(rows[2][2]==ns.L.AUCTION_REJECTED and rows[3][2]=="1600c",
        "show the refusal even when Blizzard omits the sell line entirely")
    local getBag=C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo=function() return {stackCount=20,hasNoValue=true} end
    for _,held in ipairs({false,true}) do
        shift=held
        show("item:1",true)
        assert(rows[2][2]==ns.L.AUCTION_REJECTED and rows[3][2]==(held and "2400c" or "120c"))
    end
    C_Container.GetContainerItemInfo=getBag
    rows={}
    tooltipData={type=0,hyperlink="item:1",id=1,lines={{type=Enum.TooltipDataLineType.ItemName}}}
    tooltipInfo={getterName="GetHyperlink",getterArgs={"item:1"},tooltipData=tooltipData}
    afterItem(GameTooltip,tooltipData)
    assert(rows[2][1]=="Auction" and rows[2][2]=="120c", "a missing native sell line cannot create a price")
    realPrint("PASS: refused Blinding Powder, no-value bag slots and missing native sell lines")
end
do
    local rejected = ns.AuctionPrices.IsVendorRejected
    for _, id in ipairs({10940, 17771, 264011, 264160, 19019, 6947, 6950, 226374, 234444, 281300, 8067}) do
        assert(rejected(id), "missing vendor rejection for item " .. id)
    end
    for _, id in ipairs({2589, 2770, 264010, 264161, 8068, secret}) do
        assert(not rejected(id), "unlisted or restricted IDs must not match")
    end

    -- Same name and price, but only the supplied potion carries NO_VENDOR_VALUE.
    metadata["item:118"] = {name="Minor Healing Potion", vendor=5}
    metadata["item:287966"] = {name="Minor Healing Potion", vendor=5, binding=1}
    show("item:118")
    assert(rows[2][2]=="5c" and rows[3][1]=="Auction")
    show("item:287966")
    assert(#rows==2 and rows[2][2]==ns.L.AUCTION_REJECTED)

    metadata["item:17771"] = {name="Elementium Bar",vendor=100000}
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", {{itemKey=key(17771),minPrice=200,totalQuantity=20}})
    shift=true
    show("item:17771",true)
    assert(rows[2][2]==ns.L.AUCTION_REJECTED and rows[3][2]=="4000c")
    shift=false

    -- No numeric price or sell line is required for a known refusal.
    local function noSellLine(id, bag)
        local link="item:"..id
        metadata[link]={name="Shot",vendor=0}
        rows={}
        tooltipData={type=0,hyperlink=link,id=id,lines={{type=Enum.TooltipDataLineType.ItemName}}}
        tooltipInfo={getterName=bag and "GetBagItem" or "GetHyperlink",
            getterArgs=bag and {0,1} or {link},tooltipData=tooltipData}
        afterItem(GameTooltip,tooltipData)
        return rows[2][2]==ns.L.AUCTION_REJECTED
    end
    assert(noSellLine(8067) and not noSellLine(8068), "a zero price alone proves nothing")
    local getBag=C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo=function() return {hasNoValue=true} end
    assert(noSellLine(8068,true) and not noSellLine(8068), "a bag flag is local to its slot")
    C_Container.GetContainerItemInfo=getBag
    realPrint("PASS: vendor rejection IDs, same-name items, zero prices and Shift auction estimates")
end
shift = false; show("item:2:bear")
assert(rows[3][1] == "Auction" and rows[3][2] == "700c", "tooltip exact suffix lookup")
show("item:3")
assert(#rows == 2 and rows[2][1] == "Vendor", "bind-on-pickup items do not claim auctionability")
metadata["item:40004"] = { name = "Unseen", vendor = 1 }
show("item:40004")
assert(rows[3][1] == "Auction" and rows[3][2] == "Unknown", "a missing quote is not an estimate")
local cached = true
C_Item.IsItemDataCachedByID = function() return cached end
cached = false; show("item:1")
assert(#rows == 1 and rows[1][1] == "Native vendor" and cachedCallback, "cold tooltip retains native price")
cached = true; cachedCallback(1, true); show("item:1")
assert(#rows == 3, "cold tooltip eventually gets both prices")
ns.AuctionPrices.SetEnabled(false)
show("item:1")
assert(#rows == 1 and rows[1][1] == "Native vendor", "disabled price feature restores native tooltip")

-- Use the real inventory renderer, first enabled after ItemTips has registered.
Enum.TooltipComparisonMethod.Single = 0
function IsLoggedIn() return false end
EventUtil = { ContinueOnAddOnLoaded = function() end }
local function color(r, g, b)
    return { r = r, g = g, b = b, GetRGB = function() return r, g, b end,
        WrapTextInColorCode = function(_, value) return value end }
end
NORMAL_FONT_COLOR, WHITE_FONT_COLOR = color(1, 0.82, 0), color(1, 1, 1)
LIGHTGRAY_FONT_COLOR, LINK_FONT_COLOR = color(0.75, 0.75, 0.75), color(1, 1, 1)
GREEN_FONT_COLOR, RED_FONT_COLOR = color(0, 1, 0), color(1, 0, 0)
RAID_CLASS_COLORS = { WARRIOR = color(0.78, 0.61, 0.43) }
saved.inventory = { enabled = true, characters = { Test = {
    name = "Test", realm = "PvE", classFile = "WARRIOR", bags = { [0] = { [2] = 1 } }, bankTabs = {},
} } }
loadAddon(ns, "Inventory")
ns.Inventory.Initialize(saved)
function UnitLevel() return 60 end
ITEM_LEVEL = "Item Level %d"
ns.GearWeights = { WARRIOR = {} }
for _, spec in ipairs({ "arms", "fury", "protection" }) do
    ns.GearWeights.WARRIOR[#ns.GearWeights.WARRIOR + 1] = { name = spec, [7] = { str = 1 } }
end
metadata["item:2:bear"].stats = { ITEM_MOD_STRENGTH_SHORT = 20 }
metadata["item:6"] = { name = "Old armor", stats = { ITEM_MOD_STRENGTH_SHORT = 10 } }
C_Item.GetDetailedItemLevelInfo = function() return 60 end
C_Item.GetItemInfoInstant = function(link)
    local id = type(link) == "number" and link or tonumber(link:match("item:(%d+)"))
    return id, nil, nil, "INVTYPE_HEAD", nil, metadata[link] and metadata[link].classID or itemClasses[id] or 4, 0
end
C_Item.GetItemStats = function(link) return metadata[link].stats end
C_PlayerInfo = { CanUseItem = function() return true end }
local equippedLink = "item:6"
C_TooltipComparison = { GetItemComparisonInfo = function() return { item = { hyperlink = equippedLink }, method = 0 } end }
ns.ItemTips.SetEnabled(true)
ns.AuctionPrices.SetEnabled(true)
local function findRow(label)
    for index, row in ipairs(rows) do if row[1] == label then return index end end
end
local function assertLayout(nativeLevel)
    show("item:2:bear", false, nativeLevel)
    local vendor, auctionRow = findRow("Vendor"), findRow("Auction")
    local levelRow, arms, fury, protection = findRow(ITEM_LEVEL:format(60)), findRow("Arms"), findRow("Fury"), findRow("Protection")
    local inventory = findRow("Character inventory")
    assert(vendor and auctionRow == vendor + 1 and rows[vendor - 1][1] == " ", "adjacent prices start the added sections")
    assert(levelRow == 1 and rows[2][1] == "Native stats", "native or supplemental level precedes item stats and prices")
    assert(arms == auctionRow + 2, "scores follow prices with one spacer")
    assert(fury == arms + 1 and protection == fury + 1, "score rows are consecutive")
    assert(inventory == protection + 2 and rows[inventory - 1][1] == " " and #rows == inventory + 1, "inventory is the last section")
    local levels = 0
    for index, row in ipairs(rows) do
        if row[1] == ITEM_LEVEL:format(60) then levels = levels + 1 end
        assert(index == 1 or row[1] ~= " " or rows[index - 1][1] ~= " ", "no doubled section spacers")
    end
    assert(levels == 1, "item level appears exactly once")
end
assertLayout(false)
assertLayout(true)
equippedLink = "item:2:bear"
show("item:2:bear", true)
assert(findRow(ITEM_LEVEL:format(60)) == 1 and findRow("Vendor") and not findRow("Arms")
    and findRow("Character inventory") == findRow("Auction") + 2 and rows[findRow("Auction") + 1][1] == " ",
    "comparing the same item leaves one spacer between prices and inventory")
metadata["item:2:tiger"] = { name = "Sword of the Tiger", vendor = 10, binding = 2, stats = { ITEM_MOD_STRENGTH_SHORT = 25 } }
show("item:2:tiger", true)
assert(rows[findRow("Arms")][2] == "+25%", "same ID with different stats still shows the change")
equippedLink = "item:6"
-- Like the reported consumable: no native level and no equipment scores.
local detailedLevel = C_Item.GetDetailedItemLevelInfo
metadata["item:40004"].classID = 0
C_Item.GetDetailedItemLevelInfo = function(link) return link == "item:40004" and 5 or detailedLevel(link) end
show("item:40004", true)
assert(findRow(ITEM_LEVEL:format(5)) == 1 and findRow("Vendor") > findRow(ITEM_LEVEL:format(5))
    and findRow("Auction") > findRow("Vendor") and not findRow("Arms"),
    "a consumable's supplemental level must appear before prices")
C_Item.GetDetailedItemLevelInfo = detailedLevel
local annotatedLevel = { leftText = "Item Level 60 (preview)", leftColor = color(0.2, 0.8, 1), wrapText = true }
show("item:2:bear", false, annotatedLevel)
assert(replayedLevel == annotatedLevel and findRow(annotatedLevel.leftText) == 1,
    "native level text, color and layout metadata stay in their original place")
assert(not findRow(ITEM_LEVEL:format(60)), "native annotations are not replaced with a second numeric level")
local primaryInfo = tooltipInfo.tooltipData
tooltipInfo.tooltipData = { type = 0, hyperlink = "item:6" }
afterLevel(GameTooltip)
tooltipInfo.tooltipData = primaryInfo
rows = {}
afterItem(GameTooltip, tooltipData)
assert(findRow(ITEM_LEVEL:format(60)), "a nested level does not suppress the primary item's missing level")
cached = false
show("item:2:bear", false, annotatedLevel)
assert(findRow(annotatedLevel.leftText) == 1 and not findRow("Arms"),
    "native level stays in place while item data is loading")
cached = true
local secretLevel = { leftText = secret }
show("item:2:bear", false, secretLevel)
assert(rows[1][1] == secret and not findRow(ITEM_LEVEL:format(60)), "restricted native level stays in place once")
ns.ItemTips.SetEnabled(false)
show("item:2:bear", false, true)
assert(findRow(ITEM_LEVEL:format(60)) == 1 and not findRow("Arms"), "disabled enhancement keeps the native level")
ns.ItemTips.SetEnabled(true)
ns.AuctionPrices.SetEnabled(false)
show("item:2:bear", false, true)
assert(findRow(ITEM_LEVEL:format(60)) == 1 and findRow("Arms") > findRow("Native vendor"),
    "native level stays above prices and scores stay below when auction prices are disabled")
show("item:2:bear")
assert(findRow(ITEM_LEVEL:format(60)) == 1 and findRow("Arms") > findRow("Native vendor"),
    "supplemental level also precedes the native vendor row when auction prices are disabled")
ns.AuctionPrices.SetEnabled(true)
assertLayout(true)
ns.Inventory.SetEnabled(false)
show("item:2:bear")
assert(not findRow("Character inventory") and rows[#rows][1] == "Protection", "disabled inventory leaves no trailing spacer")
ns.Inventory.SetEnabled(true)
assertLayout(false)
assert(postCalls == 1, "inventory toggles do not register independent tooltip callbacks")
ns.AuctionPrices.SetEnabled(false)
ns.ItemTips.SetEnabled(false)
show("item:2:bear")
assert(#rows == 4 and rows[2][1] == " " and rows[3][1] == "Character inventory", "inventory works on its own")
-- Also cover a fresh login where both optional ItemTips features start disabled.
loadAddon(ns, "GearScore", "ItemTips")
ns.ItemTips.Initialize(saved)
show("item:2:bear")
assert(#rows == 4 and rows[3][1] == "Character inventory", "inventory-only initialization still registers the shared renderer")
ns.AuctionPrices.SetEnabled(true)
ns.ItemTips.SetEnabled(true)
assertLayout(false)
ns.ItemTips.Initialize(saved)
assertLayout(true)
metadata["item:20"] = { name = "Recipe: Armor", vendor = 1, classID = 9 }
metadata["item:21"] = { name = "Crafted armor", vendor = 99, stats = { ITEM_MOD_STRENGTH_SHORT = 50 } }
rows = {}
tooltipData = { type = 0, hyperlink = "item:21", id = 20 }
tooltipInfo = { getterName = "GetItemKey", getterArgs = { 20, 0, 0 }, tooltipData = tooltipData }
beforeVendor(GameTooltip, { price = 1 })
afterItem(GameTooltip, tooltipData)
assert(not findRow("Arms"), "recipe browse tips must not show the crafted item's equipment scores")
assert(findRow(ITEM_LEVEL:format(60)) < findRow("Vendor"), "tips without a name callback still add the level before custom prices")
do
    local function renderEntry(getter, args, link, id)
        rows = {}
        tooltipData = { type = 0, hyperlink = link, id = id }
        tooltipInfo = { getterName = getter, getterArgs = args, tooltipData = tooltipData }
        beforeVendor(GameTooltip, { price = metadata[link].vendor })
        afterItem(GameTooltip, tooltipData)
    end
    local function assertPrices(vendor, auction, count)
        local vendorRow = findRow(count and count > 1 and ns.L.AUCTION_STACK:format("Vendor", count) or "Vendor")
        local auctionRow = findRow(count and count > 1 and ns.L.AUCTION_STACK:format("Auction", count) or "Auction")
        assert(vendorRow and rows[vendorRow][2] == vendor .. "c",
            tooltipInfo.getterName .. " vendor: " .. tostring(vendorRow and rows[vendorRow][2]) .. " expected " .. vendor .. "c")
        assert(auctionRow and rows[auctionRow][2] == auction .. "c",
            tooltipInfo.getterName .. " auction: " .. tostring(auctionRow and rows[auctionRow][2]) .. " expected " .. auction .. "c")
    end

    -- The original chat link is the recipe, even when native data links the result.
    names[20], names[21] = metadata["item:20"].name, metadata["item:21"].name
    browse = { { itemKey = key(20), minPrice = 30, totalQuantity = 1 },
        { itemKey = key(21), minPrice = 300, totalQuantity = 1 } }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    local originalLevel = C_Item.GetDetailedItemLevelInfo
    C_Item.GetDetailedItemLevelInfo = function(link) return link == "item:20" and 5 or originalLevel(link) end
    for _, getter in ipairs({ "GetHyperlink", "GetItemKey" }) do
        renderEntry(getter, { getter == "GetHyperlink" and "item:20" or 20 }, "item:21", 20)
        assertPrices(1, 30)
        assert(findRow(ITEM_LEVEL:format(5)) and not findRow(ITEM_LEVEL:format(60)) and not findRow("Arms"),
            getter .. " must use the recipe's level and omit crafted equipment scores")
    end
    C_Item.GetDetailedItemLevelInfo = originalLevel

    -- Preserve suffixes and the equipped item's identity when normalizing the primary link.
    local fullLink = "|cff1eff00|Hitem:2:bear|h[Sword of the Bear]|h|r"
    metadata[fullLink] = metadata["item:2:bear"]
    for _, link in ipairs({ "item:2:bear", fullLink }) do
        renderEntry("GetHyperlink", { link }, "item:21", 2)
        assertPrices(10, 700)
        assert(rows[findRow("Arms")][2] == "+100%", "comparison must retain the equipped item, not the chat link")
    end

    local originalCreate = Item.CreateFromItemLink
    local requested
    Item.CreateFromItemLink = function(self, link) requested = link; return originalCreate(self, link) end
    cached = false
    renderEntry("GetHyperlink", { "item:20" }, "item:21", 20)
    assert(requested == "item:20" and not findRow("Vendor") and not findRow("Arms"),
        "a cold recipe requests recipe data without publishing the crafted item's price or score")
    cached = true
    cachedCallback(20, true)
    renderEntry("GetHyperlink", { "item:20" }, "item:21", 20)
    assertPrices(1, 30)
    Item.CreateFromItemLink = originalCreate

    metadata["item:1"].classID = 7
    local count, mailCalls = 20, 0
    function GetSendMailItem(index)
        assert(index == 1)
        mailCalls = mailCalls + 1
        return "Ore", 1, 1, count
    end
    function GetInboxItem(index, attachment)
        assert(index == 1 and attachment == 1)
        mailCalls = mailCalls + 1
        return "Ore", 1, 1, count
    end
    for _, held in ipairs({ false, true }) do
        shift = held
        for _, entry in ipairs({ { "GetSendMailItem", { 1 } }, { "GetInboxItem", { 1 } },
            { "GetInboxItem", { 1, 1 } }, { "GetBagItem", { 0, 1 } }, { "GetHyperlink", { "item:1" } } }) do
            local before = mailCalls
            renderEntry(entry[1], entry[2], "item:1", 1)
            local multiplier = held and entry[1] ~= "GetHyperlink" and 20 or 1
            assertPrices(5 * multiplier, 120 * multiplier, multiplier)
            assert(held or mailCalls == before, "unshifted tips do not read attachment counts")
        end
    end
    for _, invalid in ipairs({ false, 0, -1, "20", secret }) do
        count = invalid or nil
        for _, getter in ipairs({ "GetSendMailItem", "GetInboxItem" }) do
            renderEntry(getter, { 1 }, "item:1", 1)
            assertPrices(5, 120)
        end
    end
    local before = mailCalls
    renderEntry("GetSendMailItem", { secret }, "item:1", 1)
    assertPrices(5, 120)
    assert(mailCalls == before, "restricted attachment indices must not reach the mail API")
    shift = false

    -- Invalid or restricted original arguments must not reach item APIs unchecked.
    local originalInstant, originalAccess = C_Item.GetItemInfoInstant, canaccesstable
    C_Item.GetItemInfoInstant = function(link)
        assert(not issecretvalue(link), "restricted link passed to item API")
        return originalInstant(link)
    end
    for _, arg in ipairs({ secret, false, "", "spell:123" }) do
        renderEntry("GetHyperlink", { arg }, "item:1", 1)
        assertPrices(5, 120)
    end
    local inaccessible = { "item:21" }
    canaccesstable = function(value) return value ~= inaccessible end
    renderEntry("GetHyperlink", inaccessible, "item:1", 1)
    assertPrices(5, 120)
    C_Item.GetItemInfoInstant = function(link) return link == "item:20" and secret or originalInstant(link) end
    renderEntry("GetHyperlink", { "item:20" }, "item:21", 20)
    assert(not findRow("Vendor") and not findRow("Arms"), "restricted resolved IDs must not publish derived rows")
    C_Item.GetItemInfoInstant, canaccesstable = originalInstant, originalAccess
    realPrint("Passed recipe chat identity, cold recipe loading, suffix/comparison isolation, restricted arguments and mail/bag/chat Shift quantities.")
end
ns.ItemTips.SetEnabled(false)
show("item:1", false, false, 20)
assert(rows[1][1] == "Native vendor range" and not findRow("Vendor"), "native vendor price ranges must not be replaced with a single static value")
assert(not show("item:1", false, false, secret) and not findRow("Vendor"), "leave a restricted price range intact")
metadata["item:1"].vendor = secret
assert(not show("item:1") and rows[1][1] == "Native vendor" and not findRow("Vendor"), "leave a restricted sell price intact")
metadata["item:1"].vendor = 5
local instantBeforeCoverage = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(link)
    local id = type(link) == "number" and link or tonumber(link:match("item:(%d+)"))
    if id == 4872 then return id, nil, nil, "", nil, 15, 0 end
    return instantBeforeCoverage(link)
end
replicate = { auction(4872, nil, 10, 2000, false) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(3)
local eye = ns.AuctionPrices.GetPrice(4872, "蝎眼")
assert(eye and eye.price == 200, "Scorpid Eye must retain its auction price without waiting for an item name")
assert(saved.auctionPrices.lastScanAttempt.baseItems == 1 and saved.auctionPrices.lastScanAttempt.skipped == 0,
    "ordinary unnamed items are fully recorded, not counted as missing variants")
metadata["item:4872"] = { name = "蝎眼", vendor = 10 }
show("item:4872")
assert(findRow("Auction") and rows[findRow("Auction")][2] == "200c", "the real tooltip reads the ID-only Scorpid Eye quote")
C_Item.GetItemInfoInstant = instantBeforeCoverage

metadata["item:7021:new"] = { name = "Unseen suffix", vendor = 1, binding = 2 }
show("item:7021:new")
local fallbackRow = findRow("Auction estimate")
assert(fallbackRow and rows[fallbackRow][2] == "1c" and not findRow("Auction"),
    "an unseen suffix must label the ID-only price as an estimate")
shift = true; show("item:7021:new", true)
assert(rows[fallbackRow][1] == "Auction estimate (20)" and rows[fallbackRow][2] == "20c"
    and rows[fallbackRow + 1][1] == ns.L.AUCTION_PRICE_TIME:format(unknownVariant.updated),
    "Shift keeps the estimate label, stack quantity and ID quote time")
shift = false

do
    local instant = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(id)
        if id==10050 then return id,nil,nil,"INVTYPE_BAG",nil,Enum.ItemClass.Container,Enum.ItemContainerSubclass.Bag end
        if id==22251 then return id,nil,nil,"INVTYPE_BAG",nil,Enum.ItemClass.Container,Enum.ItemContainerSubclass.Herb end
        if id==2101 then return id,nil,nil,"INVTYPE_BAG",nil,Enum.ItemClass.Quiver,0 end
        return instant(id)
    end
    local own = auction(10050, "Mageweave Bag", 1, 800)
    own[14] = "Seller"
    replicate = { own, auction(10050,nil,1,4143,false), auction(10050,"Mageweave Bag",1,6000),
        auction(10050,nil,2,2000), auction(22251,"Herb bag",1,500), auction(2101,"Quiver",1,750) }
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    local bags = ns.AuctionPrices.GetGearSnapshot().rows
    assert(#bags==1 and bags[1].bag and bags[1].id==10050 and bags[1].price==4143,
        "only single general-purpose bags from other sellers belong in the gear snapshot")
    assert(price(10050,"Mageweave Bag").price==800 and price(22251,"Herb bag").price==500)
    assert(not requests[10050] and not ns.AuctionScanner.IsActive(), "bag names must not delay a full scan")
    C_Item.GetItemInfoInstant = instant
end

-- Forever can provide a full localized name on only one side of a replicate row.
do
    local id, base = 8178, "训练用剑"
    local strength, eagle = "力量之训练用剑", "雄鹰之训练用剑"
    local plain, bonus = "item:8178", "item:8178::::::::::::1:12732"
    names[id], names[plain], names[bonus] = base, base, strength
    metadata[plain] = { name = base, vendor = 5, binding = 2 }
    metadata[bonus] = { name = base, vendor = 5, binding = 2 }
    replicate = { auction(id, strength, 1, 900), auction(id, eagle, 1, 500),
        auction(id, base, 1, 1100), auction(id, nil, 1, 1000) }
    replicate[1].link, replicate[2].link = plain, plain
    replicate[3].link, replicate[4].link = bonus, bonus
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    local exact, fallback = price(id, strength)
    assert(exact.price == 900 and not fallback and price(id, eagle).price == 500,
        "two full listing names must not collapse onto the plain link's price")
    assert(price(id, base).price == 500 and saved.auctionPrices.lastScanAttempt.status == "complete")
    local snapshot = ns.AuctionPrices.GetGearSnapshot()
    assert(snapshot and #snapshot.rows == 2 and not snapshot.partial, "one offer per localized variant")
    for _, offer in ipairs(snapshot.rows) do
        assert(not offer.link and (offer.price == 500 or offer.price == 900),
            "a more expensive matching link cannot make an unverified buyout scoreable")
    end
    show(bonus)
    assert(rows[findRow("Auction")][2] == "900c", "the tooltip must use the bonus link's localized name")

    -- A detail search can return a plain key even for a specific variant.
    local slow = "item:8178:delayed"
    for _, mixed in ipairs({false,true}) do
        local old = price(id,strength)
        names[slow], metadata[slow] = mixed and base or nil, nil
        itemResults[id] = {{itemKey=key(id),itemLink=slow,quantity=1,buyoutAmount=400}}
        if mixed then
            itemResults[id][2] = {itemKey=key(id),itemLink=bonus,quantity=1,buyoutAmount=750}
        end
        local stamp = time()
        fire("ITEM_SEARCH_RESULTS_UPDATED",key(id))
        assert(price(id,base).price==400 and price(id,strength)==old,
            "the base updates immediately but a partial variant minimum must wait")
        itemResults[id] = {}
        if not mixed then fire("ITEM_KEY_ITEM_INFO_RECEIVED",id) end
        advance(1)
        metadata[slow] = {name=strength}
        fire("ITEM_DATA_LOAD_RESULT",id,false)
        assert(price(id,strength)==old, "an unsuccessful load must not release a pending group")
        if mixed then fire("ITEM_KEY_ITEM_INFO_RECEIVED",id)
        else fire("ITEM_DATA_LOAD_RESULT",id,true) end
        show(bonus)
        assert(rows[findRow("Auction")][2]=="400c" and price(id,strength).updated==stamp,
            "a delayed search link must contribute to the original variant minimum")
        assert(ns.AuctionPrices.GetGearSnapshot()==snapshot)
    end

    -- A newer response in the same second keeps priority over an older link.
    metadata[slow] = nil
    itemResults[id] = {{itemKey=key(id),itemLink=slow,quantity=1,buyoutAmount=100}}
    fire("ITEM_SEARCH_RESULTS_UPDATED",key(id))
    itemResults[id] = {{itemKey=key(id),itemLink=bonus,quantity=1,buyoutAmount=600}}
    fire("ITEM_SEARCH_RESULTS_UPDATED",key(id))
    metadata[slow] = {name=strength}
    fire("ITEM_DATA_LOAD_RESULT",id,true)
    fire("ITEM_KEY_ITEM_INFO_RECEIVED",id)
    assert(price(id,strength).price==600 and price(id,base).price==600)
    realPrint("PASS: delayed search links, grouped variant minima, timestamps and newer quotes")

    local eagleKey = key(id)
    eagleKey.itemSuffix = 81782
    names[eagleKey.itemSuffix] = eagle
    itemResults[id] = {
        {itemKey=key(id), itemLink=bonus, quantity=1, buyoutAmount=400},
        {itemKey=key(id), itemLink=bonus, quantity=1, buyoutAmount=650},
        {itemKey=eagleKey, itemLink=plain, quantity=1, buyoutAmount=450},
    }
    fire("ITEM_SEARCH_RESULTS_UPDATED", key(id))
    show(bonus)
    assert(rows[findRow("Auction")][2] == "400c" and price(id,strength).price == 400
        and price(id,eagle).price == 450, "use the full name from either side and the minimum for each variant")
    assert(ns.AuctionPrices.GetGearSnapshot()==snapshot, "search prices must not change the Gear Finder list")

    itemResults[id] = {
        {itemKey=eagleKey, itemLink=bonus, quantity=1, buyoutAmount=100},
        {itemKey=key(id), itemLink=bonus, quantity=1, buyoutAmount=900},
    }
    fire("ITEM_SEARCH_RESULTS_ADDED", key(id))
    assert(price(id,base).price==100 and price(id,strength).price==400 and price(id,eagle).price==450,
        "conflicting detail names update only the base quote for this item")

    local later = key(id)
    later.itemSuffix = 81783
    names[later.itemSuffix] = secret
    itemResults[id] = {{itemKey=later,itemLink=bonus,quantity=1,buyoutAmount=350}}
    local observed = time()
    fire("ITEM_SEARCH_RESULTS_UPDATED", key(id))
    assert(price(id,base).price==350 and price(id,strength).price==400)
    itemResults[id] = {}
    advance(1)
    names[later.itemSuffix] = base
    fire("ITEM_KEY_ITEM_INFO_RECEIVED",id)
    assert(price(id,strength).price==350 and price(id,strength).updated==observed,
        "a delayed key still uses its original search link and timestamp")

    local delayed = auction(id, nil, 1, 300, false)
    delayed.link = plain
    replicate = { delayed, replicate[1] }
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(ns.AuctionScanner.IsActive(), "an incomplete plain link can still be the cheaper variant")
    assert(ns.AuctionPrices.GetGearSnapshot() == snapshot, "pending offers must not leak into the snapshot")
    delayed.link, delayed[18] = bonus, true
    fire("ITEM_DATA_LOAD_RESULT", id, true); advance(0.05)
    assert(price(id, strength).price == 300 and not ns.AuctionScanner.IsActive(),
        "the loaded variant must include the cheaper listing")
    snapshot = ns.AuctionPrices.GetGearSnapshot()
    assert(#snapshot.rows == 1 and snapshot.rows[1].link == bonus and snapshot.rows[1].price == 300,
        "a new scan replaces all old offers and keeps the exact link of the cheapest one")

    local k, other = key(id), key(id)
    k.itemLevel, k.itemSuffix, other.itemLevel, other.itemSuffix = 5, 81781, 5, 81782
    names[k.itemSuffix], names[other.itemSuffix] = strength, eagle
    browse = { { itemKey = k, minPrice = 800, totalQuantity = 1 },
        { itemKey = other, minPrice = 300, totalQuantity = 1 } }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(ns.AuctionPrices.GetGearSnapshot().rows[1].price == 300, "browse estimates never replace snapshot buyouts")
    local function browseTip(level, suffix, link, label)
        rows = {}
        tooltipData = { type = 0, hyperlink = link or plain, id = id }
        tooltipInfo = { getterName = "GetItemKey", getterArgs = { id, level, suffix }, tooltipData = tooltipData }
        afterItem(GameTooltip, tooltipData)
        local index = findRow(label or "Auction")
        return index and rows[index][2]
    end
    assert(browseTip(5, k.itemSuffix) == "800c", "a browse tooltip must retain its item key even with a plain sample link")
    assert(browseTip(5, 0, bonus) == "800c", "a plain key name must not hide the sample link's variant")
    assert(browseTip(5, other.itemSuffix, bonus) == "300c", "a specific selected key still wins over the sample link")
    local original = C_AuctionHouse.GetItemKeyInfo
    C_AuctionHouse.GetItemKeyInfo = function() error("restricted key passed to the auction house") end
    assert(browseTip(secret, k.itemSuffix, plain, "Auction estimate") == "300c"
        and browseTip(5, secret, plain, "Auction estimate") == "300c")
    C_AuctionHouse.GetItemKeyInfo = original

    -- Neither of two distinct non-base names can prove this listing's identity.
    replicate = { auction(id, eagle, 1, 100), auction(id, strength, 1, 1200) }
    replicate[1].link, replicate[2].link = bonus, bonus
    start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(3)
    assert(price(id, base).price == 100 and price(id, strength).price == 800 and price(id, eagle).price == 300
        and saved.auctionPrices.lastScanAttempt.missingVariants == 1, "conflicting variants protect the whole exact-name group")
    snapshot = ns.AuctionPrices.GetGearSnapshot()
    assert(snapshot.partial and #snapshot.rows == 0, "unproven variant minima must not be recommended")

    -- A matching plain quote cannot confirm a known suffix while the key
    -- and sample link both still show the unsuffixed name.
    local pendingKey = key(id, 5, 81784)
    local function refreshBrowseTip(label, amount)
        assert(GameTooltip.pending, "the hovered listing did not request a refresh")
        GameTooltip.pending = nil
        rows = {}
        afterItem(GameTooltip, tooltipData)
        local index = findRow(label)
        assert(index and rows[index][2] == amount, "unexpected quote after a name loaded")
        assert(not (findRow("Auction") and findRow("Auction estimate")))
    end
    names[pendingKey.itemSuffix] = base
    replicate = { auction(id, base, 1, 550), auction(id, eagle, 1, 1200) }
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    names[id] = nil
    browse = { { itemKey = key(id, 5), minPrice = 550, totalQuantity = 1 },
        { itemKey = pendingKey, minPrice = 1200, totalQuantity = 1 } }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(browseTip(5, pendingKey.itemSuffix, plain, "Auction estimate") == "550c" and not findRow("Auction"),
        "a cold base name must not let a suffix use the historical plain quote as exact")
    GameTooltip.pending = nil
    fire("ITEM_DATA_LOAD_RESULT", id, false)
    fire("ITEM_DATA_LOAD_RESULT", id + 1, true)
    assert(not GameTooltip.pending, "a failed or unrelated load refreshed the browse tooltip")
    names[id] = base
    fire("ITEM_DATA_LOAD_RESULT", id, true)
    refreshBrowseTip("Auction estimate", "550c")
    names[pendingKey.itemSuffix] = eagle
    fire("ITEM_KEY_ITEM_INFO_RECEIVED", id)
    refreshBrowseTip("Auction", "1200c")
    assert(browseTip(5, 0, plain) == "550c", "a confirmed plain quote should stay exact")

    -- The suffix may arrive first. Wait for the base before confirming
    -- that it really is a different name, even with a matching saved price.
    names[id] = nil
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(browseTip(5, pendingKey.itemSuffix, plain, "Auction estimate") == "550c")
    GameTooltip.pending = nil
    names[id] = base
    fire("ITEM_DATA_LOAD_RESULT", id, true)
    refreshBrowseTip("Auction", "1200c")

    names[pendingKey.itemSuffix] = base
    assert(browseTip(5, pendingKey.itemSuffix, bonus) == "800c", "a complete sample link still resolves its variant")
    assert(browseTip(5, pendingKey.itemSuffix, plain, "Auction estimate") == "550c" and not findRow("Auction"),
        "a pending suffix must not borrow the plain quote's certainty")
    names[pendingKey.itemSuffix] = eagle

    -- A name can be available before extended item info, or only on a complete listing.
    local robe, falcon = "item:6538::::::::::::1:12735", "item:6538::::::::::::1:12724"
    names[6538], names[robe] = "Robe", "Robe of Healing"
    names[falcon], metadata[falcon] = "Robe", { name = "Robe of the Falcon" }
    replicate = { auction(6538, nil, 1, 450, false), auction(6538, "Robe of the Owl", 1, 250),
        auction(6538, nil, 1, 600) }
    replicate[1].link, replicate[2].link, replicate[3].link = robe, "item:6538:unloaded", falcon
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(price(6538, names[robe]).price == 450 and price(6538, "Robe of the Owl").price == 250
        and saved.auctionPrices.lastScanAttempt.status == "complete", "name-only and listing-only variants remain distinct")
    assert(price(6538, metadata[falcon].name).price == 600, "a base-only name must not hide a full GetItemInfo name")
    itemResults[6538] = {{itemKey=key(6538),itemLink=falcon,quantity=1,buyoutAmount=420}}
    fire("ITEM_SEARCH_RESULTS_UPDATED",key(6538))
    assert(price(6538,metadata[falcon].name).price == 420, "detail links also use the full GetItemInfo name")
    RETRIEVING_ITEM_INFO = "Retrieving item information"
    replicate = { auction(6538, RETRIEVING_ITEM_INFO, 1, 50), auction(6538, names[robe], 1, 900) }
    replicate[2].link = robe
    start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(3)
    assert(price(6538, names[robe]).price == 450 and price(6538, names[6538]).price == 50
        and saved.auctionPrices.lastScanAttempt.status == "partial", "a placeholder cannot establish an exact minimum")
    RETRIEVING_ITEM_INFO = nil
    snapshot = ns.AuctionPrices.GetGearSnapshot()
    replicate = { auction(6538, nil, 1, 100, false) }
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(ns.AuctionScanner.IsActive())
    close()
    assert(ns.AuctionPrices.GetGearSnapshot() == snapshot, "closing mid-scan retains the last published snapshot")
    faction = "Horde"; open()
    assert(not ns.AuctionPrices.GetGearSnapshot(), "gear cannot cross markets")
    close(); faction = "Alliance"; open()
    ns.AuctionPrices.SetGearFinder(false)
    assert(not ns.AuctionPrices.GetGearSnapshot() and price(6538, names[robe]).price == 450)
    ns.AuctionPrices.SetGearFinder(true)
    assert(not ns.AuctionPrices.GetGearSnapshot(), "enabling the finder cannot revive discarded gear")

    -- The general price includes all auctions. Gear Finder ranks the other
    -- sellers' buyouts even when the cheapest auction is the player's own.
    local own, rival = auction(8501, "Cloak", 1, 500), auction(8501, "Cloak", 1, 900)
    own[14], own[15] = "Seller", "Seller-TestRealm"
    rival[14], rival[15] = "Seller", "Seller-Elsewhere"
    local only, unknown = auction(8502, "Belt", 1, 50), auction(8503, "Ring", 1, 80)
    only[14], unknown[14], unknown[15] = "Seller", secret, secret
    for _, list in ipairs({ {own, rival, only, unknown}, {rival, own, only, unknown} }) do
        replicate = list
        start(); fire("REPLICATE_ITEM_LIST_UPDATE")
        local offers = {}
        for _, entry in ipairs(ns.AuctionPrices.GetGearSnapshot().rows) do offers[entry.id] = entry.price end
        assert(offers[8501] == 900 and not offers[8502] and offers[8503] == 80)
        assert(price(8501, "Cloak").price == 500 and price(8502, "Belt").price == 50)
    end
    -- Keep another realm's auction even when the character's full name matches.
    local ownFull = auction(8501, "Cloak", 1, 400)
    ownFull[14], ownFull[15] = "Seller", "Seller Oak"
    own[15], rival[15] = "Seller Oak-TestRealm", "Seller Oak-Elsewhere"
    replicate = {ownFull, own, rival}
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    local gearRows = ns.AuctionPrices.GetGearSnapshot().rows
    assert(#gearRows==1 and gearRows[1].price==900 and price(8501, "Cloak").price==400)
    realPrint("PASS: localized variants, plain sample links, restricted keys, conflicting names and incomplete metadata")
end

-- Existing name-keyed saved prices remain readable without rewriting or clearing them.
itemClasses[99001] = 7
local legacyPrices = saved.auctionPrices.markets["1:PvE:Alliance:enUS"].prices
local legacy = { price = 321, updated = 1234 }
legacyPrices["99001:Legacy material"] = legacy
assert(ns.AuctionPrices.GetPrice(99001, "Legacy material") == legacy, "legacy name keys remain compatible")
replicate = { auction(99001, nil, 2, 800) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(3)
assert(ns.AuctionPrices.GetPrice(99001, "Legacy material").price == 400
    and legacyPrices["99001:Legacy material"] == legacy and legacy.updated == 1234,
    "new ID prices supersede legacy material quotes without deleting old records")

replicate = { auction(99001, nil, 1, 1), auction(99001, nil, nil, 20), auction(4872, nil, 2, 1000) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(3)
assert(ns.AuctionPrices.GetPrice(99001, "Legacy material").price == 400
    and ns.AuctionPrices.GetPrice(4872, "蝎眼").price == 500,
    "unreadable numeric fields protect the affected item's old minimum without blocking other IDs")
assert(saved.auctionPrices.lastScanAttempt.excludedItems == 1)
replicate = { auction(99001, nil, 1, 5), auction(nil, nil, 1, 1) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(3)
assert(saved.auctionPrices.lastScanAttempt.status == "unresolved" and price(99001).price == 400,
    "an unidentified listing prevents publication of the entire scan")

local classReady, beforeUnknownClass = false, C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(link)
    local id = type(link) == "number" and link or tonumber(link:match("item:(%d+)"))
    if id == 99002 then
        if classReady then return id, nil, nil, "", nil, 7, 0 end
        return id
    end
    return beforeUnknownClass(link)
end
replicate = { auction(99002, nil, 1, 123) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(3)
local unknownClass, unknownScope = ns.AuctionPrices.GetPrice(99002, "Loaded later")
assert(unknownClass.price == 123 and unknownScope, "unloaded item classes cannot prevent the numeric base quote")
classReady = true
unknownClass, unknownScope = ns.AuctionPrices.GetPrice(99002, "Loaded later")
assert(unknownClass.price == 123 and not unknownScope, "ordinary items use their base quote once their class loads")
C_Item.GetItemInfoInstant = beforeUnknownClass

-- A clean scan needs only the commit pass, with no item ID parsing for exclusions.
do
    replicate = {}
    for i = 1, 6890 do
        local id = 2000000 + i
        itemClasses[id] = 7
        replicate[i] = auction(id, nil, 2, 400)
    end
    start()
    local match, parsed = string.match, 0
    string.match = function(key, ...)
        if itemClasses[tonumber(key)] then parsed = parsed + 1 end
        return match(key, ...)
    end
    fire("REPLICATE_ITEM_LIST_UPDATE"); advance(1)
    string.match = match
    local result = saved.auctionPrices.lastScanAttempt
    assert(result.status == "complete" and result.saved == 6890 and result.skipped == 0
        and result.excludedItems == 0 and result.missingVariants == 0 and price(2000001).price == 200)
    assert(parsed == 0, "clean scan parsed " .. parsed .. " price keys for exclusions")
end

-- Numeric fields alone cover a large market even when every name is absent.
replicate = {}
for i = 1, 300803 do
    local id = 1000000 + (i % 6890)
    itemClasses[id] = i % 2 == 0 and 7 or 4
    replicate[i] = auction(id, nil, 2, 400)
end
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(40)
local coverage = saved.auctionPrices.lastScanAttempt
assert(coverage.baseItems == 6890 and coverage.saved >= 6890 and coverage.visited == 300803,
    "300803 unnamed listings retain all 6890 valid base item prices")
assert(ns.AuctionPrices.GetPrice(1000001, "Loaded later").price == 200, "names loaded later do not require another AH search")
realPrint("Coverage replay: " .. coverage.visited .. " unnamed listings, " .. coverage.baseItems .. " base item prices saved.")
-- Review regressions: a fixed-name armor must use its fresh base ID quote, and
-- a partially named item group must not publish an unproven variant minimum.
local reviewPrices = saved.auctionPrices.markets["1:PvE:Alliance:enUS"].prices
local delegatedFailures = {}
names[120020] = "Fixed Armor"
local fixedLegacy = { price = 100, updated = time() - 100 }
reviewPrices["120020:Fixed Armor"] = fixedLegacy
replicate = { auction(120020, "Fixed Armor", 1, 10), auction(120020, nil, 1, 20) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(3)
assert(reviewPrices["120020"].price == 10, "mixed scan must collect the numeric item-ID minimum")
if ns.AuctionPrices.GetPrice(120020, "Fixed Armor").price ~= 10 then
    delegatedFailures[#delegatedFailures + 1] = "fixed-name armor returned an old name quote instead of its new ID quote"
end

local reviewName, nameReady = "Review armor of the Bear", false
names[120010], names[120011], names[120012] = "Review armor", reviewName, reviewName
local firstKey, secondKey = key(120010), key(120010)
firstKey.itemSuffix, secondKey.itemSuffix = 120011, 120012
local originalReviewInfo = C_AuctionHouse.GetItemKeyInfo
C_AuctionHouse.GetItemKeyInfo = function(k)
    if k.itemID == 120010 and k.itemSuffix == 120012 and not nameReady then return nil end
    return originalReviewInfo(k)
end
local variantLegacy = { price = 80, updated = time() - 100 }
reviewPrices["120010:" .. reviewName] = variantLegacy
browse = {
    { itemKey = firstKey, minPrice = 100, totalQuantity = 1 },
    { itemKey = secondKey, minPrice = 10, totalQuantity = 1 },
}
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(reviewPrices["120010"].price == 10, "base ID quotes must still save immediately")
if reviewPrices["120010:" .. reviewName] ~= variantLegacy then
    delegatedFailures[#delegatedFailures + 1] = "an incomplete item group published a higher partial variant price"
end
close(); nameReady = true; fire("ITEM_KEY_ITEM_INFO_RECEIVED", 120010)
if reviewPrices["120010:" .. reviewName] ~= variantLegacy then
    delegatedFailures[#delegatedFailures + 1] = "closing the AH left the partially resolved variant price saved"
end
if #delegatedFailures > 0 then error(table.concat(delegatedFailures, "\n")) end

assert(reviewPrices["120020:Fixed Armor"] == fixedLegacy, "fixed armor lookup must not delete legacy saved records")
names[120021] = "Legacy Fixed Armor"
local onlyLegacy = { price = 35, updated = time() - 50 }
reviewPrices["120021:Legacy Fixed Armor"] = onlyLegacy
local fixed, fixedFallback = price(120021, names[120021])
assert(fixed == onlyLegacy and not fixedFallback, "fixed armor with only a matching name quote keeps its usual label")
reviewPrices["120021"] = { price = onlyLegacy.price, updated = time() }
fixed, fixedFallback = price(120021, names[120021])
assert(fixed == reviewPrices["120021"] and not fixedFallback,
    "a matching price for fixed armor confirms the amount even when recorded at a different time")
names[120020] = nil
assert(ns.AuctionPrices.GetPrice(120020, "Fixed Armor") == fixedLegacy, "an uncached base name must not be guessed")
names[120020] = secret
assert(ns.AuctionPrices.GetPrice(120020, "Fixed Armor") == fixedLegacy, "restricted base names must not be compared")
names[120020] = "Fixed Armor"
assert(ns.AuctionPrices.GetPrice(120010, reviewName) == variantLegacy,
    "true suffix matches remain preferred over the newer base quote")

names[120030], names[120031] = "Other armor", "Other armor of the Owl"
local otherKey = key(120030)
otherKey.itemSuffix = 120031
local function beginVariantBatch(priceLater)
    nameReady = false
    browse = {
        { itemKey = firstKey, minPrice = 100, totalQuantity = 1 },
        { itemKey = secondKey, minPrice = priceLater, totalQuantity = 1 },
        { itemKey = otherKey, minPrice = 90, totalQuantity = 1 },
    }
    local stamp = time()
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(reviewPrices["120030:" .. names[120031]].price == 90, "another itemID's ready exact quote must not wait")
    return stamp
end
open()
local highStamp = beginVariantBatch(200)
assert(reviewPrices["120010:" .. reviewName] == variantLegacy, "the old exact quote remains until every name for its itemID is ready")
advance(2); nameReady = true; fire("ITEM_KEY_ITEM_INFO_RECEIVED", 120010)
assert(price(120010, reviewName).price == 100 and price(120010, reviewName).updated == highStamp,
    "a later higher alias must merge with the already-readable lower quote using the original observation time")
local beforeLower = reviewPrices["120010:" .. reviewName]
local lowStamp = beginVariantBatch(10)
assert(reviewPrices["120010:" .. reviewName] == beforeLower and reviewPrices["120010"].price == 10,
    "a cheap unnamed alias updates only the base price immediately")
advance(1); nameReady = true; fire("ITEM_KEY_ITEM_INFO_RECEIVED", 120010)
assert(price(120010, reviewName).price == 10 and price(120010, reviewName).updated == lowStamp,
    "a later lower alias publishes the full group's exact minimum")

local beforeDisable = reviewPrices["120010:" .. reviewName]
beginVariantBatch(9)
ns.AuctionPrices.SetEnabled(false)
nameReady = true
ns.AuctionPrices.SetEnabled(true)
fire("ITEM_KEY_ITEM_INFO_RECEIVED", 120010)
assert(reviewPrices["120010:" .. reviewName] == beforeDisable, "disabling drops unfinished exact groups without losing old records")

beginVariantBatch(5)
advance(1)
browse = { { itemKey = firstKey, minPrice = 300, totalQuantity = 1 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
local newerExact = reviewPrices["120010:" .. reviewName]
nameReady = true; fire("ITEM_KEY_ITEM_INFO_RECEIVED", 120010)
assert(reviewPrices["120010:" .. reviewName] == newerExact and newerExact.price == 300,
    "an older delayed item group cannot replace a newer exact search quote")

beginVariantBatch(4)
replicate = { auction(120010, reviewName, 1, 400) }
start(); fire("REPLICATE_ITEM_LIST_UPDATE")
local scannedExact = reviewPrices["120010:" .. reviewName]
nameReady = true; fire("ITEM_KEY_ITEM_INFO_RECEIVED", 120010)
assert(reviewPrices["120010:" .. reviewName] == scannedExact and scannedExact.price == 400,
    "an older delayed item group cannot replace a newer exact full-scan quote")
C_AuctionHouse.GetItemKeyInfo = originalReviewInfo
do
    local id, base, eagle, boar, owl = 120040, "Ring", "Ring of the Eagle", "Ring of the Boar", "Ring of the Owl"
    local eagleKey, boarKey, late = key(id, 10, 120041), key(id, 10, 120042), key(id, 10, 120043)
    names[id], names[eagleKey.itemSuffix], names[boarKey.itemSuffix] = base, eagle, boar
    local function current(name)
        local quote = ns.AuctionMarket.GetCurrentPrice(id, name)
        return quote and quote.price
    end
    replicate = { auction(id, boar, 1, 1200), auction(id, eagle, 1, 600), auction(id, base, 1, 550) }
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(current(boar) == 1200 and current(eagle) == 600 and current(base) == 550)
    local storedPlain = reviewPrices[id .. ":" .. base]
    assert(storedPlain.price == 550)
    local plain = "item:120040"
    metadata[plain] = { name = base, binding = 2 }
    show(plain)
    assert(rows[findRow("Auction")][2] == "550c" and not findRow("Auction estimate"),
        "the matching plain ring price confirms the ID minimum")
    local stamp = time()
    local coldKey, fullKey = key(id, 10, 120046), key(id, 10, 120047)
    names[id], names[coldKey.itemSuffix], names[fullKey.itemSuffix] = nil, base, eagle
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = coldKey, totalQuantity = 1, minPrice = 1 } })
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = fullKey, totalQuantity = 1, minPrice = 650 } })
    assert(price(id, eagle).price == 650 and current(base) == 550 and current(eagle) == 600,
        "without a readable base name keep the historical key and the last verified valuations separate")
    assert(reviewPrices[id .. ":" .. base] == storedPlain and reviewPrices[id .. ":" .. eagle].price == 600)
    names[id] = base
    fire("ITEM_DATA_LOAD_RESULT", id, true)
    assert(current(base) == 550 and current(boar) == 1200 and current(eagle) == 650,
        "a late base name confirms a real suffix but must not attach a suffix price to the plain ring")
    assert(reviewPrices[id .. ":" .. base] == storedPlain and reviewPrices[id .. ":" .. eagle].price == 650)
    advance(1)
    names[coldKey.itemSuffix] = owl
    fire("ITEM_KEY_ITEM_INFO_RECEIVED", id)
    assert(current(base) == 550 and current(names[coldKey.itemSuffix]) == 1)
    assert(reviewPrices[id .. ":" .. base] == storedPlain and reviewPrices[id .. ":" .. owl].price == 1
        and reviewPrices[id .. ":" .. owl].updated == stamp)
    names[id], names[late.itemSuffix] = nil, base
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = fullKey, totalQuantity = 1, minPrice = 86 } })
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = fullKey, totalQuantity = 1, minPrice = 98 } })
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = late, totalQuantity = 1, minPrice = 97 } })
    assert(price(id, eagle).price == 98 and current(eagle) == 650 and price(id, base).price == 97)
    close()
    assert(price(id, eagle).price == 650 and reviewPrices[id .. ":" .. base] == storedPlain)
    names[id] = base
    open()
    fire("ITEM_DATA_LOAD_RESULT", id, true)
    assert(current(base) == 550 and current(eagle) == 650 and reviewPrices[id .. ":" .. base] == storedPlain)
    stamp = time()
    browse = { { itemKey = late, totalQuantity = 1, minPrice = 1 } }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    local quote, fallback = price(id, base)
    assert(quote.price == 1 and fallback and current(base) == 550,
        "a suffix with only a base name can update the ID reference, never the plain bag valuation")
    show(plain)
    assert(rows[findRow("Auction estimate")][2] == "1c" and not findRow("Auction"),
        "the plain ring's old name quote does not confirm a different ID price")
    itemResults[id] = {}
    fire("ITEM_SEARCH_RESULTS_UPDATED", eagleKey)
    assert(not current(eagle) and current(boar) == 1200 and current(base) == 550 and price(id, eagle).price == 650,
        "an empty suffix search must invalidate only that valuation and keep its price history")
    advance(1)
    names[late.itemSuffix] = owl
    fire("ITEM_KEY_ITEM_INFO_RECEIVED", id)
    assert(current(owl) == 1 and price(id, owl).updated == stamp and current(base) == 550)
    itemResults[id] = { { itemKey = eagleKey, quantity = 1, buyoutAmount = 750 } }
    fire("ITEM_SEARCH_RESULTS_UPDATED", eagleKey)
    assert(current(eagle) == 750 and current(owl) == 1 and current(base) == 550)

    -- A late empty page cannot contradict a newer quote in the same second.
    fullItems = false
    fire("ITEM_SEARCH_RESULTS_UPDATED", boarKey)
    fullItems = true
    itemResults[id] = {}
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = boarKey, totalQuantity = 1, minPrice = 825 } })
    fire("ITEM_SEARCH_RESULTS_ADDED", key(id, 10, boarKey.itemSuffix))
    assert(current(boar) == 825 and current(eagle) == 750 and current(owl) == 1 and current(base) == 550)
    local previous = price(id, boar)
    itemResults[id] = { { itemKey = boarKey, quantity = 1, buyoutAmount = 1550 },
        { itemKey = boarKey, quantity = 1, buyoutAmount = secret } }
    fire("ITEM_SEARCH_RESULTS_UPDATED", boarKey)
    assert(not current(boar) and price(id, boar) == previous and current(eagle) == 750 and current(base) == 550,
        "unverified prices retire only the affected search scope and never write a partial minimum")

    -- An older response may resolve to the same localized name after an
    -- empty search. It is still a historical quote, not a current price.
    local alias = key(id, 10, 120044)
    itemResults[id] = { { itemKey = alias, quantity = 1, buyoutAmount = 25 } }
    fire("ITEM_SEARCH_RESULTS_UPDATED", alias)
    assert(current(base) == 550)
    itemResults[id] = {}
    fire("ITEM_SEARCH_RESULTS_UPDATED", eagleKey)
    names[alias.itemSuffix] = eagle
    fire("ITEM_KEY_ITEM_INFO_RECEIVED", id)
    assert(not current(eagle) and price(id, eagle).price == 25 and current(owl) == 1 and current(base) == 550,
        "old key metadata must not restore a newer out-of-stock valuation")
    itemResults[id] = { { itemKey = key(id), quantity = 1, buyoutAmount = 800 } }
    fire("ITEM_SEARCH_RESULTS_UPDATED", boarKey)
    assert(current(boar) == 800 and not current(eagle) and current(base) == 550,
        "the specific search key can identify a result with a plain sample key")
    local link = "item:120040:full"
    names[link] = eagle
    local plainName = key(id, 10, 120045)
    itemResults[id] = { { itemKey = plainName, itemLink = link, quantity = 2, buyoutAmount = 840 } }
    fire("ITEM_SEARCH_RESULTS_UPDATED", plainName)
    assert(current(eagle) == 840 and current(base) == 550, "a full link can resolve a base-only suffix key")
    fire("ITEM_PURCHASED", id)
    assert(not current(boar) and not current(owl) and not current(base) and price(id, boar).price == 800,
        "an ID-only purchase must conservatively retire every current variant")
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = boarKey, totalQuantity = 1, minPrice = 920 } })
    assert(current(boar) == 920 and not current(eagle) and not current(base))
    itemResults[id] = {}
    fire("ITEM_SEARCH_RESULTS_UPDATED", plainName)
    assert(not current(boar) and price(id, boar).price == 920,
        "an empty search with an unconfirmed suffix cannot prove which variant remains")
    names[id] = secret
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = boarKey, totalQuantity = 1, minPrice = 50 } })
    assert(price(id, boar).price == 50 and not current(boar))
    ns.AuctionPrices.SetEnabled(false)
    ns.AuctionPrices.SetEnabled(true)
    assert(price(id, boar).price == 920 and not current(boar))
    names[id] = base
    fire("ITEM_DATA_LOAD_RESULT", id, true)
    assert(reviewPrices[id .. ":" .. base] == storedPlain and storedPlain.price == 550 and price(id, boar).price == 920)
    realPrint("PASS: unresolved suffix, delayed name, scoped empty searches and ID-wide purchase")
end
do
    local market = saved.auctionPrices.markets["1:PvE:Alliance:enUS"]
    local last, previous = market.lastScan, price(1, "Ore")
    local getCount = C_AuctionHouse.GetNumReplicateItems
    C_AuctionHouse.GetNumReplicateItems = function() return secret end
    start(); fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(saved.auctionPrices.lastScanAttempt.status == "invalid_count" and not ns.AuctionScanner.IsActive())
    assert(market.lastScan == last and price(1, "Ore") == previous)
    C_AuctionHouse.GetNumReplicateItems = getCount
    for _, listings in ipairs({ {}, { auction(1, "Ore", 3, 0) }, { auction(1, "Ore", 0, 15) } }) do
        replicate = listings
        start(); fire("REPLICATE_ITEM_LIST_UPDATE")
        local a = saved.auctionPrices.lastScanAttempt
        assert(a.status == "unresolved" and a.saved == 0 and a.reason == "no_prices")
        assert(market.lastScan == last and price(1, "Ore") == previous and saved.auctionPrices.nextScanAt > time())
    end
    replicate = { auction(1, "Ore", 2, 100) }
    start()
    browse = { { itemKey = key(1), minPrice = 111, totalQuantity = 1 } }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    fire("REPLICATE_ITEM_LIST_UPDATE")
    local a = saved.auctionPrices.lastScanAttempt
    assert(a.status == "complete" and a.saved == 0 and a.baseItems == 0 and market.lastCount == 0)
    assert(price(1, "Ore").price == 111 and market.lastScan > last)
    local reads, get = 0, C_AuctionHouse.GetReplicateItemInfo
    C_AuctionHouse.GetReplicateItemInfo = function(i) reads = reads + 1; return get(i) end
    replicate = { auction(2, nil, 1, 20) }
    start(); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(1.9)
    assert(reads == 1)
    advance(0.2)
    assert(reads == 2 and saved.auctionPrices.lastScanAttempt.status == "partial")
    C_AuctionHouse.GetReplicateItemInfo = get
    realPrint("PASS: empty/zero/bid-only failures, effective writes, two reads per missing listing")
end
realPrint("Passed fixed-name armor priority and complete per-item exact-name merging, cancellation and observation ordering.")
realPrint("Passed scans, cooldown, synchronous and delayed price updates, observation ordering, tooltip sections, recipe identity and native price ranges.")

do
    local prices, button = ns.AuctionPrices, LitePlusAuctionScanButton
    local settings = saved.auctionPrices
    assert(prices.GetShowScanButton() and button.shown, "existing installations keep the scan button")
    prices.SetShowScanButton(false)
    prices.Initialize(saved)
    assert(prices.IsEnabled() and not prices.GetShowScanButton() and not button.shown)
    advance(901)
    local calls = replicateCalls
    button.scripts.OnClick()
    assert(replicateCalls == calls, "a hidden button cannot send requests")

    -- One external request. Searches made while waiting and during processing must win.
    local stamp = time()
    C_AuctionHouse.ReplicateItems()
    local deadline = settings.nextScanAt
    assert(deadline == stamp + 900)
    prices.SetShowScanButton(true)
    assert(button.shown and not button.enabled and button.text == ns.L.AUCTION_SCAN_WAITING)
    prices.SetShowScanButton(false)
    advance(90)
    browse = { { itemKey = key(3), minPrice = 303, totalQuantity = 10 } }
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    local recent = price(3, names[3])
    show("item:1", true)
    GameTooltip.pending = nil
    replicate = { auction(3, nil, 1, 50), auction(5, nil, 1, 60), auction(2, "Sword of the Bear", 1, 123) }
    for i = 4, 1000 do replicate[i] = auction(1, nil, 20, 500) end
    replicate[1001] = auction(1, nil, 10, 190)
    local before = #messages
    fire("REPLICATE_ITEM_LIST_UPDATE")
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(#messages == before + 1 and messages[#messages]:find(ns.L.AUCTION_SCAN_READING, 1, true))
    assert(not GameTooltip.pending, "do not publish the first batch")
    commodities[5] = { { quantity = 2, unitPrice = 305 } }
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 5)
    advance(1)
    local attempt = settings.lastScanAttempt
    assert(attempt.status == "complete" and attempt.started == stamp and attempt.visited == 1001)
    assert(attempt.performance.batches == 2 and attempt.performance.reads == 1001)
    assert(replicateCalls == calls + 1 and not button.shown and GameTooltip.pending)
    assert(recent and recent.price == 303 and price(3, names[3]) == recent and price(5, names[5]).price == 305)
    assert(price(2, "Sword of the Bear").price == 123 and price(1, "Ore").updated == stamp)
    show("item:1", true)
    assert(rows[findRow("Auction")][2] == "19c", "hidden scan button still feeds the actual tooltip")
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(settings.lastScanAttempt == attempt and settings.nextScanAt == deadline, "never replay a finished scan")

    -- Hiding the control during a manual scan only stops its display ticker.
    prices.SetShowScanButton(true)
    assert(button.shown and not button.enabled)
    start()
    prices.SetShowScanButton(false)
    replicate = { auction(1, "Ore", 10, 270) }
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(price(1, "Ore").price == 27 and replicateCalls == calls + 2 and not button.shown)
    local previous = price(1, "Ore")
    advance(901)
    C_AuctionHouse.ReplicateItems()
    close(); open()
    replicate = { auction(1, "Ore", 10, 10) }
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(settings.lastScanAttempt.status == "cancelled" and price(1, "Ore") == previous)
    advance(901)
    C_AuctionHouse.ReplicateItems()
    prices.SetEnabled(false)
    fire("REPLICATE_ITEM_LIST_UPDATE")
    prices.SetEnabled(true)
    assert(price(1, "Ore") == previous and not button.shown)

    close(); advance(901)
    AuctionHouseFrame:Show()
    C_AuctionHouse.ReplicateItems() -- Auctionator can start from OnShow.
    fire("AUCTION_HOUSE_SHOW")
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(price(1, "Ore").price == 1 and not button.shown)
    advance(901)
    replicate = { auction(1, "Ore", 1, 76) }
    calls = replicateCalls
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(price(1, "Ore").price == 76 and replicateCalls == calls, "accept a fresh result when the request hook was missed")
    realPrint("PASS: shared full scan, delayed server response, hidden button, tooltip refresh, price order and cancellation")
end

do
    local prices, settings = ns.AuctionPrices, saved.auctionPrices
    -- This replay only mocks auction events, not the inventory login APIs.
    ns.Inventory.SetEnabled(false)
    local function browseOre(amount)
        browse = { { itemKey = key(1), minPrice = amount, totalQuantity = 2 } }
        fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        return price(1, "Ore")
    end
    local function receive(ore, other)
        replicate = { auction(1, "Ore", 2, ore * 2), auction(5, names[5], 1, other) }
        fire("REPLICATE_ITEM_LIST_UPDATE")
    end

    -- DF starts at t=0. Only its reply is visible after tracking resumes.
    advance(901)
    prices.SetEnabled(false)
    local calls, deadline = replicateCalls, settings.nextScanAt
    C_AuctionHouse.ReplicateItems()
    advance(5)
    prices.SetEnabled(true)
    advance(15)
    local newer = browseOre(75)
    assert(newer.price == 75)
    advance(70)
    receive(25, 45)
    assert(price(1, "Ore") == newer and price(5, names[5]).price == 45, "unknown request must protect live searches")
    assert(settings.nextScanAt == deadline, "receiving a snapshot does not start a fresh cooldown")
    local attempt = settings.lastScanAttempt
    assert(attempt.saved == 1 and not attempt.started and attempt.received == time())
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(settings.lastScanAttempt == attempt)
    advance(811)
    local nextRequest = time()
    C_AuctionHouse.ReplicateItems()
    advance(7)
    receive(90, 46)
    assert(replicateCalls == calls + 2 and price(1, "Ore").price == 90 and price(1, "Ore").updated == nextRequest)
    assert(settings.nextScanAt == nextRequest + 900 and settings.lastScanAttempt.started == nextRequest)

    -- A late reply retains the original ordering, even across the first-response timeout.
    advance(901)
    local stamp = time()
    C_AuctionHouse.ReplicateItems()
    advance(181)
    attempt = settings.lastScanAttempt
    assert(attempt.status == "timeout" and attempt.phase == "response")
    replicate = {}
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(settings.lastScanAttempt == attempt, "empty notification cannot consume the late response")
    newer = browseOre(67)
    receive(35, 47)
    assert(price(1, "Ore") == newer and price(5, names[5]).price == 47 and price(5, names[5]).updated == stamp)
    attempt = settings.lastScanAttempt
    assert(attempt.status == "complete" and attempt.started == stamp and attempt.received == time())
    assert(settings.nextScanAt == stamp + 900)
    advance(1)
    C_AuctionHouse.ReplicateItems()
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(settings.lastScanAttempt == attempt and price(1, "Ore") == newer and settings.nextScanAt == stamp + 900)

    for _, action in ipairs({"close", "disable", "world"}) do
        advance(901)
        C_AuctionHouse.ReplicateItems()
        advance(181)
        if action == "close" then close(); open()
        elseif action == "disable" then prices.SetEnabled(false); prices.SetEnabled(true)
        else fire("PLAYER_ENTERING_WORLD"); open() end
        C_AuctionHouse.ReplicateItems()
        receive(2, 3)
        assert(price(1, "Ore") == newer and settings.lastScanAttempt.status == "timeout", action)
    end
    prices.SetShowScanButton(true)
    start()
    stamp = time()
    advance(61)
    assert(settings.lastScanAttempt.status == "timeout")
    receive(73, 48)
    assert(price(1, "Ore").price == 73 and price(1, "Ore").updated == stamp)
    assert(settings.lastScanAttempt.status == "complete" and settings.nextScanAt == stamp + 900)

    -- A previous installation could have saved a deadline based on arrival time.
    advance(901)
    stamp = time()
    settings.nextScanAt = stamp + 89
    settings.lastScanAttempt = { status = "complete", started = stamp - 811, received = stamp - 811,
        finished = stamp - 810, market = "1:PvE:Alliance:enUS" }
    prices.Initialize(saved)
    C_AuctionHouse.ReplicateItems()
    assert(settings.nextScanAt == stamp + 89, "an attempted scan alone cannot extend the cooldown")
    newer = browseOre(83)
    advance(7)
    receive(30, 51)
    assert(price(1, "Ore") == newer and price(5, names[5]).price == 51 and price(5, names[5]).updated == stamp)
    assert(settings.nextScanAt == stamp + 900 and settings.lastScanAttempt.started == stamp)
    realPrint("PASS: mid-scan enable, following full scan, late manual/external replies and session boundaries")
end

do
    close()
    local market = "1:PvE:Alliance:enUS"
    local data = {enabled="false", showScanButton=false, nextScanAt="bad", lastScanAttempt={status="partial"},
        markets={[market]={lastScan="bad"}}}
    ns.AuctionPrices.Initialize({auctionPrices=data})
    assert(ns.AuctionPrices.IsEnabled()==true and not ns.AuctionPrices.GetShowScanButton())
    assert(not data.lastScanAttempt and data.nextScanAt==0 and not price(1,"Ore"))
    open()
    local function browsePrice(id, value)
        fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", {{itemKey=key(id),minPrice=value,totalQuantity=1}})
    end
    browsePrice(1,120)
    local records=data.markets[market].prices
    local good=records["1"]
    for _, invalid in ipairs({false,5,"bad",{}, {price=3}, {price=-1,updated=time()},
        {price=math.huge,updated=time()}, {price=5,updated="bad"}}) do
        records["5"]=invalid
        assert(not price(5,"Other") and price(1,"Ore")==good)
    end
    browsePrice(5,82)
    assert(price(5,"Other").price==82)
    realPrint("PASS: malformed markets, quotes and scan metadata cannot break valid prices")

    -- No request hook. An item key seen in the same second may finish resolving after the scan.
    local delayed=key(88001)
    delayed.itemSuffix=88002
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{{itemKey=delayed,minPrice=91,totalQuantity=1}})
    replicate={auction(1,"Ore",1,20),auction(88001,"Armor of the Owl",1,33),auction(3,"Other",1,47)}
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(price(1,"Ore")==good and price(3,"Other").price==47 and data.nextScanAt==0)
    names[88002]="Armor of the Owl"
    fire("ITEM_KEY_ITEM_INFO_RECEIVED",88001)
    assert(price(88001,names[88002]).price==91 and records["88001:Armor of the Owl"].price==33)
    names[88001]="Armor"
    fire("ITEM_DATA_LOAD_RESULT",88001,true)
    names[88001]=nil
    assert(records["88001"].price==91 and records["88001:Armor of the Owl"].price==91)
    realPrint("PASS: untracked scan preserves same-second browse and deferred variants")

    local refresh=GameTooltip.RefreshDataNextUpdate
    tooltipData={id=1,type=Enum.TooltipDataType.Item}
    tooltipInfo={getterName="GetHyperlink",getterArgs={"item:1"},tooltipData=tooltipData}
    GameTooltip.RefreshDataNextUpdate=function() error("simulated tooltip fault") end
    local ok,err=pcall(fire,"AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{
        {itemKey=key(1),minPrice=61,totalQuantity=1}, {itemKey=key(5),minPrice=62,totalQuantity=1}})
    assert(not ok and err:find("simulated tooltip fault",1,true))
    assert(records["1"].price==61 and records["5"].price==62)
    advance(901)
    C_AuctionHouse.ReplicateItems()
    replicate={auction(1,"Ore",1,30),auction(5,"Other",1,40)}
    ok,err=pcall(fire,"REPLICATE_ITEM_LIST_UPDATE")
    assert(not ok and err:find("simulated tooltip fault",1,true))
    assert(records["1"].price==30 and records["5"].price==40)
    assert(data.lastScanAttempt.status=="complete" and data.lastScanAttempt.saved==2)
    GameTooltip.RefreshDataNextUpdate=refresh
    advance(181)
    assert(data.lastScanAttempt.status=="complete")
    realPrint("PASS: tooltip errors cannot interrupt batch writes or leave scan timeouts active")
end

-- Exercise the helper with Gear Finder alone, then with Shopping List too.
-- The scoring replay covers the gear view itself, so just track its host here.
do
    close()
    ns.AuctionPrices.SetEnabled(false)
    tooltipData, tooltipInfo = nil, nil
    local native, prices = AuctionHouseFrame, ns.AuctionPrices
    local controls, query, selected, searches, gearParent = {}, nil, nil, 0, nil
    mock.initiallyShown = true
    mock.methods.ClearAllPoints = noop
    function mock.methods:SetPoint(point, target, y) self.point, self.anchor, self.y = point, target, y end
    function CreateFrame(kind, name, parent, template)
        local f = mock.create(kind, name, parent, template)
        if template == "AuctionHouseFrameTopTabTemplate" or template == "AuctionHouseFrameTabTemplate" then
            parent.Tabs = parent.Tabs or {}
            table.insert(parent.Tabs,f)
            if template == "AuctionHouseFrameTopTabTemplate" then controls[#controls+1] = f end
        end
        return f
    end
    function PanelTemplates_SelectTab(tab) tab.selected = true end
    function PanelTemplates_DeselectTab(tab) tab.selected = false end
    PanelTemplates_TabResize = noop
    ns.GearFinder = {
        Show = function(parent) gearParent = parent end, Hide = function() gearParent = nil end, Refresh = noop,
    }
    native.Tabs = {CreateFrame(), CreateFrame(), CreateFrame()}
    native.AuctionsTab = native.Tabs[3]
    local modes = {Buy={"SearchBar"}, ItemBuy={"ItemBuyFrame"}, ItemSell={"ItemSellFrame"}, Auctions={"AuctionsFrame"}}
    AuctionHouseFrameDisplayMode = modes
    native.tabsForDisplayMode = {[modes.Buy]=1,[modes.ItemSell]=2,[modes.Auctions]=3}
    native.SearchBar, native.ItemSellFrame, native.AuctionsFrame = CreateFrame(), CreateFrame(), CreateFrame()
    native.BrowseResultsFrame, native.ItemBuyFrame = CreateFrame(), CreateFrame()
    function native:GetDisplayMode() return self.displayMode end
    AuctionHouseFrameMixin = {Event={BrowseSearchStarted="BrowseSearchStarted"}}
    local onSearch
    function native:RegisterCallback(event, fn, owner)
        assert(event=="BrowseSearchStarted" and owner==ns.AuctionHelper and not onSearch)
        onSearch = fn
    end
    function native:UnregisterCallback(event, owner)
        assert(event=="BrowseSearchStarted" and owner==ns.AuctionHelper and onSearch)
        onSearch = nil
    end
    function DoesAncestryInclude(pane, owner) return owner:GetParent()==pane end
    function native:SetTitle(value) self.title = value end
    function native:GetCategoriesList()
        return { IsWoWTokenCategorySelected = function() return false end,
            SetSelectedCategory = function(_, category)
                assert(not category)
                selected = true
                native:SetDisplayMode(modes.Buy)
            end }
    end
    function native:SetDisplayMode(mode)
        if self.displayMode == mode then return end
        self.displayMode = mode
        for _, list in pairs(modes) do self[list[1]]:Hide() end
        for _, key in ipairs(mode) do self[key]:Show() end
        local index = self.tabsForDisplayMode[mode]
        if index then PanelTemplates_SelectTab(self.Tabs[index]) end
    end
    function native:SetSearchText(text)
        assert(selected and self.displayMode == modes.Buy)
        query = text
        return true
    end
    function native.SearchBar:StartSearch()
        searches = searches + 1
        if onSearch then onSearch() end
    end
    AuctionatorAHTabsContainer = {Tabs={CreateFrame(),CreateFrame()}}
    native:SetDisplayMode(modes.Buy)
    do
        loadAddon(ns, "AuctionHelper")
        local data = {auctionPrices={vendorFinder=true}}
        prices.Initialize(data)
        open()
        local tab, button, panel = LitePlusAuctionHelperTab, LitePlusAuctionScanButton, native.LitePlusAuctionHelper
        assert(#controls==0 and not button.shown and button.parent==panel and button.point=="TOPRIGHT")
        tab.scripts.OnClick()
        local title, stamp
        for _, f in ipairs(mock.frames) do
            if f.parent==panel and f.text==ns.L.FINDER_TITLE then title=f end
            if f.parent==panel and f.anchor==button then stamp=f end
        end
        assert(title and title.shown and not title.scripts.OnClick and not title.selected and button.shown)
        assert(gearParent.point=="TOPLEFT" and gearParent.anchor==14 and gearParent.y==-61)
        assert(gearParent.width==772 and gearParent.height==472 and gearParent.height-gearParent.y<=538-5)
        assert(gearParent.anchor+gearParent.width==800+button.anchor and -button.y+button.height+6<=-gearParent.y,
            "the page controls must align with the right edge of Scan prices and sit below it")
        button.scripts.OnClick()
        assert(button.text==ns.L.AUCTION_SCAN_WAITING)
        replicate={auction(1,"Ore",2,100)}
        fire("REPLICATE_ITEM_LIST_UPDATE")
        assert(stamp and stamp.text==ns.L.AUCTION_SNAPSHOT:format(date("%m-%d %H:%M", prices.GetGearSnapshot().time)))
        do
            local id, base, full = 10110, "天使手套", "野猪之天使手套"
            local plain, variant = "item:10110", "item:10110:boar"
            local wanted, other = key(id,55,91101), key(id,55,91102)
            names[id], names[plain], names[variant] = base, base, full
            names[91101], names[91102] = full, "猛虎之天使手套"
            metadata[plain], metadata[variant] = {name=base,binding=2}, {name=full,binding=2}
            local offer = {id=id,name=full,price=10500}
            local line = CreateFrame("Button",nil,native.BrowseResultsFrame)
            function line:IsForbidden() return false end
            function line:GetRowData() return self.rowData end
            function GameTooltip:GetOwner() return line end
            local function marker(k, link, keyed)
                line.rowData={itemKey=k}
                rows = {}
                tooltipData={type=Enum.TooltipDataType.Item,hyperlink=link,id=id}
                tooltipInfo={getterName=keyed and "GetItemKey" or "GetHyperlink",tooltipData=tooltipData,
                    getterArgs=keyed and {id,k.itemLevel,k.itemSuffix} or {link}}
                afterItem(GameTooltip,tooltipData)
                local index=findRow(ns.L.FINDER_TARGET)
                return index and rows[index][2]
            end
            local function searchGear()
                assert(ns.AuctionHelper.Search(base,CreateFrame(),offer))
                assert(native.displayMode==modes.Buy and query==base and onSearch)
            end
            searchGear()
            fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{{itemKey=other,minPrice=3000,totalQuantity=1}})
            assert(marker(wanted,plain)=="10500c" and rows[findRow("Auction estimate")][2]=="3000c",
                "the Gear Finder target stays separate from the ID-only estimate")
            fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{{itemKey=wanted,minPrice=9900,totalQuantity=1},
                {itemKey=other,minPrice=3000,totalQuantity=1}})
            assert(marker(wanted,plain)=="10500c" and rows[findRow("Auction")][2]=="9900c",
                "a plain sample link uses the selected variant and preserves its original scan price")
            shift=true
            assert(marker(wanted,plain,true)=="10500c")
            shift=false
            assert(not marker(other,plain) and not marker(other,variant) and not marker(key(id),plain))
            metadata[variant].name = names[91102]
            assert(not marker(wanted,variant) and not marker(key(id),variant),
                "conflicting full names from the link and item details must suppress the target")
            metadata[variant].name = base
            assert(marker(wanted,variant)=="10500c", "a base item name still allows the link's variant")
            metadata[variant].name = full
            assert(not marker(key(22222,55,91101),variant), "same name on a different ID")
            assert(not marker({itemID=id,itemSuffix=secret},variant))
            line.parent=CreateFrame()
            assert(not marker(wanted,variant), "the same item outside the auction list must not get a target")
            native:SetDisplayMode(modes.ItemBuy)
            line.parent=native.ItemBuyFrame
            assert(marker(key(id),variant)=="10500c", "the detail link supplies the variant when its key is plain")
            native:SetDisplayMode(modes.Buy)
            line.parent=native.BrowseResultsFrame
            native.SearchBar:StartSearch()
            assert(not onSearch and not marker(wanted,plain), "a manual search ends the previous target")
            tab.scripts.OnClick(); searchGear()
            native:SetDisplayMode(modes.ItemSell)
            assert(not onSearch)
            tab.scripts.OnClick(); searchGear()
            close(); open()
            assert(not onSearch and not marker(wanted,variant))
            tab.scripts.OnClick()
            searches, selected, query = 0, nil, nil
            realPrint("PASS: exact Gear Finder target on native browse and detail tooltips, scan price and cleanup")
        end
        prices.SetShowScanButton(false)
        assert(gearParent and not button.shown and stamp.anchor==panel)
        prices.SetGearFinder(false)
        assert(not tab.shown and native.displayMode==modes.Buy)
        prices.SetShowScanButton(true)
        tab.scripts.OnClick()
        assert(not title.shown and not gearParent and stamp.text=="" and button.shown)
        advance(901)
        button.scripts.OnClick()
        native:SetDisplayMode(modes.Buy)
        assert(not button.shown and ns.AuctionScanner.IsActive())
        replicate={auction(1,"Ore",2,80)}
        local getInfo = C_Item.GetItemInfo
        C_Item.GetItemInfo = function() error("an old opt-in must not trigger sell price lookups for materials") end
        fire("REPLICATE_ITEM_LIST_UPDATE")
        C_Item.GetItemInfo = getInfo
        assert(not prices.GetGearSnapshot() and price(1,"Ore").price==40)
        close()
        prices.SetEnabled(false)
        assert(data.auctionPrices.vendorFinder == true)
        realPrint("PASS: single Gear Finder heading, in-page scan button, timestamp and independent settings")
    end

    loadAddon(ns, "AuctionHelper", "ShoppingList", "ShoppingFinder")
    function UnitGUID() return "Player-1" end
    C_Item.GetItemIconByID = noop
    local data = {auctionPrices={gearFinder=false, vendorFinder=false}}
    local list, market = ns.ShoppingList, ns.AuctionMarket
    list.Initialize(data)
    list.ReadBags = function() return {} end
    prices.Initialize(data)
    local settings = data.auctionPrices
    assert(prices.GetShoppingList() and not prices.GetGearFinder())
    open()
    local tab, button = LitePlusAuctionHelperTab, LitePlusAuctionScanButton
    assert(tab.shown and not button.shown and #native.Tabs==3 and tab.anchor==AuctionatorAHTabsContainer.Tabs[2])
    local calls = replicateCalls
    button.scripts.OnClick()
    assert(replicateCalls==calls)
    tab.scripts.OnClick()
    assert(button.shown and tab.selected and controls[2].selected and not controls[1].shown)
    local view = LitePlusShoppingFinder
    assert(view.shown and view.empty.shown and view.empty.text==ns.L.SHOP_EMPTY)
    prices.SetGearFinder(true)
    ns.AuctionHelper.ToggleGear()
    assert(gearParent and controls[1].selected and not view.shown)
    local ore, cold, invalid, ring = 321001, 321002, 321003, 321004
    for _, id in ipairs({ore,cold,invalid}) do itemClasses[id]=7 end
    names[ore], names[invalid], names[ring] = "Ore", "Other", "Ring"
    assert(list.SetKeep(ore,100) and list.SetKeep(cold,9) and list.SetKeep(invalid,1) and list.SetKeep(ring,1))
    button.scripts.OnClick()
    assert(replicateCalls==calls+1)
    native:SetDisplayMode(modes.ItemSell)
    assert(not button.shown and not tab.selected and not gearParent and ns.AuctionScanner.IsActive())
    local own = auction(ore,"Ore",100,1)
    own[14],own[15]="Seller","Seller-TestRealm"
    local uncommon = auction(ring,nil,1,10,false)
    replicate={
        auction(ore,nil,20,120),auction(ore,"Ore",25,200),auction(ore,"Ore",25,200),auction(ore,"Ore",30,270),
        auction(ore,"Ore",60,600),auction(ore,"Ore",100,1100),auction(ore,"Ore",1,0),own,
        auction(cold,nil,3,2),auction(cold,nil,6,4),auction(cold,nil,1,1),
        auction(invalid,"Other",1,1),uncommon,
    }
    C_Item.IsItemDataCachedByID = function(id) return id~=cold or names[cold]~=nil end
    fire("REPLICATE_ITEM_LIST_UPDATE")
    assert(ns.AuctionScanner.IsActive() and not prices.GetGearSnapshot() and not market.Cost(ore,1))
    local variant = "Ring of the Wolf"
    uncommon[1],uncommon[18],uncommon.link=variant,true,"item:321004:wolf"
    names[uncommon.link]=variant
    fire("ITEM_DATA_LOAD_RESULT",ring,true)
    advance(0.1)
    local snap=assert(prices.GetGearSnapshot())
    assert(not ns.AuctionScanner.IsActive() and #snap.rows==1 and not snap.partial and snap.rows[1].link==uncommon.link)
    local total, count, _, tiers = market.Cost(ore,100)
    assert(total==790 and count==100 and #tiers==5 and tiers[1].price==6 and tiers[2].count==50)
    local _, available = market.Cost(ring,2)
    assert(available==1 and market.Cost(ring,1)==10, "rereading an incomplete variant must count the listing only once")
    assert(not requests[cold] and price(ore,"Ore").price==0.01 and not settings.markets[snap.market].prices[tostring(ore)].tiers)
    tab.scripts.OnClick()
    assert(button.shown and not button.enabled and gearParent and not view.shown)
    controls[2].scripts.OnClick()
    assert(view.shown and not gearParent and requests[cold]==1 and view.rows[1].entry.id==ore)
    assert(view.edit.next.enabled and view.edit.tiers[1].text=="6c × 20")
    view.edit.next.scripts.OnClick()
    assert(view.edit.prev.enabled and view.edit.tiers[1].text=="10c × 60")
    native:SetDisplayMode(modes.Auctions)
    assert(not button.shown and not view.shown)
    advance(3)
    assert(requests[cold]==1 and not view.events.ITEM_DATA_LOAD_RESULT)
    tab.scripts.OnClick()
    assert(requests[cold]==2 and view.shown)
    fire("ITEM_DATA_LOAD_RESULT",cold,true)
    advance(0.1)
    assert(view.rows[2].cells[1].text=="#"..cold, "success can precede item data")
    names[cold]="Dust"
    advance(0.5)
    assert(view.rows[2].cells[1].text=="Dust" and market.Cost(cold,9)==6)
    view.rows[2].edit.scripts.OnClick(view.rows[2].edit)
    assert(view.edit.tiers[1].text=="6c / 9")
    C_AuctionHouse.IsThrottledMessageSystemReady=function() return false end
    view.rows[1].scripts.OnClick(view.rows[1])
    assert(searches==0 and view.shown)
    C_AuctionHouse.IsThrottledMessageSystemReady=function() return true end
    view.rows[1].scripts.OnClick(view.rows[1])
    assert(query=="Ore" and searches==1 and not view.shown and not button.shown and native.displayMode==modes.Buy)
    fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{{itemKey=key(ore),minPrice=1,totalQuantity=900}})
    assert(price(ore,"Ore").price==1 and prices.GetGearSnapshot()==snap and market.Cost(ore,100)==790)
    close()
    faction="Horde"; open()
    assert(not prices.GetGearSnapshot() and not market.Cost(ore,1))
    close(); faction="Alliance"; open()
    advance(901)
    C_AuctionHouse.ReplicateItems()
    close(); open()
    assert(prices.GetGearSnapshot()==snap,"an interrupted scan must preserve the previous gear list")
    prices.SetGearFinder(false)
    advance(901)
    C_AuctionHouse.ReplicateItems()
    local previous=price(invalid,"Other")
    replicate={own,auction(ore,"Ore",2,6),auction(invalid,"Other",1,secret)}
    fire("REPLICATE_ITEM_LIST_UPDATE")
    advance(3)
    assert(settings.lastScanAttempt.status=="partial" and price(invalid,"Other")==previous and not market.Cost(invalid,1))
    assert(market.Cost(ore,2)==6 and not market.Cost(ore,3) and price(ore,"Ore").price==0.01,
        "shared scans still exclude the player from shopping quantities with gear tracking off")
    tab.scripts.OnClick()
    assert(view.shown and view.rows[3].cells[6].text==ns.L.SHOP_OLD)

    -- The first listing can have a name before the item class is cached.
    -- A missing sibling variant affects exact minima, not unrelated items.
    prices.SetGearFinder(true)
    ns.AuctionHelper.ToggleGear()
    local material, firstRead = 321005, true
    names[material], itemClasses[material] = "Herb", 7
    assert(list.SetKeep(material,5))
    local instant = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(ref)
        if ref==material and firstRead then firstRead=false; return material end
        return instant(ref)
    end
    local first = auction(material,"Herb",2,10)
    first.link="item:321005:herb"
    names[first.link]="Herb"
    local other=auction(ring,"Ring of the Owl",1,25)
    other.link="item:321004:owl"
    names[other.link]="Ring of the Owl"
    replicate={first,auction(material,"Herb",3,21),uncommon,other,auction(ring,nil,1,1,false)}
    start()
    fire("REPLICATE_ITEM_LIST_UPDATE")
    advance(3)
    C_Item.GetItemInfoInstant=instant
    local partial = prices.GetGearSnapshot()
    assert(partial.partial and #partial.rows==0 and not market.Cost(ring,1) and not market.GetCurrentPrice(ring,variant),
        "an unresolved sibling prevents publishing unconfirmed variant prices and quantities")
    assert(price(ring,"Ring").price==1 and price(ring,variant).price==10)
    assert(not firstRead and market.Cost(material,5)==31, "class availability must not split a material into two rows")
    prices.SetGearFinder(false)
    prices.SetShoppingList(false)
    assert(not market.Cost(material,1) and not view.shown and button.shown and price(ore,"Ore"))
    prices.SetShoppingList(true)
    assert(not market.Cost(material,1) and view.shown)
    combat=true
    fire("PLAYER_REGEN_DISABLED")
    assert(not view.shown and not button.enabled)
    prices.SetEnabled(false)
    assert(not button.shown and not tab.shown)
    combat=false
    fire("PLAYER_REGEN_ENABLED")
    assert(native.displayMode==modes.Buy and not ns.AuctionHelper.IsShown())
    prices.SetEnabled(true)
    tab.scripts.OnClick()
    assert(view.shown and #controls==2 and #native.Tabs==3)
    close()
    prices.SetShoppingList(false)
    prices.Initialize(data)
    assert(not prices.GetShoppingList() and not prices.GetGearFinder() and prices.GetShowScanButton())
    assert(settings.vendorFinder==false)
    realPrint("PASS: native helper tabs, shared scans, shopping tiers, variant retries, delayed names, manual search, combat and cleanup")
end
