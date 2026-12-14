local _, ns = ...
local L = ns.L

local module = { defaultEnabled = true }
ns.Backpack = module

local COLUMNS, BUTTON_SIZE, SPACING = 12, 37, 4
local STRIDE = BUTTON_SIZE + SPACING
local GRID_WIDTH = COLUMNS * STRIDE - SPACING
local WIDTH, FOOTER_HEIGHT = GRID_WIDTH + 30, 81
local KEY_FAMILY = 256
local events, routing = CreateFrame("Frame"), CreateFrame("Frame")
local options, window, templatesReady, active, hooked, hiddenParent
local moving, forwarding, pendingAction, layoutReady
local highlightedBag, highlightedSection
local buttons, layoutButtons, readyButtons = {}, {}, {}
local snapshot, requestedItems, itemLoads, nativeParents = {}, {}, {}, {}
local refresh, applyState

local bags, carried = ns.CarriedBagIDs, ns.CarriedBags

-- Container subclasses, with the dedicated reagent slot as the generic fallback.
local special = {
    [1] = { name = L.BACKPACK_SOUL },
    [2] = { name = L.BACKPACK_HERBALISM, atlas = "Mobile-Herbalism", size = 50 / 64 * 17 },
    [3] = { name = L.BACKPACK_ENCHANTING, atlas = "Mobile-Enchanting", size = 50 / 64 * 17 },
    [4] = { name = L.BACKPACK_ENGINEERING, atlas = "Mobile-Enginnering", size = 50 / 64 * 17 },
    [5] = { name = L.BACKPACK_GEMS, atlas = "Mobile-Jewelcrafting", size = 50 / 64 * 17 },
    [6] = { name = L.BACKPACK_MINING, atlas = "Mobile-Mining", size = 50 / 64 * 17 },
    [7] = { name = L.BACKPACK_LEATHERWORKING, atlas = "Mobile-Leatherworking", size = 50 / 64 * 17 },
    [8] = { name = L.BACKPACK_INSCRIPTION, atlas = "Mobile-Inscription", size = 50 / 64 * 17 },
    [9] = { name = L.BACKPACK_FISHING, atlas = "Mobile-Fishing", size = 50 / 64 * 17 },
    [10] = { name = L.BACKPACK_COOKING, atlas = "Mobile-Cooking", size = 50 / 64 * 17 },
    quiver = { name = L.BACKPACK_AMMUNITION, atlas = "Ammunition" },
    reagentBag = { name = L.BACKPACK_REAGENTS, atlas = "Professions_Tracking_Herb" },
    keyring = { name = L.BACKPACK_KEYRING, atlas = "greatVault-keyHole_line", color = { 0.85, 0.70, 0.17 } },
}

local function queueRefresh()
    if active and window then events:SetScript("OnUpdate", refresh) end
end

local function applyPosition()
    if not window or InCombatLockdown() then return end
    local position = options.position
    local x, y = -30, 85
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number" then
        x, y = position.x, position.y
    end
    window:ClearAllPoints()
    window:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", x, y)
end

local function stopMoving()
    if not window or not moving then return end
    window:StopMovingOrSizing()
    window:SetUserPlaced(false)
    moving = false
    if not InCombatLockdown() then
        local right, bottom = window:GetRight(), window:GetBottom()
        if right and bottom then
            options.position = { x = right - UIParent:GetRight(), y = bottom - UIParent:GetBottom() }
            applyPosition()
        end
    end
end

local function updateTitle()
    local name = ns.GetPlayerName()
    if name then window:SetTitle(L.BACKPACK_TITLE:format(name)) end
end

local function updateMoney()
    local money = GetMoney()
    if not issecretvalue(money) and type(money) == "number" then
        window.Money:SetText(MoneyFormatterUtil.FormatMoney(money, MoneyFormatterPresets.CompactWithZero))
    end
end

