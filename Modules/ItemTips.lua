local _, ns = ...
local L = ns.L
local module = { defaultEnabled = true }
ns.ItemTips = module

local db, hooked, pricesActive
local waiting = {}
local rendering = {}
local events = CreateFrame("Frame")
local method = Enum.TooltipComparisonMethod
local ranged = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
local wornPieces
local setByItem = {}
for _, set in pairs(ns.GearSets or {}) do
    for _, id in ipairs(set.pieces) do setByItem[id] = set end
end

-- Forever++ ItemStats.KEYS/Normalize supplies the native field mapping (see NOTICES.txt).
-- wow-mcp weights use rating points, so retain the API's numeric units.
local statKeys = {
    ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int", ITEM_MOD_SPIRIT_SHORT = "spi", ITEM_MOD_ATTACK_POWER_SHORT = "ap",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap", ITEM_MOD_MANA_REGENERATION_SHORT = "mp5",
    ITEM_MOD_POWER_REGEN0_SHORT = "mp5",
    ITEM_MOD_HIT_RATING_SHORT = "hitRating", ITEM_MOD_CRIT_RATING_SHORT = "critRating",
    ITEM_MOD_HASTE_RATING_SHORT = "haste", ITEM_MOD_EXPERTISE_RATING_SHORT = "expertise",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defense", ITEM_MOD_DODGE_RATING_SHORT = "dodgeRating",
    ITEM_MOD_PARRY_RATING_SHORT = "parryRating", ITEM_MOD_BLOCK_RATING_SHORT = "blockRating",
    ITEM_MOD_BLOCK_VALUE_SHORT = "blockValue",
    ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = "spArcane", ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "spFire",
    ITEM_MOD_FROST_DAMAGE_DONE_SHORT = "spFrost", ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = "spHoly",
    ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = "spNature", ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = "spShadow",
    RESISTANCE0_NAME = "armor", ITEM_MOD_EXTRA_ARMOR_SHORT = "armor",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "sp", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
}

local function readable(value)
    return not issecretvalue(value) and type(value) == "table" and canaccesstable(value)
end

local function itemLink(item)
    if not readable(item) or issecretvalue(item.guid) or issecretvalue(item.hyperlink) then return end
    local link
    if item.guid then link = C_Item.GetItemLinkByGUID(item.guid) end
    if issecretvalue(link) then return end
    if not link then link = item.hyperlink end
    if not issecretvalue(link) and type(link) == "string" and link ~= "" then return link end
end

-- Recipe chat and browse tips may link their crafted item in tooltip data.
local function sourceItem(info)
    if not readable(info) or issecretvalue(info.getterName) or not readable(info.getterArgs) then return end
    local arg = info.getterArgs[1]
    if issecretvalue(arg) then return end
    if info.getterName == "GetHyperlink" and type(arg) == "string" then
        local id = C_Item.GetItemInfoInstant(arg)
        if issecretvalue(id) or (type(id) == "number" and id > 0) then return id, arg end
    elseif info.getterName == "GetItemKey" and type(arg) == "number" and arg > 0 then
        return arg
    end
end

-- A chat link or its equipped comparison can still be loading on the first hover.
local function readyLink(tooltip, primary, link)
    if not link then return end
    local cached = C_Item.IsItemDataCachedByID(link)
    if issecretvalue(cached) then return end
    if cached then return link end
    local request = waiting[tooltip]
    if request and request.link == link then
        request.primary = primary
        return
    end
    request = { link = link, primary = primary }
    waiting[tooltip] = request
    Item:CreateFromItemLink(link):ContinueOnItemLoad(function(_, success)
        if waiting[tooltip] ~= request then return end
        waiting[tooltip] = nil
        -- Forever also runs item callbacks on failure. Rebuilding would request the same link again.
        if issecretvalue(success) or not success then return end
        if not (db.showGearScore or ns.AuctionPrices.IsEnabled()) or tooltip:IsForbidden() or not tooltip:IsShown() then return end
        local shown = tooltip:GetPrimaryTooltipData()
        if not issecretvalue(shown) and shown == request.primary then tooltip:RebuildFromTooltipInfo() end
    end)
end

