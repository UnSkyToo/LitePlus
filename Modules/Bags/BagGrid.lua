local _, ns = ...
local L, layout = ns.L, ns.BackpackLayout
local GRID_WIDTH, BUTTON_SIZE = layout.gridWidth, layout.buttonSize
local KEY_FAMILY = 256
local grid = {}
ns.BagGrid = grid

-- One ticker per view. A later slot gets all eight attempts even if an
-- earlier one is about to time out. Ordinary updates never reset its budget.
function grid.CreateReadRetries(read)
    local pending, timer = {}

    local function clear()
        if timer then timer:Cancel(); timer = nil end
        wipe(pending)
    end

    local function tick()
        local current = timer
        -- A queued layout check can defer the whole batch until the next tick.
        if read(pending) == false or timer ~= current then return end
        for key, remaining in pairs(pending) do
            pending[key] = remaining > 1 and remaining - 1 or nil
        end
        if not next(pending) then clear() end
    end

    local function set(key, missing)
        if missing then
            pending[key] = pending[key] or 8
            if not timer then timer = C_Timer.NewTicker(0.5, tick) end
        elseif pending[key] then
            pending[key] = nil
            if not next(pending) then clear() end
        end
    end

    return set, clear
end

function grid.SlotStatus(location)
    local exists = C_Item.DoesItemExist(location)
    if issecretvalue(exists) or exists == nil then return end
    if not exists then return false, true end
    local ready = C_Item.IsItemDataCached(location)
    if not issecretvalue(ready) then return true, ready end
end

function grid.CanChange(frame, aspect)
    if InCombatLockdown() then return end
    local restricted = frame:HasAccessConstraints()
    if issecretvalue(restricted) or restricted then return end
    local forbidden = frame:HasAnyForbiddenAspects(aspect)
    return not issecretvalue(forbidden) and not forbidden
end

-- Change only the native display events that were registered at takeover.
function grid.SetNativeEvents(frame, names, paused, enabled)
    if not grid.CanChange(frame, Enum.ForbiddenAspect.EventRegistrations) then return end
    for _, event in ipairs(names) do
        if enabled then
            if paused[event] then
                frame:RegisterEvent(event)
                paused[event] = nil
            end
        else
            local registered = frame:IsEventRegistered(event)
            if not issecretvalue(registered) and registered then
                frame:UnregisterEvent(event)
                paused[event] = true
            end
        end
    end
end

local function dropPriority(bag, kind, itemFamily, isReagent)
    if kind == "keyring" then return itemFamily == KEY_FAMILY and 4 end
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    if not canaccessallvalues(free, family) or not free or free <= 0 then return end
    if kind == "reagentBag" then return isReagent and 2 end
    if family and family ~= 0 then return itemFamily and bit.band(itemFamily, family) ~= 0 and 3 end
    if kind == 0 then return 1 end
end

local function firstEmptyButton(window, bag)
    local slots = C_Container.GetContainerFreeSlots(bag)
    if issecretvalue(slots) or not slots or not canaccesstable(slots) then return end
    local first, count = nil, window.snapshot[bag].count
    for _, slot in ipairs(slots) do
        if not issecretvalue(slot) and slot >= 1 and slot <= count and (not first or slot < first) then
            first = slot
            if first == 1 then break end
        end
    end
    if not first then return end
    -- A background drop must never swap with an occupied slot.
    local occupied = C_Container.HasContainerItem(bag, first)
    if not issecretvalue(occupied) and occupied == false then return window.buttons[bag][first] end
end

function grid.FindDropTarget(window, button)
    if InCombatLockdown() or (button and button ~= "LeftButton") then return end
    local kind, id = GetCursorInfo()
    if not canaccessallvalues(kind, id) or kind ~= "item" or type(id) ~= "number" or id <= 0 then return end
    local family = C_Item.GetItemFamily(id)
    local class, _, _, _, _, reagent = select(12, C_Item.GetItemInfo(id))
    if not canaccessallvalues(class, family, reagent) or not class or not family or reagent == nil then return end
    -- A container's family describes its contents. The container itself needs a regular slot.
    if class == Enum.ItemClass.Container or class == Enum.ItemClass.Quiver then
        family, reagent = 0, false
    end

    -- Choose at drop time, including folded sections. Keep the native slot's drag handling.
    local target, best = nil, 0
    for _, bag in ipairs(window.bags) do
        local info = window.snapshot[bag]
        local priority = info.count > 0 and dropPriority(bag, info.kind, family, reagent)
        if priority and priority > best then
            local empty = firstEmptyButton(window, bag)
            if empty then target, best = empty, priority end
        end
    end
    return target
