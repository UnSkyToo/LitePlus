local _, ns = ...

local gearScore = {}
ns.GearScore = gearScore

local method = Enum.TooltipComparisonMethod
local MAIN, OFF = 16, 17
-- Flexible weapons start under the main-hand heading until the comparison
-- identifies their actual slot. Two-handers always occupy both slots.
local hands = {
    INVTYPE_WEAPONMAINHAND = { slot = MAIN },
    INVTYPE_WEAPONOFFHAND = { slot = OFF },
    INVTYPE_SHIELD = { slot = OFF },
    INVTYPE_HOLDABLE = { slot = OFF },
    INVTYPE_WEAPON = { slot = MAIN, flexible = true },
    INVTYPE_2HWEAPON = { slot = MAIN, twoHanded = true },
}
gearScore.hands = hands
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

function gearScore.InvalidateEquipment()
    wornPieces = nil
end

function gearScore.HasSkillSet()
    return wornPieces and wornPieces.hasSkillSet
end

local function readItem(link, overrideItemLevel, isCandidate, forFinder)
    if issecretvalue(overrideItemLevel) then return end
    local id, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(link)
    if issecretvalue(id) or issecretvalue(equipLoc) or issecretvalue(classID) or issecretvalue(subclassID) then return end
    if not id or not equipLoc then
        if forFinder then return nil, link end
        return
    end
    if (classID ~= Enum.ItemClass.Weapon and classID ~= Enum.ItemClass.Armor)
        or equipLoc == "" or equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD" then return end
    if isCandidate then
        local usable = C_PlayerInfo.CanUseItem(id)
        if issecretvalue(usable) or not usable then return end
    end
    if overrideItemLevel and overrideItemLevel > 0 then
        local actual = C_Item.GetDetailedItemLevelInfo(link)
        if issecretvalue(actual) or actual ~= overrideItemLevel then return end
    end
    local raw = C_Item.GetItemStats(link)
    -- A cached link can precede its stats. Only the finder schedules a
    -- bounded recheck here; the tooltip's cached-load callback is synchronous.
    if forFinder and not issecretvalue(raw) and raw == nil then return nil, link end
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
    return { id = id, stats = stats, dps = dps, dpsKey = dpsKey, hand = hands[equipLoc], link = link }
end

function gearScore.ReadOffer(link)
    return readItem(link, nil, false, true)
end

local function readComparison(item, forFinder)
    local link = ns.GetTooltipItemLink(item)
    if not link then return end
    local cached = C_Item.IsItemDataCachedByID(link)
    if issecretvalue(cached) then return end
    if not cached then return nil, link end
    return readItem(link, item.overrideItemLevel, false, forFinder)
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

local function score(item, weights, slot)
    local key = slot == OFF and item.dpsKey == "dps" and "ohdps" or item.dpsKey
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

local function scoreChange(new, old)
    if old <= 0 then return nil end
    local percent = (new - old) / old * 100
    -- Equivalent point totals can differ by a floating-point rounding step.
    if math.abs(percent) < 1e-9 then return 0 end
    return percent
end

-- False is an empty slot. Nil means its contents could not be verified.
local function equippedLink(slot)
    local location = ItemLocation:CreateFromEquipmentSlot(slot)
    local exists = C_Item.DoesItemExist(location)
    if issecretvalue(exists) or exists == nil then return end
    if not exists then return false end
    local link = C_Item.GetItemLink(location)
    if issecretvalue(link) then return end
    if type(link) == "string" and link ~= "" then return link end
    -- The slot can already identify the item while its full link is loading.
    local id = C_Item.GetItemID(location)
    if not issecretvalue(id) and type(id) == "number" and id > 0 then return nil, id end
end

local function otherHand(slot)
    return slot == MAIN and OFF or MAIN
end

