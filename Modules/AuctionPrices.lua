local _, ns = ...
local L = ns.L
local module = { defaultEnabled = true, defaultShowScanButton = true, defaultCraftingCosts = true,
    defaultGearFinder = true, defaultVendorFinder = true, defaultShoppingList = true, defaultBagValuation = true }
ns.AuctionPrices = module

local scanner = ns.AuctionScanner
local marketData = ns.AuctionMarket
local refresh = ns.AuctionRefresh
local db, marketKey
local gearListings, gearSnapshot, shoppingListings
local vendorListings, vendorSnapshot, playerAliases
local pendingReply, observedDeadline
local opened, hooked = false, false
local observation = 0
local revisions, pendingObservations = {}, {}
local pendingCommodities, pendingItems = {}, {}
local equipmentTypes = {}
local events = CreateFrame("Frame")
local COOLDOWN = 15 * 60
-- DungeonsForever can still be waiting for its first response after a minute.
local EXTERNAL_WAIT = 180

local function number(value)
    return not issecretvalue(value) and type(value) == "number" and value >= 0 and value < math.huge
end

local function text(value)
    return not issecretvalue(value) and type(value) == "string" and value ~= ""
end

local function readable(value)
    return not issecretvalue(value) and type(value) == "table" and canaccesstable(value)
end

local function priceKey(id)
    if number(id) and id > 0 then return tostring(id) end
end

local function itemName(value)
    if text(value) and value ~= RETRIEVING_ITEM_INFO then return value end
end

local function itemKeyName(key)
    local info = C_AuctionHouse.GetItemKeyInfo(key)
    if readable(info) then return itemName(info.itemName) end
end

-- Forever can show the base name on one side and the localized variant on
-- the other. Compare whole names so prefixes and suffixes work alike.
local function gearName(base, linked, other)
    if not linked or not other or linked == other then return linked or other end
    if linked == base then return other end
    if other == base then return linked end
    -- Two different variants cannot establish a minimum for either one.
end

function module.GearLinkName(base, link, infoName)
    return gearName(itemName(base), itemName(C_Item.GetItemNameByID(link)), itemName(infoName))
end

-- Only replicate rows carry a completion flag. A search must wait for
-- the link's own data. Return nil for pending names and false for conflicts.
local function listingName(id, listing, link, scanReady)
    local base = itemName(C_Item.GetItemNameByID(id))
    local linked
    if text(link) then
        local linkedID = C_Item.GetItemInfoInstant(link)
        if not number(linkedID) or linkedID == 0 then return end
        if linkedID ~= id then return false end
        linked = itemName(C_Item.GetItemNameByID(link))
        if not linked or linked == base then
            local full = itemName(C_Item.GetItemInfo(link))
            if not full and scanReady == nil then return end
            linked = full or linked
        end
    end
    local name = gearName(base, linked, itemName(listing))
    if not name and base and linked then return false end
    if not name then return end
    -- A plain link can acquire its variant when the listing finishes loading.
    if scanReady == false and (not linked or name == base) then return end
    return name, linked == name and link or nil
end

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

-- Keep the previous full-name keys for exact gear variants and old saved data.
local function variantKey(id, name)
    if number(id) and id > 0 and itemName(name) then return id .. ":" .. name end
end

local function equipmentType(id)
    local kind = equipmentTypes[id]
    if kind ~= nil then return kind end
    local class, subclass = select(6, C_Item.GetItemInfoInstant(id))
    if not number(class) then return end
    if class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor then
        kind = "gear"
    elseif class == Enum.ItemClass.Container and number(subclass) and subclass == Enum.ItemContainerSubclass.Bag then
        kind = "bag"
    else
        kind = false
    end
    equipmentTypes[id] = kind
    return kind
end

local function mayHaveVariants(id)
    local kind = equipmentType(id)
    return kind == nil or kind == "gear"
end

local function selectMarket()
    local faction = UnitFactionGroup("player")
    local realm = text(faction) and ns.GetRealmKey()
    local key = text(realm) and (GetCurrentRegion() .. ":" .. realm .. ":" .. faction .. ":" .. GetLocale()) or nil
    if marketKey ~= key then revisions = {} end
    marketKey = key
    marketData.Select(key)
    if pendingReply and pendingReply.market ~= marketKey then pendingReply = nil end
