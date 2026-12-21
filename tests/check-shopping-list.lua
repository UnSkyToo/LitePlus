-- Run from the repository root with Lua 5.1. Pass enUS for the English page.
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")
local locale = arg[1] or "zhCN"
local guid, enabled, shopping, combat, scanning = nil, true, true, false, false
local cursor, cursorID, scans, searches, refreshes = nil, nil, 0, 0, 0
function GetLocale() return locale end
function UnitGUID(unit) assert(unit == "player"); return guid end
function InCombatLockdown() return combat end
function GetMoneyString(value)
    assert(value >= 0 and value % 1 == 0)
    return value .. "c"
end
function date(_, stamp) return "T" .. stamp end
function GetCursorInfo() return cursor, cursorID end
function ClearCursor() assert(not combat); cursor, cursorID = nil, nil end
function GetKeyRingSize() return 0 end

local sizes, occupied = { [0] = 4, 0, 1, 0, 0, 2 }, {}
local linen = { itemID = 10, stackCount = 2 }
local bags = {
    [0] = { linen, { itemID = 20, stackCount = 1 } },
    [2] = { { itemID = 10, stackCount = 1 } },
    [5] = { { itemID = 10, stackCount = 2 } },
}
local names = { [10] = "Linen", [20] = "Bolt", [30] = "Bandage", [40] = "Silk" }
local loaded, unknownSlot = {}, false
ItemLocation = { CreateFromEquipmentSlot = function(_, slot) return { id = slot - 20 } end }
C_Container = {
    ContainerIDToInventoryID = function(bag) return bag + 20 end,
    GetContainerNumSlots = function(bag)
        assert(not combat and bag >= 0 and bag <= 5)
        if bag == 0 then scans = scans + 1 end
        return sizes[bag]
    end,
    GetContainerItemInfo = function(bag, slot) return bags[bag][slot] end,
    HasContainerItem = function(bag, slot)
        if bag == 5 and slot == 2 then return unknownSlot end
        return false
    end,
}
C_Item = {
    DoesItemExist = function(location) return occupied[location.id] or false end,
    DoesItemExistByID = function(id) return id ~= 999 end,
    GetItemNameByID = function(id) return names[id] end,
    GetItemIconByID = function(id) return id end,
    RequestLoadItemDataByID = function(id) loaded[id] = (loaded[id] or 0) + 1 end,
}
C_AuctionHouse = setmetatable({}, { __index = function() error("shopping must not issue auction requests") end })

local widget = mock.methods
widget.ClearAllPoints, widget.SetFocus = noop, noop
function widget:SetPoint(point, x, y)
    if point == "TOPLEFT" then self.left, self.top = x, -y end
end
function widget:SetWidth(width) self.width = width end
function widget:SetJustifyH(align) self.align = align end
function widget:click() assert(self.shown and self.enabled ~= false); self.scripts.OnClick(self) end
function widget:toggle() self:SetChecked(not self:GetChecked()); self:click() end
GameTooltip = CreateFrame("GameTooltip")
function GameTooltip:IsForbidden() return false end
function GameTooltip:IsOwned(row) return self.owner == row end
function GameTooltip:SetOwner(row) self.owner = row end
function GameTooltip:SetItemByID(id) self.id = id end
function GameTooltip:Hide() self.owner = nil end

local ns = { Inventory = { IsEnabled = function() return false end } }
loadAddon(ns, "Core", "Locales", "AuctionMarket", "AuctionRefresh", "AuctionQuotes", "AuctionSearch",
    "AuctionPrices", "AuctionHelper", "ShoppingList", "ShoppingFinder")
local list, finder, market, L = ns.ShoppingList, ns.ShoppingFinder, ns.AuctionMarket, ns.L
local quotes, serial = { [10] = { price = 7, updated = 42 } }, 0
ns.AuctionPrices.GetShoppingList = function() return shopping end
ns.AuctionPrices.IsEnabled = function() return enabled end
ns.AuctionPrices.GetPrice = function(id) return quotes[id] end
ns.AuctionHelper.RefreshPage = function(changed)
    refreshes = refreshes + 1
    finder.Refresh(scanning, changed)
end
local search
ns.AuctionHelper.Search = function(name, hint)
    assert(not combat and not scanning and hint == LitePlusShoppingFinder.hint)
    searches, search = searches + 1, name
end

local function publish(id, ...)
    local entries, changed = assert(market.BeginSearch(id)), {}
    for _, level in ipairs({ ... }) do market.Add(entries, level[1], level[2]) end
    serial = serial + 1
    market.FinishSearch(id, { market = "here", stamp = 99, serial = serial }, entries, next(entries) ~= nil, changed)
    finder.Refresh(scanning, changed)
end

local function bolt()
    return { recipeID = 101, id = 20, name = "Bolt", low = 2, high = 2, crafts = 2,
        materials = { { id = 10, quantity = 1 }, { id = 10, name = "Linen", quantity = 2 } } }
end
local bandage = { recipeID = 202, id = 30, name = "Bandage", low = 1, high = 1, crafts = 3,
    materials = { { id = 10, quantity = 2 } } }
local saved = { inventory = { enabled = false, characters = { A = { bags = { [0] = { [10] = 1000 } } } } },
    shoppingList = { B = { items = { [10] = { keep = 8, once = "invalid", limit = -1 }, bad = 8, [99] = false },
        plans = { ["202:0"] = {}, [5] = false, ["101:3"] = bolt() } } } }
