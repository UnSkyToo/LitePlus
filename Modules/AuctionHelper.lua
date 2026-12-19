local _, ns = ...
local L, prices = ns.L, ns.AuctionPrices
local helper = {}
ns.AuctionHelper = helper

local panel, tab, content, scanButton, stamp, notice
local opened, scanning, active, buttonTicker
local pages, selected, shown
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

function helper.CreateRefreshButton(window, bags, collect)
    local refresh = ns.AuctionRefresh
    local title = bags and L.VALUATION_REFRESH or L.SHOP_REFRESH
    local function notify(done, value)
        window.refresh:SetText(done and L.REFRESH_PROGRESS:format(done, value) or title)
        window.refreshMessage = done and L.REFRESH_STOP_HINT or value
        window.hint:SetText(window.refreshMessage)
    end
    window.refresh = helper.Button(window, title, 6, 444, 150, function()
        if refresh.IsActive() then refresh.Cancel(); return end
        if not prices.CanRefresh() or not window:IsShown() then return end
        local targets = collect()
        if targets then refresh.Start(targets, bags, notify) end
    end)
    window.refresh:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(bags and L.VALUATION_REFRESH_HINT or L.SHOP_REFRESH_HINT, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    window.refresh:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    window:HookScript("OnHide", function()
        refresh.Cancel()
        window.refreshMessage = nil
        if GameTooltip:IsOwned(window.refresh) then GameTooltip:Hide() end
    end)
end

function helper.UpdateScanButton()
    if not scanButton or not scanButton:IsShown() then return end
    local remaining, incomplete, ready = prices.GetScanStatus()
    local cursor, total, pending = ns.AuctionScanner.GetProgress()
    if cursor then
        if not total then scanButton:SetText(L.AUCTION_SCAN_WAITING)
        elseif cursor < total then scanButton:SetText(L.AUCTION_SCAN_PROGRESS:format(cursor, total))
        else scanButton:SetText(L.AUCTION_SCAN_RESOLVING:format(pending)) end
    elseif remaining > 0 then
        local label = L.AUCTION_SCAN_COOLDOWN
        if incomplete then label = incomplete == "partial" and L.AUCTION_SCAN_PARTIAL_COOLDOWN or L.AUCTION_SCAN_INCOMPLETE_COOLDOWN end
        scanButton:SetText(label:format(math.floor(remaining / 60), remaining % 60))
    else
        scanButton:SetText(L.AUCTION_SCAN)
    end
    scanButton:SetEnabled(ready)
end

local function showButtonTip()
    GameTooltip:SetOwner(scanButton, "ANCHOR_TOP")
    GameTooltip:SetText(L.AUCTION_SCAN)
    GameTooltip:AddLine(L.AUCTION_SCAN_HINT, 1, 1, 1, true)
    local lastScan, attempt, timedOut = prices.GetScanDetails()
    if lastScan then
        GameTooltip:AddLine(L.AUCTION_SCAN_LAST:format(date("%Y-%m-%d %H:%M", lastScan)), 0.75, 0.75, 0.75)
    end
    if attempt then
        local message = timedOut and L.AUCTION_SCAN_TIMEOUT or L.AUCTION_SCAN_FAILED
        if attempt.status == "partial" then message = L.AUCTION_SCAN_PARTIAL:format(attempt.saved, attempt.skipped or 0) end
        GameTooltip:AddLine(message, 1, 0.65, 0.2, true)
        if attempt.total then
            GameTooltip:AddLine(L.AUCTION_SCAN_PROGRESS:format(attempt.read, attempt.total), 0.75, 0.75, 0.75)
        end
    end
    GameTooltip:Show()
end

function helper.CreateScanButton(parent)
    scanButton = CreateFrame("Button", "LitePlusAuctionScanButton", parent, "UIPanelButtonTemplate")
    scanButton:Hide()
    scanButton:SetScript("OnClick", prices.StartScan)
    scanButton:SetScript("OnEnter", showButtonTip)
    scanButton:SetScript("OnLeave", function() if GameTooltip:IsOwned(scanButton) then GameTooltip:Hide() end end)
    scanButton:SetScript("OnShow", function()
        helper.UpdateScanButton()
        if buttonTicker then buttonTicker:Cancel() end
        buttonTicker = C_Timer.NewTicker(1, helper.UpdateScanButton)
    end)
    scanButton:SetScript("OnHide", function()
        if buttonTicker then buttonTicker:Cancel(); buttonTicker = nil end
        if GameTooltip:IsOwned(scanButton) then GameTooltip:Hide() end
    end)
    return scanButton
end

function helper.IsScanButtonShown()
    return scanButton and scanButton:IsShown()
end

function helper.RefreshScanButton(isOpen)
    if not scanButton then return end
    scanButton:SetShown(isOpen and prices.IsEnabled() and prices.GetShowScanButton() and helper.IsShown())
    helper.UpdateScanButton()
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
    ns.AuctionRefresh.Cancel()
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

local function refreshVendor(statusOnly)
    ns.VendorFinder.Refresh(scanning, statusOnly)
end

-- Keep the selected page when a native search hides the helper. Only the
-- displayed page owns controls and event subscriptions.
local function initPages()
    pages = {}
    local function add(view, title, enabled)
        if view then pages[#pages + 1] = { view = view, title = title, enabled = enabled } end
    end
    add(ns.GearFinder, L.FINDER_TITLE, prices.GetGearFinder)
    add(ns.ShoppingFinder, L.SHOP_TITLE, prices.GetShoppingList)
    add(ns.BagValuation, L.VALUATION_TITLE, prices.GetBagValuation)
    if prices.HasVendorFinder() then add(ns.VendorFinder, L.VENDOR_TITLE, prices.GetVendorFinder) end
end

local function firstEnabled()
    for _, page in ipairs(pages) do
        if page.enabled() then return page end
    end
end

local function hidePage()
    if not shown then return end
    if shown.view == ns.VendorFinder then ns.AuctionVendor.Stop() end
    shown.view.Hide()
    shown = nil
end

function helper.RefreshPage(changed)
    if not active or not shown or InCombatLockdown() then return end
    local view = shown.view
    if view ~= ns.GearFinder and view ~= ns.VendorFinder then view.Refresh(scanning, changed) end
end

local function showPage()
    stamp:ClearAllPoints()
    if prices.GetShowScanButton() then stamp:SetPoint("RIGHT", scanButton, "LEFT", -12, 0)
    else stamp:SetPoint("RIGHT", panel, "TOPRIGHT", -14, -42) end
    if InCombatLockdown() then
        hidePage()
        notice:SetText(L.AUCTION_COMBAT)
        notice:Show()
        return
    end
    if not selected or not selected.enabled() then selected = firstEnabled() end
    local last
    for _, page in ipairs(pages) do
        local header, enabled = page.header, page.enabled()
        header:SetShown(enabled)
        if enabled and #pages > 1 then
            header:ClearAllPoints()
            if last then header:SetPoint("LEFT", last, "RIGHT", 3, 0)
            else header:SetPoint("TOPLEFT", 55, -26) end
            if selected == page then PanelTemplates_SelectTab(header)
            else PanelTemplates_DeselectTab(header) end
            last = header
        end
    end
    notice:SetText(L.AUCTION_SCAN_ONLY)
    notice:SetShown(not selected)
    if shown ~= selected then
        hidePage()
        shown = selected
        if shown then shown.view.Show(content) end
    end
    local stampTime, stampLabel = nil, L.AUCTION_SNAPSHOT
    if shown then
        if shown.view == ns.GearFinder then
            local snapshot = prices.GetGearSnapshot()
            stampTime = snapshot and snapshot.time
        elseif shown.view == ns.VendorFinder then
            local snapshot = prices.GetVendorSnapshot()
            stampTime = snapshot and snapshot.time
            refreshVendor()
            ns.AuctionVendor.Load(snapshot, refreshVendor)
        else
            stampLabel = L.AUCTION_SCAN_LAST
            stampTime = ns.AuctionMarket.GetLastScan()
            helper.RefreshPage()
        end
    end
    stamp:SetText(stampTime and stampLabel:format(date("%m-%d %H:%M", stampTime)) or "")
end

local function selectHelper()
    if opened and tab and tab:IsShown() and not InCombatLockdown() then
        AuctionHouseFrame:SetDisplayMode(mode)
    end
end

function helper.ToggleGear()
    if not pages then return end
    if active and selected == pages[1] then
        AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
        return
    end
    selected = pages[1]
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
    for _, page in ipairs(pages) do
        if #pages == 1 then
            page.header = helper.Label(panel, page.title, 60, 34, 220, "GameFontNormalLarge")
        else
            local header = CreateFrame("Button", nil, panel, "AuctionHouseFrameTopTabTemplate")
            header:SetText(page.title)
            -- Keep the localized tab labels clear of the timestamp and scan button.
            header:HookScript("OnShow", function(self) PanelTemplates_TabResize(self, 4, nil, 70, 109) end)
            header:SetScript("OnClick", function()
                if InCombatLockdown() or not page.enabled() then return end
                selected = page
                showPage()
            end)
            page.header = header
        end
    end
    helper.CreateScanButton(panel)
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
        helper.RefreshScanButton(opened)
    end)
    panel:SetScript("OnHide", function()
        active = false
        panel:UnregisterEvent("PLAYER_REGEN_ENABLED")
        hidePage()
        PanelTemplates_DeselectTab(tab)
        helper.RefreshScanButton(opened)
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
    if not pages then initPages() end
    local visible = opened and prices.IsEnabled() and (firstEnabled() ~= nil or prices.GetShowScanButton())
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
    helper.RefreshScanButton(opened)
end
