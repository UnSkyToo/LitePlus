local _, ns = ...
local L, list, quotes = ns.L, ns.ShoppingList, ns.AuctionQuotes
local label, button, money = ns.AuctionHelper.Label, ns.AuctionHelper.Button, ns.AuctionPrices.Money
local tracker = {}
ns.ShoppingTracker = tracker

local events = CreateFrame("Frame")
local enabled, hooked, window, merchant, resume
local pending, retry
local marks = {}
local backdrop = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function panel(name, parent, title, width)
    local frame = CreateFrame("Frame", name, parent, "BackdropTemplate")
    frame:Hide()
    frame:SetWidth(width)
    frame:SetClampedToScreen(true)
    frame:SetBackdrop(backdrop)
    frame:SetBackdropColor(0.06, 0.055, 0.045, 0.97)
    frame:SetBackdropBorderColor(0.72, 0.67, 0.54)
    label(frame, title, 14, 13, width - 28, "GameFontNormal")
    return frame
end

local function hideTip(row)
    if not GameTooltip:IsForbidden() and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function clearRow(row)
    hideTip(row)
    if row.timer then row.timer:Cancel(); row.timer = nil end
    row.id, row.requested = nil, nil
end

local function showTip(row)
    if not row.id or GameTooltip:IsForbidden() then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(row.id)
end

