local _, ns = ...
local prices, quotes = ns.AuctionPrices, ns.AuctionQuotes
local number, text, readable = quotes.IsNumber, quotes.ItemName, quotes.IsReadable
local data = {}
ns.BagValuationData = data

local function bagSize(bag)
    local size = ns.GetBagSize(bag)
    if not number(size) then return end
    if size > 0 then return size end
    if bag == Enum.BagIndex.Backpack then return end
    -- Zero slots can also mean the equipped bag is still loading.
    local slot = C_Container.ContainerIDToInventoryID(bag)
    if not number(slot) then return end
    local equipped = C_Item.DoesItemExist(ItemLocation:CreateFromEquipmentSlot(slot))
    if not issecretvalue(equipped) and equipped == false then return 0 end
end

local function gearName(id, link, name, slotName, location)
    local base = C_Item.GetItemNameByID(id)
    if not text(base) or issecretvalue(slotName) then return end
    name = prices.GearLinkName(base, link, name)
    if not text(name) then return end
    if text(slotName) and slotName ~= base then
        if name ~= base and name ~= slotName then return end
        name = slotName
    end
    -- A cached base name alone cannot identify a random suffix.
    local key = C_AuctionHouse.GetItemKeyFromItem(location)
    if not readable(key) or not canaccessallvalues(key.itemID, key.itemSuffix) or key.itemID ~= id
        or (key.itemSuffix ~= 0 and name == base) then return end
    return name, key
end

local function record(grouped, id, name, count)
    local key = id .. ":" .. name
    local row = grouped[key]
    if not row then
        row = { id = id, name = name, held = 0, eligible = 0 }
        grouped[key] = row
    end
    row.held = row.held + count
    return row
end

-- Count an identifiable copy towards Held, but never wait for a link or
-- resolve a random suffix just to exclude an unauctionable item.
local function excluded(grouped, info)
    if not number(info.itemID) or not number(info.stackCount) then return true end
    local name = info.itemName
    if issecretvalue(name) then return true end
    if not text(name) and text(info.hyperlink) then name = C_Item.GetItemNameByID(info.hyperlink) end
    if text(name) then record(grouped, info.itemID, name, info.stackCount) end
    return true
end

