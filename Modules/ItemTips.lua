local _, ns = ...
local L = ns.L
local gearScore = ns.GearScore
local module = { defaultEnabled = true }
ns.ItemTips = module

local db, hooked, pricesActive
local waiting = {}
local rendering = {}
local events = CreateFrame("Frame")

local function readable(value)
    return not issecretvalue(value) and type(value) == "table" and canaccesstable(value)
end

-- Recipe chat and browse tips may link their crafted item in tooltip data.
local function sourceItem(info)
    if not readable(info) or issecretvalue(info.getterName) or not readable(info.getterArgs) then return end
    local arg = info.getterArgs[1]
    if issecretvalue(arg) then return end
    if info.getterName == "GetHyperlink" and type(arg) == "string" then
        local id = C_Item.GetItemInfoInstant(arg)
        if issecretvalue(id) or (type(id) == "number" and id > 0) then return id, arg end
    elseif info.getterName == "GetItemKey" and type(arg) == "number" and arg > 0 then
        return arg, nil, info.getterArgs
    end
end

-- A chat link or its equipped comparison can still be loading on the first hover.
local function requestLink(tooltip, primary, link)
    local request = waiting[tooltip]
    if request and request.link == link then
        request.primary = primary
        return
    end
    request = { link = link, primary = primary }
    waiting[tooltip] = request
    Item:CreateFromItemLink(link):ContinueOnItemLoad(function(_, success)
        if waiting[tooltip] ~= request then return end
        waiting[tooltip] = nil
        -- Forever also runs item callbacks on failure. Rebuilding would request the same link again.
        if issecretvalue(success) or not success then return end
        if not (db.showGearScore or ns.AuctionPrices.IsEnabled()) or tooltip:IsForbidden() or not tooltip:IsShown() then return end
        local shown = tooltip:GetPrimaryTooltipData()
        if not issecretvalue(shown) and shown == request.primary then tooltip:RebuildFromTooltipInfo() end
    end)
end

-- Share the resolved item only for the duration of this tooltip's line callbacks.
local function primaryItem(tooltip, data)
    local item = rendering[tooltip]
    if item and item.data == data then return item end
    item = { data = data }
    rendering[tooltip] = item
    local id, original, keyArgs = sourceItem(tooltip:GetProcessingTooltipInfo())
    if issecretvalue(id) or issecretvalue(data.id) then return item end
    item.id = id or data.id
    if not db.showGearScore and not pricesActive then return item end
    local link = ns.GetTooltipItemLink(data)
    if not link then return item end
    if original then
        link = original
    elseif keyArgs then
        local linkID = C_Item.GetItemInfoInstant(link)
        if issecretvalue(linkID) then return item end
        if linkID ~= id then link = "item:" .. id end
        local level, suffix = keyArgs[2], keyArgs[3]
        if pricesActive and not issecretvalue(level) and type(level) == "number" and level >= 0
            and not issecretvalue(suffix) and type(suffix) == "number" and suffix >= 0 then
            item.auctionKey = C_AuctionHouse.MakeItemKey(id, level, suffix)
        end
    end
    local cached = C_Item.IsItemDataCachedByID(link)
    if issecretvalue(cached) then return item end
    if cached then item.link = link else requestLink(tooltip, data, link) end
    return item
end

local function changeText(change)
    if change == nil then return L.GEAR_NO_BASE, LIGHTGRAY_FONT_COLOR end
    if change == 0 then return "0%", LIGHTGRAY_FONT_COLOR end
    local percent = math.abs(change)
    if percent < 0.1 then
        if change > 0 then return L.GEAR_SMALL_GAIN, GREEN_FONT_COLOR end
        return L.GEAR_SMALL_LOSS, RED_FONT_COLOR
    end
    local amount = ("%.1f"):format(percent):gsub("%.0$", "")
    if change > 0 then return "+" .. amount .. "%", GREEN_FONT_COLOR end
    return "-" .. amount .. "%", RED_FONT_COLOR
end

