local _, ns = ...
local L, prices, helper = ns.L, ns.AuctionPrices, ns.AuctionHelper
local label, button = helper.Label, helper.Button
local finder = {}
ns.VendorFinder = finder

local PAGE_SIZE = 11
local window, page, scanning, ascending, resetting
local results = {}
-- Preserve the page and open tier across tabs without retaining a discarded scan.
local selection = setmetatable({}, { __mode = "v" })

local function unitPrice(tier)
    -- A whole stack can cost less than one copper per item. Keep the exact ratio.
    if tier.price % 1 ~= 0 then return GetMoneyString(tier.cost, true) .. " / " .. tier.count end
    return GetMoneyString(tier.price, true)
end

local function buyout(offer, tier)
    if tier then return unitPrice(tier) end
    local tiers = offer.tiers
    if #tiers == 1 then return unitPrice(tiers[1]) end
    return unitPrice(tiers[1]) .. " – " .. unitPrice(tiers[#tiers])
end

local function hideTip(row)
    if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function showTip(row)
    local offer, tier = row.offer, row.tier
    if not offer or GameTooltip:IsForbidden() then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")

    local function addDetails(tooltip)
        if not tooltip:IsOwned(row) or row.offer ~= offer or row.tier ~= tier then return end
        local entry = tier or offer
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(L.VENDOR_BUY, buyout(offer, tier), 1, 0.82, 0, 1, 1, 1)
        tooltip:AddDoubleLine(L.VENDOR_COUNT, tostring(entry.count), 1, 0.82, 0, 1, 1, 1)
        tooltip:AddDoubleLine(L.VENDOR_COST, GetMoneyString(entry.cost, true), 1, 0.82, 0, 1, 1, 1)
        tooltip:AddDoubleLine(L.VENDOR_PROFIT, GetMoneyString(entry.profit, true), 1, 0.82, 0, 0.25, 1, 0.25)
        tooltip:AddDoubleLine(L.VENDOR_RATE, ("%.2f%%"):format(entry.profit * 100 / entry.cost), 1, 0.82, 0, 1, 1, 1)
        tooltip:AddLine(L.VENDOR_CAUTION, 1, 0.65, 0.2, true)
        tooltip:Show()
    end

    if offer.link then
        local info = CreateBaseTooltipInfo("GetHyperlink", offer.link)
        info.rebuildPostCall = addDetails
        if GameTooltip:ProcessInfo(info) then addDetails(GameTooltip) end
    else
        GameTooltip:SetText(offer.name)
        GameTooltip:AddDoubleLine(L.VENDOR_SELL, GetMoneyString(offer.vendor, true), 1, 0.82, 0, 1, 1, 1)
        addDetails(GameTooltip)
    end
end

local function showRow(row, offer, tierIndex, first)
    local tier = tierIndex and offer.tiers[tierIndex]
    local entry = tier or offer
    row.offer, row.tier = offer, tier
    row.toggle:SetShown(#offer.tiers > 1 and (not tier or first))
    row.toggle.icon:SetAtlas(offer == selection.expanded and "campaign_headericon_open" or "campaign_headericon_closed")
    row.icon:SetShown(not tier)
    if tier then
        row.name:SetText(L.VENDOR_TIER:format(tierIndex) .. (first and "  " .. offer.name or ""))
        row.name:SetTextColor(0.85, 0.78, 0.63)
    else
        local color = ITEM_QUALITY_COLORS[offer.quality] or WHITE_FONT_COLOR
        row.name:SetText(offer.name)
        row.name:SetTextColor(color.r, color.g, color.b)
        row.icon:SetTexture(offer.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    end
    row.vendor:SetText(tier and not first and "" or GetMoneyString(offer.vendor, true))
    row.buy:SetText(buyout(offer, tier))
    if not tier and #offer.tiers > 1 and row.buy:IsTruncated() then
        row.buy:SetText(unitPrice(offer.tiers[1]) .. " …")
    end
    row.count:SetText(entry.count)
    row.cost:SetText(GetMoneyString(entry.cost, true))
    row.profit:SetText("+" .. GetMoneyString(entry.profit, true))
    row:Show()
    if row:IsMouseOver() then showTip(row) end
end

local function displayPage(number)
    local pages = math.max(1, math.ceil(#results / PAGE_SIZE))
    page = math.max(1, math.min(pages, number))
    window.prev:SetEnabled(page > 1)
    window.next:SetEnabled(page < pages)
    window.page:SetText(L.VENDOR_PAGE:format(page, pages))
    for i, row in ipairs(window.rows) do
        hideTip(row)
        local entry = results[(page - 1) * PAGE_SIZE + i]
        if not entry then
            row.offer, row.tier = nil, nil
            row:Hide()
        elseif type(entry) == "number" then
            showRow(row, selection.expanded, entry, i == 1)
        else
            showRow(row, entry)
        end
    end
end

local function input(box)
    local text = box:GetText()
    if text == "" then return 0 end
    local value = tonumber(text)
    if value and value >= 0 and value < math.huge then return value end
end

local function filter(keepPage, toggled, statusOnly)
    if resetting or not window:IsShown() then return end
    local snapshot, expanded = selection.snapshot, selection.expanded
    local min, rate = input(window.minimum), input(window.rate)
    local affordable = window.affordable:GetChecked()
    local money = affordable and GetMoney()
    local empty, status = L.VENDOR_EMPTY, ""
    local rows
    if not snapshot then
        empty = scanning and L.FINDER_SCANNING or L.FINDER_FIRST
    elseif not min or not rate then
        empty = L.VENDOR_INVALID
    elseif affordable and (issecretvalue(money) or type(money) ~= "number" or money < 0) then
        empty = L.FINDER_MONEY_UNKNOWN
    else
        rows = snapshot.rows
        if snapshot.partial then status = "|cffffa040" .. L.VENDOR_PARTIAL .. "|r  " end
        if (snapshot.pending or 0) > 0 then
            empty = L.VENDOR_PENDING:format(snapshot.pending)
            status = status .. empty .. "  "
        end
        if scanning then status = status .. L.FINDER_SCANNING end
    end
    window.hint:SetText(status ~= "" and status or L.VENDOR_SEARCH .. "  |cffffa040" .. L.VENDOR_CAUTION .. "|r")
    window.empty:SetText(empty)
    if statusOnly then return end

    wipe(results)
    local count, types, cost, profit = 0, 0, 0, 0
    local target = keepPage and page or 1
    if rows then
        for i = 1, #rows do
            local offer = rows[ascending and #rows - i + 1 or i]
            if offer.profit / 100 >= min and offer.profit * 100 / offer.cost >= rate
                and (not affordable or offer.cost <= money) then
                types, count = types + 1, count + offer.count
                cost, profit = cost + offer.cost, profit + offer.profit
                results[#results + 1] = offer
                if offer == toggled then
                    -- Expanding the last line should reveal its first tier immediately.
                    target = math.ceil((#results + (expanded and 1 or 0)) / PAGE_SIZE)
                end
                if offer == expanded then
                    -- Only tier indices are inserted. Never count the same stock twice.
                    for j = 1, #offer.tiers do results[#results + 1] = j end
                end
            end
        end
    end
    window.empty:SetShown(types == 0)
    window.total:SetText(types > 0 and L.VENDOR_TOTAL:format(types, count) or "")
    window.cost:SetText(types > 0 and L.VENDOR_COST .. "  " .. GetMoneyString(cost, true) or "")
    window.profit:SetText(types > 0 and L.VENDOR_PROFIT .. "  |cff40ff40+" .. GetMoneyString(profit, true) .. "|r" or "")
    displayPage(target)
end

local function toggle(self)
    local offer = self:GetParent().offer
    if not offer then return end
    if selection.expanded == offer then selection.expanded = nil else selection.expanded = offer end
    filter(true, offer)
end

local function search(row)
    if row.offer then helper.Search(row.offer.name, window.hint) end
end

local function edit(title, x)
    label(window, title, x, 1, 155)
    local box = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", x, -17)
    box:SetSize(143, 23)
    box:SetMaxLetters(10)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:HookScript("OnTextChanged", function() filter() end)
    return box
end

local function reset()
    resetting = true
    window.minimum:SetText("")
    window.rate:SetText("")
    window.affordable:SetChecked(false)
    resetting = nil
    filter()
end

local function buildRow(i)
    local row = CreateFrame("Button", nil, window)
    row:SetSize(772, 30)
    row:SetPoint("TOPLEFT", 0, -66 - (i - 1) * 30)
    if i % 2 == 1 then
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.7, 0.55, 0.25, 0.10)
    end
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.toggle = CreateFrame("Button", nil, row)
    row.toggle:SetSize(20, 20)
    row.toggle:SetPoint("LEFT", 2, 0)
    row.toggle.icon = row.toggle:CreateTexture(nil, "ARTWORK")
    row.toggle.icon:SetAllPoints()
    row.toggle:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    row.toggle:SetScript("OnClick", toggle)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("LEFT", 24, 0)
    row.name = label(row, "", 53, 8, 149, "GameFontHighlight")
    row.vendor = label(row, "", 208, 9, 98, "GameFontHighlightSmall", "RIGHT")
    row.buy = label(row, "", 311, 9, 151, "GameFontHighlightSmall", "RIGHT")
    row.count = label(row, "", 467, 8, 65, "GameFontHighlight", "RIGHT")
    row.cost = label(row, "", 537, 9, 109, "GameFontHighlightSmall", "RIGHT")
    row.profit = label(row, "", 651, 9, 115, "GameFontHighlightSmall", "RIGHT")
    row.profit:SetTextColor(0.25, 1, 0.25)
    row:SetScript("OnEnter", showTip)
    row:SetScript("OnLeave", hideTip)
    row:SetScript("OnHide", hideTip)
    row:SetScript("OnClick", search)
    return row
end

local function build(parent)
    window = CreateFrame("Frame", "LitePlusVendorFinder", parent)
    window:Hide()
    window:SetAllPoints()
    window.minimum = edit(L.VENDOR_MIN_PROFIT, 8)
    window.rate = edit(L.VENDOR_MIN_RATE, 179)
    window.affordable = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    window.affordable:SetPoint("TOPLEFT", 357, -16)
    window.affordable:SetSize(24, 24)
    window.affordable:SetHitRectInsets(0, -140, 0, 0)
    label(window.affordable, L.FINDER_AFFORDABLE, 25, 6, 140, "GameFontHighlightSmall")
    window.affordable:SetScript("OnClick", function() filter() end)
    window.reset = button(window, L.FINDER_RESET, 644, 18, 126, reset)
    label(window, L.VENDOR_NAME, 53, 49, 149)
    label(window, L.VENDOR_SELL, 208, 49, 98, nil, "RIGHT")
    label(window, L.VENDOR_BUY, 311, 49, 151, nil, "RIGHT")
    label(window, L.VENDOR_COUNT, 467, 49, 65, nil, "RIGHT")
    label(window, L.VENDOR_COST, 537, 49, 109, nil, "RIGHT")
    local sort = CreateFrame("Button", nil, window)
    window.sort = sort
    sort:SetPoint("TOPLEFT", 651, -46)
    sort:SetSize(115, 20)
    sort:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    label(sort, L.VENDOR_PROFIT, 0, 3, 98, nil, "RIGHT")
    local arrow = sort:CreateTexture(nil, "ARTWORK")
    arrow:SetAtlas("auctionhouse-ui-sortarrow", true)
    arrow:SetPoint("RIGHT")
    sort:SetScript("OnClick", function()
        ascending = not ascending
        arrow:SetTexCoord(0, 1, ascending and 1 or 0, ascending and 0 or 1)
        filter()
    end)
    window.rows = {}
    for i = 1, PAGE_SIZE do window.rows[i] = buildRow(i) end
    window.empty = label(window, "", 16, 240, 740, "GameFontHighlight", "CENTER")
    window.total = label(window, "", 8, 401, 250)
    window.cost = label(window, "", 264, 401, 240, "GameFontHighlightSmall", "CENTER")
    window.profit = label(window, "", 510, 401, 256, "GameFontHighlightSmall", "RIGHT")
    window.prev = button(window, L.FINDER_PREV, 224, 420, 78, function() displayPage(page - 1) end)
    window.page = label(window, "", 307, 425, 158, "GameFontNormal", "CENTER")
    window.next = button(window, L.FINDER_NEXT, 470, 420, 78, function() displayPage(page + 1) end)
    window.hint = label(window, "", 164, 452, 604, "GameFontHighlightSmall", "RIGHT")
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta) displayPage(page + (delta > 0 and -1 or 1)) end)
    window:SetScript("OnShow", function(self)
        self:RegisterEvent("PLAYER_MONEY")
        finder.Refresh(scanning)
    end)
    window:SetScript("OnEvent", function(self)
        if self.affordable:GetChecked() then filter(true) end
    end)
    window:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        for _, row in ipairs(self.rows) do row.offer, row.tier = nil, nil end
        wipe(results)
    end)
end

function finder.Show(parent)
    if InCombatLockdown() then return end
    if not window then build(parent) end
    window:Show()
end

function finder.Hide()
    if window then window:Hide() end
end

function finder.Refresh(isScanning, statusOnly)
    scanning = isScanning
    if not window or not window:IsShown() then return end
    local current = prices.GetVendorSnapshot()
    local same = current and selection.snapshot == current
    if not same then selection.expanded = nil end
    selection.snapshot = current
    filter(same, nil, same and statusOnly)
end
