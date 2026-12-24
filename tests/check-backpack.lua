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
local bankXML = readSource("Blizzard_UIPanels_Game/Camelot/BankFrame.xml")
local paginated = bankXML:find('parentKey="PaginatedContainerGrid"', 1, true) ~= nil
assert(loadstring(readSource("Blizzard_FrameXMLUtil/Camelot/NameUtil.lua")))()
do
    local source = readSource("Blizzard_SharedXMLBase/TableUtil.lua")
    assert(loadstring(source:match("function CopyTable%(settings, shallow%).-\nend")))()
end
assert(sharedTemplates:find('<Frame name="ButtonFrameTemplate"', 1, true))
assert(sharedTemplates:find('parentKey="Inset"', 1, true))
assert(sharedTemplates:match('<Frame name="PortraitFrameBaseTemplate".-parentKey="TitleContainer".-parentKey="TitleText"'))
local function sourceRange(first, last, source)
    source = source or native
    local start = assert(source:find(first, 1, true), first)
    local finish = assert(source:find(last, start + #first, true), last)
    return source:sub(start, finish - 1)
end
local function loadRange(first, last, source)
    assert(loadstring(sourceRange(first, last, source), "@Forever/" .. first))()
end

local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local loadAddon = dofile("tests/support/load.lua")
local frames, Methods, fire = mock.frames, mock.methods, mock.fire
Enum.BankType = { Character = 0, Account = 1 }
Enum.ForbiddenAspect = { EventRegistrations = 16, ChangeParent = 1024 }
local combat, modified, hardware, ready = false, false, false, false
local callbacks, logs = {}, {}
local created, renders, money, sizeQueries = 0, 0, 100782, 0
local sizes = { [0] = 16, [1] = 4, [2] = 0, [3] = 0, [4] = 0, [5] = 6, [-1] = 2 }
local data = { [0] = { { itemID = 100, stackCount = 10, iconFileID = 100, name = "Potion" } },
    [1] = {}, [2] = {}, [3] = {}, [4] = {}, [5] = { { itemID = 200, stackCount = 7, iconFileID = 200, name = "Ore" } }, [-1] = {} }
local cursor, search = nil, ""
local uncached, pendingItems = {}, {}
local bagItems, bagTypes, metadataRequests = {}, {}, {}
for bag = 1, 5 do
    bagItems[bag] = 1000 + bag
    bagTypes[1000 + bag] = { class = 1, subclass = 0, icon = 2000 + bag }
end
local combined, allowed, sortCalls, characterPanels = false, true, 0, {}
SOUNDKIT = { IG_BACKPACK_OPEN = 1, IG_BACKPACK_CLOSE = 2 }
function PlaySound() end
function InCombatLockdown() return combat end
function GetLocale() return arg[3] or "enUS" end
function GetMoney() return money end
function UnitName() return "Test", "Surname" end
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
BankFrame = { shown = false, IsShown = function(self) return self.shown end, IsVisible = hidden,
    GetActiveBankType = function() return 0 end }
MailFrame = { IsShown = hidden }
TradeFrame = { IsShown = hidden }
C_Cursor = { GetCursorItem = function() return nil end }
C_AuctionHouse = { IsSellItemValid = hidden }
C_ItemSocketInfo = { IsArtifactRelicItem = hidden }
C_MountJournal = { IsItemMountEquipment = hidden }
C_Spell = { TargetSpellIsEnchanting = hidden }
ItemButtonUtil = { MarkItemSelectionFromBag = noop, ClearPendingItemSelectionSource = noop }
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot)
    return { bag = bag, slot = slot, HasAnyLocation = function() return true end,
        IsValid = function() return slot <= (sizes[bag] or 0) end }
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
UISpecialFrames, SlashCmdList = {}, {}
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
    UseContainerItem = function(bag, slot, _, bankType)
        assert(hardware, "use outside a mouse event")
        assert(data[bag][slot])
        if bag==0 and BankFrame:IsShown() then assert(bankType==Enum.BankType.Character) end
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
loadRange("function ContainerFrameMixin:CancelRefresh()", "function ContainerFrameMixin:UpdateItems()")
assert(loadstring(readSource("Blizzard_ObjectAPI/Mainline/ContinuableContainer.lua")))()
loadRange("function ContainerFrameMixin:UpdateCooldowns()", "function ContainerFrameMixin:UpdateItemContextMatching()")
loadRange("function ContainerFrameMixin:UpdateItems()", "function ContainerFrameMixin:UpdateIfShown()")
loadRange("function ContainerFrameItemButton_OnClick(self, button)", "function ContainerFrameItemButton_CalculateItemTooltipAnchors")
loadRange("ContainerFrameItemButtonMixin = {};", "-- NOTE: Tutorials hook this")
loadRange(paginated and "function ContainerFrameItemButtonMixin:SplitStack(split)" or "local function SplitStack(button, split)",
    "function ContainerFrameItemButtonMixin:UpdateQuestItem")
loadRange("function ContainerFrameItemButtonMixin:SetHasItem", "function ContainerFrameItemButtonMixin:SetReadable")
loadRange("function ContainerFrameItemButtonMixin:SetIsExtended", "function ContainerFrameItemButtonMixin:CheckForTutorials")
local originalRender = ContainerFrameMixin.UpdateItems
ContainerFrameMixin.UpdateItems = function(self) renders = renders + 1; originalRender(self) end

function Methods:GetName() return self.name end
function Methods:SetParent(parent)
    assert(not combat, "native bag reparented during combat")
    assert(not self:HasAnyForbiddenAspects(Enum.ForbiddenAspect.ChangeParent), "SetParent called while forbidden")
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
function Methods:GetLeft()
    if self == UIParent then return 0 end
    return self.left or self.point[4]
end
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
function Methods:GetAttribute(k) return self[k] end
function Methods:GetPoint() if self.point then return unpack(self.point) end end
function Methods:IsAnchoringRestricted() return self.restricted or false end
function Methods:IsAnchoringSecret() return false end
function Methods:SetSize(w, h) assert(not combat); self.width, self.height = w, h end
function Methods:SetHeight(h) assert(not combat); self.height = h end
function Methods:GetFrameLevel() return self.frameLevel or (self.parent and self.parent:GetFrameLevel() + 1) or 0 end
function Methods:SetFrameLevel(level) self.frameLevel = level end
function Methods:SetScale(s) assert(not combat); self.scale = s end
function Methods:GetWidth() return self.width end
function Methods:GetSize() return self.width, self.height end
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
    local function notify(frame)
        -- BankFrame releases its child pool in OnHide. Visible sockets must
        -- receive their own hide notification before they leave that pool.
        if shown and frame.scripts.OnShow then frame.scripts.OnShow(frame) end
        for _, child in ipairs(frame.children) do if child.shown then notify(child) end end
        if not shown and frame.scripts.OnHide then frame.scripts.OnHide(frame) end
    end
    notify(self)
end
function Methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Methods:GetMaxLetters() return self.maxLetters end
function Methods:SetMaxLetters(max) self.maxLetters = max end
function Methods:IsInIMECompositionMode() return self.composing end
function Methods:StartMoving() assert(not combat); self.moving = true end
function Methods:StopMovingOrSizing() self.moving = false end
function Methods:SetItemButtonTexture(v) self.texture = v end
function Methods:SetMatchesSearch(v) self.matchesSearch = v end
function Methods:SetItemLocationCallback(cb) self.locationCallback = cb end
function Methods:CheckForTutorials() return false end
function Methods:EnableMouse(value) self.mouseEnabled = value end
function Methods:SetToplevel(value) self.toplevel = value end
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
function Methods:SetFontObject() end
function Methods:SetJustifyH(value) self.justifyH = value end
function Methods:SetJustifyV(value) self.justifyV = value end
for _, key in ipairs({ "RegisterForClicks", "SyncAppearanceWithHasItem", "UpdateQuestItem", "UpdateNewItem",
    "UpdateJunkItem", "UpdateItemContextMatching", "UpdateCooldown", "SetReadable", "CheckUpdateTooltip" }) do Methods[key] = noop end
function Mixin(frame,methods) for k,v in pairs(methods) do frame[k]=v end;return frame end
local function setupGridButton(frame, mixin)
    Mixin(frame,mixin)
    frame:SetSize(38,38)
    frame.Highlight=frame:CreateTexture()
    frame.GetNormalTexture,frame.GetPushedTexture,frame.GetHighlightTexture,frame.GetDisabledTexture=noop,noop,noop,noop
    frame.LockHighlight,frame.UnlockHighlight=noop,noop
    function frame:SetItemLocation(loc) self.itemLocation=loc end
    function frame:GetItem() return data[self.itemLocation.bag][self.itemLocation.slot] end
    frame:Grid_OnLoad()
end
function CreateFrame(kind, name, parent, template)
    assert(not combat, "frame allocated during combat")
    created = created + 1
    local frame = mock.create(kind, name, parent, template)
    frame.children = {}
    frame.mouseEnabled = kind == "ItemButton" or kind == "Button" or kind == "EditBox"
    if parent then parent.children[#parent.children + 1] = frame end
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
    elseif template == "BankItemButtonBagTemplate" then
        if paginated then setupGridButton(frame,PaginatedContainerGridHeaderMixin) end
        for k,fn in pairs(BankItemButtonBagMixin) do frame[k] = fn end
        frame.DisabledOverlay = frame:CreateTexture()
        frame.DisabledOverlay:Hide()
        if not paginated then frame.SetItemLocation = function(self,loc) self.location = loc end end
        frame:OnLoad()
        for _,event in ipairs({"OnShow","OnHide","OnEvent","OnClick","OnEnter","OnLeave"}) do
            frame.scripts[event] = frame[event]
        end
        if paginated then
            frame.scripts.OnEnter = function(self) self:Grid_OnEnter();self:OnEnter() end
            frame.scripts.OnLeave = function(self) self:Grid_OnLeave();self:OnLeave() end
        end
        frame.scripts.OnDragStart,frame.scripts.OnReceiveDrag = frame.Pickup,frame.OnClickInternal
    elseif template == "BankPanelPurchaseButtonScriptTemplate" then
        Mixin(frame,BankPanelPurchaseTabButtonMixin)
        frame.scripts.OnClick = frame.OnClick
    elseif template == "CamelotBankItemButtonTemplate" then
        if paginated then setupGridButton(frame,PaginatedContainerGridEntryMixin) end
        for k, fn in pairs(BankPanelItemButtonMixin) do frame[k] = fn end
        for k, fn in pairs(CamelotBankPanelItemButtonMixin) do frame[k] = fn end
        frame.Background, frame.IconQuestTexture = frame:CreateTexture(), frame:CreateTexture()
        frame.icon = frame:CreateTexture()
        if not paginated then
            frame.BagIndicator = frame:CreateTexture()
            frame.BagIndicator:Hide()
        end
        frame.GetNormalTexture = noop
        frame:OnLoad()
        frame.scripts.OnClick, frame.scripts.OnReceiveDrag = frame.OnClick, frame.OnReceiveDrag
        frame.scripts.OnDragStart = frame.OnDragStart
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
    frame.AddItemsForRefresh = ContainerFrameMixin.AddItemsForRefresh
    frame.CancelRefresh = ContainerFrameMixin.CancelRefresh
    frame:SetScript("OnShow", function(self) EventRegistry:TriggerEvent("ContainerFrame.OpenBag", self) end)
    frame:SetScript("OnHide", function(self) EventRegistry:TriggerEvent("ContainerFrame.CloseBag", self) end)
end
ContainerFrameSettingsManager = {
    IsUsingCombinedBags = function(_, id) return combined and (id == nil or id >= 0 and id <= 4) end,
}
function ContainerFrameUtil_EnumerateContainerFrames()
    local list = combined and {ContainerFrameCombinedBags} or {}
    for i = 1, NUM_CONTAINER_FRAMES do list[#list+1] = _G["ContainerFrame" .. i] end
    return ipairs(list)
end
loadRange("function ContainerFrameSettingsManager:GetBagsShown()", "function ContainerFrameSettingsManager:SetFilterFlag(")
Enum.GameRule = { BagsUIDisabled = 1 }
C_GameRules = { IsGameRuleActive = function(rule)
    assert(rule == Enum.GameRule.BagsUIDisabled)
    return not allowed
end }
loadRange("local FullscreenFrame = UIParent;", "function ToggleBackpack_Combined()")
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
    loadAddon(ns, "BackpackLayout", "BagGrid", "Backpack")
end

local ns = {}
loadAddon(ns, "Core")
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
loadAddon(ns, "Locales")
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
loadAddon(disabled, "Core")
loadBackpack(disabled)
local savedPosition = { x = -75, y = 120 }
local savedDisabled = { backpackPreview = { enabled = false, position = savedPosition, collapsed = { keyring = false } } }
disabled.Backpack.Initialize(savedDisabled)
loadAddon(disabled, "Bank")
savedDisabled.bank = { enabled = false, collapsed = { [6] = true } }
disabled.Bank.Initialize(savedDisabled)
assert(not disabled.Bank.IsEnabled() and savedDisabled.bank.collapsed[6], "preserve disabled bank and folded sections")
assert(not disabled.Backpack.IsEnabled() and savedDisabled.backpackPreview.position == savedPosition
    and savedDisabled.backpackPreview.collapsed.keyring == false, "an existing disabled setting and saved layout must be preserved")
local db = { inventory = { keep = true } }
ns.Backpack.Initialize(db)
local function toggle(target) (target or ns).Backpack.Toggle(); tick() end
assert(ns.Backpack.IsEnabled() and not LitePlusBackpack)
local settings, _, settingsPages = dofile("tests/support/settings.lua")
CanOpenPanels = dofile("tests/support/settings-panel.lua")(sourceRoot .. "/AddOns")
StaticPopupDialogs, DELETE, CANCEL = {}, "Delete", "Cancel"
loadAddon(ns, "Bank")
for _, name in ipairs({ "Inventory", "AuctionPrices", "ItemTips", "MinimapButton", "LevelingWindow", "QuestPins", "QuestDots" }) do
    ns[name] = { defaultEnabled = true, IsEnabled = noop, SetEnabled = noop,
        ShowGoldTooltip = noop, HideGoldTooltip = noop }
end
ns.AuctionScanner, ns.AuctionRefresh = { IsActive = noop }, { IsActive = noop }
ns.ShoppingTracker, ns.GearFinder = { Open = noop }, { Open = noop }
ns.SpellAlerts = { defaults = {}, Preview = noop }
loadAddon(ns, "Settings")
ns.RegisterSettings()
assert(settings.LitePlus_GearFinder and settings.LitePlus_ShowAuctionScanButton and not settings.LitePlus_VendorFinder)
assert(settings.LitePlus_ShoppingList and settings.LitePlus_BagValuation)
local setting = assert(settings.LitePlus_BackpackPreview)
assert(settings.LitePlus_UnifiedBank.default == true)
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
do
    local home = settingsPages[1]:FindAction(ns.L.OPEN_BACKPACK_PREVIEW)
    local bags = setting.category:FindAction(ns.L.OPEN_BACKPACK_PREVIEW)
    -- Start with a bare row, as on first open. Only the native OnLoad creates the button and callback handles.
    local controls = readSource("Blizzard_Settings_Shared/Blizzard_SettingControls.lua")
    local code = sourceRange("function SettingsListElementMixin:OnLoad(",
        "function SettingsListElementMixin:DisplayEnabled(", controls)
        .. sourceRange("function SettingsButtonControlMixin:OnLoad(",
            "function SettingsButtonControlMixin:EvaluateName(", controls)
        .. sourceRange("function SettingsButtonControlMixin:SetButtonState(",
            "function CreateSettingsButtonInitializer(", controls)
    local mixin = {}
    setfenv(assert(loadstring(code)), {
        SettingsButtonControlMixin = mixin, SettingsListElementMixin = { EvaluateState = noop },
        Settings = { CreateCallbackHandleContainer = function() return {} end },
        CreateFrame = CreateFrame, Mixin = Mixin, DefaultTooltipMixin = { OnLoad = noop },
    })()
    local templates = dofile("tests/support/settings-templates.lua")()
    local function bind(row)
        local control = Mixin(CreateFrame("Frame"), mixin)
        local template = assert(templates[row:GetTemplate()])
        assert(template.inherits == "SettingButtonControlTemplate")
        template.onLoad(control)
        assert(control.cbrHandles and control.Button, "Settings Init requires the native row's OnLoad")
        control.DisplayEnabled = noop
        function control:IsEnabled() return true end
        function control:GetElementData() return { EvaluateModifyPredicates = row.allowed } end
        for event in pairs(row.events) do control:RegisterEvent(event) end
        control:SetScript("OnEvent", control.EvaluateState)
        control:EvaluateState()
        return control
    end
    local quick, feature = bind(home), bind(bags)
    local feedback
    UIErrorsFrame = { AddMessage = function(_, message) feedback = message end }
    assert(CanOpenPanels() and ContainerFrame_AllowedToOpenBags())
    ns.OpenSettings(); tick()
    assert(SettingsPanel:IsShown() and not window:IsShown() and quick.Button.enabled and feature.Button.enabled)
    assert(not CanOpenPanels() and not ContainerFrame_AllowedToOpenBags(), "Settings occupies the center panel")
    combat = true; fire("PLAYER_REGEN_DISABLED")
    assert(not quick.Button.enabled and not feature.Button.enabled, "both buttons must grey out on combat entry")
    assert(quick.Button.motionWhileDisabled and feature.Button.motionWhileDisabled, "keep hover hints on disabled buttons")
    for _, row in ipairs({ home, bags }) do
        assert(not row.allowed() and row.tooltip() == ns.L.BACKPACK_SETTINGS_COMBAT)
        feedback = nil
        row.click(); tick() -- A queued click must still respect combat lockdown.
        assert(feedback == ns.L.BACKPACK_SETTINGS_COMBAT and SettingsPanel:IsShown() and not window:IsShown())
    end
    SlashCmdList.LITEPLUSBACKPACK(); tick()
    assert(not window:IsShown(), "the regular bag path also respects the center panel")
    combat = false; fire("PLAYER_REGEN_ENABLED"); tick()
    assert(quick.Button.enabled and feature.Button.enabled and home.tooltip() == ns.L.BACKPACK_PREVIEW_HINT)
    quick:UnregisterAllEvents()
    feature:UnregisterAllEvents()
    SettingsPanel:Close(true)
    assert(CanOpenPanels() and ContainerFrame_AllowedToOpenBags())
    UIErrorsFrame = nil
end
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
    SlashCmdList.LITEPLUSBACKPACK(); tick()
    assert(checks == 7 and copies == 0 and renders == before + 1, "check each bag once on open")
    assert(window:IsShown() and not SettingsPanel:IsShown() and not window.raised)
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
assert(keyButton.Collapsed:IsShown() and keyButton.Collapsed.text == "+" and GameTooltip.lines[1][1] == ns.L.BAG_SECTION_EXPAND)
local oldCreated = created
input(keyButton, "OnClick", "LeftButton")
assert((not db.backpackPreview.collapsed.keyring) == true and key:IsVisible() and key.texture == 400)
assert(key.BagIndicator:IsVisible(), "opening a hovered section must highlight its slots")
assert(not keyButton.Collapsed:IsShown() and GameTooltip.lines[1][1] == ns.L.BAG_SECTION_COLLAPSE)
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
keyButton.scripts.OnEnter(keyButton)
combat = true;fire("PLAYER_REGEN_DISABLED");assert(not keyButton.enabled)
assert(GameTooltip.lines[1][1] == ns.L.BAG_SECTION_COMBAT and not keyButton.Collapsed:IsShown())
assert(keyButton.motionWhileDisabled)
keyButton.scripts.OnEnter(keyButton)
assert(key.BagIndicator:IsVisible() and GameTooltip.lines[1][1] == ns.L.BAG_SECTION_COMBAT)
keyButton.scripts.OnLeave(keyButton)
local fullHeight = window.height
input(keyButton, "OnClick", "LeftButton")
assert((not db.backpackPreview.collapsed.keyring) and window.height == fullHeight and window:IsShown())
input(key, "OnClick", "RightButton");assert(logs[#logs][2] == -1)
combat = false;fire("PLAYER_REGEN_ENABLED");tick();assert(keyButton.enabled)
input(keyButton, "OnClick", "LeftButton")
assert(not (not db.backpackPreview.collapsed.keyring) and not key:IsShown() and window.height == collapsedHeight)
assert(keyButton.Collapsed:IsShown() and not reagentButton.Collapsed:IsShown())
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
    local restored = { Inventory = ns.Inventory }
    loadAddon(restored, "Core", "Locales")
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
        local restored = { Inventory = ns.Inventory }
        loadAddon(restored, "Core", "Locales")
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
assert(window:IsShown() and window.title == (GetLocale()=="zhCN" and "Test Surname的背包" or "Test Surname's Bags"))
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
herb.button.scripts.OnEnter(herb.button);assert(GameTooltip.text == (GetLocale()=="zhCN" and "草药" or "Herbalism"))
mining.button.scripts.OnEnter(mining.button);assert(GameTooltip.text == (GetLocale()=="zhCN" and "采矿" or "Mining"))
keys.button.scripts.OnEnter(keys.button);assert(GameTooltip.text == (GetLocale()=="zhCN" and "钥匙" or "Keys"))

-- Optional differential check against the installed reference; no reference code is bundled.
local referenceGroups, referenceCooldown
if arg[2] and arg[2] ~= "" then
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
    referenceGroups = reference.SingleViews.GetCollapsingBagDetails
    local cooldown = sourceRange("function BaganatorRetailLiveContainerItemButtonMixin:BGRUpdateCooldown()",
        "function BaganatorRetailLiveContainerItemButtonMixin:BGRUpdateQuests()", sourceFile("ItemViewCommon/ItemButton.lua"))
    referenceCooldown = assert(loadstring("local BaganatorRetailLiveContainerItemButtonMixin = {}\n" .. cooldown ..
        "return BaganatorRetailLiveContainerItemButtonMixin.BGRUpdateCooldown"))()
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
assert(window.Sections.quiver.button.tooltipText == (GetLocale()=="zhCN" and "弹药" or "Ammunition"))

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
    window.Search:SetText("ore"); tick()
    ns.OpenSettings(); tick()
    assert(SettingsPanel:IsShown() and not window:IsShown() and window.Search:GetText() == "")
    local page = mode and settingsPages[1] or setting.category
    page:FindAction(ns.L.OPEN_BACKPACK_PREVIEW).click(); tick()
    assert(window:IsShown() and not SettingsPanel:IsShown() and window.Search:GetText() == "")
    ns.Backpack.Open(); tick()
    assert(window:IsShown() and window.raised, "an explicit open must not toggle the backpack shut")
    CloseBackpack();tick()
    OpenBag(5);tick();assert(window:IsShown())
    CloseBag(5);tick();assert(not window:IsShown())
    local merchant, bank = CreateFrame("Frame", "ReviewMerchant"), CreateFrame("Frame", "ReviewBank")
    OpenAllBags(merchant);tick();assert(window:IsShown())
    ns.Backpack.Open(); tick()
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
local expandedHeader
C_CurrencyInfo = {
    GetCurrencyListSize = function() return #currencies end,
    GetCurrencyListInfo = function(index) return currencies[index] end,
    ExpandCurrencyList = function(index, expanded) expandedHeader = { index, expanded } end,
}
input(window.CurrencyButton, "OnClick", "LeftButton")
local menu = mock.menu
assert(#menu.rows == 3 and menu.rows[3].text == "Marks: 42" and menu.rows[3].enabled == false)
menu.rows[2].callback();assert(expandedHeader[1] == 1 and expandedHeader[2] == false)
assert(#characterPanels == 0, "currency menu must not enter the tainted CharacterFrame show path")
ns.Backpack.SetEnabled(false)
local restored = { Inventory = ns.Inventory }
loadAddon(restored, "Core", "Locales")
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
loadAddon(goldNS, "Core")
local goldSaved = { inventory = { enabled = true, characters = {
    Player = { name = "Test", realm = "PvE", classFile = "WARRIOR", money = 100, bags = {} },
    Alt = { name = "Alt", realm = "PvE", classFile = "WARRIOR", money = 200, bags = {} },
} } }
loadAddon(goldNS, "Inventory")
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
    local reopened = { Inventory = ns.Inventory }
    loadAddon(reopened, "Core", "Locales")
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

-- Use the panel manager's actual placement and replacement code. At 1280
-- units wide, the bank cannot move to the right of the doublewide calendar.
local function replaceBankWithCalendar(bank)
    local source = readSource("Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua")
    local manager = { left=bank, RepairUIPanelState=noop, GetUIPanel=function(self,key) return self[key] end }
    local calendar = CreateFrame("Frame")
    calendar:Hide()
    local attributes = { [bank]={area="left",pushable=1}, [calendar]={area="doublewide"} }
    local layout = { RIGHT_OFFSET=768, RIGHT_OFFSET_BUFFER=80 }
    local env = setmetatable({
        FramePositionDelegate=manager, UIParent={GetRight=function() return 1280 end},
        GetUIPanelAttribute=function(frame,key) return attributes[frame][key] end,
        GetUIPanelLayoutAttribute=function(key) return layout[key] end,
        GetUIPanelWidth=Methods.GetWidth, CanOpenPanels=function() return true end,
        AreAllPanelsDisallowed=noop, C_CatalogShop={IsShop2Enabled=noop}, UnitIsDead=noop, securecall=noop,
    }, {__index=_G})
    local methods = sourceRange("function FramePositionDelegate:ShowUIPanel(", "function FramePositionDelegate:HideUIPanel(", source)
        ..sourceRange("function GetMaxUIPanelsWidth()", "function CanShowCenterUIPanel(", source)
    setfenv(assert(loadstring(methods)),env)()
    manager:ShowUIPanel(calendar)
    assert(calendar:IsShown() and not bank:IsShown())
end

-- 1.60.2 uses imported grid mixins for both bank items and bag sockets.
local function loadPaginatedBank(bankSource, camelot)
    local path = "Blizzard_PaginatedContainerGrid/"
    local modules = {}
    function import(name)
        local key = assert(name:match("%.(%w+)$"))
        if not modules[key] then
            modules[key] = assert(loadstring(readSource(path .. key .. ".lua"), "@Forever/" .. key))()
        end
        return modules[key]
    end
    loadRange("local s_passThroughClosureGenerators =", "function GenerateFlatClosure",
        readSource("Blizzard_SharedXMLBase/FunctionUtil.lua"))
    loadRange("local PrivateMixin =", "function CreateSecureMixinCopy", readSource("Blizzard_SharedXMLBase/Mixin.lua"))
    for i=1,9 do Enum.BagIndex["CharacterBankTab_"..i]=5+i end
    Enum.BagIndex.AccountBankTab_1=15
    PaginatedContainerGridEntryMixin = import(".GridEntryMixin")
    PaginatedContainerGridHeaderMixin = import(".GridHeaderMixin")
    CallbackRegistryMixin = {GenerateCallbackEvents=noop}
    EventRegistry.RegisterFrameEventAndCallback,EventRegistry.UnregisterFrameEventAndCallback=noop,noop
    EMPTY_BAG_SLOT_EFFECT_COLOR={GetRGBA=function() return 1,1,1,1 end}
    GetInventoryItemTexture,Methods.SetDesaturation=noop,noop
    loadRange("BankPanelItemButtonMixin = {};", "BankPanelPromptMixin =", bankSource)
    assert(loadstring(readSource("Blizzard_UIPanels_Game/Camelot/BankPanel.lua"), "@Forever/BankPanel.lua"))()
    assert(loadstring(camelot, "@Forever/BankFrame.lua"))()
end

local function setupPaginatedBank(panel)
    local grid = Mixin(CreateFrame("Frame",nil,panel),import(".Grid"))
    panel.PaginatedContainerGrid = grid
    panel.BankItemSearchBox = BankItemSearchBox
    panel.RequestTitleRefresh = noop
    PagedContentFrameBaseMixin = {Event={OnUpdate="OnUpdate"}}
    grid.RegisterCallback,grid.UnregisterCallback=noop,noop
    grid._collapsedContainers = {}
    grid._entryInitCallback = GenerateClosure(panel.OnGridEntryInit,panel)
    grid:SetScript("OnShow",grid.Grid_OnShow)
    grid:SetScript("OnHide",grid.Grid_OnHide)
    grid:SetScript("OnEvent",grid.Grid_OnEvent)
    -- Limit the mock page to the built-in container. Let Blizzard create the
    -- data, initialize each visible entry and process container events.
    function CreateDataProvider(rows) return rows end
    function grid:EnumerateValidEntries() return panel.itemButtonPool:EnumerateActive() end
    function grid:EnumerateValidHeaders() return pairs({}) end
    function grid:SetDataProvider(rows)
        panel.itemButtonPool:ReleaseAll()
        for _,entry in ipairs(rows[1].elements) do
            self:OnEntryInit(panel.itemButtonPool:Acquire(),entry)
        end
    end
end

-- Share the backpack's native bag ownership, cursor, search and item mocks.
local function checkBank()
    UpdateContainerFrameAnchors = noop -- Blizzard's BankFrameBaseMixin:OnHide
    BankFrame = CreateFrame("Frame", "BankFrame", UIParent)
    BankFrame:Hide()
    local clock = dofile("tests/support/timers.lua")
    local backpackListener = ItemEventListener
    C_QuestLog = C_QuestLog or {}
    -- WoW forwards callback arguments after the error handler. Let errors fail this replay.
    function xpcall(callback, _, ...) return true, callback(...) end
    loadRange("AsyncCallbackAPIType = {", "local function CreateListener",
        readSource("Blizzard_ObjectAPI/Mainline/AsyncCallbackSystem.lua"))
    ItemEventListener = CreateFrame("Frame")
    for key, fn in pairs(AsyncCallbackSystemMixin) do ItemEventListener[key] = fn end
    ItemEventListener:Init(AsyncCallbackAPIType.ASYNC_ITEM)
    local path = "Blizzard_UIPanels_Game/"
    local bankSource = readSource(path .. "Mainline/BankFrameTemplates.lua")
    local camelot = readSource(path .. "Camelot/BankFrame.lua")
    loadRange('StaticPopupDialogs["CONFIRM_BUY_BANK_TAB"] = {', "bankFrameWidthOverride =", camelot)
    loadRange("function StaticPopup_OnClick(dialog, index)", "local function CallOnButton(",
        readSource("Blizzard_StaticPopup/StaticPopup.lua"))
    BankFrameBaseMixin, BankFrameMixin, BankPanelMixin = {}, {}, {}
    loadRange("function BankFrameBaseMixin:SetTab(tabID)", "local function RegisterWithPlayerInteractionManager", bankSource)
    if paginated then
        assert(bankXML:find('inherits="ContainerGridEntryTemplate, BankItemButtonTemplate"',1,true))
        assert(bankXML:find('inherits="ContainerGridHeaderTemplate"',1,true))
        loadPaginatedBank(bankSource,camelot)
    else
        assert(bankXML:find('value="CamelotBankItemButtonTemplate"', 1, true))
        loadRange("BankPanelItemButtonMixin = {};", "BankPanelMixin = CreateFromMixins", bankSource)
        local panelEvents = assert(bankSource:match("local BankPanelEvents = %b{}"))
        local panelShow = assert(bankSource:find("function BankPanelMixin:OnShow()",1,true))
        loadRange("local BankPanelEvents =", "function BankPanelMixin:HideAllPrompts()",
            panelEvents .. "\n" .. bankSource:sub(panelShow))
        loadRange("function BankPanelMixin:OnEvent(event,", "function BankPanelMixin:GetTabData(", bankSource)
        loadRange("function BankPanelMixin:GenerateAndPlaceOnePageOfItemButtons", "BankPanelPromptMixin =", bankSource)
        loadRange("function BankFrameMixin:OnPageInfoChanged", "BankPageTabMixin = CreateFromMixins", camelot)
        loadRange("BankItemButtonBagMixin = {};", "BankBagCostMoneyDisplayMixin = {};", camelot)
    end
    loadRange("BankPanelSystemMixin = {};", "function BankPanelSystemMixin:IsActiveBankTypeLocked()", bankSource)
    loadRange("BankAutoSortButtonMixin = CreateFromMixins", "-- end test", bankSource .. "\n-- end test")
    loadRange("BankPanelPurchaseTabButtonMixin = CreateFromMixins", "BankPanelMoneyFrameMixin =", bankSource)
    GameTooltip.SetBagItem, CursorUpdate, ResetCursor = noop, noop, noop
    FrameUtil = {}
    loadRange("function FrameUtil.RegisterFrameForEvents", "function FrameUtil.RegisterFrameForUnitEvents",
        readSource("Blizzard_SharedXMLBase/FrameUtil.lua"))
    ItemButtonUtil.Event, ItemButtonUtil.TriggerEvent = { ItemContextChanged = "ItemContextChanged" }, noop
    CallbackRegistrantMixin = { OnShow = noop, OnHide = noop }
    TextureKitConstants = {}
    function SetItemButtonTextureVertexColor(button, r, g, b) button.icon:SetVertexColor(r,g,b) end
    function C_Container.GetContainerItemCooldown() return 0, 0, 0 end
    CooldownFrame_Set = noop
    local bank = BankFrame
    local panel = CreateFrame("Frame", "BankPanel", bank)
    function ShowUIPanel(frame) assert(frame==bank);frame:Show() end
    bank.SetPortraitToUnit = noop
    function bank:HasAnyForbiddenAspects(aspect)
        assert(not combat and aspect==Enum.ForbiddenAspect.ChangeParent)
        return self.parentRestricted or false
    end
    for k,v in pairs(BankFrameBaseMixin) do bank[k] = v end
    for k,v in pairs(BankFrameMixin) do bank[k] = v end
    for k,v in pairs(BankPanelMixin) do panel[k] = v end
    -- Run the native registrations, including search, locks, money and tab changes.
    panel.TabSettingsMenu = { Hide = noop }
    local popup
    local dialog = CreateFrame("Frame",nil,UIParent)
    dialog:Hide()
    dialog.MoneyFrame = {}
    dialog:SetScript("OnClick",StaticPopup_OnClick)
    BankCleanUpConfirmationPopup = {}
    function StaticPopup_Hide(target) if dialog.which==target then dialog:Hide() end end
    function StaticPopupSpecial_Hide(target) if popup==target then popup=nil end end
    panel.bankType = Enum.BankType.Character -- the default tab selected on load
    local generations = 0
    panel:SetScript("OnEvent",panel.OnEvent)
    panel:SetScript("OnShow",panel.OnShow)
    panel:SetScript("OnHide",panel.OnHide)
    bank.BankPanel, bank.TabIDToBankType = panel, {Enum.BankType.Character}
    bank:SetSize(480,460)
    panel:SetSize(480,460)
    panel.MoneyDisplay = { Refresh = noop }
    if paginated then
        setupPaginatedBank(panel)
        hooksecurefunc(panel.PaginatedContainerGrid,"SetDataProvider",function() generations=generations+1 end)
    else
        hooksecurefunc(panel,"GenerateItemSlotsForSelectedTab",function() generations=generations+1 end)
        panel.maximumTotalSlotsPerPage = tonumber(bankXML:match('key="maximumTotalSlotsPerPage" value="(%d+)"'))
        assert(panel.maximumTotalSlotsPerPage == 88)
        panel.useUniformItemSlotSpacing = true
        function panel:SetBankType(value) self.bankType = value end
        function panel:GetActiveBankType() return self.bankType end
        function panel:Reset()
            self.purchasedBankTabData = C_Bank.FetchPurchasedBankTabData(self.bankType)
            self.selectedTabID = self.purchasedBankTabData[1] and self.purchasedBankTabData[1].ID
            self:GenerateItemSlotsForSelectedTab()
        end
        EventRegistry:RegisterCallback("BankPanelMixin.PageInfoChanged",bank.OnPageInfoChanged,bank)
    end
    local function pool(parent, template)
        local active, unused = {}, {}
        local p = {}
        function p:EnumerateActive() return pairs(active) end
        function p:GetNumActive()
            local n = 0
            for _ in pairs(active) do n = n+1 end
            return n
        end
        function p:ReleaseAll()
            for obj in pairs(active) do
                obj:Hide()
                obj:ClearAllPoints()
                unused[#unused+1] = obj
            end
            wipe(active)
        end
        function p:Acquire()
            local obj = table.remove(unused)
            if not obj then
                obj = CreateFrame("ItemButton",nil,parent,template)
                if template == "BankPageTabTemplate" then
                    obj.SetPageInfo = function(self, kind, page) self.bankType,self.pageNumber = kind,page end
                end
            end
            active[obj] = true
            return obj
        end
        return p
    end
    panel.itemButtonPool = pool(panel,"CamelotBankItemButtonTemplate")
    if not paginated then
        bank.bankPageTabPool = pool(bank,"BankPageTabTemplate")
        bank.itemButtonBagPool = pool(bank,"BankItemButtonBagTemplate")
    end
    local free,paid,closed,purchased,partial,canUse = 0,0,0,0,false,true
    local openingBag
    local offer, deferClose
    local maxTabs=9
    function MoneyFrame_SetType(frame,kind)
        assert(frame.template=="SmallMoneyFrameTemplate" and kind=="STATIC")
        frame.moneyType=kind
    end
    function MoneyFrame_Update(frame,amount) frame.amount=amount end
    function SetMoneyFrameColorByFrame(frame,color) frame.moneyColor=color end
    local function ids()
        local result = {}
        for i=1,purchased do result[i] = i+5 end
        return result
    end
    C_Bank = {
        AreAnyBankTypesViewable = function() return true end,
        CanViewBank = function(kind) return bank:IsShown() and kind == 0 end,
        CanUseBank = function(kind) return canUse and C_Bank.CanViewBank(kind) end,
        FetchMaxNumBankTabs = function() return maxTabs end,
        FetchPurchasedBankTabIDs = function() return partial and {6} or ids() end,
        FetchNumPurchasedBankTabs = function() return purchased end,
        FetchPurchasedBankTabData = function()
            local result = {}
            for i,bag in ipairs(ids()) do result[i] = { ID=bag } end
            return result
        end,
        FetchNextPurchasableBankTabData = function()
            if purchased==0 then return {tabCost=0,canAfford=true} end
            if purchased<9 then return offer end
        end,
        PurchaseBankTab = function(kind)
            assert(kind==Enum.BankType.Character)
            if purchased==0 then
                assert(bank:IsVisible() and not LitePlusBank and not window:IsShown())
                assert(ContainerFrameSettingsManager.bagsShown, "a bag hook dirtied the native cache before the free tab")
                assert(openingBag.refresh, "a bag hook cancelled a refresh inside the native bank OnShow")
                free=free+1;return
            end
            assert(hardware,"paid bank slots require user confirmation")
            paid = paid+1
        end,
        CloseBankFrame = function()
            closed=closed+1
            if deferClose then return end
            fire("BANKFRAME_CLOSED")
            if bank:IsShown() then
                bank:Hide()
                EventRegistry:TriggerEvent("UIParentPanelManager.HideUIPanel",bank)
            end
        end,
    }
    if not paginated then C_Bank.ShouldUsePlayerBagsInBank = function() return true end end
    UIParent.height = 900
    bank:SetScript("OnEvent", bank.OnEvent)
    bank:SetScript("OnShow", bank.OnShow)
    bank:SetScript("OnHide", bank.OnHide)
    BankItemSearchBox:SetParent(paginated and panel or bank)
    if paginated then
        BankItemSearchBox:SetPoint("BOTTOMLEFT",panel.PaginatedContainerGrid,"TOPLEFT",60,36)
        BankItemSearchBox:SetSize(180,20)
    else
        BankItemSearchBox:SetPoint("TOPRIGHT",bank,"TOPRIGHT",-56,-33)
        BankItemSearchBox:SetSize(110,20)
    end
    BankItemSearchBox:Show()
    local function visit()
        generations=0
        BankFrame_Open()
        fire("BANKFRAME_OPENED")
        tick()
    end
    local function leave()
        if bank:IsVisible() then
            bank:Hide() -- native OnHide calls CloseBankFrame itself
        else
            fire("BANKFRAME_CLOSED")
            bank:Hide()
            EventRegistry:TriggerEvent("UIParentPanelManager.HideUIPanel",bank)
        end
        tick()
    end
    data[-2] = {}
    for bag=6,14 do data[bag],sizes[bag] = {},0 end
    local function equip(index, size, kind)
        local id = 8000+index*100+kind
        sizes[5+index] = size
        data[-2][index] = size>0 and {itemID=id,stackCount=1,iconFileID=id} or nil
        bagTypes[id] = {class=Enum.ItemClass.Container,subclass=kind,icon=id}
        C_Container.families[5+index] = kind==6 and 1024 or 0
    end
    local function assertNative(count, pages)
        assert(bank:IsVisible() and panel:IsVisible() and bank:GetParent()==UIParent)
        assert(not LitePlusBank or not LitePlusBank:IsVisible())
        for _,event in ipairs({"BAG_UPDATE","INVENTORY_SEARCH_UPDATE","BANK_TABS_CHANGED","PLAYER_MONEY"}) do
            assert(panel:IsEventRegistered(event),event.." belongs to the native grid")
        end
        if paginated then
            local grid = panel.PaginatedContainerGrid
            assert(BankItemSearchBox:GetParent()==panel and BankItemSearchBox.width==180)
            assert(BankItemSearchBox.point[2]==grid and BankItemSearchBox.point[4]==60 and BankItemSearchBox.point[5]==36)
            assert(grid:IsEventRegistered("ITEM_LOCK_CHANGED") and panel.itemButtonPool:GetNumActive()==sizes[6])
        else
            assert(BankItemSearchBox:GetParent()==bank and BankItemSearchBox.point[4]==-56 and BankItemSearchBox.width==110)
            assert(panel:IsEventRegistered("ITEM_LOCK_CHANGED"))
            assert(panel.itemButtonPool:GetNumActive()==count and bank.bankPageTabPool:GetNumActive()==pages)
            for socket in bank.itemButtonBagPool:EnumerateActive() do assert(socket:IsVisible()) end
        end
    end
    local function assertUnified()
        assert(bank:IsShown() and not bank:IsVisible() and bank:GetActiveBankType()==Enum.BankType.Character)
        assert(not panel:IsVisible() and not next(panel.events) and generations==0,"no hidden native page or registrations")
        if paginated then assert(not next(panel.PaginatedContainerGrid.events)) end
        assert(LitePlusBank:IsVisible() and LitePlusBank:GetParent()==UIParent and BankItemSearchBox:GetParent()==LitePlusBank)
    end
    local function bankItem(id, count)
        return {itemID=id,iconFileID=id,stackCount=count or 1,name="Bank"..id}
    end
    local setting = settings.LitePlus_UnifiedBank
    ns.Bank.Initialize(db)
    assert(setting.get() and db.bank.enabled == true, "missing bank preference defaults to enabled")
    do
        -- The real lookup initializes Blizzard's shared list on first use.
        local lookup = ContainerFrameUtil_GetShownFrameForID
        ContainerFrameUtil_GetShownFrameForID = function() error("backpack setup initialized the native bag lookup") end
        ns.Backpack.SetEnabled(true);tick()
        ContainerFrameUtil_GetShownFrameForID = lookup

        -- GenerateFrame starts an item load and rebuilds the list of shown bags
        -- before OpenAllBags returns to the native bank's free slot request.
        local generate = ContainerFrame_GenerateFrame
        ContainerFrame_GenerateFrame = function(frame, size, bag)
            ContainerFrameSettingsManager:MarkBagsShownDirty()
            generate(frame, size, bag)
            if bag == 0 then
                openingBag = frame
                function frame:EnumerateValidItems() return ipairs({potion}) end
                frame:AddItemsForRefresh()
                frame.EnumerateValidItems = nil
            end
            ContainerFrameSettingsManager:GetBagsShown()
        end
        for attempt=1,2 do
            combined = attempt == 2
            visit()
            assert(free==attempt and paid==0 and window:IsShown() and not LitePlusBank)
            assert(not openingBag.refresh, "the hidden bag load should be cancelled after the free tab request")
            fire("ITEM_DATA_LOAD_RESULT", data[0][1].itemID, true)
            if attempt==1 then
                leave()
                assert(not window:IsShown() and not IsAnyBagOpen())
                assert(not ContainerFrameSettingsManager.bagsShown, "closing hidden bags must invalidate the native list")
            end
        end
        ContainerFrame_GenerateFrame = generate
    end
    print("PASS: repeated free tab requests leave the native bag list and pending load intact during bank OnShow")
    purchased,sizes[6] = 1,48
    if paginated then fire("PLAYERBANKSLOTS_CHANGED",1) end
    fire("BANK_TABS_CHANGED",0);tick()
    assertNative(48,1)
    leave()
    for _, mode in ipairs({false, true}) do
        combined = mode
        ToggleBackpack();visit();assert(window:IsShown())
        leave();assert(window:IsShown(), "a manual open in the same frame must survive a bank visit")
        window:Hide();tick()
        visit();ToggleBackpack();leave()
        assert(not window:IsShown() and not IsAnyBagOpen(), "a manual close must survive bank dismissal")
    end
    local getItem, initialReads = C_Container.GetContainerItemInfo, 0
    C_Container.GetContainerItemInfo = function(bag,slot)
        if bag==6 then initialReads=initialReads+1 end
        return getItem(bag,slot)
    end
    visit()
    local view = assert(LitePlusBank)
    assertUnified()
    local row,price=view.Sockets,view.Sockets.Price
    local function checkSockets(owned,limit,enabled)
        assert(not row[1],"built-in storage has no bag socket")
        for i=2,9 do
            local socket=row[i]
            assert(socket:IsVisible()==(i<=limit))
            if paginated then
                assert(socket.id==5+i and socket.containerId==-2 and socket.containerSlotId==i)
                assert(socket:IsPurchased()==(i<=owned))
                assert(socket.visualState==(i<=owned and data[-2][i] and "Expanded" or "Empty"))
            end
            if i<=owned then
                local location=paginated and socket.itemLocation or socket.location
                assert(location.bag==-2 and location.slot==i)
                assert(socket.mouseEnabled and not socket.DisabledOverlay:IsShown())
                assert(not socket.Purchase or not socket.Purchase:IsShown())
            elseif i<=limit then
                local lock=socket.Purchase
                assert(socket.DisabledOverlay:IsVisible() and not socket.mouseEnabled)
                assert(lock:IsVisible() and lock.enabled==enabled and lock:GetAttribute("overrideBankType")==0)
                assert(not lock:GetScript("OnDragStart") and not lock:GetScript("OnReceiveDrag"))
            end
        end
    end
    checkSockets(1,9,false)
    assert(not price:IsVisible())
    offer={tabCost=1000,canAfford=true}
    fire("BANK_TABS_CHANGED",0);tick()
    C_Container.GetContainerItemInfo=getItem
    assert(initialReads==48, "late purchase data must not redraw the bank slots")
    assert(#view.layoutButtons==48 and view.width==window.width and panel.width==480 and bank.width==480)
    checkSockets(1,9,true)
    assert(window:IsShown() and price:IsVisible() and view.Search:IsVisible())
    assert(price.moneyType=="STATIC" and price.amount==1000 and price.moneyColor=="white")
    assert(view.SortButton.Icon.atlas==window.SortButton.Icon.atlas and view.Money.text==window.Money.text)
    input(potion,"OnClick","RightButton")
    assert(logs[#logs][1]=="bank" and logs[#logs][2]==0,"backpack transfers target the personal bank")
    assert(view.point[1]=="BOTTOMLEFT" and window.point[1]=="BOTTOMRIGHT")
    local backpackPosition=db.backpackPreview.position
    for _,handle in ipairs(view.children) do
        if handle.scripts.OnDragStart then
            input(handle,"OnDragStart")
            view.left,view.bottom=90,42
            input(handle,"OnDragStop")
        end
    end
    assert(db.bank.position.x==90 and db.bank.position.y==42 and db.backpackPreview.position==backpackPosition)
    local confirm, sorted = true, 0
    function GetCVarBool(name) assert(name=="bankConfirmTabCleanUp");return confirm end
    function StaticPopupSpecial_Show(frame) assert(hardware);popup=frame end
    function StaticPopup_Show(name,_,_,args)
        assert(hardware and args.bankType==Enum.BankType.Character)
        dialog.which,dialog.data=name,args
        dialog:Show()
        StaticPopupDialogs[name].OnShow(dialog,args)
    end
    local function checkDismissed(reason)
        local before=paid
        input(dialog,"OnClick",1)
        assert(not dialog:IsShown() and paid==before,reason)
    end
    function C_Container.SortBank(kind)
        assert(hardware and kind==Enum.BankType.Character)
        sorted=sorted+1
    end
    input(view.SortButton,"OnClick","LeftButton")
    assert(popup==BankCleanUpConfirmationPopup and sorted==0)
    combat=true;fire("PLAYER_REGEN_DISABLED")
    combat=false;fire("PLAYER_REGEN_ENABLED");tick()
    assert(popup==BankCleanUpConfirmationPopup,"combat must leave the separate sorting prompt alone")
    StaticPopupSpecial_Hide(popup)
    confirm=false
    input(view.SortButton,"OnClick","LeftButton")
    assert(sorted==1)
    for i=2,9 do
        local lock=row[i].Purchase
        input(lock,"OnEnter")
        assert(GameTooltip.text==ns.L.BANK_BUY_NEXT)
        input(lock,"OnLeave")
        input(lock,"OnClick","LeftButton")
        assert(dialog:IsShown() and dialog.which=="CONFIRM_BUY_BANK_TAB" and dialog.MoneyFrame.amount==1000 and paid==0)
        if i<9 then
            input(dialog,"OnClick",2)
            assert(not dialog:IsShown() and paid==0,"cancel must not buy a slot")
        end
    end
    print("PASS: native bank sorting and all eight locks use Blizzard's confirmation controls")
    do
        offer={tabCost=10000,canAfford=false}
        fire("BANK_TABS_CHANGED",Enum.BankType.Account);tick()
        assert(dialog:IsShown() and price.amount==1000)
        fire("BANK_TABS_CHANGED",0);tick()
        checkDismissed("price changed")
        assert(price.amount==10000 and price.moneyColor=="red")
        input(row[9].Purchase,"OnClick","LeftButton")
        assert(dialog:IsShown() and dialog.MoneyFrame.amount==10000 and paid==0)
        combat=true;fire("PLAYER_REGEN_DISABLED")
        checkDismissed("combat must invalidate an open purchase confirmation immediately")
        offer.canAfford=true;fire("PLAYER_MONEY");tick()
        checkSockets(1,9,false)
        assert(price.moneyColor=="white")
        offer.canAfford=false
        combat=false;fire("PLAYER_REGEN_ENABLED");tick()
        checkSockets(1,9,true)
        assert(price.moneyColor=="red" and not dialog:IsShown())
        input(row[2].Purchase,"OnClick","LeftButton")
        offer.tabCost=secret;fire("BANK_TABS_CHANGED",0);tick()
        checkSockets(1,9,false)
        assert(not price:IsVisible())
        checkDismissed("unreadable price")
        offer={tabCost=1000,canAfford=secret}
        fire("BANK_TABS_CHANGED",0);tick()
        assert(not price:IsVisible())
        offer={tabCost=1000,canAfford=true}
        maxTabs=secret;fire("BANK_TABS_CHANGED",0);tick()
        checkSockets(1,1,false)
        assert(not price:IsVisible())
        maxTabs=5;fire("BANK_TABS_CHANGED",0);tick()
        checkSockets(1,5,true)
        maxTabs=9
        fire("BANK_TABS_CHANGED",0);tick()
        assert(price:IsVisible() and price.amount==1000)
        input(row[2].Purchase,"OnClick","LeftButton")
        canUse=false;fire("BANK_TABS_CHANGED",0);tick()
        assert(not price:IsVisible())
        checkDismissed("bank data unavailable")
        canUse=true;fire("BANK_TABS_CHANGED",0);tick()
        assert(price:IsVisible())
        input(row[9].Purchase,"OnClick","LeftButton")
        fire("BANK_TABS_CHANGED",0);fire("PLAYER_MONEY");tick()
        assert(dialog:IsShown() and paid==0,"same slot and price preserve the pending confirmation")
        input(dialog,"OnClick",1)
        assert(not dialog:IsShown() and paid==1)
        -- The first purchase is in flight. A second dialog refers to the same slot.
        input(row[2].Purchase,"OnClick","LeftButton")
        assert(dialog:IsShown() and dialog.MoneyFrame.amount==1000)
        purchased=2
        fire("BANK_TABS_CHANGED",0)
        checkDismissed("the old slot cannot be confirmed before the layout update")
        tick()
        checkSockets(2,9,true)
        assert(price.amount==1000 and #view.layoutButtons==48)
        -- The count may also become readable only after the notification.
        input(row[9].Purchase,"OnClick","LeftButton")
        fire("BANK_TABS_CHANGED",0)
        assert(dialog:IsShown())
        purchased=3;tick()
        checkDismissed("a late slot change at the same price needs a fresh confirmation")
        checkSockets(3,9,true)
        offer.tabCost=1500;fire("BANK_TABS_CHANGED",0);tick()
        assert(price.amount==1500 and paid==1)
        print("PASS: native bank acceptance runs once, stale same-price and combat confirmations cannot purchase")
        print("PASS: price, affordability and native confirmation track late bank offers without a layout change")
    end
    local beforeReplacement=closed
    input(row[9].Purchase,"OnClick","LeftButton")
    assert(dialog:IsShown())
    deferClose=true
    replaceBankWithCalendar(bank);tick()
    checkDismissed("closing the bank")
    assert(not view:IsVisible() and not window:IsShown() and closed==beforeReplacement+1)
    fire("BAG_UPDATE",6);tick()
    assert(not view:IsVisible() and not IsAnyBagOpen())
    deferClose=false;fire("BANKFRAME_CLOSED");tick()
    visit();assertUnified()
    assert(window:IsVisible() and not dialog:IsShown())
    bank:Hide()
    EventRegistry:TriggerEvent("UIParentPanelManager.HideUIPanel",bank);tick()
    assert(not view:IsVisible() and not window:IsShown() and closed==beforeReplacement+2)
    visit();assertUnified()
    print("PASS: replacing the bank panel closes its own bags and allows the next visit")
    purchased=6
    equip(2,16,0);equip(3,16,6);equip(4,0,0);equip(5,16,2);equip(6,16,6)
    db.bank.collapsed[6]=true
    data[11][16]=bankItem(888,7)
    fire("BANK_TABS_CHANGED",0);tick()
    checkSockets(6,9,true)
    assertUnified()
    assert(#view.layoutButtons==80 and not view.buttons[8][1].isInitialized)
    cursor=bankItem(200)
    input(view.Content,"OnReceiveDrag")
    assert(not cursor and data[8][1].itemID==200,"drop into a bank section before it has ever been expanded")
    data[8][1]=nil
    input(view.Sections[6].button,"OnClick","LeftButton");tick()
    assert(#view.layoutButtons==112 and view.snapshot[9].count==0 and view.buttons[11][16].count==7)
    local function compareGroups()
        if not referenceGroups then return end
        local info = {{}}
        for i=2,purchased do info[i] = data[-2][i] or {} end
        Syndicator.API.GetCharacter = function() return {containerInfo={characterBank=info}} end
        local order = {6,7,8,9,10,11,12,13,14}
        local result = referenceGroups("Test","characterBank",order,#order,0)
        local offset=0
        local function compare(indices, key)
            for _,i in ipairs(indices) do
                local bag=order[i]
                for slot=1,sizes[bag] do
                    offset=offset+1
                    local button=view.layoutButtons[offset]
                    assert(button:GetBankTabID()==bag and button:GetContainerSlotID()==slot)
                    assert(button.point[2]==view.Sections[key].frame)
                end
            end
        end
        compare(result.main,0)
        for _,group in ipairs(result.special) do compare(group.indexesUsed,group.key) end
        assert(#view.layoutButtons==offset)
    end
    compareGroups()
    local ore = view.buttons[11][16]
    assert(ore:IsVisible() and ore.point[2]==view.Sections[6].frame)
    assert(ore:GetBankType()==Enum.BankType.Character)
    if paginated then
        assert(ore.containerId==11 and ore.containerSlotId==16 and ore.BagIndicator.texture)
    end
    assert(view.Sections[6].frame.point[5] > view.Sections[2].frame.point[5])
    assert(ore:GetBankTabID()==11 and ore:GetContainerSlotID()==16)
    print("PASS: native first bank purchase, unified 112 slots across two pages, equipped and empty sockets")

    input(ore,"OnClick","RightButton")
    assert(logs[#logs][1]=="bank" and logs[#logs][2]==11 and logs[#logs][3]==16)
    cursor,modified=nil,true
    input(ore,"OnClick","LeftButton");modified=false
    assert(StackSplitFrame.owner==ore and StackSplitFrame.count==7)
    hardware=true;ore:SplitStack(2);hardware=false
    StackSplitFrame:Hide()
    input(view.Content,"OnReceiveDrag")
    assert(not cursor and data[6][1].stackCount==2)
    input(ore,"OnDragStart");input(view.buttons[11][15],"OnReceiveDrag")
    assert(data[11][15].stackCount==5 and not data[11][16])
    fire("BAG_UPDATE",11);fire("BAG_UPDATE",6);tick()
    assert(ore.count==0 and view.buttons[11][15].count==5)
    data[11][15].isLocked=true;fire("ITEM_LOCK_CHANGED",11,15)
    assert(view.buttons[11][15].locked)
    data[11][15].isLocked=false;fire("ITEM_LOCK_CHANGED",11,15)
    assert(not view.buttons[11][15].locked)
    window.Search:SetText("Bank888")
    assert(view.buttons[11][15].matchesSearch and not potion.matchesSearch)
    BankItemSearchBox:SetText("missing")
    assert(not view.buttons[11][15].matchesSearch and window.Search:GetText()=="missing")
    BankItemSearchBox:SetText("")
    input(view.Sockets[6],"OnEnter")
    assert(ore.BagIndicator:IsShown() and not view.buttons[8][1].BagIndicator:IsShown())
    input(view.Sockets[6],"OnLeave")
    assert(not ore.BagIndicator:IsShown())
    local mining=view.Sections[6].button
    input(mining,"OnEnter")
    assert(ore.BagIndicator:IsShown() and view.buttons[8][1].BagIndicator:IsShown())
    assert(not mining.Collapsed:IsShown() and GameTooltip.lines[1][1]==ns.L.BAG_SECTION_COLLAPSE)
    local previous=db.backpackPreview.collapsed[6]
    input(mining,"OnClick","LeftButton");tick()
    assert(db.bank.collapsed[6] and db.backpackPreview.collapsed[6]==previous and not ore:IsVisible())
    assert(mining.Collapsed:IsShown() and GameTooltip.lines[1][1]==ns.L.BAG_SECTION_EXPAND)
    input(mining,"OnLeave")
    cursor=bankItem(200)
    input(view.Content,"OnClick","LeftButton")
    assert(not cursor and data[8][1].itemID==200)
    input(mining,"OnClick","LeftButton");tick()
    assert(ore:IsVisible() and view.buttons[8][1].count==1 and not mining.Collapsed:IsShown())
    print("PASS: Forever bank template right-click, split, drag/drop, locks, shared search, socket/section highlights and folded background drops")

    equip(2,16,2);fire("BAG_CONTAINER_UPDATE");tick()
    assertUnified()
    assert(ore==view.buttons[11][16] and view.Sections[2].frame.point[5] > view.Sections[6].frame.point[5])
    compareGroups()
    cursor=bankItem(8400)
    input(view.Sockets[4],"OnReceiveDrag")
    assert(not cursor and data[-2][4].itemID==8400)
    equip(4,16,0);fire("BAG_CONTAINER_UPDATE");tick()
    assert(#view.layoutButtons==128)
    compareGroups()
    input(row[9].Purchase,"OnClick","LeftButton")
    assert(dialog:IsShown())
    purchased=9
    for i=2,9 do equip(i,20,0) end
    fire("BANK_TABS_CHANGED",0);tick()
    assertUnified()
    checkSockets(9,9,false)
    checkDismissed("all slots purchased")
    assert(not price:IsVisible() and view.Sockets[9]:IsVisible())
    local fetchNext=C_Bank.FetchNextPurchasableBankTabData
    C_Bank.FetchNextPurchasableBankTabData=function() return offer end
    fire("PLAYER_MONEY");tick()
    assert(not price:IsVisible(),"ignore a stale offer when all sockets are purchased")
    C_Bank.FetchNextPurchasableBankTabData=fetchNext
    assert(view.height<UIParent.height and not view.ScrollBar:IsVisible())
    UIParent.height=800;fire("DISPLAY_SIZE_CHANGED");tick()
    assert(#view.layoutButtons==208 and view.ScrollBar:IsVisible() and view.buttons[14][20]:IsVisible())
    compareGroups()
    if referenceGroups then print("PASS: all slot identities and section order agree with Baganator's Forever bank grouping") end
    do
        local render = BankPanelItemButtonMixin.Refresh
        local nativeReads, gridReads
        BankPanelItemButtonMixin.Refresh = function(self)
            if self:GetParent()==panel then nativeReads=nativeReads+1 else gridReads=gridReads+1 end
            render(self)
        end
        local function checkUpdates(bag, index, expected, nativeExpected)
            nativeReads,gridReads=0,0
            if bag then fire("BAG_UPDATE",bag) end
            if index then fire("PLAYERBANKSLOTS_CHANGED",index) end
            tick()
            assert(nativeReads==(nativeExpected or 0) and gridReads==expected)
        end
        checkUpdates(0,nil,0)
        checkUpdates(14,nil,20)
        checkUpdates(14,9,20)
        checkUpdates(nil,9,20)
        local function checkLocksAndSearch(expectedNative, expectedGrid)
            nativeReads,gridReads=0,0
            fire("ITEM_LOCK_CHANGED",6,2);tick()
            assert(nativeReads==expectedNative and gridReads==expectedGrid)
            local get,searchReads=C_Container.GetContainerItemInfo,0
            C_Container.GetContainerItemInfo=function(bag,index)
                if bag>=6 then searchReads=searchReads+1 end
                return get(bag,index)
            end
            fire("INVENTORY_SEARCH_UPDATE");tick()
            C_Container.GetContainerItemInfo=get
            assert(searchReads==expectedNative*panel.itemButtonPool:GetNumActive()+expectedGrid*208)
        end
        checkLocksAndSearch(0,1)
        setting.set(false);tick()
        assertUnified()
        checkUpdates(14,nil,20)
        leave();visit()
        assertNative(88,3)
        checkUpdates(0,nil,0,paginated and 0 or 88)
        checkLocksAndSearch(1,0)
        setting.set(true);tick()
        assertNative(88,3)
        leave();visit()
        assertUnified()
        assert(view.point[4]==90 and view.point[5]==42)
        checkUpdates(14,nil,20)
        BankPanelItemButtonMixin.Refresh=render
        print("PASS: unified bank skips hidden native slots on bag, lock and search changes, the next visit honors the setting")
    end

    do
        local slot=view.buttons[6][2]
        data[6][2]=bankItem(893,5);uncached[893]=true
        fire("BAG_UPDATE",6);tick()
        assert(not slot:IsVisible())
        uncached[893]=nil;fire("ITEM_DATA_LOAD_RESULT",893,true);tick()
        assert(slot.count==5)
        setting.set(false);leave();visit()
        assert(panel:FindItemButtonByBankTabAndContainerSlotID(6,2).count==5)
        setting.set(true);leave();visit()
        local get, missing, reads = C_Container.GetContainerItemInfo, true, 0
        C_Container.GetContainerItemInfo=function(bag,index)
            if bag==6 and index==2 then
                reads=reads+1
                if missing then return end
            end
            return get(bag,index)
        end
        data[6][2]=bankItem(894,7)
        fire("BAG_UPDATE",6);tick()
        assert(not slot:IsVisible() and not metadataRequests[894], "cached item with no slot info cannot be clicked")
        missing=false;clock.advance(0.5);tick()
        assert(slot:IsVisible() and slot.count==7 and slot.icon.texture==894)
        missing=true;fire("ITEM_LOCK_CHANGED",6,2);reads=0
        clock.advance(5);tick()
        assert(not slot:IsVisible() and reads==8, "incomplete bank slot reads stop after four seconds")
        missing=false;fire("ITEM_LOCK_CHANGED",6,2);tick()
        assert(slot:IsVisible(), "a new lock event can recover an expired slot")
        C_Container.GetContainerItemInfo=get
        print("PASS: delayed stack on restored native page, hidden incomplete item and bounded slot recovery")

        local oldCD, oldQuest, oldSet = C_Container.GetContainerItemCooldown,C_Container.GetContainerItemQuestInfo,CooldownFrame_Set
        local duration, quest, enabled = 0,true,1
        slot.Cooldown={}
        C_Container.GetContainerItemCooldown=function(bag,index)
            if bag==6 and index==2 then return 1,duration,enabled end
            return oldCD(bag,index)
        end
        C_Container.GetContainerItemQuestInfo=function(bag,index)
            if bag==6 and index==2 then return {isQuestItem=quest} end
            return oldQuest(bag,index)
        end
        CooldownFrame_Set=function(widget,_,value) if widget==slot.Cooldown then widget.duration=value end end
        slot:Refresh()
        duration,quest=60,false
        fire("BAG_UPDATE_COOLDOWN");tick()
        assert(slot.Cooldown.duration==60 and slot.IconQuestTexture:IsShown())
        fire("UNIT_QUEST_LOG_CHANGED","player");tick()
        assert(not slot.IconQuestTexture:IsShown())
        quest=true;fire("QUEST_ACCEPTED",10);fire("QUEST_LOG_UPDATE");tick()
        assert(slot.IconQuestTexture:IsShown())
        local other = { BGR={hasSpell=true}, icon=slot:CreateTexture(), Cooldown={Clear=noop},
            GetParent=function() return slot:GetParent() end, GetID=function() return 2 end }
        local function checkTint(expected)
            assert(slot.icon.vertexColor[1]==expected)
            if referenceCooldown then
                referenceCooldown(other)
                assert(other.icon.vertexColor[1]==expected)
            end
        end
        enabled=0;fire("BAG_UPDATE_COOLDOWN");checkTint(0.4)
        duration,enabled=0,1;fire("BAG_UPDATE_COOLDOWN");checkTint(1)
        duration,enabled=60,0;fire("BAG_UPDATE_COOLDOWN");checkTint(0.4)
        data[6][2]=bankItem(896,4);duration,enabled=0,1
        fire("BAG_UPDATE",6);tick();checkTint(1)
        assert(slot.icon.texture==896)
        C_Container.GetContainerItemCooldown,C_Container.GetContainerItemQuestInfo,CooldownFrame_Set=oldCD,oldQuest,oldSet
        slot.Cooldown=nil
        modified=true;input(slot,"OnClick","LeftButton");modified=false
        assert(StackSplitFrame.owner==slot)
        combat=true;fire("PLAYER_REGEN_DISABLED")
        combat=false;fire("PLAYER_REGEN_ENABLED");tick()
        assert(StackSplitFrame.owner==slot and slot:IsVisible())
        StackSplitFrame:Hide()
        data[6][2]=nil; fire("BAG_UPDATE",6);tick()
        print("PASS: native cooldown and quest markers, unchanged combat transition preserves stack splitting")
    end
    do
        local get, blocked = C_Container.GetContainerItemInfo, 1
        C_Container.GetContainerItemInfo=function(bag,index)
            if bag==14 and index==blocked then return end
            return get(bag,index)
        end
        data[14][1]=bankItem(920,3)
        fire("BAG_UPDATE",14);tick()
        assert(not view.buttons[14][1]:IsVisible())
        clock.advance(3.75)
        blocked=2
        data[14][2]=bankItem(921,4)
        fire("BAG_UPDATE",14);tick()
        assert(view.buttons[14][1]:IsVisible() and not view.buttons[14][2]:IsVisible())
        clock.advance(0.30);blocked=nil
        clock.advance(0.5);tick()
        assert(view.buttons[14][2]:IsVisible() and view.buttons[14][2].count==4)
        C_Container.GetContainerItemInfo=get
        data[14][1],data[14][2]=nil,nil
        fire("BAG_UPDATE",14);tick()
        print("PASS: a late bank slot gets its own retry budget on the shared clock")
    end
    do
        -- The ticker can run after a different bag requests a layout check
        -- but before the next OnUpdate has validated the layout.
        local get, missing, attempts = C_Container.GetContainerItemInfo, true, 0
        C_Container.GetContainerItemInfo=function(bag,index)
            if bag==7 and index==1 then
                attempts=attempts+1
                if missing then return end
            end
            return get(bag,index)
        end
        local slot=view.buttons[7][1]
        data[7][1]=bankItem(930,6)
        fire("BAG_UPDATE",7);tick()
        attempts=0
        clock.advance(3.75)
        assert(attempts==7 and not slot:IsVisible())
        missing=false
        fire("PLAYERBANKSLOTS_CHANGED",9)
        clock.advance(0.25);tick()
        assert(attempts==7 and not slot:IsVisible(), "the other bag did not read this slot")
        clock.advance(0.5);tick()
        assert(attempts==8 and slot:IsVisible() and slot.count==6)
        clock.advance(2)
        assert(attempts==8, "no reads after successful recovery")
        C_Container.GetContainerItemInfo=get
        data[7][1]=nil
        fire("BAG_UPDATE",7);tick()
        print("PASS: a pending layout check preserves the eighth bank slot read")
    end
    input(view.Sockets[6],"OnEnter")
    assert(view.buttons[11][15].BagIndicator:IsShown())
    local prior=closed
    view:Hide();tick() -- Escape while a socket is hovered, without a separate OnLeave
    assert(not bank:IsShown() and not window:IsShown() and not view:IsVisible() and closed==prior+1)
    assert(not GameTooltip:IsOwned(view.Sockets[6]) and not view.buttons[11][15].BagIndicator:IsShown())
    assert(not next(panel.events) and not next(view.Sockets[2].events))
    print("PASS: same-capacity swaps, bag installation, scrolling, native bank close and bank-owned backpack")

    ns.Backpack.SetEnabled(false);tick()
    local function assertWaiting()
        assertUnified()
        assert(view.Loading:IsVisible() and not view.Sockets:IsVisible() and not view.SortButton.enabled)
        assert(not view.ScrollBox:IsVisible() and not view.buttons[7][1]:IsVisible())
    end
    -- Only purchased IDs and usable bags matter. Blizzard's page cache can lag.
    local fullTabs=C_Bank.FetchPurchasedBankTabData
    C_Bank.FetchPurchasedBankTabData=function() return {{ID=6}} end
    partial=true;visit()
    assertWaiting()
    assert(IsAnyBagOpen())
    partial=false;clock.advance(0.5);tick()
    assert(#view.layoutButtons==208 and view.Sockets[9]:IsVisible() and not view.Loading:IsVisible())
    assert(not view.buttons[11][15].BagIndicator:IsShown() and view.ScrollBar:IsVisible())
    assertUnified()
    C_Bank.FetchPurchasedBankTabData=fullTabs
    partial=true;fire("BANK_TABS_CHANGED",0);tick()
    setting.set(false);tick()
    assertWaiting()
    partial=false;leave();visit()
    assertNative(88,3)
    setting.set(true);leave();visit()
    assertUnified()
    print("PASS: late purchase records recover without generating native pages, disable during loading takes effect next visit")

    local bagID = data[-2][2].itemID
    local bagType = bagTypes[bagID]
    bagTypes[bagID]=nil
    fire("BAG_CONTAINER_UPDATE");tick()
    assertWaiting()
    assert(metadataRequests[bagID]==1)
    clock.advance(4.5);tick()
    assertWaiting()
    assert(metadataRequests[bagID]==1)
    bagTypes[bagID]=bagType
    fire("ITEM_DATA_LOAD_RESULT",bagID,true);tick()
    assert(view.buttons[7][20]:IsVisible())
    confirm=true
    input(view.SortButton,"OnClick","LeftButton")
    assert(popup==BankCleanUpConfirmationPopup)
    sizes[7]=0;fire("PLAYERBANKSLOTS_CHANGED",2);tick()
    assertWaiting()
    assert(not popup, "waiting for bank capacity must dismiss the sort confirmation")
    sizes[7]=20;clock.advance(0.5);tick()
    assert(view.buttons[7][20]:IsVisible())
    partial=true;fire("PLAYERBANKSLOTS_CHANGED",9);tick()
    assertWaiting()
    partial=false;clock.advance(0.5);tick()
    for i=1,20 do assert(view.buttons[7][i]:IsVisible()) end
    local recovered=view.buttons[7][20]
    cursor=bankItem(931,5)
    input(recovered,"OnReceiveDrag");fire("BAG_UPDATE",7);tick()
    assert(not cursor and recovered.count==5)
    input(recovered,"OnClick","LeftButton");fire("BAG_UPDATE",7);tick()
    assert(cursor.itemID==931 and cursor.stackCount==5 and recovered.count==0)
    cursor=nil
    sizes[7]=secret;fire("PLAYERBANKSLOTS_CHANGED",2);tick()
    assertWaiting()
    sizes[7]=20;clock.advance(0.5);tick()
    assert(recovered:IsVisible())
    print("PASS: late capacity and restricted reads wait in the same window, all 20 slots recover for deposits and withdrawals")
    local get, reads = C_Container.GetContainerItemInfo, {}
    C_Container.GetContainerItemInfo = function(bag,slot)
        reads[bag]=(reads[bag] or 0)+1
        return get(bag,slot)
    end
    data[14][20]=bankItem(890);uncached[890]=true
    fire("BAG_UPDATE",14);fire("BAG_UPDATE",14);fire("BAG_UPDATE",0);tick()
    assert(not view.buttons[14][20]:IsVisible() and metadataRequests[890]==1)
    assert(not reads[6] and reads[14]==19,"only ready slots of the changed bank bag refresh")
    wipe(reads)
    data[14][20]=bankItem(891);uncached[890]=nil
    fire("ITEM_DATA_LOAD_RESULT",890,true);tick()
    assert(view.buttons[14][20].icon.texture==891 and not reads[6])
    data[13][1],data[14][20],uncached[892]=bankItem(892),bankItem(892),true
    fire("BAG_UPDATE",13);fire("BAG_UPDATE",14);tick()
    assert(metadataRequests[892]==1 and not view.buttons[13][1]:IsVisible() and not view.buttons[14][20]:IsVisible())
    local callbacksForItem = ItemEventListener:GetCallbacks(892)
    assert(#callbacksForItem==1 and type(callbacksForItem[1])=="function")
    local readSlot=C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo=function(bag,index)
        if bag==11 and index==15 then return end
        return readSlot(bag,index)
    end
    fire("ITEM_LOCK_CHANGED",11,15)
    assert(not view.buttons[11][15]:IsVisible())
    C_Container.GetContainerItemInfo=readSlot
    leave()
    assert(type(callbacksForItem[1])~="function","closing cancels the native item callback")
    wipe(reads)
    fire("ITEM_DATA_LOAD_RESULT",892,true);fire("PLAYERBANKSLOTS_CHANGED",9);clock.advance(5);tick()
    assert(not reads[11] and not reads[13] and not reads[14] and not view:IsVisible() and not IsAnyBagOpen())
    uncached[892]=nil
    print("PASS: native backpack, bounded layout waits, coalesced bag updates and no late reads after close")

    ns.Backpack.SetEnabled(true);tick();toggle()
    assert(window:IsShown())
    wipe(reads)
    visit()
    C_Container.GetContainerItemInfo=get
    assertUnified()
    for bag in pairs(ns.CarriedBags) do
        assert(not reads[bag],"opening the bank must not refresh an already open backpack")
    end
    for _,bag in ipairs(view.bags) do assert(reads[bag]==sizes[bag]) end
    combat=true;fire("PLAYER_REGEN_DISABLED")
    setting.set(false);tick()
    assert(not mining.enabled and not view.SortButton.enabled)
    assertUnified()
    combat=false;fire("PLAYER_REGEN_ENABLED");tick()
    assertUnified()
    leave();visit()
    assertNative(88,3)
    combat=true;fire("PLAYER_REGEN_DISABLED");setting.set(true);tick()
    assertNative(88,3)
    combat=false;fire("PLAYER_REGEN_ENABLED");tick()
    assertNative(88,3)
    leave();visit()
    assertUnified()
    equip(2,20,6);fire("BAG_CONTAINER_UPDATE");tick()
    assert(view.buttons[7][1].point[2]==view.Sections[6].frame)
    combat=true;fire("PLAYER_REGEN_DISABLED")
    equip(2,16,0);fire("BAG_CONTAINER_UPDATE");tick()
    assertWaiting()
    combat=false;fire("PLAYER_REGEN_ENABLED");tick()
    assert(view.buttons[7][16]:IsVisible() and not view.buttons[7][20]:IsVisible())
    canUse=false;fire("PLAYERBANKSLOTS_CHANGED",2);tick()
    assertWaiting()
    canUse=true;clock.advance(0.5);tick()
    assert(view.buttons[11][15]:IsVisible())
    modified=true;input(view.buttons[11][15],"OnClick","LeftButton");modified=false
    assert(StackSplitFrame.owner==view.buttons[11][15])
    leave()
    assert(not StackSplitFrame.owner)
    assert(window:IsVisible(),"bank close must keep a manually opened backpack")
    assert(free==2 and paid==1)
    local numCreated=created
    visit()
    assert(view:IsVisible() and view.buttons[11][16]==ore and created==numCreated)
    setting.set(false);tick()
    data[6][2]=bankItem(932,5)
    fire("BAG_UPDATE",6);tick()
    assertUnified()
    assert(view.buttons[6][2].count==5)
    -- The setting must apply even if the panel stays shown for one extra frame.
    fire("BANKFRAME_CLOSED");tick()
    assert(not view:IsVisible() and bank:IsShown())
    bank:Hide()
    EventRegistry:TriggerEvent("UIParentPanelManager.HideUIPanel",bank);tick()
    visit()
    assertNative(88,3)
    assert(panel:FindItemButtonByBankTabAndContainerSlotID(6,2).count==5)
    data[6][2]=nil;fire("BAG_UPDATE",6);tick()
    assert(panel:FindItemButtonByBankTabAndContainerSlotID(6,2).count==0)
    leave()
    assert(not next(panel.events) and not view:IsVisible() and not db.bank.enabled)
    print("PASS: deferred bank toggles, combat capacity changes, manual backpack ownership and no auto-purchase of paid sockets")
    BankItemSearchBox.restricted=true
    setting.set(true);visit()
    assertNative(88,3)
    BankItemSearchBox.restricted=false
    leave();visit()
    assertUnified()
    local beforeClose=closed
    bank.parentRestricted=secret
    setting.set(false)
    deferClose=true
    replaceBankWithCalendar(bank)
    EventRegistry:TriggerEvent("UIParentPanelManager.HideUIPanel",bank);tick()
    assert(not view:IsVisible() and window:IsVisible() and closed==beforeClose+1)
    deferClose=false;fire("BANKFRAME_CLOSED");tick()
    assert(window:IsVisible() and closed==beforeClose+1)
    visit()
    assertUnified()
    bank.parentRestricted=false
    input(view.CloseButton,"OnClick","LeftButton");tick()
    visit()
    assertNative(88,3)
    leave()
    print("PASS: restricted parenting preserves the working bank, panel dismissal closes the interaction once")
    ItemEventListener = backpackListener
end
checkBank()

-- Replay actual native container lifecycle and rendering against the same bag data.
local function checkBagUpdates()
    local clock = dofile("tests/support/timers.lua")
    assert(loadstring(sourceRange("local BagUpdaterMixin =", "local function ContainerFrame_IsHeldBag")..
        sourceRange("function ContainerFrame_OnEvent", "function ContainerFrame_AddButtons_BagFilters")))()
    loadRange("function ContainerFrame_OnLoad", "function ContainerFrame_UpdatePortraitPosition")
    loadRange("function ContainerFrameMixin:UpdateIfShown()", "function ContainerFrameMixin:UpdateCooldowns()")
    loadRange("function ContainerFrame_UpdateAll()", "function ContainerFrame_UpdateLocked(")
    loadRange("function ContainerFrame_GenerateFrame(", "local function GetInitialContainerFrameOffsetX")
    ContainerFrameCombinedBagsMixin={}
    loadRange("function ContainerFrameCombinedBagsMixin:OnLoad()", "function ContainerFrameCombinedBagsMixin:OnShow()")
    CreateFramePool, ContainerFrame_UpdatePortraitPosition = noop,noop
    HelpTip={Hide=noop}
    function CreateTexturePool(_,_,_,template)
        assert(template=="BagEndDividerTemplate")
        return {ReleaseAll=noop}
    end
    ContainerFrameSettingsManager.CheckBagSetup,ContainerFrameSettingsManager.OnBagContainerUpdate=noop,noop
    local nativeItems,questReads,itemReads=0,0,0
    local getInfo,getQuest=C_Container.GetContainerItemInfo,C_Container.GetContainerItemQuestInfo
    C_Container.GetContainerItemInfo=function(bag,slot)
        itemReads=itemReads+1
        return getInfo(bag,slot)
    end
    C_Container.GetContainerItemQuestInfo=function(bag,slot)
        questReads=questReads+1
        return getQuest(bag,slot)
    end
    local function setupFrame(frame)
        frame.PortraitButton={SetupMenu=noop,SetPoint=noop}
        frame.GetPortrait,frame.RegisterForTransitions,frame.ClearItems=noop,noop,noop
        frame.SetPortraitTextureSizeAndOffset,frame.SetTitleOffsets=noop,noop
        frame.UpdateName,frame.UpdateBackground,frame.UpdateMiscellaneousFrames=noop,noop,noop
        frame.UpdateFrameSize,frame.UpdateItemLayout,frame.CheckUpdateDynamicContents=noop,noop,noop
        frame.UpdateFilterIcon,frame.UpdateSearchBox,frame.UpdateItemContextMatching=noop,noop,noop
        frame.Raise,frame.CloseTutorial,frame.SetBagSize=noop,noop,noop
        frame.SetBagID,frame.GetBagID=Methods.SetID,Methods.GetID
        frame.Update,frame.UpdateIfShown=ContainerFrameMixin.Update,ContainerFrameMixin.UpdateIfShown
        frame.UpdateCooldowns,frame.UpdateSearchResults=ContainerFrameMixin.UpdateCooldowns,BaseContainerFrameMixin.UpdateSearchResults
        function frame:HasAnyForbiddenAspects(aspect)
            if aspect==Enum.ForbiddenAspect.ChangeParent then return self.parentRestricted or false end
            assert(aspect==Enum.ForbiddenAspect.EventRegistrations)
            return self.eventsRestricted or false
        end
        function frame:MatchesBagID(bag)
            return self==ContainerFrameCombinedBags and bag>=0 and bag<=4 or self:GetID()==bag
        end
        function frame:UpdateItemSlots()
            self.Items={}
            for bag=0,5 do
                if self:MatchesBagID(bag) then
                    local parent=CreateFrame("Frame",nil,self)
                    parent:SetID(bag)
                    for s=1,sizes[bag] do
                        local b=CreateFrame("ItemButton",nil,parent,"ContainerFrameItemButtonTemplate")
                        b:SetID(s)
                        self.Items[#self.Items+1]=b
                    end
                end
            end
        end
        function frame:EnumerateValidItems() return ipairs(self.Items) end
        function frame:UpdateItems()
            nativeItems=nativeItems+#self.Items
            originalRender(self)
        end
        frame:SetScript("OnEvent",ContainerFrame_OnEvent)
        frame:SetScript("OnShow",ContainerFrame_OnShow)
        frame:SetScript("OnHide",ContainerFrame_OnHide)
        if frame==ContainerFrameCombinedBags then ContainerFrameCombinedBagsMixin.OnLoad(frame)
        else ContainerFrame_OnLoad(frame) end
    end
    UIParent.height=900
    ns.Backpack.SetEnabled(false);CloseAllBags();tick()
    local capacity={[0]=16,4,0,0,0,6}
    for bag=0,5 do
        sizes[bag]=capacity[bag]
        data[bag]={}
        if bag~=0 then
            bagItems[bag]=9000+bag
            bagTypes[9000+bag]={class=1,subclass=0,icon=9000+bag}
        end
    end
    data[0][1]={itemID=250,stackCount=3,name="Test",iconFileID=250}
    db.backpackPreview.collapsed.reagentBag,db.backpackPreview.collapsed.keyring=false,false
    sizes[-1]=2
    for i=1,NUM_CONTAINER_FRAMES do setupFrame(_G["ContainerFrame"..i]) end
    setupFrame(ContainerFrameCombinedBags)
    local function reset() nativeItems,questReads,itemReads=0,0,0 end

    -- With no other panels up, a hidden bag must not consume the next Escape.
    local menuShown
    local env = setmetatable({
        GetUIPanel=noop, HideUIPanel=noop, UpdateUIPanelPositions=noop,
        securecallfunction=function(fn, ...) return fn(...) end,
        GameMenuFrame_Show=function() menuShown=true end,
    }, {__index=_G})
    function env.securecall(name, ...) return env[name](...) end
    setfenv(assert(loadstring(readSource("Blizzard_GameMenuEsc/Blizzard_GameMenuEsc.lua"))),env)()
    local manager = readSource("Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua")
    local dismiss = sourceRange("function CloseSpecialWindows()", "function UpdateUIPanelPositions(currentFrame)", manager)
    setfenv(assert(loadstring(dismiss)),env)()
    local merchant = CreateFrame("Frame", "BankRegressionMerchant")
    for _,mode in ipairs({false,true}) do
        combined=mode
        local main=combined and ContainerFrameCombinedBags or ContainerFrame1
        ns.Backpack.SetEnabled(true);tick()
        for _,open in ipairs({ToggleBackpack, ToggleAllBags}) do
            open();tick();assert(window:IsVisible())
            input(window.CloseButton,"OnClick","LeftButton");tick()
            menuShown=false
            env.ToggleGameMenu();tick()
            assert(menuShown, "after closing with X the first Escape should reach the menu")
        end

        -- A merchant forces an update on close if it didn't open the bags.
        -- Hidden loads must still cancel immediately outside the bank.
        ToggleBackpack();tick()
        OpenAllBags(merchant,true);tick()
        uncached[250]=true
        CloseAllBags(merchant,true)
        assert(window:IsShown() and not main.refresh and not hasItemWait(250))
        reset();finishItemLoad(250);tick()
        assert(nativeItems==0 and itemReads==0,"an early item callback redrew hidden bags after merchant close")
        window:Hide();tick()

        reset();OpenAllBags();tick()
        -- GenerateFrame renders once synchronously even below a hidden parent.
        assert(nativeItems==26 and itemReads==54 and main:IsShown() and not main:IsVisible())
        assert(main:IsEventRegistered("BAG_OPEN") and main:IsEventRegistered("BAG_CLOSED"))
        assert(ContainerFrameCombinedBags:IsEventRegistered("BAG_CONTAINER_UPDATE"))
        assert(not main:IsEventRegistered("QUEST_ACCEPTED") and not main:IsEventRegistered("UNIT_QUEST_LOG_CHANGED"))
        assert(not main:IsEventRegistered("BAG_UPDATE") and not main:IsEventRegistered("INVENTORY_SEARCH_UPDATE"))

        reset();fire("QUEST_ACCEPTED",33);fire("UNIT_QUEST_LOG_CHANGED","player");fire("QUEST_LOG_UPDATE");tick()
        assert(nativeItems==0 and itemReads==0 and questReads==28, "only the visible quest markers refresh once")
        reset();fire("UNIT_QUEST_LOG_CHANGED","party1");tick()
        assert(questReads==0)
        reset();fire("BAG_UPDATE",7);fire("BAG_UPDATE_DELAYED");tick()
        assert(nativeItems==0 and itemReads==0 and questReads==0,"a bank-only batch leaves the backpack alone")
        reset();fire("BAG_UPDATE",1);fire("BAG_UPDATE",1);fire("BAG_UPDATE",7);fire("BAG_UPDATE_DELAYED");tick()
        assert(nativeItems==0 and itemReads==4 and questReads==4,"only the changed four-slot bag is rendered")
        reset();fire("BAG_UPDATE",1);fire("BAG_UPDATE_DELAYED");fire("UNIT_QUEST_LOG_CHANGED","player");tick()
        assert(itemReads==4 and questReads==28,"a simultaneous quest update must not reread the changed slots")
        reset();fire("BAG_UPDATE",0);fire("BAG_UPDATE",1);fire("BAG_UPDATE_DELAYED");tick()
        assert(itemReads==20,"a transfer refreshes both affected bags")
        reset();fire("BAG_UPDATE",secret);fire("BAG_UPDATE",7);fire("BAG_UPDATE_DELAYED");tick()
        assert(itemReads==28,"unreadable bag IDs still trigger a full refresh")
        reset();fire("INVENTORY_SEARCH_UPDATE");tick()
        assert(itemReads==28, "search still visits all visible bags after a partial render")
        reset();fire("BAG_UPDATE",1);fire("BAG_UPDATE_DELAYED");OpenAllBags();tick()
        assert(nativeItems==0 and itemReads==28,"same-frame reopen and bag change render just once")

        do
            -- Model a cached item whose container record arrives later, with
            -- no further BAG_UPDATE for the affected bag.
            local get = C_Container.GetContainerItemInfo
            local missing = true
            C_Container.GetContainerItemInfo = function(bag, slot)
                if missing and bag==0 and slot==1 then return end
                return get(bag,slot)
            end
            fire("BAG_UPDATE",0);fire("BAG_UPDATE_DELAYED");tick()
            assert(not potion:IsVisible() and not hasItemWait(250))
            for _,button in window:EnumerateValidItems() do assert(button~=potion) end
            missing=false
            reset();fire("BAG_UPDATE",1);fire("BAG_UPDATE_DELAYED");tick()
            assert(itemReads==4)
            clock.advance(0.5);tick()
            assert(itemReads==5 and potion:IsVisible() and potion.count==3 and potion.texture==250)

            uncached[250],missing=true,true
            fire("BAG_UPDATE",0);fire("BAG_UPDATE_DELAYED");tick()
            assert(hasItemWait(250))
            finishItemLoad(250);tick()
            assert(not potion:IsVisible(), "the async renderer must also verify the slot")
            missing=false;clock.advance(0.5);tick()
            assert(potion:IsVisible() and potion.count==3)
            missing=true;fire("BAG_UPDATE",0);fire("BAG_UPDATE_DELAYED");tick()
            CloseAllBags();tick();reset()
            missing=false;clock.advance(5);tick()
            assert(not window:IsVisible() and not potion:IsVisible() and itemReads==0)
            C_Container.GetContainerItemInfo=get
            OpenAllBags();tick()
            assert(potion:IsVisible() and potion.count==3)
        end

        -- Moving one stack must not remove the other bag's outstanding load.
        uncached[251]=true
        data[0][2],data[1][1]={itemID=251,stackCount=3,iconFileID=251},{itemID=251,stackCount=2,iconFileID=251}
        fire("BAG_UPDATE",0);fire("BAG_UPDATE",1);fire("BAG_UPDATE_DELAYED");tick()
        assert(not item(0,2):IsVisible() and not item(1,1):IsVisible() and hasItemWait(251))
        data[1][1]=nil
        fire("BAG_UPDATE",1);fire("BAG_UPDATE_DELAYED");tick()
        assert(item(1,1):IsVisible() and hasItemWait(251))
        reset();finishItemLoad(251);tick()
        assert(itemReads==1 and item(0,2):IsVisible() and item(0,2).count==3)
        data[0][2]=nil
        input(window.Sections.reagentBag.button,"OnClick","LeftButton")
        reset();fire("BAG_UPDATE",5);fire("BAG_UPDATE_DELAYED");tick()
        assert(itemReads==0 and not ore:IsVisible(),"folded bags stay hidden during partial updates")
        input(window.Sections.reagentBag.button,"OnClick","LeftButton")
        sizes[1]=3
        reset();fire("BAG_UPDATE",1);fire("BAG_UPDATE_DELAYED");tick()
        assert(itemReads==27 and not item(1,4):IsVisible(),"capacity changes rebuild the entire visible grid")
        sizes[1]=4
        reset();fire("BAG_UPDATE",1);fire("BAG_UPDATE_DELAYED");tick()
        assert(itemReads==28 and item(1,4):IsVisible())
        CloseAllBags();tick()

        uncached[250]=true
        OpenAllBags();tick()
        assert(hasItemWait(250) and not main.refresh and not potion:IsVisible())
        CloseAllBags();tick()
        assert(not hasItemWait(250))
        reset();finishItemLoad(250);tick()
        assert(nativeItems==0 and itemReads==0,"no delayed native render after closing the unified backpack")

        combat=true;fire("PLAYER_REGEN_DISABLED");ns.Backpack.SetEnabled(false)
        assert(not main:IsEventRegistered("QUEST_ACCEPTED"))
        combat=false;fire("PLAYER_REGEN_ENABLED");tick()
        assert(main:IsEventRegistered("QUEST_ACCEPTED") and main:IsEventRegistered("UNIT_QUEST_LOG_CHANGED"))
        uncached[250]=true
        OpenAllBags();tick()
        assert(main:IsVisible() and hasItemWait(250) and main.refresh)
        reset();finishItemLoad(250);tick()
        assert(nativeItems==(combined and 20 or 16),"disabled feature leaves native asynchronous updates intact")
        reset();fire("QUEST_ACCEPTED",33);fire("UNIT_QUEST_LOG_CHANGED","player");tick()
        assert(nativeItems==52 and itemReads==52,"native updates resume after disabling")
        CloseAllBags();tick()
    end
    combined=false
    local function checkParents(parent)
        for i=0,NUM_CONTAINER_FRAMES do
            local frame=i==0 and ContainerFrameCombinedBags or _G["ContainerFrame"..i]
            assert(frame:GetParent()==parent, "partial handoff of "..frame:GetName())
            for _,event in ipairs({"QUEST_ACCEPTED","UNIT_QUEST_LOG_CHANGED"}) do
                assert(frame:IsEventRegistered(event)==(parent==UIParent), "partial event handoff of "..frame:GetName())
            end
        end
    end
    OpenAllBags();tick()
    ContainerFrame2.parentRestricted=true
    ns.Backpack.SetEnabled(true);tick()
    checkParents(UIParent)
    assert(ns.Backpack.IsEnabled() and ContainerFrame1:IsVisible() and ContainerFrame2:IsVisible() and not window:IsShown())
    CloseAllBags();tick();OpenAllBags();tick()
    assert(ContainerFrame1:IsVisible() and not window:IsShown(), "blocked takeover leaves native bag keys in control")
    ContainerFrame2.parentRestricted=false
    combat=true;fire("PLAYER_REGEN_DISABLED")
    combat=false;fire("PLAYER_REGEN_ENABLED");tick()
    local hiddenParent=ContainerFrame1:GetParent()
    assert(hiddenParent~=UIParent and window:IsVisible())
    checkParents(hiddenParent)

    ContainerFrame2.parentRestricted=secret
    reset();ns.Backpack.SetEnabled(false);tick()
    checkParents(hiddenParent)
    assert(not ns.Backpack.IsEnabled() and window:IsVisible() and IsAnyBagOpen() and itemReads==0)
    reset();fire("BAG_UPDATE",1);fire("BAG_UPDATE_DELAYED");tick()
    assert(itemReads==4 and nativeItems==0, "blocked restoration keeps unified updates active")
    CloseAllBags();tick();assert(not window:IsShown())
    OpenAllBags();tick();assert(window:IsVisible() and not ContainerFrame1:IsVisible())
    combat=true;fire("PLAYER_REGEN_DISABLED")
    combat=false;fire("PLAYER_REGEN_ENABLED");tick()
    assert(window:IsVisible() and window.SortButton.enabled)
    ContainerFrame2.parentRestricted=false
    ns.Backpack.SetEnabled(true);ns.Backpack.SetEnabled(false);tick()
    checkParents(UIParent)
    assert(not window:IsShown() and not IsAnyBagOpen())

    ContainerFrameContainer=CreateFrame("Frame",nil,UIParent)
    ContainerFrame2:SetParent(ContainerFrameContainer)
    ns.Backpack.SetEnabled(true);tick()
    assert(ContainerFrame2:GetParent()==hiddenParent)
    local otherParent=CreateFrame("Frame",nil,UIParent)
    ContainerFrame2:SetParent(otherParent)
    ContainerFrame2.parentRestricted=true
    ContainerFrameCombinedBags.parentRestricted=true
    ns.Backpack.SetEnabled(false);tick()
    assert(ContainerFrame1:GetParent()==hiddenParent)
    ContainerFrameCombinedBags.parentRestricted=false
    combat=true;fire("PLAYER_REGEN_DISABLED")
    combat=false;fire("PLAYER_REGEN_ENABLED");tick()
    assert(ContainerFrame2:GetParent()==otherParent and ContainerFrame1:GetParent()==UIParent)
    ContainerFrame2.parentRestricted=false
    ns.Backpack.SetEnabled(true);tick()
    assert(ContainerFrame2:GetParent()==otherParent and ContainerFrame1:GetParent()==UIParent)
    ns.Backpack.SetEnabled(false)
    ContainerFrame2:SetParent(UIParent)
    print("PASS: restricted parenting preserves native or unified bags, events and routing until a permitted switch")

    ns.Backpack.SetEnabled(true);tick()
    ContainerFrame1.eventsRestricted=true
    ns.Backpack.SetEnabled(false);tick()
    assert(ContainerFrame1:GetParent()==UIParent and not ContainerFrame1:IsEventRegistered("QUEST_ACCEPTED"))
    OpenAllBags();tick()
    assert(not ContainerFrame1:IsEventRegistered("QUEST_ACCEPTED"))
    ContainerFrame1.eventsRestricted=false
    fire("BAG_UPDATE",0);tick()
    assert(ContainerFrame1:IsEventRegistered("QUEST_ACCEPTED") and ContainerFrame1:IsEventRegistered("UNIT_QUEST_LOG_CHANGED"))
    CloseAllBags();tick()
    ContainerFrame1:UnregisterEvent("QUEST_ACCEPTED")
    ContainerFrame2.eventsRestricted=true
    ns.Backpack.SetEnabled(true);tick()
    assert(ContainerFrame2:GetParent()==hiddenParent and ContainerFrame2:IsEventRegistered("QUEST_ACCEPTED"))
    ns.Backpack.SetEnabled(false);tick()
    assert(not ContainerFrame1:IsEventRegistered("QUEST_ACCEPTED"))
    print("PASS: first Escape reaches the menu after X, and merchant dismissal cancels hidden loads immediately")
    print("PASS: native combined and individual bag refresh counts, partial batches, shared loads, quest events and combat restoration")
    print("PASS: cached and asynchronous backpack slots stay hidden until readable, retry individually and stop on close")
    print("PASS: paused quest events survive restricted handoff and resume on the next permitted native refresh")
end
checkBagUpdates()
