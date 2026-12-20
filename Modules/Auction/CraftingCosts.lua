local _, ns = ...
local L = ns.L
local module = {}
ns.CraftingCosts = module

local events = CreateFrame("Frame")
local indexed, products = {}, {}
local watchedMaterials, nameLoads = {}, {}
local enabled, current, hooked

local function readable(value)
    return not issecretvalue(value) and type(value) == "table" and canaccesstable(value)
end

local function positive(value)
    return not issecretvalue(value) and type(value) == "number" and value > 0 and value % 1 == 0
end

local function localCrafting()
    local api = C_TradeSkillUI
    if not api or not Professions or not Professions.InLocalCraftingMode or not ProfessionsUtil then return false end
    local changing, ready = api.IsDataSourceChanging(), api.IsTradeSkillReady()
    if not canaccessallvalues(changing, ready) or changing or not ready then return false end
    local own = Professions.InLocalCraftingMode()
    return not issecretvalue(own) and own
end

local function outputID(recipeID)
    local output = C_TradeSkillUI.GetRecipeOutputItemData(recipeID)
    if not readable(output) or issecretvalue(output.itemID) then return end
    if positive(output.itemID) then return output.itemID end
    if not issecretvalue(output.hyperlink) and type(output.hyperlink) == "string" then
        return C_Item.GetItemInfoInstant(output.hyperlink)
    end
end

-- A search can hide the recipe that makes a visible reagent. Keep the mappings
-- seen this login, but confirm learned status when using a mapping.
local function indexRecipe(recipeID)
    if not positive(recipeID) or indexed[recipeID] ~= nil then return end
    local id = outputID(recipeID)
    if not positive(id) then
        -- Indexing needs only the output ID, without decorating every slot.
        local schema = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
        if not readable(schema) or not canaccessallvalues(schema.recipeType, schema.outputItemID) then return end
        if not positive(schema.outputItemID) then
            -- Repeated filter changes should not rescan every direct enchant.
            if schema.recipeType == Enum.TradeskillRecipeType.Enchant then indexed[recipeID] = false end
            return
        end
        id = schema.outputItemID
    end
    indexed[recipeID] = id
    products[id] = products[id] or {}
    table.insert(products[id], recipeID)
end

local function indexRecipes(learnedID)
    if not localCrafting() then return end
    if positive(learnedID) then return indexRecipe(learnedID) end
    local ids = C_TradeSkillUI.GetFilteredRecipeIDs()
    if not readable(ids) then return end
    for _, recipeID in ipairs(ids) do indexRecipe(recipeID) end
end

local function itemName(id)
    local name = C_Item.GetItemNameByID(id)
    if not issecretvalue(name) and type(name) == "string" and name ~= "" and name ~= RETRIEVING_ITEM_INFO then return name end
end

-- A successful item load can precede the localized name without another event.
-- A nil timer means the caller can use the name in its current render.
function module.WaitForName(id, active, finish)
    if itemName(id) then return end
    local remaining, timer = 8
    timer = C_Timer.NewTicker(0.5, function()
        remaining = remaining - 1
        local visible = active()
        local available = visible and itemName(id) ~= nil
        if not visible or available or remaining == 0 then
            timer:Cancel()
            finish(available)
        end
    end, remaining)
    return timer
end

local function recipeSource(info)
    if not readable(info) or issecretvalue(info.getterName) then return end
    if info.getterName == "GetRecipeResultItem" or info.getterName == "GetRecipeReagentItem" then
        return info.getterName
    end
end

local function tooltipShown()
    if not GameTooltip or GameTooltip:IsForbidden() then return false end
    local shown = GameTooltip:IsShown()
    return not issecretvalue(shown) and shown
end

local function refresh(expected)
    current = nil
    if not tooltipShown() then return end
    local info = GameTooltip:GetPrimaryTooltipInfo()
    if recipeSource(info) and (not expected or info == expected) then GameTooltip:RefreshDataNextUpdate() end
end

local function cancelUnusedLoads()
    for id, load in pairs(nameLoads) do
        if not watchedMaterials[id] then
            nameLoads[id] = nil
            if load.cancel then load.cancel() end
            if load.timer then load.timer:Cancel() end
        end
    end
end

local function clearLoads()
    current = nil
    wipe(watchedMaterials)
    cancelUnusedLoads()
