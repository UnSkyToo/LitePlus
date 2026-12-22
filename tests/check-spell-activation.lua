-- Optionally pass the pinned Forever Interface/AddOns directory after the locale.
local secret, noop = dofile("tests/support/common.lua")
local mock = dofile("tests/support/frames.lua")
local clock = dofile("tests/support/timers.lua")
local loadAddon = dofile("tests/support/load.lua")
local methods, fire = mock.methods, mock.fire
local ui = arg[2]
local loopAtlas = "UI-HUD-ActionBar-Proc-Loop-Flipbook"
local startAtlas = "UI-HUD-ActionBar-Proc-Start-Flipbook"
local class, combat, restricted, secure, missing, enemy
local auras, actions, native, usable, cooldowns, known, log, buttons, containers
local messages = print
function print(message) log[#log + 1] = message end
function GetLocale() return arg[1] or "zhCN" end
function UnitClass() return class, class end
function UnitCanAttack() return enemy end
function UnitIsDeadOrGhost() return false end
function InCombatLockdown() return combat end
C_CVar = { GetCVarBool = function() return true end }
function GetActionInfo(slot) return unpack(actions[slot] or {}) end
UIErrorsFrame = { AddMessage = noop }
SlashCmdList = {}
EventUtil = { ContinueOnPlayerLogin = function(callback) callback() end }
local callbacks = {}
EventRegistry = {}
function EventRegistry:RegisterCallback(event, callback, owner)
    assert(not callbacks[event])
    callbacks[event] = { callback, owner }
end
function EventRegistry:UnregisterCallback(event, owner)
    local entry = callbacks[event]
    if entry and entry[2] == owner then callbacks[event] = nil end
end
function EventRegistry:TriggerEvent(event)
    local entry = callbacks[event]
    if entry then entry[1](entry[2]) end
end
C_AddOns = { LoadAddOn = function(name)
    assert(name == "Blizzard_AuraContainer" and not combat and not restricted)
    return not missing
end }
C_Secrets = { ShouldAurasBeSecret = function() return restricted end }
local publicSpells = {}
function C_Secrets.ShouldSpellAuraBeSecret(id) return restricted and not publicSpells[id] end
C_UnitAuras = { GetUnitAuraBySpellID = function(unit, id)
    assert(not C_Secrets.ShouldSpellAuraBeSecret(id), "queried a restricted aura")
    local stacks = auras[unit][id]
    if stacks then
        return { isHelpful = unit == "player", isHarmful = unit == "target", applications = stacks }
    end
end }
C_SpellActivationOverlay = { IsSpellOverlayed = function(id) assert(id ~= secret); return native[id] or false end }
C_SpellBook = { IsSpellKnown = function(id) return known[id] or false end }
local names = { [5144] = 5143, [1240047] = 1312002, [12505] = 11366, [7887] = 7384 }
local nameReads = 0
C_Spell = {
    GetSpellName = function(id)
        assert(type(id) == "number")
        nameReads = nameReads + 1
        return GetLocale() .. (names[id] or id)
    end,
    GetSpellIDForSpellIdentifier = function(name)
        local id = tonumber(name:match("%d+"))
        return id == 7384 and 7887 or id
    end,
    IsSpellUsable = function(id) return usable[id] or false end,
    GetSpellCooldown = function(id)
        return cooldowns[id] or { isEnabled = true, isActive = false, startTime = secret, duration = secret }
    end,
}
Enum.StatusBarFillStyle = { StandardNoRangeFill = 1, Center = 2 }
Enum.StatusBarInterpolation = { Immediate = 0 }
Enum.StatusBarTimerDirection = { RemainingTime = 1 }
Enum.LuaCurveType = { Linear = 0 }
C_CurveUtil = { CreateCurve = function()
    return {
        SetType = function(_, kind) assert(kind == Enum.LuaCurveType.Linear) end,
        AddPoint = function(self, x, y) self[x] = y end,
    }
end }
local demoBinding
C_DurationUtil = {
    CreateDuration = function()
        return {
            SetTimeFromStart = function(self, start, seconds) self.expires = start + seconds end,
            SetTimeFromEnd = function(self, finish) self.expires, self.remaining = finish, nil end,
            SetTimeSpan = function(self, start, finish)
                self.expires, self.remaining = finish > start and finish or nil, nil
            end,
            IsZero = function(self)
                if self.remaining == secret and not secure then return secret end
                return not self.expires or self.remaining == false
            end,
            EvaluateRemainingDuration = function(self, curve)
                assert(curve[0] == 0 and curve[0.1] == 1)
                if self.remaining == secret then return secret end
                local left = self.remaining or ((self.expires or 0) - GetTime())
                return math.max(0, math.min(1, left / 0.1))
            end,
        }
    end,
    CreateDurationTextBinding = function()
        local binding = { SetToDefaults = noop, SetFormatter = noop, SetEnabled = methods.SetEnabled,
            SetDuration = function(self, duration)
                self.duration = duration
                self.updates = (self.updates or 0) + 1
            end,
            SetFontString = function(self, text)
                self.text = text
                if text.parent.strata == "DIALOG" then demoBinding = self end
            end }
        return binding
    end,
}
AuraContainerInbound = { GetDefaultAuraDurationFormatter = function() return {} end }
AuraContainerSortMethod = { ExpirationOnly = 5 }
AuraContainerSortDirection = { Reverse = 1 }

local function identity(v) return v end
local function mix(target, source)
    for key, value in pairs(source) do target[key] = value end
    return target
end

-- The optional replay runs Blizzard's own argument checks, filter, slot setup,
-- animation validation, stack thresholds and show/hide handling.
if ui then
    function CreateFromMixins(...)
        local result = {}
        for i = 1, select("#", ...) do mix(result, select(i, ...) or {}) end
        return result
    end
    function mapvalues(fn, ...) for i = 1, select("#", ...) do fn((select(i, ...))) end end
    assertf, MergeTable, securecopy = assert, mix, identity
    function secretwrap(...) return ... end
    CreateSecureDelegate, GetForbiddenObjectTable = identity, identity
    function UnitIsPlayerControlledOrGroupMember(unit) return unit == "player" end
    function UnitCanAssist() return false end
    Enum.SecrecyLevel = { NeverSecret = 0, ContextuallySecret = 1 }
    C_Secrets.GetSpellAuraSecrecy = function() return 1 end
    Enum.CustomAuraButtonUpdateMode = { Assignment = 1, Update = 2 }
    Enum.SecretAspect, Enum.ForbiddenAspect = {}, {}
    EnumUtil = { IsValid = function(t, value) return t.ExpirationOnly == value or t.Reverse == value end }
    AnchorUtil, TimerUtil = {}, { CreateTimedSignalCallbackMap = function()
        return { CancelSignal = noop, RegisterCallback = noop }
    end }
    AuraContainerItemEnchantmentSortMethod = { Slot = 1, Duration = 2 }
    AuraContainerAuraDataType = { Aura = 1 }
    setmetatable(AuraContainerSortMethod, { __index = function(_, name) return name end })
    AuraUtil = { ExpirationOnlyAuraCompare = noop, IsValidFilterString = function(filter)
        return filter == "HELPFUL" or filter == "HARMFUL" or filter == "HARMFUL|PLAYER"
    end }
    CustomAuraContainerSlotDefaultOptions = {}
    C_AuraContainerUtil = { ProcessCustomAuraButtonApplicationBarOptions = identity,
        ProcessCustomAuraButtonApplicationCountOptions = identity,
        ProcessCustomAuraButtonDurationBarOptions = identity,
        ProcessCustomAuraButtonDurationTextOptions = identity }
    bit = { lshift = function(value, shift) return value * 2 ^ shift end }
    Flags_CreateMask, Flags_CreateMaskFromTable = noop, noop
    Enum.OnUpdateMode = { RunWhenVisibleOnce = 1 }
    -- The replay has one dirty phase, which assigns the simulated aura data.
    function CreateFlags()
        return {
            Set = function(self, flag) self[flag] = true end,
            Clear = function(self, flag) self[flag] = nil end,
            IsSet = function(self, flag) return self[flag] end,
            IsAnySet = function(self) return self[1] == true end,
        }
    end
    local private = {}
    dofile(ui .. "/Blizzard_SharedXML/RegionUtil.lua")
    dofile(ui .. "/Blizzard_SharedXML/MixinUtil.lua")
    for _, file in ipairs({ "AuraButton", "AuraContainerUtil", "AuraContainerSlots", "ManagedAuraContainer",
        "CustomAuraButton", "CustomAuraContainer" }) do
        assert(loadfile(ui .. "/Blizzard_AuraContainer/Blizzard_" .. file .. ".lua"))("Blizzard_AuraContainer", private)
    end
    local layout = assert(io.open(ui .. "/Blizzard_AuraContainer/Blizzard_CustomAuraContainer.xml"))
    assert(layout:read("*a"):find('<OnUpdate method="OnUpdate"', 1, true))
    layout:close()
    dofile(ui .. "/Blizzard_ActionBarController/ActionBarController.lua")
    dofile(ui .. "/Blizzard_ActionBar/Shared/MultiActionBars.lua")
    dofile(ui .. "/Blizzard_StatusTrackingBar/Shared/StatusTrackingManager.lua")
    dofile(ui .. "/Blizzard_PlayerSpells/Blizzard_PlayerSpellsFrame.lua")
    tInvert = function() return {} end
    dofile(ui .. "/Blizzard_ActionBar/Shared/ActionBar.lua")
    dofile(ui .. "/Blizzard_ActionBar/Shared/ActionButtonUtil.lua")
    dofile(ui .. "/Blizzard_QuickKeybind/QuickKeybind.lua")
    dofile(ui .. "/Blizzard_ProfessionsBook/Blizzard_ProfessionsBook.lua")

    -- Use the pinned template's actual completion callback without installing
    -- the client manager's global action bar callbacks in this mock.
    local path = ui .. "/Blizzard_ActionBar/Shared/ActionButtonSpellAlerts"
    local env = { EnumUtil = { MakeEnum = function() return {} end },
        EventRegistry = { RegisterCallback = noop }, CVarCallbackRegistry = { RegisterCallback = noop } }
    setfenv(assert(loadfile(path .. ".lua")), env)()
    ActionButtonSpellAlertMixin = assert(env.ActionButtonSpellAlertMixin)
    local xml = assert(io.open(path .. ".xml"))
    local template = xml:read("*a")
    xml:close()
    assert(template:find(startAtlas, 1, true) and template:find(loopAtlas, 1, true))
    assert(template:find('childKey="ProcStartFlipbook" duration="0.7"', 1, true))
    C_XMLUtil = { GetTemplateInfo = function(name)
        if template:find('name="' .. name .. '"', 1, true) then return { type = "Frame" } end
    end }
end

function CreateFrame(kind, name, parent, template)
    assert(not combat and not restricted, "allocated a frame while locked")
    assert(not (parent and parent.protected), "parented to an action button")
    local frame = mock.create(kind, name, parent, template)
    frame.kind = kind
    if template == "ActionButtonSpellAlertTemplate" then
        assert(ui and parent.parent == UIParent and not parent.protected)
        frame:Hide()
        frame.ProcStartFlipbook, frame.ProcLoopFlipbook = frame:CreateTexture(), frame:CreateTexture()
        frame.ProcStartFlipbook:SetAtlas(startAtlas)
        frame.ProcLoopFlipbook:SetAtlas(loopAtlas)
        frame.ProcStartAnim, frame.ProcLoop = frame:CreateAnimationGroup(), frame:CreateAnimationGroup()
        frame.ProcStartFlipbook.flip = { parent = frame.ProcStartAnim, duration = 0.7 }
        frame.ProcLoopFlipbook.flip = { parent = frame.ProcLoop, duration = 1 }
        ActionButtonSpellAlertMixin.OnLoad(frame)
    elseif kind == "AuraContainer" then
        assert(template == "CustomAuraContainerTemplate")
        frame.slots = {}
        containers[#containers + 1] = frame
        if ui then
            mix(frame, CustomAuraContainerSharedMixin)
            frame.UpdateAllAuras = methods.UpdateAllAuras
            frame.SetAuraSlotEnabled = methods.SetAuraSlotEnabled
            mix(frame, DirtyPhaseMixin)
            frame.OnDirtyChanged = CustomAuraContainerPrivateMixin.OnDirtyChanged
            frame.InitializeAuraSlotFrame = CustomAuraContainerPrivateMixin.InitializeAuraSlotFrame
            frame.UpdateAuraSlotFrame = CustomAuraContainerPrivateMixin.UpdateAuraSlotFrame
            frame.ClearAuraSlotFrame = CustomAuraContainerPrivateMixin.ClearAuraSlotFrame
            frame:InitDirtyPhases()
            frame:SetDirtyPhases({ { flag = 1, handler = function() frame:ApplySlots() end } })
            frame:SetScript("OnUpdate", CustomAuraContainerPrivateMixin.OnUpdate)
            frame.editModePreviewEnabled = false
            frame.auraSlotManager = CreateFromMixins(AuraContainerAuraSlotManagerMixin)
            frame.auraSlotManager:Init(frame)
        end
    end
    return frame
end

local setShown = methods.SetShown
function methods:SetShown(value)
    assert(not self.protected and (not self.managed or secure or not restricted))
    setShown(self, value)
end
function methods:IsVisible()
    return self.shown and (not self.parent or self.parent:IsVisible())
end
function methods:GetFrameLevel() return 42 end
function methods:SetFrameStrata(strata) self.strata = strata end
function methods:GetEffectiveAlpha() return 1 end
function methods:GetEffectiveScale() return self.scale or 1 end
function methods:GetSize() return self.width, self.height end
function methods:GetCenter() return self.x, self.y or 40 end
function methods:SetPoint(_, anchor, _, x, y)
    assert(not (anchor and anchor.protected))
    self.x, self.y = x, y
end
function methods:SetScale(scale, y)
    if self.animationType == "Scale" then assert(scale == y, "pulse distorted the alert") end
    self.scale = scale
end
function methods:SetOrigin(point, x, y)
    assert(point == "CENTER" and x == 0 and y == 0)
end
function methods:SetAlpha(alpha) self.alpha = alpha end
function methods:SetAlphaFromBoolean(value, yes, no)
    assert(self.kind == "Frame" and self:GetParent().strata == "LOW")
    if value == secret then
        assert(no == secret, "secret duration result did not reach the widget")
        self.alpha = secret
    else
        self.alpha = value and yes or no
    end
end
function methods:SetUnit(unit) self.unit = unit end
function methods:SetAtlas(atlas) self.atlas = atlas end
function methods:SetBlendMode(mode) self.blend = mode end
function methods:SetTexture(texture, horizontal, vertical, filter)
    self.texture = texture
    if self.kind == "MaskTexture" then
        assert(horizontal == "CLAMP" and vertical == horizontal and filter == "LINEAR")
    end
    return true
end
function methods:SetAllPoints(anchor) self.anchor = anchor or self.parent end
function methods:CreateMaskTexture() return CreateFrame("MaskTexture", nil, self) end
function methods:AddMaskTexture(mask)
    assert(not combat and not restricted and not self.mask and mask.parent == self.parent)
    self.mask = mask
end
function methods:RemoveMaskTexture(mask)
    assert(not combat and not restricted and self.mask == mask)
    self.mask = nil
end
function methods:SetStatusBarTexture(texture)
    self.fill = self:CreateTexture()
    return self.fill:SetTexture(texture)
end
function methods:GetStatusBarTexture() return self.fill end
function methods:SetStatusBarColor(_, _, _, alpha) assert(alpha == 0) end
function methods:SetOrientation(orientation) self.orientation = orientation end
function methods:SetFillStyle(style) self.style = style end
function methods:SetTimerDuration(duration, _, direction)
    assert(direction == Enum.StatusBarTimerDirection.RemainingTime and self.style == Enum.StatusBarFillStyle.Center)
    self.duration = duration
    self.updates = (self.updates or 0) + 1
end
function methods:GetTimerDuration()
    assert(not combat and not restricted, "queried a managed bar in combat")
    return self.duration
end
function methods:CreateAnimationGroup()
    local group = CreateFrame("AnimationGroup", nil, self)
    group.animations = {}
    return group
end
function methods:CreateAnimation(kind)
    local animation = CreateFrame("Animation", nil, self)
    animation.animationType = kind
    self.animations[#self.animations + 1] = animation
    return animation
end
function methods:GetAnimations() return unpack(self.animations) end
function methods:SetTarget(target)
    self.target = target
    if self.animationType == "FlipBook" then target.flip = self end
    if self.animationType == "Scale" then target.pulse = self.parent end
    if self.animationType == "Alpha" and not target.atlas then
        assert(target.kind == "AuraButton" or target.strata == "DIALOG")
        target.fade = self.parent
    end
    return true
end
function methods:GetTarget() return self.target end
function methods:IsForbidden() return false end
function methods:IsAnchoringRestricted() return false end
function methods:IsAnchoringSecret() return false end
function methods:IsObjectType(kind)
    return self.kind == kind or (kind == "Region" and (self.kind == "Texture" or self.kind == "AuraButton"))
end
function methods:GetDebugName() return self.kind end
function methods:Play()
    self.playing = true
    self.starts = (self.starts or 0) + 1
end
function methods:Finish()
    assert(self.playing)
    self.playing = false
    if self.scripts.OnFinished then self.scripts.OnFinished(self) end
end
function methods:Stop() self.playing = false end
function methods:GetAuraDuration()
    self.clock = self.clock or C_DurationUtil.CreateDuration()
    return self.clock
end
function methods:SetStartDelay(delay) self.delay = delay end
function methods:SetFromAlpha(alpha) self.from = alpha end
function methods:SetToAlpha(alpha) self.to = alpha end
function methods:SetToFinalAlpha(value) self.finalAlpha = value end
function methods:SetLooping(value) self.loop = value end
function methods:SetDuration(value) self.duration = value end
function methods:SetOrder(value) self.order = value end
function methods:SetSmoothing(value) self.smoothing = value end
function methods:SetFlipBookRows(value) self.rows = value end
function methods:SetFlipBookColumns(value) self.columns = value end
function methods:SetFlipBookFrames(value) self.frames = value end
for _, method in ipairs({ "SetFrameLevel", "SetEditModePreviewEnabled",
    "SetMinMaxValues", "SetValue", "AddForbiddenAspects", "AddSecretAspect",
    "UpdateEventRegistrations", "AddAuraShownAnimation" }) do methods[method] = noop end

function methods:SetApplicationBar(bar, options)
    self.bar, self.threshold = bar, options.minApplications
end
function methods:SetDurationText(font) self.timer = font end
function methods:ClearDurationText() self.timer = nil end
function methods:SetDurationBar(bar, options)
    self.durationBar = { element = bar, options = options }
    bar:SetTimerDuration(self:GetAuraDuration(), nil, options.direction)
end
function methods:ClearDurationBar() self.durationBar = nil end
function methods:SetApplicationCount(font) self.stackCount = font end
function methods:GetAuraSlot(key) return self.slots[key] end
function methods:HasAuraSlot(key) return self.slots[key] ~= nil end
function methods:SetAuraSlotEnabled(key, enabled)
    if ui then
        secure = true
        CustomAuraContainerSharedMixin.SetAuraSlotEnabled(self, key, enabled)
        secure = false
    else
        self.slots[key].enabled = enabled
        self:UpdateAllAuras()
    end
end
methods.OnAuraSlotsChanged = noop
function methods:CreateAuraSlotFrame(options)
    local aura = CreateFrame("AuraButton", nil, self)
    aura.managed = true
    if ui then
        mix(aura, CustomAuraButtonPrivateMixin)
        aura:OnLoad_Intrinsic()
    end
    options.initializeFrame(aura)
    aura:Hide()
    return aura
end
function methods:RegisterAuraSlot(key, description)
    assert(not self.slots[key])
    description.enabled = true
    if ui then
        mix(description, AuraContainerAuraSlotMixin)
        description.dirtyAuraInstanceIDs = {}
        description.candidates = { Clear = function() description.preferred = nil end }
        description.GetPreferredAuraData = function(slot) return slot.preferred end
    end
    self.slots[key] = description
end
function methods:AddAuraSlot(key, filter, options)
    self:RegisterAuraSlot(key, { auraFrame = self:CreateAuraSlotFrame(options),
        candidateFilters = options.candidateFilters, filterString = filter })
end
local function applySlot(self, slot)
    local aura, data = slot.auraFrame
    for id, count in pairs(auras[self.unit]) do
        local candidate = { spellId = id, auraInstanceID = id, duration = 5, expirationTime = GetTime() + 5,
            applications = count, isHelpful = self.unit == "player",
            isHarmful = self.unit == "target" }
        if ui and AuraContainerUtil.DoesAuraPassCandidateFilters(self.unit, candidate, slot.candidateFilters)
            or not ui and slot.candidateFilters.includeSpellIDs[id] then data = candidate end
    end
    if not slot.enabled then data = nil end
    secure = true
    if ui then
        slot.preferred = data
        if data then slot.dirtyAuraInstanceIDs[data.auraInstanceID] = true end
        self.auraSlotManager:RefreshAuraSlot(slot, self.unit)
    else
        aura:SetShown(data ~= nil)
        if aura.bar then aura.bar:SetShown(data and data.applications >= aura.threshold) end
        if data then aura:GetAuraDuration():SetTimeFromEnd(data.expirationTime)
        else aura:GetAuraDuration():SetTimeSpan(0, 0) end
        if aura.durationBar then
            aura.durationBar.element:SetTimerDuration(aura:GetAuraDuration(), nil, aura.durationBar.options.direction)
        end
    end
    secure = false
end
local targetUpdates = 0
function methods:SetOnUpdateMode(mode)
    assert(mode == Enum.OnUpdateMode.RunWhenVisibleOnce)
    self.scheduled = true
end
function methods:ApplySlots()
    for _, slot in pairs(self.slots) do applySlot(self, slot) end
end
function methods:UpdateAllAuras()
    if self.unit == "target" then targetUpdates = targetUpdates + 1 end
    if not ui then return self:ApplySlots() end
    self:MarkDirty(1)
    assert(self.scheduled, "missing native aura update")
    self.scheduled = nil
    self:GetScript("OnUpdate")(self, 0.016)
    assert(not self:IsDirty(), "native aura update did not process its dirty phase")
end
local function sync()
    for _, container in ipairs(containers) do container:UpdateAllAuras() end
end
local function aura(id, count, unit)
    auras[unit or "player"][id] = count
    sync()
    fire("UNIT_AURA", unit or "player")
end

local function count(art, x, y)
    local n = 0
    for _, frame in ipairs(mock.frames) do
        if frame:IsVisible() and ((art and frame.texture == art) or (not art and frame.atlas == loopAtlas)) then
            local root, covered = frame, false
            while root.parent ~= UIParent do
                root = assert(root.parent)
                -- A transparent button container stays registered while
                -- Blizzard owns this slot, but paints no second border.
                if not art and root.kind == "AuraContainer" and root.alpha == 0 then covered = true end
            end
            if not covered and (not x or x == root.x) and (not y or y == root.y) then n = n + 1 end
        end
    end
    return n
end

-- Check the actual alpha ramp used by the client, including the texels that
-- CLAMP repeats outside the shrinking fill. Both files are 32-bit raw TGA.
local function checkMaskFile(path, orientation)
    local relative = assert(path:match("^Interface\\AddOns\\LitePlus\\(Media\\.+%.tga)$"))
    local file = assert(io.open(relative:gsub("\\", "/"), "rb"))
    local bytes = file:read("*a")
    file:close()
    local width, height = bytes:byte(13), bytes:byte(15)
    assert(bytes:byte(3) == 2 and bytes:byte(17) == 32 and #bytes == 18 + width * height * 4)
    assert((width > height) == (orientation == "HORIZONTAL"))
    local length, step = math.max(width, height), width > height and 1 or width
    local function alpha(i) return bytes:byte(22 + 4 * i * step) end
    assert(alpha(0) == 64 and alpha(length - 1) == 64 and alpha(length / 2) == 255)
    assert(alpha(0) < alpha(3) and alpha(3) < alpha(length / 2) and alpha(3) == alpha(length - 4))
end

local function checkPulse(texture)
    local group = assert(texture.pulse, "a visible layer is missing its pulse")
    local grow, shrink
    for _, anim in ipairs(group.animations) do
        if anim.target == texture then
            if anim.order == 1 then grow = anim elseif anim.order == 2 then shrink = anim end
        end
    end
    assert(group.loop == "REPEAT" and grow and shrink)
    assert(grow.scale == 1.08 and math.abs(grow.scale * shrink.scale - 1) < 0.00001)
    assert(grow.duration == 0.5 and shrink.duration == 0.5)
    assert(grow.smoothing == "IN_OUT" and shrink.smoothing == "IN_OUT")
    if ui or group.parent.kind ~= "AuraButton" then assert(group.playing) end
    return group
end

local function checkMasks(art, orientation, expected, backdrop)
    local masked, unmasked = 0, 0
    local fill, pulse
    for _, texture in ipairs(mock.frames) do
        if texture.texture == art and texture:IsVisible() then
            local group = checkPulse(texture)
            assert(not pulse or pulse == group, "alert layers use independent pulse clocks")
            pulse = group
            if texture.mask then
                masked = masked + 1
                checkMaskFile(texture.mask.texture, orientation)
                local anchor = texture.mask.anchor
                assert(anchor.parent.fill == anchor and anchor.parent.orientation == orientation)
                assert(anchor.parent.duration and (not fill or anchor == fill), "arcs must share the same clock")
                fill = anchor
            else
                unmasked = unmasked + 1
                if expected > 0 then assert(texture.parent.alpha < 0.5, "event obscured the managed countdown") end
            end
        end
    end
    assert(masked == expected and unmasked == (backdrop or 0), "wrong number of masks for " .. art)
    return fill and fill.parent.duration, fill and fill.parent, pulse
end

-- Count the actual source textures, then verify that every visible one is
-- rendered at the same size and phase by a single running animation group.
local function checkLance(x, sources, previous)
    local group, n = nil, 0
    for _, texture in ipairs(mock.frames) do
        if texture.atlas == loopAtlas and texture:IsVisible() then
            local root = texture
            while root.parent ~= UIParent do root = assert(root.parent) end
            if root.x == x then
                n = n + 1
                assert(texture.atlas == "UI-HUD-ActionBar-Proc-Loop-Flipbook" and texture.blend == "ALPHAKEY")
                local flip = assert(texture.flip)
                assert(flip.rows == 6 and flip.columns == 5 and flip.frames == 30)
                assert(flip.order == 1 and flip.duration == 1)
                group = group or flip.parent
                assert(group == flip.parent and group.parent == root and root.width > 36)
                assert(group.playing and group.loop == "REPEAT")
            end
        end
    end
    assert(n == sources, "unexpected number of visible Ice Lance sources")
    if previous then
        assert(group == previous and group.starts == previous.initialStarts, "second proc restarted Ice Lance")
    elseif group then
        group.initialStarts = group.starts
    end
    return group
end
local function start(token, spells, saved, unavailable)
    class, combat, restricted, missing, enemy = token, false, false, unavailable, true
    -- Each run has a new UIParent. Don't send events to earlier scenarios.
    wipe(mock.frames)
    wipe(publicSpells)
    auras, actions, native, usable, cooldowns, known = { player = {}, target = {} }, {}, {}, {}, {}, {}
    log, buttons, containers = {}, {}, {}
    UIParent = CreateFrame("Frame")
    MainActionBar = { actionButtons = buttons }
    MultiBarBottomLeft = { actionButtons = {} }
    SpellActivationOverlayFrame = CreateFrame("Frame")
    SpellActivationOverlayFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_SHOW")
    for i, spell in ipairs(spells) do
        local button = CreateFrame("CheckButton", nil, UIParent)
        button.protected, button.action, button.x = true, i, i * 100
        button:SetSize(36, 36)
        buttons[i], actions[i], known[spell] = button, { "spell", spell }, true
    end
    local ns = {}
    loadAddon(ns, "Locales", "Rules", "Display", "Buttons", "SpellActivation")
    local alerts = ns.SpellAlerts
    alerts.Initialize(saved or {})
    sync()
    return alerts
end
local function stop(alerts)
    combat, restricted = false, false
    alerts.SetOption("overlays", false)
    alerts.SetOption("buttons", false)
    assert(not next(callbacks), "left an action bar callback registered")
    clock.advance()
    assert(count() == 0)
    for _, container in ipairs(containers) do assert(not container:IsVisible()) end
    local size = #mock.frames
    fire("SPELLS_CHANGED")
    clock.advance()
    assert(size == #mock.frames)
end

-- Find the burst actually attached to a button. Never count the hidden
-- start atlas as a second copy of its looping border.
local function buttonBurst(x, managed)
    for _, texture in ipairs(mock.frames) do
        if texture.atlas == startAtlas then
            local root = texture.parent
            while root.parent and root.parent ~= UIParent do root = root.parent end
            if root.parent == UIParent and root.x == x and (texture.parent.kind == "AuraButton") == managed then
                local flip = texture.flip
                assert(flip.duration == 0.7 and not flip.parent.loop)
                if managed or not ui then
                    assert(flip.frames == 30 and flip.rows == 6 and flip.columns == 5)
                    assert(texture.alpha == 0 and not flip.parent.scripts.OnFinished)
                    local _, show, cover = flip.parent:GetAnimations()
                    assert(show.target == texture and show.from == 1 and show.to == 1 and show.duration == 0.7)
                    if managed then
                        assert(cover.target.atlas == loopAtlas and cover.from == 0 and cover.to == 0)
                        assert(cover.duration == 0.7 and cover.order == flip.order)
                    end
                else
                    assert(texture.parent.template == "ActionButtonSpellAlertTemplate")
                end
                return flip.parent, root
            end
        end
    end
    error("Missing burst at " .. x)
end

local function burstReplay()
    local alerts = start("WARRIOR", { 7887 })
    local birth, root = buttonBurst(100, false)
    assert(not birth.starts)
    buttons[1].scale = 0.75
    fire("UI_SCALE_CHANGED")
    clock.advance(0)
    assert(root.scale == 0.75 and not birth.starts)
    combat, restricted = true, true
    usable[7887] = true
    fire("SPELL_UPDATE_USABLE")
    assert(birth.playing and birth.starts == 1)
    fire("ACTIONBAR_PAGE_CHANGED")
    fire("SPELL_UPDATE_USABLE")
    clock.advance(0.35)
    assert(birth.starts == 1 and count() == 1)
    birth:Finish()
    if ui then
        local template = birth.parent
        assert(template.ProcLoop.playing)
        template.scripts.OnHide(template) -- parent hidden by Alt+Z
        assert(not template.ProcLoop.playing)
        EventRegistry:TriggerEvent("UI.TopLevelParentShown")
        clock.advance(0)
        assert(template.ProcLoop.playing and birth.starts == 1 and template.ProcStartFlipbook.alpha == 0)
    end
    usable[7887] = false
    fire("SPELL_UPDATE_USABLE")
    if ui then assert(not birth.parent.ProcLoop.playing) end
    assert(count() == 0)
    usable[7887] = true
    fire("SPELL_UPDATE_USABLE")
    assert(birth.starts == 2)
    usable[7887] = false
    fire("SPELL_UPDATE_USABLE")
    assert(not birth.playing and count() == 0, "early end left a burst behind")
    combat, restricted = false, false
    alerts.Preview()
    assert(birth.starts == 3)
    clock.advance(5)
    assert(not birth.playing and count() == 0)
    stop(alerts)

    alerts = start("MAGE", { 5143 })
    local managed = buttonBurst(100, true)
    local public = buttonBurst(100, false)
    combat, restricted = true, true
    aura(400589, 0)
    aura(400589, 0)
    assert(not public.starts and count() == 1)
    if ui then assert(managed.playing and managed.starts == 1, "refresh replayed the birth") end
    local container = managed.parent.parent
    native[5143] = true
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5143)
    assert(container:IsVisible() and container.alpha == 0 and count() == 0)
    native[5143] = false
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5143)
    assert(container:IsVisible() and container.alpha == 1 and count() == 1)
    assert(not public.starts and (not ui or managed.starts == 1))
    aura(400589, nil)
    assert(not managed.playing and count() == 0)
    native[5143] = true
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5143)
    assert(not public.starts and count() == 0, "duplicate native burst")
    native[5143] = false
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5143)
    publicSpells[400589] = true -- The client can confirm there is no matching aura.
    fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400589)
    assert(public.playing and public.starts == 1)
    fire("SPELL_ACTIVATION_OVERLAY_HIDE", 400589)
    assert(not public.playing)
    stop(alerts)
