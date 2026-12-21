local _, ns = ...
local alerts, L = ns.SpellAlerts, ns.L
local events = CreateFrame("Frame")
local db, rules, useAuras, pending, preview, tracing
local overlaySettingsPending = true
local nativeOverlays, byAura, reactive = {}, {}, {}
local overlayShow, overlayHide = "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE"
local glowShow, glowHide = "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE"
local barEvents = { "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID",
    "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM", "UPDATE_MACROS", "SPELL_UPDATE_ICON",
    "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "EDIT_MODE_LAYOUTS_UPDATED" }
-- Layout and visibility can change without a slot change.
local barCallbacks = { "EditMode.Exit", "ActionBarShownSettingUpdated",
    "EditModeManager.UpdateBottomActionBarPositions", "UI.TopLevelParentShown",
    "PlayerSpellsFrame.OpenFrame", "PlayerSpellsFrame.CloseFrame",
    "QuickKeybindFrame.QuickKeybindModeEnabled", "QuickKeybindFrame.QuickKeybindModeDisabled",
    "ProfessionsBookFrame.Show", "ProfessionsBookFrame.Hide" }

alerts.defaults = { overlays = true, buttons = true, visualTimer = true, textTimer = false,
    scale = 100, opacity = 80 }

local function canPrepare()
    if InCombatLockdown() then return false end
    local restricted = C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()
    return not issecretvalue(restricted) and not restricted
end

local function hasEnemy()
    local attackable = UnitCanAttack("player", "target")
    local dead = UnitIsDeadOrGhost("target")
    return canaccessallvalues(attackable, dead) and attackable and not dead
end

local function usable(rule, cooldownEvent)
    local id = rule.rank
    if not id then return false end
    if cooldownEvent then rule.gcd = false end
    local cd = C_Spell.GetSpellCooldown(id)
    if issecretvalue(cd) or not cd or not canaccesstable(cd)
        or not canaccessallvalues(cd.isEnabled, cd.isActive) or not cd.isEnabled then return false end
    -- isOnGCD is only meaningful while handling SPELL_UPDATE_COOLDOWN.
    if not cd.isActive then
        rule.gcd = false
    elseif cooldownEvent then
        rule.gcd = not issecretvalue(cd.isOnGCD) and cd.isOnGCD == true
    end
    if cd.isActive and not rule.gcd then return false end
    if rule.enemy and not hasEnemy() then return false end
    local usableNow = C_Spell.IsSpellUsable(id)
    return not issecretvalue(usableNow) and usableNow == true
end

local function overlayState(rule)
    local native, hasOverlay
    for _, id in ipairs(rule.auras or rule.spells) do
        if nativeOverlays[id] then hasOverlay = true end
        if nativeOverlays[id] == "blizzard" then native = true end
    end
    return hasOverlay, native
end

local function draw(rule)
    local hasOverlay, native = overlayState(rule)
    -- Ice Lance's native glow suppresses that spell ID but cannot identify either trigger.
    local glow = not rule.targetGlow and next(rule.glows)
    local active = rule.usable or hasOverlay or glow
        or (rule.targetGlow and overlayState(rule.targetGlow))
    if rule.center then
        local sample = preview and rule == rules[1]
        local glowOnly = glow and not hasOverlay and not rule.stacks
        local eventOnly = hasOverlay and not rule.stacks and not rule.split
        alerts.ShowView(rule.center, db.overlays and (sample or (not preview and not native)),
            sample or rule.usable or glowOnly or eventOnly, sample)
    end
    for _, view in ipairs(rule.buttons) do
        -- An overlay event doesn't carry a stack count. A threshold must
        -- remain under the control of the managed application bar.
        alerts.ShowView(view, db.buttons and view.spellID and not rule.glows[view.spellID],
            preview or (active and not rule.stacks))
    end
end

local function updateReactive(cooldownEvent)
    for _, rule in ipairs(reactive) do
        local ready = usable(rule, cooldownEvent)
        if ready ~= rule.usable then
            rule.usable = ready
            draw(rule)
        end
    end
end

local function updateTarget()
    for _, rule in ipairs(rules) do
        if rule.target then
            -- An overlay event belonged to the previous target. Let the
            -- container and any new events describe the new target.
            if overlayState(rule) then
                for _, id in ipairs(rule.auras) do nativeOverlays[id] = nil end
                draw(rule)
                if rule.buttonOwner then draw(rule.buttonOwner) end
            end
            if db.overlays and rule.center and rule.center.container then rule.center.container:UpdateAllAuras() end
            if db.buttons then
                for _, view in ipairs((rule.buttonOwner or rule).buttons) do
                    local target = view.targetContainer or view.container
                    if view.spellID and target then target:UpdateAllAuras() end
                end
            end
        end
    end
end

local function prepareOverlays()
    for _, rule in ipairs(rules) do
        local view = rule.center or alerts.CreateView(rule, false, useAuras)
        rule.center = view
        view.root:SetScale(db.scale / 100)
        view.root:SetAlpha(db.opacity / 100)
        alerts.SetCountdown(view, db.visualTimer, db.textTimer)
    end
    overlaySettingsPending = false
end

local function releaseCountdowns()
    for _, rule in ipairs(rules) do
        local view = rule.center
        if view and (view.textEnabled or (view.visual and view.visual.enabled)) then
            if not canPrepare() then return false end
            alerts.SetCountdown(view, false, false)
        end
    end
    return true
end

local function prepare()
    if useAuras == nil then
        local loaded, reason = C_AddOns.LoadAddOn("Blizzard_AuraContainer")
        useAuras = (loaded or reason == "ALREADY_LOADED") and AuraContainerSortMethod ~= nil
            and AuraContainerSortDirection ~= nil
        if not useAuras then print(L.PROC_NO_AURAS) end
    end
    if db.overlays and overlaySettingsPending then prepareOverlays() end
end

local function refresh()
    pending = nil
    if not db.overlays then
        local released = releaseCountdowns()
        if not db.buttons then
            if released then events:UnregisterAllEvents() end
            return
        end
    end
    local allowed = canPrepare()
    if allowed then prepare() end
    if db.buttons then alerts.BindButtons(rules, allowed, useAuras) end
    for _, rule in ipairs(rules) do
        if rule.reactive then
            local rank = alerts.KnownRank(rule.reactive)
            if rank ~= rule.rank then rule.gcd = false end
            rule.rank = rank
            rule.usable = usable(rule)
        end
        for _, view in ipairs(rule.buttons) do
            local id = view.spellID
            if id then rule.glows[id] = alerts.NativeGlow(id) or nil end
        end
        draw(rule)
    end
end

-- A page switch can change every slot before the action buttons update.
-- Read the final visible layout once after the current event batch.
local function queueRefresh()
    if not pending then pending = C_Timer.NewTimer(0, refresh) end
end

local function endPreview()
    if not preview then return end
    preview:Cancel()
    preview = nil
    if rules[1] and rules[1].center then alerts.StopSample(rules[1].center) end
    for _, rule in ipairs(rules) do draw(rule) end
end

function alerts.Preview()
    if not rules or not canPrepare() then
        UIErrorsFrame:AddMessage(L.PROC_WAIT, 1, 0.1, 0.1)
        return
    end
    if not db.buttons and not db.overlays then
        UIErrorsFrame:AddMessage(L.PROC_DISABLED, 1, 0.1, 0.1)
        return
    end
    endPreview()
    -- Restrictions may have lifted before the queued layout pass runs.
    local first = rules[1]
    if pending or (db.overlays and overlaySettingsPending) then
        if pending then pending:Cancel() end
        refresh()
    end
    local seconds = 5
    if db.overlays and first and first.center then
        alerts.StartSample(first.center, seconds, db)
    end
    preview = C_Timer.NewTimer(seconds, endPreview)
    for _, rule in ipairs(rules) do draw(rule) end
end

local function report(event, id)
    local state = id and alerts.NativeGlow(id)
    local status = state == nil and "?" or (state and "1" or "0")
    print(L.PROC_EVENT:format(event, id or "-", status))
end

-- Diagnostics also work when the player only enabled center alerts.
local function reportButtons(filter)
    local seen = {}
    alerts.ForEachMatchingButton(function(rule, _, id, visible)
        if visible and (not filter or rule == filter) and not seen[id] then
            seen[id] = true
            report(L.PROC_BUTTON, id)
        end
    end)
end

local function activation(event, id)
    if issecretvalue(id) or (id ~= nil and type(id) ~= "number") then return end
    if tracing then report(event, id) end
    if event == glowShow or event == glowHide then
        if not id then return end
        local rule = alerts.ButtonRule(id)
        if not rule then return end
        rule.glows[id] = event == glowShow or nil
        draw(rule)
    elseif event == overlayHide and not id then
        wipe(nativeOverlays)
        for _, rule in ipairs(rules) do draw(rule) end
    elseif byAura[id] then
        if event == overlayShow then
            local frame = SpellActivationOverlayFrame
            local handled = frame and frame:IsEventRegistered(overlayShow) and C_CVar.GetCVarBool("displaySpellActivationOverlays")
            nativeOverlays[id] = handled and "blizzard" or "event"
        else
            nativeOverlays[id] = nil
        end
        local rule = byAura[id]
        draw(rule)
        if rule.buttonOwner then draw(rule.buttonOwner) end
        if tracing then reportButtons(rule.buttonOwner or rule) end
    end
end

events:SetScript("OnEvent", function(_, event, id)
    if event == overlayShow or event == overlayHide or event == glowShow or event == glowHide then
        activation(event, id)
    elseif event == "SPELL_UPDATE_USABLE" or event == "SPELL_UPDATE_COOLDOWN" then
        updateReactive(event == "SPELL_UPDATE_COOLDOWN")
    elseif event == "PLAYER_TARGET_CHANGED" then
        updateTarget()
        updateReactive(false)
    else
        if event == "PLAYER_ENTERING_WORLD" then
            wipe(nativeOverlays)
            for _, rule in ipairs(rules) do wipe(rule.glows) end
        end
        if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then alerts.IndexSpells(rules) end
        if event == "PLAYER_REGEN_DISABLED" then endPreview() end
        queueRefresh()
    end
end)

local function configure()
    if not rules then return end
    local watchingSpells = events:IsEventRegistered("SPELLS_CHANGED")
    events:UnregisterAllEvents()
    for _, name in ipairs(barCallbacks) do EventRegistry:UnregisterCallback(name, events) end
    if pending then pending:Cancel(); pending = nil end
    if not db.overlays and not db.buttons then
        tracing = false
        wipe(nativeOverlays)
        endPreview()
        for _, rule in ipairs(rules) do
            wipe(rule.glows)
            draw(rule)
        end
        -- Hidden aura buttons can still be restricted after combat ends.
        -- Keep only the two wakeups needed to detach their timers safely.
        if not releaseCountdowns() then
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
            events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
        end
        return
    end
    if not watchingSpells then alerts.IndexSpells(rules) end
    for _, event in ipairs({ overlayShow, overlayHide, glowShow, glowHide, "PLAYER_ENTERING_WORLD",
        "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "ADDON_RESTRICTION_STATE_CHANGED",
        "PLAYER_TARGET_CHANGED" }) do events:RegisterEvent(event) end
    if #reactive > 0 then
        events:RegisterEvent("SPELL_UPDATE_USABLE")
        events:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    end
    if db.buttons then
        for _, event in ipairs(barEvents) do events:RegisterEvent(event) end
        for _, name in ipairs(barCallbacks) do EventRegistry:RegisterCallback(name, queueRefresh, events) end
    else
        for _, rule in ipairs(rules) do
            for _, view in ipairs(rule.buttons) do view.spellID = nil end
        end
    end
    refresh()
end

function alerts.GetOption(key)
    return db[key]
end

function alerts.SetOption(key, value)
    if db[key] == value then return end
    if key == "overlays" then endPreview() end
    db[key] = value
    if key ~= "buttons" then overlaySettingsPending = true end
    if key == "overlays" or key == "buttons" then
        configure()
    elseif rules and useAuras ~= nil and db.overlays and canPrepare() then
        prepareOverlays()
        if key == "visualTimer" then
            for _, rule in ipairs(rules) do draw(rule) end
        end
    end
end

function alerts.Initialize(saved)
    if type(saved.spellAlerts) ~= "table" then saved.spellAlerts = {} end
    db = saved.spellAlerts
    -- The old switch controlled whether to show time left. Keep opt-outs.
    if db.visualTimer == nil and type(db.timer) == "boolean" then db.visualTimer = db.timer end
    for key, default in pairs(alerts.defaults) do
        if type(db[key]) ~= type(default) then db[key] = default end
    end
    db.scale = math.max(50, math.min(150, db.scale))
    db.opacity = math.max(10, math.min(100, db.opacity))

    SLASH_LITEPLUSPROC1 = "/lpproc"
    SlashCmdList.LITEPLUSPROC = function(message)
        if message == "test" then return alerts.Preview() end
        if not rules or (not db.buttons and not db.overlays) then return print(L.PROC_DISABLED) end
        tracing = not tracing
        print(tracing and L.PROC_TRACE_ON or L.PROC_TRACE_OFF)
        if tracing then reportButtons() end
    end

    EventUtil.ContinueOnPlayerLogin(function()
        rules = alerts.GetRules(select(2, UnitClass("player")))
        for _, rule in ipairs(rules) do
            rule.buttons, rule.glows = {}, {}
            if rule.targetGlow then rule.targetGlow.buttonOwner = rule end
            if rule.reactive then
                rule.spells = { rule.reactive }
                reactive[#reactive + 1] = rule
            end
            for _, id in ipairs(rule.auras or rule.spells) do byAura[id] = rule end
        end
        configure()
    end)
end
