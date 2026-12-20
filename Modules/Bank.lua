local _, ns = ...
local L, grid, layout = ns.L, ns.BagGrid, ns.BackpackLayout
local module = { defaultEnabled = true }
ns.Bank = module

local CHARACTER = Enum.BankType.Character
local FIRST, LAST = Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_9
local events = CreateFrame("Frame")
local options, bank, window, hiddenParent, searchAnchor
local paginated, searchParent
local open, unlocked, ready, rebuild, questsDirty
local dirty, waiting, visible = {}, {}, {}
local refresh, updateSlot, closeBank

local function canUseBank()
    local kind, usable = bank:GetActiveBankType(), C_Bank.CanUseBank(CHARACTER)
    return canaccessallvalues(kind, usable) and kind == CHARACTER and usable
end

local function itemLoaded(id, success)
    if issecretvalue(id) or not waiting[id] then return end
    local bags = waiting[id].bags
    waiting[id] = nil
    if issecretvalue(success) or not success then return end
    -- Re-read the affected containers. A stack may have moved since the request.
    for bag in pairs(bags) do dirty[bag] = true end
    events:SetScript("OnUpdate", refresh)
end

local function requestItem(location, id, bag)
    if issecretvalue(id) or type(id) ~= "number" or id <= 0 then return end
    if waiting[id] then
        waiting[id].bags[bag] = true
        return
    end
    local load = { bags = { [bag] = true } }
    waiting[id] = load
    load.cancel = Item:CreateFromItemLocation(location):ContinueWithCancelOnItemLoad(itemLoaded)
end

local function readBag(bag)
    local count = ns.GetBagSize(bag)
    if issecretvalue(count) or type(count) ~= "number" or count < 0 then return end
    if bag == FIRST then
        if count > 0 then return { count = count, kind = 0 } end
        return
    end
    local location = ns.GetBankBagLocation(bag)
    if not location then return end
    local equipped = C_Item.DoesItemExist(location)
    -- A bought, empty socket has no slots. An equipped bag with no slots is still loading.
    if issecretvalue(equipped) or equipped ~= (count > 0) then return end
    if not equipped then return { count = 0, kind = 0 } end
    local kind, id, icon = layout.ClassifyBag(bag, C_Item.GetItemID(location))
    if not kind then requestItem(location, id, bag); return end
    return { count = count, kind = kind, icon = icon, id = id }
end

