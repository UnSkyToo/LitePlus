-- Run from the repository root with Lua 5.1, optionally passing enUS.
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")
local locale = arg[1] or "zhCN"
local ns = {}
local enabled, shopping, valuation, combat, scanning = true, true, true, false, false
local player, searches = "Player-1", {}
function GetLocale() return locale end
function UnitGUID(unit) assert(unit == "player"); return player end
function InCombatLockdown() return combat end
function GetMoneyString(amount)
    assert(amount >= 0 and amount % 1 == 0, "whole copper only")
    return amount .. "c"
end
function date(_, stamp) return "stamp " .. stamp end

local widget = mock.methods
widget.SetFocus, widget.HighlightText = noop, noop
function widget:SetPoint(_, x, y) self.x, self.y = x, y end
function widget:SetWidth(width) self.width = width end
function widget:SetJustifyH(align) self.align = align end
function widget:RegisterForClicks(left, right) assert(left == "LeftButtonUp" and right == "RightButtonUp") end
function widget:click(mouse) self.scripts.OnClick(self, mouse or "LeftButton") end
function widget:toggle() self:SetChecked(not self:GetChecked()); self:click() end
function widget:SetupMenu(builder) self.builder = builder; self:GenerateMenu() end
function widget:GenerateMenu()
    self.options = {}
    self.builder(self, { CreateRadio = function(_, name, selected, choose)
        assert(name and type(selected()) == "boolean")
        self.options[name] = choose
    end })
end
GameTooltip = CreateFrame("GameTooltip")
function GameTooltip:IsForbidden() return false end
function GameTooltip:SetOwner(owner) self.owner = owner; self:ClearLines() end
function GameTooltip:IsOwned(owner) return self.owner == owner end
function GameTooltip:Hide() self.owner = nil end
local function detail(row, title)
    row.scripts.OnEnter(row)
    for _, line in ipairs(GameTooltip.lines) do
        if line[1] == title then return line[2] or true end
    end
end

Enum.ItemClass.Key = 13
local sizes, bags = { [0] = 18, 0, 3, 0, 0, 1 }, { [0] = {}, [2] = {}, [5] = {} }
local occupied, metadata, base, cold, loads = {}, {}, {}, {}, {}
local snapshots, checks, reads = 0, 0, 0
local serial = 5
local function stack(bag, slot, id, count, name, vendor, price, suffix)
    local link = "item:" .. id .. ":" .. (suffix or 0)
    local info = { itemID = id, stackCount = count, itemName = name, hyperlink = link,
        isLocked = false, isBound = false, hasNoValue = false, valid = true, sellable = true }
    bags[bag][slot] = info
    metadata[link] = { id = id, name = name, vendor = vendor, price = price, serial = serial,
        suffix = suffix or 0, class = suffix and 4 or 7, kind = suffix and "Armor" or "Materials" }
    base[id] = base[id] or name
    return info, metadata[link]
end
local function slotAt(location) return bags[location.bagID][location.slotIndex] end
local location = {}
function location:IsValid()
    local info = slotAt(self)
    if info then return info.valid end
    return false
end
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return { equipment = slot } end,
    CreateFromBagAndSlot = function(_, bag, slot)
        return setmetatable({ bagID = bag, slotIndex = slot }, { __index = location })
    end,
}
C_Container = {
    ContainerIDToInventoryID = function(bag) return bag + 19 end,
    HasContainerItem = function(bag, slot) return bags[bag][slot] ~= nil end,
    GetContainerNumSlots = function(bag)
        assert(not combat and bag >= 0 and bag <= 5, "only carried bags outside combat")
        if bag == 0 then snapshots = snapshots + 1 end
        return sizes[bag]
    end,
    GetContainerItemInfo = function(bag, slot)
        local info = bags[bag][slot]
        if not info or info.hidden then return end
        if info.restricted then return secret end
        return info
    end,
}
C_Item = {
    DoesItemExist = function(loc) return occupied[loc.equipment - 19] or false end,
    GetItemID = function(loc) return slotAt(loc).itemID end,
    IsItemDataCachedByID = function(id) return not cold[id] end,
    RequestLoadItemDataByID = function(id)
        assert(cold[id] and not combat)
        loads[id] = (loads[id] or 0) + 1
    end,
    GetItemInfoInstant = function(link) return assert(metadata[link]).id end,
    GetItemNameByID = function(key) return base[key] or metadata[key].name end,
    GetItemInfo = function(link)
        local data = assert(metadata[link])
        assert(not cold[data.id])
        if data.pending then return end
        return data.name, link, 2, 1, 1, data.kind, "", 20, "", 123, data.vendor, data.class
    end,
}
C_AuctionHouse = {
    IsSellItemValid = function(loc, displayError)
        assert(not combat and displayError == false and loc:IsValid() == true)
        checks = checks + 1
        return slotAt(loc).sellable
    end,
    GetItemKeyFromItem = function(loc)
        assert(loc:IsValid() == true and slotAt(loc).sellable and not slotAt(loc).isBound)
        local data = metadata[slotAt(loc).hyperlink]
        return { itemID = data.id, itemSuffix = data.suffix }
    end,
}

