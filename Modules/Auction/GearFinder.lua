local _, ns = ...
local L, prices, gear = ns.L, ns.AuctionPrices, ns.AuctionGear
local helper = ns.AuctionHelper
local label, button = helper.Label, helper.Button
local finder = {}
ns.GearFinder = finder

local ROWS, ADVANCED_ROWS, ROW_HEIGHT = 11, 8, 30
local window, standalone, snapshot, rows, results, page, level, changeTimer
local pageSize = ROWS
-- Going to Buy closes this view. Remember its page without retaining an old scan.
local pageByScan = setmetatable({}, { __mode = "k" })
local opened, scanning, resetting, pending, inputPending
local skillsChanged, refilter
local filters = { mode = "picks", spec = 1 }
local modes = { "picks", "cheapest", "upgrades", "usable", "future", "all" }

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
    if not row.link then
        GameTooltip:SetText(row.name)
        GameTooltip:AddLine(L.FINDER_NO_LINK, 1, 0.82, 0, true)
        GameTooltip:Show()
        return
    end

    -- Keep the hints below the item details when Shift or item data rebuilds the tooltip.
    local function addHints(tooltip)
        if not tooltip:IsOwned(button) or button.offer ~= row then return end
        if row.alternative then
            tooltip:AddLine(L.FINDER_BAG_HINT:format(row.alternative), 1, 0.82, 0, true)
        end
        if row.capacity then
            local size = row.capacity - row.gain
            local target = size == 0 and L.FINDER_BAG_EMPTY or L.FINDER_BAG_REPLACE:format(size)
            local cost = GetMoneyString(math.floor(row.price / row.gain + 0.5), true)
            tooltip:AddLine(target, 1, 0.82, 0, true)
            tooltip:AddLine(L.FINDER_BAG_COST:format(cost), 0.8, 0.8, 0.8, true)
        elseif row.best or row.value then
            tooltip:AddLine(L.FINDER_PICKS_HINT, 0.8, 0.8, 0.8, true)
        end
        tooltip:Show()
    end
    local info = CreateBaseTooltipInfo("GetHyperlink", row.link)
    info.rebuildPostCall = addHints
    if GameTooltip:ProcessInfo(info) then addHints(GameTooltip) end
end

local function search(button)
    local row = button.offer
    if not row or not enabled() or InCombatLockdown() then return end
    if not opened then window.hint:SetText(L.FINDER_AWAY); return end
    -- A localized random attribute can prevent Buy from matching the full name.
    local name = C_Item.GetItemNameByID(row.id)
    if issecretvalue(name) or type(name) ~= "string" or name == "" or name == RETRIEVING_ITEM_INFO then
        name = row.name
    end
    helper.Search(name, window.hint, row)
end