local function addItemLevel(tooltip, item, spacer)
    local data, link = item.data, item.link
    if not link or issecretvalue(data.id) or issecretvalue(data.overrideItemLevel) then return end
    local itemLevel = data.overrideItemLevel
    if not itemLevel or itemLevel <= 0 then itemLevel = C_Item.GetDetailedItemLevelInfo(link) end
    if issecretvalue(itemLevel) or type(itemLevel) ~= "number" or itemLevel <= 0 then return end
    if spacer then tooltip:AddLine(" ") end
    tooltip:AddLine(ITEM_LEVEL:format(itemLevel), NORMAL_FONT_COLOR:GetRGB())
    item.hasLevel = true
end

local function addItemScores(tooltip, item)
    local data = item.data
    if not item.link or issecretvalue(data.id) then return end
    local changes, pending = gearScore.Compare(item.link, data.guid, data.overrideItemLevel)
    if pending then requestLink(tooltip, data, pending) end
    if not changes then return end
    tooltip:AddLine(" ")
    if changes.noComparison then
        tooltip:AddLine(L.GEAR_NO_COMPARISON, LIGHTGRAY_FONT_COLOR:GetRGB())
        return
    end
    local label = RAID_CLASS_COLORS[changes.class] or HIGHLIGHT_FONT_COLOR
    for i, profile in ipairs(changes.profiles) do
        local text, color = changeText(changes[i])
        tooltip:AddDoubleLine(L.GEAR_SPECS[profile.name], text, label.r, label.g, label.b, color:GetRGB())
    end
end

local function primaryLine(tooltip)
    if (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) or tooltip:IsForbidden() then return end
    local info, data = tooltip:GetProcessingTooltipInfo(), tooltip:GetPrimaryTooltipData()
    if readable(info) and readable(data) and not issecretvalue(info.tooltipData) and info.tooltipData == data
        and not issecretvalue(data.type) and data.type == Enum.TooltipDataType.Item then
        return primaryItem(tooltip, data)
    end
end

-- Place a missing level below the native item name, before prices. Look ahead
-- at typed lines so a native level later in the same tooltip remains untouched.
local function afterItemName(tooltip)
    if not db.showGearScore then return end
    local item = primaryLine(tooltip)
    if not item or item.hasLevel or not readable(item.data.lines) then return end
    for _, line in ipairs(item.data.lines) do
        if not readable(line) or issecretvalue(line.type) then return end
        if line.type == Enum.TooltipDataLineType.ItemLevel then return end
    end
    addItemLevel(tooltip, item)
end

local function stackInfo(tooltip, shift)
    local info = tooltip:GetProcessingTooltipInfo()
    if not readable(info) or issecretvalue(info.getterName) or not readable(info.getterArgs) then return 1 end
    local args, count, noValue = info.getterArgs
    if issecretvalue(args[1]) or issecretvalue(args[2]) then return 1 end
    if info.getterName == "GetBagItem" then
        local item = C_Container.GetContainerItemInfo(args[1], args[2])
        if readable(item) then
            count = item.stackCount
            noValue = not issecretvalue(item.hasNoValue) and item.hasNoValue == true
        end
    elseif not shift then
        return 1
    elseif info.getterName == "GetInventoryItem" then
        count = GetInventoryItemCount(args[1], args[2])
    elseif info.getterName == "GetInboxItem" then
        count = select(4, GetInboxItem(args[1], args[2] or 1))
    elseif info.getterName == "GetSendMailItem" then
        count = select(4, GetSendMailItem(args[1]))
    elseif info.getterName == "GetGuildBankItem" then
        count = select(2, GetGuildBankItemInfo(args[1], args[2]))
    end
    if shift and not issecretvalue(count) and type(count) == "number" and count > 0 then return count, noValue end
    return 1, noValue
end

