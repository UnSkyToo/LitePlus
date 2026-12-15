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
    if not link then return nil, id end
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
local function evaluate(offer, class, level, carried)
    local _, _, subtype, loc, icon, classID, subID = C_Item.GetItemInfoInstant(offer.id)
    if issecretvalue(loc) then return end
    if not loc then return nil, offer.id end
    local hand = gearScore.hands[loc]
    local slot = hand and hand.slot or slots[loc]
    if not slot then return end
    local row = { name = offer.name, price = offer.price, slot = slot, hand = hand }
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
    if carried and not row.usable then return row, missing end
    local candidate, pendingStats = gearScore.ReadOffer(link)
    if not candidate then return row, pendingStats or missing end
    row.stats, row.dps = candidate.stats, candidate.dps
    if not row.usable and not (row.future and row.level <= 60) then return row, missing end
    -- Forecast both sides with the same weights, without asserting future eligibility.
    local scoreLevel = row.future and row.level or level
    local gains = {}
    local changes, pending = gearScore.CompareOffer(candidate, class, scoreLevel, gains, slot, row.future, carried)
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

-- False is an empty bag slot. If the link is still loading, use the ID only
-- to identify the affected slot and wait for the actual roll.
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
        if not hasLink then return false end
        id = linkItemID(link)
        if not id or id == 0 then return end
    end
    local loc = select(4, C_Item.GetItemInfoInstant(id))
    if not issecretvalue(loc) then return id, loc end
end

