local _, ns = ...
local gear = {}
ns.AuctionGear = gear
local gearScore = ns.GearScore

-- Rings and trinkets share a heading. The actual comparison is Blizzard's,
-- including its choice of a second weapon when changing hand configurations.
local slots = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CLOAK = 15,
    INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_WAIST = 6,
    INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_FINGER = 11, INVTYPE_TRINKET = 13,
    INVTYPE_RANGED = 18, INVTYPE_RANGEDRIGHT = 18, INVTYPE_THROWN = 18, INVTYPE_RELIC = 18,
}
gear.slots = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 13, 16, 17, 18, "bag" }
gear.stats = { "str", "agi", "sta", "int", "spi", "ap", "rap", "sp", "heal", "mp5", "critRating",
    "hitRating", "haste", "expertise", "armor", "defense", "dodgeRating", "parryRating", "blockRating",
    "blockValue", "dps", "spArcane", "spFire", "spFrost", "spHoly", "spNature", "spShadow" }

local function readable(t)
    return not issecretvalue(t) and type(t) == "table" and canaccesstable(t)
end

local function number(n)
    return not issecretvalue(n) and type(n) == "number" and n >= 0 and n < math.huge
end

-- Forever exposes the talent columns as groups within a single tree.
-- Match the localized names instead of assuming the API's return order.
function gear.PreferredSpec(labels)
    if not C_ClassTalents or not C_ClassTalents.GetActiveConfigID or not C_Traits
        or not C_Traits.GetConfigInfo or not C_Traits.GetGroupDisplayInfoByTreeID
        or not C_Traits.GetGroupCurrencyInfo then return end
    local config = C_ClassTalents.GetActiveConfigID()
    if not number(config) or config == 0 then return end
    local info = C_Traits.GetConfigInfo(config)
    if not readable(info) or not readable(info.treeIDs) or not number(info.treeIDs[1]) then return end
    local columns = C_Traits.GetGroupDisplayInfoByTreeID(info.treeIDs[1])
    if not readable(columns) then return end
    local ids, byID = {}, {}
    for _, column in ipairs(columns) do
        if not readable(column) or not number(column.groupID) or issecretvalue(column.displayName) then return end
        ids[#ids + 1] = column.groupID
        byID[column.groupID] = column.displayName
    end
    if #ids == 0 then return end
    local groups = C_Traits.GetGroupCurrencyInfo(config, ids)
    if not readable(groups) then return end
    local best, points = nil, 0
    for _, group in ipairs(groups) do
        if not readable(group) or not number(group.traitNodeGroupID) or not readable(group.currencyInfos) then return end
        local currency = group.currencyInfos[1]
        if readable(currency) and number(currency.spent) and currency.spent > points then
            best, points = byID[group.traitNodeGroupID], currency.spent
        end
    end
    for index, label in ipairs(labels) do
        if label == best then return index end
    end
end

-- Some requirements have only a color to indicate whether they are met.
local function red(text, color)
    if issecretvalue(text) or issecretvalue(color) then return nil end
    if not text or text == "" or not color then return false end
    if not readable(color) or not color.GetRGB then return nil end
    local r, g, b = color:GetRGB()
    if not number(r) or not number(g) or not number(b) then return nil end
    return r > 0.9 and g < 0.2 and b < 0.2
end

local function wearable(id, link)
    local allowed = C_PlayerInfo.CanUseItem(id)
    if issecretvalue(allowed) then return end
    if not allowed then return false end
    if not link then return nil, id end
    if not C_TooltipInfo or not C_TooltipInfo.GetHyperlink then return end
    local tip = C_TooltipInfo.GetHyperlink(link)
    if not issecretvalue(tip) and not tip then return nil, id end
    if not readable(tip) or not readable(tip.lines) then return end
    if #tip.lines < 2 then return nil, id end
    local types = Enum.TooltipDataLineType
    for i = 2, #tip.lines do
        local line = tip.lines[i]
        if not readable(line) or issecretvalue(line.type) then return end
        local checkColor = line.type == types.UsageRequirement
        if line.type == types.EquipSlot then
            local validType, validSlot = line.isValidItemType, line.isValidInvSlot
            if issecretvalue(validType) or issecretvalue(validSlot) then return end
            if validType == false or validSlot == false then return false end
            checkColor = validType == nil or validSlot == nil
        end
        if checkColor then
            local left, right = red(line.leftText, line.leftColor), red(line.rightText, line.rightColor)
            if left == nil or right == nil then return end
            if left or right then return false end
        end
    end
    return true
end

-- Unequipped bags expose their capacity in the localized tooltip.
local bagPattern = "^" .. (CONTAINER_SLOTS or ns.L.FINDER_BAG_FORMAT):gsub("%%d", "(%%d+)"):gsub("%%s", ".*") .. "$"

local function bagOffer(offer, level)
    local id = offer.id
    local name, link, quality, _, required, _, _, _, _, icon = C_Item.GetItemInfo(id)
    if issecretvalue(name) or issecretvalue(link) then return end
    if not name or name == "" or name == RETRIEVING_ITEM_INFO or not link or link == "" then return nil, id end
    if not number(required) or required > level then return end
    local usable = C_PlayerInfo.CanUseItem(id)
    if issecretvalue(usable) or not usable then return end
    local tip = C_TooltipInfo.GetItemByID(id)
    if not readable(tip) or not readable(tip.lines) or #tip.lines < 2 then return nil, id end
    for i = 2, #tip.lines do
        local line = tip.lines[i]
        if readable(line) and not issecretvalue(line.leftText) and type(line.leftText) == "string" then
            local capacity = tonumber(line.leftText:match(bagPattern))
            if capacity and capacity > 0 then
                return { id = id, slot = "bag", capacity = capacity, usable = true, price = offer.price,
                    name = name, link = link, level = math.max(1, required),
                    quality = number(quality) and quality or nil, icon = number(icon) and icon or nil }
            end
        end
    end
end

-- Keep all named offers searchable, but never infer a roll's stats from the
-- generic item ID. A second return value identifies data still loading.
local function evaluate(offer, class, level, carried, browseStats)
    if offer.bag then return bagOffer(offer, level) end
    local _, _, subtype, loc, icon, classID, subID = C_Item.GetItemInfoInstant(offer.id)
    if issecretvalue(loc) then return end
    -- A bag ID without a slot can still have a known level or class restriction.
    loc = loc or offer.loc
    if not loc then
        if not carried then return nil, offer.id end
        if number(classID) and classID ~= Enum.ItemClass.Weapon and classID ~= Enum.ItemClass.Armor then return end
    end
    local hand = gearScore.hands[loc]
    local slot = hand and hand.slot or slots[loc]
    if loc and not slot then return end
    local row = { id = offer.id, name = offer.name, price = offer.price, slot = slot, hand = hand }
    if hand and hand.twoHanded then row.bothHands = true end
    if number(icon) then row.icon = icon end
    if not issecretvalue(subtype) and type(subtype) == "string" and subtype ~= "" and number(classID)
        and (classID == Enum.ItemClass.Weapon or (classID == Enum.ItemClass.Armor and number(subID)
            and subID >= 1 and subID <= 4 and loc ~= "INVTYPE_CLOAK")) then
        row.kind = subtype
    end
    local link = offer.link
    local cached = C_Item.IsItemDataCachedByID(offer.id)
    if issecretvalue(cached) then return row end
    if not cached then return row, offer.id end
    local name, _, quality, _, required = C_Item.GetItemInfo(link or offer.id)
    if issecretvalue(name) or issecretvalue(required) or issecretvalue(quality) then return row end
    if not name or name == RETRIEVING_ITEM_INFO then return row, offer.id end
    if number(quality) then row.quality = quality end
    if number(required) then row.level = required end
    row.future = row.level and row.level > level
    if carried and row.future then return row end
    if link then
        local base = C_Item.GetItemNameByID(offer.id)
        local linked = ns.AuctionPrices.GearLinkName(base, link, name)
        if not linked or (offer.name and linked ~= offer.name) then return row end
        row.name, row.link = linked, link
    elseif not carried then return row end
    local missing
    if row.level and row.level <= level then row.usable, missing = wearable(offer.id, link) end
    -- Browsing needs only the listing until the player requests a stat filter.
    if not row.usable and (carried or not browseStats) then return row, missing end
    local candidate, pendingStats = gearScore.ReadOffer(link)
    if not candidate then return row, pendingStats or missing end
    row.stats, row.dps = candidate.stats, candidate.dps
    if not row.usable then return row, missing end
    local gains = {}
    local changes, pending = gearScore.CompareOffer(candidate, class, level, gains, slot, carried)
    if pending then return row, pending end
    if changes and changes.slot then row.slot = changes.slot end
    if changes and changes.bothHands then row.bothHands = true end
    row.gains, row.changes = gains, changes
    return row
end

local job

-- A readable link can identify the load event before instant item data exists.
-- Always return to the full link for scoring the particular roll.
local function linkItemID(link)
    return tonumber(link:match("item:(%d+)") or "")
end

-- False is empty, zero is occupied without an ID. An ID alone can identify
-- the affected slot, but only the actual link can score a particular roll.
local function bagItem(bag, slot)
    local link = C_Container.GetContainerItemLink(bag, slot)
    if issecretvalue(link) then return end
    local hasLink = type(link) == "string" and link ~= ""
    if hasLink then
        local id, _, _, loc = C_Item.GetItemInfoInstant(link)
        if issecretvalue(id) or issecretvalue(loc) then return end
        if number(id) and id > 0 and loc then return id, loc, link end
    end
    local id = C_Container.GetContainerItemID(bag, slot)
    if issecretvalue(id) then return end
    if not number(id) or id == 0 then
        if not hasLink then
            local occupied = C_Container.HasContainerItem(bag, slot)
            if issecretvalue(occupied) or occupied == nil then return end
            return occupied and 0 or false
        end
        id = linkItemID(link)
        if not id or id == 0 then return end
    end
    local loc = select(4, C_Item.GetItemInfoInstant(id))
    if not issecretvalue(loc) then return id, loc end
end

local function emptyBagSlot(bag)
    if bag == Enum.BagIndex.Backpack then return false end
    local slot = C_Container.ContainerIDToInventoryID(bag)
    if not number(slot) then return false end
    local exists = C_Item.DoesItemExist(ItemLocation:CreateFromEquipmentSlot(slot))
    return not issecretvalue(exists) and exists == false
end

-- Full links retain random attributes. Only carried items can be verified
-- here; the inventory module's bank counts do not identify individual rolls.
local function bagGear(result)
    local items, hands, smallest = {}, {}
    local incomplete, missingBag, missingItem = false, false, false
    for bag = Enum.BagIndex.Backpack, Enum.BagIndex.Bag_4 do
        local size = ns.GetBagSize(bag)
        -- Check every socket, even after finding an empty one. A bag whose
        -- capacity is still loading could contain an upgrade for any slot.
        if not number(size) or (size == 0 and not emptyBagSlot(bag)) then
            missingBag, size = true, 0
        elseif size == 0 then
            smallest = 0
        elseif bag ~= Enum.BagIndex.Backpack and (not smallest or size < smallest) then
            local _, family = C_Container.GetContainerNumFreeSlots(bag)
            if not number(family) then incomplete = true
            elseif family == 0 then smallest = size end
        end
        for slot = 1, size do
            local id, loc, link = bagItem(bag, slot)
            local hand = gearScore.hands[loc]
            if id == nil then
                incomplete = true
            elseif id == 0 then
                missingItem = true
            elseif id and (not loc or hand or slots[loc]) then
                items[link or "pending:" .. id] = { id = id, link = link, loc = loc }
                if link and hand and not hand.twoHanded then
                    hands[#hands + 1] = link
                end
            end
        end
    end
    table.sort(hands)
    result.bagsPending = missingBag or missingItem
    result.bagSize = not missingBag and not incomplete and smallest or nil
    return items, table.concat(hands, "\n"), incomplete or result.bagsPending
end

-- Changes are merged by index before the next batch. Bag links and numeric
-- auction indices share one queue, including affected weapon combinations.
local function enqueue(index)
    if not job.queued[index] then
        job.queued[index] = true
        job.queue[#job.queue + 1] = index
    end
end

function gear.BagsChanged(defer)
    if not job then return end
    job.refreshBags = true
    if not defer then job.schedule() end
end

local function collectBags()
    job.refreshBags = nil
    local size, pending = job.result.bagSize, job.result.bagsPending
    local bags, partners, incomplete = bagGear(job.result)
    local changed = incomplete ~= job.incomplete or size ~= job.result.bagSize or pending ~= job.result.bagsPending
    for link in pairs(job.bags) do
        if not bags[link] then enqueue(link); changed = true end
    end
    for link, item in pairs(bags) do
        local previous = job.bags[link]
        if not previous or previous.loc ~= item.loc then enqueue(link); changed = true end
    end
    if partners ~= job.partners then job.refreshHands, changed = true, true end
    job.bags, job.partners, job.incomplete = bags, partners, incomplete
    if changed then
        job.updatingBags = true
        -- Give newly unreadable bags a full second, even if an older item check is about to fire.
        if incomplete and job.retry then job.retry:Cancel(); job.retry = nil end
    end
end

-- Only an explicit stat search needs the attributes of unwearable listings.
function gear.LoadBrowseStats()
    if not job or job.browseStats then return end
    job.browseStats = true
    for index, position in pairs(job.positions) do
        local row = job.result[position]
        if row.link and not row.usable then enqueue(index) end
    end
    if #job.queue > 0 then job.schedule(); return true end
end

local function queueItem(id, group, retry)
    if job.result.bagsPending or job.bags["pending:" .. id] then gear.BagsChanged() end
    if retry then
        local ready = C_Item.IsItemDataCachedByID(id)
        if issecretvalue(ready) or not ready then return end
    end
    if group.partner then job.refreshHands = true end
    for index in pairs(group.rows) do enqueue(index) end
    job.schedule()
end

function gear.ItemLoaded(id, success)
    if not job or not number(id) or issecretvalue(success) then return end
    local group = job.waiting[id]
    if success ~= true then
        if group and success == false then group.failed = true end
        return
    end
    if group then
        -- The event can precede the link or stats. Move only this item's check.
        group.failed, group.due = nil, GetTime() + 1
        queueItem(id, group)
    elseif job.incomplete or job.bags["pending:" .. id] then gear.BagsChanged() end
end

-- The same job lives for the auction visit. Only compare changed bag links
-- and give explicitly failed loads one more request when the page returns.
function gear.Refresh()
    if not job then return end
    if job.refreshBags or job.incomplete or next(job.waiting) then collectBags() end
    -- Bag stats can arrive after the last recheck without a second event.
    -- Check the exact link before recomputing any weapon combinations.
    if next(job.waiting) then
        for link, row in pairs(job.result.owned) do
            local group = row.pending and row.usable and not row.stats and job.waiting[row.id]
            if group and not group.due and not group.failed and readable(C_Item.GetItemStats(link)) then
                queueItem(row.id, group)
            end
        end
    end
    if job.updatingBags then job.schedule(); return true end
    for id, group in pairs(job.waiting) do
        if group.failed and not group.retried then
            group.retried = true
            C_Item.RequestLoadItemDataByID(id)
        end
    end
end

function gear.Cancel()
    if job and job.timer then job.timer:Cancel() end
    if job and job.retry then job.retry:Cancel() end
    job = nil
end

-- A single delayed check per outstanding load, without polling or resending.
local function recheck(state)
    if job ~= state then return end
    state.retry = nil
    local now, nextAt = GetTime()
    for id, group in pairs(state.waiting) do
        if group.due and group.due <= now then
            group.due = nil
            queueItem(id, group, true)
        elseif group.due and (not nextAt or group.due < nextAt) then
            nextAt = group.due
        end
    end
    if state.incomplete then gear.BagsChanged() end
    if nextAt then state.retry = C_Timer.NewTimer(nextAt - now, state.recheck) end
end

local function waitForItem(index, need, partner)
    local id = need
    if type(need) == "string" then
        id = C_Item.GetItemInfoInstant(need)
        if not issecretvalue(id) and (not id or id == 0) then
            id = linkItemID(need)
            need = id
        end
    end
    if not number(id) or id == 0 then id = nil end
    local previous = job.missing[index]
    if id == previous then return end
    if previous then
        local rows = job.waiting[previous].rows
        rows[index] = nil
        if not next(rows) then job.waiting[previous] = nil end
    end
    job.missing[index] = id
    if not id then return end
    local group = job.waiting[id]
    if group then
        group.rows[index] = true
        if partner then group.partner = true end
    else
        job.waiting[id] = { rows = { [index] = true }, partner = partner, due = GetTime() + 1 }
        C_Item.RequestLoadItemDataByID(need)
    end
end

local function update(index)
    local carried = type(index) == "string"
    local offer = carried and job.bags[index] or job.source[index]
    local row, need
    if offer then row, need = evaluate(offer, job.class, job.level, carried, job.browseStats) end
    local result = job.result
    if carried then
        if row then row.pending = need ~= nil end
        result.owned[index] = row
    elseif row then
        local position = job.positions[index] or #result + 1
        job.positions[index], result[position] = position, row
        if row.kind then result.kinds[row.kind] = true end
    elseif job.positions[index] then
        local position = job.positions[index]
        result[position] = { id = offer.id, slot = result[position].slot, name = offer.name, price = offer.price }
    end
    if row and row.usable and row.hand then job.hands[index] = true
    elseif not offer then job.hands[index] = nil end
    waitForItem(index, need, carried and offer and offer.link and row and row.hand and not row.hand.twoHanded)
end

function gear.Evaluate(snapshot, class, level, onProgress, onDone)
    gear.Cancel()
    gearScore.InvalidateEquipment()
    local result = { owned = {}, kinds = {} }
    local bags, partners, incomplete = bagGear(result)
    local state = {
        source = snapshot.rows, class = class, level = level, positions = {},
        result = result,
        bags = bags, partners = partners, incomplete = incomplete, hands = {},
        queue = {}, queued = {}, missing = {}, waiting = {},
    }
    job = state
    function state.recheck() recheck(state) end
    local cursor, initial = 1, true
    local function step()
        if job ~= state then return end
        if state.refreshBags then collectBags() end
        if not state.updatingBags and not initial and not state.refreshHands and #state.queue == 0 then
            state.timer = nil
            return
        end
        if state.refreshHands then
            state.refreshHands = nil
            for index in pairs(state.hands) do enqueue(index) end
        end
        local started, total = debugprofilestop(), #state.source
        for _ = 1, 100 do
            local index = table.remove(state.queue)
            if index then
                state.queued[index] = nil
            elseif cursor <= total then
                index, cursor = cursor, cursor + 1
            else
                break
            end
            update(index)
            if debugprofilestop() - started >= 4 then break end
        end
        if cursor <= total or #state.queue > 0 then
            state.timer = C_Timer.NewTimer(0.01, step)
            if initial then onProgress(cursor - 1, total) end
            return
        end
        state.timer = nil
        if not state.retry and (next(state.waiting) or (state.incomplete and (initial or state.updatingBags))) then
            state.retry = C_Timer.NewTimer(1, state.recheck)
        end
        initial = false
        state.updatingBags = nil
        onDone(state.result, state.incomplete or next(state.waiting) ~= nil)
    end
    function state.schedule()
        if not state.timer then state.timer = C_Timer.NewTimer(0.05, step) end
    end
    state.timer = C_Timer.NewTimer(0, step)
    for link in pairs(bags) do enqueue(link) end
end

local function amount(row, stat)
    if stat == "dps" then return row.dps end
    local stats = row.stats
    if not stats then return end
    if stat == "sp" or stat == "heal" then return stats.dmgheal or stats[stat] end
    return stats[stat]
end

local function matches(row, f)
    if f.mode == "future" and not row.future then return false end
    if f.mode == "usable" and not row.usable then return false end
    if f.slot and row.slot ~= f.slot then return false end
    if f.kind and row.kind ~= f.kind then return false end
    if f.name and not row.name:lower():find(f.name, 1, true) then return false end
    if f.price and row.price > f.price then return false end
    if f.mode ~= "future" and f.minGain and f.minGain > 0 then
        -- A positive upgrade into an empty or zero-score slot has no percentage.
        if not row.gain or row.gain <= 0 or (row.percent and row.percent + 1e-9 < f.minGain) then return false end
    end
    if f.quality and (not row.quality or row.quality < f.quality) then return false end
    if f.minLevel and (not row.level or row.level < f.minLevel) then return false end
    if f.maxLevel and (not row.level or row.level > f.maxLevel) then return false end
    if f.stat and (amount(row, f.stat) or 0) < (f.minimum or 1) then return false end
    return true
end

local function order(a, b)
    local levelA, levelB = a.future and a.level or 0, b.future and b.level or 0
    if levelA ~= levelB then return levelA < levelB end
    local left, right = a.gain or -math.huge, b.gain or -math.huge
    if left ~= right then return left > right end
    if a.price ~= b.price then return a.price < b.price end
    return a.name < b.name
end

local function cheaper(a, b)
    if a.price ~= b.price then return a.price < b.price end
    return order(a, b)
end

-- A two-hand swap competes with either hand. Independent one-hand swaps
-- only compete in their own slot. Keep a single best free swap in each case.
local function bagAlternatives(rows, spec)
    local best, pending = {}, {}
    local function prefer(slot, row, current)
        -- Equivalent one- and two-hand gains can differ by a rounding step.
        local delta = row.gains[spec] - current.gains[spec]
        if math.abs(delta) > 1e-9 then return delta > 0 end
        -- Match the offer's replacement scope before comparing localized names.
        if row.bothHands and not current.bothHands then return slot == "hands" end
        if current.bothHands and not row.bothHands then return slot ~= "hands" end
        return row.name < current.name
    end
    local function consider(slot, row)
        if row.pending then pending[slot or "all"] = true end
        local gain = row.gains and row.gains[spec]
        if row.usable and gain and gain > 0 then
            local current = best[slot]
            if not current or prefer(slot, row, current) then
                best[slot] = row
            end
        end
    end
    for _, row in pairs(rows.owned or {}) do
        local byHand = row.changes and row.changes.byHand
        if byHand then
            for slot, gains in pairs(byHand) do
                local option = { name = row.name, usable = row.usable, gains = gains }
                consider(slot, option)
                consider("hands", option)
            end
        else
            consider(row.slot, row)
            if row.hand then
                consider("hands", row)
                if row.bothHands or (row.pending and row.hand.flexible) then
                    consider(row.slot == 16 and 17 or 16, row)
                end
            end
        end
    end
    return best, pending
end

local function compareOwned(row, spec, best, pending)
    row.gain = row.gains[spec]
    row.percent = row.changes and row.changes[spec]
    row.alternative = nil
    if not row.gain then return end
    if pending then
        row.gain, row.percent = nil, nil
    elseif best then
        local extra = best.gains[spec]
        -- Use the worn total for both hands if either swap replaces both.
        -- Both deltas already account for the partner and set bonuses.
        local changes = best.bothHands and not row.bothHands and best.changes or row.changes
        local base = changes.bases and changes.bases[spec] or 0
        row.alternative = best.name
        row.gain = row.gain - extra
        if math.abs(row.gain) < 1e-9 then row.gain = 0 end
        row.percent = base + extra > 0 and 100 * row.gain / (base + extra) or nil
    end
end

-- Recompute both picks inside the filtered set. A nearly free but negligible
-- gain should not win over every meaningful upgrade for the slot.
function gear.Filter(rows, filters)
    local groups, results, upgrades = {}, {}, 0
    local spec = filters.spec
    local picks = filters.mode == "picks"
    local cheapest = filters.mode == "cheapest"
    local upgradesOnly = picks or cheapest or filters.mode == "upgrades"
    local prefer = cheapest and cheaper or order
    local alternatives, pending = bagAlternatives(rows, spec)
    local bags = {}
    local function add(row, upgrade)
        local group = groups[row.slot]
        if not group then group = {}; groups[row.slot] = group end
        if not cheapest then group[#group + 1] = row end
        if upgrade then
            upgrades = upgrades + 1
            if not group.best or prefer(row, group.best) then group.best = row end
        end
    end
    for _, row in ipairs(rows) do
        if row.capacity then
            -- Only show the cheapest matching upgrade of each size.
            row.best, row.value = nil, nil
            local size = rows.bagSize
            row.gain = size and row.capacity - size
            row.percent = size and size > 0 and 100 * row.gain / size or nil
            if row.gain and row.gain > 0 and matches(row, filters) then
                local current = bags[row.capacity]
                if not current or order(row, current) then bags[row.capacity] = row end
            end
        else
            if row.gains then
                local slot = row.bothHands and "hands" or row.slot
                compareOwned(row, spec, alternatives[slot], rows.bagsPending or pending.all or pending[slot])
                row.best, row.value = nil, nil
            end
            local upgrade = row.usable and row.gain and row.gain > 0
            if (upgrade or not upgradesOnly) and matches(row, filters) then
                add(row, upgrade)
            end
        end
    end
    for _, row in pairs(bags) do add(row, true) end
    for _, slot in ipairs(gear.slots) do
        local group = groups[slot]
        if group and cheapest then
            results[#results + 1] = group.best
        elseif group then
            local best, value = group.best
            if best then
                best.best = true
                value = best
                for _, row in ipairs(group) do
                    if row.capacity or (row.usable and row.gain and row.gain >= best.gain * 0.25) then
                        local cost, lowest = row.price / row.gain, value.price / value.gain
                        if cost < lowest or (cost == lowest and order(row, value)) then value = row end
                    end
                end
                value.value = true
                if picks then
                    results[#results + 1] = best
                    if value ~= best then results[#results + 1] = value end
                end
            end
            if not picks then
                table.sort(group, order)
                for _, row in ipairs(group) do results[#results + 1] = row end
            end
        end
    end
    return results, upgrades
end
