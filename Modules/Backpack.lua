local _, ns = ...
local L = ns.L

local module = { defaultEnabled = false }
ns.Backpack = module

local COLUMNS, BUTTON_SIZE, SPACING = 12, 37, 3
local STRIDE = BUTTON_SIZE + SPACING
local WIDTH = 24 + COLUMNS * STRIDE - SPACING
local events = CreateFrame("Frame")
local options, window, templatesReady
local bags, buttons, visibleButtons = {}, {}, {}
local sizes, layoutReady = {}, false

for _, id in ipairs({ Enum.BagIndex.Backpack, Enum.BagIndex.Bag_1, Enum.BagIndex.Bag_2,
    Enum.BagIndex.Bag_3, Enum.BagIndex.Bag_4, Enum.BagIndex.Keyring, Enum.BagIndex.ReagentBag }) do
    bags[#bags + 1] = id
end

local function stopMoving()
    if window then window:StopMovingOrSizing() end
end

local function updateMoney()
    local money = GetMoney()
    if not issecretvalue(money) and type(money) == "number" then
        window.Money:SetText(MoneyFormatterUtil.FormatMoney(money, MoneyFormatterPresets.CompactWithZero))
    end
end

local function readSizes()
    local result = {}
    for _, bag in ipairs(bags) do
        local count
        if bag == Enum.BagIndex.Keyring then count = GetKeyRingSize()
        else count = C_Container.GetContainerNumSlots(bag) end
        if issecretvalue(count) or type(count) ~= "number" then return end
        if bag == Enum.BagIndex.Backpack and count == 0 then return end
        result[bag] = count
    end
    return result
end

local function layout(counts)
    wipe(visibleButtons)
    local y, index = 64, 0
    for _, bag in ipairs(bags) do
        if bag == Enum.BagIndex.ReagentBag then
            y = y + math.ceil(index / COLUMNS) * STRIDE + 8
            window.Divider:SetPoint("TOPLEFT", 12, -y)
            window.ReagentLabel:SetPoint("TOPLEFT", 12, -y - 5)
            window.Divider:SetShown(counts[bag] > 0)
            window.ReagentLabel:SetShown(counts[bag] > 0)
            if counts[bag] > 0 then y = y + 25 end
            index = 0
        end
        local group = buttons[bag]
        if not group then
            local parent = CreateFrame("Frame", nil, window)
            parent:SetAllPoints()
            parent:SetID(bag)
            group = { parent = parent }
            buttons[bag] = group
        end
        -- Prepare current slots before combat; keep each button bound to the same bag and slot.
        for slot = #group + 1, counts[bag] do
            local button = CreateFrame("ItemButton", nil, group.parent, "ContainerFrameItemButtonTemplate")
            button:SetID(slot)
            button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
            group[slot] = button
        end
        for slot, button in ipairs(group) do
            button:SetShown(slot <= counts[bag])
            if slot <= counts[bag] then
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", window, "TOPLEFT", 12 + (index % COLUMNS) * STRIDE,
                    -y - math.floor(index / COLUMNS) * STRIDE)
                visibleButtons[#visibleButtons + 1] = button
                index = index + 1
            end
        end
    end
    local height = y + math.ceil(index / COLUMNS) * STRIDE + 34
    window:SetSize(WIDTH, height)
    window:SetScale(math.min(1, (UIParent:GetHeight() - 40) / height))
    sizes, layoutReady = counts, true
end

local function refresh()
    events:SetScript("OnUpdate", nil)
    if not options.enabled or not window then return false end
    window:CancelRefresh()
    local counts = readSizes()
    if not counts then return false end
    for _, bag in ipairs(bags) do
        if counts[bag] ~= sizes[bag] then layoutReady = false end
    end
    if not layoutReady then
        if InCombatLockdown() then
            window:Hide()
            return false
        end
        layout(counts)
    end
    if window:IsShown() then
        ContainerFrameMixin.AddItemsForRefresh(window)
        updateMoney()
    end
    return true
end

local function queueRefresh()
    if options.enabled and window then events:SetScript("OnUpdate", refresh) end
end

local function createWindow()
    if window or not templatesReady or InCombatLockdown() then return end
    window = CreateFrame("Frame", "LitePlusBackpack", UIParent, "BasicFrameTemplateWithInset")
    window:Hide()
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window.TitleText:SetText(L.BACKPACK_PREVIEW)
    table.insert(UISpecialFrames, "LitePlusBackpack")

    -- The native renderer iterates these buttons; click, drag, split and tooltip scripts stay native.
    window.EnumerateValidItems = function() return ipairs(visibleButtons) end
    window.CancelRefresh = ContainerFrameMixin.CancelRefresh
    window.UpdateItems = ContainerFrameMixin.UpdateItems
    local handle = CreateFrame("Frame", nil, window)
    handle:SetPoint("TOPLEFT", 8, -2)
    handle:SetPoint("TOPRIGHT", -32, -2)
    handle:SetHeight(23)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        if not InCombatLockdown() then window:StartMoving() end
    end)
    handle:SetScript("OnDragStop", stopMoving)

    window.Search = CreateFrame("EditBox", nil, window, "SearchBoxTemplate")
    window.Search:SetPoint("TOPLEFT", 18, -31)
    window.Search:SetPoint("TOPRIGHT", -12, -31)
    window.Search:SetHeight(22)
    window.Search:SetAutoFocus(false)
    window.Search:HookScript("OnTextChanged", function(self)
        if window:IsShown() and not self:IsInIMECompositionMode() then
            C_Container.SetItemSearch(self:GetText())
            queueRefresh()
        end
    end)
    window.Search:HookScript("OnEscapePressed", function(self) self:ClearFocus() end)
    window.Divider = window:CreateTexture(nil, "ARTWORK")
    window.Divider:SetSize(WIDTH - 24, 1)
    window.Divider:SetColorTexture(0.5, 0.5, 0.5, 0.7)
    window.ReagentLabel = window:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    window.ReagentLabel:SetText(L.BACKPACK_REAGENTS)
    window.Money = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    window.Money:SetPoint("BOTTOMRIGHT", -12, 11)
    window:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_MONEY" then updateMoney() else queueRefresh() end
    end)
    window:SetScript("OnShow", function()
        for _, event in ipairs({ "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "INVENTORY_SEARCH_UPDATE",
            "QUEST_LOG_UPDATE", "PLAYER_MONEY" }) do
            window:RegisterEvent(event)
        end
        C_Container.SetItemSearch(window.Search:GetText())
        refresh()
    end)
    window:SetScript("OnHide", function()
        window:UnregisterAllEvents()
        window:CancelRefresh()
        stopMoving()
        window.Search:ClearFocus()
        window.Search:SetText("")
        -- Container search is shared with Blizzard's bag and bank UI.
        C_Container.SetItemSearch(BagItemSearchBox:GetText())
    end)
