local _, ns = ...

local model = {}
ns.LevelingZones = model
local quests = ns.QuestDB
local byLevel, medianXP, pickupsByMap = {}, {}, {}
local successors
local stepWeight, bonusLimit = 0.5, 0.5
local minUnlocks = 2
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
    for _, ids in pairs(byLevel) do table.sort(ids) end
    -- Most quests already have a single startMap. Index only exceptions.
    -- Collect masks first so an unrestricted point wins in either order.
    for map, points in pairs(ns.QuestPickups) do
        local pickups = {}
        for _, point in ipairs(points) do
            if point.races then
                for id in pairs(point.races) do pickups[id] = {} end
            end
        end
        for _, point in ipairs(points) do
            for i = 3, #point do
                local id = point[i]
                local q = quests[id]
                if pickups[id] ~= true and (q.startMap ~= map or pickups[id]) then
                    local mask = point.races and point.races[id]
                    if mask then
                        pickups[id][mask] = true
                    else
                        pickups[id] = true
                    end
                end
            end
        end
        if next(pickups) then pickupsByMap[map] = pickups end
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

local function startsOn(id, player, map)
    local points = pickupsByMap[map] and pickupsByMap[map][id]
    if not points then return quests[id].startMap == map end
    if points == true then return true end
    for mask in pairs(points) do
        if hasMask(mask, player.raceBit) then return true end
    end
    return false
end

function model.PickupMaps(id, player)
    local maps = {}
    local start = quests[id].startMap
    if start then
        if startsOn(id, player, start) then maps[1] = start end
    else
        for map in pairs(pickupsByMap) do
            if startsOn(id, player, map) then table.insert(maps, map) end
        end
        table.sort(maps)
    end
    return maps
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

local function fitsCharacter(q, level, player)
    return level >= q.min and (not q.max or level <= q.max)
        and hasMask(q.race, player.raceBit) and hasMask(q.class, player.classBit)
end

local function canAccept(q, level, player)
    if not fitsCharacter(q, level, player) then return false end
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

local function questWeight(q, level)
    local reward = 1
    if q.xp == 0 then
        reward = 0.9
    elseif q.xp and medianXP[q.lv] and medianXP[q.lv] > 0 then
        reward = math.max(0.9, math.min(1.1, q.xp / medianXP[q.lv]))
    end
    return (1 - 0.25 * math.max(0, q.lv - level)) * reward
end

local function getZone(zones, map)
    if not zones[map] then
        zones[map] = { map = map, todo = {}, ready = {}, outside = {}, bands = { 0, 0, 0 },
            score = 0, xp = 0, xpKnown = 0, follow = 0, extra = 0, bonus = 0,
            futureXP = 0, futureKnown = 0, routes = {}, chosen = {} }
    end
    return zones[map]
end

-- A one-way exclusion can just be a breadcrumb that disappears on taking
-- the next step. Only reciprocal exclusions force a choice in the same wave.
local function conflicts(id, chosen)
    local q = quests[id]
    if q.excl then
        for _, other in ipairs(q.excl) do
            if chosen[other] and quests[other].excl then
                for _, back in ipairs(quests[other].excl) do
                    if back == id then return true end
                end
            end
        end
    end
    local other = q.req and q.req.untilDone
    return other and chosen[other] and quests[other].req and quests[other].req.untilDone == id
end

local function addTodo(zone, id, q, level)
    zone.chosen[id] = true
    table.insert(zone.todo, id)
    local band = math.floor((q.lv - level + 3) / 2) + 1
    zone.bands[band] = zone.bands[band] + 1
    zone.score = zone.score + questWeight(q, level)
    if q.xp ~= nil then
        zone.xp = zone.xp + q.xp
        zone.xpKnown = zone.xpKnown + 1
    end
end

local function eachParent(q, visit, ...)
    if q.preAny then
        for _, id in ipairs(q.preAny) do visit(id, ...) end
    end
    if q.preAll then
        for _, id in ipairs(q.preAll) do visit(id, ...) end
    end
    if q.req and q.req.started then visit(q.req.started, ...) end
end

local function link(parent, id)
    successors[parent] = successors[parent] or {}
    table.insert(successors[parent], id)
end

local function indexChains()
    successors = {}
    for id, q in pairs(quests) do
        if not q.flags and q.endMap == q.map then
            eachParent(q, link, id)
            if q.req and q.req.blockActive then link(q.req.blockActive, id) end
        end
    end
    for _, ids in pairs(successors) do table.sort(ids) end
end

-- Start from missing prerequisites of in-band quests. This also finds zones
-- with no immediately suitable work without scanning every lower level.
local function findLow(id, zone, player, level, depth)
    local q = quests[id]
    if not q or q.flags or q.map ~= zone.map or q.endMap ~= zone.map or q.lv >= level - 3
        or player.done[id] or player.ready[id] or player.failed[id]
        or (not player.log[id] and (not startsOn(id, player, zone.map) or not fitsCharacter(q, level, player))) then return end
    zone.low = zone.low or {}
    zone.low[id] = true
    if depth == 1 then eachParent(q, findLow, zone, player, level, 2) end
