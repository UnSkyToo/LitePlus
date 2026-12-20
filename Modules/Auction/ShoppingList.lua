local _, ns = ...
local list = {}
ns.ShoppingList = list

local characters, current

local function readable(value)
    return not issecretvalue(value) and type(value) == "table" and canaccesstable(value)
end

local function count(value)
    return not issecretvalue(value) and type(value) == "number" and value >= 0 and value <= 2147483647 and value % 1 == 0
end

local function positive(value)
    return count(value) and value > 0
end

local function validName(value)
    return not issecretvalue(value) and type(value) == "string" and value:find("%S") and not value:find("[|%c]")
end

local function planKey(plan)
    return plan.recipeID .. ":" .. (plan.level or 0)
end

-- Keep only fixed, reproducible batches. A recipe can require the same item in
-- more than one slot. Price all of those units together, even in comparisons.
local function copyPlan(plan, crafts)
    if not readable(plan) or not positive(plan.recipeID) or issecretvalue(plan.level)
        or (plan.level ~= nil and not positive(plan.level)) or not positive(plan.id) or not validName(plan.name)
        or not positive(plan.low) or not positive(plan.high) or plan.low ~= plan.high
        or not positive(plan.crafts) or not readable(plan.materials) then return end
    crafts = crafts or plan.crafts
    if not count(crafts * plan.low) then return end
    local inputs, materials, length = {}, {}, 0
    for index in pairs(plan.materials) do
        if not positive(index) then return end
        length = length + 1
    end
    if length == 0 then return end
    for index = 1, length do
        local part = plan.materials[index]
        if not readable(part) or not positive(part.id) or not positive(part.quantity)
            or issecretvalue(part.name) or (part.name ~= nil and not validName(part.name)) then return end
        local input = inputs[part.id]
        if not input then
            input = { id = part.id, quantity = 0 }
            inputs[part.id] = input
            materials[#materials + 1] = input
        end
        input.name = input.name or part.name
        input.quantity = input.quantity + part.quantity
        if not count(input.quantity * crafts) then return end
    end
    return { recipeID = plan.recipeID, level = plan.level, id = plan.id, name = plan.name,
        low = plan.low, high = plan.high, crafts = crafts, materials = materials }
end

local function ordered(a, b)
    if a.recipeID == b.recipeID then return (a.level or 0) < (b.level or 0) end
    return a.recipeID < b.recipeID
end

local function getItem(state, id)
    local item = state.items[id]
    if not item then
        item = { id = id, once = 0, keep = 0, pending = 0, reserved = 0 }
        state.items[id], state.tracked[id] = item, true
    end
    return item
end

local function reserve(state, plan, part, quantity)
    local item = getItem(state, part.id)
    item.inPlan = true
    item.name = item.name or part.name
    -- Track both alternatives for pricing. Only the chosen one adds demand.
    if quantity == 0 then return end
    item.sources = item.sources or {}
    item.sources[#item.sources + 1] = plan
    item.reserved = item.reserved + quantity
end

local function validLimit(price)
    return not issecretvalue(price) and (price == nil or (type(price) == "number" and price >= 0
        and price <= 99999999999 and price % 1 == 0))
end

-- Build a read-only index for the active character. Never rewrite other
-- characters or discard unrecognized saved records on login.
function list.GetState()
    if not characters then return end
    local guid = UnitGUID("player")
    if issecretvalue(guid) or type(guid) ~= "string" or guid == "" then return end
    if current and current.guid == guid then return current end
    local db = readable(characters[guid]) and characters[guid] or {}
    local state = { guid = guid, db = db, items = {}, plans = {}, byKey = {}, tracked = {} }
    if readable(db.plans) then
        for key, saved in pairs(db.plans) do
            local plan = copyPlan(saved)
            if plan and not issecretvalue(key) and key == planKey(plan) and not issecretvalue(saved.buy)
                and (saved.buy == nil or type(saved.buy) == "boolean") then
                plan.key, plan.buy = key, saved.buy == true
                state.plans[#state.plans + 1], state.byKey[key] = plan, plan
            end
        end
        table.sort(state.plans, ordered)
        for _, plan in ipairs(state.plans) do
            reserve(state, plan, plan, plan.buy and plan.low * plan.crafts or 0)
            for _, part in ipairs(plan.materials) do
                reserve(state, plan, part, plan.buy and 0 or part.quantity * plan.crafts)
            end
        end
    end
    if readable(db.items) then
        for id, saved in pairs(db.items) do
            if positive(id) and readable(saved) then
                local once = count(saved.once) and saved.once or 0
                local keep = count(saved.keep) and saved.keep or 0
                local pending = count(saved.pending) and saved.pending or 0
                if once + keep + pending > 0 or state.tracked[id] then
                    local item = getItem(state, id)
                    item.once, item.keep, item.pending = once, keep, pending
                    item.reserved = item.reserved + once + keep
                    if validLimit(saved.limit) then item.limit = saved.limit end
                end
            end
        end
    end
    current = state
    return state
end

function list.Initialize(saved)
    if not readable(saved.shoppingList) then saved.shoppingList = {} end
    characters, current = saved.shoppingList, nil
end

function list.GetTrackedItems()
    local state = list.GetState()
    return state and state.tracked or {}
end

function list.GetReserved(id)
    local state = list.GetState()
    if not state or not positive(id) then return end
    return state.items[id] and state.items[id].reserved or 0
end

function list.GetKeep(id)
    local state = list.GetState()
    if not state or not positive(id) then return end
    return state.items[id] and state.items[id].keep or 0
end

local function save(state, group, key, value)
    local db = state.db
    if not readable(db[group]) then db[group] = {} end
    db[group][key] = value
    characters[state.guid], current = db, nil
    ns.AuctionMarket.SyncTracked()
    ns.AuctionHelper.RefreshPage()
    if ns.ShoppingTracker then ns.ShoppingTracker.Refresh() end
    return true
end

function list.SetItem(id, once, keep, pending, limit)
    local state = list.GetState()
    if not state or not positive(id) or not count(once) or not count(keep) or not count(pending)
        or not validLimit(limit) then return false end
    local item = state.items[id]
    if not item and once + keep == 0 then return false end
    local record
    if once + keep + pending > 0 or (limit and item and item.inPlan) then
        record = { once = once, keep = keep, pending = pending, limit = limit }
    end
    return save(state, "items", id, record)
end

function list.SetKeep(id, quantity)
    local state = list.GetState()
    if not state or not positive(id) or not count(quantity) then return false end
    local item = state.items[id]
    if not item then
        if quantity == 0 then return true end
        return list.SetItem(id, 0, quantity, 0)
    end
    return list.SetItem(id, item.once, quantity, item.pending, item.limit)
end

function list.AddPlan(plan)
    local state = list.GetState()
    local copy = state and copyPlan(plan)
    if not copy then return false end
    local key = planKey(copy)
    local old = state.byKey[key]
    copy.buy = old and old.buy or false
    return save(state, "plans", key, copy)
end

local function owner(plan)
    local state = list.GetState()
    if state and readable(plan) and not issecretvalue(plan.key) and state.byKey[plan.key] == plan then return state end
end

function list.UpdatePlan(plan, crafts, buy)
    local state = owner(plan)
    if not state or not positive(crafts) or issecretvalue(buy) or type(buy) ~= "boolean" then return false end
    local copy = copyPlan(plan, crafts)
    if not copy then return false end
    copy.buy = buy
    return save(state, "plans", plan.key, copy)
end

function list.RemovePlan(plan)
    local state = owner(plan)
    if not state then return false end
    return save(state, "plans", plan.key, nil)
end

local function emptyBag(bag)
    if bag == Enum.BagIndex.Backpack then return false end
    if bag == Enum.BagIndex.Keyring then return true end
    local slot = C_Container.ContainerIDToInventoryID(bag)
    if not positive(slot) then return false end
    local equipped = C_Item.DoesItemExist(ItemLocation:CreateFromEquipmentSlot(slot))
    return not issecretvalue(equipped) and equipped == false
end

-- The saved inventory can be stale or disabled. A missing occupied slot or
-- zero capacity on an equipped bag invalidates the entire live count.
function list.ReadBags()
    local counts = {}
    for _, bag in ipairs(ns.CarriedBagIDs) do
        local slots = ns.GetBagSize(bag)
        if not count(slots) or (slots == 0 and not emptyBag(bag)) then return end
        for slot = 1, slots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if issecretvalue(info) then return end
            if info then
                if not readable(info) or not positive(info.itemID) or not positive(info.stackCount) then return end
                counts[info.itemID] = (counts[info.itemID] or 0) + info.stackCount
            else
                local occupied = C_Container.HasContainerItem(bag, slot)
                if issecretvalue(occupied) or occupied ~= false then return end
            end
        end
    end
    return counts
end

-- Equipped bags can finish loading after the last BAG_UPDATE_DELAYED.
-- Each visible view owns its retry and cancels it on a new read or close.
function list.ReadBagsWithRetry(onReady)
    local counts = list.ReadBags()
    if counts then return counts end
    local timer
    timer = C_Timer.NewTicker(0.5, function()
        if InCombatLockdown() then timer:Cancel(); return end
        local updated = list.ReadBags()
        if updated then
            timer:Cancel()
            onReady(updated)
        end
    end, 8)
    return nil, timer
end

local function missing(row, demand)
    if row.have then return math.max(0, demand - row.have - row.item.pending) end
end

-- Merchant and portable views need the same deficits without any market data.
function list.Quantities(state, counts)
    local rows = {}
    for id, item in pairs(state.items) do
        local row = { item = item, have = counts and (counts[id] or 0) }
        row.need = missing(row, item.reserved)
        rows[id] = row
    end
    return rows
end

-- A comparison prices the entire batch on its own. Cash, in contrast, uses
-- each carried item and each price tier once, in a stable order across plans.
local function allocate(row, amount)
    if not row.have then return end
    local previous = missing(row, row.used)
    row.used = row.used + amount
    local needed = missing(row, row.used)
    if needed == 0 then return 0 end
    local before = ns.AuctionMarket.Cost(row.item.id, previous, row.item.limit)
    local after = ns.AuctionMarket.Cost(row.item.id, needed, row.item.limit)
    if before and after then return after - before end
end

function list.Summary(state, counts, includePlans)
    local rows, plans, total = list.Quantities(state, counts), {}, counts and 0
    for id, row in pairs(rows) do
        local item = row.item
        row.used = item.once + item.keep
        -- Cost(0) doesn't include tiers. The editor still shows them for
        -- met targets and alternative ingredients, without charging for one.
        local quantity = row.need and row.need > 0 and row.need or 1
        local cost, covered, subtotal, levels, stamp = ns.AuctionMarket.Cost(id, quantity, item.limit)
        row.levels, row.stamp = levels, stamp
        if row.need == 0 then row.cost = 0
        elseif row.need then row.cost, row.covered, row.subtotal = cost, covered, subtotal end
        if item.reserved > 0 then total = total and row.cost and total + row.cost end
    end
    if includePlans then
        for _, plan in ipairs(state.plans) do
            local output = plan.low * plan.crafts
            local row = { plan = plan, output = output, materials = 0, cash = 0 }
            row.product = ns.AuctionMarket.Cost(plan.id, output)
            for _, part in ipairs(plan.materials) do
                local quantity = part.quantity * plan.crafts
                local cost = ns.AuctionMarket.Cost(part.id, quantity)
                row.materials = row.materials and cost and row.materials + cost
                if not plan.buy then
                    local cash = allocate(rows[part.id], quantity)
                    row.cash = row.cash and cash and row.cash + cash
                end
            end
            if plan.buy then row.cash = allocate(rows[plan.id], output) end
            plans[#plans + 1] = row
        end
    end
    return rows, plans, total
end
