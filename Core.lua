local addonName, ns = ...

ns.addonName = addonName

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
    ns.Inventory.Initialize(LitePlusDB)
    ns.AuctionPrices.Initialize(LitePlusDB)
    ns.ItemTips.Initialize(LitePlusDB)
    ns.MinimapButton.Initialize(LitePlusDB)
    ns.LevelingWindow.Initialize(LitePlusDB)
    ns.QuestPins.Initialize(LitePlusDB)
    ns.RegisterSettings()
end)