loadAddon(ns, "Core", "Locales", "VendorRejections", "AuctionMarket", "AuctionRefresh", "AuctionQuotes",
    "AuctionSearch", "AuctionPrices", "AuctionHelper", "ShoppingList", "BagValuationData", "BagValuation")
local prices, market, list, view, L = ns.AuctionPrices, ns.AuctionMarket, ns.ShoppingList, ns.BagValuation, ns.L
local parent = CreateFrame()
prices.IsEnabled = function() return enabled end
prices.GetShoppingList = function() return shopping end
prices.GetBagValuation = function() return valuation end
prices.GetNeutralCut = function() return false end
prices.GetPrice = function() error("no historical or fallback price for a bag valuation") end
prices.GetObservedPrice = function(id, name, link)
    reads = reads + 1
    local data = assert(metadata[link])
    assert(data.id == id and data.name == name, "the actual bag variant must reach the market")
    if data.price then return { price = data.price, updated = 99 }, data.serial end
end
ns.AuctionHelper.RefreshPage = function(changed) view.Refresh(scanning, changed) end
ns.AuctionHelper.Search = function(name, hint)
    assert(not combat and not scanning and hint == LitePlusBagValuation.hint)
    searches[#searches + 1] = name
end
list.Initialize({})
market.Select("here")
local function completeScan(serial)
    market.FinishScan({ market = "here", serial = serial, stamp = 99, invalidPrices = {}, excluded = {} })
end
completeScan(5)
assert(list.AddPlan({ recipeID = 89, id = 90, name = "Bar", low = 1, high = 1, crafts = 2,
    materials = { { id = 1, name = "Ore", quantity = 2 } } }))
assert(list.SetKeep(1, 3) and list.SetKeep(2, 1))
assert(list.GetReserved(1) == 7)

-- Ordinary, profession and reagent bags. Same ID, three eligible stacks,
-- a bound copy, a locked stack and a separate failed native sell check.
local ore = stack(0, 1, 1, 4, "Ore", 200, 250)
stack(2, 1, 1, 5, "Ore", 200, 250)
stack(5, 1, 1, 2, "Ore", 200, 250)
stack(0, 2, 1, 2, "Ore", 200, 250).sellable = false
stack(0, 3, 1, 4, "Ore", 200, 250).isBound = true
local locked = stack(0, 4, 1, 3, "Ore", 200, 250)
locked.isLocked = true
base[2] = "Ring"
local boar, roll = stack(0, 5, 2, 2, "Ring of the Boar", 500, 300, 11)
local owl, stale = stack(0, 6, 2, 1, "Ring of the Owl", 50, 9999, 12)
stale.serial, boar.itemName = 4, "Ring"
stack(0, 7, 5530, 1, "Powder", 80, 100)
stack(0, 8, 4, 1, "Marked", 50, 80).hasNoValue = true
stack(0, 9, 5, 1, "Unknown", nil, 10)
stack(0, 10, 6, 1, "Zero", 0, 10)
stack(0, 11, 7, 200, "Dust", 1, 201 / 200)
local bound = stack(0, 12, 8, 1, "Soulbound", 20, 300, 42)
bound.isBound, bound.hyperlink, cold[8] = true, nil, true
local rejected = stack(0, 13, 9, 1, "Not eligible", 20, 300, 31)
rejected.sellable, rejected.hyperlink = false, nil
local _, key = stack(0, 14, 10, 1, "Key", 20, 300)
key.class = Enum.ItemClass.Key

local function open()
    view.Show(parent)
    view.Refresh(scanning)
end
local function bagsChanged()
    mock.fire("BAG_UPDATE_DELAYED")
    clock.advance(0.1)
end
combat = true
open()
assert(not LitePlusBagValuation and snapshots == 0)
combat = false
open()
local ui = LitePlusBagValuation
local function find(name)
    for _, row in ipairs(ui.rows) do
        if row.item and row.name.text == name then return row end
    end
end
local net = L.VALUATION_NET:format(5)
local function total(value, count, types)
    assert(ui.total.text == L.VALUATION_TOTAL:format(value), ui.total.text)
    assert(ui.missing.text == L.VALUATION_MISSING:format(types or count, count), ui.missing.text)
    if value == L.AUCTION_UNKNOWN then assert(ui.proceeds.text == net .. "  " .. L.AUCTION_UNKNOWN) end
end
local function pending()
    assert(ui.total.text == "" and ui.proceeds.text == "" and ui.missing.text == "")
    assert(ui.status.text == L.VALUATION_PENDING or ui.empty.shown and ui.empty.text == L.VALUATION_PENDING)
end
assert(ui.parent == parent and ui.events.BAG_UPDATE_DELAYED and not ui.events.ITEM_DATA_LOAD_RESULT)
do
    local refresh, hint = ui.refresh, ui.hint
    assert(refresh.y == 0 and refresh.y == ui.reset.y and refresh.x + refresh.width == 772
        and ui.reset.x + ui.reset.width + 8 <= refresh.x, "refresh belongs at the right of the filter row")
    assert(14 + hint.x >= 173 + 6 and hint.align == "RIGHT" and hint.x + hint.width <= 772 - 6,
        "leave room for native money and trim")
    assert(-ui.paging.y + ui.paging.height + 4 <= -hint.y and -ui.editor.y + ui.editor.height + 4 <= -hint.y
        and -hint.y + 16 <= 472, "keep the footer below pagination and the Keep editor")
    for _, text in ipairs({ L.VALUATION_SEARCH .. "  " .. L.VALUATION_EDIT, L.VALUATION_KEEP_HINT, L.VALUATION_FAILED,
        L.FINDER_SCANNING, L.FINDER_BUSY, L.REFRESH_STOP_HINT, L.REFRESH_DONE:format(208), L.REFRESH_PARTIAL,
        L.REFRESH_STOPPED, L.REFRESH_TIMEOUT, L.REFRESH_FAILED }) do
        assert(mock.estimateTextWidth(text) <= hint.width, text)
    end
    assert(mock.estimateTextWidth(L.REFRESH_PROGRESS:format(1000, 1000)) + 24 <= refresh.width)
end
-- Allow 16 units per Chinese character and 7 per Latin letter, leaving
-- room for the sort arrows and avoiding the clipping seen on 71542.
local function checkLabel(parent, title)
    for _, frame in ipairs(mock.frames) do
        if frame.parent == parent and frame.text == title then
            assert(mock.estimateTextWidth(title) <= frame.width, "label too wide: " .. title)
            return frame
        end
    end
    error("missing label: " .. title)
end
local kind = checkLabel(ui, L.VALUATION_KIND)
local minimum = checkLabel(ui, L.VALUATION_MIN)
assert(kind.x + kind.width < ui.kind.x and ui.kind.x + ui.kind.width < minimum.x
    and minimum.x + minimum.width < ui.minimum.x and ui.minimum.x + ui.minimum.width < ui.reset.x)
local surplusOnly = checkLabel(ui.surplus, L.VALUATION_SURPLUS_ONLY)
local above = checkLabel(ui.above, L.VALUATION_ABOVE)
checkLabel(ui.priced, L.VALUATION_PRICED)
assert(ui.surplus.x + surplusOnly.x + surplusOnly.width < ui.above.x
    and ui.above.x + above.x + above.width < ui.priced.x, "checkbox labels must leave the next box clickable")
-- Forever's WowStyle1DropdownTemplate is 25 units high.
assert(-ui.kind.y + 25 <= -ui.surplus.y and ui.surplus.y == ui.above.y and ui.above.y == ui.priced.y
    and -ui.surplus.y + ui.surplus.height <= -ui.headers.name.y
    and -ui.headers.name.y + ui.headers.name.height <= -ui.rows[1].y, "keep filters clear of sortable headers")
local surplus = checkLabel(ui.headers.surplus, L.VALUATION_SURPLUS)
checkLabel(ui.headers.held, L.VALUATION_HELD)
checkLabel(ui.headers.reserved, L.VALUATION_RESERVED)
checkLabel(ui.headers.proceeds, L.VALUATION_PROCEEDS)
checkLabel(ui.headers.price, L.VALUATION_PRICE)
checkLabel(ui.headers.vendor, L.VALUATION_VENDOR)
checkLabel(ui.headers.value, L.VALUATION_VALUE)
assert(ui.total.x + ui.total.width <= ui.proceeds.x and ui.proceeds.x + ui.proceeds.width <= 772)
local lastRow = ui.rows[#ui.rows]
assert(-lastRow.y + lastRow.height < -ui.total.y and ui.total.y == ui.proceeds.y
    and -ui.proceeds.y + 16 < -ui.missing.y and -ui.missing.y + 16 < -ui.paging.y)
assert(surplus.width + 14 <= ui.headers.surplus.width, "leave room for the sort arrow")
assert(snapshots == 1 and checks == 13 and reads == 8 and #searches == 0 and not loads[8])
assert(L.VALUATION_TITLE == (locale == "enUS" and "Bag Valuation" or "背包估值"))
assert(not find("Soulbound") and not find("Not eligible") and not find("Key"))
local row = find("Ore")
assert(row == ui.rows[1] and row.held.text == "20" and row.reserved.text == "7" and row.surplus.text == "4")
assert(row.price.text == "250c" and row.vendor.text == "200c" and row.value.text == "1000c")
assert(row.proceeds.text == "950c" and detail(row, net) == "950c")
assert(not detail(row, L.VALUATION_PRICE) and not detail(row, L.VALUATION_VENDOR))
row.price.truncated, row.vendor.truncated = true, true
assert(detail(row, L.VALUATION_PRICE) == "250c" and detail(row, L.VALUATION_VENDOR) == "200c")
row.price.truncated, row.vendor.truncated = false, false
assert(detail(row, L.VALUATION_ELIGIBLE) == "11" and detail(row, L.VALUATION_NEED) == "7")
assert(detail(row, L.VALUATION_SELL) == "800c" and detail(row, L.VALUATION_DIFF) == "+200c")
assert(detail(row, L.AUCTION_PRICE_TIME:format("stamp 99")))
assert(find(roll.name).reserved.text == "1" and find(roll.name).value.text == "300c")
assert(detail(find(roll.name), L.VALUATION_DIFF) == "-200c")
assert(find(stale.name).reserved.text == "0" and find(stale.name).value.text == L.AUCTION_UNKNOWN)
assert(find(stale.name).proceeds.text == L.AUCTION_UNKNOWN and detail(find(stale.name), net) == L.AUCTION_UNKNOWN)
assert(detail(find(stale.name), L.VALUATION_ALLOCATION))
assert(find("Powder").vendor.text == L.AUCTION_REJECTED and find("Marked").vendor.text == L.AUCTION_REJECTED)
assert(find("Unknown").vendor.text == L.AUCTION_UNKNOWN and find("Zero").vendor.text == L.AUCTION_UNKNOWN)
assert(not detail(find("Marked"), L.VALUATION_DIFF) and not detail(find("Unknown"), L.VALUATION_DIFF))
assert(find("Dust").value.text == "201c")
assert(find("Dust").proceeds.text == "191c")
total("1701c", 1)
-- Two distinct 10c sales incur no fee. Rounding on the combined total would lose another copper.
assert(ui.proceeds.text == net .. "  1617c", ui.proceeds.text)

-- Filters and changes of sort order never allocate a second reservation.
ui.headers.value:click()
assert(ui.rows[1].value.text == "10c" and ui.rows[8].item.name == stale.name)
ui.kind.options.Armor()
total("300c", 1)
assert(ui.proceeds.text == net .. "  285c")
assert(find(roll.name).surplus.text == "1")
ui.priced:toggle()
assert(not find(stale.name))
total("300c", 1)
ui.reset:click()
ui.above:toggle()
assert(ui.page.text == L.FINDER_PAGE:format(1, 1, 2) and find("Dust") and find("Ore"))
total("1201c", 1)
assert(ui.proceeds.text == net .. "  1141c")
ui.minimum:SetText("0.0201")
total("1201c", 1)
ui.minimum:SetText("0.1")
total("1000c", 1)
ui.minimum:SetText("10")
assert(ui.empty.shown and ui.proceeds.text == "" and ui.missing.text == L.VALUATION_MISSING:format(1, 1))
ui.minimum:SetText("-1")
assert(ui.empty.shown and ui.empty.text == L.VALUATION_INVALID and ui.total.text == "" and ui.proceeds.text == "")
ui.reset:click()
assert(snapshots == 1 and reads == 8 and not GameTooltip.owner)
ui.headers.name:click()
find(stale.name):click()
assert(#searches == 1 and searches[1] == "Ring")
scanning = true
view.Refresh(true, {})
find(roll.name):click()
assert(#searches == 1 and ui.hint.text == L.FINDER_SCANNING)
scanning = false
view.Refresh(false, {})
local before = reads
view.Refresh(false, { ["9999"] = true })
assert(reads == before)
stale.serial = 5
view.Refresh(false, { ["2"] = true })
assert(reads == before + 2 and snapshots == 1)
total("11700c", 0)
market.FinishSearch(2, { market = "here", serial = 6 }, nil, false, {})
view.Refresh(false, { ["2"] = true })
total("1401c", 2)
scanning = true
view.Refresh(true)
completeScan(7)
scanning = false
view.Refresh(false, { ["555"] = true })
total(L.AUCTION_UNKNOWN, 210, 8)
serial = 8
for _, data in pairs(metadata) do data.serial = serial end
stale.price = nil
view.Refresh(false)
total("1701c", 1)

-- The editor stays attached to the item, even as the list is reordered.
-- Saving through the real shopping list notifies the active page immediately.
local editor = ui.editor
find("Ore"):click("RightButton")
assert(editor.shown and editor.input.text == "3" and not ui.paging.shown)
assert(ui.hint.text == L.VALUATION_KEEP_HINT)
ui.headers.held:click()
for _, input in ipairs({ "", "-1", "1.5", "2147483648" }) do
    editor.input:SetText(input)
    editor.save:click()
    assert(ui.hint.text == L.VALUATION_FAILED and editor.shown and list.GetKeep(1) == 3)
end
editor.input:SetText("7")
editor.input.scripts.OnEnterPressed()
assert(not editor.shown and ui.paging.shown and list.GetKeep(1) == 7 and find("Ore").surplus.text == "0")
assert(find("Ore").reserved.text == "11" and snapshots == 1)
total("701c", 1)
assert(find("Ore").proceeds.text == "0c" and ui.proceeds.text == net .. "  667c")
ui.surplus:toggle()
assert(not find("Ore"))
ui.reset:click()
find("Ore"):click("RightButton")
editor.input:SetText("0")
shopping = false
view.Refresh(false)
assert(not editor.shown and not editor.id and not ui.hint.text:find(L.VALUATION_EDIT, 1, true))
editor.save:click()
find("Ore"):click("RightButton")
assert(not editor.shown and list.GetKeep(1) == 7 and find("Ore").surplus.text == "0")
shopping = true
view.Refresh(false)
find("Ore"):click("RightButton")
editor.input:SetText("0")
editor.save:click()
assert(list.GetKeep(1) == 0 and list.GetReserved(1) == 4 and find("Ore").surplus.text == "7")
find("Ore"):click("RightButton")
editor.input:SetText("10")
editor.input.scripts.OnEscapePressed()
assert(list.GetKeep(1) == 0 and not editor.shown)
assert(list.SetKeep(1, 3))
total("1701c", 1)

-- Shopping charges current bag stock once, including the bound copies.
-- The valuation additionally protects seven auctionable copies: a locked
-- or bound stack is not a safe substitute when deciding what to sell.
function GetKeyRingSize() return 0 end
local counts = assert(list.ReadBags())
GetKeyRingSize = nil
local summary = list.Summary(list.GetState(), counts)
assert(summary[1].have == 20 and summary[1].need == 0)
assert(find("Ore").held.text == "20" and find("Ore").surplus.text == "4")

-- A single batch includes all sides of a transfer and lock changes.
before = snapshots
locked.isLocked = false
for i = 1, 5 do
    mock.fire("ITEM_LOCK_CHANGED", 0, 4)
    mock.fire("BAG_UPDATE_DELAYED")
    mock.fire("BAG_CONTAINER_UPDATE")
end
assert(snapshots == before and #clock.pending == 1, "all bag and lock changes must share a timer")
clock.advance()
assert(snapshots == before + 1 and find("Ore").surplus.text == "7")
mock.fire("ITEM_LOCK_CHANGED", 6, 1)
clock.advance()
assert(snapshots == before + 1)
locked.isLocked = true
mock.fire("ITEM_LOCK_CHANGED", 0, 4)
clock.advance()
total("1701c", 1)

-- The last character's reservations cannot be used for another character.
player = secret
view.Refresh(false)
pending()
assert(find("Ore").surplus.text == "—" and find("Ore").value.text == L.AUCTION_UNKNOWN)
find("Ore"):click("RightButton")
assert(not editor.shown)
player = "Player-2"
clock.advance()
assert(find("Ore").surplus.text == "11" and find(roll.name).surplus.text == "2")
player = "Player-1"
view.Refresh(false)
total("1701c", 1)

-- Partial bag capacity, a restricted slot, and a false native location
-- must not silently become zero items or leave a stale precise sum.
occupied[1] = true
mock.fire("BAG_CONTAINER_UPDATE")
clock.advance(0.1)
pending()
occupied[1] = nil
clock.advance()
total("1701c", 1)
sizes[5] = secret
bagsChanged()
pending()
sizes[5] = 1
clock.advance()
total("1701c", 1)
for _, test in ipairs({
    { "valid", false }, { "valid", secret }, { "restricted", true }, { "sellable", secret },
    { "stackCount", secret }, { "hyperlink", secret }, { "itemID", secret }, { "isBound", secret },
    { "isLocked", secret }, { "hyperlink", boar.hyperlink },
}) do
    local field, value = unpack(test)
    local previous = ore[field]
    ore[field] = value
    bagsChanged()
    pending()
    ore[field] = previous
    clock.advance()
    total("1701c", 1)
end
local normalAccess = canaccesstable
function canaccesstable(tbl) return tbl ~= ore end
bagsChanged()
pending()
canaccesstable = normalAccess
clock.advance()
total("1701c", 1)

-- Unreadable vendor data never implies acceptance, rejection or a gain.
for _, value in ipairs({ true, secret }) do
    ore.hasNoValue = value
    bagsChanged()
    assert(find("Ore").vendor.text == L.AUCTION_UNKNOWN and not detail(find("Ore"), L.VALUATION_DIFF))
    total("1701c", 1)
end
ore.hasNoValue = false
roll.vendor = secret
bagsChanged()
assert(find(roll.name).vendor.text == L.AUCTION_UNKNOWN)
roll.vendor = 500
roll.name = "Ring"
bagsChanged()
pending()
assert(not find("Ring"), "a nonzero random suffix must never receive a plain quote")
roll.name = "Ring of the Boar"
clock.advance()
total("1701c", 1)

-- Two uncached stacks share a request. Success can precede the slot link,
-- so even after a successful load the remaining metadata must be checked.
local late = stack(0, 15, 20, 2, "Late", 1, 20)
local _, data = stack(2, 2, 20, 3, "Late", 1, 20)
late.hidden, cold[20] = true, true
bagsChanged()
pending()
assert(loads[20] == 1 and ui.events.ITEM_DATA_LOAD_RESULT)
before = snapshots
mock.fire("ITEM_DATA_LOAD_RESULT", secret, true)
mock.fire("ITEM_DATA_LOAD_RESULT", 21, true)
mock.fire("ITEM_DATA_LOAD_RESULT", 20, secret)
clock.advance(0.07)
assert(snapshots == before)
cold[20], late.hidden = nil, false
local lateLink = late.hyperlink
late.hyperlink = nil
mock.fire("ITEM_DATA_LOAD_RESULT", 20, true)
mock.fire("ITEM_DATA_LOAD_RESULT", 20, true)
clock.advance(0.1)
assert(snapshots == before + 1 and loads[20] == 1)
pending()
late.hyperlink = lateLink
clock.advance()
assert(not ui.events.ITEM_DATA_LOAD_RESULT and find("Late").surplus.text == "5")
total("1801c", 1)
data.pending = true
before = snapshots
bagsChanged()
clock.advance()
pending()
assert(snapshots <= before + 5 and loads[20] == 1, "uncertain metadata must not spin forever")
data.pending = false
mock.fire("ITEM_DATA_LOAD_RESULT", 20, true)
clock.advance()
total("1801c", 1)

-- Pagination, returning from Buy, recycling and disabling with work pending.
sizes[0] = 30
for slot = 16, 30 do stack(0, slot, 100 + slot, 1, "Test " .. slot, 1, 10) end
bagsChanged()
local frames = #mock.frames
assert(ui.page.text == L.FINDER_PAGE:format(1, 3, 24))
ui.next:click()
ui.scripts.OnMouseWheel(ui, -1)
assert(ui.page.text == L.FINDER_PAGE:format(3, 3, 24) and not ui.next.enabled)
ui.prev:click()
local name = ui.rows[1].name.text
ui.rows[1]:click()
view.Hide()
assert(not next(ui.events) and not ui.rows[1].item)
open()
open()
assert(ui.rows[1].name.text == name and #mock.frames == frames)
ui.scripts.OnMouseWheel(ui, 1)
find("Ore"):click("RightButton")
detail(find("Ore"), L.VALUATION_VALUE)
late.hidden, cold[20] = true, true
bagsChanged()
pending()
before = snapshots
combat = true
mock.fire("PLAYER_REGEN_DISABLED")
assert(not ui.shown and not editor.shown and not GameTooltip.owner and not next(ui.events))
mock.fire("ITEM_DATA_LOAD_RESULT", 20, true)
clock.advance()
assert(snapshots == before)
combat, late.hidden, cold[20] = false, false, nil
open()
mock.fire("BAG_UPDATE_DELAYED")
before = snapshots
valuation = false
view.Refresh(false)
clock.advance()
assert(not ui.shown and not next(ui.events) and snapshots == before)
open()
assert(not ui.shown)
valuation = true
open()

-- A row can span both sides of another suffix. Reserve the first two
-- eligible slots, leaving the last Boar, even though the two Boars share a row.
bags = { [0] = {}, [2] = {}, [5] = {} }
stack(0, 1, 2, 1, roll.name, 50, 100, 11)
local middle = stack(0, 2, 2, 1, stale.name, 50, 1000, 12)
local last = stack(0, 3, 2, 1, roll.name, 50, 100, 11)
bagsChanged()
assert(list.SetKeep(2, 2))
total("100c", 0)
assert(find(roll.name).reserved.text == "1" and find(stale.name).reserved.text == "1")
assert(find(roll.name).surplus.text == "1" and find(stale.name).surplus.text == "0")

-- Repeat across three bags with unauctionable copies between eligible slots.
bags[2][1], bags[5][1] = middle, last
stack(0, 2, 2, 1, roll.name, 50, 100, 11).isBound = true
stack(0, 3, 2, 1, roll.name, 50, 100, 11).isLocked = true
stack(2, 2, 2, 1, stale.name, 50, 1000, 12).sellable = false
bagsChanged()
total("100c", 0)
assert(find(roll.name).held.text == "4" and find(stale.name).held.text == "2")
before = snapshots
find(stale.name):click("RightButton")
editor.input:SetText("1")
editor.save:click()
total("1100c", 0)
ui.headers.proceeds:click()
assert(ui.rows[1].name.text == stale.name and ui.rows[1].proceeds.text == "950c")
ui.headers.price:click()
assert(ui.rows[1].name.text == stale.name and ui.rows[1].reserved.text == "0")
ui.surplus:toggle()
find(roll.name):click("RightButton")
editor.input:SetText("2")
editor.save:click()
assert(not find(stale.name) and find(roll.name).surplus.text == "1")
total("100c", 0)
metadata[last.hyperlink].price = nil
view.Refresh(false, { ["2"] = true })
total(L.AUCTION_UNKNOWN, 1)
ui.priced:toggle()
assert(ui.empty.shown and ui.missing.text == L.VALUATION_MISSING:format(1, 1))
metadata[last.hyperlink].price = 125
view.Refresh(false, { ["2"] = true })
total("125c", 0)
assert(find(roll.name).reserved.text == "1" and not find(stale.name))
assert(snapshots == before, "edits, sorting, filters and prices reuse the recorded slot order")
middle.stackCount = 2
bagsChanged()
assert(find(roll.name).reserved.text == "1" and find(stale.name).reserved.text == "1")
total("1125c", 0)

enabled = false
view.Refresh(false)
assert(not ui.shown and not next(ui.events) and #clock.pending == 0)
assert(#searches == 2, "only explicit left-clicks may request an auction search")
print("Bag valuation checks passed (" .. locale .. ")")
