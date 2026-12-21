-- Run from the repository root with Lua 5.1. No game connection or saved data.
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")
local timers, tick, drain = clock.pending, clock.tick, clock.advance
local ns = {}
local combat, throttled, active = false, false, true
local snapshot, locale, level = nil, arg[1] or "zhCN", 35
local money = 100000
function InCombatLockdown() return combat end
function GetLocale() return locale end
function UnitLevel() return level end
function GetMoneyString(price) return tostring(price) end
function GetMoney() return money end
function date() return "01-01 12:00" end
function debugprofilestop() return 0 end
local method = { Single = 0, WithBothHands = 1, WithBagMainHandItem = 2, WithBagOffHandItem = 3 }
local lineType = Enum.TooltipDataLineType
Enum.TooltipComparisonMethod = method

-- Native widgets with the handlers used by the finder.
local widget = mock.methods
widget.SetToplevel, widget.EnableMouse, widget.StopMovingOrSizing = noop, noop, noop
function widget:SetPoint(point, x, y) self.points[point] = {x or 0, y or 0} end
function widget:ClearAllPoints() self.points = {} end
function widget:SetParent(parent)
    assert(not self.shown and not next(self.points), "detach hidden content before changing parents")
    self.parent = parent
end
function widget:SetupMenu(build) self.menu = build; self:GenerateMenu() end
function widget:GenerateMenu()
    self.options = {}
    self.menu(self, {CreateRadio = function(_, title, selected, click)
        assert(title and type(selected()) == "boolean")
        self.options[title] = click
    end})
end
function CreateFrame(kind, name, parent, template)
    local f = mock.create(kind, name, parent, template)
    f.points = {}
    if template == "ButtonFrameTemplate" then f.Inset = CreateFrame() end
    return f
end
UIParent, UISpecialFrames, SlashCmdList = CreateFrame(), {}, {}
ButtonFrameTemplate_HidePortrait, ButtonFrameTemplate_HideButtonBar = noop, noop
GameTooltip = { IsOwned = function() return false end }
for q = 1, 5 do _G["ITEM_QUALITY" .. q .. "_DESC"] = "quality" .. q end

