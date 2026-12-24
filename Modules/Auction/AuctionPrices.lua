local _, ns = ...
local L = ns.L
local module = { defaultEnabled = true, defaultShowScanButton = true, defaultCraftingCosts = true, defaultNeutralCut = false,
    defaultGearFinder = true, defaultShoppingList = true, defaultBagValuation = true }
ns.AuctionPrices = module

local scanner = ns.AuctionScanner
local marketData = ns.AuctionMarket
local refresh = ns.AuctionRefresh
local store, search = ns.AuctionQuotes, ns.AuctionSearch
local number, text, validTimestamp = store.IsNumber, store.IsText, store.ValidTimestamp
local db, marketKey
local gearListings, gearSnapshot, shoppingListings, playerAliases
local pendingReply, observedDeadline
local opened, hooked = false, false
local events = CreateFrame("Frame")
local COOLDOWN = 15 * 60
-- DungeonsForever can still be waiting for its first response after a minute.
local EXTERNAL_WAIT = 180

-- If we only see the reply, the last scan is our ordering baseline. Give
-- every browse or search since then priority, even in the same second.
local untrackedSerial = store.NextSerial()

-- Only the current character is identifiable from a full scan. An explicit
-- realm on a listing takes precedence over a matching short name.
local function playerNames()
    local names = {}
    local name, realm = (UnitFullName or UnitName)("player")
    if not UnitFullName or not text(realm) then realm = GetRealmName() end
    local function add(alias)
        if not text(alias) then return end
        names[alias:lower()] = true
        if text(realm) then
            names[(alias .. "-" .. realm):lower()] = true
            names[(alias .. "-" .. realm:gsub("[%s%-]", "")):lower()] = true
        end
    end
    add(name)
    add(ns.GetPlayerName())
    return names
end

local function ownListing(owner, fullName)
    if issecretvalue(fullName) then return false end
    if text(fullName) then return playerAliases[fullName:lower()] end
    return text(owner) and playerAliases[owner:lower()]
end

local function currentMarket()
    local faction = UnitFactionGroup("player")
    local realm = text(faction) and ns.GetRealmKey()
    if text(realm) then return GetCurrentRegion() .. ":" .. realm .. ":" .. faction .. ":" .. GetLocale() end
end

local function selectMarket(key)
    marketKey = key
    store.Select(key)
    marketData.Select(key)
    if pendingReply and pendingReply.market ~= marketKey then pendingReply = nil end
end

function module.IsEnabled()
    return db and db.enabled
end

-- A divided stack buyout may multiply back to just below a whole copper.
function module.NormalizeCopper(amount)
    local nearest = math.floor(amount + 0.5)
    if math.abs(amount - nearest) < 1e-7 then return nearest end
    return amount
end

function module.Money(amount)
    if not number(amount) then return L.AUCTION_UNKNOWN end
    amount = module.NormalizeCopper(amount)
    if amount > 0 and amount < 1 then return "<" .. GetMoneyString(1, true) end
    return GetMoneyString(math.floor(amount), true)
end

function module.GetNeutralCut()
    return db.neutralCut
end

function module.SetNeutralCut(enabled)
    db.neutralCut = enabled
    ns.ItemTips.RefreshTooltips()
    ns.AuctionHelper.RefreshPage()
end

function module.GetCutPercent()
    return module.GetNeutralCut() and 15 or 5
end

-- One sale per displayed quantity. Round down the fee, keeping fractional
-- quotes intact until the batch has been priced.
function module.SaleProceeds(gross)
    gross = module.NormalizeCopper(gross)
    return gross - math.floor(gross * module.GetCutPercent() / 100)
end

function module.GetCraftingCosts()
    return db.craftingCosts
end

function module.SetCraftingCosts(enabled)
    db.craftingCosts = enabled
    ns.CraftingCosts.SetEnabled(db.enabled and enabled)
    ns.ItemTips.RefreshTooltips()
end

function module.GetGearFinder()
    return db.gearFinder
end

function module.GetGearSnapshot()
    if module.IsEnabled() and db.gearFinder and gearSnapshot and gearSnapshot.market == marketKey then
        return gearSnapshot
    end
end

local function refreshHelper()
    ns.AuctionHelper.Refresh(opened, scanner.IsActive())
end

function module.GetShoppingList()
    return db.shoppingList
end