end

function module.Toggle()
    if not options.enabled then
        print(L.BACKPACK_PREVIEW_DISABLED)
        return
    end
    if window and window:IsShown() then window:Hide(); return end
    createWindow()
    if not window or not refresh() then
        print(L.BACKPACK_PREVIEW_WAIT)
        return
    end
    window:Show()
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        stopMoving()
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ENTERING_WORLD" then
        createWindow()
        queueRefresh()
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        layoutReady = false
        queueRefresh()
    else
        queueRefresh()
    end
end)

function module.IsEnabled()
    return options.enabled
end

function module.SetEnabled(enabled)
    options.enabled = enabled
    events:UnregisterAllEvents()
    events:SetScript("OnUpdate", nil)
    if not enabled then
        if window then window:Hide() end
        return
    end
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
        "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }) do
        events:RegisterEvent(event)
    end
    createWindow()
    queueRefresh()
end

function module.Initialize(saved)
    if type(saved.backpackPreview) ~= "table" then saved.backpackPreview = {} end
    options = saved.backpackPreview
    if type(options.enabled) ~= "boolean" then options.enabled = module.defaultEnabled end
    SLASH_LITEPLUSBACKPACK1 = "/lpbags"
    SlashCmdList.LITEPLUSBACKPACK = module.Toggle
    EventUtil.ContinueOnAddOnLoaded("Blizzard_UIPanels_Game", function()
        templatesReady = true
        if options.enabled then createWindow(); queueRefresh() end
    end)
    module.SetEnabled(options.enabled)
end