-- Share the resolved item only for the duration of this tooltip's line callbacks.
local function primaryItem(tooltip, data)
    local item = rendering[tooltip]
    if item and item.data == data then return item end
    item = { data = data }
    rendering[tooltip] = item
    local id, original = sourceItem(tooltip:GetProcessingTooltipInfo())
    if issecretvalue(id) or issecretvalue(data.id) then return item end
    item.id = id or data.id
    if not db.showGearScore and not pricesActive then return item end
    local link = itemLink(data)
    if not link then return item end
    if original then
        link = original
    elseif id then
        local linkID = C_Item.GetItemInfoInstant(link)
        if issecretvalue(linkID) then return item end
        if linkID ~= id then link = "item:" .. id end
    end
    item.link = readyLink(tooltip, data, link)
    return item
end

local function readItem(tooltip, primary, comparison, candidateLink)
    local source = comparison or primary
    local link = candidateLink or readyLink(tooltip, primary, itemLink(source))
    if not link or issecretvalue(source.overrideItemLevel) then return end
    local id, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(link)
    if issecretvalue(id) or not id or issecretvalue(equipLoc) or issecretvalue(classID) or issecretvalue(subclassID)
        or not equipLoc or (classID ~= Enum.ItemClass.Weapon and classID ~= Enum.ItemClass.Armor)
        or equipLoc == "" or equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD" then return end
    if not comparison then
        local usable = C_PlayerInfo.CanUseItem(id)
        if issecretvalue(usable) or not usable then return end
    end
    if source.overrideItemLevel and source.overrideItemLevel > 0 then
        local actual = C_Item.GetDetailedItemLevelInfo(link)
        if issecretvalue(actual) or actual ~= source.overrideItemLevel then return end
    end
    local raw = C_Item.GetItemStats(link)
    if not readable(raw) then return end
    local stats = {}
    for key, value in pairs(raw) do
        if issecretvalue(key) or issecretvalue(value) or type(value) ~= "number" then return end
        local stat = statKeys[key]
        if stat then stats[stat] = (stats[stat] or 0) + value end
    end
    local power = raw.ITEM_MOD_SPELL_POWER_SHORT
    if power then
        stats.sp = (stats.sp or 0) + power
        stats.heal = (stats.heal or 0) + power
    end
    if stats.sp == stats.heal then
        stats.dmgheal, stats.sp, stats.heal = stats.sp, nil, nil
    end
    local weapon = classID == Enum.ItemClass.Weapon
    local dps = raw.ITEM_MOD_DAMAGE_PER_SECOND_SHORT
    -- Missing weapon DPS must not turn a weapon into a zero-DPS item.
    if weapon and not dps then return end
    local dpsKey = "dps"
    if subclassID == Enum.ItemWeaponSubclass.Wand and weapon then dpsKey = "wand"
    elseif ranged[equipLoc] then dpsKey = "rdps" end
    return { id = id, stats = stats, dps = dps, dpsKey = dpsKey, equipLoc = equipLoc, link = link }
end

local function statScore(stats, weights, setCrit)
    if not stats then return 0 end
    local total = 0
    for stat, amount in pairs(stats) do
        local key = stat == setCrit and "critRating" or stat
        total = total + amount * (weights[key] or 0)
    end
    return total
end

local function score(item, weights, offHand)
    local key = offHand and item.dpsKey == "dps" and "ohdps" or item.dpsKey
    return (item.dps or 0) * (weights[key] or 0) + statScore(item.stats, weights)
end

-- Build lazily on the first set comparison after login or a gear change.
-- Keep the copy count so replacing one of two identical rings leaves one piece.
local function equippedPieces()
    if wornPieces then return wornPieces end
    local firstBag = C_Container.ContainerIDToInventoryID(Enum.BagIndex.Bag_1)
    if issecretvalue(firstBag) or not firstBag then return end
    local pieces = {}
    for slot = 1, firstBag - 1 do
        local location = ItemLocation:CreateFromEquipmentSlot(slot)
        local exists = C_Item.DoesItemExist(location)
        if issecretvalue(exists) or exists == nil then return end
        if exists then
            local id = C_Item.GetItemID(location)
            if issecretvalue(id) or not id or id <= 0 then return end
            local set = setByItem[id]
            if set then
                pieces[id] = (pieces[id] or 0) + 1
                if set.skill then pieces.hasSkillSet = true end
            end
        end
    end
    wornPieces = pieces
    return pieces