local function updateShopping()
    local enabled = db.enabled and db.shoppingList
    if not enabled then shoppingListings = nil end
    marketData.SyncTracked()
    if ns.ShoppingTracker then ns.ShoppingTracker.SetEnabled(enabled) end
    if ns.CraftingPlan then ns.CraftingPlan.SetEnabled(enabled) end
end

function module.SetShoppingList(enabled)
    db.shoppingList = enabled
    updateShopping()
    refreshHelper()
end

function module.GetBagValuation()
    return db.bagValuation
end

function module.SetBagValuation(enabled)
    db.bagValuation = enabled
    refreshHelper()
end

function module.SetGearFinder(enabled)
    db.gearFinder = enabled
    if not enabled then gearListings, gearSnapshot = nil, nil end
    refreshHelper()
end

function module.IsVendorRejected(id)
    return number(id) and ns.VendorRejections[id] == true
end

-- Keep the price API shared by tooltips, the helper pages and crafting.
module.GearLinkName = store.GearLinkName
module.MatchesGearTarget = store.MatchesGearTarget
module.BrowseKey = store.BrowseKey
module.NewObservation = store.NewObservation

function module.GetPrice(id, name, link, itemKey)
    if module.IsEnabled() then return store.GetPrice(id, name, link, itemKey) end
end

function module.GetObservedPrice(id, name, link)
    if module.IsEnabled() then return store.GetObservedPrice(id, name, link) end
end

function module.CanRefresh()
    return module.IsEnabled() and opened and marketKey ~= nil and not scanner.IsActive()
        and ns.AuctionHelper.IsShown() and not InCombatLockdown()
end

function module.GetScanStatus()
    local remaining = math.max(0, math.ceil(db.nextScanAt - time()))
    local attempt = db.lastScanAttempt
    local incomplete = attempt and attempt.status ~= "complete" and attempt.finished >= db.nextScanAt - COOLDOWN
    local ready = opened and marketKey ~= nil and not scanner.IsActive() and not refresh.IsActive() and remaining == 0
        and not InCombatLockdown() and C_AuctionHouse.IsThrottledMessageSystemReady()
    return remaining, incomplete and attempt.status, ready
end

-- Quantities and offers are staged only once, after the variant is confirmed.
local function addOffer(id, quantity, price, key, kind, name, link, sample)
    local started = sample and GetTimePreciseSec()
    if shoppingListings and shoppingListings[id] then
        marketData.Add(shoppingListings[id], price, quantity)
    end
    if gearListings and kind and quantity == 1 then
        local offer = gearListings[key]
        if not offer or price < offer.price then
            offer = { id = id, name = name, price = price }
            if kind == "bag" then offer.bag = true end
            gearListings[key] = offer
        end
        if price == offer.price and link then offer.link = link end
    end
    if sample then store.RecordScanCall(sample, "sampleOffer", started, true) end
end

local function readScanQuote(scan, index, sample, retry)
    local checkedLink
    if retry and type(retry) == "table" then
        scan.performance.reuseAttempts = scan.performance.reuseAttempts + 1
        local key
        key, checkedLink = store.RetryScanPrice(scan, index, retry, sample)
        if key then
            scan.performance.reusedListings = scan.performance.reusedListings + 1
            if playerAliases and not retry.own then
                addOffer(retry.id, 1, retry.price, key, "gear", retry.name, checkedLink, sample)
            end
            return
        end
    end
    local started = sample and GetTimePreciseSec()
    local listing, _, quantity, _, _, _, _, _, _, buyout, _, _, _, owner, fullName, _, id, ready =
        C_AuctionHouse.GetReplicateItemInfo(index)
    if sample then store.RecordScanCall(sample, "sampleListing", started) end
    if not number(quantity) or not number(buyout) or not number(id) or id == 0 then
        return "quote_fields", number(id) and id or nil
    end
    if quantity == 0 or buyout == 0 then return end
    local price = buyout / quantity
    local key, kind, name, link = store.AddScanPrice(scan, id, price, index, listing, ready, sample, checkedLink)
    if not key then
        -- An incomplete row can still have a full localized variant name.
        -- Never cache a guess about a seller that may finish loading later.
        if name and quantity == 1 and (not playerAliases or text(fullName)) then
            return "item_name", id, { id = id, name = name, price = price,
                own = playerAliases and ownListing(owner, fullName) }
        end
        return "item_name", id
    end
    if kind == false and not (shoppingListings and shoppingListings[id]) then return end
    if not playerAliases or ownListing(owner, fullName) then return end
    addOffer(id, quantity, price, key, kind, name, link, sample)
