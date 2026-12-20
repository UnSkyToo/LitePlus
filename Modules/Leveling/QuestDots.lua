-- SPDX-License-Identifier: GPL-3.0-or-later
-- Objective checks and placement adapted from Forever Quest Pins. See NOTICES.txt.
local _, ns = ...
local module = { defaultEnabled = true }
ns.QuestDots = module

local events = CreateFrame("Frame")
local db, refreshTimer
local dots = {}

local function readableTable(value)
    return not issecretvalue(value) and type(value) == "table" and canaccesstable(value)
end

local function isIncomplete(line)
    local completed = line.completed
    if issecretvalue(completed) then return false end
    if completed ~= nil then return not completed end

    local current, total = line.numFulfilled, line.numRequired
    if not canaccessallvalues(current, total) then return false end
    if type(current) == "number" and type(total) == "number" then return current < total end

    -- Some objective lines only expose progress as text or turn gray on completion.
    local left, right = line.leftText, line.rightText
    if not canaccessallvalues(left, right) then return false end
    local text = ((left or "") .. " " .. (right or "")):gsub(",", "")
    current, total = text:match("(%d+)%s*/%s*(%d+)")
    if current then return tonumber(current) < tonumber(total) end

    local color = line.leftColor
    if issecretvalue(color) then return false end
    if not color then return true end
    if not readableTable(color) then return false end
    local r, g, b = color.r, color.g, color.b
    if color.GetRGB then r, g, b = color:GetRGB() end
    if not canaccessallvalues(r, g, b) then return false end
    return not (r and g and b and r < 0.6 and g < 0.6 and b < 0.6)
end

local function hasObjective(unit)
    if UnitIsPlayer(unit) then return false end
    -- GetUnit can reject restricted unit tokens even when the plate is visible.
    local ok, data = pcall(C_TooltipInfo.GetUnit, unit)
    if not ok or not readableTable(data) or not readableTable(data.lines) then return false end
    for _, line in ipairs(data.lines) do
        if readableTable(line) and not issecretvalue(line.type)
            and line.type == Enum.TooltipDataLineType.QuestObjective and isIncomplete(line) then
            return true
        end
    end
    return false
end

local function updateDot(unit, plate)
    if issecretvalue(unit) or not unit then return end
    local dot = dots[unit]
    if not plate or plate:IsForbidden() or not hasObjective(unit) then
        if dot then dot:Hide() end
        return
    end
    if not dot then
        dot = CreateFrame("Frame", nil, plate)
        dot:SetSize(16, 16)
        local icon = dot:CreateTexture(nil, "OVERLAY")
        icon:SetAllPoints()
        icon:SetTexture("Interface\\QuestFrame\\UI-Quest-BulletPoint")
        dots[unit] = dot
    end
    local unitFrame = plate.UnitFrame
    local anchor = unitFrame and (unitFrame.healthBar or unitFrame.HealthBar or unitFrame) or plate
    if dot:GetParent() ~= plate or dot.anchor ~= anchor then
        dot:ClearAllPoints()
        dot:SetParent(plate)
        dot:SetPoint("RIGHT", anchor, "LEFT", -2, 0)
        dot:SetFrameLevel(plate:GetFrameLevel() + 5)
        dot.anchor = anchor
    end
    if not dot:IsShown() then dot:Show() end
end

local function refresh()
    refreshTimer = nil
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        if not plate:IsForbidden() then
            updateDot(plate:GetUnit(), plate)
        end
    end
end

events:SetScript("OnEvent", function(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then
        if not issecretvalue(unit) and unit then updateDot(unit, C_NamePlate.GetNamePlateForUnit(unit)) end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        updateDot(unit, nil)
    elseif not refreshTimer then
        refreshTimer = C_Timer.NewTimer(0.1, refresh)
    end
end)

local function applyEnabled()
    events:UnregisterAllEvents()
    if refreshTimer then
        refreshTimer:Cancel()
        refreshTimer = nil
    end
    if not db.questDots then
        for _, dot in pairs(dots) do dot:Hide() end
        return
    end
    for _, event in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_ENTERING_WORLD",
        "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
        "PLAYER_REGEN_ENABLED" }) do
        events:RegisterEvent(event)
    end
    refresh()
end

function module.Initialize(saved)
    db = saved
    if type(db.questDots) ~= "boolean" then db.questDots = module.defaultEnabled end
    EventUtil.ContinueOnPlayerLogin(applyEnabled)
end

function module.IsEnabled()
    return db.questDots
end

function module.SetEnabled(enabled)
    db.questDots = enabled
    applyEnabled()
end
