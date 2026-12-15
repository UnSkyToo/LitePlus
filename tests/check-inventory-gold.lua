-- Lua 5.1, repository root. Exercise Inventory's real login and money tooltip callbacks.
local frames, locale, player, faction, ruleset, amount, shift, loggedIn
local secret = {}
local function noop() end
function issecretvalue(value) return value == secret end
function canaccesstable() return true end
function wipe(t) for key in pairs(t) do t[key] = nil end end
function GetLocale() return locale end
function UnitGUID() return player end
function UnitName() return player end
NameUtil = { GetFullNameWithoutRealm = function(name, surname) assert(not surname); return name end }
function UnitClass() return "Warrior", "WARRIOR" end
function UnitFactionGroup() return faction end
function RegionalUniqueNamesEnabled() return true end
function GetMoney() return amount end
function IsShiftKeyDown() return shift end
function IsLoggedIn() return loggedIn end
Enum = { BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, Keyring = -1,
        Characterbanktab = -2, CharacterBankTab_1 = 6, CharacterBankTab_9 = 14 },
    BankType = { Character = 0 }, TooltipDataType = { Item = 0 },
    GameRule = { PvPRuleset = "PvP", RPRuleset = "RP", HardcoreRuleset = "HC" }, PlayerInteractionType = { Banker = 1 } }
C_GameRules = { IsGameRuleActive = function(rule) return ruleset == rule end }
C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function() return false end }
EventRegistry = { TriggerEvent = noop }
EventUtil = { ContinueOnAddOnLoaded = function(_, callback) callback() end }
MoneyFormatterPresets = { CompactWithZero = {} }
MoneyFormatterUtil = { FormatMoney = function(value) return tostring(value) end }
RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
WHITE_FONT_COLOR = { r = 1, g = 1, b = 1 }
UIParent = {}
GameTooltip = { IsOwned = function() return false end, IsForbidden = function() return false end,
    IsShown = function() return false end }
