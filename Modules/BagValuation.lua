local _, ns = ...
local L, prices, helper = ns.L, ns.AuctionPrices, ns.AuctionHelper
local label, button = helper.Label, helper.Button
local valuation = {}
ns.BagValuation = valuation

local PAGE_SIZE = 11
local window, items, incomplete, scanning, timer, retries
local waiting, results, stacks = {}, {}, {}
local page, sortKey, ascending, kind = 1, "value", false

local function enabled()
    return prices.IsEnabled() and prices.GetBagValuation() and not InCombatLockdown()
end

local function number(value)
    return not issecretvalue(value) and type(value) == "number" and value >= 0 and value < math.huge
end

local function text(value)
    return not issecretvalue(value) and type(value) == "string" and value ~= "" and value ~= RETRIEVING_ITEM_INFO
end

local function readable(value)
    return not issecretvalue(value) and type(value) == "table" and canaccesstable(value)
end

local function bagSize(bag)
    local size = ns.GetBagSize(bag)
    if not number(size) then return end
    if size > 0 then return size end
    if bag == Enum.BagIndex.Backpack then return end
    -- Zero slots can also mean the equipped bag is still loading.
    local slot = C_Container.ContainerIDToInventoryID(bag)
    if not number(slot) then return end
    local equipped = C_Item.DoesItemExist(ItemLocation:CreateFromEquipmentSlot(slot))
    if not issecretvalue(equipped) and equipped == false then return 0 end
end

local function gearName(id, link, name, slotName, location)
    local base = C_Item.GetItemNameByID(id)
    if not text(base) or issecretvalue(slotName) then return end
    name = prices.GearLinkName(base, link, name)
    if not text(name) then return end
    if text(slotName) and slotName ~= base then
        if name ~= base and name ~= slotName then return end
        name = slotName
    end
    -- A cached base name alone cannot identify a random suffix.
    local key = C_AuctionHouse.GetItemKeyFromItem(location)
    if not readable(key) or not canaccessallvalues(key.itemID, key.itemSuffix) or key.itemID ~= id
        or (key.itemSuffix ~= 0 and name == base) then return end
    return name, key
end

local function record(grouped, id, name, count)
    local key = id .. ":" .. name
    local row = grouped[key]
    if not row then
        row = { id = id, name = name, held = 0, eligible = 0 }
        grouped[key] = row
    end
    row.held = row.held + count
    return row
end

-- Count an identifiable copy towards Held, but never wait for a link or
-- resolve a random suffix just to exclude an unauctionable item.
local function excluded(grouped, info)
    if not number(info.itemID) or not number(info.stackCount) then return true end
    local name = info.itemName
    if issecretvalue(name) then return true end
    if not text(name) and text(info.hyperlink) then name = C_Item.GetItemNameByID(info.hyperlink) end
    if text(name) then record(grouped, info.itemID, name, info.stackCount) end
    return true
end