local function updateName(row, item)
    local icon = C_Item.GetItemIconByID(item.id)
    row.icon:SetTexture(not issecretvalue(icon) and icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    local name = quotes.ItemName(C_Item.GetItemNameByID(item.id)) or item.name
    row.cells[1]:SetText(name or "#" .. item.id)
    return name
end

local function identify(row, item)
    if row.id ~= item.id then clearRow(row) end
    row.id = item.id
    -- A manual target may have only an item ID after a reload. Do not
    -- restart its request on each bag change while it stays in this row.
    if updateName(row, item) or row.requested then return end
    row.requested = true
    C_Item.RequestLoadItemDataByID(item.id)
    row.timer = ns.CraftingCosts.WaitForName(item.id, function() return row:IsVisible() end, function(ready)
        row.timer = nil
        if ready then updateName(row, item) end
    end)
    if not row.timer then updateName(row, item) end
end

local function makeRow(section, i)
    local row = CreateFrame("Button", nil, section)
    local positions = section.positions
    row:SetSize(positions[#positions] - 10, 26)
    row:SetPoint("TOPLEFT", 8, -19 - (i - 1) * 26)
    if i % 2 == 1 then
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.7, 0.55, 0.25, 0.10)
    end
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 5, 0)
    row.cells = {}
    for j = 1, #positions - 1 do
        row.cells[j] = label(row, "", positions[j] - 8, 7, positions[j + 1] - positions[j] - 5,
            "GameFontHighlightSmall", j == 1 and "LEFT" or "RIGHT")
    end
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:SetScript("OnEnter", showTip)
    row:SetScript("OnLeave", hideTip)
    row:SetScript("OnHide", clearRow)
    return row
end

local function display(section, page)
    local data, limit = section.data, section.limit
    local pages = math.max(1, math.ceil(#data / limit))
    section.page = math.min(pages, math.max(1, page))
    section.nav:SetShown(pages > 1)
    section.prev:SetEnabled(section.page > 1)
    section.next:SetEnabled(section.page < pages)
    section.count:SetText(L.FINDER_PAGE:format(section.page, pages, #data))
    for i = 1, math.max(#section.rows, math.min(limit, #data)) do
        local row = section.rows[i] or makeRow(section, i)
        section.rows[i] = row
        local entry = data[(section.page - 1) * limit + i]
        row:SetShown(entry ~= nil)
        if entry then
            identify(row, entry.item or entry)
            section.draw(row, entry)
            if row:IsMouseOver() and not GameTooltip:IsForbidden() and not GameTooltip:IsOwned(row) then showTip(row) end
        end
    end
end

local function section(parent, columns, positions, limit, draw)
    local frame = CreateFrame("Frame", nil, parent)
    local width = positions[#positions]
    frame:SetWidth(width)
    frame.positions, frame.rows, frame.limit, frame.draw, frame.page = positions, {}, limit, draw, 1
    for i, title in ipairs(columns) do
        local header = label(frame, title, positions[i], 1, positions[i + 1] - positions[i] - 5,
            nil, i == 1 and "LEFT" or "RIGHT")
        if i == 1 then frame.heading = header end
    end
    frame.nav = CreateFrame("Frame", nil, frame)
    frame.nav:SetSize(280, 22)
    frame.nav:SetPoint("BOTTOM", 0, 0)
    frame.prev = button(frame.nav, L.FINDER_PREV, 0, 0, 72, function() display(frame, frame.page - 1) end)
    frame.next = button(frame.nav, L.FINDER_NEXT, 208, 0, 72, function() display(frame, frame.page + 1) end)
    frame.count = label(frame.nav, "", 74, 5, 132, nil, "CENTER")
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(self, delta) display(self, self.page - delta) end)
    return frame
end

local function fill(frame, data)
    frame.data = data
    local height = 19 + 26 * math.min(frame.limit, #data) + (#data > frame.limit and 26 or 0)
    frame:SetHeight(height)
    display(frame, frame.page)
    return height
end

local function drawItem(row, entry)
    local item, cells = entry.item, row.cells
    cells[2]:SetText(item.reserved)
    cells[3]:SetText(entry.have or "?")
    cells[4]:SetText(item.pending)
    cells[5]:SetText(entry.need or "?")
end

local function drawPlan(row, plan)
    row.cells[2]:SetText(plan.buy and L.SHOP_BUY or L.SHOP_MAKE)
    row.cells[3]:SetText(plan.crafts)
    row.cells[4]:SetText(plan.crafts * plan.low)
end

local function showList(state, quantities)
    local items, missing, pendingCount = {}, window.missing:GetChecked(), 0
    for _, entry in pairs(quantities) do
        local item = entry.item
        pendingCount = pendingCount + item.pending
        if (item.reserved > 0 or item.pending > 0) and (not missing or entry.need ~= 0) then
            items[#items + 1] = entry
        end
    end
    table.sort(items, function(a, b) return a.item.id < b.item.id end)
    local height = 36 + fill(window.items, items)
    local waiting = not state or (items[1] and items[1].need == nil)
    window.empty:SetShown(#items == 0 or waiting)
    if #items == 0 or waiting then
        window.empty:SetPoint("TOPLEFT", 12, -height - 7)
        window.empty:SetText(waiting and L.SHOP_TRACKER_WAIT or next(quantities) and L.SHOP_MET or L.SHOP_TRACKER_EMPTY)
        height = height + 26
    end
    window.pendingHint:SetShown(pendingCount > 0)
    if pendingCount > 0 then
        window.pendingHint:SetPoint("TOPLEFT", 12, -height - 7)
        window.pendingHint:SetText(L.SHOP_TRACKER_PENDING:format(pendingCount))
        height = height + 26
    end
    local plans = state and state.plans or {}
    window.plans:SetShown(#plans > 0)
    if #plans > 0 then
        window.plans.heading:SetText(L.SHOP_PLANS:format(#plans))
        window.plans:SetPoint("TOPLEFT", 0, -height - 10)
        height = height + 10 + fill(window.plans, plans)
    end
    window:SetHeight(height + 12)
end

local function buildWindow()
    window = panel("LitePlusShoppingWindow", UIParent, L.SHOP_TITLE, 402)
    window:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -100, -100)
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    window:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    window:SetScript("OnHide", function(self)
        self:StopMovingOrSizing()
        tracker.Refresh()
    end)
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
    table.insert(UISpecialFrames, "LitePlusShoppingWindow")
    window.missing = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    window.missing:SetSize(24, 24)
    window.missing:SetPoint("TOPLEFT", 244, -7)
    window.missing:SetChecked(true)
    window.missing:SetHitRectInsets(0, -96, 0, 0)
    label(window.missing, L.SHOP_MISSING_ONLY, 25, 6, 96, "GameFontHighlightSmall")
    window.missing:SetScript("OnClick", function() window.items.page = 1; tracker.Refresh() end)
    window.items = section(window, { L.SHOP_ITEM, L.SHOP_TARGET, L.SHOP_BAGS, L.SHOP_PENDING, L.SHOP_NEED },
        { 38, 173, 228, 278, 338, 393 }, 8, drawItem)
    window.items:SetPoint("TOPLEFT", 0, -36)
    window.empty = label(window, "", 12, 62, 378, "GameFontHighlightSmall", "CENTER")
    window.pendingHint = label(window, "", 12, 0, 378, nil, "CENTER")
    window.plans = section(window, { "", L.SHOP_MODE, L.SHOP_CRAFTS, L.SHOP_OUTPUT },
        { 38, 194, 259, 320, 393 }, 3, drawPlan)
end

-- Blizzard reuses the same buttons on every page and in Buyback. Only mark
-- visible sale buttons whose current merchant index matches an actual offer.
local function hideMerchant()
    if merchant then merchant:Hide() end
    for _, mark in pairs(marks) do mark:Hide() end
end

local function markButton(index, need)
    local slot = (index - 1) % MERCHANT_ITEMS_PER_PAGE + 1
    local native = _G["MerchantItem" .. slot .. "ItemButton"]
    if not native or native:IsForbidden() then return end
    local shown, id = native:IsShown(), native:GetID()
    if not canaccessallvalues(shown, id) or not shown or id ~= index then return end
    local mark = marks[slot]
    if not mark then
        mark = CreateFrame("Frame", nil, native)
        marks[slot] = mark
        mark:SetAllPoints()
        local border = mark:CreateTexture(nil, "OVERLAY")
        border:SetAllPoints()
        border:SetTexture("Interface\\Common\\WhiteIconFrame")
        border:SetVertexColor(0.25, 1, 0.45)
        -- Keep the native stock and stack counters in their corners.
        local band = mark:CreateTexture(nil, "BACKGROUND")
        band:SetPoint("CENTER")
        band:SetSize(35, 14)
        band:SetColorTexture(0.01, 0.08, 0.03, 0.84)
        mark.need = mark:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        mark.need:SetPoint("CENTER")
        mark.need:SetTextColor(0.4, 1, 0.5)
    end
    mark.need:SetText(need)
    mark:Show()
end

local function offerPrice(info, need)
    local price, stack = info.price, info.stackCount
    if issecretvalue(info.hasExtendedCost) then return L.AUCTION_UNKNOWN end
    if info.hasExtendedCost then return L.SHOP_MERCHANT_EXTRA end
    if info.hasExtendedCost ~= false or not quotes.IsNumber(price) or not quotes.IsNumber(stack)
        or stack < 1 or stack % 1 ~= 0 then return L.AUCTION_UNKNOWN end
    -- The displayed price buys one whole pack. The native split dialog
    -- increments by stackCount, including when only one more item is needed.
    local packs = math.ceil(need / stack)
    if info.numAvailable ~= -1 and info.numAvailable < packs * stack then
        return L.SHOP_SHORT:format(info.numAvailable)
    end
    local text = stack == 1 and money(price) or L.SHOP_MERCHANT_PACK:format(money(price), stack)
    return text, packs * price
end

local function drawOffer(row, offer)
    row.cells[2]:SetText(offer.page)
    row.cells[3]:SetText(offer.need)
    row.cells[4]:SetText(offer.price)
end

local function getOffer(index, quantities)
    local id = GetMerchantItemID(index)
    local entry = quotes.IsNumber(id) and quantities[id]
    if not entry or entry.need == 0 then return end
    -- Return the matching entry alone if we cannot confirm availability.
    -- A sold-out or otherwise excluded item does not affect the total.
    local info = C_MerchantFrame.GetItemInfo(index)
    if not quotes.IsReadable(info)
        or not canaccessallvalues(info.isPurchasable, info.numAvailable, info.currencyID, info.spellID) then return entry end
    if info.isPurchasable == false or info.numAvailable == 0 or info.currencyID or info.spellID then return end
    if info.isPurchasable and (info.numAvailable == -1 or quotes.IsNumber(info.numAvailable)) then
        return entry, info
    end
    return entry
end

-- Without the portable window, only count bags if the shop sells a target.
-- Skip the same unrelated offers when drawing the reminder.
local function firstMerchantTarget(items)
    local count = GetMerchantNumItems()
    if not quotes.IsNumber(count) then return end
    for index = 1, count do
        local id = GetMerchantItemID(index)
        local item = quotes.IsNumber(id) and items[id]
        if item and item.reserved > item.pending then return index end
    end
end

local function showMerchant(quantities, first)
    local count = GetMerchantNumItems()
    if not quotes.IsNumber(count) then hideMerchant(); return end
    local offers, seen, units, total = {}, {}, 0, 0
    local incomplete
    for _, mark in pairs(marks) do mark:Hide() end
    for index = first, count do
        local entry, info = getOffer(index, quantities)
        if entry and not info then
            incomplete = true
        elseif entry then
            markButton(index, entry.need)
            local id = entry.item.id
            if not seen[id] then
                local price, cost = offerPrice(info, entry.need)
                offers[#offers + 1] = { id = id, name = quotes.ItemName(info.name) or entry.item.name,
                    page = math.ceil(index / MERCHANT_ITEMS_PER_PAGE), need = entry.need, price = price }
                seen[id] = true
                units = units + entry.need
                total = total and cost and total + cost
            end
        end
    end
    if #offers == 0 then hideMerchant(); return end
    if not merchant then
        merchant = panel("LitePlusMerchantShopping", MerchantFrame, L.SHOP_MERCHANT, 350)
        merchant:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 5, -30)
        merchant.items = section(merchant, { L.SHOP_ITEM, L.SHOP_MERCHANT_PAGE, L.SHOP_NEED, L.SHOP_MERCHANT_PRICE },
            { 38, 137, 179, 219, 341 }, 10, drawOffer)
        merchant.items:SetPoint("TOPLEFT", 0, -36)
        merchant.total = label(merchant, "", 12, 0, 326, "GameFontHighlightSmall", "RIGHT")
    end
    local height = 36 + fill(merchant.items, offers)
    merchant.total:SetPoint("TOPLEFT", 12, -height - 9)
    merchant.total:SetText(incomplete and L.SHOP_MERCHANT_INCOMPLETE or L.SHOP_MERCHANT_TOTAL:format(units, money(total)))
    merchant:SetHeight(height + 36)
    merchant:Show()
end

local function atMerchant()
    if not hooked or MerchantFrame:IsForbidden() then return false end
    local shown, tab = MerchantFrame:IsShown(), MerchantFrame.selectedTab
    return canaccessallvalues(shown, tab) and shown and tab == 1
end

function tracker.Refresh(counts)
    if pending then pending:Cancel(); pending = nil end
    if retry and not counts then retry:Cancel() end
    retry = nil
    local active = enabled and not InCombatLockdown() and (window and window:IsShown() or atMerchant())
    local state = active and list.GetState()
    -- Opening the list before UnitGUID is readable must leave a way to
    -- refresh it. A known empty list can sleep until the next edit.
    if active and not state then events:RegisterEvent("PLAYER_ENTERING_WORLD")
    else events:UnregisterEvent("PLAYER_ENTERING_WORLD") end
    local first = 1
    if active and (not state or next(state.tracked)) then
        events:RegisterEvent("BAG_UPDATE_DELAYED")
        events:RegisterEvent("BAG_CONTAINER_UPDATE")
        if state and not counts then
            if not (window and window:IsShown()) then
                first = firstMerchantTarget(state.items)
                if not first then hideMerchant(); return end
            end
            counts, retry = list.ReadBagsWithRetry(tracker.Refresh)
        end
    else
        events:UnregisterEvent("BAG_UPDATE_DELAYED")
        events:UnregisterEvent("BAG_CONTAINER_UPDATE")
    end
    if not active then hideMerchant(); return end
    local quantities = state and list.Quantities(state, counts) or {}
    if window and window:IsShown() then showList(state, quantities) end
    if counts and next(quantities) and atMerchant() then showMerchant(quantities, first)
    else hideMerchant() end
end

-- A purchase can update several bags and redraw the merchant once per bag.
-- Merge those notifications into one shared inventory read for both views.
local function queueRefresh()
    if enabled and not pending and not InCombatLockdown() then
        pending = C_Timer.NewTimer(0, function()
            pending = nil
            tracker.Refresh()
        end)
    end
end

local function hookMerchant()
    if hooked or not MerchantFrame or MerchantFrame:IsForbidden() or not MerchantFrame_Update
        or not GetMerchantNumItems or not GetMerchantItemID or not C_MerchantFrame or not C_MerchantFrame.GetItemInfo
        or not quotes.IsNumber(MERCHANT_ITEMS_PER_PAGE) or MERCHANT_ITEMS_PER_PAGE < 1 then return end
    hooked = true
    events:UnregisterEvent("MERCHANT_SHOW")
    -- Native bag updates can run even while the shop is closed. Page and
    -- filter changes in the open shop use this same update path.
    hooksecurefunc("MerchantFrame_Update", function()
        if not enabled then return end
        if atMerchant() then queueRefresh()
        elseif merchant and merchant:IsShown() then tracker.Refresh() end
    end)
    MerchantFrame:HookScript("OnHide", function()
        if not enabled then return end
        if merchant then merchant.items.page = 1 end
        tracker.Refresh()
    end)
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        resume = window and window:IsShown()
        if resume then window:Hide() else tracker.Refresh() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        hookMerchant()
        if resume then window:Show(); resume = nil end
        tracker.Refresh()
    elseif event == "MERCHANT_SHOW" then
        if not InCombatLockdown() then hookMerchant(); queueRefresh() end
    else
        queueRefresh()
    end
end)

function tracker.SetEnabled(active)
    enabled = active
    events:UnregisterAllEvents()
    if enabled then
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        if not InCombatLockdown() then hookMerchant() end
        if not hooked then events:RegisterEvent("MERCHANT_SHOW") end
    else
        resume = nil
        if window then window:Hide() end
    end
    tracker.Refresh()
end

function tracker.Open()
    if not enabled then print("LitePlus: " .. L.SHOP_DISABLED); return end
    if InCombatLockdown() then return end
    if window and window:IsShown() then window:Raise(); return end
    if not window then buildWindow() end
    window:Show()
    tracker.Refresh()
end

function tracker.Toggle()
    if window and window:IsShown() and not InCombatLockdown() then window:Hide(); return end
    tracker.Open()
end

SLASH_LITEPLUSSHOP1 = "/lpshop"
SlashCmdList.LITEPLUSSHOP = tracker.Toggle
