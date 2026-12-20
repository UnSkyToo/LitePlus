local _, ns = ...
local store, marketData, refresh = ns.AuctionQuotes, ns.AuctionMarket, ns.AuctionRefresh
local number, readable = store.IsNumber, store.IsReadable
local search = {}
ns.AuctionSearch = search

local pendingCommodities, pendingItems = {}, {}

function search.EndVisit()
    wipe(pendingCommodities)
    wipe(pendingItems)
end

local function observeBrowse(results, changed)
    if not readable(results) then return end
    local quotes = {}
    for _, result in ipairs(results) do
        if readable(result) and number(result.totalQuantity) and result.totalQuantity > 0 then
            store.Add(quotes, result.itemKey, result.minPrice)
        end
    end
    if #quotes == 0 then return end
    local batch = store.NewObservation()
    batch.quotes = quotes
    store.Resolve(batch, changed)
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
        local token = readable(row) and store.BrowseKey(row.itemKey)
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
                marketData.RetireQuote(id, batch, changed, store.VariantKey(id, target.name))
            end
        end
    end
    batch.quotes = quotes
    if #quotes > 0 then store.Resolve(batch, changed) end
    for token in pairs(found) do
        local target = batch.targets[token]
        local id = target.key.itemID
        if target.name and store.VariantRevision(id, target.name) < batch.serial then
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
    local batch = request or continuing and pendingCommodities[id] or store.NewObservation()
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
    if best then store.SaveCommodity(batch, id, best, changed) end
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
    local batch = request or continuing and pendingItems[key] or store.NewObservation()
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
                or not store.Add(quotes, result.itemKey, unit, result.itemLink, itemKey) then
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
    if #quotes == 0 then variant = store.SearchVariant(itemKey) end
    marketData.FinishSearch(id, batch, entries, #quotes > 0, changed, variant)
    if #quotes > 0 then store.Resolve(batch, changed) end
    if request then refresh.Complete(entries ~= nil) end
end

function search.ReadPage(batch)
    local changed = {}
    if batch.commodity then observeCommodity(batch.key.itemID, true, changed)
    else observeItem(batch.key, true, changed) end
    return changed
end

-- Copy observed quotes before another search or closing the AH can clear
-- the native result buffers. One event can complete several batches.
function search.ReadResults(event, arg)
    local changed = {}
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        local batch = refresh.Browse()
        if batch then observeValuation(batch, changed)
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then observeBrowse(C_AuctionHouse.GetBrowseResults(), changed)
        else observeBrowse(arg, changed) end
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
    end
    return changed
end
