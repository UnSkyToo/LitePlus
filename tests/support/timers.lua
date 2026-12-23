local clock = { now = 0, pending = {}, maxCalls = 5000 }
local pending = clock.pending
local sequence = 0
function GetTime() return clock.now end
function GetTimePreciseSec() return clock.now end

-- Repeating timers keep their original registration order when deadlines tie.
local function enqueue(timer)
    local i = #pending + 1
    while i > 1 do
        local previous = pending[i - 1]
        if previous.at < timer.at or (previous.at == timer.at and previous.order < timer.order) then break end
        i = i - 1
    end
    table.insert(pending, i, timer)
end

local function schedule(delay, fn, count)
    sequence = sequence + 1
    local timer = { at = clock.now + delay, order = sequence, interval = delay, fn = fn, remaining = count }
    function timer:Cancel() self.cancelled = true end
    enqueue(timer)
    return timer
end

C_Timer = {
    NewTimer = function(delay, fn) return schedule(delay, fn, 1) end,
    NewTicker = schedule,
}

function clock.tick()
    local timer = assert(table.remove(pending, 1), "no scheduled timer")
    if timer.cancelled then return end
    clock.now = timer.at
    if timer.remaining then timer.remaining = timer.remaining - 1 end
    if timer.remaining ~= 0 then
        timer.at = clock.now + timer.interval
        enqueue(timer)
    end
    timer.fn()
end

-- Omit seconds to drain a finite queue.
function clock.advance(seconds)
    local limit = seconds and clock.now + seconds
    local calls = 0
    while pending[1] and (not limit or pending[1].at <= limit) do
        calls = calls + 1
        assert(calls < clock.maxCalls, "unbounded timer")
        clock.tick()
    end
    if limit then clock.now = limit end
end

return clock
