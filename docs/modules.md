# LitePlus 模块分工

[LitePlus.toc](../LitePlus.toc) 决定文件加载顺序。[Core.lua](../Core.lua) 在收到 LitePlus 自己的 `ADDON_LOADED` 后准备 `LitePlusDB`，依次初始化功能，最后注册设置。文件顶层的 `local grid = ns.BagGrid` 会立即读取依赖，因此 `BagGrid.lua` 要先于背包和银行窗口加载。

独立功能可以直接放在 [Modules/](../Modules/)。一组文件共同维护同一功能时，按功能归入子目录。拆出的计算模块由所属功能调用，窗口继续管理自己的事件、计时器和刷新。

## 拍卖行

[AuctionPrices.lua](../Modules/Auction/AuctionPrices.lua) 管理功能开关、拍卖行开关事件、全量扫描冷却和结果发布。沿操作查找代码时，可从以下入口开始。

| 操作 | 主要模块 |
| --- | --- |
| 全量扫描 | `AuctionScanner` 控制分批读取、等待物品名和超时。`AuctionPrices` 处理单行数据，扫描结束后发布装备快照。 |
| 浏览、搜索、手动刷新 | `AuctionRefresh` 调度手动请求和翻页。`AuctionSearch` 读取浏览结果及商品、物品详情，汇总发生变化的物品 ID。 |
| 写入和读取报价 | `AuctionQuotes` 匹配装备变体，按市场和观察顺序写入最低价。延迟加载的名称沿用原批次的时间和顺序。 |
| 计算可购数量和估值 | `AuctionMarket` 维护本次登录、当前市场的价格档位和失效记录。物品提示可以用历史参考价，背包估值使用 `GetCurrentPrice`。 |
| 购物和制造 | `ShoppingList` 保存角色目标、计算预留与缺口，`ShoppingFinder` 管理拍卖助手中的编辑和估价。`CraftingCosts` 读取配方并计算成本，`CraftingPlan` 提供「加入清单」和「查看清单」按钮。 |
| 随身购物清单和商人提醒 | `ShoppingTracker` 管理 `/lpshop` 窗口、商人侧栏和商品标记。两个窗口共用一次背包读取，通过 `ShoppingList.Quantities` 计算缺口。随身清单在筛选前汇总手填的待取数量，有待取时提醒玩家收货后清零。 |
| 背包估值 | `BagValuationData` 读取可拍卖物品，按槽位顺序分配预留量并计算剩余价值。`BagValuation` 管理筛选、编辑和页面刷新。 |
| 装备查找 | `AuctionGear` 评估候选装备，`GearFinder` 管理列表和跨页复用。`AuctionHelper` 管理页面切换及跳转到购买页。 |

`ItemTips` 和 `BagValuationData` 通过 `AuctionPrices.IsVendorRejected` 查询[商人拒收名单](../Data/VendorRejections.lua)，也会检查背包格的 `hasNoValue` 标记。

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

角色特效淡入 0.2 秒、淡出 0.1 秒。光环槽用 `AddAuraShownAnimation` 播放一次淡入，刷新时不重播。准备控件时从状态条取得暴雪复用的计时对象。独立的普通框架每秒最多 40 次将 `IsZero` 和 `EvaluateRemainingDuration` 的返回值直接传给 `SetAlphaFromBoolean`，不判断光环状态或读取秒数。暴雪光环容器保留自己的 `OnUpdate`，按需处理光环变化。自然到期前的最后 0.1 秒淡出，无时限光环保留正常亮度，提前移除由暴雪立即隐藏。普通提示只在过渡时更新，预览的两段动画都在原有五秒内完成。动作条外圈独立显隐。