end

-- A legacy quote can need the localized name even for a recipe that has not
-- won the comparison yet. Share one load per material across candidate recipes.
local function materialName(id)
    local name = itemName(id)
    if name or nameLoads[id] then return name end
    local exists = C_Item.DoesItemExistByID(id)
    if issecretvalue(exists) or not exists then return end
    local load = {}
    nameLoads[id] = load
    local function finish(available)
        if nameLoads[id] ~= load then return end
        nameLoads[id] = nil
        if available and current and watchedMaterials[id] then refresh(current.info) end
    end
    local function active()
        return nameLoads[id] == load and tooltipShown()
    end
    load.cancel = Item:CreateFromItemID(id):ContinueWithCancelOnItemLoad(function(_, success)
        if nameLoads[id] ~= load or load.timer then return end
        if issecretvalue(success) or not success then return finish(false) end
        load.timer = module.WaitForName(id, active, finish)
        if not load.timer then finish(true) end
    end)
    -- A cached item can finish synchronously, before the comparison is complete.
    if not nameLoads[id] then return itemName(id) end
end

local function fixedMaterial(slot)
    local choices, overrides = slot.reagents, slot.variableQuantities
    if not readable(choices) or #choices ~= 1 or not readable(overrides) then return end
    local reagent = choices[1]
    if not readable(reagent) or not positive(reagent.itemID) or issecretvalue(reagent.currencyID)
        or (reagent.currencyID and reagent.currencyID ~= 0) then return end
    -- GetQuantityRequired compares both IDs for each override before choosing
    -- between its quantity and the slot default.
    for _, override in ipairs(overrides) do
        if not readable(override) or not readable(override.reagent)
            or not canaccessallvalues(override.reagent.itemID, override.reagent.currencyID) then return end
    end
    local quantity = slot:GetQuantityRequired(reagent)
    if positive(quantity) then return reagent.itemID, quantity end
end

local function learnedRecipe(recipeID, level)
    local info = C_TradeSkillUI.GetRecipeInfo(recipeID, level)
    if not readable(info) or not canaccessallvalues(info.recipeID, info.learned)
        or info.recipeID ~= recipeID or info.learned ~= true then return end
    -- The native wrapper iterates and decorates slots before we can check
    -- their accessibility. Drop the estimate if it cannot finish that step.
    local ok, schema = pcall(ProfessionsUtil.GetRecipeSchematic, recipeID, false, level)
    if not ok or not readable(schema) or not positive(schema.recipeID) or schema.recipeID ~= recipeID then return end
    local low, high, slots = schema.quantityMin, schema.quantityMax, schema.reagentSlotSchematics
    if issecretvalue(schema.outputItemID) or not positive(low) or not positive(high) or high < low
        or not readable(slots) then return end
    return schema, info
end

