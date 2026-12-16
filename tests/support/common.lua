-- Each replay runs in its own Lua process and supplies its own player and item data.
local secret = {}
local function noop() end
function issecretvalue(value) return value == secret end
function canaccesstable() return true end
function canaccessallvalues(...)
    for i = 1, select("#", ...) do
        if select(i, ...) == secret then return false end
    end
    return true
end
function wipe(t) for key in pairs(t) do t[key] = nil end end
function RegionalUniqueNamesEnabled() return true end
function UnitClass() return "Warrior", "WARRIOR" end

function hooksecurefunc(owner, name, hook)
    if type(owner) == "string" then owner, name, hook = _G, owner, name end
    local original = assert(owner[name], name)
    owner[name] = function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end
end

Enum = {
    BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, Keyring = -1,
        Characterbanktab = -2, CharacterBankTab_1 = 6, CharacterBankTab_9 = 14 },
    ItemClass = { Container = 1, Weapon = 2, Armor = 4, Quiver = 11 },
    ItemContainerSubclass = { Bag = 0, Herb = 2 },
    ItemWeaponSubclass = { Wand = 19 },
    TooltipDataType = { Item = 0 },
    TooltipDataLineType = { None = 0, SellPrice = 11, EquipSlot = 21, ItemName = 22, ItemLevel = 31, UsageRequirement = 43 },
}
MoneyFormatterPresets = { CompactWithZero = {} }
MoneyFormatterUtil = { FormatMoney = tostring }
ITEM_QUALITY_COLORS, WHITE_FONT_COLOR = {}, { r = 1, g = 1, b = 1 }

return secret, noop
