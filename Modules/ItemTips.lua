local _, ns = ...
local L = ns.L
local module = { defaultEnabled = true }
ns.ItemTips = module

local db, hooked
local waiting = {}
local nativeLevel = {}
local events = CreateFrame("Frame")
local method = Enum.TooltipComparisonMethod
local ranged = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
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


-- A chat link or its equipped comparison can still be loading on the first hover.
local function readyLink(tooltip, primary, source)
    local link = itemLink(source)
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
    Item:CreateFromItemLink(link):ContinueOnItemLoad(function()
        if waiting[tooltip] ~= request then return end
        waiting[tooltip] = nil
        if not db.showGearScore or tooltip:IsForbidden() or not tooltip:IsShown() then return end
        local shown = tooltip:GetPrimaryTooltipData()
        if not issecretvalue(shown) and shown == request.primary then tooltip:RebuildFromTooltipInfo() end
    end)
end

local function readItem(tooltip, primary, comparison, candidateLink)
    local source = comparison or primary
    local link = candidateLink or readyLink(tooltip, primary, source)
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
    return { stats = stats, dps = dps, dpsKey = dpsKey, equipLoc = equipLoc, link = link }
end

local function score(item, weights, offHand)
    local key = offHand and item.dpsKey == "dps" and "ohdps" or item.dpsKey
    local total = (item.dps or 0) * (weights[key] or 0)
    for stat, weight in pairs(weights) do total = total + (item.stats[stat] or 0) * weight end
    return total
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

local function changeText(new, old)
    if old <= 0 then return L.GEAR_NO_BASE, LIGHTGRAY_FONT_COLOR end
    local percent = math.abs((new - old) / old * 100)
    -- Equivalent point totals can differ by a floating-point rounding step.
    if percent < 1e-9 then return "0%", LIGHTGRAY_FONT_COLOR end
    if percent < 0.1 then
        if new > old then return L.GEAR_SMALL_GAIN, GREEN_FONT_COLOR end
        return L.GEAR_SMALL_LOSS, RED_FONT_COLOR
    end
    local amount = ("%.1f"):format(percent):gsub("%.0$", "")
    if new > old then return "+" .. amount .. "%", GREEN_FONT_COLOR end
    return "-" .. amount .. "%", RED_FONT_COLOR
end

local function addItemDetails(tooltip, data, hasLevelLine)
    if not readable(data) or issecretvalue(data.id) or issecretvalue(data.overrideItemLevel) then return end
    local link = readyLink(tooltip, data, data)
    if not link then return end
    if not hasLevelLine then
        local itemLevel = data.overrideItemLevel
        if not itemLevel or itemLevel <= 0 then itemLevel = C_Item.GetDetailedItemLevelInfo(link) end
        if issecretvalue(itemLevel) or type(itemLevel) ~= "number" or itemLevel <= 0 then return end
        tooltip:AddLine(" ")
        tooltip:AddLine(ITEM_LEVEL:format(itemLevel), NORMAL_FONT_COLOR:GetRGB())
    end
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
    local bracket = level == 60 and 7 or math.ceil(level / 10)
    local label = RAID_CLASS_COLORS[class] or HIGHLIGHT_FONT_COLOR
    tooltip:AddLine(" ")
    for _, profile in ipairs(profiles) do
        local new, old = comparisonScores(profile[bracket], candidate, equipped, offHand, pair, how)
        local change, color = changeText(new, old)
        tooltip:AddDoubleLine(L.GEAR_SPECS[profile.name], change, label.r, label.g, label.b, color:GetRGB())
    end
end

local function activeTooltip(tooltip)
    return db.showGearScore and (tooltip == GameTooltip or tooltip == ItemRefTooltip) and not tooltip:IsForbidden()
end

-- The line callback runs only when Blizzard actually draws the level. Append scores
-- there so a native level and the three spec rows stay together, including on rebuild.
local function afterLevelLine(tooltip)
    if not activeTooltip(tooltip) then return end
    local info = tooltip:GetProcessingTooltipInfo()
    if not readable(info) then return end
    local data, primary = info.tooltipData, tooltip:GetPrimaryTooltipData()
    if not readable(data) or issecretvalue(primary) or data ~= primary or issecretvalue(data.type)
        or data.type ~= Enum.TooltipDataType.Item or nativeLevel[tooltip] == data then return end
    nativeLevel[tooltip] = data
    addItemDetails(tooltip, data, true)
end

local function afterItem(tooltip, data)
    if not activeTooltip(tooltip) or not readable(data) then return end
    local primary = tooltip:GetPrimaryTooltipData()
    if issecretvalue(primary) or data ~= primary then return end
    local hasLevelLine = nativeLevel[tooltip] == data
    nativeLevel[tooltip] = nil
    if not hasLevelLine then addItemDetails(tooltip, data, false) end
end

local function refreshTooltips()
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
        if not tip:IsForbidden() and tip:IsShown() then
            local data = tip:GetPrimaryTooltipData()
            if readable(data) and not issecretvalue(data.type) and data.type == Enum.TooltipDataType.Item then
                tip:RebuildFromTooltipInfo()
            end
        end
    end
end

events:SetScript("OnEvent", refreshTooltips)

function module.IsEnabled()
    return db.showGearScore
end

function module.SetEnabled(enabled)
    local changed = db.showGearScore ~= enabled
    db.showGearScore = enabled
    if enabled and not hooked then
        TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.ItemLevel, afterLevelLine)
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, afterItem)
        hooked = true
    end
    if enabled then
        events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        events:RegisterUnitEvent("UNIT_LEVEL", "player")
    else
        events:UnregisterAllEvents()
        wipe(waiting)
        wipe(nativeLevel)
    end
    if changed then refreshTooltips() end
end

function module.Initialize(saved)
    db = saved
    -- Reuse the original score checkbox preference for the whole tooltip module.
    if db.showGearScore == nil then db.showGearScore = module.defaultEnabled end
    module.SetEnabled(db.showGearScore)
end