local function bagKind(bag)
    if bag == Enum.BagIndex.Backpack then return 0 end
    if bag == Enum.BagIndex.Keyring then return "keyring" end
    local slot = C_Container.ContainerIDToInventoryID(bag)
    if issecretvalue(slot) or not slot then return end
    local id = GetInventoryItemID("player", slot)
    if issecretvalue(id) or not id then return end
    local _, _, _, _, icon, class, subclass = C_Item.GetItemInfoInstant(id)
    if issecretvalue(class) or issecretvalue(subclass) or issecretvalue(icon) then return end
    if not class or not subclass then
        -- A newly equipped bag can have slots before its type has loaded.
        if not requestedItems[id] then
            requestedItems[id] = true
            events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
            C_Item.RequestLoadItemDataByID(id)
        end
        return
    end
    if class == Enum.ItemClass.Quiver then return "quiver", icon end
    if class == Enum.ItemClass.Container and special[subclass] then return subclass, icon end
    return bag == Enum.BagIndex.ReagentBag and "reagentBag" or 0, icon
end

local function readLayout()
    local state, groups, byKind = {}, {}, {}
    for _, bag in ipairs(bags) do
        local count = ns.GetBagSize(bag)
        if issecretvalue(count) or type(count) ~= "number" or (bag == Enum.BagIndex.Backpack and count == 0) then return end
        local kind, icon = 0
        if count > 0 then kind, icon = bagKind(bag) end
        if kind == nil then return end
        state[bag] = { count = count, kind = kind }
        if count > 0 then
            local group = byKind[kind]
            if not group then
                group = { key = kind, bags = {}, icon = icon, count = 0 }
                byKind[kind], groups[#groups + 1] = group, group
            end
            group.bags[#group.bags + 1] = bag
            group.count = group.count + count
            if bag == Enum.BagIndex.ReagentBag and options.collapsed[kind] == nil then
                -- Keep the old reagent preference for characters using different bag types.
                options.collapsed[kind] = options.showReagents == false
            end
        end
    end
    return state, groups, byKind
end

local function dropPriority(bag, itemFamily, isReagent)
    local kind = snapshot[bag].kind
    if kind == "keyring" then return itemFamily == KEY_FAMILY and 4 end
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    if not canaccessallvalues(free, family) or not free or free <= 0 then return end
    if kind == "reagentBag" then return isReagent and 2 end
    if family and family ~= 0 then return itemFamily and bit.band(itemFamily, family) ~= 0 and 3 end
    if kind == 0 then return 1 end
end

local function firstEmptyButton(bag)
    for slot = 1, snapshot[bag].count do
        local occupied = C_Container.HasContainerItem(bag, slot)
        if not issecretvalue(occupied) and occupied == false then return buttons[bag][slot] end
    end
end

local function dropOnBackground(_, button)
    if not active or not layoutReady or InCombatLockdown() or (button and button ~= "LeftButton") then return end
    local kind, id = GetCursorInfo()
    if not canaccessallvalues(kind, id) or kind ~= "item" or type(id) ~= "number" or id <= 0 then return end
    local family = C_Item.GetItemFamily(id)
    local reagent = select(17, C_Item.GetItemInfo(id))
    if not canaccessallvalues(family, reagent) or family == nil or reagent == nil then return end

    -- Choose at drop time, including folded sections. Keep the native slot's drag handling.
    local target, best = nil, 0
    for _, bag in ipairs(bags) do
        local priority = snapshot[bag].count > 0 and dropPriority(bag, family, reagent)
        if priority and priority > best then
            local empty = firstEmptyButton(bag)
            if empty then target, best = empty, priority end
        end
    end
    if target then target:OnReceiveDrag() end
end

local function highlightSlots(bagID, sectionKey)
    if not (bagID or sectionKey or highlightedBag or highlightedSection) then return end
    highlightedBag, highlightedSection = bagID, sectionKey
    for _, bag in ipairs(bags) do
        local match = bag == bagID or snapshot[bag].kind == sectionKey
        for _, button in ipairs(buttons[bag]) do
            button.BagIndicator:SetShown(match)
        end
    end
end

local function onBagSlotEnter(_, slot)
    -- Forever keeps bag buttons visible even when expandBagBar is off.
    local visible, bag = slot:IsVisible(), slot:GetBagID()
    if not canaccessallvalues(visible, bag) or not visible or not carried[bag] then return end
    -- The native bag tooltip sends OnEnter again on each refresh.
    if bag ~= highlightedBag then highlightSlots(bag) end
end

local function onBagSlotLeave(_, slot)
    local bag = slot:GetBagID()
    if highlightedBag and not issecretvalue(bag) and highlightedBag == bag then highlightSlots() end
end

local function hideTooltip(button)
    if highlightedSection and highlightedSection == button.sectionKey then highlightSlots() end
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

local function bagLabel(bag)
    if bag == Enum.BagIndex.Backpack then return L.BACKPACK_MAIN end
    if bag == Enum.BagIndex.Keyring then return L.BACKPACK_KEYRING end
    local label = L.BACKPACK_SLOT:format(bag)
    local name = C_Container.GetBagName(bag)
    if issecretvalue(name) or not name or name == "" then return label end
    return label .. " · " .. name
end

local function addSpaceRows(general, header)
    for _, bag in ipairs(bags) do
        local info = snapshot[bag]
        if info.count > 0 and info.general == general then
            if header then
                GameTooltip:AddLine(header, 1, 0.82, 0)
                header = nil
            end
            GameTooltip:AddDoubleLine(bagLabel(bag), (info.free or "?") .. " / " .. (info.capacity or "?"), 1, 1, 1, 1, 1, 1)
        end
    end
end

local function showSpaceTooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(L.BACKPACK_SPACE_GENERAL)
    addSpaceRows(true)
    addSpaceRows(false, L.BACKPACK_SPACE_SPECIAL)
    GameTooltip:Show()
end

local function bagSpace(bag, info)
    local capacity = info.count
    if bag == Enum.BagIndex.Keyring then
        -- GetKeyRingSize controls the visible rows, but free slots cover the whole keyring.
        capacity = C_Container.GetContainerNumSlots(bag)
        if issecretvalue(capacity) or type(capacity) ~= "number" or capacity < info.count then return false end
    end
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    local general = info.kind == 0
    if issecretvalue(family) then return general, capacity end
    if family and family ~= 0 then general = false end
    if issecretvalue(free) or type(free) ~= "number" or free < 0 or free > capacity then return general, capacity end
    return general, capacity, free
end

local function updateFreeSlots()
    local total = 0
    for _, bag in ipairs(bags) do
        local info = snapshot[bag]
        if info.count > 0 then
            info.general, info.capacity, info.free = bagSpace(bag, info)
            -- Keep the total unknown if any regular bag is unreadable.
            if info.general and total then total = info.free and total + info.free end
        end
    end
    local text = window.FreeSlots
    text:SetText(L.BACKPACK_FREE:format(total or "?"))
    if not total then text:SetTextColor(0.7, 0.7, 0.7)
    elseif total <= 2 then text:SetTextColor(1, 0.3, 0.3)
    elseif total <= 5 then text:SetTextColor(1, 0.82, 0)
    else text:SetTextColor(1, 1, 1) end
    if GameTooltip:IsOwned(window.SpaceButton) then showSpaceTooltip(window.SpaceButton) end
end

local function showButtonTooltip(button)
    if button.sectionKey then highlightSlots(nil, button.sectionKey) end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(button.tooltipText)
    GameTooltip:Show()
end

local function iconButton(title, atlas, texture)
    local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    button:SetSize(32, 22)
    button:SetFrameLevel(window.CloseButton:GetFrameLevel())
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

local function getSection(group)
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
        local appearance = special[key]
        section.divider = window.Content:CreateTexture(nil, "BACKGROUND")
        section.divider:SetAtlas("battlefieldminimap-border-top")
        section.divider:SetSize(GRID_WIDTH, 15)
        section.divider:Hide()
        section.button = iconButton(appearance.name, appearance.atlas, group.icon or QUESTION_MARK_ICON)
        section.button.sectionKey = key
        section.button:SetMotionScriptsWhileDisabled(true)
        section.button.Icon:SetSize(appearance.size or 17, appearance.size or 17)
        if appearance.color then section.button.Icon:SetVertexColor(unpack(appearance.color)) end
        section.button:SetScript("OnClick", function()
            if InCombatLockdown() then return end
            options.collapsed[key] = not options.collapsed[key]
            layoutReady = false
            refresh()
        end)
    end
    return section
end

local function layout(state, groups, byKind)
    wipe(layoutButtons)
    for key, section in pairs(window.Sections) do
        section.frame:Hide()
        if section.button and not byKind[key] then section.button:Hide() end
        if section.divider then section.divider:Hide() end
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
            local button = CreateFrame("ItemButton", nil, group.parent, "ContainerFrameItemButtonTemplate")
            button:SetID(slot)
            button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
            button.litePlusItem = Item:CreateFromBagAndSlot(bag, slot)
            group[slot] = button
        end
        for _, button in ipairs(group) do button:Hide() end
    end

    local y, buttonX = 0, 52
    for _, group in ipairs(groups) do
        local section = getSection(group)
        local shown = group.key == 0 or not options.collapsed[group.key]
        if section.button then
            section.button:ClearAllPoints()
            section.button:SetPoint("BOTTOMLEFT", buttonX, 6)
            section.button:Show()
            buttonX = buttonX + 37
        end
        if shown then
            if group.key ~= 0 then y = y + 14 end
            section.frame:ClearAllPoints()
            section.frame:SetPoint("TOPLEFT", window.Content, "TOPLEFT", 0, -y)
            section.frame:SetSize(GRID_WIDTH, math.ceil(group.count / COLUMNS) * STRIDE)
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
                    button:SetPoint("TOPLEFT", section.frame, "TOPLEFT",
                        (index % COLUMNS) * STRIDE, -math.floor(index / COLUMNS) * STRIDE)
                    layoutButtons[#layoutButtons + 1] = button
                    index = index + 1
                end
            end
            y = y + section.frame:GetHeight()
        end
    end

    local maxHeight = math.max(1, UIParent:GetHeight() - FOOTER_HEIGHT)
    local overflow = y + 4 > maxHeight
    window.Content:SetSize(GRID_WIDTH, y)
    window.ScrollChild:SetSize(GRID_WIDTH + 4, y + 4)
    window.ScrollBox:SetSize(GRID_WIDTH + 4, math.min(y + 5, maxHeight))
    window:SetSize(WIDTH + (overflow and 16.5 or 0), math.min(y + FOOTER_HEIGHT, UIParent:GetHeight()))
    window.ScrollBox:FullUpdate(ScrollBoxConstants.UpdateImmediately)
    snapshot, layoutReady = state, true
    highlightSlots(highlightedBag, highlightedSection)
    applyPosition()
end

local function cancelItemLoads()
    for _, load in pairs(itemLoads) do load.cancel() end
    wipe(itemLoads)
end

local function enumerateLoadingSlots(load)
    return ipairs(load.buttons)
end

local function itemLoaded(id, success)
    if issecretvalue(id) then return end
    local load = itemLoads[id]
    itemLoads[id] = nil
    if not load or issecretvalue(success) or not success or not window:IsVisible() then return end
    -- A move can precede BAG_UPDATE_DELAYED. Never show a button for a different item.
    for _, button in ipairs(load.buttons) do
        local current = button.litePlusItem:GetItemID()
        if issecretvalue(current) or current ~= id then queueRefresh(); return end
    end
    -- The native renderer enumerates only this item's slots, even for a split stack.
    ContainerFrameMixin.UpdateItems(load)
    for _, button in ipairs(load.buttons) do
        readyButtons[#readyButtons + 1] = button
        button:Show()
    end
end

local function updateItems()
    wipe(readyButtons)
    for _, load in pairs(itemLoads) do wipe(load.buttons) end
    for _, button in ipairs(layoutButtons) do
        -- The item follows its slot. Never leave the previous icon clickable during a load.
        local item = button.litePlusItem
        local ready = item:IsItemDataCached()
        if issecretvalue(ready) then ready = nil end
        if ready then
            readyButtons[#readyButtons + 1] = button
            button:Show()
        else
            hideTooltip(button)
            button:Hide()
            local id = ready == false and item:GetItemID()
            if not issecretvalue(id) and type(id) == "number" and id > 0 then
                local load = itemLoads[id]
                if not load then
                    load = { buttons = {}, EnumerateValidItems = enumerateLoadingSlots }
                    itemLoads[id] = load
                end
                load.buttons[#load.buttons + 1] = button
            end
        end
    end
    ContainerFrameMixin.UpdateItems(window)
    for id, load in pairs(itemLoads) do
        if #load.buttons == 0 then
            load.cancel()
            itemLoads[id] = nil
        elseif not load.cancel then
            load.cancel = load.buttons[1].litePlusItem:ContinueWithCancelOnItemLoad(itemLoaded)
        end
    end
end

local function updateQuestItems(self)
    self:SetScript("OnUpdate", nil)
    for _, button in ipairs(readyButtons) do
        local info = C_Container.GetContainerItemQuestInfo(button:GetBagID(), button:GetID())
        if not issecretvalue(info) and info and canaccesstable(info)
            and canaccessallvalues(info.isQuestItem, info.questID, info.isActive) then
            button:UpdateQuestItem(info.isQuestItem, info.questID, info.isActive)
        end
    end
end

local function onWindowEvent(self, event, bag, slot)
    if event == "ITEM_LOCK_CHANGED" then
        if issecretvalue(bag) or issecretvalue(slot) or not slot then return end
        local button = buttons[bag] and buttons[bag][slot]
        if not button or not button:IsVisible() then return end
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if not issecretvalue(info) and info and canaccesstable(info) and not issecretvalue(info.isLocked) then
            SetItemButtonDesaturated(button, info.isLocked)
        end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        ContainerFrameMixin.UpdateCooldowns(self)
    elseif event == "INVENTORY_SEARCH_UPDATE" then
        BaseContainerFrameMixin.UpdateSearchResults(self)
    elseif event == "QUEST_LOG_UPDATE" then
        self:SetScript("OnUpdate", updateQuestItems)
    elseif event == "PLAYER_MONEY" then
        updateMoney()
    end
end

local function updateControls()
    if not window then return end
    local enabled = not InCombatLockdown()
    for _, section in pairs(window.Sections) do
        if section.button then section.button:SetEnabled(enabled) end
    end
    window.SortButton:SetEnabled(enabled)
    window.CurrencyButton:SetEnabled(enabled)
end

refresh = function()
    events:SetScript("OnUpdate", nil)
    if not active or not window then return false end
    updateControls()
    local state, groups, byKind = readLayout()
    if not state then window:Hide(); return false end
    for _, bag in ipairs(bags) do
        local old = snapshot[bag]
        if not old or state[bag].count ~= old.count or state[bag].kind ~= old.kind then layoutReady = false end
    end
    if not layoutReady then
        if InCombatLockdown() then window:Hide(); return false end
        layout(state, groups, byKind)
    end
    if window:IsShown() then
        window:SetScript("OnUpdate", nil)
        updateItems()
        updateFreeSlots()
        updateMoney()
    end
    return true
end

local function closeNativeBags()
    forwarding = true
    CloseAllBags()
    forwarding = false
end

local function updateBagHighlights()
    if not MainMenuBarBagManager then return end
    local shown = window:IsVisible()
    for _, button in MainMenuBarBagManager:EnumerateBagButtons() do
        if button.SlotHighlightTexture then button.SlotHighlightTexture:SetShown(shown) end
    end
end

local function showCurrencies(button)
    if InCombatLockdown() then return end
    MenuUtil.CreateContextMenu(button, function(_, root)
        root:CreateTitle(L.BACKPACK_CURRENCIES)
        local count = C_CurrencyInfo.GetCurrencyListSize()
        if issecretvalue(count) or type(count) ~= "number" then return end
        if count == 0 then root:CreateTitle(L.BACKPACK_NO_CURRENCIES); return end
        for index = 1, count do
            local info = C_CurrencyInfo.GetCurrencyListInfo(index)
            if not issecretvalue(info) and type(info) == "table" and canaccesstable(info)
                and not issecretvalue(info.name) and type(info.name) == "string" and not issecretvalue(info.isHeader) then
                if info.isHeader and not issecretvalue(info.isHeaderExpanded) then
                    root:CreateButton((info.isHeaderExpanded and "- " or "+ ") .. info.name, function()
                        C_CurrencyInfo.ExpandCurrencyList(index, not info.isHeaderExpanded)
                    end)
                elseif not info.isHeader and not issecretvalue(info.quantity) and type(info.quantity) == "number" then
                    root:CreateButton(info.name .. ": " .. info.quantity):SetEnabled(false)
                end
            end
        end
    end)
end

local function createWindow()
    if window then return end
    window = CreateFrame("Frame", "LitePlusBackpack", UIParent, "ButtonFrameTemplate")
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
    window:SetTitle(L.BACKPACK_PREVIEW)
    updateTitle()
    applyPosition()
    table.insert(UISpecialFrames, "LitePlusBackpack")

    window.EnumerateValidItems = function() return ipairs(readyButtons) end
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

    local handle = CreateFrame("Frame", nil, window)
    handle:SetPoint("TOPLEFT", 8, -2)
    handle:SetPoint("TOPRIGHT", -32, -2)
    handle:SetHeight(23)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        if not InCombatLockdown() then moving = true; window:StartMoving() end
    end)
    handle:SetScript("OnDragStop", stopMoving)

    window.SortButton = iconButton(L.BACKPACK_SORT, "crosshair_broom_64")
    window.SortButton:SetPoint("TOPRIGHT", window, "TOPRIGHT", -13, -28)
    window.SortButton:SetScript("OnClick", function() if not InCombatLockdown() then C_Container.SortBags() end end)
    window.CurrencyButton = iconButton(L.BACKPACK_CURRENCIES, nil, "Interface\\MoneyFrame\\UI-GoldIcon")
    window.CurrencyButton:SetPoint("BOTTOMLEFT", 15, 6)
    window.CurrencyButton:SetScript("OnClick", showCurrencies)

    window.Search = CreateFrame("EditBox", nil, window, "SearchBoxTemplate")
    window.Search:SetPoint("TOPLEFT", 24, -28)
    window.Search:SetPoint("RIGHT", window.SortButton, "LEFT", -3, 0)
    window.Search:SetHeight(22)
    window.Search:SetAutoFocus(false)
    window.Search:HookScript("OnTextChanged", function(self)
        if window:IsShown() and not self:IsInIMECompositionMode() then
            C_Container.SetItemSearch(self:GetText())
        end
    end)
    window.Search:HookScript("OnEscapePressed", function(self) self:ClearFocus() end)
    window.Money = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    window.Money:SetPoint("BOTTOMRIGHT", -10, 10)
    window.FreeSlots = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    window.FreeSlots:SetPoint("RIGHT", window.Money, "LEFT", -14, 0)
    window.SpaceButton = CreateFrame("Button", nil, window)
    window.SpaceButton:SetAllPoints(window.FreeSlots)
    window.SpaceButton:SetScript("OnEnter", showSpaceTooltip)
    window.SpaceButton:SetScript("OnLeave", hideTooltip)
    window.SpaceButton:SetScript("OnHide", hideTooltip)
    local moneyButton = CreateFrame("Button", nil, window)
    moneyButton:SetAllPoints(window.Money)
    moneyButton:SetScript("OnEnter", function(self) ns.Inventory.ShowGoldTooltip(self, self) end)
    moneyButton:SetScript("OnLeave", function(self) ns.Inventory.HideGoldTooltip(self) end)
    moneyButton:SetScript("OnHide", function(self) ns.Inventory.HideGoldTooltip(self) end)
    window:SetScript("OnEvent", onWindowEvent)
    window:SetScript("OnShow", function()
        PlaySound(SOUNDKIT.IG_BACKPACK_OPEN)
        EventRegistry:RegisterCallback("BagSlot.OnEnter", onBagSlotEnter, window)
        EventRegistry:RegisterCallback("BagSlot.OnLeave", onBagSlotLeave, window)
        for _, event in ipairs({ "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "INVENTORY_SEARCH_UPDATE",
            "QUEST_LOG_UPDATE", "PLAYER_MONEY" }) do window:RegisterEvent(event) end
        C_Container.SetItemSearch(window.Search:GetText())
        refresh()
        updateBagHighlights()
    end)
    window:SetScript("OnHide", function()
        PlaySound(SOUNDKIT.IG_BACKPACK_CLOSE)
        EventRegistry:UnregisterCallback("BagSlot.OnEnter", window)
        EventRegistry:UnregisterCallback("BagSlot.OnLeave", window)
        highlightSlots()
        window:UnregisterAllEvents()
        window:SetScript("OnUpdate", nil)
        cancelItemLoads()
        wipe(readyButtons)
        stopMoving()
        window.Search:ClearFocus()
        window.Search:SetText("")
        C_Container.SetItemSearch(BagItemSearchBox:GetText())
        if active then closeNativeBags() end
        updateBagHighlights()
    end)
end

local function queueNativeAction(action)
    if not active or forwarding then return end
    ContainerFrameSettingsManager:MarkBagsShownDirty()
    pendingAction = action
    -- Open/close/toggle entry points call one another; the outermost action wins.
    routing:SetScript("OnUpdate", function(self)
        self:SetScript("OnUpdate", nil)
        local action = pendingAction
        pendingAction = nil
        if not active then return end
        if action == "close" or (action == "toggle" and window:IsShown()) then
            if window:IsShown() then window:Hide() else closeNativeBags() end
        elseif ContainerFrame_AllowedToOpenBags() then
            if refresh() then window:Show() else closeNativeBags(); print(L.BACKPACK_PREVIEW_WAIT) end
        end
    end)
end

local function installHooks()
    if hooked then return end
    for _, name in ipairs({ "ToggleBackpack", "ToggleAllBags" }) do
        hooksecurefunc(name, function() queueNativeAction("toggle") end)
    end
    hooksecurefunc("ToggleBag", function(bag) if carried[bag] then queueNativeAction("toggle") end end)
    for _, name in ipairs({ "OpenBackpack", "OpenAllBags" }) do
        hooksecurefunc(name, function() queueNativeAction("open") end)
    end
    hooksecurefunc("OpenAllBagsMatchingContext", function() if IsAnyBagOpen() then queueNativeAction("open") end end)
    hooksecurefunc("OpenBag", function(bag) if carried[bag] then queueNativeAction("open") end end)
    hooksecurefunc("CloseBackpack", function() queueNativeAction("close") end)
    hooksecurefunc("CloseBag", function(bag) if carried[bag] then queueNativeAction("close") end end)
    EventRegistry:RegisterCallback("ContainerFrame.CloseAllBags", function() queueNativeAction("close") end, module)
    hooked = true
end

applyState = function()
    if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED"); return end
    if not templatesReady then return end
    events:UnregisterAllEvents()
    if options.enabled and not active then
        createWindow()
        installHooks()
        local wasOpen = IsAnyBagOpen()
        -- Keep native shown flags and NPC ownership while replacing only their visibility.
        if not hiddenParent then hiddenParent = CreateFrame("Frame"); hiddenParent:Hide() end
        for i = 0, NUM_CONTAINER_FRAMES do
            local frame = i == 0 and ContainerFrameCombinedBags or _G["ContainerFrame" .. i]
            if frame then nativeParents[frame] = frame:GetParent(); frame:SetParent(hiddenParent) end
        end
        active, layoutReady = true, false
        if wasOpen then queueNativeAction("open") end
    elseif not options.enabled and active then
        active = false
        routing:SetScript("OnUpdate", nil)
        pendingAction = nil
        window:Hide()
        closeNativeBags()
        for frame, parent in pairs(nativeParents) do
            if frame:GetParent() == hiddenParent then frame:SetParent(parent) end
        end
        wipe(nativeParents)
        ns.MovableBags.Refresh()
        wipe(requestedItems)
        events:SetScript("OnUpdate", nil)
    end
    if active then
        for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
            "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }) do
            events:RegisterEvent(event)
        end
        if next(requestedItems) then events:RegisterEvent("ITEM_DATA_LOAD_RESULT") end
        queueRefresh()
    end
end

function module.Toggle()
    if not options.enabled then print(L.BACKPACK_PREVIEW_DISABLED); return end
    if not active then print(L.BACKPACK_PREVIEW_WAIT); return end
    ToggleBackpack()
end

events:SetScript("OnEvent", function(_, event, id, success)
    if event == "PLAYER_REGEN_DISABLED" then
        stopMoving()
        updateControls()
    elseif event == "PLAYER_REGEN_ENABLED" then
        applyState()
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if issecretvalue(id) or not requestedItems[id] then return end
        requestedItems[id] = nil
        if not next(requestedItems) then events:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
        if not issecretvalue(success) and success then queueRefresh() end
    else
        if event == "BAG_CONTAINER_UPDATE" or event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then layoutReady = false end
        if event == "PLAYER_ENTERING_WORLD" and window then updateTitle() end
        queueRefresh()
    end
end)

function module.IsEnabled()
    return options.enabled
end

function module.SetEnabled(enabled)
    options.enabled = enabled
    applyState()
end

function module.Initialize(saved)
    if type(saved.backpackPreview) ~= "table" then saved.backpackPreview = {} end
    options = saved.backpackPreview
    if type(options.enabled) ~= "boolean" then options.enabled = module.defaultEnabled end
    if type(options.collapsed) ~= "table" then options.collapsed = {} end
    if options.collapsed.keyring == nil then options.collapsed.keyring = options.showKeyring ~= true end
    SLASH_LITEPLUSBACKPACK1 = "/lpbags"
    SlashCmdList.LITEPLUSBACKPACK = module.Toggle
    EventUtil.ContinueOnAddOnLoaded("Blizzard_UIPanels_Game", function()
        templatesReady = true
        applyState()
    end)
    module.SetEnabled(options.enabled)
end
