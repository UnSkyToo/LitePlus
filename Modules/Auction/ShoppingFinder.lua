local _, ns = ...
local L, prices, helper, list = ns.L, ns.AuctionPrices, ns.AuctionHelper, ns.ShoppingList
local label, button, money = helper.Label, helper.Button, prices.Money
local finder = {}
ns.ShoppingFinder = finder

local PAGE_SIZE, TIER_COUNT = 8, 3
local window, scanning, state, counts, rows, selected, plan
local pendingBags, bagRetry
local plans, page, detail = false, 1, 1
local results, requested, waiting = {}, {}, {}
local requesting, nameTimer
local itemColumns = { L.SHOP_ITEM, L.SHOP_TARGET, L.SHOP_BAGS, L.SHOP_PENDING, L.SHOP_NEED, L.SHOP_LOWEST, L.SHOP_COST }
local planColumns = { L.SHOP_ITEM, L.SHOP_CRAFTS, L.SHOP_OUTPUT, L.SHOP_MODE, L.SHOP_MATERIALS, L.SHOP_PRODUCT, L.SHOP_COST }
local itemLayout = { 30, 181, 232, 278, 338, 383, 505, 628 }
local planLayout = { 30, 145, 193, 245, 298, 408, 518, 628 }

local function enabled()
    return prices.IsEnabled() and prices.GetShoppingList() and not InCombatLockdown()
end

local function active()
    return window and window:IsShown() and enabled() and state and state == list.GetState()
end

local function readName(id)
    local name = C_Item.GetItemNameByID(id)
    if issecretvalue(name) then return false end
    if type(name) == "string" and name ~= "" and name ~= RETRIEVING_ITEM_INFO then return name end
end

local function stopNames()
    window:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    if nameTimer then nameTimer:Cancel(); nameTimer = nil end
end

local function finishName(id)
    waiting[id] = nil
    if not next(waiting) then stopNames() end
end

-- Success can precede a readable name. Recheck only pending IDs, without
-- issuing another request, and stop even if no completion event arrives.
local function checkNames()
    if not enabled() then finder.Hide(); return end
    local redraw
    for id, attempts in pairs(waiting) do
        if not state or not state.tracked[id] then
            finishName(id)
        elseif readName(id) or attempts <= 1 then
            finishName(id)
            redraw = true
        else
            waiting[id] = attempts - 1
        end
    end
    if redraw then finder.Refresh(scanning) end
end

local function itemName(item)
    local id = item.id
    local name = readName(id)
    if name == nil and not requested[id] then
        requested[id], waiting[id] = true, 8
        window:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        -- The event can fire inside RequestLoadItemDataByID. Let this render
        -- consume the new name instead of overwriting a nested redraw.
        requesting = true
        C_Item.RequestLoadItemDataByID(id)
        requesting = nil
        if waiting[id] then name = readName(id) end
    end
    if waiting[id] then
        if name then finishName(id)
        elseif not nameTimer then nameTimer = C_Timer.NewTicker(0.25, checkNames) end
    end
    return name or item.name
end

local function hideTip(row)
    if not GameTooltip:IsForbidden() and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function showTip(row)
    if not row.entry or GameTooltip:IsForbidden() then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(row.entry.id)
end

local function search(row)
    if not row.entry or not active() then return end
    if scanning then window.hint:SetText(L.FINDER_BUSY); return end
    local name = itemName(row.entry)
    if not name then window.hint:SetText(waiting[row.entry.id] and L.SHOP_NAME_WAIT or L.AUCTION_UNKNOWN); return end
    helper.Search(name, window.hint)
end