end

local function saveScan(state)
    if state.unidentified then return "unresolved" end
    local complete = state.skipped == 0
    state.excludedItems, state.missingVariants = 0, 0
    if not complete then
        for _ in pairs(state.invalidPrices) do state.excludedItems = state.excludedItems + 1 end
        for _ in pairs(state.excluded) do state.missingVariants = state.missingVariants + 1 end
        -- An unnamed gear listing cannot establish an exact suffix minimum, but
        -- its itemID/quantity/buyout still contributes to the base-item minimum.
        for key in pairs(state.prices) do
            local id = tonumber(key:match("^(%d+)"))
            if state.invalidPrices[id] or (key:find(":", 1, true) and state.excluded[id]) then state.prices[key] = nil end
        end
    end
    if not next(state.prices) then
        state.saved, state.baseItems = 0, 0
        if complete then state.problem = "no_prices" end
        return "unresolved"
    end
    local changed = {}
    state.saved, state.baseItems = store.Commit(state, state.prices, changed)
    if complete then
        local market = db.markets[state.market]
        market.lastScan, market.lastCount = time(), state.saved
    end
    return complete and "complete" or "partial", changed
end

local function finishScan(scan, status)
    local changed, publishStart
    if not status then
        local started = GetTimePreciseSec()
        status, changed = saveScan(scan)
        publishStart = GetTimePreciseSec()
        scan.performance.saveMs = (publishStart - started) * 1000
    elseif status == "timeout" and not scan.total then
        -- Only the initial wait can resume. Never reuse partially read listings.
        pendingReply = { market = scan.market, stamp = scan.stamp, serial = scan.serial, timedOut = true }
    end
    -- Retain one small outcome record so a failed in-game scan can be
    -- diagnosed after reload without storing the auction listing itself.
    db.lastScanAttempt = { status = status, started = scan.stamp, finished = time(), market = scan.market,
        received = scan.received, total = scan.total, visited = scan.cursor, read = scan.done,
        unread = scan.total and (scan.total - scan.done), pending = scan.pendingCount,
        stalled = math.floor(GetTime() - scan.lastProgress), skipped = scan.skipped,
        excludedItems = scan.excludedItems, missingVariants = scan.missingVariants,
        baseItems = scan.baseItems, saved = scan.saved, performance = scan.performance }
    db.lastScanAttempt.phase = status == "complete" and "complete" or
        (not scan.total and "response" or (scan.cursor < scan.total and "reading" or "item_names"))
    if status ~= "complete" then
        db.lastScanAttempt.reason, db.lastScanAttempt.itemID, db.lastScanAttempt.index = scan.problem, scan.problemID, scan.problemIndex
        if number(scan.problemID) and scan.problemID > 0 then
            local cached = C_Item.IsItemDataCachedByID(scan.problemID)
            if not issecretvalue(cached) and type(cached) == "boolean" then db.lastScanAttempt.itemCached = cached end
        end
    end

    local message = L.AUCTION_SCAN_FAILED
    if status == "complete" then message = L.AUCTION_SCAN_DONE:format(scan.saved)
    elseif status == "partial" then message = L.AUCTION_SCAN_PARTIAL:format(scan.saved, scan.skipped)
    elseif status == "cancelled" then message = L.AUCTION_SCAN_CANCELLED
    elseif status == "timeout" and not scan.total then message = L.AUCTION_SCAN_TIMEOUT end
    print("LitePlus: " .. message)
    local priced = status == "complete" or status == "partial"
    if priced then marketData.FinishScan(scan, shoppingListings) end
    if gearListings and (priced or scan.problem == "no_prices") then
        -- saveScan has removed unproven minima. Never fill gaps from older scans.
        local rows = {}
        for key, offer in pairs(gearListings) do
            if scan.prices[key] then rows[#rows + 1] = offer end
        end
        gearSnapshot = { market = scan.market, time = scan.stamp or scan.received, rows = rows, partial = scan.skipped > 0 }
    end
    gearListings, shoppingListings, playerAliases = nil, nil, nil
    refreshHelper()
    if changed and next(changed) then ns.ItemTips.RefreshPrices(changed) end
    if publishStart then scan.performance.publishMs = (GetTimePreciseSec() - publishStart) * 1000 end
end

local function beginScan(request, responseTimeout)
    refresh.Cancel()
    pendingReply = nil
    local state = request or { market = marketKey, serial = untrackedSerial }
    state.baseKeys = {}
    untrackedSerial = store.NextSerial()
    -- Only an observed request establishes a cooldown, never its reply time.
    if state.stamp then
        observedDeadline = state.stamp + COOLDOWN
        db.nextScanAt = observedDeadline
    end
    gearListings = db.gearFinder and {} or nil
    shoppingListings = marketData.BeginScan()
    playerAliases = (gearListings or shoppingListings) and playerNames() or nil
    scanner.Start(state, responseTimeout, readScanQuote, ns.AuctionHelper.UpdateScanButton, finishScan)
    refreshHelper()
end

function module.StartScan()
    local now = time()
    if not module.IsEnabled() or not db.showScanButton or not ns.AuctionHelper.IsShown()
        or not opened or not marketKey or scanner.IsActive() or refresh.IsActive() or now < db.nextScanAt
        or InCombatLockdown() or not C_AuctionHouse.IsThrottledMessageSystemReady() then return end
    beginScan(module.NewObservation(now), scanner.stallTimeout)
    C_AuctionHouse.ReplicateItems()
end

local function observeScanRequest()
    if not module.IsEnabled() or scanner.IsActive() then return end
    local now = time()
    -- An addon can request a scan from OnShow before our AUCTION_HOUSE_SHOW.
    if not marketKey or not (opened or (AuctionHouseFrame and AuctionHouseFrame:IsShown())) then
        if now >= db.nextScanAt then db.nextScanAt = now + COOLDOWN end
        return
    end
    if now < db.nextScanAt then
        -- A restored deadline may be an old estimate. Only a reply can confirm
        -- the new request. Retries of a request we observed cannot rearm it.
        if db.nextScanAt ~= observedDeadline and not pendingReply then pendingReply = module.NewObservation(now) end
        return
    end
    beginScan(module.NewObservation(now), EXTERNAL_WAIT)
end

local function isRepeatReply()
    -- Results carry no request ID. Without a new request, ignore repeats
    -- during the known cooldown or shortly after an untracked response.
    local last = db.lastScanAttempt
    if not last then return false end
    local now = time()
    return (number(last.started) and now < last.started + COOLDOWN)
        or (number(last.received) and now < last.received + EXTERNAL_WAIT)
end

local function readScanResults()
    if not opened or not marketKey then return end
    local cursor, total = scanner.GetProgress()
    if total then return end
    local count = C_AuctionHouse.GetNumReplicateItems()
    if not number(count) then count = nil end
    if not cursor then
        if not count or count == 0 then return end
        if not pendingReply and isRepeatReply() then return end
        beginScan(pendingReply)
    end
    scanner.Receive(count)
    -- The requesting addon may finish first. With the progress button hidden,
    -- let the player know if we still need the auction house open.
    if scanner.IsActive() and not ns.AuctionHelper.IsScanButtonShown() then print("LitePlus: " .. L.AUCTION_SCAN_READING) end
end

function module.GetScanDetails()
    local market = marketKey and db.markets[marketKey]
    local lastScan = type(market) == "table" and validTimestamp(market.lastScan) and market.lastScan
    local attempt = db.lastScanAttempt
    if scanner.IsActive() or not attempt or attempt.market ~= marketKey or attempt.status == "complete" then
        return lastScan
    end
    return lastScan, attempt, pendingReply and pendingReply.timedOut
end

function module.GetShowScanButton()
    return db.showScanButton
end

function module.SetShowScanButton(show)
    db.showScanButton = show
    refreshHelper()
end

local function notifyPrices(changed)
    if opened and next(changed) then
        ns.AuctionHelper.RefreshPage(changed)
        ns.ItemTips.RefreshPrices(changed)
    end
end

function module.ReadRefreshPage(batch)
    notifyPrices(search.ReadPage(batch))
end

local function closeAuctionHouse()
    opened = false
    refresh.Cancel()
    pendingReply = nil
    store.EndVisit()
    search.EndVisit()
    scanner.Cancel()
    -- Keep observation order with this login's books, including after reopening.
    untrackedSerial = store.NextSerial()
    refreshHelper()
end

events:SetScript("OnEvent", function(_, event, arg, success)
    if event == "PLAYER_ENTERING_WORLD" then
        closeAuctionHouse()
        selectMarket(currentMarket())
    elseif event == "AUCTION_HOUSE_SHOW" then
        opened = true
        selectMarket(currentMarket())
        refreshHelper()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        closeAuctionHouse()
    elseif event == "ADDON_LOADED" and arg == "Blizzard_AuctionHouseUI" then
        refreshHelper()
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
        refreshHelper()
    elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        ns.AuctionHelper.UpdateScanButton()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        readScanResults()
    elseif marketKey then
        -- A purchase confirmed after closing still retires this login's stock.
        local purchase = event == "COMMODITY_PURCHASED" or event == "ITEM_PURCHASED"
        if not opened and not purchase then return end
        local changed
        if event == "ITEM_DATA_LOAD_RESULT" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
            if event == "ITEM_DATA_LOAD_RESULT" and (issecretvalue(success) or success ~= true) then return end
            changed = store.ResolvePending(arg)
            if changed and not next(changed) then
                -- The hovered variant can now be identifiable even if another
                -- key still holds up the batch. Leave market pages alone.
                changed[tostring(arg)] = true
                return ns.ItemTips.RefreshPrices(changed)
            end
        elseif purchase then
            if not module.IsEnabled() or not number(arg) or arg <= 0 or arg % 1 ~= 0 then return end
            changed = {}
            marketData.FinishSearch(arg, module.NewObservation(), nil, false, changed)
        else
            changed = search.ReadResults(event, arg)
        end
        if changed then notifyPrices(changed) end
    end
end)

function module.SetEnabled(enabled)
    db.enabled = enabled
    ns.CraftingCosts.SetEnabled(enabled and db.craftingCosts)
    events:UnregisterAllEvents()
    if enabled then
        for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ADDON_LOADED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
            "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE",
            "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
            "ITEM_KEY_ITEM_INFO_RECEIVED", "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED",
            "COMMODITY_SEARCH_RESULTS_RECEIVED", "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED",
            "COMMODITY_PURCHASED", "ITEM_PURCHASED" }) do
            events:RegisterEvent(event)
        end
        if not hooked then
            hooksecurefunc(C_AuctionHouse, "ReplicateItems", observeScanRequest)
            hooked = true
        end
        selectMarket(currentMarket())
        updateShopping()
        opened = AuctionHouseFrame and AuctionHouseFrame:IsShown() or false
        refreshHelper()
    else
        updateShopping()
        gearListings, gearSnapshot = nil, nil
        closeAuctionHouse()
        selectMarket(nil)
    end
    ns.ItemTips.RefreshPrices()