local function readLayout()
    local purchased = ns.GetBankBags()
    if not purchased then return end
    local bags, state = {}, {}
    for bag = FIRST, LAST do
        if purchased[bag] then
            state[bag] = readBag(bag)
            if not state[bag] then return end
            bags[#bags + 1] = bag
        end
    end
    return bags, state
end

local function layoutChanged(bags, state)
    if not ready or #bags ~= #window.bags then return true end
    for _, bag in ipairs(bags) do
        local old, new = window.snapshot[bag], state[bag]
        if not old or old.count ~= new.count or old.id ~= new.id or old.kind ~= new.kind or old.icon ~= new.icon then
            return true
        end
    end
    return false
end

local retryRead, stopRetry = grid.CreateReadRetries(function(pending)
    if not open then return end
    if pending[window] then
        refresh()
    elseif rebuild then
        -- OnUpdate must validate the slot bindings before we retry them.
        return false
    elseif ready and window:IsVisible() and canUseBank() then
        for button in pairs(pending) do updateSlot(button) end
    end
end)

local function queueLayout(force)
    if not open then return end
    rebuild = force and "arrange" or rebuild or "check"
    events:SetScript("OnUpdate", refresh)
end

local function hideSlot(button)
    if button.hasStackSplit == 1 then StackSplitFrame:Hide() end
    if GameTooltip:IsOwned(button) then button:OnLeave() end
end

local function createSlot(parent, _, slot)
    local button = CreateFrame("ItemButton", nil, parent, "CamelotBankItemButtonTemplate")
    button:SetID(slot)
    -- The paginated template no longer supplies the bag hover overlay.
    if not button.BagIndicator then
        local indicator = button:CreateTexture(nil, "OVERLAY")
        indicator:SetTexture("Interface\\Store\\store-item-highlight")
        indicator:SetPoint("CENTER")
        indicator:Hide()
        button.BagIndicator = indicator
    end
    button:HookScript("OnHide", hideSlot)
    return button
end

-- Init creates the real ItemLocation and also refreshes the item. Folded
-- sections may receive a background drop before their first display.
local function initSlot(button)
    if button.isInitialized then return false end
    local bag, slot = button:GetParent():GetID(), button:GetID()
    if paginated then
        -- 1.60.2 assigns the bank type in the grid's entry callback, after Init.
        button:Init({ containerId = bag, containerSlotId = slot })
        button:SetBankType(CHARACTER)
    else
        button:Init(CHARACTER, bag, slot)
    end
    return true
end

local function dropOnBackground(_, button)
    if not open or not ready or rebuild or not canUseBank() then return end
    local target = grid.FindDropTarget(window, button)
    if target then
        initSlot(target)
        target:OnReceiveDrag()
    end
end

local function toggleSection(key)
    options.collapsed[key] = not options.collapsed[key]
    queueLayout(true)
end

local function slotMatches(exists, info)
    if issecretvalue(info) then return end
    if not info then return not exists end
    if not canaccesstable(info) or not canaccessallvalues(info.itemID, info.iconFileID, info.stackCount) then return end
    return exists and info.itemID ~= nil and info.iconFileID ~= nil and info.stackCount ~= nil
end

updateSlot = function(button)
    local fresh = initSlot(button)
    local location = button:GetItemLocation()
    local exists, cached = grid.SlotStatus(location)
    local matches
    if cached then
        if not fresh then
            -- The native bank cooldown only applies the dim tint, even when a slot is reused.
            SetItemButtonTextureVertexColor(button, 1, 1, 1)
            button:Refresh()
        end
        matches = slotMatches(exists, button.itemInfo)
    elseif cached == false then
        requestItem(location, C_Item.GetItemID(location), button:GetBankTabID())
    end
    -- A missing container record can look empty even after the item is cached.
    visible[button] = matches or nil
    button:SetShown(matches == true)
    retryRead(button, matches == false)
end

local function updateItems(all)
    if all then
        for _, button in ipairs(window.layoutButtons) do updateSlot(button) end
        return
    end
    grid.UpdateBags(window, dirty, updateSlot)
    if questsDirty then
        for button in pairs(visible) do
            if button.itemInfo and not dirty[button:GetBankTabID()] then updateSlot(button) end
        end
    end
end

local function nextOffer(limit)
    if #window.bags >= limit then return end
    local nextTab = C_Bank.FetchNextPurchasableBankTabData(CHARACTER)
    if issecretvalue(nextTab) or not nextTab or not canaccesstable(nextTab) then return end
    local cost, affordable = nextTab.tabCost, nextTab.canAfford
    if canaccessallvalues(cost, affordable) and type(cost) == "number" and cost > 0 and type(affordable) == "boolean" then
        return cost, affordable
    end
end

local function updatePrice()
    local row = window.Sockets
    local limit = C_Bank.FetchMaxNumBankTabs(CHARACTER)
    if issecretvalue(limit) or type(limit) ~= "number" then limit = 0 end
    local cost, affordable = nextOffer(limit)
    local enabled = cost ~= nil and not InCombatLockdown()
    for i = 2, LAST - FIRST + 1 do
        local socket = row[i]
        if socket.Purchase and socket.Purchase:IsShown() then
            socket:SetShown(i <= limit)
            socket.Purchase:SetEnabled(enabled and i <= limit)
        end
    end

    local price = row.Price
    -- Blizzard's confirmation reads the price only when the dialog opens.
    if price.cost ~= cost then
        if price.cost then StaticPopup_Hide("CONFIRM_BUY_BANK_TAB") end
        price.cost = cost
        if cost then MoneyFrame_Update(price, cost) end
    end
    if not cost then price:Hide(); return end
    SetMoneyFrameColorByFrame(price, affordable and "white" or "red")
    price:Show()
end

-- Keep the native lock art, but route clicks to Blizzard's purchase dialog.
-- All locks buy the next slot. Only owned sockets accept bag drops.
local function createPurchaseButton(socket)
    local button = CreateFrame("Button", nil, socket, "BankPanelPurchaseButtonScriptTemplate")
    button:SetAllPoints()
    button:SetAttribute("overrideBankType", CHARACTER)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetScript("OnEnter", function() socket:OnEnter() end)
    button:SetScript("OnLeave", function() socket:OnLeave() end)
    button:SetScript("OnHide", function() hideSlot(socket) end)
    return button
end

local function socketPurchased(socket)
    return window.snapshot[socket.id] ~= nil
end

local function enterSocket(bag)
    if window.snapshot[bag] then grid.Highlight(window, bag) end
end

local function leaveSocket(bag)
    if window.highlightedBag == bag then grid.Highlight(window) end
end

local function updateSockets()
    -- The first tab provides the built-in space. Only later tabs have sockets.
    local row = window.Sockets
    for i = 2, LAST - FIRST + 1 do
        local socket = row[i]
        local bag = FIRST + i - 1
        if not socket then
            socket = CreateFrame("ItemButton", nil, row, "BankItemButtonBagTemplate")
            socket:SetScale(1)
            socket:SetSize(32, 32)
            socket:SetPoint("LEFT", (i - 2) * 37, 0)
            if paginated then
                -- The hidden native panel does not refresh its list of purchased bags.
                socket.IsPurchased = socketPurchased
                socket:Init({
                    id = bag, containerId = Enum.BagIndex.Characterbanktab, containerSlotId = i,
                    visualState = "Empty", onEnterCallback = enterSocket, onLeaveCallback = leaveSocket,
                })
                socket:SetFlyoutDirection("UP")
            else
                socket.bankType, socket.bagSlotID = CHARACTER, i
            end
            socket:HookScript("OnHide", hideSlot)
            row[i] = socket
        end
        local info = window.snapshot[bag]
        local owned = info ~= nil
        socket:EnableMouse(owned)
        if owned then socket:SetItemLocation(ns.GetBankBagLocation(bag)) end
        if paginated then
            socket:SetVisualState(owned and info.count > 0 and "Expanded" or "Empty")
            socket:Refresh()
        else
            socket.DisabledOverlay:SetShown(not owned)
        end
        socket.tooltipText = owned and BANK_BAG or L.BANK_BUY_NEXT
        if owned then
            if socket.Purchase then socket.Purchase:Hide() end
            socket:Show()
        else
            socket.Purchase = socket.Purchase or createPurchaseButton(socket)
            socket.Purchase:Show()
        end
    end
end

local function createWindow()
    window = grid.CreateWindow("LitePlusBank", options, "BOTTOMLEFT", L.BANK_TITLE, L.UNIFIED_BANK, BAG_CLEANUP_BANK)
    grid.Setup(window, visible, 15, createSlot, dropOnBackground, toggleSection)
    Mixin(window.SortButton, BankAutoSortButtonMixin)
    window.SortButton:SetScript("OnClick", window.SortButton.OnClick)
    window.Search = BankItemSearchBox
    window.Loading = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    window.Loading:SetPoint("TOP", 0, -78)
    window.Loading:SetText(L.BANK_WAIT)
    window.Loading:Hide()

    local row = CreateFrame("Frame", nil, window)
    window.Sockets = row
    row:SetSize(layout.gridWidth, 34)
    row:SetPoint("BOTTOMLEFT", 15, 34)
    -- 1.60.1 delegates socket highlights and bag changes to the parent frame.
    row.BankPanel = window
    function window:ToggleButtonGlowForItemsOfBankBag(bag, show)
        if show then enterSocket(bag) else leaveSocket(bag) end
    end
    row.RefreshAll = function() queueLayout() end

    local price = CreateFrame("Frame", nil, row, "SmallMoneyFrameTemplate")
    row.Price = price
    -- The bank already handles money changes. This frame only displays a static cost.
    price:UnregisterAllEvents()
    MoneyFrame_SetType(price, "STATIC")
    price:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    local label = price:CreateFontString(nil, "ARTWORK", "GameFontNormalMed3")
    label:SetText(COSTS_LABEL)
    label:SetPoint("RIGHT", price, "LEFT", -8, 0)
    price:Hide()

    window:SetScript("OnHide", function(self)
        grid.StopMoving(self)
        if not self:IsShown() then closeBank(true) end
    end)
end

local function showWaiting()
    if window.Loading:IsShown() then return end
    if open then bank.BankPanel:CloseAllBankPopups() end
    window.Sockets.Price.cost = nil
    ready = false
    grid.Highlight(window)
    wipe(visible)
    stopRetry()
    window.Loading:Show()
    window.ScrollBox:Hide()
    window.ScrollBar:Hide()
    window.Sockets:Hide()
    window.SortButton:SetEnabled(false)
    if not InCombatLockdown() then window:SetSize(layout.gridWidth + 30, 152) end
    for _, section in pairs(window.Sections) do
        if section.button then section.button:Hide() end
    end
end

-- Blizzard buys the next slot at acceptance time, even if its price hasn't changed.
local function checkPurchaseTarget(purchased)
    if ready and (issecretvalue(purchased) or purchased ~= #window.bags) then
        StaticPopup_Hide("CONFIRM_BUY_BANK_TAB")
    end
end

local function arrange(bags, state)
    checkPurchaseTarget(#bags)
    stopRetry()
    window.Loading:Hide()
    window.ScrollBox:Show()
    grid.Arrange(window, bags, state, 122)
    updateSockets()
    window.Sockets:Show()
    wipe(visible)
    ready = true
    grid.EnableSections(window, true)
    window.SortButton:SetEnabled(true)
end

refresh = function()
    events:SetScript("OnUpdate", nil)
    if not open then return end
    local usable, changed = canUseBank(), false
    if rebuild or not usable then
        local bags, state
        if usable then bags, state = readLayout() end
        changed = not bags or rebuild == "arrange" or layoutChanged(bags, state)
        if not bags or (changed and InCombatLockdown()) then
            rebuild = "arrange"
            showWaiting()
            if not InCombatLockdown() then retryRead(window, true) end
            return
        end
        if changed then arrange(bags, state) end
        updatePrice()
    end
    updateItems(changed)
    wipe(dirty)
    rebuild, questsDirty = false, false
end

closeBank = function(endInteraction)
    -- The window, panel manager and BANKFRAME_CLOSED can all report the same close.
    if not open then return end
    open, rebuild, questsDirty = false, false, false
    stopRetry()
    for _, load in pairs(waiting) do load.cancel() end
    wipe(waiting)
    wipe(dirty)
    if StackSplitFrame and not issecretvalue(StackSplitFrame.owner) and visible[StackSplitFrame.owner] then
        StackSplitFrame:Hide()
    end
    window:Hide()
    showWaiting()
    window.Search:ClearFocus()
    bank.BankPanel:CloseAllBankPopups()
    CloseAllBags(window)
    if endInteraction then C_Bank.CloseBankFrame() end
end

local function openBank()
    open = true
    for _, event in ipairs({ "PLAYERBANKSLOTS_CHANGED", "BAG_CONTAINER_UPDATE", "BAG_UPDATE", "ITEM_LOCK_CHANGED",
        "INVENTORY_SEARCH_UPDATE", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "BAG_UPDATE_COOLDOWN",
        "QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED", "PLAYER_MONEY",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        events:RegisterEvent(event)
    end
    grid.UpdateTitle(window)
    grid.UpdateMoney(window)
    -- Even a no-op OpenAllBags triggers the backpack's refresh hook.
    if not IsAnyBagOpen() then OpenAllBags(window) end
    window:Show()
    queueLayout(true)
end

-- Switch parents only between visits. Reparenting a visible BankFrame would
-- run Blizzard's OnHide and end the current interaction.
local function canSwitch()
    local search = BankItemSearchBox
    local aspect = Enum.ForbiddenAspect.ChangeParent
    if not grid.CanChange(bank, aspect) or not grid.CanChange(search, aspect) then return false end
    local restricted, secret = search:IsAnchoringRestricted(), search:IsAnchoringSecret()
    return canaccessallvalues(restricted, secret) and not restricted and not secret
end

local function attach()
    local search = BankItemSearchBox
    local point, relative, relativePoint, x, y = search:GetPoint(1)
    local width, height = search:GetSize()
    if not canaccessallvalues(point, relative, relativePoint, x, y, width, height) or not point then return end
    if not hiddenParent then hiddenParent = CreateFrame("Frame"); hiddenParent:Hide() end
    if not window then createWindow() end
    searchAnchor = { point, relative, relativePoint, x, y, width = width, height = height }
    bank:SetParent(hiddenParent)
    search:SetParent(window)
    grid.AnchorSearch(window)
    showWaiting()
    ns.MovableBags.Refresh()
end

local function detach()
    local search = BankItemSearchBox
    search:ClearAllPoints()
    search:SetParent(searchParent)
    search:SetSize(searchAnchor.width, searchAnchor.height)
    search:SetPoint(unpack(searchAnchor, 1, 5))
    bank:SetParent(UIParent)
    searchAnchor = nil
    ns.MovableBags.Refresh()
end

local function checkFirstTab()
    if unlocked then return end
    local count = C_Bank.FetchNumPurchasedBankTabs(CHARACTER)
    unlocked = not issecretvalue(count) and type(count) == "number" and count > 0
end

local function applyState()
    if not bank or open then return end
    events:SetScript("OnUpdate", nil)
    events:UnregisterAllEvents()
    if not options.enabled and not searchAnchor then return end
    events:RegisterEvent("BANKFRAME_OPENED")
    events:RegisterEvent("BANKFRAME_CLOSED")
    events:RegisterEvent("BANK_TABS_CHANGED")
    if bank:IsShown() or (options.enabled and searchAnchor) then return end
    if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED"); return end
    if not canSwitch() then return end
    if not options.enabled then
        detach()
        events:UnregisterAllEvents()
        return
    end
    -- Let Blizzard grant a new character's free first tab on the native visit.
    checkFirstTab()
    if not unlocked then events:RegisterEvent("PLAYER_ENTERING_WORLD"); return end
    if bank:GetParent() == UIParent and BankItemSearchBox:GetParent() == searchParent then attach() end
end

local function onPanelHidden(_, frame)
    if frame ~= bank or (not options.enabled and not searchAnchor) then return end
    closeBank(true)
    -- The interaction may end a frame before the panel manager hides BankFrame.
    events:SetScript("OnUpdate", applyState)
end

events:SetScript("OnEvent", function(_, event, bag, slot)
    if event == "BANKFRAME_CLOSED" then
        closeBank()
        events:SetScript("OnUpdate", applyState)
    elseif event == "BANKFRAME_OPENED" then
        if not searchAnchor then checkFirstTab()
        elseif not open then openBank() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        applyState()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if open then
            grid.EnableSections(window, true)
            window.SortButton:SetEnabled(ready)
            if rebuild or not ready then queueLayout() else updatePrice() end
        else
            applyState()
        end
    elseif not open then
        if event == "BANK_TABS_CHANGED" then checkFirstTab() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        StaticPopup_Hide("CONFIRM_BUY_BANK_TAB")
        grid.StopMoving(window)
        grid.EnableSections(window, false)
        window.SortButton:SetEnabled(false)
        if ready then updatePrice() end
    elseif event == "PLAYER_MONEY" then
        grid.UpdateMoney(window)
        if ready then updatePrice() end
    elseif event == "BAG_UPDATE" then
        if not issecretvalue(bag) and type(bag) == "number" and bag >= FIRST and bag <= LAST then
            dirty[bag] = true
            events:SetScript("OnUpdate", refresh)
        end
    elseif event == "PLAYERBANKSLOTS_CHANGED" then
        -- Forever reports the bank slot index here, BAG_UPDATE uses a container ID.
        if not issecretvalue(bag) and type(bag) == "number" and bag >= 1 and bag <= LAST - FIRST + 1 then
            dirty[FIRST + bag - 1] = true
        end
        queueLayout()
    elseif event == "BAG_UPDATE_COOLDOWN" then
        for button in pairs(visible) do
            if button.itemInfo then
                SetItemButtonTextureVertexColor(button, 1, 1, 1)
                button:UpdateCooldown()
            end
        end
    elseif event == "UNIT_QUEST_LOG_CHANGED" or event == "QUEST_ACCEPTED" or event == "QUEST_LOG_UPDATE" then
        if not ready or (event == "UNIT_QUEST_LOG_CHANGED" and (issecretvalue(bag) or bag ~= "player")) then return end
        questsDirty = true
        events:SetScript("OnUpdate", refresh)
    elseif event == "ITEM_LOCK_CHANGED" then
        if not ready or not window:IsVisible() or not canaccessallvalues(bag, slot) then return end
        local slots, count = grid.GetLayoutSlots(window, bag)
        if slots and slot and slot >= 1 and slot <= count then updateSlot(slots[slot]) end
    elseif event == "INVENTORY_SEARCH_UPDATE" then
        if ready then BankPanelMixin.UpdateSearchResults(window) end
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        queueLayout(true)
    elseif event == "BANK_TABS_CHANGED" then
        if issecretvalue(bag) or bag ~= CHARACTER then return end
        -- Invalidate before the next frame. Recheck in arrange if the data arrived late.
        checkPurchaseTarget(C_Bank.FetchNumPurchasedBankTabs(CHARACTER))
        queueLayout()
    elseif event == "BAG_CONTAINER_UPDATE" then
        queueLayout()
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
    options = grid.GetOptions(saved, "bank", module.defaultEnabled)
    EventUtil.ContinueOnAddOnLoaded("Blizzard_UIPanels_Game", function()
        if not BankFrame or not BankFrame.BankPanel or not BankItemSearchBox or not ns.UsesBankBags() then return end
        bank = BankFrame
        paginated = bank.BankPanel.PaginatedContainerGrid ~= nil
        searchParent = paginated and bank.BankPanel or bank
        EventRegistry:RegisterCallback("UIParentPanelManager.HideUIPanel", onPanelHidden, module)
        EventRegistry:RegisterCallback("UIParentPanelManager.ForcePanelHide", onPanelHidden, module)
        applyState()
    end)
end
