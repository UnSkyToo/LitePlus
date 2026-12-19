local _, ns = ...
local L, ah = ns.L, C_AuctionHouse
local refresh = {}
ns.AuctionRefresh = refresh

-- SearchForItemKeys accepts up to 100 keys. Detail queries have a separate
-- 100/minute limit. Space requests even when the throttle is already ready.
local MAX_KEYS, INTERVAL, TIMEOUT = 100, 0.65, 15
local events = CreateFrame("Frame")
local job, hooked, sending
local nextSend = 0

function refresh.IsActive()
    return job ~= nil
end

local function finish(message)
    local state = job
    job = nil
    if state.timer then state.timer:Cancel() end
    if state.timeout then state.timeout:Cancel() end
    events:UnregisterAllEvents()
    state.notify(nil, message)
    ns.AuctionHelper.UpdateScanButton()
end

function refresh.Cancel()
    if job then finish(L.REFRESH_STOPPED) end
end

-- Browse events have no query ID. In particular an empty response to a
-- different search must never retire all the requested bag prices.
local function otherSearch()
    if job and not sending then refresh.Cancel() end
end

local function watchSearches()
    if hooked then return end
    for _, name in ipairs({ "SendBrowseQuery", "SearchForFavorites", "SearchForItemKeys",
        "SendSearchQuery", "SendSellSearchQuery" }) do
        if ah[name] then hooksecurefunc(ah, name, otherSearch) end
    end
    hooked = true
end

local function armTimeout()
    if job.timeout then job.timeout:Cancel() end
    job.timeout = C_Timer.NewTimer(TIMEOUT, function() finish(L.REFRESH_TIMEOUT) end)
end

local function send(fn, ...)
    sending = true
    fn(...)
    sending = false
end

local pump
local function schedule()
    if job.timer then return end
    job.timer = C_Timer.NewTimer(math.max(0.01, nextSend - GetTime()), function()
        job.timer = nil
        pump()
    end)
end

function refresh.Complete(success)
    local count = job.batch.keys and #job.batch.keys or 1
    job.done = job.done + count
    if not success then job.partial = true end
    job.batch, job.more, job.size = nil, nil, nil
    if job.done == #job.targets then
        finish(job.partial and L.REFRESH_PARTIAL or L.REFRESH_DONE:format(job.done))
    else
        job.notify(job.done, #job.targets)
        armTimeout()
        schedule()
    end
end

-- ADDED and a payload-free commodity RECEIVED can describe the same page.
-- Ask once per growing result set and keep the original observation order.
function refresh.More(size)
    if issecretvalue(size) or type(size) ~= "number" or size < 0 then
        refresh.Complete(false)
    elseif size > (job.size or 0) then
        job.size, job.more = size, true
        armTimeout()
        schedule()
    end
end

function refresh.Browse()
    local batch = job and job.batch
    if batch and batch.keys then return batch end
end

function refresh.Detail(id, itemKey)
    local batch = job and job.batch
    if not batch or not batch.key or batch.key.itemID ~= id then return end
    if itemKey then
        if batch.commodity or itemKey.itemLevel ~= 0 or itemKey.itemSuffix ~= 0 then return end
    elseif not batch.commodity then return end
    return batch
end

function refresh.HasResults(batch, full)
    local has = ah.HasSearchResults(batch.key)
    if not issecretvalue(has) and has == true and not issecretvalue(full) and type(full) == "boolean" then
        return true
    end
    refresh.Complete(false)
end

local function requestPage(batch)
    job.more = nil
    if batch.keys then
        ah.RequestMoreBrowseResults()
        return
    end
    local full
    if batch.commodity then full = ah.RequestMoreCommoditySearchResults(batch.key.itemID)
    else full = ah.RequestMoreItemSearchResults(batch.key) end
    -- The last page can already be in the buffer, with no further ADDED.
    if job and job.batch == batch and not issecretvalue(full) and full then
        ns.AuctionPrices.ReadRefreshPage(batch)
    end
end

pump = function()
    if not job or job.timer or (job.batch and not job.more) then return end
    if not ns.AuctionPrices.CanRefresh() then refresh.Cancel(); return end
    if GetTime() < nextSend then schedule(); return end
    local ready = ah.IsThrottledMessageSystemReady()
    if issecretvalue(ready) or ready ~= true then return end
    if job.more then
        nextSend = GetTime() + INTERVAL
        requestPage(job.batch)
        return
    end

    local start = job.done + 1
    if job.bags then
        local batch = ns.AuctionPrices.NewObservation()
        batch.keys, batch.targets = {}, {}
        for i = start, math.min(#job.targets, start + MAX_KEYS - 1) do
            local target = job.targets[i]
            batch.keys[#batch.keys + 1] = target.key
            batch.targets[target.token] = target
        end
        job.batch = batch
        nextSend = GetTime() + INTERVAL
        send(ah.SearchForItemKeys, batch.keys, {})
    else
        local id = job.targets[start]
        local key = ah.MakeItemKey(id, 0, 0)
        -- Uncached keys can cause a silent search failure. Wait for the
        -- item-key event before sending, as for a native detail search.
        local info = ah.GetItemKeyInfo(key)
        if issecretvalue(info) or type(info) ~= "table" or not canaccesstable(info)
            or not canaccessallvalues(info.isCommodity, info.isEquipment)
            or type(info.isCommodity) ~= "boolean" then return end
        local batch = ns.AuctionPrices.NewObservation()
        batch.key, batch.commodity = key, info.isCommodity
        job.batch = batch
        nextSend = GetTime() + INTERVAL
        -- List requirements combine every suffix. A sell search with a
        -- plain key returns the gear variants together, without posting.
        local search = ah.SendSearchQuery
        if not info.isCommodity and info.isEquipment then search = ah.SendSellSearchQuery end
        if not search then refresh.Complete(false); return end
        local sort = info.isCommodity and Enum.AuctionHouseSortOrder.Price or Enum.AuctionHouseSortOrder.Buyout
        send(search, key, { { sortOrder = sort, reverseSort = false } }, true)
    end
end

events:SetScript("OnEvent", function(_, event, id)
    if not job then return end
    if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        pump()
    elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        if not job.bags and not job.batch and not issecretvalue(id) and id == job.targets[job.done + 1] then schedule() end
    elseif job.batch then
        finish(L.REFRESH_FAILED)
    end
end)

function refresh.Start(targets, bags, notify)
    if job or #targets == 0 or not ns.AuctionPrices.CanRefresh() then return end
    if (bags and not ah.SearchForItemKeys) or (not bags and not ah.HasSearchResults) then
        notify(nil, L.REFRESH_FAILED)
        return
    end
    watchSearches()
    job = { targets = targets, bags = bags, notify = notify, done = 0 }
    events:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    events:RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    events:RegisterEvent(bags and "AUCTION_HOUSE_BROWSE_FAILURE" or "ITEM_KEY_ITEM_INFO_RECEIVED")
    notify(0, #targets)
    ns.AuctionHelper.UpdateScanButton()
    armTimeout()
    pump()
end
