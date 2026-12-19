local _, ns = ...

local L = {
    MAPS_AND_LEVELING = "地图与练级",
    SHOW_MINIMAP_BUTTON = "显示小地图按钮",
    MINIMAP_BUTTON_HINT = "非战斗时左键点击可打开 LitePlus 设置。",
    MINIMAP_DRAG_HINT = "按住左键可沿圆形小地图边缘拖动。",
    BAGS_AND_BANK = "背包与银行",
    MOVE_BAGS = "允许拖动原生背包和银行",
    MOVE_BAGS_TOOLTIP = "拖动原生整合背包或银行的标题栏，分别记住两个窗口的位置。",
    BAG_POSITIONS_HINT = "重置位置仅作用于原生背包和银行。",
    RESET_POSITIONS = "重置位置",
    BACKPACK_PREVIEW = "整合背包",
    BACKPACK_PREVIEW_HINT = "通过常规背包按键、背包按钮或 /lpbags 打开。通用背包合并在上方，材料包、专业包和弹药包按类型分组，钥匙在最下方。底部图标可展开或收起分区，拖动标题可保存位置。战斗中的开关更改会在脱离战斗后生效。",
    OPEN_BACKPACK_PREVIEW = "打开背包",
    UNIFIED_BANK = "整合银行",
    UNIFIED_BANK_HINT = "将个人银行合并到一个可滚动的独立窗口。拖动标题可保存位置，底部可折叠分区、点击锁购买下一个包位或更换背包。首次开户由游戏处理。下次打开银行时应用更改，战斗中暂缓。",
    BANK_BUY_NEXT = "点击购买下一个银行包位",
    BANK_TITLE = "%s的银行",
    BANK_WAIT = "银行数据尚未就绪，请稍候或重新打开银行。",
    BACKPACK_TITLE = "%s的背包",
    BACKPACK_SORT = "整理背包",
    BACKPACK_CURRENCIES = "货币",
    BACKPACK_NO_CURRENCIES = "暂无货币记录",
    BACKPACK_REAGENTS = "材料",
    BACKPACK_KEYRING = "钥匙",
    BACKPACK_SOUL = "灵魂",
    BACKPACK_HERBALISM = "草药",
    BACKPACK_ENCHANTING = "附魔",
    BACKPACK_ENGINEERING = "工程学",
    BACKPACK_GEMS = "珠宝",
    BACKPACK_MINING = "采矿",
    BACKPACK_LEATHERWORKING = "制皮",
    BACKPACK_INSCRIPTION = "铭文",
    BACKPACK_FISHING = "钓鱼",
    BACKPACK_COOKING = "烹饪",
    BACKPACK_AMMUNITION = "弹药",
    BACKPACK_PREVIEW_DISABLED = "LitePlus：请先在设置中启用“整合背包”。",
    BACKPACK_PREVIEW_WAIT = "LitePlus：背包尚未准备好，请在脱离战斗、物品加载完成后重试。",
    CHARACTER_INVENTORY = "角色库存",
    CHARACTER_RECORDS = "已记录的角色",
    CHARACTER_RECORDS_HINT = "关闭记录会保留数据；删除角色记录需要确认。",
    DELETE_CHARACTER_RECORD = "删除角色记录",
    DELETE_CHARACTER_CONFIRM = "删除「%s」在 LitePlus 中的背包、个人银行和金币记录？",
    CURRENT_CHARACTER = "%s（当前角色）",
    NO_CHARACTER_RECORDS = "暂无角色记录",
    TRACK_INVENTORY = "记录金币和物品数量",
    TRACK_INVENTORY_TOOLTIP = "在物品提示中查看背包和个人银行数量。打开银行时更新银行记录。鼠标移到背包底部的钱币上可查看各角色的金币。",
    QUANTITY = "数量",
    ITEM_TOOLTIPS = "物品提示",
    ITEM_TIPS = "显示物品等级与装备评分",
    ITEM_TIPS_HINT = "显示物品等级和各专精的换装评分变化。评分计入换装时获得或失去的已知静态套装属性。1–59 级使用练级权重，60 级使用 PvE 权重。",
    AUCTION_PRICES = "显示拍卖行价格",
    AUCTION_PRICES_HINT = "显示最近记录的拍卖参考单价。按住 Shift 查看整组参考价和记录时间。浏览、搜索和全量扫描都会更新报价，包括其他插件发起的全量扫描。关闭后保留记录。未标注「不收购」的物品也可能被商人拒收。",
    CRAFTING_COSTS = "显示专业制作成本",
    CRAFTING_COSTS_HINT = "需要开启拍卖行价格。仅在专业制作界面显示已学配方的材料成本和制作差价。绿色表示自制更省，红色表示直接购买更省。按住 Shift 查看材料用量和价格。",
    CRAFT_COST = "制作成本",
    CRAFT_DIFFERENCE = "制作差价",
    CRAFT_MATERIAL = "  %s × %d",
    CRAFT_VARIABLE_COST = "制作成本（产出 %d–%d）",
    SHOW_AUCTION_SCAN_BUTTON = "显示拍卖行扫描按钮",
    AUCTION_SCAN_BUTTON_HINT = "在「拍卖助手」页内右上角显示「扫描价格」。隐藏后仍会更新价格。使用其他插件扫描时，请等 LitePlus 处理完数据再关闭拍卖行。",
    AUCTION_HELPER = "拍卖助手",
    AUCTION_SNAPSHOT = "上次扫描 %s",
    AUCTION_SCAN_ONLY = "点击右上角的「扫描价格」更新报价。要查看装备列表，请先在设置中开启「装备选购」。",
    AUCTION_COMBAT = "战斗结束后可查看拍卖助手。",
    VENDOR_SETTING = "启用拍卖行倒卖商人",
    VENDOR_HINT = "需要开启拍卖行价格。全量扫描后，按物品资料和原生提示中的售价估算差价。商人仍可能拒收，批量购买前请先试卖。关闭后清除本次列表，保留历史价格。",
    VENDOR_TITLE = "倒卖商人",
    VENDOR_MIN_PROFIT = "最低总利润（银）", VENDOR_MIN_RATE = "最低利润率（%）",
    VENDOR_NAME = "物品名称", VENDOR_SELL = "商人单价", VENDOR_BUY = "拍卖单价",
    VENDOR_COUNT = "可购数量", VENDOR_COST = "买入成本", VENDOR_PROFIT = "预计利润",
    VENDOR_RATE = "利润率", VENDOR_TIER = "第 %d 档", VENDOR_TOTAL = "合计  %d 种 · %d 件",
    VENDOR_PAGE = "第 %d / %d 页",
    VENDOR_SEARCH = "点击物品名核对当前挂单。",
    VENDOR_CAUTION = "商人可能拒收，批量购买前请先试卖。",
    VENDOR_EMPTY = "没有符合条件的低价挂单。",
    VENDOR_INVALID = "请检查最低总利润和最低利润率。",
    VENDOR_PARTIAL = "部分挂单或收购价无法核实，已跳过。",
    VENDOR_PENDING = "%d 种物品的商人价尚未确认",
    AUCTION_VENDOR = "商人",
    AUCTION_REJECTED = "不收购",
    AUCTION_PRICE = "拍卖",
    AUCTION_UNKNOWN = "未知",
    AUCTION_STACK = "%s（%d）",
    AUCTION_PRICE_TIME = "上次记录：%s",
    AUCTION_SCAN = "扫描价格",
    AUCTION_SCAN_WAITING = "等待拍卖行数据…",
    AUCTION_SCAN_READING = "正在读取拍卖价格，请等 LitePlus 处理完毕再关闭拍卖行。",
    AUCTION_SCAN_PROGRESS = "读取价格 %d/%d",
    AUCTION_SCAN_RESOLVING = "整理价格：%d 条",
    AUCTION_SCAN_COOLDOWN = "扫描价格（%02d:%02d）",
    AUCTION_SCAN_INCOMPLETE_COOLDOWN = "扫描未完成（%02d:%02d）",
    AUCTION_SCAN_PARTIAL_COOLDOWN = "部分已更新（%02d:%02d）",
    AUCTION_SCAN_HINT = "手动扫描当前拍卖行，保存参考价格。完整扫描约有 15 分钟的账号共用冷却。扫描完成前请保持拍卖行打开。",
    AUCTION_SCAN_LAST = "上次完整扫描：%s",
    AUCTION_SCAN_DONE = "价格扫描完成，保存 %d 条报价（含属性变体）。",
    AUCTION_SCAN_PARTIAL = "价格扫描结束，保存 %d 条可用报价；%d 条挂单资料未完全就绪。",
    AUCTION_SCAN_TIMEOUT = "尚未收到全量行情，已保留原有价格。保持拍卖行打开，LitePlus 仍可接收迟到的结果。",
    AUCTION_SCAN_FAILED = "价格扫描未完成，保留已有记录。请在冷却结束后重试。",
    AUCTION_SCAN_CANCELLED = "价格扫描已取消，保留已有记录。",
    FINDER_SETTING = "启用拍卖行装备选购",
    FINDER_HINT = "需要开启拍卖行价格。全量扫描后，打开「拍卖助手」或输入 /lpgear 查看本次登录的装备快照。关闭此项会清除快照，保留历史价格。",
    FINDER_TITLE = "装备选购",
    FINDER_MORE = "更多筛选", FINDER_LESS = "收起筛选",
    FINDER_DISABLED = "请先在物品提示设置中启用拍卖行价格和装备选购。",
    FINDER_MODES = { picks = "部位推荐", cheapest = "最低花费", upgrades = "全部提升", usable = "现在能穿", future = "更高等级", all = "全部装备" },
    FINDER_SLOTS = { "头部", "颈部", "肩部", [5] = "胸部", [6] = "腰部", [7] = "腿部", [8] = "脚", [9] = "手腕",
        [10] = "手", [11] = "戒指", [13] = "饰品", [15] = "背部", [16] = "主手", [17] = "副手", [18] = "远程", bag = "背包" },
    FINDER_STATS = { str = "力量", agi = "敏捷", sta = "耐力", int = "智力", spi = "精神", ap = "攻击强度",
        rap = "远程攻击强度", sp = "法术伤害", heal = "治疗效果", mp5 = "每5秒回蓝", critRating = "爆击", hitRating = "命中",
        haste = "急速", expertise = "精准", armor = "护甲", defense = "防御", dodgeRating = "躲闪", parryRating = "招架",
        blockRating = "格挡", blockValue = "格挡值", dps = "武器每秒伤害", spArcane = "奥术伤害", spFire = "火焰伤害",
        spFrost = "冰霜伤害", spHoly = "神圣伤害", spNature = "自然伤害", spShadow = "暗影伤害" },
    FINDER_VIEW = "查看", FINDER_SPEC = "专精", FINDER_SLOT = "部位", FINDER_QUALITY = "最低品质",
    FINDER_NAME = "装备名称", FINDER_RANGE = "需求等级", FINDER_CAP = "单件上限（金币）",
    FINDER_STAT = "指定属性", FINDER_MIN = "最低数值", FINDER_ANY = "不限", FINDER_RESET = "重置筛选",
    FINDER_KIND = "护甲 / 武器类型", FINDER_MIN_GAIN = "最低提升（%）",
    FINDER_AFFORDABLE = "仅显示买得起的",
    FINDER_MONEY_UNKNOWN = "暂时无法读取当前角色的金币。",
    FINDER_OWNED = "已有替代",
    FINDER_FUTURE_STATUS = "按部位、需求等级和价格排列，仅供查询",
    FINDER_BAG_HINT = "列表按背包中可穿戴的「%s」计算额外提升，物品提示仍与当前穿戴比较。",
    FINDER_BAG_FORMAT = "%d格%s", FINDER_BAG_NAME = "%s（%d格）", FINDER_BAG_GAIN = "+%d格",
    FINDER_BAG_EMPTY = "可放入空背包栏位。",
    FINDER_BAG_REPLACE = "按替换当前最小的普通背包（%d格）计算。",
    FINDER_BAG_COST = "每新增一格约需 %s",
    FINDER_LEVEL = "等级", FINDER_PRICE = "扫描一口价", FINDER_GAIN = "提升", FINDER_BADGE = "推荐",
    FINDER_BEST = "提升最大", FINDER_VALUE = "性价比最高", FINDER_BOTH = "双优",
    FINDER_LATER = "等级不足", FINDER_UNUSABLE = "无法穿戴", FINDER_UNRATED = "未评分",
    FINDER_PICKS_HINT = "双优表示提升和性价比均为本部位最高。性价比按每点评分提升的花费计算，仅比较提升达到本部位最高值 25% 的装备。",
    FINDER_SNAPSHOT = "%d 件装备 · %d 件提升",
    FINDER_PARTIAL = "部分数据缺失", FINDER_SCANNING = "正在扫描拍卖行…", FINDER_LOADING = "正在比较装备 %d/%d",
    FINDER_PENDING = "部分装备资料尚未就绪",
    FINDER_FIRST = "请在拍卖行完成一次全量扫描，并保持拍卖行开启直到读取结束。",
    FINDER_EMPTY = "没有符合条件的装备。可切换到「全部装备」或重置筛选。",
    FINDER_INVALID = "请检查等级、价格、属性和提升数值。",
    FINDER_NO_LINK = "无法确认完整属性，请在拍卖行核对实际挂单。",
    FINDER_SEARCH = "点击按装备基础名称搜索，购买前请核对词缀、属性和一口价。",
    FINDER_TARGET = "选购目标 · 扫描价",
    FINDER_AWAY = "仅供参考。打开拍卖行后可点击装备搜索当前挂单。",
    FINDER_BUSY = "拍卖行暂不可搜索，请稍后重试。",
    FINDER_PREV = "上一页", FINDER_NEXT = "下一页", FINDER_PAGE = "%d / %d  ·  %d 条",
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
    GOLD_FACTION_TOTAL = "阵营/规则集合计",
    GOLD_ACCOUNT_TOTAL = "账号合计",
    GOLD_SHIFT_HINT = "<按住 Shift 显示所有角色>",
    NO_INVENTORY_DATA = "尚无角色金币记录。",
    LEVELING_ZONES = "练级地图",
    SHOW_LEVELING_ZONES = "显示练级地图按钮",
    SHOW_QUEST_PINS = "在区域地图上标记可接任务",
    QUEST_PINS_HINT = "鼠标移到黄色感叹号上可查看该地点能接的一次性任务名称。",
    SHOW_QUEST_DOTS = "在姓名板上标记任务目标",
    QUEST_DOTS_HINT = "在未完成的任务目标血条左侧显示小圆点。",
    ZONE_BUTTON_HINT = "点击查看练级地图，按住左键可拖动按钮。",
    ZONE_LOADING = "正在读取角色任务…",
    ZONE_MAP = "地图",
    ZONE_TODO = "待做",
    ZONE_FOLLOW = "后续",
    ZONE_RANGE = "%d–%d",
    ZONE_BACKUP = "%s（备选）",
    ZONE_COMPARE = "待做 %s · 预计后续 %s",
    ZONE_FORECAST = "预计后续 %s 个 · 常规解锁 %s · 补做低级前置解锁 %s",
    ZONE_PREREQS = "值得补做的前置",
    ZONE_PREREQ_STEP = "前置 %d/%d",
    ZONE_PREREQ_LATER = "需先交付本图任务",
    ZONE_PREREQ_JOINT = "完成以上前置后，预计还可解锁 %d 个共同后续",
    ZONE_PREREQ_GAIN = "预计解锁 %d 个适级任务",
    ZONE_PREREQ_SHARED = "配合「%s」预计再解锁 %d 个",
    ZONE_NOT_COUNTED = "接取地在外区或未知（未计入待做）",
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
    ZONE_MAP_SEPARATOR = "、",
    ZONE_PICKUP_UNKNOWN = "可接 · 接取地未知",
    ZONE_CLICK_ALL = "点击展开完整列表",
    ZONE_NO_TASKS = "暂无适级待做任务",
    ZONE_WORK_XP = "待做任务已知基础经验 %s",
    ZONE_WORK_XP_UNKNOWN = "待做任务基础经验未知",
    ZONE_FUTURE_XP = "后续任务已知基础经验 %s",
    ZONE_FUTURE_XP_UNKNOWN = "后续任务基础经验未知",
    ZONE_PERCENT = "（约合当前等级的 %s）",
    ZONE_KNOWN = " · 已知 %d/%d",
    ZONE_TURNINS = "可在这里交付 %s 个 · 已知经验 %s",
    ZONE_TURNINS_UNKNOWN = "可在这里交付 %d 个 · 经验未知",
    ZONE_MISSING_TURNIN_XP = " · %d 个经验未知",
    ZONE_ENOUGH_XP = "交付这些任务预计可以升级",
    ZONE_TIME_PENDING = "游戏时间待同步（可输入 /played）",
    ZONE_MINUTES = "%d 分钟",
    ZONE_HOURS_MINUTES = "%d时%02d分",
    ZONE_LEVEL_TIME = "%d 级已用 %s",
    ZONE_TIME_LEFT = "升级还需约 %s",
    ZONE_ESTIMATING = "升级用时统计中",
    ZONE_RATE_PENDING = "本级均速统计中",
    ZONE_XP_RATE = "本级均速 %s 经验/小时",
    ZONE_TOTAL_TIME = "累计 %s",
    ZONE_MAX_LEVEL = "已满级",
}
ns.L = L

