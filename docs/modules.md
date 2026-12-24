# LitePlus 模块分工

[LitePlus.toc](../LitePlus.toc) 决定文件加载顺序。[Core.lua](../Core.lua) 在收到 LitePlus 自己的 `ADDON_LOADED` 后准备 `LitePlusDB`，依次初始化功能，最后注册设置。文件顶层的 `local grid = ns.BagGrid` 会立即读取依赖，因此 `BagGrid.lua` 要先于背包和银行窗口加载。

独立功能可以直接放在 [Modules/](../Modules/)。一组文件共同维护同一功能时，按功能归入子目录。拆出的计算模块由所属功能调用，窗口继续管理自己的事件、计时器和刷新。

## 拍卖行

[AuctionPrices.lua](../Modules/Auction/AuctionPrices.lua) 管理功能开关、拍卖行开关事件、全量扫描冷却和结果发布。沿操作查找代码时，可从以下入口开始。

| 操作 | 主要模块 |
| --- | --- |
| 全量扫描 | `AuctionScanner` 控制分批读取、等待物品名和超时。`AuctionPrices` 处理单行数据，扫描结束后发布装备快照。 |
| 浏览、搜索、手动刷新 | `AuctionRefresh` 调度手动请求和翻页。`AuctionSearch` 读取浏览结果及商品、物品详情，汇总发生变化的物品 ID。 |
| 写入和读取报价 | `AuctionQuotes` 匹配装备变体，按市场和观察顺序写入最低价。词缀编号非零时，须先取得基础名，再由拍卖条目或示例链接确认不同的完整名称。确认前物品 ID 最低价仅作参考。延迟加载的名称沿用原批次的时间和顺序。 |
| 计算可购数量和估值 | `AuctionMarket` 维护本次登录、当前市场的价格档位和失效记录。物品提示可以用历史参考价，背包估值使用 `GetCurrentPrice`。 |
| 购物和制造 | `ShoppingList` 保存角色目标、计算预留与缺口，`ShoppingFinder` 管理拍卖助手中的编辑和估价。`CraftingCosts` 读取配方并计算成本，`CraftingPlan` 提供「加入清单」和「查看清单」按钮。 |
| 随身购物清单和商人提醒 | `ShoppingTracker` 管理 `/lpshop` 窗口、商人侧栏和商品标记。两个窗口共用一次背包读取，通过 `ShoppingList.Quantities` 计算缺口。随身清单在筛选前汇总手填的待取数量，有待取时提醒玩家收货后清零。 |
| 背包估值 | `BagValuationData` 读取可拍卖物品，按槽位顺序分配预留量并计算剩余价值。`BagValuation` 管理筛选、编辑和页面刷新。 |
| 装备查找 | `AuctionGear` 评估候选装备，`GearFinder` 管理列表和跨页复用。`AuctionHelper` 管理页面切换及跳转到购买页。 |

`ITEM_DATA_LOAD_RESULT` 或 `ITEM_KEY_ITEM_INFO_RECEIVED` 到达时，`AuctionPrices` 只重新处理该物品的待定报价。即使最低价没有变化，名称也可能改变提示里的参考价标记，因此会通知对应的物品提示刷新。

`ItemTips` 和 `BagValuationData` 通过 `AuctionPrices.IsVendorRejected` 查询[商人拒收名单](../Data/VendorRejections.lua)，也会检查背包格的 `hasNoValue` 标记。

### 全量扫描性能

收到回包时立即读取第一批，随后通过 `OnUpdate` 逐帧推进，每帧最多一批。每批最多执行 250 轮，每轮最多读取 4 条新挂单、补读 1 条挂单。每轮结束检查 6 毫秒预算，因此较慢的一轮可能使本批略超预算。

