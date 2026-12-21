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

视觉倒计时用 `SetDurationBar` 驱动居中收缩的透明状态条，特效纹理的遮罩跟随填充区。数字倒计时使用独立的 `SetDurationText`，层数仍由 `SetApplicationCount` 显示。关闭时分别调用 `ClearDurationBar` 和 `ClearDurationText`，并用零时长对象重置状态条。受限时延后解绑，限制解除后清理临时监听。原有的 `spellAlerts.timer` 仅用于初始化缺失的 `visualTimer`，`textTimer` 默认关闭。预览单独使用五秒的计时对象，切换角色特效总开关会结束预览。

`SpellActivation.lua` 管理开关、原生提示事件、技能可用状态和预览。动作条布局变化、界面恢复和临时显示动作条时共用一次延迟刷新，等暴雪更新按钮位置和可见性后再绑定。拖动技能通过网格事件刷新，快速按键绑定、法术书和专业总览通过各自的开关回调刷新。诊断命令复用按钮匹配逻辑，无需启用高亮。原生事件可以补充角色特效时，图案与光环文字分槽显示，切换图案保留倒计时和层数。

每个冰枪术按钮只绑定一次。公开事件按寒冰指或目标冻结合并，角色周围的提示独立显示。战斗中，暴雪分别控制玩家和目标光环的纹理显隐。两张纹理在同一外圈位置使用同一个动画组、相同的播放顺序和 `ALPHAKEY` 混合模式。只要该按钮使用 LitePlus 的光环显示，动画组就保持同步运行，两个光环都消失后没有可见纹理。插件不读取受限的光环状态。用 `/lpproc` 核对原生事件时，输出中的 1 和 0 只描述游戏的高亮状态。回放和法师实测步骤见 [测试说明](../tests/README.md#combat-alerts)。

## 修改与验证

移动文件时更新 TOC 和引用该路径的文档、署名。常规回放用 [load.lua](../tests/support/load.lua) 按文件名选择模块，按 TOC 顺序加载。新增依赖时也把它加入相关回放。先运行 [完整加载检查](../tests/check-load.lua)，再按 [回放说明](../tests/README.md) 验证相关功能。`GearWeightSource/check-tooltips.lua` 在不含 `tests/` 的源码包中独立运行。
