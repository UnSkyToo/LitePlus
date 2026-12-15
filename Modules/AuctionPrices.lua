local _, ns = ...
local L = ns.L
local module = { defaultEnabled = true, defaultShowScanButton = true }
ns.AuctionPrices = module

local db, marketKey, button, scan, buttonTicker
local pendingReply, observedDeadline
local opened, hooked = false, false
local observation = 0
local revisions, pendingObservations, pendingCommodities = {}, {}, {}
local equipmentTypes = {}
local events = CreateFrame("Frame")
local COOLDOWN, BATCH_SIZE = 15 * 60, 250
local STALL_TIMEOUT, NAME_GRACE = 60, 2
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

-- Keep the previous full-name keys for exact gear variants and old saved data.
local function variantKey(id, name)
    if number(id) and id > 0 and text(name) then return id .. ":" .. name end
end

local function isEquipment(id)
    if equipmentTypes[id] ~= nil then return equipmentTypes[id] end
    local class = select(6, C_Item.GetItemInfoInstant(id))
    if not number(class) then return end
    local gear = class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor
    equipmentTypes[id] = gear
    return gear
end

local function selectMarket()
    local faction = UnitFactionGroup("player")
    local realm = text(faction) and ns.GetRealmKey()
    marketKey = text(realm) and (GetCurrentRegion() .. ":" .. realm .. ":" .. faction .. ":" .. GetLocale()) or nil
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
    local market = db.markets[destination]
    if type(market) ~= "table" then market = {}; db.markets[destination] = market end
    if type(market.prices) ~= "table" then market.prices = {} end
    revisions[destination] = revisions[destination] or {}
    local applied = revisions[destination]
    local count, baseItems = 0, 0
    for key, value in pairs(prices) do
        -- A normal AH search can finish while the older replicate snapshot loads.
        -- Event order also distinguishes updates that arrive in the same second.
        local previous = applied[key] or 0
        -- Parts of the same response can resolve separately. Keep their minimum;
        -- a later response can still replace it with a higher market price.
        if previous < serial or (previous == serial and value.price < market.prices[key].price) then
            value.updated = batch.stamp or batch.received
            market.prices[key] = value
            applied[key] = serial
            count = count + 1
            local separator = key:find(":", 1, true)
            if not separator then baseItems = baseItems + 1 end
            if destination == marketKey then
                changed[separator and key:sub(1, separator - 1) or key] = true
            end
        end
    end
    return count, baseItems
end

function module.IsEnabled()
    return db and db.enabled
end

function module.GetPrice(id, name)
    if not module.IsEnabled() or not marketKey then return end
    local key = priceKey(id)
    local market = db.markets[marketKey]
    if not key or type(market) ~= "table" or type(market.prices) ~= "table" then return end
    local exactKey = variantKey(id, name)
    local exact = exactKey and savedQuote(market.prices[exactKey])
    local base = savedQuote(market.prices[key])
    if isEquipment(id) == false then return base or exact, false end
    -- A gear name equal to its base name is not a suffix variant. Old name-keyed
    -- records remain a fallback, but must not hide a newly collected ID quote.
    local baseName = C_Item.GetItemNameByID(id)
    if text(name) and text(baseName) and name == baseName then return base or exact, false end
    if exact then return exact, false end
    return base, base ~= nil
end

local function updateButton()
    if not button or not button:IsShown() then return end
    local remaining = math.max(0, math.ceil(db.nextScanAt - time()))
    if scan then
        if not scan.total then button:SetText(L.AUCTION_SCAN_WAITING)
        elseif scan.cursor < scan.total then button:SetText(L.AUCTION_SCAN_PROGRESS:format(scan.cursor, scan.total))
        else button:SetText(L.AUCTION_SCAN_RESOLVING:format(scan.pendingTail - scan.pendingHead + 1)) end
    elseif remaining > 0 then
        local attempt = db.lastScanAttempt
        local incomplete = attempt and attempt.status ~= "complete" and attempt.finished >= db.nextScanAt - COOLDOWN
        local label = L.AUCTION_SCAN_COOLDOWN
        if incomplete then label = attempt.status == "partial" and L.AUCTION_SCAN_PARTIAL_COOLDOWN or L.AUCTION_SCAN_INCOMPLETE_COOLDOWN end
        button:SetText(label:format(math.floor(remaining / 60), remaining % 60))
    else
        button:SetText(L.AUCTION_SCAN)
    end
    button:SetEnabled(opened and marketKey ~= nil and not scan and remaining == 0
        and not InCombatLockdown() and C_AuctionHouse.IsThrottledMessageSystemReady())
