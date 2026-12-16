-- Run from the repository root with Lua 5.1. No game connection or saved data.
local ns, secret = {}, {}
local wallet, combat, locale, snapshot, search = 0, false, "zhCN"
function GetLocale() return locale end
function GetMoney() return wallet end
function GetMoneyString(value)
    assert(value >= 0 and value % 1 == 0, "the native money formatter requires whole copper")
    return value .. "c"
end
function InCombatLockdown() return combat end
function issecretvalue(value) return value == secret end
function wipe(t) for k in pairs(t) do t[k] = nil end end
ITEM_QUALITY_COLORS, WHITE_FONT_COLOR = {}, {r=1, g=1, b=1}

local widget, frames = {}, 0
for _, method in ipairs({"SetSize", "SetPoint", "SetWidth", "SetJustifyH", "SetWordWrap", "SetColorTexture",
    "SetAutoFocus", "SetMaxLetters", "SetTextColor", "SetHighlightTexture", "SetAtlas", "SetTexture",
    "SetAllPoints", "SetHitRectInsets", "SetTexCoord", "EnableMouseWheel"}) do widget[method] = function() end end
function widget:GetParent() return self.parent end
function widget:SetEnabled(value) self.enabled = value end
function widget:SetChecked(value) self.checked = value end
function widget:GetChecked() return self.checked end
function widget:SetScript(event, fn) self.scripts[event] = fn end
widget.HookScript = widget.SetScript
function widget:RegisterEvent(event) self.events[event] = true end
function widget:UnregisterAllEvents() self.events = {} end
function widget:IsShown() return self.visible end
function widget:IsMouseOver() return false end
function widget:IsTruncated() return self.truncated end
function widget:GetText() return self.text end
function widget:SetText(value)
    self.text = tostring(value)
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function widget:SetShown(value)
    if self.visible == value then return end
    self.visible = value
    local fn = self.scripts[value and "OnShow" or "OnHide"]
    if fn then fn(self) end
end
function widget:Show() self:SetShown(true) end
function widget:Hide() self:SetShown(false) end
function widget:Click() self.scripts.OnClick(self) end
function CreateFrame(_, name, parent)
    frames = frames + 1
    local f = setmetatable({visible=true, scripts={}, events={}, parent=parent, text=""}, {__index=widget})
    if name then _G[name] = f end
    return f
end
function widget:CreateTexture() return CreateFrame(nil, nil, self) end
widget.CreateFontString = widget.CreateTexture
function CreateBaseTooltipInfo(getter, link)
    assert(getter=="GetHyperlink")
    return {link=link}
end
GameTooltip = {IsForbidden=function() return false end, Show=function() end}
function GameTooltip:SetOwner(row) self.owner, self.lines, self.info = row, {}, nil end
function GameTooltip:IsOwned(row) return self.owner == row end
function GameTooltip:Hide() self.owner = nil end
function GameTooltip:ProcessInfo(info)
    self.link, self.info, self.lines = info.link, info, {}
    return true
end
function GameTooltip:RebuildFromTooltipInfo()
    self:ProcessInfo(self.info)
    if self.info.rebuildPostCall then self.info.rebuildPostCall(self) end
end
function GameTooltip:SetText(name) self.title = name end
function GameTooltip:AddLine() end
function GameTooltip:AddDoubleLine(label, value)
    assert(not self.lines[label], "duplicate detail line")
    self.lines[label] = value
end

ns.AuctionPrices = {GetVendorSnapshot=function() return snapshot end}
assert(loadfile("Locales.lua"))("LitePlus", ns)
assert(loadfile("Modules/AuctionHelper.lua"))("LitePlus", ns)
ns.AuctionHelper.Search = function(name, hint)
    assert(hint == LitePlusVendorFinder.hint)
    search = name
end
assert(loadfile("Modules/VendorFinder.lua"))("LitePlus", ns)
local finder, parent, L = ns.VendorFinder, CreateFrame(), ns.L
local function item(id, name, vendor, lots)
    local row = {id=id, name=name, vendor=vendor, count=0, cost=0, profit=0, tiers={}}
    for i, lot in ipairs(lots) do
        local count, cost = lot[1], lot[2]
        local profit = count * vendor - cost
        assert(profit > 0)
        row.tiers[i] = {count=count, price=cost/count, cost=cost, profit=profit}
        row.count, row.cost, row.profit = row.count + count, row.cost + cost, row.profit + profit
    end
    return row
