local _, ns = ...
local vendor = {}
ns.AuctionVendor = vendor

local function readable(value)
    return not issecretvalue(value) and type(value) == "table" and canaccesstable(value)
end

-- Check the native, single-item tooltip only for otherwise profitable offers.
local function confirmsPrice(row)
    if not row.link or not C_TooltipInfo or not C_TooltipInfo.GetHyperlink then return false end
    local tip = C_TooltipInfo.GetHyperlink(row.link, nil, nil, false)
    if not readable(tip) or issecretvalue(tip.type) or tip.type ~= Enum.TooltipDataType.Item
        or issecretvalue(tip.id) or (tip.id and tip.id ~= row.id) or not readable(tip.lines) then return false end
    for _, line in ipairs(tip.lines) do
        if not readable(line) or issecretvalue(line.type) then return false end
        if line.type == Enum.TooltipDataLineType.SellPrice then
            return not issecretvalue(line.price) and line.price == row.vendor
                and not issecretvalue(line.maxPrice) and (line.maxPrice == nil or line.maxPrice == 0)
        end
    end
    return false
end

-- Read a sell price once per item or named equipment variant. An ID alone
-- cannot establish the price of a different, unconfirmed variant.
local function readItem(row)
    local name, link, quality, _, _, _, _, _, _, icon, sell = C_Item.GetItemInfo(row.link or row.id)
    if issecretvalue(name) or issecretvalue(sell) then return false end
    if not name or name == RETRIEVING_ITEM_INFO or sell == nil then return end
    if type(name) ~= "string" or name == "" or type(sell) ~= "number" or not (sell >= 0 and sell < math.huge)
        or (not row.link and row.name and name ~= row.name) then return false end
    row.name, row.vendor = row.name or name, sell
    if not row.link and not issecretvalue(link) and type(link) == "string" and link ~= "" then row.link = link end
    if not issecretvalue(quality) and type(quality) == "number" then row.quality = quality end
    if not issecretvalue(icon) and type(icon) == "number" then row.icon = icon end
    return true
end

local function readCachedItem(row)
    local cached = C_Item.IsItemDataCachedByID(row.id)
    if not issecretvalue(cached) and cached then row.valid = readItem(row) end
end

-- Only called once a scan row has resolved. A retry for a missing gear name
-- must never count the stack twice. Keep integer costs even for fractional units.
function vendor.Add(book, id, count, cost, key, name, link)
    if ns.AuctionPrices.IsVendorRejected(id) then return end
    -- A material can first arrive with a name but without its item class.
    -- Split an ID only when we actually see different equipment names.
    if not name or not book[id] or book[id].name == name then key = id end
    local row = book[key]
    if not row then
        row = { id = id, name = name, link = link }
        book[key] = row
        readCachedItem(row)
    elseif link and not row.link then
        row.link = link
        row.valid = readItem(row)
    end
    if row.vendor and cost >= row.vendor * count then return end
    local unit = cost / count
    if not row.levels then row.levels = {} end
    local tier = row.levels[unit]
    if not tier then
        tier = { price = unit, count = 0, cost = 0 }
        row.levels[unit] = tier
    end
    tier.count, tier.cost = tier.count + count, tier.cost + cost
end

local function cheaper(a, b) return a.price < b.price end

local function moreProfit(a, b)
    if a.profit ~= b.profit then return a.profit > b.profit end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
end