end

local function validTimestamp(value)
    return number(value) and value % 1 == 0 and value <= time()
end

local function savedQuote(quote)
    if type(quote) == "table" and number(quote.price) and quote.price > 0 and validTimestamp(quote.updated) then
        return quote
    end
end

local function lowest(prices, key, price)
    if key and number(price) and price > 0 and (not prices[key] or price < prices[key].price) then
        prices[key] = { price = price }
    end
end

local function nextObservation()
    observation = observation + 1
    return observation
end

-- If we only see the reply, the last scan is our ordering baseline. Give
-- every browse or search since then priority, even in the same second.
local untrackedSerial = nextObservation()

local function commit(batch, prices, changed)
    local destination, serial = batch.market, batch.serial
    if destination ~= marketKey then return 0, 0 end
    local market = db.markets[destination]
    if type(market) ~= "table" then market = {}; db.markets[destination] = market end
    if type(market.prices) ~= "table" then market.prices = {} end
    local count, baseItems = 0, 0
    for key, value in pairs(prices) do
        -- A normal AH search can finish while the older replicate snapshot loads.
        -- Event order also distinguishes updates that arrive in the same second.
        local previous = revisions[key] or 0
        -- Parts of the same response can resolve separately. Keep their minimum;
        -- a later response can still replace it with a higher market price.
        if previous < serial or (previous == serial and value.price < market.prices[key].price) then
            value.updated = batch.stamp or batch.received
            market.prices[key] = value
            revisions[key] = serial
            count = count + 1
            local separator = key:find(":", 1, true)
            if not separator then baseItems = baseItems + 1 end
            changed[separator and key:sub(1, separator - 1) or key] = true
        end
    end
    return count, baseItems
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

-- Vendor Deals is suspended in the TOC. Ignore saved opt-ins without erasing them.
function module.HasVendorFinder()
    return ns.AuctionVendor ~= nil and ns.VendorFinder ~= nil
end

function module.GetVendorFinder()
    return module.HasVendorFinder() and db.vendorFinder
end

function module.GetVendorSnapshot()
    if module.IsEnabled() and module.GetVendorFinder() and vendorSnapshot and vendorSnapshot.market == marketKey then
        return vendorSnapshot
    end
end

function module.SetVendorFinder(enabled)
    if not module.HasVendorFinder() then return end
    db.vendorFinder = enabled
    if not enabled then vendorListings, vendorSnapshot = nil, nil end
    refreshHelper()
end

function module.GetPrice(id, name, link, itemKey)
    if not module.IsEnabled() or not marketKey then return end
    local key = priceKey(id)
    local market = db.markets[marketKey]
    if not key or type(market) ~= "table" or type(market.prices) ~= "table" then return end
    local gear = mayHaveVariants(id)
    local baseName = gear and itemName(C_Item.GetItemNameByID(id))
    if gear and text(link) then
        -- Prefer the selected variant, but a plain key can have a more specific link.
        local listed = itemKey and itemKeyName(itemKey)
        if listed and listed ~= baseName then name = listed
        else name = module.GearLinkName(baseName, link, name) end
    end
    local exactKey = variantKey(id, name)
    local exact = exactKey and savedQuote(market.prices[exactKey])
    local base = savedQuote(market.prices[key])
    if not gear then return base or exact, false end
    -- A gear name equal to its base name is not a suffix variant. Old name-keyed
    -- records remain a fallback, but must not hide a newly collected ID quote.
    if baseName and itemName(name) == baseName then return base or exact, false end
    -- While the base name is loading, a readable suffix name is a temporary
    -- tooltip reference only. Neither saved prices nor valuations use it.
    if not baseName and exactKey and pendingObservations[id] then
        local serial = revisions[exactKey] or 0
        for _, batch in ipairs(pendingObservations[id]) do
            local candidate = batch.candidates and batch.candidates[exactKey]
            if candidate and batch.market == marketKey and batch.serial > serial then
                exact, serial = candidate, batch.serial
            end
        end
    end
    if exact then return exact, false end
    return base, base ~= nil
end