local function addStack(scan, location, info, id)
    local grouped = scan.grouped
    local valid = C_AuctionHouse.IsSellItemValid(location, false)
    if issecretvalue(valid) or type(valid) ~= "boolean" then return end
    if not valid then return excluded(grouped, info) end
    local count, link = info.stackCount, info.hyperlink
    if not number(count) or count < 1 or not text(link) or not canaccessallvalues(info.isBound, info.isLocked)
        or info.isBound ~= false or info.isLocked ~= false then return end
    local linked = C_Item.GetItemInfoInstant(link)
    if issecretvalue(linked) or linked ~= id then return end
    local name, _, quality, _, _, itemType, _, _, _, icon, sell, class = C_Item.GetItemInfo(link)
    if not text(name) or not text(itemType) or not number(class) then return end
    if class == Enum.ItemClass.Key then return true end
    local key
    if class == Enum.ItemClass.Armor or class == Enum.ItemClass.Weapon then
        name, key = gearName(id, link, name, info.itemName, location)
        if not name then return end
    end
    local row = record(grouped, id, name, count)
    local rejected = prices.IsVendorRejected(id) or (not issecretvalue(info.hasNoValue) and info.hasNoValue == true)
    local vendor
    if not rejected and not issecretvalue(info.hasNoValue) and info.hasNoValue == false
        and number(sell) and sell > 0 then vendor = sell end
    if row.eligible == 0 then
        row.kind, row.link, row.vendor, row.rejected = itemType, link, vendor, rejected
        row.key = key
        if number(icon) then row.icon = icon end
        if number(quality) then row.quality = quality end
        scan.items[#scan.items + 1] = row
    elseif row.vendor ~= vendor or row.rejected ~= rejected then
        -- Mixed vendor flags cannot establish one price for the whole surplus.
        row.vendor, row.rejected = nil, false
    end
    row.eligible = row.eligible + count
    -- A suffix can recur after another variant. Keep row/count pairs in
    -- actual slot order without retaining locations or the container records.
    local stacks = scan.stacks
    local index = #stacks
    stacks[index + 1], stacks[index + 2] = row, count
    return true
end

local function readSlot(scan, bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if issecretvalue(info) then return end
    if not info then
        local occupied = C_Container.HasContainerItem(bag, slot)
        if issecretvalue(occupied) or occupied == nil then return end
        if not occupied then return true end
    end
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    if not readable(location) then return end
    local valid = location:IsValid()
    if issecretvalue(valid) or valid ~= true then return end
    local id
    if info then
        if not readable(info) then return end
        if (not issecretvalue(info.isBound) and info.isBound) or (not issecretvalue(info.isLocked) and info.isLocked) then
            return excluded(scan.grouped, info)
        end
        id = info.itemID
    else
        id = C_Item.GetItemID(location)
    end
    if not number(id) or id <= 0 then return end
    local cached = C_Item.IsItemDataCachedByID(id)
    if issecretvalue(cached) then return end
    if cached and info and addStack(scan, location, info, id) then return true end
    if not scan.pending[id] then
        scan.pending[id] = true
        if cached == false and not scan.waiting[id] then scan.requestItem(id) end
    end
end

-- Only the slot scan needs the grouping index. Retain the ordered stacks
-- for changes to reservations and prices that do not require another scan.
function data.Scan(waiting, stacks, requestItem)
    local scan = { items = {}, grouped = {}, pending = {}, waiting = waiting, stacks = stacks, requestItem = requestItem }
    local incomplete = false
    wipe(stacks)
    for _, bag in ipairs(ns.CarriedBagIDs) do
        if bag ~= Enum.BagIndex.Keyring then
            local size = bagSize(bag)
            if not size then incomplete = true end
            for slot = 1, size or 0 do
                if not readSlot(scan, bag, slot) then incomplete = true end
            end
        end
    end
    return scan.items, incomplete, scan.pending
end

local function allocate(items, stacks)
    local remaining, missing = {}, false
    for _, row in ipairs(items) do
        local id = row.id
        if remaining[id] == nil then
            local need = ns.ShoppingList.GetReserved(id)
            remaining[id] = number(need) and need or false
        end
        if remaining[id] then row.reserved = 0
        else row.reserved, missing = nil, true end
    end
    for i = 1, #stacks, 2 do
        local row, count = stacks[i], stacks[i + 1]
        local need = remaining[row.id]
        if need and need > 0 then
            local take = math.min(need, count)
            row.reserved = row.reserved + take
            remaining[row.id] = need - take
        end
    end
    return missing
end

function data.Estimate(items, stacks, changed)
    local missing = allocate(items, stacks)
    local surplus = false
    for _, row in ipairs(items) do
        local id = row.id
        row.surplus = row.reserved and row.eligible - row.reserved
        if row.surplus and row.surplus > 0 then surplus = true end
        if not changed or changed[tostring(id)] then
            local quote = ns.AuctionMarket.GetCurrentPrice(id, row.name, row.link)
            row.price, row.updated = nil, nil
            if readable(quote) and number(quote.price) and quote.price > 0 and number(quote.updated) then
                row.price, row.updated = quote.price, quote.updated
            end
        end
        row.value = row.surplus and row.price and prices.NormalizeCopper(row.price * row.surplus)
        row.proceeds = row.value and prices.SaleProceeds(row.value)
    end
    return missing, surplus
end

function data.RefreshTargets(items)
    local targets, seen = {}, {}
    for _, row in ipairs(items) do
        if row.surplus > 0 then
            local token, key = prices.BrowseKey(row.key or C_AuctionHouse.MakeItemKey(row.id, 0, 0))
            if not token or (seen[token] and seen[token] ~= row.name) then return end
            if not seen[token] then
                seen[token] = row.name
                targets[#targets + 1] = { token = token, key = key, name = row.key and row.name }
            end
        end
    end
    return targets
end