local function publish(snapshot, row)
    if not row.valid then snapshot.partial = true; return end
    if row.vendor == 0 or not row.levels then return end
    local tiers, count, cost = {}, 0, 0
    for _, tier in pairs(row.levels) do
        local profit = row.vendor * tier.count - tier.cost
        if profit > 0 then
            tier.profit = profit
            tiers[#tiers + 1] = tier
            count, cost = count + tier.count, cost + tier.cost
        end
    end
    if count == 0 then return end
    if not confirmsPrice(row) then snapshot.partial = true; return end
    table.sort(tiers, cheaper)
    row.count, row.cost, row.profit = count, cost, count * row.vendor - cost
    row.levels, row.valid, row.tiers = nil, nil, tiers
    snapshot.rows[#snapshot.rows + 1] = row
    return true
end

function vendor.Finish(book, scan)
    local snapshot = { market = scan.market, time = scan.stamp or scan.received, partial = scan.skipped > 0,
        rows = {}, waiting = {}, pending = 0 }
    -- The price cache needs a proven minimum. Each resolved buyout here
    -- stands on its own, even when another listing for this ID was skipped.
    for _, row in pairs(book) do
        -- Other listings can have loaded this item since its first appearance.
        if row.valid == nil then readCachedItem(row) end
        if row.valid == nil then
            local group = snapshot.waiting[row.id]
            if not group then
                group = {}
                snapshot.waiting[row.id] = group
                snapshot.pending = snapshot.pending + 1
            end
            group[#group + 1] = row
        else
            publish(snapshot, row)
        end
    end
    table.sort(snapshot.rows, moreProfit)
    return snapshot
end

-- Only the visible vendor page needs uncached merchant data. It must not
-- prolong a full scan, restart a search or hold up tooltip or gear prices.
local events = CreateFrame("Frame")
local job

function vendor.Stop()
    if not job then return end
    events:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    if job.timer then job.timer:Cancel() end
    if job.grace then job.grace:Cancel() end
    if job.added then table.sort(job.snapshot.rows, moreProfit) end
    job = nil
end

local function resolve(state, id)
    local snapshot = state.snapshot
    local group = snapshot.waiting[id]
    if not group then return end
    for index, row in pairs(group) do
        row.valid = readItem(row)
        if row.valid ~= nil then
            if publish(snapshot, row) then state.added = true end
            group[index] = nil
            state.dirty = true
        end
    end
    if not next(group) then
        snapshot.waiting[id] = nil
        snapshot.pending = snapshot.pending - 1
    end
end

local function process()
    local state = job
    local snapshot = state.snapshot
    for _ = 1, 100 do
        local id = next(state.ready)
        if id then
            state.ready[id] = nil
            resolve(state, id)
        elseif #state.queue > 0 then
            id = table.remove(state.queue)
            if snapshot.waiting[id] then
                local cached = state.rechecked or C_Item.IsItemDataCachedByID(id)
                if not issecretvalue(cached) and cached then
                    resolve(state, id)
                else
                    local exists = C_Item.DoesItemExistByID(id)
                    if not issecretvalue(exists) and exists then C_Item.RequestLoadItemDataByID(id) end
                end
            end
        else break end
    end
    -- Requests above can deliver their load event synchronously.
    state.timer = nil
    local busy = #state.queue > 0 or next(state.ready)
    if state.dirty and (not busy or GetTime() >= state.nextUpdate) then
        local statusOnly = not state.added
        state.dirty, state.added = nil, nil
        state.nextUpdate = GetTime() + 0.25
        if not statusOnly then table.sort(snapshot.rows, moreProfit) end
        state.refresh(statusOnly)
    end
    if snapshot.pending == 0 then
        vendor.Stop()
    elseif busy then
        state.timer = C_Timer.NewTimer(0.01, process)
    elseif not state.grace and not state.rechecked then
        -- Check once for details that arrived after their load notification.
        -- Later completions use the normal event path without polling.
        state.grace = C_Timer.NewTimer(2, function()
            if state.timer then state.timer:Cancel() end
            state.grace = nil
            state.rechecked = true
            wipe(state.ready)
            for id in pairs(snapshot.waiting) do state.queue[#state.queue + 1] = id end
            process()
        end)
    end
end

events:SetScript("OnEvent", function(_, _, id, success)
    if not job or issecretvalue(id) or issecretvalue(success) or success ~= true
        or not job.snapshot.waiting[id] then return end
    job.ready[id] = true
    if not job.timer then job.timer = C_Timer.NewTimer(0.05, process) end
end)

function vendor.Load(snapshot, refresh)
    if job and job.snapshot == snapshot then return end
    vendor.Stop()
    if not snapshot or snapshot.pending == 0 then return end
    job = { snapshot = snapshot, refresh = refresh, queue = {}, ready = {}, nextUpdate = 0 }
    for id in pairs(snapshot.waiting) do job.queue[#job.queue + 1] = id end
    events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    job.timer = C_Timer.NewTimer(0.01, process)
end
