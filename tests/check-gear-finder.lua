-- Run from the repository root with Lua 5.1. No game connection or saved data.
local ns, secret, timers = {}, {}, {}
local combat, throttled, open, active = false, false, true, true
local snapshot, locale, level = nil, "zhCN", 35
local function noop() end
function issecretvalue(value) return value == secret end
function canaccesstable() return true end
function InCombatLockdown() return combat end
function GetLocale() return locale end
function UnitLevel() return level end
function UnitClass() return "Warrior", "WARRIOR" end
function GetMoneyString(price) return tostring(price) end
function date() return "01-01 12:00" end
function debugprofilestop() return 0 end
Enum = { BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, Keyring = -1 },
    ItemClass = { Weapon = 2, Armor = 4 }, ItemWeaponSubclass = { Wand = 19 }, TooltipComparisonMethod = { Single = 1 } }
local function tick()
    local t = table.remove(timers, 1)
    if not t.cancelled then t.fn() end
end
local function drain()
    local count = 0
    while #timers > 0 do
        count = count + 1
        assert(count < 5000, "unbounded timer")
        tick()
    end
end
C_Timer = { NewTimer = function(_, fn)
    local t = { fn = fn, Cancel = function(self) self.cancelled = true end }
    timers[#timers + 1] = t
    return t
end }

-- Native widgets with the handlers used by the finder.
local widget = {}
for _, method in ipairs({"SetPoint", "SetSize", "SetWidth", "SetFrameStrata", "SetToplevel", "SetTitle",
    "SetClampedToScreen", "SetMovable", "EnableMouse", "EnableMouseWheel", "RegisterForDrag",
    "SetJustifyH", "SetWordWrap", "SetAutoFocus", "SetMaxLetters", "SetColorTexture", "SetAllPoints",
    "SetHighlightTexture", "SetTexture", "SetTextColor", "StopMovingOrSizing", "ClearFocus"}) do widget[method] = noop end
function widget:SetScript(event, fn) self.scripts[event] = fn end
widget.HookScript = widget.SetScript
function widget:RegisterEvent(event) self.events[event] = true end
widget.RegisterUnitEvent = widget.RegisterEvent
function widget:UnregisterAllEvents() self.events = {} end
function widget:SetEnabled(value) self.enabled = value end
function widget:IsShown() return self.visible end
function widget:IsMouseOver() return false end
function widget:SetShown(value)
    if self.visible == value then return end
    self.visible = value
    local fn = self.scripts[value and "OnShow" or "OnHide"]
    if fn then fn(self) end
end
function widget:Show() self:SetShown(true) end
function widget:Hide() self:SetShown(false) end
function widget:SetText(text)
    self.text = text
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function widget:GetText() return self.text end
function widget:SetupMenu(build) self.menu = build; self:GenerateMenu() end
function widget:GenerateMenu()
    self.options = {}
    self.menu(self, {CreateRadio = function(_, title, selected, click)
        assert(title and type(selected()) == "boolean")
        self.options[title] = click
    end})
end
function CreateFrame(_, name, _, template)
    local f = setmetatable({ scripts = {}, events = {}, text = "", visible = true }, { __index = widget })
    if template == "ButtonFrameTemplate" then f.Inset = CreateFrame() end
    if name then _G[name] = f end
    return f
end
widget.CreateFontString, widget.CreateTexture = function() return CreateFrame() end, function() return CreateFrame() end
UIParent, UISpecialFrames, SlashCmdList = CreateFrame(), {}, {}
ButtonFrameTemplate_HidePortrait, ButtonFrameTemplate_HideButtonBar = noop, noop
GameTooltip = { IsOwned = function() return false end }
ITEM_QUALITY_COLORS, WHITE_FONT_COLOR = {}, {r = 1, g = 1, b = 1}
for q = 1, 5 do _G["ITEM_QUALITY" .. q .. "_DESC"] = "quality" .. q end
local searches, step = 0, 0
AuctionHouseFrameDisplayMode = { Buy = {} }
AuctionHouseFrame = CreateFrame()
function AuctionHouseFrame:GetCategoriesList()
    return { SetSelectedCategory = function(_, category) assert(not category); step = 1 end }
end
function AuctionHouseFrame:SetDisplayMode(mode) assert(step == 1 and mode == AuctionHouseFrameDisplayMode.Buy); step = 2 end
function AuctionHouseFrame:SetSearchText(name) assert(step == 2); self.query = name; step = 3; return true end
AuctionHouseFrame.SearchBar = { StartSearch = function() assert(step == 3); searches = searches + 1 end }
C_AuctionHouse = { IsThrottledMessageSystemReady = function() return not throttled end }

local items, cold, loads, reads = {}, {}, {}, 0
local bag, equipment, linkNames = {}, {}, {}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and #bag or 0 end,
    GetContainerItemLink = function(_, slot) return bag[slot] end,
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
        return i.id, nil, nil, i.slot, 123, i.class or 4, 1
    end,
    GetItemLink = function(slot) return equipment[slot] end,
    GetItemNameByID = function(ref) return linkNames[ref] or items[ref].name end,
    DoesItemExist = function(slot) return slot ~= 1 end,
    GetItemInfo = function(ref)
        local i = items[ref]
        return i.name, i.link, i.quality, 40, i.level
    end,
    GetItemStats = function(ref) reads = reads + 1; return items[ref].stats end,
    IsItemDataCachedByID = function(ref) return not cold[ref] end,
    RequestLoadItemDataByID = function(ref) loads[ref] = (loads[ref] or 0) + 1 end,
}
C_PlayerInfo = { CanUseItem = function(id) return id ~= 7 end }
C_TooltipInfo = { GetHyperlink = function(link)
    local restriction = link == "item:8" and {GetRGB = function() return 1, 0.1, 0.1 end} or nil
    return {lines = { {}, {rightColor = restriction, rightText = "Armor"} }}
end }
local old = offer(100, 0, 10, 10)
C_TooltipComparison = {GetItemComparisonInfo = function(input)
    if input.hyperlink == "item:9" then return end
    return {method = 1, item = { hyperlink = old.link }}
end}
ns.GearWeights = {WARRIOR = {
    {name="arms", [4]={str=1}}, {name="fury", [4]={agi=1}}, {name="protection", [4]={str=1,agi=1}},
}}
for _, path in ipairs({"Core", "Locales", "Modules/AuctionPrices", "Modules/GearScore", "Modules/AuctionGear", "Modules/GearFinder"}) do
    assert(loadfile(path .. ".lua"))("LitePlus", ns)
