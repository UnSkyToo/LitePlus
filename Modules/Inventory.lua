local _, ns = ...
local L = ns.L

local module = { defaultEnabled = true }
ns.Inventory = module

local events = CreateFrame("Frame")
local db, current
local characterGUIDs, nameCounts = {}, {}
local carried = ns.CarriedBags

local pendingBags, requestedItems = {}, {}
local fullBagScan, bagBatchPending, tooltipHooked
local bankOpen, bankDirty, bankItemReady, bankRetry
local goldTooltip, hoveredCoin, goldAnchor

local function markCarriedBags()
    fullBagScan = true
    for bag in pairs(carried) do pendingBags[bag] = true end
end

local function validAmount(value)
    return type(value) == "number" and value >= 0 and value < math.huge and value % 1 == 0
end

local function nonemptyString(value)
    return type(value) == "string" and value ~= ""
end

local function indexCharacters()
    wipe(characterGUIDs)
    wipe(nameCounts)
    for guid, record in pairs(db.characters) do
        -- Leave unnamed records out of the index until that character logs in.
        if nonemptyString(guid) and type(record) == "table" and nonemptyString(record.name) then
            if not nonemptyString(record.realm) then record.realm = nil end
            if not nonemptyString(record.faction) then record.faction = nil end
            if not nonemptyString(record.classFile) then record.classFile = nil end
            if not validAmount(record.money) then record.money = nil end
            if type(record.bags) ~= "table" then record.bags = {} end
            if type(record.bankTabs) ~= "table" then record.bankTabs = nil end
            characterGUIDs[#characterGUIDs + 1] = guid
            nameCounts[record.name] = (nameCounts[record.name] or 0) + 1
        end
    end
    table.sort(characterGUIDs, function(a, b)
        local left, right = db.characters[a], db.characters[b]
        if left.name ~= right.name then return left.name < right.name end
        if (left.realm or "") ~= (right.realm or "") then return (left.realm or "") < (right.realm or "") end
        return a < b
    end)
end

local function isEmptyBagSlot(bag)
    if bag == Enum.BagIndex.Backpack then return false end
    if bag == Enum.BagIndex.Keyring then return true end
    local location
    if carried[bag] then
        local slot = C_Container.ContainerIDToInventoryID(bag)
        if issecretvalue(slot) or not slot then return false end
        location = ItemLocation:CreateFromEquipmentSlot(slot)
    else
        -- Forever's first bank tab is built in; later purchased slots can be unequipped.
        local index = bag - Enum.BagIndex.CharacterBankTab_1 + 1
        if index <= 1 or not C_Bank.ShouldUsePlayerBagsInBank() then return false end
        location = ItemLocation:CreateFromBagAndSlot(Enum.BagIndex.Characterbanktab, index)
    end
    local equipped = C_Item.DoesItemExist(location)
    return not issecretvalue(equipped) and equipped == false
end

local function readSlot(location, counts)
    local info = C_Container.GetContainerItemInfo(location.bagID, location.slotIndex)
    if issecretvalue(info) then return false end
    if info then
        if not canaccesstable(info) then return false end
        local id, count = info.itemID, info.stackCount
        if issecretvalue(id) or issecretvalue(count) or not id or not count then return false end
        counts[id] = (counts[id] or 0) + count
        return true
    end
    local exists = C_Item.DoesItemExist(location)
    if issecretvalue(exists) or exists == nil then return false end
    if not exists then return true end
    local id = C_Item.GetItemID(location)
    if issecretvalue(id) or not id then return false end
    -- An ID requested for a carried bag can also block the bank snapshot.
    if requestedItems[id] then
        if not carried[location.bagID] then requestedItems[id] = "bank" end
    elseif not C_Item.IsItemDataCachedByID(id) then
        requestedItems[id] = carried[location.bagID] and "bags" or "bank"
        events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        C_Item.RequestLoadItemDataByID(id)
    end
    return false
end

local function readContainer(bag)
    local slots = ns.GetBagSize(bag)
    if issecretvalue(slots) or not slots or (slots == 0 and not isEmptyBagSlot(bag)) then return end
    local counts, location, complete = {}, { bagID = bag }, true
    for slot = 1, slots do
        location.slotIndex = slot
        if not readSlot(location, counts) then complete = false end
    end
    return complete and counts or nil
end

local function purchasedTabs()
    local ids = C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)
    if issecretvalue(ids) or not ids or not canaccesstable(ids) or #ids == 0 then return end
    local purchased = C_Bank.FetchNumPurchasedBankTabs(Enum.BankType.Character)
    if issecretvalue(purchased) or #ids ~= purchased then return end
    local tabs = {}
    for _, bag in ipairs(ids) do
        if issecretvalue(bag) or type(bag) ~= "number" or tabs[bag] then return end
        tabs[bag] = true
    end
    return tabs
