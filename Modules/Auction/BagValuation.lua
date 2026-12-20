local _, ns = ...
local L, prices, helper = ns.L, ns.AuctionPrices, ns.AuctionHelper
local label, button = helper.Label, helper.Button
local data, quotes = ns.BagValuationData, ns.AuctionQuotes
local number = quotes.IsNumber
local valuation = {}
ns.BagValuation = valuation

local PAGE_SIZE, ROW_HEIGHT = 11, 28
local window, items, incomplete, scanning, timer, retries
local waiting, results, stacks = {}, {}, {}
local page, sortKey, ascending, kind = 1, "value", false

local function enabled()
    return prices.IsEnabled() and prices.GetBagValuation() and not InCombatLockdown()
end

local function requestItem(id)
    window:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    C_Item.RequestLoadItemDataByID(id)
end

local function scanBags()
    items, incomplete, waiting = data.Scan(waiting, stacks, requestItem)
    if next(waiting) then window:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    else window:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
    window.kind:GenerateMenu()
end

local function refreshTargets()
    if not enabled() then return end
    -- Include filtered and off-page surplus. Recheck the slots at click time
    -- in case a bag change is still waiting for its delayed UI redraw.
    items = nil
    valuation.Refresh(scanning)
    if incomplete or window.needsReservations then return end
    local targets = data.RefreshTargets(items)
    if not targets then window.hint:SetText(L.REFRESH_FAILED) end
    return targets
end

local function hideTip(row)
    if not GameTooltip:IsForbidden() and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function vendorText(item, count)
    if item.rejected then return L.AUCTION_REJECTED end
    return prices.Money(item.vendor and count and item.vendor * count)
end