end

local function addBonus(total, bonus)
    total = total or {}
    for stat, value in pairs(bonus) do total[stat] = (total[stat] or 0) + value end
    return total
end

local function meetsSetSkill(skill)
    if not skill then return true end
    local info = C_SkillInfo.GetSkillLineInfoByID(skill[1])
    if not readable(info) then return false end
    local rank = info.rank
    return not issecretvalue(rank) and type(rank) == "number" and rank >= skill[2]
end

local function setChanges(candidate, equipped, pair, how)
    local incoming, outgoing, other = setByItem[candidate.id], setByItem[equipped.id], pair and setByItem[pair.id]
    if not incoming and not outgoing and not other then return true end
    local worn = equippedPieces()
    if not worn then return end
    local affected = {}
    if incoming then affected[incoming] = true end
    if outgoing then affected[outgoing] = true end
    if other then affected[other] = true end

    -- Blizzard supplies the other equipped hand for a two-hander, or the
    -- other bag item when comparing two one-handed items to a two-hander.
    local remove = how == method.WithBothHands and pair and pair.id
    local add = how ~= method.WithBothHands and pair and pair.id
    local gained, lost
    for set in pairs(affected) do
        local before, after = 0, 0
        for _, id in ipairs(set.pieces) do
            local copies = worn[id] or 0
            if copies > 0 then before = before + 1 end
            if id == equipped.id then copies = copies - 1 end
            if id == remove then copies = copies - 1 end
            if copies < 0 then return end
            if copies > 0 or id == candidate.id or id == add then after = after + 1 end
        end
        for count, bonus in pairs(set.bonuses) do
            if (before >= count) ~= (after >= count) and meetsSetSkill(set.skill) then
                if after > before then gained = addBonus(gained, bonus)
                else lost = addBonus(lost, bonus) end
            end
        end
    end
    return true, gained, lost
end

local function offHandEquipped(item, guid)
    if item.equipLoc == "INVTYPE_WEAPONOFFHAND" or item.equipLoc == "INVTYPE_SHIELD"
        or item.equipLoc == "INVTYPE_HOLDABLE" then return true end
    if item.equipLoc ~= "INVTYPE_WEAPON" then return false end
    local offHand = ItemLocation:CreateFromEquipmentSlot(INVSLOT_OFFHAND)
    local exists = C_Item.DoesItemExist(offHand)
    if issecretvalue(exists) then return nil end
    if not exists then return false end
    if guid then
        local equipped = C_Item.GetItemGUID(offHand)
        if not issecretvalue(equipped) and equipped then return guid == equipped end
    else
        local link = C_Item.GetItemLink(offHand)
        if not issecretvalue(link) and link then return item.link == link end
    end
end

local function comparisonScores(weights, candidate, equipped, offHand, pair, how)
    if how == method.WithBothHands then
        return score(candidate, weights), score(equipped, weights, offHand)
            + (pair and score(pair, weights, not offHand) or 0)
    elseif how == method.WithBagMainHandItem or how == method.WithBagOffHandItem then
        local newOffHand = how == method.WithBagMainHandItem
        return score(candidate, weights, newOffHand) + score(pair, weights, not newOffHand), score(equipped, weights)
    end
    return score(candidate, weights, offHand), score(equipped, weights, offHand)
end

local function scoreChange(new, old)
    if old <= 0 then return nil end
    local percent = (new - old) / old * 100
    -- Equivalent point totals can differ by a floating-point rounding step.
    if math.abs(percent) < 1e-9 then return 0 end
    return percent
end

local function changeText(change)
    if change == nil then return L.GEAR_NO_BASE, LIGHTGRAY_FONT_COLOR end
    if change == 0 then return "0%", LIGHTGRAY_FONT_COLOR end
    local percent = math.abs(change)
    if percent < 0.1 then
        if change > 0 then return L.GEAR_SMALL_GAIN, GREEN_FONT_COLOR end
        return L.GEAR_SMALL_LOSS, RED_FONT_COLOR
    end
    local amount = ("%.1f"):format(percent):gsub("%.0$", "")
    if change > 0 then return "+" .. amount .. "%", GREEN_FONT_COLOR end
    return "-" .. amount .. "%", RED_FONT_COLOR