list.Initialize(saved)
market.Select("here")
assert(not list.GetReserved(10) and not list.GetKeep(10) and not list.SetKeep(10, 1) and not list.AddPlan(bolt()))
guid = secret
assert(not list.GetReserved(10) and not next(list.GetTrackedItems()))
guid = "A"
assert(list.GetReserved(10) == 0 and list.GetKeep(10) == 0)
for _, invalid in ipairs({ -1, 1.5, math.huge, 0/0, false, "1", secret }) do
    local bad = bolt()
    bad.crafts = invalid
    assert(not list.AddPlan(bad) and not list.SetKeep(10, invalid))
end
for _, field in ipairs({ "id", "recipeID", "low", "high", "crafts", "materials", "name", "level" }) do
    local bad = bolt()
    bad[field] = secret
    assert(not list.AddPlan(bad))
end
local bad = bolt()
bad.high = 3
assert(not list.AddPlan(bad))
bad.high, bad.materials[1] = 2, nil
assert(not list.AddPlan(bad) and not list.AddPlan({}) and not list.AddPlan(secret))
bad.materials[1] = { id = 10, quantity = secret }
assert(not list.AddPlan(bad) and not list.SetKeep(secret, 1) and not list.RemovePlan(nil))
assert(not list.UpdatePlan(secret, 1, true) and not list.SetItem(10, 0, 0, 4) and refreshes == 0)

-- Different ranks coexist. Resubmission replaces a single plan and does not
-- retain the profession module's mutable input tables.
local recipe = bolt()
assert(list.AddPlan(bandage) and list.AddPlan(recipe))
recipe.crafts, recipe.materials[1].quantity = 7, 99
assert(list.GetReserved(10) == 12)
local rank = bolt()
rank.level = 1
assert(list.AddPlan(rank) and list.GetReserved(10) == 18)
rank.crafts = 1
assert(list.AddPlan(rank) and list.GetReserved(10) == 15)
assert(list.RemovePlan(list.GetState().plans[2]) and list.GetReserved(10) == 12)
assert(list.SetItem(10, 2, 0, 2) and list.SetKeep(10, 3) and list.GetReserved(10) == 17)
assert(list.GetKeep(10) == 3 and list.GetReserved(20) == 0)
local tracked = list.GetTrackedItems()
assert(tracked[10] and tracked[20] and tracked[30] and not tracked["10"])
local counts = assert(list.ReadBags())
assert(counts[10] == 5 and counts[20] == 1)
local function summary() return list.Summary(list.GetState(), counts, true) end
local rows, plans, total = summary()
assert(rows[10].need == 10 and not total and not plans[1].cash, "a quote cannot replace missing depth")
publish(10, { 20, 4 }, { 10, 3 }, { 50, 1 }, { 30, 12 })
publish(20, { 100, 4 })
publish(30, { 77, 3 })
rows, plans, total = summary()
assert(rows[10].have == 5 and rows[10].need == 10 and total == 200)
assert(plans[1].materials == 90 and plans[1].product == 400 and plans[1].cash == 50)
assert(plans[2].materials == 90 and plans[2].product == 231 and plans[2].cash == 150)
assert(plans[1].cash + plans[2].cash == total, "use 5 carried and 2 pending units only once")
assert(list.SetItem(10, 2, 3, 2, 20))
rows, plans, total = summary()
assert(not total and rows[10].covered == 7 and rows[10].subtotal == 110)
assert(plans[1].cash == 50 and not plans[2].cash and plans[2].materials == 90)
assert(list.UpdatePlan(plans[1].plan, 2, true))
assert(list.AddPlan(bolt()) and list.GetReserved(10) == 11 and list.GetReserved(20) == 4)
rows, plans, total = summary()
assert(total == 350 and plans[1].cash == 300 and plans[2].cash == 50 and plans[1].plan.buy)
assert(list.GetTrackedItems()[10] and list.GetTrackedItems()[20])
assert(list.UpdatePlan(plans[1].plan, 2, false))
rows, plans, total = list.Summary(list.GetState(), nil, true)
assert(not rows[10].need and not rows[10].have and not total and not rows[10].cost)
assert(not plans[1].cash and not plans[2].cash and plans[1].materials == 90)
local stale = plans[1].plan
guid = "B"
assert(list.GetKeep(10) == 8 and list.GetReserved(10) == 8 and not list.RemovePlan(stale))
assert(list.SetKeep(10, 0) and list.GetReserved(10) == 0)
guid = "A"
list.Initialize(saved)
market.SyncTracked()
assert(list.GetReserved(10) == 17 and list.GetState().items[10].pending == 2)
print("PASS: fixed batches, shared material allocation, limits, pending stock and isolated characters")

local parent = CreateFrame("Frame")
local function open()
    finder.Show(parent)
    finder.Refresh(scanning)
end
local function contains(widget, value)
    assert(widget.text:find(value, 1, true), "missing " .. value .. " in " .. widget.text)
end
open()
local ui = LitePlusShoppingFinder
local edit, recipeEdit, line = ui.edit, ui.recipe, ui.rows[1]
local hint, pending, refresh = ui.hint, ui.editHint, ui.refresh
assert(refresh.top == 0 and refresh.top == ui.items.top and refresh.left + refresh.width == 772
    and refresh.top + refresh.height < ui.headers[1].top, "refresh belongs at the right of the item controls")