ItemRefTooltip = GameTooltip
local methods = {}
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:UnregisterAllEvents() wipe(self.events) end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:HookScript(event, callback) self.scripts[event] = callback end
function methods:GetParent() return self.parent end
function methods:SetOwner(owner, point) self.owner, self.point = owner, point end
function methods:ClearLines() self.lines = {} end
function methods:SetText(text) self.lines = { { text } } end
function methods:AddLine(...) self.lines[#self.lines + 1] = { ... } end
function methods:AddDoubleLine(...) self.lines[#self.lines + 1] = { ... } end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:IsShown() return self.shown end
function CreateFrame(kind, name, parent, template)
    local frame = setmetatable({ events = {}, scripts = {}, lines = {}, parent = parent }, { __index = methods })
    if template == "SharedNoHeaderTooltipTemplate" then
        frame.TextRight1 = { SetJustifyH = function(_, alignment) assert(alignment == "RIGHT") end }
    end
    if name then _G[name] = frame end
    frames[#frames + 1] = frame
    return frame
end
local function bag()
    local result = { MoneyFrame = {} }
    for _, coin in ipairs({ "GoldButton", "SilverButton", "CopperButton" }) do
        result.MoneyFrame[coin] = CreateFrame("Button", nil, result.MoneyFrame)
    end
    return result
end
local function fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function record(name, realm, side, money)
    return { name = name, realm = realm, faction = side, money = money, classFile = "WARRIOR",
        bags = { [0] = { [123] = 2 } }, bankTabs = { [6] = { [123] = 8 } } }
end
do
    frames, locale, player, faction, amount, loggedIn = {}, "enUS", "Current", "Alliance", 0, true
    ContainerFrame1, ContainerFrameCombinedBags = bag(), bag()
    local ns = { ItemTips = { RefreshTooltips = noop } }
    assert(loadfile("Core.lua"))("LitePlus", ns)
    assert(loadfile("Locales.lua"))("LitePlus", ns)
    assert(loadfile("Modules/Inventory.lua"))("LitePlus", ns)
    local missingName = record(nil, nil, nil, 50)
    local records = {Current = missingName, Bad = false, [8] = {}, Good = record("Alt", "PvE", "Alliance", 0),
        Other = {name="Alt", realm=5, money="bad", classFile={}, bankTabs={ [6]=false, [7]={[123]="x"} }}}
    ns.Inventory.Initialize({inventory={enabled=false,characters=records}})
    assert(#ns.Inventory.GetCharacterRows()==2 and not ns.Inventory.IsEnabled())
    assert(records.Good.money==0 and records.Current==missingName)
    ns.Inventory.SetEnabled(true)
    assert(#ns.Inventory.GetCharacterRows()==3 and missingName.name=="Current" and missingName.bankTabs[6][123]==8)
    local oldWhite, oldLink = WHITE_FONT_COLOR, LINK_FONT_COLOR
    WHITE_FONT_COLOR={WrapTextInColorCode=function(_,s) return s end}
    LINK_FONT_COLOR=WHITE_FONT_COLOR
    local tip=CreateFrame("GameTooltip")
    ns.Inventory.AddItemTooltip(tip,123)
    assert(#tip.lines==4 and missingName.money==0, "only valid item counts are shown")
    records.Other.bags = {[0]={[123]=8}, [1]={[123]="invalid"}}
    records.Other.bankTabs = {[6]={[123]=5}}
    tip:ClearLines()
    ns.Inventory.AddItemTooltip(tip,123)
    assert(#tip.lines==5)
    for _,line in ipairs(tip.lines) do
        assert(not (line[2] and line[2]:find("Bags: 8",1,true)), "never show partial bag quantities")
    end
    WHITE_FONT_COLOR,LINK_FONT_COLOR=oldWhite,oldLink
    ns.Inventory.SetEnabled(false)
    print("PASS: isolated malformed characters, missing bags, current record recovery and zero gold")
end
for _, client in ipairs({ "zhCN", "enUS" }) do
    frames, locale = {}, client
    player, faction, ruleset, amount, shift, loggedIn = "Current", "Alliance", "PvE", 100, false, true
    ContainerFrame1, ContainerFrameCombinedBags = bag(), bag()
    local records = {
        Current = record("Current", "PvE", nil, 100), Ally = record("Ally", "PvE", "Alliance", 200),
        Enemy = record("Enemy", "PvE", "Horde", 300), PvP = record("PvP", "PvP", "Alliance", 400),
        Hardcore = record("Hardcore", "HC", "Alliance", 500), Legacy = record("Legacy", "PvE", nil, 600),
        NoRealm = record("NoRealm", nil, "Alliance", 700), Zero = record("Zero", "PvE", "Alliance", 0),
        Unread = record("Unread", "PvE", "Alliance", nil),
    }
    local saved = { inventory = { enabled = true, characters = records } }
    local ns = { ItemTips = { RefreshTooltips = noop } }
    assert(loadfile("Core.lua"))("LitePlus", ns)
    assert(loadfile("Locales.lua"))("LitePlus", ns)
    local frameIndex = #frames + 1
    assert(loadfile("Modules/Inventory.lua"))("LitePlus", ns)
    local events = frames[frameIndex]
    ns.Inventory.Initialize(saved)
    assert(records.Current.faction == "Alliance" and records.Legacy.faction == nil, "login updates only the current character")
    for _, entry in pairs(records) do
        assert(entry.bags[0][123] == 2 and entry.bankTabs[6][123] == 8, "initialization preserves inventory records")
    end
    assert(not events.events.MODIFIER_STATE_CHANGED, "no modifier listener before hover")
    local anchor = CreateFrame("Button")
    local function row(text)
        for _, line in ipairs(LitePlusGoldTooltip.lines) do if line[1] == text then return line end end
    end
    local function assertView(names, total, all)
        local expected = {}
        for _, name in ipairs(names) do expected[name] = true end
        local found = 0
        for _, line in ipairs(LitePlusGoldTooltip.lines) do
            if records[line[1]] then
                assert(expected[line[1]], "unexpected character: " .. line[1])
                assert(line[2] == tostring(records[line[1]].money), "character balance")
                assert(line[3] == 0.78 and line[4] == 0.61 and line[5] == 0.43, "class color")
                assert(line[6] == 1 and line[7] == 1 and line[8] == 1, "white amounts")
                found = found + 1
            end
        end
        assert(found == #names, "missing characters")
        assert(LitePlusGoldTooltip.lines[1][1] == player, "current character stays first")
        assert(row(all and ns.L.GOLD_ACCOUNT_TOTAL or ns.L.GOLD_FACTION_TOTAL)[2] == tostring(total), "scope total")
        assert((row(ns.L.GOLD_SHIFT_HINT) ~= nil) == not all, "Shift hint appears in the filtered view")
        assert(LitePlusGoldTooltip.owner == anchor and LitePlusGoldTooltip.point == "ANCHOR_TOPRIGHT", "stable anchor")
    end
    local allNames = { "Current", "Ally", "Enemy", "PvP", "Hardcore", "Legacy", "NoRealm", "Zero" }
    ns.Inventory.ShowGoldTooltip(anchor, anchor)
    assertView({ "Current", "Ally", "Zero" }, 300, false)
    assert(events.events.MODIFIER_STATE_CHANGED)
    local pending = events.scripts.OnUpdate
    for _, key in ipairs({ "LSHIFT", "RSHIFT" }) do
        shift = true; fire("MODIFIER_STATE_CHANGED", key, 1)
        assertView(allNames, 2800, true)
        shift = false; fire("MODIFIER_STATE_CHANGED", key, 0)
        assertView({ "Current", "Ally", "Zero" }, 300, false)
    end
    local lines = LitePlusGoldTooltip.lines
    fire("MODIFIER_STATE_CHANGED", "LCTRL", 1)
    assert(lines == LitePlusGoldTooltip.lines and events.scripts.OnUpdate == pending, "modifier events leave inventory scanning alone")
    amount = 150; fire("PLAYER_MONEY")
    assertView({ "Current", "Ally", "Zero" }, 350, false)
    shift = true; fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    assertView(allNames, 2850, true)
    ns.Inventory.HideGoldTooltip(anchor)
    assert(not LitePlusGoldTooltip:IsShown() and not events.events.MODIFIER_STATE_CHANGED)

    -- The same callbacks handle native coin motion arguments and keep the money bar as owner.
    local nativeBar = ContainerFrameCombinedBags.MoneyFrame
    local nativeCoin = nativeBar.CopperButton
    anchor = nativeBar
    nativeCoin.scripts.OnEnter(nativeCoin, true)
    assertView(allNames, 2850, true)
    shift = false; fire("MODIFIER_STATE_CHANGED", "RSHIFT", 0)
    assertView({ "Current", "Ally", "Zero" }, 350, false)
    nativeCoin.scripts.OnHide(nativeCoin)
    assert(not LitePlusGoldTooltip:IsShown() and not events.events.MODIFIER_STATE_CHANGED)

    -- Logging into an old character fills faction without replacing its saved containers.
    local legacy, bags, bank = records.Legacy, records.Legacy.bags, records.Legacy.bankTabs
    ns.Inventory.SetEnabled(false)
    player, amount = "Legacy", 600
    ns.Inventory.SetEnabled(true)
    assert(records.Legacy == legacy and legacy.faction == "Alliance" and legacy.bags == bags and legacy.bankTabs == bank)
    anchor = CreateFrame("Button")
    ns.Inventory.ShowGoldTooltip(anchor, anchor)
    assertView({ "Legacy", "Current", "Ally", "Zero" }, 950, false)
    for _, unavailable in ipairs({ false, "", secret }) do
        faction = unavailable or nil
        fire("PLAYER_ENTERING_WORLD")
        assert(legacy.faction == "Alliance", "temporary unknown faction must not erase the saved faction")
    end
    for _, entry in ipairs({ { "Enemy", "Horde", "PvE", 300 }, { "PvP", "Alliance", "PvP", 400 },
        { "Hardcore", "Alliance", "HC", 500 } }) do
        ns.Inventory.SetEnabled(false)
        assert(not LitePlusGoldTooltip:IsShown() and not events.events.MODIFIER_STATE_CHANGED)
        player, faction, ruleset, amount = unpack(entry)
        ns.Inventory.SetEnabled(true)
        ns.Inventory.ShowGoldTooltip(anchor, anchor)
        assertView({ player }, amount, false)
        shift = true; fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
        assertView(allNames, 2850, true)
        shift = false
    end
    ns.Inventory.SetEnabled(false)
    assert(not LitePlusGoldTooltip:IsShown() and not next(events.events))
    ns.Inventory.ShowGoldTooltip(anchor, anchor)
    assert(not LitePlusGoldTooltip:IsShown(), "disabled tracking cannot reopen the tooltip")
    ns.Inventory.SetEnabled(true)
    ns.Inventory.ShowGoldTooltip(anchor, anchor)
    ns.Inventory.HideGoldTooltip(anchor)
    fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    assert(not LitePlusGoldTooltip:IsShown(), "modifier changes after leaving do not reopen the tooltip")
    for _, entry in pairs(records) do
        assert(entry.bags[0][123] == 2 and entry.bankTabs[6][123] == 8, "gold filtering must preserve item records")
    end
    assert(records.NoRealm.money == 700 and records.Unread.money == nil, "unknown records remain intact")
    ns.Inventory.SetEnabled(false)
    print("PASS: " .. locale .. " faction/ruleset totals, Shift hover updates, legacy login, both money anchors, colors and lifecycle")
end

-- Inventory and bank snapshots, plus an item link that stays open during transfers.
frames,locale = {}, "enUS"
player, faction, ruleset, amount, shift, loggedIn = "Current","Alliance","PvE",100,false,true
ContainerFrame1, ContainerFrameCombinedBags = bag(),bag()
local sizes = { [0]=3, [1]=2, [6]=24, [7]=16, [8]=16, [9]=16 }
local stacks = { [0]=9, [6]=5, [7]=4 }
local cold, partial, blocked, open = false, false, false, false
local bankReads, loads, ticker = 0,0
function GetKeyRingSize() return 1 end
ItemLocation = { CreateFromEquipmentSlot=function(_,slot) return {equipmentSlotIndex=slot} end }
C_Item = {
    DoesItemExist = function(loc) return loc.slotIndex==1 and stacks[loc.bagID]~=nil end,
    GetItemID = function() return 123 end,
    IsItemDataCachedByID = function() return not cold end,
    RequestLoadItemDataByID = function() loads=loads+1 end,
}
C_Container = {
    ContainerIDToInventoryID = function(bag) return bag+20 end,
    GetContainerNumSlots = function(bag) return sizes[bag] or 0 end,
    GetContainerItemInfo = function(bag,slot)
        if bag>=6 then bankReads=bankReads+1 end
        if cold and bag==1 or blocked and bag==7 then return end
        if slot==1 and stacks[bag] then return {itemID=123,stackCount=stacks[bag]} end
    end,
}
C_Bank = {
    CanViewBank = function() return open end,
    FetchPurchasedBankTabIDs = function() return partial and {6} or {6,7,8,9} end,
    FetchNumPurchasedBankTabs = function() return 4 end,
}
C_Timer = { NewTicker = function(delay,callback,count)
    assert(delay==0.5 and count==8)
    ticker={fn=callback,remaining=count,Cancel=function(self) self.cancelled=true end}
    return ticker
end }
local ns={AuctionPrices={IsEnabled=function() return false end}}
local rec=record("Current","PvE",nil,100)
assert(loadfile("Core.lua"))("LitePlus",ns)
assert(loadfile("Locales.lua"))("LitePlus",ns)
assert(loadfile("Modules/Inventory.lua"))("LitePlus",ns)
local events=frames[#frames]
local data={id=123,type=Enum.TooltipDataType.Item}
local source={getterName="GetHyperlink",getterArgs={"item:123"},tooltipData=data}
local render
Enum.TooltipDataLineType={ItemName=22,ItemLevel=31,SellPrice=11}
TooltipDataProcessor={AddLinePostCall=noop,AddLinePreCall=noop,AddTooltipPostCall=function(_,fn) render=fn end}
C_Item.GetItemInfoInstant=function(link) return tonumber(link:match("item:(%d+)")) end
assert(loadfile("Modules/GearScore.lua"))("LitePlus",ns)
assert(loadfile("Modules/ItemTips.lua"))("LitePlus",ns)
local last, refreshes, pending = nil,0,false
ItemRefTooltip={
    IsForbidden=function() return false end, IsShown=function() return true end,
    GetPrimaryTooltipData=function() return data end, AddLine=noop,
    GetPrimaryTooltipInfo=function() return source end, GetProcessingTooltipInfo=function() return source end,
    AddDoubleLine=function(_,_,value) last=value end,
    RefreshDataNextUpdate=function() pending=true end,
}
WHITE_FONT_COLOR.WrapTextInColorCode=function(self,s) return s end
LINK_FONT_COLOR=WHITE_FONT_COLOR
local function tick()
    if events.scripts.OnUpdate then events.scripts.OnUpdate(events) end
    if pending then
        pending=false
        refreshes=refreshes+1
        render(ItemRefTooltip,data)
    end
end
local function pulse()
    if ticker and not ticker.cancelled and ticker.remaining>0 then
        ticker.remaining=ticker.remaining-1
        ticker.fn()
    end
    tick()
end
local function count(t)
    local n=0;for _,bag in pairs(t) do n=n+(bag[123] or 0) end;return n
end
ns.Inventory.Initialize({inventory={enabled=true,characters={Current=rec}}})
ItemRefTooltip.RebuildFromTooltipInfo=function() render(ItemRefTooltip,data) end
ns.ItemTips.Initialize({showGearScore=false})
tick()
assert(last=="Bags: 9  Bank: 8")
refreshes=0
stacks[0],stacks[1],cold=4,5,true
fire("BAG_UPDATE",0);tick();fire("BAG_UPDATE",1);fire("BAG_UPDATE_DELAYED");tick()
assert(rec.bags[0][123]==9 and loads==1)
cold=false;fire("ITEM_DATA_LOAD_RESULT",123,true);tick()
assert(rec.bags[1][123]==5 and rec.bags[0][123]==4 and refreshes==0, "no refresh for an unchanged total")
open=true;partial=true;fire("BANKFRAME_OPENED");tick()
partial=false;blocked=true;pulse()
assert(count(rec.bankTabs)==8 and refreshes==0)
blocked=false;pulse()
assert(count(rec.bankTabs)==9 and ticker.cancelled and last=="Bags: 9  Bank: 9")
bankReads=0
stacks[0]=2
fire("BAG_UPDATE",0);fire("BAG_UPDATE_DELAYED");tick()
assert(last=="Bags: 7  Bank: 9" and bankReads==0 and refreshes==2)
partial=true;fire("BANK_TABS_CHANGED",0);tick()
for i=1,8 do pulse() end
local expired=ticker
assert(expired.remaining==0 and count(rec.bankTabs)==9)
fire("BAG_UPDATE",0);fire("BAG_UPDATE_DELAYED");tick()
assert(ticker==expired, "unrelated bag changes must not start another retry window")
stacks[7]=8
fire("PLAYERBANKSLOTS_CHANGED",2);tick()
assert(ticker~=expired and ticker.remaining==8)
partial=false;pulse()
assert(count(rec.bankTabs)==13 and last=="Bags: 7  Bank: 13" and ticker.cancelled)
stacks[6],stacks[0],bankReads,refreshes=2,5,0,0
fire("BAG_UPDATE",0);fire("BAG_UPDATE",6);fire("BAG_UPDATE_DELAYED");tick()
assert(last=="Bags: 10  Bank: 10" and bankReads==72 and refreshes==1)
data.id=999;source.getterArgs[1]="item:999";stacks[0]=6;fire("BAG_UPDATE",0);fire("BAG_UPDATE_DELAYED");tick()
assert(refreshes==1,"ignore unrelated open links")
source.getterArgs[1]="item:123";stacks[0]=7;fire("BAG_UPDATE",0);fire("BAG_UPDATE_DELAYED");tick()
assert(refreshes==2 and last=="Bags: 12  Bank: 10","inventory-only recipe link uses its actual input ID")
-- A pending item can finish after the last page retry. The event gets one read, not a new ticker.
stacks[7],blocked,cold=12,true,true
fire("BAG_UPDATE",7);fire("BAG_UPDATE_DELAYED");tick()
assert(events.events.ITEM_DATA_LOAD_RESULT and count(rec.bankTabs)==10)
for i=1,8 do pulse() end
local afterTimeout=ticker
assert(afterTimeout.remaining==0 and count(rec.bankTabs)==10)
cold,blocked=false,false
fire("ITEM_DATA_LOAD_RESULT",123,true);tick()
assert(count(rec.bankTabs)==14 and last=="Bags: 12  Bank: 14" and ticker==afterTimeout)
-- Bags and bank may be waiting on the same ID. One successful load refreshes both.
local previousLoads=loads
cold,blocked,stacks[1],stacks[7]=true,true,4,13
fire("BAG_UPDATE",1);fire("BAG_UPDATE",7);fire("BAG_UPDATE_DELAYED");tick()
assert(loads==previousLoads+1 and last=="Bags: 12  Bank: 14")
cold,blocked=false,false;fire("ITEM_DATA_LOAD_RESULT",123,true);tick()
assert(ticker.cancelled and last=="Bags: 11  Bank: 15")
-- Closing the bank while loading never commits a late bank response.
cold,blocked,stacks[7]=true,true,1
fire("BAG_UPDATE",7);fire("BAG_UPDATE_DELAYED");tick()
open=false;fire("BANKFRAME_CLOSED");tick();assert(ticker.cancelled)
cold,blocked,bankReads=false,false,0
fire("ITEM_DATA_LOAD_RESULT",123,true);tick()
assert(count(rec.bankTabs)==15 and bankReads==0)
open=true;fire("BANKFRAME_OPENED");tick()
assert(count(rec.bankTabs)==3)
print("PASS: late and shared bank item completions, no extra retries or reads after close")
do
    local refresh = ItemRefTooltip.RefreshDataNextUpdate
    ItemRefTooltip.RefreshDataNextUpdate = function() error("simulated tooltip fault") end
    stacks[0],stacks[6]=17,8
    fire("BAG_CONTAINER_UPDATE")
    local ok,err=pcall(tick)
    assert(not ok and err:find("simulated tooltip fault",1,true))
    assert(rec.bags[0][123]==17 and rec.bankTabs[6][123]==8 and not events.scripts.OnUpdate)
    ItemRefTooltip.RefreshDataNextUpdate=refresh
    print("PASS: UI failure leaves both completed snapshots in place")
end
partial=true;fire("BANK_TABS_CHANGED",0);tick()
open=false;fire("BANKFRAME_CLOSED");tick();assert(ticker.cancelled)
ns.Inventory.SetEnabled(false)
assert(not next(events.events) and not events.scripts.OnUpdate)
print("PASS: atomic carried counts, bank-only changes, bounded retry rearming and coalesced item link refresh")