end

function grid.Highlight(window, bagID, sectionKey)
    if not (bagID or sectionKey or window.highlightedBag or window.highlightedSection) then return end
    window.highlightedBag, window.highlightedSection = bagID, sectionKey
    for _, bag in ipairs(window.bags) do
        local match = bag == bagID or window.snapshot[bag].kind == sectionKey
        for _, button in ipairs(window.buttons[bag]) do
            button.BagIndicator:SetShown(match)
        end
    end
end

local function updateButtonTooltip(button)
    GameTooltip:SetText(button.tooltipText)
    if button.sectionKey then
        local hint = InCombatLockdown() and L.BAG_SECTION_COMBAT
            or button.Collapsed:IsShown() and L.BAG_SECTION_EXPAND or L.BAG_SECTION_COLLAPSE
        GameTooltip:AddLine(hint, 1, 1, 1, true)
    end
    GameTooltip:Show()
end

function grid.EnableSections(window, enabled)
    for _, section in pairs(window.Sections) do
        if section.button then section.button:SetEnabled(enabled) end
    end
    local hovered = window.Sections[window.highlightedSection]
    if hovered and GameTooltip:IsOwned(hovered.button) then updateButtonTooltip(hovered.button) end
end

-- The pool can include folded sections and extra slots from an older, larger bag.
function grid.GetLayoutSlots(window, bag)
    local info = window.snapshot[bag]
    if info and info.count > 0 and window.Sections[info.kind].frame:IsShown() then
        return window.buttons[bag], info.count
    end
end

function grid.UpdateBags(window, changed, updateSlot)
    for bag in pairs(changed) do
        local slots, count = grid.GetLayoutSlots(window, bag)
        if slots then
            for slot = 1, count do updateSlot(slots[slot]) end
        end
    end
end

local function hideTooltip(button)
    local window = button:GetParent()
    if button.sectionKey and window.highlightedSection == button.sectionKey then grid.Highlight(window) end
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

local function showButtonTooltip(button)
    if button.sectionKey then grid.Highlight(button:GetParent(), nil, button.sectionKey) end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    updateButtonTooltip(button)
end

function grid.IconButton(window, title, atlas, texture)
    local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    button:SetSize(32, 22)
    if window.CloseButton then button:SetFrameLevel(window.CloseButton:GetFrameLevel()) end
    button.tooltipText = title
    button.Icon = button:CreateTexture(nil, "ARTWORK")
    button.Icon:SetSize(17, 17)
    button.Icon:SetPoint("CENTER")
    if atlas then button.Icon:SetAtlas(atlas) else button.Icon:SetTexture(texture) end
    button:SetScript("OnEnter", showButtonTooltip)
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnHide", hideTooltip)
    return button
end

local function getSection(window, group)
    local key = group.key
    local section = window.Sections[key]
    if section then
        if key == 1 then section.button.Icon:SetTexture(group.icon or QUESTION_MARK_ICON) end
        return section
    end
    section = { frame = CreateFrame("Frame", nil, window.Content) }
    section.frame:Hide()
    window.Sections[key] = section
    if key ~= 0 then
        local appearance = group.appearance
        section.divider = window.Content:CreateTexture(nil, "BACKGROUND")
        section.divider:SetAtlas("battlefieldminimap-border-top")
        section.divider:SetSize(GRID_WIDTH, 15)
        section.divider:Hide()
        section.button = grid.IconButton(window, appearance.name, appearance.atlas, group.icon or QUESTION_MARK_ICON)
        section.button.sectionKey = key
        section.button:SetMotionScriptsWhileDisabled(true)
        section.button.Icon:SetSize(appearance.size or 17, appearance.size or 17)
        if appearance.color then section.button.Icon:SetVertexColor(unpack(appearance.color)) end
        local collapsed = section.button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        section.button.Collapsed = collapsed
        collapsed:SetPoint("CENTER", section.button, "RIGHT", -4, 0)
        collapsed:SetText("+")
        section.button:SetScript("OnClick", function()
            if InCombatLockdown() then return end
            window.toggleSection(key)
        end)
    end
    return section
end

