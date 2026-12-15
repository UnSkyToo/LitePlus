local addonName, ns = ...
local L, model, quests = ns.L, ns.LevelingZones, ns.QuestDB
local questRows = ns.QuestRows
local module = { defaultEnabled = true }
ns.LevelingWindow = module

local events = CreateFrame("Frame")
local options, button, panel, player, current, preview
local rowTooltip, tipContents
local selected, pinned, previewing, refreshTimer, textTimer, progressTicker
local played = {}
local requestedNames = {}
local requestedRewards = {}
local width, rowHeight, maxZones = 350, 25, 4
local minBadgeDiameter = 16
-- Button center as a fraction of UIParent, measured from the bottom left.
local defaultButtonX, defaultButtonY = 0.02, 0.40
local favorableColor = CreateColor(0.62, 0.90, 0.58, 1)
local xpColor = CreateColor(0.55, 0.83, 1, 1)
local circleMaskTexture = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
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

local function valueText(value, color, format)
    if value == 0 then color = LIGHTGRAY_FONT_COLOR end
    return color:WrapTextInColorCode(format and string.format(format, value) or tostring(value))
end

local function questDescription(id, ready)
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
    local statusColor = ready and q.endMap and favorableColor or LIGHTGRAY_FONT_COLOR
    return title .. "  " .. statusColor:WrapTextInColorCode(status)
end

