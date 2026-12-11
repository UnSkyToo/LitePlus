local _, ns = ...
local L = ns.L

local module = { defaultEnabled = true }
ns.Inventory = module

local events = CreateFrame("Frame")
local db, current
local characterGUIDs, nameCounts = {}, {}
local carried = {}
for _, id in ipairs({ Enum.BagIndex.Backpack, Enum.BagIndex.Bag_1, Enum.BagIndex.Bag_2,
    Enum.BagIndex.Bag_3, Enum.BagIndex.Bag_4, Enum.BagIndex.ReagentBag, Enum.BagIndex.Keyring }) do
    carried[id] = true
end

local pendingBags, requestedItems = {}, {}
local fullBagScan, bagBatchPending, tooltipHooked
local bankOpen, bankDirty, bankRetry
local goldTooltip, hoveredCoin, goldAnchor

local function markCarriedBags()
    fullBagScan = true
    for bag in pairs(carried) do pendingBags[bag] = true end
end

local function indexCharacters()
    wipe(characterGUIDs)
    wipe(nameCounts)
    for guid, record in pairs(db.characters) do
        characterGUIDs[#characterGUIDs + 1] = guid
        nameCounts[record.name] = (nameCounts[record.name] or 0) + 1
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
    if not issecretvalue(id) and id and not requestedItems[id] and not C_Item.IsItemDataCachedByID(id) then
        requestedItems[id] = true
        events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        C_Item.RequestLoadItemDataByID(id)
    end
    return false
end

local function readContainer(bag)
    local slots
    if bag == Enum.BagIndex.Keyring then
        slots = GetKeyRingSize()
    else
        slots = C_Container.GetContainerNumSlots(bag)
    end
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
    local count = 0
    for _, counts in pairs(containers) do count = count + (counts[id] or 0) end
    return count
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
        goldTooltip = CreateFrame("GameTooltip", "LitePlusGoldTooltip", UIParent, "SharedTooltipTemplate")
        -- The first line holds a balance, so it uses the same fonts and alignment as the other rows.
        goldTooltip.TextLeft1:SetFontObject(goldTooltip.textLeft2Font)
        goldTooltip.TextRight1:SetFontObject(goldTooltip.textRight2Font)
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

local function scanBank()
    if not bankOpen or not bankDirty then return end
    local tabs = C_Bank.CanViewBank(Enum.BankType.Character) and purchasedTabs()
    local bank = tabs and readContainers(tabs)
    if bank then
        current.bankTabs, current.bank = bank, nil
        bankDirty = false
        stopBankRetry()
    elseif not bankRetry then
        -- Purchased pages can finish loading without another inventory event.
        bankRetry = C_Timer.NewTicker(0.5, scanBank, 8)
    end
end

local function scanBags()
    -- Before batch end, only a full scan can include both sides of a bag transfer.
    if next(pendingBags) and (fullBagScan or not bagBatchPending) then
        local backpack = C_Container.GetContainerNumSlots(Enum.BagIndex.Backpack)
        local bags
        if not issecretvalue(backpack) and backpack and backpack > 0 then
            bags = readContainers(pendingBags)
        end
        if bags then
            for bag, counts in pairs(bags) do current.bags[bag] = counts end
            fullBagScan = false
            if not bagBatchPending then wipe(pendingBags) end
        end
    end
end

local function scan()
    events:SetScript("OnUpdate", nil)
    scanBags()
    scanBank()
end

local function regionalRuleset()
    local pvp = C_GameRules.IsGameRuleActive(Enum.GameRule.PvPRuleset)
    if C_GameRules.IsGameRuleActive(Enum.GameRule.RPRuleset) then return pvp and "RPPvP" or "RP" end
    if pvp then return "PvP" end
    return C_GameRules.IsGameRuleActive(Enum.GameRule.HardcoreRuleset) and "HC" or "PvE"
end

local function refreshCharacter()
    local guid = UnitGUID("player")
    local name, surname = UnitName("player")
    if issecretvalue(guid) or issecretvalue(name) or not guid or not name or name == "" then return end
    local realm
    if RegionalUniqueNamesEnabled() then
        if not issecretvalue(surname) and surname and surname ~= "" then
            name = name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
        end
        realm = regionalRuleset()
    else
        realm = GetRealmName()
    end
    current = db.characters[guid] or { bags = {} }
    db.characters[guid] = current
    local _, classFile = UnitClass("player")
    if not issecretvalue(classFile) and classFile then current.classFile = classFile end
    local faction = UnitFactionGroup("player")
    if not issecretvalue(faction) and type(faction) == "string" and faction ~= "" then current.faction = faction end
    if issecretvalue(realm) or not realm or realm == "" then realm = current.realm end
    if current.name ~= name or current.realm ~= realm then
        current.name, current.realm = name, realm
        indexCharacters()
    end

    EventRegistry:TriggerEvent("LitePlus.InventoryCharactersChanged")
    updateMoney()
    markCarriedBags()
    stopBankRetry()
    bankOpen = C_PlayerInteractionManager.IsInteractingWithNpcOfType(Enum.PlayerInteractionType.Banker)
    bankDirty = bankOpen
    events:SetScript("OnUpdate", scan)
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
        bankOpen, bankDirty = false, false
        bagBatchPending = true
        markCarriedBags()
    elseif event == "BANKFRAME_OPENED" then
        stopBankRetry()
        bankOpen, bankDirty = true, true
    elseif event == "BAG_CONTAINER_UPDATE" then
        markCarriedBags()
        bankDirty = bankOpen
    elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "BANK_TABS_CHANGED" then
        if not bankOpen or (event == "BANK_TABS_CHANGED" and (issecretvalue(arg) or arg ~= Enum.BankType.Character)) then return end
        bankDirty = true
    elseif event == "BAG_UPDATE" then
        if not issecretvalue(arg) and carried[arg] then
            pendingBags[arg] = true
            bagBatchPending = true
        end
        return -- Coalesce individual container notifications until BAG_UPDATE_DELAYED.
    elseif event == "BAG_UPDATE_DELAYED" then
        bagBatchPending = false
        scanBags()
        bankDirty = bankOpen
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if issecretvalue(arg) or not requestedItems[arg] then return end
        requestedItems[arg] = nil
        if not next(requestedItems) then events:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
        if issecretvalue(success) or not success then return end
    elseif event == "PLAYER_REGEN_ENABLED" then
        updateMoney()
    end
    if bankDirty or next(pendingBags) then events:SetScript("OnUpdate", scan) end
end)

