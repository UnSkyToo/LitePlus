local _, ns = ...

local module = { defaultEnabled = true }
ns.MovableBags = module

local options
local events = CreateFrame("Frame")
local mover, movingWindow
local ANCHOR_EPSILON = 0.001 -- SetPoint offsets are rounded by the client.

local function canReadAnchors(frame)
    local restricted, secret = frame:IsAnchoringRestricted(), frame:IsAnchoringSecret()
    return canaccessallvalues(restricted, secret) and not restricted and not secret
end

local function includeRegion(area, region)
    local x, y, width, height = region:GetRect()
    if not x then
        return
    end
    local scale = region:GetEffectiveScale() / area.scale
    area.left = math.min(area.left, x * scale)
    area.right = math.max(area.right, (x + width) * scale)
    area.top = math.max(area.top, (y + height) * scale)
    area.bottom = math.min(area.bottom, y * scale)
end

local function includeBagWindows(frame, area)
    -- Follow the anchors: the reagent bag's parent is ContainerFrameContainer.
    local bags = ContainerFrameSettingsManager:GetBagsShown()
    local attached = { [frame] = true }
    for i = 2, #bags do
        local bag = bags[i]
        if bag:IsVisible() and canReadAnchors(bag) then
            local _, relative = bag:GetPoint(1)
            if attached[relative] then
                attached[bag] = true
                includeRegion(area, bag)
            end
        end
    end
end

local function includeBankTabs(frame, area)
    if frame.bankPageTabPool then
        for tab in frame.bankPageTabPool:EnumerateActive() do
            if tab:IsShown() and canReadAnchors(tab) then
                includeRegion(area, tab)
            end
        end
    end
end

local windows = {
    {
        key = "bags", name = "ContainerFrameCombinedBags", include = includeBagWindows,
    },
    {
        key = "bank", name = "BankFrame", include = includeBankTabs, layoutMethod = "RefreshPageTabs",
        restore = function(frame) UpdateUIPanelPositions(frame) end,
    },
}

local function measureBounds(window, frame)
    local left, bottom, width, height = frame:GetRect()
    if not left then
        return false
    end
    local right, top = left + width, bottom + height
    local area = { left = left, right = right, top = top, bottom = bottom, scale = frame:GetEffectiveScale() }
    window.include(frame, area)

    -- Keep saved fractions relative to the main window, even when attachments open or close.
    local scale = UIParent:GetEffectiveScale() / area.scale
    if movingWindow == window then
        mover:SetSize(width / scale, height / scale)
    end
    window.travelX = math.max(0, UIParent:GetWidth() * scale - width)
    window.travelY = math.max(0, UIParent:GetHeight() * scale - height)
    window.minX = math.min(window.travelX, left - area.left)
    window.maxX = math.max(window.minX, window.travelX - (area.right - right))
    window.minY = math.min(window.travelY, area.top - top)
    window.maxY = math.max(window.minY, window.travelY - (bottom - area.bottom))
    return true
end

local function place(window, x, y)
    local frame = window.handle:GetParent()
    window.moved = true
    if frame:GetNumPoints() == 1 then
        local point, relative, relativePoint, dx, dy = frame:GetPoint(1)
        if point == "TOPLEFT" and relative == UIParent and relativePoint == "TOPLEFT"
            and math.abs(dx - x) < ANCHOR_EPSILON and math.abs(dy + y) < ANCHOR_EPSILON then
            return
        end
    end
    window.placing = true
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -y)
    window.placing = nil
end

local function applyPosition(window)
    local frame = window.handle:GetParent()
    local pos = options.positions[window.key]
    if not options.enabled or InCombatLockdown() or not frame:IsVisible() or frame:GetParent() ~= UIParent
        or not canReadAnchors(frame) then
        return
    end
    if measureBounds(window, frame) and type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        place(window, Clamp(pos.x * window.travelX, window.minX, window.maxX),
            Clamp(pos.y * window.travelY, window.minY, window.maxY))
    end
end

local function canDrag(window)
    local frame = window.handle:GetParent()
    return options.enabled and not InCombatLockdown() and window.handle:IsVisible()
        and frame:GetParent() == UIParent and canReadAnchors(frame)
end

local function syncMover(window)
    local left, top = mover:GetLeft(), mover:GetTop()
    if not left or not top then
        return
    end
    local frame = window.handle:GetParent()
    local scale = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    local x = Clamp((left - UIParent:GetLeft()) * scale, window.minX, window.maxX)
    local y = Clamp((UIParent:GetTop() - top) * scale, window.minY, window.maxY)
    local fx = window.travelX > 0 and x / window.travelX or 0
    local fy = window.travelY > 0 and y / window.travelY or 0
    local pos = options.positions[window.key]
    if type(pos) ~= "table" then
        pos = {}
        options.positions[window.key] = pos
    elseif pos.x == fx and pos.y == fy then
        return
    end
    pos.x, pos.y = fx, fy
    place(window, x, y)
end

local function stopMoving(saveFinalPosition)
    if not movingWindow then
        return
    end
    mover:StopMovingOrSizing()
    if saveFinalPosition and canDrag(movingWindow) then
        syncMover(movingWindow)
    end
    movingWindow = nil
    mover:UnregisterEvent("PLAYER_REGEN_DISABLED")
    mover:Hide()
end