-- Full links retain random attributes. Only carried items can be verified
-- here; the inventory module's bank counts do not identify individual rolls.
local function bagGear()
    local items, hands, incomplete = {}, {}, false
    for bag = Enum.BagIndex.Backpack, Enum.BagIndex.Bag_4 do
        local size = ns.GetBagSize(bag)
        if not number(size) then incomplete, size = true, 0 end
        for slot = 1, size do
            local id, loc, link = bagItem(bag, slot)
            local hand = gearScore.hands[loc]
            if id == nil then
                incomplete = true
            elseif id and (not loc or hand or slots[loc]) then
                items[link or "pending:" .. id] = { id = id, link = link }
                if link and hand and not hand.twoHanded then
                    hands[#hands + 1] = link
                end
            end
        end
    end
    table.sort(hands)
    return items, table.concat(hands, "\n"), incomplete
end

function gear.BagsChanged()
    if not job then return end
    local current, hands, incomplete = bagGear()
    local statusChanged = incomplete ~= job.incomplete
    local changed = {}
    for link in pairs(job.bags) do
        if not current[link] then changed[link] = true end
    end
    for link in pairs(current) do
        if not job.bags[link] then changed[link] = true end
    end
    job.bags, job.incomplete = current, incomplete
    if hands ~= job.partners then
        job.partners = hands
        job.refreshHands = true
    end
    job.queue(changed, statusChanged or job.refreshHands)
end

local function deferCheck(state, group)
    group.retryAt = GetTime() + 1
    state.checkPending = true
end

function gear.ItemLoaded(id, success)
    if not job or not number(id) or issecretvalue(success) or success ~= true then return end
    -- The bag link can appear just after the notification. Read the bags once
    -- in the next batch, even if several items finish loading together.
    if job.incomplete or job.bags["pending:" .. id] then job.refreshBags = true end
    local group = job.waiting[id]
    if group then
        -- A success can precede usable metadata. Give this ID one last check
        -- after the notification, even if an older timer is about to fire.
        if not group.notified then
            group.notified = true
            deferCheck(job, group)
        end
        job.queueGroup(group)
    elseif job.refreshBags then
        job.queue({}, true)
    end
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
    gearScore.InvalidateEquipment()
    local bags, partners, incomplete = bagGear()
    local state = { waiting = {}, hands = {}, bags = bags, partners = partners, incomplete = incomplete }
    job = state
    local source, result, positions = snapshot.rows, { owned = {}, kinds = {} }, {}
    local missing, queue, queued = {}, {}, {}
    local cursor, initial, lastIncomplete = 1, true, incomplete

    -- One timer serves all outstanding IDs. Consuming a deadline never
    -- requests the item again or schedules another check for the same load.
    local function recheck()
        state.retry = nil
        if job ~= state then return end
        local now, nextAt = GetTime()
        local checkBags = state.incomplete
        for id, group in pairs(state.waiting) do
            local due = group.retryAt
            if due and due <= now then
                group.retryAt = nil
                if state.bags["pending:" .. id] then checkBags = true end
                state.queueGroup(group, id)
            elseif due and (not nextAt or due < nextAt) then
                nextAt = due
            end
        end
        if checkBags then gear.BagsChanged() end
        if nextAt then state.retry = C_Timer.NewTimer(nextAt - now, recheck) end
    end

    local function update(index)
        -- Bag links and numeric auction indices share the bounded work queue.
        local carried = type(index) == "string"
        local offer = carried and state.bags[index] or source[index]
        local row, need
        if offer then row, need = evaluate(offer, class, level, carried) end
        if row and row.hand then state.hands[index] = true
        elseif not offer then state.hands[index] = nil end
        local position = positions[index]
        if carried then
            if row then row.pending = need ~= nil end
            result.owned[index] = row
        elseif row then
            position = position or #result + 1
            positions[index], result[position] = position, row
            if row.kind then result.kinds[row.kind] = true end
        elseif position then
            -- Do not leave an old gain visible while a bag item is loading.
            result[position] = { slot = result[position].slot, name = offer.name, price = offer.price }
        end

        -- Comparisons can be waiting for the equipped or paired item instead.
        local id = need
        if type(need) == "string" then
            id = C_Item.GetItemInfoInstant(need)
            if not issecretvalue(id) and (not id or id == 0) then
                id = linkItemID(need)
                need = id
            end
        end
        if not number(id) or id == 0 then id = nil end
        local previous = missing[index]
        if id == previous then return end
        if previous then
            local rows = state.waiting[previous].rows
            rows[index] = nil
            if not next(rows) then state.waiting[previous] = nil end
        end
        missing[index] = id
        if not id then return end
        local group = state.waiting[id]
        local first = not group
        if first then
            group = { rows = {} }
            state.waiting[id] = group
            deferCheck(state, group)
        end
        group.rows[index] = true
        if carried and offer.link and row and row.hand and not row.hand.twoHanded then group.partner = true end
        if first then C_Item.RequestLoadItemDataByID(need) end
    end

    local function step()
        if job ~= state then return end
        if state.refreshBags then
            state.refreshBags = nil
            gear.BagsChanged()
            -- An unidentified slot can get unrelated load events. Do not
            -- refilter the auction list if the bag contents and status match.
            if not initial and #queue == 0 and not state.refreshHands and state.incomplete == lastIncomplete then
                state.timer = nil
                return
            end
        end
        -- Merge pairing changes with direct dependencies before scoring. A
        -- weapon waiting on its chosen partner must enter this batch only once.
        if state.refreshHands then
            state.refreshHands = nil
            state.queue(state.hands)
        end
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
        if not state.retry and ((state.checkPending and next(state.waiting)) or (initial and state.incomplete)) then
            state.retry = C_Timer.NewTimer(1, recheck)
        end
        state.checkPending = nil
        initial, lastIncomplete = false, state.incomplete
        onDone(result, state.incomplete or next(missing) ~= nil)
    end
    function state.queue(indices, refresh)
        for index in pairs(indices) do
            if not queued[index] then
                queued[index] = true
                queue[#queue + 1] = index
            end
        end
        if not state.timer and (#queue > 0 or refresh) then state.timer = C_Timer.NewTimer(0.05, step) end
    end
    function state.queueGroup(group, retryID)
        if group.partner then
            -- A timer can fire while the partner is still uncached. Only its
            -- direct dependents need that check until the load completes.
            local ready = not retryID or C_Item.IsItemDataCachedByID(retryID)
            if not issecretvalue(ready) and ready then state.refreshHands = true end
        end
        state.queue(group.rows)
    end
    state.timer = C_Timer.NewTimer(0, step)
    state.queue(state.bags)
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
    if f.kind and row.kind ~= f.kind then return false end
    if f.name and not row.name:lower():find(f.name, 1, true) then return false end
    if f.price and row.price > f.price then return false end
    if f.minGain and f.minGain > 0 then
        -- A positive upgrade into an empty or zero-score slot has no percentage.
        if not row.gain or row.gain <= 0 or (row.percent and row.percent + 1e-9 < f.minGain) then return false end
    end
    if f.quality and (not row.quality or row.quality < f.quality) then return false end
    if f.minLevel and (not row.level or row.level < f.minLevel) then return false end
    if f.maxLevel and (not row.level or row.level > f.maxLevel) then return false end
    if f.stat and (amount(row, f.stat) or 0) < (f.minimum or 1) then return false end
    return true
end

local function isUpgrade(row)
    return row.usable and row.gain and row.gain > 0 or false
end

local function forecastLevel(row)
    return row.future and row.level or 0
end

local function rank(a, b)
    -- In All gear, keep today's upgrades ahead of estimates.
    local currentA, currentB = isUpgrade(a), isUpgrade(b)
    if currentA ~= currentB then return currentA end
    local left, right = a.gain or -math.huge, b.gain or -math.huge
    if left ~= right then return left > right end
    if a.price ~= b.price then return a.price < b.price end
    local levelA, levelB = forecastLevel(a), forecastLevel(b)
    if levelA ~= levelB then return levelA < levelB end
    return a.name < b.name
end

local function order(a, b)
    local levelA, levelB = forecastLevel(a), forecastLevel(b)
    if levelA ~= levelB then return levelA < levelB end
    return rank(a, b)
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
        if row.pending then pending[slot] = true end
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
    row.gain = row.gains and row.gains[spec]
    row.percent = row.changes and row.changes[spec]
    row.alternative = nil
    if not row.usable or not row.gain then return end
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

-- In descending gain order, a weaker upgrade must improve the cost per
-- point. Future estimates are comparable only at the same required level.
local function appendGroup(group, filters, results, value)
    local limit = filters.limit or #group
    -- Select by gain first, then display the retained forecasts in level order.
    local capped = #group > limit
    table.sort(group, capped and rank or order)
    local count, cheapest = 0, {}
    local selected = capped and {} or results
    for _, row in ipairs(group) do
        if count >= limit then break end
        local level = forecastLevel(row)
        local cost = row.gain and row.gain > 0 and row.price / row.gain
        if not filters.hideWorse or not cost or cost < (cheapest[level] or math.huge) then
            if cost then cheapest[level] = cost end
            -- Reserve one of the available places for the value pick.
            local chosen = limit > 1 and count == limit - 1 and value or row
            selected[#selected + 1] = chosen
            if chosen == value then value = nil end
            count = count + 1
        end
    end
    if capped then
        table.sort(selected, order)
        for _, row in ipairs(selected) do results[#results + 1] = row end
    end
end

-- Recompute both picks inside the filtered set. A nearly free but negligible
-- gain should not win over every meaningful upgrade for the slot.
function gear.Filter(rows, filters, level)
    local groups, results, upgrades = {}, {}, 0
    local spec = filters.spec
    local picks = filters.mode == "picks"
    local alternatives, pending = bagAlternatives(rows, spec)
    for _, row in ipairs(rows) do
        local slot = row.bothHands and "hands" or row.slot
        compareOwned(row, spec, alternatives[slot], pending[slot])
        row.best, row.value = nil, nil
        local upgrade = isUpgrade(row)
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
            local best, value = group.best
            if best then
                best.best = true
                value = best
                for _, row in ipairs(group) do
                    if row.usable and row.gain and row.gain >= best.gain * 0.25 then
                        local cost, lowest = row.price / row.gain, value.price / value.gain
                        if cost < lowest or (cost == lowest and order(row, value)) then value = row end
                    end
                end
                value.value = true
                if picks then
                    results[#results + 1] = best
                    if value ~= best and filters.limit ~= 1 then results[#results + 1] = value end
                end
            end
            if not picks then appendGroup(group, filters, results, value) end
        end
    end
    return results, upgrades
end