-- A tooltip may fall back to a different suffix. Only use a confirmed
-- matching name for a gear valuation, including an unsuffixed item.
function module.GetObservedPrice(id, name, link)
    if not module.IsEnabled() or not marketKey then return end
    local key = priceKey(id)
    if not key then return end
    if mayHaveVariants(id) then
        if text(link) then name = module.GearLinkName(C_Item.GetItemNameByID(id), link, name) end
        key = variantKey(id, name)
    end
    local serial = key and revisions[key]
    if not serial then return end
    return savedQuote(db.markets[marketKey].prices[key]), serial, key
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

local function readScanQuote(prices, index)
    local listing, _, quantity, _, _, _, _, _, _, buyout, _, _, _, owner, fullName, _, id, ready =
        C_AuctionHouse.GetReplicateItemInfo(index)
    if not number(quantity) or not number(buyout) or not number(id) or id == 0 then
        return "quote_fields", number(id) and id or nil
    end
    if quantity == 0 or buyout == 0 then return end
    -- Numeric listing fields are usable before names or other item data load.
    -- Always keep the base item quote; names are only needed to refine gear.
    local price = buyout / quantity
    local key = priceKey(id)
    lowest(prices, key, price)
    local kind = equipmentType(id)
    local name, link
    if kind == nil or kind == "gear" then
        name, link = listingName(id, listing, C_AuctionHouse.GetReplicateItemLink(index),
            not issecretvalue(ready) and ready == true)
        key = variantKey(id, name)
        if not key then return "item_name", id end
        lowest(prices, key, price)
    elseif not kind and not vendorListings and not (shoppingListings and shoppingListings[id]) then
        return
    end
    -- Keep a separate, session-only list. A listing name may be enough for
    -- pricing even when its link would score the wrong random attributes.
    if not playerAliases or ownListing(owner, fullName) then return end
    -- Only add quantities once the row is resolved. Name retries may have
    -- already contributed to the minimum above.
    if shoppingListings and shoppingListings[id] then
        marketData.Add(shoppingListings[id], price, quantity)
    end
    if vendorListings then
        ns.AuctionVendor.Add(vendorListings, id, quantity, buyout, key, name, link)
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
end

local function saveScan(state)
    if state.unidentified then return "unresolved" end
    state.excludedItems, state.missingVariants = 0, 0
    for _ in pairs(state.invalidPrices) do state.excludedItems = state.excludedItems + 1 end
    for _ in pairs(state.excluded) do state.missingVariants = state.missingVariants + 1 end
    -- An unnamed gear listing cannot establish an exact suffix minimum, but
    -- its itemID/quantity/buyout still contributes to the base-item minimum.
    for key in pairs(state.prices) do
        local id = tonumber(key:match("^(%d+)"))
        if state.invalidPrices[id] or (key:find(":", 1, true) and state.excluded[id]) then state.prices[key] = nil end
    end
    if not next(state.prices) then
        state.saved, state.baseItems = 0, 0
        if state.skipped == 0 then state.problem = "no_prices" end
        return "unresolved"
    end
    local complete = state.skipped == 0
    local changed = {}
    state.saved, state.baseItems = commit(state, state.prices, changed)
    if complete then
        local market = db.markets[state.market]
        market.lastScan, market.lastCount = time(), state.saved
    end
    return complete and "complete" or "partial", changed
end

