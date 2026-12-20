local _, ns = ...
local L = ns.L
local module = {}
ns.CraftingPlan = module

local loader = CreateFrame("Frame")
local enabled, button, view, form, quantity, watching
local requested, nameTimer

local function visibleForm()
    local visible = button:IsVisible()
    return not issecretvalue(visible) and visible and not form:IsForbidden() and not quantity:IsForbidden()
end

local function selection()
    if InCombatLockdown() then return nil, L.CRAFT_PLAN_COMBAT end
    if not visibleForm() then return end
    local info = form:GetRecipeInfo()
    if issecretvalue(info) or type(info) ~= "table" or not canaccesstable(info)
        or not canaccessallvalues(info.recipeID, info.learned, info.canCreateMultiple)
        or not info.recipeID or info.learned ~= true then return end

    local crafts = 1
    if info.canCreateMultiple ~= false then
        local value, editable = quantity:GetValue(), quantity:IsEnabled()
        if not canaccessallvalues(value, editable) then return nil, L.CRAFT_PLAN_COUNT end
        -- With no materials, SetupMultipleInputBox disables the spinner and
        -- sets it to zero. Still allow planning one craft before buying them.
        if value == 0 and editable == false then value = 1 end
        if type(value) ~= "number" or value <= 0 or value % 1 ~= 0 then return nil, L.CRAFT_PLAN_COUNT end
        crafts = value
    end
    return ns.CraftingCosts.GetPlan(info.recipeID, form:GetCurrentRecipeLevel(), crafts, form:GetTransaction())
end

local function hideTip()
    if not GameTooltip:IsForbidden() and GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

local function updateTip(plan, reason)
    if not GameTooltip:IsForbidden() and GameTooltip:IsOwned(button) then
        GameTooltip:SetText(L.CRAFT_PLAN_ADD)
        local hint = plan and L.CRAFT_PLAN_HINT:format(plan.name, plan.crafts) or reason or L.CRAFT_PLAN_UNAVAILABLE
        GameTooltip:AddLine(hint, 1, 1, 1, true)
        GameTooltip:Show()
    end
end

local function stopWaiting()
    if not nameTimer then return end
    nameTimer:Cancel()
    nameTimer = nil
    button:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
end

local function waitForName(id, refresh)
    -- Check the name after the request and before subscribing. An immediate
    -- result can then be consumed without re-entering the button's refresh.
    local cached = C_Item.IsItemDataCachedByID(id)
    if not issecretvalue(cached) and not cached then C_Item.RequestLoadItemDataByID(id) end
    local function active()
        return watching and requested == id and not InCombatLockdown() and visibleForm()
    end
    nameTimer = ns.CraftingCosts.WaitForName(id, active, function(available)
        if requested ~= id then return end
        nameTimer = nil
        button:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
        if available then refresh() elseif active() then updateTip(nil, L.CRAFT_PLAN_NO_NAME) end
    end)
    if nameTimer then button:RegisterEvent("ITEM_DATA_LOAD_RESULT") end
end

local function refresh()
    if not watching then return end
    view:SetEnabled(not InCombatLockdown())
    local plan, reason, missing = selection()
    -- Remember a timed-out ID so subsequent hovers and quantity changes do
    -- not request the same item again.
    if requested ~= missing then
        stopWaiting()
        requested = missing
        if missing then
            waitForName(missing, refresh)
            if not nameTimer then plan, reason, requested = selection() end
        end
    end
    if requested and not nameTimer then reason = L.CRAFT_PLAN_NO_NAME end
    button:SetEnabled(plan ~= nil)
    updateTip(plan, reason)
    return plan
end

local function addPlan()
    -- Re-read the form here. A different recipe or count may now be selected.
    local plan = refresh()
    if not plan then return end
    local added = ns.ShoppingList.AddPlan(plan)
    print("LitePlus: " .. (added and L.CRAFT_PLAN_ADDED:format(plan.name, plan.crafts) or L.CRAFT_PLAN_FAILED))
end

local function onEvent(_, event, id, success)
    if event == "ITEM_DATA_LOAD_RESULT"
        and (not canaccessallvalues(id, success) or id ~= requested or not success) then return end
    refresh()
end

local function onShow()
    if not enabled or watching then return end
    watching = true
    for _, event in ipairs({ "TRADE_SKILL_DATA_SOURCE_CHANGING", "TRADE_SKILL_DATA_SOURCE_CHANGED",
        "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED", "SKILL_LINES_CHANGED",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        button:RegisterEvent(event)
    end
    form:RegisterCallback(ProfessionsRecipeSchematicFormMixin.Event.AllocationsModified, refresh, button)
    refresh()
end

local function onHide()
    if not watching then return end
    stopWaiting()
    requested, watching = nil, nil
    button:SetEnabled(false)
    view:SetEnabled(false)
    button:UnregisterAllEvents()
    form:UnregisterCallback(ProfessionsRecipeSchematicFormMixin.Event.AllocationsModified, button)
    hideTip()
end

local function build(page)
    form, quantity = page.SchematicForm, page.CreateMultipleInputBox
    if not form or not quantity or form:IsForbidden() or quantity:IsForbidden() then return end
    button = CreateFrame("Button", nil, form, "SharedButtonSmallTemplate")
    button:Hide()
    -- Leave room for Track Recipe on Camelot's 360-unit schematic.
    button:SetSize(96, 28)
    button:SetPoint("BOTTOMLEFT", form, "BOTTOMLEFT", 16, 10)
    button:SetText(L.CRAFT_PLAN_ADD)
    button:SetScript("OnClick", addPlan)
    view = CreateFrame("Button", nil, form, "SharedButtonSmallTemplate")
    view:Hide()
    view:SetSize(96, 28)
    view:SetPoint("BOTTOMLEFT", form, "BOTTOMLEFT", 118, 10)
    view:SetText(L.CRAFT_PLAN_VIEW)
    view:SetScript("OnClick", function()
        if watching then ns.ShoppingTracker.Toggle() end
    end)
    button:SetScript("OnEnter", function()
        if not watching or GameTooltip:IsForbidden() then return end
        GameTooltip:SetOwner(button, "ANCHOR_TOP")
        refresh()
    end)
    button:SetScript("OnLeave", hideTip)
    button:SetScript("OnEvent", onEvent)
    button:HookScript("OnShow", onShow)
    button:HookScript("OnHide", onHide)
    -- The list selection event precedes the new schematic and can refer to a
    -- lower rank. Init also runs when the player switches recipe levels.
    hooksecurefunc(form, "Init", refresh)
    quantity:HookScript("OnTextChanged", refresh)
end

local function apply()
    loader:UnregisterAllEvents()
    if not enabled and not button then return end
    if InCombatLockdown() then
        if not enabled then onHide() end
        loader:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if not button then
        local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
        if page and not page:IsForbidden() then build(page) end
        -- The first visit can reach ADDON_LOADED without usable controls.
        -- Keep the native open and data events only until the button exists.
        if not button then
            loader:RegisterEvent("ADDON_LOADED")
            loader:RegisterEvent("TRADE_SKILL_SHOW")
            loader:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED")
            loader:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
            return
        end
    end
    button:SetShown(enabled)
    view:SetShown(enabled)
    -- Off and back on in one combat can leave the button visible throughout.
    if enabled and not watching then
        local visible = button:IsVisible()
        if not issecretvalue(visible) and visible then onShow() end
    end
end

loader:SetScript("OnEvent", function(_, event, addon)
    if event ~= "ADDON_LOADED" or addon == "Blizzard_Professions" then apply() end
end)

function module.SetEnabled(active)
    enabled = active
    apply()
end