end
burstReplay()

local function lateSignalReplay(readable, event, id)
    local alerts = start("MAGE", { 5143, 5144 })
    local public = buttonBurst(200, false)
    local managed = buttonBurst(200, true)
    combat, restricted = true, true
    publicSpells[400589] = readable
    aura(400589, 0)
    clock.advance(0.8)
    if ui then
        assert(managed.starts == 1)
        managed:Finish()
    end
    fire(event, id)
    assert(not public.starts, "a late native event replayed the burst on a second spell rank")
    assert(count(nil, 200) == 1 and (not ui or managed.starts == 1))
    stop(alerts)
end
for _, readable in ipairs({ true, false }) do
    lateSignalReplay(readable, "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5143)
    lateSignalReplay(readable, "SPELL_ACTIVATION_OVERLAY_SHOW", 400589)
end

-- The aura may already be queryable before Blizzard updates the slot.
-- Count the actually visible intro, including its container's alpha.
local function overlappingIntroReplay(order, eventEndsFirst)
    local alerts = start("MAGE", { 5143 })
    local public, managed = buttonBurst(100, false), buttonBurst(100, true)
    local container = managed.parent.parent
    combat, restricted = true, true
    publicSpells[400589] = true
    if order == "before slot" then auras.player[400589] = 0 end
    if order ~= "after slot" then fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400589) end
    aura(400589, 0)
    if order == "after slot" then fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400589) end
    local shown = public.playing and public.parent:IsVisible() and 1 or 0
    if managed.playing and container:IsVisible() and container.alpha ~= 0 then shown = shown + 1 end
    assert(shown == 1 and count() == 1, "overlapping sources lost or doubled the visible intro")
    clock.advance(0.8)
    if public.playing then public:Finish() end
    if managed.playing then managed:Finish() end
    local function endEvent() fire("SPELL_ACTIVATION_OVERLAY_HIDE", 400589) end
    if eventEndsFirst then endEvent() else aura(400589, nil) end
    assert(count() == 1 and not public.playing and not managed.playing, "handoff restarted the intro")
    if eventEndsFirst then aura(400589, nil) else endEvent() end
    assert(count() == 0)
    stop(alerts)
