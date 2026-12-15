local _, ns = ...
local scanner = { stallTimeout = 60 }
ns.AuctionScanner = scanner

local BATCH_SIZE, NAME_GRACE = 250, 2
local scan

function scanner.IsActive()
    return scan ~= nil
end

function scanner.GetProgress()
    if scan then return scan.cursor, scan.total, scan.pendingTail - scan.pendingHead + 1 end
end

local function finish(failure)
    local state = scan
    state.pendingCount = state.pendingTail - state.pendingHead + 1
    scan = nil
    if state.timer then state.timer:Cancel() end
    if state.timeout then state.timeout:Cancel() end
    if state.itemTimer then state.itemTimer:Cancel() end
    state.onFinish(state, failure)
end

function scanner.Cancel()
    if scan then finish("cancelled") end
end

local function checkScanTimeout(state)
    if scan ~= state then return end
    local remaining = scanner.stallTimeout - (GetTime() - state.lastProgress)
    if remaining <= 0 then
        finish("timeout")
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

local function recordProblem(state, index, problem, id, retry)
    state.problem, state.problemID, state.problemIndex = problem, id, index
    if problem == "item_name" then requestItemData(state, id) end
    if not retry then
        state.pendingTail = state.pendingTail + 1
        state.pending[state.pendingTail] = index
        return
    end
    state.skipped = state.skipped + 1
    if not id or id == 0 then state.unidentified = true
    elseif problem == "quote_fields" then state.invalidPrices[id] = true
    else state.excluded[id] = true end
end

local function processScan(state)
    if scan ~= state then return end
    state.timer = nil
    -- The first pass uses zero-based auction indices. The final pass walks only the queued indices.
    local retry = state.cursor >= state.total
    local first = retry and state.pendingHead or state.cursor
    local last = math.min(first + BATCH_SIZE - 1, retry and state.pendingTail or state.total - 1)
    local readQuote, prices = state.readQuote, state.prices
    for position = first, last do
        local index = position
        if retry then
            index = state.pending[position]
            state.pending[position] = nil
        end
        local problem, id = readQuote(prices, index)
        if problem then recordProblem(state, index, problem, id, retry)
        else state.done = state.done + 1 end
    end
    if retry then state.pendingHead = last + 1 else state.cursor = last + 1 end
    state.lastProgress = GetTime()
    if state.cursor >= state.total and state.pendingHead > state.pendingTail then
        finish()
    else
        -- Allow missing names to load once between passes.
        local delay = not retry and state.cursor == state.total and NAME_GRACE or 0.01
        state.timer = C_Timer.NewTimer(delay, function() processScan(state) end)
        state.onProgress()
    end
end

-- Run one request at a time. A reply seen without its request is ready to read immediately.
function scanner.Start(state, responseTimeout, readQuote, onProgress, onFinish)
    state.readQuote, state.onProgress, state.onFinish = readQuote, onProgress, onFinish
    state.cursor, state.done, state.lastProgress = 0, 0, GetTime()
    state.prices, state.pending, state.requested = {}, {}, {}
    state.pendingHead, state.pendingTail = 1, 0
    state.skipped, state.excluded, state.invalidPrices = 0, {}, {}
    scan = state
    if responseTimeout then
        state.timeout = C_Timer.NewTimer(responseTimeout, function() checkScanTimeout(state) end)
        state.onProgress()
    end
end

function scanner.Receive(total)
    if not scan or scan.total then return end
    if not total then finish("invalid_count"); return end
    if scan.timeout then scan.timeout:Cancel() end
    scan.total, scan.received, scan.lastProgress = total, time(), GetTime()
    checkScanTimeout(scan)
    processScan(scan)
end
