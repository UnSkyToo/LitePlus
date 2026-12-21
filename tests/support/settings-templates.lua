-- Only the FrameXML declarations used to construct Settings rows. Ignore art and anchors.
local function readTemplates(path, templates)
    local file = assert(io.open(path, "r"))
    local xml = file:read("*a"):gsub("<!%-%-.-%-%->", "")
    file:close()

    local stack = {}
    for closing, tag, attrs, empty, pos in xml:gmatch("<(/?)([%w_]+)([^>]-)(/?)>()") do
        if closing == "/" then
            assert(table.remove(stack).tag == tag, path .. ": mismatched " .. tag)
        else
            local node = { tag = tag }
            for key, value in attrs:gmatch('(%w+)="(.-)"') do node[key] = value end
            local parent = stack[#stack]
            if node.name and #stack == 1 then
                templates[node.name] = node
            elseif node.parentKey then
                local owner = parent.owner or parent
                owner[#owner + 1] = node
            elseif tag == "Frames" or tag == "Layers" or tag == "Layer" or tag == "Scripts" then
                node.owner = parent.owner or parent
            elseif tag == "Size" then
                parent.height = tonumber(node.y)
            elseif tag == "OnLoad" then
                local owner = parent.owner
                if node.method then
                    function owner.onLoad(frame) frame[node.method](frame) end
                else
                    -- Replay the reported Forever behavior. An inline script, even with
                    -- inherit="append", ran without the inherited method-based OnLoad.
                    assert(empty == "", path .. ": expected an inline OnLoad or a method")
                    local body = assert(xml:match("^(.-)</OnLoad>", pos), path)
                    owner.onLoad = assert(loadstring("return function(self) " .. body .. " end", "@" .. path))()
                end
            elseif tag == "OnSizeChanged" then
                parent.owner.sizeMethod = node.method
            end
            if empty == "" then stack[#stack + 1] = node end
        end
    end
    assert(#stack == 0, path .. ": unclosed tag")
end

return function(addOns)
    local templates = {}
    if addOns then
        for _, name in ipairs({ "Frame/EventFrame", "Frame/EventButton", "Slider/MinimalSlider",
            "Scroll/ScrollBox", "Scroll/ScrollBar", "Scroll/ScrollTemplates", "Scroll/MinimalScrollBar" }) do
            readTemplates(addOns .. "/Blizzard_SharedXML/Shared/" .. name .. ".xml", templates)
        end
        readTemplates(addOns .. "/Blizzard_Settings_Shared/Blizzard_SettingControls.xml", templates)
        readTemplates(addOns .. "/Blizzard_Settings_Shared/Blizzard_SettingsList.xml", templates)
    end
    readTemplates("Settings.xml", templates)
    return templates
end
