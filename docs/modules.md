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
| 随身购物清单和商人提醒 | `ShoppingTracker` 管理 `/lpshop` 窗口、商人侧栏和商品标记。两个窗口共用一次背包读取，通过 `ShoppingList.Quantities` 计算缺口。 |
| 背包估值 | `BagValuationData` 读取可拍卖物品，按槽位顺序分配预留量并计算剩余价值。`BagValuation` 管理筛选、编辑和页面刷新。 |
| 装备查找 | `AuctionGear` 评估候选装备，`GearFinder` 管理列表和跨页复用。`AuctionHelper` 管理页面切换及跳转到购买页。 |

`AuctionVendor.lua` 和 `VendorFinder.lua` 保留专项回放，当前未列入 TOC。

## 背包、银行与物品提示

- [Bags/](../Modules/Bags/) 中的 `BackpackLayout` 负责分类和排列，`BagGrid` 复用窗口控件与格子更新逻辑。`Backpack` 和 `Bank` 各自管理窗口与原生界面的交接。`MovableBags` 处理原生窗口移动。
- `Inventory` 独立保存角色物品与金币记录。`ItemTips` 组织物品提示，各项装备比较共用 `GearScore`。

## 地图与练级

[Leveling/](../Modules/Leveling/) 中的 `LevelingZones` 判断任务资格、比较地区并预测后续任务。`LevelingProgress` 根据角色实际等级、游戏时间和经验计算升级进度。`LevelingWindow` 管理按钮、预览和详情。窗口与 `QuestPins` 共用 `QuestRows`，姓名板标记由 `QuestDots` 处理。小地图设置按钮独立放在 `MinimapButton.lua`。

## 修改与验证

移动文件时更新 TOC 和引用该路径的文档、署名。常规回放用 [load.lua](../tests/support/load.lua) 按文件名选择模块，按 TOC 顺序加载。新增依赖时也把它加入相关回放。先运行 [完整加载检查](../tests/check-load.lua)，再按 [回放说明](../tests/README.md) 验证相关功能。`GearWeightSource/check-tooltips.lua` 在不含 `tests/` 的源码包中独立运行。
