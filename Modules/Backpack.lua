local _, ns = ...
local L = ns.L

local module = { defaultEnabled = true }
ns.Backpack = module

local layout = ns.BackpackLayout
local GRID_WIDTH, BUTTON_SIZE = layout.gridWidth, layout.buttonSize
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
    local slots = C_Container.GetContainerFreeSlots(bag)
    if issecretvalue(slots) or not slots or not canaccesstable(slots) then return end
    local first, count = nil, snapshot[bag].count
    for _, slot in ipairs(slots) do
        if not issecretvalue(slot) and slot >= 1 and slot <= count and (not first or slot < first) then
            first = slot
            if first == 1 then break end
        end
    end
    if not first then return end
    -- A background drop must never swap with an occupied slot.
    local occupied = C_Container.HasContainerItem(bag, first)
    if not issecretvalue(occupied) and occupied == false then return buttons[bag][first] end
end

local function dropOnBackground(_, button)
    if not active or not layoutReady or InCombatLockdown() or (button and button ~= "LeftButton") then return end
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
        local appearance = group.appearance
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

local function applyLayout(state)
    -- Keep the old reagent preference for characters using different bag types.
    local reagent = state[Enum.BagIndex.ReagentBag]
    if reagent.count > 0 and options.collapsed[reagent.kind] == nil then
        options.collapsed[reagent.kind] = options.showReagents == false
    end
    local groups, byKind, height = layout.Arrange(state, options.collapsed)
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

    for _, group in ipairs(groups) do
        local section = getSection(group)
        if section.button then
            section.button:ClearAllPoints()
            section.button:SetPoint("BOTTOMLEFT", group.buttonX, 6)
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
    local maxHeight = math.max(1, screenHeight - FOOTER_HEIGHT)
    local overflow = height + 4 > maxHeight
    window.Content:SetSize(GRID_WIDTH, height)
    window.ScrollChild:SetSize(GRID_WIDTH + 4, height + 4)
    window.ScrollBox:SetSize(GRID_WIDTH + 4, math.min(height + 5, maxHeight))
    window:SetSize(WIDTH + (overflow and 16.5 or 0), math.min(height + FOOTER_HEIGHT, screenHeight))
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

local function copySearch(source, target)
    local text = source:GetText()
    if target:GetText() ~= text and not target:IsInIMECompositionMode() then target:SetText(text) end
end

local function applySearch()
    if not active or not window:IsVisible() or window.Search:IsInIMECompositionMode() then return end
    if BankItemSearchBox:IsVisible() then
        -- The bank's BagSearchBoxTemplate synchronizes Blizzard's boxes and sets the filter.
        copySearch(window.Search, BankItemSearchBox)
    else
        C_Container.SetItemSearch(window.Search:GetText())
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
        if BankItemSearchBox:IsVisible() then copySearch(BankItemSearchBox, self.Search) end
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

local function updateContents()
    window:SetScript("OnUpdate", nil)
    updateControls()
    updateItems()
    updateMoney()
end

refresh = function()
    events:SetScript("OnUpdate", nil)
    if not active or not window then return false end
    local state, missingID = layout.Read(snapshot)
    if not state then
        if missingID and not requestedItems[missingID] then
            requestedItems[missingID] = true
            events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
            C_Item.RequestLoadItemDataByID(missingID)
        end
        window:Hide()
        return false
    end
    if state ~= snapshot then layoutReady = false end
    if not layoutReady then
        if InCombatLockdown() then window:Hide(); return false end
        applyLayout(state)
    end
    if window:IsShown() then updateContents() end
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
    window.Search:SetMaxLetters(BankItemSearchBox:GetMaxLetters())
    window.Search:HookScript("OnTextChanged", applySearch)
    -- Opening the bank can leave the backpack open. Closing it clears the native filter.
    BankItemSearchBox:HookScript("OnShow", applySearch)
    BankItemSearchBox:HookScript("OnHide", applySearch)
    window.Money = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    window.Money:SetPoint("BOTTOMRIGHT", -10, 10)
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
        if BankItemSearchBox:IsVisible() then
            copySearch(BankItemSearchBox, window.Search)
        else
            applySearch()
        end
        -- The opening action has already checked and prepared the layout.
        updateContents()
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
        if not BankItemSearchBox:IsVisible() then C_Container.SetItemSearch(BagItemSearchBox:GetText()) end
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
        if event == "BAG_UPDATE_DELAYED" and layoutReady and not window:IsShown() and layout.IsUnchanged(snapshot) then return end
        if event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then layoutReady = false end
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
    for key, value in pairs(options.collapsed) do
        if type(value) ~= "boolean" then options.collapsed[key] = nil end
    end
    if options.collapsed.keyring == nil then options.collapsed.keyring = options.showKeyring ~= true end
    SLASH_LITEPLUSBACKPACK1 = "/lpbags"
    SlashCmdList.LITEPLUSBACKPACK = module.Toggle
    EventUtil.ContinueOnAddOnLoaded("Blizzard_UIPanels_Game", function()
        templatesReady = true
        applyState()
    end)
    module.SetEnabled(options.enabled)
end