end

local function readContainers(ids)
    local updates, complete = {}, true
    for bag in pairs(ids) do
        updates[bag] = readContainer(bag)
        if not updates[bag] then complete = false end
    end
    return complete and updates or nil
end

local function countItem(containers, id)
    if not containers then return 0 end
    local count = 0
    for bag, counts in pairs(containers) do
        -- Never present a partial sum as the saved quantity.
        if type(bag) ~= "number" or type(counts) ~= "table" then return end
        local amount = counts[id]
        if amount ~= nil then
            if not validAmount(amount) then return end
            count = count + amount
        end
    end
    return count
end

local function quantityChanged(id, oldBags, oldBank)
    return (oldBags and countItem(oldBags, id) ~= countItem(current.bags, id))
        or (oldBank and countItem(oldBank, id) ~= countItem(current.bankTabs, id))
end

local function characterName(record)
    if nameCounts[record.name] > 1 and record.realm then return record.name .. " - " .. record.realm end
    return record.name
end

local function addCharacterLine(tooltip, record, value, indent)
    local color = RAID_CLASS_COLORS[record.classFile] or WHITE_FONT_COLOR
    tooltip:AddDoubleLine((indent or "") .. characterName(record), value, color.r, color.g, color.b, 1, 1, 1)
end

local function formatCoins(amount)
    return MoneyFormatterUtil.FormatMoney(amount, MoneyFormatterPresets.CompactWithZero)
end

local function showBagGold(button, anchor)
    if not db.enabled then return end
    if not goldTooltip then
        goldTooltip = CreateFrame("GameTooltip", "LitePlusGoldTooltip", UIParent, "SharedNoHeaderTooltipTemplate")
        -- The template still left-aligns the first amount.
        goldTooltip.TextRight1:SetJustifyH("RIGHT")
    end
    hoveredCoin = button
    local moneyBar = anchor or button:GetParent()
    goldAnchor = moneyBar
    -- Blizzard shows the full native balance on the copper button when the bar is too narrow.
    if moneyBar.CopperButton and GameTooltip:IsOwned(moneyBar.CopperButton) then GameTooltip:Hide() end
    goldTooltip:SetOwner(moneyBar, "ANCHOR_TOPRIGHT")
    goldTooltip:ClearLines()
    local showAll = IsShiftKeyDown()
    local total = current and current.money
    if total then addCharacterLine(goldTooltip, current, formatCoins(total)) end
    for _, guid in ipairs(characterGUIDs) do
        local record = db.characters[guid]
        if record ~= current and record.money and (showAll or (current and current.faction and current.realm
            and record.faction == current.faction and record.realm == current.realm)) then
            addCharacterLine(goldTooltip, record, formatCoins(record.money))
            total = (total or 0) + record.money
        end
    end
    if total then
        goldTooltip:AddLine(" ")
        goldTooltip:AddDoubleLine(showAll and L.GOLD_ACCOUNT_TOTAL or L.GOLD_FACTION_TOTAL, formatCoins(total), nil, nil, nil, 1, 1, 1)
    else
        goldTooltip:SetText(L.CHARACTER_GOLD)
        goldTooltip:AddLine(L.NO_INVENTORY_DATA)
    end
    if not showAll then
        goldTooltip:AddLine(" ")
        goldTooltip:AddLine(L.GOLD_SHIFT_HINT, 0, 1, 0)
    end
    events:RegisterEvent("MODIFIER_STATE_CHANGED")
    goldTooltip:Show()
end

local function hideBagGold(button)
    if button == hoveredCoin then
        hoveredCoin = nil
        events:UnregisterEvent("MODIFIER_STATE_CHANGED")
        goldTooltip:Hide()
    end
end

local function refreshBagGold()
    if hoveredCoin and goldTooltip:IsShown() then showBagGold(hoveredCoin, goldAnchor) end
end

module.ShowGoldTooltip, module.HideGoldTooltip = showBagGold, hideBagGold

local function hookBagMoneyButtons()
    for _, bag in ipairs({ ContainerFrame1, ContainerFrameCombinedBags }) do
        local money = bag.MoneyFrame
        for _, button in ipairs({ money.GoldButton, money.SilverButton, money.CopperButton }) do
            button:HookScript("OnEnter", function(self) showBagGold(self) end)
            button:HookScript("OnLeave", hideBagGold)
            button:HookScript("OnHide", hideBagGold)
        end
    end
end

local function updateMoney()
    local amount = GetMoney()
    if issecretvalue(amount) or type(amount) ~= "number" or amount == current.money then return end
    current.money = amount
    refreshBagGold()