end

local function currentWork(player, level, hereOnly)
    if not next(byLevel) then indexQuests() end
    local zones = {}
    if player.map then getZone(zones, player.map) end
    for difference = -3, 2 do
        local ids = byLevel[level + difference]
        if ids then
            for _, id in ipairs(ids) do
                local q = quests[id]
                if (not hereOnly or q.map == player.map) and not player.done[id]
                    and not player.ready[id] and not player.failed[id] then
                    local active = player.log[id]
                    local available = active or canAccept(q, level, player)
                    local localStart = active or startsOn(id, player, q.map)
                    if available then
                        local zone = getZone(zones, q.map)
                        if not localStart then
                            table.insert(zone.outside, id)
                        elseif not conflicts(id, zone.chosen) then
                            addTodo(zone, id, q, level)
                        end
                    elseif not hereOnly and localStart and q.endMap == q.map and fitsCharacter(q, level, player)
                        and (q.preAny or q.preAll or (q.req and q.req.started)) then
                        local zone = getZone(zones, q.map)
                        if q.preAll or (q.preAny and q.req and q.req.started) then
                            zone.joins = zone.joins or {}
                            zone.joins[id] = {}
                        end
                        eachParent(q, findLow, zone, player, level, 1)
                    end
                end
            end
        end
    end
    return zones
end

function model.CurrentCount(player)
    if not player.map then return end
    return #currentWork(player, player.level, true)[player.map].todo
end

-- Only the entries touched by a trial are private. Never write projected
-- completions into the live log, another zone or the next-level preview.
local function projection(player)
    return setmetatable({
        done = setmetatable({}, { __index = player.done }),
        log = setmetatable({}, { __index = player.log }),
    }, { __index = player })
end

local function complete(state, id)
    state.done[id], state.log[id] = true, false
end

local function unlock(zone, state, level, sources, selected)
    local result = {}
    for _, parent in ipairs(sources) do
        local ids = successors[parent]
        if ids then
            for _, id in ipairs(ids) do
                local q = quests[id]
                if q.map == zone.map and q.lv >= level - 3 and q.lv <= level + 2
                    and not selected[id] and not state.done[id] and not state.log[id]
                    and not state.failed[id] and startsOn(id, state, zone.map)
                    and not conflicts(id, selected) and canAccept(q, level, state) then
                    selected[id] = true
                    table.insert(result, id)
                end
            end
        end
    end
    return result
end

-- A low prerequisite can become available on a local hand-in, even partway
-- through a chain. Resume at the pending step without resetting the round.
local function takeLow(zone, state, level, low, step, selected, result, work, round)
    local sources
    while low[step] do
        local id = low[step]
        if conflicts(id, selected) or not (state.log[id] or canAccept(quests[id], level, state)) then break end
        selected[id] = true
        complete(state, id)
        sources = sources or {}
        table.insert(sources, id)
        step = step + 1
    end
    if sources then
        for _, id in ipairs(unlock(zone, state, level, sources, selected)) do
            result[id] = round
            table.insert(work, id)
        end
    end
    return step
end

local function forecast(zone, player, level, low)
    local state = projection(player)
    local selected, result, work = {}, {}, {}
    for _, id in ipairs(zone.todo) do
        selected[id] = true
        if quests[id].endMap == zone.map then table.insert(work, id) end
    end
    for _, id in ipairs(zone.ready) do
        if quests[id].endMap == zone.map then
            table.insert(work, id)
            -- Ready hand-ins can satisfy a shared prerequisite before the
            -- first low step. Still use them as sources for regular follow-ups.
            if low then complete(state, id) end
        end
    end
    local step, delayed = 1, nil
    if low then step = takeLow(zone, state, level, low, step, selected, result, work, 0) end
    for round = 0, 2 do
        if #work == 0 then break end
        for _, id in ipairs(work) do complete(state, id) end
        while low and low[step] do
            local before, pending = #work, step
            step = takeLow(zone, state, level, low, step, selected, result, work, round)
            if step == pending then break end
            delayed = delayed or low[pending]
            for i = before + 1, #work do complete(state, work[i]) end
        end
        if round == 2 then break end
        work = unlock(zone, state, level, work, selected)
        for _, id in ipairs(work) do result[id] = round + 1 end
    end
    if low and low[step] then return end
    return result, state, delayed
end

local function credit(zone, id, level, steps)
    local q = quests[id]
    zone.chosen[id] = true
    zone.bonus = zone.bonus + questWeight(q, level) * stepWeight ^ steps
    if q.xp ~= nil then
        zone.futureXP = zone.futureXP + q.xp
        zone.futureKnown = zone.futureKnown + 1
    end
end