end

local function addItemLevel(tooltip, item, spacer)
    local data, link = item.data, item.link
    if not link or issecretvalue(data.id) or issecretvalue(data.overrideItemLevel) then return end
    local itemLevel = data.overrideItemLevel
    if not itemLevel or itemLevel <= 0 then itemLevel = C_Item.GetDetailedItemLevelInfo(link) end
    if issecretvalue(itemLevel) or type(itemLevel) ~= "number" or itemLevel <= 0 then return end
    if spacer then tooltip:AddLine(" ") end
    tooltip:AddLine(ITEM_LEVEL:format(itemLevel), NORMAL_FONT_COLOR:GetRGB())
    item.hasLevel = true
end

local function addItemScores(tooltip, item)
    local data, link = item.data, item.link
    if not link or issecretvalue(data.id) or issecretvalue(data.overrideItemLevel) then return end
    local level, class = UnitLevel("player"), select(2, UnitClass("player"))
    if issecretvalue(level) or issecretvalue(class) or not level or level < 1 or level > 60 then return end
    local profiles = ns.GearWeights[class]
    if not profiles then return end
    local candidate = readItem(tooltip, data, nil, link)
    if not candidate then return end
    local comparison = data.guid and { guid = data.guid } or { hyperlink = candidate.link }
    comparison.overrideItemLevel = data.overrideItemLevel
    local info = C_TooltipComparison.GetItemComparisonInfo(comparison)
    if issecretvalue(info) then return end
    if not info then
        tooltip:AddLine(" ")
        tooltip:AddLine(L.GEAR_NO_COMPARISON, LIGHTGRAY_FONT_COLOR:GetRGB())
        return
    end
    if not readable(info) or not readable(info.item) or issecretvalue(info.method) then return end
    local equipped = readItem(tooltip, data, info.item)
    if not equipped then return end
    local offHand = offHandEquipped(equipped, info.item.guid)
    if offHand == nil then return end
    local how, pair = info.method
    if how ~= method.Single then
        if how ~= method.WithBothHands and how ~= method.WithBagMainHandItem and how ~= method.WithBagOffHandItem then return end
        if not readable(info.additionalItems) then return end
        local other = info.additionalItems[1]
        if issecretvalue(other) then return end
        if other then
            pair = readItem(tooltip, data, other)
            if not pair then return end
        elseif how ~= method.WithBothHands then return end
    end
    local valid, gained, lost = setChanges(candidate, equipped, pair, how)
    if not valid then return end
    local bracket = level == 60 and 7 or math.ceil(level / 10)
    local changes, allEqual = {}, true
    for i, profile in ipairs(profiles) do
        local weights = profile[bracket]
        local new, old = comparisonScores(weights, candidate, equipped, offHand, pair, how)
        changes[i] = scoreChange(new + statScore(gained, weights, profile.setCrit),
            old + statScore(lost, weights, profile.setCrit))
        if changes[i] ~= 0 then allEqual = false end
    end
    if allEqual then return end

    local label = RAID_CLASS_COLORS[class] or HIGHLIGHT_FONT_COLOR
    tooltip:AddLine(" ")
    for i, profile in ipairs(profiles) do
        local text, color = changeText(changes[i])
        tooltip:AddDoubleLine(L.GEAR_SPECS[profile.name], text, label.r, label.g, label.b, color:GetRGB())
    end
end

local function primaryLine(tooltip)
    if (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) or tooltip:IsForbidden() then return end
    local info, data = tooltip:GetProcessingTooltipInfo(), tooltip:GetPrimaryTooltipData()
    if readable(info) and readable(data) and not issecretvalue(info.tooltipData) and info.tooltipData == data
        and not issecretvalue(data.type) and data.type == Enum.TooltipDataType.Item then
        return primaryItem(tooltip, data)
    end
end

