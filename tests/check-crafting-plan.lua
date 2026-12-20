-- Run from the repository root with zhCN or enUS. Optionally pass the pinned
-- Forever Interface/AddOns directory to use Blizzard's selection and spinner.
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")
local locale, ui = arg[1] or "zhCN", arg[2]
local combat, guid = false, "Player-1"
function GetLocale() return locale end
function GetCurrentRegion() return 1 end
function UnitFactionGroup() return "Alliance" end
function UnitGUID() return guid end
function RegionalUniqueNamesEnabled() return false end
function GetRealmName() return "Test" end
function time() return 1000 end
function InCombatLockdown() return combat end
local function prohibited() error("unexpected crafting, auction request or price lookup") end
C_AuctionHouse = { ReplicateItems = prohibited, SendSearchQuery = prohibited, StartCommoditiesPurchase = prohibited }
Enum.TradeskillRecipeType = { Item = 1, Salvage = 2, Enchant = 3, Gathering = 4 }
local ns = { AuctionHelper = { Refresh = noop, RefreshPage = noop }, ItemTips = { RefreshPrices = noop, RefreshTooltips = noop } }
loadAddon(ns, "Core", "Locales", "AuctionScanner", "AuctionMarket", "AuctionRefresh", "AuctionQuotes",
    "AuctionSearch", "AuctionPrices", "ShoppingList", "CraftingCosts", "CraftingPlan")
