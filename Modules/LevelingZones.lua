local _, ns = ...

local model = {}
ns.LevelingZones = model
local quests = ns.QuestDB
local byLevel, medianXP = {}, {}
local skyborneBits = { [95] = 2^32, [96] = 2^33 }
local collapsedLog, collapsedCount

local function indexQuests()
    local rewards = {}
    for id, q in pairs(quests) do
        if not q.flags then
            local level = q.lv
            byLevel[level] = byLevel[level] or {}
            table.insert(byLevel[level], id)
            if q.xp ~= nil then
                rewards[level] = rewards[level] or {}
                table.insert(rewards[level], q.xp)
            end
        end
    end
    for level, values in pairs(rewards) do
        table.sort(values)
        local middle = (#values + 1) / 2
        medianXP[level] = (values[math.floor(middle)] + values[math.ceil(middle)]) / 2
    end
end

function model.CurrentMap()
    local id = C_Map.GetBestMapForUnit("player")
    if issecretvalue(id) then return end
    local original = id
    while id and id > 0 do
        local info = C_Map.GetMapInfo(id)
        if not info then break end
        if info.mapType == Enum.UIMapType.Zone or info.mapType == Enum.UIMapType.Dungeon then return id end
        id = info.parentMapID
    end
    return original
end

local function hasMask(mask, playerBit)
    -- Forever's Skyborne race bits are above the range of Lua's 32-bit bit library.
    return not mask or math.floor(mask / playerBit) % 2 == 1
end

function model.InvalidateLog()
    collapsedLog, collapsedCount = nil, nil
end

local function readQuestLog(queryOnDemand)
    local entries, count = C_QuestLog.GetNumQuestLogEntries()
    if not canaccessallvalues(entries, count) or not entries or not count then return end
    local log, found = {}, 0
    for i = 1, entries do
        local info = C_QuestLog.GetInfo(i)
        if issecretvalue(info) or not info or not canaccesstable(info)
            or not canaccessallvalues(info.isHeader, info.questID) then return end
        if not info.isHeader and info.questID and info.questID > 0 then
            log[info.questID] = true
            found = found + 1
        end
    end
    if found >= count then
        model.InvalidateLog()
        return log, false
    end
    -- Pins only need the viewed map's candidates and their active-quest requirements.
    -- Resolve those hidden entries through onQuest instead of rebuilding the whole log.
    if queryOnDemand then return log, true end
    -- Collapsed headers omit active quests. Rebuild this membership on log additions/removals,
    -- rather than scanning every database ID for each objective progress update.
    if not collapsedLog or collapsedCount ~= count then
        local activeIDs = {}
        for id in pairs(quests) do
            local active = C_QuestLog.IsOnQuest(id)
            if issecretvalue(active) then return end
            if active then table.insert(activeIDs, id) end
        end
        collapsedLog, collapsedCount = activeIDs, count
    end
    for _, id in ipairs(collapsedLog) do log[id] = true end
    return log, true
end

function model.ReadQuestEligibility(queryOnDemand)
    local level = UnitLevel("player")
    local _, _, race = UnitRace("player")
    local _, _, class = UnitClass("player")
    if not canaccessallvalues(level, race, class) or not level or level < 1 or not race or not class then return end
    local log, collapsed = readQuestLog(queryOnDemand)
    if not log then return end
    local completed = C_QuestLog.GetAllCompletedQuestIDs()
    if issecretvalue(completed) or not completed or not canaccesstable(completed) then return end
    local done = {}
    for _, id in ipairs(completed) do
        if issecretvalue(id) then return end
        done[id] = true
    end
    local raceBit = skyborneBits[race] or 2^(race - 1)
    return { level = level, raceBit = raceBit, classBit = 2^(class - 1),
        log = log, done = done, collapsed = collapsed, queryOnDemand = queryOnDemand }
end

function model.ReadPlayer()
    local player = model.ReadQuestEligibility()
    if not player then return end
    local ready, failed = {}, {}
    for id in pairs(player.log) do
        local turnIn, failure = C_QuestLog.ReadyForTurnIn(id), C_QuestLog.IsFailed(id)
        if not canaccessallvalues(turnIn, failure) then return end
        if failure then
            failed[id] = true
        elseif turnIn then
            ready[id] = true
        end
    end
    player.ready, player.failed, player.map = ready, failed, model.CurrentMap()
    return player
end

local function onQuest(player, id)
    local active = player.log[id]
    if active == nil and player.collapsed and (player.queryOnDemand or not quests[id]) then
        active = C_QuestLog.IsOnQuest(id)
        if issecretvalue(active) then return end
        player.log[id] = active
        return active
    end
    return active == true
end

local function readableField(info, key)
    if issecretvalue(info) or not info or not canaccesstable(info) then return end
    local value = info[key]
    if not issecretvalue(value) then return value end
end

local function meetsRequirements(req, player)
    if req.active and not onQuest(player, req.active) then return false end
    if req.started and not player.done[req.started] and not onQuest(player, req.started) then return false end
    if req.untilDone and player.done[req.untilDone] then return false end
    if req.blockActive and onQuest(player, req.blockActive) ~= false then return false end
    if req.skill then
        local rank = readableField(C_SkillInfo.GetSkillLineInfoByID(req.skill[1]), "rank")
        if not rank or rank < req.skill[2] then return false end
    end
    if req.minRep then
        local standing = readableField(C_Reputation.GetFactionDataByID(req.minRep[1]), "currentStanding")
        if not standing or standing < req.minRep[2] then return false end
    end
    if req.maxRep then
        local standing = readableField(C_Reputation.GetFactionDataByID(req.maxRep[1]), "currentStanding")
        if not standing or standing >= req.maxRep[2] then return false end
    end
    if req.spell then
        local known = C_SpellBook.IsSpellKnown(req.spell)
        if issecretvalue(known) or not known then return false end
    end
    if req.notSpell then
        local known = C_SpellBook.IsSpellKnown(req.notSpell)
        if issecretvalue(known) or known ~= false then return false end
    end
    return true
end

local function canAccept(q, level, player)
    if level < q.min or (q.max and level > q.max) then return false end
    if not hasMask(q.race, player.raceBit) or not hasMask(q.class, player.classBit) then return false end
    if q.excl then
        for _, id in ipairs(q.excl) do
            if player.done[id] or onQuest(player, id) ~= false then return false end
        end
    end
    if q.preAll then
        for _, id in ipairs(q.preAll) do
            if not player.done[id] then return false end
        end
    end
    if q.req and not meetsRequirements(q.req, player) then return false end
    if q.preAny then
        for _, id in ipairs(q.preAny) do
            if player.done[id] then return true end
        end
        return false
    end
    return true
end

function model.CanPickUp(id, player, pickupRace)
    local q = quests[id]
    return q and hasMask(pickupRace, player.raceBit) and not player.done[id]
        and onQuest(player, id) == false and canAccept(q, player.level, player)
end

local function getZone(zones, map)
    if not zones[map] then
        zones[map] = { map = map, todo = {}, ready = {}, easy = 0, score = 0,
            xp = 0, xpKnown = 0 }
    end
    return zones[map]
end

local function addTodo(zone, id, q, difference)
    table.insert(zone.todo, id)
    if difference <= 0 then zone.easy = zone.easy + 1 end
    local reward = 1
    if q.xp ~= nil then
        zone.xp = zone.xp + q.xp
        zone.xpKnown = zone.xpKnown + 1
        if q.xp == 0 then
            reward = 0.9
        elseif medianXP[q.lv] and medianXP[q.lv] > 0 then
            reward = math.max(0.9, math.min(1.1, q.xp / medianXP[q.lv]))
        end
    end
    zone.score = zone.score + (1 - 0.25 * math.max(0, difference)) * reward
end

function model.Compare(player, level)
    if not next(byLevel) then indexQuests() end
    local zones, ranked = {}, {}
    if player.map then getZone(zones, player.map) end
    for difference = -3, 2 do
        local ids = byLevel[level + difference]
        if ids then
            for _, id in ipairs(ids) do
                local q = quests[id]
                if not player.done[id] and not player.ready[id] and not player.failed[id]
                    and (player.log[id] or canAccept(q, level, player)) then
                    addTodo(getZone(zones, q.map), id, q, difference)
                end
            end
        end
    end
    for id in pairs(player.ready) do
        local q = quests[id]
        if q and not q.flags and not player.done[id] then
            -- An unknown turn-in stays in its quest's detail list, with its location explicitly unknown.
            local zone = getZone(zones, q.endMap or q.map)
            table.insert(zone.ready, id)
        end
    end
    for _, zone in pairs(zones) do
        if #zone.todo > 0 then table.insert(ranked, zone) end
    end
    table.sort(ranked, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.easy ~= b.easy then return a.easy > b.easy end
        return a.map < b.map
    end)
    return { zones = zones, ranked = ranked, level = level }
end

local function byLevelThenID(a, b)
    if quests[a].lv ~= quests[b].lv then return quests[a].lv < quests[b].lv end
    return a < b
end

function model.SortDetails(zone)
    if zone.detailsSorted then return end
    if #zone.todo > 1 then table.sort(zone.todo, byLevelThenID) end
    if #zone.ready > 1 then table.sort(zone.ready) end
    zone.detailsSorted = true
end
