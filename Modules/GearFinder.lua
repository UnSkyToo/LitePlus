local _, ns = ...
local L, prices, gear = ns.L, ns.AuctionPrices, ns.AuctionGear
local finder = {}
ns.GearFinder = finder

local PAGE_SIZE = 10
local window, launcher, snapshot, rows, results, page, level, changeTimer
local opened, scanning, resetting, pending, inputPending
local filters = { mode = "picks", spec = 1 }
local modes = { "picks", "upgrades", "usable", "future", "all" }

local function enabled()
    return prices.IsEnabled() and prices.GetGearFinder()
end

local function hideTip(owner)
    if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

local function showTip(button)
    local row = button.offer
    if not row or GameTooltip:IsForbidden() then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if row.link then
        GameTooltip:SetHyperlink(row.link)
    else
        GameTooltip:SetText(row.name)
        GameTooltip:AddLine(L.FINDER_NO_LINK, 1, 0.82, 0, true)
    end
    if row.alternative then
        GameTooltip:AddLine(L.FINDER_BAG_HINT:format(row.alternative), 1, 0.82, 0, true)
    end
    if row.best or row.value then GameTooltip:AddLine(L.FINDER_PICKS_HINT, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end

local function search(button)
    local row, frame = button.offer, AuctionHouseFrame
    if not row or not enabled() or InCombatLockdown() then return end
    if not opened or not frame or not frame:IsShown() then window.hint:SetText(L.FINDER_AWAY); return end
    if scanning or not C_AuctionHouse.IsThrottledMessageSystemReady() or not AuctionHouseFrameDisplayMode
        or not frame.GetCategoriesList or not frame.SetDisplayMode or not frame.SetSearchText
        or not frame.SearchBar or not frame.SearchBar.StartSearch then
        window.hint:SetText(L.FINDER_BUSY)
        return
    end
    -- Use the same category reset as the native favorites search. Preserve
    -- the player's saved search filters and leave the purchase to Blizzard.
    local categories = frame:GetCategoriesList()
    if not categories or not categories.SetSelectedCategory then window.hint:SetText(L.FINDER_BUSY); return end
    categories:SetSelectedCategory(nil)
    frame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
    if not frame:SetSearchText(row.name) then window.hint:SetText(L.FINDER_BUSY); return end
    frame.SearchBar:StartSearch()
    window:Hide()
end

local function gainText(row)
    local gain = row.gain
    if not gain then
        if row.level and row.level > level then return L.FINDER_LATER end
        return row.usable == false and L.FINDER_UNUSABLE or L.FINDER_UNRATED
    end
    if gain == 0 then return "0" end
    local percent = row.percent
    local value = ("%+.1f"):format(gain):gsub("%.0$", "")
    if math.abs(gain) < 0.05 then value = gain > 0 and "+<0.1" or "-<0.1" end
    if percent then value = value .. (" (%+.1f%%)"):format(percent):gsub("%.0%%", "%%") end
    return (gain > 0 and "|cff40ff40" or "|cffff6060") .. value .. "|r"
end

local function displayPage(number)
    local pages = math.max(1, math.ceil(#results / PAGE_SIZE))
    page = math.max(1, math.min(pages, number))
    window.prev:SetEnabled(page > 1)
    window.next:SetEnabled(page < pages)
    window.page:SetText(L.FINDER_PAGE:format(page, pages, #results))
    for i, button in ipairs(window.rows) do
        hideTip(button)
        local row = results[(page - 1) * PAGE_SIZE + i]
        button.offer = row
        button:SetShown(row ~= nil)
        if row then
            local color = ITEM_QUALITY_COLORS[row.quality] or WHITE_FONT_COLOR
            button.icon:SetTexture(row.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            button.slot:SetText(L.FINDER_SLOTS[row.slot])
            button.name:SetText(row.name)
            button.name:SetTextColor(color.r, color.g, color.b)
            button.level:SetText(row.level or "—")
            button.price:SetText(GetMoneyString(math.floor(row.price), true))
            button.gain:SetText(gainText(row))
            local pick = row.best and (row.value and L.FINDER_BOTH or L.FINDER_BEST) or (row.value and L.FINDER_VALUE)
            if row.alternative and row.gain <= 0 then pick = L.FINDER_OWNED end
            button.pick:SetText(pick or "")
            if button:IsMouseOver() then showTip(button) end
        end
    end
end

local function input(box, limit)
    local text = box:GetText()
    if text == "" then return end
    local value = tonumber(text)
    if not value or value < 0 or value > limit then return false end
    return value
end

local function filter(keepPage)
    if not rows or resetting then return end
    if changeTimer then changeTimer:Cancel(); changeTimer = nil end
    if inputPending then keepPage, inputPending = false, nil end
    local name = window.name:GetText()
    filters.name = name ~= "" and name:lower() or nil
    local low, high = input(window.minLevel, 60), input(window.maxLevel, 60)
    local gold, minimum = input(window.gold, 99999999), input(window.minimum, 999999)
    local future = filters.mode == "future"
    window.gainLabel:SetShown(not future)
    window.minGain:SetShown(not future)
    local minGain
    if not future then minGain = input(window.minGain, 99999) end
    local invalid = low == false or high == false or gold == false or minimum == false
        or minGain == false or (low and high and low > high) or (minimum and minimum <= 0)
    local affordable = window.affordable:GetChecked()
    local money = affordable and GetMoney()
    local noMoney = affordable and (issecretvalue(money) or type(money) ~= "number" or money < 0)
    local upgrades = 0
    if invalid or noMoney then
        results = {}
    else
        filters.minLevel, filters.maxLevel, filters.minimum = low, high, minimum
        filters.price = gold and math.floor(gold * 10000 + 0.5)
        if affordable then filters.price = math.min(money, filters.price or money) end
        filters.minGain = minGain
        if filters.stat and (future or filters.mode == "all" and (minGain or 0) == 0) and gear.LoadBrowseStats() then
            pending = true
        end
        results, upgrades = gear.Filter(rows, filters)
    end
    local stamp = date("%m-%d %H:%M", snapshot.time)
    local status = future and L.FINDER_FUTURE_STATUS:format(stamp)
        or L.FINDER_SNAPSHOT:format(stamp, #rows, upgrades)
    if snapshot.partial then status = status .. "  |cffffa040" .. L.FINDER_PARTIAL .. "|r" end
    if pending then status = status .. "  " .. L.FINDER_PENDING end
    if scanning then status = status .. "  " .. L.FINDER_SCANNING end
    window.status:SetText(status)
    window.empty:SetText(invalid and L.FINDER_INVALID or noMoney and L.FINDER_MONEY_UNKNOWN
        or pending and L.FINDER_PENDING or L.FINDER_EMPTY)
    window.empty:SetShown(#results == 0)
    displayPage(keepPage and page or 1)
end

local function scheduleFilter(keepPage)
    if resetting or not rows or not window:IsShown() then return end
    -- A pending edit already includes the latest rows. Keep its shorter delay.
    if keepPage and inputPending then return end
    if changeTimer then changeTimer:Cancel() end
    inputPending = not keepPage
    changeTimer = C_Timer.NewTimer(keepPage and 0.4 or 0.15, function()
        changeTimer = nil
        filter(keepPage)
    end)
end

local function stop()
    gear.Cancel()
    if changeTimer then changeTimer:Cancel(); changeTimer = nil end
    inputPending = nil
end

local function rebuild()
    stop()
    rows, results = nil, {}
    displayPage(1)
    snapshot = prices.GetGearSnapshot()
    window.status:SetText("")
    window.empty:Show()
    if not snapshot then
        window.empty:SetText(scanning and L.FINDER_SCANNING or L.FINDER_FIRST)
        return
    end
    local class = select(2, UnitClass("player"))
    level = UnitLevel("player")
    if issecretvalue(class) or not ns.GearWeights[class] or issecretvalue(level)
        or type(level) ~= "number" or level < 1 or level > 60 then
        window.empty:SetText(L.FINDER_UNRATED)
        return
    end
    local function progress(done, total)
        window.empty:SetText(L.FINDER_LOADING:format(done, total))
    end
    progress(0, #snapshot.rows)
    gear.Evaluate(snapshot, class, level, progress, function(items, waiting)
        local updating = rows ~= nil
        rows, pending = items, waiting
        if not updating then wipe(window.kinds) end
        local changed = not updating
        for kind in pairs(items.kinds) do
            if not window.kinds[kind] then
                window.kinds[kind] = kind
                window.kinds[#window.kinds + 1] = kind
                changed = true
            end
        end
        if changed then
            if not window.kinds[filters.kind] then filters.kind = nil end
            table.sort(window.kinds)
            window.kind:GenerateMenu()
        end
        -- Show the first and final results immediately. Merge intermediate
        -- item loads so a burst only needs one pass through the full list.
        if updating and waiting then scheduleFilter(true) else filter(updating) end
    end)
end

local function label(parent, text, x, y, width, font, align)
    local line = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetWidth(width)
    line:SetJustifyH(align or "LEFT")
    line:SetWordWrap(false)
    line:SetText(text)
    return line
end

local function button(parent, text, x, y, width, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT", x, -y)
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", click)
    return b
end

local function edit(x, y, width, length, searchBox)
    local box = CreateFrame("EditBox", nil, window, searchBox and "SearchBoxTemplate" or "InputBoxTemplate")
    box:SetPoint("TOPLEFT", x, -y)
    box:SetSize(width, 23)
    box:SetAutoFocus(false)
    box:SetMaxLetters(length)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus(); filter() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:HookScript("OnTextChanged", function() scheduleFilter(false) end)
    return box
end

local function dropdown(field, title, x, y, width, values, labels, any)
    label(window, title, x + 5, y, width)
    local menu = CreateFrame("DropdownButton", nil, window, "WowStyle1DropdownTemplate")
    menu:SetPoint("TOPLEFT", x, -y - 15)
    menu:SetWidth(width)
    menu:SetupMenu(function(_, root)
        local function option(value, text)
            root:CreateRadio(text, function() return filters[field] == value end, function()
                filters[field] = value
                filter()
            end)
        end
        if any then option(nil, L.FINDER_ANY) end
        for _, value in ipairs(values) do option(value, labels[value]) end
        if #values > 16 and root.SetScrollMode then root:SetScrollMode(400) end
    end)
    window.menus[#window.menus + 1] = menu
    return menu
end

local function reset()
    resetting = true
    filters = { mode = filters.mode, spec = filters.spec }
    for _, box in ipairs({window.name, window.minLevel, window.maxLevel, window.gold, window.minimum, window.minGain}) do
        box:SetText("")
    end
    window.affordable:SetChecked(false)
    for _, menu in ipairs(window.menus) do menu:GenerateMenu() end
    resetting = false
    filter()
end

local function build(profiles)
    window = CreateFrame("Frame", "LitePlusGearFinder", UIParent, "ButtonFrameTemplate")
    window:Hide()
    ButtonFrameTemplate_HidePortrait(window)
    ButtonFrameTemplate_HideButtonBar(window)
    window.Inset:Hide()
    window:SetTitle(L.FINDER_TITLE)
    window:SetSize(760, 600)
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:SetPoint("CENTER")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    window:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    table.insert(UISpecialFrames, "LitePlusGearFinder")

    window.menus = {}
    local specs, quality = {}, {}
    for i, profile in ipairs(profiles) do specs[i] = L.GEAR_SPECS[profile.name] end
    filters.spec = gear.PreferredSpec(specs) or 1
    for q = 1, 5 do quality[q] = _G["ITEM_QUALITY" .. q .. "_DESC"] end
    dropdown("mode", L.FINDER_VIEW, 14, 31, 151, modes, L.FINDER_MODES)
    dropdown("spec", L.FINDER_SPEC, 170, 31, 132, {1, 2, 3}, specs)
    dropdown("slot", L.FINDER_SLOT, 307, 31, 119, gear.slots, L.FINDER_SLOTS, true)
    dropdown("quality", L.FINDER_QUALITY, 431, 31, 111, {1, 2, 3, 4, 5}, quality, true)
    label(window, L.FINDER_NAME, 555, 31, 180)
    window.name = edit(556, 47, 182, 80, true)
    label(window, L.FINDER_RANGE, 21, 81, 140)
    window.minLevel = edit(23, 98, 49, 2)
    label(window, "–", 80, 103, 14)
    window.maxLevel = edit(100, 98, 49, 2)
    label(window, L.FINDER_CAP, 179, 81, 135)
    window.gold = edit(180, 98, 115, 13)
    dropdown("stat", L.FINDER_STAT, 307, 81, 195, gear.stats, L.FINDER_STATS, true)
    label(window, L.FINDER_MIN, 519, 81, 95)
    window.minimum = edit(520, 98, 77, 6)
    window.kinds = {}
    window.kind = dropdown("kind", L.FINDER_KIND, 14, 131, 288, window.kinds, window.kinds, true)
    window.gainLabel = label(window, L.FINDER_MIN_GAIN, 312, 131, 119)
    window.minGain = edit(313, 148, 110, 6)
    window.affordable = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    window.affordable:SetPoint("TOPLEFT", 440, -146)
    window.affordable:SetSize(24, 24)
    window.affordable:SetHitRectInsets(0, -140, 0, 0)
    label(window.affordable, L.FINDER_AFFORDABLE, 25, 6, 140, "GameFontHighlightSmall")
    window.affordable:SetScript("OnClick", function() filter() end)
    button(window, L.FINDER_RESET, 620, 148, 121, reset)
    window.status = label(window, "", 20, 184, 720, "GameFontHighlight")
    label(window, L.FINDER_SLOT, 21, 210, 85)
    label(window, L.FINDER_NAME, 138, 210, 200)
    label(window, L.FINDER_LEVEL, 346, 210, 52, nil, "RIGHT")
    label(window, L.FINDER_PRICE, 403, 210, 127, nil, "RIGHT")
    label(window, L.FINDER_GAIN, 532, 210, 122, nil, "RIGHT")
    label(window, L.FINDER_BADGE, 660, 210, 84, nil, "CENTER")
    window.rows = {}
    for i = 1, PAGE_SIZE do
        local row = CreateFrame("Button", nil, window)
        window.rows[i] = row
        row:SetSize(730, 30)
        row:SetPoint("TOPLEFT", 15, -227 - (i - 1) * 30)
        if i % 2 == 1 then
            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(0.7, 0.55, 0.25, 0.10)
        end
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(24, 24)
        row.icon:SetPoint("LEFT", 92, 0)
        row.slot = label(row, "", 6, 9, 84, "GameFontHighlightSmall")
        row.name = label(row, "", 123, 8, 208, "GameFontHighlight")
        row.level = label(row, "", 336, 9, 47, "GameFontHighlightSmall", "RIGHT")
        row.price = label(row, "", 388, 9, 127, "GameFontHighlightSmall", "RIGHT")
        row.gain = label(row, "", 517, 9, 122, "GameFontHighlightSmall", "RIGHT")
        row.pick = label(row, "", 645, 9, 84, "GameFontNormalSmall", "CENTER")
        row:SetScript("OnEnter", showTip)
        row:SetScript("OnLeave", hideTip)
        row:SetScript("OnHide", hideTip)
        row:SetScript("OnClick", search)
    end
    window.empty = label(window, "", 30, 360, 700, "GameFontHighlight", "CENTER")
    window.prev = button(window, L.FINDER_PREV, 218, 533, 78, function() displayPage(page - 1) end)
    window.page = label(window, "", 301, 538, 158, "GameFontNormal", "CENTER")
    window.next = button(window, L.FINDER_NEXT, 464, 533, 78, function() displayPage(page + 1) end)
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta) displayPage(page + (delta > 0 and -1 or 1)) end)
    window.hint = label(window, "", 20, 565, 720, "GameFontHighlightSmall", "CENTER")

    window:SetScript("OnShow", function(self)
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("PLAYER_MONEY")
        self:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        self:RegisterUnitEvent("UNIT_LEVEL", "player")
        self.hint:SetText(opened and L.FINDER_SEARCH or L.FINDER_AWAY)
        rebuild()
    end)
    window:SetScript("OnEvent", function(self, event, id, success)
        if event == "PLAYER_REGEN_DISABLED" then self:Hide()
        elseif event == "BAG_UPDATE_DELAYED" then gear.BagsChanged()
        elseif event == "PLAYER_MONEY" then
            if self.affordable:GetChecked() then filter(true) end
        elseif event == "ITEM_DATA_LOAD_RESULT" then gear.ItemLoaded(id, success)
        else rebuild() end
    end)
    window:SetScript("OnHide", function(self)
        self:StopMovingOrSizing()
        self:UnregisterAllEvents()
        stop()
        for _, row in ipairs(self.rows) do row.offer = nil end
        snapshot, results, rows = nil, nil, nil
    end)
end

function finder.Toggle()
    if window and window:IsShown() then window:Hide(); return end
    if not enabled() then print("LitePlus: " .. L.FINDER_DISABLED); return end
    if InCombatLockdown() then return end
    if not window then
        local class = select(2, UnitClass("player"))
        if issecretvalue(class) or not ns.GearWeights[class] then return end
        build(ns.GearWeights[class])
    end
    window:Show()
end

function finder.Refresh(isOpen, isScanning)
    local closed = opened and not isOpen
    opened, scanning = isOpen, isScanning
    if not enabled() or not opened then
        if launcher then launcher:Hide() end
    elseif not InCombatLockdown() and AuctionHouseFrame and not launcher then
        launcher = CreateFrame("Button", "LitePlusGearFinderButton", AuctionHouseFrame.TitleContainer, "UIPanelButtonTemplate")
        launcher:SetSize(102, 20)
        launcher:SetPoint("LEFT", AuctionHouseFrame.TitleContainer, "LEFT", 60, 0)
        launcher:SetText(L.FINDER_TITLE)
        launcher:SetScript("OnClick", finder.Toggle)
    end
    if launcher and enabled() and opened then launcher:Show() end
    if not window or not window:IsShown() then return end
    if closed or not enabled() then window:Hide(); return end
    window.hint:SetText(opened and L.FINDER_SEARCH or L.FINDER_AWAY)
    if not snapshot or snapshot ~= prices.GetGearSnapshot() then rebuild()
    elseif rows then filter() end
end

SLASH_LITEPLUSGEAR1 = "/lpgear"
SlashCmdList.LITEPLUSGEAR = finder.Toggle
