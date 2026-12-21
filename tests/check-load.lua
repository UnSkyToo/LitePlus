-- Load the complete TOC and run the real initializers before player login.
local _, noop = dofile("tests/support/common.lua")
local loadAddon = dofile("tests/support/load.lua")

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

local function replay(saved)
    -- Each load gets fresh event listeners, settings and auction hooks.
    local mock = dofile("tests/support/frames.lua")
    local settings, actions, categories = dofile("tests/support/settings.lua")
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

    local pending = deferred
    mock.fire("ADDON_LOADED", "LitePlus")
    assert(LitePlusDB == db and #categories == 1 and deferred == pending, "duplicate initialization")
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
