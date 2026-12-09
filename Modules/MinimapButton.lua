local addonName, ns = ...
local L = ns.L

local module = { defaultEnabled = true }
ns.MinimapButton = module

local options, button

local function placeButton()
    if not options.enabled or button:GetParent() ~= Minimap or not button:IsVisible() then
        return
    end
    local angle = math.rad(options.angle)
    local x = math.cos(angle) * (Minimap:GetWidth() / 2 + 5)
    local y = math.sin(angle) * (Minimap:GetHeight() / 2 + 5)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function followCursor(self)
    if self:GetParent() ~= Minimap then
        return
    end
    local centerX, centerY = Minimap:GetCenter()
    if not centerX then
        return
    end
    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local x, y = cursorX / scale - centerX, cursorY / scale - centerY
    if x == 0 and y == 0 then
        return
    end
    local angle = math.deg(math.atan2(y, x)) % 360
    if angle ~= options.angle then
        options.angle = angle
        placeButton()
    end
end

local function stopDragging(self, savePosition)
    if self:GetScript("OnUpdate") ~= followCursor then
        return
    end
    self:SetScript("OnUpdate", nil)
    if savePosition and self:IsVisible() then
        followCursor(self)
    end
end

local function hideTooltip(self)
    if GameTooltip:IsOwned(self) then
        GameTooltip:Hide()
    end
end

local function createButton()
    button = CreateFrame("Button", "LitePlusMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(24, 24)
    background:SetPoint("CENTER")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\" .. addonName .. "\\Media\\MinimapIcon.png")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(50, 50)
    border:SetPoint("TOPLEFT")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    button:SetScript("OnClick", ns.OpenSettings)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(addonName)
        GameTooltip:AddLine(L.MINIMAP_BUTTON_HINT, 1, 1, 1, true)
        if self:GetParent() == Minimap then
            GameTooltip:AddLine(L.MINIMAP_DRAG_HINT, 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnDragStart", function(self)
        if self:GetParent() ~= Minimap then
            return
        end
        hideTooltip(self)
        self:SetScript("OnUpdate", followCursor)
    end)
    button:SetScript("OnDragStop", function(self)
        stopDragging(self, true)
    end)
    button:SetScript("OnHide", function(self)
        stopDragging(self)
        hideTooltip(self)
    end)
    button:SetScript("OnShow", placeButton)
    local wasOnMinimap = button:GetParent() == Minimap
    hooksecurefunc(button, "SetParent", function(self)
        local onMinimap = self:GetParent() == Minimap
        if onMinimap == wasOnMinimap then
            return
        end
        wasOnMinimap = onMinimap
        if onMinimap then
            -- Collectors can restore their old anchor after calling SetParent.
            C_Timer.After(0, placeButton)
        else
            stopDragging(self)
        end
    end)
    Minimap:HookScript("OnSizeChanged", placeButton)
    placeButton()
end

local function refresh()
    if options.enabled and not button and Minimap then
        createButton()
    end
    if button then
        button:SetShown(options.enabled)
    end
end

function module.Initialize(db)
    if type(db.minimapButton) ~= "table" then
        db.minimapButton = {}
    end
    options = db.minimapButton
    if type(options.enabled) ~= "boolean" then
        options.enabled = module.defaultEnabled
    end
    if type(options.angle) ~= "number" or not (options.angle >= 0 and options.angle < 360) then
        options.angle = 155
    end
    EventUtil.ContinueOnPlayerLogin(refresh)
end

function module.IsEnabled()
    return options.enabled
end

function module.SetEnabled(enabled)
    options.enabled = enabled
    refresh()
end
