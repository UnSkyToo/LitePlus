local _, ns = ...

local L = {
    MINIMAP = "小地图",
    SHOW_MINIMAP_BUTTON = "显示小地图按钮",
    MINIMAP_BUTTON_HINT = "非战斗时左键点击可打开 LitePlus 设置。",
    MINIMAP_DRAG_HINT = "按住左键可沿圆形小地图边缘拖动。",
    DEFAULT_WINDOWS = "原生窗口",
    MOVE_BAGS = "移动整合背包和银行窗口",
    MOVE_BAGS_TOOLTIP = "拖动原生整合背包或银行的标题栏，分别记住两个窗口的位置。",
    BAG_POSITIONS = "背包和银行位置",
    RESET_POSITIONS = "重置位置",
    CHARACTER_INVENTORY = "角色库存",
    TRACK_INVENTORY = "记录金币和物品数量",
    TRACK_INVENTORY_TOOLTIP = "记录登录过的角色，在物品提示中分列背包数量和个人银行上次记录的数量。打开银行时更新银行记录。",
    BAG_COUNT = "背包 %d",
    LAST_BAG_COUNT = "背包上次记录 %d",
    BAGS_NOT_RECORDED = "背包尚未记录",
    LAST_BANK_COUNT = "银行上次记录 %d",
    BANK_NOT_RECORDED = "银行尚未记录",
    TOTAL = "合计",
    CHARACTER_GOLD = "角色金币",
    SHOW_GOLD = "查看角色金币",
    NO_INVENTORY_DATA = "尚无角色金币记录。",
}
ns.L = L

local locale = GetLocale()
if locale == "enUS" or locale == "enGB" then
    L.MINIMAP = "Minimap"
    L.SHOW_MINIMAP_BUTTON = "Show minimap button"
    L.MINIMAP_BUTTON_HINT = "Left-click outside combat to open LitePlus settings."
    L.MINIMAP_DRAG_HINT = "Drag to move the button around the round minimap."
    L.DEFAULT_WINDOWS = "Default windows"
    L.MOVE_BAGS = "Move backpack and bank"
    L.MOVE_BAGS_TOOLTIP = "Drag the title bars of the default combined backpack and bank. Each window remembers its own position."
    L.BAG_POSITIONS = "Backpack and bank positions"
    L.RESET_POSITIONS = "Reset positions"
    L.CHARACTER_INVENTORY = "Character inventory"
    L.TRACK_INVENTORY = "Track gold and item counts"
    L.TRACK_INVENTORY_TOOLTIP = "Show bag counts and last recorded personal bank counts for each character in item tooltips. Visit the bank to update its record."
    L.BAG_COUNT = "Bags: %d"
    L.LAST_BAG_COUNT = "Bags last seen: %d"
    L.BAGS_NOT_RECORDED = "Bags not recorded"
    L.LAST_BANK_COUNT = "Bank last seen: %d"
    L.BANK_NOT_RECORDED = "Bank not recorded"
    L.TOTAL = "Total"
    L.CHARACTER_GOLD = "Character gold"
    L.SHOW_GOLD = "Show character gold"
    L.NO_INVENTORY_DATA = "No character gold has been recorded yet."
end
