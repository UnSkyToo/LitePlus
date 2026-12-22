local addonName, ns = ...
local alerts = ns.SpellAlerts
local fadeIn, fadeOut = 0.2, 0.1

-- Only the outer, non-interactive frame is positioned by LitePlus. Blizzard
-- owns slot visibility, stack thresholds, time and animation during combat.
local function play(group, aura, parent)
    group:SetLooping("REPEAT")
    if aura then
        aura:AddAuraShownAnimation(group)
    else
        parent:HookScript("OnShow", function() group:Play() end)
        parent:HookScript("OnHide", function() group:Stop() end)
    end
end

local function flipbook(group, texture, seconds)
    local flip = group:CreateAnimation("FlipBook")
    flip:SetTarget(texture)
    flip:SetOrder(1)
    flip:SetFlipBookRows(6)
    flip:SetFlipBookColumns(5)
    flip:SetFlipBookFrames(30)
    flip:SetDuration(seconds)
end

local function glow(parent, aura, shared)
    local texture = parent:CreateTexture(nil, "OVERLAY")
    texture:SetAllPoints()
    texture:SetAtlas("UI-HUD-ActionBar-Proc-Loop-Flipbook")
    -- Keep the player's and target's frames in lockstep. With binary alpha,
    -- painting the same texel twice cannot brighten a partially transparent edge.
    if shared then texture:SetBlendMode("ALPHAKEY") end
    local group = shared or texture:CreateAnimationGroup()
    flipbook(group, texture, 1)
    if not shared then play(group, aura, parent) end
    return texture
end

local function alphaAnimation(group, target, from, to, duration, order)
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetTarget(target)
    alpha:SetOrder(order)
    alpha:SetFromAlpha(from)
    alpha:SetToAlpha(to)
    alpha:SetDuration(duration)
    return alpha
end

-- A managed aura cannot depend on a Lua OnFinished callback. Its one-shot
-- temporarily covers the running loop, then both textures regain base alpha.
local function burst(parent, loop)
    local texture = parent:CreateTexture(nil, "OVERLAY")
    texture:SetAtlas("UI-HUD-ActionBar-Proc-Start-Flipbook")
    texture:SetSize(150, 150)
    texture:SetPoint("CENTER", parent, "CENTER", 0, 0)
    texture:SetAlpha(0)
    local group = parent:CreateAnimationGroup()
    flipbook(group, texture, 0.7)
    alphaAnimation(group, texture, 1, 1, 0.7, 1)
    if loop then alphaAnimation(group, loop, 0, 0, 0.7, 1) end
    return group
end

local alertTemplate = "ActionButtonSpellAlertTemplate"
local function prepareButton(view)
    local gated = view.rule.targetGlow or view.rule.stacks
    if ActionButtonSpellAlertMixin and C_XMLUtil and C_XMLUtil.GetTemplateInfo
        and C_XMLUtil.GetTemplateInfo(alertTemplate) then
        -- Own the frame, never Blizzard's actionButton.SpellActivationAlert.
        local alert = CreateFrame("Frame", nil, view.root, alertTemplate)
        alert:SetAllPoints()
        alert:EnableMouse(false)
        alert:HookScript("OnHide", function(self)
            self.ProcStartAnim:Stop()
            self.ProcLoop:Stop()
            -- A parent hide (Alt+Z) must also clear the template's shown flag.
            if self:IsShown() then self:Hide() end
        end)
        view.alert = alert
        if not gated then return end
        -- Ice Lance and stack thresholds keep their independently gated loop.
        alert.ProcLoopFlipbook:Hide()
        alert.ProcStartAnim:SetScript("OnFinished", function() alert:Hide() end)
    end
    local loop = glow(view.direct, nil, view.shared)
    if not view.alert then view.start = burst(view.root, not gated and loop or nil) end
end

-- A slot can be assigned an existing aura after a UI rebuild. Select a
-- loop-only slot before that happens, without querying the protected button.
function alerts.SetLoopOnly(rule, enabled)
    if rule.loopOnly == nil or rule.loopOnly == enabled then return end
    rule.loopOnly = enabled
    for _, view in ipairs(rule.buttons) do
        local container = view.container
        container:SetAuraSlotEnabled(enabled and "proc" or "resume", false)
        container:SetAuraSlotEnabled(enabled and "resume" or "proc", true)
    end
end

