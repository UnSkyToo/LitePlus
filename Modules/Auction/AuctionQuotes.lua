local _, ns = ...
local store = {}
ns.AuctionQuotes = store

-- Saved prices outlive a visit. Revisions only compare observations from
-- this login, and unresolved names belong to the open auction house.
local markets, marketKey, events
local observation = 0
local revisions, pendingObservations, equipmentTypes = {}, {}, {}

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

store.IsNumber, store.IsText, store.IsReadable = number, text, readable
store.ItemName = itemName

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

function store.GearLinkName(base, link, infoName)
    return gearName(itemName(base), itemName(C_Item.GetItemNameByID(link)), itemName(infoName))
end

-- Only sampled replicate rows pass a counter table. Measure the existing
-- call once, before validating its result or accumulating timings.
local function recordCall(sample, field, started, luaWork)
    local ms = (GetTimePreciseSec() - started) * 1000
    local calls, duration = field .. "Calls", field .. "Ms"
    sample[calls] = (sample[calls] or 0) + 1
    sample[duration] = (sample[duration] or 0) + ms
    if not luaWork then sample.sampleApiMs = sample.sampleApiMs + ms end
end
store.RecordScanCall = recordCall

local function listingItemName(item, sample)
    local started = sample and GetTimePreciseSec()
    local name = C_Item.GetItemNameByID(item)
    if sample then recordCall(sample, "sampleName", started) end
    return itemName(name)
end

-- Only replicate rows carry a completion flag. A search must wait for
-- the link's own data. Return nil for pending names and false for conflicts.
local function listingName(id, listing, link, scanReady, sample)
    local base = listingItemName(id, sample)
    local linked
    if text(link) then
        local started = sample and GetTimePreciseSec()
        local linkedID = C_Item.GetItemInfoInstant(link)
        if sample then recordCall(sample, "sampleLinkID", started) end
        if not number(linkedID) or linkedID == 0 then return end
        if linkedID ~= id then return false end
        linked = listingItemName(link, sample)
        if not linked or linked == base then
            started = sample and GetTimePreciseSec()
            local full = C_Item.GetItemInfo(link)
            if sample then recordCall(sample, "sampleInfo", started) end
            full = itemName(full)
            if not full and scanReady == nil then return end
            linked = full or linked
        end
    end
    local name = gearName(base, linked, itemName(listing))
    if not name and base and linked then return false end
    if not name then return end
    -- A plain link can acquire its variant when the listing finishes loading.
    if scanReady == false and (not linked or name == base) then return nil, nil, base end
    return name, linked == name and link or nil, base
end

-- Keep the previous full-name keys for exact gear variants and old saved data.
function store.VariantKey(id, name)
    if number(id) and id > 0 and itemName(name) then return id .. ":" .. name end
end

local function equipmentType(id, sample)
    local kind = equipmentTypes[id]
    if kind ~= nil then return kind end
    local started = sample and GetTimePreciseSec()
    local class, subclass = select(6, C_Item.GetItemInfoInstant(id))
    if sample then recordCall(sample, "sampleType", started) end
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

function store.ValidTimestamp(value)
    return number(value) and value % 1 == 0 and value <= time()
end

local function savedQuote(quote)
    if type(quote) == "table" and number(quote.price) and quote.price > 0 and store.ValidTimestamp(quote.updated) then
        return quote
    end
end

local function lowest(prices, key, price)
    if not key or not number(price) or price <= 0 then return end
    local quote = prices[key]
    if not quote then prices[key] = { price = price }
    elseif price < quote.price then quote.price = price end
end

function store.NextSerial()
    observation = observation + 1
    return observation
end

function store.Initialize(savedMarkets, eventFrame)
    markets, events = savedMarkets, eventFrame
    marketKey, revisions = nil, {}
end

function store.Select(key)
    if marketKey ~= key then revisions = {} end
    marketKey = key
end

function store.EndVisit()
    wipe(pendingObservations)
    events:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    equipmentTypes = {}
end

function store.NewObservation(stamp)
    return { market = marketKey, stamp = stamp or time(), serial = store.NextSerial() }
end

function store.Commit(batch, prices, changed)
    local destination, serial = batch.market, batch.serial
    if destination ~= marketKey then return 0, 0 end
    local market = markets[destination]
    if type(market) ~= "table" then market = {}; markets[destination] = market end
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

function store.GetPrice(id, name, link, itemKey)
    if not marketKey then return end
    local key = priceKey(id)
    local market = markets[marketKey]
    if not key or type(market) ~= "table" or type(market.prices) ~= "table" then return end
    local gear = mayHaveVariants(id)
    local baseName = gear and itemName(C_Item.GetItemNameByID(id))
    if gear and text(link) then
        -- Prefer the selected variant, but a plain key can have a more specific link.
        local listed = itemKey and itemKeyName(itemKey)
        if listed and listed ~= baseName then name = listed
        else name = store.GearLinkName(baseName, link, name) end
    end
    -- Without the base name a nonzero suffix can still look like plain
    -- gear on both sources. Only a distinct name confirms the variant.
    if gear and (not baseName or itemName(name) == baseName) and readable(itemKey)
        and number(itemKey.itemSuffix) and itemKey.itemSuffix ~= 0 then
        name = nil
    end
    local exactKey = store.VariantKey(id, name)
    local exact = exactKey and savedQuote(market.prices[exactKey])
    local base = savedQuote(market.prices[key])
    if not gear then return base or exact, false end
    -- Plain gear still prefers the ID quote. Another variant can set that
    -- minimum, so only a matching name and price confirm the amount.
    if base and baseName and itemName(name) == baseName then
        return base, not exact or exact.price ~= base.price
    end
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
function store.GetObservedPrice(id, name, link)
    if not marketKey then return end
    local key = priceKey(id)
    if not key then return end
    if mayHaveVariants(id) then
        if text(link) then name = store.GearLinkName(C_Item.GetItemNameByID(id), link, name) end
        key = store.VariantKey(id, name)
    end
    local serial = key and revisions[key]
    if not serial then return end
    return savedQuote(markets[marketKey].prices[key]), serial, key