end

finder.Refresh(false)
finder.Show(parent)
local ui = LitePlusVendorFinder
local made = frames
finder.Show(parent)
assert(frames == made and ui.empty.text == L.FINDER_FIRST and ui.events.PLAYER_MONEY)
finder.Refresh(true)
assert(ui.empty.text == L.FINDER_SCANNING)
local ore = item(1, "Ore", 1000, {{20,12000}, {50,40000}, {30,27000}})
ore.link = "item:1"
local hide = item(2, "Hide", 800, {{30,15000}, {30,21000}})
local silk = item(3, "Silk", 400, {{40,12000}})
local dust = item(4, "Dust", 2, {{5,3}})
snapshot = {rows={ore,hide,silk,dust}, time=33}
finder.Refresh(false)
local rows = ui.rows
assert(not ui.empty.visible and rows[1].buy.text == "600c – 900c" and rows[1].count.text == "100")
assert(ui.total.text == L.VENDOR_TOTAL:format(4,205) and ui.cost.text:find("127003c") and ui.profit.text:find("37007c"))
assert(rows[4].buy.text == "3c / 5" and not rows[4].toggle.visible, "fractional unit price retains the exact ratio")
rows[1].buy.truncated = true
finder.Refresh(true)
rows[1].scripts.OnEnter(rows[1])
assert(rows[1].buy.text == "600c …" and GameTooltip.lines[L.VENDOR_BUY] == "600c – 900c")
assert(GameTooltip.lines[L.VENDOR_COUNT] == "100" and ui.hint.text:find(L.FINDER_SCANNING,1,true))
for i=1,2 do
    GameTooltip:RebuildFromTooltipInfo()
    assert(GameTooltip.lines[L.VENDOR_COUNT]=="100" and GameTooltip.lines[L.VENDOR_COST]=="79000c"
        and GameTooltip.lines[L.VENDOR_PROFIT]=="21000c" and GameTooltip.lines[L.VENDOR_RATE]=="26.58%",
        "the offer details survive Shift press and release")
end
rows[1].buy.truncated = false
finder.Refresh(false)
rows[1].toggle:Click()
assert(rows[2].tier == ore.tiers[1] and rows[2].profit.text == "+8000c" and rows[4].count.text == "30")
assert(ui.page.text == L.VENDOR_PAGE:format(1,1), "tier rows must not count as additional deals")
assert(rows[5].offer == hide and ui.total.text == L.VENDOR_TOTAL:format(4,205) and ui.profit.text:find("37007c"))
rows[2].scripts.OnEnter(rows[2])
GameTooltip:RebuildFromTooltipInfo()
assert(GameTooltip.link == ore.link and GameTooltip.lines[L.VENDOR_RATE] == "66.67%")
assert(GameTooltip.lines[L.VENDOR_COUNT]=="20" and GameTooltip.lines[L.VENDOR_PROFIT]=="8000c")
local oldTier = GameTooltip.info.rebuildPostCall
rows[2]:Click()
assert(search == ore.name)
rows[5].toggle:Click()
assert(not GameTooltip.owner and rows[2].offer == hide and rows[3].tier == hide.tiers[1])
rows[2].scripts.OnEnter(rows[2])
oldTier(GameTooltip)
assert(GameTooltip.lines[L.VENDOR_COUNT]=="60", "reusing the row discards its old tier")
rows[3].scripts.OnEnter(rows[3])
oldTier(GameTooltip)
assert(GameTooltip.title == hide.name and GameTooltip.lines[L.VENDOR_COUNT]=="30",
    "a prior tier must not write into a different row's tooltip")