function alerts.ShowButton(view, enabled, direct, first)
    local alert = view.alert
    local visible = enabled and view.spellID
    local native = visible and view.rule.glows[view.spellID]
    local managed = view.container and not view.shared and not view.rule.stacks
    if managed then
        -- Hiding a placed container rebuilds its slot and replays the intro
        -- on return. Keep it subscribed but transparent across page changes.
        view.container:SetAlpha(visible and not native and not direct and 1 or 0)
    end
    if not visible or native or (not direct and not view.container) then
        if alert then alert:Hide() else view.start:Stop() end
        view.direct:Hide()
        view.root:SetShown(not not (managed and enabled and view.width))
        return
    end
    if view.container and view.rule.stacks then view.container:SetShown(not direct) end
    view.direct:SetShown(not not direct)
    view.root:Show()
    local active = direct or view.rule.publicAura
    if not alert then
        if first then view.start:Play() elseif not active then view.start:Stop() end
    elseif first then
        alert.ProcLoop:Stop()
        alert.ProcStartAnim:Stop()
        alert.ProcStartFlipbook:SetAlpha(1)
        alert:Show()
        alert.ProcStartAnim:Play()
    elseif not active then
        alert:Hide()
    elseif not alert:IsShown() and not view.rule.targetGlow and not view.rule.stacks then
        alert.ProcStartFlipbook:SetAlpha(0)
        alert:Show()
        alert.ProcLoop:Play()
    end
end

-- Only public, untimed center alerts use this transition. Keep the current
-- opacity when a proc is consumed or retriggered during a fade.
local function updateDirect(frame, elapsed)
    local amount = frame.amount
    if frame.active then
        amount = math.min(1, amount + elapsed / fadeIn)
    else
        amount = math.max(0, amount - elapsed / fadeOut)
    end
    frame.amount = amount
    frame:SetAlpha(amount * frame.strength)
    if amount == (frame.active and 1 or 0) then
        frame:SetScript("OnUpdate", nil)
        if not frame.active then frame:Hide() end
    end
end

local function showDirect(frame, active, immediate)
    if immediate then
        if not frame.active and frame.amount == 0 then return end
        frame.amount = 0
    elseif frame.active == active then
        return
    end
    frame.active = active
    if active then frame:Show() end
    frame:SetScript("OnUpdate", updateDirect)
    updateDirect(frame, 0)
end

-- One transparent bar spans the whole effect, including both side arcs.
-- Blizzard changes the fill geometry. No aura times are read by the addon.
local media = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local horizontalMask = media .. "SpellTimerHorizontal.tga"
local verticalMask = media .. "SpellTimerVertical.tga"

local function durationBar(parent, rule)
    local bar = CreateFrame("StatusBar", nil, parent)
    local extra = 102 + (rule.offset or 0)
    local x, y = rule.position and 0 or extra, rule.position and extra or 0
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", -x, y)
    bar:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", x, -y)
    bar:SetOrientation(rule.position and "HORIZONTAL" or "VERTICAL")
    bar:SetFillStyle(Enum.StatusBarFillStyle.Center)
    if not bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8") then return end
    bar:SetStatusBarColor(1, 1, 1, 0)
    local fill = bar:GetStatusBarTexture()
    if fill then
        return { bar = bar, fill = fill, masks = {}, enabled = false, bound = false,
            maskFile = rule.position and horizontalMask or verticalMask }
    end
end

local function maskArc(visual, parent, texture)
    local mask = parent:CreateMaskTexture()
    -- Repeat the 25% alpha edge beyond the bright center of the countdown.
    if not mask:SetTexture(visual.maskFile, "CLAMP", "CLAMP", "LINEAR") then return end
    mask:SetAllPoints(visual.fill)
    visual.masks[texture] = mask
end

-- ClearDurationBar stops future assignments. Replace the last duration
-- already held by the status bar as well, without reading its value.
local emptyDuration
local function setBarDuration(bar, duration)
    if not duration then
        emptyDuration = emptyDuration or C_DurationUtil.CreateDuration()
        duration = emptyDuration
    end
    bar:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.RemainingTime)
end

