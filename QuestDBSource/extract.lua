-- Offline Lua 5.1 adapter. Run from the matching upstream checkout.
-- Usage: lua extract.lua att|questie output.json
local mode, output = arg[1], assert(arg[2])

local function read(path)
    local file = assert(io.open(path, "rb"))
    local source = file:read("*a")
    file:close()
    return (source:gsub("^\239\187\191", ""))
end

-- Numeric keys are strings in the interchange file, including sparse Lua tuples.
local function quote(s)
    return '"' .. tostring(s):gsub('[%z\1-\31\\"]', function(c)
        if c == '"' or c == '\\' then return '\\' .. c end
        return ("\\u%04x"):format(c:byte())
    end) .. '"'
end

local function json(value)
    if type(value) == "string" then return quote(value) end
    if type(value) ~= "table" then return tostring(value) end
    local parts = {}
    for key, item in pairs(value) do
        parts[#parts + 1] = quote(key) .. ":" .. json(item)
    end
    table.sort(parts)
    return "{" .. table.concat(parts, ",") .. "}"
end

local function copy(t)
    local result = {}
    for k, v in pairs(t) do result[k] = v end
    return result
end

-- Keep one list representation for the ATT fields used by the merger.
local idLists = {qg="qgs", qs="qss", sourceQuest="sourceQuests"}
local function expandIDs(t)
    for single, list in pairs(idLists) do
        if t[single] then
            t[list] = t[list] or {t[single]}
            t[single] = nil
        end
    end
end

-- ATT only disambiguates the map. QuestieDB supplies the actual pickup points.
local function singleCoordMap(coords)
    if not coords then return end
    if type(coords) == "number" then coords = {coords} end
    local map
    for key, point in pairs(coords) do
        local id
        if type(point) == "number" then
            id = math.floor(point / 1e10) -- Two five-digit coordinate fields follow the map ID.
        elseif type(point[1]) == "table" then
            id = key -- Older exports group {x, y} pairs by map.
        else
            id = point[3] -- Unpacked {x, y, mapID} in a flat list.
        end
        if not id or id <= 0 or (map and id ~= map) then return end
        map = id
    end
    return map
end

local function att()
    local quests, hidden = {}, {}
    local skipped = {NeverImplemented=true, HiddenQuestTriggers=true, Unsorted=true}
    for _, side in ipairs({"aqd", "hqd"}) do
        local app = {
            ClassIndex=-1, RaceIndex=-1, Settings={}, Modules={FactionData={}},
            OnInitDB={RegionExclusiveCN=function(t) return t end},
            OnTooltipDB={}, OnUpdateDB={}, asset=function() return "" end,
        }
        function app.ResolveQuestData(t)
            local faction = t[side] or {}
            -- A faction's single ID must override a shared list of the same field.
            expandIDs(faction)
            for k, v in pairs(faction) do t[k] = v end
            return t
        end
        setmetatable(app, {__index=function(self, key)
            assert(key:match("^Create"), "Unsupported ATT API: " .. key)
            local function entity(id, second, third)
                local t = type(third) == "table" and third or type(second) == "table" and second or {}
                t.kind, t.id = key, id
                return t
            end
            rawset(self, key, entity)
            return entity
        end})
        for file in read("db/Camelot/Database.xml"):gmatch('file="(Categories/[^"]+%.lua)"') do
            local category = assert(file:match("/([^/]+)%.lua$"))
            local roots = {}
            app.AddEventHandler = function(_, fn) fn(roots) end
            assert(loadstring(read("db/Camelot/" .. file), "@" .. file))("AllTheThings", app)
            local function walk(node, parent)
                if type(node) ~= "table" then return end
                local ctx = copy(parent)
                if node.kind == "CreateMap" then
                    ctx.maps = copy(ctx.maps or {})
                    ctx.maps[#ctx.maps + 1] = node.id
                end
                if node.kind == "CreateInstance" then ctx.instance = node.isRaid == 1 and 8 or 4 end
                if node.kind == "CreateCharacterClass" then ctx.parentClass = node.id end
                if node.kind == "CreateProfession" then ctx.profession = node.id end
                for _, key in ipairs({"u","e","rwp","lc","requireSkill","minReputation","maxReputation",
                        "offeredDuring","u_sqs"}) do
                    if node[key] and ctx[key] and json(node[key]) ~= json(ctx[key]) then
                        ctx.complexConditions = true
                        ctx.inheritedConditions = copy(ctx.inheritedConditions or {})
                        ctx.inheritedConditions[#ctx.inheritedConditions + 1] = {field=key, parent=ctx[key], value=node[key]}
                    end
                    ctx[key] = node[key] or ctx[key]
                end
                if node.r or node.c or node.races then
                    ctx.limits = copy(ctx.limits)
                    ctx.limits[#ctx.limits + 1] = {r=node.r, c=node.c, races=node.races}
                end
                if node.kind == "CreateHQT" or (node.kind == "CreateQuest" and skipped[category]) then
                    hidden[node.id] = true
                elseif node.kind == "CreateQuest" then
                    expandIDs(node)
                    local row = copy(ctx)
                    row.side, row.category = side, category
                    local objectiveItems = {}
                    local function collectObjectives(n)
                        if type(n) ~= "table" or n.kind == "CreateQuest" then return end
                        if n.kind == "CreateQuestObjective" then
                            for _, p in pairs(n.providers or {}) do
                                if p[1] == "i" then objectiveItems[p[2]] = true end
                            end
                        end
                        for _, child in ipairs(n.g or n) do collectObjectives(child) end
                    end
                    for _, child in ipairs(node.g or node) do collectObjectives(child) end
                    row.objectiveItems = objectiveItems
                    for _, key in ipairs({"lvl","sourceQuests","sqreq","altQuests",
                            "isBreadcrumb","repeatable","isDaily","isWeekly","isMonthly","isYearly",
                            "learnedAt","qss","qgs","providers","description"}) do
                        row[key] = node[key]
                    end
                    -- A shared starter's spawns can belong to different quests on different maps.
                    local map = singleCoordMap(node.coords)
                    if map then
                        if not node.qgs and node.providers and #node.providers == 1
                                and node.providers[1][1] == "o" then
                            row.objectStart = {node.providers[1][2], map}
                        elseif node.qgs and #node.qgs == 1 and not node.providers then
                            row.npcStartMap = map
                        end
                    end
                    local rows = quests[node.id] or {}
                    rows[#rows + 1] = row
                    quests[node.id] = rows
                end
                for _, child in ipairs(node.g or node) do walk(child, ctx) end
            end
            for _, root in pairs(roots) do walk(root, {limits={}}) end
        end
    end
    return {quests=quests, hidden=hidden}
end

local function spawn_areas(npc)
    local areas = {}
    for area, positions in pairs(npc and npc[7] or {}) do
        if type(area) ~= "number" or area <= 0 or type(positions) ~= "table" then return {} end
        local located = false
        for _, point in pairs(positions) do
            if type(point) == "table" and type(point[1]) == "number" and type(point[2]) == "number" and
               point[1] >= 0 and point[1] <= 100 and point[2] >= 0 and point[2] <= 100 then
                located = true
                break
            end
        end
        if not located then return {} end
        areas[#areas + 1] = area
    end
    table.sort(areas)
    return areas
end

local function questie()
    local config = dofile("src/config.lua")
    local flavor = config.flavorByName.Forever
    local loaded, registry = dofile("tools/export/inline.lua").loadForever(true)
    local rows = loaded.Quest.entities
    -- Compare with the same snapshot before trace and authored Forever corrections.
    -- Exported legacy fields alone are not evidence of a new Forever observation.
    local baseline = dofile("generator/flavor.lua").load(flavor, {Quest=true}, false).Quest.entities
    local runtime = dofile("generator/runtime.lua")
    local db = runtime.build()
    local specs = {}
    for _, spec in ipairs(db.CorrectionManifest) do
        if not spec.file:match("^Forever/traces/") and not spec.file:match("^Forever/forever[^/]+Fixes%.lua$") then
            specs[#specs + 1] = spec
        end
    end
    db.CorrectionManifest = specs
    runtime.loadCorrections(db, flavor)
    db.Corrections.ApplyStaticToEntities("Quest", baseline, flavor, db.Corrections.OWNER)
    local fields = {1,2,4,5,6,7,12,13,15,16,17,18,19,20,21,22,23,24,25,27,30,31,32,33,34,35,36}
    local modified, npcAreas = {}, {}
    local starterSpawns, starterFactions, starterObjects = {}, {}, {}
    local equal = dofile("generator/lib.lua").deepEqual
    for id, row in pairs(rows) do
        -- Finisher data describes geography; it does not establish eligibility.
        local selected, changed = {[3]=row[3]}, {}
        for index = 2, 3 do
            local endpoints = row[index]
            for _, npcID in pairs(endpoints and endpoints[1] or {}) do
                local npc = loaded.Npc.entities[npcID]
                if not npcAreas[npcID] then
                    npcAreas[npcID] = spawn_areas(npc)
                end
                if index == 2 and npc then
                    starterSpawns[npcID] = npc[7]
                    starterFactions[npcID] = npc[13] -- friendlyToFaction
                end
            end
        end
        for _, objectID in pairs(row[2] and row[2][2] or {}) do
            local object = loaded.Object.entities[objectID]
            if object then
                starterObjects[objectID] = {questStarts=object[2], spawns=object[4]}
            end
        end
        for _, key in ipairs(fields) do
            selected[key] = row[key]
            if not equal(row[key], (baseline[id] or {})[key]) then changed[key] = true end
        end
        rows[id], modified[id] = selected, changed
    end
    -- An explicit measured/authored value is evidence even if it repeats the base.
    for _, entry in ipairs(registry.Select({datatype="Quest", dynamic=false, owner=registry.OWNER})) do
        if registry.EntryApplies(entry, flavor) and
           (entry.name:match("^Forever/traces/foreverQuest") or entry.name:match("^Forever/foreverQuestFixes%.lua:")) then
            for id, patch in pairs(entry.func()) do
                for key, value in pairs(patch) do
                    if key ~= 3 and rows[id] and rows[id][key] ~= nil and equal(value, rows[id][key]) then
                        modified[id][key] = true
                    end
                end
            end
        end
    end
    local xp, zone = {}, {private={}}
    local modules = {QuestXP=xp, ZoneDB=zone, Expansions={Current=1, Wotlk=3, Cata=4}}
    QuestieLoader = {ImportModule=function(_, name) return assert(modules[name], name) end}
    dofile("support/Forever/QuestXP/xpDB-classic.lua")
    local baseXP = xp.db
    xp.db = {}
    dofile("support/Forever/QuestXP/xpDB-traces.lua")
    dofile("support/Forever/Zones/areaIdToUiMapId.lua")
    local maps = assert(loadstring(zone.private.areaIdToUiMapId))()
    for area, map in pairs(assert(loadstring(zone.private.areaIdToUiMapIdOverride))()) do maps[area] = map end
    dofile("support/Forever/Zones/uiMapIdToAreaId.lua")
    local mapAreas = assert(loadstring(zone.private.uiMapIdToAreaId))()
    for map, area in pairs(assert(loadstring(zone.private.uiMapIdToAreaIdOverride))()) do mapAreas[map] = area end
    UnitFactionGroup = function() return "Alliance" end -- Only entrance coordinates vary.
    dofile("support/Forever/Zones/dungeons.lua")
    local dungeonAreas = {}
    for area, dungeon in pairs(zone.private.dungeons) do
        dungeonAreas[area] = true
        for _, alias in ipairs(dungeon[2] or {}) do dungeonAreas[alias] = true end
    end
    local enums = db.Enum.byExpansion.Forever
    return {quests=rows, modified=modified, baseXP=baseXP, traceXP=xp.db, maps=maps, dungeons=dungeonAreas, npcAreas=npcAreas,
            starterSpawns=starterSpawns, starterFactions=starterFactions, starterObjects=starterObjects, mapAreas=mapAreas,
            raceBits=db.Enum.raceMaskById, alliance=enums.raceKeys.ALL_ALLIANCE,
            horde=enums.raceKeys.ALL_HORDE, classes=enums.classKeys or db.Enum.byExpansion.Classic.classKeys}
end

local adapters = {att=att, questie=questie}
local result = assert(adapters[mode], "Expected att or questie")()
local out = assert(io.open(output, "wb"))
out:write(json(result), "\n")
out:close()
