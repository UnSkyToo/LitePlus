local _, ns = ...
local L, prices = ns.L, ns.AuctionPrices
local helper = {}
ns.AuctionHelper = helper

local panel, tab, content, gearHeader, vendorTab, scanButton, stamp, notice
local opened, scanning, active, showVendor
local target
local mode = { "LitePlusAuctionHelper" }

function helper.Label(parent, text, x, y, width, font, align)
    local line = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetWidth(width)
    line:SetJustifyH(align or "LEFT")
    line:SetWordWrap(false)
    line:SetText(text)
    return line
end

function helper.Button(parent, text, x, y, width, click)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", x, -y)
    button:SetSize(width, 22)
    button:SetText(text)
    button:SetScript("OnClick", click)
    return button
end

function helper.IsShown()
    return active == true
end

local function clearTarget()
    if not target then return end
    target = nil
    AuctionHouseFrame:UnregisterCallback(AuctionHouseFrameMixin.Event.BrowseSearchStarted, helper)
end

function helper.GetGearTarget(tooltip, id, link, infoName)
    if not target or target.id ~= id or tooltip ~= GameTooltip then return end
    local frame, owner = AuctionHouseFrame, tooltip:GetOwner()
    if issecretvalue(owner) or not owner or owner:IsForbidden() or not frame:IsShown() then return end
    local display = frame:GetDisplayMode()
    local pane = display == AuctionHouseFrameDisplayMode.Buy and frame.BrowseResultsFrame
        or display == AuctionHouseFrameDisplayMode.ItemBuy and frame.ItemBuyFrame
    if not pane or not DoesAncestryInclude(pane, owner) then return end

    -- A native row can show a plain sample link even for a specific suffix.
    local key
    if owner.GetRowData then
        local row = owner:GetRowData()
        if not issecretvalue(row) and type(row) == "table" and canaccesstable(row) then key = row.itemKey end
    elseif pane.ItemDisplay and owner == pane.ItemDisplay.ItemButton then
        key = pane.ItemDisplay:GetItemKey()
    end
    if prices.MatchesGearTarget(target, key, link, infoName) then return target end
end

function helper.Search(name, hint, offer)
    local frame = AuctionHouseFrame
    if not opened or not frame or not frame:IsShown() then hint:SetText(L.FINDER_AWAY); return end
    if not active or scanning or InCombatLockdown() or not C_AuctionHouse.IsThrottledMessageSystemReady()
        or not frame.SetSearchText or not frame.GetCategoriesList or not frame.SearchBar or not frame.SearchBar.StartSearch then
        hint:SetText(L.FINDER_BUSY)
        return
    end
    -- In Forever clearing the category switches this page to Buy and keeps saved filters.
    local categories = frame:GetCategoriesList()
    if not categories or not categories.SetSelectedCategory then hint:SetText(L.FINDER_BUSY); return end
    categories:SetSelectedCategory(nil)
    if not frame:SetSearchText(name) then print("LitePlus: " .. L.FINDER_BUSY); return end
    frame.SearchBar:StartSearch()
    -- StartSearch fires BrowseSearchStarted synchronously. Listen for the next search.
    if offer then
        target = { id = offer.id, name = offer.name, price = offer.price }
        frame:RegisterCallback(AuctionHouseFrameMixin.Event.BrowseSearchStarted, clearTarget, helper)
    end
    return true
end

local function hideVendor()
    if not vendorTab then return end
    ns.AuctionVendor.Stop()
    ns.VendorFinder.Hide()
end

local function refreshVendor(statusOnly)
    ns.VendorFinder.Refresh(scanning, statusOnly)
end

local function showPage()
    stamp:ClearAllPoints()
    if prices.GetShowScanButton() then stamp:SetPoint("RIGHT", scanButton, "LEFT", -12, 0)
    else stamp:SetPoint("RIGHT", panel, "TOPRIGHT", -14, -42) end
    if InCombatLockdown() then
        ns.GearFinder.Hide()
        hideVendor()
        notice:SetText(L.AUCTION_COMBAT)
        notice:Show()
        return
    end
    local gear, vendor = prices.GetGearFinder(), prices.GetVendorFinder()
    showVendor = vendor and (showVendor or not gear)
    gearHeader:SetShown(gear)
    if vendorTab then
        vendorTab:SetShown(vendor)
        vendorTab:ClearAllPoints()
        if gear then vendorTab:SetPoint("LEFT", gearHeader, "RIGHT", 3, 0)
        else vendorTab:SetPoint("TOPLEFT", 55, -26) end
    end
    notice:SetText(L.AUCTION_SCAN_ONLY)
    notice:SetShown(not (gear or vendor))
    local snapshot
    if not (gear or vendor) then
        ns.GearFinder.Hide()
        hideVendor()
    elseif showVendor then
        ns.GearFinder.Hide()
        PanelTemplates_DeselectTab(gearHeader)
        PanelTemplates_SelectTab(vendorTab)
        snapshot = prices.GetVendorSnapshot()
        refreshVendor()
        ns.VendorFinder.Show(content)
        ns.AuctionVendor.Load(snapshot, refreshVendor)
    else
        hideVendor()
        if vendorTab then
            PanelTemplates_SelectTab(gearHeader)
            PanelTemplates_DeselectTab(vendorTab)
        end
        snapshot = prices.GetGearSnapshot()
        ns.GearFinder.Show(content)
    end
    stamp:SetText(snapshot and L.AUCTION_SNAPSHOT:format(date("%m-%d %H:%M", snapshot.time)) or "")