end

local function stopBankRetry()
    if bankRetry then
        bankRetry:Cancel()
        bankRetry = nil
    end
end

local function scanBank(startRetry)
    if not bankOpen then return end
    if startRetry then stopBankRetry() end
    local tabs = C_Bank.CanViewBank(Enum.BankType.Character) and purchasedTabs()
    local bank = tabs and readContainers(tabs)
    if bank then
        local previous = current.bankTabs or {}
        current.bankTabs = bank
        stopBankRetry()
        return previous
    elseif startRetry then
        -- Purchased pages can finish loading without another inventory event.
        local remaining = 8
        bankRetry = C_Timer.NewTicker(0.5, function()
            local previous = scanBank()
            remaining = remaining - 1
            -- Release an exhausted ticker so a later bank change gets its own retry window.
            if remaining == 0 then bankRetry = nil end
            if previous then ns.ItemTips.RefreshChangedItems(quantityChanged, nil, previous) end
        end, remaining)
    end
end

local function scanBags()
    -- Before batch end, only a full scan can include both sides of a bag transfer.
    if not next(pendingBags) or (bagBatchPending and not fullBagScan) then return end
    local backpack = ns.GetBagSize(Enum.BagIndex.Backpack)
    if issecretvalue(backpack) or not backpack or backpack <= 0 then return end
    local bags = readContainers(pendingBags)
    if not bags then return end
    -- Reuse unchanged bags and publish the complete batch in one assignment.
    local previous = current.bags
    for bag in pairs(carried) do bags[bag] = bags[bag] or previous[bag] end
    current.bags = bags
    fullBagScan = false
    if not bagBatchPending then wipe(pendingBags) end
    return previous
end

local function scan()
    events:SetScript("OnUpdate", nil)
    local oldBags, oldBank = scanBags()
    if bankDirty or bankItemReady then
        -- A load completion can finish a snapshot even after the four-second window.
        -- Only a bank change starts a new window.
        local changed = bankDirty
        bankDirty, bankItemReady = false, false
        oldBank = scanBank(changed)
    end
    if oldBags or oldBank then ns.ItemTips.RefreshChangedItems(quantityChanged, oldBags, oldBank) end
end

local function refreshCharacter()
    local guid = UnitGUID("player")
    local name = ns.GetPlayerName()
    if issecretvalue(guid) or not guid or not name then return end
    local realm = ns.GetRealmKey()
    current = db.characters[guid]
    if type(current) ~= "table" then
        current = {}
        db.characters[guid] = current
    end
    local _, classFile = UnitClass("player")
    if not issecretvalue(classFile) and classFile then current.classFile = classFile end
    local faction = UnitFactionGroup("player")
    if not issecretvalue(faction) and type(faction) == "string" and faction ~= "" then current.faction = faction end
    if issecretvalue(realm) or not realm or realm == "" then realm = current.realm end
    if current.name ~= name or current.realm ~= realm then
        current.name, current.realm = name, realm
        indexCharacters()
    end

    markCarriedBags()
    stopBankRetry()
    bankOpen = C_PlayerInteractionManager.IsInteractingWithNpcOfType(Enum.PlayerInteractionType.Banker)
    bankDirty = bankOpen
    events:SetScript("OnUpdate", scan)
    updateMoney()
    EventRegistry:TriggerEvent("LitePlus.InventoryCharactersChanged")
end

events:SetScript("OnEvent", function(_, event, arg, success)
    if event == "MODIFIER_STATE_CHANGED" then
        if arg == "LSHIFT" or arg == "RSHIFT" then refreshBagGold() end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or (event == "PLAYER_REGEN_ENABLED" and not current) then
        refreshCharacter()
        return
    end
    if not current then return end
    if event == "PLAYER_MONEY" then
        updateMoney()
        return
    elseif event == "PLAYER_LOGOUT" then
        -- Player data can already be unavailable. Keep the last in-world snapshot.
        events:UnregisterAllEvents()
        events:SetScript("OnUpdate", nil)
        stopBankRetry()
        return
    elseif event == "BANKFRAME_CLOSED" then
        stopBankRetry()
        bankOpen, bankDirty, bankItemReady = false, false, false
        bagBatchPending = true
        markCarriedBags()
    elseif event == "BANKFRAME_OPENED" then
        bankOpen, bankDirty = true, true
    elseif event == "BAG_CONTAINER_UPDATE" then
        markCarriedBags()
        bankDirty = bankOpen
    elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "BANK_TABS_CHANGED" then
        if not bankOpen or (event == "BANK_TABS_CHANGED" and (issecretvalue(arg) or arg ~= Enum.BankType.Character)) then return end
        bankDirty = true
    elseif event == "BAG_UPDATE" then
        if issecretvalue(arg) or type(arg) ~= "number" then return end
        if carried[arg] then
            pendingBags[arg] = true
            bagBatchPending = true
        elseif bankOpen and arg >= Enum.BagIndex.CharacterBankTab_1 and arg <= Enum.BagIndex.CharacterBankTab_9 then
            bankDirty = true
        end
        return -- Coalesce individual container notifications until BAG_UPDATE_DELAYED.
    elseif event == "BAG_UPDATE_DELAYED" then
        bagBatchPending = false
        scan()
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if issecretvalue(arg) or not requestedItems[arg] then return end
        local source = requestedItems[arg]
        requestedItems[arg] = nil
        if not next(requestedItems) then events:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
        if issecretvalue(success) or not success then return end
        if bankOpen and source == "bank" then bankItemReady = true end
    elseif event == "PLAYER_REGEN_ENABLED" then
        updateMoney()
    end
    if bankDirty or bankItemReady or next(pendingBags) then events:SetScript("OnUpdate", scan) end
end)