-- Place a missing level below the native item name, before prices. Look ahead
-- at typed lines so a native level later in the same tooltip remains untouched.
local function afterItemName(tooltip)
    if not db.showGearScore then return end
    local item = primaryLine(tooltip)
    if not item or item.hasLevel or not readable(item.data.lines) then return end
    for _, line in ipairs(item.data.lines) do
        if not readable(line) or issecretvalue(line.type) then return end
        if line.type == Enum.TooltipDataLineType.ItemLevel then return end
    end
    addItemLevel(tooltip, item)
end

local function stackCount(tooltip)
    local info = tooltip:GetProcessingTooltipInfo()
    if not readable(info) or issecretvalue(info.getterName) or not readable(info.getterArgs) then return 1 end
    local args, count = info.getterArgs
    if issecretvalue(args[1]) or issecretvalue(args[2]) then return 1 end
    if info.getterName == "GetBagItem" then
        local item = C_Container.GetContainerItemInfo(args[1], args[2])
        count = readable(item) and item.stackCount
    elseif info.getterName == "GetInventoryItem" then
        count = GetInventoryItemCount(args[1], args[2])
    elseif info.getterName == "GetInboxItem" then
        count = select(4, GetInboxItem(args[1], args[2] or 1))
    elseif info.getterName == "GetSendMailItem" then
        count = select(4, GetSendMailItem(args[1]))
    elseif info.getterName == "GetGuildBankItem" then
        count = select(2, GetGuildBankItemInfo(args[1], args[2]))
    end
    if not issecretvalue(count) and type(count) == "number" and count > 0 then return count end
    return 1
end

local function readPrices(tooltip, item)
    local link = item.link
    if not link or item.count then return end
    local name, _, _, _, _, _, _, _, _, _, vendor, _, _, binding = C_Item.GetItemInfo(link)
    local id = item.id or C_Item.GetItemInfoInstant(link)
    if issecretvalue(name) or type(name) ~= "string" or issecretvalue(id) or not id
        or issecretvalue(vendor) or issecretvalue(binding) then return end
    item.vendor, item.shift = vendor, IsShiftKeyDown()
    item.count = item.shift and stackCount(tooltip) or 1
    item.canAuction = binding == Enum.ItemBind.None or binding == Enum.ItemBind.OnEquip or binding == Enum.ItemBind.OnUse
    if item.canAuction then item.auction = ns.AuctionPrices.GetPrice(id, name) end
end

local function beforeVendorPrice(tooltip, lineData)
    if not pricesActive or not readable(lineData) or issecretvalue(lineData.price) or issecretvalue(lineData.maxPrice)
        or (lineData.maxPrice and lineData.maxPrice > 0) then return end
    local item = primaryLine(tooltip)
    if not item then return end
    readPrices(tooltip, item)
    return type(item.vendor) == "number" and item.vendor > 0
end

local function afterVendorPrice(tooltip, lineData)
    if not pricesActive or not readable(lineData) or tooltip.isShopping then return end
    if not issecretvalue(lineData.price) and lineData.price == nil then return end
    local item = primaryLine(tooltip)
    if item then item.nativeVendor = true end
end

local function addPrices(tooltip, item)
    readPrices(tooltip, item)
    local hasVendor = not item.nativeVendor and type(item.vendor) == "number" and item.vendor > 0
    if not hasVendor and not item.canAuction then return end
    tooltip:AddLine(" ")
    local function add(label, amount)
        if item.count > 1 then label = L.AUCTION_STACK:format(label, item.count) end
        local value = amount and GetMoneyString(math.floor(amount * item.count), true) or L.AUCTION_UNKNOWN
        tooltip:AddDoubleLine(label, value, 1, 0.82, 0, 1, 1, 1)
    end
    if hasVendor then add(L.AUCTION_VENDOR, item.vendor) end
    if item.canAuction then
        add(L.AUCTION_PRICE, item.auction and item.auction.price)
        if item.shift and item.auction then
            tooltip:AddLine(L.AUCTION_PRICE_TIME:format(date("%Y-%m-%d %H:%M", item.auction.updated)), 0.75, 0.75, 0.75)
        end
    end
end