-- Pair low quests only along an actual dependency or at a shared AND gate.
-- A single trial can reach the gate indirectly through an in-band parent.
local function linkRoutes(zone, starts, first, parent, partners)
    local children = successors[parent]
    if not children then return end
    for _, id in ipairs(children) do
        local gate = zone.joins and zone.joins[id]
        if zone.low[id] and not starts[id] and id ~= first then
            partners[id] = true
        elseif gate and not zone.chosen[id] then
            for other, via in pairs(gate) do
                if other ~= first and via ~= parent then partners[other] = true end
            end
            gate[first] = parent
        end
    end
end

local function recordRoute(zone, option, low, count)
    if #low == 0 then
        -- Both starts have paid for themselves. Show only their additional
        -- joint rewards, without crediting them to either start on its own.
        zone.joint = (zone.joint or 0) + count
        return
    end
    local shared
    if #low < #option.low then
        shared = option.low[1] == low[1] and option.low[2] or option.low[1]
    end
    table.insert(zone.routes, { ids = low, count = count, shared = shared, delayed = option.delayed })
end

local function addRoutes(zone, player, level, projected)
    local starts, ordered, options = {}, {}, {}
    for id in pairs(zone.low) do
        local q = quests[id]
        if player.log[id] or canAccept(q, level, player) then
            starts[id] = "now"
        elseif projected and canAccept(q, level, projected) then
            starts[id] = "later"
        end
        if starts[id] then table.insert(ordered, id) end
    end
    table.sort(ordered)
    local function consider(low)
        local result, _, delayed = forecast(zone, player, level, low)
        if not result then return end
        local gain, count = 0, 0
        for id, round in pairs(result) do
            if zone.chosen[id] then
                result[id] = nil
            else
                gain = gain + questWeight(quests[id], level) * stepWeight ^ round
                count = count + 1
            end
        end
        if count >= minUnlocks * #low then
            if starts[low[1]] == "later" then delayed = low[1] end
            table.insert(options, { low = low, result = result, gain = gain, delayed = delayed })
        end
        return result
    end
    for _, first in ipairs(ordered) do
        local result = consider({ first })
        if result then
            local partners = {}
            linkRoutes(zone, starts, first, first, partners)
            for id in pairs(result) do linkRoutes(zone, starts, first, id, partners) end
            for second in pairs(partners) do
                if starts[second] then
                    if not consider({ second, first }) then consider({ first, second }) end
                else
                    consider({ first, second })
                end
            end
        end
    end
    -- Credit the shorter route first. A shared prerequisite is paid for once,
    -- and an additional step must earn its own two additional quests.
    table.sort(options, function(a, b)
        if #a.low ~= #b.low then return #a.low < #b.low end
        if a.gain ~= b.gain then return a.gain > b.gain end
        if a.low[1] ~= b.low[1] then return a.low[1] < b.low[1] end
        return a.low[2] < b.low[2]
    end)
    for _, option in ipairs(options) do
        local low, count, compatible = {}, 0, true
        for _, id in ipairs(option.low) do
            if conflicts(id, zone.chosen) then compatible = false end
            if not zone.chosen[id] then table.insert(low, id) end
        end
        for id in pairs(option.result) do
            if conflicts(id, zone.chosen) then compatible = false end
            if not zone.chosen[id] then count = count + 1 end
        end
        if compatible and count > 0 and count >= minUnlocks * #low then
            for _, id in ipairs(low) do zone.chosen[id] = true end
            for id, round in pairs(option.result) do
                if not zone.chosen[id] then credit(zone, id, level, round + #option.low) end
            end
            zone.extra = zone.extra + count
            recordRoute(zone, option, low, count)
        end
    end
end

local function rankZone(zone, player, level)
    local projected
    if #zone.todo > 0 or #zone.ready > 0 then
        local result
        result, projected = forecast(zone, player, level)
        for id, round in pairs(result) do
            credit(zone, id, level, round)
            zone.follow = zone.follow + 1
        end
    end
    if zone.low then addRoutes(zone, player, level, projected) end
    zone.score = zone.score + math.min(zone.bonus, bonusLimit * zone.score)
    zone.chosen, zone.low, zone.joins = nil, nil, nil
end

function model.Compare(player, level)
    if not successors then indexChains() end
    local zones = currentWork(player, level)
    for id in pairs(player.ready) do
        local q = quests[id]
        if q and not q.flags and not player.done[id] then
            -- An unknown turn-in stays in its quest's detail list, with its location explicitly unknown.
            local zone = getZone(zones, q.endMap or q.map)
            table.insert(zone.ready, id)
        end
    end
    local ranked, backup = {}, nil
    for _, zone in pairs(zones) do
        rankZone(zone, player, level)
        if #zone.todo > 0 then
            table.insert(ranked, zone)
        elseif zone.bonus > 0 and (not backup or zone.bonus > backup.bonus
            or (zone.bonus == backup.bonus and zone.map < backup.map)) then
            backup = zone
        end
    end
    table.sort(ranked, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        local easyA, easyB = #a.todo - a.bands[3], #b.todo - b.bands[3]
        if easyA ~= easyB then return easyA > easyB end
        return a.map < b.map
    end)
    return { zones = zones, ranked = ranked, backup = backup, level = level }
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
