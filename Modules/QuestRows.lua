-- SPDX-License-Identifier: GPL-3.0-or-later
local _, ns = ...
local questRows = {}
ns.QuestRows = questRows

local function difficultyRGB(level, previewLevel)
    local color
    if level and previewLevel and GetRelativeDifficultyColor then
        color = GetRelativeDifficultyColor(previewLevel, level)
    elseif level and GetQuestDifficultyColor then
        color = GetQuestDifficultyColor(level)
    end
    if type(color) == "table" and canaccesstable(color) then
        local r, g, b = color.r, color.g, color.b
        if canaccessallvalues(r, g, b) and r and g and b then return r, g, b end
    end
    return 1, 0.82, 0
end

function questRows.Create(parent, font)
    local contents = CreateFrame("Frame", nil, parent)
    contents.rows = {}
    contents.rowFont = font
    return contents
end

function questRows.Set(contents, index, level, name, previewLevel)
    local row = contents.rows[index]
    if not row then
        local levelText = contents:CreateFontString(nil, "ARTWORK", contents.rowFont)
        local title = contents:CreateFontString(nil, "ARTWORK", contents.rowFont)
        levelText:SetJustifyH("RIGHT")
        title:SetJustifyH("LEFT")
        levelText:SetPoint("TOPRIGHT", title, "TOPLEFT")
        row = { level = levelText, title = title }
        contents.rows[index] = row
    end
    local r, g, b = difficultyRGB(level, previewLevel)
    row.label = level and string.format("[%d]", level) or ""
    row.r, row.g, row.b = r, g, b
    row.level:SetText(row.label)
    row.level:SetTextColor(r, g, b)
    row.title:SetTextColor(r, g, b)
    row.name = name
end

function questRows.Layout(contents, count, spacing, maxWidth)
    if not canaccessallvalues(spacing, maxWidth) then return end
    spacing = spacing or 2
    local levelWidth = 0
    for i = 1, count do
        local measured = contents.rows[i].level:GetStringWidth()
        if issecretvalue(measured) then return end
        levelWidth = math.max(levelWidth, measured)
    end
    local gap = levelWidth > 0 and " " or ""
    local width, height = 0, 0
    for i, row in ipairs(contents.rows) do
        row.level:SetShown(i <= count)
        row.title:SetShown(i <= count)
        if i <= count then
            if i > 1 then height = height + spacing end
            row.title:SetPoint("TOPLEFT", contents, "TOPLEFT", levelWidth, -height)
            row.title:SetText(gap .. row.name)
            local titleWidth
            if maxWidth then
                local available = math.max(1, maxWidth - levelWidth)
                local unbounded = row.title:GetUnboundedStringWidth()
                if issecretvalue(unbounded) then return end
                titleWidth = math.min(available, math.ceil(unbounded) + 1)
                row.title:SetWidth(titleWidth)
            else
                titleWidth = row.title:GetStringWidth()
            end
            local levelHeight, titleHeight = row.level:GetStringHeight(), row.title:GetStringHeight()
            if not canaccessallvalues(titleWidth, levelHeight, titleHeight) then return end
            width = math.max(width, levelWidth + titleWidth)
            height = height + math.max(levelHeight, titleHeight)
        end
    end
    height = math.max(1, math.ceil(height))
    contents:SetSize(math.max(1, math.ceil(width)), height)
    return height
end

function questRows.AddToTooltip(contents, count, maxWidth)
    -- A reused tooltip can have secret anchors even when all quest text is public.
    -- GameTooltip_InsertFrame also does arithmetic on the frame's dimensions.
    if questRows.Layout(contents, count, GameTooltip:GetCustomLineSpacing(), maxWidth)
        and canaccessallvalues(GameTooltip:GetWidth(), GameTooltip:GetMinimumWidth(), contents:GetSize()) then
        GameTooltip_InsertFrame(GameTooltip, contents)
        return
    end
    contents:Hide()
    for i = 1, count do
        local row = contents.rows[i]
        local text = row.label ~= "" and row.label .. " " .. row.name or row.name
        GameTooltip:AddLine(text, row.r, row.g, row.b, true)
    end
end