assert(mock.estimateTextWidth(L.REFRESH_PROGRESS:format(1000, 1000)) + 24 <= refresh.width)
do
    local missing, searchHint
    for _, frame in ipairs(mock.frames) do
        if frame.parent == ui.missing and frame.text == L.SHOP_MISSING_ONLY then missing = frame end
        if frame.parent == ui and frame.text == L.SHOP_SEARCH then searchHint = frame end
    end
    assert(ui.missing.left + missing.left + missing.width < refresh.left)
    local last = ui.rows[#ui.rows]
    assert(last.top + last.height < ui.total.top and ui.total.top + 16 < searchHint.top
        and searchHint.top + 16 < edit.top and searchHint.top + 16 < recipeEdit.top)
    assert(ui.total.left + ui.total.width < ui.prev.left and searchHint.left + searchHint.width < ui.prev.left
        and mock.estimateTextWidth(L.SHOP_SEARCH) <= searchHint.width, "total and search hint must fit beside paging")
end
assert(14 + hint.left >= 173 + 6 and hint.left + hint.width <= 772 - 6 and hint.align == "RIGHT"
    and hint.top + 16 <= 472, "footer must leave native money visible")
assert(edit.top + edit.prev.top + edit.prev.height < pending.top and pending.top + 16 + 4 <= hint.top,
    "editor guidance must fit between the tier controls and status")
for _, text in ipairs({ L.SHOP_EDIT_HINT, L.SHOP_PLAN_EDIT_HINT, L.SHOP_INVALID, L.SHOP_WAIT, L.SHOP_BAD_CRAFTS,
    L.SHOP_NAME_WAIT, L.FINDER_AWAY }) do
    assert(mock.estimateTextWidth(text) <= hint.width, text)
end
for _, text in ipairs({ L.SHOP_PENDING_HINT, L.SHOP_ORDER }) do
    assert(mock.estimateTextWidth(L.SHOP_OFF_PAGE .. "    " .. text) <= pending.width, text)
end
local created, read = #mock.frames, scans
open()
assert(scans == read and #mock.frames == created and ui.events.BAG_UPDATE_DELAYED and ui.events.BAG_CONTAINER_UPDATE)
assert(line.entry.id == 10 and line.cells[2].text == "17" and line.cells[3].text == "5")
assert(line.cells[4].text == "2" and line.cells[5].text == "10" and line.cells[6].text == L.SHOP_OLD)
contains(ui.total, L.AUCTION_UNKNOWN)
contains(edit.reference, "T42")
assert(edit.source.text == L.SHOP_NO_TIERS and pending.text == L.SHOP_PENDING_HINT)
assert(line.accent.shown and line.mark.shown and not ui.rows[2].accent.shown)
assert(line.accent.left + line.accent.width < 4 and line.accent.top + line.accent.height <= line.height)
assert(L.SHOP_SEARCH:find(locale == "enUS" and "suffix" or "词缀", 1, true))
assert(L.SHOP_PENDING_HINT:find(locale == "enUS" and "manually" or "手动清零", 1, true))
publish(10, { 10, 3 }, { 20, 4 }, { 30, 12 }, { 50, 1 })
publish(20, { 100, 4 })
publish(30, { 77, 3 })
assert(scans == read and edit.limit.text == "0.0020")
contains(line.cells[7], L.SHOP_CAPPED:format(7))
contains(edit.coverage, "110c")
contains(edit.source, "T99")
assert(edit.tiers[1].text == "10c × 3")
contains(edit.tiers[3], L.SHOP_OVER)
edit.next:click()
contains(edit.tiers[1], "50c")
edit.prev:click()
local function rejectPrices()
    local original = saved.shoppingList.A.items[10]
    local before = refreshes
    edit.keep:SetText("0")
    for _, invalid in ipairs({ "0.12345", "abc", "-", "-1", ".", "1e2", " ", "10000000" }) do
        edit.limit:SetText(invalid)
        edit.save:click()
        assert(ui.hint.text == L.SHOP_INVALID and refreshes == before)
        assert(saved.shoppingList.A.items[10] == original and list.GetKeep(10) == 3, "invalid price must not change the record")
    end
    line.edit:click()
end
rejectPrices()
assert(edit.limit.text == "0.0020")
for _, zero in ipairs({ "0", "0.0000" }) do
    edit.limit:SetText(zero)
    edit.save:click()
    assert(saved.shoppingList.A.items[10].limit == 0, "an explicit zero is a price ceiling")
    contains(line.cells[6], L.SHOP_OVER)
    contains(line.cells[7], L.SHOP_CAPPED:format(0))
    contains(edit.tiers[1], L.SHOP_OVER)
    contains(ui.total, L.AUCTION_UNKNOWN)
    rows, plans, total = summary()
    assert(rows[10].covered == 0 and rows[10].subtotal == 0 and not total and not plans[1].cash)
    edit.input:SetText("20")
    assert(edit.limit.text == "")
    edit.input:SetText("10")
    assert(edit.limit.text == "0.0000")
end
list.Initialize(saved)
market.SyncTracked()
finder.Refresh(false)
assert(list.GetState().items[10].limit == 0 and edit.limit.text == "0.0000")
rejectPrices()
assert(edit.limit.text == "0.0000" and list.SetKeep(10, 3) and list.GetState().items[10].limit == 0)
edit.limit:SetText("")
edit.save:click()
assert(saved.shoppingList.A.items[10].limit == nil and edit.limit.text == "")
contains(ui.total, "200c")
print("PASS: " .. locale .. " zero price limit survives edits and reloads, only blank removes it")
do
    local redraws, setText = 0, ui.total.SetText
    function ui.total:SetText(...) redraws = redraws + 1; setText(self, ...) end
    linen.stackCount = 3
    mock.fire("BAG_CONTAINER_UPDATE", 0)
    mock.fire("BAG_CONTAINER_UPDATE", 2)
    mock.fire("BAG_UPDATE_DELAYED")
    local immediate = scans - read
    linen.stackCount = 4
    clock.advance(0)
    ui.total.SetText = setText
    assert(immediate == 0 and scans == read + 1 and redraws == 1,
        "three bag events caused " .. (scans - read) .. " reads and " .. redraws .. " redraws")
    assert(line.cells[3].text == "7" and line.cells[5].text == "8" and ui.total.text == L.SHOP_TOTAL:format("140c"))
end
linen.stackCount = 2
edit.pending:SetText("0")
finder.Refresh(false, { ["10"] = true })
mock.fire("BAG_UPDATE_DELAYED")
clock.advance(0)
assert(line.cells[3].text == "5" and line.cells[5].text == "10")
assert(edit.pending.text == "0" and list.GetState().items[10].pending == 2)
read = scans
edit.save:click()
assert(line.cells[5].text == "12" and edit.pending.text == "0")
contains(ui.total, "260c")
edit.pending:SetText("2")
edit.save:click()
line.scripts.OnEnter(line)
assert(GameTooltip.id == 10)
line:click()
assert(search == names[10] and searches == 1)
scanning = true
finder.Refresh(true)
line:click()
assert(ui.hint.text == L.FINDER_BUSY and searches == 1)
scanning = false
finder.Refresh(false)
assert(not GameTooltip.owner and scans == read)

ui.plans:click()
assert(recipeEdit.shown and not edit.shown and not ui.missing.shown)
assert(line.accent.shown and pending.text == L.SHOP_ORDER and hint.text == L.SHOP_PLAN_EDIT_HINT)
assert(line.cells[5].text == "90c" and line.cells[6].text == "400c" and line.cells[7].text == "50c")
assert(ui.rows[2].cells[7].text == "150c")
recipeEdit.crafts:SetText("0")
recipeEdit.save:click()
assert(ui.hint.text == L.SHOP_BAD_CRAFTS and list.GetReserved(10) == 17)
recipeEdit.crafts:SetText("3")
publish(10, { 12, 10 })
assert(recipeEdit.crafts.text == "3" and line.cells[7].text == "48c" and ui.rows[2].cells[7].text == "72c")
publish(10, { 10, 3 }, { 20, 4 }, { 30, 12 }, { 50, 1 })
assert(recipeEdit.crafts.text == "3" and line.cells[7].text == "50c" and ui.rows[2].cells[7].text == "150c")
recipeEdit.save:click()
assert(list.GetReserved(10) == 20 and line.cells[3].text == "6")
recipeEdit.switch:click()
assert(list.GetReserved(20) == 6 and list.GetReserved(10) == 11 and line.cells[4].text == L.SHOP_BUY)
assert(line.cells[6].text == L.AUCTION_UNKNOWN and line.cells[7].text == L.AUCTION_UNKNOWN)
recipeEdit.crafts:SetText("2")
recipeEdit.save:click()
contains(ui.total, "350c")
recipeEdit.next:click()
contains(recipeEdit.material, "Bolt")
recipeEdit.inspect:click()
assert(edit.input.text == "20" and ui.rows[2].mark.shown)
do
    local cost, calls = market.Cost, 0
    market.Cost = function(...) calls = calls + 1; return cost(...) end
    finder.Refresh(false, { ["999"] = true })
    assert(calls == 0)
    serial = serial + 1
    local batch, changed = { market = "here", stamp = 100, serial = serial }, {}
    market.FinishSearch(10, batch, nil, false, changed)
    market.FinishSearch(20, batch, nil, false, changed)
    finder.Refresh(false, changed)
    market.Cost = cost
    assert(calls == 2 and line.cells[7].text == L.AUCTION_UNKNOWN and ui.rows[2].cells[7].text == L.AUCTION_UNKNOWN)
    assert(edit.source.text == L.SHOP_NO_TIERS and edit.tiers[1].text == "" and edit.coverage.text == "")
    publish(20, { 100, 4 })
    assert(edit.tiers[1].text == "100c × 4" and ui.total.text == L.SHOP_TOTAL:format(L.AUCTION_UNKNOWN))
    publish(10, { 5, 4 })
    assert(ui.total.text == L.SHOP_TOTAL:format("320c") and scans == read)
end
ui.plans:click()
recipeEdit.inspect:click()
assert(edit.shown and edit.input.text == "10" and edit.once.text == "2")
ui.plans:click()
ui.rows[2].edit:click()
contains(recipeEdit.name, "Bandage")
assert(recipeEdit.remove.text == (locale == "enUS" and "Remove plan" or "移除计划"))
recipeEdit.remove:click()
assert(not list.GetTrackedItems()[30] and list.GetReserved(10) == 5 and list.GetReserved(20) == 4)
assert(list.GetTrackedItems()[10] and not ui.rows[2].entry and recipeEdit.crafts.text == "2")
ui.items:click()
assert(line.cells[5].text == "0")
ui.missing:toggle()
assert(line.entry.id == 20 and not ui.rows[2].entry)
publish(20, { 100, 1 })
contains(line.cells[7], L.SHOP_SHORT:format(1))
contains(ui.total, L.AUCTION_UNKNOWN)
publish(20)
contains(line.cells[7], L.SHOP_SHORT:format(0))
ui.missing:toggle()
line.edit:click()
edit.clear:click()
assert(edit.once.text == "0" and edit.pending.text == "2" and list.GetKeep(10) == 3)
ui.plans:click()
line.remove:click()
assert(not recipeEdit.shown and ui.empty.text == L.SHOP_PLAN_EMPTY)
assert(not list.GetTrackedItems()[20] and list.GetReserved(10) == 3)
ui.items:click()

-- Dragging fills the editor only. No purchase, deletion or automatic query.
ui.add:click()
assert(pending.text == L.SHOP_PENDING_HINT and not line.accent.shown)
cursor, cursorID = "item", secret
edit.input.scripts.OnReceiveDrag(edit.input)
assert(cursor == "item" and edit.input.text == "")
cursorID = 40
edit.input.scripts.OnReceiveDrag(edit.input)
assert(not cursor and edit.input.text == "40" and list.GetReserved(40) == 0)
assert(pending.text == L.SHOP_PENDING_HINT, "a new item is not a hidden selection")
edit.once:SetText("4")
edit.limit:SetText("0.0001")
edit.save:click()
assert(list.GetReserved(40) == 4 and list.GetState().items[40].limit == 1)
publish(40, { 3/5, 5 })
assert(edit.tiers[1].text == "3c / 5")
edit.input:SetText("|cff00ff00|Hitem:50:0:0:0|h[Ring of the Owl]|h|r")
edit.keep:SetText("2")
read = scans
bags[0][3] = { itemID = 50, stackCount = 1 }
mock.fire("BAG_CONTAINER_UPDATE", 0)
edit.save:click()
assert(list.GetReserved(50) == 3 and loaded[50] == 1 and ui.rows[3].cells[1].text == "#50")
local pendingRow = ui.rows[3]
pendingRow:click()
assert(searches == 1 and ui.hint.text == L.SHOP_NAME_WAIT)
mock.fire("ITEM_DATA_LOAD_RESULT", secret, true)
publish(50, { 8, 3 })
assert(pendingRow.cells[6].text == "8c")
names[50] = "Ring"
mock.fire("ITEM_DATA_LOAD_RESULT", 50, true)
assert(not ui.events.ITEM_DATA_LOAD_RESULT and pendingRow.cells[1].text == "Ring")
bags[0][3].stackCount = 2
clock.advance(0)
assert(scans == read + 1 and pendingRow.cells[3].text == "2" and pendingRow.cells[5].text == "1"
    and pendingRow.cells[7].text == "8c", "edits, quotes and item loads must leave the final bag read intact")
bags[0][3] = nil
pendingRow:click()
assert(searches == 2 and search == "Ring")
edit.input:SetText("item:999")
edit.save:click()
assert(ui.hint.text == L.SHOP_INVALID and not list.GetTrackedItems()[999])
edit.input:SetText("not an item")
edit.save:click()
assert(ui.hint.text == L.SHOP_INVALID)
print("PASS: " .. locale .. " editor, drag, links, tiers, shortages, plan changes and native search")

ui.missing:toggle()
linen.stackCount = secret
mock.fire("BAG_UPDATE_DELAYED")
clock.advance(0)
assert(ui.hint.text == L.SHOP_WAIT and line.entry.id == 10)
assert(line.cells[3].text == "?" and line.cells[5].text == "?" and line.cells[7].text == L.AUCTION_UNKNOWN)
contains(ui.total, L.AUCTION_UNKNOWN)
linen.stackCount, unknownSlot = 2, true
read = scans
clock.advance(0.5)
assert(scans == read + 1 and line.cells[3].text == "?", "nil info for an occupied slot is not an empty slot")
unknownSlot = false
clock.advance(0.5)
assert(ui.hint.text == L.SHOP_EDIT_HINT and line.entry.id == 40)
sizes[1], occupied[1] = 0, true
mock.fire("BAG_CONTAINER_UPDATE")
clock.advance(0)
assert(ui.hint.text == L.SHOP_WAIT)
occupied[1] = false
clock.advance()
assert(ui.hint.text == L.SHOP_EDIT_HINT)
sizes[0] = 0
mock.fire("BAG_CONTAINER_UPDATE", 0)
clock.advance(0)
mock.fire("BAG_UPDATE_DELAYED")
clock.advance(0)
local attempts = scans
clock.advance()
assert(scans == attempts + 8 and ui.hint.text == L.SHOP_WAIT, "a new event replaces any previous bag retry")
sizes[0] = 4
mock.fire("BAG_UPDATE_DELAYED")
clock.advance(0)
assert(line.entry.id == 40 and line.cells[5].text == "4")
ui.missing:toggle()
for id = 51, 59 do
    names[id] = "Item " .. id
    assert(list.SetKeep(id, 1))
end
ui.next:click()
local lastPage = line.entry.id
assert(lastPage == 56)
mock.fire("BAG_UPDATE_DELAYED")
finder.Hide()
for _, timer in ipairs(clock.pending) do assert(timer.cancelled, "closing left a live callback") end
read = scans
open()
clock.advance(0)
assert(scans == read + 1 and line.entry.id == lastPage and #mock.frames == created)
ui.scripts.OnMouseWheel(ui, 1)
assert(line.entry.id == 10)
unknownSlot = secret
mock.fire("BAG_UPDATE_DELAYED")
clock.advance(0)
assert(ui.hint.text == L.SHOP_WAIT)
shopping = false
finder.Refresh(false)
assert(not ui.shown and not next(ui.events))
read = scans
mock.fire("BAG_UPDATE_DELAYED")
clock.advance()
assert(read == scans and list.GetReserved(50) == 3)
shopping, unknownSlot, combat = true, false, true
open()
assert(not ui.shown and scans == read)
combat, guid = false, "B"
bags[0][3] = { itemID = 40, stackCount = 9 }
open()
assert(ui.empty.shown and not line.entry and edit.input.text == "")
assert(list.SetKeep(40, 4) and line.entry.id == 40)
assert(line.cells[3].text == "9" and line.cells[5].text == "0")
guid = secret
finder.Refresh(false)
assert(ui.hint.text == L.SHOP_WAIT and not line.entry)
contains(ui.total, L.AUCTION_UNKNOWN)
bags[0][3] = nil
guid = "A"
finder.Refresh(false)
assert(line.entry.id == 10 and edit.keep.text == "3" and edit.pending.text == "2")
assert(ui.rows[2].entry.id == 40 and ui.rows[2].cells[3].text == "0" and ui.rows[2].cells[5].text == "4")
enabled = false
finder.Refresh(false)
assert(not ui.shown and not next(ui.events) and list.GetReserved(40) == 4 and searches == 2)
print("PASS: bag readiness, delayed reads, paging, hidden events, settings and character handoff")

-- Saving can load a previously unknown name inside the very first redraw.
enabled, guid = true, "C"
assert(list.SetKeep(10, 1) and list.SetKeep(40, 1))
open()
local asyncRequest = C_Item.RequestLoadItemDataByID
local depth, maxDepth = 0, 0
for id = 50, 54 do names[id], loaded[id] = nil, nil end
function C_Item.RequestLoadItemDataByID(id)
    asyncRequest(id)
    depth = depth + 1
    maxDepth = math.max(maxDepth, depth)
    names[id] = "Ring " .. id
    mock.fire("ITEM_DATA_LOAD_RESULT", id, true)
    depth = depth - 1
end
edit.input:SetText("item:50")
edit.keep:SetText("2")
edit.save:click()
local firstName = edit.name.text
for id = 51, 54 do assert(list.SetKeep(id, 1)) end
assert(firstName:find("Ring 50", 1, true) and ui.rows[7].cells[1].text == "Ring 54",
    "outer render lost the immediate result in detail " .. firstName .. " or row " .. ui.rows[7].cells[1].text)
for id = 50, 54 do assert(loaded[id] == 1 and ui.rows[id - 47].cells[1].text == names[id]) end
assert(not ui.events.ITEM_DATA_LOAD_RESULT)
finder.Hide()
for id = 50, 54 do names[id] = nil end
open()
for id = 50, 54 do assert(loaded[id] == 2 and ui.rows[id - 47].cells[1].text == names[id]) end
assert(maxDepth == 1 and not ui.events.ITEM_DATA_LOAD_RESULT, "loading one row must not re-enter the next row")
clock.advance()

-- The success event can arrive before the name. Neither this notification
-- nor its retry may reset an edit or send another request for the same ID.
C_Item.RequestLoadItemDataByID = asyncRequest
RETRIEVING_ITEM_INFO = "Retrieving..."
local function addUnknown(id)
    names[id] = nil
    edit.input:SetText("item:" .. id)
    edit.save:click()
    assert(loaded[id] == 1 and ui.events.ITEM_DATA_LOAD_RESULT)
end
addUnknown(55)
edit.once:SetText("27")
edit.keep:SetText("18")
edit.pending:SetText("9")
edit.limit:SetText("0.42")
names[55] = RETRIEVING_ITEM_INFO
mock.fire("ITEM_DATA_LOAD_RESULT", 55, true)
clock.advance(0.25)
assert(ui.rows[8].cells[1].text == "#55")
names[55] = "Gloves"
clock.advance(0.25)
contains(edit.name, "Gloves")
assert(ui.rows[8].cells[1].text == "Gloves" and loaded[55] == 1 and not ui.events.ITEM_DATA_LOAD_RESULT)
assert(edit.once.text == "27" and edit.keep.text == "18" and edit.pending.text == "9" and edit.limit.text == "0.42")
assert(list.GetReserved(55) == 1 and list.GetState().items[55].pending == 0)

addUnknown(56)
ui.next:click()
line:click()
assert(ui.hint.text == L.SHOP_NAME_WAIT)
mock.fire("ITEM_DATA_LOAD_RESULT", 56, false)
assert(not ui.events.ITEM_DATA_LOAD_RESULT and ui.hint.text ~= L.SHOP_NAME_WAIT)
finder.Refresh(false)
line:click()
assert(ui.hint.text == L.AUCTION_UNKNOWN and line.cells[1].text == "#56" and loaded[56] == 1 and searches == 2)
addUnknown(57)
addUnknown(58)
mock.fire("ITEM_DATA_LOAD_RESULT", 57, true)
local started = clock.now
clock.advance()
assert(clock.now - started <= 2 and not ui.events.ITEM_DATA_LOAD_RESULT and loaded[57] == 1 and loaded[58] == 1,
    "an unreadable name or absent event must not keep timers and listeners running")
addUnknown(59)
mock.fire("ITEM_DATA_LOAD_RESULT", 59, true)
finder.Hide()
local getName = C_Item.GetItemNameByID
C_Item.GetItemNameByID = function() error("read a name after hiding the page") end
mock.fire("ITEM_DATA_LOAD_RESULT", 59, true)
clock.advance()
assert(not next(ui.events) and loaded[59] == 1)
C_Item.GetItemNameByID = getName
for id = 56, 59 do names[id] = "Item " .. id end

local cold = bolt()
cold.materials = { { id = 60, quantity = 2 } }
assert(list.AddPlan(cold))
open()
ui.plans:click()
recipeEdit.crafts:SetText("17")
mock.fire("ITEM_DATA_LOAD_RESULT", 60, true)
names[60] = "Thread"
clock.advance()
contains(recipeEdit.material, "Thread")
assert(recipeEdit.crafts.text == "17" and loaded[60] == 1 and not ui.events.ITEM_DATA_LOAD_RESULT)
finder.Hide()
print("PASS: " .. locale .. " synchronous names, delayed availability, failed loads, timeouts and cancellation")

-- Forever 71542: switching between crafting and buying keeps both prices
-- tracked, but only the active requirement belongs in the default editor.
guid = "Tailor"
open()
ui.items:click()
assert(ui.empty.shown)
finder.Hide()
local cloth, product = 2589, 2996
names[cloth], names[product] = "Linen Cloth", "Bolt of Linen Cloth"
assert(list.AddPlan({ recipeID = 2963, id = product, name = names[product], low = 1, high = 1, crafts = 1,
    materials = { { id = cloth, name = names[cloth], quantity = 2 } } }))
open()
publish(cloth, { 17, 40 })
publish(product, { 41, 40 })
local function checkTarget(id, amount, price)
    assert(line.entry.id == id and line.cells[2].text == tostring(amount) and not ui.rows[2].entry)
    assert(line.mark.shown and edit.input.text == tostring(id), "expected selected #" .. id .. ", got " .. edit.input.text)
    assert(edit.name.text == L.SHOP_SELECTION:format(amount, id, names[id]))
    assert(line.cells[6].text == price .. "c" and edit.tiers[1].text == price .. "c × 40")
end
checkTarget(cloth, 2, 17)
ui.plans:click()
recipeEdit.crafts:SetText("12")
recipeEdit.save:click()
recipeEdit.switch:click()
ui.items:click()
checkTarget(product, 12, 41)

ui.plans:click()
recipeEdit.inspect:click()
assert(edit.input.text == "2589" and not line.mark.shown)
contains(pending, L.SHOP_OFF_PAGE)
edit.pending:SetText("3")
publish(cloth, { 18, 40 })
assert(edit.input.text == "2589" and edit.pending.text == "3" and edit.tiers[1].text == "18c × 40")
contains(pending, L.SHOP_OFF_PAGE)
ui.plans:click()
ui.items:click()
checkTarget(product, 12, 41)
ui.plans:click()
recipeEdit.switch:click()
ui.items:click()
checkTarget(cloth, 24, 18)
ui.plans:click()
recipeEdit.next:click()
recipeEdit.inspect:click()
assert(edit.input.text == "2996" and not line.mark.shown and edit.tiers[1].text == "41c × 40")

-- A fully stocked product leaves no visible target under Missing only.
bags[0][3] = { itemID = product, stackCount = 12 }
mock.fire("BAG_UPDATE_DELAYED")
ui.missing:toggle()
line.edit:click()
read = scans
ui.plans:click()
assert(scans == read + 1)
clock.advance(0)
assert(scans == read + 1, "switching to plans must consume the queued bag read only once")
recipeEdit.switch:click()
ui.items:click()
assert(ui.empty.shown and not line.entry and edit.input.text == "" and edit.name.text == "" and edit.tiers[1].text == "")
ui.missing:toggle()
assert(list.SetKeep(10, 1) and list.SetKeep(40, 1))
for id = 51, 58 do assert(list.SetKeep(id, 1)) end
ui.next:click()
ui.rows[3].edit:click()
assert(edit.input.text == "2996")
edit.pending:SetText("7")
ui.prev:click()
contains(pending, L.SHOP_OFF_PAGE)
assert(edit.input.text == "2996" and edit.pending.text == "7" and not ui.rows[3].accent.shown)
ui.next:click()
assert(ui.rows[3].accent.shown and pending.text == L.SHOP_PENDING_HINT and edit.pending.text == "7")
ui.plans:click()
recipeEdit.switch:click()
ui.items:click()
assert(line.mark.shown and edit.input.text == tostring(line.entry.id), "fallback must be on the visible page")
ui.rows[2].edit:click()
ui.plans:click()
ui.items:click()
assert(ui.rows[2].mark.shown and edit.input.text == "40", "keep a valid non-first selection")
line.edit:click()
ui.missing:toggle()
assert(line.entry.id == 40 and edit.input.text == "10" and not line.accent.shown)
contains(pending, L.SHOP_OFF_PAGE)
ui.plans:click()
ui.items:click()
assert(line.entry.id == 40 and line.mark.shown and edit.input.text == "40", "skip stocked targets when filtered")
assert(line.accent.shown and pending.text == L.SHOP_PENDING_HINT)
edit.once:SetText("8")
bags[0][4] = { itemID = 40, stackCount = 1 }
mock.fire("BAG_UPDATE_DELAYED")
clock.advance(0)
contains(pending, L.SHOP_OFF_PAGE)
assert(not line.accent.shown and edit.input.text == "40" and edit.once.text == "8")
bags[0][4] = nil
mock.fire("BAG_UPDATE_DELAYED")
clock.advance(0)
assert(line.accent.shown and pending.text == L.SHOP_PENDING_HINT and edit.once.text == "8")
finder.Hide()
print("PASS: " .. locale .. " crafting and buying selections, explicit alternatives, paging and missing-only results")

guid = "Cleanup"
ui.missing:SetChecked(false)
local beforeSearch = searches
names[765] = "Silverleaf"
assert(list.SetKeep(765, 4) and list.SetItem(40, 1, 2, 3, 4))
open()
local function checkButtons()
    assert(line.edit.text == L.SHOP_DETAILS and line.remove.text == (locale == "enUS" and "Remove" or "移除"))
    assert(line.cells[7].left + line.cells[7].width < line.edit.left
        and line.edit.left + line.edit.width < line.remove.left and line.remove.left + line.remove.width <= line.width)
end
checkButtons()
ui.rows[2].remove:click()
local db = saved.shoppingList.Cleanup
assert(not db.items[765] and db.items[40].pending == 3 and line.mark.shown, "remove the clicked entry")
line.remove:click()
assert(not next(db.items) and not line.entry and ui.empty.shown and edit.input.text == "")

local ranked = bolt()
ranked.level = 2
assert(list.AddPlan(ranked) and list.AddPlan(bandage) and list.AddPlan(bolt()))
assert(list.SetItem(10, 2, 3, 1, 0))
line.remove:click()
local options = mock.menu.rows
assert(mock.menu.owner == line.remove and #options == 5 and options[1].text == names[10])
assert(options[2].text == L.SHOP_REMOVE_MANUAL and list.GetReserved(10) == 23)
contains(options[3], L.SHOP_REMOVE_PLAN)
contains(options[3], L.SHOP_RECIPE:format(101, "", names[20]))
contains(options[4], L.SHOP_RANK:format(2))
contains(options[5], names[30])
options[4].callback()
assert(not db.plans["101:2"] and db.plans["101:0"] and db.items[10].limit == 0 and list.GetReserved(10) == 17)
options[2].callback()
assert(db.items[10], "a stale menu cannot clear changed data")
line.remove:click()
mock.menu.rows[2].callback()
assert(not db.items[10] and list.GetReserved(10) == 12 and edit.pending.text == "0" and edit.limit.text == "")
line.remove:click()
options = mock.menu.rows
assert(#options == 3 and list.GetReserved(10) == 12)
combat = true
options[2].callback()
combat = false
ui.plans:click()
checkButtons()
options[2].callback()
assert(list.GetReserved(10) == 12, "ignore a menu during combat or after changing views")
ui.rows[2].remove:click()
assert(not db.plans["202:0"] and db.plans["101:0"] and list.GetReserved(10) == 6 and line.mark.shown)
recipeEdit.switch:click()
ui.items:click()
assert(line.entry.id == 20 and list.SetKeep(10, 4))
line.edit:click()
line.remove:click()
assert(list.GetTrackedItems()[10] and not db.items[10] and line.entry.id == 20)
assert(line.mark.shown and edit.input.text == "20", "an unused alternative cannot stay selected after removal")
line.remove:click()
assert(#mock.menu.rows == 2 and db.plans["101:0"])
mock.menu.rows[2].callback()
assert(not next(db.plans) and not next(list.GetTrackedItems()) and ui.empty.shown and edit.input.text == "")

for id = 50, 59 do assert(list.SetKeep(id, 1)) end
ui.next:click()
line.edit:click()
line.remove:click()
assert(line.entry.id == 59 and line.mark.shown and edit.input.text == "59")
line.remove:click()
assert(line.entry.id == 50 and line.mark.shown and edit.input.text == "50" and not ui.next.enabled)
assert(searches == beforeSearch and saved.shoppingList.Tailor.plans["2963:0"])
finder.Hide()
print("PASS: " .. locale .. " row removal, shared plans, inactive alternatives, stale menus and last-page selection")

guid = "Plans"
for id = 1, 9 do
    local entry = bolt()
    entry.recipeID = id
    assert(list.AddPlan(entry))
end
open()
ui.plans:click()
recipeEdit.crafts:SetText("17")
ui.next:click()
contains(pending, L.SHOP_OFF_PAGE)
contains(pending, L.SHOP_ORDER)
assert(not line.accent.shown and recipeEdit.crafts.text == "17", "same product, different recipe")
ui.prev:click()
assert(line.accent.shown and pending.text == L.SHOP_ORDER and recipeEdit.crafts.text == "17")
finder.Hide()
