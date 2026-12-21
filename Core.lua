local addonName, ns = ...

ns.addonName = addonName

ns.CarriedBagIDs = { Enum.BagIndex.Backpack, Enum.BagIndex.Bag_1, Enum.BagIndex.Bag_2,
    Enum.BagIndex.Bag_3, Enum.BagIndex.Bag_4, Enum.BagIndex.ReagentBag, Enum.BagIndex.Keyring }
ns.CarriedBags = {}
for _, bag in ipairs(ns.CarriedBagIDs) do ns.CarriedBags[bag] = true end

function ns.GetBagSize(bag)
    if bag == Enum.BagIndex.Keyring then return GetKeyRingSize() end
    return C_Container.GetContainerNumSlots(bag)
end

-- Forever 1.60.2 removed the query but kept the same personal bank bag slots.
function ns.UsesBankBags()
    local check = C_Bank.ShouldUsePlayerBagsInBank
    return Enum.BagIndex.Characterbanktab ~= nil and (not check or check())
end

-- The first personal bank container is built in. The others have bag sockets.
function ns.GetBankBagLocation(bag)
    local index = bag - Enum.BagIndex.CharacterBankTab_1 + 1
    if index <= 1 or not ns.UsesBankBags() then return end
    return ItemLocation:CreateFromBagAndSlot(Enum.BagIndex.Characterbanktab, index)
end

function ns.GetBankBags()
    local bankType = Enum.BankType.Character
    local canView = C_Bank.CanViewBank(bankType)
    if issecretvalue(canView) or not canView then return end
    local ids = C_Bank.FetchPurchasedBankTabIDs(bankType)
    if issecretvalue(ids) or not ids or not canaccesstable(ids) or #ids == 0 then return end
    local purchased = C_Bank.FetchNumPurchasedBankTabs(bankType)
    if issecretvalue(purchased) or #ids ~= purchased then return end
    local tabs = {}
    for _, bag in ipairs(ids) do
        if issecretvalue(bag) or type(bag) ~= "number" or tabs[bag]
            or bag < Enum.BagIndex.CharacterBankTab_1 or bag > Enum.BagIndex.CharacterBankTab_9 then return end
        tabs[bag] = true
    end
    if tabs[Enum.BagIndex.CharacterBankTab_1] then return tabs end
end

function ns.GetTooltipItemLink(item)
    if issecretvalue(item) or type(item) ~= "table" or not canaccesstable(item)
        or issecretvalue(item.guid) or issecretvalue(item.hyperlink) then return end
    local link = item.guid and C_Item.GetItemLinkByGUID(item.guid)
    if issecretvalue(link) then return end
    link = link or item.hyperlink
    if type(link) == "string" and link ~= "" then return link end
end

function ns.GetPlayerName()
    local name, surname = UnitName("player")
    if issecretvalue(name) or not name or name == "" then return end
    if not RegionalUniqueNamesEnabled() or issecretvalue(surname) then return name end
    return NameUtil.GetFullNameWithoutRealm(name, surname)
end

function ns.GetRealmKey()
    if not RegionalUniqueNamesEnabled() then return GetRealmName() end
    local pvp = C_GameRules.IsGameRuleActive(Enum.GameRule.PvPRuleset)
    if C_GameRules.IsGameRuleActive(Enum.GameRule.RPRuleset) then return pvp and "RPPvP" or "RP" end
    if pvp then return "PvP" end
    return C_GameRules.IsGameRuleActive(Enum.GameRule.HardcoreRuleset) and "HC" or "PvE"
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon ~= addonName then
        return
    end
    self:UnregisterEvent("ADDON_LOADED")

    if type(LitePlusDB) ~= "table" then
        LitePlusDB = {}
    end
    ns.MovableBags.Initialize(LitePlusDB)
    ns.Backpack.Initialize(LitePlusDB)
    ns.Bank.Initialize(LitePlusDB)
    ns.Inventory.Initialize(LitePlusDB)
    ns.ShoppingList.Initialize(LitePlusDB)
    ns.AuctionPrices.Initialize(LitePlusDB)
    ns.ItemTips.Initialize(LitePlusDB)
    ns.MinimapButton.Initialize(LitePlusDB)
    ns.LevelingWindow.Initialize(LitePlusDB)
    ns.QuestPins.Initialize(LitePlusDB)
    ns.QuestDots.Initialize(LitePlusDB)
    ns.SpellAlerts.Initialize(LitePlusDB)
    ns.RegisterSettings()
end)
