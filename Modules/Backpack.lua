local _, ns = ...
local L = ns.L

local module = { defaultEnabled = true }
ns.Backpack = module

local layout, grid = ns.BackpackLayout, ns.BagGrid
-- Unlike the bag's OnShow events, these survive reparenting and use IsShown.
local QUEST_EVENTS = { "QUEST_ACCEPTED", "UNIT_QUEST_LOG_CHANGED" }
local events, routing = CreateFrame("Frame"), CreateFrame("Frame")
local options, window, templatesReady, active, hooked, hiddenParent
local moving, forwarding, pendingAction, layoutReady
local readyButtons, dirtyBags = {}, {}
local externalUpdate, fullRefresh
local snapshot, requestedItems, itemLoads, nativeParents = {}, {}, {}, {}
local refresh, applyState, updateItems

local bags, carried = ns.CarriedBagIDs, ns.CarriedBags
local retrySlot, clearRetries = grid.CreateReadRetries(function(pending)
    if active and layoutReady and window:IsVisible() then updateItems(nil, pending) end
end)

local function queueRefresh(partial)
    if not active or not window then return end
    if not partial then fullRefresh = true end
    events:SetScript("OnUpdate", refresh)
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

local function dropOnBackground(_, button)
    if not active or not layoutReady then return end
    local target = grid.FindDropTarget(window, button)
    if target then target:OnReceiveDrag() end
end

local function onBagSlotEnter(_, slot)
    -- Forever keeps bag buttons visible even when expandBagBar is off.
    local visible, bag = slot:IsVisible(), slot:GetBagID()
    if not canaccessallvalues(visible, bag) or not visible or not carried[bag] then return end
    -- The native bag tooltip sends OnEnter again on each refresh.
    if bag ~= window.highlightedBag then grid.Highlight(window, bag) end
end

local function onBagSlotLeave(_, slot)
    local bag = slot:GetBagID()
    if window.highlightedBag and not issecretvalue(bag) and window.highlightedBag == bag then grid.Highlight(window) end
end

local function createSlot(parent, bag, slot)
    local button = CreateFrame("ItemButton", nil, parent, "ContainerFrameItemButtonTemplate")
    button:SetID(slot)
    button.litePlusItem = Item:CreateFromBagAndSlot(bag, slot)
    return button
end

local function toggleSection(key)
    options.collapsed[key] = not options.collapsed[key]
    layoutReady = false
    refresh()
end

local function applyLayout(state)
    clearRetries()
    -- Keep the old reagent preference for characters using different bag types.
    local reagent = state[Enum.BagIndex.ReagentBag]
    if reagent.count > 0 and options.collapsed[reagent.kind] == nil then
        options.collapsed[reagent.kind] = options.showReagents == false
    end
    grid.Arrange(window, bags, state, options.collapsed, 81, UIParent:GetHeight())
    snapshot, layoutReady = state, true
    applyPosition()
end

local function cancelItemLoads()
    for _, load in pairs(itemLoads) do load.cancel() end
    wipe(itemLoads)
end

local function enumerateSlots(load)
    return ipairs(load.buttons)
end

local repaint = { buttons = {}, EnumerateValidItems = enumerateSlots }

local function renderSlots(batch)
    ContainerFrameMixin.UpdateItems(batch)
    for _, button in ipairs(batch.buttons) do
        -- A cached item may still lack a container record. Check what Blizzard
        -- rendered without reading GetContainerItemInfo a second time.
        local rendered = button:HasItem()
        local readable = not issecretvalue(rendered)
        local matches = readable and (not not rendered) == button.litePlusOccupied
        readyButtons[button] = matches and button or nil
        if not matches and GameTooltip:IsOwned(button) then GameTooltip:Hide() end
        button:SetShown(matches)
        retrySlot(button, readable and not matches)
    end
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
    renderSlots(load)
end

