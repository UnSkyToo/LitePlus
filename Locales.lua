local _, ns = ...

local L = {
    QUICK_OPEN = "快捷打开",
    GENERAL_SETTINGS = "常规设置",
    HOME_HINT = "展开左侧的 LitePlus，选择要设置的功能。鼠标移到选项上可查看说明。",
    SETTINGS_PENDING = "LitePlus：请先应用或撤销尚未生效的游戏设置。",
    SETTINGS_AUCTION_BUSY = "LitePlus：打开设置会关闭拍卖行。请等待扫描完成或结束手动刷新后再试。",
    SHOPPING_AND_CRAFTING = "购物与制作",
    AUCTIONS_AND_VALUE = "拍卖与估值",
    GEAR_AND_SCORES = "装备与评分",
    PRICES_SCOPE = "关闭后暂停采集报价、购物清单、制作成本、装备选购和背包估值。保留历史价格和清单。",
    PRICES_REQUIRED = "请先在「拍卖与估值」中启用拍卖行价格，才能使用购物清单、制作成本和装备选购。",
    AT_AUCTION = "在拍卖行",
    AUCTION_HELPER_GUIDE = "与拍卖师交互后，点击拍卖行底部的「拍卖助手」。扫描价格时请保持拍卖行打开。",
    VALUATION_GUIDE = "在「拍卖助手」中选择「背包估值」，查看留用后的可拍卖余量和预计到手金额。",
    PORTABLE_LIST = "随身购物清单",
    SHOP_VIEW_HINT = "非战斗时输入 /lpshop 可查看缺少的物品和制作计划，无需扫描拍卖行。",
    SHOP_PLAN_HINT = "在自己的专业界面选择已学配方，设置制作次数后点击「加入清单」。",
    SHOP_MERCHANT_HINT = "商人出售缺少的材料时，商店旁会显示所需数量和页码。请在商店中手动购买。",
    SHOP_MANAGE_HINT = "打开拍卖行 → 拍卖助手 → 购物清单，可编辑购买目标、常备数量、待取数量、限价和制作计划。",
    OPEN_FINDER = "查看装备",
    FINDER_OPEN_HINT = "请先在拍卖助手中扫描价格。离开拍卖行后，输入 /lpgear 可查看本次登录的装备快照。",
    OPEN_ZONES = "查看推荐",
    ZONES_DISABLED = "请先在「地图与练级」中启用练级地图按钮。",
    SHOP_SEARCH_TAGS = { "材料", "买材料", "补货", "采购", "商人", "制作计划" },
    CRAFTING_SEARCH_TAGS = { "制造", "利润", "配方", "材料成本" },
    GEAR_SEARCH_TAGS = { "装备推荐", "装备提升", "升级" },
    INVENTORY_SEARCH_TAGS = { "小号", "银行记录", "角色库存" },
    ZONE_SEARCH_TAGS = { "升级", "经验", "任务推荐", "练级路线" },
    MAPS_AND_LEVELING = "地图与练级",
    SHOW_MINIMAP_BUTTON = "显示小地图按钮",
    MINIMAP_BUTTON_HINT = "非战斗时左键点击打开 LitePlus 设置。游戏会关闭拍卖行、背包等窗口。",
    MINIMAP_DRAG_HINT = "按住左键可沿圆形小地图边缘拖动。",
    COMBAT_ALERTS = "战斗辅助",
    PROC_OVERLAYS = "显示技能触发特效",
    PROC_OVERLAYS_HINT = "在角色周围提示本职业的触发效果。使用其他插件显示特效时，可单独关闭此项。新特效会在脱离战斗和光环限制后准备。",
    PROC_BUTTONS = "高亮触发的动作条技能",
    PROC_BUTTONS_HINT = "在暴雪动作条上高亮对应技能和能识别当前技能的宏。金色边框表示触发了效果，技能仍可能受冷却、距离或资源限制。",
    PROC_VISUAL_TIMER = "视觉倒计时",
    PROC_VISUAL_TIMER_HINT = "随光环剩余时间缩短，角色周围的特效从两端向中间收缩。可与数字倒计时同时使用。",
    PROC_TEXT_TIMER = "数字倒计时",
    PROC_TEXT_TIMER_HINT = "在特效旁显示光环剩余时间。关闭数字倒计时仍会显示层数。压制等仅依据技能可用状态的提示没有倒计时。",
    PROC_SCALE = "特效大小",
    PROC_OPACITY = "特效不透明度",
    PROC_PREVIEW = "预览效果",
    PROC_PREVIEW_HINT = "非战斗时点击「预览效果」或输入 /lpproc test，预览已开启的效果 5 秒。",
    PROC_WAIT = "LitePlus：请在脱离战斗和光环限制后预览。",
    PROC_DISABLED = "LitePlus：请先启用技能触发特效或动作条高亮。",
    PROC_NO_AURAS = "LitePlus：无法加载暴雪光环控件，部分技能无法提示。",
    PROC_TRACE_ON = "LitePlus：开始记录原生触发事件。1 表示原生高亮，0 表示未高亮，? 表示未知。再次输入 /lpproc 停止。",
    PROC_TRACE_OFF = "LitePlus：已停止记录原生触发事件。",
    PROC_EVENT = "LitePlus %s  法术 %s  原生高亮 %s",
    PROC_BUTTON = "动作条",
    BAGS_AND_BANK = "背包与银行",
    MOVE_BAGS = "允许拖动原生背包和银行",
    MOVE_BAGS_TOOLTIP = "拖动原生整合背包或银行的标题栏，分别记住两个窗口的位置。",
    BAG_POSITIONS_HINT = "重置位置仅作用于原生背包和银行。",
    RESET_POSITIONS = "重置位置",
    BACKPACK_PREVIEW = "整合背包",
    BACKPACK_PREVIEW_HINT = "通过常规背包按键、背包按钮或 /lpbags 打开。通用背包合并在上方，材料包、专业包和弹药包按类型分组，钥匙在最下方。底部图标可展开或收起分区，拖动标题可保存位置。战斗中的开关更改会在脱离战斗后生效。",
    OPEN_BACKPACK_PREVIEW = "打开背包",
    BACKPACK_SETTINGS_COMBAT = "战斗中无法从设置打开背包。请先关闭设置，再按背包快捷键或输入 /lpbags。",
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
    VALUATION_TITLE = "背包估值",
    VALUATION_KIND = "物品类型", VALUATION_MIN = "最低估值(金)",
    VALUATION_SURPLUS_ONLY = "仅有余量", VALUATION_ABOVE = "仅高于商人价", VALUATION_PRICED = "隐藏无价",
    VALUATION_NAME = "物品名称", VALUATION_HELD = "持有", VALUATION_RESERVED = "留用", VALUATION_SURPLUS = "余量",
    VALUATION_PRICE = "拍卖单价", VALUATION_VENDOR = "商人单价", VALUATION_VALUE = "余量估值",
    VALUATION_PROCEEDS = "预计到手", VALUATION_NET = "预计到手（扣%d%%）",
    VALUATION_TOTAL = "筛选后已知估值（未扣费用）  %s", VALUATION_MISSING = "未定价余量  %d 种 · %d 件（含价格筛选隐藏项）",
    VALUATION_PENDING = "背包或留用数据尚未就绪，仅显示已核实的物品，暂不合计。",
    VALUATION_EMPTY = "没有符合条件的可拍卖物品。", VALUATION_INVALID = "请输入非负的最低估值。",
    VALUATION_SEARCH = "点击查价。估值只计本次登录在当前市场记录的匹配报价。",
    VALUATION_EDIT = "右键设置常备数量。", VALUATION_KEEP = "常备数量（0 清除）",
    VALUATION_SAVE = "保存", VALUATION_CANCEL = "取消", VALUATION_FAILED = "未能保存，请检查常备数量。",
    VALUATION_ELIGIBLE = "可上拍数量", VALUATION_NEED = "同物品计划及常备需求",
    VALUATION_ALLOCATION = "各词缀共用留用量。按背包顺序留用，跳过绑定、锁定等不可上拍的物品。",
    VALUATION_SELL = "余量商人价", VALUATION_DIFF = "与商人价之差（未扣费用）",
    VALUATION_CAUTION = "报价仅供参考，商人也可能拒收。",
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
    AUCTION_PRICES = "启用拍卖行价格",
    AUCTION_PRICES_HINT = "显示最近记录的拍卖参考单价。按住 Shift 查看整组参考价和记录时间。浏览、搜索和全量扫描都会更新报价，包括其他插件发起的全量扫描。关闭后保留记录。未标注「不收购」的物品也可能被商人拒收。",
    CRAFTING_COSTS = "显示专业制作成本",
    CRAFTING_COSTS_HINT = "需要开启拍卖行价格。制作差价表示自制比直接购买能省多少，出售利润还会扣除成交手续费。绿色为正，红色为负。按住 Shift 查看材料明细和整批金额。",
    NEUTRAL_CUT = "按中立拍卖行手续费估算（15%）",
    NEUTRAL_CUT_HINT = "默认按阵营拍卖行的 5% 估算。开启后，专业提示中的出售利润和背包估值中的预计到手金额都按 15% 计算。报价来源保持不变。",
    CRAFT_PLAN_ADD = "加入清单",
    CRAFT_PLAN_VIEW = "查看清单",
    CRAFT_PLAN_HINT = "将%s的计划设为 %d 次。配方和等级相同时，只更新次数，保留自制或买入选择。",
    CRAFT_PLAN_UNAVAILABLE = "请在自己的专业窗口选择已学的物品配方，等待配方信息载入。",
    CRAFT_PLAN_MATERIALS = "仅支持必需材料和用量固定的配方。请先移除已选的可选材料。",
    CRAFT_PLAN_VARIABLE = "此配方每次产量不固定，无法加入清单。",
    CRAFT_PLAN_COUNT = "无法读取制作次数，请设置有效的制作次数。",
    CRAFT_PLAN_LOADING = "正在等待成品名称载入。",
    CRAFT_PLAN_NO_NAME = "无法读取成品名称，请重新打开专业窗口再试。",
    CRAFT_PLAN_COMBAT = "战斗结束后才能加入清单。",
    CRAFT_PLAN_ADDED = "购物清单已更新，%s 的计划为 %d 次。",
    CRAFT_PLAN_FAILED = "无法更新购物清单。",
    CRAFT_COST = "制作成本",
    CRAFT_DIFFERENCE = "制作差价",
    CRAFT_PROFIT = "出售利润（扣%d%%）",
    CRAFT_MATERIAL = "  %s × %d",
    CRAFT_MATERIAL_PRICE = "%s × %d %s",
    CRAFT_SHIFT_HINT = "<按住 Shift 显示材料明细>",
    CRAFT_VARIABLE_COST = "制作成本（产出 %d–%d）",
    SHOW_AUCTION_SCAN_BUTTON = "显示拍卖行扫描按钮",
    AUCTION_SCAN_BUTTON_HINT = "在「拍卖助手」页内右上角显示「扫描价格」。隐藏后仍会更新价格。使用其他插件扫描时，请等 LitePlus 处理完数据再关闭拍卖行。",
    AUCTION_HELPER = "拍卖助手",
    AUCTION_SHOPPING = "启用购物清单",
    AUCTION_SHOPPING_HINT = "需要开启拍卖行价格。在专业界面添加制作计划，输入 /lpshop 随时查看清单。商人出售缺少的物品时会显示提醒。关闭时保留清单及留用数量。",
    AUCTION_VALUATION = "启用背包估值",
    AUCTION_VALUATION_HINT = "需要开启拍卖行价格。按留用后的可拍卖余量估值。预计到手按每行一次成交扣除手续费，未计流拍损失。实际成交价可能不同。",
    AUCTION_SNAPSHOT = "上次扫描 %s",
    AUCTION_SCAN_ONLY = "点击右上角的「扫描价格」更新报价。可在设置中开启拍卖助手的各个页面。",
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
    SHOP_REFRESH = "刷新清单", VALUATION_REFRESH = "刷新估值",
    SHOP_REFRESH_HINT = "逐项查询缺少物品的价格和可购数量。制作计划页还会查询整批材料和成品。完整扫描冷却期间也可使用。",
    VALUATION_REFRESH_HINT = "批量查询所有可拍卖余量的最低价，包括被筛选隐藏的物品。不更新购物清单的价格分档。",
    REFRESH_PROGRESS = "刷新中 %d/%d", REFRESH_STOP_HINT = "再次点击可停止刷新。切换页面时停止查询。",
    REFRESH_DONE = "已查询 %d 种物品。", REFRESH_PARTIAL = "部分查询未能确认，请检查各项报价时间。",
    REFRESH_STOPPED = "已停止刷新，保留已收到的报价。",
    REFRESH_TIMEOUT = "等待拍卖行数据超时。未刷新项保留原记录。",
    REFRESH_FAILED = "无法完成查询，请稍后重试。",
    FINDER_SETTING = "启用装备选购",
    FINDER_HINT = "需要开启拍卖行价格。全量扫描后，打开「拍卖助手」或输入 /lpgear 查看本次登录的装备快照。关闭此项会清除快照，保留历史价格。",
    SHOP_TITLE = "购物清单",
    SHOP_DISABLED = "请先在「拍卖与估值」中启用拍卖行价格，再在「购物与制作」中启用购物清单。",
    SHOP_TRACKER_EMPTY = "可在专业界面或拍卖助手中添加物品。",
    SHOP_TRACKER_WAIT = "正在读取角色或背包，缺少数量暂时未知。",
    SHOP_MERCHANT = "购物清单 · 本店可购", SHOP_MERCHANT_PAGE = "页码",
    SHOP_MERCHANT_PRICE = "售价", SHOP_MERCHANT_PACK = "%s / %d 件",
    SHOP_MERCHANT_EXTRA = "需额外支付", SHOP_MERCHANT_TOTAL = "共缺 %d 件    预计花费 %s",
    SHOP_MERCHANT_INCOMPLETE = "部分商品信息不可用，合计未知。",
    SHOP_ITEMS = "物品", SHOP_PLANS = "制作计划 (%d)", SHOP_MISSING_ONLY = "仅缺少",
    SHOP_ADD = "新增物品", SHOP_TOTAL = "全部补购  %s", SHOP_ITEM = "物品",
    SHOP_TARGET = "目标", SHOP_BAGS = "背包", SHOP_PENDING = "待取", SHOP_NEED = "缺少",
    SHOP_LOWEST = "最低分档", SHOP_COST = "补购花费", SHOP_DETAILS = "详情",
    SHOP_REMOVE = "移除", SHOP_REMOVE_MANUAL = "移除手动设置（一次性、常备、待取和限价）",
    SHOP_ONCE = "一次性", SHOP_KEEP = "常备", SHOP_LIMIT = "最高单价(金)",
    SHOP_INPUT = "拖入物品或输入链接 / ID", SHOP_SAVE = "保存", SHOP_CLEAR = "清除一次性",
    SHOP_EDIT_HINT = "数量填 0 可清除。限价填 0 时只接受 0 铜，留空才不限价。补购按分档估算。",
    SHOP_PENDING_HINT = "已买未取的数量填入「待取」。收货后请手动清零，以免与背包重复抵扣。",
    SHOP_INVALID = "检查链接或 ID、整数数量和限价（最多四位小数）。新增物品需填目标数量。",
    SHOP_SELECTION = "计划占用 %d    #%d  %s", SHOP_OLD = "仅有参考价", SHOP_REFERENCE = "上次参考 %s  %s",
    SHOP_NO_TIERS = "分档未知。请刷新清单、扫描价格或在购买页查看完整挂单。",
    SHOP_TIERS = "分档记录 %s", SHOP_SHORT = "仅有 %d", SHOP_CAPPED = "限价内 %d",
    SHOP_COVERED = "可购 %d 件，合计 %s", SHOP_OVER = "超限", SHOP_EMPTY = "拖入物品或输入链接 / ID，保存后即可查看缺口。",
    SHOP_MET = "已无缺少的物品。", SHOP_WAIT = "正在等待读取角色或完整背包，缺口和补购花费暂时未知。",
    SHOP_SEARCH = "点击物品名查价。相同 ID 合并，购买前请核对词缀。", SHOP_NAME_WAIT = "物品名称尚未就绪。",
    SHOP_CRAFTS = "次数", SHOP_OUTPUT = "产出", SHOP_MODE = "方式", SHOP_MAKE = "自制", SHOP_BUY = "买入",
    SHOP_MATERIALS = "整批材料", SHOP_PRODUCT = "整批成品", SHOP_SWITCH_BUY = "改买成品", SHOP_SWITCH_MAKE = "改为自制",
    SHOP_REMOVE_PLAN = "移除计划", SHOP_PLAN_EMPTY = "请在专业制作界面添加固定产量的计划。",
    SHOP_RECIPE = "配方 #%d%s  ·  %s", SHOP_RANK = "  等级 %d", SHOP_BATCH = "每次 %d 件 × %d 次 = %d 件",
    SHOP_COMPARE = "整批价格按分档独立计算，不扣库存，不限价。补购按当前方式和限价计算。",
    SHOP_ORDER = "背包、待取和低价挂单先满足常备和一次性目标，再按计划顺序分配。",
    SHOP_BAD_CRAFTS = "制作次数须为正整数。", SHOP_PART = "材料 %d / %d    %s × %d",
    FINDER_TITLE = "装备选购",
    FINDER_MORE = "更多筛选", FINDER_LESS = "收起筛选",
    FINDER_DISABLED = "请先在「拍卖与估值」中启用拍卖行价格，再在「装备与评分」中启用装备选购。",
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
    L.QUICK_OPEN = "Quick access"
    L.GENERAL_SETTINGS = "General"
    L.HOME_HINT = "Expand LitePlus on the left to choose a feature. Hover over a setting for details."
    L.SETTINGS_PENDING = "LitePlus: Apply or discard your pending game settings first."
    L.SETTINGS_AUCTION_BUSY = "LitePlus: Settings closes the auction house. Wait for the scan to finish or stop the manual refresh first."
    L.SHOPPING_AND_CRAFTING = "Shopping and crafting"
    L.AUCTIONS_AND_VALUE = "Auctions and valuation"
    L.GEAR_AND_SCORES = "Gear and scores"
    L.PRICES_SCOPE = "Turning this off pauses price tracking, Shopping List, crafting costs, Gear Finder and Bag Valuation. Saved prices and lists are kept."
    L.PRICES_REQUIRED = "Enable auction prices under Auctions and valuation to use Shopping List, crafting costs and Gear Finder."
    L.AT_AUCTION = "At the auction house"
    L.AUCTION_HELPER_GUIDE = "Talk to an auctioneer and click Auction Helper at the bottom of the auction house. Keep it open while scanning."
    L.VALUATION_GUIDE = "In Auction Helper, choose Bag Valuation to see auctionable surplus after reserves and estimated net proceeds."
    L.PORTABLE_LIST = "Portable list"
    L.SHOP_VIEW_HINT = "Outside combat, type /lpshop to check missing items and crafting plans without an auction scan."
    L.SHOP_PLAN_HINT = "In your profession window, select a learned recipe, set the craft count and click Add to List."
    L.SHOP_MERCHANT_HINT = "Merchants selling missing materials show quantities and page numbers beside the shop. Buy items manually."
    L.SHOP_MANAGE_HINT = "Open Auction Helper → Shopping List at the auction house to edit targets, reserves, pending pickups, limits and plans."
    L.OPEN_FINDER = "Open Gear Finder"
    L.FINDER_OPEN_HINT = "Scan prices in Auction Helper. Type /lpgear away from the auction house to view gear from this session."
    L.OPEN_ZONES = "View recommendations"
    L.ZONES_DISABLED = "Enable the leveling zone button under Maps and leveling first."
    L.SHOP_SEARCH_TAGS = { "materials", "reagents", "restock", "buy", "merchant", "crafting plans" }
    L.CRAFTING_SEARCH_TAGS = { "profit", "recipe", "material costs" }
    L.GEAR_SEARCH_TAGS = { "gear upgrades", "equipment", "recommendations" }
    L.INVENTORY_SEARCH_TAGS = { "alts", "bank records", "character inventory" }
    L.ZONE_SEARCH_TAGS = { "level up", "experience", "XP", "quest recommendations", "leveling route" }
    L.MAPS_AND_LEVELING = "Maps and leveling"
    L.SHOW_MINIMAP_BUTTON = "Show minimap button"
    L.MINIMAP_BUTTON_HINT = "Left-click outside combat to open LitePlus settings. The game closes the auction house, bags and other windows."
    L.MINIMAP_DRAG_HINT = "Drag to move the button around the round minimap."
    L.COMBAT_ALERTS = "Combat alerts"
    L.PROC_OVERLAYS = "Show spell alerts"
    L.PROC_OVERLAYS_HINT = "Show class effects around your character. Turn this off separately if another addon provides them. New displays are prepared once combat and aura restrictions end."
    L.PROC_BUTTONS = "Highlight triggered action buttons"
    L.PROC_BUTTONS_HINT = "Highlight matching spells and macros with an identifiable current spell on Blizzard bars. The gold border marks a proc. Cooldowns, range and resource costs still apply."
    L.PROC_VISUAL_TIMER = "Visual countdown"
    L.PROC_VISUAL_TIMER_HINT = "Shrink spell alerts from both ends as the aura runs out. You can also show the numeric countdown."
    L.PROC_TEXT_TIMER = "Numeric countdown"
    L.PROC_TEXT_TIMER_HINT = "Show time left beside the spell alert. Stack counts stay visible when this is off. Abilities tracked by usability alone, such as Overpower, have no countdown."
    L.PROC_SCALE = "Spell alert size"
    L.PROC_OPACITY = "Spell alert opacity"
    L.PROC_PREVIEW = "Preview alerts"
    L.PROC_PREVIEW_HINT = "Outside combat, click Preview alerts or type /lpproc test for a five-second preview of enabled effects."
    L.PROC_WAIT = "LitePlus: Preview is available after combat and aura restrictions end."
    L.PROC_DISABLED = "LitePlus: Enable spell alerts or action button highlights first."
    L.PROC_NO_AURAS = "LitePlus: Blizzard aura controls are unavailable. Some alerts will be missing."
    L.PROC_TRACE_ON = "LitePlus: Showing native events. 1 means glowing, 0 means off, ? means unknown. Type /lpproc again to stop."
    L.PROC_TRACE_OFF = "LitePlus: Stopped showing native events."
    L.PROC_EVENT = "LitePlus %s  spell %s  native glow %s"
    L.PROC_BUTTON = "Action bar"
    L.BAGS_AND_BANK = "Bags and bank"
    L.MOVE_BAGS = "Move default backpack and bank"
    L.MOVE_BAGS_TOOLTIP = "Drag the title bars of the default combined backpack and bank. Each window remembers its own position."
    L.BAG_POSITIONS_HINT = "Reset positions only affects Blizzard's backpack and bank."
    L.RESET_POSITIONS = "Reset positions"
    L.BACKPACK_PREVIEW = "Unified backpack"
    L.BACKPACK_PREVIEW_HINT = "Open with the usual bag keys, bag buttons or /lpbags. General bags share the top grid; reagent, profession and ammunition bags are grouped by type, with keys last. Bottom icons toggle sections, and dragging the title saves the position. Changes to the main toggle during combat apply after combat ends."
    L.OPEN_BACKPACK_PREVIEW = "Open backpack"
    L.BACKPACK_SETTINGS_COMBAT = "You can't open the backpack from Settings in combat. Close Settings, then use your bag key or type /lpbags."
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
    L.VALUATION_TITLE = "Bag Valuation"
    L.VALUATION_KIND, L.VALUATION_MIN = "Item type", "Min. value (gold)"
    L.VALUATION_SURPLUS_ONLY, L.VALUATION_ABOVE, L.VALUATION_PRICED = "Surplus only", "Above vendor only", "Hide unpriced"
    L.VALUATION_NAME, L.VALUATION_HELD, L.VALUATION_RESERVED, L.VALUATION_SURPLUS = "Item", "Held", "Reserved", "Surplus"
    L.VALUATION_PRICE, L.VALUATION_VENDOR, L.VALUATION_VALUE = "Auction each", "Vendor each", "Gross value"
    L.VALUATION_PROCEEDS, L.VALUATION_NET = "Net proceeds", "Est. proceeds after %d%% fee"
    L.VALUATION_TOTAL = "Filtered gross value at known prices  %s"
    L.VALUATION_MISSING = "Unpriced  %d types · %d items (includes hidden surplus)"
    L.VALUATION_PENDING = "Bag or reservation data is incomplete. Only verified items are shown. Total unavailable."
    L.VALUATION_EMPTY, L.VALUATION_INVALID = "No matching auctionable items.", "Enter a nonnegative minimum value."
    L.VALUATION_SEARCH = "Click to search. Matching prices from this market and login only."
    L.VALUATION_EDIT, L.VALUATION_KEEP = "Right-click to set stock.", "Keep in stock (0 to clear)"
    L.VALUATION_SAVE, L.VALUATION_CANCEL, L.VALUATION_FAILED = "Save", "Cancel", "Could not save. Check the quantity to keep."
    L.VALUATION_ELIGIBLE, L.VALUATION_NEED = "Auctionable", "Plans and stock to keep for this item"
    L.VALUATION_ALLOCATION = "Reserve in bag order across variants. Bound, locked and other ineligible items are skipped."
    L.VALUATION_SELL, L.VALUATION_DIFF = "Vendor value of surplus", "Difference vs. vendor (before fees)"
    L.VALUATION_CAUTION = "Prices are estimates. Vendors may refuse items."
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
    L.AUCTION_PRICES = "Enable auction prices"
    L.AUCTION_PRICES_HINT = "Show the last recorded auction price per item. Hold Shift for the stack estimate and record time. Browsing, searches and full scans by LitePlus or other addons update prices. Turning this off keeps your records. Vendors can still refuse items that lack the \"Not accepted\" warning."
    L.CRAFTING_COSTS = "Show profession crafting costs"
    L.CRAFTING_COSTS_HINT = "Requires auction prices. Crafting savings compare making an item with buying it. Sale profit also deducts the auction fee. Green means a gain and red means a loss. Hold Shift for materials and batch totals."
    L.NEUTRAL_CUT = "Use the neutral auction house fee (15%)"
    L.NEUTRAL_CUT_HINT = "Use 15% instead of the default 5% faction fee for crafting sale profit and bag proceeds. This changes only the fee, leaving price sources unchanged."
    L.CRAFT_PLAN_ADD = "Add to List"
    L.CRAFT_PLAN_VIEW = "View List"
    L.CRAFT_PLAN_HINT = "Set the planned batch count for %s to %d. Adding the same recipe at the same level again keeps your Craft or Buy choice."
    L.CRAFT_PLAN_UNAVAILABLE = "Select a learned item recipe in your own profession window and wait for its details to load."
    L.CRAFT_PLAN_MATERIALS = "Requires fixed materials and quantities. Remove any selected optional reagents first."
    L.CRAFT_PLAN_VARIABLE = "This recipe yields a variable number of items and cannot be added."
    L.CRAFT_PLAN_COUNT = "Enter a valid number of crafts."
    L.CRAFT_PLAN_LOADING = "Waiting for the crafted item's name to load."
    L.CRAFT_PLAN_NO_NAME = "The crafted item's name is unavailable. Reopen the profession window to try again."
    L.CRAFT_PLAN_COMBAT = "You can add recipes after combat ends."
    L.CRAFT_PLAN_ADDED = "Shopping list updated for %s. Batch count set to %d."
    L.CRAFT_PLAN_FAILED = "Could not update the shopping list."
    L.CRAFT_COST = "Crafting cost"
    L.CRAFT_DIFFERENCE = "Crafting savings"
    L.CRAFT_PROFIT = "Sale profit after %d%% fee"
    L.CRAFT_MATERIAL = "  %s × %d"
    L.CRAFT_MATERIAL_PRICE = "%s × %d %s"
    L.CRAFT_SHIFT_HINT = "<Hold Shift to show material details>"
    L.CRAFT_VARIABLE_COST = "Cost to craft %d–%d"
    L.SHOW_AUCTION_SCAN_BUTTON = "Show auction house scan button"
    L.AUCTION_SCAN_BUTTON_HINT = "Show Scan prices at the top right of the Auction Helper tab. Prices still update when the button is hidden. When scanning with another addon, keep the auction house open until LitePlus finishes."
    L.AUCTION_HELPER = "Auction Helper"
    L.AUCTION_SHOPPING = "Enable Shopping List"
    L.AUCTION_SHOPPING_HINT = "Requires auction prices. Add plans in your profession window and type /lpshop to view the list. Merchants show reminders for missing items they sell. Turning this off keeps your list and reserves."
    L.AUCTION_VALUATION = "Enable Bag Valuation"
    L.AUCTION_VALUATION_HINT = "Requires auction prices. Estimate the value of auctionable surplus after reserves. Net proceeds assume one sale per row and exclude deposits lost on failed listings. Actual prices may differ."
    L.AUCTION_SNAPSHOT = "Last scan %s"
    L.AUCTION_SCAN_ONLY = "Click Scan prices at the top right to update quotes. Enable Auction Helper pages in settings."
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
    L.SHOP_REFRESH, L.VALUATION_REFRESH = "Refresh list", "Refresh value"
    L.SHOP_REFRESH_HINT = "Check prices and quantities for shortages. On the crafting plans page, also check ingredients and products. Available during the full scan cooldown."
    L.VALUATION_REFRESH_HINT = "Check minimum prices for all auctionable surplus, including filtered items. Shopping List tiers stay unchanged."
    L.REFRESH_PROGRESS, L.REFRESH_STOP_HINT = "Refreshing %d/%d", "Click again to stop. Leaving this page stops further queries."
    L.REFRESH_DONE, L.REFRESH_PARTIAL = "Items checked %d", "Some results could not be confirmed. Check individual quote times."
    L.REFRESH_STOPPED = "Refresh stopped. Completed quotes were kept."
    L.REFRESH_TIMEOUT = "Auction house timed out. Unchecked items keep their previous records."
    L.REFRESH_FAILED = "Could not complete the query. Try again later."
    L.FINDER_SETTING = "Enable Gear Finder"
    L.FINDER_HINT = "Requires auction prices. After a full scan, open Auction Helper or type /lpgear to see gear from this session. Turning this off discards the snapshot and keeps saved prices."
    L.SHOP_TITLE = "Shopping List"
    L.SHOP_DISABLED = "Enable auction prices under Auctions and valuation and Shopping List under Shopping and crafting."
    L.SHOP_TRACKER_EMPTY = "Add items in your profession window or Auction Helper."
    L.SHOP_TRACKER_WAIT = "Waiting for character or bag data. Missing quantities are unknown."
    L.SHOP_MERCHANT, L.SHOP_MERCHANT_PAGE = "Shopping List · Sold here", "Page"
    L.SHOP_MERCHANT_PRICE, L.SHOP_MERCHANT_PACK = "Price", "%s / %d items"
    L.SHOP_MERCHANT_EXTRA, L.SHOP_MERCHANT_TOTAL = "Other costs", "%d missing    Estimated cost %s"
    L.SHOP_MERCHANT_INCOMPLETE = "Some item details are unavailable. Total unknown."
    L.SHOP_ITEMS, L.SHOP_PLANS, L.SHOP_MISSING_ONLY = "Items", "Crafting plans (%d)", "Missing only"
    L.SHOP_ADD, L.SHOP_TOTAL, L.SHOP_ITEM = "Add item", "Total to buy  %s", "Item"
    L.SHOP_TARGET, L.SHOP_BAGS, L.SHOP_PENDING, L.SHOP_NEED = "Target", "Bags", "Pending", "Need"
    L.SHOP_LOWEST, L.SHOP_COST, L.SHOP_DETAILS = "Lowest tier", "To buy", "Details"
    L.SHOP_REMOVE, L.SHOP_REMOVE_MANUAL = "Remove", "Clear One-time, Keep, Pending and Max each"
    L.SHOP_ONCE, L.SHOP_KEEP, L.SHOP_LIMIT = "One-time", "Keep", "Max each (gold)"
    L.SHOP_INPUT, L.SHOP_SAVE, L.SHOP_CLEAR = "Drop item or enter link / ID", "Save", "Clear one-time"
    L.SHOP_EDIT_HINT = "Enter 0 to clear a quantity. A price of 0 excludes paid listings. Leave it blank for no limit."
    L.SHOP_PENDING_HINT = "Enter uncollected purchases under Pending. Clear it manually on pickup to avoid double counting."
    L.SHOP_INVALID = "Check the link or ID, whole quantities and price (up to 4 decimals). New items need a target."
    L.SHOP_SELECTION, L.SHOP_OLD, L.SHOP_REFERENCE = "Plans %d    #%d  %s", "Reference only", "Last quote %s  %s"
    L.SHOP_NO_TIERS = "No tiers yet. Refresh the list, scan or open the full listings in Buy."
    L.SHOP_TIERS, L.SHOP_SHORT, L.SHOP_CAPPED = "Tiers as of %s", "Only %d", "In limit %d"
    L.SHOP_COVERED, L.SHOP_OVER = "%d available for %s", "Over"
    L.SHOP_EMPTY, L.SHOP_MET = "Drop an item or enter a link / ID, then save a target.", "No missing items."
    L.SHOP_WAIT = "Waiting for your character or bags. Missing quantities and costs are unknown."
    L.SHOP_SEARCH, L.SHOP_NAME_WAIT = "Click to search. Check gear suffixes. Counts use item IDs.", "Item name is still loading."
    L.SHOP_CRAFTS, L.SHOP_OUTPUT, L.SHOP_MODE, L.SHOP_MAKE, L.SHOP_BUY = "Crafts", "Output", "Mode", "Craft", "Buy"
    L.SHOP_MATERIALS, L.SHOP_PRODUCT, L.SHOP_SWITCH_BUY, L.SHOP_SWITCH_MAKE = "Materials", "Products", "Buy instead", "Craft instead"
    L.SHOP_REMOVE_PLAN, L.SHOP_PLAN_EMPTY = "Remove plan", "Add a fixed-yield plan in the profession window."
    L.SHOP_RECIPE, L.SHOP_RANK, L.SHOP_BATCH = "Recipe #%d%s  ·  %s", "  Rank %d", "%d per craft × %d crafts = %d items"
    L.SHOP_COMPARE = "Batch prices use all tiers before stock or limits. To buy follows your chosen mode and limits."
    L.SHOP_ORDER = "Bags, pending items and cheap tiers go to Keep and One-time first, then to plans in order."
    L.SHOP_BAD_CRAFTS, L.SHOP_PART = "Enter a positive whole number of crafts.", "Material %d / %d    %s × %d"
    L.FINDER_TITLE = "Gear Finder"
    L.FINDER_MORE, L.FINDER_LESS = "More filters", "Fewer filters"
    L.FINDER_DISABLED = "Enable auction prices under Auctions and valuation and Gear Finder under Gear and scores."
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