local function addStack(grouped, location, info, id)
    local valid = C_AuctionHouse.IsSellItemValid(location, false)
    if issecretvalue(valid) or type(valid) ~= "boolean" then return end
    if not valid then return excluded(grouped, info) end
    local count, link = info.stackCount, info.hyperlink
    if not number(count) or count < 1 or not text(link) or not canaccessallvalues(info.isBound, info.isLocked)
        or info.isBound ~= false or info.isLocked ~= false then return end
    local linked = C_Item.GetItemInfoInstant(link)
    if issecretvalue(linked) or linked ~= id then return end
    local name, _, quality, _, _, itemType, _, _, _, icon, sell, class = C_Item.GetItemInfo(link)
    if not text(name) or not text(itemType) or not number(class) then return end
    if class == Enum.ItemClass.Key then return true end
    local key
    if class == Enum.ItemClass.Armor or class == Enum.ItemClass.Weapon then
        name, key = gearName(id, link, name, info.itemName, location)
        if not name then return end
    end
    local row = record(grouped, id, name, count)
    local rejected = prices.IsVendorRejected(id) or (not issecretvalue(info.hasNoValue) and info.hasNoValue == true)
    local vendor
    if not rejected and not issecretvalue(info.hasNoValue) and info.hasNoValue == false
        and number(sell) and sell > 0 then vendor = sell end
    if row.eligible == 0 then
        row.kind, row.link, row.vendor, row.rejected = itemType, link, vendor, rejected
        row.key = key
        if number(icon) then row.icon = icon end
        if number(quality) then row.quality = quality end
        items[#items + 1] = row
    elseif row.vendor ~= vendor or row.rejected ~= rejected then
        -- Mixed vendor flags cannot establish one price for the whole surplus.
        row.vendor, row.rejected = nil, false
    end
    row.eligible = row.eligible + count
    -- A suffix can recur after another variant. Keep row/count pairs in
    -- actual slot order without retaining locations or the container records.
    local index = #stacks
    stacks[index + 1], stacks[index + 2] = row, count
    return true
end

local function readSlot(grouped, pending, bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if issecretvalue(info) then return end
    if not info then
        local occupied = C_Container.HasContainerItem(bag, slot)
        if issecretvalue(occupied) or occupied == nil then return end
        if not occupied then return true end
    end
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    if not readable(location) then return end
    local valid = location:IsValid()
    if issecretvalue(valid) or valid ~= true then return end
    local id
    if info then
        if not readable(info) then return end
        if (not issecretvalue(info.isBound) and info.isBound) or (not issecretvalue(info.isLocked) and info.isLocked) then
            return excluded(grouped, info)
        end
        id = info.itemID
    else
        id = C_Item.GetItemID(location)
    end
    if not number(id) or id <= 0 then return end
    local cached = C_Item.IsItemDataCachedByID(id)
    if issecretvalue(cached) then return end
    if cached and info and addStack(grouped, location, info, id) then return true end
    if not pending[id] then
        pending[id] = true
        if cached == false and not waiting[id] then
            window:RegisterEvent("ITEM_DATA_LOAD_RESULT")
            C_Item.RequestLoadItemDataByID(id)
        end
    end
end

local function scanBags()
    local grouped, pending = {}, {}
    items, incomplete = {}, false
    wipe(stacks)
    for _, bag in ipairs(ns.CarriedBagIDs) do
        if bag ~= Enum.BagIndex.Keyring then
            local size = bagSize(bag)
            if not size then incomplete = true end
            for slot = 1, size or 0 do
                if not readSlot(grouped, pending, bag, slot) then incomplete = true end
            end
        end
    end
    waiting = pending
    if next(waiting) then window:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    else window:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
    window.kind:GenerateMenu()
end

local function allocate()
    local remaining, missing = {}, false
    for _, row in ipairs(items) do
        local id = row.id
        if remaining[id] == nil then
            local need = ns.ShoppingList.GetReserved(id)
            remaining[id] = number(need) and need or false
        end
        if remaining[id] then row.reserved = 0
        else row.reserved, missing = nil, true end
    end
    for i = 1, #stacks, 2 do
        local row, count = stacks[i], stacks[i + 1]
        local need = remaining[row.id]
        if need and need > 0 then
            local take = math.min(need, count)
            row.reserved = row.reserved + take
            remaining[row.id] = need - take
        end
    end
    return missing
end

local function estimate(changed)
    local missing = allocate()
    local surplus = false
    for _, row in ipairs(items) do
        local id = row.id
        row.surplus = row.reserved and row.eligible - row.reserved
        if row.surplus and row.surplus > 0 then surplus = true end
        if not changed or changed[tostring(id)] then
            local quote = ns.AuctionMarket.GetCurrentPrice(id, row.name, row.link)
            row.price, row.updated = nil, nil
            if readable(quote) and number(quote.price) and quote.price > 0 and number(quote.updated) then
                row.price, row.updated = quote.price, quote.updated
            end
        end
        row.value = row.surplus and row.price and prices.NormalizeCopper(row.price * row.surplus)
    end
    window.refresh:SetEnabled(not scanning and (ns.AuctionRefresh.IsActive() or (surplus and not missing and not incomplete)))
    return missing
end

local function refreshTargets()
    if not enabled() then return end
    -- Include filtered and off-page surplus. Recheck the slots at click time
    -- in case a bag change is still waiting for its delayed UI redraw.
    items = nil
    valuation.Refresh(scanning)
    if incomplete or window.needsReservations then return end
    local targets, seen = {}, {}
    for _, row in ipairs(items) do
        if row.surplus > 0 then
            local token, key = prices.BrowseKey(row.key or C_AuctionHouse.MakeItemKey(row.id, 0, 0))
            if not token or (seen[token] and seen[token] ~= row.name) then
                window.hint:SetText(L.REFRESH_FAILED)
                return
            end
            if not seen[token] then
                seen[token] = row.name
                targets[#targets + 1] = { token = token, key = key, name = row.key and row.name }
            end
        end
    end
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
    detail(L.VALUATION_VALUE, prices.Money(item.value))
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
    local total, missing, types, known = 0, 0, 0, 0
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
    local amount = (known > 0 or missing == 0) and total or nil
    window.total:SetText(not message and #results > 0 and L.VALUATION_TOTAL:format(prices.Money(amount)) or "")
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
    if text(input) and input:match("^%d+$") and ns.ShoppingList.SetKeep(editor.id, tonumber(input)) then
        closeEditor()
    else
        window.hint:SetText(L.VALUATION_FAILED)
    end
end

local function click(row, mouse)
    local item = row.item
    if not item or not enabled() then return end
    local base = C_Item.GetItemNameByID(item.id)
    local name = text(base) and base or item.name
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
    { "name", L.VALUATION_NAME, 36, 170 }, { "held", L.VALUATION_HELD, 210, 51 },
    { "reserved", L.VALUATION_RESERVED, 265, 72 }, { "surplus", L.VALUATION_SURPLUS, 341, 72 },
    { "price", L.VALUATION_PRICE, 417, 110 }, { "vendor", L.VALUATION_VENDOR, 531, 108 },
    { "value", L.VALUATION_VALUE, 643, 123 },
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
    row:SetSize(772, 30)
    row:SetPoint("TOPLEFT", 0, -66 - (index - 1) * 30)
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
        row[key] = label(row, "", x, 9, width, key == "name" and "GameFontHighlight" or "GameFontHighlightSmall",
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
    window.total = label(window, "", 6, 401, 380)
    window.missing = label(window, "", 390, 401, 376, "GameFontHighlightSmall", "RIGHT")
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
    window.needsReservations = estimate(changed)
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
