-- Lua 5.1, repository root. Compare projected routes without changing the live log.
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")

local function character(map)
    return { map = map, level = 16, raceBit = 1, classBit = 1,
        done = {}, log = {}, ready = {}, failed = {} }
end

local function quest(level, parent, fields)
    local q = fields or {}
    q.map, q.lv, q.min = 1, level, q.min or 1
    if q.startMap == nil then q.startMap = 1 end
    if q.endMap == nil then q.endMap = 1 end
    if parent then q.preAny = { parent } end
    return q
end

local function modelFor(quests, pickups)
    local ns = { QuestDB = quests, QuestPickups = pickups or {} }
    loadAddon(ns, "LevelingZones")
    return ns.LevelingZones
end

local function compare(quests, player)
    return modelFor(quests).Compare(player or character(1), 16).zones[1]
end

-- Local starters, not the number of pins. One starter has two faction-specific
-- points. An accepted remote pickup counts, but a remote hand-in ends its path.
do
    local quests = {
        quest(13), quest(14), quest(15), quest(16), quest(17), quest(18),
        quest(16, nil, { startMap = 2 }), quest(16), quest(16), quest(16),
        quest(16, nil, { endMap = 2 }), quest(16, 11),
        quest(16, nil, { flags = 1 }), quest(16, nil, { race = 2 }), quest(16, nil, { class = 2 }),
    }
    quests[8].startMap, quests[9].startMap, quests[10].startMap = nil, nil, nil
    local model = modelFor(quests, { [1] = {
        { 20, 10, 8, 9, races = { [8] = 2, [9] = 2 } }, { 30, 40, 8, races = { [8] = 1 } },
    }, [2] = { { 30, 40, 9, 10, races = { [9] = 1 } } },
        [3] = { { 50, 10, 9, 10, races = { [9] = 2 } } } })
    local p = character(1)
    local z = model.Compare(p, 16).zones[1]
    assert(#z.todo == 8 and #z.outside == 3 and z.follow == 0 and z.score == 7.25)
    assert(table.concat(z.bands, ",") == "2,4,2" and model.CurrentCount(p) == 8)
    assert(table.concat(model.PickupMaps(9, p), ",") == "2")
    assert(table.concat(model.PickupMaps(10, p), ",") == "2,3")
    p.log[7], p.failed[1], p.log[1] = true, true, true
    z = model.Compare(p, 16).zones[1]
    assert(#z.todo == 8 and #z.outside == 2 and model.CurrentCount(p) == 8)
end

-- A single startMap does not override a per-point race mask. Either order
-- of mixed unrestricted and restricted points should permit the local pickup.
do
    local model = modelFor({ quest(15), quest(15), quest(15) }, { [1] = {
        { 10, 20, 1 }, { 30, 40, 1, 2, 3, races = { [1] = 2, [2] = 2, [3] = 2 } }, { 50, 60, 2 },
    } })
    local p = character(1)
    assert(model.CurrentCount(p) == 2 and #model.PickupMaps(3, p) == 0)
    p.raceBit = 2
    assert(model.CurrentCount(p) == 3 and model.PickupMaps(3, p)[1] == 1)
end

-- Two waves, one credit per ID, no high-level bridges or ineligible children.
do
    local p = character(1)
    local quests = {
        quest(16), quest(16), quest(16), quest(16),
        quest(17, nil, { preAll = { 1, 2 } }), quest(18, 5), quest(16, 6),
        quest(19, 1), quest(16, 8), quest(16, 1, { startMap = 2 }),
        quest(16, 1, { endMap = 2 }), quest(16, 1, { min = 17 }),
        quest(16, 1, { race = 2 }), quest(16, 1, { class = 2 }),
        quest(16, 1, { flags = 4 }), quest(16, 1, { req = { active = 1 } }),
        quest(16, nil, { preAny = { 1, 2 }, xp = 100 }),
    }
    p.log[1] = true
    local model = modelFor(quests)
    local z = model.Compare(p, 16).zones[1]
    assert(z.follow == 3 and z.extra == 0 and z.futureXP == 100 and z.futureKnown == 1)
    assert(z.score == 4 + 0.75 / 2 + 0.5 / 4 + 1 / 2)
    assert(p.log[1] and not next(p.done) and not model.CanPickUp(5, p))
    assert(model.Compare(p, 17).zones[1].follow == 6 and p.level == 16)
    p.ready[1] = true
    z = model.Compare(p, 16).zones[1]
    assert(#z.todo == 3 and #z.ready == 1 and z.follow == 3)
    p.failed[2] = true
    assert(model.Compare(p, 16).zones[1].follow == 1)
end

do
    local z = compare({ quest(16), quest(16, 1), quest(16, 1), quest(16, 1), quest(16, 2) })
    assert(z.follow == 4 and z.bonus == 1.75 and z.score == 1.5)
    z = compare({ quest(16, nil, { xp = 50 }), quest(16, nil, { xp = 100 }),
        quest(16, nil, { xp = 200 }), quest(16), quest(17, 2, { xp = 0 }) })
    assert(math.abs(z.score - (4 + 0.75 * 0.9 / 2)) < 1e-8 and z.xp == 350 and z.xpKnown == 3 and z.futureKnown == 1)
    z = compare({ quest(16), quest(16, 1, { excl = { 3 } }), quest(16, 1, { excl = { 2 } }),
        quest(16, 2), quest(16, 3) })
    assert(z.follow == 2)
end

-- The second low quest adds only one more reward. With it already completed,
-- a single low quest instead opens three rewards, through two further waves.
do
    local quests = { quest(12), quest(15, 1), quest(15, 2), quest(12),
        quest(17, nil, { preAll = { 3, 4 } }), quest(16), quest(16) }
    local p = character(1)
    local z = compare(quests, p)
    assert(z.extra == 2 and #z.routes == 1 and z.routes[1].ids[1] == 1 and z.score == 2.75)
    p.done[4] = true
    z = compare(quests, p)
    assert(z.extra == 3 and z.score == 2.75 + 0.75 / 8)
    p.done = { [1] = true, [2] = true, [3] = true }
    assert(compare(quests, p).extra == 0)
end

-- One shared cost, alternative prerequisites, and credit for reachable tasks only.
do
    local tasks = { quest(12), quest(11), quest(16, nil, { preAny = { 1, 2 } }),
        quest(16, 1), quest(16, 2), quest(16, 1, { endMap = 2 }), quest(16, 1, { min = 17 }) }
    local z = compare(tasks)
    assert(z.extra == 2 and #z.routes == 1)
    tasks = { quest(12), quest(11, 1), quest(16, 2), quest(16, 2), quest(16, 2) }
    assert(compare(tasks).extra == 0)
    tasks[6] = quest(16, 2)
    local r = modelFor(tasks).Compare(character(1), 16)
    z = r.zones[1]
    assert(#r.ranked == 0 and r.backup == z and z.score == 0 and z.bonus == 1)
    assert(z.extra == 4 and table.concat(z.routes[1].ids, ",") == "1,2")
    tasks[1].preAny, tasks[7] = { 7 }, quest(12)
    assert(compare(tasks).extra == 0)
    tasks[1].preAny = { 2 }
    assert(compare(tasks).extra == 0)
    tasks = { quest(12), quest(12), quest(15, nil, { preAll = { 1, 2 } }),
        quest(16, 3), quest(16, 3), quest(16, 3) }
    z = compare(tasks)
    assert(z.extra == 4 and #z.routes == 1 and z.bonus == 0.625)
    tasks = { quest(12), quest(12, 1), quest(15, 1), quest(16, 1), quest(16, 2), quest(16, 2) }
    z = compare(tasks)
    assert(z.extra == 4 and #z.routes == 2 and z.routes[2].shared == 1)
    assert(z.routes[2].count == 2 and z.routes[2].ids[1] == 2 and z.bonus == 1.5)
end

-- A local turn-in must not make the next low prerequisite disappear.
do
    local p = character(1)
    local tasks = { quest(11), quest(12, 1), quest(15, 2), quest(16, 2),
        quest(16, 2), quest(17, 2) }
    p.log[1] = true
    local active = compare(tasks, p)
    assert(active.extra == 4 and #active.routes[1].ids == 2)
    p.ready[1] = true
    local ready = compare(tasks, p)
    assert(ready.extra == 4 and #ready.ready == 1 and ready.routes[1].ids[1] == 2)
    assert(p.log[1] and p.ready[1] and not next(p.done))
    p.log, p.ready, p.done = {}, {}, { [1] = true }
    local done = compare(tasks, p)
    assert(done.extra == ready.extra and done.bonus == ready.bonus)

    -- Independent low starts can meet at an AND gate. A ready hand-in
    -- costs no additional wave here, even if the other start is available.
    tasks = { quest(12), quest(12), quest(15, nil, { preAll = { 1, 2 } }),
        quest(16, 3), quest(16, 3), quest(16, nil, { preAll = { 4, 5 } }) }
    for id = 1, 2 do
        p.done, p.log, p.ready = {}, { [id] = true }, { [id] = true }
        ready = compare(tasks, p)
        p.done, p.log, p.ready = { [id] = true }, {}, {}
        done = compare(tasks, p)
        assert(ready.extra == 4 and ready.bonus == done.bonus and ready.routes[1].ids[1] == 3 - id)
    end
end

-- A low step in the middle of a local chain. Never jump a missing, failed,
-- non-local or out-of-band high step, or allow a third forecast wave.
do
    local tasks = { quest(15), quest(12, 1), quest(16, 2), quest(16, 3), quest(16, 4), quest(16, 5) }
    local p = character(1)
    local z = compare(tasks, p)
    assert(#z.todo == 1 and z.extra == 3 and z.routes[1].ids[1] == 2 and z.routes[1].delayed == 2)
    assert(z.bonus == 0.875 and z.score == 1.5)
    p.log[1], p.failed[1] = true, true
    assert(compare(tasks, p).extra == 0)
    p.failed[1] = nil
    tasks[1].endMap = 2
    assert(compare(tasks, p).extra == 0)
    tasks[1].endMap = nil
    assert(compare(tasks, p).extra == 0)
    tasks[1] = quest(19)
    p.log = {}
    assert(compare(tasks, p).extra == 0)
end

-- Two profitable prerequisites also unlock a joint reward. Their own quests
-- keep single-step weight. Count the shared reward and its descendants once.
do
    local tasks = { quest(12), quest(12), quest(15, 1), quest(15, 1), quest(15, 2), quest(15, 2),
        quest(16, nil, { preAll = { 1, 2 }, xp = 500 }) }
    local z = compare(tasks)
    assert(z.extra == 5 and z.futureXP == 500 and z.futureKnown == 1)
    assert(z.bonus == 2.25 and #z.routes == 2 and z.joint == 1)
    assert(z.routes[1].count == 2 and z.routes[2].count == 2)
    tasks[7].preAll = { 3, 5 }
    tasks[8] = quest(16, 7, { xp = 500 })
    z = compare(tasks)
    assert(z.extra == 6 and z.joint == 2 and z.futureXP == 1000 and z.bonus == 2 + 1/8 + 1/16)
    tasks[7].preAll = { 1, 2, 999 }
    z = compare(tasks)
    assert(z.extra == 4 and z.futureXP == 0 and z.bonus == 2)
end

-- Alternating suitable and low steps can still meet the two-prerequisite
-- limit. An extra low step, or a missing hand-in, must not extend the path.
do
    local tasks = { quest(16), quest(12, 1), quest(16, 2), quest(12, 3),
        quest(16, 4), quest(16, 4), quest(16, 4) }
    local z = compare(tasks)
    assert(z.extra == 4 and table.concat(z.routes[1].ids, ",") == "2,4")
    tasks[3].endMap = nil
    assert(compare(tasks).extra == 0)
    tasks[3] = quest(12, 2)
    assert(compare(tasks).extra == 0)
end

-- An unrelated AND gate in the same zone must not trigger pairwise trials.
-- Count eligibility queries instead of depending on the speed of the host.
do
    local calls = 0
    C_SpellBook = { IsSpellKnown = function()
        calls = calls + 1
        return true
    end }
    local tasks = {}
    for i = 1, 8 do
        local id = #tasks + 1
        tasks[id] = quest(12, nil, { req = { spell = i } })
        tasks[id + 1], tasks[id + 2] = quest(15, id), quest(16, id)
    end
    assert(compare(tasks).extra == 16 and calls > 0)
    local baseline = calls
    calls = 0
    table.insert(tasks, quest(16, nil, { preAll = { 998, 999 } }))
    assert(compare(tasks).extra == 16 and calls == baseline)
end

-- Use the bundled data and the actual window, including its debounced refresh.
local methods = mock.methods
for _, name in ipairs({ "AddMaskTexture", "SetSpacing", "EnableMouse", "RegisterForClicks", "SetVerticalScroll",
    "SetScrollChild", "ClearAllPoints", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor",
    "SetVertexColor", "SetMinimumWidth" }) do methods[name] = noop end
methods.CreateMaskTexture = methods.CreateTexture
methods.GetHighlightTexture = methods.CreateTexture
function methods:GetCenter() return 100, 350 end
function methods:GetWidth() return self.width or 1000 end
function methods:GetHeight() return self.height or 800 end
function methods:GetSize() return self:GetWidth(), self:GetHeight() end
function methods:SetHeight(h) self.height = h end
function methods:SetWidth(w) self.width = w end
function methods:SetPoint(...) self.point = { ... } end
function methods:GetPoint()
    local p = self.point
    if #p == 3 then return p[1], self.parent, p[1], p[2], p[3] end
    return unpack(p)
end
function methods:GetStringWidth() return #self.text * 6 end
methods.GetUnboundedStringWidth = methods.GetStringWidth
function methods:GetStringHeight() return 12 end
function methods:GetCustomLineSpacing() return 2 end
function methods:GetMinimumWidth() return 0 end
function methods:IsOwned(owner) return self.owner == owner end
function methods:SetOwner(owner)
    if self.inserted then self.inserted:Hide() end
    self.owner, self.inserted = owner, nil
    self:ClearLines()
end
function CreateColor() return { WrapTextInColorCode = function(_, s) return s end } end
LIGHTGRAY_FONT_COLOR, NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR = CreateColor(), CreateColor(), CreateColor()
UIParent = CreateFrame("Frame")
GameTooltip = CreateFrame("GameTooltip")
GameTooltip:SetScript("OnHide", function(self) self.owner = nil end)
function GameTooltip_InsertFrame(tooltip, contents)
    tooltip.inserted = contents
    contents:Show()
end
EventUtil = { ContinueOnPlayerLogin = function(f) f() end }
EventRegistry = { RegisterCallback = noop, UnregisterCallback = noop }
function GetLocale() return arg[1] or "zhCN" end
local zone, level = 1439, 16
local done, active, ready = {}, {}, {}
function UnitLevel() return level end
function UnitClass() return "Warrior", "WARRIOR", 1 end
function UnitRace() return "Human", "Human", 1 end
local xp, playedRequests = 9800, 0
function UnitXP() return xp end
function UnitXPMax() return 10000 end
function GetMaxPlayerLevel() return 60 end
function RequestTimePlayed() playedRequests = playedRequests + 1 end
BreakUpLargeNumbers = tostring
C_SkillInfo = { GetSkillLineInfoByID = noop }
C_Reputation = { GetFactionDataByID = function() return { currentStanding = 0 } end }
C_SpellBook = { IsSpellKnown = function() return false end }
Enum.UIMapType = { Zone = 3, Dungeon = 4 }
C_Map = {
    GetBestMapForUnit = function() return zone end,
    GetMapInfo = function(id) return { name = "Map" .. id, mapType = 3 } end,
}
local titles, rewards, collapsed = {}, {}, false
C_QuestLog = {
    GetAllCompletedQuestIDs = function() return done end,
    GetNumQuestLogEntries = function() return collapsed and 0 or #active, #active end,
    GetInfo = function(i) return { questID = active[i] } end,
    IsOnQuest = function(id)
        for _, q in ipairs(active) do if q == id then return true end end
        return false
    end,
    IsFailed = function() return false end,
    ReadyForTurnIn = function(id) return ready[id] or false end,
    GetTitleForQuestID = function(id) return titles[id] or (id ~= 224 and "Quest" .. id or nil) end,
    RequestLoadQuestByID = noop,
}
function GetQuestLogRewardXP(id) return rewards[id] or 0 end
function HaveQuestRewardData(id) return rewards[id] ~= nil end

local ns = {}
loadAddon(ns, "Locales", "Quests", "LevelingZones", "QuestRows", "LevelingProgress", "LevelingWindow")
local function emit(event, ...)
    mock.fire(event, ...)
    clock.advance(0.2)
end
local function findFrame(key)
    for _, frame in ipairs(mock.frames) do if frame[key] then return frame end end
    error(key)
end
local function click(obj) obj.scripts.OnClick(obj) end
local compares, compareAll = 0, ns.LevelingZones.Compare
ns.LevelingZones.Compare = function(...)
    compares = compares + 1
    return compareAll(...)
end
ns.LevelingWindow.Initialize({})
emit("PLAYER_ENTERING_WORLD")
local button = findFrame("badge")
local actual = button.badge.text
assert(compares == 0 and tonumber(actual) > 0)
button.scripts.OnEnter()
assert(compares == 1)
button.scripts.OnLeave(button)
assert(playedRequests == 0)
ns.LevelingWindow.Open()
local panel = findFrame("heading")
ns.LevelingWindow.Open()
assert(panel:IsShown() and panel.raised)
do
    local L = ns.L
    local close, switch = panel.close, panel.switch
    assert(close.template == "UIPanelCloseButtonNoScripts" and close.parent == panel and close.point[1] == "TOPRIGHT")
    assert(switch.point[1] == "RIGHT" and switch.point[2] == close and switch.point[3] == "LEFT" and switch.point[4] <= -5)
    local previewLeft = panel.width + close.point[2] - 24 + switch.point[4] - switch.width
    assert(panel.heading.point[2] + panel.heading.width + 8 <= previewLeft, "keep title clear of preview and close buttons")
    assert(playedRequests == 1 and panel.levelTime.text == L.ZONE_TIME_PENDING)
    mock.fire("TIME_PLAYED_MSG", secret, 240)
    mock.fire("TIME_PLAYED_MSG", 100, 240)
    assert(panel.levelTime.text == L.ZONE_TIME_PENDING)
    mock.fire("TIME_PLAYED_MSG", 3600, 240)
    assert(panel.remaining.text == L.ZONE_ESTIMATING and panel.rate.text == L.ZONE_RATE_PENDING)
    click(close)
    assert(not panel:IsShown() and button:IsShown())
    for _, timer in ipairs(clock.pending) do assert(timer.cancelled, "closing must stop the playtime ticker") end
    clock.advance(60)
    click(button)
    assert(panel.close == close and panel:IsShown())
    assert(playedRequests == 1 and panel.totalTime.text == L.ZONE_TOTAL_TIME:format(L.ZONE_HOURS_MINUTES:format(1, 1)))
    assert(panel.levelTime.text == L.ZONE_LEVEL_TIME:format(16, L.ZONE_MINUTES:format(5)))
    assert(panel.rate.text == L.ZONE_XP_RATE:format("117600"))
    assert(panel.remaining.text == L.ZONE_TIME_LEFT:format(L.ZONE_MINUTES:format(1)))
    xp = 0
    mock.fire("PLAYER_XP_UPDATE")
    assert(panel.rate.text == L.ZONE_XP_RATE:format("0") and panel.remaining.text == L.ZONE_ESTIMATING)
    xp = secret
    mock.fire("PLAYER_XP_UPDATE")
    assert(panel.rate.text == "" and panel.remaining.text == "")
    xp = 9800
    mock.fire("TIME_PLAYED_MSG", 7200, 600)
    assert(panel.rate.text == L.ZONE_XP_RATE:format("58800"))
end
local function row(id)
    for _, r in ipairs(panel.rows) do
        if r.zone and r.zone.map == id and r:IsShown() then return r end
    end
    error("Missing zone " .. id)
end
local function details(text)
    for _, line in ipairs(panel.content.rows) do
        if line.title:IsShown() and line.title.text:find(text, 1, true) then return true end
    end
end
local function status(text) return panel.status.text:find(text, 1, true) end
local function restricted() return secret end
local dark = row(1439)
assert(compares == 1 and dark.count.text == actual and panel.bandHeaders[1].text == "13–14")
assert(tonumber(dark.bands[1].text) + tonumber(dark.bands[2].text) + tonumber(dark.bands[3].text) == tonumber(actual))
assert(dark.zone.follow > 0 and tonumber(dark.follow.text) == dark.zone.follow + dark.zone.extra)
assert(status(tostring(dark.zone.futureXP)) and not status(ns.L.ZONE_ENOUGH_XP))
dark.scripts.OnEnter(dark)
assert(dark.selected:IsShown() and not panel.scroll:IsShown() and GameTooltip.lines[1][1] == ns.L.ZONE_CLICK_ALL)
dark.scripts.OnLeave(dark)
click(dark)
assert(details("Quest97894") and details("Map1453"))
dark.scripts.OnEnter(dark)
assert(GameTooltip.lines[1][1] == ns.L.ZONE_COLLAPSE)
dark.scripts.OnLeave(dark)
click(panel.switch)
assert(compares == 2 and panel.bandHeaders[3].text == "18–19" and button.badge.text == actual)
assert(panel.levelTime.text == ns.L.ZONE_LEVEL_TIME:format(16, ns.L.ZONE_MINUTES:format(10)))
assert(details("Quest3524") and row(1439).zone.extra > 0)
click(panel.switch)
local loch = row(1432)
loch.scripts.OnEnter(loch)
local preview = assert(GameTooltip.inserted)
preview.rows[2].title.GetUnboundedStringWidth = restricted
loch.scripts.OnEnter(loch)
assert(not GameTooltip.inserted and not preview:IsShown())
assert(#GameTooltip.lines == 6 and GameTooltip.lines[1][1] == ns.L.ZONE_PREREQS)
assert(GameTooltip.lines[6][1] == ns.L.ZONE_CLICK_ALL)
preview.rows[2].title.GetUnboundedStringWidth = nil
loch.scripts.OnLeave(loch)
click(loch)
assert(details(ns.L.ZONE_PREREQS) and details(string.format(ns.L.ZONE_QUEST_ID, 224)))
local function reopenWithRestrictedHeight()
    click(loch)
    assert(not panel.scroll:IsShown())
    local title = panel.content.rows[2].title
    title.GetStringHeight = restricted
    click(loch)
    title.GetStringHeight = nil
    assert(not panel.scroll:IsShown())
end
reopenWithRestrictedHeight()
click(loch)
assert(panel.scroll:IsShown(), "one click should reopen the list before the next refresh")
reopenWithRestrictedHeight()
loch.scripts.OnEnter(loch)
assert(GameTooltip.lines[1][1] == ns.L.ZONE_CLICK_ALL, "restricted detail layout leaves a one-click retry")
titles[224] = "Loaded"
emit("QUEST_DATA_LOAD_RESULT", 224, true)
emit("PLAYER_XP_UPDATE")
assert(compares == 2 and panel.scroll:IsShown() and details("Loaded"))
assert(GameTooltip.lines[1][1] == ns.L.ZONE_COLLAPSE, "refresh a stationary pointer after layout recovers")
loch.scripts.OnLeave(loch)
active, collapsed = { 224 }, true
mock.fire("QUEST_ACCEPTED", 1, 224)
emit("QUEST_LOG_UPDATE")
assert(compares == 3 and details("Loaded"))
ready[224] = true
emit("QUEST_LOG_UPDATE")
assert(status(string.format(ns.L.ZONE_TURNINS_UNKNOWN, 1)))
rewards[224] = 300
emit("QUEST_DATA_LOAD_RESULT", 224, true)
assert(status(ns.L.ZONE_ENOUGH_XP))
done, active, ready = { 224 }, {}, {}
emit("QUEST_TURNED_IN", 224)
assert(details("Quest237") and not details("Loaded"))
-- Darkshore at 18. Turning the first low step in should leave the same six
-- suitable unlocks as when that step is ready, with only the latter marked.
zone, active, done, level, ready = 1439, { 3524 }, {}, 18, { [3524] = true }
emit("PLAYER_ENTERING_WORLD")
click(row(zone))
local beforeTurnIn = row(zone).zone
assert(details("Quest4681  " .. ns.L.ZONE_PREREQ_LATER))
active, done, ready = {}, { 3524 }, {}
emit("QUEST_TURNED_IN", 3524)
assert(not details("Quest4681  " .. ns.L.ZONE_PREREQ_LATER))
assert(row(zone).zone.extra == beforeTurnIn.extra and row(zone).zone.futureXP == beforeTurnIn.futureXP)
zone, active, done, level = 1429, {}, {}, 10
emit("PLAYER_ENTERING_WORLD")
click(row(zone))
assert(details("Quest109  " .. ns.L.ZONE_AVAILABLE))
level = 1
emit("PLAYER_LEVEL_UP", 1)
assert(panel.bandHeaders[1].text == "–" and panel.bandHeaders[2].text == "1")
assert(panel.rate.text == ns.L.ZONE_RATE_PENDING)
level = secret
emit("QUEST_LOG_UPDATE")
assert(button.badge.text == "–")
level = 60
emit("PLAYER_LEVEL_UP", 60)
assert(not panel.switch:IsShown())
assert(panel.remaining.text == ns.L.ZONE_MAX_LEVEL and panel.rate.text == "")
local short = row(zone)
short.scripts.OnEnter(short)
assert(not GameTooltip.inserted.rows[2].title:IsShown() and GameTooltip.lines[1][1] == ns.L.ZONE_CLICK_ALL)
click(short)
short.scripts.OnEnter(short)
assert(GameTooltip.lines[1][1] == ns.L.ZONE_COLLAPSE)
click(short)
assert(not panel.scroll:IsShown())
ns.LevelingWindow.SetEnabled(false)
ns.LevelingWindow.Open()
local before = compares
emit("QUEST_LOG_UPDATE")
assert(not button:IsShown() and not panel:IsShown() and compares == before)

-- Hover a pin before its level loads. A refresh can return secret dimensions
-- even for the plain level label on the reused tooltip.
methods.SetClipsChildren, methods.SetMouseClickEnabled = noop, noop
methods.IsVisible = methods.IsShown
function InCombatLockdown() return false end
WorldMapFrame = { ScrollContainer = CreateFrame("Frame"), OnMapChanged = noop }
function WorldMapFrame:GetMapID() return zone end
function WorldMapFrame:GetCanvas() return self.ScrollContainer end
level = 10
ns.QuestPickups[zone] = { { 50, 50, 109 } }
local loadedLevel, requested
function C_QuestLog.GetQuestDifficultyLevel() return loadedLevel end
function C_QuestLog.RequestLoadQuestByID(id) requested = id end
function GetQuestDifficultyColor() return { r = 0.2, g = 1, b = 0.3 } end
loadAddon(ns, "QuestPins")
ns.QuestPins.Initialize({})
clock.advance(0)
local pin = findFrame("quests")
function pin:IsMouseOver() return true end
pin.scripts.OnEnter(pin)
local contents = assert(GameTooltip.inserted)
local first = contents.rows[1]
assert(requested == 109 and first.title.text == "Quest109")
loadedLevel = 10
local function checkFallback(widget, method)
    widget[method] = restricted
    mock.fire("QUEST_DATA_LOAD_RESULT", requested, true)
    widget[method] = nil
    assert(GameTooltip:IsOwned(pin) and not GameTooltip.inserted and not contents:IsShown())
    local line = GameTooltip.lines[1]
    assert(#GameTooltip.lines == 1 and line[1] == "[10] Quest109")
    assert(line[2] == 0.2 and line[3] == 1 and line[4] == 0.3)
end
checkFallback(first.level, "GetStringWidth")
checkFallback(first.title, "GetStringWidth")
checkFallback(first.level, "GetStringHeight")
checkFallback(first.title, "GetStringHeight")
checkFallback(GameTooltip, "GetCustomLineSpacing")
checkFallback(GameTooltip, "GetWidth")
checkFallback(GameTooltip, "GetMinimumWidth")
checkFallback(contents, "GetHeight")
checkFallback(contents, "GetWidth")
mock.fire("QUEST_DATA_LOAD_RESULT", requested, true)
assert(GameTooltip.inserted == contents and contents:IsShown() and #GameTooltip.lines == 0)
assert(first.level.text == "[10]" and first.title.text == " Quest109" and first.title.point[4] == 24)
pin.scripts.OnLeave(pin)
mock.fire("QUEST_DATA_LOAD_RESULT", requested, true)
assert(not GameTooltip:IsShown())
ns.QuestPins.SetEnabled(false)
print("Leveling zones and window passed (" .. GetLocale() .. ")")
