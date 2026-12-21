local mock = { frames = {}, methods = {}, initiallyShown = true }
local methods = mock.methods

function methods:SetScript(event, fn) self.scripts[event] = fn end
function methods:GetScript(event) return self.scripts[event] end
function methods:HookScript(event, fn)
    local old = self.scripts[event]
    self.scripts[event] = function(...)
        if old then old(...) end
        fn(...)
    end
end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:IsEventRegistered(event) return self.events[event] == true end
function methods:HasAccessConstraints() return false end
function methods:HasAnyForbiddenAspects() return false end
methods.RegisterUnitEvent = methods.RegisterEvent
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:UnregisterAllEvents() wipe(self.events) end

function mock.fire(event, ...)
    for _, frame in ipairs(mock.frames) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end

function methods:GetParent() return self.parent end
function methods:IsShown() return self.shown end
function methods:SetShown(value)
    value = not not value
    if self.shown == value then return end
    self.shown = value
    local fn = self.scripts[value and "OnShow" or "OnHide"]
    if fn then fn(self) end
end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end
function methods:Raise() self.raised = true end
function methods:SetEnabled(value) self.enabled = value end
function methods:IsEnabled() return self.enabled ~= false end
function methods:SetMotionScriptsWhileDisabled(value) self.motionWhileDisabled = value end
function methods:SetChecked(value) self.checked = value end
function methods:GetChecked() return self.checked or false end
function methods:IsMouseOver() return false end
function methods:IsTruncated() return self.truncated end
function methods:SetTitle(title) self.title = title end
function methods:SetText(value)
    self.text = tostring(value)
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text end
-- Conservative layout check for plain text. The client supplies the actual font metrics.
function mock.estimateTextWidth(text)
    local _, wide = text:gsub("[\194-\244]", "")
    local _, latin = text:gsub("[!-~]", "")
    local _, spaces = text:gsub(" ", "")
    return wide * 16 + latin * 7 + spaces * 4
end

function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:SetHeight(height) self.height = height end
function methods:GetHeight() return self.height end
function methods:StartMoving() self.moving = true end
function methods:StopMovingOrSizing() self.moving = false end
function methods:CreateTexture() return CreateFrame("Texture", nil, self) end
function methods:CreateFontString() return CreateFrame("FontString", nil, self) end
function methods:ClearLines() self.lines = {} end
function methods:SetOwner(owner) self.owner = owner end
function methods:IsOwned(owner) return self.owner == owner end
function methods:AddLine(...) self.lines[#self.lines + 1] = { ... } end
methods.AddDoubleLine = methods.AddLine

local function noop() end
for _, name in ipairs({ "SetPoint", "SetWidth", "SetJustifyH", "SetWordWrap", "SetColorTexture", "SetAutoFocus",
    "SetMaxLetters", "SetTextColor", "SetHighlightTexture", "SetAtlas", "SetTexture", "SetAllPoints",
    "SetHitRectInsets", "SetTexCoord", "EnableMouseWheel", "SetFrameStrata", "SetMovable",
    "SetClampedToScreen", "RegisterForDrag", "ClearFocus", "EnableMouse", "SetToplevel",
    "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "SetVertexColor", "ClearAllPoints" }) do
    methods[name] = noop
end

-- Replays with native templates can extend the frame after this call.
function mock.create(kind, name, parent, template)
    local frame = setmetatable({ name = name, parent = parent, template = template, scripts = {}, events = {},
        shown = mock.initiallyShown, text = "" }, { __index = methods })
    if kind == "GameTooltip" then frame:ClearLines() end
    mock.frames[#mock.frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end
CreateFrame = mock.create

MenuUtil = {}
function MenuUtil.CreateContextMenu(owner, build)
    local menu = { owner = owner, rows = {} }
    function menu:CreateTitle(text) self.rows[#self.rows + 1] = { text = text } end
    function menu:CreateButton(text, callback)
        local row = { text = text, callback = callback, SetEnabled = methods.SetEnabled }
        self.rows[#self.rows + 1] = row
        return row
    end
    mock.menu = menu
    build(owner, menu)
end

return mock