-- The native container needs its own one-shot OnUpdate for dirty phases.
-- Apply the duration curve only to the artwork and text it controls.
local expiryCurve
local fadeStep = 1 / 40
local function updateExpiry(live, elapsed)
    local time = live.fadeElapsed + elapsed
    if time < fadeStep then
        live.fadeElapsed = time
        return
    end
    live.fadeElapsed = time % fadeStep
    -- Both results can be secret. Pass them straight to the alpha setter.
    local duration = live.fadeDuration
    live:SetAlphaFromBoolean(duration:IsZero(), 1, duration:EvaluateRemainingDuration(expiryCurve))
end

-- The countdown mask and the final fade share one bar. The aura button
-- updates the same duration object even when a proc is refreshed.
local function bindClock(view, enabled)
    local visual, live = view.visual, view.live
    if visual.bound == enabled then return end
    visual.bound = enabled
    if not enabled then
        live:SetScript("OnUpdate", nil)
        live.fadeDuration = nil
        live:SetAlpha(1)
        visual.aura:ClearDurationBar()
        setBarDuration(visual.bar, nil)
        return
    end
    visual.aura:SetDurationBar(visual.bar, { direction = Enum.StatusBarTimerDirection.RemainingTime })
    local duration = visual.bar.GetTimerDuration and visual.bar:GetTimerDuration()
    if not issecretvalue(duration) and duration and C_CurveUtil and live.SetAlphaFromBoolean then
        if not expiryCurve then
            expiryCurve = C_CurveUtil.CreateCurve()
            expiryCurve:SetType(Enum.LuaCurveType.Linear)
            expiryCurve:AddPoint(0, 0)
            expiryCurve:AddPoint(fadeOut, 1)
        end
        live.fadeDuration, live.fadeElapsed = duration, 0
        live:SetScript("OnUpdate", updateExpiry)
    end
end

function alerts.SetCountdown(view, visualTimer, textTimer, release)
    local visual = view.visual
    if visual and visual.aura then
        bindClock(view, not release)
    elseif visual and view.duration and visualTimer then
        setBarDuration(visual.bar, view.duration)
    end
    if visual and visual.enabled ~= visualTimer then
        if not visualTimer and view.duration then setBarDuration(visual.bar, nil) end
        for texture, mask in pairs(visual.masks) do
            if visualTimer then texture:AddMaskTexture(mask) else texture:RemoveMaskTexture(mask) end
        end
        visual.enabled = visualTimer
    end
    if view.textAura and view.textEnabled ~= textTimer then
        if textTimer then
            view.textAura:SetDurationText(view.timer, {})
        else
            view.textAura:ClearDurationText()
        end
        view.textEnabled = textTimer
        view.timer:SetShown(textTimer)
    elseif view.binding then
        if textTimer then view.binding:SetDuration(view.duration) end
        view.binding:SetEnabled(textTimer)
        view.timer:SetShown(textTimer)
    end
    if view.sample and view.sample.root:IsShown() then
        alerts.SetCountdown(view.sample, visualTimer, textTimer)
    end
end

local pulseScale = 1.08
local function arc(parent, group, rule, position, dim, visual)
    local texture = parent:CreateTexture(nil, "ARTWORK")
    texture:SetTexture(rule.art)
    local offset = rule.offset or 0
    if position == "top" or position == "bottom" then
        texture:SetSize(204, 102)
        if position == "top" then
            texture:SetPoint("BOTTOM", parent, "TOP", 0, offset)
        else
            texture:SetPoint("TOP", parent, "BOTTOM", 0, -offset)
            texture:SetTexCoord(0, 1, 1, 0)
        end
    else
        texture:SetSize(102, 204)
        if position == "left" then
            texture:SetPoint("RIGHT", parent, "LEFT", -offset, 0)
        else
            texture:SetPoint("LEFT", parent, "RIGHT", offset, 0)
            texture:SetTexCoord(1, 0, 0, 1)
        end
    end
    if visual then maskArc(visual, parent, texture) end
    if dim then texture:SetAlpha(0.38) end
    for i = 1, 2 do
        local pulse = group:CreateAnimation("Scale")
        local scale = i == 1 and pulseScale or 1 / pulseScale
        pulse:SetTarget(texture)
        pulse:SetOrigin("CENTER", 0, 0)
        pulse:SetOrder(i)
        pulse:SetDuration(0.5)
        pulse:SetSmoothing("IN_OUT")
        pulse:SetScale(scale, scale)
    end
end

