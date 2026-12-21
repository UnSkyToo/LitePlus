local _, ns = ...
ns.SpellAlerts = {}

-- Aura IDs are distinct from the actions they empower. Spell names are
-- resolved locally to match other ranks. Texture IDs refer to client art.
-- See NOTICES.txt for the Spell Forever reference.
function ns.SpellAlerts.GetRules(class)
    if class == "MAGE" then
        local lance = { 1312002, 1240042, 400640, 30455 }
        local frozen = {
            auras = { 122, 865, 6131, 10230, 12494, 33395, 3355, 14308, 14309, 44572, 428739, 55080 },
            target = true, spells = lance, art = 450930, position = "top",
        }
        return {
            { auras = { 400670, 400669 }, spells = lance, art = 449489, split = true, targetGlow = frozen },
            frozen,
            { auras = { 400589 }, spells = { 5143 }, art = 449486, offset = 56 }, -- Missile Barrage
            { auras = { 400625 }, spells = { 11366 }, stacks = 3, art = 449490, offset = 28 }, -- Heating Up
            { auras = { 12536 }, art = 450921, offset = 108 }, -- Clearcasting
            { auras = { 1300140 }, art = 450923, position = "bottom" }, -- Wit's End
        }
    elseif class == "WARLOCK" then
        return {
            { auras = { 17941 }, spells = { 686 }, art = 449492 }, -- Shadow Trance
            { auras = { 440873 }, spells = { 6353 }, art = 457658, position = "top" }, -- Decimation
        }
    elseif class == "SHAMAN" then
        return {
            { auras = { 408505 }, spells = { 403 }, stacks = 5, art = 450927, position = "top" },
            { auras = { 16246 }, art = 450921 }, -- Elemental Focus
            { auras = { 27775, 17364 }, target = true, mine = true, art = 450923, position = "bottom" },
        }
    elseif class == "DRUID" then
        return {
            { auras = { 408255, 441260 }, spells = { 2912 }, art = 450918, showStacks = true }, -- Eclipse
            { auras = { 16870 }, art = 450929, offset = 64 }, -- Omen of Clarity
            { auras = { 16886 }, art = 469752, position = "top" }, -- Nature's Grace
        }
    elseif class == "PRIEST" then
        return {
            { auras = { 1284536 }, spells = { 15237 }, art = 459314, position = "top" }, -- Searing Light
            { auras = { 27828 }, art = 450921 }, -- Focused Casting
            { auras = { 15269 }, target = true, art = 461878, position = "bottom" }, -- Blackout
        }
    elseif class == "PALADIN" then
        return {
            { auras = { 53672, 437063 }, spells = { 635 }, art = 459313 }, -- Infusion of Light
            { auras = { 1311703, 1311701, 1311704, 1311705, 1328198, 1328206 },
                art = 511469, position = "top", showStacks = true }, -- Unsealed Wrath
            { reactive = 24275, enemy = true, art = 627610, position = "bottom" }, -- Hammer of Wrath
        }
    elseif class == "HUNTER" then
        return {
            { auras = { 415407 }, spells = { 19434, 3044, 2643 }, art = 962497 }, -- Rapid Killing
            { reactive = 1495, art = 450923, position = "top" }, -- Mongoose Bite
            { reactive = 19306, art = 450926, position = "bottom" }, -- Counterattack
        }
    elseif class == "ROGUE" then
        return {
            { auras = { 1329326 }, spells = { 8676, 703 }, art = 450932 }, -- Ghostly Strike
            { auras = { 14143, 14149 }, art = 962497, offset = 58 }, -- Remorseless Attacks
            { reactive = 14251, art = 450931, position = "top" }, -- Riposte
            { reactive = 1329283, art = 450923, position = "bottom" }, -- Shank
        }
    elseif class == "WARRIOR" then
        return {
            { reactive = 7384, art = 449487, position = "top" }, -- Overpower
            { reactive = 6572, art = 449494 }, -- Revenge
            { reactive = 5308, enemy = true, art = 450923, position = "bottom" }, -- Execute
            { reactive = 402927, art = 469752, position = "top", offset = 56 }, -- Victory Rush
        }
    end
    return {}
end