end

function module.Initialize(saved)
    if type(saved.auctionPrices) ~= "table" then saved.auctionPrices = {} end
    db = saved.auctionPrices
    if type(db.enabled) ~= "boolean" then db.enabled = module.defaultEnabled end
    if type(db.craftingCosts) ~= "boolean" then db.craftingCosts = module.defaultCraftingCosts end
    if type(db.neutralCut) ~= "boolean" then db.neutralCut = module.defaultNeutralCut end
    if type(db.showScanButton) ~= "boolean" then db.showScanButton = module.defaultShowScanButton end
    if type(db.gearFinder) ~= "boolean" then db.gearFinder = module.defaultGearFinder end
    if type(db.shoppingList) ~= "boolean" then db.shoppingList = module.defaultShoppingList end
    if type(db.bagValuation) ~= "boolean" then db.bagValuation = module.defaultBagValuation end
    if type(db.markets) ~= "table" then db.markets = {} end
    if not number(db.nextScanAt) or db.nextScanAt > time() + COOLDOWN then db.nextScanAt = 0 end
    local attempt = db.lastScanAttempt
    if type(attempt) ~= "table" or not text(attempt.status) or not validTimestamp(attempt.finished)
        or (attempt.started ~= nil and not validTimestamp(attempt.started))
        or (attempt.received ~= nil and not validTimestamp(attempt.received))
        or (attempt.total ~= nil and not (number(attempt.total) and number(attempt.read)))
        or (attempt.status == "partial" and not (number(attempt.saved) and number(attempt.skipped))) then
        db.lastScanAttempt = nil
    end
    marketKey = nil
    store.Initialize(db.markets, events)
    marketData.Select(nil)
    module.SetEnabled(db.enabled)
end