function grid.GetOptions(saved, key, defaultEnabled)
    if type(saved[key]) ~= "table" then saved[key] = {} end
    local options = saved[key]
    if type(options.enabled) ~= "boolean" then options.enabled = defaultEnabled end
    if type(options.collapsed) ~= "table" then options.collapsed = {} end
    for section, value in pairs(options.collapsed) do
        if type(value) ~= "boolean" then options.collapsed[section] = nil end
    end
    return options
end

-- Both windows save their offsets from their own bottom corner.
local function applyPosition(window)
    if InCombatLockdown() then return end
    local position = window.options.position
    local x, y = window.corner == "BOTTOMLEFT" and 30 or -30, 85
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number" then
        x, y = position.x, position.y
    end
    window:ClearAllPoints()
    window:SetPoint(window.corner, UIParent, window.corner, x, y)
end

function grid.StopMoving(window)
    if not window or not window.dragging then return end
    window:StopMovingOrSizing()
    window:SetUserPlaced(false)
    window.dragging = false
    if InCombatLockdown() then return end
    local edge = window.corner == "BOTTOMLEFT" and window.GetLeft or window.GetRight
    local x, y, originX, originY = edge(window), window:GetBottom(), edge(UIParent), UIParent:GetBottom()
    if canaccessallvalues(x, y, originX, originY) and x and y and originX and originY then
        window.options.position = { x = x - originX, y = y - originY }
        applyPosition(window)
    end
end

function grid.UpdateTitle(window)
    local name = ns.GetPlayerName()
    if name then window:SetTitle(window.titleFormat:format(name)) end
end

function grid.UpdateMoney(window)
    local money = GetMoney()
    if not issecretvalue(money) and type(money) == "number" then
        window.Money:SetText(MoneyFormatterUtil.FormatMoney(money, MoneyFormatterPresets.CompactWithZero))
    end
end

function grid.CreateWindow(name, options, corner, titleFormat, fallback, sortLabel)
    local window = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate")
    window.options, window.corner, window.titleFormat = options, corner, titleFormat
    window:Hide()
    ButtonFrameTemplate_HidePortrait(window)
    ButtonFrameTemplate_HideButtonBar(window)
    window.Inset:Hide()
    window.Bg:SetPoint("TOPLEFT", 6, -21)
    window:SetFrameStrata("MEDIUM")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)

    local title = window.TitleContainer.TitleText
    title:ClearAllPoints()
    title:SetAllPoints(window.TitleContainer)
    title:SetJustifyH("CENTER")
    title:SetJustifyV("MIDDLE")
    window:SetTitle(fallback)
    grid.UpdateTitle(window)
    applyPosition(window)
    table.insert(UISpecialFrames, name)

    local handle = CreateFrame("Frame", nil, window)
    handle:SetPoint("TOPLEFT", 8, -2)
    handle:SetPoint("TOPRIGHT", -32, -2)
    handle:SetHeight(23)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        if not InCombatLockdown() then window.dragging = true; window:StartMoving() end
    end)
    handle:SetScript("OnDragStop", function() grid.StopMoving(window) end)

    window.SortButton = grid.IconButton(window, sortLabel, "crosshair_broom_64")
    window.SortButton:SetPoint("TOPRIGHT", window, "TOPRIGHT", -13, -28)
    window.Money = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    window.Money:SetPoint("BOTTOMRIGHT", -10, 10)
    local moneyButton = CreateFrame("Button", nil, window)
    moneyButton:SetAllPoints(window.Money)
    moneyButton:SetScript("OnEnter", function(self) ns.Inventory.ShowGoldTooltip(self, self) end)
    moneyButton:SetScript("OnLeave", function(self) ns.Inventory.HideGoldTooltip(self) end)
    moneyButton:SetScript("OnHide", function(self) ns.Inventory.HideGoldTooltip(self) end)
    return window
end

function grid.AnchorSearch(window)
    window.Search:ClearAllPoints()
    window.Search:SetPoint("TOPLEFT", 24, -28)
    window.Search:SetPoint("RIGHT", window.SortButton, "LEFT", -3, 0)
    window.Search:SetHeight(22)
end