-- Blizzard identifies the primary equipped item by GUID or by link.
-- A link shared by both hands cannot place a flexible one-handed swap.
local function equippedHand(item, guid)
    local hand = item.hand
    if not hand then return end
    if not hand.flexible then return hand.slot end
    if guid then
        local location = ItemLocation:CreateFromEquipmentSlot(OFF)
        local exists = C_Item.DoesItemExist(location)
        if issecretvalue(exists) or exists == nil then return end
        if not exists then return MAIN end
        local other = C_Item.GetItemGUID(location)
        if not issecretvalue(other) and other then return guid == other and OFF or MAIN end
        return
    end
    local off, pending = equippedLink(OFF)
    if off == nil then return nil, pending end
    if not off then return MAIN end
    local main, missing = equippedLink(MAIN)
    if main == nil then return nil, missing end
    if main == off then return nil, nil, item.link == main end
    if item.link == main then return MAIN end
    if item.link == off then return OFF end
end

-- Return the candidate's slot and the primary worn item's slot. The paired
-- item, when present, takes the opposite hand on its side of the comparison.
local function comparisonHands(hand, equipped, info, pair, knownSlot)
    local how = info.method
    if how == method.WithBagMainHandItem then return OFF, MAIN end
    if how == method.WithBagOffHandItem then return MAIN, MAIN end
    if knownSlot then return knownSlot, knownSlot end
    if how == method.Single and not hand.flexible then
        return hand.slot, equipped.hand and equipped.hand.twoHanded and MAIN or hand.slot
    end
    if how == method.WithBothHands and pair then
        local other = pair.hand
        if other and not other.flexible then return MAIN, otherHand(other.slot) end
        -- Both identical items contribute once, so their order has no effect.
        if pair.link == equipped.link then return MAIN, MAIN end
    end
    local slot, pending, identical = equippedHand(equipped, info.item.guid)
    if not slot then return nil, nil, pending, identical end
    return how == method.WithBothHands and MAIN or slot, slot
end

local function empty(slot)
    local exists = C_Item.DoesItemExist(ItemLocation:CreateFromEquipmentSlot(slot))
    return not issecretvalue(exists) and exists == false
end

local function oneHandedMain(link)
    local loc = select(4, C_Item.GetItemInfoInstant(link))
    if issecretvalue(loc) then return false end
    if not loc then return false, link end
    local hand = hands[loc]
    return hand and hand.slot == MAIN and not hand.twoHanded
end

local function emptySlot(slot)
    if slot == OFF then
        if not empty(OFF) then return false end
        local main, pending = equippedLink(MAIN)
        if not main then return false, pending end
        return oneHandedMain(main)
    end
    if slot == MAIN then return empty(MAIN) and empty(OFF) end
    return empty(slot) or ((slot == 11 or slot == 13) and empty(slot + 1))
end

-- Higher-level gear may lack a native comparison. Only infer unambiguous
-- replacements, including both equipped hands when previewing a two-hander.
local function previewComparison(slot, candidate)
    if slot == 11 or slot == 13 then return end
    local link, pending = equippedLink(slot)
    if not link then return nil, pending end
    local info = { method = method.Single, item = { hyperlink = link } }
    local hand = candidate.hand
    if hand and hand.twoHanded then
        local other, missing = equippedLink(OFF)
        if other == nil then return nil, missing end
        info.method = method.WithBothHands
        info.additionalItems = other and { { hyperlink = other } } or {}
    elseif hand and slot == MAIN then
        local single, missing = oneHandedMain(link)
        if not single then return nil, missing end
        if hand.flexible and equippedLink(OFF) ~= false then return end
    end
    return info
end