local function gainText(row)
    local gain = row.gain
    if row.capacity then return "|cff40ff40" .. L.FINDER_BAG_GAIN:format(gain) .. "|r" end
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
    local pages = math.max(1, math.ceil(#results / pageSize))
    page = math.max(1, math.min(pages, number))
    -- A stat filter can temporarily shrink the list while browse stats load.
    if rows and (not pending or number <= pages) then pageByScan[snapshot] = page end
    window.prev:SetEnabled(page > 1)
    window.next:SetEnabled(page < pages)
    window.page:SetText(L.FINDER_PAGE:format(page, pages, #results))
    for i, button in ipairs(window.rows) do
        hideTip(button)
        local row = i <= pageSize and results[(page - 1) * pageSize + i] or nil
        button.offer = row
        button:SetShown(row ~= nil)
        if row then
            local color = ITEM_QUALITY_COLORS[row.quality] or WHITE_FONT_COLOR
            button.icon:SetTexture(row.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            button.slot:SetText(L.FINDER_SLOTS[row.slot])
            button.name:SetText(row.capacity and L.FINDER_BAG_NAME:format(row.name, row.capacity) or row.name)
            button.name:SetTextColor(color.r, color.g, color.b)
            button.level:SetText(row.level or "—")
            button.price:SetText(GetMoneyString(math.floor(row.price), true))
            button.gain:SetText(gainText(row))
            local pick = filters.mode == "cheapest" and L.FINDER_MODES.cheapest
                or row.best and (row.value and L.FINDER_BOTH or L.FINDER_BEST) or (row.value and L.FINDER_VALUE)
            if row.alternative and row.gain <= 0 then pick = L.FINDER_OWNED end
            button.pick:SetText(pick or "")
            if button:IsMouseOver() then showTip(button) end
        end
    end
end

local function showFilterTip(more)
    if GameTooltip:IsForbidden() then return end
    if window.advanced:IsShown() or not more.problem and not more.needsStat and #more.labels == 0 then
        hideTip(more)
        return
    end
    GameTooltip:SetOwner(more, "ANCHOR_TOP")
    GameTooltip:SetText(more:GetText())
    if more.problem then
        GameTooltip:AddLine(more.problem, 1, 0.55, 0.25)
    elseif #more.labels > 0 then
        GameTooltip:AddLine(table.concat(more.labels, " · "), 1, 1, 1, true)
    end
    if more.needsStat then GameTooltip:AddLine(L.FINDER_NEEDS_STAT, 1, 0.82, 0, true) end
    GameTooltip:Show()
end

local function input(box, limit)
    local text = box:GetText()
    if text == "" then return end
    local value = tonumber(text)
    if not value or value < 0 or value > limit then return false end
    return value
end

local function readAdvanced()
    local low, high = input(window.minLevel, 60), input(window.maxLevel, 60)
    local gold, minimum = input(window.gold, 99999999), input(window.minimum, 999999)
    local future = filters.mode == "future"
    window.gainLabel:SetShown(not future)
    window.minGain:SetShown(not future)
    local minGain
    if not future then minGain = input(window.minGain, 99999) end
    local invalid = (low == false or high == false or low and high and low > high) and L.FINDER_RANGE
        or gold == false and L.FINDER_CAP or (minimum == false or minimum and minimum <= 0) and L.FINDER_MIN
        or minGain == false and L.FINDER_MIN_GAIN
    local affordable = window.affordable:GetChecked()
    if not window.advanced:IsShown() then
        local more = window.more
        local labels = more.labels
        wipe(labels)
        if filters.quality then labels[#labels + 1] = L.FINDER_QUALITY end
        if low or high then labels[#labels + 1] = L.FINDER_RANGE end
        if gold then labels[#labels + 1] = L.FINDER_CAP end
        if filters.stat then labels[#labels + 1] = L.FINDER_STATS[filters.stat] end
        if filters.kind then labels[#labels + 1] = filters.kind end
        if minGain and minGain > 0 then labels[#labels + 1] = L.FINDER_MIN_GAIN end
        if affordable then labels[#labels + 1] = L.FINDER_AFFORDABLE end
        more.problem, more.needsStat = invalid, minimum and not filters.stat
        more:SetText(invalid and L.FINDER_CHECK or #labels > 0 and L.FINDER_ACTIVE:format(#labels) or L.FINDER_MORE)
        if GameTooltip:IsOwned(more) then showFilterTip(more) end
    end
    filters.minLevel, filters.maxLevel, filters.minimum = low, high, minimum
    filters.price = gold and math.floor(gold * 10000 + 0.5)
    filters.minGain = minGain
    return invalid, affordable, future
end

local function toggleFilters()
    local expanded = not window.advanced:IsShown()
    window.advanced:SetShown(expanded)
    if expanded then
        hideTip(window.more)
        window.more:SetText(L.FINDER_LESS)
    else
        readAdvanced()
    end
    -- The filters take exactly three rows. Keep the first visible offer on screen.
    local first = (page - 1) * pageSize
    pageSize = expanded and ADVANCED_ROWS or ROWS
    window.list:SetPoint("TOPLEFT", 0, -46 - (ROWS - pageSize) * ROW_HEIGHT)
    displayPage(math.floor(first / pageSize) + 1)
end

local function filter(keepPage)
    if resetting then return end
    local invalid, affordable, future = readAdvanced()
    if not rows then return end
    if changeTimer then changeTimer:Cancel(); changeTimer = nil end
    if inputPending then keepPage, inputPending = false, nil end
    local name = window.name:GetText()
    filters.name = name ~= "" and name:lower() or nil
    local money = affordable and GetMoney()
    local noMoney = affordable and (issecretvalue(money) or type(money) ~= "number" or money < 0)
    local upgrades = 0
    if invalid or noMoney then
        results = {}
    else
        if affordable then filters.price = math.min(money, filters.price or money) end
        if filters.stat and (future or filters.mode == "all" and (filters.minGain or 0) == 0) and gear.LoadBrowseStats() then
            pending = true
        end
        results, upgrades = gear.Filter(rows, filters)
    end
    local status = future and L.FINDER_FUTURE_STATUS or L.FINDER_SNAPSHOT:format(#rows, upgrades)
    if snapshot.partial then status = status .. "  |cffffa040" .. L.FINDER_PARTIAL .. "|r" end
    if pending then status = status .. "  " .. L.FINDER_PENDING end
    if scanning then status = status .. "  " .. L.FINDER_SCANNING end
    window.status:SetText(status)
    window.empty:SetText(invalid and L.FINDER_INVALID or noMoney and L.FINDER_MONEY_UNKNOWN
        or pending and L.FINDER_PENDING or L.FINDER_EMPTY)
    window.empty:SetShown(#results == 0)
    displayPage(keepPage and pageByScan[snapshot] or 1)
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
    inputPending, skillsChanged, refilter = nil, nil, nil
end

local function canReuse()
    return opened and snapshot and window:GetParent() ~= standalone and not skillsChanged
        and not InCombatLockdown() and enabled() and snapshot == prices.GetGearSnapshot()
end

local function release()
    window:UnregisterAllEvents()
    stop()
    snapshot, results, rows = nil, nil, nil
end

local function clearList()
    rows, results = nil, {}
    displayPage(1)
    window.status:SetText("")
    window.empty:Show()
end

local function rebuild()
    stop()
    clearList()
    snapshot = prices.GetGearSnapshot()
    if standalone and window:GetParent() == standalone then
        standalone:SetTitle(snapshot and L.FINDER_TITLE .. "  ·  " .. date("%m-%d %H:%M", snapshot.time) or L.FINDER_TITLE)
    end
    if not snapshot then
        window.empty:SetText(scanning and L.FINDER_SCANNING or L.FINDER_FIRST)
        return
    end
    local class = select(2, UnitClass("player"))
    level = UnitLevel("player")
    if issecretvalue(class) or not ns.GearWeights[class] or issecretvalue(level)
        or type(level) ~= "number" or level < 1 or level > 60 then
        snapshot = nil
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
        if not window:IsShown() then refilter = true
        elseif updating and waiting then scheduleFilter(true)
        else filter(true) end
    end)
end

local function edit(parent, x, y, width, length, searchBox)
    local box = CreateFrame("EditBox", nil, parent, searchBox and "SearchBoxTemplate" or "InputBoxTemplate")
    box:SetPoint("TOPLEFT", x, -y)
    box:SetSize(width, 23)
    box:SetAutoFocus(false)
    box:SetMaxLetters(length)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus(); filter() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:HookScript("OnTextChanged", function() scheduleFilter(false) end)
    return box
end

local function dropdown(parent, field, title, x, y, width, values, labels, any)
    label(parent, title, x + 5, y, width)
    local menu = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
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

local function buildFilters(profiles)
    window.menus = {}
    local specs, quality = {}, {}
    for i, profile in ipairs(profiles) do specs[i] = L.GEAR_SPECS[profile.name] end
    filters.spec = gear.PreferredSpec(specs) or 1
    for q = 1, 5 do quality[q] = _G["ITEM_QUALITY" .. q .. "_DESC"] end
    dropdown(window, "mode", L.FINDER_VIEW, 0, 1, 152, modes, L.FINDER_MODES)
    dropdown(window, "spec", L.FINDER_SPEC, 160, 1, 132, {1, 2, 3}, specs)
    dropdown(window, "slot", L.FINDER_SLOT, 300, 1, 119, gear.slots, L.FINDER_SLOTS, true)
    label(window, L.FINDER_NAME, 436, 1, 188)
    window.name = edit(window, 436, 17, 192, 80, true)
    window.more = button(window, L.FINDER_MORE, 644, 18, 126, toggleFilters)
    window.more.labels = {}
    window.more:SetScript("OnEnter", showFilterTip)
    window.more:SetScript("OnLeave", hideTip)
    window.more:SetScript("OnHide", hideTip)

    local advanced = CreateFrame("Frame", nil, window)
    window.advanced = advanced
    advanced:Hide()
    advanced:SetPoint("TOPLEFT", 0, -46)
    advanced:SetSize(772, (ROWS - ADVANCED_ROWS) * ROW_HEIGHT)
    dropdown(advanced, "quality", L.FINDER_QUALITY, 0, 0, 127, {1, 2, 3, 4, 5}, quality, true)
    label(advanced, L.FINDER_RANGE, 144, 0, 140)
    window.minLevel = edit(advanced, 146, 16, 49, 2)
    label(advanced, "–", 203, 21, 14)
    window.maxLevel = edit(advanced, 223, 16, 49, 2)
    label(advanced, L.FINDER_CAP, 292, 0, 135)
    window.gold = edit(advanced, 293, 16, 120, 13)
    dropdown(advanced, "stat", L.FINDER_STAT, 430, 0, 207, gear.stats, L.FINDER_STATS, true)
    label(advanced, L.FINDER_MIN, 654, 0, 108)
    window.minimum = edit(advanced, 655, 16, 108, 6)
    window.kinds = {}
    window.kind = dropdown(advanced, "kind", L.FINDER_KIND, 0, 45, 292, window.kinds, window.kinds, true)
    window.gainLabel = label(advanced, L.FINDER_MIN_GAIN, 309, 45, 119)
    window.minGain = edit(advanced, 310, 61, 110, 6)
    window.affordable = CreateFrame("CheckButton", nil, advanced, "UICheckButtonTemplate")
    window.affordable:SetPoint("TOPLEFT", 444, -59)
    window.affordable:SetSize(24, 24)
    window.affordable:SetHitRectInsets(0, -140, 0, 0)
    label(window.affordable, L.FINDER_AFFORDABLE, 25, 6, 140, "GameFontHighlightSmall")
    window.affordable:SetScript("OnClick", function() filter() end)
    window.reset = button(advanced, L.FINDER_RESET, 644, 62, 126, reset)
end

local function buildList()
    local list = CreateFrame("Frame", nil, window)
    window.list = list
    list:SetPoint("TOPLEFT", 0, -46)
    list:SetPoint("BOTTOMRIGHT", 0, 70)
    label(list, L.FINDER_SLOT, 8, 3, 87)
    label(list, L.FINDER_NAME, 127, 3, 220)
    label(list, L.FINDER_LEVEL, 352, 3, 51, nil, "RIGHT")
    label(list, L.FINDER_PRICE, 408, 3, 122, nil, "RIGHT")
    label(list, L.FINDER_GAIN, 536, 3, 138, nil, "RIGHT")
    label(list, L.FINDER_BADGE, 680, 3, 90, nil, "CENTER")
    window.rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, list)
        window.rows[i] = row
        row:SetSize(772, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 0, -20 - (i - 1) * ROW_HEIGHT)
        if i % 2 == 1 then
            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(0.7, 0.55, 0.25, 0.10)
        end
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(24, 24)
        row.icon:SetPoint("LEFT", 97, 0)
        row.slot = label(row, "", 8, 9, 87, "GameFontHighlightSmall")
        row.name = label(row, "", 127, 8, 220, "GameFontHighlight")
        row.level = label(row, "", 352, 9, 51, "GameFontHighlightSmall", "RIGHT")
        row.price = label(row, "", 408, 9, 122, "GameFontHighlightSmall", "RIGHT")
        row.gain = label(row, "", 536, 9, 138, "GameFontHighlightSmall", "RIGHT")
        row.pick = label(row, "", 680, 9, 90, "GameFontNormalSmall", "CENTER")
        row:SetScript("OnEnter", showTip)
        row:SetScript("OnLeave", hideTip)
        row:SetScript("OnHide", hideTip)
        row:SetScript("OnClick", search)
    end
    window.empty = label(window, "", 16, 240, 740, "GameFontHighlight", "CENTER")
    window.status = label(window, "", 6, 401, 760, "GameFontHighlightSmall", "CENTER")
    window.prev = button(window, L.FINDER_PREV, 224, 420, 78, function() displayPage(page - 1) end)
    window.page = label(window, "", 307, 425, 158, "GameFontNormal", "CENTER")
    window.next = button(window, L.FINDER_NEXT, 470, 420, 78, function() displayPage(page + 1) end)
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta) displayPage(page + (delta > 0 and -1 or 1)) end)
    window.hint = label(window, "", 164, 452, 604, "GameFontHighlightSmall", "RIGHT")
end

local function build(parent, profiles)
    window = CreateFrame("Frame", "LitePlusGearFinder", parent)
    window:Hide()
    window:SetSize(772, 466)
    buildFilters(profiles)
    buildList()
    window:SetScript("OnShow", function(self)
        self.hint:SetText(opened and L.FINDER_SEARCH or L.FINDER_AWAY)
        if not canReuse() then
            self:RegisterEvent("PLAYER_REGEN_DISABLED")
            self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
            self:RegisterEvent("BAG_UPDATE_DELAYED")
            self:RegisterEvent("BAG_CONTAINER_UPDATE")
            self:RegisterEvent("ITEM_DATA_LOAD_RESULT")
            self:RegisterEvent("PLAYER_MONEY")
            if opened then self:RegisterEvent("SKILL_LINES_CHANGED") end
            self:RegisterUnitEvent("UNIT_LEVEL", "player")
            rebuild()
        elseif gear.Refresh() then
            clearList()
            self.empty:SetText(L.FINDER_PENDING)
        elseif refilter then filter(true)
        elseif rows then displayPage(pageByScan[snapshot] or page) end
        refilter = nil
    end)
    window:SetScript("OnEvent", function(self, event, id, success)
        if event == "BAG_UPDATE_DELAYED" or event == "BAG_CONTAINER_UPDATE" then
            gear.BagsChanged(not self:IsShown())
        elseif event == "ITEM_DATA_LOAD_RESULT" then gear.ItemLoaded(id, success)
        elseif event == "PLAYER_MONEY" then
            if not self.affordable:GetChecked() then return end
            if self:IsShown() then filter(true) else refilter = true end
        elseif not self:IsShown() then release()
        elseif event == "PLAYER_REGEN_DISABLED" then finder.Hide()
        elseif event == "SKILL_LINES_CHANGED" then skillsChanged = true
        else rebuild() end
    end)
    window:SetScript("OnHide", function(self)
        for _, row in ipairs(self.rows) do row.offer = nil end
        -- A tab switch only hides the list. Let the current comparison finish once.
        if not canReuse() then release(); return end
        if changeTimer then changeTimer:Cancel(); changeTimer, refilter = nil, true end
    end)
end

-- Outside the auction house, /lpgear hosts the same controls in a movable shell.
local function buildStandalone()
    standalone = CreateFrame("Frame", "LitePlusGearFinderWindow", UIParent, "ButtonFrameTemplate")
    standalone:Hide()
    ButtonFrameTemplate_HidePortrait(standalone)
    ButtonFrameTemplate_HideButtonBar(standalone)
    standalone.Inset:Hide()
    standalone:SetSize(800, 510)
    standalone:SetFrameStrata("HIGH")
    standalone:SetToplevel(true)
    standalone:SetPoint("CENTER")
    standalone:SetClampedToScreen(true)
    standalone:SetMovable(true)
    standalone:EnableMouse(true)
    standalone:RegisterForDrag("LeftButton")
    standalone:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    standalone:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    standalone:HookScript("OnHide", function(self)
        self:StopMovingOrSizing()
        window:Hide()
    end)
    table.insert(UISpecialFrames, "LitePlusGearFinderWindow")
end

function finder.Hide()
    if window then window:Hide() end
    if standalone then standalone:Hide() end
end

function finder.Show(parent)
    if not enabled() or InCombatLockdown() then return end
    if window and window:GetParent() == parent and window:IsShown() then return end
    if not window then
        local class = select(2, UnitClass("player"))
        if issecretvalue(class) or not ns.GearWeights[class] then return end
        build(parent, ns.GearWeights[class])
    elseif window:GetParent() ~= parent then
        finder.Hide()
        window:ClearAllPoints()
        window:SetParent(parent)
    end
    if parent == standalone then
        window:SetPoint("TOPLEFT", 14, -31)
        standalone:Show()
    else
        window:SetPoint("TOPLEFT")
    end
    window:Show()
end

local function open(toggle)
    if not enabled() then print("LitePlus: " .. L.FINDER_DISABLED); return end
    if InCombatLockdown() then return end
    if opened then helper.ToggleGear(not toggle); return end
    if standalone and standalone:IsShown() then
        if toggle then finder.Hide() else standalone:Raise() end
        return
    end
    if not standalone then buildStandalone() end
    finder.Show(standalone)
end

function finder.Open()
    open(false)
end

function finder.Toggle()
    open(true)
end

function finder.Refresh(isOpen, isScanning)
    local changed = opened ~= isOpen
    local scanChanged = scanning ~= isScanning
    opened, scanning = isOpen, isScanning
    if not window then return end
    if not window:IsShown() then
        if snapshot and not canReuse() then release()
        elseif scanChanged then refilter = true end
        return
    end
    if changed or not enabled() then finder.Hide(); return end
    window.hint:SetText(opened and L.FINDER_SEARCH or L.FINDER_AWAY)
    if not snapshot or snapshot ~= prices.GetGearSnapshot() then rebuild()
    elseif rows then filter(true) end
end

SLASH_LITEPLUSGEAR1 = "/lpgear"
SlashCmdList.LITEPLUSGEAR = finder.Toggle