end

-- End the public alert after its own intro but in the middle of a later
-- aura's intro. Waiting for both animations to finish would mask a replay.
local function staggeredIntroReplay()
    local alerts = start("MAGE", { 5143 })
    local public, managed = buttonBurst(100, false), buttonBurst(100, true)
    combat, restricted = true, true
    publicSpells[400589] = true
    fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400589)
    assert(public.playing and public.starts == 1)
    clock.advance(0.5)
    aura(400589, 0)
    clock.advance(0.2)
    public:Finish()
    assert(public.parent.ProcLoop.playing)
    clock.advance(0.1)
    fire("SPELL_ACTIVATION_OVERLAY_HIDE", 400589)
    assert(count() == 1 and not public.playing and not managed.playing, "handoff exposed a second intro")
    clock.advance(0.4)
    aura(400589, 0)
    assert(count() == 1 and not managed.starts)
    aura(400589, nil)
    assert(count() == 0)
    aura(400589, 0)
    assert(managed.starts == 1 and managed.playing, "fresh aura failed to re-arm")
    stop(alerts)
end

local function restoreUIReplay(readable)
    local alerts = start("MAGE", { 5143 })
    local public, managed = buttonBurst(100, false), buttonBurst(100, true)
    local container = managed.parent.parent
    dofile(ui .. "/Blizzard_UIParent/UIParent.lua")
    combat, restricted = true, true
    publicSpells[400589] = readable
    aura(400589, 0)
    clock.advance(1)
    managed:Finish()
    for _ = 1, 2 do
        UIParent:Hide()
        assert(count() == 0)
        clock.advance(0.25)
        UIParent:Show()
        -- OnShow requests a full rebuild before the next visible frame.
        secure = true
        for _, slot in pairs(container.slots) do
            container.auraSlotManager:ResetFrameAssignmentForSlot(slot)
        end
        secure = false
        container:UpdateAllAuras()
        clock.advance(0)
        assert(managed.starts == 1 and not public.starts and count() == 1, "Alt+Z replayed an existing intro")
    end
    aura(400589, nil)
    assert(count() == 0)
    if not readable then
        aura(400589, 0)
        assert(count() == 1 and managed.starts == 1, "unconfirmed reset replayed an intro")
        aura(400589, nil)
        combat, restricted = false, false
        fire("ADDON_RESTRICTION_STATE_CHANGED")
        clock.advance(0)
    end
    aura(400589, 0)
    assert(managed.starts == 2 and count() == 1, "confirmed expiry did not re-arm the intro")
    stop(alerts)
