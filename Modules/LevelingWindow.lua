local addonName, ns = ...
local L, model, quests = ns.L, ns.LevelingZones, ns.QuestDB
local module = { defaultEnabled = true }
ns.LevelingWindow = module

local events = CreateFrame("Frame")
local options, button, panel, player, current, preview
local selected, pinned, previewing, refreshTimer, textTimer
local requestedNames = {}
local requestedRewards = {}
local width, rowHeight, maxZones = 350, 25, 4
local star = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:14|t "
local backdrop = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function mapName(id)
    local info = C_Map.GetMapInfo(id)
    return info and info.name or string.format(L.ZONE_MAP_ID, id)
end

local function questLine(id, ready)
    local q = quests[id]
    local title = C_QuestLog.GetTitleForQuestID(id)
    if issecretvalue(title) then title = nil end
    if not title or title == "" then
        title = string.format(L.ZONE_QUEST_ID, id)
        if not requestedNames[id] then
            requestedNames[id] = true
            C_QuestLog.RequestLoadQuestByID(id)
        end
    end
    local status
    if ready then
        status = q.endMap and L.ZONE_READY or L.ZONE_READY_UNKNOWN
    elseif player.log[id] then
        status = L.ZONE_ACTIVE
    elseif not q.startMap then
        status = L.ZONE_PICKUP_UNKNOWN
    elseif q.startMap ~= q.map then
        status = string.format(L.ZONE_PICKUP_IN, mapName(q.startMap))
    else
        status = L.ZONE_AVAILABLE
    end
    return string.format("|cffffd100[%d]|r %s  |cffb0b0b0%s|r", q.lv, title, status)
end

local function detailLines(zone, limit)
    local lines = {}
    for _, id in ipairs(zone.todo) do
        if #lines == limit then break end
        table.insert(lines, questLine(id, false))
    end
    for _, id in ipairs(zone.ready) do
        if #lines == limit then break end
        table.insert(lines, questLine(id, true))
    end
    if #lines == 0 then lines[1] = L.ZONE_NO_TASKS end
    return lines
end

local function hideTip(owner)
    if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