local function layoutDetails(contents, zone, count, spacing)
    model.SortDetails(zone)
    local previewLevel = previewing and player.level + 1
    for i = 1, count do
        local ready = i > #zone.todo
        local id = zone.todo[i] or zone.ready[i - #zone.todo]
        questRows.Set(contents, i, quests[id].lv, questDescription(id, ready), previewLevel)
    end
    if count == 0 then
        questRows.Set(contents, 1, nil, HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(L.ZONE_NO_TASKS))
        count = 1
    end
    questRows.Layout(contents, count, spacing, width - 56)
end

local function hideTip(owner)
    if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    if rowTooltip and rowTooltip:IsOwned(owner) then rowTooltip:Hide() end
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
            local comparison = string.format(L.ZONE_COMPARE,
                valueText(#zone.todo, NORMAL_FONT_COLOR), valueText(zone.easy, favorableColor))
            GameTooltip:AddDoubleLine(mapName(zone.map), comparison, 1, 1, 1, 1, 1, 1)
        end
    end
    GameTooltip:AddLine(L.ZONE_BUTTON_HINT, 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

local function showRowTip(row)
    if not row.zone then return end
    if not rowTooltip then
        rowTooltip = CreateFrame("GameTooltip", "LitePlusLevelingZoneTooltip", UIParent, "SharedTooltipTemplate")
        tipContents = questRows.Create(rowTooltip, "GameTooltipText")
    end
    rowTooltip:SetOwner(row, panel:GetCenter() < UIParent:GetWidth() / 2 and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
    rowTooltip:ClearLines()
    rowTooltip:SetMinimumWidth(0)
    rowTooltip:SetText(mapName(row.zone.map))
    local total = #row.zone.todo + #row.zone.ready
    layoutDetails(tipContents, row.zone, math.min(total, 5), rowTooltip:GetCustomLineSpacing() or 2)
    GameTooltip_InsertFrame(rowTooltip, tipContents)
    if total > 5 then rowTooltip:AddLine(L.ZONE_CLICK_ALL) end
    rowTooltip:Show()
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
    local work = string.format(L.ZONE_WORK_XP, valueText(zone.xp, xpColor))
    if zone.xpKnown == 0 and #zone.todo > 0 then
        work = LIGHTGRAY_FONT_COLOR:WrapTextInColorCode(L.ZONE_WORK_XP_UNKNOWN)
    elseif hasBar then
        work = work .. string.format(L.ZONE_PERCENT, valueText(100 * zone.xp / maxXP, xpColor, "%.1f%%"))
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
    local ready = string.format(L.ZONE_TURNINS, valueText(count, NORMAL_FONT_COLOR), valueText(readyXP, xpColor))
    if known == 0 and count > 0 then
        ready = LIGHTGRAY_FONT_COLOR:WrapTextInColorCode(string.format(L.ZONE_TURNINS_UNKNOWN, count))
    elseif known < count then
        ready = ready .. LIGHTGRAY_FONT_COLOR:WrapTextInColorCode(string.format(L.ZONE_MISSING_TURNIN_XP, count - known))
    end
    table.insert(lines, ready)
    if hasBar and not previewing and readyXP >= maxXP - xp then
        table.insert(lines, favorableColor:WrapTextInColorCode(L.ZONE_ENOUGH_XP))
    end
    panel.status:SetText(table.concat(lines, "\n"))
end

local function duration(minutes)
    if minutes < 60 then return string.format(L.ZONE_MINUTES, minutes) end
    return string.format(L.ZONE_HOURS_MINUTES, math.floor(minutes / 60), minutes % 60)
end

local function levelPace(level, elapsed)
    if level >= GetMaxPlayerLevel() then return L.ZONE_MAX_LEVEL, "" end
    local xp, maxXP = UnitXP("player"), UnitXPMax("player")
    if not canaccessallvalues(xp, maxXP) or not xp or not maxXP or xp < 0 or xp >= maxXP then
        return "", ""
    end
    if elapsed < 5 * 60 then return L.ZONE_ESTIMATING, L.ZONE_RATE_PENDING end
    local perHour = math.floor(xp * 3600 / elapsed + 0.5)
    local rate = string.format(L.ZONE_XP_RATE, BreakUpLargeNumbers(perHour))
    if xp == 0 then return L.ZONE_ESTIMATING, rate end
    local minutes = math.ceil((maxXP - xp) * elapsed / (xp * 60))
    return string.format(L.ZONE_TIME_LEFT, favorableColor:WrapTextInColorCode(duration(minutes))), rate
end

local function positionProgressRow(left, right, y)
    left:SetPoint("TOPLEFT", 15, -y)
    if left:GetUnboundedStringWidth() + right:GetUnboundedStringWidth() + 6 > width - 30 then
        y = y + left:GetStringHeight() + 3
    end
    right:SetPoint("TOPLEFT", 15, -y)
    return y + math.max(left:GetStringHeight(), right:GetStringHeight())
end

local function updateProgress()
    if not panel or not panel:IsShown() then return end
    local now = GetTime()
    local level = UnitLevel("player")
    local levelTime, remaining, rate, total = L.ZONE_TIME_PENDING, "", "", ""
    if played.totalStart then
        total = string.format(L.ZONE_TOTAL_TIME, duration(math.floor((now - played.totalStart) / 60)))
    end
    if played.levelStart and not issecretvalue(level) and level == played.level then
        local elapsed = math.max(0, math.floor(now - played.levelStart))
        local spent = duration(math.floor(elapsed / 60))
        levelTime = string.format(L.ZONE_LEVEL_TIME, level, xpColor:WrapTextInColorCode(spent))
        remaining, rate = levelPace(level, elapsed)
    end
    panel.levelTime:SetText(levelTime)
    panel.remaining:SetText(remaining)
    panel.rate:SetText(rate)
    panel.totalTime:SetText(total)
    local _, _, _, _, offsetY = panel.status:GetPoint(1)
    local y = -offsetY + panel.status:GetStringHeight() + 7
    panel.progressDivider:SetPoint("TOPLEFT", 12, -y)
    y = positionProgressRow(panel.levelTime, panel.remaining, y + 7)
    y = positionProgressRow(panel.rate, panel.totalTime, y + 3)
    panel:SetHeight(y + 11)
end

local function render()
    if not button then return end
    local here = current and current.zones[player.map]
    button.badge:SetText(here and #here.todo or "–")
    local diameter = math.max(minBadgeDiameter, math.ceil(button.badge:GetStringWidth()) + 6,
        math.ceil(button.badge:GetStringHeight()))
    button.badge:GetParent():SetSize(diameter, diameter)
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
            row.count:SetText(valueText(#zone.todo, NORMAL_FONT_COLOR))
            row.easy:SetText(valueText(zone.easy, favorableColor))
            row.selected:SetShown(zone.map == selected)
            if rowTooltip and rowTooltip:IsOwned(row) then showRowTip(row) end
        else
            hideTip(row)
        end
    end
    panel.currentDivider:SetShown(appended)
    if appended then panel.currentDivider:SetPoint("TOPLEFT", panel.rows[#shown], "TOPLEFT", 0, 0) end
    local y = panel.rowsTop + 2 + #shown * rowHeight
    panel.scroll:SetShown(pinned and selectedZone ~= nil)
    if pinned and selectedZone then
        panel.scroll:SetPoint("TOPLEFT", 16, -y - 5)
        layoutDetails(panel.content, selectedZone, #selectedZone.todo + #selectedZone.ready, 4)
        local contentHeight = panel.content:GetHeight() + 5
        panel.content:SetHeight(contentHeight)
        local viewHeight = math.min(145, contentHeight)
        panel.scroll:SetHeight(viewHeight)
        y = y + viewHeight + 12
    end
    panel.divider:SetPoint("TOPLEFT", 12, -y - 3)
    panel.status:SetPoint("TOPLEFT", 15, -y - 10)
    if selectedZone then
        updateStatus(selectedZone)
    else
        panel.status:SetText(data and L.ZONE_NO_TASKS or L.ZONE_LOADING)
    end
    updateProgress()
end

local function label(parent, font, x, y, w, align)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", x, y)
    text:SetWidth(w)
    text:SetJustifyH(align or "LEFT")
    return text
end

local function updateWindowStrata()
    local mapOpen = WorldMapFrame and WorldMapFrame:IsVisible()
    -- The maximized world map has a LOW blackout frame; the minimap is also LOW.
    button:SetFrameStrata(mapOpen and "BACKGROUND" or "MEDIUM")
    if panel then panel:SetFrameStrata(mapOpen and "BACKGROUND" or "DIALOG") end
end

local function createPanel()
    panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(width, 240)
    panel:SetClampedToScreen(true)
    updateWindowStrata()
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

    local headerTop, columnGap = 44, 12
    local function numericHeader(title, right)
        local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header:SetPoint("TOPRIGHT", panel, "TOPLEFT", right, -headerTop)
        header:SetWordWrap(false)
        header:SetText(title)
        local columnWidth = math.max(40, math.ceil(header:GetStringWidth()))
        return right - columnWidth, header:GetStringHeight()
    end
    local easyRight = width - 16
    local easyLeft, easyHeight = numericHeader(L.ZONE_EASY, easyRight)
    local countRight = easyLeft - columnGap
    local countLeft, countHeight = numericHeader(L.ZONE_TODO, countRight)
    local nameWidth = countLeft - columnGap - 15
    local nameHeader = label(panel, "GameFontNormalSmall", 15, -headerTop, nameWidth)
    nameHeader:SetWordWrap(false)
    nameHeader:SetText(L.ZONE_MAP)
    panel.rowsTop = headerTop + math.ceil(math.max(easyHeight, countHeight, nameHeader:GetStringHeight())) + 4
    panel.rows = {}
    for i = 1, maxZones + 1 do
        local row = CreateFrame("Button", nil, panel)
        panel.rows[i] = row
        row:SetSize(width - 20, rowHeight)
        row:SetPoint("TOPLEFT", 10, -panel.rowsTop - (i - 1) * rowHeight)
        row.selected = row:CreateTexture(nil, "BACKGROUND")
        row.selected:SetAllPoints()
        row.selected:SetColorTexture(0.68, 0.49, 0.12, 0.35)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.name = label(row, "GameFontHighlight", 5, -5, nameWidth)
        row.name:SetWordWrap(false)
        row.count = label(row, "GameFontHighlight", countLeft - 10, -5, countRight - countLeft, "RIGHT")
        row.easy = label(row, "GameFontHighlight", easyLeft - 10, -5, easyRight - easyLeft, "RIGHT")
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
    panel.content = questRows.Create(panel.scroll, "GameFontHighlightSmall")
    panel.content:SetSize(width - 54, 120)
    panel.scroll:SetScrollChild(panel.content)
    panel.currentDivider = panel:CreateTexture(nil, "ARTWORK")
    panel.currentDivider:SetSize(width - 22, 1)
    panel.currentDivider:SetColorTexture(0.6, 0.54, 0.39, 0.45)
    panel.divider = panel:CreateTexture(nil, "ARTWORK")
    panel.divider:SetSize(width - 24, 1)
    panel.divider:SetColorTexture(0.6, 0.54, 0.39, 0.6)
    panel.status = label(panel, "GameFontHighlightSmall", 15, -200, width - 30)
    panel.status:SetSpacing(3)
    panel.progressDivider = panel:CreateTexture(nil, "ARTWORK")
    panel.progressDivider:SetSize(width - 24, 1)
    panel.progressDivider:SetColorTexture(0.6, 0.54, 0.39, 0.6)
    panel.levelTime = label(panel, "GameFontHighlightSmall", 15, 0, width - 30)
    panel.remaining = label(panel, "GameFontHighlightSmall", 15, 0, width - 30, "RIGHT")
    panel.rate = label(panel, "GameFontHighlightSmall", 15, 0, width - 30)
    panel.totalTime = label(panel, "GameFontHighlightSmall", 15, 0, width - 30, "RIGHT")
    panel:SetScript("OnShow", function()
        -- The default chat frame prints every reply, including requests from addons.
        if not played.totalStart and not played.requested then
            played.requested = true
            RequestTimePlayed()
        end
        progressTicker = C_Timer.NewTicker(10, updateProgress)
    end)
    panel:SetScript("OnHide", function()
        if progressTicker then
            progressTicker:Cancel()
            progressTicker = nil
        end
    end)
end

local function placePanel()
    local x, y = button:GetCenter()
    local side = x < UIParent:GetWidth() / 2
    local vertical = y < UIParent:GetHeight() / 2 and "BOTTOM" or "TOP"
    panel:ClearAllPoints()
    panel:SetPoint(vertical .. (side and "LEFT" or "RIGHT"), button,
        vertical .. (side and "RIGHT" or "LEFT"), side and 5 or -5, 0)
end

local function placeButton()
    local x = type(options.x) == "number" and options.x or defaultButtonX
    local y = type(options.y) == "number" and options.y or defaultButtonY
    button:ClearAllPoints()
    button:SetPoint("CENTER", UIParent, "BOTTOMLEFT", UIParent:GetWidth() * x, UIParent:GetHeight() * y)
    if panel and panel:IsShown() then placePanel() end
end

local function createButton()
    button = CreateFrame("Button", nil, UIParent)
    button:SetSize(48, 48)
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
    local mask = button:CreateMaskTexture()
    mask:SetTexture(circleMaskTexture, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    background:AddMaskTexture(mask)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(77, 77)
    border:SetPoint("TOPLEFT")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:GetHighlightTexture():AddMaskTexture(mask)

    local badgeFrame = CreateFrame("Frame", nil, button)
    badgeFrame:SetSize(minBadgeDiameter, minBadgeDiameter)
    badgeFrame:SetPoint("TOPRIGHT")
    badgeFrame:EnableMouse(false)
    local badgeFill = badgeFrame:CreateTexture(nil, "BACKGROUND")
    badgeFill:SetAllPoints(badgeFrame)
    badgeFill:SetTexture("Interface\\Buttons\\WHITE8X8")
    badgeFill:SetVertexColor(0.65, 0.12, 0.12)
    local badgeMask = badgeFrame:CreateMaskTexture()
    badgeMask:SetTexture(circleMaskTexture, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    badgeMask:SetAllPoints(badgeFill)
    badgeFill:AddMaskTexture(badgeMask)
    button.badge = badgeFrame:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    -- NumberFontNormal's visible digits sit below the center of its line box.
    button.badge:SetPoint("CENTER", badgeFrame, "CENTER", 0, 1)
    button.badge:SetTextColor(1, 1, 1)
    button.badge:SetText("–")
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
        placeButton()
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

events:SetScript("OnEvent", function(_, event, ...)
    if event == "TIME_PLAYED_MSG" then
        local total, thisLevel = ...
        local level = UnitLevel("player")
        if not canaccessallvalues(total, thisLevel, level) or type(total) ~= "number"
            or type(thisLevel) ~= "number" or thisLevel < 0 or total < thisLevel or not level or level < 1 then
            return
        end
        -- Subtract server durations once so time also advances while the panel is closed.
        local now = GetTime()
        played.totalStart, played.levelStart, played.level = now - total, now - thisLevel, level
        updateProgress()
    elseif event == "QUEST_DATA_LOAD_RESULT" then
        local id, success = ...
        if not issecretvalue(id) and not textTimer and (requestedNames[id]
            or (requestedRewards[id] and not issecretvalue(success) and success)) then
            textTimer = C_Timer.NewTimer(0, refreshText)
        end
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        placeButton()
    elseif event == "PLAYER_XP_UPDATE" then
        if panel and panel:IsShown() then
            local data = previewing and preview or current
            local zone = data and data.zones[selected]
            if zone then updateStatus(zone) end
            updateProgress()
        end
    else
        if event == "PLAYER_LEVEL_UP" then
            local level = ...
            if not issecretvalue(level) and level then played.levelStart, played.level = GetTime(), level end
        elseif event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN"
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
        EventRegistry:UnregisterCallback("WorldMapOnShow", module)
        EventRegistry:UnregisterCallback("WorldMapOnHide", module)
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
    EventRegistry:RegisterCallback("WorldMapOnShow", updateWindowStrata, module)
    EventRegistry:RegisterCallback("WorldMapOnHide", updateWindowStrata, module)
    updateWindowStrata()
    button:Show()
    placeButton()
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "TIME_PLAYED_MSG", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN",
        "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED",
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