end

local function copyItemKey(itemKey)
    if not readable(itemKey) or not number(itemKey.itemID) then return end
    local level, suffix, pet = itemKey.itemLevel, itemKey.itemSuffix, itemKey.battlePetSpeciesID
    if issecretvalue(level) or issecretvalue(suffix) or issecretvalue(pet) then return end
    if (level ~= nil and not number(level)) or (suffix ~= nil and not number(suffix))
        or (pet ~= nil and pet ~= 0) then return end
    return C_AuctionHouse.MakeItemKey(itemKey.itemID, level, suffix)
end

function store.BrowseKey(itemKey)
    local key = copyItemKey(itemKey)
    if key then return key.itemID .. ":" .. key.itemLevel .. ":" .. key.itemSuffix, key end
end

function store.MatchesGearTarget(target, itemKey, link, infoName)
    local key = copyItemKey(itemKey)
    if not key or key.itemID ~= target.id or not text(link) or not itemName(infoName) then return false end
    local linkID = C_Item.GetItemInfoInstant(link)
    if not number(linkID) or linkID ~= target.id then return false end
    local base = itemName(C_Item.GetItemNameByID(key.itemID))
    if key.itemSuffix ~= 0 and (not base or base == target.name) then return false end
    local linked = store.GearLinkName(base, link, infoName)
    if not linked then return false end
    local listed = itemKeyName(key)
    return listed ~= nil and gearName(base, linked, listed) == target.name
end

function store.Add(quotes, itemKey, price, link, searchKey)
    if not number(price) or price <= 0 then return end
    local copy = copyItemKey(itemKey)
    if not copy or (searchKey and copy.itemID ~= searchKey.itemID) then return end
    if searchKey and copy.itemSuffix == 0 and searchKey.itemSuffix ~= 0 then
        copy = copyItemKey(searchKey)
    end
    quotes[#quotes + 1] = { itemKey = copy, price = price, link = text(link) and link or nil }
    return true
end

local function scanLink(index, sample)
    local started = sample and GetTimePreciseSec()
    local link = C_AuctionHouse.GetReplicateItemLink(index)
    if sample then recordCall(sample, "sampleLink", started) end
    return text(link) and link or false
end

local function addVariant(scan, id, name, price, sample)
    local started = sample and GetTimePreciseSec()
    local key = scan.baseKeys[id] .. ":" .. name
    lowest(scan.prices, key, price)
    if sample then recordCall(sample, "sampleVariant", started, true) end
    return key
end

-- Only a matching, non-base link can confirm an already named offer.
-- Return the checked link on failure so a full reread need not fetch it again.
function store.RetryScanPrice(scan, index, cached, sample)
    local link = scanLink(index, sample)
    if link then
        local name, confirmed, base = listingName(cached.id, cached.name, link, false, sample)
        if confirmed and base and name == cached.name and name ~= base then
            return addVariant(scan, cached.id, name, cached.price, sample), confirmed
        end
    end
    return nil, link
end

-- An unresolved variant still contributes to the base price. Returning no
-- key asks the scanner to revisit the row before counting its quantity.
function store.AddScanPrice(scan, id, price, index, listing, ready, sample, listingLink)
    local started = sample and GetTimePreciseSec()
    local key = scan.baseKeys[id]
    if not key then
        key = tostring(id)
        scan.baseKeys[id] = key
        scan.performance.baseKeysBuilt = scan.performance.baseKeysBuilt + 1
    end
    lowest(scan.prices, key, price)
    if sample then recordCall(sample, "sampleBase", started, true) end
    local kind = equipmentType(id, sample)
    local name, link, base
    if kind == nil or kind == "gear" then
        if listingLink == nil then listingLink = scanLink(index, sample) end
        name, link, base = listingName(id, listing, listingLink, not issecretvalue(ready) and ready == true, sample)
        if not name then
            local pending = kind == "gear" and not listingLink and itemName(listing)
            if pending and pending ~= base then return nil, kind, pending end
            return
        end
        key = addVariant(scan, id, name, price, sample)
    end
    return key, kind, name, link
end

function store.SaveCommodity(batch, id, price, changed)
    local prices = {}
    lowest(prices, priceKey(id), price)
    store.Commit(batch, prices, changed)
end

function store.SearchVariant(itemKey)
    local id = itemKey.itemID
    if itemKey.itemSuffix ~= 0 and mayHaveVariants(id) then
        local base, name = itemName(C_Item.GetItemNameByID(id)), itemKeyName(itemKey)
        if base and name and name ~= base then return store.VariantKey(id, name) end
    end
end

function store.VariantRevision(id, name)
    return revisions[store.VariantKey(id, name)] or 0
end

function store.Resolve(batch, changed)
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
                lowest(group.prices, store.VariantKey(id, name), quote.price)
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
    if next(prices) then store.Commit(batch, prices, changed) end
end

function store.ResolvePending(id)
    local pending = number(id) and pendingObservations[id]
    if not pending then return end
    local changed = {}
    pendingObservations[id] = nil
    for _, batch in ipairs(pending) do store.Resolve(batch, changed) end
    if not next(pendingObservations) then events:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
    return changed
end