local function finishScan(scan, status)
    local changed
    if not status then
        status, changed = saveScan(scan)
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
        baseItems = scan.baseItems, saved = scan.saved }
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
    local publish = priced or scan.problem == "no_prices"
    if gearListings and publish then
        -- saveScan has removed unproven minima. Never fill gaps from older scans.
        local rows = {}
        for key, offer in pairs(gearListings) do
            if scan.prices[key] then rows[#rows + 1] = offer end
        end
        gearSnapshot = { market = scan.market, time = scan.stamp or scan.received, rows = rows, partial = scan.skipped > 0 }
    end
    if vendorListings and publish then vendorSnapshot = ns.AuctionVendor.Finish(vendorListings, scan) end
    gearListings, vendorListings, shoppingListings, playerAliases = nil, nil, nil, nil
    refreshHelper()
    if changed and next(changed) then ns.ItemTips.RefreshPrices(changed) end
end

function module.NewObservation(stamp)
    return { market = marketKey, stamp = stamp or time(), serial = nextObservation() }
end

local function beginScan(request, responseTimeout)
    refresh.Cancel()
    pendingReply = nil
    local state = request or { market = marketKey, serial = untrackedSerial }
    untrackedSerial = nextObservation()
    -- Only an observed request establishes a cooldown, never its reply time.
    if state.stamp then
        observedDeadline = state.stamp + COOLDOWN
        db.nextScanAt = observedDeadline
    end
    gearListings = db.gearFinder and {} or nil
    vendorListings = module.GetVendorFinder() and {} or nil
    shoppingListings = marketData.BeginScan()
    playerAliases = (gearListings or vendorListings or shoppingListings) and playerNames() or nil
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

local function resolveObservation(batch, changed)
    local prices, groups = {}, {}
    for _, quote in ipairs(batch.quotes) do
        local id = quote.itemKey.itemID
        lowest(prices, priceKey(id), quote.price)
        if mayHaveVariants(id) then
            local group = groups[id]
            if not group then group = { quotes = {}, prices = {} }; groups[id] = group end
            group.quotes[#group.quotes + 1] = quote
            local name = itemKeyName(quote.itemKey)
            if name and quote.link then name = listingName(id, name, quote.link) end
            -- A nonzero suffix can report just the base name before its
            -- localized name loads. A full result link can still resolve it.
            if name and quote.itemKey.itemSuffix ~= 0 then
                local base = itemName(C_Item.GetItemNameByID(id))
                if base == name then name = nil
                elseif not base then group.awaitingBase = true end
            end
            if name == nil then
                group.missing = true
            elseif name == false then
                group.conflict = true
            else
                lowest(group.prices, variantKey(id, name), quote.price)
            end
        end
    end
    -- Different item keys can resolve to the same suffix name. Publish exact
    -- minima only when this response's entire itemID group is resolved, keeping
    -- its already-readable quotes for the eventual merge. Base prices stay immediate.
    for id, group in pairs(groups) do
        if (group.missing or group.awaitingBase) and not group.conflict then
            if not next(pendingObservations) then events:RegisterEvent("ITEM_DATA_LOAD_RESULT") end
            local pending = pendingObservations[id] or {}
            pendingObservations[id] = pending
            local candidates
            if not group.missing then
                candidates = group.prices
                for _, candidate in pairs(candidates) do candidate.updated = batch.stamp end
                if not batch.candidates then changed[tostring(id)] = true end
            end
            pending[#pending + 1] = { quotes = group.quotes, stamp = batch.stamp, market = batch.market,
                serial = batch.serial, candidates = candidates }
        elseif not group.conflict then
            for key, value in pairs(group.prices) do prices[key] = value end
        end
    end
    if next(prices) then commit(batch, prices, changed) end
end

local function copyItemKey(itemKey)
    if not readable(itemKey) or not number(itemKey.itemID) then return end
    local level, suffix, pet = itemKey.itemLevel, itemKey.itemSuffix, itemKey.battlePetSpeciesID
    if issecretvalue(level) or issecretvalue(suffix) or issecretvalue(pet) then return end
    if (level ~= nil and not number(level)) or (suffix ~= nil and not number(suffix))
        or (pet ~= nil and pet ~= 0) then return end
    return C_AuctionHouse.MakeItemKey(itemKey.itemID, level, suffix)
end

function module.BrowseKey(itemKey)
    local key = copyItemKey(itemKey)
    if key then return key.itemID .. ":" .. key.itemLevel .. ":" .. key.itemSuffix, key end
end

function module.MatchesGearTarget(target, itemKey, link, infoName)
    local key = copyItemKey(itemKey)
    if not key or key.itemID ~= target.id or not text(link) or not itemName(infoName) then return false end
    local linkID = C_Item.GetItemInfoInstant(link)
    if not number(linkID) or linkID ~= target.id then return false end
    local base = itemName(C_Item.GetItemNameByID(key.itemID))
    if key.itemSuffix ~= 0 and (not base or base == target.name) then return false end
    local linked = module.GearLinkName(base, link, infoName)
    if not linked then return false end
    local listed = itemKeyName(key)
    return listed ~= nil and gearName(base, linked, listed) == target.name
end

local function addQuote(quotes, itemKey, price, link, searchKey)
    if not number(price) or price <= 0 then return end
    local copy = copyItemKey(itemKey)
    if not copy or (searchKey and copy.itemID ~= searchKey.itemID) then return end
    if searchKey and copy.itemSuffix == 0 and searchKey.itemSuffix ~= 0 then
        copy = copyItemKey(searchKey)
    end
    quotes[#quotes + 1] = { itemKey = copy, price = price, link = text(link) and link or nil }
    return true
end

local function observe(quotes, changed)
    if #quotes == 0 then return end
    resolveObservation({ quotes = quotes, market = marketKey, stamp = time(), serial = nextObservation() }, changed)
end

local function observeBrowse(results, changed)
    if not readable(results) then return end
    local quotes = {}
    for _, result in ipairs(results) do
        if readable(result) and number(result.totalQuantity) and result.totalQuantity > 0 then
            addQuote(quotes, result.itemKey, result.minPrice)
        end
    end
    observe(quotes, changed)
end

-- Only a complete response to our exact set of keys can establish absence.
-- A normal browse can be filtered and must never invalidate missing rows.
local function observeValuation(batch, changed)
    local results = C_AuctionHouse.GetBrowseResults()
    local full = C_AuctionHouse.HasFullBrowseResults()
    if not readable(results) or issecretvalue(full) or type(full) ~= "boolean" then
        refresh.Complete(false)
        return
    end
    local quotes, found, invalid = {}, {}, {}
    for _, row in ipairs(results) do
        local token = readable(row) and module.BrowseKey(row.itemKey)
        if not batch.targets[token] then
            refresh.Complete(false)
            return
        end
        if not number(row.totalQuantity) or row.totalQuantity % 1 ~= 0
            or (row.totalQuantity > 0 and (not number(row.minPrice) or row.minPrice == 0)) then
            invalid[row.itemKey.itemID] = true
        elseif row.totalQuantity > 0 then
            found[token] = math.min(found[token] or row.minPrice, row.minPrice)
        end
    end
    if not full then refresh.More(#results); return end
    -- Isolate unreadable minima by ID just like the full scan. Keep valid
    -- quotes for other IDs in the batch, including newly available stock.
    for token, target in pairs(batch.targets) do
        local id = target.key.itemID
        if not invalid[id] then
            if found[token] then
                quotes[#quotes + 1] = { itemKey = target.key, price = found[token] }
            else
                marketData.RetireQuote(id, batch, changed, variantKey(id, target.name))
            end
        end
    end
    batch.quotes = quotes
    if #quotes > 0 then resolveObservation(batch, changed) end
    for token in pairs(found) do
        local target = batch.targets[token]
        local id = target.key.itemID
        if target.name and (revisions[variantKey(id, target.name)] or 0) < batch.serial then
            invalid[id] = true -- Still waiting for a confirmed suffix name.
        end
    end
    refresh.Complete(not next(invalid))
end

local function observeCommodity(id, continuing, changed)
    if not number(id) or id == 0 then return end
    local request = refresh.Detail(id)
    -- An old page or payload-free RECEIVED can arrive while the new query
    -- still awaits its first UPDATED. It cannot complete the new refresh.
    if request and continuing and pendingCommodities[id] ~= request then return end
    local batch = request or continuing and pendingCommodities[id] or module.NewObservation()
    local full = C_AuctionHouse.HasFullCommoditySearchResults(id)
    if request and not refresh.HasResults(request, full) then return end
    if issecretvalue(full) or not full then
        pendingCommodities[id] = batch
        if request then refresh.More(C_AuctionHouse.GetNumCommoditySearchResults(id)) end
        return
    end
    pendingCommodities[id] = nil
    local best
    local entries = marketData.BeginSearch(id)
    local size = C_AuctionHouse.GetNumCommoditySearchResults(id)
    if not number(size) or size % 1 ~= 0 then size, entries = 0, nil end
    for index = 1, size do
        local result = C_AuctionHouse.GetCommoditySearchResultInfo(id, index)
        if readable(result) and number(result.quantity) and result.quantity > 0 and result.quantity % 1 == 0
            and number(result.unitPrice) and result.unitPrice > 0 then
            best = best and math.min(best, result.unitPrice) or result.unitPrice
            if entries then
                local owned = result.numOwnerItems
                if number(owned) and owned <= result.quantity then
                    marketData.Add(entries, result.unitPrice, result.quantity - owned)
                else
                    entries = nil
                end
            end
        else
            -- Even a full search can have an unreadable cheaper tier.
            best, entries = nil, nil
            break
        end
    end
    marketData.FinishSearch(id, batch, entries, best, changed)
    if best then
        local prices = {}
        lowest(prices, priceKey(id), best)
        commit(batch, prices, changed)
    end
    if request then refresh.Complete(entries ~= nil) end
end

local function observeItem(itemKey, continuing, changed)
    if not readable(itemKey) or not number(itemKey.itemID) or not number(itemKey.itemLevel)
        or not number(itemKey.itemSuffix) or issecretvalue(itemKey.battlePetSpeciesID)
        or (itemKey.battlePetSpeciesID or 0) ~= 0 then return end
    -- ADDED can arrive after a newer scan. Keep the original observation
    -- order for each variant, even when Blizzard supplies a fresh key table.
    local key = itemKey.itemID .. ":" .. itemKey.itemLevel .. ":" .. itemKey.itemSuffix
    local request = refresh.Detail(itemKey.itemID, itemKey)
    if request and continuing and pendingItems[key] ~= request then return end
    local batch = request or continuing and pendingItems[key] or module.NewObservation()
    local full = C_AuctionHouse.HasFullItemSearchResults(itemKey)
    if request and not refresh.HasResults(request, full) then return end
    if issecretvalue(full) or not full then
        pendingItems[key] = batch
        if request then refresh.More(C_AuctionHouse.GetNumItemSearchResults(itemKey)) end
        return
    end
    pendingItems[key] = nil
    local id, quotes = itemKey.itemID, {}
    local entries = marketData.BeginSearch(id)
    batch.quotes = quotes
    local size = C_AuctionHouse.GetNumItemSearchResults(itemKey)
    if not number(size) or size % 1 ~= 0 then size, entries = 0, nil end
    for index = 1, size do
        local result = C_AuctionHouse.GetItemSearchResultInfo(itemKey, index)
        if not readable(result) or issecretvalue(result.buyoutAmount)
            or (result.buyoutAmount ~= nil and not number(result.buyoutAmount)) then
            wipe(quotes)
            entries = nil
            break
        elseif result.buyoutAmount and result.buyoutAmount > 0 then
            -- Forever groups listings at a unit buyout here. Only replicate
            -- rows report a stack total. A bid-only row needs no quantity.
            local unit, count = result.buyoutAmount, result.quantity
            if not number(count) or count == 0 or count % 1 ~= 0
                or not addQuote(quotes, result.itemKey, unit, result.itemLink, itemKey) then
                wipe(quotes)
                entries = nil
                break
            end
            if entries then
                local owner, account = result.containsOwnerItem, result.containsAccountItem
                if not canaccessallvalues(owner, account) or type(owner) ~= "boolean" or type(account) ~= "boolean" then
                    entries = nil
                elseif not owner and not account then
                    marketData.Add(entries, unit, count)
                elseif count > 1 and (issecretvalue(result.totalNumberOfOwners) or result.totalNumberOfOwners ~= 1) then
                    -- No owner quantities are available for a mixed item row.
                    entries = nil
                end
            end
        end
    end
    local variant
    if #quotes == 0 and itemKey.itemSuffix ~= 0 and mayHaveVariants(id) then
        local base, name = itemName(C_Item.GetItemNameByID(id)), itemKeyName(itemKey)
        if base and name and name ~= base then variant = variantKey(id, name) end
    end
    marketData.FinishSearch(id, batch, entries, #quotes > 0, changed, variant)
    if #quotes > 0 then resolveObservation(batch, changed) end
    if request then refresh.Complete(entries ~= nil) end
end

local function notifyPrices(changed)
    if opened and next(changed) then
        ns.AuctionHelper.RefreshPage(changed)
        ns.ItemTips.RefreshPrices(changed)
    end
end

function module.ReadRefreshPage(batch)
    local changed = {}
    if batch.commodity then observeCommodity(batch.key.itemID, true, changed)
    else observeItem(batch.key, true, changed) end
    notifyPrices(changed)
end

local function closeAuctionHouse()
    opened = false
    refresh.Cancel()
    pendingReply = nil
    wipe(pendingObservations)
    events:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    wipe(pendingCommodities)
    wipe(pendingItems)
    scanner.Cancel()
    -- Keep observation order with this login's books, including after reopening.
    untrackedSerial = nextObservation()
    equipmentTypes = {}
    refreshHelper()
end

events:SetScript("OnEvent", function(_, event, arg, success)
    if event == "PLAYER_ENTERING_WORLD" then
        closeAuctionHouse()
        selectMarket()
    elseif event == "AUCTION_HOUSE_SHOW" then
        opened = true
        selectMarket()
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
        local pending
        if event == "ITEM_DATA_LOAD_RESULT" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
            if event == "ITEM_DATA_LOAD_RESULT" and (issecretvalue(success) or success ~= true) then return end
            pending = number(arg) and pendingObservations[arg]
            if not pending then return end
        end
        -- A single event can complete several batches. Notify the UI after all writes.
        local changed = {}
        -- Copy observed quotes before another search or closing the AH can clear
        -- the native result buffers. Name-only events resolve these snapshots.
        if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
            local batch = refresh.Browse()
            if batch then observeValuation(batch, changed)
            elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then observeBrowse(C_AuctionHouse.GetBrowseResults(), changed)
            else observeBrowse(arg, changed) end
        elseif pending then
            pendingObservations[arg] = nil
            for _, batch in ipairs(pending) do resolveObservation(batch, changed) end
            if not next(pendingObservations) then events:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
        elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
            observeCommodity(arg, false, changed)
        elseif event == "COMMODITY_SEARCH_RESULTS_ADDED" then
            observeCommodity(arg, true, changed)
        elseif event == "COMMODITY_SEARCH_RESULTS_RECEIVED" then
            -- This notification carries no itemID. Finish only searches we already observed,
            -- preserving their order relative to newer browse, detail and scan quotes.
            for id in pairs(pendingCommodities) do observeCommodity(id, true, changed) end
        elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
            observeItem(arg, event == "ITEM_SEARCH_RESULTS_ADDED", changed)
        elseif purchase and module.IsEnabled() and number(arg) and arg > 0 and arg % 1 == 0 then
            marketData.FinishSearch(arg, module.NewObservation(), nil, false, changed)
        end
        notifyPrices(changed)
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
        selectMarket()
        updateShopping()
        opened = AuctionHouseFrame and AuctionHouseFrame:IsShown() or false
        refreshHelper()
    else
        updateShopping()
        gearListings, gearSnapshot = nil, nil
        vendorListings, vendorSnapshot = nil, nil
        closeAuctionHouse()
        marketKey, revisions = nil, {}
        marketData.Select(nil)
    end
    ns.ItemTips.RefreshPrices()
end

function module.Initialize(saved)
    if type(saved.auctionPrices) ~= "table" then saved.auctionPrices = {} end
    db = saved.auctionPrices
    if type(db.enabled) ~= "boolean" then db.enabled = module.defaultEnabled end
    if type(db.craftingCosts) ~= "boolean" then db.craftingCosts = module.defaultCraftingCosts end
    if type(db.showScanButton) ~= "boolean" then db.showScanButton = module.defaultShowScanButton end
    if type(db.gearFinder) ~= "boolean" then db.gearFinder = module.defaultGearFinder end
    if type(db.shoppingList) ~= "boolean" then db.shoppingList = module.defaultShoppingList end
    if type(db.bagValuation) ~= "boolean" then db.bagValuation = module.defaultBagValuation end
    if module.HasVendorFinder() and type(db.vendorFinder) ~= "boolean" then db.vendorFinder = module.defaultVendorFinder end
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
    marketKey, revisions = nil, {}
    marketData.Select(nil)
    module.SetEnabled(db.enabled)
end