local function compare(candidate, guid, overrideItemLevel, class, level, gains, previewSlot, carried)
    local profiles = ns.GearWeights[class]
    if not profiles then return end
    local comparison = guid and { guid = guid } or { hyperlink = candidate.link }
    comparison.overrideItemLevel = overrideItemLevel
    local info = C_TooltipComparison.GetItemComparisonInfo(comparison)
    if issecretvalue(info) then return end
    local knownSlot = not info and previewSlot
    if knownSlot then
        local missing
        info, missing = previewComparison(knownSlot, candidate)
        if missing then return nil, missing end
    end
    if not info then return { noComparison = true } end
    if not readable(info) or issecretvalue(info.method) then return end
    local equipped, pending = readComparison(info.item, gains ~= nil)
    if not equipped then return nil, pending end
    local how, pair = info.method
    if how ~= method.Single then
        if how ~= method.WithBothHands and how ~= method.WithBagMainHandItem and how ~= method.WithBagOffHandItem then return end
        if not readable(info.additionalItems) then return end
        local other = info.additionalItems[1]
        if issecretvalue(other) then return end
        if other then
            pair, pending = readComparison(other, gains ~= nil)
            if not pair then return nil, pending end
        elseif how ~= method.WithBothHands then return end
    end
    local hand = candidate.hand
    local newSlot, oldSlot, identical
    if hand then
        newSlot, oldSlot, pending, identical = comparisonHands(hand, equipped, info, pair, knownSlot)
        if not newSlot and not (carried and identical and hand.flexible and how == method.Single) then
            return nil, gains and pending
        end
    end
    local valid, gained, lost = setChanges(candidate, equipped, pair, how)
    if not valid then return end
    local bracket = level == 60 and 7 or math.ceil(level / 10)
    -- Identical worn links have the same set changes in either hand. A bag
    -- weapon can supply two alternative baselines without assigning an offer.
    if identical then
        local byHand = { [MAIN] = {}, [OFF] = {} }
        for i, profile in ipairs(profiles) do
            local weights = profile[bracket]
            local added = statScore(gained, weights, profile.setCrit)
            local removed = statScore(lost, weights, profile.setCrit)
            for slot, deltas in pairs(byHand) do
                local new = score(candidate, weights, slot) + added
                local old = score(equipped, weights, slot) + removed
                deltas[i] = scoreChange(new, old) == 0 and 0 or new - old
            end
        end
        return { byHand = byHand }
    end
    local changes = { class = class, profiles = profiles }
    if gains then
        changes.bases = {}
        changes.slot = newSlot
        changes.bothHands = how ~= method.Single or (hand and hand.twoHanded) or (equipped.hand and equipped.hand.twoHanded)
    end
    local allEqual = true
    for i, profile in ipairs(profiles) do
        local weights = profile[bracket]
        local new, old = score(candidate, weights, newSlot), score(equipped, weights, oldSlot)
        if pair then
            if how == method.WithBothHands then old = old + score(pair, weights, otherHand(oldSlot))
            else new = new + score(pair, weights, otherHand(newSlot)) end
        end
        new = new + statScore(gained, weights, profile.setCrit)
        old = old + statScore(lost, weights, profile.setCrit)
        changes[i] = scoreChange(new, old)
        if gains then
            gains[i] = changes[i] == 0 and 0 or new - old
            changes.bases[i] = old
        end
        if changes[i] ~= 0 then allEqual = false end
    end
    if gains or not allEqual then return changes end
end

-- The candidate link is already loaded. Return a missing comparison link
-- separately so the caller can load it and retry for the same item.
function gearScore.Compare(link, guid, overrideItemLevel)
    if issecretvalue(link) or not link or issecretvalue(guid) then return end
    local level, class = UnitLevel("player"), select(2, UnitClass("player"))
    if issecretvalue(level) or issecretvalue(class) or not level or level < 1 or level > 60 then return end
    local candidate = readItem(link, overrideItemLevel, true)
    if candidate then return compare(candidate, guid, overrideItemLevel, class, level) end
end

function gearScore.CompareOffer(candidate, class, level, gains, slot, future, carried)
    local changes, pending = compare(candidate, nil, nil, class, level, gains, future and slot, carried)
    if not changes or not changes.noComparison then return changes, pending end
    -- Only the finder scores a confirmed empty slot. There is no percentage baseline.
    local free, missing = emptySlot(slot)
    if not free then return changes, missing end
    local valid, bonus = setChanges(candidate, {})
    if not valid then return changes end
    local bracket = level == 60 and 7 or math.ceil(level / 10)
    for i, profile in ipairs(ns.GearWeights[class]) do
        local weights = profile[bracket]
        gains[i] = score(candidate, weights, slot) + statScore(bonus, weights, profile.setCrit)
    end
    return changes
end