end

local function activePageReplay()
    local alerts = start("MAGE", { 5143 })
    local managed = buttonBurst(100, true)
    local container = managed.parent.parent
    local slot = container.slots.proc
    combat, restricted = true, true
    aura(400589, 0)
    managed:Finish()
    assert(slot:HasAssignedAura())
    local function page(action)
        buttons[1].action = action
        fire("ACTIONBAR_PAGE_CHANGED")
        clock.advance(0)
    end
    page(2)
    assert(count() == 0)
    local hidden = not container:IsVisible()
    page(1)
    if hidden then
        -- The native OnShow requests a full rebuild, including a slot reset.
        secure = true
        container.auraSlotManager:ResetFrameAssignmentForSlot(slot)
        secure = false
        container:UpdateAllAuras()
    end
    assert(count() == 1 and managed.starts == 1, "paging replayed an existing aura's intro")
    page(2)
    aura(400589, nil)
    page(1)
    assert(count() == 0, "the proc expired while the spell was off the bar")
    aura(400589, 0)
    assert(count() == 1 and managed.starts == 2)
    stop(alerts)
end

if ui then
    staggeredIntroReplay()
    restoreUIReplay(true)
    restoreUIReplay(false)
    for _, order in ipairs({ "before data", "before slot", "after slot" }) do
        overlappingIntroReplay(order, true)
        overlappingIntroReplay(order, false)
    end
    activePageReplay()
end

local function revealLanceAuras(alerts, unit)
    for _, rule in ipairs(alerts.GetRules("MAGE")) do
        if rule.targetGlow then
            local source = unit == "player" and rule or rule.targetGlow
            for _, id in ipairs(source.auras) do publicSpells[id] = true end
        end
    end
end

local function lanceBurstReplay()
    local alerts = start("MAGE", { 1240047 })
    local birth, root = buttonBurst(100, false)
    for _, texture in ipairs(mock.frames) do
        if texture.atlas == startAtlas and texture.parent.kind == "AuraButton" then
            assert(texture.parent.parent.parent ~= root, "an Ice Lance aura slot has its own burst")
        end
    end
    combat, restricted = true, true
    -- With no public signal each slot may paint its loop but neither can
    -- claim to be the first source.
    aura(400670, 1)
    aura(122, 0, "target")
    aura(400670, nil)
    aura(122, nil, "target")
    assert(not birth.starts)
    -- All ranks of both sources must be readable to confirm a full reset.
    revealLanceAuras(alerts, "player")
    revealLanceAuras(alerts, "target")
    fire("UNIT_AURA", "target")
    aura(400670, 2)
    assert(birth.starts == 1)
    local shared = checkLance(100, 1)
    clock.advance(0.2)
    aura(122, 0, "target")
    aura(400670, 1)
    aura(400670, nil)
    checkLance(100, 1, shared)
    assert(birth.playing and birth.starts == 1)
    birth:Finish()
    clock.advance(1)
    aura(400670, 1)
    aura(122, nil, "target")
    checkLance(100, 1, shared)
    assert(birth.starts == 1)
    aura(400670, nil)
    checkLance(100, 0)
    clock.advance(0.1)
    fire("SPELL_ACTIVATION_OVERLAY_SHOW", 122)
    assert(birth.starts == 2)
    fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400670)
    fire("SPELL_ACTIVATION_OVERLAY_HIDE", 122)
    fire("SPELL_ACTIVATION_OVERLAY_HIDE", 400670)
    fire("SPELL_ACTIVATION_OVERLAY_SHOW", 122)
    assert(birth.starts == 2, "source handoff replayed Ice Lance")
    fire("PLAYER_TARGET_CHANGED")
    clock.advance(0.1)
    aura(122, 0, "target")
    assert(birth.starts == 3)
    aura(400670, 2)
    auras.target = {}
    fire("PLAYER_TARGET_CHANGED")
    assert(birth.starts == 3 and birth.playing)
    checkLance(100, 1, shared)
    alerts.SetOption("buttons", false)
    assert(not birth.playing and not shared.playing)
    aura(400670, nil)
    aura(400670, 1)
    alerts.SetOption("buttons", true)
    assert(birth.starts == 3, "enabling a bar replayed an existing trigger")
    stop(alerts)
end
lanceBurstReplay()

local function mixedLanceReplay(visibleID, visibleUnit, hiddenID, hiddenUnit)
    local alerts = start("MAGE", { 1240047 })
    local birth = buttonBurst(100, false)
    combat, restricted = true, true
    revealLanceAuras(alerts, visibleUnit)
    aura(visibleID, 1, visibleUnit)
    assert(birth.starts == 1)
    local ring = checkLance(100, 1)
    clock.advance(1)
    birth:Finish()
    aura(hiddenID, 1, hiddenUnit)
    checkLance(100, 2, ring)
    aura(visibleID, nil, visibleUnit)
    checkLance(100, 1, ring)
    clock.advance(0.25)
    aura(visibleID, 1, visibleUnit)
    assert(birth.starts == 1, "an unreadable source was treated as absent")
    checkLance(100, 2, ring)
    aura(hiddenID, nil, hiddenUnit)
    aura(visibleID, nil, visibleUnit)
    checkLance(100, 0)
    combat, restricted = false, false
    fire("ADDON_RESTRICTION_STATE_CHANGED")
    clock.advance(0.1)
    aura(visibleID, 1, visibleUnit)
    assert(birth.starts == 2, "a confirmed end did not re-arm Ice Lance")
    stop(alerts)
end
mixedLanceReplay(122, "target", 400670, "player")
mixedLanceReplay(400670, "player", 122, "target")

