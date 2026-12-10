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
    TRACK_INVENTORY_TOOLTIP = "在物品提示中查看背包和个人银行数量。打开银行时更新银行记录。鼠标移到背包底部的钱币上可查看各角色的金币。",
    QUANTITY = "数量",
    BAGS_LABEL = "背包：",
    BANK_LABEL = "银行：",
    NOT_RECORDED = "未记录",
    TOTAL = "合计",
    CHARACTER_GOLD = "角色金币",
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
    L.TRACK_INVENTORY_TOOLTIP = "Show bag and personal bank counts in item tooltips. Visit the bank to update its record. Hover over the coins in your backpack to see each character's gold."
    L.QUANTITY = "Quantity"
    L.BAGS_LABEL = "Bags: "
    L.BANK_LABEL = "Bank: "
    L.NOT_RECORDED = "Not recorded"
    L.TOTAL = "Total"
    L.CHARACTER_GOLD = "Character gold"
    L.NO_INVENTORY_DATA = "No character gold has been recorded yet."
end