首轮遍历结束后先等 2 秒。到时仍在等名称的不同物品 ID 每满 64 个，额外给 1 秒，最多加 2 秒，只计算一次。大量同 ID 挂单只算一个，单纯缺少价格字段不计入。延长时仍在第 2 秒开始分帧复查，防止漏掉没有加载通知的名称。资料到齐立即结束，没有可读行时停止逐帧回调。最后只复查仍待处理的行，包含尚未处理的加载通知。最长 4 秒的等待不包含最终分批读取耗时。

只有单件装备已给出可用名称、价格和必要的卖家信息，但缺少链接时，才暂存候选。收到加载通知后，链接必须指向相同物品 ID，且独立确认与挂单一致、不同于基础名的完整名称，才能省去一次 `GetReplicateItemInfo`。条件不符时重新读取挂单。第 2 秒的主动复查和最终补读都读取完整挂单。候选仅在当前扫描期间使用，不写入存档。

`LitePlusDB.auctionPrices.lastScanAttempt` 只保留最近一次尝试。收到有效的挂单总数后，扫描结束或取消时会写入 `performance`，不保存逐行或逐批明细。外层 `received - started` 是等待服务器的秒数，只观察到回包时没有 `started`。下表的耗时单位均为毫秒。

| 字段 | 含义 |
| --- | --- |
| `reads`、`retryReads`、`finalReads` | 处理行总次数、加载事件及延长期主动复查次数、最终读取次数。总次数等于外层 `visited` 加后两项，和最终未解决的 `skipped` 含义不同。 |
| `pendingAtGrace`、`nameIDsAtGrace`、`extraGraceMs` | 第 2 秒待处理行数、仍在等待名称的不同物品 ID 数、获准延长的毫秒数。提前结束时前两项可缺省。 |
| `graceReads`、`graceResolved`、`lateResolved` | 延长时第 2 秒主动复查的行数及其中读成功的行数，另有延长后通过加载通知或最终补读读成功的行数。`graceReads` 已计入 `retryReads`。成功行数不等于新增变体报价数。 |
| `listingCalls`、`reuseAttempts`、`reusedListings` | 完整挂单查询次数、尝试复用次数和成功复用次数。完整查询次数等于 `reads - reusedListings`。 |
| `baseKeysBuilt` | 本次扫描首次把物品 ID 转成基础价格键的次数。同一 ID 的不同挂单和补读共用该键。 |
| `firstPassBatches`、`firstPassMs` | 从收到数据到首轮遍历结束的批次和耗时，包括穿插的补读与批间等待。提前中断时可能没有这两项。 |
| `batches`、`scanMs` | 到读取停止为止的总批次与耗时，包含首轮。两段耗时之差是首轮结束后等待和补读的时间。 |
| `workMs`、`maxBatchMs`、`budgetMs`、`budgetBatches` | 所有读取批次的执行时间之和、最慢一批的耗时、单批预算、达到预算的批次数。`workMs` 已计入 `scanMs`。 |
| `maxGapMs` | 首轮中相邻两批之间最长的等待，不含末尾的名称宽限期。 |
| `saveMs`、`publishMs` | 筛选并提交报价的耗时，随后生成购物价档和装备快照、同步刷新界面的耗时。另行调度的装备评分不计入。取消时没有这两项。 |

比较两次扫描时，先核对 `visited`、`skipped` 和 `saved`，再看首轮每秒读取条数、补读次数和批间等待。回包后的总耗时约为 `scanMs + saveMs + publishMs`。

从第一次读取开始，每 `sampleEvery` 次读取抽取一次，当前间隔为 97，包含首读和各类补读。`sampleReads` 记录样本数。下列字段前缀各有 `Calls` 和 `Ms` 两项，表示样本内的实际调用次数和累计耗时。样本中没有执行的操作省略相应字段。

| 字段前缀 | 调用 |
| --- | --- |
| `sampleListing`、`sampleLink` | `GetReplicateItemInfo`、`GetReplicateItemLink` |
| `sampleType`、`sampleLinkID` | 分别用物品 ID 查询未缓存的类型、用链接核对 ID 时调用的 `GetItemInfoInstant` |
| `sampleName`、`sampleInfo` | 读取基础名和链接名的 `GetItemNameByID`、补全名称的 `GetItemInfo` |
| `sampleBase`、`sampleVariant`、`sampleOffer` | Lua 侧的基础价格键与最低价、变体键与最低价、购物价档与装备候选更新 |