local function showTip(row)
    local item = row.item
    if not item or GameTooltip:IsForbidden() then return end
    local function detail(title, value)
        GameTooltip:AddDoubleLine(title, value, 1, 0.82, 0, 1, 1, 1)
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(item.name)
    detail(L.VALUATION_ELIGIBLE, tostring(item.eligible))
    local need = ns.ShoppingList.GetReserved(item.id)
    detail(L.VALUATION_NEED, number(need) and tostring(need) or L.AUCTION_UNKNOWN)
    if number(need) and need > 0 then GameTooltip:AddLine(L.VALUATION_ALLOCATION, 0.8, 0.8, 0.8, true) end
    if row.price:IsTruncated() then detail(L.VALUATION_PRICE, prices.Money(item.price)) end
    if row.vendor:IsTruncated() then detail(L.VALUATION_VENDOR, vendorText(item, 1)) end
    detail(L.VALUATION_VALUE, prices.Money(item.value))
    detail(L.VALUATION_NET:format(prices.GetCutPercent()), prices.Money(item.proceeds))
    detail(L.VALUATION_SELL, vendorText(item, item.surplus))
    if item.value and item.vendor then
        local delta = item.value - item.vendor * item.surplus
        detail(L.VALUATION_DIFF, (delta > 0 and "+" or delta < 0 and "-" or "") .. prices.Money(math.abs(delta)))
    end
    if item.updated then
        GameTooltip:AddLine(L.AUCTION_PRICE_TIME:format(date("%Y-%m-%d %H:%M", item.updated)), 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine(L.VALUATION_CAUTION, 1, 0.65, 0.2, true)
    GameTooltip:Show()
end

local function displayPage(target)
    local pages = math.max(1, math.ceil(#results / PAGE_SIZE))
    page = math.max(1, math.min(pages, target))
    window.prev:SetEnabled(page > 1)
    window.next:SetEnabled(page < pages)
    window.page:SetText(L.FINDER_PAGE:format(page, pages, #results))
    for i, row in ipairs(window.rows) do
        hideTip(row)
        local item = results[(page - 1) * PAGE_SIZE + i]
        row.item = item
        row:SetShown(item ~= nil)
        if item then
            local color = ITEM_QUALITY_COLORS[item.quality] or WHITE_FONT_COLOR
            row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.name:SetText(item.name)
            row.name:SetTextColor(color.r, color.g, color.b)
            row.held:SetText(item.held)
            row.reserved:SetText(item.reserved or "—")
            row.surplus:SetText(item.surplus or "—")
            row.price:SetText(prices.Money(item.price))
            row.vendor:SetText(vendorText(item, 1))
            row.value:SetText(prices.Money(item.value))
            row.proceeds:SetText(prices.Money(item.proceeds))
            if row:IsMouseOver() then showTip(row) end
        end
    end
end

local function compare(a, b)
    local left, right = a[sortKey], b[sortKey]
    if left ~= right then
        if left == nil then return false end
        if right == nil then return true end
        if ascending then return left < right end
        return left > right
    end
    if a.name == b.name then return a.id < b.id end
    return a.name < b.name
end

local function filter(keepPage)
    if not items then return end
    local input = window.minimum:GetText()
    local minimum = not issecretvalue(input) and (input == "" and 0 or tonumber(input))
    local surplus, priced, above = window.surplus:GetChecked(), window.priced:GetChecked(), window.above:GetChecked()
    local total, proceeds, missing, types, known = 0, 0, 0, 0, 0
    local pending = incomplete or window.needsReservations
    wipe(results)
    if number(minimum) then
        for _, row in ipairs(items) do
            if (not kind or row.kind == kind) and (not surplus or (row.surplus and row.surplus > 0)) then
                if not row.price and row.surplus and row.surplus > 0 then
                    missing, types = missing + row.surplus, types + 1
                end
                if (not priced or row.price) and (not above or (row.vendor and row.price and row.price > row.vendor))
                    and (minimum == 0 or (row.value and row.value / 10000 >= minimum)) then
                    results[#results + 1] = row
                    if row.value then
                        total = total + row.value
                        proceeds = proceeds + row.proceeds
                        known = known + row.surplus
                    end
                end
            end
        end
        table.sort(results, compare)
    end
    local message = not number(minimum) and L.VALUATION_INVALID or pending and L.VALUATION_PENDING
    window.empty:SetText(message or L.VALUATION_EMPTY)
    window.empty:SetShown(#results == 0)
    window.status:SetText(message and #results > 0 and message or "")
    local showTotals = not message and #results > 0
    if known == 0 and missing > 0 then total, proceeds = nil, nil end
    window.total:SetText(showTotals and L.VALUATION_TOTAL:format(prices.Money(total)) or "")
    window.proceeds:SetText(showTotals and L.VALUATION_NET:format(prices.GetCutPercent())
        .. "  " .. prices.Money(proceeds) or "")
    window.missing:SetText(not message and L.VALUATION_MISSING:format(types, missing) or "")
    displayPage(keepPage and page or 1)
end

local function hint()
    if window.editor.id then return L.VALUATION_ALLOCATION end
    if scanning then return L.FINDER_SCANNING end
    if window.refreshMessage then return window.refreshMessage end
    return L.VALUATION_SEARCH .. (prices.GetShoppingList() and "  " .. L.VALUATION_EDIT or "")
end

local function closeEditor()
    window.editor.id = nil
    window.editor.input:ClearFocus()
    window.editor:Hide()
    window.paging:Show()
    window.hint:SetText(hint())
end

local function saveKeep()
    local editor = window.editor
    if not editor.id or not enabled() or not prices.GetShoppingList() then return end
    local input = editor.input:GetText()
    if quotes.IsText(input) and input:match("^%d+$") and ns.ShoppingList.SetKeep(editor.id, tonumber(input)) then
        closeEditor()
    else
        window.hint:SetText(L.VALUATION_FAILED)
    end
end

local function click(row, mouse)
    local item = row.item
    if not item or not enabled() then return end
    local name = quotes.ItemName(C_Item.GetItemNameByID(item.id)) or item.name
    if mouse ~= "RightButton" then
        if not scanning then helper.Search(name, window.hint) end
        return
    end
    if not prices.GetShoppingList() then return end
    local keep = ns.ShoppingList.GetKeep(item.id)
    if not number(keep) then return end
    local editor = window.editor
    -- Pin the ID, not a recycled row that can move after a price or bag update.
    editor.id = item.id
    editor.name:SetText(name)
    editor.input:SetText(keep)
    window.paging:Hide()
    editor:Show()
    editor.input:SetFocus()
    editor.input:HighlightText()
    window.hint:SetText(hint())
end

local function buildEditor()
    local editor = CreateFrame("Frame", nil, window)
    window.editor = editor
    editor:Hide()
    editor:SetSize(772, 24)
    editor:SetPoint("TOPLEFT", 0, -420)
    editor.name = label(editor, "", 8, 5, 265, "GameFontHighlight")
    label(editor, L.VALUATION_KEEP, 278, 5, 178, nil, "RIGHT")
    local input = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
    editor.input = input
    input:SetPoint("TOPLEFT", 471, 0)
    input:SetSize(102, 23)
    input:SetAutoFocus(false)
    input:SetScript("OnEscapePressed", closeEditor)
    input:SetScript("OnEnterPressed", saveKeep)
    editor.save = button(editor, L.VALUATION_SAVE, 590, 0, 83, saveKeep)
    editor.cancel = button(editor, L.VALUATION_CANCEL, 681, 0, 83, closeEditor)
end

local function menu(_, root)
    local function option(value)
        root:CreateRadio(value or L.FINDER_ANY, function() return kind == value end, function()
            kind = value
            filter()
        end)
    end
    option(nil)
    local types, seen = {}, {}
    if kind then types[1], seen[kind] = kind, true end
    for _, row in ipairs(items or {}) do
        if not seen[row.kind] then
            types[#types + 1] = row.kind
            seen[row.kind] = true
        end
    end
    table.sort(types)
    for _, value in ipairs(types) do option(value) end
end

local function check(title, x, width)
    local box = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    box:SetPoint("TOPLEFT", x, -16)
    box:SetHitRectInsets(0, -width, 0, 0)
    label(box, title, 24, 6, width, "GameFontHighlightSmall")
    box:SetScript("OnClick", function() filter() end)
    return box
end

local function buildFilters()
    label(window, L.VALUATION_KIND, 6, 1, 147)
    window.kind = CreateFrame("DropdownButton", nil, window, "WowStyle1DropdownTemplate")
    window.kind:SetPoint("TOPLEFT", 0, -16)
    window.kind:SetWidth(148)
    window.kind:SetupMenu(menu)
    label(window, L.VALUATION_MIN, 161, 1, 116)
    local minimum = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
    window.minimum = minimum
    minimum:SetPoint("TOPLEFT", 161, -17)
    minimum:SetSize(108, 23)
    minimum:SetMaxLetters(13)
    minimum:SetAutoFocus(false)
    minimum:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    minimum:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    minimum:HookScript("OnTextChanged", function() filter() end)
    window.surplus = check(L.VALUATION_SURPLUS_ONLY, 284, 85)
    window.above = check(L.VALUATION_ABOVE, 395, 115)
    window.priced = check(L.VALUATION_PRICED, 536, 85)
    window.reset = button(window, L.FINDER_RESET, 652, 18, 116, function()
        kind = nil
        window.kind:GenerateMenu()
        window.surplus:SetChecked(false)
        window.above:SetChecked(false)
        window.priced:SetChecked(false)
        local input = minimum:GetText()
        if not issecretvalue(input) and input == "" then filter() else minimum:SetText("") end
    end)
end

local columns = {
    { "name", L.VALUATION_NAME, 36, 134 }, { "held", L.VALUATION_HELD, 174, 46 },
    { "reserved", L.VALUATION_RESERVED, 224, 70 }, { "surplus", L.VALUATION_SURPLUS, 298, 63 },
    { "price", L.VALUATION_PRICE, 365, 96 }, { "vendor", L.VALUATION_VENDOR, 465, 96 },
    { "value", L.VALUATION_VALUE, 565, 98 }, { "proceeds", L.VALUATION_PROCEEDS, 667, 99 },
}

local function header(key, title, x, width)
    local sort = CreateFrame("Button", nil, window)
    window.headers[key] = sort
    sort:SetPoint("TOPLEFT", x, -46)
    sort:SetSize(width, 20)
    sort:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    label(sort, title, 0, 3, width - 14, nil, key == "name" and "LEFT" or "RIGHT")
    local arrow = sort:CreateTexture(nil, "ARTWORK")
    sort.arrow = arrow
    arrow:SetAtlas("auctionhouse-ui-sortarrow", true)
    arrow:SetPoint("RIGHT")
    arrow:SetShown(key == sortKey)
    sort:SetScript("OnClick", function()
        window.headers[sortKey].arrow:Hide()
        if key == sortKey then ascending = not ascending else ascending = key == "name" end
        sortKey = key
        arrow:SetTexCoord(0, 1, ascending and 1 or 0, ascending and 0 or 1)
        arrow:Show()
        filter()
    end)
end

local function buildRow(index)
    local row = CreateFrame("Button", nil, window)
    row:SetSize(772, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -66 - (index - 1) * ROW_HEIGHT)
    if index % 2 == 1 then
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.7, 0.55, 0.25, 0.10)
    end
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("LEFT", 6, 0)
    for _, column in ipairs(columns) do
        local key, _, x, width = unpack(column)
        row[key] = label(row, "", x, 8, width, key == "name" and "GameFontHighlight" or "GameFontHighlightSmall",
            key == "name" and "LEFT" or "RIGHT")
    end
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnEnter", showTip)
    row:SetScript("OnLeave", hideTip)
    row:SetScript("OnHide", hideTip)
    row:SetScript("OnClick", click)
    return row
end

local function readLater(delay, readBags)
    if timer then timer:Cancel() end
    timer = C_Timer.NewTimer(delay, function()
        timer = nil
        if readBags then items = nil end
        valuation.Refresh(scanning)
    end)
end

local function onEvent(_, event, id, value)
    if event == "PLAYER_REGEN_DISABLED" or not enabled() then valuation.Hide(); return end
    if event == "ITEM_DATA_LOAD_RESULT" then
        if not canaccessallvalues(id, value) or not waiting[id] or not value then return end
    elseif event == "ITEM_LOCK_CHANGED" and canaccessallvalues(id, value) then
        if not value or id == Enum.BagIndex.Keyring or not ns.CarriedBags[id] then return end
    end
    if timer and retries == 0 then return end
    retries = 0
    readLater(0.05, true)
end

local function stop(self)
    self:UnregisterAllEvents()
    if timer then timer:Cancel(); timer = nil end
    if self.editor.id then closeEditor() end
    self.minimum:ClearFocus()
    for _, row in ipairs(self.rows) do
        hideTip(row)
        row.item = nil
    end
    items, scanning = nil, nil
    wipe(waiting)
    wipe(results)
    wipe(stacks)
end

local function build(parent)
    window = CreateFrame("Frame", "LitePlusBagValuation", parent)
    window:Hide()
    window:SetAllPoints()
    buildFilters()
    window.headers, window.rows = {}, {}
    for _, column in ipairs(columns) do header(unpack(column)) end
    for i = 1, PAGE_SIZE do window.rows[i] = buildRow(i) end
    window.empty = label(window, "", 6, 218, 760, "GameFontHighlight", "CENTER")
    window.total = label(window, "", 6, 380, 380)
    window.proceeds = label(window, "", 390, 380, 376, nil, "RIGHT")
    window.missing = label(window, "", 6, 401, 760, "GameFontHighlightSmall", "RIGHT")
    window.status = label(window, "", 6, 401, 760, "GameFontHighlightSmall", "CENTER")
    local paging = CreateFrame("Frame", nil, window)
    window.paging = paging
    paging:SetPoint("TOPLEFT", 0, -420)
    paging:SetSize(772, 24)
    window.prev = button(paging, L.FINDER_PREV, 224, 0, 78, function() displayPage(page - 1) end)
    window.page = label(paging, "", 307, 5, 158, "GameFontNormal", "CENTER")
    window.next = button(paging, L.FINDER_NEXT, 470, 0, 78, function() displayPage(page + 1) end)
    window.hint = label(window, "", 164, 452, 604, "GameFontHighlightSmall", "RIGHT")
    buildEditor()
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta)
        if not window.editor.id then displayPage(page + (delta > 0 and -1 or 1)) end
    end)
    window:SetScript("OnShow", function(self)
        retries = 0
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("BAG_CONTAINER_UPDATE")
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("ITEM_LOCK_CHANGED")
    end)
    window:SetScript("OnEvent", onEvent)
    window:SetScript("OnHide", stop)
    helper.CreateRefreshButton(window, true, refreshTargets)
end

function valuation.Show(parent)
    if not enabled() then return end
    if not window then build(parent) end
    window:Show()
end

function valuation.Hide()
    if window then window:Hide() end
end

function valuation.Refresh(isScanning, changed)
    if not window or not window:IsShown() then return end
    if not enabled() then valuation.Hide(); return end
    if not items then
        scanBags()
        changed = nil
    elseif scanning and not isScanning then
        -- Absent listings can invalidate prices even for IDs outside the update.
        changed = nil
    elseif changed and scanning == isScanning and not window.needsReservations and window.shopping == prices.GetShoppingList() then
        local relevant = false
        for _, item in ipairs(items) do
            if changed[tostring(item.id)] then relevant = true; break end
        end
        if not relevant then return end
    end
    scanning = isScanning
    if not changed and not ns.AuctionRefresh.IsActive() then window.refreshMessage = nil end
    window.shopping = prices.GetShoppingList()
    local missing, surplus = data.Estimate(items, stacks, changed)
    window.needsReservations = missing
    window.refresh:SetEnabled(not scanning and (ns.AuctionRefresh.IsActive() or (surplus and not missing and not incomplete)))
    if window.editor.id and (not window.shopping or window.needsReservations) then closeEditor() end
    window.hint:SetText(hint())
    filter(true)
    -- A load result can precede the slot link. Limit rechecks even if an
    -- unreadable slot never resolves, then wait for a real change.
    if (incomplete or window.needsReservations) and not timer and retries < 4 then
        retries = retries + 1
        readLater(0.25 * retries, incomplete)
    end
end
