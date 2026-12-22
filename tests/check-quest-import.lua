-- Lua 5.1. Run the offline ATT adapter against a single in-memory Camelot category.
local _, noop = dofile("tests/support/common.lua")

local function project(fields)
    local files = {
        ["db/Camelot/Database.xml"] = '<Script file="Categories/Zones.lua"/>',
        ["db/Camelot/Categories/Zones.lua"] = ([[
            local _, app = ...
            app.AddEventHandler("OnBuildDataCache", function(roots)
                roots.Zones = app.CreateQuest(100, app.ResolveQuestData({%s}))
            end)
        ]]):format(fields),
    }
    local result
    local function open(path, mode)
        if mode == "wb" then
            assert(path == "result.json")
            return {write=function(_, data) result = data end, close=noop}
        end
        local data = assert(files[path], path)
        return {read=function() return data end, close=noop}
    end
    local adapter = assert(loadfile("QuestDBSource/extract.lua"))
    setfenv(adapter, setmetatable({arg={"att", "result.json"}, io={open=open}}, {__index=_G}))
    adapter()
    return assert(result)
end

local npc = project("qgs={7}, sourceQuests={8}, coords={[1429]={{10,20},{30,40}}}")
assert(npc:find('"npcStartMap":1429', 1, true) and npc:find('"sourceQuests":{"1":8}', 1, true))
assert(npc == project("qg=7, sourceQuest=8, coords=14290100002000"))
assert(npc == project("qg=7, sourceQuest=8, coords={14290100002000,14290300004000}"))
assert(npc == project("qg=7, sourceQuest=8, coords={{10.123,20,1429},14290300004000}"))
assert(not project("qg=7, coords={14290100002000,{30,40,1436}}"):find("npcStartMap"))
assert(not project("qgs={7,8}, coords=14290100002000"):find("npcStartMap"))
assert(not project("qg=7, coords={}"):find("npcStartMap"))

local object = project('providers={{"o",9}}, coords={[1436]={{10,20}}}')
assert(object:find('"objectStart":{"1":9,"2":1436}', 1, true))
assert(object == project('providers={{"o",9}}, coords=14360100002000'))
assert(not project('providers={{"o",9}}, coords={14360100002000,14290100002000}'):find("objectStart"))
assert(project("qs=10") == project("qss={10}"))
assert(project("qs=10"):find('"qss":{"1":10}', 1, true))

-- Faction overrides replace shared IDs even when one side uses the other representation.
local split = project("aqd={qgs={3},sourceQuests={4}}, hqd={qgs={5,6},sourceQuests={7,8}}")
assert(split == project("qgs={5,6}, sourceQuests={7,8}, aqd={qg=3,sourceQuest=4}"))
assert(split == project("qg=3, sourceQuest=4, hqd={qgs={5,6},sourceQuests={7,8}}"))
print("ATT coordinates, quest IDs and faction overrides passed")