`sampleQuoteMs` 是样本在单行报价函数内的累计耗时，其中 `sampleApiMs` 为上述 API 用时之和，`sampleLuaMs` 为差值，包含表中最后三项、其他校验和计时开销。排队等待物品加载和最终批量写入另计。样本耗时已包含在 `workMs` 中，不能再相加。

## 背包、银行与物品提示

- [Bags/](../Modules/Bags/) 中的 `BackpackLayout` 负责分类和排列，`BagGrid` 复用窗口拖动、控件与格子更新逻辑。`Backpack` 和 `Bank` 各自保存统一窗口的位置，管理与原生界面的交接。
- 容量为零时，`Inventory`、`ShoppingList`、`BagValuationData` 和 `AuctionGear` 通过 Core 的 `ns.IsEmptyBagSlot` 确认空包位。主背包仍需等待，钥匙环可以为空，银行包位沿用 `ns.GetBankBagLocation`。各模块自行决定读取范围、数据不完整时的处理和重试时机。
- `Inventory` 独立保存角色物品与金币记录。`ItemTips` 组织物品提示，各项装备比较共用 `GearScore`。

## 地图与练级

[Leveling/](../Modules/Leveling/) 中的 `LevelingZones` 判断任务资格、比较地区并预测后续任务。`LevelingProgress` 根据角色实际等级、游戏时间和经验计算升级进度。`LevelingWindow` 管理按钮、预览和详情。窗口与 `QuestPins` 共用 `QuestRows`，姓名板标记由 `QuestDots` 处理。小地图设置按钮独立放在 `MinimapButton.lua`。

## 战斗辅助

[SpellActivation/](../Modules/SpellActivation/) 中的 `Rules.lua` 只生成当前职业的光环、技能和纹理映射。`Buttons.lua` 按动作条当前槽位、法术 ID 和本地化名称匹配等级与宏，按按钮在屏幕上的位置摆放独立的发光层。`Display.lua` 在限制解除时准备控件，交由暴雪的 `AuraContainer` 处理光环显示、层数、动画和倒计时。

视觉倒计时用 `SetDurationBar` 驱动居中收缩的透明状态条。左右弧线用 `Media/SpellTimerVertical.tga`，上下特效用 `Media/SpellTimerHorizontal.tga`。遮罩跟随填充区，`CLAMP` 将边缘的透明度延伸到亮区之外，保留约 25% 不透明度的轮廓。

同一特效的纹理共用一组缩放动画，倒计时和层数的位置保持不变。层数达标时，光环控件显示与底图同步缩放的亮图。光环与原生高亮可能先后显示同一图案时，由外层框架播放共享动画，切换图层不重启呼吸周期。两层分别控制透明度，光环时长清零时不会重置正在淡出的事件底图。

角色特效淡入 0.2 秒、淡出 0.1 秒。光环槽用 `AddAuraShownAnimation` 播放一次淡入。自然到期前的最后 0.1 秒淡出，无时限光环保留正常亮度，提前移除由暴雪立即隐藏。普通提示只在过渡时更新，预览的两段动画都在原有五秒内完成。动作条外圈独立显隐。

准备控件时从状态条取得暴雪复用的计时对象。角色特效共用一个普通框架，每秒最多刷新 40 次。当 `IsZero` 明确返回可读的真值时，只需恢复一次正常亮度。其他情况将 `IsZero` 和 `EvaluateRemainingDuration` 的结果直接传给 `SetAlphaFromBoolean`，不读取剩余秒数。所有角色特效容器隐藏时停止刷新。暴雪光环容器保留自己的 `OnUpdate`，按需处理光环变化。

