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

local function arc(parent, aura, rule, position, dim)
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

local function artwork(parent, aura, rule, dim)
    if rule.position then
        arc(parent, aura, rule, rule.position, dim)
    else
        arc(parent, aura, rule, "left", dim)
        if not rule.split or not aura then arc(parent, aura, rule, "right", dim) end
    end
end

local function applicationBar(aura, minimum)
    local bar = CreateFrame("StatusBar", nil, aura)
    bar:SetAllPoints()
    bar:SetFillStyle(Enum.StatusBarFillStyle.StandardNoRangeFill)
    aura:SetApplicationBar(bar, { minApplications = minimum, maxApplications = minimum })
    return bar
end

local function auraArt(aura, rule)
    artwork(aura, aura, rule, rule.stacks)
    if rule.split then
        -- One charge keeps the left arc. Only the right arc needs a threshold.
        arc(applicationBar(aura, 2), aura, rule, "right")
    elseif rule.stacks then
        artwork(applicationBar(aura, rule.stacks), aura, rule)
    end
end

local function auraText(view, aura)
    local rule = view.rule
    local text = CreateFrame("Frame", nil, aura)
    text:SetAllPoints()
    text:SetFrameLevel(aura:GetFrameLevel() + 2)
    local timer = text:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    local distance = 148 + (rule.offset or 0)
    if rule.position then
        timer:SetPoint("CENTER", aura, "CENTER", 0, rule.position == "top" and distance or -distance)
    else
        timer:SetPoint("CENTER", aura, "CENTER", -distance, -48)
    end
    aura:SetDurationText(timer, {})
    view.timer = timer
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
            addSlot("art", function(aura) auraArt(aura, rule) end)
        end
        addSlot("proc", function(aura)
            if view.artEnabled == nil then auraArt(aura, rule) end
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
    if view.artEnabled ~= nil and not sample then
        local enabled = not direct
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