local function showButtonTip()
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(L.LEVELING_ZONES)
    if not current then
        GameTooltip:AddLine(L.ZONE_LOADING)
    elseif #current.ranked == 0 then
        GameTooltip:AddLine(L.ZONE_NO_TASKS)
    else
        for i = 1, math.min(2, #current.ranked) do
            local zone = current.ranked[i]
            GameTooltip:AddDoubleLine(mapName(zone.map), string.format(L.ZONE_COMPARE, #zone.todo, zone.easy),
                1, 1, 1, 1, 0.83, 0)
        end
    end
    GameTooltip:AddLine(L.ZONE_BUTTON_HINT, 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

local function showRowTip(row)
    if not row.zone then return end
    GameTooltip:SetOwner(row, panel:GetCenter() < UIParent:GetWidth() / 2 and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
    GameTooltip:SetText(mapName(row.zone.map))
    local lines = detailLines(row.zone, 5)
    for _, line in ipairs(lines) do GameTooltip:AddLine(line, 1, 1, 1, true) end
    if #row.zone.todo + #row.zone.ready > 5 then GameTooltip:AddLine(L.ZONE_CLICK_ALL) end
    GameTooltip:Show()
end

local function readTurnInXP(id)
    if not GetQuestLogRewardXP then return end
    local xp = GetQuestLogRewardXP(id)
    if issecretvalue(xp) then return end
    -- An uncached reward can read as zero. Only count zero once reward data is available.
    if xp == 0 then
        local cached = HaveQuestRewardData and HaveQuestRewardData(id)
        if issecretvalue(cached) then return end
        if not cached then xp = nil end
    end
    if xp ~= nil then
        requestedRewards[id] = nil
        return xp
    end
    if not requestedRewards[id] then
        requestedRewards[id] = true
        if C_TaskQuest and C_TaskQuest.RequestPreloadRewardData then
            C_TaskQuest.RequestPreloadRewardData(id)
        end
        C_QuestLog.RequestLoadQuestByID(id)
    end
end

local function updateStatus(zone)
    local lines = { mapName(zone.map) }
    local maxXP, xp = UnitXPMax("player"), UnitXP("player")
    local hasBar = canaccessallvalues(maxXP, xp) and maxXP and maxXP > 0 and xp and xp < maxXP
    local work = string.format(L.ZONE_WORK_XP, zone.xp)
    if zone.xpKnown == 0 and #zone.todo > 0 then
        work = L.ZONE_WORK_XP_UNKNOWN
    elseif hasBar then
        work = work .. string.format(L.ZONE_PERCENT, 100 * zone.xp / maxXP)
    end
    if zone.xpKnown < #zone.todo then work = work .. string.format(L.ZONE_KNOWN, zone.xpKnown, #zone.todo) end
    table.insert(lines, work)
    local count, known, readyXP = 0, 0, 0
    for _, id in ipairs(zone.ready) do
        if quests[id].endMap == zone.map then
            count = count + 1
            local reward = readTurnInXP(id)
            if reward ~= nil then
                known = known + 1
                readyXP = readyXP + reward
            end
        end
    end
    local ready = string.format(L.ZONE_TURNINS, count, readyXP)
    if known == 0 and count > 0 then
        ready = string.format(L.ZONE_TURNINS_UNKNOWN, count)
    elseif known < count then
        ready = ready .. string.format(L.ZONE_MISSING_TURNIN_XP, count - known)
    end
    table.insert(lines, ready)
    if hasBar and not previewing and readyXP >= maxXP - xp then table.insert(lines, L.ZONE_ENOUGH_XP) end
    panel.status:SetText(table.concat(lines, "\n"))
end

local function render()
    if not button then return end
    local here = current and current.zones[player.map]
    button.badge:SetText(here and #here.todo or "–")
    if GameTooltip:IsOwned(button) then showButtonTip() end
    if not panel or not panel:IsShown() then return end

    if previewing and not preview and player then preview = model.Compare(player, player.level + 1) end
    local data = previewing and preview or current
    local level = player and player.level
    panel.heading:SetText(level and string.format(previewing and L.ZONE_PREVIEW_HEADING or L.ZONE_HEADING,
        data.level) or L.LEVELING_ZONES)
    panel.switch:SetText(level and string.format(previewing and L.ZONE_BACK or L.ZONE_PREVIEW,
        previewing and level or level + 1) or "")
    panel.switch:SetShown(level ~= nil and level < GetMaxPlayerLevel())

    local shown, appended = {}, false
    if data then
        local includesCurrent = false
        for i = 1, math.min(maxZones, #data.ranked) do
            local zone = data.ranked[i]
            shown[i] = zone
            if zone.map == player.map then includesCurrent = true end
        end
        if not includesCurrent and player.map then
            appended = #shown > 0
            table.insert(shown, data.zones[player.map])
        end
    end
    local selectedZone
    for _, zone in ipairs(shown) do
        if zone.map == selected then selectedZone = zone end
    end
    if not selectedZone then
        selectedZone = data and (data.zones[player.map] or shown[1])
        selected = selectedZone and selectedZone.map
        pinned = false
    end
    for i, row in ipairs(panel.rows) do
        local zone = shown[i]
        row.zone = zone
        row:SetShown(zone ~= nil)
        if zone then
            row.name:SetText((zone.map == player.map and star or "") .. mapName(zone.map))
            row.count:SetText(#zone.todo)
            row.easy:SetText(zone.easy)
            row.selected:SetShown(zone.map == selected)
            if GameTooltip:IsOwned(row) then showRowTip(row) end
        else
            hideTip(row)
        end
    end
    panel.currentDivider:SetShown(appended)
    if appended then panel.currentDivider:SetPoint("TOPLEFT", panel.rows[#shown], "TOPLEFT", 0, 0) end
    local y = 61 + #shown * rowHeight
    panel.scroll:SetShown(pinned and selectedZone ~= nil)
    if pinned and selectedZone then
        panel.scroll:SetPoint("TOPLEFT", 16, -y - 5)
        panel.details:SetText(table.concat(detailLines(selectedZone), "\n"))
        local contentHeight = math.ceil(panel.details:GetStringHeight()) + 5
        panel.content:SetHeight(contentHeight)
        local viewHeight = math.min(145, contentHeight)
        panel.scroll:SetHeight(viewHeight)
        y = y + viewHeight + 12
    end
    if selectedZone then
        updateStatus(selectedZone)
    else
        panel.status:SetText(data and L.ZONE_NO_TASKS or L.ZONE_LOADING)
    end
    panel.divider:SetPoint("TOPLEFT", 12, -y - 3)
    panel.status:SetPoint("TOPLEFT", 15, -y - 10)
    panel:SetHeight(y + panel.status:GetStringHeight() + 21)
end

local function label(parent, font, x, y, w, align)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", x, y)
    text:SetWidth(w)
    text:SetJustifyH(align or "LEFT")
    return text
end

local function createPanel()
    panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(width, 240)
    panel:SetClampedToScreen(true)
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    panel:SetBackdrop(backdrop)
    panel:SetBackdropColor(0.06, 0.055, 0.045, 0.97)
    panel:SetBackdropBorderColor(0.72, 0.67, 0.54)
    panel.heading = label(panel, "GameFontNormal", 15, -16, 185)
    panel.switch = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.switch:SetSize(126, 23)
    panel.switch:SetPoint("TOPRIGHT", -12, -10)
    panel.switch:SetScript("OnClick", function()
        previewing = not previewing
        panel.scroll:SetVerticalScroll(0)
        render()
    end)

    label(panel, "GameFontNormalSmall", 15, -44, 157):SetText(L.ZONE_MAP)
    label(panel, "GameFontNormalSmall", 176, -44, 60, "RIGHT"):SetText(L.ZONE_TODO)
    label(panel, "GameFontNormalSmall", 240, -44, 94, "RIGHT"):SetText(L.ZONE_EASY)
    panel.rows = {}
    for i = 1, maxZones + 1 do
        local row = CreateFrame("Button", nil, panel)
        panel.rows[i] = row
        row:SetSize(width - 20, rowHeight)
        row:SetPoint("TOPLEFT", 10, -59 - (i - 1) * rowHeight)
        row.selected = row:CreateTexture(nil, "BACKGROUND")
        row.selected:SetAllPoints()
        row.selected:SetColorTexture(0.68, 0.49, 0.12, 0.35)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.name = label(row, "GameFontHighlight", 5, -5, 165)
        row.name:SetWordWrap(false)
        row.count = label(row, "GameFontHighlight", 166, -5, 60, "RIGHT")
        row.easy = label(row, "GameFontHighlight", 230, -5, 94, "RIGHT")
        row:SetScript("OnEnter", showRowTip)
        row:SetScript("OnLeave", hideTip)
        row:SetScript("OnClick", function(self)
            pinned = selected ~= self.zone.map or not pinned
            selected = self.zone.map
            hideTip(self)
            panel.scroll:SetVerticalScroll(0)
            render()
        end)
    end
    panel.scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    panel.scroll:SetSize(width - 54, 120)
    panel.content = CreateFrame("Frame", nil, panel.scroll)
    panel.content:SetSize(width - 54, 120)
    panel.details = label(panel.content, "GameFontHighlightSmall", 0, 0, width - 56)
    panel.details:SetSpacing(4)
    panel.scroll:SetScrollChild(panel.content)
    panel.currentDivider = panel:CreateTexture(nil, "ARTWORK")
    panel.currentDivider:SetSize(width - 22, 1)
    panel.currentDivider:SetColorTexture(0.6, 0.54, 0.39, 0.45)
    panel.divider = panel:CreateTexture(nil, "ARTWORK")
    panel.divider:SetSize(width - 24, 1)
    panel.divider:SetColorTexture(0.6, 0.54, 0.39, 0.6)
    panel.status = label(panel, "GameFontHighlightSmall", 15, -200, width - 30)
    panel.status:SetSpacing(3)
end

local function placePanel()
    local x, y = button:GetCenter()
    local side = x < UIParent:GetWidth() / 2
    local vertical = y < UIParent:GetHeight() / 2 and "BOTTOM" or "TOP"
    panel:ClearAllPoints()
    panel:SetPoint(vertical .. (side and "LEFT" or "RIGHT"), button,
        vertical .. (side and "RIGHT" or "LEFT"), side and 5 or -5, 0)
end

local function createButton()
    button = CreateFrame("Button", nil, UIParent)
    button:SetSize(48, 48)
    button:SetFrameStrata("MEDIUM")
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:RegisterForDrag("LeftButton")
    button:RegisterForClicks("LeftButtonUp")
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(38, 38)
    background:SetPoint("CENTER")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\" .. addonName .. "\\Media\\MinimapIcon.png")
    icon:SetSize(32, 32)
    icon:SetPoint("CENTER")
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(77, 77)
    border:SetPoint("TOPLEFT")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button.badge = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    button.badge:SetPoint("BOTTOMRIGHT", -1, 1)
    button.badge:SetText("–")
    local x = type(options.x) == "number" and options.x or 0.15
    local y = type(options.y) == "number" and options.y or 0.27
    button:SetPoint("CENTER", UIParent, "BOTTOMLEFT", UIParent:GetWidth() * x, UIParent:GetHeight() * y)
    button:SetScript("OnEnter", showButtonTip)
    button:SetScript("OnLeave", hideTip)
    button:SetScript("OnDragStart", function(self)
        hideTip(self)
        self:StartMoving()
    end)
    button:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local cx, cy = self:GetCenter()
        options.x, options.y = cx / UIParent:GetWidth(), cy / UIParent:GetHeight()
        if panel and panel:IsShown() then placePanel() end
    end)
    button:SetScript("OnClick", function(self)
        hideTip(self)
        if not panel then createPanel() end
        if panel:IsShown() then
            panel:Hide()
        else
            selected, pinned, previewing = player and player.map, false, false
            wipe(requestedNames)
            wipe(requestedRewards)
            placePanel()
            panel:Show()
            render()
        end
    end)
end

local function refresh()
    refreshTimer = nil
    player = model.ReadPlayer()
    current = player and model.Compare(player, player.level)
    preview = nil
    if not player or player.level >= GetMaxPlayerLevel() then previewing = false end
    render()
end

local function scheduleRefresh()
    if not refreshTimer then refreshTimer = C_Timer.NewTimer(0.15, refresh) end
end

local function refreshText()
    textTimer = nil
    render()
end

events:SetScript("OnEvent", function(_, event, id, success)
    if event == "QUEST_DATA_LOAD_RESULT" then
        if not issecretvalue(id) and not textTimer and (requestedNames[id]
            or (requestedRewards[id] and not issecretvalue(success) and success)) then
            textTimer = C_Timer.NewTimer(0, refreshText)
        end
    elseif event == "PLAYER_XP_UPDATE" then
        if panel and panel:IsShown() then render() end
    else
        if event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN"
            or event == "PLAYER_ENTERING_WORLD" then
            model.InvalidateLog()
        elseif (event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS")
            and player and model.CurrentMap() == player.map then
            return
        end
        scheduleRefresh()
    end
end)

local function applyEnabled()
    if not options.enabled then
        events:UnregisterAllEvents()
        if refreshTimer then refreshTimer:Cancel() end
        if textTimer then textTimer:Cancel() end
        refreshTimer, textTimer, player, current, preview = nil, nil, nil, nil, nil
        model.InvalidateLog()
        wipe(requestedNames)
        wipe(requestedRewards)
        if panel then
            for _, row in ipairs(panel.rows) do hideTip(row) end
            panel:Hide()
        end
        if button then
            hideTip(button)
            button:Hide()
        end
        return
    end
    if not button then createButton() end
    button:Show()
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN",
        "QUEST_ACCEPTED", "QUEST_REMOVED",
        "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "SKILL_LINES_CHANGED", "UPDATE_FACTION",
        "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED", "QUEST_DATA_LOAD_RESULT", "PLAYER_XP_UPDATE" }) do
        events:RegisterEvent(event)
    end
    scheduleRefresh()
end

function module.Initialize(db)
    if type(db.levelingZones) ~= "table" then db.levelingZones = {} end
    options = db.levelingZones
    if type(options.enabled) ~= "boolean" then options.enabled = module.defaultEnabled end
    EventUtil.ContinueOnPlayerLogin(applyEnabled)
end

function module.IsEnabled()
    return options.enabled
end

function module.SetEnabled(enabled)
    options.enabled = enabled
    applyEnabled()
end
