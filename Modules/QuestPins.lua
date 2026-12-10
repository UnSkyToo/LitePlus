-- SPDX-License-Identifier: GPL-3.0-or-later
-- Regional map overlay adapted from Tyler Akins' Forever Quest Pins. See NOTICES.txt.
local _, ns = ...
local model = ns.LevelingZones
local module = { defaultEnabled = true }
ns.QuestPins = module

local events = CreateFrame("Frame")
local db, map, clip, layer, refreshTimer
local watching, hovered, hoverTimer
local pins, coveredPins, requestedQuests = {}, {}, {}
local tooltip, contents
local tooltipRows = {}

local function questLine(id)
    local title = C_QuestLog.GetTitleForQuestID(id)
    if issecretvalue(title) or title == "" then title = nil end
    local getLevel = C_QuestLog.GetQuestDifficultyLevel
    local level = getLevel and getLevel(id)
    if issecretvalue(level) or type(level) ~= "number" or level <= 0 then level = nil end
    if not requestedQuests[id] and (not title or (getLevel and not level)) then
        requestedQuests[id] = true
        C_QuestLog.RequestLoadQuestByID(id)
    end
    return title, level
end

local function difficultyRGB(level)
    local color = level and GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    if type(color) == "table" and canaccesstable(color) then
        local r, g, b = color.r, color.g, color.b
        if canaccessallvalues(r, g, b) and r and g and b then return r, g, b end
    end
    return 1, 0.82, 0
end

local function getTooltipRow(index)
    if not tooltip then
        tooltip = CreateFrame("GameTooltip", "LitePlusQuestPinTooltip", UIParent, "SharedNoHeaderTooltipTemplate")
        contents = CreateFrame("Frame", nil, tooltip)
    end
    if not tooltipRows[index] then
        local level = contents:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        local title = contents:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        level:SetJustifyH("RIGHT")
        title:SetJustifyH("LEFT")
        level:SetPoint("TOPRIGHT", title, "TOPLEFT")
        tooltipRows[index] = { level = level, title = title }
    end
    return tooltipRows[index]
end

local function showTooltipRows(pin, count, levelWidth)
    if count == 0 then
        if tooltip then tooltip:Hide() end
        return
    end
    tooltip:SetOwner(pin, "ANCHOR_RIGHT")
    tooltip:ClearLines()
    local width, height = 0, 0
    local gap = levelWidth > 0 and " " or ""
    local spacing = tooltip:GetCustomLineSpacing() or 2
    for i, row in ipairs(tooltipRows) do
        row.level:SetShown(i <= count)
        row.title:SetShown(i <= count)
        if i <= count then
            if i > 1 then height = height + spacing end
            row.title:SetPoint("TOPLEFT", contents, "TOPLEFT", levelWidth, -height)
            row.title:SetText(gap .. row.name)
            width = math.max(width, levelWidth + row.title:GetStringWidth())
            height = height + math.max(row.level:GetStringHeight(), row.title:GetStringHeight())
        end
    end
    contents:SetSize(math.ceil(width), math.ceil(height))
    tooltip:SetMinimumWidth(0)
    GameTooltip_InsertFrame(tooltip, contents)
    tooltip:Show()
end

local function showNames(force)
    local pin = hovered
    if not pin then return end
    local changed = false
    for _, candidate in pairs(pins) do
        local over = candidate:IsVisible() and candidate:IsMouseOver()
        local covered = not issecretvalue(over) and over or nil
        if coveredPins[candidate] ~= covered then
            coveredPins[candidate] = covered
            changed = true
        end
    end
    if not (changed or force) then return end

    local ids, seenIDs = {}, {}
    for candidate in pairs(coveredPins) do
        for _, id in ipairs(candidate.quests) do
            if not seenIDs[id] then
                seenIDs[id] = true
                table.insert(ids, id)
            end
        end
    end
    table.sort(ids)
    local shownLines = {}
    local count, levelWidth = 0, 0
    for _, id in ipairs(ids) do
        local title, level = questLine(id)
        local label = level and string.format("[%d]", level) or ""
        local key = title and (label .. " " .. title)
        if key and not shownLines[key] then
            shownLines[key] = true
            count = count + 1
            local row = getTooltipRow(count)
            local r, g, b = difficultyRGB(level)
            row.level:SetText(label)
            row.level:SetTextColor(r, g, b)
            row.title:SetTextColor(r, g, b)
            row.name = title
            levelWidth = math.max(levelWidth, row.level:GetStringWidth())
        end
    end
    showTooltipRows(pin, count, levelWidth)
end

local function enterPin(pin)
    hovered = pin
    wipe(requestedQuests)
    -- Moving across an overlap can change the lower pins without another OnEnter.
    if not hoverTimer then
        hoverTimer = C_Timer.NewTicker(0.1, function() showNames(false) end)
    end
    showNames(true)
end

local function leavePin(pin)
    if hovered ~= pin then return end
    hovered = nil
    hoverTimer:Cancel()
    hoverTimer = nil
    wipe(coveredPins)
    if tooltip then tooltip:Hide() end