end

local function selectHelper()
    if opened and tab and tab:IsShown() and not InCombatLockdown() then
        AuctionHouseFrame:SetDisplayMode(mode)
    end
end

function helper.ToggleGear()
    if active and not showVendor then
        AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
        return
    end
    showVendor = false
    if active then showPage() else selectHelper() end
end

local function positionTab()
    -- Auctionator creates its own bottom tabs on first show, after the native three.
    local tabs = AuctionatorAHTabsContainer and AuctionatorAHTabsContainer.Tabs
    local last = tabs and tabs[#tabs] or AuctionHouseFrame.AuctionsTab
    tab:ClearAllPoints()
    tab:SetPoint("LEFT", last, "RIGHT", 3, 0)
end

local function build(frame)
    -- PanelTabButtonTemplate appends to its parent's Tabs. Keep Blizzard's list
    -- intact so its indices and other addons' anchors don't change.
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetAllPoints(frame)
    tab = CreateFrame("Button", "LitePlusAuctionHelperTab", holder, "AuctionHouseFrameTabTemplate")
    tab:SetText(L.AUCTION_HELPER)
    PanelTemplates_TabResize(tab, 20, nil, 70)
    PanelTemplates_DeselectTab(tab)
    tab:SetScript("OnClick", selectHelper)
    positionTab()
    if Auctionator and not AuctionatorAHTabsContainer then
        C_Timer.After(0, function()
            if opened and prices.IsEnabled() and not InCombatLockdown() then positionTab() end
        end)
    end

    -- SetDisplayMode shows the children named in the supplied mode and hides
    -- the standard panes. Only our private child needs hiding on the way back.
    panel = CreateFrame("Frame", nil, frame)
    frame.LitePlusAuctionHelper = panel
    panel:Hide()
    panel:SetAllPoints(frame)
    if prices.HasVendorFinder() then
        gearHeader = CreateFrame("Button", nil, panel, "AuctionHouseFrameTopTabTemplate")
        gearHeader:SetPoint("TOPLEFT", 55, -26)
        gearHeader:SetText(L.FINDER_TITLE)
        gearHeader:SetScript("OnClick", function() showVendor = false; showPage() end)
        vendorTab = CreateFrame("Button", nil, panel, "AuctionHouseFrameTopTabTemplate")
        vendorTab:SetText(L.VENDOR_TITLE)
        vendorTab:SetScript("OnClick", function() showVendor = true; showPage() end)
    else
        gearHeader = helper.Label(panel, L.FINDER_TITLE, 60, 34, 220, "GameFontNormalLarge")
    end
    scanButton = prices.CreateScanButton(panel)
    scanButton:SetSize(230, 22)
    scanButton:SetPoint("TOPRIGHT", -14, -31)
    stamp = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    content = CreateFrame("Frame", nil, panel)
    content:SetPoint("TOPLEFT", 14, -61)
    content:SetSize(772, 466)
    notice = helper.Label(content, "", 6, 180, 760, "GameFontHighlight", "CENTER")
    panel:SetScript("OnShow", function(self)
        if not opened or not prices.IsEnabled() then self:Hide(); return end
        active = true
        for _, native in ipairs(frame.Tabs) do PanelTemplates_DeselectTab(native) end
        PanelTemplates_SelectTab(tab)
        frame:SetTitle(L.AUCTION_HELPER)
        showPage()
        prices.RefreshScanButton()
    end)
    panel:SetScript("OnHide", function()
        active = false
        panel:UnregisterEvent("PLAYER_REGEN_ENABLED")
        ns.GearFinder.Hide()
        hideVendor()
        PanelTemplates_DeselectTab(tab)
        prices.RefreshScanButton()
    end)
    panel:SetScript("OnEvent", function()
        panel:UnregisterEvent("PLAYER_REGEN_ENABLED")
        helper.Refresh(opened, scanning)
    end)
    hooksecurefunc(frame, "SetDisplayMode", function(_, nextMode)
        if active and nextMode ~= mode then panel:Hide() end
        if nextMode ~= AuctionHouseFrameDisplayMode.Buy and nextMode ~= AuctionHouseFrameDisplayMode.ItemBuy then
            clearTarget()
        end
    end)
end

function helper.Refresh(isOpen, isScanning)
    opened, scanning = isOpen, isScanning
    if target and (not opened or scanning or not prices.IsEnabled() or not prices.GetGearFinder()) then clearTarget() end
    local frame = AuctionHouseFrame
    local visible = opened and prices.IsEnabled()
        and (prices.GetGearFinder() or prices.GetVendorFinder() or prices.GetShowScanButton())
    if visible and not tab and frame and frame.AuctionsTab and frame.Tabs and frame.SetDisplayMode
        and AuctionHouseFrameDisplayMode and not InCombatLockdown() then build(frame) end
    if tab then
        if not visible then
            if active and frame:IsShown() then
                -- Disabling tracking unregisters the price events. Keep this
                -- one wake-up so the native window never stays in an empty mode.
                if InCombatLockdown() then panel:RegisterEvent("PLAYER_REGEN_ENABLED")
                else frame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy) end
            else
                panel:Hide()
            end
        end
        tab:SetShown(visible)
    end
    ns.GearFinder.Refresh(opened, scanning)
    if active then showPage() end
    prices.RefreshScanButton()
end