local function quantityText(label, count)
    if not count or count <= 0 then return end
    return LINK_FONT_COLOR:WrapTextInColorCode(label) .. WHITE_FONT_COLOR:WrapTextInColorCode(tostring(count))
end

function module.AddItemTooltip(tooltip, id)
    if not db or not db.enabled or issecretvalue(id) or type(id) ~= "number" then return end
    local listed = false
    for _, guid in ipairs(characterGUIDs) do
        local record = db.characters[guid]
        local bagText = quantityText(L.BAGS_LABEL, countItem(record.bags, id))
        local bankText = quantityText(L.BANK_LABEL, countItem(record.bankTabs, id))
        local quantities = bagText or bankText
        if bagText and bankText then quantities = bagText .. "  " .. bankText end
        if quantities then
            if not listed then
                tooltip:AddLine(" ")
                tooltip:AddDoubleLine(L.CHARACTER_INVENTORY, L.QUANTITY)
                listed = true
            end
            addCharacterLine(tooltip, record, quantities, "  ")
        end
    end
end

function module.DeleteCharacter(guid)
    local player = UnitGUID("player")
    if issecretvalue(player) or not player or guid == player or not db.characters[guid] then return end
    db.characters[guid] = nil
    indexCharacters()
    EventRegistry:TriggerEvent("LitePlus.InventoryCharactersChanged")
    refreshBagGold()
    ns.ItemTips.RefreshTooltips()
end

function module.GetCharacterRows()
    local rows = {}
    local player = UnitGUID("player")
    local knownPlayer = not issecretvalue(player) and player ~= nil
    for i, guid in ipairs(characterGUIDs) do
        local record = db.characters[guid]
        local label = characterName(record)
        -- Recreated characters can share both name and realm.
        local prev, following = db.characters[characterGUIDs[i - 1]], db.characters[characterGUIDs[i + 1]]
        if (prev and characterName(prev) == label) or (following and characterName(following) == label) then
            label = label .. " (" .. guid .. ")"
        end
        rows[i] = {
            guid = guid, label = label, classFile = record.classFile,
            isPlayer = knownPlayer and guid == player, canDelete = knownPlayer and guid ~= player,
        }
    end
    return rows
end

function module.IsEnabled()
    return db.enabled
end

function module.SetEnabled(enabled)
    db.enabled = enabled
    if hoveredCoin then hideBagGold(hoveredCoin) end
    stopBankRetry()
    events:UnregisterAllEvents()
    events:SetScript("OnUpdate", nil)
    wipe(pendingBags)
    wipe(requestedItems)
    current, bankOpen, bankDirty, bankItemReady = nil, false, false, false
    fullBagScan, bagBatchPending = false, false
    if not enabled then ns.ItemTips.RefreshTooltips(); return end
    if not tooltipHooked then
        EventUtil.ContinueOnAddOnLoaded("Blizzard_UIPanels_Game", hookBagMoneyButtons)
        tooltipHooked = true
    end
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_MONEY", "BAG_UPDATE",
        "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BANK_TABS_CHANGED", "PLAYERBANKSLOTS_CHANGED",
        "BAG_CONTAINER_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_LOGOUT" }) do
        events:RegisterEvent(event)
    end
    if IsLoggedIn() then refreshCharacter() end
    ns.ItemTips.RefreshTooltips()
end

function module.Initialize(saved)
    if type(saved.inventory) ~= "table" then saved.inventory = {} end
    db = saved.inventory
    if type(db.characters) ~= "table" then db.characters = {} end
    if type(db.enabled) ~= "boolean" then db.enabled = module.defaultEnabled end
    indexCharacters()
    module.SetEnabled(db.enabled)
end