-- Observe levels Blizzard draws so the fallback can avoid duplicating them.
local function afterLevelLine(tooltip)
    if not db.showGearScore then return end
    local item = primaryLine(tooltip)
    if item then item.hasLevel = true end
end

local function afterItem(tooltip, data)
    if not db.showGearScore and not pricesActive and not ns.Inventory.IsEnabled() then return end
    if (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) or tooltip:IsForbidden() or not readable(data) then return end
    local primary = tooltip:GetPrimaryTooltipData()
    if issecretvalue(primary) or data ~= primary then return end
    local item = primaryItem(tooltip, data)
    rendering[tooltip] = nil
    if db.showGearScore and not item.hasLevel then addItemLevel(tooltip, item, true) end
    if pricesActive then addPrices(tooltip, item) end
    if db.showGearScore then addItemScores(tooltip, item) end
    ns.Inventory.AddItemTooltip(tooltip, item.id)
end

local function shownItem(tooltip)
    if not tooltip or tooltip:IsForbidden() or not tooltip:IsShown() then return end
    local data = tooltip:GetPrimaryTooltipData()
    if readable(data) and not issecretvalue(data.type) and data.type == Enum.TooltipDataType.Item then return data end
end

function module.GetShownItemID(tooltip)
    local data = shownItem(tooltip)
    if not data or issecretvalue(data.id) then return end
    local id = sourceItem(tooltip:GetPrimaryTooltipInfo())
    if not issecretvalue(id) then return id or data.id end
end

local function refreshChangedItem(tooltip, changed, ...)
    local id = module.GetShownItemID(tooltip)
    if type(id) == "number" and changed(id, ...) then tooltip:RefreshDataNextUpdate() end
end

function module.RefreshChangedItems(changed, ...)
    refreshChangedItem(GameTooltip, changed, ...)
    refreshChangedItem(ItemRefTooltip, changed, ...)
end

local function refreshTooltips()
    if not db then return end
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
        if shownItem(tip) then tip:RebuildFromTooltipInfo() end
    end
end
module.RefreshTooltips = refreshTooltips

events:SetScript("OnEvent", function(_, event, key)
    if event == "PLAYER_LOGIN" or event == "PLAYER_EQUIPMENT_CHANGED" then wornPieces = nil end
    if event == "SKILL_LINES_CHANGED" and not (wornPieces and wornPieces.hasSkillSet) then return end
    if event ~= "MODIFIER_STATE_CHANGED" or key == "LSHIFT" or key == "RSHIFT" then refreshTooltips() end
end)

local function updateHooks()
    pricesActive = ns.AuctionPrices.IsEnabled()
    -- One callback owns the order even if only inventory tracking is enabled.
    if not hooked then
        TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.ItemName, afterItemName)
        TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.ItemLevel, afterLevelLine)
        TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.SellPrice, beforeVendorPrice)
        TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.SellPrice, afterVendorPrice)
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, afterItem)
        hooked = true
    end
    events:UnregisterAllEvents()
    if db.showGearScore then
        events:RegisterEvent("PLAYER_LOGIN")
        events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        events:RegisterEvent("SKILL_LINES_CHANGED")
        events:RegisterUnitEvent("UNIT_LEVEL", "player")
    end
    if pricesActive then events:RegisterEvent("MODIFIER_STATE_CHANGED") end
end

local function priceChanged(id, changed)
    return changed[tostring(id)]
end

function module.RefreshPrices(changed)
    if not db then return end
    if changed then return module.RefreshChangedItems(priceChanged, changed) end
    wipe(rendering)
    if pricesActive ~= ns.AuctionPrices.IsEnabled() then updateHooks() end
    refreshTooltips()
end

function module.IsEnabled()
    return db.showGearScore
end

function module.SetEnabled(enabled)
    local changed = db.showGearScore ~= enabled
    db.showGearScore = enabled
    updateHooks()
    if not enabled then
        wornPieces = nil
        wipe(waiting)
        wipe(rendering)
    end
    if changed then refreshTooltips() end
end

function module.Initialize(saved)
    db = saved
    -- Reuse the original score checkbox preference for the whole tooltip module.
    if type(db.showGearScore) ~= "boolean" then db.showGearScore = module.defaultEnabled end
    module.SetEnabled(db.showGearScore)
end