end

local function createPin(index)
    local pin = CreateFrame("Frame", nil, layer)
    pin:SetSize(24, 24)
    pin:EnableMouse(true)
    pin:SetMouseClickEnabled(false)
    local icon = pin:CreateTexture(nil, "OVERLAY")
    icon:SetAllPoints()
    icon:SetAtlas("QuestNormal")
    pin.quests = {}
    pin:SetScript("OnEnter", enterPin)
    pin:SetScript("OnLeave", leavePin)
    pin:SetScript("OnHide", leavePin)
    pins[index] = pin
    return pin
end

local function placePin(pin, width, height)
    pin:SetPoint("CENTER", layer, "TOPLEFT", width * pin.point[1] / 100, -height * pin.point[2] / 100)
end

local function createLayer()
    -- Mirror the map art in a clipped UIParent overlay. Adding children to the
    -- native canvas can taint Blizzard's own pin placement during combat.
    clip = CreateFrame("Frame", nil, UIParent)
    clip:Hide()
    clip:SetFrameStrata("FULLSCREEN_DIALOG")
    clip:SetClipsChildren(true)
    clip:SetAllPoints(map.ScrollContainer)
    layer = CreateFrame("Frame", nil, clip)
    layer:SetAllPoints(map:GetCanvas())
    -- The overlay keeps its UI scale. Its dimensions follow the scaled canvas,
    -- so normalized positions track zoom and the icons keep their screen size.
    layer:SetScript("OnSizeChanged", function(_, width, height)
        for _, pin in pairs(pins) do
            if pin.point then placePin(pin, width, height) end
        end
    end)
end

local function refreshPins()
    refreshTimer = nil
    if not watching or InCombatLockdown() then return end
    local mapID = map:GetMapID()
    -- The offline index contains only regional UiMapIDs and one-time NPC starts.
    local points = not issecretvalue(mapID) and ns.QuestPickups[mapID]
    local player = points and model.ReadQuestEligibility()
    if not player then
        if clip then clip:Hide() end
        return
    end
    if not layer then createLayer() end
    local width, height = layer:GetSize()
    for index, point in ipairs(points) do
        local pin = pins[index]
        if pin then wipe(pin.quests) end
        for i = 3, #point do
            local id = point[i]
            if model.CanPickUp(id, player) then
                pin = pin or createPin(index)
                table.insert(pin.quests, id)
            end
        end
        if pin then
            if #pin.quests > 0 then
                pin.point = point
                placePin(pin, width, height)
                pin:Show()
            else
                pin.point = nil
                pin:Hide()
            end
        end
    end
    for index, pin in pairs(pins) do
        if index > #points then
            pin.point = nil
            pin:Hide()
        end
    end
    clip:Show()
    showNames(true)
end

local function scheduleRefresh()
    if watching and not refreshTimer and not InCombatLockdown() then
        refreshTimer = C_Timer.NewTimer(0, refreshPins)
    end
end

local function mapChanged()
    if not watching then return end
    if clip then clip:Hide() end
    scheduleRefresh()
end

events:SetScript("OnEvent", function(_, event, id, success)
    if event == "QUEST_DATA_LOAD_RESULT" then
        if hovered and canaccessallvalues(id, success) and requestedQuests[id] and success then showNames(true) end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        if clip then clip:Hide() end
        return
    end
    if event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN"
        or event == "PLAYER_ENTERING_WORLD" then
        model.InvalidateLog()
    end
    scheduleRefresh()
end)

local function updateVisibility()
    local visible = db.questPins and map and map.ScrollContainer:IsVisible()
    if visible then
        if watching then return end
        watching = true
        model.InvalidateLog()
        for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "QUEST_LOG_UPDATE",
            "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "SKILL_LINES_CHANGED", "UPDATE_FACTION",
            "SPELLS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "QUEST_DATA_LOAD_RESULT" }) do
            events:RegisterEvent(event)
        end
        scheduleRefresh()
    elseif watching then
        watching = false
        events:UnregisterAllEvents()
        if refreshTimer then
            refreshTimer:Cancel()
            refreshTimer = nil
        end
        if clip then clip:Hide() end
    end
end

local function attachMap()
    map = WorldMapFrame
    map.ScrollContainer:HookScript("OnShow", updateVisibility)
    map.ScrollContainer:HookScript("OnHide", updateVisibility)
    hooksecurefunc(map, "OnMapChanged", mapChanged)
    updateVisibility()
end

function module.Initialize(saved)
    db = saved
    if type(db.questPins) ~= "boolean" then db.questPins = module.defaultEnabled end
    EventUtil.ContinueOnPlayerLogin(function()
        if WorldMapFrame then
            attachMap()
        else
            EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", attachMap)
        end
    end)
end

function module.IsEnabled()
    return db.questPins
end

function module.SetEnabled(enabled)
    db.questPins = enabled
    updateVisibility()
end
