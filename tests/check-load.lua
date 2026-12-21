-- Load the complete TOC and run the real initializers before player login.
local _, noop = dofile("tests/support/common.lua")
local loadAddon = dofile("tests/support/load.lua")

function GetLocale() return arg[1] or "zhCN" end
function CreateColor(...) return { ... } end
function InCombatLockdown() return false end
function IsLoggedIn() return false end
function UnitGUID() return "Player-1" end
function RegionalUniqueNamesEnabled() return false end
function GetRealmName() return "Test" end
function UnitFactionGroup() return "Alliance" end
function GetCurrentRegion() return 1 end
function time() return 5000 end
Enum.BankType = { Character = 0 }
TooltipDataProcessor = { AddLinePostCall = noop, AddLinePreCall = noop, AddTooltipPostCall = noop }

local toggles = {
    "ShowMinimapButton", "LevelingZones", "QuestPins", "QuestDots",
    "Proc_overlays", "Proc_buttons", "Proc_visualTimer", "Proc_textTimer",
    "BackpackPreview", "UnifiedBank", "MovableBags", "ItemTips", "AuctionPrices",
    "CraftingCosts", "NeutralCut", "ShowAuctionScanButton", "GearFinder", "ShoppingList", "BagValuation", "Inventory",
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
    assert(category.count == #toggles + 2, "unexpected number of settings")
    assert(actions[ns.L.PROC_PREVIEW] == ns.SpellAlerts.Preview)
    for _, key in ipairs({ "Proc_visualTimer", "Proc_textTimer" }) do
        local row = settings["LitePlus_" .. key].row
        assert(row.parent == settings.LitePlus_Proc_overlays.row and row.allowed() == (not saved), key)
    end
    for key, default in pairs({ scale = 100, opacity = 80 }) do
        local slider = assert(settings["LitePlus_Proc_" .. key])
        assert(slider.kind == Settings.VarType.Number and slider.default == default)
        assert(slider.get() == (saved and 65 or default) and slider.options.format(65) == "65%")
    end
    assert(not settings.LitePlus_VendorFinder and not ns.AuctionPrices.GetVendorFinder(), "Vendor Deals is suspended")
    for _, name in ipairs(toggles) do
        local key = "LitePlus_" .. name
        local setting = assert(settings[key], key)
        assert(setting.category == category and setting.kind == Settings.VarType.Boolean, key)
        assert(type(setting.label) == "string" and setting.label ~= "", key)
        assert(type(setting.get) == "function" and type(setting.set) == "function", key)
        local default = name ~= "NeutralCut" and name ~= "Proc_textTimer"
        assert(setting.default == default, key .. " default")
        local expected = default
        if saved then expected = not default end
        assert(setting.get() == expected, key .. " initial value")
    end
    assert(ns.ShoppingList.GetKeep(2589) == (saved and 3 or 0), "shopping target changed on load")

    local pending = deferred
    mock.fire("ADDON_LOADED", "LitePlus")
    assert(LitePlusDB == db and #categories == 1 and deferred == pending, "duplicate initialization")
end

replay(nil)

-- Exercise every toggle with its non-default value, including disabled features
-- whose existing records must survive initialization.
local market = "1:Test:Alliance:" .. GetLocale()
local saved = {
    minimapButton = { enabled = false, angle = 0 }, levelingZones = { enabled = false },
    questPins = false, questDots = false, showGearScore = false,
    spellAlerts = { overlays = false, buttons = false, visualTimer = false, textTimer = true, scale = 65, opacity = 65 },
    backpackPreview = { enabled = false }, bank = { enabled = false }, movableBags = { enabled = false },
    inventory = { enabled = false, characters = { Alt = { name = "Alt", money = 0 } } },
    shoppingList = { ["Player-1"] = { items = { [2589] = { keep = 3 } } } },
    auctionPrices = {
        enabled = false, craftingCosts = false, neutralCut = true, showScanButton = false, gearFinder = false,
        shoppingList = false, bagValuation = false, vendorFinder = true, nextScanAt = 5050,
        markets = { [market] = { prices = { ["2589"] = { price = 321, updated = 4500 } } } },
    },
}
replay(saved)
assert(saved.minimapButton.angle == 0, "zero minimap angle lost")
assert(saved.inventory.characters.Alt.money == 0, "zero balance lost")
assert(saved.auctionPrices.vendorFinder == true, "suspended preference lost")
assert(saved.auctionPrices.nextScanAt == 5050, "scan cooldown lost")
local quote = saved.auctionPrices.markets[market].prices["2589"]
assert(quote.price == 321 and quote.updated == 4500, "historical auction price changed")
print("LitePlus TOC, initialization and saved settings passed (" .. GetLocale() .. ")")
