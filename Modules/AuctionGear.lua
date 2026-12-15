local _, ns = ...
local gear = {}
ns.AuctionGear = gear

-- Rings and trinkets share a heading. The actual comparison is Blizzard's,
-- including its choice of a second weapon when changing hand configurations.
local slots = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CLOAK = 15,
    INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_WAIST = 6,
    INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_FINGER = 11, INVTYPE_TRINKET = 13,
    INVTYPE_WEAPON = 16, INVTYPE_WEAPONMAINHAND = 16, INVTYPE_2HWEAPON = 16,
    INVTYPE_WEAPONOFFHAND = 17, INVTYPE_HOLDABLE = 17, INVTYPE_SHIELD = 17,
    INVTYPE_RANGED = 18, INVTYPE_RANGEDRIGHT = 18, INVTYPE_THROWN = 18, INVTYPE_RELIC = 18,
}
gear.slots = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 13, 16, 17, 18 }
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

local function empty(slot)
    local exists = C_Item.DoesItemExist(ItemLocation:CreateFromEquipmentSlot(slot))
    return not issecretvalue(exists) and exists == false
end

local function emptySlot(slot)
    if slot == 17 then
        -- An empty off hand behind a two-hander is not a free slot.
        if not empty(17) then return false end
        local main = C_Item.GetItemLink(ItemLocation:CreateFromEquipmentSlot(16))
        if issecretvalue(main) or not main then return false end
        local loc = select(4, C_Item.GetItemInfoInstant(main))
        return not issecretvalue(loc) and (loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONMAINHAND")
    end
    if slot == 16 then return empty(16) and empty(17) end
    return empty(slot) or ((slot == 11 or slot == 13) and empty(slot + 1))
end

-- Some training and profession requirements only appear in red in the
-- native tooltip. Check both columns below the quality-colored item name.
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
    if not C_TooltipInfo or not C_TooltipInfo.GetHyperlink then return end
    local tip = C_TooltipInfo.GetHyperlink(link)
    if not issecretvalue(tip) and not tip then return nil, id end
    if not readable(tip) or not readable(tip.lines) then return end
    if #tip.lines < 2 then return nil, id end
    for i = 2, #tip.lines do
        local line = tip.lines[i]
        if not readable(line) then return end
        local left, right = red(line.leftText, line.leftColor), red(line.rightText, line.rightColor)
        if left == nil or right == nil then return end
        if left or right then return false end
    end
    return true
end

-- Keep all named offers searchable, but never infer a roll's stats from the
-- generic item ID. A second return value identifies data still loading.
local function evaluate(offer, class, level)
    local _, _, _, loc, icon = C_Item.GetItemInfoInstant(offer.id)
    if issecretvalue(loc) then return end
    if not loc then return nil, offer.id end
    if not slots[loc] then return end
    local row = { name = offer.name, price = offer.price, slot = slots[loc] }
    if number(icon) then row.icon = icon end
    local link = offer.link
    local cached = C_Item.IsItemDataCachedByID(offer.id)
    if issecretvalue(cached) then return row end
    if not cached then return row, offer.id end
    local name, _, quality, _, required = C_Item.GetItemInfo(link or offer.id)
    if issecretvalue(name) or issecretvalue(required) or issecretvalue(quality) then return row end
    if not name or name == RETRIEVING_ITEM_INFO then return row, offer.id end
    if number(quality) then row.quality = quality end
    if number(required) then row.level = required end
    if not link then return row end
    local base = C_Item.GetItemNameByID(offer.id)
    if ns.AuctionPrices.GearLinkName(base, link, name) ~= offer.name then return row end
    row.link = link
    local missing
    if row.level and row.level <= level then row.usable, missing = wearable(offer.id, link) end
    local candidate, pendingStats = ns.GearScore.ReadOffer(link)
    if not candidate then return row, pendingStats or missing end
    row.stats, row.dps = candidate.stats, candidate.dps
    if not row.usable then return row, missing end
    local gains = {}
    local changes, pending = ns.GearScore.CompareOffer(candidate, class, level, gains)
    if pending then return row, pending end
    if changes and changes.offHand then row.slot = 17 end
    if changes and changes.noComparison and emptySlot(row.slot) then
        ns.GearScore.ScoreEmpty(candidate, class, level, gains, row.slot == 17)
    end
    row.gains, row.changes = gains, changes
    return row
end

local job

-- Bag order and non-equipment loot cannot change Blizzard's hand pairing.
local function bagHands()
    local links = {}
    for bag = Enum.BagIndex.Backpack, Enum.BagIndex.Bag_4 do
        local size = ns.GetBagSize(bag)
        if not number(size) then return end
        for slot = 1, size do
            local link = C_Container.GetContainerItemLink(bag, slot)
            if issecretvalue(link) then return end
            if type(link) == "string" and link ~= "" then
                local loc = select(4, C_Item.GetItemInfoInstant(link))
                if issecretvalue(loc) or not loc then return end
                if loc ~= "INVTYPE_2HWEAPON" and (slots[loc] == 16 or slots[loc] == 17) then
                    links[#links + 1] = link
                end
            end
        end
    end
    table.sort(links)
    return table.concat(links, "\n")
end

function gear.BagsChanged()
    if not job then return end
    local current = bagHands()
    if current and job.bags == current then return end
    job.bags = current
    job.queue(job.hands)
end

function gear.ItemLoaded(id, success)
    if not job or not number(id) or issecretvalue(success) or success ~= true then return end
    if job.waiting[id] then job.queue(job.waiting[id]) end
end

function gear.Cancel()
    if job and job.timer then job.timer:Cancel() end
    if job and job.retry then job.retry:Cancel() end
    job = nil
end

-- Scoring never runs on the scan event. A session may have many thousands
-- of variants; limit both work per tick and the time spent on a slow item.
function gear.Evaluate(snapshot, class, level, onProgress, onDone)
    gear.Cancel()
    ns.GearScore.InvalidateEquipment()
    local state = { waiting = {}, hands = {}, bags = bagHands() }
    job = state
    local source, result, positions = snapshot.rows, {}, {}
    local missing, queue, queued = {}, {}, {}
    local cursor, initial = 1, true

    local function update(index)
        local offer = source[index]
        local row, need = evaluate(offer, class, level)
        local position = positions[index]
        if row then
            position = position or #result + 1
            positions[index], result[position] = position, row
            if row.slot == 16 or row.slot == 17 then state.hands[index] = true end
        elseif position then
            -- Do not leave an old gain visible while a bag item is loading.
            result[position] = { slot = result[position].slot, name = offer.name, price = offer.price }
        end

        -- Comparisons can be waiting for the equipped or paired item instead.
        local id = need
        if type(need) == "string" then id = C_Item.GetItemInfoInstant(need) end
        if not number(id) or id == 0 then id = nil end
        local previous = missing[index]
        if id == previous then return end
        if previous then
            local group = state.waiting[previous]
            group[index] = nil
            if not next(group) then state.waiting[previous] = nil end
        end
        missing[index] = id
        if not id then return end
        if state.waiting[id] then
            state.waiting[id][index] = true
        else
            state.waiting[id] = { [index] = true }
            C_Item.RequestLoadItemDataByID(need)
        end
    end

    local function step()
        if job ~= state then return end
        local started = debugprofilestop()
        for _ = 1, 100 do
            local index = table.remove(queue)
            if index then
                queued[index] = nil
            elseif cursor <= #source then
                index = cursor
                cursor = cursor + 1
            else
                break
            end
            update(index)
            if debugprofilestop() - started >= 4 then break end
        end
        if cursor <= #source or #queue > 0 then
            state.timer = C_Timer.NewTimer(0.01, step)
            if initial then onProgress(cursor - 1, #source) end
            return
        end
        state.timer = nil
        if initial and next(missing) then
            -- One fallback covers a missing notification. Later successful
            -- notifications still update just their rows while the list is open.
            state.retry = C_Timer.NewTimer(1, function()
                state.retry = nil
                if job == state then state.queue(missing) end
            end)
        end
        initial = false
        onDone(result, next(missing) ~= nil)
    end
    function state.queue(indices)
        for index in pairs(indices) do
            if not queued[index] then
                queued[index] = true
                queue[#queue + 1] = index
            end
        end
        if not state.timer and #queue > 0 then state.timer = C_Timer.NewTimer(0.05, step) end
    end
    state.timer = C_Timer.NewTimer(0, step)
end

local function amount(row, stat)
    if stat == "dps" then return row.dps end
    local stats = row.stats
    if not stats then return end
    if stat == "sp" or stat == "heal" then return stats.dmgheal or stats[stat] end
    return stats[stat]
end

local function matches(row, f, level)
    if f.mode == "future" and (not row.level or row.level <= level) then return false end
    if f.mode == "usable" and not row.usable then return false end
    if f.slot and row.slot ~= f.slot then return false end
    if f.name and not row.name:lower():find(f.name, 1, true) then return false end
    if f.price and row.price > f.price then return false end
    if f.quality and (not row.quality or row.quality < f.quality) then return false end
    if f.minLevel and (not row.level or row.level < f.minLevel) then return false end
    if f.maxLevel and (not row.level or row.level > f.maxLevel) then return false end
    if f.stat and (amount(row, f.stat) or 0) < (f.minimum or 1) then return false end
    return true
end

local function order(a, b)
    local left, right = a.gain or -math.huge, b.gain or -math.huge
    if left ~= right then return left > right end
    if a.price ~= b.price then return a.price < b.price end
    return a.name < b.name
end

-- Recompute both picks inside the filtered set. A nearly free but negligible
-- gain should not win over every meaningful upgrade for the slot.
function gear.Filter(rows, filters, level)
    local groups, results, upgrades = {}, {}, 0
    local spec = filters.spec
    local picks = filters.mode == "picks"
    for _, row in ipairs(rows) do
        row.gain = row.gains and row.gains[spec]
        row.best, row.value = nil, nil
        local upgrade = row.usable and row.gain and row.gain > 0
        if (upgrade or (not picks and filters.mode ~= "upgrades")) and matches(row, filters, level) then
            local group = groups[row.slot]
            if not group then group = {}; groups[row.slot] = group end
            group[#group + 1] = row
            if upgrade then
                upgrades = upgrades + 1
                if not group.best or order(row, group.best) then group.best = row end
            end
        end
    end
    for _, slot in ipairs(gear.slots) do
        local group = groups[slot]
        if group then
            local best = group.best
            if best then
                best.best = true
                local value = best
                for _, row in ipairs(group) do
                    if row.gain and row.gain >= best.gain * 0.25 then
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