end

local function finishScan(message, status)
    if scan then
        -- Retain one small outcome record so a failed in-game scan can be
        -- diagnosed after reload without storing the auction listing itself.
        db.lastScanAttempt = { status = status, started = scan.stamp, finished = time(), market = scan.market,
            received = scan.received, total = scan.total, visited = scan.cursor, read = scan.done,
            unread = scan.total and (scan.total - scan.done), pending = scan.pendingTail - scan.pendingHead + 1,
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
        if scan.timer then scan.timer:Cancel() end
        if scan.timeout then scan.timeout:Cancel() end
        if scan.itemTimer then scan.itemTimer:Cancel() end
        scan = nil
    end
    if message then print("LitePlus: " .. message) end
    updateButton()
end

local function checkScanTimeout(state)
    if scan ~= state then return end
    local remaining = STALL_TIMEOUT - (GetTime() - state.lastProgress)
    if remaining <= 0 then
        -- Only the initial wait can resume. Never reuse partially read listings.
        if not state.total then
            pendingReply = { market = state.market, stamp = state.stamp, serial = state.serial, timedOut = true }
        end
        finishScan(state.total and L.AUCTION_SCAN_FAILED or L.AUCTION_SCAN_TIMEOUT, "timeout")
    else
        state.timeout = C_Timer.NewTimer(remaining, function() checkScanTimeout(state) end)
    end
end

local function requestItemData(state, id)
    if state.requested[id] then return end
    local cached = C_Item.IsItemDataCachedByID(id)
    if not issecretvalue(cached) and cached == true then return end
    state.requested[id] = GetTime()
    C_Item.RequestLoadItemDataByID(id)
    if state.itemTimer then return end
    -- Retry by itemID independently of the listing queue. A common item can
    -- have thousands of listings ahead of another item that also needs data.
    state.itemTimer = C_Timer.NewTicker(0.4, function()
        if scan ~= state then state.itemTimer:Cancel(); state.itemTimer = nil; return end
        local now = GetTime()
        for itemID, requestedAt in pairs(state.requested) do
            local cached = C_Item.IsItemDataCachedByID(itemID)
            if not issecretvalue(cached) and cached == true then
                state.requested[itemID] = nil
            elseif now - requestedAt >= 0.4 then
                state.requested[itemID] = now
                C_Item.RequestLoadItemDataByID(itemID)
            end
        end
        if not next(state.requested) then state.itemTimer:Cancel(); state.itemTimer = nil end
    end)
end

local function readAuction(state, index)
    -- Read fields 3, 10 and 17 without allocating a table for every listing.
    local _, _, quantity, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id = C_AuctionHouse.GetReplicateItemInfo(index)
    if not number(quantity) or not number(buyout) or not number(id) or id == 0 then
        state.problem, state.problemID, state.problemIndex = "quote_fields", number(id) and id or nil, index
        return false
    end
    if quantity == 0 or buyout == 0 then return true end
    -- Numeric listing fields are usable before names or other item data load.
    -- Always keep the base item quote; names are only needed to refine gear.
    lowest(state.prices, priceKey(id), buyout / quantity)
    if isEquipment(id) == false then return true end
    local name
    local link = C_AuctionHouse.GetReplicateItemLink(index)
    if text(link) then
        local linkedID = C_Item.GetItemInfoInstant(link)
        if number(linkedID) and linkedID == id then name = C_Item.GetItemInfo(link) end
    end
    local key = variantKey(id, name)
    -- The base price is already usable. Only the optional gear variant needs
    -- its full linked name; hasAllInfo is not a gate for numeric quote fields.
    if not key then
        state.problem, state.problemID, state.problemIndex = "item_name", id, index
        requestItemData(state, id)
        return false
    end
    lowest(state.prices, key, buyout / quantity)
    return true
end

local function completeScan(state)
    if state.unidentified then finishScan(L.AUCTION_SCAN_FAILED, "unresolved"); return end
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
        finishScan(L.AUCTION_SCAN_FAILED, "unresolved")
        return
    end
    local complete = state.skipped == 0
    local changed = {}
    state.saved, state.baseItems = commit(state, state.prices, changed)
    if complete then
        local market = db.markets[state.market]
        market.lastScan, market.lastCount = time(), state.saved
    end
    finishScan(complete and L.AUCTION_SCAN_DONE:format(state.saved) or L.AUCTION_SCAN_PARTIAL:format(state.saved, state.skipped),
        complete and "complete" or "partial")
    if next(changed) then ns.ItemTips.RefreshPrices(changed) end
end

local function processScan(state)
    if scan ~= state then return end
    state.timer = nil
    local delay = 0.01
    if state.cursor < state.total then
        local last = math.min(state.cursor + BATCH_SIZE - 1, state.total - 1)
        for index = state.cursor, last do
            if readAuction(state, index) then state.done = state.done + 1
            else
                state.pendingTail = state.pendingTail + 1
                state.pending[state.pendingTail] = index
            end
        end
        state.cursor = last + 1
        -- Item requests continue independently. Wait once, then revisit each unresolved row once.
        if state.cursor == state.total then delay = NAME_GRACE end
    else
        local last = math.min(state.pendingHead + BATCH_SIZE - 1, state.pendingTail)
        for position = state.pendingHead, last do
            local index = state.pending[position]
            state.pending[position] = nil
            if readAuction(state, index) then state.done = state.done + 1
            else
                state.skipped = state.skipped + 1
                if state.problemID and state.problemID > 0 then
                    if state.problem == "quote_fields" then state.invalidPrices[state.problemID] = true
                    else state.excluded[state.problemID] = true end
                else state.unidentified = true end
            end
        end
        state.pendingHead = last + 1
    end
    state.lastProgress = GetTime()
    if state.cursor >= state.total and state.pendingHead > state.pendingTail then
        completeScan(state)
    else
        state.timer = C_Timer.NewTimer(delay, function() processScan(state) end)
        updateButton()
    end
end

local function scanRequest(stamp)
    return { market = marketKey, stamp = stamp, serial = nextObservation() }
end

local function beginScan(request, responseTimeout)
    pendingReply = nil
    local state = request or { market = marketKey, serial = untrackedSerial }
    untrackedSerial = nextObservation()
    -- Only an observed request establishes a cooldown, never its reply time.
    if state.stamp then
        observedDeadline = state.stamp + COOLDOWN
        db.nextScanAt = observedDeadline
    end
    state.cursor, state.done, state.lastProgress = 0, 0, GetTime()
    state.prices, state.pending, state.requested = {}, {}, {}
    state.pendingHead, state.pendingTail = 1, 0
    state.skipped, state.excluded, state.invalidPrices = 0, {}, {}
    scan = state
    if responseTimeout then
        state.timeout = C_Timer.NewTimer(responseTimeout, function() checkScanTimeout(state) end)
        updateButton()
    end
end

local function startScan()
    local now = time()
    if not module.IsEnabled() or not db.showScanButton or not opened or not marketKey or scan or now < db.nextScanAt
        or InCombatLockdown() or not C_AuctionHouse.IsThrottledMessageSystemReady() then return end
    beginScan(scanRequest(now), STALL_TIMEOUT)
    C_AuctionHouse.ReplicateItems()
end

local function observeScanRequest()
    if not module.IsEnabled() or scan then return end
    local now = time()
    -- An addon can request a scan from OnShow before our AUCTION_HOUSE_SHOW.
    if not marketKey or not (opened or (AuctionHouseFrame and AuctionHouseFrame:IsShown())) then
        if now >= db.nextScanAt then db.nextScanAt = now + COOLDOWN end
        return
    end
    if now < db.nextScanAt then
        -- A restored deadline may be an old estimate. Only a reply can confirm
        -- the new request. Retries of a request we observed cannot rearm it.
        if db.nextScanAt ~= observedDeadline and not pendingReply then pendingReply = scanRequest(now) end
        return
    end
    beginScan(scanRequest(now), EXTERNAL_WAIT)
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
    if not opened or not marketKey or (scan and scan.total) then return end
    local total = C_AuctionHouse.GetNumReplicateItems()
    if not scan then
        if not number(total) or total == 0 then return end
        if not pendingReply and isRepeatReply() then return end
        beginScan(pendingReply)
    elseif not number(total) then
        finishScan(L.AUCTION_SCAN_FAILED, "invalid_count")
        return
    end
    if scan.timeout then scan.timeout:Cancel() end
    scan.total, scan.received, scan.lastProgress = total, time(), GetTime()
    checkScanTimeout(scan)
    processScan(scan)
    -- The requesting addon may finish first. With the progress button hidden,
    -- let the player know if we still need the auction house open.
    if scan and not db.showScanButton then print("LitePlus: " .. L.AUCTION_SCAN_READING) end
end

local function showButtonTip()
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(L.AUCTION_SCAN)
    GameTooltip:AddLine(L.AUCTION_SCAN_HINT, 1, 1, 1, true)
    local market = marketKey and db.markets[marketKey]
    if type(market) == "table" and validTimestamp(market.lastScan) then
        GameTooltip:AddLine(L.AUCTION_SCAN_LAST:format(date("%Y-%m-%d %H:%M", market.lastScan)), 0.75, 0.75, 0.75)
    end
    local attempt = db.lastScanAttempt
    if not scan and attempt and attempt.market == marketKey and attempt.status ~= "complete" then
        local message = pendingReply and pendingReply.timedOut and L.AUCTION_SCAN_TIMEOUT or L.AUCTION_SCAN_FAILED
        if attempt.status == "partial" then message = L.AUCTION_SCAN_PARTIAL:format(attempt.saved, attempt.skipped or 0) end
        GameTooltip:AddLine(message, 1, 0.65, 0.2, true)
        if attempt.total then
            GameTooltip:AddLine(L.AUCTION_SCAN_PROGRESS:format(attempt.read, attempt.total), 0.75, 0.75, 0.75)
        end
    end
    GameTooltip:Show()
end

local function setupButton()
    if not module.IsEnabled() or not AuctionHouseFrame or InCombatLockdown() then return end
    if not db.showScanButton then
        if button then button:Hide() end
        return
    end
    if not button then
        -- The title container sits above the portrait frame's NineSlice border.
        button = CreateFrame("Button", "LitePlusAuctionScanButton", AuctionHouseFrame.TitleContainer, "UIPanelButtonTemplate")
        button:SetSize(230, 20)
        button:SetPoint("RIGHT", AuctionHouseFrame.CloseButton, "LEFT", -4, 0)
        button:SetScript("OnClick", startScan)
        button:SetScript("OnEnter", showButtonTip)
        button:SetScript("OnLeave", function() if GameTooltip:IsOwned(button) then GameTooltip:Hide() end end)
        button:SetScript("OnShow", function()
            updateButton()
            if buttonTicker then buttonTicker:Cancel() end
            buttonTicker = C_Timer.NewTicker(1, updateButton)
        end)
        button:SetScript("OnHide", function()
            if buttonTicker then buttonTicker:Cancel(); buttonTicker = nil end
            if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
        end)
        button:Hide()
    end
    button:SetShown(opened)
    updateButton()
end

function module.GetShowScanButton()
    return db.showScanButton
end

function module.SetShowScanButton(show)
    db.showScanButton = show
    setupButton()
end

local function resolveObservation(batch, changed)
    local prices, groups = {}, {}
    for _, quote in ipairs(batch.quotes) do
        local id = quote.itemKey.itemID
        lowest(prices, priceKey(id), quote.price)
        if isEquipment(id) ~= false then
            local group = groups[id]
            if not group then group = { quotes = {}, prices = {} }; groups[id] = group end
            group.quotes[#group.quotes + 1] = quote
            local info = C_AuctionHouse.GetItemKeyInfo(quote.itemKey)
            local key = readable(info) and variantKey(id, info.itemName)
            if key then
                lowest(group.prices, key, quote.price)
            else
                group.missing = true
            end
        end
    end
    -- Different item keys can resolve to the same suffix name. Publish exact
    -- minima only when this response's entire itemID group is resolved, keeping
    -- its already-readable quotes for the eventual merge. Base prices stay immediate.
    for id, group in pairs(groups) do
        if group.missing then
            local pending = pendingObservations[id] or {}
            pendingObservations[id] = pending
            pending[#pending + 1] = { quotes = group.quotes, stamp = batch.stamp, market = batch.market, serial = batch.serial }
        else
            for key, value in pairs(group.prices) do prices[key] = value end
        end
    end
    if next(prices) then commit(batch, prices, changed) end
end

local function addQuote(quotes, itemKey, price)
    if not readable(itemKey) or not number(itemKey.itemID) or not number(price) or price <= 0 then return end
    local copy = { itemID = itemKey.itemID }
    for _, field in ipairs({ "itemLevel", "itemSuffix", "battlePetSpeciesID" }) do
        local value = itemKey[field]
        if issecretvalue(value) or (value ~= nil and not number(value)) then return end
        copy[field] = value or 0
    end
    if copy.battlePetSpeciesID ~= 0 then return end
    quotes[#quotes + 1] = { itemKey = copy, price = price }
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

local function observeCommodity(id, continuing, changed)
    if not number(id) or id == 0 then return end
    local batch = continuing and pendingCommodities[id] or nil
    if not batch then batch = { market = marketKey, stamp = time(), serial = nextObservation() } end
    if not C_AuctionHouse.HasFullCommoditySearchResults(id) then
        pendingCommodities[id] = batch
        return
    end
    pendingCommodities[id] = nil
    local best
    for index = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
        local result = C_AuctionHouse.GetCommoditySearchResultInfo(id, index)
        if readable(result) and number(result.quantity) and result.quantity > 0
            and number(result.unitPrice) and result.unitPrice > 0 then
            best = best and math.min(best, result.unitPrice) or result.unitPrice
        end
    end
    if best then
        local prices = {}
        lowest(prices, priceKey(id), best)
        commit(batch, prices, changed)
    end
end

local function observeItem(itemKey, changed)
    if not readable(itemKey) or not number(itemKey.itemID) or not number(itemKey.itemLevel)
        or not number(itemKey.itemSuffix) or not C_AuctionHouse.HasFullItemSearchResults(itemKey) then return end
    local quotes = {}
    for index = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) do
        local result = C_AuctionHouse.GetItemSearchResultInfo(itemKey, index)
        if readable(result) and number(result.quantity) and result.quantity > 0
            and number(result.buyoutAmount) and result.buyoutAmount > 0 then
            addQuote(quotes, result.itemKey, result.buyoutAmount / result.quantity)
        end
    end
    observe(quotes, changed)
end

local function closeAuctionHouse()
    opened = false
    pendingReply = nil
    wipe(pendingObservations)
    wipe(pendingCommodities)
    if scan then finishScan(L.AUCTION_SCAN_CANCELLED, "cancelled") end
    -- No pending responses remain. Release the scan-sized tables, keeping saved quotes.
    revisions, equipmentTypes = {}, {}
    if button then button:Hide() end
end

events:SetScript("OnEvent", function(_, event, arg)
    if event == "PLAYER_ENTERING_WORLD" then
        closeAuctionHouse()
        selectMarket()
    elseif event == "AUCTION_HOUSE_SHOW" then
        opened = true
        selectMarket()
        setupButton()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        closeAuctionHouse()
    elseif event == "ADDON_LOADED" and arg == "Blizzard_AuctionHouseUI" then
        setupButton()
    elseif event == "PLAYER_REGEN_ENABLED" then
        setupButton()
    elseif event == "PLAYER_REGEN_DISABLED" or event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        updateButton()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        readScanResults()
    elseif opened and marketKey then
        -- A single event can complete several batches. Notify the UI after all writes.
        local changed = {}
        -- Copy observed quotes before another search or closing the AH can clear
        -- the native result buffers. Name-only events resolve these snapshots.
        if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
            observeBrowse(C_AuctionHouse.GetBrowseResults(), changed)
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
            observeBrowse(arg, changed)
        elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" and number(arg) then
            local pending = pendingObservations[arg]
            pendingObservations[arg] = nil
            if pending then
                for _, batch in ipairs(pending) do resolveObservation(batch, changed) end
            end
        elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
            observeCommodity(arg, false, changed)
        elseif event == "COMMODITY_SEARCH_RESULTS_ADDED" then
            observeCommodity(arg, true, changed)
        elseif event == "COMMODITY_SEARCH_RESULTS_RECEIVED" then
            -- This notification carries no itemID. Finish only searches we already observed,
            -- preserving their order relative to newer browse, detail and scan quotes.
            for id in pairs(pendingCommodities) do observeCommodity(id, true, changed) end
        elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
            observeItem(arg, changed)
        end
        if next(changed) then ns.ItemTips.RefreshPrices(changed) end
    end
end)

function module.SetEnabled(enabled)
    db.enabled = enabled
    events:UnregisterAllEvents()
    if enabled then
        for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ADDON_LOADED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
            "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE",
            "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
            "ITEM_KEY_ITEM_INFO_RECEIVED", "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED",
            "COMMODITY_SEARCH_RESULTS_RECEIVED", "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED" }) do
            events:RegisterEvent(event)
        end
        if not hooked then
            hooksecurefunc(C_AuctionHouse, "ReplicateItems", observeScanRequest)
            hooked = true
        end
        selectMarket()
        opened = AuctionHouseFrame and AuctionHouseFrame:IsShown() or false
        setupButton()
    else
        closeAuctionHouse()
    end
    ns.ItemTips.RefreshPrices()
end

function module.Initialize(saved)
    if type(saved.auctionPrices) ~= "table" then saved.auctionPrices = {} end
    db = saved.auctionPrices
    if type(db.enabled) ~= "boolean" then db.enabled = module.defaultEnabled end
    if type(db.showScanButton) ~= "boolean" then db.showScanButton = module.defaultShowScanButton end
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
    module.SetEnabled(db.enabled)
end