-- The button's spell can stay the same when the game moves or hides the bar.
local function layoutReplay(alerts, extra)
    local button = extra.actionButtons[1]
    local function trackReputation(on)
        button.y = on and 99 or 83
        if ui then
            StatusTrackingBarInfo = { BarsEnum = { None = 0 } }
            ManageFramePositions = noop
            StatusTrackingBarContainerMixin.UpdateShownState({
                shownBarIndex = on and 1 or 0, SetShown = noop,
                GetStatusTrackingManager = function() return { CheckForLayoutChange = noop } end,
            })
        else
            EventRegistry:TriggerEvent("EditModeManager.UpdateBottomActionBarPositions")
        end
    end
    aura(400589, 0)
    for _, on in ipairs({ false, true, false }) do
        trackReputation(on)
        clock.advance(0)
        assert(count(nil, button.x, button.y) == 1, "status tracking moved the button without its glow")
    end

    if ui then
        dofile(ui .. "/Blizzard_UIParent/UIParent.lua")
    else
        UIParent:SetScript("OnShow", function() EventRegistry:TriggerEvent("UI.TopLevelParentShown") end)
    end
    UIParent:Hide()
    actions[2], button.action = { "spell", 5144 }, 2
    fire("ACTIONBAR_PAGE_CHANGED")
    clock.advance(0)
    assert(count() == 0)
    UIParent:Show()
    clock.advance(0)
    assert(count(nil, button.x) == 1, "Alt+Z failed to restore the new page")
    aura(400589, nil)

    -- A combat-only bar is temporarily visible while the spellbook is open.
    extra:Hide()
    fire("PLAYER_REGEN_ENABLED")
    clock.advance(0)
    local book = { GetAssociatedMicroButtons = function() return {} end, UpdateTabs = noop, ClearInspectUnit = noop }
    if ui then
        FrameUtil = { RegisterFrameForEvents = noop, RegisterFrameForUnitEvents = noop,
            UnregisterFrameForEvents = noop, UnregisterFrameForUnitEvents = noop }
        InputUtil = { IsGamepadUIEnabled = function() return false end }
        SOUNDKIT, PlaySound, UpdateMicroButtons = {}, noop, noop
        methods.SetShowGrid = noop
        extra.SetShowGrid = methods.SetShown
        setmetatable(book, { __index = PlayerSpellsFrameMixin })
        book:OnShow()
    else
        extra:Show()
        EventRegistry:TriggerEvent("PlayerSpellsFrame.OpenFrame")
    end
    clock.advance(0)
    alerts.Preview()
    assert(count(nil, button.x) == 1, "spellbook did not reveal the extra bar")
    actions[2] = { "spell", 12505 }
    fire("ACTIONBAR_SLOT_CHANGED", 2)
    clock.advance(0)
    if ui then
        book:OnHide()
    else
        extra:Hide()
        EventRegistry:TriggerEvent("PlayerSpellsFrame.CloseFrame")
    end
    clock.advance(0)
    assert(not extra:IsShown() and count() == 0, "spellbook left a floating highlight")
    alerts.Preview()
    assert(count() == 0, "preview used a hidden spellbook button")
    clock.advance(5)
end