local function readPrices(tooltip, item)
    local link = item.link
    if not link or item.count then return end
    local name, _, _, _, _, _, _, _, _, _, vendor, _, _, binding = C_Item.GetItemInfo(link)
    local id = item.id or C_Item.GetItemInfoInstant(link)
    if issecretvalue(name) or type(name) ~= "string" or issecretvalue(id) or not id
        or issecretvalue(vendor) or issecretvalue(binding) then return end
    item.shift = IsShiftKeyDown()
    local count, noValue = stackInfo(tooltip, item.shift)
    item.recipe = ns.CraftingCosts.GetRecipe(tooltip, id)
    if item.shift and item.recipe and item.recipe.low == item.recipe.high then count = item.recipe.low end
    item.count = count
    item.rejected = noValue or ns.AuctionPrices.IsVendorRejected(id)
    if not item.rejected then item.vendor = vendor end
    item.canAuction = binding == Enum.ItemBind.None or binding == Enum.ItemBind.OnEquip or binding == Enum.ItemBind.OnUse
    if item.canAuction then
        local target = ns.AuctionHelper.GetGearTarget(tooltip, id, link, name)
        if target then
            item.targetPrice = target.price
            item.auction, item.auctionFallback = ns.AuctionPrices.GetPrice(id, target.name)
        else
            item.auction, item.auctionFallback = ns.AuctionPrices.GetPrice(id, name, link, item.auctionKey)
        end
    end
end

local function beforeVendorPrice(tooltip, lineData)
    if not pricesActive or not readable(lineData) or issecretvalue(lineData.price) or issecretvalue(lineData.maxPrice)
        or (lineData.maxPrice and lineData.maxPrice > 0) then return end
    local item = primaryLine(tooltip)
    if not item then return end
    readPrices(tooltip, item)
    if item.rejected then return true end
    -- Never synthesize a sell price from static item data alone.
    item.replaceVendor = type(lineData.price) == "number" and lineData.price > 0
        and type(item.vendor) == "number" and item.vendor > 0
    return item.replaceVendor
end

local function afterVendorPrice(tooltip, lineData)
    if not pricesActive or not readable(lineData) or tooltip.isShopping then return end
    if not issecretvalue(lineData.price) and lineData.price == nil then return end
    local item = primaryLine(tooltip)
    if item then item.nativeVendor = true end
end

local function addPrices(tooltip, item)
    readPrices(tooltip, item)
    local hasVendor = not item.nativeVendor and (item.rejected or item.replaceVendor)
    if not hasVendor and not item.canAuction and not item.recipe then return end
    tooltip:AddLine(" ")
    local function add(label, amount)
        if item.count > 1 then label = L.AUCTION_STACK:format(label, item.count) end
        local value = ns.AuctionPrices.Money(amount and amount * item.count)
        tooltip:AddDoubleLine(label, value, 1, 0.82, 0, 1, 1, 1)
    end
    if hasVendor then
        if item.rejected then
            tooltip:AddDoubleLine(L.AUCTION_VENDOR, L.AUCTION_REJECTED, 1, 0.82, 0, 1, 0.4, 0.25)
        else
            add(L.AUCTION_VENDOR, item.vendor)
        end
    end
    if item.canAuction then
        add(item.auctionFallback and L.AUCTION_ESTIMATE or L.AUCTION_PRICE, item.auction and item.auction.price)
        if item.shift and item.auction then
            tooltip:AddLine(L.AUCTION_PRICE_TIME:format(date("%Y-%m-%d %H:%M", item.auction.updated)), 0.75, 0.75, 0.75)
        end
        if item.targetPrice then
            tooltip:AddDoubleLine(L.FINDER_TARGET, ns.AuctionPrices.Money(item.targetPrice), 0.25, 1, 0.25, 1, 1, 1)
        end
    end
    if item.recipe then
        if hasVendor or item.canAuction then tooltip:AddLine(" ") end
        ns.CraftingCosts.AddLines(tooltip, item.recipe, item)
    end
end

-- Observe levels Blizzard draws so the fallback can avoid duplicating them.
local function afterLevelLine(tooltip)
    if not db.showGearScore then return end
    local item = primaryLine(tooltip)
    if item then item.hasLevel = true end
end