local function directMaterials(slots, transaction)
    local materials = {}
    for _, slot in ipairs(slots) do
        if not readable(slot) or issecretvalue(slot.reagentType) or not slot.reagentType then return end
        local required = ProfessionsUtil.IsReagentSlotRequired(slot)
        if issecretvalue(required) or type(required) ~= "boolean" then return end
        if required then
            local materialID, quantity = fixedMaterial(slot)
            if not materialID then return end
            materials[#materials + 1] = { id = materialID, quantity = quantity }
        elseif transaction then
            -- Never silently drop an optional reagent the player selected.
            if not positive(slot.slotIndex) or not transaction.GetAllocations then return end
            local allocations = transaction:GetAllocations(slot.slotIndex)
            if not readable(allocations) or not allocations.GetSize then return end
            local count = allocations:GetSize()
            if issecretvalue(count) or count ~= 0 then return end
        end
    end
    if #materials > 0 then return materials end
end

-- A shopping plan uses the explicitly selected recipe. It never consults the
-- tooltip, the product index, or the prices of competing recipes.
function module.GetPlan(recipeID, level, crafts, transaction)
    if not positive(recipeID) or issecretvalue(level) or (level ~= nil and not positive(level))
        or not positive(crafts) or not readable(transaction) or not transaction.GetRecipeID
        or not transaction.IsRecraft or not localCrafting() then return end
    local selected, recraft = transaction:GetRecipeID(), transaction:IsRecraft()
    if not canaccessallvalues(selected, recraft) or selected ~= recipeID or recraft then return end
    local schema, info = learnedRecipe(recipeID, level)
    if not schema or not canaccessallvalues(schema.recipeType, schema.isRecraft, info.isRecraft,
        info.isDummyRecipe, info.supportsQualities, info.unlockedRecipeLevel)
        or schema.recipeType ~= Enum.TradeskillRecipeType.Item or schema.isRecraft or info.isRecraft
        or info.isDummyRecipe or info.supportsQualities then return end
    if info.unlockedRecipeLevel ~= nil and (not positive(info.unlockedRecipeLevel)
        or not level or level > info.unlockedRecipeLevel) then return end
    if schema.quantityMin ~= schema.quantityMax then return nil, L.CRAFT_PLAN_VARIABLE end
    local id = schema.outputItemID or outputID(recipeID)
    if not positive(id) then return end
    local materials = directMaterials(schema.reagentSlotSchematics, transaction)
    if not materials then return nil, L.CRAFT_PLAN_MATERIALS end
    local name = itemName(id)
    if not name then
        local exists = C_Item.DoesItemExistByID(id)
        if not issecretvalue(exists) and exists then return nil, L.CRAFT_PLAN_LOADING, id end
        return
    end
    for _, material in ipairs(materials) do material.name = itemName(material.id) end
    return { recipeID = recipeID, level = level, id = id, name = name, crafts = crafts,
        low = schema.quantityMin, high = schema.quantityMax, materials = materials }
end

local function readRecipe(recipeID, id, level)
    local schema = learnedRecipe(recipeID, level)
    if not schema then return end
    local output = schema.outputItemID
    if not positive(output) then output = indexed[recipeID] or outputID(recipeID) end
    if not positive(output) or output ~= id then return end
    local recipe = directMaterials(schema.reagentSlotSchematics)
    if not recipe then return end
    recipe.low, recipe.high, recipe.total = schema.quantityMin, schema.quantityMax, 0
    -- Start loads only after every required slot has a fixed item and quantity.
    for _, material in ipairs(recipe) do
        watchedMaterials[material.id] = true
        material.name = materialName(material.id)
        local quote = ns.AuctionPrices.GetPrice(material.id, material.name)
        material.price = quote and quote.price
        recipe.total = material.price and recipe.total and recipe.total + material.price * material.quantity
    end
    return recipe
end

local function reagentRecipe(id)
    local candidates = products[id]
    if not candidates then return end
    local best, cost
    for _, recipeID in ipairs(candidates) do
        local recipe = readRecipe(recipeID, id)
        if recipe then
            local unit = recipe.total and recipe.low == recipe.high and recipe.total / recipe.low
            if not best or (unit and (not cost or unit < cost)) then best, cost = recipe, unit end
        end
    end
    return best
end

-- Blizzard rebuilds the output tooltip every frame. Resolve its materials and
-- quotes once, independently of the recipe that consumes a hovered reagent.
function module.GetRecipe(tooltip, id)
    if not enabled or tooltip ~= GameTooltip or not positive(id) then return end
    local info = tooltip:GetProcessingTooltipInfo()
    local source = recipeSource(info)
    if not source or not readable(info.getterArgs) then
        if current or next(nameLoads) then clearLoads() end
        return
    end
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local visible = page and page:IsVisible()
    if issecretvalue(visible) or not visible or not localCrafting() then return clearLoads() end
    local args = info.getterArgs
    local recipeID, level = args[1], args[4]
    if not positive(recipeID) or issecretvalue(level) or (level ~= nil and not positive(level)) then return clearLoads() end
    if not hooked then
        -- Retry missing names on a new hover, never on each output frame.
        tooltip:HookScript("OnHide", function()
            if enabled and (current or next(nameLoads)) then clearLoads() end
        end)
        hooked = true
    end
    if current and current.source == source and current.recipeID == recipeID
        and current.level == level and current.id == id then
        current.info = info
        return current
    end
    current = nil
    wipe(watchedMaterials)
    if source == "GetRecipeResultItem" then
        current = readRecipe(recipeID, id, level)
    else
        current = reagentRecipe(id)
    end
    if next(nameLoads) then cancelUnusedLoads() end
    if current then
        current.id, current.recipeID, current.level = id, recipeID, level
        current.info, current.source = info, source
    end
    return current
end

function module.RefreshPrices(changed)
    if not current then return end
    for id in pairs(watchedMaterials) do
        if changed[tostring(id)] then return refresh() end
    end
end

local function addDifference(tooltip, title, amount, count)
    local difference = ns.AuctionPrices.NormalizeCopper(amount)
    local prefix, color = "", LIGHTGRAY_FONT_COLOR
    if difference > 0 then prefix, color = "+", GREEN_FONT_COLOR
    elseif difference < 0 then prefix, color = "-", RED_FONT_COLOR end
    if count > 1 then title = L.AUCTION_STACK:format(title, count) end
    local text = prefix .. ns.AuctionPrices.Money(math.abs(difference))
    tooltip:AddDoubleLine(title, text, 1, 0.82, 0, color:GetRGB())
end

-- Dividing a stack buyout can leave a fraction of a copper. Keep the
-- original quote for multiplication and round only the displayed amounts.
local copperIcon = "|TInterface\\MoneyFrame\\UI-CopperIcon:0|t"
local function materialMoney(amount)
    local shown = math.floor(amount * 100 + 0.5) / 100
    local approximate = math.abs(shown - amount) >= 1e-7
    if shown == 0 and amount > 0 then return "<0.01" .. copperIcon, true end
    if shown % 1 == 0 then return C_CurrencyInfo.GetCoinTextureString(shown), approximate end
    local whole = math.floor(shown / 100) * 100
    local prefix = whole > 0 and C_CurrencyInfo.GetCoinTextureString(whole) .. " " or ""
    local copper = ("%.2f"):format(shown - whole):gsub("0$", "")
    return prefix .. copper .. copperIcon, approximate
end

local function materialCost(price, quantity)
    if not price then return L.AUCTION_UNKNOWN end
    local unit, rounded = materialMoney(price)
    if quantity == 1 then return unit end
    local subtotal, subtotalRounded = materialMoney(price * quantity)
    local operator = (rounded or subtotalRounded) and "≈" or "="
    local calculation = L.CRAFT_MATERIAL_PRICE:format(unit, quantity, operator)
    return "|cffbfbfbf" .. calculation .. "|r " .. subtotal
end

function module.AddLines(tooltip, recipe, item)
    local money = ns.AuctionPrices.Money
    local cost, label = recipe.total, L.CRAFT_COST
    local fixed = recipe.low == recipe.high
    if not fixed then
        label = L.CRAFT_VARIABLE_COST:format(recipe.low, recipe.high)
    elseif item.count > 1 then
        label = L.AUCTION_STACK:format(label, item.count)
    elseif cost then
        cost = cost / recipe.low
    end
    tooltip:AddDoubleLine(label, money(cost), 1, 0.82, 0, 1, 1, 1)
    if item.shift then
        for _, material in ipairs(recipe) do
            local text = L.CRAFT_MATERIAL:format(material.name or "#" .. material.id, material.quantity)
            material.detail = material.detail or materialCost(material.price, material.quantity)
            tooltip:AddDoubleLine(text, material.detail, 0.75, 0.75, 0.75, 1, 1, 1)
        end
    end
    if not fixed or not cost or not item.auction then return end
    local gross = item.auction.price * item.count
    addDifference(tooltip, L.CRAFT_DIFFERENCE, gross - cost, item.count)
    local title = L.CRAFT_PROFIT:format(ns.AuctionPrices.GetCutPercent())
    addDifference(tooltip, title, ns.AuctionPrices.SaleProceeds(gross) - cost, item.count)
end

events:SetScript("OnEvent", function(_, event, recipeID)
    if event == "TRADE_SKILL_CLOSE" then return clearLoads() end
    if event == "SKILL_LINES_CHANGED" then
        if current then refresh() end
        return
    end
    indexRecipes(recipeID)
    refresh()
end)

function module.SetEnabled(active)
    enabled = active
    events:UnregisterAllEvents()
    clearLoads()
    if not enabled then
        wipe(indexed)
        wipe(products)
        return
    end
    for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_LIST_UPDATE",
        "TRADE_SKILL_CLOSE", "NEW_RECIPE_LEARNED", "SKILL_LINES_CHANGED" }) do
        events:RegisterEvent(event)
    end
    indexRecipes()
end