-- Grids temporarily reveal this combat-only bar. A page or size change
-- while it is visible must not leave a highlight behind when the grid closes.
local function temporaryGridReplay(extra)
    local quick = { UseCharacterBindingsButton = { SetChecked = noop }, ClearOutputText = noop }
    local professions = { Update = noop, RegisterEvent = noop, UnregisterEvent = noop,
        PlayOpenSound = noop, PlayCloseSound = noop, HideStaticPopups = noop }
    if ui then
        MainActionBar.SetShowGrid = noop
        extra.showGridEventName, extra.hideGridEventName = "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID"
        GetCurrentBindingSet, Enum.BindingSet = function() return 1 end, { Character = 2 }
        ExtraActionBar_ForceShowIfNeeded, ExtraActionBar_CancelForceShow = noop, noop
        EditModeManagerFrame = { ShowIfActive = function() return true end }
        ProfessionMicroButton, HelpPlate = {}, { Hide = noop }
        MicroButtonPulseStop, MainMenuMicroButton_HideAlert = noop, noop
    end
    local function drag(show)
        local event = show and "ACTIONBAR_SHOWGRID" or "ACTIONBAR_HIDEGRID"
        fire(event)
        if ui then ActionBarMixin.ActionBar_OnEvent(extra, event) else extra:SetShown(show) end
    end
    local function panel(mixin, frame, open, close)
        return function(show)
            if ui then
                if show then mixin.OnShow(frame) else mixin.OnHide(frame) end
            else
                EventRegistry:TriggerEvent(show and open or close)
                extra:SetShown(show)
            end
        end
    end

    aura(400625, 3)
    local function check(toggle, event)
        toggle(true)
        clock.advance(0)
        assert(extra:IsShown() and count() == 1, event .. " grid missed the highlight")
        fire(event)
        clock.advance(0)
        assert(count() == 1)
        toggle(false)
        clock.advance(0)
        assert(not extra:IsShown() and count() == 0, event .. " grid left a floating highlight")
    end
    check(drag, "ACTIONBAR_PAGE_CHANGED")
    check(panel(QuickKeybindFrameMixin, quick, "QuickKeybindFrame.QuickKeybindModeEnabled",
        "QuickKeybindFrame.QuickKeybindModeDisabled"), "DISPLAY_SIZE_CHANGED")
    check(panel(ProfessionsBookFrameMixin, professions, "ProfessionsBookFrame.Show",
        "ProfessionsBookFrame.Hide"), "UI_SCALE_CHANGED")
    drag(true)
    fire("ACTIONBAR_PAGE_CHANGED")
    drag(false)
    assert(#clock.pending == 1, "grid changes in one batch should schedule one refresh")
    clock.advance(0)
    assert(count() == 0)
    aura(400625, nil)
end

-- Changing a bar in Settings sends a registry callback, not a slot event.
local function barSettingReplay()
    local alerts = start("MAGE", { 5143 })
    local extra = CreateFrame("Frame", nil, UIParent)
    extra.actionButtons = { table.remove(buttons) }
    extra.actionButtons[1].parent = extra
    extra.actionButtons[1].y = 83
    MultiBarBottomLeft = extra
    local shown, change = true
    if ui then
        MainActionBar.IsShown = function() return true end
        for _, name in ipairs({ "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft", "MultiBar5",
            "MultiBar6", "MultiBar7" }) do
            _G[name] = CreateFrame("Frame", nil, UIParent)
        end
        Settings = {
            GetValue = function(key) return key == "PROXY_SHOW_ACTIONBAR_2" and shown end,
            SetOnValueChangedCallback = function(key, fn)
                if key == "PROXY_SHOW_ACTIONBAR_2" then change = fn end
            end,
        }
        VIEWABLE_ACTION_BAR_PAGES, StatusTrackingBarManager = {}, { UpdateBarTicks = noop }
        ActionBarController_OnEvent({}, "SETTINGS_LOADED")
    else
        change = function()
            extra:SetShown(shown)
            EventRegistry:TriggerEvent("ActionBarShownSettingUpdated")
        end
    end
    clock.advance(0)
    aura(400589, 0)
    assert(count(nil, 100) == 1)
    shown = false
    change()
    clock.advance(0)
    assert(not extra:IsShown() and count() == 0, "disabled bar left a floating glow")
    extra.actionButtons[1].x = 175
    shown = true
    change()
    clock.advance(0)
    assert(count() == 1 and count(nil, 175) == 1, "re-enabled bar missed its new position")
    aura(400589, nil)
    alerts.Preview()
    assert(count() == 1)
    shown = false
    change()
    clock.advance(0)
    assert(count() == 0, "preview stayed behind after hiding the bar")
    shown = true
    change()
    clock.advance(0)
    assert(count(nil, 175) == 1)
    clock.advance(5)
    assert(count() == 0)
    layoutReplay(alerts, extra)
    temporaryGridReplay(extra)
    alerts.SetOption("buttons", false)
    assert(not next(callbacks), "bar callbacks should stop with button highlights")
    fire("ACTIONBAR_SHOWGRID")
    fire("ACTIONBAR_HIDEGRID")
    assert(#clock.pending == 0, "disabled highlights queued a grid refresh")
    stop(alerts)
    MultiBarBottomRight, MultiBarRight, MultiBarLeft, MultiBar5, MultiBar6, MultiBar7 = nil, nil, nil, nil, nil, nil
end
barSettingReplay()

local function traceReplay()
    local alerts = start("MAGE", { 5144, 1240047, 133, 12505, 5143, 5144 }, { spellAlerts = { buttons = false } })
    actions[1] = { "macro", 5144, "spell" }
    actions[5] = { "macro", secret, "spell" }
    buttons[4].shown = false
    local size = #mock.frames
    assert(not next(callbacks))
    combat, restricted = true, true
    SlashCmdList.LITEPLUSPROC("")
    local text = table.concat(log)
    assert(text:find("5144") and text:find("1240047"), "diagnostics depend on enabled button highlights")
    assert(not text:find("12505") and not text:find("133"))
    assert(#log == 3, "expected the trace message and two distinct spell IDs")
    fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400589)
    assert(#log == 5 and log[4]:find("400589") and log[5]:find("5144"))
    assert(#mock.frames == size and not next(callbacks) and count() == 0)
    SlashCmdList.LITEPLUSPROC("")
    fire("SPELL_ACTIVATION_OVERLAY_HIDE", 400589)
    assert(#log == 6, "stopped tracing must stay silent")
    stop(alerts)
end
traceReplay()

local function centerContainer(id)
    for _, container in ipairs(containers) do
        if container:GetParent():GetParent().strata == "LOW" and container.slots.proc.candidateFilters.includeSpellIDs[id] then
            return container
        end
    end
    error("No center alert for " .. id)
end

local function countdownReplay()
    for _, previous in ipairs({ true, false }) do
        local saved = { spellAlerts = { timer = previous } }
        local alerts = start("MAGE", { 5143 }, saved)
        assert(alerts.GetOption("visualTimer") == previous and alerts.GetOption("textTimer") == false)
        assert(saved.spellAlerts.timer == previous)
        stop(alerts)
    end
    local saved = { spellAlerts = { timer = true, visualTimer = false, textTimer = true } }
    local alerts = start("MAGE", { 5143 }, saved)
    assert(not alerts.GetOption("visualTimer") and alerts.GetOption("textTimer"))
    local slot = centerContainer(400589).slots.proc.auraFrame
    local bar = slot.durationBar.element
    assert(bar.duration == slot:GetAuraDuration(), "center fade needs the live aura clock")
    local label = ui and slot.durationTextBinding.text or slot.timer
    aura(400589, 0)
    local allocated
    for _, visual in ipairs({ false, true }) do
        for _, numeric in ipairs({ false, true }) do
            alerts.SetOption("visualTimer", visual)
            alerts.SetOption("textTimer", numeric)
            assert(slot.durationBar.element == bar and ((slot.durationText or slot.timer) ~= nil) == numeric)
            if ui then assert(slot.durationTextBinding.enabled == numeric) end
            assert(label:IsVisible() == numeric and count() == 1)
            checkMasks(449486, "VERTICAL", visual and 2 or 0, not visual and 2 or nil)
            alerts.Preview()
            local duration = checkMasks(449489, "VERTICAL", visual and 2 or 0, not visual and 2 or nil)
            if visual then assert(duration.expires == GetTime() + 5) end
            if numeric then assert(demoBinding.duration.expires == GetTime() + 5) end
            if visual and numeric then assert(duration == demoBinding.duration) end
            assert(demoBinding.enabled == numeric and demoBinding.text:IsVisible() == numeric)
            allocated = allocated or #mock.frames
            assert(#mock.frames == allocated, "preview allocated extra widgets")
            clock.advance(5)
            assert(not demoBinding.enabled and not demoBinding.text:IsVisible() and label:IsVisible() == numeric)
        end
    end
    alerts.Preview()
    alerts.SetOption("visualTimer", false)
    alerts.SetOption("textTimer", false)
    assert(not demoBinding.enabled and not demoBinding.text:IsVisible())
    checkMasks(449489, "VERTICAL", 0, 2)
    clock.advance(5)
    assert(slot.durationBar.element == bar and count(449486) == 2)
    alerts.SetOption("overlays", false)
    assert(not slot.durationBar and bar.duration:IsZero() and not slot.durationText and not slot.timer)
    local barUpdates, textUpdates = bar.updates, ui and slot.durationTextBinding.updates
    aura(400589, nil)
    aura(400589, 0)
    assert(bar.updates == barUpdates and count(449486) == 0 and count() == 1)
    if ui then
        assert(not slot.durationTextBinding.enabled and slot.durationTextBinding.updates == textUpdates)
    end
    alerts.SetOption("overlays", true)
    aura(400625, 3)
    local fireSlot = centerContainer(400625).slots.proc.auraFrame
    local stacks = ui and fireSlot.applicationCount.element or fireSlot.stackCount
    assert(stacks:IsVisible() and not label:IsVisible())
    if ui then assert(stacks:GetText() == "3") end
    alerts.SetOption("visualTimer", true)
    assert(slot.durationBar.element == bar and not bar.duration:IsZero())
    aura(1300140, 0)
    checkMasks(450923, "HORIZONTAL", 1)
    assert(stacks:IsVisible() and not label:IsVisible())
    stop(alerts)

    alerts = start("WARRIOR", { 7887 })
    usable[7887] = true
    fire("SPELL_UPDATE_USABLE")
    assert(#containers == 0)
    checkMasks(449487, "HORIZONTAL", 0, 1)
    alerts.Preview()
    checkMasks(449487, "HORIZONTAL", 1)
    clock.advance(5)
    checkMasks(449487, "HORIZONTAL", 0, 1)
    stop(alerts)
end
countdownReplay()

local function directArt(art)
    for _, texture in ipairs(mock.frames) do
        if texture.texture == art and texture.parent.kind == "Frame" and texture:IsVisible() then return texture.parent end
    end
    error("Missing direct artwork " .. art)
end

local function fadeReplay()
    local alerts = start("MAGE", { 5143 }, { spellAlerts = { visualTimer = false, textTimer = false } })
    local container = centerContainer(400589)
    local live = container:GetParent()
    local art = container.slots.proc.auraFrame
    local fade = art.fade
    local entry = fade:GetAnimations()
    assert(entry.from == 0 and entry.to == 1 and entry.duration == 0.2 and not fade.loop)
    assert(not art.scripts.OnUpdate and not art.scripts.OnHide)
    combat, restricted = true, true
    aura(400589, 0)
    local function remaining(seconds, expected)
        live.fadeDuration.remaining = seconds
        live.scripts.OnUpdate(live, 0.05)
        assert(live.alpha == expected, "incorrect expiry alpha")
    end
    remaining(1, 1)
    remaining(0.05, 0.5)
    aura(400589, 0)
    remaining(5, 1)
    if ui then assert(fade.starts == 1, "refresh restarted the fade-in") end
    remaining(secret, secret)
    remaining(false, 1) -- Untimed aura.
    remaining(0, 0)
    aura(400589, nil)
    assert(count(449486) == 0)
    aura(400589, 0)
    remaining(2, 1)
    if ui then assert(fade.starts == 2) end
    aura(400589, nil)
    assert(count(449486) == 0, "consumption replayed a full alert")
    combat, restricted = false, false
    alerts.Preview()
    local preview = demoBinding.text.parent.fade
    local first, last = preview:GetAnimations()
    assert(first.order == 1 and first.from == 0 and first.to == 1 and first.duration == 0.2)
    assert(last.order == 2 and last.from == 1 and last.to == 0 and last.duration == 0.1)
    assert(first.duration + last.delay + last.duration == 5 and preview.playing and preview.finalAlpha)
    clock.advance(5)
    assert(not preview.playing and not demoBinding.text:IsVisible())
    stop(alerts)
    assert(not live.scripts.OnUpdate and not live.fadeDuration and live.alpha == 1)
    if ui then assert(container:GetScript("OnUpdate") == CustomAuraContainerPrivateMixin.OnUpdate) end

    alerts = start("WARRIOR", { 7887 })
    local function trigger(enabled)
        usable[7887] = enabled
        fire("SPELL_UPDATE_USABLE")
    end
    trigger(true)
    local direct = directArt(449487)
    local function step(elapsed, alpha)
        direct.scripts.OnUpdate(direct, elapsed)
        assert(direct.alpha == alpha)
    end
    assert(direct.alpha == 0 and count() == 1)
    step(0.1, 0.5)
    step(0.1, 1)
    assert(not direct.scripts.OnUpdate)
    trigger(false)
    assert(count() == 0, "fade delayed action button cleanup")
    step(0.05, 0.5)
    trigger(true)
    assert(direct.alpha == 0.5, "retrigger jumped in brightness")
    step(0.1, 1)
    trigger(false)
    step(0.1, 0)
    assert(not direct.scripts.OnUpdate and not direct:IsVisible())
    trigger(true)
    step(0.1, 0.5)
    stop(alerts)
    assert(not direct.scripts.OnUpdate and not direct:IsVisible())
end
fadeReplay()

local function glowHandoffReplay()
    local alerts = start("MAGE", { 5143 }, { spellAlerts = { visualTimer = false, textTimer = true } })
    local container = centerContainer(400589)
    local live = container:GetParent()
    local art = container.slots.proc.auraFrame
    local duration = live.fadeDuration
    combat, restricted = true, true
    aura(400589, 0)
    duration.remaining = 2
    live.scripts.OnUpdate(live, 0.05)
    local starts = art.fade.starts
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5143)
    assert(art:IsVisible() and live.alpha == 1 and not duration:IsZero(), "glow dropped the live art and clock")
    local direct = directArt(449486)
    direct.scripts.OnUpdate(direct, 0.016)
    assert(art:IsVisible() and live.alpha == 1, "handoff lost the full-strength layer")
    direct.scripts.OnUpdate(direct, 0.2)
    assert(direct.alpha == 0.38, "event art covered the live alert")
    assert(container.slots.proc.auraFrame == art and (not ui or art.fade.starts == 1))
    duration.remaining = 0.02
    live.scripts.OnUpdate(live, 0.05)
    assert(math.abs(live.alpha - 0.2) < 0.0001, "a late glow disabled the expiry fade")
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5143)
    assert(art:IsVisible() and art.fade.starts == starts and live.fadeDuration == duration)
    stop(alerts)
end
glowHandoffReplay()

local function expiryHandoffReplay(visual, glowFirst, fps)
    local alerts = start("MAGE", { 5143 }, { spellAlerts = { visualTimer = visual } })
    local container = centerContainer(400589)
    local live = container:GetParent()
    combat, restricted = true, true
    aura(400589, 0)
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5143)
    local direct = directArt(449486)
    direct.scripts.OnUpdate(direct, 0.2)
    local function tick(elapsed)
        live.scripts.OnUpdate(live, elapsed)
        if direct.scripts.OnUpdate then direct.scripts.OnUpdate(direct, elapsed) end
        if not direct:IsVisible() then return 0 end
        local alpha, frame = 1, direct
        while frame ~= UIParent do
            alpha = alpha * (frame.alpha or 1)
            frame = frame.parent
        end
        return alpha
    end
    live.fadeDuration.remaining = 0.005
    local previous = tick(0.025)
    assert(previous > 0 and live.alpha < 0.1)
    if glowFirst then fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5143) end
    aura(400589, nil)
    if not glowFirst then fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5143) end
    for _ = 1, math.ceil(0.15 * fps) do
        local current = tick(1 / fps)
        assert(current <= previous, "clearing the aura brightened the fading backdrop")
        previous = current
    end
    assert(previous == 0 and count(449486) == 0)
    stop(alerts)
end
for _, visual in ipairs({ true, false }) do
    for _, fps in ipairs({ 24, 40, 60, 144 }) do
        expiryHandoffReplay(visual, false, fps)
        expiryHandoffReplay(visual, true, fps)
    end
end

local function stackPulseReplay(token, spell, buff, threshold, art, orientation, arcs)
    local alerts = start(token, { spell })
    local birth = buttonBurst(100, false)
    combat, restricted = true, true
    publicSpells[buff] = true
    aura(buff, threshold - 1)
    assert(not birth.starts)
    local _, _, group = checkMasks(art, orientation, arcs)
    local starts = group.starts
    clock.advance(0.5)
    aura(buff, threshold)
    aura(buff, threshold)
    assert(birth.playing and birth.starts == 1)
    local _, _, bright = checkMasks(art, orientation, arcs * 2)
    assert(bright == group and group.starts == starts and count() == 1)
    aura(buff, threshold - 1)
    assert(not birth.playing)
    local _, _, dim = checkMasks(art, orientation, arcs)
    assert(dim == group and group.starts == starts and count() == 0)
    aura(buff, threshold)
    assert(birth.starts == 2)
    aura(buff, nil)
    assert(not birth.playing and not group.playing and count(art) == 0)
    stop(alerts)
end
stackPulseReplay("MAGE", 11366, 400625, 3, 449490, "VERTICAL", 2)
stackPulseReplay("SHAMAN", 403, 408505, 5, 450927, "HORIZONTAL", 1)

local function glowPulseReplay(glowFirst)
    local alerts = start("MAGE", { 5143 })
    combat, restricted = true, true
    local function glow(enabled)
        native[5143] = enabled
        fire(enabled and "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5143)
    end
    if glowFirst then glow(true) else aura(400589, 0) end
    local _, _, group = checkMasks(449486, "VERTICAL", glowFirst and 0 or 2, glowFirst and 2 or 0)
    local starts = group.starts
    clock.advance(0.5)
    if glowFirst then aura(400589, 0) else glow(true) end
    local direct = directArt(449486)
    local function checkAfterFade(elapsed, backdrop)
        direct.scripts.OnUpdate(direct, elapsed)
        local _, _, current = checkMasks(449486, "VERTICAL", 2, backdrop)
        assert(current == group and group.starts == starts, "a layer change restarted the pulse")
    end
    checkAfterFade(0.2, 2)
    assert(direct.alpha > 0)
    glow(false)
    checkAfterFade(0.05, 2)
    glow(true)
    checkAfterFade(0.1, 2)
    glow(false)
    checkAfterFade(0.1, 0)
    stop(alerts)
    assert(not group.playing)
end
glowPulseReplay(false)
glowPulseReplay(true)

local function previewToggleReplay()
    local alerts = start("MAGE", { 5143 }, { spellAlerts = { overlays = false, textTimer = true } })
    -- Run both before and after a sample has been allocated.
    for i = 1, 2 do
        alerts.Preview()
        clock.advance(1)
        assert(count() == 1 and count(449489) == 0)
        alerts.SetOption("overlays", true)
        assert(count() == 0 and count(449489) == 0, "turning on alerts must end a buttons-only preview")

        alerts.Preview()
        local duration, bar = checkMasks(449489, "VERTICAL", 2)
        assert(demoBinding.enabled and demoBinding.duration == duration and duration.expires == GetTime() + 5)
        clock.advance(1)
        alerts.SetOption("overlays", false)
        assert(count() == 0 and count(449489) == 0, "turning off alerts must end the entire preview")
        assert(not demoBinding.enabled and bar.duration:IsZero())
        for _, timer in ipairs(clock.pending) do assert(timer.cancelled, "preview timer left running") end
        clock.advance(5)
    end

    alerts.SetOption("overlays", true)
    aura(400589, 0)
    local slot = centerContainer(400589).slots.proc.auraFrame
    local bar = slot.durationBar.element
    assert(count(449486) == 2 and count() == 1)
    combat, restricted = true, true
    alerts.SetOption("overlays", false)
    alerts.SetOption("buttons", false)
    assert(count(449486) == 0 and count() == 0)
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    clock.advance(0)
    assert(slot.durationBar and (slot.durationText or slot.timer), "detached under aura restrictions")
    restricted = false
    fire("ADDON_RESTRICTION_STATE_CHANGED")
    clock.advance(0)
    assert(not slot.durationBar and bar.duration:IsZero() and not slot.durationText and not slot.timer)
    if ui then assert(not slot.durationTextBinding.enabled) end
    fire("PLAYER_REGEN_ENABLED")
    fire("ADDON_RESTRICTION_STATE_CHANGED")
    assert(not next(clock.pending), "deferred cleanup listeners still active")
    stop(alerts)
end
previewToggleReplay()

local function previewOrderReplay()
    local alerts = start("MAGE", { 1240047 }, { spellAlerts = { overlays = false, textTimer = true } })
    combat, restricted = true, true
    alerts.SetOption("overlays", true)
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    clock.advance(0)
    alerts.Preview()
    assert(count(449489) == 0 and count() == 0, "preview started under aura restrictions")

    -- Invoke the command after restrictions lift but before the next frame.
    restricted = false
    fire("ADDON_RESTRICTION_STATE_CHANGED")
    SlashCmdList.LITEPLUSPROC("test")
    local duration = checkMasks(449489, "VERTICAL", 2)
    assert(duration.expires == GetTime() + 5 and demoBinding.text:IsVisible())
    local updates = demoBinding.updates
    clock.advance(1)
    assert(demoBinding.updates == updates, "queued refresh rebound the running preview")
    buttons[1].x = 150
    fire("SPELL_UPDATE_ICON", 133)
    clock.advance(0)
    assert(count(nil, 150) == 1 and demoBinding.updates == updates, "moving a button rebound the countdown")

    -- Native events must still be recorded while the example is on top.
    aura(400670, 1)
    fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400670, 449489)
    assert(checkMasks(449489, "VERTICAL", 2) == duration and demoBinding.text:IsVisible())
    clock.advance(4)
    assert(not demoBinding.enabled and count(449489) == 0, "native alert should take over after preview")

    alerts.Preview()
    duration = checkMasks(449489, "VERTICAL", 2)
    assert(demoBinding.text:IsVisible() and duration.expires == GetTime() + 5)
    clock.advance(2)
    fire("SPELL_ACTIVATION_OVERLAY_HIDE", 400670)
    assert(checkMasks(449489, "VERTICAL", 2) == duration and duration.expires == GetTime() + 3)
    clock.advance(3)
    assert(not demoBinding.enabled and count(449489) == 1, "restore the live one-charge effect")
    aura(400670, nil)
    local center = centerContainer(400670):GetParent():GetParent()
    restricted = true
    alerts.SetOption("scale", 75)
    alerts.SetOption("textTimer", false)
    assert(center.scale == 1)
    restricted = false
    fire("ACTIONBAR_PAGE_CHANGED")
    fire("ADDON_RESTRICTION_STATE_CHANGED")
    clock.advance(0)
    local slot = centerContainer(400670).slots.proc.auraFrame
    assert(center.scale == 0.75 and not slot.durationText and not slot.timer, "lost deferred overlay settings")
    stop(alerts)
end
previewOrderReplay()

-- The native overlay and button glow can end on different frames. Once the
-- overlay has gone, its old glow must not paint a full pair of arcs again.
local function overlayEndReplay(overlayFirst, visual)
    local alerts = start("MAGE", { 5143, 5144 }, { spellAlerts = { visualTimer = visual } })
    combat, restricted = true, true
    aura(400589, 0)
    if overlayFirst then fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400589) end
    native[5143] = true
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5143)
    if not overlayFirst then fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400589) end
    assert(count(449486) == 0)
    aura(400589, nil)
    fire("SPELL_ACTIVATION_OVERLAY_HIDE", overlayFirst and 400589 or nil)
    assert(count(449486) == 0, "a late glow flashed the expired Missile Barrage alert")
    native[5143] = secret
    fire("SPELL_UPDATE_ICON")
    clock.advance(0.016)
    native[5143] = true
    fire("ACTIONBAR_PAGE_CHANGED")
    clock.advance(0)
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5143)
    assert(count(449486) == 0 and count(nil, 100) == 0 and count(nil, 200) == 1)

    aura(400589, 0)
    assert(count(449486) == 2, "an old button glow hid a new aura")
    aura(400589, nil)
    assert(count(449486) == 0)

    -- A different rank or the next independent glow still supplies an alert.
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5144)
    assert(count(449486) == 2)
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5144)
    assert(count(449486) == 0)
    native[5143] = nil
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5143)
    assert(count(449486) == 0 and count() == 0)
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5143)
    assert(count(449486) == 2)
    fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5143)
    stop(alerts)
