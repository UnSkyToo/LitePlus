local _, ns = ...
local L = ns.L

local module = { defaultEnabled = true }
ns.Inventory = module

local events = CreateFrame("Frame")
local db, current
local characters = {}
local carried = {}
for _, id in ipairs({ Enum.BagIndex.Backpack, Enum.BagIndex.Bag_1, Enum.BagIndex.Bag_2,
    Enum.BagIndex.Bag_3, Enum.BagIndex.Bag_4, Enum.BagIndex.ReagentBag, Enum.BagIndex.Keyring }) do
    carried[id] = true
end

local pendingBags, requestedItems = {}, {}
local fullBagScan, bagBatchPending, tooltipHooked
local bankOpen, bankDirty, bankRetry

local function markCarriedBags()
    fullBagScan = true
    for bag in pairs(carried) do pendingBags[bag] = true end
end

local function indexCharacters()
    wipe(characters)
    for _, record in pairs(db.characters) do characters[#characters + 1] = record end
    table.sort(characters, function(a, b) return a.name < b.name end)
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

local function updateMoney()
    local amount = GetMoney()
    if not issecretvalue(amount) and type(amount) == "number" then current.money = amount end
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

local function scan()
    events:SetScript("OnUpdate", nil)
    -- Before batch end, only a full scan can include both sides of a bag transfer.
    if next(pendingBags) and (fullBagScan or not bagBatchPending) then
        local backpack = C_Container.GetContainerNumSlots(Enum.BagIndex.Backpack)
        local bags
        if not issecretvalue(backpack) and backpack and backpack > 0 then
            bags = readContainers(pendingBags)
        end
        current.bagsUnverified = not bags or nil
        if bags then
            for bag, counts in pairs(bags) do current.bags[bag] = counts end
            fullBagScan = false
            if not bagBatchPending then wipe(pendingBags) end
        end
    end
    scanBank()
end

local function refreshCharacter()
    local guid = UnitGUID("player")
    local name, surname = UnitName("player")
    local realm = GetRealmName()
    if issecretvalue(guid) or issecretvalue(name) or issecretvalue(surname) or issecretvalue(realm)
        or not guid or not name or name == "" or not realm or realm == "" then return end
    if RegionalUniqueNamesEnabled() and surname and surname ~= "" then
        name = name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
    end
    name = name .. " - " .. realm
    current = db.characters[guid] or { bags = {} }
    db.characters[guid] = current
    if current.name ~= name then
        current.name = name
        indexCharacters()
    end

    updateMoney()
    current.bagsUnverified = true
    markCarriedBags()
    stopBankRetry()
    bankOpen = C_PlayerInteractionManager.IsInteractingWithNpcOfType(Enum.PlayerInteractionType.Banker)
    bankDirty = bankOpen
    events:SetScript("OnUpdate", scan)
end

events:SetScript("OnEvent", function(_, event, arg, success)
    if event == "PLAYER_ENTERING_WORLD" or (event == "PLAYER_REGEN_ENABLED" and not current) then
        refreshCharacter()
        return
    end
    if not current then return end
    if event == "PLAYER_MONEY" then
        updateMoney()
        return
    elseif event == "PLAYER_LOGOUT" then
        updateMoney()
        markCarriedBags()
        scan()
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

local function addItemTooltip(tooltip, data)
    if not db.enabled or (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) or tooltip:IsForbidden()
        or issecretvalue(data) or not data or not canaccesstable(data) then return end
    local primary = tooltip:GetPrimaryTooltipData()
    if issecretvalue(primary) or primary ~= data then return end
    local id = data.id
    if issecretvalue(id) or type(id) ~= "number" then return end
    local listed = false
    for _, record in ipairs(characters) do
        local bags = countItem(record.bags, id)
        -- Preserve older bank totals until this character's next successful bank scan.
        local bank
        if record.bankTabs then bank = countItem(record.bankTabs, id)
        elseif record.bank then bank = record.bank[id] or 0 end
        if bags > 0 or (bank and bank > 0) then
            if not listed then
                tooltip:AddLine(L.CHARACTER_INVENTORY)
                listed = true
            end
            local bagText = L.BAGS_NOT_RECORDED
            if next(record.bags) then
                local format = record == current and not record.bagsUnverified and L.BAG_COUNT or L.LAST_BAG_COUNT
                bagText = format:format(bags)
            end
            local bankText = bank and L.LAST_BANK_COUNT:format(bank) or L.BANK_NOT_RECORDED
            tooltip:AddDoubleLine(record.name, bagText .. "  " .. bankText, 1, 1, 1, 1, 1, 1)
        end
    end
end

function module.ShowGold()
    print(L.CHARACTER_GOLD)
    local total, found = 0, false
    for _, record in ipairs(characters) do
        if record.money then
            print(record.name, C_CurrencyInfo.GetCoinTextureString(record.money))
            total, found = total + record.money, true
        end
    end
    if found then
        print(L.TOTAL, C_CurrencyInfo.GetCoinTextureString(total))
    else
        print(L.NO_INVENTORY_DATA)
    end
end

function module.IsEnabled()
    return db.enabled
end

function module.SetEnabled(enabled)
    db.enabled = enabled
    stopBankRetry()
    events:UnregisterAllEvents()
    events:SetScript("OnUpdate", nil)
    wipe(pendingBags)
    wipe(requestedItems)
    current, bankOpen, bankDirty, fullBagScan, bagBatchPending = nil, false, false, false, false
    if not enabled then return end
    if not tooltipHooked then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addItemTooltip)
        tooltipHooked = true
    end
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_MONEY", "BAG_UPDATE",
        "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BANK_TABS_CHANGED", "PLAYERBANKSLOTS_CHANGED",
        "BAG_CONTAINER_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_LOGOUT" }) do
        events:RegisterEvent(event)
    end
    if IsLoggedIn() then refreshCharacter() end
end

function module.Initialize(saved)
    if type(saved.inventory) ~= "table" then saved.inventory = {} end
    db = saved.inventory
    if type(db.characters) ~= "table" then db.characters = {} end
    if type(db.enabled) ~= "boolean" then db.enabled = module.defaultEnabled end
    for _, record in pairs(db.characters) do
        -- Retire old verification queues; keep the actual counts, names and gold.
        record.bankClosePending, record.bankItemsToVerify, record.bankEndChecks, record.bankUnverified = nil, nil, nil, nil
    end
    indexCharacters()
    module.SetEnabled(db.enabled)
end
