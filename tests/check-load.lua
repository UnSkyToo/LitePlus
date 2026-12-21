-- Load the complete TOC before player login. Pass Forever's Interface/AddOns
-- directory after the locale to also construct the settings rows.
local _, noop = dofile("tests/support/common.lua")
local loadAddon = dofile("tests/support/load.lua")
local settingsLoaded, templates
for line in io.lines("LitePlus.toc") do
    if line:match("^Settings%.lua%s*$") then settingsLoaded = true end
    if line:match("^Settings%.xml%s*$") then
        assert(settingsLoaded and not templates, "load Settings.xml once after Settings.lua")
        templates = dofile("tests/support/settings-templates.lua")()
    end
end
assert(templates, "missing Settings.xml in LitePlus.toc")

function GetLocale() return arg[1] or "zhCN" end
function CreateColor(...) return { ... } end
local combat = false
function InCombatLockdown() return combat end
function IsLoggedIn() return false end
function UnitGUID() return "Player-1" end
function RegionalUniqueNamesEnabled() return false end
function GetRealmName() return "Test" end
function UnitFactionGroup() return "Alliance" end
function GetCurrentRegion() return 1 end
function time() return 5000 end
Enum.BankType = { Character = 0 }
TooltipDataProcessor = { AddLinePostCall = noop, AddLinePreCall = noop, AddTooltipPostCall = noop }

local pages = {
    { "SHOPPING_AND_CRAFTING", "ShoppingList", "CraftingCosts" },
    { "AUCTIONS_AND_VALUE", "AuctionPrices", "ShowAuctionScanButton", "BagValuation", "NeutralCut" },
    { "GEAR_AND_SCORES", "ItemTips", "GearFinder" },
    { "BAGS_AND_BANK", "BackpackPreview", "UnifiedBank" },
    { "CHARACTER_INVENTORY", "Inventory" },
    { "MAPS_AND_LEVELING", "LevelingZones", "QuestPins", "QuestDots" },
    { "COMBAT_ALERTS", "Proc_overlays", "Proc_buttons", "Proc_visualTimer", "Proc_textTimer" },
}