end
ns.AuctionPrices.IsEnabled = function() return true end
ns.AuctionPrices.GetGearFinder = function() return active end
ns.AuctionPrices.GetGearSnapshot = function() return snapshot end
local gear, ui, L = ns.AuctionGear, ns.GearFinder, ns.L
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
local result, upgrades = gear.Filter(evaluated, f, level)
assert(#result==3 and upgrades==4 and result[1].gain==5 and result[1].value and result[1].best)
assert(result[2].name=="Armor 1" and result[2].best and result[2].gain==20 and result[2].changes[1]==200)
assert(result[3].name=="Armor 2" and result[3].value, "tiny upgrades must not win on price alone")
f.slot, f.spec = 5, 2
result = gear.Filter(evaluated, f, level)
assert(#result==1 and result[1].name=="Armor 3" and result[1].value and result[1].best)
f.mode, f.spec, f.price, f.stat, f.minimum = "usable", 1, 10000, "str", 12
result = gear.Filter(evaluated, f, level)
assert(#result==1 and result[1].name=="Armor 2" and result[1].best)
assert(#gear.Filter(evaluated, {mode="future", spec=1, minLevel=36, maxLevel=38}, level)==1)
assert(#gear.Filter(evaluated, {mode="all", spec=1, quality=3}, level)==1)
assert(#gear.Filter(evaluated, {mode="all", spec=1, name="armor ["}, level)==0)
assert(#gear.Filter(evaluated, {mode="usable", spec=1}, level)==4, "exclude class, red requirements, level and unconfirmed rolls")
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
        return {method = 1, item = {hyperlink = ref.hyperlink == either.link and off.link or main.link}}
    end
    compare({either, betterMain})
    local function pick(slot)
        return gear.Filter(evaluated, {mode="picks", spec=1, slot=slot}, level)[1]
    end
    assert(pick(16).name == betterMain.name and pick(16).gain == 6)
    assert(pick(17).name == either.name and pick(17).gain == 10, "do not rank an off-hand gain as main hand")

    Enum.TooltipComparisonMethod.WithBagMainHandItem = 2
    C_TooltipComparison.GetItemComparisonInfo = function()
        return {method=2, item={hyperlink=two.link}, additionalItems={{hyperlink=main.link}}}
    end
    compare({either})
    assert(not pick(16) and pick(17).gain == 10, "the bag partner is main hand, so the offer goes off hand")
    C_TooltipComparison.GetItemComparisonInfo = noop
    equipment[17] = nil
    compare({shield, offOnly})
    assert(evaluated[1].gains[1] == 5 and evaluated[2].gains[1] == 7, "confirmed free hand uses off-hand weights")
    equipment[16] = two.link
    compare({shield})
    assert(not pick(17), "a two-hander occupies the off hand")
    C_TooltipComparison.GetItemComparisonInfo, C_Item.DoesItemExist = original, exists
    weights.dps, weights.ohdps = nil, nil
end

-- Changing filters must never trigger item reads or auction queries.
ui.Refresh(open, false)
LitePlusGearFinderButton.scripts.OnClick()
local panel = LitePlusGearFinder
drain()
assert(panel.rows[2].offer.name=="Armor 1")
local before = reads
panel.menus[2].options[L.GEAR_SPECS.fury]()
assert(panel.rows[1].offer.name=="Armor 3" and not panel.rows[2].offer, "the empty head slot gains no Agility")
panel.menus[1].options[L.FINDER_MODES.all]()
panel.name:SetText("unconfirmed")
drain()
assert(panel.rows[1].offer.name==offers[6].name and not panel.rows[1].offer.link)
panel.name:SetText("")
panel.gold:SetText("bad")
drain()
assert(panel.empty.visible and panel.empty.text==L.FINDER_INVALID)
panel.gold:SetText("0.05")
drain()
assert(reads==before and searches==0)
panel.gold:SetText("")
drain()
local target = panel.rows[1]
local expected = target.offer.name
throttled = true
target.scripts.OnClick(target)
assert(searches==0 and panel.visible)
throttled = false
target.scripts.OnClick(target)
assert(searches==1 and AuctionHouseFrame.query==expected and not panel.visible)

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
    drain()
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
    Enum.TooltipComparisonMethod.WithBagOffHandItem = 3
    local original = C_TooltipComparison.GetItemComparisonInfo
    C_TooltipComparison.GetItemComparisonInfo = function(ref)
        if ref.hyperlink ~= wep.link then return original(ref) end
        local paired = bag[1]==partner.link or bag[2]==partner.link
        return {method=paired and 3 or 1, item={hyperlink=two.link}, additionalItems={{hyperlink=partner.link}}}
    end
    bag = {partner.link}
    snapshot = {rows={wep, offers[1]}, time=66}
    ui.Refresh(true, false)
    drain()
    assert(panel.rows[2].offer.gain == 8)
    before = reads
    bag = {offers[1].link, partner.link}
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
    C_TooltipComparison.GetItemComparisonInfo = original
    panel.menus[1].options[L.FINDER_MODES.all]()
    cold[41] = true
    event("PLAYER_EQUIPMENT_CHANGED")
    tick()
    cold[41] = nil
    event("ITEM_DATA_LOAD_RESULT", 41, true)
    before = reads
    ui.Toggle()
    drain()
    assert(reads==before and not next(panel.events), "closing cancels both the event batch and fallback")
end

-- Scope work to the visible panel, including outstanding item loads.
ui.Refresh(false, false)
snapshot = nil
SlashCmdList.LITEPLUSGEAR()
assert(panel.empty.text==L.FINDER_FIRST)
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
assert(not panel.visible and reads==before and not next(panel.events))
combat, active = false, false
ui.Refresh(true, false)
assert(not LitePlusGearFinderButton.visible)
locale = "enUS"
assert(loadfile("Locales.lua"))("LitePlus", ns)
for _, key in ipairs(gear.stats) do assert(ns.L.FINDER_STATS[key] and L.FINDER_STATS[key]) end
for _, slot in ipairs(gear.slots) do assert(ns.L.FINDER_SLOTS[slot] and L.FINDER_SLOTS[slot]) end
print("PASS: gear filters, eligibility, picks, per-spec gains, native search, pagination, cancel and locales")