local items, cold, loads, reads = {}, {}, {}, 0
local bag, equipment, linkNames = {}, {}, {}
local bagItemID
C_Container = {
    ContainerIDToInventoryID = function(b) return 19+b end,
    GetContainerNumSlots = function(b) return b == 0 and math.max(1, #bag) or 0 end,
    GetContainerItemLink = function(_, slot) return bag[slot] end,
    GetContainerItemID = function() return bagItemID end,
    HasContainerItem = function(_, slot) return bag[slot] ~= nil end,
}
INVSLOT_OFFHAND = 17
local function offer(id, price, strength, agility, required, quality, slot)
    local name, link = "Armor " .. id, "item:" .. id
    local data = { name = name, id = id, link = link, level = required or 30, quality = quality or 2, slot = slot or "INVTYPE_CHEST",
        stats = { ITEM_MOD_STRENGTH_SHORT = strength, ITEM_MOD_AGILITY_SHORT = agility } }
    items[id], items[link] = data, data
    return { id = id, name = name, link = link, price = price }
end
ItemLocation = {CreateFromEquipmentSlot = function(_,slot) return slot end}
C_Item = {
    GetItemInfoInstant = function(ref)
        local i = assert(items[ref])
        return i.id, nil, i.kind or "Cloth", i.slot, 123, i.class or 4, i.subclass or 1
    end,
    GetItemLink = function(slot) return equipment[slot] end,
    GetItemID = function(slot) return equipment[slot] and items[equipment[slot]].id end,
    GetItemNameByID = function(ref) return linkNames[ref] or items[ref].name end,
    DoesItemExist = function(slot) return slot ~= 1 and slot <= 19 end,
    GetItemInfo = function(ref)
        local i = items[ref]
        return i.name, i.link, i.quality, 40, i.level
    end,
    GetItemStats = function(ref) reads = reads + 1; return items[ref].stats end,
    IsItemDataCachedByID = function(ref) return not cold[ref] end,
    RequestLoadItemDataByID = function(ref) loads[ref] = (loads[ref] or 0) + 1 end,
}
C_PlayerInfo = { CanUseItem = function(id) return id ~= 7 end }
local red = {GetRGB = function() return 1, 0.1, 0.1 end}
local tooltipLines = {
    ["item:8"] = {type=lineType.UsageRequirement, leftColor=red, leftText="Requires training"},
}
C_TooltipInfo = { GetHyperlink = function(link)
    return {lines = { {}, tooltipLines[link] or {type=lineType.EquipSlot, isValidItemType=true, isValidInvSlot=true} }}
end }
local old = offer(100, 0, 10, 10)
C_TooltipComparison = {GetItemComparisonInfo = function(input)
    if input.hyperlink == "item:9" then return end
    return {method = method.Single, item = { hyperlink = old.link }}
end}
ns.GearWeights = {WARRIOR = {
    {name="arms", [4]={str=1}, [5]={str=2,agi=1}, [6]={str=1}, [7]={agi=3}},
    {name="fury", [4]={agi=1}, [5]={str=2}, [6]={agi=1}, [7]={str=2}},
    {name="protection", [4]={str=1,agi=1}, [5]={str=1}, [6]={str=1}, [7]={str=1}},
}}
loadAddon(ns, "Core", "Locales", "VendorRejections", "AuctionQuotes", "AuctionSearch", "AuctionPrices",
    "AuctionHelper", "GearScore", "AuctionGear", "GearFinder")
ns.AuctionPrices.IsEnabled = function() return true end
ns.AuctionPrices.GetGearFinder = function() return active end
ns.AuctionPrices.GetGearSnapshot = function() return snapshot end
local gear, ui, L = ns.AuctionGear, ns.GearFinder, ns.L
-- The auction helper owns tab selection and the native search. Its own replay
-- exercises that integration. Here only simulate the resulting page changes.
local embedded, searches, query, searchedOffer = CreateFrame(), 0
function ns.AuctionHelper.ToggleGear(openOnly)
    if not openOnly and LitePlusGearFinder and LitePlusGearFinder:IsShown() then ui.Hide() else ui.Show(embedded) end
end
function ns.AuctionHelper.Search(name, hint, row)
    if throttled then hint:SetText(L.FINDER_BUSY); return end
    searches, query, searchedOffer = searches + 1, name, row
    ui.Hide()
    return true
end
local specs = {L.GEAR_SPECS.arms, L.GEAR_SPECS.fury, L.GEAR_SPECS.protection}
assert(not gear.PreferredSpec(specs))
C_ClassTalents = {GetActiveConfigID = function() return 1 end}
C_Traits = {
    GetConfigInfo = function() return {treeIDs = {23}} end,
    GetGroupDisplayInfoByTreeID = function(tree)
        assert(tree == 23)
        return { {groupID=20, displayName=specs[2]}, {groupID=10, displayName=specs[1]} }
    end,
    GetGroupCurrencyInfo = function(config, ids)
        assert(config == 1 and ids[1] == 20 and ids[2] == 10)
        return { {traitNodeGroupID=10, currencyInfos={{spent=4}}}, {traitNodeGroupID=20, currencyInfos={{spent=12}}} }
    end,
}
assert(gear.PreferredSpec(specs)==2, "talent order may differ from the profile order")
C_ClassTalents.GetActiveConfigID = function() return secret end
assert(not gear.PreferredSpec(specs))
local offers = { offer(1, 80000, 30, 10, 33, 3), offer(2, 10000, 20, 15), offer(3, 1, 11, 40),
    offer(4, 1000, 100, 50, 38), offer(5, 2300, 99, 30), offer(6, 50, 20, 15), offer(7, 5, 90, 10),
    offer(8, 5, 90, 10), offer(9, 200, 5, 0, 20, 2, "INVTYPE_HEAD") }
offers[5].link = nil
offers[6].name = "Unconfirmed variant"
snapshot = {rows=offers, time=42}
local evaluated
gear.Evaluate(snapshot, "WARRIOR", level, noop, function(result) evaluated=result end)
drain()
assert(#evaluated==9 and not evaluated[5].stats and not evaluated[6].stats)
local f = {mode="picks", spec=1}
local result, upgrades = gear.Filter(evaluated, f)
assert(#result==3 and upgrades==4 and result[1].gain==5 and result[1].value and result[1].best)
assert(result[2].name=="Armor 1" and result[2].best and result[2].gain==20 and result[2].changes[1]==200)
assert(result[3].name=="Armor 2" and result[3].value, "tiny upgrades must not win on price alone")
do
    local cheap, n = gear.Filter(evaluated, {mode="cheapest",spec=1})
    assert(#cheap==2 and n==4 and cheap[1].id==9 and cheap[2].id==3,
        "the cheapest positive upgrade in each slot need not meet the best-value cutoff")
    assert(not cheap[2].best and not cheap[2].value)
    cheap = gear.Filter(evaluated, {mode="cheapest",spec=1,minGain=50,slot=5})
    assert(#cheap==1 and cheap[1].id==2, "apply minimum gain before comparing prices")
    assert(#gear.Filter(evaluated, {mode="cheapest",spec=1,minGain=50,slot=5,price=9999})==0)
end
f.slot, f.spec = 5, 2
result = gear.Filter(evaluated, f)
assert(#result==1 and result[1].name=="Armor 3" and result[1].value and result[1].best)
f.mode, f.spec, f.price, f.stat, f.minimum = "usable", 1, 10000, "str", 12
result = gear.Filter(evaluated, f)
assert(#result==1 and result[1].name=="Armor 2" and result[1].best)
assert(#gear.Filter(evaluated, {mode="future", spec=1, minLevel=36, maxLevel=38})==1)
assert(#gear.Filter(evaluated, {mode="all", spec=1, quality=3})==1)
assert(#gear.Filter(evaluated, {mode="all", spec=1, name="armor ["})==0)
assert(#gear.Filter(evaluated, {mode="usable", spec=1})==4, "exclude class, red requirements, level and unconfirmed rolls")
do
    local item = offer(301,100,20,0)
    local function usable(line)
        tooltipLines[item.link] = line
        local result
        gear.Evaluate({rows={item}}, "WARRIOR", level, noop, function(rows) result=rows[1] end)
        drain()
        return result.usable
    end
    assert(usable({type=lineType.None, leftText="Other text", leftColor=red}))
    assert(usable({type=lineType.EquipSlot, isValidItemType=true, isValidInvSlot=true, rightText="Armor", rightColor=red}))
    assert(usable({type=lineType.EquipSlot, isValidItemType=false, isValidInvSlot=true})==false)
    assert(usable({type=lineType.EquipSlot, isValidItemType=true, isValidInvSlot=false})==false)
    assert(usable({type=lineType.EquipSlot, rightText="Armor", rightColor=red})==false)
    assert(usable({type=lineType.EquipSlot, isValidItemType=secret})==nil)
end
do
    local function score(list, playerLevel)
        local output
        gear.Evaluate({rows=list}, "WARRIOR", playerLevel or level, noop, function(r) output=r end)
        drain()
        return output
    end
    local upcoming = offer(51, 1000, 20, 5, 41)
    local cap = offer(52, 2500, 1, 15, 60)
    local cheaper = offer(72, 50, 15, 0, 41)
    local before = reads
    local future = score({cap, upcoming, cheaper})
    local list, n = gear.Filter(future, {mode="future", spec=1, minGain=50})
    assert(n==0 and #list==3 and list[1].name==cheaper.name and list[2].name==upcoming.name and list[3].level==60)
    assert(reads==before and not list[1].stats and not list[1].gains and list[1].link==cheaper.link)
    assert(#gear.Filter(future, {mode="upgrades", spec=1})==0)
    assert(gear.LoadBrowseStats())
    drain()
    list = gear.Filter(future, {mode="future", spec=1, stat="str", minimum=16})
    assert(reads==before+3 and #list==1 and list[1].name==upcoming.name and not list[1].gain)
    assert(not gear.LoadBrowseStats(), "each browsing stat is loaded only once per window")
    assert(score({cap},60)[1].gains[1]==15, "use the PvE weights only once wearable")

    -- A full link can precede both the instant lookup and the item cache.
    local instant = C_Item.GetItemInfoInstant
    local chest = offer(80,0,99,99)
    local link = "|cff1eff00|Hitem:80:0:0:0:0:0:123|h[Armor 80]|h|r"
    items[link] = {id=chest.id,slot="INVTYPE_CHEST",stats=items[old.link].stats}
    local original, waiting = C_TooltipComparison.GetItemComparisonInfo
    C_TooltipComparison.GetItemComparisonInfo = function()
        return {method=method.Single,item={hyperlink=link}}
    end
    cold[link] = true
    C_Item.GetItemInfoInstant = function(ref)
        if ref ~= link then return instant(ref) end
    end
    local delayed
    gear.Evaluate({rows={offers[1],offers[2]}}, "WARRIOR", level, noop, function(r,w) delayed,waiting=r,w end)
    drain()
    assert(waiting and not delayed[1].gains and loads[chest.id]==1, "track the ID in a pending comparison link once")
    cold[link] = nil
    gear.ItemLoaded(chest.id,true); drain(0.15)
    assert(waiting and not delayed[1].gains, "cached data can still lack the equipment type")
    C_Item.GetItemInfoInstant = instant
    drain()
    assert(not waiting and delayed[1].gains[1]==20 and delayed[2].gains[1]==10 and loads[chest.id]==1,
        "the ID identifies the load event, but the equipped variant supplies the stats")
    C_TooltipComparison.GetItemComparisonInfo = original

    -- A late success moves only that ID's deadline. The other ID still gets
    -- its initial check at one second even without a load notification.
    local a, b = offer(87,10,40,0), offer(88,10,35,0)
    cold[a.id], cold[b.id] = true, true
    gear.Evaluate({rows={a,b}}, "WARRIOR", level, noop, function(r,w) delayed,waiting=r,w end)
    drain(0.95)
    gear.ItemLoaded(a.id,true)
    gear.ItemLoaded(a.id,true)
    cold[b.id] = nil
    drain(0.20)
    assert(waiting and not delayed[1].gains and delayed[2].gains[1]==25)
    cold[a.id] = nil
    drain()
    assert(not waiting and delayed[1].gains[1]==30 and loads[a.id]==1 and loads[b.id]==1)

    local high, weak, value = offer(53,1000,30,10), offer(54,900,25,10), offer(55,200,20,10)
    local current = score({weak,value,high})
    list=gear.Filter(current,{mode="upgrades",spec=1})
    assert(#list==3 and list[1].best and list[3].value)
    list=gear.Filter(current,{mode="picks",spec=1,price=900})
    assert(#list==2 and list[1].price==900 and list[2].value)
    assert(#gear.Filter(current,{mode="upgrades",spec=1,minGain=150})==2)
    weak.price, high.price = 200, 200
    current = score({weak, value, high, offer(56, 1, 9, 0)})
    list=gear.Filter(current,{mode="cheapest",spec=1})
    assert(#list==1 and list[1].id==high.id, "skip downgrades and prefer the larger gain for equal prices")
    assert(#gear.Filter(evaluated,{mode="picks",slot=1,spec=1,minGain=50})==1,
        "a confirmed empty slot has points, not a percentage")
end
local pendingOffer = offer(15, 50, 18, 0)
cold[old.link] = true
gear.Evaluate({rows={pendingOffer}}, "WARRIOR", level, noop, function(r) evaluated=r end)
tick()
assert(loads[old.link]==1)
cold[old.link]=nil
drain()
assert(evaluated[1].gains[1]==8, "retry the pending equipped comparison")
items[15].stats.ITEM_MOD_STRENGTH_SHORT = secret
gear.Evaluate({rows={pendingOffer}}, "WARRIOR", level, noop, function(r) evaluated=r end)
drain()
assert(#evaluated==1 and not evaluated[1].gains and not evaluated[1].stats, "never score unreadable stats")

do
    -- The full name can be present on the exact link before GetItemInfo
    -- returns more than the base name. Conflicting rolls must stay unrated.
    local variant = offer(31, 900, 24, 0)
    variant.name = "力量之训练用剑"
    items[31].name, linkNames[variant.link] = "训练用剑", variant.name
    local function compare(list)
        gear.Evaluate({rows=list}, "WARRIOR", level, noop, function(r) evaluated=r end)
        drain()
    end
    compare({variant})
    assert(evaluated[1].link == variant.link and evaluated[1].gains[1] == 14)
    linkNames[variant.link] = "雄鹰之训练用剑"
    compare({variant})
    assert(not evaluated[1].stats and not evaluated[1].link)

    local function weapon(id, loc, dps)
        local item = offer(id, 100, 0, 0, 30, 2, loc)
        items[id].class = Enum.ItemClass.Weapon
        items[id].stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT = dps
        return item
    end
    local weights = ns.GearWeights.WARRIOR[1][4]
    weights.dps, weights.ohdps = 2, 1
    local main = weapon(32, "INVTYPE_WEAPONMAINHAND", 30)
    local off = weapon(33, "INVTYPE_WEAPON", 10)
    local either = weapon(34, "INVTYPE_WEAPON", 20)
    local betterMain = weapon(35, "INVTYPE_WEAPONMAINHAND", 33)
    local two = weapon(36, "INVTYPE_2HWEAPON", 35)
    local shield = offer(37, 200, 5, 0, 30, 2, "INVTYPE_SHIELD")
    local offOnly = weapon(38, "INVTYPE_WEAPONOFFHAND", 7)
    local original, exists = C_TooltipComparison.GetItemComparisonInfo, C_Item.DoesItemExist
    equipment[16], equipment[17] = main.link, off.link
    C_Item.DoesItemExist = function(slot) return equipment[slot] ~= nil end
    C_TooltipComparison.GetItemComparisonInfo = function(ref)
        return {method = method.Single, item = {hyperlink = ref.hyperlink == either.link and off.link or main.link}}
    end
    compare({either, betterMain})
    local function pick(slot)
        return gear.Filter(evaluated, {mode="picks", spec=1, slot=slot})[1]
    end
    assert(pick(16).name == betterMain.name and pick(16).gain == 6)
    assert(pick(17).name == either.name and pick(17).gain == 10, "do not rank an off-hand gain as main hand")
    items[either.id].level = 37
    compare({either})
    assert(evaluated[1].future and not evaluated[1].stats and not evaluated[1].gains)
    items[either.id].level = 30

    local spare = weapon(81, "INVTYPE_WEAPON", 25)
    local native, stats = C_TooltipComparison.GetItemComparisonInfo, items[spare.id].stats
    C_TooltipComparison.GetItemComparisonInfo = function(ref)
        if ref.hyperlink == spare.link then return {method=method.Single,item={hyperlink=off.link}} end
        if ref.hyperlink == offers[1].link then return original(ref) end
        return native(ref)
    end
    bag, items[spare.id].stats = {spare.link}, nil
    compare({either,betterMain,offers[1]})
    assert(not pick(16) and not pick(17) and pick(5), "only hand upgrades should wait for a flexible weapon")
    items[spare.id].stats = stats
    gear.ItemLoaded(spare.id,true); drain()
    assert(pick(16).gain==6 and not pick(17) and evaluated[1].gain==-5, "release the other hand after placement")
    bag = {}

    C_TooltipComparison.GetItemComparisonInfo = function()
        return {method=method.WithBagMainHandItem, item={hyperlink=two.link}, additionalItems={{hyperlink=main.link}}}
    end
    compare({either})
    assert(not pick(16) and pick(17).gain == 10, "the bag partner is main hand, so the offer goes off hand")
    C_TooltipComparison.GetItemComparisonInfo = noop
    local equipped = weapon(82, "INVTYPE_WEAPON", 20)
    local laterMain = weapon(83, "INVTYPE_WEAPONMAINHAND", 22)
    items[equipped.id].stats.ITEM_MOD_STRENGTH_SHORT = 3
    items[laterMain.id].level = 37
    equipment[16], equipment[17] = equipped.link, equipped.link
    do
        -- Same worn links, no GUID. +2 DPS and -3 Strength is +1 in the
        -- main hand and -1 in the off hand. All consumers must agree.
        local comparison = {method=method.Single, item={hyperlink=equipped.link}}
        C_TooltipComparison.GetItemComparisonInfo = function() return comparison end
        local mainOnly = weapon(84, "INVTYPE_WEAPONMAINHAND", 22)
        local secondary = weapon(85, "INVTYPE_WEAPONOFFHAND", 22)
        local flexible = weapon(86, "INVTYPE_WEAPON", 22)
        compare({mainOnly,secondary,laterMain,flexible})
        assert(pick(16).gain==1 and evaluated[2].gain==-1 and not evaluated[3].gain)
        assert(not evaluated[4].gain, "an identical link cannot identify which hand a flexible weapon replaces")
        assert(math.abs(ns.GearScore.Compare(mainOnly.link)[1]-100/43)<1e-8)
        assert(math.abs(ns.GearScore.Compare(secondary.link)[1]+100/23)<1e-8)
        bag = {mainOnly.link}
        compare({mainOnly,laterMain})
        assert(not pick(16) and evaluated[1].gain==0 and not evaluated[2].gain)
        bag = {}
        C_Item.GetItemGUID = function(slot) return slot==17 and "off" or "main" end
        C_Item.GetItemLinkByGUID = function() return equipped.link end
        for _, test in ipairs({{"main",16,1},{"off",17,-1}}) do
            comparison.item.guid = test[1]
            compare({flexible})
            assert(evaluated[1].slot==test[2] and evaluated[1].gains[1]==test[3])
        end
        C_Item.GetItemGUID, C_Item.GetItemLinkByGUID = nil, nil
        comparison.item.guid = nil
        local small, big = weapon(89, "INVTYPE_2HWEAPON", 34), weapon(90, "INVTYPE_2HWEAPON", 40)
        C_TooltipComparison.GetItemComparisonInfo = function(ref)
            if ref.hyperlink == small.link or ref.hyperlink == big.link then
                return {method=method.WithBothHands, item={hyperlink=equipped.link},
                    additionalItems={{hyperlink=equipped.link}}}
            end
            return comparison
        end
        -- Identical worn links. A free weapon gains 7 in main or 2 in off.
        -- A two-hander must beat the better single swap, never their sum.
        bag = {spare.link}
        compare({small,big,mainOnly,secondary,laterMain,flexible})
        assert(pick(16).name==big.name and pick(16).gain==7 and evaluated[1].gain==-5)
        assert(evaluated[3].gain==-6 and evaluated[4].gain==-3)
        assert(not evaluated[5].gain and not evaluated[6].gain and not ns.GearScore.Compare(flexible.link))
        bag = {off.link}
        compare({small})
        assert(pick(16).gain==2, "a weaker bag weapon must not hide a real upgrade")
        bag = {}
        C_TooltipComparison.GetItemComparisonInfo = noop
    end
    local getLink, instant = C_Item.GetItemLink, C_Item.GetItemInfoInstant
    equipment[17] = nil
    C_Item.GetItemInfoInstant = function(ref)
        if ref ~= equipped.link then return instant(ref) end
    end
    compare({shield})
    assert(not evaluated[1].gains and loads[equipped.id]==1)
    C_Item.GetItemInfoInstant = instant
    gear.ItemLoaded(equipped.id,true); drain()
    assert(evaluated[1].gains[1]==5, "a free off hand needs the main-hand type")
    equipment[16] = main.link
    compare({shield, offOnly})
    assert(evaluated[1].gains[1] == 5 and evaluated[2].gains[1] == 7, "confirmed free hand uses off-hand weights")
    C_Item.GetItemLink = noop
    compare({shield})
    assert(not evaluated[1].gains and loads[main.id]==1, "confirm the main hand before scoring a free off hand")
    C_Item.GetItemLink = getLink
    gear.ItemLoaded(main.id,true); drain()
    assert(evaluated[1].gains[1]==5)
    equipment[16] = two.link
    compare({shield})
    assert(not pick(17), "a two-hander occupies the off hand")

    -- 30 + 20 equipped, 60 in bags, 50 + 20 after buying the new main hand.
    weights.dps = 1
    local carried = weapon(73, "INVTYPE_2HWEAPON", 60)
    local upgrade = weapon(74, "INVTYPE_WEAPONMAINHAND", 50)
    local spareMain = weapon(91, "INVTYPE_WEAPONMAINHAND", 40)
    local bigger = weapon(92, "INVTYPE_2HWEAPON", 70)
    local wornShield = offer(75,0,20,0,30,2,"INVTYPE_SHIELD")
    local nextShield = offer(76,10,30,0,30,2,"INVTYPE_SHIELD")
    equipment[16],equipment[17] = main.link,wornShield.link
    C_TooltipComparison.GetItemComparisonInfo = function(ref)
        if ref.hyperlink == carried.link or ref.hyperlink == bigger.link then
            return {method=method.WithBothHands,item={hyperlink=main.link},additionalItems={{hyperlink=wornShield.link}}}
        end
        return {method=method.Single,item={hyperlink=ref.hyperlink==nextShield.link and wornShield.link or main.link}}
    end
    bag = {carried.link}
    compare({upgrade,nextShield})
    local winner = pick(16)
    assert(winner.gain==10 and math.abs(winner.percent-100/6)<1e-8 and not pick(17))
    assert(#gear.Filter(evaluated,{mode="picks",spec=1,minGain=20})==0)
    for _, names in ipairs({{"A","B"},{"B","A"}}) do
        items[spareMain.id].name, items[carried.id].name = names[1], names[2]
        bag = {spareMain.link,carried.link}
        compare({upgrade,bigger})
        local list = gear.Filter(evaluated, {mode="upgrades",spec=1,minGain=20})
        assert(#list==1 and list[1].name==upgrade.name and list[1].percent==25 and list[1].alternative==names[1])
        assert(evaluated[2].alternative==names[2] and math.abs(evaluated[2].percent-100/6)<1e-8)
    end
    items[spareMain.id].name, items[carried.id].name = spareMain.name, carried.name
    bag = {carried.link}
    items[carried.id].stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 80
    compare({upgrade,nextShield})
    assert(not pick(16) and not pick(17), "a free two-hander replaces both hands")
    bag = {nextShield.link}
    compare({carried,upgrade})
    local both = gear.Filter(evaluated,{mode="upgrades",spec=1})
    assert(#both==2 and pick(16) and not pick(17))
    for _, row in ipairs(both) do
        if row.name==carried.name then assert(row.gain==20 and math.abs(row.percent-100/3)<1e-8)
        else assert(row.gain==20 and not row.alternative, "a spare shield does not replace a main hand") end
    end

    -- Level 35 Arms. Both swaps add four main-hand DPS, but subtracting
    -- the worn pair's score leaves a slightly larger floating-point delta.
    weights.dps, weights.ohdps = 16.6081, 8.30405
    local wornMain = weapon(93, "INVTYPE_WEAPONMAINHAND", 20)
    local wornOff = weapon(94, "INVTYPE_WEAPONOFFHAND", 18)
    local bagMain = weapon(95, "INVTYPE_WEAPONMAINHAND", 24)
    local bagTwo = weapon(96, "INVTYPE_2HWEAPON", 33)
    local buy = weapon(97, "INVTYPE_WEAPONMAINHAND", 30)
    equipment[16], equipment[17] = wornMain.link, wornOff.link
    C_TooltipComparison.GetItemComparisonInfo = function(ref)
        if ref.hyperlink == bagTwo.link then
            return {method=method.WithBothHands, item={hyperlink=wornMain.link}, additionalItems={{hyperlink=wornOff.link}}}
        end
        return {method=method.Single, item={hyperlink=wornMain.link}}
    end
    bag = {bagMain.link, bagTwo.link}
    local threshold = {mode="picks", spec=1, minGain=20}
    compare({buy})
    local picks = gear.Filter(evaluated, threshold)
    assert(#picks==1 and picks[1].alternative==bagMain.name and math.abs(picks[1].percent-25)<1e-9,
        "rounding noise must not change a 25% main-hand gain into an 18% gain")
    items[bagTwo.id].stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 33.001
    compare({buy})
    assert(#gear.Filter(evaluated, threshold)==0 and evaluated[1].alternative==bagTwo.name,
        "a genuinely stronger two-hander must still win")
    bag, equipment[16], equipment[17] = {}, nil, nil
    C_TooltipComparison.GetItemComparisonInfo, C_Item.DoesItemExist = original, exists
    weights.dps, weights.ohdps = nil, nil
end

-- Ordinary filters operate on the snapshot without any auction queries.
ui.Refresh(true, false)
ui.Show(embedded)
local panel = LitePlusGearFinder
drain()
assert(panel.parent==embedded and panel.width==772 and panel.height==466 and #UISpecialFrames==0)
assert(not panel.advanced.shown and panel.more.text==L.FINDER_MORE and not LitePlusGearFinderButton)
assert(panel.rows[2].offer.name=="Armor 1")
local before = reads
panel.menus[2].options[L.GEAR_SPECS.fury]()
assert(panel.rows[1].offer.name=="Armor 3" and not panel.rows[2].offer, "the empty head slot gains no Agility")
panel.menus[1].options[L.FINDER_MODES.all]()
local ninth = assert(panel.rows[9].offer)
assert(not panel.next.enabled)
panel.more.scripts.OnClick()
assert(panel.advanced.shown and panel.more.text==L.FINDER_LESS and panel.next.enabled)
assert(panel.rows[8].shown and not panel.rows[9].shown and not panel.rows[9].offer)
assert(panel.list.points.TOPLEFT[2] + panel.rows[8].points.TOPLEFT[2] - panel.rows[8].height == -396)
panel.next.scripts.OnClick()
assert(panel.rows[1].offer==ninth and not panel.rows[2].offer)
ui.Refresh(true, true)
ui.Show(embedded)
assert(panel.rows[1].offer==ninth and panel.status.text:find(L.FINDER_SCANNING,1,true))
ui.Refresh(true, false)
ui.Show(embedded)
drain()
assert(reads==before and panel.rows[1].offer==ninth, "refreshing the active page should not rescore or reset it")
panel.more.scripts.OnClick()
assert(not panel.advanced.shown and panel.rows[9].offer==ninth and not panel.next.enabled)
assert(panel.list.points.TOPLEFT[2] + panel.rows[11].points.TOPLEFT[2] - panel.rows[11].height == -396)
panel.name:SetText("unconfirmed")
drain()
assert(panel.rows[1].offer.name==offers[6].name and not panel.rows[1].offer.link)
panel.name:SetText("")
panel.more.scripts.OnClick()
panel.gold:SetText("bad")
drain()
assert(panel.empty.shown and panel.empty.text==L.FINDER_INVALID)
do
    local more, original = panel.more, GameTooltip
    GameTooltip = CreateFrame("GameTooltip")
    function GameTooltip:IsForbidden() return false end
    function GameTooltip:IsOwned(owner) return self.owner==owner end
    function GameTooltip:SetOwner(owner) self.owner=owner; self:ClearLines() end
    function GameTooltip:Hide() self.owner=nil end
    more.scripts.OnClick()
    more.scripts.OnEnter(more)
    assert(more.text==L.FINDER_CHECK and GameTooltip.lines[1][1]==L.FINDER_CAP)
    more.scripts.OnClick()
    assert(not GameTooltip.owner)
    panel.gold:SetText("0")
    panel.minimum:SetText("500")
    panel.minGain:SetText("0")
    drain()
    more.scripts.OnClick()
    more.scripts.OnEnter(more)
    assert(more.text==L.FINDER_ACTIVE:format(1) and panel.empty.shown)
    assert(GameTooltip.lines[1][1]==L.FINDER_CAP and GameTooltip.lines[2][1]==L.FINDER_NEEDS_STAT)
    more.scripts.OnClick()
    panel.gold:SetText("")
    drain()
    more.scripts.OnClick()
    assert(more.text==L.FINDER_MORE and panel.rows[9].offer==ninth, "a minimum alone cannot filter")
    more.scripts.OnClick()
    panel.minimum:SetText("")
    panel.minLevel:SetText("40")
    panel.maxLevel:SetText("20")
    drain()
    more.scripts.OnClick()
    more.scripts.OnEnter(more)
    assert(more.text==L.FINDER_CHECK and GameTooltip.lines[1][1]==L.FINDER_RANGE)
    more.scripts.OnClick()
    panel.minLevel:SetText("20")
    panel.maxLevel:SetText("40")
    panel.menus[4].options.quality2()
    panel.affordable:SetChecked(true)
    panel.affordable.scripts.OnClick()
    more.scripts.OnClick()
    assert(more.text==L.FINDER_ACTIVE:format(3), "both level bounds count as one range")
    more.scripts.OnClick()
    panel.reset.scripts.OnClick()
    more.scripts.OnClick()
    assert(more.text==L.FINDER_MORE and panel.rows[9].offer==ninth)
    more.scripts.OnClick()
    GameTooltip = original
end
panel.gold:SetText("0.05")
drain()
assert(reads==before and searches==0)
panel.reset.scripts.OnClick()
drain()
assert(panel.gold.text=="" and panel.rows[8].offer and panel.next.enabled)
local target = panel.rows[1]
local expected = target.offer.name
throttled = true
target.scripts.OnClick(target)
assert(searches==0 and panel.shown and panel.hint.text==L.FINDER_BUSY)
throttled = false
before = reads
target.scripts.OnClick(target)
assert(searches==1 and query==expected and not panel.shown)
ui.Show(embedded)
assert(panel.rows[1].offer.name==expected and #timers==0, "the same scan is immediately usable after Buy")
drain()
panel.next.scripts.OnClick()
local last = panel.rows[1]
local lastName = last.offer.name
last.scripts.OnClick(last)
assert(searches==2 and query==lastName and not panel.shown)
ui.Show(embedded)
drain()
assert(reads==before and panel.prev.enabled and panel.rows[1].offer.name==lastName,
    "returning from Buy keeps the same scan page without scoring it again")
ui.Hide()

do
    -- A complete auction visit owns one batch. Switching tabs only defers its list update.
    local list, late = {}, offer(11000,100,30,30)
    for i=1,205 do list[i]=offer(11000+i,100,20,i) end
    list[#list+1], cold[late.id] = late, true
    snapshot = {rows=list,time=60}
    local original, passes = gear.Filter, 0
    gear.Filter = function(...) passes=passes+1; return original(...) end
    before = reads
    ui.Show(embedded)
    tick()
    assert(reads>before and reads<before+2*#list)
    ui.Hide()
    drain()
    assert(reads==before+2*(#list-1) and loads[late.id]==1 and passes==0)
    cold[late.id] = nil
    mock.fire("ITEM_DATA_LOAD_RESULT",late.id,true)
    drain()
    assert(reads==before+2*#list and passes==0, "finish once without filtering the hidden list")
    ui.Show(embedded)
    assert(passes==1 and not panel.status.text:find(L.FINDER_PENDING,1,true))
    panel.next.scripts.OnClick()
    local same = panel.rows[1].offer
    before = reads
    ui.Hide()
    ui.Show(embedded)
    assert(panel.rows[1].offer==same and passes==1 and reads==before and #timers==0)
    mock.fire("BAG_UPDATE_DELAYED")
    ui.Hide()
    ui.Show(embedded)
    drain()
    assert(passes==1 and panel.rows[1].offer==same, "ignore bag notifications without changes")
    panel.name:SetText(late.name)
    ui.Hide()
    drain()
    assert(passes==1, "do not filter a hidden list")
    ui.Show(embedded)
    assert(passes==2 and not panel.prev.enabled and panel.rows[1].offer.id==late.id and reads==before)
    gear.Filter = original
    panel.reset.scripts.OnClick()
    ui.Hide()
end

do
    local current, spare = offer(11401,500,25,25), offer(11402,0,20,20)
    local first = panel.rows[1]
    local function show()
        ui.Show(embedded)
        drain()
    end
    snapshot = {rows={current},time=60}
    show()
    assert(first.offer.gain==15)
    before = reads
    ui.Hide()
    bag = {spare.link}
    mock.fire("BAG_UPDATE_DELAYED")
    drain()
    assert(reads==before and #timers==0)
    ui.Show(embedded)
    assert(not first.offer or first.offer.gain==5, "keep the obsolete comparison off screen")
    drain()
    assert(reads==before+2 and first.offer.gain==5, "score only the new bag alternative")
    panel.affordable:SetChecked(true)
    ui.Hide()
    money = 0
    mock.fire("PLAYER_MONEY")
    show()
    assert(panel.empty.shown and reads==before+2, "budget changes only refilter")
    panel.reset.scripts.OnClick()
    money, bag = 100000, {}
    ui.Hide()
    mock.fire("PLAYER_EQUIPMENT_CHANGED",5)
    assert(not next(panel.events))
    show()
    assert(reads==before+4 and first.offer.gain==15)
    ui.Hide()
    level = 25
    mock.fire("UNIT_LEVEL","player")
    show()
    assert(first.offer.future and not first.offer.gain)
    level = 35
    mock.fire("UNIT_LEVEL","player")
    drain()
    tooltipLines[current.link] = tooltipLines["item:8"]
    mock.fire("SKILL_LINES_CHANGED")
    ui.Hide()
    show()
    assert(first.offer.usable==false, "recheck skills on reopening")
    ui.Hide()
    tooltipLines[current.link] = nil
    mock.fire("SKILL_LINES_CHANGED")
    show()
    assert(first.offer.gain==15)
    ui.Hide()
    before = reads
    ui.Refresh(false,false)
    assert(not next(panel.events))
    ui.Refresh(true,false)
    show()
    assert(reads==before+2, "a new auction visit must compare even the same snapshot afresh")
    ui.Hide()
    ui.Refresh(true,true)
    show()
    assert(reads==before+2 and panel.status.text:find(L.FINDER_SCANNING,1,true))
    ui.Hide()
    snapshot = {rows={spare},time=60}
    ui.Refresh(true,false)
    show()
    assert(first.offer.id==spare.id and reads==before+4, "a new snapshot can have the same timestamp")
    ui.Hide()
    combat = true
    mock.fire("PLAYER_REGEN_DISABLED")
    assert(not next(panel.events))
    combat = false
    show()
    ui.Hide()
    active = false
    ui.Refresh(true,false)
    assert(not next(panel.events))
    active = true
    print("PASS: one comparison per visit, late items, bag changes, budget, skills and visit boundaries")
end

do
    -- Bag 1 is empty. Bag 2 is equipped but initially reports no slots.
    local slots, exists, link = C_Container.GetContainerNumSlots, C_Item.DoesItemExist, C_Container.GetContainerItemLink
    local carried, size = offer(11403,0,40,40), 0
    C_Container.GetContainerNumSlots = function(b) return b==2 and size or slots(b) end
    C_Item.DoesItemExist = function(slot) return slot==21 or exists(slot) end
    C_Container.GetContainerItemLink = function(b, s)
        if b==2 and s==1 then return carried.link end
        return link(b,s)
    end
    snapshot = {rows={offer(11400,100,30,30)},time=60}
    ui.Show(embedded)
    panel.menus[1].options[L.FINDER_MODES.picks]()
    drain()
    assert(not panel.rows[1].offer and panel.status.text:find(L.FINDER_PENDING,1,true),
        "an unreadable equipped bag can contain a better upgrade even with another socket empty")
    before = reads
    ui.Hide()
    size = 8
    ui.Show(embedded)
    drain()
    assert(not panel.rows[1].offer and not panel.status.text:find(L.FINDER_PENDING,1,true) and reads==before+2)
    panel.menus[1].options[L.FINDER_MODES.all]()
    assert(panel.rows[1].offer.alternative==carried.name and panel.rows[1].offer.gain==-10)
    ui.Hide()
    C_Container.GetContainerNumSlots, C_Item.DoesItemExist, C_Container.GetContainerItemLink = slots, exists, link
end

do
    local spare = offer(11406,0,20,20)
    snapshot = {rows={offer(11407,100,25,25)},time=60}
    bag, cold[spare.id] = {spare.link}, true
    ui.Show(embedded)
    drain()
    local stats = items[spare.id].stats
    cold[spare.id], items[spare.id].stats = nil, nil
    mock.fire("ITEM_DATA_LOAD_RESULT",spare.id,true)
    ui.Hide()
    drain()
    items[spare.id].stats = stats -- no second event
    before = reads
    ui.Show(embedded)
    drain()
    assert(panel.rows[1].offer.gain==5 and panel.rows[1].offer.alternative==spare.name)
    assert(reads==before+3 and loads[spare.id]==1, "probe the bag link and score only that alternative")
    ui.Hide()
    bag = {}
end

do
    local item = offer(11404,100,30,30)
    local request = C_Item.RequestLoadItemDataByID
    cold[item.id] = true
    snapshot = {rows={item,item},time=60}
    ui.Show(embedded)
    drain()
    ui.Hide()
    mock.fire("ITEM_DATA_LOAD_RESULT",item.id,false)
    drain()
    assert(loads[item.id]==1 and #timers==0, "do not retry a failed request behind another tab")
    C_Item.RequestLoadItemDataByID = function(ref)
        request(ref)
        cold[ref] = nil
        mock.fire("ITEM_DATA_LOAD_RESULT",ref,true)
    end
    ui.Show(embedded)
    drain()
    assert(loads[item.id]==2 and panel.rows[2].offer.gain==20, "retry one failed ID once for the whole group")
    C_Item.RequestLoadItemDataByID = request
    ui.Hide()

    cold[item.id] = true
    snapshot = {rows={item},time=60}
    ui.Show(embedded)
    drain()
    for i=1,3 do
        mock.fire("ITEM_DATA_LOAD_RESULT",item.id,false)
        ui.Hide()
        ui.Show(embedded)
        drain()
    end
    assert(loads[item.id]==4, "repeated failures must not start a request on every tab switch")
    cold[item.id] = nil
    mock.fire("ITEM_DATA_LOAD_RESULT",item.id,true)
    drain()
    assert(panel.rows[1].offer.gain==20, "a late success still resolves a failed retry")
    ui.Hide()
end

do
    -- A bag weapon can load its name before its stats. Returning to the
    -- tab must not requeue all hand combinations while that link is pending.
    local partner = offer(11405,0,10,10,20,2,"INVTYPE_SHIELD")
    bag, cold[partner.id] = {partner.link}, true
    snapshot = {rows={},time=60}
    for i=1,1000 do
        local item = offer(12000+i,100,30,30,20,2,"INVTYPE_WEAPONMAINHAND")
        items[item.id].class = Enum.ItemClass.Weapon
        items[item.id].stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20
        snapshot.rows[i] = item
    end
    ui.Show(embedded)
    drain()
    local stats = items[partner.id].stats
    cold[partner.id], items[partner.id].stats = nil, nil
    mock.fire("ITEM_DATA_LOAD_RESULT",partner.id,true)
    drain()
    before = reads
    ui.Hide()
    ui.Show(embedded)
    drain()
    assert(reads==before+1 and #timers==0, "probe only the shield without rescoring the 1,000 weapons")
    items[partner.id].stats = stats
    mock.fire("ITEM_DATA_LOAD_RESULT",partner.id,true)
    drain()
    assert(not panel.status.text:find(L.FINDER_PENDING,1,true))
    ui.Hide()
    bag = {}
    print("PASS: delayed bag capacity, bounded load retries and pending weapons across tabs")
end

do
    -- Keep the exact roll on the row even when the search uses the base item.
    local gloves = offer(10110, 10500, 24, 15, 30, 2, "INVTYPE_HAND")
    gloves.name = "野猪之天使手套"
    items[gloves.id].name, linkNames[gloves.link] = "天使手套", gloves.name
    local function checkSearch(expected)
        snapshot = {rows={gloves}, time=61}
        ui.Show(embedded)
        panel.menus[1].options[L.FINDER_MODES.all]()
        drain()
        local row, count = panel.rows[1], searches
        assert(row.name.text==gloves.name and row.offer.link==gloves.link)
        row.scripts.OnClick(row)
        assert(searches==count+1 and query==expected and not panel.shown, "expected Buy search for " .. expected)
        assert(searchedOffer.id==gloves.id and searchedOffer.name==gloves.name and searchedOffer.price==gloves.price)
    end
    checkSearch("天使手套")
    gloves.link = nil
    checkSearch("天使手套")
    linkNames[gloves.id] = secret
    checkSearch(gloves.name)
    linkNames[gloves.id] = nil
    items[gloves.id].name = nil
    checkSearch(gloves.name)
    gloves.name, items[gloves.id].name = "Gloves of the Boar", "Gloves"
    checkSearch("Gloves")
end

local function checkHints(button, first, second)
    local oldTip, oldInfo = GameTooltip, CreateBaseTooltipInfo
    function CreateBaseTooltipInfo(getter, link)
        assert(getter=="GetHyperlink" and link==button.offer.link)
        return {}
    end
    GameTooltip = { IsForbidden=function() return false end, Show=noop }
    function GameTooltip:SetOwner(owner) self.owner=owner end
    function GameTooltip:IsOwned(owner) return owner==self.owner end
    function GameTooltip:ProcessInfo(info) self.info, self.lines=info, {}; return true end
    function GameTooltip:AddLine(text) table.insert(self.lines, text) end
    button.scripts.OnEnter(button)
    assert(#GameTooltip.lines==2)
    GameTooltip:ProcessInfo(GameTooltip.info)
    GameTooltip.info.rebuildPostCall(GameTooltip)
    assert(GameTooltip.lines[1]==first and GameTooltip.lines[2]==second)
    GameTooltip, CreateBaseTooltipInfo = oldTip, oldInfo
end

do
    local sizes, families = {8, 12, 6, 4}, {0, 0, 32, 1}
    local slots, exists = C_Container.GetContainerNumSlots, C_Item.DoesItemExist
    C_Container.GetContainerNumSlots = function(b) return sizes[b] or slots(b) end
    C_Container.GetContainerNumFreeSlots = function(b) return 0, families[b] end
    C_Item.DoesItemExist = function(slot)
        if slot > 19 then return sizes[slot-19] ~= 0 end
        return exists(slot)
    end
    local function container(id, name, capacity, price)
        offer(id, price, 0, 0, 0, 1, "INVTYPE_BAG")
        items[id].name, items[id].capacity = name, capacity
        return {id=id, price=price, bag=true}
    end
    C_TooltipInfo.GetItemByID = function(id)
        if cold[id] then return end
        local text = items[id].capacity .. (locale=="enUS" and " Slot Container" or "格容器")
        return {lines={{}, {leftText="物品等级 35"}, {leftText=text}}}
    end
    local small = container(5763,"红色毛纺包",10,1900)
    local medium = container(10050,"魔纹包",12,4143)
    local large = container(14156,"无底包",20,500000)
    local same = container(5764,"绿色丝质包",12,5000)
    local equal = container(4240,"毛纺包",8,400)
    local chest = offer(6400,200,50,50)
    snapshot = {rows={chest,small,same,medium,large,equal},time=61}
    cold[large.id] = true
    ui.Show(embedded)
    panel.menus[1].options[L.FINDER_MODES.picks]()
    drain()
    local first, second = panel.rows[1], panel.rows[2]
    assert(first.offer.id==chest.id and second.offer.id==medium.id and loads[large.id]==1)
    cold[large.id] = nil
    panel.scripts.OnEvent(panel,"ITEM_DATA_LOAD_RESULT",large.id,true); drain()
    panel.menus[3].options[L.FINDER_SLOTS.bag]()
    assert(first.offer.id==large.id and first.offer.best and first.offer.gain==12)
    assert(second.offer.id==small.id and second.offer.value and second.offer.gain==2,
        "compare cost per extra slot even below the gear score cutoff")
    assert(second.name.text==(locale=="enUS" and "红色毛纺包 (10 slots)" or "红色毛纺包（10格）"))
    assert(second.gain.text:find(locale=="enUS" and "+2 slots" or "+2格",1,true))
    panel.menus[1].options[L.FINDER_MODES.cheapest]()
    assert(first.offer.id==small.id and first.pick.text==(locale=="enUS" and "Lowest cost" or "最低花费") and not second.offer)
    panel.menus[1].options[L.FINDER_MODES.upgrades]()
    assert(second.offer.id==medium.id and second.offer.gain==4 and not panel.rows[4].offer)
    checkHints(second, L.FINDER_BAG_REPLACE:format(8), L.FINDER_BAG_COST:format("1036"))
    families[1] = nil
    mock.fire("BAG_CONTAINER_UPDATE"); drain()
    assert(not first.offer, "wait for the smallest bag's type before quoting a gain")
    ui.Hide()
    families[1] = 0
    ui.Show(embedded); drain()
    assert(second.offer.id==medium.id and second.offer.gain==4)
    panel.name:SetText("绿色"); drain()
    assert(first.offer.id==same.id and first.pick.text==L.FINDER_BOTH, "filter before choosing one bag per size")
    panel.name:SetText(""); panel.gold:SetText("0.42"); drain()
    assert(first.offer.id==medium.id and first.offer.best and second.offer.value)
    sizes[1] = 10
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    assert(first.offer.gain==2 and not second.offer, "capacity changes alone must refresh the picks")
    sizes[1] = 0
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    assert(first.offer.gain==12 and panel.rows[3].offer.id==equal.id, "use an empty slot first")
    checkHints(first, L.FINDER_BAG_EMPTY, L.FINDER_BAG_COST:format("345"))
    sizes[1], families[1], families[2] = 8, 32, 1
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    assert(panel.empty.shown, "never suggest replacing a profession bag or quiver")
    families[1], families[2] = 0, 0
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    first.scripts.OnClick(first)
    assert(query=="魔纹包" and not panel.shown, "search by item name without capacity text")
    ui.Show(embedded); drain()
    panel.reset.scripts.OnClick()
    ui.Hide()
    C_Container.GetContainerNumSlots, C_Item.DoesItemExist = slots, exists
    C_Container.GetContainerNumFreeSlots, C_TooltipInfo.GetItemByID = nil, nil
    print("PASS: general bag sizes, empty slots, per-slot cost, late loads, filters and Buy handoff")
end

do
    -- Browse stats already fetched for a filter survive the trip to Buy.
    local later = {}
    for i=1,24 do later[i]=offer(8000+i,i*100,10,0,45) end
    snapshot = {rows=later, time=62}
    ui.Show(embedded)
    panel.menus[1].options[L.FINDER_MODES.future]()
    panel.menus[5].options[L.FINDER_STATS.str]()
    drain()
    panel.next.scripts.OnClick()
    local first = panel.rows[1]
    local name = first.offer.name
    before = reads
    first.scripts.OnClick(first)
    assert(query==name and not panel.shown)
    ui.Show(embedded)
    drain()
    assert(panel.prev.enabled and panel.rows[1].offer.name==name and reads==before,
        "return to page two without fetching the same stats again")
    panel.minimum:SetText("11"); drain()
    assert(panel.empty.shown)
    panel.reset.scripts.OnClick()
    assert(not panel.prev.enabled and panel.rows[1].offer.name==later[1].name, "manual filters still reset the page")
    ui.Hide()
end

do
    -- Opening recommendations and browsing prices skip higher-level stats.
    local current = offer(110,500,20,1)
    local upcoming = offer(111,250,12,9,45)
    snapshot = {rows={current,upcoming}, time=63}
    before = reads
    ui.Toggle()
    panel.menus[2].options[L.GEAR_SPECS.arms]()
    panel.menus[1].options[L.FINDER_MODES.picks]()
    drain()
    mock.fire("SKILL_LINES_CHANGED")
    drain()
    assert(reads==before+2, "skill changes must not restart scoring in the open finder")
    panel.minGain:SetText("1000"); drain()
    panel.more.scripts.OnClick()
    assert(panel.more.text==L.FINDER_ACTIVE:format(1))
    panel.menus[1].options[L.FINDER_MODES.future]()
    assert(panel.more.text==L.FINDER_MORE, "higher levels ignore minimum gain")
    assert(not panel.minGain.shown and panel.rows[1].offer.link==upcoming.link and reads==before+2)
    assert(panel.rows[1].gain.text==L.FINDER_LATER and panel.rows[1].pick.text=="")
    panel.menus[5].options[L.FINDER_STATS.str]()
    drain()
    assert(panel.rows[1].offer.stats.str==12 and not panel.rows[1].offer.gain and reads==before+3)
    panel.minimum:SetText("13"); drain()
    assert(panel.empty.shown and reads==before+3 and panel.more.text==L.FINDER_ACTIVE:format(1))
    panel.menus[5].options[L.FINDER_ANY]()
    panel.minimum:SetText("")
    panel.menus[1].options[L.FINDER_MODES.picks]()
    assert(panel.minGain.shown and panel.empty.shown and panel.more.text==L.FINDER_ACTIVE:format(1))
    panel.more.scripts.OnClick()
    panel.minGain:SetText(""); drain()
    assert(panel.rows[1].offer.name==current.name)
    level = 45
    panel.scripts.OnEvent(panel,"UNIT_LEVEL","player"); drain()
    panel.menus[1].options[L.FINDER_MODES.upgrades]()
    assert(panel.rows[2].offer.name==upcoming.name and panel.rows[2].offer.gain>0)
    panel.menus[1].options[L.FINDER_MODES.future]()
    assert(panel.empty.shown)
    ui.Toggle()
    level = 35
end

do
    local batch = {}
    for i=1,10 do
        batch[i] = offer(120+i,100,15+i,15+i)
        cold[120+i] = true
    end
    snapshot = {rows=batch, time=63}
    ui.Toggle()
    panel.menus[1].options[L.FINDER_MODES.picks]()
    drain()
    local original, passes = gear.Filter, 0
    gear.Filter = function(...)
        passes = passes + 1
        return original(...)
    end
    before = reads
    for _, item in ipairs(batch) do
        cold[item.id] = nil
        panel.scripts.OnEvent(panel,"ITEM_DATA_LOAD_RESULT",item.id,true)
        drain(0.2)
    end
    drain()
    assert(passes==1 and reads==before+20 and panel.rows[1].offer.name==batch[10].name,
        "ten load events must update the affected rows and refresh the list once")
    gear.Filter = original
    for i=1,3 do cold[batch[i].id] = true end
    panel.scripts.OnEvent(panel,"PLAYER_EQUIPMENT_CHANGED"); drain()
    panel.name:SetText(batch[5].name)
    cold[batch[1].id] = nil
    panel.scripts.OnEvent(panel,"ITEM_DATA_LOAD_RESULT",batch[1].id,true)
    drain(0.2)
    assert(panel.rows[1].offer.name==batch[5].name, "background loads must not postpone a typed search")
    panel.name:SetText("")
    panel.gold:SetText("0.005")
    cold[batch[2].id] = nil
    panel.scripts.OnEvent(panel,"ITEM_DATA_LOAD_RESULT",batch[2].id,true)
    drain(0.2)
    assert(panel.empty.shown, "a typed price cap must apply before the next background refresh")
    panel.gold:SetText("")
    cold[batch[3].id] = nil
    ui.Toggle()
    drain()
end

do
    -- A false link marks an occupied slot whose contents are still loading.
    local spare, material = offer(11408,0,30,0), offer(11409,0,0,0)
    local first, second = panel.rows[1], panel.rows[2]
    local instant, unknown = C_Item.GetItemInfoInstant, spare.id
    C_Item.GetItemInfoInstant = function(ref)
        if ref ~= unknown then return instant(ref) end
        if ref == material.id then return ref, nil, nil, nil, nil, 7 end -- Tradegoods
    end
    bag, bagItemID = {false}, spare.id
    snapshot = {rows={offers[2],offers[9]}, time=64}
    ui.Show(embedded)
    panel.menus[1].options[L.FINDER_MODES.picks]()
    tick()
    assert(not first.offer and loads[spare.id]==1 and panel.status.text:find(L.FINDER_PENDING,1,true),
        "keep waiting for the bag ID and withhold picks until its slot is known")
    panel.menus[1].options[L.FINDER_MODES.all]()
    assert(first.offer.id==9 and not first.offer.gain and second.offer.id==2
        and not second.offer.gain and not second.offer.percent and second.pick.text=="")
    drain()
    unknown = nil
    mock.fire("BAG_UPDATE_DELAYED")
    drain()
    assert(first.offer.gain==5 and not second.offer.gain and loads[spare.id]==1,
        "the same pending ID now identifies a chest, so release head upgrades")
    bag, bagItemID = {spare.link}, nil
    mock.fire("ITEM_DATA_LOAD_RESULT",spare.id,true)
    drain()
    assert(second.offer.gain==-10 and second.offer.alternative==spare.name
        and not panel.status.text:find(L.FINDER_PENDING,1,true))
    ui.Hide()

    bag = {false}
    snapshot = {rows={offers[2]}, time=64}
    ui.Show(embedded)
    panel.menus[1].options[L.FINDER_MODES.picks]()
    tick()
    assert(not first.offer and panel.status.text:find(L.FINDER_PENDING,1,true),
        "an occupied slot without a link or ID must not be treated as empty")
    panel.menus[1].options[L.FINDER_MODES.all]()
    assert(first.offer.id==2 and not first.offer.gain and first.pick.text=="")
    bag = {spare.link}
    drain()
    assert(first.offer.alternative==spare.name and first.offer.gain==-10,
        "the bounded bag recheck can resolve an occupied slot without a bag event")
    bag = {false}
    mock.fire("BAG_UPDATE_DELAYED")
    drain()
    assert(not first.offer.gain and not first.offer.alternative and #timers==0)
    bag = {spare.link}
    mock.fire("ITEM_DATA_LOAD_RESULT",spare.id,true)
    drain()
    assert(first.offer.gain==-10 and not panel.status.text:find(L.FINDER_PENDING,1,true),
        "a late load after the last recheck needs no second bag event")
    for _, id in ipairs({4,7,material.id}) do
        bag, bagItemID, unknown = {false}, id, id
        mock.fire("BAG_UPDATE_DELAYED")
        drain()
        assert(first.offer.percent==100 and first.pick.text==L.FINDER_BOTH and not loads[id],
            "materials and known level or class restrictions rule out bag upgrades before the slot loads")
    end
    ui.Hide()
    C_Item.GetItemInfoInstant, bag, bagItemID = instant, {}, nil
    print("PASS: unknown bag slots, per-slot recommendations and late bag item loads")
end

do
    local savedStats = items[old.id].stats
    items[old.id].stats = { ITEM_MOD_STRENGTH_SHORT=30, ITEM_MOD_AGILITY_SHORT=5 }
    local spare, locked, later = offer(61,0,50,1), offer(7,0,99,99), offer(62,0,88,88,41)
    local lesser, better = offer(63,600,45,18), offer(64,900,60,10)
    local staff = offer(65,400,35,8,30,2,"INVTYPE_2HWEAPON")
    items[65].kind, items[65].class = "Staves", Enum.ItemClass.Weapon
    items[65].stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 15
    items[64].kind = "Mail"
    bag = {spare.link, locked.link, later.link}
    snapshot = {rows={lesser,better,staff}, time=64}
    ui.Toggle()
    panel.menus[2].options[L.GEAR_SPECS.arms]()
    panel.menus[1].options[L.FINDER_MODES.picks]()
    drain()
    local first = panel.rows[1].offer
    assert(first.name==better.name and first.gain==10 and first.percent==20 and first.alternative==spare.name)
    assert(panel.rows[2].offer.name==staff.name and not panel.rows[3].offer)
    checkHints(panel.rows[1], L.FINDER_BAG_HINT:format(spare.name), L.FINDER_PICKS_HINT)
    panel.menus[1].options[L.FINDER_MODES.all]()
    assert(panel.rows[2].offer.gain==-5 and panel.rows[2].pick.text==L.FINDER_OWNED)
    panel.menus[2].options[L.GEAR_SPECS.fury]()
    assert(panel.rows[1].offer.name==lesser.name and panel.rows[1].offer.gain==13,
        "only a wearable, better bag item on this spec can replace the current baseline")
    panel.menus[2].options[L.GEAR_SPECS.arms]()
    panel.minGain:SetText("21"); drain()
    assert(panel.empty.shown, "percentage threshold uses incremental gain over the bag upgrade")
    panel.minGain:SetText("20"); drain()
    assert(panel.rows[1].offer.name==better.name and not panel.rows[2].offer)
    panel.minGain:SetText(""); drain()
    panel.kind.options["Staves"]()
    assert(panel.rows[1].offer.name==staff.name and not panel.rows[2].offer)
    panel.kind.options["Mail"]()
    assert(panel.rows[1].offer.name==better.name and not panel.rows[2].offer)
    panel.kind.options[L.FINDER_ANY]()
    before = reads
    panel.affordable:SetChecked(true)
    money=400
    panel.affordable.scripts.OnClick()
    assert(panel.rows[1].offer.name==staff.name and not panel.rows[2].offer)
    money=0
    panel.scripts.OnEvent(panel,"PLAYER_MONEY")
    assert(panel.empty.shown)
    money=secret
    panel.scripts.OnEvent(panel,"PLAYER_MONEY")
    assert(panel.empty.text==L.FINDER_MONEY_UNKNOWN)
    money=900
    panel.gold:SetText("0.05"); drain()
    assert(panel.rows[1].offer.name==staff.name and not panel.rows[2].offer)
    panel.gold:SetText(""); drain()
    assert(panel.rows[1].offer.name==better.name and reads==before, "price and money changes only refilter")
    panel.affordable:SetChecked(false)
    panel.menus[1].options[L.FINDER_MODES.upgrades]()
    bag={locked.link, later.link, spare.link}
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    assert(reads==before, "rearranging carried armor should not re-evaluate it")
    bag={}
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    assert(panel.rows[1].offer.gain==30 and panel.rows[2].offer.name==lesser.name)
    bag={spare.link}
    cold[61]=true
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    assert(panel.rows[1].offer.name==staff.name and not panel.rows[2].offer)
    cold[61]=nil
    panel.scripts.OnEvent(panel,"ITEM_DATA_LOAD_RESULT",61,true); drain()
    assert(panel.rows[1].offer.gain==10)
    bag, bagItemID = {false}, 61
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain(0.95)
    assert(panel.rows[1].offer.name==staff.name and not panel.rows[2].offer, "an ID alone must not score a bag roll")
    panel.scripts.OnEvent(panel,"ITEM_DATA_LOAD_RESULT",61,true)
    drain(0.15)
    assert(panel.rows[1].offer.name==staff.name, "the link can arrive after the first refresh and the old timer")
    bag, bagItemID = {spare.link}, nil
    drain()
    assert(panel.rows[1].offer.gain==10 and panel.rows[1].offer.alternative==spare.name)

    local instant = C_Item.GetItemInfoInstant
    local material = offer(77,0,0,0,1,1,"")
    C_Item.GetItemInfoInstant = function(ref)
        if ref ~= material.link then return instant(ref) end
    end
    bag={material.link,spare.link}
    panel.scripts.OnEvent(panel,"PLAYER_EQUIPMENT_CHANGED"); drain()
    assert(panel.rows[1].offer.gain==10 and panel.rows[2].offer.name==staff.name,
        "unrelated loot with incomplete link data must not discard the other bag slots")
    bag={material.link}
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    assert(panel.rows[1].offer.gain==30 and not panel.rows[1].offer.alternative, "remove stale bag alternatives")
    C_Item.GetItemInfoInstant = function(ref)
        if ref ~= spare.link then return instant(ref) end
    end
    bag, bagItemID = {spare.link}, spare.id
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    assert(panel.rows[1].offer.name==staff.name and panel.status.text:find(L.FINDER_PENDING,1,true))
    panel.scripts.OnEvent(panel,"ITEM_DATA_LOAD_RESULT",spare.id,true)
    panel.scripts.OnEvent(panel,"ITEM_DATA_LOAD_RESULT",spare.id,true)
    assert(#timers==1, "batch duplicate notifications before the bag link is readable")
    C_Item.GetItemInfoInstant, bagItemID = instant, nil
    drain()
    assert(panel.rows[1].offer.gain==10 and not panel.status.text:find(L.FINDER_PENDING,1,true))

    bag={secret,spare.link}
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    assert(panel.status.text:find(L.FINDER_PENDING,1,true) and panel.rows[1].offer.gain==10)
    before = reads
    bag={material.link,spare.link}
    panel.scripts.OnEvent(panel,"ITEM_DATA_LOAD_RESULT",material.id,true); drain()
    assert(reads==before and not panel.status.text:find(L.FINDER_PENDING,1,true), "clear incomplete status without rescoring armor")

    local lockedStats = items[locked.id].stats
    items[locked.id].stats = nil
    bag, bagItemID = {locked.link, false}, later.id
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); drain()
    assert(panel.rows[1].offer.gain==30 and not panel.status.text:find(L.FINDER_PENDING,1,true),
        "known class and level restrictions need neither stats nor the full bag link")
    items[locked.id].stats = lockedStats
    bag, bagItemID = {false}, spare.id
    panel.scripts.OnEvent(panel,"BAG_UPDATE_DELAYED"); tick()
    local retry = assert(timers[1], "a newly added bag item can need a late link check")
    panel.menus[1].options[L.FINDER_MODES.all]()
    ui.Toggle()
    ui.Refresh(false, false)
    bag, bagItemID = {}, nil
    drain()
    assert(retry.cancelled, "closing the auction house cancels the late link check")
    ui.Refresh(true, false)
    items[old.id].stats = savedStats
    print("PASS: bag upgrades, spec changes, browsing, budget, type and minimum gain filters")
end

do
    -- Keep the window open while an equipped comparison and a candidate
    -- arrive after the fallback. Each event must update only its own rows.
    local delayed = offer(40, 700, 40, 0)
    snapshot = {rows={delayed, offers[1]}, time=65}
    cold[40] = true
    ui.Toggle()
    panel.menus[2].options[L.GEAR_SPECS.arms]()
    panel.menus[1].options[L.FINDER_MODES.picks]()
    drain()
    assert(panel.rows[1].offer.name == offers[1].name and panel.status.text:find(L.FINDER_PENDING, 1, true))
    local function event(name, ...)
        assert(panel.events[name])
        panel.scripts.OnEvent(panel, name, ...)
    end
    before = reads
    event("ITEM_DATA_LOAD_RESULT", 40, false)
    event("ITEM_DATA_LOAD_RESULT", secret, true)
    event("ITEM_DATA_LOAD_RESULT", 41, true)
    assert(#timers==0)
    cold[40], cold[old.link] = nil, true
    event("ITEM_DATA_LOAD_RESULT", 40, true)
    event("ITEM_DATA_LOAD_RESULT", 40, true)
    -- Resolve the equipped item between the event batch and its own fallback.
    drain(0.15)
    assert(reads==before+1 and panel.rows[1].offer.name == offers[1].name)
    cold[old.link] = nil
    event("ITEM_DATA_LOAD_RESULT", old.id, true)
    drain()
    assert(panel.rows[1].offer.gain==30 and reads==before+3)
    assert(not panel.status.text:find(L.FINDER_PENDING, 1, true))

    local stats = items[40].stats
    items[40].stats = nil
    event("PLAYER_EQUIPMENT_CHANGED")
    drain()
    assert(panel.rows[1].offer.name==offers[1].name)
    items[40].stats = stats
    event("ITEM_DATA_LOAD_RESULT", 40, true)
    drain()
    assert(panel.rows[1].offer.gain==30, "a ready item name does not guarantee that stats have loaded")

    local wep = offer(41, 500, 20, 0, 25, 2, "INVTYPE_WEAPONMAINHAND")
    local partner = offer(42, 1, 28, 0, 25, 2, "INVTYPE_SHIELD")
    local two = offer(43, 1, 40, 0, 25, 2, "INVTYPE_2HWEAPON")
    local spare = offer(45, 1, 22, 0, 25, 2, "INVTYPE_SHIELD")
    local original, comparisons, alreadyPaired = C_TooltipComparison.GetItemComparisonInfo, 0, false
    C_TooltipComparison.GetItemComparisonInfo = function(ref)
        if ref.hyperlink == partner.link or ref.hyperlink == spare.link then
            -- The shield competes with the equipped two-hander, just like the main hand.
            local paired = bag[1]==wep.link or bag[2]==wep.link
            return {method=paired and method.WithBagMainHandItem or method.Single,
                item={hyperlink=two.link}, additionalItems={{hyperlink=wep.link}}}
        end
        if ref.hyperlink ~= wep.link then return original(ref) end
        comparisons = comparisons + 1
        local paired = (alreadyPaired or not cold[partner.id]) and (bag[1]==partner.link or bag[2]==partner.link)
        return {method=paired and method.WithBagOffHandItem or method.Single,
            item={hyperlink=two.link}, additionalItems={{hyperlink=partner.link}}}
    end
    bag, cold[partner.id], cold[spare.id] = {partner.link,spare.link}, true, true
    snapshot = {rows={wep, offers[1]}, time=66}
    ui.Refresh(true, false)
    drain()
    local chest, previous = panel.rows[1].offer, comparisons
    assert(chest.name==offers[1].name and not panel.rows[2].offer)
    cold[partner.id], cold[spare.id] = nil, nil
    event("ITEM_DATA_LOAD_RESULT",partner.id,true)
    event("ITEM_DATA_LOAD_RESULT",partner.id,true)
    event("ITEM_DATA_LOAD_RESULT",spare.id,true)
    drain()
    assert(comparisons==previous+1 and panel.rows[1].offer==chest and panel.rows[2].offer.gain==8,
        "refresh the weapon once for a burst of partner loads with unchanged links")
    alreadyPaired, cold[partner.id], cold[partner.link] = true, true, true
    event("PLAYER_EQUIPMENT_CHANGED")
    drain()
    assert(not panel.rows[2].offer)
    previous = comparisons
    cold[partner.id], cold[partner.link] = nil, nil
    event("ITEM_DATA_LOAD_RESULT", partner.id, true)
    drain()
    assert(comparisons==previous+1 and panel.rows[2].offer.gain==8,
        "a weapon waiting for the same bag partner must be scored only once")
    before = reads
    local material = offer(44, 1, 0, 0, 1, 1, "")
    bag = {material.link, partner.link, spare.link}
    event("BAG_UPDATE_DELAYED")
    drain()
    assert(reads == before, "moving a partner and adding unrelated loot must not rescore gear")
    bag = {}
    event("BAG_UPDATE_DELAYED")
    drain()
    assert(not panel.rows[2].offer and reads == before+2, "removing a partner must invalidate only hand comparisons")
    bag = {partner.link}
    event("BAG_UPDATE_DELAYED")
    drain()
    assert(panel.rows[2].offer.gain == 8)
    bag = {partner.link, wep.link}
    event("BAG_UPDATE_DELAYED")
    drain()
    assert(not panel.rows[2].offer, "a matching hand combination already in bags must not be recommended")
    bag = {partner.link}
    event("BAG_UPDATE_DELAYED")
    drain()
    assert(panel.rows[2].offer.gain == 8)
    C_TooltipComparison.GetItemComparisonInfo = original
    panel.menus[1].options[L.FINDER_MODES.all]()
    cold[41] = true
    event("PLAYER_EQUIPMENT_CHANGED")
    tick()
    cold[41] = nil
    event("ITEM_DATA_LOAD_RESULT", 41, true)
    before = reads
    ui.Toggle()
    ui.Refresh(false, false)
    drain()
    assert(reads==before and #timers==0, "leaving the auction house cancels the event batch and fallback")
end

assert(not next(panel.events), "closing the auction house releases the comparison")
snapshot = nil
SlashCmdList.LITEPLUSGEAR()
local shell = LitePlusGearFinderWindow
assert(panel.empty.text==L.FINDER_FIRST and panel.parent==shell and shell.shown and #UISpecialFrames==1)
assert(UISpecialFrames[1]=="LitePlusGearFinderWindow" and panel.points.TOPLEFT[1]==14)
ui.Open()
assert(shell.shown and shell.raised and panel.shown and #UISpecialFrames==1)
shell:Hide()
assert(not panel.shown and not next(panel.events), "closing the movable shell releases the finder")
SlashCmdList.LITEPLUSGEAR()
assert(panel.parent==shell and shell.shown and #UISpecialFrames==1)
panel.gold:SetText("0")
panel.more.scripts.OnClick()
assert(panel.more.text==L.FINDER_ACTIVE:format(1))
ui.Refresh(true, false)
assert(not shell.shown and not panel.shown)
SlashCmdList.LITEPLUSGEAR()
assert(panel.gold.text=="0" and panel.more.text==L.FINDER_ACTIVE:format(1))
panel.more.scripts.OnClick()
panel.reset.scripts.OnClick()
assert(panel.parent==embedded and panel.shown and panel.advanced.shown and panel.points.TOPLEFT[1]==0)
ui.Open()
assert(panel.shown and panel.advanced.shown, "settings should keep an open Gear Finder page and its filters")
local many = {}
for n=1,250 do many[n]=offers[2] end
snapshot={rows=many, time=66, partial=true}
cold[2]=true
ui.Refresh(true, false)
tick()
assert(loads[2]==1)
cold[2]=nil
drain()
assert(panel.status.text:find(L.FINDER_PARTIAL,1,true) and panel.next.enabled)
panel.next.scripts.OnClick()
assert(panel.prev.enabled)
panel.scripts.OnEvent(panel, "PLAYER_EQUIPMENT_CHANGED")
tick()
combat = true
panel.scripts.OnEvent(panel, "PLAYER_REGEN_DISABLED")
before = reads
drain()
assert(not panel.shown and reads==before and not next(panel.events))
combat, active = false, false
ui.Refresh(true, false)
ui.Show(embedded)
assert(not panel.shown and not shell.shown)
active = true
ui.Refresh(false, false)
SlashCmdList.LITEPLUSGEAR()
assert(shell.title:find(date(),1,true) and #UISpecialFrames==1)
combat = true
panel.scripts.OnEvent(panel,"PLAYER_REGEN_DISABLED")
drain()
assert(not shell.shown and not panel.shown and not next(panel.events))
locale = "enUS"
loadAddon(ns, "Locales")
assert(ns.L.FINDER_MORE=="More filters" and ns.L.FINDER_LESS=="Fewer filters")
assert(ns.L.FINDER_CHECK=="Check filters" and ns.L.FINDER_ACTIVE:format(1)=="Filters (1)")
for _, key in ipairs(gear.stats) do assert(ns.L.FINDER_STATS[key] and L.FINDER_STATS[key]) end
for _, slot in ipairs(gear.slots) do assert(ns.L.FINDER_SLOTS[slot] and L.FINDER_SLOTS[slot]) end
print("PASS: gear picks, per-spec gains, search handoff, compact filters, pagination, /lpgear, cancel and locales")