local function shortage(row)
    if not row.covered or row.cost then return end
    local last = row.levels[#row.levels]
    local limited = last and row.item.limit and last.price > row.item.limit
    return "|cffff9955" .. (limited and L.SHOP_CAPPED or L.SHOP_SHORT):format(row.covered) .. "|r"
end

local function itemsText(row, cells, name)
    local item = row.item
    cells[2]:SetText(item.reserved)
    cells[3]:SetText(row.have or "?")
    cells[4]:SetText(item.pending)
    cells[5]:SetText(row.need or "?")
    local first = row.levels and row.levels[1]
    if first then
        local text = money(first.price)
        if item.limit and first.price > item.limit then text = "|cffff9955" .. L.SHOP_OVER .. "|r " .. text end
        cells[6]:SetText(text)
    else
        cells[6]:SetText(prices.GetPrice(item.id, name) and L.SHOP_OLD or L.AUCTION_UNKNOWN)
    end
    cells[7]:SetText(shortage(row) or money(row.cost))
end

local function plansText(row, cells)
    cells[2]:SetText(row.plan.crafts)
    cells[3]:SetText(row.output)
    cells[4]:SetText(row.plan.buy and L.SHOP_BUY or L.SHOP_MAKE)
    cells[5]:SetText(money(row.materials))
    cells[6]:SetText(money(row.product))
    cells[7]:SetText(money(row.cash))
end

local function markSelection()
    local target = plan
    if not plans then target = state and state.items[selected] end
    local visible = false
    for _, row in ipairs(window.rows) do
        local match = target ~= nil and row.entry == target
        row.mark:SetShown(match)
        row.accent:SetShown(match)
        if match then visible = true end
    end
    -- Paging and bag changes can hide a draft. Keep its editor and identify the hidden target.
    local hint = plans and L.SHOP_ORDER or L.SHOP_PENDING_HINT
    if target and not visible then hint = "|cffffb84d" .. L.SHOP_OFF_PAGE .. "|r    " .. hint end
    window.editHint:SetText(hint)
end

local function displayRow(row, data)
    hideTip(row)
    row.entry = data and (data.plan or data.item)
    row:SetShown(data ~= nil)
    if not data then return end
    local item = row.entry
    local icon = C_Item.GetItemIconByID(item.id)
    row.icon:SetTexture(not issecretvalue(icon) and icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    local name = itemName(item)
    row.cells[1]:SetText(name or "#" .. item.id)
    if plans then plansText(data, row.cells) else itemsText(data, row.cells, name) end
    if row:IsMouseOver() then showTip(row) end
end

local function display(number)
    local pages = math.max(1, math.ceil(#results / PAGE_SIZE))
    page = math.max(1, math.min(pages, number))
    window.prev:SetEnabled(page > 1)
    window.next:SetEnabled(page < pages)
    window.page:SetText(L.FINDER_PAGE:format(page, pages, #results))
    for index, row in ipairs(window.rows) do
        displayRow(row, results[(page - 1) * PAGE_SIZE + index])
    end
    markSelection()
end

local function describeItem()
    local edit = window.edit
    local row = rows and rows[selected]
    edit.clear:SetEnabled(row and row.item.once > 0 or false)
    edit.name:SetText("")
    edit.reference:SetText("")
    edit.source:SetText("")
    edit.coverage:SetText("")
    local levels = row and row.levels
    if row then
        local item = row.item
        local name = itemName(item)
        edit.name:SetText(L.SHOP_SELECTION:format(item.reserved - item.once - item.keep, item.id, name or ""))
        local quote = prices.GetPrice(item.id, name)
        if quote then
            edit.reference:SetText(L.SHOP_REFERENCE:format(money(quote.price), date("%Y-%m-%d %H:%M", quote.updated)))
        end
        if levels then
            edit.source:SetText(L.SHOP_TIERS:format(date("%m-%d %H:%M", row.stamp)))
            if row.covered then
                local warning = shortage(row)
                local summary = L.SHOP_COVERED:format(row.covered, money(row.subtotal))
                edit.coverage:SetText(warning and warning .. "    " .. summary or summary)
            end
        else
            edit.source:SetText(L.SHOP_NO_TIERS)
        end
    end
    local pages = levels and math.ceil(#levels / TIER_COUNT) or 0
    detail = math.max(1, math.min(pages, detail))
    edit.prev:SetShown(pages > 1)
    edit.next:SetShown(pages > 1)
    edit.prev:SetEnabled(detail > 1)
    edit.next:SetEnabled(detail < pages)
    for index, tier in ipairs(edit.tiers) do
        local level = levels and levels[(detail - 1) * TIER_COUNT + index]
        local text = ""
        if level then
            -- Preserve divided buyouts that are not whole copper per item.
            text = level.price % 1 == 0 and money(level.price) .. " × " .. level.count
                or money(level.price * level.count) .. " / " .. level.count
            if row.item.limit and level.price > row.item.limit then text = "|cffff9955" .. L.SHOP_OVER .. "|r  " .. text end
        end
        tier:SetText(text)
    end
end

local function recipeLabel(source)
    local rank = source.level and L.SHOP_RANK:format(source.level) or ""
    return L.SHOP_RECIPE:format(source.recipeID, rank, itemName(source) or source.name)
end

local function describePlan()
    local edit = window.recipe
    edit:SetShown(plan ~= nil)
    if not plan then return end
    edit.name:SetText(recipeLabel(plan))
    edit.switch:SetText(plan.buy and L.SHOP_SWITCH_MAKE or L.SHOP_SWITCH_BUY)
    edit.batch:SetText(L.SHOP_BATCH:format(plan.low, plan.crafts, plan.low * plan.crafts))
    detail = math.max(1, math.min(#plan.materials + 1, detail))
    local part = plan.materials[detail]
    if part then
        edit.material:SetText(L.SHOP_PART:format(detail, #plan.materials, itemName(part) or "#" .. part.id, part.quantity * plan.crafts))
    else
        edit.material:SetText(L.SHOP_OUTPUT .. "    " .. (itemName(plan) or plan.name) .. " × " .. plan.low * plan.crafts)
    end
    edit.prev:SetEnabled(detail > 1)
    edit.next:SetEnabled(part ~= nil)
end

local function fillItem(id)
    local edit = window.edit
    local item = state and state.items[id]
    selected, detail = id, 1
    edit.once:SetText(item and item.once or 1)
    edit.keep:SetText(item and item.keep or 0)
    edit.pending:SetText(item and item.pending or 0)
    edit.limit:SetText(item and item.limit and ("%.4f"):format(item.limit / 10000) or "")
    describeItem()
    markSelection()
end

local function selectItem(id)
    fillItem(id)
    window.edit.input:SetText(id or "")
end

local function selectPlan(value)
    plan, detail = value, 1
    if plan then window.recipe.crafts:SetText(plan.crafts) end
    describePlan()
    markSelection()
end

local function inspect(btn)
    local entry = btn:GetParent().entry
    if not active() or not entry then return end
    if plans then selectPlan(entry) else selectItem(entry.id) end
end

local function removeRow(btn)
    local row = btn:GetParent()
    local entry = row.entry
    if not active() or not entry then return end
    if plans then return list.RemovePlan(entry) end
    if not entry.sources then return list.SetItem(entry.id, 0, 0, 0) end

    -- A material can belong to several plans. Keep the action tied to the
    -- original entry even if the same row is reused while the menu is open.
    MenuUtil.CreateContextMenu(btn, function(_, root)
        root:CreateTitle(itemName(entry) or "#" .. entry.id)
        if entry.once + entry.keep + entry.pending > 0 or entry.limit then
            root:CreateButton(L.SHOP_REMOVE_MANUAL, function()
                if active() and row.entry == entry then list.SetItem(entry.id, 0, 0, 0) end
            end)
        end
        for _, source in ipairs(entry.sources) do
            root:CreateButton(L.SHOP_REMOVE_PLAN .. "  " .. recipeLabel(source), function()
                if active() and row.entry == entry then list.RemovePlan(source) end
            end)
        end
    end)
end

local function layout(cells, top)
    local positions = plans and planLayout or itemLayout
    for index, cell in ipairs(cells) do
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", positions[index], -top)
        cell:SetWidth(positions[index + 1] - positions[index] - 5)
    end
end

local function byID(a, b) return a.item.id < b.item.id end

local function listed(row)
    return row and (row.item.reserved > 0 or row.item.pending > 0)
        and (not window.missing:GetChecked() or row.need ~= 0)
end

local function stopBags()
    if pendingBags then pendingBags:Cancel(); pendingBags = nil end
    if bagRetry then bagRetry:Cancel(); bagRetry = nil end
end

local function readBags()
    stopBags()
    counts, bagRetry = list.ReadBagsWithRetry(function(updated)
        if not enabled() then finder.Hide(); return end
        counts, bagRetry = updated, nil
        finder.Refresh(scanning)
    end)
end

local function needsPrice(row)
    return row.need and (row.need > 0 or (plans and row.item.inPlan))
end

local function refreshTargets()
    if not active() then return end
    finder.Refresh(scanning, nil, true)
    if not counts then return end
    -- Rows are already combined by ID across plans, manual targets and stacks.
    local ids = {}
    for id, row in pairs(rows) do
        if needsPrice(row) then ids[#ids + 1] = id end
    end
    table.sort(ids)
    return ids
end

local function updateStatus(total, changed)
    window.total:SetText(L.SHOP_TOTAL:format(money(total)))
    local canRefresh = ns.AuctionRefresh.IsActive()
    if not changed and not canRefresh then window.refreshMessage = nil end
    if rows and not canRefresh then
        for _, row in pairs(rows) do
            if needsPrice(row) then canRefresh = true; break end
        end
    end
    window.refresh:SetEnabled(not scanning and canRefresh)
    window.hint:SetText(scanning and L.FINDER_SCANNING or window.refreshMessage or (not state or not counts) and L.SHOP_WAIT
        or plans and L.SHOP_PLAN_EDIT_HINT or L.SHOP_EDIT_HINT)
end

function finder.Refresh(isScanning, changed, rereadBags)
    if not window or not window:IsShown() then return end
    if not enabled() then finder.Hide(); return end
    local nextState = list.GetState()
    if rows and nextState == state and changed and isScanning == scanning and not rereadBags then
        local relevant
        for id in pairs(state.tracked) do
            if changed[tostring(id)] then relevant = true; break end
        end
        if not relevant then return end
        -- Item prices cannot change filtering or order. Plans share stock
        -- and tiers, so they still need a full allocation on every reply.
        if not plans then
            updateStatus(list.UpdatePrices(rows, counts, changed), changed)
            for _, row in ipairs(window.rows) do
                if row.entry and changed[tostring(row.entry.id)] then displayRow(row, rows[row.entry.id]) end
            end
            if selected and changed[tostring(selected)] then describeItem() end
            return
        end
    end
    local previous, oldSelection = state, rows and rows[selected]
    state, scanning = nextState, isScanning
    wipe(results)
    local allPlans, total
    if state then
        if rereadBags or not rows or previous.guid ~= state.guid then readBags() end
        rows, allPlans, total = list.Summary(state, counts, plans)
        if plans then
            results = allPlans
        else
            for _, row in pairs(rows) do
                if listed(row) then results[#results + 1] = row end
            end
            table.sort(results, byID)
        end
    else
        stopBags()
        rows, counts = nil, nil
    end
    if previous ~= state then
        ns.AuctionRefresh.Cancel()
        if not previous or not state or previous.guid ~= state.guid then
            selected, plan, page = nil, nil, 1
        elseif plan then
            plan = state.byKey[plan.key]
        end
        -- A removed target can still have a price row for a recipe comparison.
        if selected and (not rows[selected] or (listed(oldSelection) and not listed(rows[selected]))) then selected = nil end
    end
    window.plans:SetText(L.SHOP_PLANS:format(state and #state.plans or 0))
    window.empty:SetShown(#results == 0)
    window.empty:SetText(not state and L.SHOP_WAIT or plans and L.SHOP_PLAN_EMPTY
        or window.missing:GetChecked() and L.SHOP_MET or L.SHOP_EMPTY)
    updateStatus(total, changed)
    display(page)
    local first = window.rows[1].entry
    if plans then
        if previous ~= state or not plan then selectPlan(plan or first)
        else describePlan() end
    elseif previous ~= state then
        selectItem(selected or (first and first.id))
    else
        describeItem()
    end
end

local function mode(showPlans, inspectID)
    ns.AuctionRefresh.Cancel()
    plans, page, detail = showPlans, 1, 1
    window.items:SetEnabled(plans)
    window.plans:SetEnabled(not plans)
    window.add:SetShown(not plans)
    window.missing:SetShown(not plans)
    window.edit:SetShown(not plans)
    window.recipe:Hide()
    layout(window.headers, 31)
    local headers = plans and planColumns or itemColumns
    for i, cell in ipairs(window.headers) do cell:SetText(headers[i]) end
    for _, row in ipairs(window.rows) do layout(row.cells, 8) end
    finder.Refresh(scanning, nil, pendingBags ~= nil)
    if not active() then return end
    if plans then return selectPlan(plan) end
    if inspectID then return selectItem(inspectID) end
    -- Both recipe alternatives stay tracked. Only keep the previous selection
    -- if it is visible on the item page after filtering and paging.
    for _, row in ipairs(window.rows) do
        if row.entry and row.entry.id == selected then return selectItem(selected) end
    end
    local first = window.rows[1].entry
    selectItem(first and first.id)
end

local function inputID()
    local value = window.edit.input:GetText()
    if issecretvalue(value) then return end
    local id = tonumber(value:match("^%s*(%d+)%s*$") or value:match("^%s*item:(%d+)%s*$") or value:match("|Hitem:(%d+)"))
    if id and id > 0 and id <= 2147483647 then return id end
end

local function quantity(box)
    local text = box:GetText()
    if issecretvalue(text) then return end
    if text == "" then return 0 end
    if text:match("^%d+$") then return tonumber(text) end
end

local function saveItem()
    if not active() then return end
    local edit, id = window.edit, inputID()
    local text = edit.limit:GetText()
    if issecretvalue(text) then return end
    local gold = tonumber(text)
    local exists = id and (state.items[id] ~= nil or C_Item.DoesItemExistByID(id))
    if not issecretvalue(exists) and exists and (text == "" or (gold and text:match("^%d*%.?%d?%d?%d?%d?$"))) then
        local limit = gold and math.floor(gold * 10000 + 0.5)
        if list.SetItem(id, quantity(edit.once), quantity(edit.keep), quantity(edit.pending), limit) then return end
    end
    window.hint:SetText(L.SHOP_INVALID)
end

local function clearOnce()
    if not active() then return end
    local item = state.items[selected]
    if item then list.SetItem(item.id, 0, item.keep, item.pending, item.limit) end
end

local function savePlan(source)
    if not active() or not plan then return end
    local buy = plan.buy
    if source == window.recipe.switch then buy = not buy end
    if not list.UpdatePlan(plan, quantity(window.recipe.crafts), buy) then window.hint:SetText(L.SHOP_BAD_CRAFTS) end
end

local function receiveItem()
    if not active() or plans then return end
    local kind, id = GetCursorInfo()
    if not canaccessallvalues(kind, id) or kind ~= "item" or type(id) ~= "number" or id <= 0 then return end
    selectItem(id)
    ClearCursor()
end

local function field(parent, title, x, width, length, save)
    label(parent, title, x, 2, width)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", x, -18)
    box:SetSize(width, 23)
    box:SetMaxLetters(length)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus(); save() end)
    return box
end

local function editor(describe)
    local edit = CreateFrame("Frame", nil, window)
    edit:SetSize(772, 130)
    edit:SetPoint("TOPLEFT", 0, -312)
    edit.prev = button(edit, "<", 6, 90, 31, function() detail = detail - 1; describe() end)
    edit.next = button(edit, ">", 734, 90, 31, function() detail = detail + 1; describe() end)
    return edit
end

local function buildItems()
    local edit = editor(describeItem)
    edit.input = field(edit, L.SHOP_INPUT, 11, 185, 512, saveItem)
    edit.once = field(edit, L.SHOP_ONCE, 216, 71, 10, saveItem)
    edit.keep = field(edit, L.SHOP_KEEP, 306, 69, 10, saveItem)
    edit.pending = field(edit, L.SHOP_PENDING, 395, 67, 10, saveItem)
    edit.limit = field(edit, L.SHOP_LIMIT, 482, 106, 13, saveItem)
    edit.save = button(edit, L.SHOP_SAVE, 600, 18, 60, saveItem)
    edit.clear = button(edit, L.SHOP_CLEAR, 662, 18, 109, clearOnce)
    edit.name = label(edit, "", 8, 48, 373, "GameFontHighlight")
    edit.reference = label(edit, "", 384, 48, 380, nil, "RIGHT")
    edit.source = label(edit, "", 8, 69, 756, "GameFontHighlightSmall")
    edit.coverage = label(edit, "", 319, 69, 445, "GameFontHighlightSmall", "RIGHT")
    edit.tiers = {}
    for i = 1, TIER_COUNT do
        edit.tiers[i] = label(edit, "", 41 + (i - 1) * 230, 94, 227, "GameFontHighlightSmall", "CENTER")
    end
    edit.input:HookScript("OnTextChanged", function()
        if not active() then return end
        local id = inputID()
        if id ~= selected then fillItem(id) end
    end)
    edit.input:SetScript("OnReceiveDrag", receiveItem)
    edit.input:HookScript("OnMouseDown", receiveItem)
    return edit
end

local function buildPlans()
    local edit = editor(describePlan)
    edit.name = label(edit, "", 8, 6, 354, "GameFontHighlight")
    edit.batch = label(edit, "", 8, 27, 354, "GameFontHighlightSmall")
    edit.crafts = field(edit, L.SHOP_CRAFTS, 375, 74, 10, savePlan)
    edit.save = button(edit, L.SHOP_SAVE, 462, 18, 67, savePlan)
    edit.switch = button(edit, "", 533, 18, 122, savePlan)
    edit.remove = button(edit, L.SHOP_REMOVE_PLAN, 659, 18, 107, function()
        if active() and plan then list.RemovePlan(plan) end
    end)
    label(edit, L.SHOP_COMPARE, 8, 60, 754)
    edit.material = label(edit, "", 50, 94, 570, "GameFontHighlight")
    edit.inspect = button(edit, L.SHOP_DETAILS, 631, 90, 94, function()
        if not active() or not plan then return end
        mode(false, (plan.materials[detail] or plan).id)
    end)
    return edit
end

local function cells(parent, font)
    local lines = {}
    for i = 1, 7 do lines[i] = label(parent, "", 0, 0, 1, font, i == 1 and "LEFT" or "RIGHT") end
    return lines
end

local function buildRow(i)
    local row = CreateFrame("Button", nil, window)
    row:SetPoint("TOPLEFT", 0, -48 - (i - 1) * 28)
    row:SetSize(772, 28)
    if i % 2 == 1 then
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.7, 0.55, 0.25, 0.10)
    end
    row.mark = row:CreateTexture(nil, "BACKGROUND")
    row.mark:SetAllPoints()
    row.mark:SetColorTexture(0.7, 0.55, 0.25, 0.23)
    row.accent = row:CreateTexture(nil, "OVERLAY")
    row.accent:SetSize(2, 22)
    row.accent:SetPoint("TOPLEFT", 0, -3)
    row.accent:SetColorTexture(1, 0.82, 0, 1)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 4, 0)
    row.cells = cells(row, "GameFontHighlightSmall")
    row.edit = button(row, L.SHOP_DETAILS, 628, 3, 66, inspect)
    row.remove = button(row, L.SHOP_REMOVE, 697, 3, 69, removeRow)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:SetScript("OnEnter", showTip)
    row:SetScript("OnLeave", hideTip)
    row:SetScript("OnHide", hideTip)
    row:SetScript("OnClick", search)
    return row
end

local function onEvent(_, event, id, success)
    if not enabled() then finder.Hide(); return end
    if event == "ITEM_DATA_LOAD_RESULT" then
        if issecretvalue(id) or not waiting[id] then return end
        if not issecretvalue(success) and success and (requesting or not readName(id)) then return end
        finishName(id)
        if requesting then return end
        finder.Refresh(scanning)
    elseif not pendingBags then
        -- Several containers can change in one frame. Price and name
        -- updates in between must leave this final inventory read queued.
        stopBags()
        pendingBags = C_Timer.NewTimer(0, function()
            pendingBags = nil
            finder.Refresh(scanning, nil, true)
        end)
    end
end

local function build(parent)
    window = CreateFrame("Frame", "LitePlusShoppingFinder", parent)
    window:Hide()
    window:SetAllPoints()
    window.items = button(window, L.SHOP_ITEMS, 3, 0, 87, function() mode(false) end)
    window.plans = button(window, "", 93, 0, 147, function() mode(true) end)
    window.add = button(window, L.SHOP_ADD, 252, 0, 103, function()
        selectItem(nil)
        window.edit.input:SetFocus()
    end)
    window.missing = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    window.missing:SetSize(24, 24)
    window.missing:SetPoint("TOPLEFT", 366, 0)
    window.missing:SetHitRectInsets(0, -114, 0, 0)
    label(window.missing, L.SHOP_MISSING_ONLY, 25, 6, 114, "GameFontHighlightSmall")
    window.missing:SetScript("OnClick", function() page = 1; finder.Refresh(scanning) end)
    window.total = label(window, "", 509, 5, 254, "GameFontHighlight", "RIGHT")
    window.headers = cells(window)
    window.rows = {}
    for i = 1, PAGE_SIZE do window.rows[i] = buildRow(i) end
    window.empty = label(window, "", 6, 145, 760, "GameFontHighlight", "CENTER")
    label(window, L.SHOP_SEARCH, 8, 284, 440, "GameFontHighlightSmall")
    window.prev = button(window, L.FINDER_PREV, 452, 278, 90, function() display(page - 1) end)
    window.page = label(window, "", 545, 284, 128, nil, "CENTER")
    window.next = button(window, L.FINDER_NEXT, 676, 278, 90, function() display(page + 1) end)
    window.edit, window.recipe = buildItems(), buildPlans()
    window.editHint = label(window, "", 8, 429, 756)
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta) display(page - delta) end)
    window:SetScript("OnEvent", onEvent)
    window:SetScript("OnShow", function(self)
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("BAG_CONTAINER_UPDATE")
    end)
    window:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        stopBags()
        stopNames()
        for _, row in ipairs(self.rows) do hideTip(row); row.entry = nil end
        rows, counts = nil, nil
        wipe(results)
        wipe(waiting)
        wipe(requested)
    end)
    helper.CreateRefreshBar(window, false, refreshTargets)
    mode(false)
end

function finder.Show(parent)
    if not enabled() then return end
    if not window then build(parent) end
    window:Show()
end

function finder.Hide()
    if window then window:Hide() end
end