local function afterItem(tooltip, data)
    if not db.showGearScore and not pricesActive and not ns.Inventory.IsEnabled() then return end
    if (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) or tooltip:IsForbidden() or not readable(data) then return end
    local primary = tooltip:GetPrimaryTooltipData()
    if issecretvalue(primary) or data ~= primary then return end
    local item = primaryItem(tooltip, data)
    rendering[tooltip] = nil
    if db.showGearScore and not item.hasLevel then addItemLevel(tooltip, item, true) end
    if pricesActive then addPrices(tooltip, item) end
    if db.showGearScore then addItemScores(tooltip, item) end
    ns.Inventory.AddItemTooltip(tooltip, item.id)
    if item.recipe and not item.shift then
        tooltip:AddLine(" ")
        tooltip:AddLine(L.CRAFT_SHIFT_HINT, 0, 1, 0)
    end
end

local function shownItem(tooltip)
    if not tooltip or tooltip:IsForbidden() or not tooltip:IsShown() then return end
    local data = tooltip:GetPrimaryTooltipData()
    if readable(data) and not issecretvalue(data.type) and data.type == Enum.TooltipDataType.Item then return data end
end

function module.GetShownItemID(tooltip)
    local data = shownItem(tooltip)
    if not data or issecretvalue(data.id) then return end
    local id = sourceItem(tooltip:GetPrimaryTooltipInfo())
    if not issecretvalue(id) then return id or data.id end
end

local function refreshChangedItem(tooltip, changed, ...)
    local id = module.GetShownItemID(tooltip)
    if type(id) == "number" and changed(id, ...) then tooltip:RefreshDataNextUpdate() end
end

function module.RefreshChangedItems(changed, ...)
    refreshChangedItem(GameTooltip, changed, ...)
    refreshChangedItem(ItemRefTooltip, changed, ...)
end

local function refreshTooltips()
    if not db then return end
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
        if shownItem(tip) then tip:RebuildFromTooltipInfo() end
    end
end
module.RefreshTooltips = refreshTooltips

events:SetScript("OnEvent", function(_, event, key)
    if event == "PLAYER_LOGIN" or event == "PLAYER_EQUIPMENT_CHANGED" then gearScore.InvalidateEquipment() end
    if event == "SKILL_LINES_CHANGED" and not gearScore.HasSkillSet() then return end
    if event ~= "MODIFIER_STATE_CHANGED" or key == "LSHIFT" or key == "RSHIFT" then refreshTooltips() end
end)

local function updateHooks()
    pricesActive = ns.AuctionPrices.IsEnabled()
    -- One callback owns the order even if only inventory tracking is enabled.
    if not hooked then
        TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.ItemName, afterItemName)
        TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.ItemLevel, afterLevelLine)
        TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.SellPrice, beforeVendorPrice)
        TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.SellPrice, afterVendorPrice)
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, afterItem)
        hooked = true
    end
    events:UnregisterAllEvents()
    if db.showGearScore then
        events:RegisterEvent("PLAYER_LOGIN")
        events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        events:RegisterEvent("SKILL_LINES_CHANGED")
        events:RegisterUnitEvent("UNIT_LEVEL", "player")
    end
    if pricesActive then events:RegisterEvent("MODIFIER_STATE_CHANGED") end
end

local function priceChanged(id, changed)
    return changed[tostring(id)]
end

function module.RefreshPrices(changed)
    if not db then return end
    if changed then
        ns.CraftingCosts.RefreshPrices(changed)
        return module.RefreshChangedItems(priceChanged, changed)
    end
    wipe(rendering)
    if pricesActive ~= ns.AuctionPrices.IsEnabled() then updateHooks() end
    refreshTooltips()
end

function module.IsEnabled()
    return db.showGearScore
end

function module.SetEnabled(enabled)
    local changed = db.showGearScore ~= enabled
    db.showGearScore = enabled
    updateHooks()
    -- Gear Finder can rebuild the cache while tooltip equipment events are off.
    gearScore.InvalidateEquipment()
    if not enabled then
        wipe(waiting)
        wipe(rendering)
    end
    if changed then refreshTooltips() end
end

function module.Initialize(saved)
    db = saved
    -- Reuse the original score checkbox preference for the whole tooltip module.
    if type(db.showGearScore) ~= "boolean" then db.showGearScore = module.defaultEnabled end
    module.SetEnabled(db.showGearScore)
end
