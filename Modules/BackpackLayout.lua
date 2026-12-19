local _, ns = ...
local L, bags = ns.L, ns.CarriedBagIDs

local COLUMNS, BUTTON_SIZE, SPACING = 12, 37, 4
local STRIDE = BUTTON_SIZE + SPACING
local layout = { buttonSize = BUTTON_SIZE, gridWidth = COLUMNS * STRIDE - SPACING }
ns.BackpackLayout = layout

-- Container subclasses, with the dedicated reagent slot as the generic fallback.
local special = {
    [1] = { name = L.BACKPACK_SOUL },
    [2] = { name = L.BACKPACK_HERBALISM, atlas = "Mobile-Herbalism", size = 50 / 64 * 17 },
    [3] = { name = L.BACKPACK_ENCHANTING, atlas = "Mobile-Enchanting", size = 50 / 64 * 17 },
    [4] = { name = L.BACKPACK_ENGINEERING, atlas = "Mobile-Enginnering", size = 50 / 64 * 17 },
    [5] = { name = L.BACKPACK_GEMS, atlas = "Mobile-Jewelcrafting", size = 50 / 64 * 17 },
    [6] = { name = L.BACKPACK_MINING, atlas = "Mobile-Mining", size = 50 / 64 * 17 },
    [7] = { name = L.BACKPACK_LEATHERWORKING, atlas = "Mobile-Leatherworking", size = 50 / 64 * 17 },
    [8] = { name = L.BACKPACK_INSCRIPTION, atlas = "Mobile-Inscription", size = 50 / 64 * 17 },
    [9] = { name = L.BACKPACK_FISHING, atlas = "Mobile-Fishing", size = 50 / 64 * 17 },
    [10] = { name = L.BACKPACK_COOKING, atlas = "Mobile-Cooking", size = 50 / 64 * 17 },
    quiver = { name = L.BACKPACK_AMMUNITION, atlas = "Ammunition" },
    reagentBag = { name = L.BACKPACK_REAGENTS, atlas = "Professions_Tracking_Herb" },
    keyring = { name = L.BACKPACK_KEYRING, atlas = "greatVault-keyHole_line", color = { 0.85, 0.70, 0.17 } },
}

function layout.ClassifyBag(bag, id)
    if issecretvalue(id) or not id then return end
    local _, _, _, _, icon, class, subclass = C_Item.GetItemInfoInstant(id)
    if issecretvalue(class) or issecretvalue(subclass) or issecretvalue(icon) then return end
    -- A newly equipped bag can have slots before its type has loaded.
    if not class or not subclass then return nil, id end
    local kind = bag == Enum.BagIndex.ReagentBag and "reagentBag" or 0
    if class == Enum.ItemClass.Quiver then kind = "quiver"
    elseif class == Enum.ItemClass.Container and special[subclass] then kind = subclass end
    return kind, id, icon
end

local function bagKind(bag)
    if bag == Enum.BagIndex.Backpack then return 0 end
    if bag == Enum.BagIndex.Keyring then return "keyring" end
    local slot = C_Container.ContainerIDToInventoryID(bag)
    if issecretvalue(slot) or not slot then return end
    local kind, id, icon = layout.ClassifyBag(bag, GetInventoryItemID("player", slot))
    return kind, id, slot, icon
end

-- A replacement can have the same capacity. While closed, check equipped IDs
-- and only query sizes for the backpack, dynamic keyring and empty bag slots.
function layout.IsUnchanged(snapshot)
    for bag, info in pairs(snapshot) do
        if info.slot then
            local id = GetInventoryItemID("player", info.slot)
            if issecretvalue(id) or id ~= info.id then return false end
        else
            local count = ns.GetBagSize(bag)
            if issecretvalue(count) or count ~= info.count then return false end
        end
    end
    return true
end

function layout.Read(snapshot)
    local state = snapshot
    for _, bag in ipairs(bags) do
        local count = ns.GetBagSize(bag)
        if issecretvalue(count) or type(count) ~= "number" or (bag == Enum.BagIndex.Backpack and count == 0) then return end
        local kind, id, slot, icon = 0
        if count > 0 then kind, id, slot, icon = bagKind(bag) end
        if kind == nil then return nil, id end
        local old = snapshot[bag]
        if not old or old.count ~= count or old.kind ~= kind or old.icon ~= icon or old.id ~= id then
            -- Keep the last usable layout intact if a later bag is still loading.
            if state == snapshot then state = CopyTable(snapshot, true) end
            state[bag] = { count = count, kind = kind, icon = icon, slot = slot, id = id }
        end
    end
    return state
end

function layout.Arrange(state, collapsed, order)
    local groups, byKind = {}, {}
    for _, bag in ipairs(order or bags) do
        local count, kind = state[bag].count, state[bag].kind
        if count > 0 then
            local group = byKind[kind]
            if not group then
                group = { key = kind, bags = {}, icon = state[bag].icon, appearance = special[kind], count = 0 }
                byKind[kind], groups[#groups + 1] = group, group
            end
            group.bags[#group.bags + 1] = bag
            group.count = group.count + count
        end
    end

    local height, buttonX = 0, 0
    for _, group in ipairs(groups) do
        if group.key ~= 0 then
            group.buttonX = buttonX
            buttonX = buttonX + 37
        end
        if group.key == 0 or not collapsed[group.key] then
            if group.key ~= 0 then height = height + 14 end
            group.y = height
            group.height = math.ceil(group.count / COLUMNS) * STRIDE
            height = height + group.height
        end
    end
    return groups, byKind, height
end

function layout.SlotOffset(index)
    return (index % COLUMNS) * STRIDE, -math.floor(index / COLUMNS) * STRIDE
end
