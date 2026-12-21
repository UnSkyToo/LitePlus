local _, ns = ...
local alerts = ns.SpellAlerts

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

local function glow(parent, aura, shared)
    local texture = parent:CreateTexture(nil, "OVERLAY")
    texture:SetAllPoints()
    texture:SetAtlas("UI-HUD-ActionBar-Proc-Loop-Flipbook")
    -- Keep the player's and target's frames in lockstep. With binary alpha,
    -- painting the same texel twice cannot brighten a partially transparent edge.
    if shared then texture:SetBlendMode("ALPHAKEY") end
    local group = shared or texture:CreateAnimationGroup()
    local flip = group:CreateAnimation("FlipBook")
    flip:SetTarget(texture)
    flip:SetOrder(1)
    flip:SetFlipBookRows(6)
    flip:SetFlipBookColumns(5)
    flip:SetFlipBookFrames(30)
    flip:SetDuration(1)
    if not shared then play(group, aura, parent) end
end

-- One transparent bar spans the whole effect, including both side arcs.
-- Blizzard changes the fill geometry. No aura times are read by the addon.
local white = "Interface\\Buttons\\WHITE8x8"

local function durationBar(parent, rule)
    local bar = CreateFrame("StatusBar", nil, parent)
    local extra = 102 + (rule.offset or 0)
    local x, y = rule.position and 0 or extra, rule.position and extra or 0
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", -x, y)
    bar:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", x, -y)
    bar:SetOrientation(rule.position and "HORIZONTAL" or "VERTICAL")
    bar:SetFillStyle(Enum.StatusBarFillStyle.Center)
    if not bar:SetStatusBarTexture(white) then return end
    bar:SetStatusBarColor(1, 1, 1, 0)
    local fill = bar:GetStatusBarTexture()
    if fill then return { bar = bar, fill = fill, masks = {}, enabled = false } end
end

local function maskArc(visual, parent, texture)
    local mask = parent:CreateMaskTexture()
    -- Outside the shrinking fill the white mask must sample transparent pixels.
    if not mask:SetTexture(white, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") then return end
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

function alerts.SetCountdown(view, visualTimer, textTimer)
    local visual = view.visual
    if visual and view.duration and visualTimer then
        setBarDuration(visual.bar, view.duration)
    end
    if visual and visual.enabled ~= visualTimer then
        if visualTimer then
            if visual.aura then
                visual.aura:SetDurationBar(visual.bar, { direction = Enum.StatusBarTimerDirection.RemainingTime })
            end
        else
            if visual.aura then visual.aura:ClearDurationBar() end
            setBarDuration(visual.bar, nil)
        end
        for texture, mask in pairs(visual.masks) do
            if visualTimer then texture:AddMaskTexture(mask) else texture:RemoveMaskTexture(mask) end
        end
        visual.enabled = visualTimer
        if view.artEnabled ~= nil then view.direct:SetAlpha(visualTimer and 0.38 or 1) end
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

local function arc(parent, aura, rule, position, dim, visual)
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
    if dim then
        texture:SetAlpha(0.38)
        return
    end
    local group = texture:CreateAnimationGroup()
    for i = 1, 2 do
        local pulse = group:CreateAnimation("Alpha")
        pulse:SetTarget(texture)
        pulse:SetOrder(i)
        pulse:SetDuration(0.65)
        pulse:SetSmoothing("IN_OUT")
        pulse:SetFromAlpha(i == 1 and 1 or 0.65)
        pulse:SetToAlpha(i == 1 and 0.65 or 1)
    end
    play(group, aura, parent)
end

local function artwork(parent, aura, rule, dim, visual)
    if rule.position then
        arc(parent, aura, rule, rule.position, dim, visual)
    else
        arc(parent, aura, rule, "left", dim, visual)
        if not rule.split or not aura then arc(parent, aura, rule, "right", dim, visual) end
    end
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
    artwork(aura, aura, rule, rule.stacks, visual)
    if rule.split then
        -- One charge keeps the left arc. Only the right arc needs a threshold.
        arc(applicationBar(aura, 2), aura, rule, "right", false, visual)
    elseif rule.stacks then
        artwork(applicationBar(aura, rule.stacks), aura, rule, false, visual)
    end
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
        local timer = timerLabel(root, view.rule)
        local binding = C_DurationUtil.CreateDurationTextBinding()
        if AuraContainerInbound and AuraContainerInbound.GetDefaultAuraDurationFormatter then
            binding:SetFormatter(AuraContainerInbound.GetDefaultAuraDurationFormatter())
        end
        binding:SetFontString(timer)
        sample = { root = root, visual = visual, timer = timer, binding = binding,
            duration = C_DurationUtil.CreateDuration() }
        view.sample = sample
    end
    sample.duration:SetTimeFromStart(GetTime(), seconds)
    alerts.SetCountdown(sample, options.visualTimer, options.textTimer)
    sample.root:Show()
end

function alerts.StopSample(view)
    local sample = view.sample
    if not sample or not sample.root:IsShown() then return end
    sample.root:Hide()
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
    local container = CreateFrame("AuraContainer", nil, view.root, "CustomAuraContainerTemplate")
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
    local function addSlot(key, initialize)
        options.initializeFrame = function(aura)
            aura:EnableMouse(false)
            aura:SetAllPoints(view.root)
            initialize(aura)
        end
        container:AddAuraSlot(key, filter, options)
    end
    if view.button then
        addSlot("proc", function(aura)
            glow(rule.stacks and applicationBar(aura, rule.stacks) or aura, aura, view.shared)
        end)
    else
        -- A public event can supply the artwork before, during or after an
        -- aura. Keep its managed text bound throughout those transitions.
        if not rule.split and not rule.stacks then
            view.artEnabled = true
            addSlot("art", function(aura) auraArt(aura, view) end)
        end
        addSlot("proc", function(aura)
            if view.artEnabled == nil then auraArt(aura, view) end
            auraText(view, aura)
        end)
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
    local direct = CreateFrame("Frame", nil, root)
    direct:Hide()
    direct:SetAllPoints()
    local view = { root = root, rule = rule, button = button, direct = direct }
    if button and useAuras and rule.targetGlow then
        -- Only the public button wrapper owns the clock. Each managed slot
        -- controls its own visibility without sharing or exposing aura data.
        view.shared = root:CreateAnimationGroup()
        view.targetContainer = attachAura(view, rule.targetGlow)
    end
    if button then glow(direct, nil, view.shared) else artwork(direct, nil, rule) end
    if useAuras and rule.auras then view.container = attachAura(view, rule) end
    if view.shared then play(view.shared, nil, root) end
    return view
end

-- Plain layers are used for public spell events, reactive abilities and
-- previews. They never query a managed aura button or its descendants.
function alerts.ShowView(view, visible, direct, sample)
    if not visible or (not direct and not view.container) then
        view.root:Hide()
        return
    end
    if sample and view.sample then
        if view.container then view.container:Hide() end
        view.direct:Hide()
        view.root:Show()
        return
    end
    if view.artEnabled ~= nil then
        -- A public glow has no duration. Keep a faint outline underneath
        -- the managed countdown so an event alone still has a visible cue.
        local enabled = not direct or (view.visual ~= nil and view.visual.enabled)
        if enabled ~= view.artEnabled then
            view.container:SetAuraSlotEnabled("art", enabled)
            view.artEnabled = enabled
        end
        view.container:Show()
    elseif view.container and not view.shared then
        view.container:SetShown(not direct)
    end
    view.direct:SetShown(not not direct)
    view.root:Show()
end