local locale = GetLocale()
if locale == "enUS" or locale == "enGB" then
    L.MAPS_AND_LEVELING = "Maps and leveling"
    L.SHOW_MINIMAP_BUTTON = "Show minimap button"
    L.MINIMAP_BUTTON_HINT = "Left-click outside combat to open LitePlus settings."
    L.MINIMAP_DRAG_HINT = "Drag to move the button around the round minimap."
    L.BAGS_AND_BANK = "Bags and bank"
    L.MOVE_BAGS = "Move default backpack and bank"
    L.MOVE_BAGS_TOOLTIP = "Drag the title bars of the default combined backpack and bank. Each window remembers its own position."
    L.BAG_POSITIONS_HINT = "Reset positions only affects Blizzard's backpack and bank."
    L.RESET_POSITIONS = "Reset positions"
    L.BACKPACK_PREVIEW = "Unified backpack"
    L.BACKPACK_PREVIEW_HINT = "Open with the usual bag keys, bag buttons or /lpbags. General bags share the top grid; reagent, profession and ammunition bags are grouped by type, with keys last. Bottom icons toggle sections, and dragging the title saves the position. Changes to the main toggle during combat apply after combat ends."
    L.OPEN_BACKPACK_PREVIEW = "Open backpack"
    L.UNIFIED_BANK = "Unified bank"
    L.UNIFIED_BANK_HINT = "Use a separate window matching the unified backpack. Drag the title to save its position. At the bottom, fold sections, click a lock to buy the next slot or change bags. Blizzard handles first-time setup. Changes apply on the next bank visit outside combat."
    L.BANK_BUY_NEXT = "Click to buy the next bank bag slot"
    L.BANK_TITLE = "%s's Bank"
    L.BANK_WAIT = "Waiting for bank data. Reopen the bank if it does not load."
    L.BACKPACK_TITLE = "%s's Bags"
    L.BACKPACK_SORT = "Sort bags"
    L.BACKPACK_CURRENCIES = "Currencies"
    L.BACKPACK_NO_CURRENCIES = "No currencies recorded"
    L.BACKPACK_REAGENTS = "Reagents"
    L.BACKPACK_KEYRING = "Keys"
    L.BACKPACK_SOUL = "Soul"
    L.BACKPACK_HERBALISM = "Herbalism"
    L.BACKPACK_ENCHANTING = "Enchanting"
    L.BACKPACK_ENGINEERING = "Engineering"
    L.BACKPACK_GEMS = "Gems"
    L.BACKPACK_MINING = "Mining"
    L.BACKPACK_LEATHERWORKING = "Leatherworking"
    L.BACKPACK_INSCRIPTION = "Inscription"
    L.BACKPACK_FISHING = "Fishing"
    L.BACKPACK_COOKING = "Cooking"
    L.BACKPACK_AMMUNITION = "Ammunition"
    L.BACKPACK_PREVIEW_DISABLED = "LitePlus: Enable Unified backpack in settings first."
    L.BACKPACK_PREVIEW_WAIT = "LitePlus: The backpack is not ready. Try again after combat and when bag contents have loaded."
    L.CHARACTER_INVENTORY = "Character inventory"
    L.CHARACTER_RECORDS = "Recorded characters"
    L.CHARACTER_RECORDS_HINT = "Turning tracking off keeps your data. Deleting a character record requires confirmation."
    L.DELETE_CHARACTER_RECORD = "Delete character record"
    L.DELETE_CHARACTER_CONFIRM = "Delete the LitePlus bag, personal bank, and gold records for %s?"
    L.CURRENT_CHARACTER = "%s (current character)"
    L.NO_CHARACTER_RECORDS = "No recorded characters"
    L.TRACK_INVENTORY = "Track gold and item counts"
    L.TRACK_INVENTORY_TOOLTIP = "Show bag and personal bank counts in item tooltips. Visit the bank to update its record. Hover over the coins in your backpack to see each character's gold."
    L.QUANTITY = "Quantity"
    L.ITEM_TOOLTIPS = "Item tooltips"
    L.ITEM_TIPS = "Show item levels and gear scores"
    L.ITEM_TIPS_HINT = "Show item level and the score change for each talent tree, including known static set bonuses gained or lost. Scores use leveling weights at levels 1–59 and PvE weights at level 60."
    L.AUCTION_PRICES = "Show auction prices"
    L.AUCTION_PRICES_HINT = "Show the last recorded auction price per item. Hold Shift for the stack estimate and record time. Browsing, searches and full scans by LitePlus or other addons update prices. Turning this off keeps your records. Vendors can still refuse items that lack the \"Not accepted\" warning."
    L.CRAFTING_COSTS = "Show profession crafting costs"
    L.CRAFTING_COSTS_HINT = "Requires auction prices. Show material costs and savings for learned recipes in the crafting window. Green means crafting costs less. Red means buying costs less. Hold Shift for material quantities and prices."
    L.CRAFT_COST = "Crafting cost"
    L.CRAFT_DIFFERENCE = "Crafting savings"
    L.CRAFT_MATERIAL = "  %s × %d"
    L.CRAFT_VARIABLE_COST = "Cost to craft %d–%d"
    L.SHOW_AUCTION_SCAN_BUTTON = "Show auction house scan button"
    L.AUCTION_SCAN_BUTTON_HINT = "Show Scan prices at the top right of the Auction Helper tab. Prices still update when the button is hidden. When scanning with another addon, keep the auction house open until LitePlus finishes."
    L.AUCTION_HELPER = "Auction Helper"
    L.AUCTION_SNAPSHOT = "Last scan %s"
    L.AUCTION_SCAN_ONLY = "Click Scan prices at the top right. To see gear, enable Gear Finder in settings before scanning."
    L.AUCTION_COMBAT = "Auction Helper will be available after combat."
    L.VENDOR_SETTING = "Enable auction house Vendor Deals"
    L.VENDOR_HINT = "Requires auction prices. After a full scan, estimates use matching item and tooltip prices. Vendors may still refuse an item. Test a sale before buying in bulk. Turning this off discards the list and keeps saved prices."
    L.VENDOR_TITLE = "Vendor Deals"
    L.VENDOR_MIN_PROFIT, L.VENDOR_MIN_RATE = "Min. profit (silver)", "Min. return (%)"
    L.VENDOR_NAME, L.VENDOR_SELL, L.VENDOR_BUY = "Item", "Vendor each", "Buyout each"
    L.VENDOR_COUNT, L.VENDOR_COST, L.VENDOR_PROFIT = "Quantity", "Total cost", "Est. profit"
    L.VENDOR_RATE, L.VENDOR_TIER, L.VENDOR_TOTAL = "Return", "Tier %d", "Total  %d types · %d items"
    L.VENDOR_PAGE = "Page %d of %d"
    L.VENDOR_SEARCH = "Click an item to check listings."
    L.VENDOR_CAUTION = "Vendors can refuse items. Test a sale before buying in bulk."
    L.VENDOR_EMPTY = "No matching buyouts below vendor price."
    L.VENDOR_INVALID = "Check the minimum profit and return."
    L.VENDOR_PARTIAL = "Skipped unverified listings or sell prices."
    L.VENDOR_PENDING = "Vendor prices pending for %d item types"
    L.AUCTION_VENDOR = "Vendor"
    L.AUCTION_REJECTED = "Not accepted"
    L.AUCTION_PRICE = "Auction"
    L.AUCTION_UNKNOWN = "Unknown"
    L.AUCTION_STACK = "%s (%d)"
    L.AUCTION_PRICE_TIME = "Last recorded: %s"
    L.AUCTION_SCAN = "Scan prices"
    L.AUCTION_SCAN_WAITING = "Waiting for auction data…"
    L.AUCTION_SCAN_READING = "Reading auction prices. Keep the auction house open until LitePlus finishes."
    L.AUCTION_SCAN_PROGRESS = "Reading prices %d/%d"
    L.AUCTION_SCAN_RESOLVING = "Finishing prices: %d"
    L.AUCTION_SCAN_COOLDOWN = "Scan prices (%02d:%02d)"
    L.AUCTION_SCAN_INCOMPLETE_COOLDOWN = "Scan incomplete (%02d:%02d)"
    L.AUCTION_SCAN_PARTIAL_COOLDOWN = "Partly updated (%02d:%02d)"
    L.AUCTION_SCAN_HINT = "Manually scan this auction house and save reference prices. Full scans have an approximately 15-minute account-wide cooldown. Keep the auction house open until the scan finishes."
    L.AUCTION_SCAN_LAST = "Last full scan: %s"
    L.AUCTION_SCAN_DONE = "Price scan complete: %d price records saved, including variants."
    L.AUCTION_SCAN_PARTIAL = "Price scan ended: %d usable price records saved; %d listings lacked complete item data."
    L.AUCTION_SCAN_TIMEOUT = "No auction data yet. Previous prices were kept. Keep the auction house open to receive a late result."
    L.AUCTION_SCAN_FAILED = "Price scan did not finish. Previous records were kept. Try again after the cooldown."
    L.AUCTION_SCAN_CANCELLED = "Price scan cancelled. Previous records were kept."
    L.FINDER_SETTING = "Enable auction house Gear Finder"
    L.FINDER_HINT = "Requires auction prices. After a full scan, open Auction Helper or type /lpgear to see gear from this session. Turning this off discards the snapshot and keeps saved prices."
    L.FINDER_TITLE = "Gear Finder"
    L.FINDER_MORE, L.FINDER_LESS = "More filters", "Fewer filters"
    L.FINDER_DISABLED = "Enable auction prices and Gear Finder under Item tooltips first."
    L.FINDER_MODES = { picks = "Top picks", cheapest = "Lowest cost", upgrades = "All upgrades", usable = "Wearable now", future = "Higher levels", all = "All gear" }
    L.FINDER_SLOTS = { "Head", "Neck", "Shoulders", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrists",
        [10] = "Hands", [11] = "Rings", [13] = "Trinkets", [15] = "Back", [16] = "Main hand", [17] = "Off hand", [18] = "Ranged", bag = "Bags" }
    L.FINDER_STATS = { str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit", ap = "Attack power",
        rap = "Ranged AP", sp = "Spell damage", heal = "Healing", mp5 = "Mana per 5 sec", critRating = "Crit", hitRating = "Hit",
        haste = "Haste", expertise = "Expertise", armor = "Armor", defense = "Defense", dodgeRating = "Dodge", parryRating = "Parry",
        blockRating = "Block", blockValue = "Block value", dps = "Weapon DPS", spArcane = "Arcane damage", spFire = "Fire damage",
        spFrost = "Frost damage", spHoly = "Holy damage", spNature = "Nature damage", spShadow = "Shadow damage" }
    L.FINDER_VIEW, L.FINDER_SPEC, L.FINDER_SLOT, L.FINDER_QUALITY = "View", "Spec", "Slot", "Min. quality"
    L.FINDER_NAME, L.FINDER_RANGE, L.FINDER_CAP = "Item name", "Required level", "Max. gold per item"
    L.FINDER_STAT, L.FINDER_MIN, L.FINDER_ANY, L.FINDER_RESET = "Required stat", "Minimum", "Any", "Reset filters"
    L.FINDER_KIND, L.FINDER_MIN_GAIN = "Armor / weapon type", "Min. gain (%)"
    L.FINDER_AFFORDABLE = "Affordable only"
    L.FINDER_MONEY_UNKNOWN = "Your current balance is unavailable."
    L.FINDER_OWNED = "Bag option"
    L.FINDER_FUTURE_STATUS = "Browse by slot, required level and price."
    L.FINDER_BAG_HINT = "The list measures extra gain over %s in your bags. The item tooltip compares against equipped gear."
    L.FINDER_BAG_FORMAT, L.FINDER_BAG_NAME, L.FINDER_BAG_GAIN = "%d Slot %s", "%s (%d slots)", "+%d slots"
    L.FINDER_BAG_EMPTY = "Fills an empty bag slot."
    L.FINDER_BAG_REPLACE = "Replaces your smallest general-purpose bag (%d slots)."
    L.FINDER_BAG_COST = "About %s per extra slot"
    L.FINDER_LEVEL, L.FINDER_PRICE, L.FINDER_GAIN, L.FINDER_BADGE = "Level", "Scan buyout", "Gain", "Pick"
    L.FINDER_BEST, L.FINDER_VALUE, L.FINDER_BOTH = "Best gain", "Best value", "Both"
    L.FINDER_LATER, L.FINDER_UNUSABLE, L.FINDER_UNRATED = "Later", "Unusable", "Unrated"
    L.FINDER_PICKS_HINT = "Both means best gain and best value for the slot. Best value is the lowest cost per point among upgrades with at least 25% of the largest gain."
    L.FINDER_SNAPSHOT = "%d items · %d upgrades"
    L.FINDER_PARTIAL, L.FINDER_SCANNING, L.FINDER_LOADING = "Partial scan", "Scanning auctions…", "Comparing gear %d/%d"
    L.FINDER_PENDING = "Some item data is pending"
    L.FINDER_FIRST = "Complete a full scan at the auction house. Keep it open until reading finishes."
    L.FINDER_EMPTY = "No matching gear. Try All gear or reset the filters."
    L.FINDER_INVALID = "Check the level, price, stat and gain limits."
    L.FINDER_NO_LINK = "Stats unconfirmed. Check the live listing at the auction house."
    L.FINDER_SEARCH = "Click to search by base name. Check the suffix, stats and buyout before buying."
    L.FINDER_TARGET = "Gear Finder target · Scan price"
    L.FINDER_AWAY = "Snapshot only. Open the auction house to search current listings."
    L.FINDER_BUSY = "Auction search is unavailable. Try again shortly."
    L.FINDER_PREV, L.FINDER_NEXT, L.FINDER_PAGE = "Prev", "Next", "%d / %d  ·  %d results"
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
    L.GOLD_FACTION_TOTAL = "Faction/ruleset total"
    L.GOLD_ACCOUNT_TOTAL = "Account total"
    L.GOLD_SHIFT_HINT = "<Hold Shift to show all characters>"
    L.NO_INVENTORY_DATA = "No character gold has been recorded yet."
    L.LEVELING_ZONES = "Leveling zones"
    L.SHOW_LEVELING_ZONES = "Show leveling zone button"
    L.SHOW_QUEST_PINS = "Show available quests on zone maps"
    L.QUEST_PINS_HINT = "Hover over a yellow exclamation mark to see the one-time quests available at that location."
    L.SHOW_QUEST_DOTS = "Mark quest objectives on nameplates"
    L.QUEST_DOTS_HINT = "Show a dot to the left of the health bar for unfinished quest objectives."
    L.ZONE_BUTTON_HINT = "Click for leveling zones. Drag to move the button."
    L.ZONE_LOADING = "Reading character quests…"
    L.ZONE_MAP = "Zone"
    L.ZONE_TODO = "To do"
    L.ZONE_FOLLOW = "Next"
    L.ZONE_RANGE = "%d–%d"
    L.ZONE_BACKUP = "%s (backup)"
    L.ZONE_COMPARE = "%s to do · %s projected"
    L.ZONE_FORECAST = "%s projected · %s regular · %s via low-level quests"
    L.ZONE_PREREQS = "Low-level prerequisites worth doing"
    L.ZONE_PREREQ_STEP = "Prerequisite %d/%d"
    L.ZONE_PREREQ_LATER = "After local turn-ins"
    L.ZONE_PREREQ_JOINT = "Completing these prerequisites together could unlock %d more"
    L.ZONE_PREREQ_GAIN = "Could unlock %d suitable quests"
    L.ZONE_PREREQ_SHARED = "With %s, could unlock %d more"
    L.ZONE_NOT_COUNTED = "Pickup elsewhere or unknown (not counted)"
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
    L.ZONE_MAP_SEPARATOR = ", "
    L.ZONE_PICKUP_UNKNOWN = "Available · pickup zone unknown"
    L.ZONE_CLICK_ALL = "Click for the full list"
    L.ZONE_NO_TASKS = "No level-appropriate quests to do"
    L.ZONE_WORK_XP = "Known base XP from quests to do: %s"
    L.ZONE_WORK_XP_UNKNOWN = "Base XP from quests to do is unknown"
    L.ZONE_FUTURE_XP = "Known base XP from projected quests: %s"
    L.ZONE_FUTURE_XP_UNKNOWN = "Base XP from projected quests is unknown"
    L.ZONE_PERCENT = " (~%s of your current level)"
    L.ZONE_KNOWN = " · %d/%d known"
    L.ZONE_TURNINS = "Ready to turn in here: %s · Known XP: %s"
    L.ZONE_TURNINS_UNKNOWN = "Ready to turn in here: %d · XP unknown"
    L.ZONE_MISSING_TURNIN_XP = " · XP unknown for %d"
    L.ZONE_ENOUGH_XP = "These turn-ins should be enough to level up"
    L.ZONE_TIME_PENDING = "Waiting for played time (type /played to sync)"
    L.ZONE_MINUTES = "%dm"
    L.ZONE_HOURS_MINUTES = "%dh %02dm"
    L.ZONE_LEVEL_TIME = "Level %d: %s"
    L.ZONE_TIME_LEFT = "Next level in ~%s"
    L.ZONE_ESTIMATING = "Estimating time to level"
    L.ZONE_RATE_PENDING = "Calculating XP/hour"
    L.ZONE_XP_RATE = "Avg. %s XP/hour"
    L.ZONE_TOTAL_TIME = "Total played: %s"
    L.ZONE_MAX_LEVEL = "Max level"
end