local function artwork(parent, shared, rule, dim, visual)
    local group = shared or parent:CreateAnimationGroup()
    if rule.position then
        arc(parent, group, rule, rule.position, dim, visual)
    else
        arc(parent, group, rule, "left", dim, visual)
        arc(parent, group, rule, "right", dim, visual)
    end
    if not shared then play(group, nil, parent) end
end

local function applicationBar(aura, minimum)
    local bar = CreateFrame("StatusBar", nil, aura)
    bar:SetAllPoints()
    bar:SetFillStyle(Enum.StatusBarFillStyle.StandardNoRangeFill)
    aura:SetApplicationBar(bar, { minApplications = minimum, maxApplications = minimum })
    return bar
end

local function auraArt(aura, view)
    local rule = view.rule
    local visual = durationBar(aura, rule)
    local group = view.shared or aura:CreateAnimationGroup()
    if rule.split then
        -- One charge keeps the left arc. Only the right arc needs a threshold.
        arc(aura, group, rule, "left", false, visual)
        arc(applicationBar(aura, 2), group, rule, "right", false, visual)
    else
        -- Crossing the threshold only reveals the bright layer. The dim
        -- layer and its highlight always scale together.
        artwork(aura, group, rule, rule.stacks, visual)
        if rule.stacks then
            artwork(applicationBar(aura, rule.stacks), group, rule, false, visual)
        end
    end
    if not view.shared then play(group, aura) end
    if visual then
        visual.aura = aura
        view.visual = visual
    end
end

local function timerLabel(parent, rule)
    local timer = parent:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    local distance = 148 + (rule.offset or 0)
    if rule.position then
        timer:SetPoint("CENTER", parent, "CENTER", 0, rule.position == "top" and distance or -distance)
    else
        timer:SetPoint("CENTER", parent, "CENTER", -distance, -48)
    end
    return timer, distance
end

-- A preview has its own known duration. Never repurpose a live aura's bar
-- or leave a preview mask on a reactive alert that has no duration.
function alerts.StartSample(view, seconds, options)
    local sample = view.sample
    if not sample then
        local root = CreateFrame("Frame", nil, view.root)
        root:Hide()
        root:SetAllPoints()
        root:SetFrameStrata("DIALOG")
        local visual = durationBar(root, view.rule)
        artwork(root, nil, view.rule, false, visual)
        local fade = root:CreateAnimationGroup()
        fade:SetToFinalAlpha(true)
        alphaAnimation(fade, root, 0, 1, fadeIn, 1)
        local finish = alphaAnimation(fade, root, 1, 0, fadeOut, 2)
        local timer = timerLabel(root, view.rule)
        local binding = C_DurationUtil.CreateDurationTextBinding()
        if AuraContainerInbound and AuraContainerInbound.GetDefaultAuraDurationFormatter then
            binding:SetFormatter(AuraContainerInbound.GetDefaultAuraDurationFormatter())
        end
        binding:SetFontString(timer)
        sample = { root = root, visual = visual, timer = timer, binding = binding, fade = fade, finish = finish,
            duration = C_DurationUtil.CreateDuration() }
        view.sample = sample
    end
    sample.duration:SetTimeFromStart(GetTime(), seconds)
    alerts.SetCountdown(sample, options.visualTimer, options.textTimer)
    sample.finish:SetStartDelay(seconds - fadeIn - fadeOut)
    sample.root:SetAlpha(1)
    sample.root:Show()
    sample.fade:Play()
end

function alerts.StopSample(view)
    local sample = view.sample
    if not sample or not sample.root:IsShown() then return end
    sample.root:Hide()
    sample.fade:Stop()
    sample.binding:SetEnabled(false)
    if sample.visual and sample.visual.enabled then setBarDuration(sample.visual.bar, nil) end
end

local function auraText(view, aura)
    local rule = view.rule
    local text = CreateFrame("Frame", nil, aura)
    text:SetAllPoints()
    text:SetFrameLevel(aura:GetFrameLevel() + 2)
    local timer, distance = timerLabel(text, rule)
    timer:Hide()
    view.timer, view.textAura, view.textEnabled = timer, aura, false
    if rule.stacks or rule.showStacks then
        local count = text:CreateFontString(nil, "OVERLAY", "NumberFontNormalLargeYellow")
        count:SetPoint("CENTER", aura, "CENTER", rule.position and -52 or distance,
            rule.position and distance or -48)
        aura:SetApplicationCount(count, {})
    end
end

