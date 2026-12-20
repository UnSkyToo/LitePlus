local _, ns = ...
local market = {}
ns.AuctionMarket = market

-- Price history survives a reload. Quantities and evidence for a current
-- valuation belong only to this login and this market.
local activeKey, scanSerial, lastScan
local tracked, books, invalidated = {}, {}, {}

function market.SyncTracked()
    local enabled = activeKey and ns.ShoppingList and ns.AuctionPrices.GetShoppingList()
    tracked = enabled and ns.ShoppingList.GetTrackedItems() or {}
    for id in pairs(books) do
        if not tracked[id] then books[id] = nil end
    end
end

function market.Select(key)
    if activeKey ~= key then
        activeKey, scanSerial, lastScan = key, 0, nil
        wipe(books)
        wipe(invalidated)
    end
    market.SyncTracked()
end

function market.GetLastScan()
    return lastScan
end

function market.GetCurrentPrice(id, name, link)
    if not activeKey then return end
    local quote, serial, key = ns.AuctionPrices.GetObservedPrice(id, name, link)
    if serial and serial >= scanSerial and serial > (invalidated[id] or 0)
        and serial > (invalidated[key] or 0) then return quote end
end

-- Freeze the set before reading row zero. New shopping targets must never
-- receive a partial book from the tail of an in-progress scan.
function market.BeginScan()
    market.SyncTracked()
    if not next(tracked) then return end
    local entries = {}
    for id in pairs(tracked) do entries[id] = {} end
    return entries
end

function market.BeginSearch(id)
    if tracked[id] then return {} end
end

function market.Add(entries, price, count)
    if count > 0 then entries[price] = (entries[price] or 0) + count end
end

local function cheaper(a, b) return a.price < b.price end

local function publish(id, batch, entries)
    local previous = books[id]
    if not tracked[id] or (previous and previous.serial > batch.serial)
        or (invalidated[id] or 0) > batch.serial then return end
    local levels
    if entries then
        levels = {}
        for price, count in pairs(entries) do
            levels[#levels + 1] = { price = price, count = count }
        end
        table.sort(levels, cheaper)
    end
    books[id] = { levels = levels, stamp = batch.stamp or batch.received, serial = batch.serial }
end

function market.FinishScan(scan, entries)
    if scan.market ~= activeKey or scan.serial < scanSerial then return end
    scanSerial, lastScan = scan.serial, scan.stamp or scan.received
    for id in pairs(invalidated) do
        if invalidated[id] < scanSerial then invalidated[id] = nil end
    end
    for id in pairs(tracked) do
        local complete = not scan.invalidPrices[id] and not scan.excluded[id]
        publish(id, scan, complete and entries and entries[id] or nil)
    end
end

-- A complete browse can retire a bag quote without replacing shopping tiers.
-- Restrict a missing gear variant to its exact name, even for plain gear.
function market.RetireQuote(id, batch, changed, variant)
    if batch.market ~= activeKey or batch.serial < scanSerial then return end
    local scope = variant or id
    if batch.serial > (invalidated[scope] or 0) then
        invalidated[scope] = batch.serial
        changed[tostring(id)] = true
    end
end

function market.FinishSearch(id, batch, entries, hasQuote, changed, variant)
    if batch.market ~= activeKey or batch.serial < scanSerial then return end
    if not hasQuote then market.RetireQuote(id, batch, changed, variant) end
    if tracked[id] then
        publish(id, batch, entries)
        changed[tostring(id)] = true
    end
end

-- Return a total only if the entire quantity fits inside the price limit.
-- A known empty book has zero coverage. Missing depth has no coverage value.
function market.Cost(id, quantity, maxUnitPrice)
    if quantity == 0 then return 0, 0, 0 end
    local book = books[id]
    if not book or not book.levels then return end
    local covered, subtotal = 0, 0
    for _, tier in ipairs(book.levels) do
        if maxUnitPrice and tier.price > maxUnitPrice then break end
        local take = math.min(tier.count, quantity - covered)
        subtotal = subtotal + tier.price * take
        covered = covered + take
        if covered == quantity then break end
    end
    subtotal = ns.AuctionPrices.NormalizeCopper(subtotal)
    return covered == quantity and subtotal or nil, covered, subtotal, book.levels, book.stamp
end