local function loadProfile(mock, categories, saved)
    StaticPopupDialogs, SlashCmdList, C_AuctionHouse = {}, {}, { ReplicateItems = noop }
    local deferred = 0
    local function defer() deferred = deferred + 1 end
    EventUtil = { ContinueOnPlayerLogin = defer, ContinueOnAddOnLoaded = defer }
    LitePlusDB = nil

    -- A premature local alias would keep nil even after the dependency loads.
    local ns = setmetatable({}, { __index = function(_, key)
        error("Read before initialization: ns." .. key, 2)
    end })
    loadAddon(ns)
    setmetatable(ns, nil)
    assert(ns.addonName == "LitePlus" and ns.L and ns.RegisterSettings)
    assert(not ns.AuctionVendor and not ns.VendorFinder)
    mock.fire("ADDON_LOADED", "Blizzard_AuctionHouseUI")
    assert(LitePlusDB == nil and #categories == 0, "another addon's load must not initialize LitePlus")

    LitePlusDB = saved
    mock.fire("ADDON_LOADED", "LitePlus")
    local db, category = LitePlusDB, categories[1]
    assert(type(db) == "table" and (not saved or db == saved), "preserve the existing database")
    assert(#categories == 1 and category.name == "LitePlus", "expected one LitePlus settings category")
    local pending = deferred
    mock.fire("ADDON_LOADED", "LitePlus")
    assert(LitePlusDB == db and #categories == 1 and deferred == pending, "duplicate initialization")
    return ns
end

-- Catch the original first-open failure even without a local Blizzard checkout.
local function checkBackpackTemplate(row)
    local template = assert(templates[row:GetTemplate()])
    assert(template.inherits == row.template, "backpack action must inherit the native button")
    local control = CreateFrame("Frame")
    function control:OnLoad()
        assert(not self.Button, "duplicate button initialization")
        self.Button = CreateFrame("Button", nil, self)
    end
    template.onLoad(control)
    assert(control.Button and control.Button.motionWhileDisabled, "missing disabled backpack tooltip")
end

local function replay(saved)
    -- Each load gets fresh event listeners, settings and auction hooks.
    local mock = dofile("tests/support/frames.lua")
    local settings, actions, categories = dofile("tests/support/settings.lua")
    local ns = loadProfile(mock, categories, saved)
    local category = categories[1]
    assert(category.count == 1 and #category.children == #pages)
    local toggles = { ShowMinimapButton = category }
    for i, keys in ipairs(pages) do
        local page = category.children[i]
        assert(page.parent == category and page.name == ns.L[keys[1]] and #page.children == 0, keys[1])
        assert(page.count == #keys - 1 + (keys[1] == "COMBAT_ALERTS" and 2 or 0), keys[1])
        for j = 2, #keys do toggles[keys[j]] = page end
    end
    local opened
    Settings.OpenToCategory = function(id) opened = id end
    ns.OpenSettings()
    assert(opened == category:GetID())
    assert(actions[ns.L.PROC_PREVIEW] == ns.SpellAlerts.Preview)
    for _, key in ipairs({ "Proc_visualTimer", "Proc_textTimer" }) do
        local row = settings["LitePlus_" .. key].row
        assert(row.parent == settings.LitePlus_Proc_overlays.row and row.allowed() == (not saved), key)
    end
    for key, default in pairs({ scale = 100, opacity = 80 }) do
        local slider = assert(settings["LitePlus_Proc_" .. key])
        assert(slider.category == toggles.Proc_overlays and slider.row.parent == settings.LitePlus_Proc_overlays.row)
        assert(slider.kind == Settings.VarType.Number and slider.default == default)
        assert(slider.get() == (saved and 65 or default) and slider.options.format(65) == "65%")
    end
    assert(not settings.LitePlus_VendorFinder, "a legacy opt-in must not register Vendor Deals")
    assert(not ns.MovableBags and not settings.LitePlus_MovableBags)
    for name, page in pairs(toggles) do
        local key = "LitePlus_" .. name
        local setting = assert(settings[key], key)
        assert(setting.category == page and setting.kind == Settings.VarType.Boolean and setting.row, key)
        assert(type(setting.label) == "string" and setting.label ~= "", key)
        assert(type(setting.get) == "function" and type(setting.set) == "function", key)
        local default = name ~= "NeutralCut" and name ~= "Proc_textTimer"
        assert(setting.default == default, key .. " default")
        local expected = default
        if saved then expected = not default end
        assert(setting.get() == expected, key .. " initial value")
    end
    local commands = { "/lpshop", "/lpgear", "/lpbags" }
    local shortcuts = { "ShoppingList", "GearFinder", "BackpackPreview", "LevelingZones" }
    local index = 0
    for _, row in ipairs(category.rows) do
        if row.click then
            index = index + 1
            local setting = settings["LitePlus_" .. shortcuts[index]]
            local target = setting.category:FindAction(row.caption)
            assert(not next(row.tags))
            if index <= 2 then
                assert(target.parent == setting.row and target.variables.LitePlus_AuctionPrices)
                assert(target.template == "SettingButtonControlTemplate" and target.allowed() == (not saved))
            elseif shortcuts[index] == "BackpackPreview" then
                assert(target.parent == setting.row and setting.row.template == "SettingsCheckboxControlTemplate")
                assert(not setting.row.allowed, "combat must not disable the backpack setting")
                checkBackpackTemplate(row)
                checkBackpackTemplate(target)
                combat = true
                for _, button in ipairs({ row, target }) do
                    assert(button.events.PLAYER_REGEN_DISABLED and button.events.PLAYER_REGEN_ENABLED)
                    assert(not button.allowed() and button.tooltip() == ns.L.BACKPACK_SETTINGS_COMBAT)
                    assert(button.tooltip():find("/lpbags", 1, true))
                end
                combat = false
                assert(target.allowed() == (not saved) and target.tooltip() == row.tooltip())
            else
                assert(target == setting.row and target.requiresSet)
            end
            assert((not not row.allowed()) == (not saved) and type(row.tooltip()) == "string")
            local command = commands[index]
            if command then assert(row.name:find(command, 1, true) and target.tags[command]) end
        end
    end
    assert(index == #shortcuts)
    for _, name in ipairs({ "ShoppingList", "CraftingCosts", "GearFinder", "ShowAuctionScanButton", "BagValuation", "NeutralCut" }) do
        local row = settings["LitePlus_" .. name].row
        assert(row.parent == settings.LitePlus_AuctionPrices.row and row.allowed() == (not saved), name)
    end
    assert(not settings.LitePlus_ItemTips.row.parent, "equipment scores must stay independent")
    -- Forever pools controls by template. Combined controls don't reset the checkbox on reuse.
    local pooled = {}
    for _, key in ipairs({ "ShoppingList", "GearFinder", "LevelingZones", "BackpackPreview", "Proc_overlays" }) do
        local row = settings["LitePlus_" .. key].row
        local control = pooled[row.template] or { Checkbox = CreateFrame("CheckButton") }
        pooled[row.template] = control
        control.IsEnabled = row.allowed or function() return true end
        if row.template == "SettingsCheckboxControlTemplate" then control.Checkbox:SetEnabled(control:IsEnabled()) end
        if row.evaluate then row.evaluate(control) end
        assert((control.Checkbox.enabled ~= false) == control:IsEnabled(), "stale checkbox state for " .. key)
    end
    local notes = {}
    for index = 1, 2 do
        for _, row in ipairs(category.children[index].rows) do
            if row.template == "LitePlusSettingsNoteTemplate" then notes[row.name] = true end
            assert(not row.click or row.caption == ns.L.CRAFT_PLAN_VIEW, "auction-only action in Settings")
        end
    end
    assert(notes[ns.L.SHOP_MANAGE_HINT] and notes[ns.L.AUCTION_HELPER_GUIDE] and notes[ns.L.VALUATION_GUIDE])
    assert(settings.LitePlus_ShoppingList.row.tags[GetLocale() == "zhCN" and "买材料" or "materials"])
    assert(settings.LitePlus_Inventory.row.tags[ns.L.ITEM_TOOLTIPS])
    assert(settings.LitePlus_Proc_overlays.row.tags["/lpproc test"])
    assert(ns.ShoppingList.GetKeep(2589) == (saved and 3 or 0), "shopping target changed on load")
end

replay(nil)
assert(LitePlusDB.movableBags == nil, "fresh profiles must not create native window settings")

-- Exercise every toggle with its non-default value, including disabled features
-- whose existing records must survive initialization.
local market = "1:Test:Alliance:" .. GetLocale()
local legacy = { enabled = true, positions = { bags = { x = 0, y = 0.5 }, bank = { x = 1, y = 0 } } }
local saved = {
    minimapButton = { enabled = false, angle = 0 }, levelingZones = { enabled = false },
    questPins = false, questDots = false, showGearScore = false,
    spellAlerts = { overlays = false, buttons = false, visualTimer = false, textTimer = true, scale = 65, opacity = 65 },
    backpackPreview = { enabled = false }, bank = { enabled = false }, movableBags = legacy,
    inventory = { enabled = false, characters = { Alt = { name = "Alt", money = 0 } } },
    shoppingList = { ["Player-1"] = { items = { [2589] = { keep = 3 } } } },
    auctionPrices = {
        enabled = false, craftingCosts = false, neutralCut = true, showScanButton = false, gearFinder = false,
        shoppingList = false, bagValuation = false, vendorFinder = true, nextScanAt = 5050,
        markets = { [market] = { prices = { ["2589"] = { price = 321, updated = 4500 } } } },
    },
}
replay(saved)
assert(saved.movableBags == legacy and legacy.enabled and legacy.positions.bags.x == 0 and legacy.positions.bags.y == 0.5
    and legacy.positions.bank.x == 1 and legacy.positions.bank.y == 0, "preserve legacy window positions")
assert(saved.minimapButton.angle == 0, "zero minimap angle lost")
assert(saved.inventory.characters.Alt.money == 0, "zero balance lost")
assert(saved.auctionPrices.vendorFinder == true, "legacy preference lost")
assert(saved.auctionPrices.nextScanAt == 5050, "scan cooldown lost")
local quote = saved.auctionPrices.markets[market].prices["2589"]
assert(quote.price == 321 and quote.updated == 4500, "historical auction price changed")
print("LitePlus TOC, initialization and saved settings passed (" .. GetLocale() .. ")")

if not arg[2] then return end
local loadClient = assert(loadfile("tests/support/forever-settings.lua"))
local charactersChanged = "LitePlus.InventoryCharactersChanged"
RAID_CLASS_COLORS = { MAGE = { r = 0.2, g = 0.3, b = 1 } }

local function checkCharacterList(frame, ns)
    local rows = ns.Inventory.GetCharacterRows()
    local box, bar = frame.Inset.ScrollBox, frame.Inset.ScrollBar
    assert(frame.callbackTables and frame.Title:GetText() == ns.L.CHARACTER_RECORDS)
    assert(frame:GetScript("OnSizeChanged") and frame:HasRegistrantsForEvent("OnSizeChanged"), "character list resize")
    assert(box.ScrollTarget.callbackTables and box.callbackTables and bar.callbackTables)
    assert(box.registeredScrollBar == bar and bar.registeredScrollBox == box)
    assert(frame.Inset.Empty:IsShown() == (#rows == 0) and frame.Inset.Empty:GetText() == ns.L.NO_CHARACTER_RECORDS)
    assert(frame:GetHeight() == frame:GetElementData():GetExtent(), "character list height")
    assert(#box:GetFrames() == #rows, "stale character rows")
    assert(box.wheel == (#rows > 6) and bar.wheel == box.wheel, "character list mouse wheel")
    for i, line in ipairs(box:GetFrames()) do
        local data, button = rows[i], line.DeleteButton
        assert(line:GetElementData().guid == data.guid)
        assert(line.Label:GetText() == (data.isPlayer and ns.L.CURRENT_CHARACTER:format(data.label) or data.label))
        assert(button:IsShown() == data.canDelete and button:GetScript("OnClick"))
        if data.canDelete then
            button:GetScript("OnEnter")(button)
            assert(GameTooltip:IsOwned(button) and GameTooltip:GetText() == ns.L.DELETE_CHARACTER_RECORD)
            button:GetScript("OnLeave")(button)
            assert(not GameTooltip:IsShown())
        end
    end
end

local function hover(widget, title, description)
    SettingsTooltip:SetText("")
    widget:GetScript("OnEnter")(widget)
    assert(SettingsTooltip:IsShown() and SettingsTooltip:IsOwned(widget) and SettingsTooltip:GetText() == title, title)
    if description then assert(SettingsTooltip.lines[#SettingsTooltip.lines][1] == description, title) end
    widget:GetScript("OnLeave")(widget)
    assert(not SettingsTooltip:IsShown(), title)
end

local function checkControl(frame, row, L)
    local setting, data, name = row:GetSetting(), row:GetData(), row:GetName()
    local enabled = row:EvaluateModifyPredicates()
    assert(frame.cbrHandles and not frame.cbrHandles:IsEmpty(), name .. " missing callbacks")
    assert(frame.data == data and frame.Text:GetText() == name, name)
    if setting then
        local value = setting:GetValue()
        assert(type(value) == setting:GetVariableType(), setting:GetVariable())
        if setting:GetVariableType() == "boolean" then
            local checkbox = assert(frame.Checkbox, name)
            assert(checkbox:GetChecked() == value and checkbox:IsEnabled() == enabled, name)
            assert(checkbox:GetScript("OnClick"), name)
            hover(checkbox, name, row:GetTooltip())
        else
            local slider = assert(frame.SliderWithSteppers, name)
            assert(slider.Slider:GetValue() == value and slider.Slider:GetValueStep() == 5, name)
            assert(slider.Slider:IsEnabled() == enabled and slider.RightText:IsShown(), name)
            assert(slider.RightText:GetText() == value .. "%", name)
            hover(slider.Slider, name)
        end
    end
    if data.buttonText then
        local button = assert(frame.Button, name)
        local click = assert(data.buttonClick or data.OnButtonClick, name)
        assert(button:GetText() == data.buttonText and button:GetScript("OnClick") == click, name)
        if data.clickRequiresSet and not setting:GetValue() then enabled = false end
        assert(button:IsEnabled() == enabled, name)
        if data.buttonClick then
            local backpack = data.buttonText == L.OPEN_BACKPACK_PREVIEW
            assert((not not button.motionWhileDisabled) == backpack, name)
            local hint = row:GetTooltip()
            hover(button, name, hint())
            combat = true
            EventRegistry:TriggerEvent("PLAYER_REGEN_DISABLED")
            assert(not button:IsEnabled(), name .. " still active in combat")
            if backpack then hover(button, name, L.BACKPACK_SETTINGS_COMBAT) end
            combat = false
            EventRegistry:TriggerEvent("PLAYER_REGEN_ENABLED")
            assert(button:IsEnabled() == enabled, name .. " stale after combat")
        end
    end
end

local function checkRelease(_, frame)
    if frame.cbrHandles then assert(frame.cbrHandles:IsEmpty(), frame.template) end
    if frame.Button then assert(not frame.Button:GetScript("OnClick"), frame.template) end
    if frame.Checkbox then assert(not frame.Checkbox:GetScript("OnClick"), frame.template) end
    if frame.SliderWithSteppers then assert(not frame.SliderWithSteppers.Slider:GetScript("OnValueChanged")) end
end

local function replayClient(profile, characterCount, searchFirst)
    local mock = dofile("tests/support/frames.lua")
    local categories = loadClient(arg[2], mock)
    local ns = loadProfile(mock, categories, profile)
    local L, home = ns.L, categories[1]
    local panel, list = SettingsPanel, SettingsPanel:GetSettingsList().ScrollBox
    local sections = { home }
    tAppendAll(sections, home:GetSubcategories())
    assert(#sections == 8 and #GetKeysArray(panel.settings) == 21)
    assert(#ns.Inventory.GetCharacterRows() == characterCount)
    local seen, reused = {}, {}
    list:RegisterCallback(ScrollBoxListMixin.Event.OnReleasedFrame, checkRelease)
    list:RegisterCallback(ScrollBoxListMixin.Event.OnAcquiredFrame, function(_, frame, row, new)
        if new == false then reused[frame.template] = true end
    end)

    local function checkRows()
        local characters
        for _, frame in ipairs(list:GetFrames()) do
            local row = frame:GetElementData()
            assert(row:ShouldShow() and frame.template == row:GetTemplate(), frame.template)
            seen[row] = true
            if frame.template == "LitePlusSettingsNoteTemplate" then
                assert(frame.Text:GetText() == row:GetName() and row:GetName() ~= "")
            elseif frame.template == "LitePlusCharacterListTemplate" then
                characters = frame
                checkCharacterList(frame, ns)
            elseif frame.template == "SettingsListSectionHeaderTemplate" then
                assert(frame.Title:GetText() == row:GetName() and row:GetName() ~= "")
            elseif frame.template == "SettingsListSearchCategoryTemplate" then
                assert(frame.Title:GetText() == row:GetData().category:GetQualifiedName())
            else
                checkControl(frame, row, L)
            end
        end
        assert(EventRegistry:HasRegistrantsForEvent(charactersChanged) == (characters ~= nil),
            "inventory callback must only be registered while the character list is displayed")
        return characters
    end

    local function display(category)
        panel.CategoryList.current = category
        panel:DisplayCategory(category)
        return checkRows()
    end
    local function search(text)
        panel.SearchBox:SetText(text)
        if text ~= "" then
            local words = { text:upper() }
            local match = list:ForEachFrame(function(_, row) return row:MatchesSearchTags(words) end)
            assert(match, "missing search result for " .. text)
        end
        checkRows()
    end

    -- Exercise both cold entry paths. Clearing the query returns to the selected page.
    panel.CategoryList.current = home
    if searchFirst then
        for _, query in ipairs({ "/lpgear", "/lpshop", "/lpbags", L.PROC_OPACITY, L.ZONE_SEARCH_TAGS[1], "/lpproc test" }) do
            search(query)
        end
        search("")
    end
    for _, category in ipairs(sections) do
        local characters = display(category)
        if characters then
            local getRows = ns.Inventory.GetCharacterRows
            local rows = getRows()
            for _, count in ipairs(characterCount == 10 and { 6, 3, 1, 0, 4, 7, 10 } or { characterCount }) do
                ns.Inventory.GetCharacterRows = function() return { unpack(rows, 1, count) } end
                EventRegistry:TriggerEvent(charactersChanged)
                checkCharacterList(characters, ns)
            end
            ns.Inventory.GetCharacterRows = getRows
        end
    end
    for _, query in ipairs({ "/lpshop", "/lpgear", "/lpbags", "/lpproc test", L.SHOP_SEARCH_TAGS[1],
        L.GEAR_SEARCH_TAGS[1], L.ZONE_SEARCH_TAGS[1], L.INVENTORY_SEARCH_TAGS[1], L.TRACK_INVENTORY,
        L.PROC_SCALE, L.PROC_OPACITY, L.SHOW_MINIMAP_BUTTON }) do
        search(query)
        search("")
    end
    for i = #sections, 1, -1 do display(sections[i]) end
    panel:DisplayLayout(CreateVerticalLayout())

    local shown = 0
    for _, category in ipairs(sections) do
        for _, row in panel:GetLayout(category):EnumerateInitializers() do
            assert((not not seen[row]) == row:ShouldShow(), row:GetName())
            if row:ShouldShow() then
                assert(reused[row:GetTemplate()], row:GetTemplate() .. " never reused")
                shown = shown + 1
            end
        end
    end
    local expected = profile == saved and 47 or 44
    assert(shown == expected, ("expected %d visible settings rows, got %d"):format(expected, shown))
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", charactersChanged }) do
        assert(not EventRegistry:HasRegistrantsForEvent(event), event .. " still registered")
    end
    -- The panel itself keeps a listener for each registered setting.
    for _, events in pairs(SettingsCallbackRegistry:GetCallbackTables()) do
        for key, callbacks in pairs(events) do
            for owner in pairs(callbacks) do assert(owner == SettingsInbound, key .. " still bound to a row") end
        end
    end
    print(("PASS: %s Forever Settings, %d characters, %d visible rows, search, reuse and release"):format(
        GetLocale(), characterCount, shown))
end

replayClient(nil, 0, false)
replayClient(saved, 1, true)
local characters = {}
for i = 1, 10 do
    characters["Player-" .. i] = { name = "Character " .. i, classFile = i % 2 == 0 and "MAGE" or nil }
end
replayClient({ inventory = { characters = characters } }, 10, true)
