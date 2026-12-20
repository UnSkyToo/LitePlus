-- Load the requested Lua files in the same order as the client. A replay
-- can supply mocks for other modules or load a second group later.
local files, paths = {}, {}
for line in io.lines("LitePlus.toc") do
    local path = line:gsub("\\", "/"):gsub("%s+$", "")
    local name = path:match("([^/]+)%.lua$")
    if name and not path:match("^%s*#") then
        assert(not paths[name], "Ambiguous Lua filename in LitePlus.toc: " .. name)
        paths[name] = path
        files[#files + 1] = name
    end
end

return function(ns, ...)
    local all = select("#", ...) == 0
    local requested = {}
    for _, name in ipairs({ ... }) do
        assert(paths[name], "Missing from LitePlus.toc: " .. name)
        requested[name] = true
    end
    for _, name in ipairs(files) do
        if all or requested[name] then assert(loadfile(paths[name]))("LitePlus", ns) end
    end
end
