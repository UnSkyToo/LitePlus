-- Run from the repository root with Lua 5.1. Exercise the actual tooltip callbacks.
-- Raw-field fixtures follow Forever++ ItemStats.KEYS/Normalize at the commit in
-- docs/forever-gear-weights.md; synthetic combinations check accumulation and units.
local ns, items = {}, {}
ns.AuctionPrices = { IsEnabled = function() return false end }
ns.Inventory = { IsEnabled = function() return false end, AddItemTooltip = function() end }
local locale, class, level, shown, worn, rows, onItem, onLevel
local compareMethod, paired = 0, nil
local secret, restricted = {}, {}
local cached, loaded, rebuilds, usable = true, nil, 0, true
local requestedLink
local primaryChecks = 0
local equipment, onEvent, registered, scans = {}, nil, {}, 0
function GetLocale() return locale end
function UnitClass() return class, class end
function UnitLevel() return level end
function issecretvalue(value) return value == secret end
function canaccesstable(value) return value ~= restricted end
function wipe(value) for key in pairs(value) do value[key] = nil end end
function CreateFrame()
    return { SetScript = function(_, _, fn) onEvent = fn end, RegisterUnitEvent = function() end,
        RegisterEvent = function(_, event) registered[event] = true end,
        UnregisterAllEvents = function() wipe(registered) end }
end
Enum = { BagIndex = { Bag_1 = 1 }, ItemClass = { Weapon = 2, Armor = 4 }, ItemWeaponSubclass = { Wand = 19 },
    TooltipDataType = { Item = 0 }, TooltipDataLineType = { ItemName = 22, ItemLevel = 31 },
    TooltipComparisonMethod = { Single = 0, WithBothHands = 1, WithBagMainHandItem = 2, WithBagOffHandItem = 3 } }
