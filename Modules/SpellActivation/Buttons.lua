local _, ns = ...
local alerts = ns.SpellAlerts
local barNames = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight",
    "MultiBarLeft", "MultiBarRight", "MultiBar5", "MultiBar6", "MultiBar7" }
local spells = {}

local function spellName(id)
    local name = C_Spell.GetSpellName(id)
    if not issecretvalue(name) and name and name ~= "" then return name end
end

-- Use the spell the client currently resolves for a macro, never a macro
-- index, icon or a guess about another branch of the macro.
local function actionSpell(button)
    if button:IsForbidden() then return end
    local slot = button.action
    if issecretvalue(slot) or type(slot) ~= "number" or slot <= 0 then return end
    local kind, id, subtype = GetActionInfo(slot)
    if not canaccessallvalues(kind, id, subtype) then return end
    if kind ~= "spell" and (kind ~= "macro" or subtype ~= "spell") then return end
    if type(id) == "number" and id > 0 then return id end
end

function alerts.IndexSpells(rules)
    wipe(spells)
    for _, rule in ipairs(rules) do
        for _, id in ipairs(rule.spells or {}) do
            local name = spellName(id)
            local owner = rule.buttonOwner or rule
            spells[id] = owner
            if name then spells[name] = owner end
        end
    end
end

function alerts.ButtonRule(id)
    if spells[id] ~= nil then return spells[id] end
    local name = spellName(id)
    if name then
        spells[id] = spells[name] or false
        return spells[id]
    end
end

-- Treat the protected action button as a read-only source of geometry.
-- Our frames remain children of UIParent even across combat page changes.
local function place(view, button, id)
    view.spellID = nil
    local restricted, secret = button:IsAnchoringRestricted(), button:IsAnchoringSecret()
    if not canaccessallvalues(restricted, secret) or restricted or secret then return end
    local x, y = button:GetCenter()
    local width, height = button:GetSize()
    local scale, parentScale = button:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local level = button:GetFrameLevel()
    -- GetEffectiveAlpha also requires alpha access on this build.
    local ok, alpha = pcall(button.GetEffectiveAlpha, button)
    if not ok or not canaccessallvalues(x, y, width, height, scale, parentScale, alpha, level)
        or not x or not y or not width or not height or width <= 0 or height <= 0
        or not alpha or alpha <= 0 or not scale or scale <= 0 or not parentScale or parentScale <= 0 then return end
    -- Use the button's coordinate system so the template's fixed 150-unit
    -- start texture scales with the bar, just like the relative-size loop.
    local ratio = scale / parentScale
    if view.scale ~= ratio then
        view.root:SetScale(ratio)
        view.scale = ratio
    end
    if view.x ~= x or view.y ~= y then
        view.root:ClearAllPoints()
        view.root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
        view.x, view.y = x, y
    end
    if view.width ~= width or view.height ~= height then
        view.root:SetSize(width * 1.4, height * 1.4)
        view.width, view.height = width, height
    end
    if view.level ~= level then
        view.root:SetFrameLevel(level + 6)
        view.level = level
    end
    view.spellID = id
end

local function bind(rule, button, id, visible, prepare, useAuras)
    rule.capacity = rule.capacity + 1
    if not visible then return end
    local index = rule.count + 1
    local view = rule.buttons[index]
    if not view then
        if not prepare then return end
        view = alerts.CreateView(rule, true, useAuras)
        rule.buttons[index] = view
    end
    rule.count = index
    place(view, button, id)
end

function alerts.ForEachMatchingButton(visit, ...)
    for _, name in ipairs(barNames) do
        local bar = _G[name]
        if bar and bar.actionButtons then
            for _, button in ipairs(bar.actionButtons) do
                local id = actionSpell(button)
                local rule = id and alerts.ButtonRule(id)
                if rule then
                    local visible = button:IsVisible()
                    visit(rule, button, id, not issecretvalue(visible) and visible, ...)
                end
            end
        end
    end
end

function alerts.BindButtons(rules, prepare, useAuras)
    for _, rule in ipairs(rules) do rule.count, rule.capacity = 0, 0 end
    alerts.ForEachMatchingButton(bind, prepare, useAuras)
    for _, rule in ipairs(rules) do
        -- Reserve a slot for spells that only appear on a stance/bonus page.
        if prepare and rule.spells and not rule.buttonOwner then
            for i = #rule.buttons + 1, math.max(1, rule.capacity) do
                rule.buttons[i] = alerts.CreateView(rule, true, useAuras)
            end
        end
        for i = rule.count + 1, #rule.buttons do rule.buttons[i].spellID = nil end
    end
end

function alerts.NativeGlow(id)
    if C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed then
        local value = C_SpellActivationOverlay.IsSpellOverlayed(id)
        if not issecretvalue(value) then return value end
    end
end

function alerts.KnownRank(spell)
    local name = spellName(spell)
    local rank = name and C_Spell.GetSpellIDForSpellIdentifier(name)
    if not issecretvalue(rank) and rank and rank > 0 then
        local known = C_SpellBook.IsSpellKnown(rank)
        if not issecretvalue(known) and known then return rank end
    end
    local known = C_SpellBook.IsSpellKnown(spell)
    if not issecretvalue(known) and known then return spell end
end