local function startMoving(window)
    local frame = window.handle:GetParent()
    if movingWindow or not canDrag(window) or not measureBounds(window, frame) then
        return
    end
    if not mover then
        -- Native dragging changes the helper's anchors and user-placed flag.
        mover = CreateFrame("Frame", nil, UIParent)
        mover:SetMovable(true)
        mover:SetClampedToScreen(true)
        mover:EnableMouse(false)
        mover:SetScript("OnUpdate", function()
            if canDrag(movingWindow) then
                syncMover(movingWindow)
            else
                stopMoving(false)
            end
        end)
        mover:SetScript("OnEvent", function() stopMoving(false) end)
    end

    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    mover:SetSize(frame:GetWidth() * scale, frame:GetHeight() * scale)
    mover:ClearAllPoints()
    mover:SetPoint("TOPLEFT", UIParent, "TOPLEFT",
        frame:GetLeft() * scale - UIParent:GetLeft(), frame:GetTop() * scale - UIParent:GetTop())
    movingWindow = window
    mover:Show()
    mover:RegisterEvent("PLAYER_REGEN_DISABLED")
    mover:StartMoving()
    mover:SetUserPlaced(false)
end

local function attach(window, frame)
    local handle, clickPending
    if window.key == "bags" then
        -- Keep Blizzard's title hitbox, hover behavior and global menu-click routing.
        handle = CreateFrame("Button", nil, frame, "ContainerFramePortraitButtonRouterTemplate")
        local nativePress = handle:GetScript("OnMouseDown")
        handle:RegisterForClicks("LeftButtonUp")
        handle:SetScript("OnMouseDown", function(self, button, ...)
            if button == "LeftButton" then
                clickPending = not IsShiftKeyDown()
            else
                nativePress(self, button, ...)
            end
        end)
        handle:SetScript("OnClick", function(self, button)
            if clickPending and button == "LeftButton" then
                clickPending = nil
                nativePress(self, button)
            end
        end)
    else
        handle = CreateFrame("Frame", nil, frame)
        handle:SetPoint("TOPLEFT", frame, "TOPLEFT", 64, -3)
        handle:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -48, -3)
        handle:SetHeight(20)
    end
    window.handle = handle
    handle:SetFrameLevel(frame:GetFrameLevel() + 5)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")

    handle:SetScript("OnDragStart", function()
        clickPending = nil
        startMoving(window)
    end)
    handle:SetScript("OnDragStop", function()
        if movingWindow == window then
            stopMoving(true)
        end
    end)
    handle:SetScript("OnHide", function()
        clickPending = nil
        if movingWindow == window then
            stopMoving(false)
        end
    end)

    -- Coalesce individual anchor and size changes until the geometry settles.
    local pending = false
    local function queuePosition()
        if window.placing or pending or not options.enabled or (movingWindow ~= window and not options.positions[window.key])
            or InCombatLockdown() or not frame:IsVisible() or frame:GetParent() ~= UIParent then
            return
        end
        pending = true
        C_Timer.After(0, function()
            pending = false
            applyPosition(window)
        end)
    end
    hooksecurefunc(frame, "SetPoint", queuePosition)
    if window.key == "bags" then
        -- Opening the combined bag runs another anchor pass after OnShow.
        hooksecurefunc("UpdateContainerFrameAnchors", function()
            if options.positions.bags then applyPosition(window) end
        end)
    elseif window.layoutMethod and frame[window.layoutMethod] then
        hooksecurefunc(frame, window.layoutMethod, queuePosition)
    end
    frame:HookScript("OnShow", queuePosition)
    frame:HookScript("OnSizeChanged", queuePosition)
end

function module.Refresh()
    events:UnregisterAllEvents()
    if options.enabled or InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    if InCombatLockdown() then
        return
    end
    if options.enabled then
        events:RegisterEvent("DISPLAY_SIZE_CHANGED")
        events:RegisterEvent("UI_SCALE_CHANGED")
    end
    local restoreBagLayout = false
    for _, window in ipairs(windows) do
        local frame = _G[window.name]
        if options.enabled and not window.handle then
            if not frame then
                events:RegisterEvent("ADDON_LOADED")
            elseif frame:GetParent() == UIParent then
                attach(window, frame)
            end
        end
        if window.handle then
            window.handle:SetShown(options.enabled and frame:GetParent() == UIParent)
            if options.enabled and options.positions[window.key] then
                applyPosition(window)
            elseif window.moved then
                window.moved = nil
                if frame:GetParent() == UIParent then
                    if window.restore and frame:IsVisible() then window.restore(frame) end
                    restoreBagLayout = true
                end
            end
        end
    end
    -- Blizzard uses the bank's right edge when choosing the bag scale.
    if restoreBagLayout then UpdateContainerFrameAnchors() end
end

events:SetScript("OnEvent", function(_, event, addon)
    if event ~= "ADDON_LOADED" or addon == "Blizzard_UIPanels_Game" then
        module.Refresh()
    end
end)

function module.Initialize(db)
    if type(db.movableBags) ~= "table" then
        db.movableBags = {}
    end
    options = db.movableBags
    if type(options.enabled) ~= "boolean" then
        options.enabled = module.defaultEnabled
    end
    if type(options.positions) ~= "table" then
        options.positions = {}
    end
    module.Refresh()
end

function module.IsEnabled()
    return options.enabled
end

function module.SetEnabled(enabled)
    options.enabled = enabled
    if not enabled then
        stopMoving(false)
    end
    module.Refresh()
end

function module.ResetPositions()
    stopMoving(false)
    wipe(options.positions)
    module.Refresh()
end
