-- Settings is a center panel. A direct SettingsPanel:Show() misses the
-- preceding dismissal of other panels, UISpecialFrames and bags.
local function noop() end

local function showMock(panel)
    if AuctionHouseFrame then AuctionHouseFrame:Hide() end
    for _, name in ipairs(UISpecialFrames) do
        local frame = _G[name]
        if frame and frame:IsShown() then frame:Hide() end
    end
    if CloseAllBags then CloseAllBags() end
    panel:Show()
end

local function nativeOpener(addOns, panel)
    local function read(path)
        local file = assert(io.open(addOns .. "/" .. path, "r"))
        local text = file:read("*a")
        file:close()
        return text
    end
    local source = read("Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua")
    local function range(first, last)
        local start = assert(source:find(first, 1, true), first)
        local stop = assert(source:find(last, start + #first, true), last)
        return source:sub(start, stop - 1)
    end
    local manager = { RepairUIPanelState = noop, UpdateScaleForFit = noop }
    local env = setmetatable({
        SettingsPanel = panel, FramePositionDelegate = manager, UIPanelWindows = {},
        UnitIsDead = noop, C_CatalogShop = { IsShop2Enabled = noop }, C_Glue = { IsOnGlueScreen = noop },
        UpdateUIPanelPositions = noop, CloseAllBags = CloseAllBags or noop,
        HideUIPanel = function(frame) if frame then frame:Hide() end end,
    }, { __index = _G })
    function env.securecall(name, ...) return env[name](...) end
    function env.RegisterUIPanel(frame, attrs)
        assert(frame == panel)
        env.UIPanelWindows.SettingsPanel = attrs
    end
    function env.GetUIPanelAttribute(frame, key) return env.UIPanelWindows[frame.name][key] end
    function env.GetUIPanel(area)
        if area == "center" and panel:IsShown() then return panel end
        if AuctionHouseFrame and AuctionHouseFrame:IsShown() and env.UIPanelWindows.AuctionHouseFrame.area == area then
            return AuctionHouseFrame
        end
    end
    function manager:GetUIPanel(area) return env.GetUIPanel(area) end
    function manager:SetUIPanel(area, frame)
        assert(area == "center" and frame == panel)
        frame:Show()
    end
    local function run(code) setfenv(assert(loadstring(code, "@Forever/SettingsPanel")), env)() end
    run(read("Blizzard_Settings_Shared/Blizzard_Registration.lua"))
    if AuctionHouseFrame then
        local auction = read("Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseFrame.lua")
        run(assert(auction:match('UIPanelWindows%["AuctionHouseFrame"%][^\n]*')))
    end
    run(range("function FramePositionDelegate:ShowUIPanel(", "function FramePositionDelegate:ShowUIPanelFailed(")
        .. range("function CanOpenPanels()", "function CloseAllWindows("))
    return function() manager:ShowUIPanel(panel) end, env.CanOpenPanels
end

return function(addOns)
    local panel = CreateFrame("Frame", "SettingsPanel")
    panel:Hide()
    local show, canOpenPanels = showMock
    if addOns then show, canOpenPanels = nativeOpener(addOns, panel) end
    function panel:HasUnappliedSettings() return self.pending end
    function panel:ClearSearchBox() self.search = "" end
    function panel:Close(skipMenu)
        assert(skipMenu and not self.pending and not InCombatLockdown())
        if not self.blocked then self:Hide() end
    end
    function Settings.OpenToCategory(id)
        if not panel:IsShown() then show(panel) end
        -- SelectCategory only clears the search when the selection changes.
        if panel.category ~= id then panel:ClearSearchBox() end
        panel.category = id
    end
    return canOpenPanels
end
