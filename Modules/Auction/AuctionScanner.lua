local _, ns = ...
local scanner = { stallTimeout = 60 }
ns.AuctionScanner = scanner

local BATCH_MS, MAX_ROUNDS, NEW_PER_ROUND = 6, 250, 4
local SAMPLE_EVERY = 97 -- Avoid aligning with the four new rows and one retry per round.
local NAME_GRACE, LOAD_INTERVAL = 2, 0.4
local IDS_PER_SECOND, MAX_EXTRA_GRACE = 64, 2
local itemEvents = CreateFrame("Frame")
local scan

function scanner.IsActive()
    return scan ~= nil
end

function scanner.GetProgress()
    if scan then return scan.cursor, scan.total, scan.cursor - scan.done - scan.skipped end
end

local function finish(failure)
    local state = scan
    state.pendingCount = state.cursor - state.done - state.skipped
    local stats = state.performance
    if stats then
        stats.scanMs = (GetTimePreciseSec() - state.readStarted) * 1000
        stats.listingCalls = stats.reads - stats.reusedListings
        stats.sampleLuaMs = math.max(0, stats.sampleQuoteMs - stats.sampleApiMs)
    end
    scan = nil
    itemEvents:SetScript("OnUpdate", nil)
    itemEvents:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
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

local function waitForName(state, id, index)
    local group = state.byItem[id]
    if not group then
        local exists = C_Item.DoesItemExistByID(id)
        if issecretvalue(exists) or not exists then return end
        group = {}
        state.byItem[id] = group
        state.waitingIDs = state.waitingIDs + 1
    end
    -- Index the row before requesting data: a load result can be synchronous.
    group[#group + 1] = index
    if not state.listening then
        itemEvents:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        state.listening = true
    end
    -- The auction link can lag behind a cached item. Share the same interval
    -- for cache checks and requests across all listings of this ID.
    if state.requested[id] then return end
    state.requested[id] = GetTime()
    local cached = C_Item.IsItemDataCachedByID(id)
    if issecretvalue(cached) or not cached then C_Item.RequestLoadItemDataByID(id) end
    if state.itemTimer then return end
    -- Retry by itemID independently of the listing queue. A common item can
    -- have thousands of listings ahead of another item that also needs data.
    state.itemTimer = C_Timer.NewTicker(LOAD_INTERVAL, function()
        if scan ~= state then return end
        local now = GetTime()
        for itemID, requestedAt in pairs(state.requested) do
            if now - requestedAt >= LOAD_INTERVAL then
                local waiting = state.byItem[itemID] or (state.probes and state.probes[itemID])
                local cached = waiting and C_Item.IsItemDataCachedByID(itemID)
                if not waiting or (not issecretvalue(cached) and cached == true) then
                    state.requested[itemID] = nil
                else
                    state.requested[itemID] = now
                    C_Item.RequestLoadItemDataByID(itemID)
                end
            end
        end
        if not next(state.requested) then state.itemTimer:Cancel(); state.itemTimer = nil end
    end)
end

local function readRow(state, index, final, retry, probe)
    local stats = state.performance
    local sample = stats.reads % SAMPLE_EVERY == 0 and stats
    stats.reads = stats.reads + 1
    local started = sample and GetTimePreciseSec()
    local problem, id, cached = state.readQuote(state, index, sample, retry)
    if sample then
        stats.sampleReads = stats.sampleReads + 1
        stats.sampleQuoteMs = stats.sampleQuoteMs + (GetTimePreciseSec() - started) * 1000
    end
    if not problem then
        state.done = state.done + 1
        if probe then stats.graceResolved = stats.graceResolved + 1
        elseif stats.extraGraceMs > 0 then stats.lateResolved = stats.lateResolved + 1 end
        return
    end
    state.problem, state.problemID, state.problemIndex = problem, id, index
    if not final then
        state.pending[index] = cached or true
        if problem == "item_name" then waitForName(state, id, index) end
        return
    end
    state.skipped = state.skipped + 1
    if not id or id == 0 then state.unidentified = true
    elseif problem == "quote_fields" then state.invalidPrices[id] = true
    else state.excluded[id] = true end
end

-- Count distinct items still waiting for a name, not invalid prices or the
-- thousands of listings that can belong to a single ID. Extend only once.
local function checkNameGrace(state, now)
    local stats = state.performance
    stats.pendingAtGrace = state.cursor - state.done
    stats.nameIDsAtGrace = state.waitingIDs
    local extra = math.min(MAX_EXTRA_GRACE, math.floor(state.waitingIDs / IDS_PER_SECOND))
    if extra == 0 or now >= state.finalAt + extra then return end
    state.finalAt = state.finalAt + extra
    stats.extraGraceMs = extra * 1000
    -- Some links appear without another load event. Keep the original
    -- two-second check, draining its groups within the normal frame budget.
    state.probes, state.byItem, state.waitingIDs = state.byItem, {}, 0
end

-- A single item load can release thousands of listings. Give each round
-- separate slots for new rows and one retry, under one shared time budget.
local function readBatch(state, final, deadline)
    local ready, stats = state.ready, state.performance
    for _ = 1, MAX_ROUNDS do
        for _ = 1, NEW_PER_ROUND do
            local index
            if final then
                -- The pending set is fixed, including any retries still queued.
                index = next(state.pending, state.lastPending)
                if not index then return end
                state.lastPending = index
                stats.finalReads = stats.finalReads + 1
            elseif state.cursor < state.total then
                index = state.cursor
                state.cursor = state.cursor + 1
            else
                break
            end
            readRow(state, index, final)
        end
        if not final and state.probes and #ready == 0 then
            local id, group = next(state.probes, state.probeID)
            if group then
                state.probeID = id
                state.probes[id] = nil
                group.probe = true
                ready[1] = group
            else
                state.probes = nil
            end
        end
        if not final and #ready > 0 then
            local group = ready[#ready]
            local index = table.remove(group)
            if #group == 0 then table.remove(ready) end
            local retry = state.pending[index]
            state.pending[index] = nil
            stats.retryReads = stats.retryReads + 1
            if group.probe then stats.graceReads = stats.graceReads + 1 end
            -- A load event can precede the link. Rejoin the same pending
            -- set on failure without extending the grace period.
            readRow(state, index, false, not group.probe and retry, group.probe)
        elseif not final and state.cursor == state.total then
            return
        end
        if GetTimePreciseSec() >= deadline then return end
    end
end

local function processScan()
    local state = scan
    if not state or not state.total then return end
    -- The reply and OnUpdate can run in the same frame. Spend at most one
    -- batch budget in that frame, even when an item event wakes the scan.
    local now = GetTime()
    if state.batchEnd and state.lastProgress == now then return end
    -- Rearm only after a successful batch. A read error must not skip a row
    -- and keep running every frame instead of reaching the stall timeout.
    itemEvents:SetScript("OnUpdate", nil)
    local stats, started = state.performance, GetTimePreciseSec()
    if state.finalAt and now >= state.finalAt and not stats.pendingAtGrace then
        checkNameGrace(state, now)
    end
    local final = state.finalAt and now >= state.finalAt
    if state.batchEnd and state.cursor < state.total then
        stats.maxGapMs = math.max(stats.maxGapMs, (started - state.batchEnd) * 1000)
    end
    local deadline = started + BATCH_MS / 1000
    readBatch(state, final, deadline)
    state.batchEnd = GetTimePreciseSec()
    local elapsed = (state.batchEnd - started) * 1000
    stats.batches = stats.batches + 1
    stats.workMs = stats.workMs + elapsed
    stats.maxBatchMs = math.max(stats.maxBatchMs, elapsed)
    if state.batchEnd >= deadline then stats.budgetBatches = stats.budgetBatches + 1 end
    if state.cursor == state.total and not stats.firstPassMs then
        stats.firstPassMs = (state.batchEnd - state.readStarted) * 1000
        stats.firstPassBatches = stats.batches
    end
    state.lastProgress = now
    if state.done + state.skipped == state.total then
        finish()
        return
    end
    if state.cursor == state.total and not final then
        state.finalAt = state.finalAt or now + NAME_GRACE
        if #state.ready == 0 and not state.probes then
            -- No runnable work. Sleep until a load event or the original deadline.
            state.timer = C_Timer.NewTimer(state.finalAt - now, function()
                if scan ~= state then return end
                state.timer = nil
                processScan()
            end)
        end
    end
    if not state.timer then itemEvents:SetScript("OnUpdate", processScan) end
    state.onProgress()
end

itemEvents:SetScript("OnEvent", function(_, _, id, success)
    local state = scan
    if not state or issecretvalue(id) or type(id) ~= "number" or issecretvalue(success) or success ~= true then return end
    local group = state.byItem[id]
    if group then
        state.byItem[id] = nil
        state.waitingIDs = state.waitingIDs - 1
    elseif state.probes and state.probes[id] then
        -- A real completion takes priority over the scheduled two-second check.
        group = state.probes[id]
        state.probes[id] = nil
    else
        return
    end
    local ready = state.ready
    ready[#ready + 1] = group
    -- Wake the grace-period timer once for a burst of completions. Do not
    -- reset the deadline or process thousands of listings inside the event.
    if state.timer and GetTime() < state.finalAt then
        state.timer:Cancel()
        state.timer = nil
        itemEvents:SetScript("OnUpdate", processScan)
    end
end)

-- Run one request at a time. A reply seen without its request is ready to read immediately.
function scanner.Start(state, responseTimeout, readQuote, onProgress, onFinish)
    state.readQuote, state.onProgress, state.onFinish = readQuote, onProgress, onFinish
    state.cursor, state.done, state.lastProgress = 0, 0, GetTime()
    state.prices, state.pending, state.requested = {}, {}, {}
    state.byItem, state.ready, state.waitingIDs = {}, {}, 0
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
    scan.readStarted = GetTimePreciseSec()
    scan.performance = { budgetMs = BATCH_MS, batches = 0, reads = 0, retryReads = 0, finalReads = 0,
        extraGraceMs = 0, graceReads = 0, graceResolved = 0, lateResolved = 0,
        reuseAttempts = 0, reusedListings = 0, baseKeysBuilt = 0,
        sampleEvery = SAMPLE_EVERY, sampleReads = 0, sampleQuoteMs = 0, sampleApiMs = 0,
        workMs = 0, maxBatchMs = 0, budgetBatches = 0, maxGapMs = 0 }
    checkScanTimeout(scan)
    processScan()
end
