local _, ns = ...

local L = {
    DEFAULT_WINDOWS = "原生窗口",
    MOVE_BAGS = "移动整合背包和银行窗口",
    MOVE_BAGS_TOOLTIP = "拖动原生整合背包或银行的标题栏，分别记住两个窗口的位置。",
    BAG_POSITIONS = "背包和银行位置",
    RESET_POSITIONS = "重置位置",
}
ns.L = L

local locale = GetLocale()
if locale == "enUS" or locale == "enGB" then
    L.DEFAULT_WINDOWS = "Default windows"
    L.MOVE_BAGS = "Move backpack and bank"
    L.MOVE_BAGS_TOOLTIP = "Drag the title bars of the default combined backpack and bank. Each window remembers its own position."
    L.BAG_POSITIONS = "Backpack and bank positions"
    L.RESET_POSITIONS = "Reset positions"
end