local L, auction, list = ns.L, ns.AuctionPrices, ns.ShoppingList
local loader = mock.frames[#mock.frames] -- CraftingPlan is the last module loaded.
local saved = { auctionPrices = { craftingCosts = false } }
list.Initialize(saved)
auction.Initialize(saved)
auction.GetPrice = prohibited
assert(auction.GetShoppingList() and not auction.GetCraftingCosts())
assert(L.CRAFT_PLAN_ADD == (locale == "enUS" and "Add to List" or "加入清单"))
local message, report = nil, print
function print(text) message = text end
local calls, latest, add = 0, nil, list.AddPlan
function list.AddPlan(plan)
    calls, latest = calls + 1, plan
    return add(plan)
end

function mock.methods:IsForbidden() return self.forbidden or false end
function mock.methods:IsEnabled() return self.enabled end
function mock.methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
GameTooltip = CreateFrame("GameTooltip")
function GameTooltip:SetOwner(owner) self.owner = owner end
function GameTooltip:IsOwned(owner) return self.owner == owner end
function GameTooltip:SetText(title) self.title = title; self:ClearLines() end
GameTooltip:SetScript("OnHide", function(self) self.owner = nil end)

local names = { [11] = "Robe", [12] = "Powder", [2996] = "Bolt", [2589] = "Linen" }
local loads, immediate, nameReads = {}, false, 0
C_Item = {
    GetItemNameByID = function(id)
        if id == 13 then nameReads = nameReads + 1 end
        return names[id]
    end,
    DoesItemExistByID = function() return true end,
    IsItemDataCachedByID = function(id) return names[id] ~= nil end,
    RequestLoadItemDataByID = function(id)
        loads[id] = (loads[id] or 0) + 1
        if immediate then
            mock.fire("ITEM_DATA_LOAD_RESULT", id, true)
            names[id] = "Ore"
            mock.fire("ITEM_DATA_LOAD_RESULT", id, true)
        end
    end,
}
local function slot(id, count)
    return { required = true, reagentType = 1, reagents = { { itemID = id } },
        quantityRequired = count, variableQuantities = {}, GetQuantityRequired = function(self)
            return self.variableQuantities[1] and self.variableQuantities[1].quantity or self.quantityRequired
        end }
end
local function recipe(recipeID, id, low, high, ...)
    return { recipeID = recipeID, outputItemID = id, quantityMin = low, quantityMax = high,
        recipeType = 1, isRecraft = false, reagentSlotSchematics = { ... } }
end
local cloth, thread = slot(2996, 9), slot(10, 1)
cloth.variableQuantities = { { reagent = { itemID = 2996 }, quantity = 3 } }
local book = {
    [2963] = recipe(2963, 2996, 1, 1, slot(2589, 2)),
    [101] = recipe(101, 11, 1, 1, cloth, thread, { slotIndex = 3, reagentType = 2, required = false }),
    [102] = recipe(102, 12, 4, 4, slot(13, 2)),
    [103] = recipe(103, 12, 1, 2, slot(13, 1)),
    [104] = recipe(104, 13, 1, 1, slot(10, 2)),
}
local own, ready, changing, learned = true, true, false, true
local reads, levelRead = 0
Professions = { InLocalCraftingMode = function() return own end, EraseRecraftingTransitionData = noop,
    GetHighestLearnedRecipe = function(info) return info.highest end }
C_TradeSkillUI = {
    IsTradeSkillReady = function() return ready end, IsDataSourceChanging = function() return changing end,
    GetFilteredRecipeIDs = function() return {} end, CraftRecipe = prohibited,
    GetRecipeInfo = function(id, level)
        assert(ready and own and not changing and not combat and not issecretvalue(id) and not issecretvalue(level))
        reads, levelRead = reads + 1, level
        return { recipeID = id, learned = learned, unlockedRecipeLevel = id == 101 and 2 or nil }
    end,
    GetRecipeSchematic = function(id, recraft, level)
        assert(recraft == false and levelRead == level)
        return book[id]
    end,
    GetRecipeOutputItemData = function(id) return { itemID = id == 2963 and 2996 or nil } end,
}

local page = CreateFrame("Frame")
local form, box = CreateFrame("Frame", nil, page), CreateFrame("EditBox", nil, page)
page.SchematicForm, page.CreateMultipleInputBox = form, box
page.GamepadCreateMultiple = { EnablePrompt = noop, DisablePrompt = noop }
page.ValidateControls, page.GuildFrame = noop, { Clear = noop }
form.Details, form.ClearTransaction = { CancelAllAnims = noop }, noop
local transaction = { allocations = { allocs = {}, GetSize = function(self) return #self.allocs end } }
function transaction:GetRecipeID() return self.recipeID end
function transaction:IsRecraft() return self.isRecraft or false end
function transaction:GetAllocations(index)
    assert(index == 3)
    return self.allocations
end
function form:GetTransaction() return self.transaction end
function form:GetRecipeInfo() return self.info end
function form:GetCurrentRecipeLevel() return self.level end
function form:Init(info)
    self.info, self.level = info, info and info.level
    if ui and info and not issecretvalue(info.recipeID) and book[info.recipeID] then
        transaction = CreateProfessionsRecipeTransaction(book[info.recipeID])
        transaction:SetRecraft(false)
    else
        transaction.recipeID = info and info.recipeID
    end
    self.transaction = transaction
end
ProfessionsRecipeSchematicFormMixin = { Event = { AllocationsModified = "AllocationsModified" } }
function form:RegisterCallback(event, fn, owner)
    assert(event == "AllocationsModified" and not self.callback)
    self.callback, self.owner = fn, owner
end
function form:UnregisterCallback(event, owner)
    assert(event == "AllocationsModified" and owner == self.owner)
    self.callback, self.owner = nil, nil
end

if ui then
    function CreateFromMixins(source)
        local obj = {}
        for k, v in pairs(source or {}) do obj[k] = v end
        return obj
    end
    function CreateAndInitFromMixin(source, ...)
        local obj = CreateFromMixins(source)
        obj:Init(...)
        return obj
    end
    EventRegistry = { TriggerEvent = noop }
    EnumUtil = { MakeEnum = function(...)
        local result = {}
        for i, name in ipairs({ ... }) do result[name] = i end
        return result
    end }
    function Clamp(v, low, high) return math.max(low, math.min(v, high)) end
    function GetEditBoxMetatable() return { __index = mock.methods } end
    dofile(ui .. "/Blizzard_FrameXMLUtil/ProfessionsUtil.lua")
    dofile(ui .. "/Blizzard_ProfessionsTemplates/Blizzard_ProfessionsTransaction.lua")
    dofile(ui .. "/Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua")
    dofile(ui .. "/Blizzard_Professions/Blizzard_ProfessionsCrafting.lua")
    for k, v in pairs(NumericInputSpinnerMixin) do box[k] = v end
    box.IncrementButton, box.DecrementButton = CreateFrame("Button"), CreateFrame("Button")
    box.SetNumber, box.ClearHighlightText, box.HighlightText = box.SetText, noop, noop
    function box:GetNumber() return tonumber(self:GetText()) end
    box.clampIfInputExceedsRange = true
    box:SetScript("OnTextChanged", box.OnTextChanged)
    page.SelectRecipe = ProfessionsCraftingPageMixin.SelectRecipe
    page.SetupMultipleInputBox = ProfessionsCraftingPageMixin.SetupMultipleInputBox
else
    ProfessionsUtil = { GetRecipeSchematic = C_TradeSkillUI.GetRecipeSchematic,
        IsReagentSlotRequired = function(s) return s.required end }
    function box:SetValue(value) self.currentValue = value; self:SetText(value) end
    function box:GetValue() return self.currentValue end
    function page:SelectRecipe(info) form:Init(info.highest or info) end
    function page:SetupMultipleInputBox(value, max) box:SetEnabled(max > 0); box:SetValue(value) end
end

local button, view, views = nil, nil, 0
ns.ShoppingTracker = {
    SetEnabled = noop, Refresh = noop,
    Toggle = function() assert(not combat); views = views + 1 end,
}
function CreateFrame(kind, name, parent, template)
    assert(not combat and not view and kind == "Button" and parent == form and template == "SharedButtonSmallTemplate")
    local control = mock.create(kind, name, parent, template)
    if button then view = control else button = control end
    function control:SetPoint(point, relative, to, x, y)
        assert(not combat and point == "BOTTOMLEFT" and relative == form and to == "BOTTOMLEFT",
            "both buttons must stay inside the schematic when the backpack is open")
        -- Camelot anchors its 26-unit tracking checkbox 11 units above the form's bottom.
        assert(self.height == 28 and y + self.height / 2 == 11 + 26 / 2)
        self.right = x + self.width
        assert(x >= 10 and self.right <= 220 and (self == button or x > button.right))
    end
    function control:SetShown(shown) assert(not combat); mock.methods.SetShown(self, shown) end
    return control
end
local function run(script) button:GetScript(script)(button) end
local function blocked(reason)
    local before = calls
    run("OnEnter")
    assert(not button:IsEnabled() and GameTooltip.lines[1][1] == (reason or L.CRAFT_PLAN_UNAVAILABLE))
    run("OnClick")
    assert(calls == before)
end
local function click()
    assert(button:IsVisible() and button:IsEnabled(), "button unavailable for recipe " .. form.info.recipeID)
    local before = calls
    run("OnClick")
    assert(calls == before + 1)
    return latest
end

-- The addon's load notification can precede the crafting page and its controls.
-- No second ADDON_LOADED or settings change should be needed to build the button.
auction.SetShoppingList(false)
mock.fire("ADDON_LOADED", "Blizzard_ProfessionsTemplates")
mock.fire("TRADE_SKILL_SHOW")
assert(not button and not next(loader.events))
auction.SetShoppingList(true)
mock.fire("ADDON_LOADED", "Blizzard_Professions")
ProfessionsFrame = { CraftingPage = page }
page.CreateMultipleInputBox = nil
mock.fire("TRADE_SKILL_SHOW")
assert(not button)
page.CreateMultipleInputBox = box
combat = true
mock.fire("TRADE_SKILL_LIST_UPDATE")
assert(not button)
combat = false
mock.fire("PLAYER_REGEN_ENABLED")
assert(button and button:GetText() == L.CRAFT_PLAN_ADD and button:IsVisible() and form.callback,
    "the first profession visit must recover if the controls were not ready during ADDON_LOADED")
assert(view:IsVisible() and view:IsEnabled() and view:GetText() == (locale == "enUS" and "View List" or "查看清单"))
view:GetScript("OnClick")(view)
assert(views == 1 and calls == 0, "viewing the list must not require or add a recipe")
assert(not next(loader.events) and not next(clock.pending))
mock.fire("TRADE_SKILL_SHOW")
mock.fire("TRADE_SKILL_DATA_SOURCE_CHANGED")
mock.fire("TRADE_SKILL_LIST_UPDATE")
-- Run the spinner's zero-material path before it has received a nonzero minimum.
blocked()
page:SetupMultipleInputBox(0, 0)
page:SelectRecipe({ recipeID = 9, highest = { recipeID = 2963, learned = true } }, true)
assert(GameTooltip.lines[1][1] == L.CRAFT_PLAN_HINT:format("Bolt", 1))
local plan = click()
assert(plan.recipeID == 2963 and not plan.level and plan.crafts == 1 and plan.id == 2996)
assert(list.GetReserved(2589) == 2 and message == "LitePlus: " .. L.CRAFT_PLAN_ADDED:format("Bolt", 1))
run("OnLeave")
assert(not GameTooltip:IsShown())

page:SetupMultipleInputBox(1, 20)
page:SelectRecipe({ recipeID = 101, learned = true, level = 2 }, true)
box:SetValue(4)
assert(levelRead == 2)
plan = click()
assert(plan.level == 2 and plan.name == "Robe" and plan.low == 1 and plan.high == 1 and plan.crafts == 4)
assert(#plan.materials == 2 and plan.materials[1].quantity == 3 and plan.materials[1].name == "Bolt")
assert(plan.materials[2].id == 10 and not plan.materials[2].name and not plan.materials[1].price)
assert(not plan.total and not plan.info and not plan.source and not plan.transaction)
assert(list.GetReserved(2996) == 12 and list.GetReserved(10) == 4 and list.GetReserved(2589) == 2)
cloth.variableQuantities[1].quantity = 2
assert(plan.materials[1].quantity == 3, "plans must own their data")
box:SetValue(6)
click()
assert(#list.GetState().plans == 2 and list.GetReserved(10) == 6 and list.GetReserved(2996) == 12)
form:Init({ recipeID = 101, learned = true, level = 1 })
click()
assert(levelRead == 1 and #list.GetState().plans == 3 and list.GetReserved(10) == 12)

-- Read the spinner again at click time, never multiply by the output batch.
form:Init({ recipeID = 102, learned = true })
box.currentValue = 5
plan = click()
assert(plan.crafts == 5 and plan.low == 4 and plan.high == 4 and list.GetReserved(13) == 10)
form:Init({ recipeID = 102, learned = true, canCreateMultiple = false })
assert(click().crafts == 1)
form:Init({ recipeID = 102, learned = true })
for _, count in ipairs({ 0, -1, 1.5, secret }) do
    box.currentValue = count
    blocked(L.CRAFT_PLAN_COUNT)
end
box:SetValue(2)
guid = secret
click()
assert(message == "LitePlus: " .. L.CRAFT_PLAN_FAILED)
guid = "Player-1"
assert(list.GetReserved(13) == 2)

-- The same count represents batches in both modes. Updating an existing Buy
-- plan reserves the full output instead of reverting to ingredients.
assert(list.UpdatePlan(list.GetState().byKey["102:0"], 1, true))
box:SetValue(15)
run("OnEnter")
local hint = GameTooltip.lines[1][1]
assert(hint == L.CRAFT_PLAN_HINT:format("Powder", 15))
assert(hint:find(locale == "enUS" and "Craft or Buy" or "自制或买入", 1, true))
click()
assert(message == "LitePlus: " .. L.CRAFT_PLAN_ADDED:format("Powder", 15))
assert(not message:find(locale == "enUS" and "Craft" or "制作", 1, true))
assert(list.GetReserved(12) == 60 and list.GetReserved(13) == 0 and list.GetState().byKey["102:0"].buy)
box:SetValue(2)

-- The item can be known while its localized name is missing. A late event
-- for a different selection must not update the current button.
form:Init({ recipeID = 104, learned = true })
blocked(L.CRAFT_PLAN_LOADING)
assert(loads[13] == 1)
mock.fire("ITEM_DATA_LOAD_RESULT", 13, false)
mock.fire("ITEM_DATA_LOAD_RESULT", 13, true)
blocked(L.CRAFT_PLAN_LOADING)
assert(loads[13] == 1)
names[13] = "Ore"
mock.fire("ITEM_DATA_LOAD_RESULT", 13, true)
assert(button:IsEnabled() and not button:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
names[13] = nil
form:Init({ recipeID = 104, learned = true })
form:Init({ recipeID = 103, learned = true })
local before = reads
local oldNames = nameReads
mock.fire("ITEM_DATA_LOAD_RESULT", 13, true)
clock.advance(5)
assert(reads == before and nameReads == oldNames and not button:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
blocked(L.CRAFT_PLAN_VARIABLE)
immediate = true
form:Init({ recipeID = 104, learned = true })
assert(button:IsEnabled() and loads[13] == 3 and not button:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
immediate = false
RETRIEVING_ITEM_INFO = "Loading"
names[13] = RETRIEVING_ITEM_INFO
blocked(L.CRAFT_PLAN_LOADING)
assert(button:IsEventRegistered("ITEM_DATA_LOAD_RESULT") and loads[13] == 3)
names[13] = "Ore"
mock.fire("ITEM_DATA_LOAD_RESULT", secret, true)
mock.fire("ITEM_DATA_LOAD_RESULT", 13, secret)
assert(not button:IsEnabled())
mock.fire("ITEM_DATA_LOAD_RESULT", 13, true)
assert(button:IsEnabled())

-- A single successful event can arrive while the localized name is missing.
-- The unchanged hover must recover without polling the entire recipe.
local function startWait()
    form:Init({ recipeID = 102, learned = true })
    names[13] = nil
    form:Init({ recipeID = 104, learned = true })
    run("OnEnter")
    assert(not button:IsEnabled() and button:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
    return loads[13]
end
local count = startWait()
mock.fire("ITEM_DATA_LOAD_RESULT", 13, true)
before = reads
clock.advance(2)
assert(not button:IsEnabled() and reads == before)
names[13] = "Ore"
clock.advance(2)
assert(button:IsEnabled() and not button:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
assert(GameTooltip.lines[1][1] == L.CRAFT_PLAN_HINT:format("Ore", 2))
assert(loads[13] == count and reads == before + 1)

-- Both an explicit failure and no event at all must release the listener.
for _, failed in ipairs({ true, false }) do
    count = startWait()
    if failed then mock.fire("ITEM_DATA_LOAD_RESULT", 13, false) end
    before, oldNames = reads, nameReads
    clock.advance(20)
    assert(not button:IsEnabled() and not button:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
    assert(GameTooltip.lines[1][1] == L.CRAFT_PLAN_NO_NAME and not next(clock.pending))
    assert(reads == before and nameReads == oldNames + 8)
    blocked(L.CRAFT_PLAN_NO_NAME)
    mock.fire("TRADE_SKILL_LIST_UPDATE")
    assert(loads[13] == count and not button:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
end

startWait()
auction.SetShoppingList(false)
before, oldNames = reads, nameReads
clock.advance(5)
assert(reads == before and nameReads == oldNames and not next(button.events))
auction.SetShoppingList(true)
assert(button:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
combat = true
mock.fire("PLAYER_REGEN_DISABLED")
oldNames = nameReads
clock.advance(5)
assert(nameReads == oldNames and not button:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
names[13], combat = "Ore", false
mock.fire("PLAYER_REGEN_ENABLED")
assert(button:IsEnabled())

-- Unsupported and unreadable choices are all-or-nothing.
form:Init({ recipeID = 101, learned = true, level = 2 })
local optional = transaction:GetAllocations(3)
optional.allocs[1] = { quantity = secret } -- The presence of an allocation suffices.
form.callback(button)
assert(not button:IsEnabled())
blocked(L.CRAFT_PLAN_MATERIALS)
local getSize = optional.GetSize
optional.GetSize = function() return secret end
blocked(L.CRAFT_PLAN_MATERIALS)
optional.GetSize, optional.allocs[1] = getSize, nil
form.callback(button)
assert(button:IsEnabled())
thread.reagents[2] = { itemID = 11 }
blocked(L.CRAFT_PLAN_MATERIALS)
thread.reagents[2] = nil
thread.quantityRequired = secret
blocked(L.CRAFT_PLAN_MATERIALS)
thread.quantityRequired = 1
for _, kind in ipairs({ 2, 3, 4, secret }) do book[101].recipeType = kind; blocked() end
book[101].recipeType = 1
form.level = 3
blocked()
form.level = secret
blocked()
form.level = 2
transaction.isRecraft = true
blocked()
transaction.isRecraft = false
transaction.recipeID = 102
blocked()
transaction.recipeID = 101
learned = false
mock.fire("SKILL_LINES_CHANGED")
blocked()
learned = true
mock.fire("NEW_RECIPE_LEARNED", 101)
assert(button:IsEnabled())
changing = true
mock.fire("TRADE_SKILL_DATA_SOURCE_CHANGING")
blocked()
changing, own = false, false
mock.fire("TRADE_SKILL_DATA_SOURCE_CHANGED")
blocked()
own, ready = true, false
blocked()
ready = true
mock.fire("TRADE_SKILL_LIST_UPDATE")
assert(button:IsEnabled())
form:Init({ recipeID = secret, learned = true })
blocked()
form:Init({ recipeID = 101, learned = false })
blocked()
form:Init({ recipeID = 101, learned = true, level = 2 })
form.forbidden = true
blocked()
form.forbidden = false
form.transaction = secret
blocked()
form.transaction = {}
blocked()
form.transaction = transaction
button.IsVisible = function() return secret end
blocked()
button.IsVisible = nil

-- A hidden form stops observing loads. Combat settings must stop work now
-- even though the button's visibility can change only after combat.
names[13] = nil
form:Init({ recipeID = 104, learned = true })
assert(button:IsEventRegistered("ITEM_DATA_LOAD_RESULT"))
form:Hide()
run("OnHide")
assert(not next(button.events) and not form.callback and not GameTooltip:IsShown())
oldNames = nameReads
clock.advance(5)
assert(nameReads == oldNames)
before = reads
form:Init({ recipeID = 2963, learned = true })
mock.fire("TRADE_SKILL_LIST_UPDATE")
assert(reads == before)
form:Show()
run("OnShow")
combat = true
mock.fire("PLAYER_REGEN_DISABLED")
blocked(L.CRAFT_PLAN_COMBAT)
assert(not view:IsEnabled())
auction.SetShoppingList(false)
assert(not next(button.events) and not form.callback and not button:IsEnabled() and not GameTooltip:IsShown())
auction.SetShoppingList(true)
auction.SetShoppingList(false)
combat = false
mock.fire("PLAYER_REGEN_ENABLED")
assert(not button:IsShown() and not view:IsShown())
auction.SetShoppingList(true)
auction.SetShoppingList(true)
assert(button:IsVisible() and button:IsEnabled() and form.callback and view:IsVisible() and view:IsEnabled())
combat = true
mock.fire("PLAYER_REGEN_DISABLED")
auction.SetEnabled(false)
auction.SetEnabled(true)
combat = false
mock.fire("PLAYER_REGEN_ENABLED")
assert(button:IsEnabled() and form.callback)
auction.SetCraftingCosts(true)
auction.SetCraftingCosts(false)
assert(click().recipeID == 2963)
auction.SetEnabled(false)
assert(not button:IsShown() and not view:IsShown() and not next(button.events) and not form.callback)
view:GetScript("OnClick")(view)
assert(views == 1)
before = reads
form:Init({ recipeID = 103, learned = true })
box:SetValue(9)
run("OnClick")
assert(reads == before, "disabled hooks must not read recipes")
auction.SetEnabled(true)
blocked(L.CRAFT_PLAN_VARIABLE)
report("PASS: " .. locale .. " profession shopping plans, counts, levels, loads, restrictions and settings")
