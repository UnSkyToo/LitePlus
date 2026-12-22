local _, ns = ...
local alerts, L = ns.SpellAlerts, ns.L
local events = CreateFrame("Frame")
local db, rules, useAuras, pending, preview, tracing
local overlaySettingsPending = true
local nativeOverlays, byAura, reactive = {}, {}, {}
local watched, auraUnits = {}, { "player" }
local overlayShow, overlayHide = "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE"
local glowShow, glowHide = "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE"
local barEvents = { "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID",
    "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM", "UPDATE_MACROS", "SPELL_UPDATE_ICON",
    "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "EDIT_MODE_LAYOUTS_UPDATED" }
-- Layout and visibility can change without a slot change.
local barCallbacks = { "EditMode.Exit", "ActionBarShownSettingUpdated",
    "EditModeManager.UpdateBottomActionBarPositions",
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

local function setGlow(rule, id, shown)
    if shown == nil then return end
    -- A layout refresh or repeated SHOW is still the same glow.
    rule.glows[id] = shown and (rule.glows[id] or "standalone") or nil
end

local function glowState(rule, native)
    -- Ice Lance's own button is handled by Blizzard, but its glow cannot
    -- identify which of the two effects triggered it.
    if rule.targetGlow then return end
    local active, standalone
    for id, source in pairs(rule.glows) do
        active = true
        if native then
            -- The overlay may end a frame before this rank's glow. Don't
            -- bring the center art back while waiting for its GLOW_HIDE.
            rule.glows[id] = "covered"
        elseif source == "standalone" then
            standalone = true
        end
    end
    return active, standalone
end

-- A restricted result is unknown. It cannot prove that a new public event
-- is the first trigger rather than a handoff from an existing aura.
local function canQueryAuras()
    return C_Secrets and C_Secrets.ShouldSpellAuraBeSecret and C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
end

local function matchesPublicAura(rule, id)
    local restricted = C_Secrets.ShouldSpellAuraBeSecret(id)
    if issecretvalue(restricted) or restricted ~= false then return end
    local data = C_UnitAuras.GetUnitAuraBySpellID(rule.target and "target" or "player", id)
    if issecretvalue(data) then return end
    if not data then return false end
    if not canaccesstable(data) then return end
    local matches = data[rule.target and "isHarmful" or "isHelpful"]
    if issecretvalue(matches) then return end
    if not matches then return false end
    if not rule.stacks then return true end
    local stacks = data.applications
    if not issecretvalue(stacks) and type(stacks) == "number" then return stacks >= rule.stacks end
end

local function publicAura(rule)
    local unknown
    for _, id in ipairs(rule.auras) do
        local matched = matchesPublicAura(rule, id)
        if matched then return true end
        if matched == nil then unknown = true end
    end
    if not unknown then return false end
end

-- A restricted aura might still be active. Keep the loop in that case,
-- and try again on the next aura update or restriction change.
local function rearmIfClear(rule)
    if rule.loopOnly and canQueryAuras() and publicAura(rule) == false then
        alerts.SetLoopOnly(rule, false)
    end
end

-- A positive source is enough to light Ice Lance. Only two known negatives
-- can establish that the previous activation ended.
local function combinedAura(player, target)
    if player or target then return true end
    if player == false and target == false then return false end
end

-- One intro owner for the whole activation, independent of which buttons
-- are visible. An unknown source neither keeps artwork open nor re-arms it.
local function buttonState(rule, active)
    if not db.buttons then
        rule.introOwner, rule.lastOff = nil, nil
        return false, false
    end
    local direct = active and not rule.stacks
    if not direct and not rule.publicAura then
        if not (rule.targetGlow or rule.stacks) or rule.publicAura == false then
            if rule.targetGlow and rule.introOwner then rule.lastOff = GetTime() end
            rule.introOwner = nil
        end
        return false, false
    end
    if rule.introOwner then return direct and rule.introOwner == "event", false end

    rule.introOwner = "event"
    if rule.targetGlow then
        -- A hide and show from different sources may share one frame.
        return direct, rule.lastOff ~= GetTime()
    end
    if useAuras and rule.auras and not rule.stacks and rule.count and rule.count > 0 then
        -- Keep a matching slot visible even if the public event arrives
        -- before its first native update. Never start both animations.
        local present = canQueryAuras() and publicAura(rule)
        if present then
            rule.introOwner = "aura"
            return false, false
        end
        return direct, present == false
    end
    return direct, true
end

local function draw(rule, reason)
    local hasOverlay, native = overlayState(rule)
    local glow, standalone = glowState(rule, native)
    local active = rule.usable or hasOverlay or glow
        or (rule.targetGlow and overlayState(rule.targetGlow))
    if rule.center then
        local sample = preview and rule == rules[1]
        local glowOnly = standalone and not hasOverlay and not rule.stacks
        local eventOnly = hasOverlay and not rule.stacks and not rule.split
        alerts.ShowView(rule.center, db.overlays and (sample or (not preview and not native)),
            sample or rule.usable or glowOnly or eventOnly, sample)
    end
    if #rule.buttons == 0 then return end
    local direct, first = buttonState(rule, active)
    if preview then
        direct, first = true, reason == "preview"
    elseif reason == "refresh" then
        first = false
    end
    if db.buttons and rule.loopOnly ~= nil then
        -- A late aura must not start another intro behind an event or
        -- preview. Do not re-arm it until the old aura is known to be gone.
        if direct then
            alerts.SetLoopOnly(rule, true)
        elseif not rule.introOwner then
            rearmIfClear(rule)
        end
    end
    for _, view in ipairs(rule.buttons) do
        alerts.ShowButton(view, db.buttons, direct, first)
    end
end

local function updateSignal(rule, unit)
    if not rule.count or rule.count == 0 or (unit == "target" and not rule.targetGlow) then return end
    if rule.targetGlow or rule.stacks then
        local before = rule.publicAura
        if not unit or unit == "player" then rule.playerAura = publicAura(rule) end
        if rule.targetGlow then
            if not unit or unit == "target" then rule.frozen = publicAura(rule.targetGlow) end
            rule.publicAura = combinedAura(rule.playerAura, rule.frozen)
        else
            rule.publicAura = rule.playerAura
        end
        return before ~= rule.publicAura
    elseif rule.introOwner == "aura" and publicAura(rule) ~= true then
        -- The public event outlived its aura. Resume the loop alone.
        rule.introOwner = "event"
        return true
    elseif unit and not preview and not rule.introOwner then
        rearmIfClear(rule)
    end
end

local function updateBurstSignals(unit)
    for _, rule in ipairs(watched) do
        -- A full refresh draws all rules once after updating the bars.
        if updateSignal(rule, unit) and unit then draw(rule) end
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
        if view and (view.textEnabled or (view.visual and view.visual.bound)) then
            if not canPrepare() then return false end
            alerts.SetCountdown(view, false, false, true)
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
    if db.buttons then
        alerts.BindButtons(rules, allowed, useAuras)
        updateBurstSignals()
    end
    for _, rule in ipairs(rules) do
        if rule.reactive then
            local rank = alerts.KnownRank(rule.reactive)
            if rank ~= rule.rank then rule.gcd = false end
            rule.rank = rank
            rule.usable = usable(rule)
        end
        for _, view in ipairs(rule.buttons) do
            local id = view.spellID
            if id then setGlow(rule, id, alerts.NativeGlow(id)) end
        end
        draw(rule, "refresh")
    end
end

-- A page switch can change every slot before the action buttons update.
-- Read the final visible layout once after the current event batch.
local function queueRefresh()
    if not pending then pending = C_Timer.NewTimer(0, refresh) end
end

local function restoreButtons()
    -- UIParent's OnShow runs before the containers process their pending
    -- slot resets. Restoring a frame is not a new spell activation.
    for _, rule in ipairs(rules) do
        if rule.loopOnly == false and (not canQueryAuras() or publicAura(rule) ~= false) then
            alerts.SetLoopOnly(rule, true)
        end
    end
    queueRefresh()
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
    for _, rule in ipairs(rules) do draw(rule, "preview") end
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
        setGlow(rule, id, event == glowShow)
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
        if db.buttons then updateBurstSignals("target") end
        updateReactive(false)
    elseif event == "UNIT_AURA" then
        if not issecretvalue(id) and (id == "player" or id == "target") then updateBurstSignals(id) end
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
    EventRegistry:UnregisterCallback("UI.TopLevelParentShown", events)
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
        if #watched > 0 then events:RegisterUnitEvent("UNIT_AURA", unpack(auraUnits)) end
        for _, event in ipairs(barEvents) do events:RegisterEvent(event) end
        EventRegistry:RegisterCallback("UI.TopLevelParentShown", restoreButtons, events)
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
            if rule.auras and rule.spells and not rule.buttonOwner and canQueryAuras() then
                watched[#watched + 1] = rule
                if rule.targetGlow then auraUnits[2] = "target" end
            end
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
