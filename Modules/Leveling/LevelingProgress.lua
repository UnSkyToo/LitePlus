local _, ns = ...
local progress = {}
ns.LevelingProgress = progress

local requested, totalStart, levelStart, trackedLevel

function progress.RequestPlayed()
    -- The default chat frame prints every reply, including requests from addons.
    if totalStart or requested then return end
    requested = true
    RequestTimePlayed()
end

function progress.SetPlayed(total, thisLevel)
    local level = UnitLevel("player")
    if not canaccessallvalues(total, thisLevel, level) or type(total) ~= "number"
        or type(thisLevel) ~= "number" or thisLevel < 0 or total < thisLevel or not level or level < 1 then
        return
    end
    -- Subtract server durations once so time also advances while the panel is closed.
    local now = GetTime()
    totalStart, levelStart, trackedLevel = now - total, now - thisLevel, level
    return true
end

function progress.LevelUp(level)
    if not issecretvalue(level) and level then levelStart, trackedLevel = GetTime(), level end
end

-- A zone preview never changes the character's actual level or XP.
function progress.Read()
    local now, level = GetTime(), UnitLevel("player")
    local stats = {}
    if totalStart then stats.totalMinutes = math.floor((now - totalStart) / 60) end
    if not levelStart or issecretvalue(level) or level ~= trackedLevel then return stats end

    local elapsed = math.max(0, math.floor(now - levelStart))
    stats.level, stats.levelMinutes = level, math.floor(elapsed / 60)
    if level >= GetMaxPlayerLevel() then
        stats.atMaxLevel = true
        return stats
    end
    local xp, maxXP = UnitXP("player"), UnitXPMax("player")
    if not canaccessallvalues(xp, maxXP) or not xp or not maxXP or xp < 0 or xp >= maxXP then return stats end
    if elapsed < 5 * 60 then
        stats.ratePending = true
    else
        stats.xpPerHour = math.floor(xp * 3600 / elapsed + 0.5)
        if xp > 0 then stats.minutesLeft = math.ceil((maxXP - xp) * elapsed / (xp * 60)) end
    end
    return stats
end