function grid.Setup(window, visible, firstIconX, createSlot, dropOnBackground, toggleSection)
    window.EnumerateValidItems = function() return pairs(visible) end
    window.firstIconX, window.createSlot, window.toggleSection = firstIconX, createSlot, toggleSection
    window.buttons, window.layoutButtons = {}, {}
    window.Sections = {}
    window.ScrollBox = CreateFrame("Frame", nil, window, "WowScrollBox")
    window.ScrollBar = CreateFrame("EventFrame", nil, window, "MinimalScrollBar")
    window.ScrollChild = CreateFrame("Frame", nil, window.ScrollBox)
    window.ScrollChild.scrollable = true
    window.Content = CreateFrame("Button", nil, window.ScrollChild)
    window.Content:SetPoint("TOPLEFT", 2, -2)
    window.Content:SetScript("OnReceiveDrag", dropOnBackground)
    window.Content:SetScript("OnClick", dropOnBackground)
    ScrollUtil.InitScrollBoxWithScrollBar(window.ScrollBox, window.ScrollBar, CreateScrollBoxLinearView())
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(window.ScrollBox, window.ScrollBar)
    window.ScrollChild:SetScript("OnSizeChanged", nil)
    window.ScrollBox:SetScript("OnSizeChanged", nil)
    window.ScrollBox:SetPanExtent(100)
    window.ScrollBox:SetPoint("TOPLEFT", 15, -51.5)
    window.ScrollBar:SetPoint("TOPLEFT", window.ScrollBox, "TOPRIGHT", 11.5, -2)
    window.ScrollBar:SetPoint("BOTTOMLEFT", window.ScrollBox, "BOTTOMRIGHT", 11.5, 2)
end

function grid.Arrange(window, bags, state, padding)
    window.bags, window.snapshot = bags, state
    local groups, byKind, height = layout.Arrange(state, window.options.collapsed, bags)
    local buttons, layoutButtons = window.buttons, window.layoutButtons
    wipe(layoutButtons)
    for key, section in pairs(window.Sections) do
        section.frame:Hide()
        if section.button and not byKind[key] then section.button:Hide() end
        if section.divider then section.divider:Hide() end
    end
    for _, group in pairs(buttons) do
        for _, button in ipairs(group) do button:Hide() end
    end
    for _, bag in ipairs(bags) do
        local group = buttons[bag]
        if not group then
            local parent = CreateFrame("Frame", nil, window.Content)
            parent:SetAllPoints()
            parent:SetID(bag)
            group = { parent = parent }
            buttons[bag] = group
        end
        -- Each native item button stays bound to one real bag/slot, including after regrouping.
        for slot = #group + 1, state[bag].count do
            local button = window.createSlot(group.parent, bag, slot)
            button:Hide()
            button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
            group[slot] = button
        end
    end

    for _, group in ipairs(groups) do
        local section = getSection(window, group)
        if section.button then
            section.button:ClearAllPoints()
            section.button:SetPoint("BOTTOMLEFT", group.buttonX + window.firstIconX, 6)
            section.button.Collapsed:SetShown(group.y == nil)
            section.button:Show()
        end
        if group.y then
            section.frame:ClearAllPoints()
            section.frame:SetPoint("TOPLEFT", window.Content, "TOPLEFT", 0, -group.y)
            section.frame:SetSize(GRID_WIDTH, group.height)
            section.frame:Show()
            if section.divider then
                section.divider:ClearAllPoints()
                section.divider:SetPoint("TOPLEFT", section.frame, "TOPLEFT", 0, 15)
                section.divider:Show()
            end
            local index = 0
            for _, bag in ipairs(group.bags) do
                for slot = 1, state[bag].count do
                    local button = buttons[bag][slot]
                    button:ClearAllPoints()
                    button:SetPoint("TOPLEFT", section.frame, "TOPLEFT", layout.SlotOffset(index))
                    layoutButtons[#layoutButtons + 1] = button
                    index = index + 1
                end
            end
        end
    end

    local screenHeight = UIParent:GetHeight()
    local maxHeight = math.max(1, screenHeight - padding)
    local overflow = height + 4 > maxHeight
    window.Content:SetSize(GRID_WIDTH, height)
    window.ScrollChild:SetSize(GRID_WIDTH + 4, height + 4)
    window.ScrollBox:SetSize(GRID_WIDTH + 4, math.min(height + 5, maxHeight))
    window:SetSize(GRID_WIDTH + 30 + (overflow and 16.5 or 0), math.min(height + padding, screenHeight))
    applyPosition(window)
    window.ScrollBox:FullUpdate(ScrollBoxConstants.UpdateImmediately)
    grid.Highlight(window, window.highlightedBag, window.highlightedSection)
end