rows[2].toggle:Click()
ui.sort:Click()
assert(rows[1].offer == dust and rows[4].offer == ore and snapshot.rows[1] == ore)
ui.sort:Click()
ui.minimum:SetText("0.07")
assert(rows[4].offer == dust)
ui.minimum:SetText("0.071")
assert(rows[3].offer == silk and not rows[4].offer)
ui.rate:SetText("33.33")
assert(rows[1].offer == hide and rows[2].offer == silk and not rows[3].offer)
ui.rate:SetText("33.34")
assert(ui.empty.visible and ui.empty.text == L.VENDOR_EMPTY and ui.profit.text == "")
ui.rate:SetText("-1")
assert(ui.empty.text == L.VENDOR_INVALID)
ui.reset:Click()
ui.affordable:SetChecked(true)
wallet = 36000
ui.affordable:Click()
assert(rows[1].offer == hide and rows[3].offer == dust and not rows[4].offer, "test each row's full cost")
wallet = secret
ui.scripts.OnEvent(ui, "PLAYER_MONEY")
assert(ui.empty.text == L.FINDER_MONEY_UNKNOWN and ui.total.text == "")
wallet = 0
ui.scripts.OnEvent(ui, "PLAYER_MONEY")
assert(ui.empty.text == L.VENDOR_EMPTY)
ui.reset:Click()

-- A burst of delayed item loads updates the active snapshot in place.
snapshot = {rows={}, pending=2, partial=true, time=34}
finder.Refresh(false)
assert(ui.empty.text == L.VENDOR_PENDING:format(2) and ui.hint.text:find(L.VENDOR_PARTIAL,1,true))
snapshot.pending = 0
finder.Refresh(false, true)
assert(ui.empty.visible and ui.empty.text == L.VENDOR_EMPTY, "the last pending item can be unprofitable")
snapshot.rows[1], snapshot.pending = ore, 1
finder.Refresh(false)
rows[1].toggle:Click()
rows[2].scripts.OnEnter(rows[2])
snapshot.pending = 0
finder.Refresh(false, true)
assert(GameTooltip.owner == rows[2] and not ui.hint.text:find(L.VENDOR_PENDING:format(1),1,true),
    "progress alone must not redraw the visible tier or dismiss its tooltip")
snapshot.rows[2], snapshot.pending = hide, 0
finder.Refresh(false)
assert(rows[2].tier == ore.tiers[1] and ui.total.text == L.VENDOR_TOTAL:format(2,160))
assert(ui.cost.text:find("115000c") and ui.profit.text:find("33000c"))

-- Start a long tier list on the last visible line, then follow it across pages.
local lots, many = {}, {}
for i=1,25 do lots[i] = {1, i} end
for i=1,#rows-1 do many[i] = item(100+i, "Herb "..i, 5000, {{1, i}}) end
local long = item(200, "Bulk", 100, lots)
many[#rows] = long
snapshot = {rows=many, time=35}
finder.Refresh(false)
ui.minimum:SetText("1")
assert(not ui.next.enabled and not ui.prev.enabled and rows[#rows].offer == long)
rows[#rows].toggle:Click()
assert(rows[1].tier == long.tiers[1] and rows[1].toggle.visible and ui.prev.enabled)
ui.scripts.OnMouseWheel(ui, -1)
assert(rows[1].tier == long.tiers[12])
finder.Hide()
assert(not ui.visible and not next(ui.events) and not rows[1].offer and not rows[1].tier)
finder.Refresh(false)
finder.Show(parent)
assert(frames == made and ui.minimum.text == "1" and rows[1].tier == long.tiers[12])
ui.next:Click()
assert(rows[3].tier == long.tiers[25] and not rows[4].offer and not ui.next.enabled)
ui.prev:Click()
rows[1].toggle:Click()
assert(not ui.next.enabled and not ui.prev.enabled and rows[#rows].offer == long)
rows[#rows].toggle:Click()
finder.Hide()
local old = setmetatable({snapshot,long}, {__mode="v"})
snapshot, long, many = nil, nil, nil
collectgarbage("collect")
assert(not old[1] and not old[2], "the hidden page must not keep a discarded scan or tier list alive")
combat = true
finder.Show(parent)
assert(not ui.visible)
locale = "enUS"
assert(loadfile("Locales.lua"))("LitePlus", ns)
for key in pairs(L) do
    if key:match("^VENDOR_") then assert(ns.L[key] and ns.L[key] ~= L[key], key) end
end
print("PASS: vendor prices, tier quantities, totals, search, sorting, filters, partial loads, tab switches and pagination")