关闭视觉倒计时会移除遮罩，淡出仍需要状态条计时。数字倒计时使用独立的 `SetDurationText`，关闭时调用 `ClearDurationText`，层数仍由 `SetApplicationCount` 显示。关闭角色特效会结束预览、停止淡出刷新并调用 `ClearDurationBar`，同时用零时长对象重置状态条。受限时延后解绑，限制解除后清理临时监听。原有的 `spellAlerts.timer` 仅用于初始化缺失的 `visualTimer`，`textTimer` 默认关闭。

`SpellActivation.lua` 管理开关、原生提示事件、技能可用状态和预览。动作条布局变化、界面恢复和临时显示动作条时共用一次延迟刷新，等暴雪更新按钮位置和可见性后再绑定。拖动技能通过网格事件刷新，快速按键绑定、法术书和专业总览通过各自的开关回调刷新。诊断命令复用按钮匹配逻辑，无需启用高亮。角色特效的图案、时长和层数共用一个光环槽。原生按钮高亮只补充一层浅色底图，关闭视觉倒计时也不会中断光环或重播淡入。

原生动作条高亮按法术 ID 分别记录。若暴雪已显示对应的角色特效，同一次高亮在特效结束后不再补画图案，避免高亮较晚消失时闪一下。下一次独立高亮仍可补充提示。

暴雪完整刷新光环时会清空并重新分配槽位。为避免同一特效再次淡入，角色提示预建两个互斥槽位。`proc` 带淡入，`resume` 直接显示。恢复界面或重新启用提示时，若光环仍在或无法确认已结束，使用 `resume`。遮罩、数字和淡出跟随当前槽位的计时对象。只有确认光环已结束，才切回 `proc`。

### 动作条动态外圈

实战和预览都使用暴雪的 `UI-HUD-ActionBar-Proc-Loop-Flipbook`，每秒循环 30 帧。参考 [Spell Forever 0.1.9 的光环高亮](https://github.com/aktalaybilisim/SpellForever/blob/b08a1572af6f95078e4264c33edd6e1669fc0da0/SpellForever/AuraEngine.lua#L160-L214)，每个按钮的每个光环来源只需一个槽位，由暴雪控制显隐。层数门槛交给 `SetApplicationBar`。仅开启动作条高亮时，LitePlus 无需另外监听 `UNIT_AURA`、`UNIT_FLAGS` 或 `UNIT_FACTION`。

普通技能同时收到公开事件和光环时，事件层显示外圈，光环容器暂时透明并继续更新。事件结束后，仍在生效的光环可以继续显示外圈。若暴雪已高亮某个法术等级，LitePlus 隐藏该等级的外圈，其他等级继续独立显示。

冰枪术沿用 SpellActivationOverlay 3.2.5（Forever）中 `components/glow.lua` 合并多个触发来源的思路。每个按钮只绑定一次，寒冰指和目标冻结分别由玩家、目标光环容器控制。两层外圈共用同一个动画组和播放顺序，使用 `ALPHAKEY` 防止重叠增亮。任一来源存在即可高亮，两个来源都消失后外圈才消失。角色周围的两个提示仍独立显示。

切页时优先保留原按钮的高亮控件，再为新增按钮分配空闲控件。只在副动作条上出现的技能，战斗外会为主动作条预留一个控件。战斗或光环限制期间若控件不足，原按钮继续高亮，新按钮等限制解除后补齐。

用 `/lpproc` 核对原生事件时，输出中的 1 和 0 只描述游戏的高亮状态。回放和法师实测步骤见 [测试说明](../tests/README.md#combat-alerts)。

## 修改与验证

移动文件时更新 TOC 和引用该路径的文档、署名。常规回放用 [load.lua](../tests/support/load.lua) 按文件名选择模块，按 TOC 顺序加载。新增依赖时也把它加入相关回放。先运行 [完整加载检查](../tests/check-load.lua)，再按 [回放说明](../tests/README.md) 验证相关功能。`GearWeightSource/check-tooltips.lua` 在不含 `tests/` 的源码包中独立运行。
