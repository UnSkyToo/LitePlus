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
    CHARACTER_RECORDS = "已记录的角色",
    DELETE_CHARACTER_RECORD = "删除角色记录",
    DELETE_CHARACTER_CONFIRM = "删除「%s」在 LitePlus 中的背包、个人银行和金币记录？",
    CURRENT_CHARACTER = "%s（当前角色）",
    NO_CHARACTER_RECORDS = "暂无角色记录",
    TRACK_INVENTORY = "记录金币和物品数量",
    TRACK_INVENTORY_TOOLTIP = "在物品提示中查看背包和个人银行数量。打开银行时更新银行记录。鼠标移到背包底部的钱币上可查看各角色的金币。",
    QUANTITY = "数量",
    ITEM_TIPS = "物品Tips增强",
    ITEM_TIPS_HINT = "显示物品等级，并在可用装备下逐行显示本职业各专精的属性评分变化。1–59 级使用练级权重，60 级使用 PvE 权重。",
    AUCTION_PRICES = "显示拍卖行价格",
    AUCTION_PRICES_HINT = "显示最近记录的拍卖参考单价。按住 Shift 查看整组参考价和记录时间。在原生拍卖行手动扫描全部价格，平时浏览和搜索会更新已看到的报价。关闭后保留记录。",
    AUCTION_VENDOR = "商人",
    AUCTION_PRICE = "拍卖",
    AUCTION_UNKNOWN = "未知",
    AUCTION_STACK = "%s（%d）",
    AUCTION_PRICE_TIME = "上次记录：%s",
    AUCTION_SCAN = "扫描价格",
    AUCTION_SCAN_WAITING = "等待拍卖行数据…",
    AUCTION_SCAN_PROGRESS = "读取价格 %d/%d",
    AUCTION_SCAN_RESOLVING = "整理价格：%d 条",
    AUCTION_SCAN_COOLDOWN = "扫描价格（%02d:%02d）",
    AUCTION_SCAN_INCOMPLETE_COOLDOWN = "扫描未完成（%02d:%02d）",
    AUCTION_SCAN_PARTIAL_COOLDOWN = "部分已更新（%02d:%02d）",
    AUCTION_SCAN_HINT = "手动扫描当前拍卖行，保存参考价格。完整扫描约有 15 分钟的账号共用冷却。扫描完成前请保持拍卖行打开。",
    AUCTION_SCAN_LAST = "上次完整扫描：%s",
    AUCTION_SCAN_DONE = "价格扫描完成，读取 %d 种物品。",
    AUCTION_SCAN_PARTIAL = "价格扫描结束，读取 %d 种物品；%d 种物品资料未就绪，保留对应已有记录。",
    AUCTION_SCAN_FAILED = "价格扫描未完成，保留已有记录。请在冷却结束后重试。",
    AUCTION_SCAN_CANCELLED = "价格扫描已取消，保留已有记录。",
    GEAR_NO_COMPARISON = "暂无可比较的装备",
    GEAR_NO_BASE = "无基准分",
    GEAR_SMALL_GAIN = "提升 <0.1%",
    GEAR_SMALL_LOSS = "降低 <0.1%",
    GEAR_SPECS = {
        arms = "武器", fury = "狂暴", protection = "防护", holy = "神圣", retribution = "惩戒",
        beastmastery = "野兽控制", marksmanship = "射击", survival = "生存", assassination = "刺杀",
        combat = "战斗", subtlety = "敏锐", discipline = "戒律", shadow = "暗影", elemental = "元素",
        enhancement = "增强", restoration = "恢复", arcane = "奥术", fire = "火焰", frost = "冰霜",
        affliction = "痛苦", demonology = "恶魔学识", destruction = "毁灭", balance = "平衡", feral = "野性",
    },
    BAGS_LABEL = "背包：",
    BANK_LABEL = "银行：",
    TOTAL = "合计",
    CHARACTER_GOLD = "角色金币",
    NO_INVENTORY_DATA = "尚无角色金币记录。",
    LEVELING_ZONES = "练级地图",
    SHOW_LEVELING_ZONES = "显示练级地图按钮",
    SHOW_QUEST_PINS = "在区域地图上标记可接任务",
    QUEST_PINS_HINT = "鼠标移到黄色感叹号上可查看该地点能接的一次性任务名称。",
    ZONE_BUTTON_HINT = "点击查看练级地图，按住左键可拖动按钮。",
    ZONE_LOADING = "正在读取角色任务…",
    ZONE_MAP = "地图",
    ZONE_TODO = "适级待做",
    ZONE_EASY = "同级及以下",
    ZONE_COMPARE = "%s 个待做 · %s 个同级及以下",
    ZONE_HEADING = "%d 级 · 练级地图",
    ZONE_PREVIEW_HEADING = "练级地图 · 预览 %d 级",
    ZONE_PREVIEW = "预览 %d 级",
    ZONE_BACK = "返回当前 %d 级",
    ZONE_MAP_ID = "地图 #%d",
    ZONE_QUEST_ID = "任务 #%d",
    ZONE_READY = "待交",
    ZONE_READY_UNKNOWN = "待交 · 交付地未知",
    ZONE_ACTIVE = "进行中",
    ZONE_AVAILABLE = "可接",
    ZONE_PICKUP_IN = "可接 · 在%s接取",
    ZONE_PICKUP_UNKNOWN = "可接 · 接取地未知",
    ZONE_CLICK_ALL = "点击展开完整列表",
    ZONE_NO_TASKS = "暂无适级待做任务",
    ZONE_WORK_XP = "待做任务已知基础经验 %s",
    ZONE_WORK_XP_UNKNOWN = "待做任务基础经验未知",
    ZONE_PERCENT = "（约合当前等级的 %s）",
    ZONE_KNOWN = " · 已知 %d/%d",
    ZONE_TURNINS = "可在这里交付 %s 个 · 已知经验 %s",
    ZONE_TURNINS_UNKNOWN = "可在这里交付 %d 个 · 经验未知",
    ZONE_MISSING_TURNIN_XP = " · %d 个经验未知",
    ZONE_ENOUGH_XP = "交付这些任务预计可以升级",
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
    L.CHARACTER_RECORDS = "Recorded characters"
    L.DELETE_CHARACTER_RECORD = "Delete character record"
    L.DELETE_CHARACTER_CONFIRM = "Delete the LitePlus bag, personal bank, and gold records for %s?"
    L.CURRENT_CHARACTER = "%s (current character)"
    L.NO_CHARACTER_RECORDS = "No recorded characters"
    L.TRACK_INVENTORY = "Track gold and item counts"
    L.TRACK_INVENTORY_TOOLTIP = "Show bag and personal bank counts in item tooltips. Visit the bank to update its record. Hover over the coins in your backpack to see each character's gold."
    L.QUANTITY = "Quantity"
    L.ITEM_TIPS = "Enhanced item tooltips"
    L.ITEM_TIPS_HINT = "Show item level and a stat-score change for each talent tree on usable equipment. Scores use leveling weights at levels 1–59 and PvE weights at level 60."
    L.AUCTION_PRICES = "Show auction prices"
    L.AUCTION_PRICES_HINT = "Show the last recorded auction reference price per item. Hold Shift for the stack estimate and record time. Manually scan all prices at the default auction house; browsing and searches update observed quotes. Disabling keeps your records."
    L.AUCTION_VENDOR = "Vendor"
    L.AUCTION_PRICE = "Auction"
    L.AUCTION_UNKNOWN = "Unknown"
    L.AUCTION_STACK = "%s (%d)"
    L.AUCTION_PRICE_TIME = "Last recorded: %s"
    L.AUCTION_SCAN = "Scan prices"
    L.AUCTION_SCAN_WAITING = "Waiting for auction data…"
    L.AUCTION_SCAN_PROGRESS = "Reading prices %d/%d"
    L.AUCTION_SCAN_RESOLVING = "Finishing prices: %d"
    L.AUCTION_SCAN_COOLDOWN = "Scan prices (%02d:%02d)"
    L.AUCTION_SCAN_INCOMPLETE_COOLDOWN = "Scan incomplete (%02d:%02d)"
    L.AUCTION_SCAN_PARTIAL_COOLDOWN = "Partly updated (%02d:%02d)"
    L.AUCTION_SCAN_HINT = "Manually scan this auction house and save reference prices. Full scans have an approximately 15-minute account-wide cooldown. Keep the auction house open until the scan finishes."
    L.AUCTION_SCAN_LAST = "Last full scan: %s"
    L.AUCTION_SCAN_DONE = "Price scan complete: %d items read."
    L.AUCTION_SCAN_PARTIAL = "Price scan ended: %d items read; data for %d items was unavailable, so their previous records were kept."
    L.AUCTION_SCAN_FAILED = "Price scan did not finish. Previous records were kept. Try again after the cooldown."
    L.AUCTION_SCAN_CANCELLED = "Price scan cancelled. Previous records were kept."
    L.GEAR_NO_COMPARISON = "No equipment to compare"
    L.GEAR_NO_BASE = "No baseline"
    L.GEAR_SMALL_GAIN = "Gain <0.1%"
    L.GEAR_SMALL_LOSS = "Loss <0.1%"
    L.GEAR_SPECS = {
        arms = "Arms", fury = "Fury", protection = "Protection", holy = "Holy", retribution = "Retribution",
        beastmastery = "Beast Mastery", marksmanship = "Marksmanship", survival = "Survival",
        assassination = "Assassination", combat = "Combat", subtlety = "Subtlety", discipline = "Discipline",
        shadow = "Shadow", elemental = "Elemental", enhancement = "Enhancement", restoration = "Restoration",
        arcane = "Arcane", fire = "Fire", frost = "Frost", affliction = "Affliction",
        demonology = "Demonology", destruction = "Destruction", balance = "Balance", feral = "Feral",
    }
    L.BAGS_LABEL = "Bags: "
    L.BANK_LABEL = "Bank: "
    L.TOTAL = "Total"
    L.CHARACTER_GOLD = "Character gold"
    L.NO_INVENTORY_DATA = "No character gold has been recorded yet."
    L.LEVELING_ZONES = "Leveling zones"
    L.SHOW_LEVELING_ZONES = "Show leveling zone button"
    L.SHOW_QUEST_PINS = "Show available quests on zone maps"
    L.QUEST_PINS_HINT = "Hover over a yellow exclamation mark to see the one-time quests available at that location."
    L.ZONE_BUTTON_HINT = "Click for leveling zones. Drag to move the button."
    L.ZONE_LOADING = "Reading character quests…"
    L.ZONE_MAP = "Zone"
    L.ZONE_TODO = "To do"
    L.ZONE_EASY = "At or below level"
    L.ZONE_COMPARE = "%s to do · %s at or below level"
    L.ZONE_HEADING = "Level %d · Leveling zones"
    L.ZONE_PREVIEW_HEADING = "Leveling zones · Preview %d"
    L.ZONE_PREVIEW = "Preview level %d"
    L.ZONE_BACK = "Back to level %d"
    L.ZONE_MAP_ID = "Zone #%d"
    L.ZONE_QUEST_ID = "Quest #%d"
    L.ZONE_READY = "Ready to turn in"
    L.ZONE_READY_UNKNOWN = "Ready · turn-in zone unknown"
    L.ZONE_ACTIVE = "In progress"
    L.ZONE_AVAILABLE = "Available"
    L.ZONE_PICKUP_IN = "Pick up in %s"
    L.ZONE_PICKUP_UNKNOWN = "Available · pickup zone unknown"
    L.ZONE_CLICK_ALL = "Click for the full list"
    L.ZONE_NO_TASKS = "No level-appropriate quests to do"
    L.ZONE_WORK_XP = "Known base XP from quests to do: %s"
    L.ZONE_WORK_XP_UNKNOWN = "Base XP from quests to do is unknown"
    L.ZONE_PERCENT = " (~%s of your current level)"
    L.ZONE_KNOWN = " · %d/%d known"
    L.ZONE_TURNINS = "Ready to turn in here: %s · Known XP: %s"
    L.ZONE_TURNINS_UNKNOWN = "Ready to turn in here: %d · XP unknown"
    L.ZONE_MISSING_TURNIN_XP = " · XP unknown for %d"
    L.ZONE_ENOUGH_XP = "These turn-ins should be enough to level up"
end