关闭视觉倒计时会移除遮罩，淡出仍需要状态条计时。数字倒计时使用独立的 `SetDurationText`，关闭时调用 `ClearDurationText`，层数仍由 `SetApplicationCount` 显示。关闭角色特效会结束预览、停止淡出刷新并调用 `ClearDurationBar`，同时用零时长对象重置状态条。受限时延后解绑，限制解除后清理临时监听。原有的 `spellAlerts.timer` 仅用于初始化缺失的 `visualTimer`，`textTimer` 默认关闭。

`SpellActivation.lua` 管理开关、原生提示事件、技能可用状态和预览。动作条布局变化、界面恢复和临时显示动作条时共用一次延迟刷新，等暴雪更新按钮位置和可见性后再绑定。拖动技能通过网格事件刷新，快速按键绑定、法术书和专业总览通过各自的开关回调刷新。诊断命令复用按钮匹配逻辑，无需启用高亮。角色特效的图案、时长和层数共用一个光环槽。原生按钮高亮只补充一层浅色底图，关闭视觉倒计时也不会中断光环或重播淡入。

原生动作条高亮按法术 ID 分别记录。若暴雪已显示对应的角色特效，同一次高亮在特效结束后不再补画图案，避免高亮较晚消失时闪一下。下一次独立高亮仍可补充提示。

### 动作条开场与交接

每条规则统一决定开场动画的来源，各按钮再按当前槽位决定是否显示。公开事件和预览优先使用独立的 `ActionButtonSpellAlertTemplate` 播放 0.7 秒开场动画。普通光环槽通过 `AddAuraShownAnimation` 播放同一套图集，不给受限控件挂脚本。

| 场景 | 显示行为 |
| --- | --- |
| 可读光环与公开事件同时出现 | 保留光环槽的开场。光环先消失时，公开事件接续循环外圈。 |
| 公开事件先到，确认没有光环 | 由模板播放开场。后到的光环只运行循环外圈，接手时不会露出第二段开场。 |
| 暴雪接管、预览或切页 | 已定位的普通光环容器保持订阅，暂时透明。切回时无需重建槽位。关闭高亮时隐藏整个框架。 |
| Alt+Z 恢复界面 | 在暴雪重建槽位前为已有或状态未知的光环选用纯循环外圈。确认光环已经结束后，下一次触发才可播放开场。 |
| 触发条件部分受限 | 未知状态不能证明旧触发已经结束。保留外圈，跳过无法确认的新开场。 |

普通按钮的光环容器预先创建两个互斥的槽位。`proc` 带开场，`resume` 只有循环外圈。通过容器的 `SetAuraSlotEnabled` 切换，插件不查询受限动画的播放进度。

冰枪术和层数触发沿用原有外圈，模板只播放开场。`UNIT_AURA` 只核对客户端允许查询的光环。冰枪术任一来源生效即可高亮，只有两个来源都确认结束后才允许下一次开场。同一帧内先消失再接替也不重播。层数达到要求时才播放开场。

每个冰枪术按钮只绑定一次。公开事件按寒冰指或目标冻结合并，角色周围的提示独立显示。战斗中，暴雪分别控制玩家和目标光环的纹理显隐。两张纹理在同一外圈位置使用同一个动画组、相同的播放顺序和 `ALPHAKEY` 混合模式。只要该按钮使用 LitePlus 的光环显示，动画组就保持同步运行，两个光环都消失后没有可见纹理。插件不读取受限的光环状态。用 `/lpproc` 核对原生事件时，输出中的 1 和 0 只描述游戏的高亮状态。回放和法师实测步骤见 [测试说明](../tests/README.md#combat-alerts)。

## 修改与验证

移动文件时更新 TOC 和引用该路径的文档、署名。常规回放用 [load.lua](../tests/support/load.lua) 按文件名选择模块，按 TOC 顺序加载。新增依赖时也把它加入相关回放。先运行 [完整加载检查](../tests/check-load.lua)，再按 [回放说明](../tests/README.md) 验证相关功能。`GearWeightSource/check-tooltips.lua` 在不含 `tests/` 的源码包中独立运行。