local function color(r, g, b) return { r = r, g = g, b = b, GetRGB = function() return r, g, b end } end
NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR = color(1, 0.82, 0), color(1, 1, 1)
LIGHTGRAY_FONT_COLOR, GREEN_FONT_COLOR, RED_FONT_COLOR = color(0.75, 0.75, 0.75), color(0, 1, 0), color(1, 0, 0)
RAID_CLASS_COLORS = {}
TooltipDataProcessor = {
    AddLinePreCall = function(kind) assert(kind ~= Enum.TooltipDataLineType.ItemLevel, "native level must not be intercepted") end,
    AddTooltipPostCall = function(_, callback) onItem = callback end,
    AddLinePostCall = function(kind, callback) if kind == Enum.TooltipDataLineType.ItemLevel then onLevel = callback end end,
}
GameTooltip = {
    IsForbidden = function() return false end, IsShown = function() return true end,
    GetPrimaryTooltipData = function() return shown end,
    GetProcessingTooltipInfo = function() return { tooltipData = shown } end,
    RebuildFromTooltipInfo = function() rebuilds = rebuilds + 1 end,
    AddLine = function(_, text) rows[#rows + 1] = { text } end,
    AddDoubleLine = function(_, left, right, _, _, _, r, g, b) rows[#rows + 1] = { left, right, r, g, b } end,
}
ItemRefTooltip = { IsForbidden = function() return false end, IsShown = function() return false end }
ItemLocation = { CreateFromEquipmentSlot = function(_, slot) return { slot = slot } end }
C_Container = { ContainerIDToInventoryID = function(bag)
    assert(bag == 1)
    scans = scans + 1
    return 20
end }
C_Item = {
    DoesItemExist = function(location) return equipment[location.slot] ~= nil end,
    GetItemID = function(location) return equipment[location.slot] end,
    IsItemDataCachedByID = function(link)
        if link == shown.hyperlink then primaryChecks = primaryChecks + 1 end
        return cached
    end,
    GetDetailedItemLevelInfo = function() return 60 end,
    GetItemInfoInstant = function(link)
        local item = items[link]
        return tonumber(link:match("^item:(%d+)")) or 1, nil, nil, item.slot, nil, item.classID or 4, item.subclassID or 0
    end,
    GetItemStats = function(link) return items[link].stats end,
}
Item = { CreateFromItemLink = function(_, link)
    requestedLink = link
    return { ContinueOnItemLoad = function(_, fn) loaded = fn end }
end }
C_PlayerInfo = { CanUseItem = function() return usable end }
C_TooltipInfo = { GetHyperlink = function() error("Structured stats must not request tooltip text") end }
C_TooltipComparison = { GetItemComparisonInfo = function()
    return { item = worn, method = compareMethod, additionalItems = paired and { paired } or {} }
end }

local function item(link, stats, slot, classID, subclassID)
    local data = { type = 0, hyperlink = link, slot = slot or "INVTYPE_HEAD",
        classID = classID, subclassID = subclassID, stats = stats,
        lines = { { leftText = "Unrecognized wording and punctuation / 未识别的描述" } } }
    items[link] = data
    return data
end

local function show(native)
    rows = {}
    primaryChecks = 0
    if native then
        GameTooltip:AddLine(ITEM_LEVEL:format(60))
        onLevel(GameTooltip)
    end
    onItem(GameTooltip, shown)
    assert(primaryChecks == (ns.ItemTips.IsEnabled() and 1 or 0), "resolve the primary item once per render")
end

local function result(tree, text, native)
    local levelRow = native and 1 or 2
    assert(#rows == levelRow + 4 and rows[levelRow][1] == ITEM_LEVEL:format(60), "one item level and compact spec layout")
    assert(rows[native and 2 or 1][1] == " ", "one spacer before the added details section")
    assert(rows[levelRow + 1][1] == " ", "scores start after a spacer")
    local row = rows[levelRow + tree + 1]
    assert(row[1] == ns.L.GEAR_SPECS[ns.GearWeights[class][tree].name], "spec order")
    assert(row[2] == text, tostring(row[2]) .. " != " .. text)
    return row
end

local function onlyLevel(label, native)
    local levelRow = native and 1 or 2
    assert(#rows == levelRow and rows[levelRow][1] == ITEM_LEVEL:format(60), label .. ": no scores or extra spacer")
end

local function equivalent(label, raw, expected, weights, slot, classID, subclassID)
    local profiles, original = ns.GearWeights[class], {}
    for i, profile in ipairs(profiles) do
        original[i], profile[7] = profile[7], weights
    end
    shown = item("candidate", raw, slot, classID, subclassID)
    worn = item("equipped", expected, slot, classID, subclassID)
    for _, native in ipairs({ false, true }) do
        show(native)
        onlyLevel(label, native)
    end
    -- A missing baseline is distinct from a tie. Keep the other two scores visible.
    profiles[2][7] = {}
    show(false)
    local row = result(1, "0%")
    assert(row[3] == row[4] and row[4] == row[5], label .. " equal color")
    result(2, ns.L.GEAR_NO_BASE)
    for i, profile in ipairs(profiles) do profile[7] = original[i] end
end

local function equip(slots)
    equipment = slots
    assert(registered.PLAYER_EQUIPMENT_CHANGED)
    onEvent(nil, "PLAYER_EQUIPMENT_CHANGED")
end

local function checkConditionalSets()
    local skills = {}
    C_SkillInfo = { GetSkillLineInfoByID = function(id) return skills[id] end }
    class, level = "MAGE", 60
    -- Bloodvine Boots vs Boots of Epiphany, with the vest and leggings already equipped.
    shown = item("item:19684", { ITEM_MOD_INTELLECT_SHORT = 16, ITEM_MOD_HIT_RATING_SHORT = 10,
        ITEM_MOD_SPELL_POWER_SHORT = 19, RESISTANCE0_NAME = 63 }, "INVTYPE_FEET")
    worn = item("item:21600", { ITEM_MOD_INTELLECT_SHORT = 19, ITEM_MOD_SPELL_POWER_SHORT = 34,
        ITEM_MOD_STAMINA_SHORT = 18, RESISTANCE0_NAME = 84 }, "INVTYPE_FEET")
    equip({ [5] = 19682, [7] = 19683, [8] = 21600 })
    show(false)
    result(2, "-3.1%")
    for _, info in ipairs({ { rank = 299 }, secret, restricted, { rank = secret }, {} }) do
        skills[197] = info
        show(false)
        result(2, "-3.1%")
    end
    local before = rebuilds
    skills[197] = { rank = 300 }
    assert(registered.SKILL_LINES_CHANGED)
    onEvent(nil, "SKILL_LINES_CHANGED")
    assert(rebuilds == before + 1)
    show(false)
    result(2, "+45.9%")
    shown, worn = worn, shown
    equip({ [5] = 19682, [7] = 19683, [8] = 19684 })
    show(false)
    result(2, "-31.4%")
    skills[197] = nil
    show(false)
    result(2, "+3.2%")

    -- Blood Tiger Breastplate vs Wicked Leather Armor. The two 1% lines yield 14 rating once.
    class = "ROGUE"
    shown = item("item:19688", { ITEM_MOD_INTELLECT_SHORT = 16, ITEM_MOD_SPIRIT_SHORT = 13,
        ITEM_MOD_STRENGTH_SHORT = 17, ITEM_MOD_STAMINA_SHORT = 17, RESISTANCE0_NAME = 181 }, "INVTYPE_CHEST")
    worn = item("item:15085", { ITEM_MOD_AGILITY_SHORT = 25, ITEM_MOD_STAMINA_SHORT = 7,
        RESISTANCE0_NAME = 156 }, "INVTYPE_CHEST")
    equip({ [3] = 19689, [5] = 15085 })
    show(false)
    result(2, "-59.3%")
    skills[165] = { rank = 300 }
    show(false)
    result(2, "-14.3%")
    shown, worn = worn, shown
    equip({ [3] = 19689, [5] = 19688 })
    show(false)
    result(2, "+16.6%")

    -- Equal necklaces isolate Spirit of Eskhandar's base 1% crit at three pieces.
    local stats = { ITEM_MOD_CRIT_RATING_SHORT = 14 }
    shown = item("item:18205", stats, "INVTYPE_NECK")
    worn = item("plain-neck", stats, "INVTYPE_NECK")
    equip({ [2] = 1, [15] = 18204, [16] = 18203 })
    show(false)
    result(2, "+100%")
    shown, worn = worn, shown
    equip({ [2] = 18205, [15] = 18204, [16] = 18203 })
    show(false)
    result(2, "-50%")
    equip({ [2] = 18205, [15] = 18204, [16] = 18203, [17] = 18202 })
    show(false)
    onlyLevel("four to three Eskhandar pieces keeps the crit bonus")

    -- Isolate the three-piece bonus for different talent trees with equal base items.
    class = "SHAMAN"
    shown = item("item:20056", stats, "INVTYPE_SHOULDER")
    worn = item("plain-shoulders", stats, "INVTYPE_SHOULDER")
    equip({ [6] = 20044, [8] = 20051, [3] = 1 })
    show(false)
    result(1, "+100%")
    result(2, "0%")
    result(3, "+100%")
    before = rebuilds
    onEvent(nil, "SKILL_LINES_CHANGED")
    assert(rebuilds == before, "unrelated skill gains must not rebuild ordinary comparisons")
    shown = item("item:15051", stats, "INVTYPE_SHOULDER")
    equip({ [5] = 15050, [7] = 15052, [3] = 1 })
    show(false)
    onlyLevel("all three trees ignore physical-only set crit")
    class = "WARRIOR"
    show(false)
    result(1, "+200%")
    shown = item("item:19695", { ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 20 }, "INVTYPE_SHOULDER")
    worn = item("defense-shoulders", shown.stats, "INVTYPE_SHOULDER")
    equip({ [5] = 19693, [7] = 19694, [3] = 1 })
    show(false)
    result(3, "0%")
    skills[164] = { rank = 300 }
    show(false)
    result(3, "+100%")
end

local function checkSets()
    class, level = "WARLOCK", 60
    -- Unenchanted item stats from the pinned 71427 game-items.json.
    local mask = item("item:16698", { ITEM_MOD_SPELL_POWER_SHORT = 14, ITEM_MOD_INTELLECT_SHORT = 23,
        ITEM_MOD_SPIRIT_SHORT = 12, ITEM_MOD_STAMINA_SHORT = 15, RESISTANCE0_NAME = 71 })
    local hat = item("item:18727", { ITEM_MOD_SPELL_POWER_SHORT = 30, ITEM_MOD_INTELLECT_SHORT = 10,
        ITEM_MOD_SPIRIT_SHORT = 10, ITEM_MOD_STAMINA_SHORT = 8, RESISTANCE0_NAME = 68 })
    local before = scans
    assert(registered.PLAYER_LOGIN)
    onEvent(nil, "PLAYER_LOGIN")
    shown, worn = mask, hat
    equip({ [1] = 18727, [6] = 16702, [9] = 16703 })
    show(true)
    result(1, "+18.5%", true)
    result(2, "+18.5%", true)
    result(3, "+19.4%", true)
    level = 59
    show(false)
    result(1, "+18.4%")
    assert(scans == before + 1, "reuse the worn set pieces across trees and hovers")

    level = 60
    ns.ItemTips.SetEnabled(false)
    local offer = assert(ns.GearScore.ReadOffer(mask.hyperlink))
    local changes = assert(ns.GearScore.CompareOffer(offer, class, level, {}, 1))
    assert(changes[1] > 0 and scans == before + 2, "Gear Finder rebuilds the worn set cache with tooltip scores off")
    equipment[9] = nil -- Remove the bracers after closing Gear Finder.
    ns.ItemTips.SetEnabled(true)
    show(false)
    result(1, "-34.4%")

    shown, worn = hat, mask
    equip({ [1] = 16698, [6] = 16702, [9] = 16703 })
    show(false)
    result(1, "-15.6%")
    -- A change to the item's own spell power must not hide the lost set bonus.
    mask.stats.ITEM_MOD_SPELL_POWER_SHORT = 15
    show(false)
    result(1, "-17.7%")
    mask.stats.ITEM_MOD_SPELL_POWER_SHORT = 14
    equip({ [1] = 16698, [6] = 16702, [9] = 16703, [8] = 16704 })
    show(false)
    result(1, "+52.6%") -- 4 -> 3 keeps the spell power, proc ignored
    equip({ [1] = 16698, [6] = 16702, [9] = 16703, [8] = 16704, [10] = 16705, [7] = 16699 })
    show(false)
    result(1, "+37.2%") -- 6 -> 5 loses only mp5
    shown = item("item:13390", { ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 15, ITEM_MOD_SPELL_HEALING_DONE_SHORT = 15,
        ITEM_MOD_INTELLECT_SHORT = 25, ITEM_MOD_SPIRIT_SHORT = 10, ITEM_MOD_STAMINA_SHORT = 10, RESISTANCE0_NAME = 70 })
    equip({ [1] = 16698, [6] = 16702, [9] = 16703, [5] = 13388, [8] = 13391 })
    show(false)
    result(1, "+16.1%") -- break Dreadmist and complete The Postmaster
    shown.stats.ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 16
    show(false)
    result(1, "+18.6%") -- use the candidate link's actual damage
    shown = hat
    equip({ [1] = 16698, [6] = 16702, [9] = secret })
    show(false)
    assert(#rows == 2, "a secret equipped ID must not become an empty slot")
    equipment[9] = 16703
    show(false)
    result(1, "-15.6%") -- a partial scan was never cached
    equip({ [1] = 18727 })
    show(false)
    assert(#rows == 2, "stale comparison item must not remove a missing piece")

    class = "WARRIOR"
    local profile = ns.GearWeights.WARRIOR[1]
    local original = profile[7]
    profile[7] = { str = 1, dps = 1, ohdps = 0.5, ap = 1 }
    local ring = item("item:284715", { ITEM_MOD_STRENGTH_SHORT = 4 }, "INVTYPE_FINGER")
    local mate = item("item:284716", { ITEM_MOD_STRENGTH_SHORT = 18 }, "INVTYPE_FINGER")
    local plain = item("plain-ring", { ITEM_MOD_STRENGTH_SHORT = 20 }, "INVTYPE_FINGER")
    shown, worn = mate, plain
    equip({ [11] = 284715, [12] = 1 })
    show(false)
    result(1, "+100%") -- 18 + 22
    shown = ring
    show(false)
    result(1, "-80%") -- second copy is not a second distinct piece
    shown, worn = mate, ring
    equip({ [11] = 284715, [12] = 284715 })
    show(false)
    result(1, "+900%") -- the other copy stays equipped
    equip({ [11] = 284715 })
    show(false)
    result(1, "+350%") -- one piece replaces the other
    ns.ItemTips.SetEnabled(false)
    assert(not registered.PLAYER_EQUIPMENT_CHANGED and not registered.PLAYER_LOGIN)
    equipment[12] = 284715
    ns.ItemTips.SetEnabled(true)
    show(false)
    result(1, "+900%")
    local main = item("item:12940", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20 }, "INVTYPE_WEAPONMAINHAND", 2)
    local off = item("item:12939", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20 }, "INVTYPE_WEAPONOFFHAND", 2)
    local two = item("two-handed", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 80 }, "INVTYPE_2HWEAPON", 2)
    -- Dal'Rend's two pieces: 20 + 10 + 50. Count the set exactly once in either direction.
    equip({ [16] = 12940, [17] = 12939 })
    shown, worn, paired, compareMethod = two, main, off, 1
    show(false)
    result(1, "0%")
    worn, paired = off, main
    show(false)
    result(1, "0%")
    equip({ [16] = 1 })
    shown, worn, paired, compareMethod = off, two, main, 2
    show(false)
    result(1, "0%")
    shown, worn, paired, compareMethod = main, two, off, 3
    show(false)
    result(1, "0%")
    off.stats.ITEM_MOD_ATTACK_POWER_SHORT = 8
    show(false)
    result(1, "+10%") -- include the bag partner's own attack power
    profile[7] = original
    paired, compareMethod = nil, 0
end

assert(loadfile("Core.lua"))("LitePlus", ns)
assert(loadfile("Data/GearWeights.lua"))("LitePlus", ns)
assert(loadfile("Data/GearSets.lua"))("LitePlus", ns)
assert(loadfile("Modules/GearScore.lua"))("LitePlus", ns)
-- Numerical comparisons work before the tooltip renderer or locale is loaded.
class, level = "WARRIOR", 60
shown = item("candidate", { ITEM_MOD_STRENGTH_SHORT = 15 })
worn = item("equipped", { ITEM_MOD_STRENGTH_SHORT = 10 })
do
    local compare = C_TooltipComparison.GetItemComparisonInfo
    local equipped = { guid = "worn", hyperlink = "fallback" }
    C_TooltipComparison.GetItemComparisonInfo = function(input)
        assert(input.guid == "candidate" and not input.hyperlink)
        return { item = equipped, method = Enum.TooltipComparisonMethod.Single }
    end
    C_Item.GetItemLinkByGUID = function(guid) assert(guid == "worn"); return worn.hyperlink end
    local changes = assert(ns.GearScore.Compare(shown.hyperlink, "candidate"))
    assert(changes.class == class and math.abs(changes[1] - 50) < 1e-9 and not loaded)
    equipped.guid = secret
    assert(not ns.GearScore.Compare(shown.hyperlink, "candidate"), "skip a restricted comparison")
    C_TooltipComparison.GetItemComparisonInfo, C_Item.GetItemLinkByGUID = compare, nil
end
assert(ns.GearSets[41].pieces[1] == 12939 and ns.GearSets[41].pieces[2] == 12940, "set membership uses item IDs")
assert(ns.GearSets[185].bonuses[3].ap == 30 and ns.GearSets[185].bonuses[3].dmgheal == 18)
assert(ns.GearSets[124].bonuses[5].expertise == 20 and not ns.GearSets[124].bonuses[3])
assert(ns.GearSets[261].bonuses[3].critRating == 14, "Spirit of Eskhandar grants 1% general crit")
assert(not ns.GearSets[462], "Era-only sets")
for _, client in ipairs({ "zhCN", "enUS", "deDE" }) do
    locale, level, class = client, 60, "PRIEST"
    ITEM_LEVEL = locale == "enUS" and "Item Level %d" or "物品等级 %d"
    assert(loadfile("Locales.lua"))("LitePlus", ns)
    assert(loadfile("Modules/ItemTips.lua"))("LitePlus", ns)
    ns.ItemTips.Initialize({})
    equivalent("floating-point ties", { ITEM_MOD_STRENGTH_SHORT = 25 },
        { ITEM_MOD_ATTACK_POWER_SHORT = 55 }, { str = 2.2, ap = 1 })
    equivalent("spell power adds damage and healing", {
        ITEM_MOD_SPELL_POWER_SHORT = 2, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 3, ITEM_MOD_SPELL_HEALING_DONE_SHORT = 4,
    }, { ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 5, ITEM_MOD_SPELL_HEALING_DONE_SHORT = 6 }, { sp = 1, heal = 2, dmgheal = 3 })
    equivalent("equal damage and healing", { ITEM_MOD_SPELL_POWER_SHORT = 7 },
        { ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 7, ITEM_MOD_SPELL_HEALING_DONE_SHORT = 7 }, { dmgheal = 1 })
    equivalent("healing and damage differ", {
        ITEM_MOD_SPELL_HEALING_DONE_SHORT = 42, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 14,
    }, { ITEM_MOD_INTELLECT_SHORT = 98 }, { sp = 1, heal = 2, int = 1 })
    equivalent("mana regeneration alias", { ITEM_MOD_POWER_REGEN0_SHORT = 5 },
        { ITEM_MOD_MANA_REGENERATION_SHORT = 5 }, { mp5 = 1 })
    equivalent("mana regeneration contributions", { ITEM_MOD_POWER_REGEN0_SHORT = 2, ITEM_MOD_MANA_REGENERATION_SHORT = 3 },
        { ITEM_MOD_MANA_REGENERATION_SHORT = 5 }, { mp5 = 1 })
    equivalent("armor contributions", { RESISTANCE0_NAME = 34, ITEM_MOD_EXTRA_ARMOR_SHORT = 6 },
        { RESISTANCE0_NAME = 40 }, { armor = 1 })
    equivalent("zero base armor", { RESISTANCE0_NAME = 0, ITEM_MOD_EXTRA_ARMOR_SHORT = 6 },
        { RESISTANCE0_NAME = 6 }, { armor = 1 })
    equivalent("API shield block", { ITEM_MOD_BLOCK_VALUE_SHORT = 66 },
        { ITEM_MOD_BLOCK_VALUE_SHORT = 66 }, { blockValue = 1 }, "INVTYPE_SHIELD")
    equivalent("rating points stay points", {
        ITEM_MOD_HIT_RATING_SHORT = 10, ITEM_MOD_CRIT_RATING_SHORT = 14, ITEM_MOD_EXPERTISE_RATING_SHORT = 10,
        ITEM_MOD_HASTE_RATING_SHORT = 10, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 7,
        ITEM_MOD_DODGE_RATING_SHORT = 12, ITEM_MOD_PARRY_RATING_SHORT = 15, ITEM_MOD_BLOCK_RATING_SHORT = 5,
    }, { ITEM_MOD_STRENGTH_SHORT = 83 },
        { hitRating = 1, critRating = 1, expertise = 1, haste = 1, defense = 1, dodgeRating = 1,
            parryRating = 1, blockRating = 1, str = 1 })
    equivalent("independent school damage", {
        ITEM_MOD_SPELL_POWER_SHORT = 3, ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = 5, ITEM_MOD_FROST_DAMAGE_DONE_SHORT = 9,
    }, { ITEM_MOD_INTELLECT_SHORT = 22 }, { dmgheal = 1, spFire = 2, spFrost = 1, int = 1 })
    for _, weapon in ipairs({ { "INVTYPE_WEAPONMAINHAND", 0, "dps" }, { "INVTYPE_RANGED", 2, "rdps" },
        { "INVTYPE_RANGEDRIGHT", 19, "wand" } }) do
        equivalent("API weapon DPS", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 9 },
            { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 5, ITEM_MOD_STRENGTH_SHORT = 4 },
            { [weapon[3]] = 1, str = 1 }, weapon[1], 2, weapon[2])
    end
    -- All weapon coefficients are nonzero to catch adding DPS through two paths.
    equivalent("ranged DPS is counted once", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 9 },
        { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 5, ITEM_MOD_STRENGTH_SHORT = 36 },
        { dps = 2, ohdps = 0.5, rdps = 9, wand = 13, str = 1 }, "INVTYPE_RANGED", 2, 2)
    equivalent("wand DPS is counted once", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 9 },
        { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 5, ITEM_MOD_STRENGTH_SHORT = 52 },
        { dps = 2, ohdps = 0.5, rdps = 9, wand = 13, str = 1 }, "INVTYPE_RANGEDRIGHT", 2, 19)

    local profile = ns.GearWeights.PRIEST[1]
    local original = profile[7]
    profile[7] = { str = 1, dps = 2, ohdps = 0.5 }
    local main = item("main", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10, ITEM_MOD_STRENGTH_SHORT = 4 },
        "INVTYPE_WEAPONMAINHAND", 2)
    local off = item("off", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 8, ITEM_MOD_STRENGTH_SHORT = 2 },
        "INVTYPE_WEAPONOFFHAND", 2)
    local two = item("two", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 12, ITEM_MOD_STRENGTH_SHORT = 6 },
        "INVTYPE_2HWEAPON", 2)
    -- Main 24 + off 6 = two-handed 30; each hand contributes once.
    shown, worn, paired, compareMethod = two, main, off, 1
    local isCached = C_Item.IsItemDataCachedByID
    for _, missing in ipairs({ main, off }) do
        loaded, requestedLink = nil, nil
        C_Item.IsItemDataCachedByID = function(link) return link ~= missing.hyperlink and isCached(link) end
        local scores, pending = ns.GearScore.Compare(two.hyperlink)
        assert(not scores and pending == missing.hyperlink and not loaded, "scoring leaves loading to ItemTips")
        show(false)
        onlyLevel("uncached comparison")
        assert(loaded and requestedLink == pending)
        C_Item.IsItemDataCachedByID = isCached
        local before = rebuilds
        if missing == off then shown = main end
        loaded(1, true)
        assert(rebuilds == before + (shown == two and 1 or 0), "only refresh the original tooltip")
        shown = two
    end
    show(false)
    result(1, "0%")
    worn, paired = off, main
    show(false)
    result(1, "0%")
    shown, worn, paired, compareMethod = off, two, main, 2
    show(false)
    result(1, "0%")
    shown, worn, paired, compareMethod = main, two, off, 3
    show(false)
    result(1, "0%")
    shown = off
    worn = item("old-off", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 4 }, "INVTYPE_WEAPONOFFHAND", 2)
    paired, compareMethod = nil, 0
    show(false)
    result(1, "+200%")
    -- A zero off-hand coefficient must remain zero.
    profile[7].ohdps = 0
    worn.stats.ITEM_MOD_STRENGTH_SHORT = 1
    show(false)
    result(1, "+100%")
    profile[7] = original

    class = "WARRIOR"
    shown = item("item:1:bear", { ITEM_MOD_STRENGTH_SHORT = 10 })
    worn = item("item:1:tiger", { ITEM_MOD_STRENGTH_SHORT = 10 })
    shown.lines = restricted
    show(false)
    onlyLevel("identical scored stats")
    shown.stats.ITEM_MOD_STRENGTH_SHORT = 15
    show(false)
    local positive = result(1, "+50%")
    assert(positive[4] > positive[3], "gain is green")
    shown.stats.ITEM_MOD_STRENGTH_SHORT = 5
    show(false)
    local negative = result(1, "-50%")
    assert(negative[3] > negative[4], "loss is red")
    shown.stats.ITEM_MOD_STRENGTH_SHORT = 10.001
    show(false)
    result(1, ns.L.GEAR_SMALL_GAIN)
    shown.stats.ITEM_MOD_STRENGTH_SHORT = 9.999
    show(false)
    result(1, ns.L.GEAR_SMALL_LOSS)
    local fury = ns.GearWeights.WARRIOR[2]
    local previous = fury[7]
    fury[7] = { str = 2.2, ap = 1 }
    shown.stats, worn.stats = { ITEM_MOD_STRENGTH_SHORT = 25 }, { ITEM_MOD_ATTACK_POWER_SHORT = 55 }
    show(false)
    result(2, "0%")
    fury[7] = previous

    for _, bad in ipairs({ secret, restricted, { ITEM_MOD_STRENGTH_SHORT = secret } }) do
        shown.stats = bad
        show(false)
        assert(#rows == 2, "unreadable stats must not produce a score")
    end
    shown.stats = nil
    show(false)
    assert(#rows == 2, "missing API table must not use text instead")
    shown = item("missing-dps", {}, "INVTYPE_WEAPONMAINHAND", 2)
    shown.lines = { { leftText = "装备：+20 攻击强度。" }, { leftText = "(100 damage per second)" } }
    show(false)
    assert(#rows == 2, "missing weapon DPS must not fall back to text")

    shown = item("candidate", { ITEM_MOD_STRENGTH_SHORT = 15 })
    worn = item("equipped", { ITEM_MOD_STRENGTH_SHORT = 10 })
    local compare = C_TooltipComparison.GetItemComparisonInfo
    C_TooltipComparison.GetItemComparisonInfo = function() return nil end
    show(true)
    assert(#rows == 3 and rows[2][1] == " " and rows[3][1] == ns.L.GEAR_NO_COMPARISON)
    C_TooltipComparison.GetItemComparisonInfo = compare
    cached = false
    show(false)
    assert(#rows == 0 and loaded, "pending item data")
    local before = rebuilds
    loaded(1, false)
    assert(rebuilds == before, "failed loads must not start another tooltip request")
    loaded = nil
    show(false)
    assert(loaded, "a new hover can retry the failed item")
    cached = true
    loaded(1, true)
    assert(rebuilds == before + 1, "ready data rebuilds the same tooltip")
    show(false)
    result(1, "+50%")
    checkSets()
    checkConditionalSets()
    ns.ItemTips.SetEnabled(false)
    assert(not registered.SKILL_LINES_CHANGED)
    show(false)
    assert(#rows == 0, "disabled hook")
    ns.ItemTips.Initialize({ showGearScore = false })
    assert(ns.ItemTips.IsEnabled() == false, "saved false")
end
print("Passed API fields, units, set changes, profession gates, crit types, weapon slots, restricted/loading data and tooltip layout in three locales.")
