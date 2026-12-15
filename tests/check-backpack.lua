-- Lua 5.1, repository root. Argument 1 is ContainerFrame.lua in a complete pinned Forever UI checkout.
-- Execute Blizzard's actual click, split, drag and render methods against simulated containers.
local nativePath = assert(arg[1], "Pass Forever's Mainline/ContainerFrame.lua as argument 1 (see tests/README.md)")
local nativeFile = assert(io.open(nativePath, "rb"))
local native = nativeFile:read("*a")
nativeFile:close()
local sourceRoot = assert(nativePath:gsub("\\", "/"):match("^(.-)/AddOns/"), "Use the path inside a complete Interface/AddOns tree")
local function readSource(path)
    local file = assert(io.open(sourceRoot .. "/AddOns/" .. path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end
local templates = readSource("Blizzard_UIPanelTemplates/Mainline/UIPanelTemplates.xml")
local sharedTemplates = readSource("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml")
assert(loadstring(readSource("Blizzard_FrameXMLUtil/Camelot/NameUtil.lua")))()
do
    local source = readSource("Blizzard_SharedXMLBase/TableUtil.lua")
    assert(loadstring(source:match("function CopyTable%(settings, shallow%).-\nend")))()
end
assert(sharedTemplates:find('<Frame name="ButtonFrameTemplate"', 1, true))
assert(sharedTemplates:find('parentKey="Inset"', 1, true))
assert(sharedTemplates:match('<Frame name="PortraitFrameBaseTemplate".-parentKey="TitleContainer".-parentKey="TitleText"'))
local function loadRange(first, last)
    local start = assert(native:find(first, 1, true), first)
    local finish = assert(native:find(last, start + #first, true), last)
    assert(loadstring(native:sub(start, finish - 1), "@Forever/ContainerFrame.lua"))()
end

local combat, modified, hardware, ready = false, false, false, false
local frames, callbacks, logs = {}, {}, {}
local created, renders, money, sizeQueries = 0, 0, 100782, 0
local sizes = { [0] = 16, [1] = 4, [2] = 0, [3] = 0, [4] = 0, [5] = 6, [-1] = 2 }
local data = { [0] = { { itemID = 100, stackCount = 10, iconFileID = 100, name = "Potion" } },
    [1] = {}, [2] = {}, [3] = {}, [4] = {}, [5] = { { itemID = 200, stackCount = 7, iconFileID = 200, name = "Ore" } }, [-1] = {} }
local cursor, search = nil, ""
local uncached, pendingItems = {}, {}
local secret, bagItems, bagTypes, metadataRequests = {}, {}, {}, {}
for bag = 1, 5 do
    bagItems[bag] = 1000 + bag
    bagTypes[1000 + bag] = { class = 1, subclass = 0, icon = 2000 + bag }
end
local combined, allowed, sortCalls, characterPanels = false, true, 0, {}
local function noop() end
SOUNDKIT = { IG_BACKPACK_OPEN = 1, IG_BACKPACK_CLOSE = 2 }
function PlaySound() end
function InCombatLockdown() return combat end
function issecretvalue(value) return value == secret end
function canaccesstable() return true end
function canaccessallvalues(...) for i=1,select("#",...) do if select(i,...) == secret then return false end end; return true end
function wipe(t) for k in pairs(t) do t[k] = nil end end
function GetLocale() return "enUS" end
function GetMoney() return money end
function UnitName() return "Test", "Surname" end
function RegionalUniqueNamesEnabled() return true end
function GetInventoryItemID(_, slot) return bagItems[slot - 20] end
function ToggleCharacter(panel) characterPanels[#characterPanels + 1] = panel end
Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " },
    InventoryConstants = { NumBagSlots = 4 } }
function GetKeyRingSize() return sizes[-1] end
function ContainerFrame_GetContainerNumSlots(bag) return sizes[bag], sizes[bag] end
function IsModifiedClick(kind) return modified and (kind == nil or kind == "SPLITSTACK") end
function CursorHasItem() return cursor ~= nil end
function GetCursorInfo() return cursor and (cursor.kind or "item"), cursor and cursor.itemID end
function SpellCanTargetItem() return false end
SpellCanTargetItemID = SpellCanTargetItem
function HandleModifiedItemClick() return false end
function MerchantFrame_ResetRefundItem() end
function MerchantFrame_SetRefundItem() end
function ContainerFrame_GetExtendedPriceString() return false end
function BankUtil_IsAccountBankDepositRefundable() return false end
local function hidden() return false end
MerchantFrame = { IsShown = hidden }
BankFrame = { shown = false, IsShown = function(self) return self.shown end, GetActiveBankType = function() return 0 end }
MailFrame = { IsShown = hidden }
TradeFrame = { IsShown = hidden }
C_Cursor = { GetCursorItem = function() return nil end }
C_AuctionHouse = { IsSellItemValid = hidden }
C_ItemSocketInfo = { IsArtifactRelicItem = hidden }
C_MountJournal = { IsItemMountEquipment = hidden }
C_Spell = { TargetSpellIsEnchanting = hidden }
ItemButtonUtil = { MarkItemSelectionFromBag = noop, ClearPendingItemSelectionSource = noop }
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot)
    return { bag = bag, slot = slot, IsValid = function() return slot <= (sizes[bag] or 0) end }
end }
C_Item = {
    DoesItemExist = function(loc) return data[loc.bag][loc.slot] ~= nil end,
    GetItemInfoInstant = function(id)
        local info = bagTypes[id]
        if info then return id, nil, nil, nil, info.icon, info.class, info.subclass end
    end,
    RequestLoadItemDataByID = function(id) metadataRequests[id] = (metadataRequests[id] or 0) + 1 end,
}
EventRegistry = { callbacks = {} }
function EventRegistry:RegisterCallback(event, fn, owner)
    self.callbacks[event] = self.callbacks[event] or {}
    table.insert(self.callbacks[event], { fn = fn, owner = owner })
end
function EventRegistry:UnregisterCallback(event, owner)
    local listeners = self.callbacks[event] or {}
    for index = #listeners, 1, -1 do
        if listeners[index].owner == owner then table.remove(listeners, index) end
    end
end
function EventRegistry:TriggerEvent(event, ...)
    for _, entry in ipairs(self.callbacks[event] or {}) do entry.fn(entry.owner, ...) end
end
EventUtil = { ContinueOnAddOnLoaded = function(name, callback)
    assert(name == "Blizzard_UIPanels_Game")
    if ready then callback() else callbacks[#callbacks + 1] = callback end
end }
Enum = { BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, Keyring = -1 }, ItemClass = { Container = 1, Quiver = 11 } }
UISpecialFrames, SlashCmdList = {}, {}
MoneyFormatterPresets = { CompactWithZero = {} }
MoneyFormatterUtil = { FormatMoney = function(amount) return tostring(amount) end }
GameTooltip = {
    GetOwner = function(self) return self.owner end,
    IsOwned = function(self, owner) return self.owner == owner end,
    SetOwner = function(self, owner) self.owner = owner end,
    SetText = function(self, text) self.text, self.lines = text, {} end,
    AddLine = function(self, text) self.lines[#self.lines + 1] = {text} end,
    AddDoubleLine = function(self, left, right) self.lines[#self.lines + 1] = {left, right} end,
    Show = function(self) self.shown = true end,
    Hide = function(self) self.shown = false; self.owner = nil end,
}
ERR_NOT_IN_COMBAT = "Unavailable in combat"
function ContainerFrame_ShouldDoTutorialChecks() return false end
function ClearItemButtonOverlay() end
function SetItemButtonQuality(button, quality) button.quality = quality end
function SetItemButtonCount(button, count) button.count = count end
function SetItemButtonDesaturated(button, locked) button.locked = locked end
EnchantingItemButtonAnimMixin = { OnLoad = noop, OnHide = noop }
InputUtil = { IsGamepadUIEnabled = hidden }

local function fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function tick()
    for _, frame in ipairs(frames) do if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame) end end
end
local function copy(item, count)
    return { itemID = item.itemID, stackCount = count or item.stackCount, iconFileID = item.iconFileID, name = item.name }
end
C_Container = {
    families = {},
    GetContainerNumFreeSlots = function(bag)
        local count = 0
        for i = 1, sizes[bag] do if not data[bag][i] then count = count + 1 end end
        return count, C_Container.families[bag] or 0
    end,
    GetContainerFreeSlots = function(bag)
        local slots = {}
        for i = sizes[bag], 1, -1 do if not data[bag][i] then slots[#slots+1] = i end end
        return slots
    end,
    HasContainerItem = function(bag, slot) return data[bag][slot] ~= nil end,
    ContainerIDToInventoryID = function(bag) return 20 + bag end,
    SortBags = function() assert(hardware); sortCalls = sortCalls + 1 end,
    GetContainerNumSlots = function(bag) sizeQueries = sizeQueries + 1; return sizes[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local item = data[bag][slot]
        if not item or uncached[item.itemID] then return end
        local result = copy(item)
        result.isLocked = item.isLocked
        result.isFiltered = search ~= "" and not item.name:lower():find(search:lower(), 1, true)
        return result
    end,
    GetContainerItemQuestInfo = function() return {} end,
    GetContainerItemLink = function(bag, slot) return data[bag][slot] and ("item:" .. data[bag][slot].itemID) end,
    SetItemSearch = function(text) search = text; fire("INVENTORY_SEARCH_UPDATE") end,
    PickupContainerItem = function(bag, slot)
        assert(hardware, "pickup outside a mouse event")
        local item = data[bag][slot]
        if item and item.isLocked then return end
        if cursor and bag == 5 and cursor.itemID ~= 200 then return end
        if cursor and item and cursor.itemID == item.itemID then
            item.stackCount = item.stackCount + cursor.stackCount
            cursor = nil
        else
            data[bag][slot], cursor = cursor, item
        end
        logs[#logs + 1] = { "pickup", bag, slot }
    end,
    UseContainerItem = function(bag, slot)
        assert(hardware, "use outside a mouse event")
        assert(data[bag][slot])
        logs[#logs + 1] = { BankFrame.shown and "bank" or "use", bag, slot }
    end,
    SplitContainerItem = function(bag, slot, count)
        assert(hardware and count < data[bag][slot].stackCount)
        cursor = copy(data[bag][slot], count)
        data[bag][slot].stackCount = data[bag][slot].stackCount - count
        logs[#logs + 1] = { "split", bag, slot, count }
    end,
}
StackSplitFrame = {
    Hide = function(self)
        if self.owner then self.owner.hasStackSplit = nil end
        self.owner = nil
    end,
    OpenStackSplitFrame = function(self, count, owner)
        self.count, self.owner = count, owner
        owner.hasStackSplit = 1
    end,
}

function CreateFromMixins(mixin)
    local result = {}
    for k, v in pairs(mixin) do result[k] = v end
    return result
end
function CallErrorHandler(err) error(err) end
assert(loadstring(readSource("Blizzard_ObjectAPI/Mainline/Item.lua")))()
function C_Item.GetItemID(loc) return data[loc.bag][loc.slot].itemID end
function C_Item.IsItemDataCached(loc) return not uncached[C_Item.GetItemID(loc)] end
ItemEventListener = {}
function ItemEventListener:AddCancelableCallback(id,callback)
    if not uncached[id] then callback(id, true); return noop end
    local waiting = { id = id, callback = callback }
    pendingItems[#pendingItems + 1] = waiting
    return function() waiting.cancelled = true end
end
local function hasItemWait(id)
    for _, request in ipairs(pendingItems) do
        if request.id == id and not request.cancelled then return true end
    end
    return false
end
local function finishItemLoad(id, failed)
    if not failed then uncached[id] = nil end
    local queue = pendingItems
    pendingItems = {}
    for _, request in ipairs(queue) do
        if request.id == id then
            if not request.cancelled then request.callback(id, not failed) end
        else
            pendingItems[#pendingItems + 1] = request
        end
    end
end

BaseContainerFrameMixin, ContainerFrameMixin = {}, {}
loadRange("function BaseContainerFrameMixin:UpdateSearchResults()", "function ContainerFrame_OnEvent")
loadRange("function ContainerFrameMixin:UpdateCooldowns()", "function ContainerFrameMixin:UpdateItemContextMatching()")
loadRange("function ContainerFrameMixin:UpdateItems()", "function ContainerFrameMixin:UpdateIfShown()")
loadRange("function ContainerFrameItemButton_OnClick(self, button)", "function ContainerFrameItemButton_CalculateItemTooltipAnchors")
loadRange("ContainerFrameItemButtonMixin = {};", "-- NOTE: Tutorials hook this")
loadRange("local function SplitStack(button, split)", "function ContainerFrameItemButtonMixin:UpdateQuestItem")
loadRange("function ContainerFrameItemButtonMixin:SetIsExtended", "function ContainerFrameItemButtonMixin:CheckForTutorials")
local originalRender = ContainerFrameMixin.UpdateItems
ContainerFrameMixin.UpdateItems = function(self) renders = renders + 1; originalRender(self) end

local Methods = {}
function Methods:SetScript(k, f) self.scripts[k] = f end
function Methods:HookScript(k, f)
    local old = self.scripts[k]
    self.scripts[k] = function(...) if old then old(...) end; f(...) end
end
function Methods:RegisterEvent(k) self.events[k] = true end
function Methods:UnregisterEvent(k) self.events[k] = nil end
function Methods:UnregisterAllEvents() self.events = {} end
function Methods:GetParent() return self.parent end
function Methods:GetName() return self.name end
function Methods:SetParent(parent)
    assert(not combat, "native bag reparented during combat")
    local visibleBefore = self:IsVisible()
    if self.parent then
        for i, child in ipairs(self.parent.children) do
            if child == self then table.remove(self.parent.children, i); break end
        end
    end
    self.parent = parent
    if parent then parent.children[#parent.children + 1] = self end
    if visibleBefore ~= self:IsVisible() then
        local event = self:IsVisible() and "OnShow" or "OnHide"
        local function notify(frame)
            if frame.scripts[event] then frame.scripts[event](frame) end
            for _, child in ipairs(frame.children) do if child.shown then notify(child) end end
        end
        notify(self)
    end
end
function Methods:SetUserPlaced(value) self.userPlaced = value end
function Methods:SetTitle(value) self.title = value end
function Methods:GetRight()
    if self == UIParent then return self.width end
    return self.right or UIParent.width + self.point[4]
end
function Methods:GetBottom()
    if self == UIParent then return 0 end
    return self.bottom or self.point[5]
end
function Methods:SetID(id) assert(not combat); self.id = id end
function Methods:GetID() return self.id end
function Methods:SetAttribute(k, v) assert(not combat); self[k] = v end
function Methods:SetSize(w, h) assert(not combat); self.width, self.height = w, h end
function Methods:SetHeight(h) assert(not combat); self.height = h end
function Methods:GetFrameLevel() return self.frameLevel or (self.parent and self.parent:GetFrameLevel() + 1) or 0 end
function Methods:SetFrameLevel(level) self.frameLevel = level end
function Methods:SetScale(s) assert(not combat); self.scale = s end
function Methods:GetHeight() return self.height end
function Methods:SetPoint(...)
    assert(not combat)
    self.point = { ... }
    self.points = self.points or {}
    self.points[self.point[1]] = self.point
end
function Methods:ClearAllPoints() assert(not combat); self.point = nil; self.points = {} end
function Methods:SetAllPoints(target) assert(not combat); self.allPoints = target end
function Methods:SetShown(shown)
    if self.shown == shown then return end
    local visibleBefore = self:IsVisible()
    self.shown = shown
    if visibleBefore == self:IsVisible() then return end
    local event = shown and "OnShow" or "OnHide"
    local function notify(frame)
        if frame.scripts[event] then frame.scripts[event](frame) end
        for _, child in ipairs(frame.children) do if child.shown then notify(child) end end
    end
    notify(self)
end
function Methods:Show() self:SetShown(true) end
function Methods:Hide() self:SetShown(false) end
function Methods:IsShown() return self.shown end
function Methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Methods:SetText(text) self.text = text; if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
function Methods:GetText() return self.text or "" end
function Methods:GetMaxLetters() return self.maxLetters end
function Methods:SetMaxLetters(max) self.maxLetters = max end
function Methods:IsInIMECompositionMode() return self.composing end
function Methods:StartMoving() assert(not combat); self.moving = true end
function Methods:StopMovingOrSizing() self.moving = false end
function Methods:SetHasItem(v) self.hasItem = v end
function Methods:SetItemButtonTexture(v) self.texture = v end
function Methods:SetMatchesSearch(v) self.matchesSearch = v end
function Methods:SetItemLocationCallback(cb) self.locationCallback = cb end
function Methods:CheckForTutorials() return false end
function Methods:EnableMouse(value) self.mouseEnabled = value end
function Methods:SetToplevel(value) self.toplevel = value end
function Methods:SetEnabled(value) self.enabled = value end
function Methods:SetMotionScriptsWhileDisabled(value) self.motionWhileDisabled = value end
function Methods:SetAlpha(value) self.alpha = value end
function Methods:SetNormalTexture(value) self.normalTexture = value end
function Methods:SetNormalAtlas(value) self.normalAtlas = value end
function Methods:SetAtlas(value) self.atlas = value end
function Methods:SetTexture(value) self.texture = value end
function Methods:SetVertexColor(r, g, b) self.vertexColor = { r, g, b } end
function Methods:SetPanExtent(value) self.pan = value end
function Methods:FullUpdate()
    if self.scrollChild then self.scrollBar:SetShown(self.scrollChild.height > self.height) end
end
function Methods:SetHighlightTexture(value) self.highlightTexture = value end
function Methods:SetOwner(owner) self.owner = owner end
function Methods:ClearLines() self.lines = {} end
function Methods:AddLine(text) self.lines[#self.lines + 1] = { text } end
function Methods:AddDoubleLine(left, right) self.lines[#self.lines + 1] = { left, right } end
function Methods:SetFontObject() end
function Methods:SetJustifyH(value) self.justifyH = value end
function Methods:SetJustifyV(value) self.justifyV = value end
for _, key in ipairs({ "SetFrameStrata", "SetMovable", "SetClampedToScreen", "RegisterForDrag", "RegisterForClicks",
    "SetAutoFocus", "ClearFocus", "SetColorTexture", "SyncAppearanceWithHasItem", "UpdateQuestItem", "UpdateNewItem",
    "UpdateJunkItem", "UpdateItemContextMatching", "UpdateCooldown", "SetReadable", "CheckUpdateTooltip" }) do Methods[key] = noop end
function CreateFrame(kind, name, parent, template)
    assert(not combat, "frame allocated during combat")
    created = created + 1
    local frame = setmetatable({ scripts = {}, events = {}, children = {}, parent = parent, name = name, shown = true, template = template }, { __index = Methods })
    frame.mouseEnabled = kind == "ItemButton" or kind == "Button" or kind == "EditBox"
    if parent then parent.children[#parent.children + 1] = frame end
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    if template == "SharedNoHeaderTooltipTemplate" then
        frame.TextLeft1 = CreateFrame("FontString", nil, frame)
        frame.TextRight1 = CreateFrame("FontString", nil, frame)
    elseif template == "ButtonFrameTemplate" then
        frame.TitleContainer = CreateFrame("Frame", nil, frame)
        frame.TitleContainer.TitleText = frame.TitleContainer:CreateFontString()
        frame.TitleContainer.TitleText:SetPoint("TOP", 0, -5)
        frame.Inset = CreateFrame("Frame", nil, frame)
        frame.Bg = CreateFrame("Texture", nil, frame)
        frame.CloseButton = CreateFrame("Button", nil, frame)
        frame.CloseButton:SetScript("OnClick", function() frame:Hide() end)
    elseif template == "ContainerFrameItemButtonTemplate" then
        assert(kind == "ItemButton")
        frame.shown = false
        for k, fn in pairs(ContainerFrameItemButtonMixin) do frame[k] = fn end
        frame.Highlight = CreateFrame("Frame", nil, frame)
        frame.BagIndicator = frame:CreateTexture()
        frame.BagIndicator:Hide()
        frame:OnLoad()
        frame.scripts.OnClick = frame.OnClick
        frame.scripts.OnDragStart = frame.OnDragStart
        frame.scripts.OnReceiveDrag = frame.OnReceiveDrag
        frame.scripts.OnHide = frame.OnHide
    end
    return frame
end
function Methods:CreateTexture() return CreateFrame("Texture", nil, self) end
function Methods:CreateFontString() return CreateFrame("FontString", nil, self) end
UIParent = CreateFrame("Frame"); UIParent.height, UIParent.width = 900, 1600
do
    local source = readSource("Blizzard_UIPanelTemplates/Shared/UIPanelTemplatesShared.lua")
    assert(loadstring(source:sub(1, assert(source:find("SQUARE_BUTTON_TEXCOORDS", 1, true)) - 1)))()
    SearchBoxTemplate_OnTextChanged = noop
    for _, name in ipairs({"BagItemSearchBox", "BankItemSearchBox"}) do
        local box = CreateFrame("EditBox", name, UIParent, "BagSearchBoxTemplate")
        box:Hide()
        box:SetMaxLetters(15)
        box.clearButton = { Click = function() box:SetText("") end }
        box:SetScript("OnTextChanged", BagSearch_OnTextChanged)
        box:SetScript("OnHide", BagSearch_OnHide)
    end
end
function ButtonFrameTemplate_HidePortrait(frame) frame.portraitHidden = true end
function ButtonFrameTemplate_HideButtonBar(frame) frame.buttonBarHidden = true end
ScrollBoxConstants = { UpdateImmediately = 1 }
function CreateScrollBoxLinearView() return {} end
ScrollUtil = {
    InitScrollBoxWithScrollBar = function(box, bar)
        box.scrollBar = bar
        for _, child in ipairs(box.children) do if child.scrollable then box.scrollChild = child end end
    end,
    AddManagedScrollBarVisibilityBehavior = noop,
}

-- Run the native nesting of bag open/close/toggle entry points.
function hooksecurefunc(owner, name, hook)
    if type(owner) == "string" then owner, name, hook = _G, owner, name end
    local original = assert(owner[name], name)
    owner[name] = function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end
end
NUM_CONTAINER_FRAMES, NUM_TOTAL_BAG_FRAMES, KEYRING_CONTAINER = 7, 5, -1
for i = 1, NUM_CONTAINER_FRAMES do
    local frame = CreateFrame("Frame", "ContainerFrame" .. i, UIParent)
    frame.id = i == 7 and -1 or i - 1
    frame:Hide()
    frame.IsBackpack = function(self) return self.id == 0 end
    frame.Update = noop
end
ContainerFrameCombinedBags = CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent)
ContainerFrameCombinedBags.id = 0
ContainerFrameCombinedBags:Hide()
function ContainerFrameCombinedBags:IsBagOpen(id)
    return self:IsShown() and id >= 0 and id <= 4
end
local bagBarButtons = {}
for _, bag in ipairs({ 0, 1, 2, 3, 4, 5, -1 }) do
    local button = CreateFrame("Button", nil, UIParent)
    button.bagID = bag
    function button:GetBagID() return self.bagID end
    function button:GetIsBarExpanded() return not self.collapsed end
    button.SlotHighlightTexture = button:CreateTexture()
    button.SlotHighlightTexture:Hide()
    bagBarButtons[#bagBarButtons + 1] = button
end
MainMenuBarBagManager = { EnumerateBagButtons = function() return ipairs(bagBarButtons) end }
local function nativeHighlight(_, frame)
    for _, button in ipairs(bagBarButtons) do
        local matches = frame == ContainerFrameCombinedBags and button.bagID >= 0 and button.bagID <= 4
            or frame ~= ContainerFrameCombinedBags and frame:GetID() == button.bagID
        if matches then button.SlotHighlightTexture:SetShown(frame:IsShown()) end
    end
end
EventRegistry:RegisterCallback("ContainerFrame.OpenBag", nativeHighlight, MainMenuBarBagManager)
EventRegistry:RegisterCallback("ContainerFrame.CloseBag", nativeHighlight, MainMenuBarBagManager)
for i = 0, NUM_CONTAINER_FRAMES do
    local frame = i == 0 and ContainerFrameCombinedBags or _G["ContainerFrame" .. i]
    frame:SetScript("OnShow", function(self) EventRegistry:TriggerEvent("ContainerFrame.OpenBag", self) end)
    frame:SetScript("OnHide", function(self) EventRegistry:TriggerEvent("ContainerFrame.CloseBag", self) end)
end
ContainerFrameSettingsManager = {
    IsUsingCombinedBags = function(_, id) return combined and (id == nil or id >= 0 and id <= 4) end,
    MarkBagsShownDirty = noop,
}
function ContainerFrame_AllowedToOpenBags() return allowed end
function ContainerFrame_IsHeldBag(id) return id >= 0 and id <= 5 or id == -1 end
function ContainerFrame_IsGenericHeldBag(id) return id >= 0 and id <= 4 end
function ContainerFrameUtil_GetShownFrameForID(id)
    for i = 1, NUM_CONTAINER_FRAMES do
        local frame = _G["ContainerFrame" .. i]
        if frame:IsShown() and frame.id == id then return frame, i end
    end
end
function ContainerFrame_GetOpenFrame(id) return _G["ContainerFrame" .. (id == -1 and 7 or id + 1)] end
function ContainerFrame_GenerateFrame(frame, _, id) frame.id = id; frame:Show() end
function CanAutoSetGamePadCursorControl() return false end
function GetCVarBool() return true end
function UpdateNewItemList() end
function ContainerFrame_UpdateAll() end
function SetButtonPulse() end
C_ActionBar = { ShouldShowKeyring = function() return true end }
ItemButtonUtil.ItemContextMatchResult = { Match = 1 }
ItemButtonUtil.GetItemContextMatchResultForContainer = function() return 1 end
loadRange("function ToggleBackpack_Combined()", "local ContainerFrame_GetBestFilterIcon;")
loadRange("local function OpenBag_Combined(id, force)", "function UpdateNewItemList")
loadRange("local function OpenAllBagsInternal()", "function ContainerFrameUtil_GetItemButtonAndContainer")

local function loadBackpack(ns)
    assert(loadfile("Modules/BackpackLayout.lua"))("LitePlus", ns)
    assert(loadfile("Modules/Backpack.lua"))("LitePlus", ns)
end

local ns = {}
assert(loadfile("Core.lua"))("LitePlus",ns)
do
    local unit, regional = UnitName, RegionalUniqueNamesEnabled
    assert(ns.GetPlayerName() == "Test Surname")
    for _, suffix in ipairs({false, "", secret}) do
        UnitName = function() return "Test", suffix or nil end
        assert(ns.GetPlayerName() == "Test")
    end
    UnitName = function() return secret, "Surname" end
    assert(ns.GetPlayerName() == nil)
    UnitName, RegionalUniqueNamesEnabled = unit, function() return false end
    assert(ns.GetPlayerName() == "Test")
    RegionalUniqueNamesEnabled = regional
end
assert(loadfile("Locales.lua"))("LitePlus", ns)
loadBackpack(ns)
do
    local layout = ns.BackpackLayout
    local previous = assert(layout.Read({}))
    local _, groups, height = layout.Arrange(previous, { reagentBag = true })
    assert(groups[0].count == 20 and not groups.reagentBag.y and groups.keyring.y == 96 and height == 137)
    -- A size change followed by a cold bag must leave the whole previous snapshot usable.
    sizes[0], bagItems[5] = 20, 1505
    local partial, missing = layout.Read(previous)
    assert(not partial and missing == 1505 and not metadataRequests[missing])
    sizes[0], bagItems[5] = 16, 1005
    assert(previous[0].count == 16 and layout.Read(previous) == previous)
end
local disabled = { L = ns.L }
assert(loadfile("Core.lua"))("LitePlus", disabled)
loadBackpack(disabled)
local savedPosition = { x = -75, y = 120 }
local savedDisabled = { backpackPreview = { enabled = false, position = savedPosition, collapsed = { keyring = false } } }
disabled.Backpack.Initialize(savedDisabled)
assert(not disabled.Backpack.IsEnabled() and savedDisabled.backpackPreview.position == savedPosition
    and savedDisabled.backpackPreview.collapsed.keyring == false, "an existing disabled setting and saved layout must be preserved")
local db = { inventory = { keep = true } }
ns.Backpack.Initialize(db)
local function toggle(target) (target or ns).Backpack.Toggle(); tick() end
assert(ns.Backpack.IsEnabled() and not LitePlusBackpack)
local settings, actions = {}, {}
Settings = {
    VarType = { Boolean = "boolean" },
    RegisterVerticalLayoutCategory = function() return { GetID = function() return 1 end }, { AddInitializer = noop } end,
    RegisterProxySetting = function(_, key, _, _, default, get, set)
        settings[key] = { default = default, get = get, set = set }; return settings[key]
    end,
    CreateCheckbox = noop, RegisterAddOnCategory = noop, CreateElementInitializer = function() return {} end,
}
function CreateSettingsListSectionHeaderInitializer() return {} end
function CreateSettingsCheckboxWithButtonInitializer(_, caption, callback) actions[caption] = callback; return {} end
StaticPopupDialogs, DELETE, CANCEL = {}, "Delete", "Cancel"
for _, name in ipairs({ "MovableBags", "Inventory", "AuctionPrices", "ItemTips", "MinimapButton", "LevelingWindow", "QuestPins", "QuestDots" }) do
    ns[name] = { defaultEnabled = true, IsEnabled = noop, SetEnabled = noop, ResetPositions = noop, Refresh = noop,
        ShowGoldTooltip = noop, HideGoldTooltip = noop }
end
assert(loadfile("Settings.lua"))("LitePlus", ns)
ns.RegisterSettings()
local setting = assert(settings.LitePlus_BackpackPreview)
assert(setting.default == true and setting.get() == true)
setting.set(true)
assert(not LitePlusBackpack)
combat = true
ready = true
for _, callback in ipairs(callbacks) do callback() end
tick()
assert(not LitePlusBackpack)
combat = false
fire("PLAYER_REGEN_ENABLED"); tick()
local window = assert(LitePlusBackpack)
assert(not window:IsShown() and db.inventory.keep)
assert(window.Bg and window.Inset and not window.Inset:IsShown() and window.portraitHidden and window.buttonBarHidden)
do
    local title = window.TitleContainer.TitleText
    assert(not title.points.TOP and title.allPoints == window.TitleContainer, "replace the fixed title offset with the title bar bounds")
    assert(title.justifyH == "CENTER" and title.justifyV == "MIDDLE")
end
local itemButtonCount = 0
for _, frame in ipairs(frames) do
    if frame.template == "ContainerFrameItemButtonTemplate" then itemButtonCount = itemButtonCount + 1 end
end
assert(itemButtonCount == 28, "only actual slots need preallocation with combat relayout disabled")
local function item(bag, slot)
    for _, group in ipairs(window.Content.children) do
        if group.id == bag then for _, child in ipairs(group.children) do if child.id == slot then return child end end end
    end
    error("button missing")
end
local function input(button, event, arg)
    hardware = true
    button.scripts[event](button, arg)
    hardware = false
end
local potion, ore = item(0, 1), item(5, 1)
local reagentSection = window.Sections.reagentBag
local keySection = window.Sections.keyring
local reagentButton, keyButton = reagentSection.button, keySection.button
local function itemY(button) return button.point[2].point[5] + button.point[5] end
assert((not db.backpackPreview.collapsed.keyring) == false and not item(-1, 1):IsShown())
assert(not keySection.divider:IsShown() and not keySection.frame:IsShown())
assert(keyButton:IsShown() and keyButton.Icon.width == 17)
assert(keyButton.Icon.atlas == "greatVault-keyHole_line" and not keyButton.Icon.texture)
assert(keyButton.Icon.vertexColor[1] == 0.85 and keyButton.Icon.vertexColor[2] == 0.70 and keyButton.Icon.vertexColor[3] == 0.17)
assert(not window.CurrencyButton.Icon.vertexColor and not reagentButton.Icon.vertexColor)
assert((not db.backpackPreview.collapsed.reagentBag) == true and reagentButton:IsShown() and reagentButton.Icon.width == 17)
assert(reagentButton.Icon.atlas == "Professions_Tracking_Herb")
assert(keyButton.point[2] == reagentButton.point[2] + 37)
local allocations = created
combat = true
fire("PLAYER_REGEN_DISABLED")
uncached[100] = true
do
    local checks, copies, getSize, copy = 0, 0, ns.GetBagSize, CopyTable
    local metadata, info = 0, C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(...) metadata = metadata + 1; return info(...) end
    ns.GetBagSize = function(bag) checks = checks + 1; return getSize(bag) end
    CopyTable = function(...) copies = copies + 1; return copy(...) end
    local before = renders
    for i = 1, 100 do fire("BAG_UPDATE_DELAYED"); tick() end
    assert(checks == 500 and copies == 0 and metadata == 0 and renders == before,
        "only size-check the backpack, keyring and three unequipped slots while hidden")
    checks = 0
    actions[ns.L.OPEN_BACKPACK_PREVIEW](); tick()
    assert(checks == 7 and copies == 0 and renders == before + 1, "check each bag once on open")
    fire("BAG_UPDATE_DELAYED"); tick()
    assert(checks == 14 and copies == 0 and renders == before + 2, "reuse a stable layout")
    ns.GetBagSize, CopyTable, C_Item.GetItemInfoInstant = getSize, copy, info
    print("PASS: one layout read on open, no copies for unchanged bags, no hidden metadata lookups")
end
assert(window:IsShown() and created == allocations)
assert(hasItemWait(100) and not potion:IsVisible() and potion.count == nil and ore:IsVisible() and ore.count == 7)
assert(not window.FreeSlots and not window.SpaceButton, "no free-slot label or hover region beside money")
EventRegistry:TriggerEvent("BagSlot.OnEnter", bagBarButtons[1])
assert(item(0, 2).BagIndicator:IsVisible() and not item(1, 1).BagIndicator:IsShown())
finishItemLoad(100);tick()
assert(potion.BagIndicator:IsVisible() and not ore.BagIndicator:IsShown())
EventRegistry:TriggerEvent("BagSlot.OnLeave", bagBarButtons[1])
assert(not potion.BagIndicator:IsShown())
assert(not hasItemWait(100) and potion:IsVisible() and created == allocations)
assert(potion.count == 10 and ore.count == 7)
assert(potion.locationCallback():IsValid() and potion:GetBagID() == 0 and ore:GetBagID() == 5)
assert(potion.point[4] == 0 and ore.point[4] == 0 and itemY(ore) < itemY(potion))
assert(reagentSection.divider:IsShown() and window.Money.text == "100782")
input(potion, "OnClick", "RightButton")
assert(logs[#logs][1] == "use" and logs[#logs][2] == 0)
input(ore, "OnDragStart", "LeftButton")
input(item(1, 1), "OnReceiveDrag")
assert(not cursor and data[1][1].itemID == 200 and data[5][1] == nil)
modified = true
input(potion, "OnClick", "LeftButton")
assert(StackSplitFrame.owner == potion and StackSplitFrame.count == 10)
hardware = true; potion:SplitStack(3); hardware = false
modified = false
input(item(0, 2), "OnReceiveDrag")
assert(data[0][1].stackCount == 7 and data[0][2].stackCount == 3)
input(item(0, 2), "OnDragStart", "LeftButton")
input(item(5, 2), "OnReceiveDrag")
assert(cursor and not data[5][2])
input(item(0, 2), "OnReceiveDrag")
fire("BAG_UPDATE_DELAYED"); tick()
assert(potion.count == 7 and item(1, 1).count == 7 and created == allocations)
data[0][1].isLocked = true
fire("ITEM_LOCK_CHANGED", 0, 1); tick(); assert(potion.locked)
input(potion, "OnDragStart", "LeftButton"); assert(not cursor)
data[0][1].isLocked = false
window.Search:SetText("ore"); tick()
assert(not potion.matchesSearch and item(1, 1).matchesSearch)
window.Search.composing = true; window.Search:SetText("potion"); assert(search == "ore")
window.Search.composing = false; window.Search:SetText("potion"); tick(); assert(potion.matchesSearch and not item(1, 1).matchesSearch)
window.Search:SetText(""); tick(); assert(potion.matchesSearch and item(1, 1).matchesSearch)
BankFrame.shown = true;input(potion, "OnClick", "RightButton");assert(logs[#logs][1] == "bank" and BankFrame.shown)
BankFrame.shown = false
BagItemSearchBox:SetText("native filter")
SlashCmdList.LITEPLUSBACKPACK();tick();assert(not window:IsShown() and search == "native filter")
SlashCmdList.LITEPLUSBACKPACK();tick();assert(window:IsShown() and search == "" and created == allocations)
do
    local function checkSearch(text)
        assert(search == text and window.Search:GetText() == text)
        assert(BagItemSearchBox:GetText() == text and BankItemSearchBox:GetText() == text)
        assert(potion.matchesSearch == (text ~= "ore") and item(1, 1).matchesSearch == (text ~= "potion"))
    end
    assert(window.Search:GetMaxLetters() == BankItemSearchBox:GetMaxLetters())
    window.Search:SetText("ore")
    BankItemSearchBox:Show()
    checkSearch("ore")
    BankItemSearchBox:SetText("potion")
    checkSearch("potion")
    window.Search.composing = true
    window.Search:SetText("o")
    assert(search == "potion" and BankItemSearchBox:GetText() == "potion")
    window.Search.composing = false
    window.Search:SetText("ore")
    checkSearch("ore")
    toggle()
    assert(not window:IsShown() and search == "ore" and BankItemSearchBox:GetText() == "ore")
    BankItemSearchBox:SetText("potion")
    toggle()
    checkSearch("potion")
    BankItemSearchBox:SetText("")
    checkSearch("")
    window.Search:SetText("ore")
    BankItemSearchBox:Hide()
    assert(search == "ore" and window.Search:GetText() == "ore" and not potion.matchesSearch)
    window.Search:SetText("")
    print("PASS: shared bank search, either opening and closing order, clear and IME")
end
print("PASS: enabled default, preserved disabled settings, late UI load, first combat open, genuine native use/drag/drop/Shift-split, reagent rejection, locks, two-area search, native bank context and combat reopen")

-- A structural change is postponed until out of combat. Ordinary item refreshes use the same buttons.
sizes[1] = 8
fire("BAG_CONTAINER_UPDATE");tick();assert(not window:IsShown() and created == allocations)
combat = false;fire("PLAYER_REGEN_ENABLED");tick()
toggle();assert(window:IsShown() and item(1, 8):IsShown())
assert(potion == item(0, 1) and ore == item(5, 1))
sizes[5] = 0;fire("BAG_CONTAINER_UPDATE");tick();assert(not reagentSection.divider:IsShown())
sizes[5] = 6;fire("BAG_CONTAINER_UPDATE");tick();assert(reagentSection.divider:IsShown())
window:Hide();sizes[2] = 43;fire("BAG_CONTAINER_UPDATE");tick();allocations = created
combat = true;toggle();assert(window:IsShown() and item(2, 43):IsShown() and created == allocations)
ns.Backpack.SetEnabled(false);assert(window:IsShown(), "takeover changes defer in combat")
combat = false; fire("PLAYER_REGEN_ENABLED"); tick(); assert(not window:IsShown())
local oldRenders = renders;fire("BAG_UPDATE_DELAYED");tick();assert(renders == oldRenders)
combat = false
local registrations = #UISpecialFrames
ns.Backpack.SetEnabled(true);tick();assert(#UISpecialFrames == registrations)
print("PASS: capacity changes deferred during combat; reagent equip/unequip and hidden bag growth; stable bag/slot binding; stop on disable and no duplicate window")

toggle()
assert(window:IsShown())
-- A load must restore the button without another bag event. Other slots remain live.
uncached[100] = true
data[0][1].stackCount = 9
fire("BAG_UPDATE_DELAYED"); tick()
local beforeLoad = renders
assert(hasItemWait(100) and not potion:IsVisible() and potion.count ~= 9)
combat = true
finishItemLoad(100);tick()
assert(not hasItemWait(100) and potion:IsVisible() and potion.count == 9 and renders == beforeLoad + 1)
assert(created == allocations)

-- Closing or disabling cancels the native wait. A late callback cannot redraw a hidden window.
uncached[100] = true
fire("BAG_UPDATE_DELAYED"); tick(); assert(hasItemWait(100))
toggle(); assert(not hasItemWait(100))
beforeLoad = renders;finishItemLoad(100);tick();assert(renders == beforeLoad)
toggle();assert(potion.count == 9)
uncached[100] = true
fire("BAG_UPDATE_DELAYED");tick();ns.Backpack.SetEnabled(false)
assert(hasItemWait(100) and window:IsShown(), "combat defers the whole native-window handoff")
combat = false; fire("PLAYER_REGEN_ENABLED"); tick()
assert(not hasItemWait(100))
beforeLoad = renders;finishItemLoad(100);tick();assert(renders == beforeLoad)
combat = false
ns.Backpack.SetEnabled(true);tick();toggle()

-- A later bag update cancels the obsolete continuation before the original item's data returns.
data[0][2] = nil
uncached[100] = true
fire("BAG_UPDATE_DELAYED");tick();assert(hasItemWait(100))
data[0][1] = {itemID=300,stackCount=2,iconFileID=300,name="Replacement"}
fire("BAG_UPDATE_DELAYED");tick();assert(potion.texture == 300 and potion.count == 2)
beforeLoad = renders;finishItemLoad(100);tick();assert(renders == beforeLoad and potion.texture == 300)

-- Test the inherited OnHide instead of assuming that closing also closes the split dialog.
modified = true
input(potion,"OnClick","LeftButton");assert(StackSplitFrame.owner == potion)
modified = false
toggle();assert(StackSplitFrame.owner == nil)
print("PASS: native UpdateExtended; independent item loads during combat; close/disable cancels waits; slot reuse ignores old loads; split dialog closes with the window")

do
    local first, second = item(1, 1), item(1, 2)
    local oldA, oldB, oldPotion = data[1][1], data[1][2], data[0][1]
    local function insert(id)
        return { itemID = id, stackCount = 1, iconFileID = id, name = "Test" .. id }
    end
    data[0][1] = insert(100)
    toggle();assert(potion.texture == 100)
    data[1][1], data[1][2], data[0][1] = insert(301), insert(302), insert(400)
    uncached[301], uncached[302] = true, true
    fire("BAG_UPDATE_DELAYED");tick()
    assert(potion.texture == 400 and potion:IsVisible() and not first:IsVisible() and not second:IsVisible())
    local use = C_Container.UseContainerItem
    C_Container.UseContainerItem = function(bag,slot,...)
        assert(potion.texture == data[bag][slot].iconFileID and data[bag][slot].itemID == 400)
        return use(bag,slot,...)
    end
    input(potion,"OnClick","RightButton")
    C_Container.UseContainerItem = use
    local get, reads, oldSizes, priorRenders = C_Container.GetContainerItemInfo, 0, sizeQueries, renders
    C_Container.GetContainerItemInfo = function(...) reads = reads + 1; return get(...) end
    data[0][1].isLocked = true
    fire("ITEM_LOCK_CHANGED",0,1);tick()
    fire("ITEM_LOCK_CHANGED",0);fire("ITEM_LOCK_CHANGED",secret,1)
    assert(potion.locked and reads == 1 and renders == priorRenders and sizeQueries == oldSizes)
    C_Container.GetContainerItemInfo = get
    window.Search:SetText("Test");tick()
    assert(hasItemWait(301) and hasItemWait(302) and renders == priorRenders)
    finishItemLoad(301);tick()
    assert(first:IsVisible() and first.texture == 301 and not second:IsVisible() and hasItemWait(302))
    finishItemLoad(302,true);tick()
    assert(not second:IsVisible() and not hasItemWait(302))
    uncached[302] = nil
    window.Search:SetText("")
    -- Updating a different bag cannot restart outstanding loads or delay another stack of the same item.
    local registrations, reads = 0, 0
    local register = ItemEventListener.AddCancelableCallback
    function ItemEventListener:AddCancelableCallback(...)
        registrations=registrations+1
        return register(self,...)
    end
    data[1][1], data[1][2], data[0][1] = insert(303), insert(303), insert(304)
    uncached[303],uncached[304] = true,true
    for i=1,4 do fire("BAG_UPDATE_DELAYED");tick() end
    assert(registrations==2 and not first:IsVisible() and not second:IsVisible() and not potion:IsVisible())
    C_Container.GetContainerItemInfo = function(...) reads=reads+1;return get(...) end
    oldSizes=sizeQueries
    finishItemLoad(303);tick()
    assert(reads==2 and sizeQueries==oldSizes and registrations==2)
    assert(first:IsVisible() and second:IsVisible() and first.texture==303 and second.texture==303)
    assert(not potion:IsVisible() and hasItemWait(304))
    -- Slot reuse can happen before the delayed container event.
    data[0][1] = insert(305)
    uncached[305] = true
    finishItemLoad(304);assert(not potion:IsVisible())
    tick();assert(not potion:IsVisible() and hasItemWait(305))
    finishItemLoad(305);tick()
    assert(potion:IsVisible() and potion.texture==305 and registrations==3)
    C_Container.GetContainerItemInfo, ItemEventListener.AddCancelableCallback=get,register
    data[1][1],data[1][2],data[0][1] = oldA,oldB,oldPotion
    fire("BAG_UPDATE_DELAYED");tick()
    assert(potion.texture == 300 and second:IsVisible())
    toggle()
    print("PASS: ready slots redraw independently, stale icons cannot be clicked, one lock read, failed load stays hidden")
end

-- Mouse dispatch stops at the first enabled ancestor. Plain native Frames default to no mouse input.
local function mouseReceiver(region)
    while region and (not region.mouseEnabled or not region:IsVisible()) do region = region:GetParent() end
    return region
end
toggle();assert(window:IsShown() and window.toplevel)
assert(mouseReceiver(window.Bg) == window)
assert(mouseReceiver(reagentSection.divider) == window.Content)
assert(mouseReceiver(reagentSection.frame) == window.Content and mouseReceiver(window.Money) == window)
assert(mouseReceiver(potion) == potion and mouseReceiver(window.Search) == window.Search)
do
    local getFree = C_Container.GetContainerNumFreeSlots
    C_Container.GetContainerNumFreeSlots = function() error("refresh should not query free slots for the footer") end
    fire("BAG_UPDATE_DELAYED");tick()
    assert(window.Money:IsVisible() and window.Money.text == tostring(money))
    C_Container.GetContainerNumFreeSlots = getFree
    print("PASS: money remains visible without a free-slot label, tooltip or capacity query on refresh")
end
do
    local families = C_Container.families
    local function itemOnCursor(id)
        return { itemID = id, name = "Test", iconFileID = id, stackCount = 1 }
    end
    function C_Item.GetItemFamily(id)
        return ({[200] = 1024, [400] = 256, [500] = secret, [600] = 1024, [601] = 1,
            [602] = 1024, [603] = 1024})[id] or 0
    end
    function C_Item.GetItemInfo(id)
        local class = ({ [600] = Enum.ItemClass.Container, [601] = Enum.ItemClass.Quiver, [602] = secret })[id] or 7
        return unpack({ [12] = id ~= 603 and class or nil, [17] = id == 200 }, 1, 17)
    end
    bit = { band = function(x, y) return x == y and x or 0 end }
    local function drop(id, bag, slot, event)
        local old = #logs
        local obj = itemOnCursor(id)
        cursor = obj
        input(window.Content, event or "OnReceiveDrag", event and "LeftButton")
        assert(not cursor and data[bag][slot] == obj and #logs == old + 1)
        assert(logs[#logs][1] == "pickup" and logs[#logs][2] == bag and logs[#logs][3] == slot)
        data[bag][slot] = nil
    end
    assert(not keySection.frame:IsShown())
    drop(400, -1, 1)
    BankFrame.shown = true
    local info, getFamily = C_Item.GetItemInfo, C_Item.GetItemFamily
    local pending, previous = itemOnCursor(200), #logs
    cursor = pending
    C_Item.GetItemInfo = function() end
    input(window.Content, "OnReceiveDrag")
    assert(cursor == pending and #logs == previous, "an uncached reagent must not fall back to a regular bag")
    C_Item.GetItemInfo = info
    C_Item.GetItemFamily = function() return nil end
    input(window.Content, "OnClick", "LeftButton")
    assert(cursor == pending and #logs == previous, "an unknown item family must not select a destination")
    C_Item.GetItemFamily = getFamily
    fire("ITEM_DATA_LOAD_RESULT", 200, true);tick()
    assert(cursor == pending and #logs == previous, "loading the item must not replay a drop")
    input(window.Content, "OnClick", "LeftButton")
    assert(not cursor and data[5][1] == pending and #logs == previous + 1)
    data[5][1] = nil
    drop(200, 5, 1)
    BankFrame.shown = false
    drop(100, 0, 2, "OnClick")
    modified = true
    input(potion, "OnClick", "LeftButton")
    assert(StackSplitFrame.owner == potion)
    hardware = true; potion:SplitStack(1); hardware = false
    modified = false
    input(window.Content, "OnClick", "LeftButton")
    assert(not cursor and data[0][2].stackCount == 1 and data[0][1].stackCount == 1)
    data[0][1].stackCount, data[0][2] = 2, nil
    local oldBag, oldData = bagTypes[1001].subclass, data[1]
    bagTypes[1001].subclass, families[1], data[1] = 6, 1024, {}
    fire("BAG_CONTAINER_UPDATE");tick()
    drop(200, 1, 1)
    drop(100, 0, 2)
    drop(600, 0, 2)
    bagTypes[1001].class, families[1] = Enum.ItemClass.Quiver, 1
    fire("BAG_CONTAINER_UPDATE");tick()
    drop(601, 0, 2, "OnClick")
    bagTypes[1001].class, families[1] = Enum.ItemClass.Container, 1024
    fire("BAG_CONTAINER_UPDATE");tick()
    for _, id in ipairs({602, 603}) do
        local obj = itemOnCursor(id)
        cursor = obj
        input(window.Content, "OnReceiveDrag")
        assert(cursor == obj, "missing or restricted item class must not choose a destination")
    end
    cursor = nil
    for i = 1, sizes[1] do data[1][i] = itemOnCursor(200) end
    drop(200, 5, 1)
    local oldReagents = data[5]
    data[5] = {}
    for i = 1, sizes[5] do data[5][i] = itemOnCursor(200) end
    drop(200, 0, 2)
    local old = #logs
    local contents = data
    data = {}
    for bag, size in pairs(sizes) do
        data[bag] = {}
        for i = 1, size do data[bag][i] = itemOnCursor(100) end
    end
    cursor = itemOnCursor(200)
    input(window.Content, "OnReceiveDrag")
    assert(cursor and #logs == old, "full bags must leave the cursor item alone")
    data[1][1] = nil
    cursor = itemOnCursor(600)
    input(window.Content, "OnReceiveDrag")
    assert(cursor and #logs == old, "an empty mining slot cannot hold another mining bag")
    data = contents
    for _, value in ipairs({ {kind="merchant", itemID=1}, {itemID=secret}, {itemID=500} }) do
        cursor = value
        input(window.Content, "OnReceiveDrag")
        assert(cursor == value and #logs == old)
    end
    cursor = itemOnCursor(100)
    input(window.Content, "OnClick", "RightButton")
    combat = true;input(window.Content, "OnReceiveDrag");combat = false
    local occupied = C_Container.HasContainerItem
    local list = C_Container.GetContainerFreeSlots
    for _, result in ipairs({ false, {}, secret, {secret, 0, 10000} }) do
        C_Container.GetContainerFreeSlots = function() return result or nil end
        input(window.Content, "OnReceiveDrag")
        assert(cursor and #logs == old, "skip missing, restricted and out-of-layout destinations")
    end
    C_Container.GetContainerFreeSlots = list
    C_Container.HasContainerItem = function() return true end
    input(window.Content, "OnReceiveDrag")
    C_Container.HasContainerItem = function() return secret end
    input(window.Content, "OnReceiveDrag")
    C_Container.HasContainerItem = occupied
    assert(cursor and #logs == old)
    cursor = nil
    input(window.Content, "OnClick", "LeftButton")
    assert(#logs == old)
    bagTypes[1001].subclass, families[1], data[1], data[5] = oldBag, 0, oldData, oldReagents
    fire("BAG_CONTAINER_UPDATE");tick()
    print("PASS: grid background drag and click choose a single compatible slot; collapsed keys, profession, reagent, spare bags and quivers, fallback, occupied, combat and secret data")
end
local handle
for _, child in ipairs(window.children) do
    if child.scripts.OnDragStart and child.template ~= "ContainerFrameItemButtonTemplate" then handle = child end
end
assert(handle and mouseReceiver(handle) == handle)
input(handle, "OnDragStart", "LeftButton");assert(window.moving)
input(handle, "OnDragStop", "LeftButton");assert(not window.moving)

local visualEvents = { "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "INVENTORY_SEARCH_UPDATE", "QUEST_LOG_UPDATE", "PLAYER_MONEY" }
for _, event in ipairs(visualEvents) do assert(window.events[event]) end
window:Hide();tick()
local hiddenQueries, hiddenRenders = sizeQueries, renders
local oldMoney = window.Money.text
data[0][1].isLocked = true
money = 7821
for _, event in ipairs(visualEvents) do
    assert(not window.events[event])
    fire(event, 0, 1);tick()
end
assert(sizeQueries == hiddenQueries and renders == hiddenRenders and window.Money.text == oldMoney)

-- Capacity tracking continues while hidden, so the next combat opening can use the prepared layout.
do
    bagItems[1], bagTypes[2013] = 2013, {class=1, subclass=6, icon=6006}
    fire("BAG_UPDATE_DELAYED");tick()
    assert(window.Sections[6] and item(1,1).point[2] == window.Sections[6].frame)
    local before, count = created, sizes[5]
    combat=true; fire("PLAYER_REGEN_DISABLED")
    sizes[5] = secret
    toggle();assert(not window:IsShown())
    sizes[5] = count
    toggle()
    assert(window:IsShown() and before == created, "combat reopen reuses the prepared replacement when readable again")
    toggle(); combat=false; fire("PLAYER_REGEN_ENABLED"); tick()
    bagItems[1] = 1001
    fire("BAG_UPDATE_DELAYED");tick()
    assert(item(1,1).point[2] == window.Sections[0].frame)
end
sizes[-1] = 4
fire("BAG_UPDATE_DELAYED");tick()
assert(item(-1,4) and not window:IsShown(), "the closed backpack still prepares new keyring slots")
sizes[-1] = 2
fire("BAG_UPDATE_DELAYED");tick()
sizes[3] = 2
fire("BAG_CONTAINER_UPDATE");tick()
assert(sizeQueries > hiddenQueries and not window:IsShown() and item(3, 2).point)
allocations = created
combat = true
toggle()
assert(window:IsShown() and created == allocations and potion.locked and window.Money.text == "7821")
for _, event in ipairs(visualEvents) do assert(window.events[event]) end
input(handle,"OnDragStart","LeftButton");assert(not window.moving)
data[0][1].isLocked = false
fire("ITEM_LOCK_CHANGED", 0, 1);tick();assert(not potion.locked)
input(potion,"OnClick","RightButton");assert(logs[#logs][1] == "use")
local beforeCooldown, beforeSizes = renders, sizeQueries
local cooldowns, quests = 0, 0
potion.UpdateCooldown = function() cooldowns = cooldowns + 1 end
potion.UpdateQuestItem = function() quests = quests + 1 end
fire("BAG_UPDATE_COOLDOWN");tick()
fire("QUEST_LOG_UPDATE");fire("QUEST_LOG_UPDATE");tick()
assert(cooldowns == 1 and quests == 1 and renders == beforeCooldown and sizeQueries == beforeSizes)
potion.UpdateCooldown, potion.UpdateQuestItem = noop, noop
for i = 1, 3 do
    toggle();assert(not next(window.events))
    toggle();assert(window:IsShown() and created == allocations)
end
ns.Backpack.SetEnabled(false);combat = false;fire("PLAYER_REGEN_ENABLED");tick()
for _, event in ipairs(visualEvents) do fire(event,0,1) end
tick();assert(not next(window.events) and not window:IsShown())
print("PASS: background/divider/footer absorb clicks, native item/search/title input remains active; hidden visual events cause zero size reads/renders; hidden capacity change prepared before combat; live locks, money, cooldowns and repeated show/hide update correctly")

combat = false
ns.Backpack.SetEnabled(true);tick();toggle()
local collapsedHeight = window.height
local mainX, mainY = potion.point[4], itemY(potion)
local reagentX, reagentY = ore.point[4], itemY(ore)
data[-1][1] = { itemID = 400, stackCount = 1, iconFileID = 400, name = "Key" }
local key = item(-1, 1)
assert(not key:IsShown() and keyButton.enabled)
keyButton.scripts.OnEnter(keyButton)
assert(GameTooltip.text == ns.L.BACKPACK_KEYRING)
local oldCreated = created
input(keyButton, "OnClick", "LeftButton")
assert((not db.backpackPreview.collapsed.keyring) == true and key:IsVisible() and key.texture == 400)
assert(key.BagIndicator:IsVisible(), "opening a hovered section must highlight its slots")
keyButton.scripts.OnLeave(keyButton)
assert(not key.BagIndicator:IsShown())
assert(keySection.divider:IsShown() and keySection.frame:IsShown() and window.height > collapsedHeight)
assert(key.point[4] == 0 and itemY(key) < reagentY)
assert(potion.point[4] == mainX and itemY(potion) == mainY and ore.point[4] == reagentX and itemY(ore) == reagentY)
assert(GameTooltip.text == ns.L.BACKPACK_KEYRING and keyButton.Icon.width == 17 and created == oldCreated)
window.Search:SetText("key");tick();assert(key.matchesSearch and not potion.matchesSearch)
window.Search:SetText("");tick()
input(key, "OnClick", "RightButton");assert(logs[#logs][1] == "use" and logs[#logs][2] == -1)
toggle();toggle();assert((not db.backpackPreview.collapsed.keyring) and key:IsShown())
combat = true;fire("PLAYER_REGEN_DISABLED");assert(not keyButton.enabled)
assert(keyButton.motionWhileDisabled)
keyButton.scripts.OnEnter(keyButton)
assert(key.BagIndicator:IsVisible())
keyButton.scripts.OnLeave(keyButton)
local fullHeight = window.height
input(keyButton, "OnClick", "LeftButton")
assert((not db.backpackPreview.collapsed.keyring) and window.height == fullHeight and window:IsShown())
input(key, "OnClick", "RightButton");assert(logs[#logs][2] == -1)
combat = false;fire("PLAYER_REGEN_ENABLED");tick();assert(keyButton.enabled)
input(keyButton, "OnClick", "LeftButton")
assert(not (not db.backpackPreview.collapsed.keyring) and not key:IsShown() and window.height == collapsedHeight)
assert(data[-1][1].itemID == 400 and data[-1][1].stackCount == 1)
sizes[-1] = 0;fire("BAG_CONTAINER_UPDATE");tick()
assert(not keyButton:IsShown() and not keySection.divider:IsShown())
sizes[-1] = 2;fire("BAG_CONTAINER_UPDATE");tick()
assert(keyButton:IsShown() and not key:IsShown())
print("PASS: keyring collapsed by default, separate after reagents, fixed ordinary/reagent positions, search and native key use, combat toggle disabled, collapse preserves contents, empty keyring hides toggle")

-- Forever rounds the keyring's display size up to a row of four.
do
    local getSize, oldKeys, oldCapacity = GetKeyRingSize, data[-1], sizes[-1]
    local visible = 4
    sizes[-1], data[-1] = 16, {}
    GetKeyRingSize = function() return visible end
    for i = 1, 16 do
        data[-1][i] = oldKeys[1]
        if i == 1 or i == 8 or i == 11 or i == 16 then
            visible = i == 1 and 4 or i == 16 and 16 or 12
            fire("BAG_UPDATE_DELAYED");tick()
            assert(#key:GetParent().children == visible and not key:IsShown())
        end
    end
    GetKeyRingSize, data[-1], sizes[-1] = getSize, oldKeys, oldCapacity
    fire("BAG_CONTAINER_UPDATE");tick()
    print("PASS: keyring buttons track visible rows while the section stays collapsed")
end

-- Recreate the module to check persisted preferences for both false and true.
for _, expanded in ipairs({ false, true }) do
    if (not db.backpackPreview.collapsed.keyring) ~= expanded then input(keyButton, "OnClick", "LeftButton") end
    ns.Backpack.SetEnabled(false)
    db.backpackPreview.enabled = true
    local restored = { Inventory = ns.Inventory, MovableBags = ns.MovableBags }
    assert(loadfile("Core.lua"))("LitePlus",restored)
    assert(loadfile("Locales.lua"))("LitePlus", restored)
    loadBackpack(restored)
    restored.Backpack.Initialize(db);tick();toggle(restored)
    local newer = LitePlusBackpack
    assert((not db.backpackPreview.collapsed.keyring) == expanded and newer.Sections.keyring.frame:IsShown() == expanded)
    restored.Backpack.SetEnabled(false)
    ns.Backpack.SetEnabled(true);tick();window:Show()
end
print("PASS: existing false/true keyring preference survives fresh module initialization")

-- Material and key sections share the same controls, but keep independent saved choices.
assert((not db.backpackPreview.collapsed.reagentBag) and (not db.backpackPreview.collapsed.keyring))
local bothHeight, keyY = window.height, itemY(key)
local ordinaryY, materialY = itemY(potion), itemY(ore)
data[5][1] = { itemID = 200, stackCount = 6, iconFileID = 200, name = "Ore" }
local storedOre = data[5][1]
reagentButton.scripts.OnEnter(reagentButton)
assert(GameTooltip.text == ns.L.BACKPACK_REAGENTS)
input(reagentButton, "OnClick", "LeftButton")
assert(not (not db.backpackPreview.collapsed.reagentBag) and (not db.backpackPreview.collapsed.keyring))
assert(not ore:IsShown() and key:IsShown() and not reagentSection.divider:IsShown())
assert(window.height == bothHeight - 55 and itemY(key) == keyY + 55 and itemY(potion) == ordinaryY)
assert(GameTooltip.text == ns.L.BACKPACK_REAGENTS and reagentButton.Icon.width == 17)
for _, button in window:EnumerateValidItems() do assert(button:GetBagID() ~= 5) end
input(keyButton, "OnClick", "LeftButton")
assert(not (not db.backpackPreview.collapsed.reagentBag) and not (not db.backpackPreview.collapsed.keyring))
assert(not key:IsShown() and not keySection.divider:IsShown() and itemY(potion) == ordinaryY)
input(reagentButton, "OnClick", "LeftButton")
assert((not db.backpackPreview.collapsed.reagentBag) and not (not db.backpackPreview.collapsed.keyring) and ore:IsShown())
assert(itemY(ore) == materialY and ore.count == 6 and data[5][1] == storedOre)
window.Search:SetText("ore");tick();assert(ore.matchesSearch and not potion.matchesSearch)
window.Search:SetText("");tick()
input(reagentButton,"OnClick","LeftButton")
local noSectionsHeight = window.height
combat = true;fire("PLAYER_REGEN_DISABLED")
assert(not keyButton.enabled and not reagentButton.enabled)
input(reagentButton,"OnClick","LeftButton");input(keyButton,"OnClick","LeftButton")
assert(not (not db.backpackPreview.collapsed.reagentBag) and not (not db.backpackPreview.collapsed.keyring) and window.height == noSectionsHeight)
combat = false;fire("PLAYER_REGEN_ENABLED");tick()
assert(keyButton.enabled and reagentButton.enabled)
sizes[5] = 0;fire("BAG_CONTAINER_UPDATE");tick()
assert(not reagentButton:IsShown() and keyButton.point[2] == 52)
sizes[5] = 6;fire("BAG_CONTAINER_UPDATE");tick()
assert(reagentButton:IsShown() and not reagentSection.divider:IsShown())
assert(reagentButton.point[2] == 52 and keyButton.point[2] == 89)
print("PASS: reagent default on, adjacent herb/key buttons, independent toggles, keys reflow upward after reagent collapse, stable ordinary grid, search, retained contents, combat locks and absent bag")

-- Keep the capacity and contents fixed while replacing the bag in the reagent slot.
bagTypes[1005].subclass = 6
fire("BAG_CONTAINER_UPDATE");tick()
assert(not reagentButton:IsShown() and window.Sections[6].button:IsShown())
assert(window.Sections[6].button.Icon.atlas == "Mobile-Mining" and not window.Sections[6].button.Icon.vertexColor)
bagTypes[1005].subclass = 0
fire("BAG_UPDATE_DELAYED");tick()
assert(not window.Sections[6].button:IsShown() and reagentButton:IsShown())
assert(reagentButton.Icon.atlas == "Professions_Tracking_Herb" and keyButton.Icon.atlas == "greatVault-keyHole_line")
print("PASS: only the keyhole is tinted; same-capacity mining and generic reagent bags switch footer icons")

ns.Backpack.SetEnabled(false)
for _, reagents in ipairs({ false, true }) do
    for _, keys in ipairs({ false, true }) do
        local saved = { backpackPreview = { enabled = true, showReagents = reagents, showKeyring = keys } }
        local restored = { Inventory = ns.Inventory, MovableBags = ns.MovableBags }
        assert(loadfile("Core.lua"))("LitePlus",restored)
        assert(loadfile("Locales.lua"))("LitePlus", restored)
        loadBackpack(restored)
        restored.Backpack.Initialize(saved);tick();toggle(restored)
        local newer = LitePlusBackpack
        assert((not saved.backpackPreview.collapsed.reagentBag) == reagents and (not saved.backpackPreview.collapsed.keyring) == keys)
        assert(newer.Sections.reagentBag.frame:IsShown() == reagents and newer.Sections.keyring.frame:IsShown() == keys)
        restored.Backpack.SetEnabled(false)
    end
end
print("PASS: all four reagent/keyring preferences survive fresh initialization, including saved false")

-- Normal slots can contain profession bags; merge by type and keep keyring last.
db.backpackPreview.collapsed = { keyring = false, reagentBag = false }
sizes[0], sizes[1], sizes[2], sizes[3], sizes[4], sizes[5], sizes[-1] = 16, 6, 7, 8, 4, 6, 2
bagTypes[1001].subclass, bagTypes[1003].subclass = 2, 2
bagTypes[1002].subclass, bagTypes[1005].subclass = 6, 6
bagTypes[1004].subclass = 1
ns.Backpack.SetEnabled(true);tick();toggle()
assert(window:IsShown() and window.title == "Test Surname's Bags")
local herb, mining, soul, keys = window.Sections[2], window.Sections[6], window.Sections[1], window.Sections.keyring
do
    local slot = bagBarButtons[3]
    local function hover(event) EventRegistry:TriggerEvent("BagSlot." .. event, slot) end
    slot:Hide();hover("OnEnter");assert(not item(2,1).BagIndicator:IsShown())
    slot:Show()
    slot.collapsed = true;hover("OnEnter")
    assert(item(2,1).BagIndicator:IsShown() and not item(5,1).BagIndicator:IsShown(), "visible Forever bags can have expandBagBar off")
    hover("OnLeave");assert(not item(2,1).BagIndicator:IsShown())
    slot.collapsed = false;hover("OnEnter")
    assert(item(2,1).BagIndicator:IsShown() and item(2,7).BagIndicator:IsShown())
    assert(not item(5,1).BagIndicator:IsShown() and not potion.BagIndicator:IsShown())
    local indicator, writes = item(2,1).BagIndicator, 0
    local setShown = indicator.SetShown
    function indicator:SetShown(show)
        writes = writes + 1
        setShown(self, show)
    end
    for i = 1, 10 do hover("OnEnter") end
    assert(writes == 0, "a stationary tooltip must not reapply the same bag highlight")
    fire("BAG_CONTAINER_UPDATE");tick()
    assert(writes == 0 and indicator:IsShown(), "unchanged containers keep the existing highlight without relayout")
    fire("UI_SCALE_CHANGED");tick()
    assert(writes > 0 and indicator:IsShown(), "a layout rebuild must reapply the current highlight")
    indicator.SetShown = nil
    hover("OnLeave");assert(not item(2,7).BagIndicator:IsShown())
    mining.button.scripts.OnEnter(mining.button)
    assert(item(2,1).BagIndicator:IsShown() and item(5,6).BagIndicator:IsShown())
    assert(not item(1,1).BagIndicator:IsShown() and not item(-1,1).BagIndicator:IsShown())
    fire("BAG_UPDATE_DELAYED");tick()
    assert(item(5,6).BagIndicator:IsShown())
    mining.button.scripts.OnLeave(mining.button)
    assert(not item(2,1).BagIndicator:IsShown() and not item(5,6).BagIndicator:IsShown())
    keys.button.scripts.OnEnter(keys.button)
    assert(item(-1,1).BagIndicator:IsShown() and not item(2,1).BagIndicator:IsShown())
    keys.button.scripts.OnLeave(keys.button)
    hover("OnEnter")
    toggle();assert(not item(2,1).BagIndicator:IsShown() and #EventRegistry.callbacks["BagSlot.OnEnter"] == 0)
    toggle();assert(#EventRegistry.callbacks["BagSlot.OnEnter"] == 1 and #EventRegistry.callbacks["BagSlot.OnLeave"] == 1)
    assert(not item(2,1).BagIndicator:IsShown())
    print("PASS: native bag bar highlights one physical bag, footer highlights merged groups, cleanup and reopen")
end
assert(item(0, 1).point[2] == window.Sections[0].frame)
assert(item(1, 1).point[2] == herb.frame and item(3, 1).point[2] == herb.frame)
assert(item(2, 1).point[2] == mining.frame and item(5, 1).point[2] == mining.frame)
assert(item(4, 1).point[2] == soul.frame and item(-1, 1).point[2] == keys.frame)
assert(item(3, 1).point[4] == 6 * 41 and item(5, 1).point[4] == 7 * 41)
assert(herb.frame.point[5] > mining.frame.point[5] and mining.frame.point[5] > soul.frame.point[5]
    and soul.frame.point[5] > keys.frame.point[5], "special sections follow the first equipped slot; keys are last")
assert(window.width == 518 and window.Content.width == 488 and potion.width == 37 and potion.height == 37)
assert(window.ScrollBox.point[2] == 15 and window.ScrollBox.point[3] == -51.5)
assert(window.Content.point[2] == 2 and window.Content.point[3] == -2)
assert(window.Search.points.TOPLEFT[2] == 24 and window.Search.points.TOPLEFT[3] == -28)
assert(item(0, 2).point[4] - potion.point[4] == 41 and item(0, 13).point[5] == -41)
assert(herb.frame.point[5] == -window.Sections[0].frame.height - 14)
assert(herb.divider.atlas == "battlefieldminimap-border-top" and herb.divider.height == 15 and herb.divider.point[5] == 15)
assert(herb.label == nil and mining.label == nil and keys.label == nil, "dividers have no extra heading text")
assert(herb.button.width == 32 and herb.button.height == 22 and herb.button.point[2] == 52
    and mining.button.point[2] == 89 and keys.button.point[2] == 163)
herb.button.scripts.OnEnter(herb.button);assert(GameTooltip.text == "Herbalism")
mining.button.scripts.OnEnter(mining.button);assert(GameTooltip.text == "Mining")
keys.button.scripts.OnEnter(keys.button);assert(GameTooltip.text == "Keys")

-- Optional differential check against the installed reference; no reference code is bundled.
if arg[2] then
    local function sourceFile(relative)
        local file = assert(io.open(arg[2] .. "/" .. relative, "rb"))
        local source = file:read("*a"):gsub("\r\n", "\n")
        file:close()
        return source
    end
    local reference = { Constants = { IsForever = true }, Locales = {}, Utilities = {}, SingleViews = {} }
    local constants = sourceFile("Core/Constants.lua")
    local first = assert(constants:find("addonTable.Constants.ContainerKeyToInfo = {", 1, true))
    local last = assert(constants:find("addonTable.Constants.ContainerTypes", first, true))
    assert(loadstring("local addonTable = select(2, ...)\n" .. constants:sub(first, last - 1)))("Baganator", reference)
    local utilities = sourceFile("ItemViewCommon/Utilities.lua")
    first = assert(utilities:find("function addonTable.Utilities.GetBagType", 1, true))
    last = assert(utilities:find("-- Anchor is relative", first, true))
    assert(loadstring("local addonTable = select(2, ...)\n" .. utilities:sub(first, last - 1)))("Baganator", reference)
    assert(loadstring(sourceFile("SingleViews/CollapsingBagSections.lua")))("Baganator", reference)
    local order = {0, 1, 2, 3, 4, 5, -1}
    local character = { containerInfo = { bags = {} }, bags = {} }
    for i = 1, 5 do character.containerInfo.bags[i] = { itemID = bagItems[i] } end
    for index, bag in ipairs(order) do
        character.bags[index] = {}
        for slot = 1, sizes[bag] do character.bags[index][slot] = {} end
    end
    Syndicator = { API = { GetCharacter = function() return character end } }
    local result = reference.SingleViews.GetCollapsingBagDetails("Test", "bags", order, 5)
    for _, index in ipairs(result.main) do assert(item(order[index], 1).point[2] == window.Sections[0].frame) end
    local lastY = 0
    for _, group in ipairs(result.special) do
        local section = window.Sections[group.key]
        assert(section and section.frame.point[5] < lastY)
        if group.visual.type == "atlas" then assert(section.button.Icon.atlas == group.visual.value) end
        lastY = section.frame.point[5]
        for _, index in ipairs(group.indexesUsed) do assert(item(order[index], 1).point[2] == section.frame) end
    end
    print("PASS: grouping and section order match installed Baganator code for mixed normal-slot and reagent-slot profession bags")
end

local miningHeight, miningButton = window.height, item(2, 1)
input(mining.button, "OnClick", "LeftButton")
assert(db.backpackPreview.collapsed[6] and not item(2, 1):IsShown() and not item(5, 1):IsShown())
assert(item(1, 1):IsShown() and window.height == miningHeight - 96)
input(mining.button, "OnClick", "LeftButton")
assert(item(2, 1) == miningButton and item(2, 1):IsShown() and item(5, 1):IsShown())
bagTypes[1002].subclass = 0
mining.button.scripts.OnEnter(mining.button)
assert(miningButton.BagIndicator:IsShown() and item(5,1).BagIndicator:IsShown())
fire("BAG_CONTAINER_UPDATE");tick()
assert(item(2, 1) == miningButton and item(2, 1).point[2] == window.Sections[0].frame, "same-capacity type replacement regroups")
assert(not miningButton.BagIndicator:IsShown() and item(5,1).BagIndicator:IsShown())
mining.button.scripts.OnLeave(mining.button)
combat = true;fire("PLAYER_REGEN_DISABLED")
local frameCount = created
bagTypes[1002] = { class = 11, subclass = 2, icon = 2222 }
fire("BAG_CONTAINER_UPDATE");tick()
assert(not window:IsShown() and created == frameCount and item(2, 1).point[2] == window.Sections[0].frame)
combat = false;fire("PLAYER_REGEN_ENABLED");tick();toggle()
assert(item(2, 1) == miningButton and miningButton.point[2] == window.Sections.quiver.frame)
assert(window.Sections.quiver.button.tooltipText == "Ammunition")

bagItems[5] = 1505
fire("BAG_CONTAINER_UPDATE");tick()
assert(metadataRequests[1505] == 1 and item(5, 1).point[2] == mining.frame and not window:IsShown(),
    "unknown equipped-bag type must not leave old item icons visible")
fire("BAG_UPDATE_DELAYED");tick();assert(metadataRequests[1505] == 1)
bagTypes[1505] = { class = 1, subclass = 2, icon = 1505 }
fire("ITEM_DATA_LOAD_RESULT", 1505, true);tick()
assert(item(5, 1).point[2] == herb.frame and not mining.button:IsShown())
UIParent.height = 250;fire("DISPLAY_SIZE_CHANGED");tick()
assert(window.height == 250 and window.width == 534.5 and window.ScrollBar:IsShown())
assert(window.TitleContainer.TitleText.allPoints == window.TitleContainer)
assert(potion.width == 37 and (window.scale or 1) == 1, "overflow scrolls without shrinking icons")
UIParent.height = 900;fire("DISPLAY_SIZE_CHANGED");tick()
assert(window.width == 518 and not window.ScrollBar:IsShown())
print("PASS: same-type merging, first-slot ordering, reference geometry, same-capacity type changes, cold bag metadata, combat deferral and scrolling")

-- All normal entry points work in both Blizzard bag modes, without overwriting them.
for _, mode in ipairs({ false, true }) do
    combined = mode
    window:Hide();tick()
    for i = 1, NUM_CONTAINER_FRAMES do assert(_G["ContainerFrame" .. i]:GetParent() ~= UIParent) end
    assert(ContainerFrameCombinedBags:GetParent() ~= UIParent)
    ToggleBackpack();tick();assert(window:IsShown())
    assert(not ContainerFrame1:IsVisible() and not ContainerFrameCombinedBags:IsVisible())
    ToggleBackpack();tick();assert(not window:IsShown() and not IsAnyBagOpen())
    ToggleAllBags();tick();assert(window:IsShown())
    ToggleAllBags();tick();assert(not window:IsShown() and not IsAnyBagOpen())
    ToggleBag(1);tick();assert(window:IsShown())
    ToggleBag(1);tick();assert(not window:IsShown())
    OpenBackpack();tick();assert(window:IsShown())
    CloseBackpack();tick();assert(not window:IsShown())
    OpenBag(5);tick();assert(window:IsShown())
    CloseBag(5);tick();assert(not window:IsShown())
    local merchant, bank = CreateFrame("Frame", "ReviewMerchant"), CreateFrame("Frame", "ReviewBank")
    OpenAllBags(merchant);tick();assert(window:IsShown())
    CloseAllBags(bank);tick();assert(window:IsShown(), "unrelated interaction must not close the bags")
    CloseAllBags(merchant);tick();assert(not window:IsShown())
    ItemButtonUtil.GetItemContextMatchResultForContainer = function() return 0 end
    OpenAllBagsMatchingContext(merchant);tick();assert(not window:IsShown(), "no matching bags must remain closed")
    CloseAllBags(merchant);tick()
    ItemButtonUtil.GetItemContextMatchResultForContainer = function() return 1 end
    OpenAllBagsMatchingContext(merchant);tick();assert(window:IsShown())
    CloseAllBags(merchant);tick();assert(not window:IsShown())
    allowed = false
    ToggleBackpack();tick();assert(not window:IsShown())
    OpenAllBags();tick();assert(not window:IsShown())
    allowed = true
    ToggleBackpack();tick();assert(window:IsShown())
    input(window.CloseButton, "OnClick", "LeftButton");tick()
    assert(not window:IsShown() and not IsAnyBagOpen())
end
ns.Backpack.SetEnabled(false);tick()
UIParent.height = 250
for i = 1, NUM_CONTAINER_FRAMES do assert(_G["ContainerFrame" .. i]:GetParent() == UIParent) end
assert(ContainerFrameCombinedBags:GetParent() == UIParent)
ToggleBackpack();tick();assert(ContainerFrameCombinedBags:IsVisible() and not window:IsShown())
ns.Backpack.SetEnabled(true);tick();assert(window:IsShown() and not ContainerFrameCombinedBags:IsVisible())
assert(window.height == 250 and window.ScrollBar:IsShown(), "reenabling uses the current screen size")
UIParent.height = 900;fire("DISPLAY_SIZE_CHANGED");tick()
combat = true;fire("PLAYER_REGEN_DISABLED")
ns.Backpack.SetEnabled(false);tick()
assert(window:IsShown() and ContainerFrame1:GetParent() ~= UIParent)
combat = false;fire("PLAYER_REGEN_ENABLED");tick()
assert(not window:IsShown() and ContainerFrame1:GetParent() == UIParent)
combat = true;ns.Backpack.SetEnabled(true);tick()
assert(ContainerFrame1:GetParent() == UIParent and not window:IsShown())
combat = false;fire("PLAYER_REGEN_ENABLED");tick();toggle()
assert(window:IsShown())
print("PASS: native B/Shift-B and bag-button call paths, individual/combined modes, NPC ownership, close button, disabled restoration and combat-delayed takeover")

window.right, window.bottom = 1200, 140
input(handle, "OnDragStart", "LeftButton");input(handle, "OnDragStop", "LeftButton")
assert(db.backpackPreview.position.x == -400 and db.backpackPreview.position.y == 140)
window.right, window.bottom = nil, nil
assert(window.point[1] == "BOTTOMRIGHT" and window.point[4] == -400 and window.point[5] == 140 and not window.userPlaced)
toggle();toggle();assert(window.point[4] == -400 and window.point[5] == 140)
assert(window.SortButton.Icon.atlas == "crosshair_broom_64" and window.SortButton.Icon.width == 17 and window.SortButton.Icon.height == 17)
assert(window.SortButton.enabled and window.SortButton.tooltipText == ns.L.BACKPACK_SORT)
input(window.SortButton, "OnClick", "LeftButton");assert(sortCalls == 1)
combat = true;fire("PLAYER_REGEN_DISABLED")
assert(not window.SortButton.enabled)
input(window.SortButton, "OnClick", "LeftButton");assert(sortCalls == 1)
combat = false;fire("PLAYER_REGEN_ENABLED");tick()
assert(window.SortButton.enabled)

local currencies = { { name = "Legacy", isHeader = true, isHeaderExpanded = true },
    { name = "Marks", isHeader = false, quantity = 42 }, { name = secret, quantity = 100 } }
local expandedHeader, menu
C_CurrencyInfo = {
    GetCurrencyListSize = function() return #currencies end,
    GetCurrencyListInfo = function(index) return currencies[index] end,
    ExpandCurrencyList = function(index, expanded) expandedHeader = { index, expanded } end,
}
MenuUtil = { CreateContextMenu = function(_, build)
    menu = { rows = {} }
    function menu:CreateTitle(title) self.rows[#self.rows + 1] = { text = title } end
    function menu:CreateButton(title, callback)
        local row = { text = title, callback = callback, SetEnabled = function(self, enabled) self.enabled = enabled end }
        self.rows[#self.rows + 1] = row
        return row
    end
    build(nil, menu)
end }
input(window.CurrencyButton, "OnClick", "LeftButton")
assert(#menu.rows == 3 and menu.rows[3].text == "Marks: 42" and menu.rows[3].enabled == false)
menu.rows[2].callback();assert(expandedHeader[1] == 1 and expandedHeader[2] == false)
assert(#characterPanels == 0, "currency menu must not enter the tainted CharacterFrame show path")
ns.Backpack.SetEnabled(false)
local restored = { Inventory = ns.Inventory, MovableBags = ns.MovableBags }
assert(loadfile("Core.lua"))("LitePlus",restored)
assert(loadfile("Locales.lua"))("LitePlus", restored)
loadBackpack(restored)
restored.Backpack.Initialize(db);restored.Backpack.SetEnabled(true);tick();toggle(restored)
assert(LitePlusBackpack.point[4] == -400 and LitePlusBackpack.point[5] == 140)
restored.Backpack.SetEnabled(false)
print("PASS: persistent position, native sorting guard, readable currency menu and fresh initialization")

-- Keep account gold available in the replacement, and preserve native coin hover arguments.
for _, bag in ipairs({ ContainerFrame1, ContainerFrameCombinedBags }) do
    bag.MoneyFrame = CreateFrame("Frame", nil, bag)
    for _, denomination in ipairs({ "GoldButton", "SilverButton", "CopperButton" }) do
        bag.MoneyFrame[denomination] = CreateFrame("Button", nil, bag.MoneyFrame)
    end
end
function IsLoggedIn() return false end
function IsShiftKeyDown() return true end -- This existing case verifies the account-wide view.
function UnitGUID() return "Player" end
local function color()
    return { r = 1, g = 1, b = 1, WrapTextInColorCode = function(_, text) return text end }
end
RAID_CLASS_COLORS, WHITE_FONT_COLOR = { WARRIOR = color() }, color()
GameTooltip.IsForbidden, GameTooltip.IsShown = function() return false end, function() return false end
ItemRefTooltip = { IsForbidden = function() return false end, IsShown = function() return false end }
local goldNS = { L = ns.L, ItemTips = { RefreshTooltips = noop } }
assert(loadfile("Core.lua"))("LitePlus",goldNS)
local goldSaved = { inventory = { enabled = true, characters = {
    Player = { name = "Test", realm = "PvE", classFile = "WARRIOR", money = 100, bags = {} },
    Alt = { name = "Alt", realm = "PvE", classFile = "WARRIOR", money = 200, bags = {} },
} } }
assert(loadfile("Modules/Inventory.lua"))("LitePlus", goldNS)
goldNS.Inventory.Initialize(goldSaved)
ns.Inventory = goldNS.Inventory
ns.Backpack.SetEnabled(true);tick();toggle()
local moneyButton
for _, child in ipairs(window.children) do
    if child.allPoints == window.Money then moneyButton = child end
end
assert(moneyButton)
moneyButton.scripts.OnEnter(moneyButton, true)
assert(LitePlusGoldTooltip.template == "SharedNoHeaderTooltipTemplate" and LitePlusGoldTooltip.TextRight1.justifyH == "RIGHT")
assert(LitePlusGoldTooltip.owner == moneyButton and LitePlusGoldTooltip.lines[#LitePlusGoldTooltip.lines][2] == "300")
goldNS.Inventory.DeleteCharacter("Alt")
assert(LitePlusGoldTooltip.owner == moneyButton and LitePlusGoldTooltip.lines[#LitePlusGoldTooltip.lines][2] == "100")
moneyButton.scripts.OnLeave(moneyButton);assert(not LitePlusGoldTooltip:IsShown())
local nativeCoin = ContainerFrame1.MoneyFrame.CopperButton
nativeCoin.scripts.OnEnter(nativeCoin, true)
assert(LitePlusGoldTooltip.owner == ContainerFrame1.MoneyFrame, "native OnEnter motion argument is not an anchor")
goldNS.Inventory.SetEnabled(false);assert(not LitePlusGoldTooltip:IsShown())
ns.Backpack.SetEnabled(false)
print("PASS: unified money hover, live account-total refresh, explicit anchor preservation and native coin motion arguments")

local migration = { backpackPreview = { enabled = true, showReagents = false, showKeyring = false } }
for _, kind in ipairs({ 2, 0 }) do
    bagTypes[bagItems[5]].subclass = kind
    migration.backpackPreview.enabled = true
    local reopened = { Inventory = ns.Inventory, MovableBags = ns.MovableBags }
    assert(loadfile("Core.lua"))("LitePlus",reopened)
    assert(loadfile("Locales.lua"))("LitePlus", reopened)
    loadBackpack(reopened)
    reopened.Backpack.Initialize(migration);tick()
    assert(migration.backpackPreview.collapsed[kind == 0 and "reagentBag" or kind] == true)
    assert(migration.backpackPreview.showReagents == false and migration.backpackPreview.collapsed.keyring)
    reopened.Backpack.SetEnabled(false)
end
print("PASS: legacy collapsed reagent preference survives characters using different reagent-slot bag types")

-- A handoff must retain whether Blizzard opened the bags manually or for an NPC.
local function assertBagHighlights(shown)
    for _, button in ipairs(bagBarButtons) do
        assert(button.SlotHighlightTexture:IsShown() == shown,
            "bag-bar highlight must follow the unified window for bag " .. button.bagID)
    end
end
local owner = CreateFrame("Frame", "HandoffMerchant")
local otherOwner = CreateFrame("Frame", "HandoffBank")
for _, mode in ipairs({ false, true }) do
    combined = mode
    ns.Backpack.SetEnabled(false);tick()
    CloseAllBags();tick()
    ToggleBackpack();tick()
    ns.Backpack.SetEnabled(true);tick()
    assert(window:IsShown() and IsAnyBagOpen(), "handoff must retain the native manual-open state")
    assertBagHighlights(true)
    OpenAllBags(owner);tick()
    CloseAllBags(owner);tick()
    assert(window:IsShown(), "leaving an NPC must preserve a manually opened bag after takeover")
    input(window.CloseButton, "OnClick", "LeftButton");tick()
    assert(not IsAnyBagOpen());assertBagHighlights(false)

    ns.Backpack.SetEnabled(false);tick()
    OpenAllBags(owner);tick()
    ns.Backpack.SetEnabled(true);tick()
    assert(window:IsShown() and IsAnyBagOpen());assertBagHighlights(true)
    CloseAllBags(otherOwner);tick();assert(window:IsShown());assertBagHighlights(true)
    CloseAllBags(owner);tick()
    assert(not window:IsShown() and not IsAnyBagOpen(), "NPC ownership must also survive takeover")
    assertBagHighlights(false)

    ToggleBackpack();tick();assertBagHighlights(true)
    window:Hide();tick();assertBagHighlights(false)
    combat = true;fire("PLAYER_REGEN_DISABLED")
    ToggleBackpack();tick();assertBagHighlights(true)
    ToggleBackpack();tick();assertBagHighlights(false)
    combat = false;fire("PLAYER_REGEN_ENABLED");tick()
    ToggleBackpack();tick();assertBagHighlights(true)
    combat = true;fire("PLAYER_REGEN_DISABLED")
    ns.Backpack.SetEnabled(false);tick();assertBagHighlights(true)
    combat = false;fire("PLAYER_REGEN_ENABLED");tick();assertBagHighlights(false)
    ToggleBackpack();tick()
    assert(bagBarButtons[1].SlotHighlightTexture:IsShown(), "disabled mode leaves native highlight events in control")
    assert(not bagBarButtons[6].SlotHighlightTexture:IsShown() and not bagBarButtons[7].SlotHighlightTexture:IsShown())
    CloseAllBags();tick();assertBagHighlights(false)
end
print("PASS: manual/NPC open-state handoff, unrelated NPC ownership, unified bag highlights, close/escape, combat toggles and native restoration")

-- Exercise both real modules during the handoff after combat.
function Methods:GetScript(k) return self.scripts[k] or noop end
function UpdateContainerFrameAnchors() end
BankFrame = CreateFrame("Frame", "BankFrame", UIParent)
BankFrame.RefreshPageTabs = noop
BankFrame:Hide()
assert(loadfile("Modules/MovableBags.lua"))("LitePlus",ns)
ns.MovableBags.Initialize(db)
local function dragHandle()
    for _, child in ipairs(ContainerFrameCombinedBags.children) do
        if child.template == "ContainerFramePortraitButtonRouterTemplate" and child.scripts.OnDragStart then return child end
    end
end
combined=true
local drag = assert(dragHandle())
for _,action in ipairs({"combat","toggle"}) do
    ns.Backpack.SetEnabled(true);tick()
    if action=="combat" then
        combat=true;fire("PLAYER_REGEN_DISABLED");tick()
        combat=false;fire("PLAYER_REGEN_ENABLED");tick()
    else
        ns.MovableBags.SetEnabled(false);ns.MovableBags.SetEnabled(true)
    end
    assert(not drag:IsVisible())
    ns.Backpack.SetEnabled(false);tick()
    ToggleBackpack();tick()
    assert(dragHandle()==drag and drag:IsVisible() and ns.MovableBags.IsEnabled())
    CloseAllBags();tick()
end
print("PASS: native drag handle restored after combat or switching mover while unified")