end
for _, visual in ipairs({ true, false }) do
    overlayEndReplay(true, visual)
    overlayEndReplay(false, visual)
end

local alerts = start("MAGE", { 1240047, 5144, 12505, 5143, 999 })
local missile = centerContainer(400589)
local center = missile:GetParent():GetParent()
alerts.SetOption("scale", 75)
alerts.SetOption("opacity", 60)
assert(center.scale == 0.75 and center.alpha == 0.6)
local slot = missile.slots.proc.auraFrame
assert(alerts.GetOption("visualTimer") and not alerts.GetOption("textTimer"))
assert(not slot.durationText and not slot.timer, "the default numeric timer must start unbound")
alerts.SetOption("textTimer", true)
local timer = ui and slot.durationTextBinding.text or slot.timer
assert(timer:IsShown())
actions[4] = { "macro", 5143, "spell" }
actions[5] = { "macro", 5143, "item" }
MultiBarBottomLeft.actionButtons[1] = table.remove(buttons, 4)
fire("UPDATE_MACROS")
clock.advance()
assert(count() == 0)
alerts.Preview()
assert(count(449489) == 2 and count() == 4)
clock.advance(5)
assert(count(449489) == 0 and count() == 0)
fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 1240047)
assert(count(449489) == 0 and count(450930) == 0, "ambiguous native trigger")
fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 1240047)
fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5144)
assert(count(449486) == 2 and count(nil, 200) == 0 and count(nil, 400) == 1)
fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5143)
assert(count(449486) == 2 and count() == 0)
fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5144)
assert(count(nil, 200) == 1 and count(nil, 400) == 0, "native glows must stay independent across ranks")
fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5143)
assert(count(449486) == 0 and count() == 0)
alerts.Preview()
local allocated = #mock.frames
combat, restricted = true, true
fire("PLAYER_REGEN_DISABLED")
clock.advance()
assert(count() == 0, "combat interrupts the preview")
aura(400670, 2)
local shared = checkLance(100, 1)
assert(count(449489) == 2)
checkMasks(449489, "VERTICAL", 2)
assert(not demoBinding.enabled and not demoBinding.text:IsVisible())
clock.advance(0.31)
aura(400670, 1)
assert(count(449489) == 1)
checkMasks(449489, "VERTICAL", 1)
checkLance(100, 1, shared)
aura(122, 0, "target")
assert(count(449489) == 1 and count(450930) == 1)
checkMasks(450930, "HORIZONTAL", 1)
checkLance(100, 2, shared)
aura(122, nil, "target")
checkLance(100, 1, shared)
aura(400670, nil)
checkLance(100, 0)
aura(122, 0, "target")
shared = checkLance(100, 1)
clock.advance(0.67)
aura(400670, 1)
checkLance(100, 2, shared)
aura(400670, nil)
checkLance(100, 1, shared)
assert(count(449489) == 0 and count(450930) == 1)
fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 1240047)
checkLance(100, 0)
assert(not shared.playing)
fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 1240047)
checkLance(100, 1)
auras.target = {}
fire("PLAYER_TARGET_CHANGED")
assert(count(450930) == 0 and count() == 0)
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400670)
shared = checkLance(100, 1)
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 122)
checkLance(100, 1, shared)
fire("SPELL_ACTIVATION_OVERLAY_HIDE", 400670)
checkLance(100, 1, shared)
fire("SPELL_ACTIVATION_OVERLAY_HIDE", 122)
checkLance(100, 0)
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 122)
shared = checkLance(100, 1)
aura(400670, 1)
checkLance(100, 2, shared)
fire("PLAYER_TARGET_CHANGED")
checkLance(100, 1, shared)
aura(400670, nil)
checkLance(100, 0)
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 122)
fire("PLAYER_TARGET_CHANGED")
checkLance(100, 0)
aura(400589, 0)
assert(count(449486) == 2 and count() == 2 and count(nil, 400) == 1)
aura(400625, 2)
assert(count(nil, 300) == 0)
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400625)
assert(count(nil, 300) == 0, "a native overlay does not establish the stack count")
fire("SPELL_ACTIVATION_OVERLAY_HIDE", 400625)
aura(400625, 3)
assert(count(nil, 300) == 1)
checkMasks(449490, "VERTICAL", 4)
aura(400625, 1)
assert(count(nil, 300) == 0)
aura(12536, 0)
assert(count(450921) == 2 and count() == 2)
native[5144] = true
fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 5144)
assert(count(nil, 200) == 0 and count(nil, 400) == 1)
assert(timer:IsVisible(), "native glow hid the Missile Barrage timer")
checkMasks(449486, "VERTICAL", 2, 2)
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400589, 449486)
assert(count(449486) == 0)
native[5144] = nil
fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 5144)
assert(count(nil, 200) == 1)
aura(400589, nil)
assert(count() == 2, "overlay-only event should still light the buttons")
fire("SPELL_ACTIVATION_OVERLAY_HIDE")
assert(count() == 0)
aura(400589, 0)
buttons[2].shown = false
fire("EDIT_MODE_LAYOUTS_UPDATED")
clock.advance()
assert(count(nil, 200) == 0 and count() == 1)
buttons[2].shown = true
buttons[2].action = 6
actions[6] = { "spell", 133 }
fire("ACTIONBAR_PAGE_CHANGED")
fire("UPDATE_BONUS_ACTIONBAR")
clock.advance()
assert(count(nil, 200) == 0 and count() == 1)
actions[6] = { "spell", 5144 }
buttons[2].x = 220
fire("UPDATE_SHAPESHIFT_FORM")
clock.advance()
assert(count(nil, 220) == 1 and count() == 2)
buttons[2].x = secret
fire("ACTIONBAR_SLOT_CHANGED", 6)
clock.advance()
assert(count() == 1)
fire("SPELL_ACTIVATION_OVERLAY_SHOW", secret)
actions[4] = { "macro", secret, "spell" }
fire("UPDATE_MACROS")
clock.advance()
assert(count() == 0 and #mock.frames == allocated)
alerts.SetOption("textTimer", false)
alerts.SetOption("visualTimer", false)
assert(timer:IsShown(), "timer changes must wait until the restriction lifts")
checkMasks(449486, "VERTICAL", 2)
alerts.SetOption("overlays", false)
assert(count(450921) == 0)
combat = false
fire("PLAYER_REGEN_ENABLED")
clock.advance()
restricted = false
fire("ADDON_RESTRICTION_STATE_CHANGED")
clock.advance()
alerts.SetOption("overlays", true)
assert(count(450921) == 2)
assert(not timer:IsShown())
SlashCmdList.LITEPLUSPROC("")
local _, reports = table.concat(log):gsub("1240047", "")
assert(reports == 1, "reported Ice Lance twice")
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400589)
assert(table.concat(log):find("400589"))
SlashCmdList.LITEPLUSPROC("")
stop(alerts)