local function updateSlot(button)
    local item = button.litePlusItem
    local exists, ready = grid.SlotStatus(item:GetItemLocation())
    button.litePlusOccupied = exists
    if ready then
        repaint.buttons[#repaint.buttons + 1] = button
        return
    end
    -- The item follows its slot. Never leave the previous icon clickable during a load.
    retrySlot(button, false)
    readyButtons[button] = nil
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    button:Hide()
    local id = ready == false and item:GetItemID()
    if issecretvalue(id) or type(id) ~= "number" or id <= 0 then return end
    local load = itemLoads[id]
    if not load then
        load = { buttons = {}, EnumerateValidItems = enumerateSlots }
        itemLoads[id] = load
    end
    load.buttons[#load.buttons + 1] = button
end

updateItems = function(changed, pending)
    wipe(repaint.buttons)
    if pending then
        for button in pairs(pending) do updateSlot(button) end
    elseif changed then
        -- A pending item can have stacks in both changed and untouched bags.
        for _, load in pairs(itemLoads) do
            for i = #load.buttons, 1, -1 do
                if changed[load.buttons[i]:GetBagID()] then table.remove(load.buttons, i) end
            end
        end
        grid.UpdateBags(window, changed, updateSlot)
    else
        wipe(readyButtons)
        for _, load in pairs(itemLoads) do wipe(load.buttons) end
        for _, button in ipairs(window.layoutButtons) do updateSlot(button) end
    end
    if #repaint.buttons > 0 then renderSlots(repaint) end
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
    for button in pairs(readyButtons) do
        -- The native item renderer also refreshes the quest marker in changed bags.
        local bag = button:GetBagID()
        local info = not dirtyBags[bag] and C_Container.GetContainerItemQuestInfo(bag, button:GetID())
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
    if event == "BAG_UPDATE" then
        if issecretvalue(bag) or type(bag) ~= "number" then fullRefresh = true
        elseif carried[bag] then dirtyBags[bag] = true
        else externalUpdate = true end
    elseif event == "ITEM_LOCK_CHANGED" then
        if issecretvalue(bag) or issecretvalue(slot) or not slot then return end
        local button = window.buttons[bag] and window.buttons[bag][slot]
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
    elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" or event == "UNIT_QUEST_LOG_CHANGED" then
        if event == "UNIT_QUEST_LOG_CHANGED" and (issecretvalue(bag) or bag ~= "player") then return end
        self:SetScript("OnUpdate", updateQuestItems)
    elseif event == "PLAYER_MONEY" then
        updateMoney()
    end
end

local function updateControls()
    if not window then return end
    local enabled = not InCombatLockdown()
    grid.EnableSections(window, enabled)
    window.SortButton:SetEnabled(enabled)
    window.CurrencyButton:SetEnabled(enabled)
end

local function updateContents()
    window:SetScript("OnUpdate", nil)
    updateControls()
    updateItems()
    updateMoney()
end

refresh = function(self)
    events:SetScript("OnUpdate", nil)
    if not active or not window then return false end
    -- Reopening a bag after a container change already runs a full refresh.
    if self == events and pendingAction == "open" and ContainerFrame_AllowedToOpenBags() then return end
    local partial = self == events and not fullRefresh and next(dirtyBags) ~= nil
    fullRefresh = false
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
        partial = false
    end
    if window:IsShown() then
        if partial then
            if window:GetScript("OnUpdate") == updateQuestItems then updateQuestItems(window) end
            updateItems(dirtyBags)
        else
            updateContents()
        end
    end
    wipe(dirtyBags)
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

    window.EnumerateValidItems = function() return pairs(readyButtons) end
    grid.Setup(window, 51.5, 52, createSlot, dropOnBackground, toggleSection)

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

    window.SortButton = grid.IconButton(window, L.BACKPACK_SORT, "crosshair_broom_64")
    window.SortButton:SetPoint("TOPRIGHT", window, "TOPRIGHT", -13, -28)
    window.SortButton:SetScript("OnClick", function() if not InCombatLockdown() then C_Container.SortBags() end end)
    window.CurrencyButton = grid.IconButton(window, L.BACKPACK_CURRENCIES, nil, "Interface\\MoneyFrame\\UI-GoldIcon")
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
        for _, event in ipairs({ "BAG_UPDATE", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "INVENTORY_SEARCH_UPDATE",
            "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "UNIT_QUEST_LOG_CHANGED", "PLAYER_MONEY" }) do window:RegisterEvent(event) end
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
        grid.Highlight(window)
        window:UnregisterAllEvents()
        window:SetScript("OnUpdate", nil)
        clearRetries()
        cancelItemLoads()
        wipe(dirtyBags)
        externalUpdate, fullRefresh = false, false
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

local function resumeNativeEvents(frame, saved)
    grid.SetNativeEvents(frame, QUEST_EVENTS, saved.paused, true)
    if not next(saved.paused) then nativeParents[frame] = nil end
end

local function onNativeRefresh(frame)
    local saved = nativeParents[frame]
    if not saved then return end
    -- Unlike bank events, these are registered only at load. A restricted
    -- handoff can finish on the next native refresh that permits it.
    if not active then
        resumeNativeEvents(frame, saved)
        return
    end
    -- Opening a hidden container can start an asynchronous render. Its next
    -- Hide won't run OnHide because its parent is already invisible.
    if frame:GetParent() == hiddenParent then
        frame:CancelRefresh()
    end
end

local function installHooks()
    if hooked then return end
    for frame in pairs(nativeParents) do
        if frame.AddItemsForRefresh and frame.CancelRefresh then
            hooksecurefunc(frame, "AddItemsForRefresh", onNativeRefresh)
        end
    end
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
        local wasOpen = IsAnyBagOpen()
        -- Keep native shown flags and NPC ownership while replacing only their visibility.
        if not hiddenParent then hiddenParent = CreateFrame("Frame"); hiddenParent:Hide() end
        for i = 0, NUM_CONTAINER_FRAMES do
            local frame = i == 0 and ContainerFrameCombinedBags or _G["ContainerFrame" .. i]
            if frame then
                local saved = nativeParents[frame] or { paused = {} }
                saved.parent = frame:GetParent()
                nativeParents[frame] = saved
                frame:SetParent(hiddenParent)
                grid.SetNativeEvents(frame, QUEST_EVENTS, saved.paused, false)
            end
        end
        installHooks()
        active, layoutReady = true, false
        if wasOpen then queueNativeAction("open") end
    elseif not options.enabled and active then
        active = false
        routing:SetScript("OnUpdate", nil)
        pendingAction = nil
        window:Hide()
        closeNativeBags()
        for frame, saved in pairs(nativeParents) do
            resumeNativeEvents(frame, saved)
            if frame:GetParent() == hiddenParent then frame:SetParent(saved.parent) end
        end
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
    elseif event == "BAG_UPDATE_DELAYED" then
        local changed = next(dirtyBags) ~= nil
        local skip = externalUpdate and not changed and not fullRefresh
        externalUpdate = false
        if skip or (layoutReady and not window:IsShown() and layout.IsUnchanged(snapshot)) then return end
        -- A batch with no individual notifications still needs the full check.
        queueRefresh(changed)
    else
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