local function quantityText(label, count)
    if not count or count <= 0 then return end
    return LINK_FONT_COLOR:WrapTextInColorCode(label) .. WHITE_FONT_COLOR:WrapTextInColorCode(tostring(count))
end

function module.AddItemTooltip(tooltip, data)
    if not db or not db.enabled or (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) or tooltip:IsForbidden()
        or issecretvalue(data) or not data or not canaccesstable(data) then return end
    local primary = tooltip:GetPrimaryTooltipData()
    if issecretvalue(primary) or primary ~= data then return end
    local id = data.id
    if issecretvalue(id) or type(id) ~= "number" then return end
    local listed = false
    for _, guid in ipairs(characterGUIDs) do
        local record = db.characters[guid]
        local bags = next(record.bags) and countItem(record.bags, id)
        -- Preserve older bank totals until this character's next successful bank scan.
        local bank
        if record.bankTabs then bank = countItem(record.bankTabs, id)
        elseif record.bank then bank = record.bank[id] or 0 end
        local bagText, bankText = quantityText(L.BAGS_LABEL, bags), quantityText(L.BANK_LABEL, bank)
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
    for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
        if not tooltip:IsForbidden() and tooltip:IsShown() then
            tooltip:RebuildFromTooltipInfo()
        end
    end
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
    current, bankOpen, bankDirty, fullBagScan, bagBatchPending = nil, false, false, false, false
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
    for _, record in pairs(db.characters) do
        if not record.realm then
            local name, realm = record.name:match("^(.-) %- (.+)$")
            if realm then record.name, record.realm = name, realm end
        end
        -- Retire old verification queues; keep the actual counts, names and gold.
        record.bagsUnverified = nil
        record.bankClosePending, record.bankItemsToVerify, record.bankEndChecks, record.bankUnverified = nil, nil, nil, nil
    end
    indexCharacters()
    module.SetEnabled(db.enabled)
end