alerts = start("MAGE", { 1312002, 1240047 })
alerts.SetOption("buttons", false)
targetUpdates = 0
fire("PLAYER_TARGET_CHANGED")
assert(targetUpdates == 1, "only the center alert should refresh")
alerts.SetOption("buttons", true)
alerts.SetOption("overlays", false)
targetUpdates = 0
fire("PLAYER_TARGET_CHANGED")
assert(targetUpdates == 2, "only the two Ice Lance buttons should refresh")
alerts.SetOption("overlays", true)
actions[2] = { "macro", 1240047, "spell" }
fire("UPDATE_MACROS")
clock.advance()
combat, restricted = true, true
fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 1240047)
assert(count() == 0, "an Ice Lance glow alone cannot trigger another rank")
aura(865, 0, "target")
assert(count(nil, 100) == 1 and count(nil, 200) == 0)
fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 1240047)
local first, second = checkLance(100, 1), checkLance(200, 1)
assert(first ~= second)
aura(400670, 1)
checkLance(100, 2, first)
checkLance(200, 2, second)
buttons[2].action = 3
fire("ACTIONBAR_PAGE_CHANGED")
clock.advance()
checkLance(200, 0)
assert(not second.playing)
auras.target = {}
fire("PLAYER_TARGET_CHANGED")
checkLance(100, 1, first)
aura(400670, nil)
assert(count() == 0)
stop(alerts)
assert(not first.playing)

alerts = start("DRUID", { 2912 }, { spellAlerts = { visualTimer = false, textTimer = true } })
local eclipse = centerContainer(408255).slots.proc.auraFrame
local stacks = ui and eclipse.applicationCount.element or eclipse.stackCount
timer = ui and eclipse.durationTextBinding.text or eclipse.timer
combat, restricted = true, true
fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 2912)
assert(count(450918) == 2 and not timer:IsVisible(), "missing glow-only fallback")
aura(408255, 4)
-- The faint event pair and the live pair stay aligned. Neither a slot
-- reset nor a second fade-in should be needed when a glow ends.
assert(stacks:IsVisible() and timer:IsVisible() and count(450918) == 4)
if ui then assert(stacks:GetText() == "4") end
fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 2912)
assert(stacks:IsVisible() and timer:IsVisible() and count(450918) == 2 and count() == 1)
fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 2912)
aura(408255, 2)
assert(stacks:IsVisible() and timer:IsVisible() and count(450918) == 4)
if ui then assert(stacks:GetText() == "2") end
aura(408255, nil)
assert(not timer:IsVisible() and count(450918) == 2)
fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 2912)
assert(count(450918) == 0)
stop(alerts)

-- Exercise every configured ID on a clean bar for each class. Explicit
-- expectations below also check the rule data independently of this loop.
local ruleCount, triggerCount = 0, 0
for _, token in ipairs({ "MAGE", "PRIEST", "WARLOCK", "SHAMAN", "ROGUE", "DRUID", "WARRIOR", "PALADIN", "HUNTER" }) do
    local rules = alerts.GetRules(token)
    local bar, slot = {}, {}
    for _, rule in ipairs(rules) do
        for _, spell in ipairs(rule.spells or { rule.reactive }) do
            if not slot[spell] then
                bar[#bar + 1] = spell
                slot[spell] = #bar
            end
        end
    end
    alerts = start(token, bar)
    combat, restricted = true, true
    for _, rule in ipairs(rules) do
        ruleCount = ruleCount + 1
        for _, id in ipairs(rule.auras or { rule.reactive }) do
            triggerCount = triggerCount + 1
            local function setActive(active)
                if rule.reactive then
                    usable[id] = active
                    fire("SPELL_UPDATE_USABLE")
                else
                    aura(id, active and (rule.stacks or 1) or nil, rule.target and "target" or "player")
                end
            end
            setActive(true)
            local label = token .. " " .. id
            assert(count(rule.art) > 0, label .. " missing alert")
            local spells = rule.spells or { rule.reactive }
            assert(count() == #spells, label .. " unexpected button count")
            for _, spell in ipairs(spells) do
                assert(count(nil, slot[spell] * 100) == 1, label .. " missed button " .. spell)
            end
            setActive(false)
            assert(count() == 0 and count(rule.art) == 0, label .. " stale effect")
        end
    end
    stop(alerts)
end
messages("PASS: triggered and cleared", ruleCount, "rules with", triggerCount, "IDs")

for _, case in ipairs({
    { "WARLOCK", 17941, 686 }, { "WARLOCK", 440873, 6353 }, { "DRUID", 408255, 2912 },
    { "SHAMAN", 408505, 403, 5 }, { "PALADIN", 437063, 635 }, { "PRIEST", 1284536, 15237 },
    { "HUNTER", 415407, 19434 }, { "HUNTER", 415407, 2643 }, { "HUNTER", 415407, 3044 },
    { "ROGUE", 1329326, 8676 }, { "ROGUE", 1329326, 703 },
}) do
    local token, buff, spell, stacks = unpack(case)
    alerts = start(token, { spell })
    if stacks then aura(buff, stacks - 1); assert(count() == 0) end
    aura(buff, stacks or 0)
    assert(count() == 1, token)
    alerts.SetOption("buttons", false)
    assert(count() == 0)
    alerts.SetOption("buttons", true)
    assert(count() == 1)
    aura(buff, nil)
    assert(count() == 0)
    stop(alerts)
end

for _, case in ipairs({
    { "ROGUE", 14251 }, { "ROGUE", 1329283 }, { "HUNTER", 1495 }, { "HUNTER", 19306 },
    { "PALADIN", 24275 }, { "WARRIOR", 402927 }, { "WARRIOR", 6572 },
}) do
    local token, spell = unpack(case)
    alerts = start(token, { spell })
    known[spell], usable[spell] = false, true
    fire("SPELLS_CHANGED")
    clock.advance()
    assert(count() == 0, "unlearned spell " .. spell)
    known[spell] = true
    fire("SPELLS_CHANGED")
    clock.advance()
    assert(count() == 1, "learned spell " .. spell)
    usable[spell] = false
    fire("SPELL_UPDATE_USABLE")
    assert(count() == 0)
    stop(alerts)
end

alerts = start("WARRIOR", { 7887, 5308, 6572 })
usable[7887], usable[5308], usable[6572] = true, true, secret
fire("SPELL_UPDATE_USABLE")
assert(count() == 2 and count(449487) == 1)
enemy = false
fire("PLAYER_TARGET_CHANGED")
assert(count() == 1 and count(nil, 200) == 0)
cooldowns[7887] = { isEnabled = true, isActive = true, isOnGCD = true }
fire("SPELL_UPDATE_COOLDOWN")
assert(count() == 1)
cooldowns[7887].isOnGCD = false
fire("SPELL_UPDATE_COOLDOWN")
assert(count() == 0)
cooldowns[7887] = secret
fire("SPELL_UPDATE_USABLE")
assert(count() == 0)
stop(alerts)

nameReads = 0
alerts = start("MAGE", { 5144 }, { spellAlerts = { buttons = false, overlays = false } })
assert(#containers == 0 and nameReads == 0, "disabled alerts should not build the spell index")
combat, restricted = true, true
alerts.SetOption("buttons", true)
assert(#containers == 0)
combat = false
fire("PLAYER_REGEN_ENABLED")
clock.advance()
assert(#containers == 0)
restricted = false
fire("ADDON_RESTRICTION_STATE_CHANGED")
clock.advance()
aura(400589, 0)
assert(count() == 1 and count(449486) == 0)
stop(alerts)

alerts = start("MAGE", { 5143 }, nil, true)
assert(#containers == 0 and #log == 1)
SpellActivationOverlayFrame = nil
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 400589)
assert(count(449486) == 2 and count() == 1)
fire("SPELL_ACTIVATION_OVERLAY_HIDE", 400589)
assert(count(449486) == 0 and count() == 0)
stop(alerts)
messages("PASS: nine classes, simultaneous procs, stacks, macro, paging, native alerts, restrictions and cleanup",
    GetLocale(), ui or "mock")
