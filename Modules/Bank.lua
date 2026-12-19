local _, ns = ...
local grid, layout = ns.BagGrid, ns.BackpackLayout
local module = { defaultEnabled = true }
ns.Bank = module

local CHARACTER = Enum.BankType.Character
local FIRST, LAST = Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_9
-- Keep the native search, bag sockets and purchase row outside the scroll box.
local HEADER, FOOTER, SCREEN_MARGIN = 62, 124, 70
-- These BankPanel events only update its paged item buttons in Forever.
local PAGE_EVENTS = { "BAG_UPDATE", "INVENTORY_SEARCH_UPDATE", "ITEM_LOCK_CHANGED" }
local events = CreateFrame("Frame")
local options, bank, panel, window, original, syncingPurchases
local dirty, waiting, visible = {}, {}, {}
local templatesReady, open, rebuild, questsDirty, refresh, applyState, updateSlot

local function canUseBank()
    local kind = bank:GetActiveBankType()
    if issecretvalue(kind) or kind ~= CHARACTER then return false end
    local canUse = C_Bank.CanUseBank(CHARACTER)
    return not issecretvalue(canUse) and canUse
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

-- The native socket strip and page cache read purchases separately. Either
-- can still show the first tab after the complete ID list becomes available.
local function purchasesReady(bags)
    local cached = panel.purchasedBankTabData
    if issecretvalue(cached) or (cached and not canaccesstable(cached)) then return false end
    local stale = not cached or #cached ~= #bags
    if not stale then
        for socket in bank.itemButtonBagPool:EnumerateActive() do
            local index, locked = socket.bagSlotID, socket.DisabledOverlay:IsShown()
            if canaccessallvalues(index, locked) and index and locked ~= (index > #bags) then
                stale = true
                break
            end
        end
    end
    if not stale then return true end
    if InCombatLockdown() then return false end
    local tabs = C_Bank.FetchPurchasedBankTabData(CHARACTER)
    if issecretvalue(tabs) or not tabs or not canaccesstable(tabs) or #tabs ~= #bags then return false end
    syncingPurchases = true
    bank:RefreshAll()
    syncingPurchases = false
    return true
end

local function layoutChanged(bags, state)
    if not original or not window:IsShown() or #bags ~= #window.bags then return true end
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
    if pending[panel] then
        refresh()
    elseif original and window:IsVisible() and not rebuild and canUseBank() then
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
    button:HookScript("OnHide", hideSlot)
    return button
end

-- Init creates the real ItemLocation and also refreshes the item. Folded
-- sections may receive a background drop before their first display.
local function initSlot(button)
    if button.isInitialized then return false end
    button:Init(CHARACTER, button:GetParent():GetID(), button:GetID())
    return true
end

local function dropOnBackground(_, button)
    if not open or not original or rebuild or not canUseBank() then return end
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
    local exists, ready = grid.SlotStatus(location)
    local matches
    if ready then
        if not fresh then
            -- The native bank cooldown only applies the dim tint, even when a slot is reused.
            SetItemButtonTextureVertexColor(button, 1, 1, 1)
            button:Refresh()
        end
        matches = slotMatches(exists, button.itemInfo)
    elseif ready == false then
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

-- Keep BankFrame and BankPanel shown. The native search, sort, purchase, bag
-- sockets and banker interaction all depend on their normal show/hide scripts.
local function showPages(shown)
    for tab in bank.bankPageTabPool:EnumerateActive() do
        if not issecretvalue(tab.bankType) and tab.bankType == CHARACTER then tab:SetShown(shown) end
    end
end

local function setPageUpdates(enabled)
    -- BankPanel registers on show and unregisters on hide.
    if panel:IsVisible() then grid.SetNativeEvents(panel, PAGE_EVENTS, original.paused, enabled) end
end

local function restore()
    if not original then return end
    -- BANKFRAME_CLOSED can arrive before the children receive OnHide.
    if StackSplitFrame and not issecretvalue(StackSplitFrame.owner) and visible[StackSplitFrame.owner] then
        StackSplitFrame:Hide()
    end
    grid.Highlight(window)
    window:Hide()
    wipe(visible)
    stopRetry()
    if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED"); return end
    setPageUpdates(true)
    panel:SetSize(original.panelWidth, original.panelHeight)
    bank:SetSize(original.width, original.height)
    original = nil
    -- The unified layout can temporarily fall back while a bag type loads.
    if open and panel:IsVisible() and canUseBank() then panel:RefreshAllItemsForSelectedTab() end
    for button in panel:EnumerateValidItems() do button:Show() end
    showPages(true)
end

local function arrange(bags, state)
    local height = UIParent:GetHeight()
    if issecretvalue(height) or not height or height <= HEADER + FOOTER + SCREEN_MARGIN then restore(); return end
    if not original then
        local width, frameHeight = bank:GetSize()
        local panelWidth, panelHeight = panel:GetSize()
        if not canaccessallvalues(width, frameHeight, panelWidth, panelHeight) then return end
        original = { width = width, height = frameHeight, panelWidth = panelWidth, panelHeight = panelHeight, paused = {} }
    end
    if not window then
        window = CreateFrame("Frame", "LitePlusBank", panel)
        window:Hide()
        window:SetPoint("TOPLEFT")
        window.EnumerateValidItems = function() return pairs(visible) end
        grid.Setup(window, HEADER, 15, createSlot, dropOnBackground, toggleSection)
    end
    grid.Arrange(window, bags, state, options.collapsed, HEADER + FOOTER, height - SCREEN_MARGIN)
    grid.EnableSections(window, true)
    panel:SetSize(window:GetSize())
    bank:SetSize(window:GetSize())
    for button in panel:EnumerateValidItems() do button:Hide() end
    showPages(false)
    wipe(visible)
    window:Show()
    setPageUpdates(false)
end

refresh = function()
    events:SetScript("OnUpdate", nil)
    if not open then return end
    if not panel:IsVisible() or not canUseBank() then
        stopRetry()
        restore()
        return
    end
    local refreshAll = false
    if rebuild then
        local bags, state = readLayout()
        if not bags or not purchasesReady(bags) then
            restore()
            if not InCombatLockdown() then retryRead(panel, true) end
            return
        end
        if rebuild == "arrange" or layoutChanged(bags, state) then
            stopRetry()
            if InCombatLockdown() then restore(); return end
            arrange(bags, state)
            refreshAll = true
        end
    end
    if original and window:IsVisible() then updateItems(refreshAll) end
    wipe(dirty)
    rebuild, questsDirty = false, false
end

local function close(regenerate)
    local restoreNative = regenerate and open
    open, rebuild, questsDirty = false, false, false
    events:UnregisterAllEvents()
    events:SetScript("OnUpdate", nil)
    stopRetry()
    for _, load in pairs(waiting) do load.cancel() end
    wipe(waiting)
    wipe(dirty)
    restore()
    -- A disabled view may already be showing fallback pages. Fetch the
    -- purchases again before rebuilding the sockets and the selected page.
    if restoreNative and not InCombatLockdown() and panel:IsVisible() and canUseBank() then
        bank:RefreshAll()
    end
end

local function onShow()
    if not options.enabled or not panel:IsVisible() then return end
    open = true
    for _, event in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BANK_TABS_CHANGED", "PLAYERBANKSLOTS_CHANGED",
        "BAG_CONTAINER_UPDATE", "BAG_UPDATE", "ITEM_LOCK_CHANGED", "INVENTORY_SEARCH_UPDATE", "DISPLAY_SIZE_CHANGED",
        "BAG_UPDATE_COOLDOWN", "QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED",
        "UI_SCALE_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        events:RegisterEvent(event)
    end
    queueLayout()
end

events:SetScript("OnEvent", function(_, event, bag, slot)
    if event == "PLAYER_REGEN_ENABLED" then
        if not open or not options.enabled then
            applyState()
        else
            if original then grid.EnableSections(window, true) end
            if rebuild or not original or not window:IsShown() then queueLayout() end
        end
    elseif event == "BANKFRAME_CLOSED" then
        close()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if original then grid.EnableSections(window, false) end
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
        if not original or (event == "UNIT_QUEST_LOG_CHANGED" and (issecretvalue(bag) or bag ~= "player")) then return end
        questsDirty = true
        events:SetScript("OnUpdate", refresh)
    elseif event == "ITEM_LOCK_CHANGED" then
        if not original or not window:IsVisible() or not canaccessallvalues(bag, slot) then return end
        local slots, count = grid.GetLayoutSlots(window, bag)
        if slots and slot and slot >= 1 and slot <= count then updateSlot(slots[slot]) end
    elseif event == "INVENTORY_SEARCH_UPDATE" then
        if original then BankPanelMixin.UpdateSearchResults(window) end
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        queueLayout(true)
    elseif event ~= "BANK_TABS_CHANGED" or (not issecretvalue(bag) and bag == CHARACTER) then
        queueLayout()
    end
end)

local function installHooks()
    bank, panel = BankFrame, BankFrame.BankPanel
    panel:HookScript("OnShow", onShow)
    panel:HookScript("OnHide", function() if open then close() end end)
    hooksecurefunc(panel, "GenerateItemSlotsForSelectedTab", function()
        if not open then return end
        if original then
            local height, panelHeight = bank:GetHeight(), panel:GetHeight()
            if canaccessallvalues(height, panelHeight) then
                original.height, original.panelHeight = height, panelHeight
            end
            window:Hide()
        end
        if not syncingPurchases then queueLayout() end
    end)
    hooksecurefunc(bank, "RefreshPageTabs", function()
        if original and open and not InCombatLockdown() and canUseBank() then
            showPages(false)
        end
    end)
    hooksecurefunc(panel, "ToggleButtonGlowForItemsOfBankBag", function(_, bag, show)
        if not open or not original or not canaccessallvalues(bag, show) then return end
        if show then grid.Highlight(window, bag)
        elseif window.highlightedBag == bag then grid.Highlight(window) end
    end)
end

applyState = function()
    if not templatesReady then return end
    if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED"); return end
    close(not options.enabled)
    if not options.enabled or not C_Bank.ShouldUsePlayerBagsInBank()
        or not BankFrame or not BankFrame.BankPanel or not BankFrame.bankPageTabPool
        or not BankFrame.itemButtonBagPool or not BankFrame.RefreshAll then return end
    if not bank then installHooks() end
    onShow()
end

function module.IsEnabled()
    return options.enabled
end

function module.SetEnabled(enabled)
    options.enabled = enabled
    applyState()
end

function module.Initialize(saved)
    if type(saved.bank) ~= "table" then saved.bank = {} end
    options = saved.bank
    if type(options.enabled) ~= "boolean" then options.enabled = module.defaultEnabled end
    if type(options.collapsed) ~= "table" then options.collapsed = {} end
    for key, value in pairs(options.collapsed) do
        if type(value) ~= "boolean" then options.collapsed[key] = nil end
    end
    EventUtil.ContinueOnAddOnLoaded("Blizzard_UIPanels_Game", function()
        templatesReady = true
        applyState()
    end)
end