local function attachAura(view, rule)
    local container = CreateFrame("AuraContainer", nil, view.live, "CustomAuraContainerTemplate")
    container:SetAllPoints()
    container:SetUnit(rule.target and "target" or "player")
    container:SetEditModePreviewEnabled(false)
    local ids = {}
    for _, id in ipairs(rule.auras) do ids[id] = true end
    local filter = rule.target and (rule.mine and "HARMFUL|PLAYER" or "HARMFUL") or "HELPFUL"
    local options = {
        candidateFilters = { includeSpellIDs = ids },
        sortMethod = AuraContainerSortMethod.ExpirationOnly,
        sortDirection = AuraContainerSortDirection.Reverse,
    }
    local ordinary = view.button and not view.rule.stacks and not view.rule.targetGlow
    local function initialize(aura, withIntro)
        aura:EnableMouse(false)
        aura:SetAllPoints(view.live)
        if view.button then
            local loop = glow(rule.stacks and applicationBar(aura, rule.stacks) or aura, aura, view.shared)
            if withIntro then aura:AddAuraShownAnimation(burst(aura, loop)) end
        else
            -- A button glow can arrive mid-aura. Keep the original art,
            -- text and clock on the same slot for the whole effect.
            local fade = aura:CreateAnimationGroup()
            alphaAnimation(fade, aura, 0, 1, fadeIn, 1)
            aura:AddAuraShownAnimation(fade)
            auraArt(aura, view)
            auraText(view, aura)
        end
    end
    options.initializeFrame = function(aura) initialize(aura, ordinary) end
    container:AddAuraSlot("proc", filter, options)
    if ordinary then
        -- Both slots are allocated out of combat. Only one can be active.
        if rule.loopOnly == nil then rule.loopOnly = false end
        options.initializeFrame = function(aura) initialize(aura, false) end
        container:AddAuraSlot("resume", filter, options)
        container:SetAuraSlotEnabled(rule.loopOnly and "proc" or "resume", false)
    end
    container:SetEnabled(true)
    return container
end

function alerts.CreateView(rule, button, useAuras)
    local root = CreateFrame("Frame", nil, UIParent)
    root:Hide()
    root:EnableMouse(false)
    if button then
        root:SetFrameStrata("MEDIUM")
    else
        root:SetFrameStrata("LOW")
        root:SetSize(204, 204)
        root:SetPoint("CENTER")
    end
    -- The event backdrop fades on its own. If it shared the timed parent,
    -- resetting that parent to full alpha on aura removal would flash it.
    local direct = CreateFrame("Frame", nil, root)
    direct:Hide()
    direct:SetAllPoints()
    local live = root
    if not button and useAuras and rule.auras then
        live = CreateFrame("Frame", nil, root)
        live:SetAllPoints()
        live:EnableMouse(false)
    end
    local view = { root = root, live = live, rule = rule, button = button, direct = direct }
    if button and useAuras and rule.targetGlow then
        -- Only the public button wrapper owns the clock. Each managed slot
        -- controls its own visibility without sharing or exposing aura data.
        view.shared = root:CreateAnimationGroup()
        view.targetContainer = attachAura(view, rule.targetGlow)
    elseif not button and useAuras and rule.auras and not rule.split and not rule.stacks then
        -- An event can add a second copy of the aura art mid-pulse. Only the
        -- public wrapper can own an animation spanning both sources.
        view.shared = root:CreateAnimationGroup()
    end
    if button then
        prepareButton(view)
    else
        -- A public event can overlap a live aura. Keep its backdrop faint
        -- independently of whether the countdown mask is enabled.
        direct.active, direct.amount = false, 0
        direct.strength = view.shared and 0.38 or 1
        artwork(direct, view.shared, rule)
    end
    if useAuras and rule.auras then view.container = attachAura(view, rule) end
    if view.shared then play(view.shared, nil, root) end
    return view
end

-- Plain layers are used for public spell events, reactive abilities and
-- previews. They never query a managed aura button or its descendants.
function alerts.ShowView(view, visible, direct, sample)
    if not visible then
        showDirect(view.direct, false, true)
        view.root:Hide()
        return
    end
    if sample and view.sample then
        if view.container then view.live:Hide() end
        showDirect(view.direct, false, true)
        view.root:Show()
        return
    end
    if view.container then view.live:Show() end
    showDirect(view.direct, not not direct)
    view.root:Show()
end
