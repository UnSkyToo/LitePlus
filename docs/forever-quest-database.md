# Forever 任务数据库维护指南

维护者说“帮我更新任务数据库”时，按本文更新 LitePlus 自带的练级任务库。使用者只需安装 LitePlus。数据在开发时离线合并，客户端直接读取 Lua 表。更新任务库本身无需改推荐算法、插件版本或发布 ZIP。

任务库回答的是“这个角色现在去哪张地图，还有多少适合练级的任务”。任务按所属练级区域归类，最低可接等级决定能否接取，任务等级用于判断是否适级。奖励只收录交付经验。角色的完成记录、任务日志、地图剩余数和推荐分在游戏内计算。排序时把 `xp` 与同任务等级的交付经验比较，丰厚可加权、偏低可降权；画面上的数量始终按符合条件的任务 ID 计数，每个任务只计一次。以后调整权重无需重建数据库。

## Lua 文件与字段

运行时文件 [Data/Quests.lua](../Data/Quests.lua) 通过 `LitePlus.toc` 装入私有命名空间 `ns.QuestDB`。开发记录独立于角色的 SavedVariables。[快照清单](../QuestDBSource/snapshot.json) 固定版本、摘要与人工复核决定，[更新报告](quest-db-state.json) 记录收录数量、两库字段分歧、经验来源统计及未收录任务的原因。同一提交的源码归档提供[可编辑数据及重建说明](../QuestDBSource/README.md)。

游戏模块通过 `ns.QuestDB[id].map` 读取地图 ID，通过 `preAny` 和 `preAll` 区分任选前置与全部前置。生成器将 `mapID`、`minLv`、`maxLv` 缩写为 `map`、`min`、`max`，将 `pickupPoints` 单独编入同文件的 `ns.QuestPickups` 地图索引。`records.jsonl`、逐字段来源、人工修正和更新报告沿用开发字段名。

以下为格式示例，示例 ID 和数值仅用于说明写法。

```lua
local _, ns = ...

local A, H = 4294967373, 8589934770 -- Alliance, Horde

ns.QuestDB = {
    [100001]={map=1436, startMap=1436, endMap=1436, lv=15, min=8, xp=900, race=A},
    [100002]={map=1436, lv=17, min=9, race=A, preAny={100001}},
    [100003]={map=1439, lv=18, min=14, xp=0, race=H, req={skill={185, 50}}, flags=3},
}
```

| Lua 运行时字段 | 开发字段名 | 含义与规则 |
| --- | --- | --- |
| 表的数字键 | 任务 ID | 每个正整数 ID 一行，同名任务按各自 ID 保留。 |
| `map` | `mapID` | 必填，Forever 区域图的正整数 `UiMapID`。将来需要存 `AreaID` 时另设 `zoneID`。 |
| `startMap` | `startMap` | 可选，预计接取区域的 `UiMapID`。适用于“去哪里接任务”。 |
| `endMap` | `endMap` | 可选，预计交付区域的 `UiMapID`。适用于已满足交付条件的任务。 |
| `lv` | `lv` | 必填，正整数任务等级。 |
| `min` | `minLv` | 必填，正整数最低可接等级。两种等级的缺值、占位 0 或动态等级 -1 进入待核对清单。 |
| `max` | `maxLv` | 可选，最高可接等级，含边界，且应 ≥ `min`。 |
| `xp` | `xp` | 非负整数，基础交付经验。明确零奖励写 `xp=0`；未知时省略，评分时按中性处理。 |
| `race` | `race` | 正整数种族掩码，包含阵营限制；无限制时省略。 |
| `class` | `class` | 正整数职业掩码；无限制时省略。 |
| `preAll` | `preAll` | 列表中的前置任务须全部交付。 |
| `preAny` | `preAny` | 列表中的前置任务须至少交付一个。单前置写 `preAny={id}`。 |
| `excl` | `excl` | 列表中任一任务已在日志或已交付时，排除当前任务。 |
| `req` | `req` | 其他接取条件。沿用下表的子字段名，并列条件须同时满足。 |
| `flags` | `flags` | 分类位标记相加：`1` 可重复、`2` 日常、`4` 副本、`8` 团队副本。日常同时记可重复，即 `3`；无标记省略。 |

`A`、`H` 是文件内的局部数值常量，取自固定 QuestieDB 快照的完整联盟、部落种族掩码，并保存在 `records.jsonl` 首行的 `factionMasks`。只有 `race` 精确等于对应阵营掩码时才写别名；其他掩码保留数值，包括人类专属的 `race=1` 和兽人专属的 `race=2`。读取 `quest.race` 直接得到原始掩码。

地图主榜按 `map` 和任务 ID 归类。接取地和交付地分别判定，已知时即使与 `map` 相同也写入，省略一端表示该端地点未知。例：`#118` 和 `#119` 都归赤脊山（1433）；前者赤脊山接、艾尔文森林（1429）交，后者方向相反。目标完成后，窗口将任务移出待做数，按已知的 `endMap` 显示待交任务。交付地点未知时，所属练级区的详情会标明地点未知。普通已接任务的目标可能在第三张图，仅凭交付地点无法判断其推进区域。距离不参与推荐权重。

`req` 的 v1 写法如下。只写有实际含义的键。QuestieDB 的已知门槛无法用这些字段表达时，保留原规则和未收录原因，暂不将该任务计入“预计可做”。ATT 分歧按下面的主库优先规则记录。

| 子字段 | 形状与条件 |
| --- | --- |
| `active`、`started` | 各为任务 ID。`active` 要求该任务正在日志中；`started` 接受正在日志中或已交付。 |
| `untilDone`、`blockActive` | 各为任务 ID。前者在关联任务交付后失效，后者只在关联任务正在日志中时失效。 |
| `skill` | `{skillID, rank}`，已学习该专业且技能点数达到要求。 |
| `minRep`、`maxRep` | 各为 `{factionID, value}`，声望点数分别须 ≥ 下限、< 上限。保留阈值中的合法 0 和负数。 |
| `spell` | 正整数法术 ID，要求角色已学会该法术。 |
| `notSpell` | 正整数法术 ID，要求角色尚未学会该法术。与其他 `req` 条件同时满足。 |

`spell` 和 `notSpell` 可以约束不同法术，同一法术的相反要求会在构建时报告错误。游戏内通过 `C_SpellBook.IsSpellKnown` 检查，`notSpell` 仅在返回可读取的 `false` 时满足。法术状态未知或受限时，该任务暂不作为可接候选。练级推荐和地图标记共享此判定，并通过现有 `SPELLS_CHANGED` 事件刷新。已接任务继续按任务日志状态处理。

**直接使用可读的 Lua 5.1 表。** 文件用 UTF-8，按任务 ID 升序，每行一条，字段按上表顺序。关系 ID 排序、去重；`{skillID, rank}` 这类有位置含义的元组保持顺序。省略空表和无意义的默认值。交付包沿用仓库的 ZIP 压缩，Lua 文件不另做字符串压缩、编码、加密或混淆。这样每次更新都能直接从 Git diff 看到哪条任务发生了什么变化。

### 世界地图的 NPC 和物件接取点

按**正在浏览的区域图**读取 `ns.QuestPickups[uiMapID]`。无数据时得到 `nil`。每行是 `{x, y, questID, ...}`，前两项为从地图左上角起的百分比，第三项起是所有关联任务的 ID，按升序去重。地图控件使用 0–1 坐标时分别除以 100。同图完全相同的坐标共用一行。多个刷新点可关联同一任务，统计任务数时按 ID 去重。

开发记录按任务保留 `pickupPoints=[[uiMapID,x,y], ...]`。有额外阵营要求的点在末尾追加一个正整数种族掩码，写成 `[uiMapID,x,y,raceMask]`。生成 Lua 时，坐标行可带 `races={[questID]=raceMask}`，例如 `{50.83, 5.62, 687, 735, 737, races={[687]=A, [737]=A}}`。按任务 ID 查询该点的附加限制，同点其他任务照常使用各自资格。数组项仍从第三项起逐个读取任务 ID。

一次性任务从 QuestieDB 修正后的 `startedBy` 获取接取来源。

- 逐个读取 `startedBy[1]` 中所有 NPC 的 `Npc.spawns`，标记为 `Q.npcSpawn`。同一任务的多个接取点可以跨图。某个 NPC 缺少位置时，其他 NPC 的有效点仍然保留。
- 当任务的 `requiredRaces` 为 0 或省略、仅由多个 NPC 发放，且每个 NPC 的 `friendlyToFaction` 都明确为同一阵营（全为 `A` 或全为 `H`）时，将该阵营掩码写入任务的 `race`，来源为 `Q.npcFaction`。例如 `#1883` 的两名发放者均仅对部落友好，练级推荐与地图标记都只对部落显示。
- 多个 NPC 或 NPC 与物件混合发放时，读取 `Npc.friendlyToFaction`。明确为 `A` 或 `H` 时与任务的种族限制取交集，空交集跳过该 NPC。双阵营或缺少信息时沿用任务资格。同一任务同一坐标的不同来源取并集，只有比任务本身更窄时才存点位掩码。
- 多 NPC 任务中，若某个 NPC 在多图刷新，且所有刷新区域均可定位，ATT 各有效分支又明确给出该 NPC 和唯一一张对应的坐标图，则从该 NPC 的 QuestieDB 点中选取该图的位置，来源追加 `+A`。例如 `#94375` 的 NPC `5891` 取丹莫罗的点。其他发放 NPC 独立处理。
- `startedBy[2]` 是可直接点击接任务的世界物件（GameObject）。逐个读取 `Object.spawns`，按地图和坐标去重，标记为 `Q.objectSpawn`。NPC 和物件都有有效位置时，合并两类来源并标记为 `Q.npcSpawn+Q.objectSpawn`。`startedBy[3]` 是背包物品，沿用物品触发规则。
- 当同一物件发放多个任务且位置跨图，仅当该任务的唯一来源是此物件、各刷新区域均有有效点，且 ATT 各有效分支的唯一物件和单图坐标一致时，使用该图筛选 QuestieDB 已有的点，标记为 `Q.objectSpawn+A`。例如物件 `61934` 对应的 `#1527` 在杜隆塔尔接，`#94468` 在洛克莫丹接。缺乏这种对应关系时，保留各图有效点。

保留 0–100 范围内的数值对及其原精度。每个点的 AreaID 经 Forever 正向映射和覆盖表转为 ATT 客户端表中的区域图，且该图反查的标准 AreaID 必须与输入一致。跳过副本区域、无效坐标和靠父图归类而无法确认坐标系的点。没有可靠点位的任务仍可参与练级推荐。

例如 `#119` 的点位在艾尔文森林（1429）的 `41.71, 65.54`，任务主表中的 `map=1433` 仍用于赤脊山练级榜。可接时它在赤脊山详情中标明异地接取，接取后才计入赤脊山的适级待做。多地点任务只要在所属区域有一个符合角色种族限制的接取点，就可以计为本地可接。地图标记按角色实际等级、资格、前置、完成记录和当前任务日志筛选，有至少一个可接任务时才显示。练级榜的适级范围、等级预览和后续预测不改变地图标记。

## 从哪里取数

**维护者决定（2026-12-11）。** LitePlus 的定位是比较练级地图，并提供预计可接任务的位置。QuestieDB 的 Forever 数据决定任务的主要字段和接取条件，ATT 的 Camelot 数据辅助补缺并提供差异参考。地图归属和交付经验允许估算，列表数量仍需结合角色等级、日志与完成记录才能得出。玩家只安装 LitePlus 即可。

| 上游 | 固定输入 | 读取方式 |
| --- | --- | --- |
| **QuestieDB** | 完整提交 SHA、该提交源码 ZIP 的 SHA-256 | 更新器调用上游 `tools/export/inline.lua` 的 `loadForever(true)`，在内存中取得含手工修正的任务表和修正注册表。地图与经验来自 `support/Forever/Zones/` 和 `support/Forever/QuestXP/`。采集层或手工修正明确写入的字段，即使数值与基础表相同，也保留其来源。[仓库](https://github.com/Questie/QuestieDB) · [上游导出说明](https://github.com/Questie/QuestieDB/blob/master/tools/export/README.md) |
| **All The Things（ATT）** | 完整提交 SHA、`interface` 及该提交内对应构建的 `UiMap.<build>.csv` 路径 | 读取 `db/Camelot/Database.xml` 列出的分类文件，遍历公开任务节点、父地图及联盟／部落分支。用客户端 UiMap 表中 `Type = 3` 的 ID 识别区域图。隐藏触发、未实装分类和单纯引用的 ID 不作为独立升级任务。[仓库](https://github.com/ATTWoWAddon/AllTheThings) · [Camelot 数据](https://github.com/ATTWoWAddon/AllTheThings/tree/master/db/Camelot) |

两库分别选取含已确认 Forever 数据的最新适用提交。记录不可变 SHA，核对使用的文件、许可和构建。`QuestDBSource/snapshot.json` 是本次输入的依据。完整更新分别检查两库的任务主表、NPC 区域接取点、物件区域接取点和 NPC 单阵营标记（`A` 或 `H`）。任一类整体缺失时，更新器报错并保留旧库。若上游格式改变，先调整和验证适配器，再替换已有数据。

### ATT 导入格式

[提取脚本](../QuestDBSource/extract.lua)按 [ATT 的字段定义](https://github.com/ATTWoWAddon/AllTheThings/blob/a4f860f6ff98add13ed75fcc02acabf5a6008d80/lib/Table.lua#L15-L103)兼容两种导出格式。

- 单个 NPC、起始物品、前置任务的 `qg`、`qs`、`sourceQuest` 分别转为 `qgs`、`qss`、`sourceQuests` 列表。阵营分支覆盖同类公共字段，同一层同时有两种写法时优先取列表。
- 旧版 `coords` 按地图 ID 分组。新版可用一个压缩数字或点位列表，列表内可混用数字和 `{x, y, mapID}`。数字的最后十位保存坐标，向下取整 `point / 10^10` 即为地图 ID。仅当所有点都指向同一张图时才用于筛选发放者的刷新点，实际坐标仍取自 QuestieDB。

修改适配器后运行 `lua tests/check-quest-import.lua`，再用旧版和新版 Camelot 分类分别提取，核对原快照能否复现。仅执行 `--verify-included` 会复用已保存的证据，无法检验上游格式读取。

## 转换与取舍

QuestieDB 明确值优先，ATT 的分歧进入报告。按以下顺序决定取值。

1. 采用固定 QuestieDB Forever 快照及其静态修正中的明确值，包括按上游字段约定表示“无限制”或“无前置”的 0、空表及省略值。判断缺项时先核对字段语义。
2. 对真正缺失且含义明确的字段，使用一致、可表达的 ATT 证据补充，优先补区域地图和最低等级。ATT 内部存在不同分支取值时，保留分歧，仅采用可独立确认的补充字段。
3. QuestieDB 与 ATT 的资格、前置、互斥、声望或专业条件不一致时，按 QuestieDB 处理任务，同时记录双方证据。ATT 新增的关系或当前格式无法表达的 ATT 条件，作为差异参考保留。
4. QuestieDB 已知条件超出当前格式能力时，记录为格式支持缺口。格式扩展需要同时覆盖转换器和游戏内判定，按维护者确认的范围另行实现。
5. 隐藏、测试、节日或已移除任务按现有收录范围筛选。人工暂缓项逐条复核来源，因 ATT 条件分歧设置的暂缓项按主库优先规则重新评估，保留有独立依据的例外。

更新报告中的 `pendingByFirstReason` 表示“未收录任务及首次拦截原因”。汇报时分别说明范围排除、数据缺项、格式支持缺口及人工例外。来源分歧可以存在于已收录任务，只有实际阻止收录的原因才计入未收录数。修正规则后重新运行完整转换，实际恢复数以全部检查通过后的结果为准。

`primaryFieldDifferences` 保留两库的字段差异，`attVariantDifferences` 按字段记录 ATT 内部的分支差异。某字段有分歧时，其他一致的地图、最低等级等字段仍可用于补缺。`evidence.json.gz` 保留完整适配器投影，包含未收录任务、主库原始条件和 ATT 分支证据；离线回放同时验证任务表和更新报告。

固定 QuestieDB 的字段元数据将空条件表及 `{0,0}` 专业／声望对归一化为无条件，合法的零声望阈值如 `{589,0}` 仍保留。已存在任务的可选资格字段省略时表示无该限制。核对 Questie 消费端后，`requiredSourceItems` 按任务目标信息处理，`inGroupWith` 按分组信息处理，两者均不另加接取门槛。负数 `requiredSpell` 转为 `req.notSpell=abs(requiredSpell)`，开发证据保留原始符号，逐字段来源记录 `notSpell=Q.base` 或 `notSpell=Q.fix`。`requiredSpecialization` 包含“尚未选专精”的专业编码等专精规则，仍属于当前运行时格式缺口。[字段元数据](https://github.com/Questie/QuestieDB/blob/fd2269f554a8a27947ac252c1de539eca3b07946/src/meta/questMeta.lua) · [本次核对的消费端](https://github.com/Questie/Questie/blob/7c7c3afea4e8b6f174b2b49254927664aef52c03/Database/QuestieDB.lua)

`preQuestGroup` 中的负数要求完成其绝对值指定的任务，跳过互斥替代检查。当前快照的 `#4964` 和 `#4975` 可直接用现有 `preAll` 的正整数 ID 表达这一要求，开发证据保留原始符号。

| 开发字段名 | 上游数据转换规则 |
| --- | --- |
| `mapID` | 将 QuestieDB 正数 `zoneOrSort` 由其 Forever 区域映射表及覆盖表换成区域级 `UiMapID`。负数表示职业等分类。缺少有效主库区域时，取 ATT `Zones` 树最近的区域级父图，例如把北郡任务归到艾尔文森林。NPC 刷新点、副本入口或多个互相矛盾的阵营地点不能直接当作唯一练级区域。 |
| `startMap`、`endMap` | 分别取 QuestieDB 静态修正后的 `startedBy` 和 `finishedBy`。该端只关联一个 NPC，且每个已知刷新区域都含有效坐标并映射至同一区域图时写入。一次性任务由多个 NPC 或多个物件发放时，所有适用来源均可定位且有效点在同一张图上，也写入 `startMap`。混合来源、位置缺失或跨图未能确定唯一接取图时省略 `startMap`。缺少端点不影响收录。 |
| `pickupPoints` | 按[世界地图的 NPC 和物件接取点](#世界地图的-npc-和物件接取点)逐点选取。离线证据分开保存 NPC 和物件的刷新数据，保留 NPC 友好阵营、物件的任务关联、ATT 逐任务坐标图及区域正反向映射。 |
| `lv`、`minLv`、`maxLv` | `lv` 优先取 Forever 经验采集表中的任务等级，其次取 `questLevel`。`minLv` 取 `requiredLevel`，可用 ATT `lvl` 的接取门槛补足。上限用 `requiredMaxLevel` 和 ATT 明确的等级范围核对。固定任务等级缺失时留待核实。 |
| `race`、`class` | 按 QuestieDB 的 Forever 掩码解读 `requiredRaces`、`requiredClasses`，保留 Skyborne 高位掩码及上游无限制语义。ATT 的阵营、种族与职业列表按分支和继承条件读取，差异写入报告，已有主库条件按主库值处理。[枚举定义](https://github.com/Questie/QuestieDB/blob/master/src/corrections/enum/expansions.lua) |
| `preAll`、`preAny`、`excl` | QuestieDB 的 `preQuestGroup`、`preQuestSingle`、`exclusiveTo` 分别提供全部前置、任选前置和互斥任务。`nextQuestInChain` 和 `breadcrumbForQuestId` 按上游语义，仅在目标已接或已完成时排除当前任务。ATT 的 `sourceQuests`、`altQuests` 及引导标记用于记录关系分歧。若两库同时说明几个同级步骤解锁同一下游任务，各步骤继续按自身前置计数。[Questie 可接性判断](https://github.com/Questie/Questie/blob/master/Database/QuestieDB.lua) |
| `req` | `parentQuest / availableStartingWith / availableUntilCompleted / disabledByQuest` 对应 `active / started / untilDone / blockActive`。专业和声望条件取 `requiredSkill / requiredMinRep / requiredMaxRep`，ATT 作为差异证据保留。正数 `requiredSpell` 写入 `spell`，负数取绝对值写入 `notSpell`，0 或省略值表示无该条件。仅由物品起始、主库中无法表达的条件记录为未收录原因。`requiredSourceItems` 属于目标信息，保留在开发证据中。 |
| `flags`、可用性 | 根据 QuestieDB 明确的重复、日常、团队标记和副本区域表，并结合 ATT 的副本分类、周期标记。ATT 已到移除版本的记录、活动限定、隐藏或测试条目不进入常规练级池。只有旧基础记录、缺少 ATT 公开节点及 Forever 采集或修正的任务留作候选。即使通过静态规则，特定角色的可接性仍要由游戏状态判定。 |
| `xp` | 优先使用 `xpDB-traces.lua` 的正数基础交付经验（`Q.trace`）。缺少采集值时，若 `xpDB-classic.lua` 的任务等级与采用的 `lv` 相同，可采用正数经验并记录为 `Q.baseXP` 估算。两者都不适用时省略 `xp`，以后评分按中性处理。确认的零奖励可通过手工修正写入。 |

## 发行许可与打包清单

任务库及包含它的 LitePlus 完整发行版按 **GPLv3** 提供。维护者对自写代码另行授予 **MIT** 许可。每次更新都核对固定提交中的许可与文件级声明，将各自的原文、原署名和免责条款保存在根目录 `NOTICES.txt` 的对应小节。QuestieDB 的初始数据及后续修改受 Questie 的许可说明约束，团队接受 GPLv3 复用，同时明确部分历史贡献的授权未统一。保留这两份原说明，对明确存在权属疑点的材料另行核实。ATT 客户端地图数据另注明来源。[QuestieDB 许可](https://github.com/Questie/QuestieDB/blob/master/LICENSE.md) · [Questie 原许可](https://github.com/Questie/Questie/blob/master/LICENSE.md) · [ATT 许可](https://github.com/ATTWoWAddon/AllTheThings/blob/master/LICENSE)

| 两份 ZIP 内的路径 | 内容 |
| --- | --- |
| [LICENSE](../LICENSE) | 文件开头保留 LitePlus 原创代码署名 `Copyright (c) 2026 UnSkyToo` 和授权范围，分隔线后原样保留 GPLv3 全文，包括 FSF 的署名和附录示例。 |
| [NOTICES.txt](../NOTICES.txt) | LitePlus 自写代码的 MIT 全文及署名；QuestieDB、Questie、ATT 的许可原文及贡献者声明；数据用途、修改日期和完整对应源码的固定下载链接。 |
| [Data/Quests.lua](../Data/Quests.lua) | 游戏加载的任务表。 |

玩家安装包按 [AGENTS.md 的打包命令](../AGENTS.md) 排除 `QuestDBSource/`。这个目录保留在 GitHub 仓库和按提交下载的源码 ZIP 中，因此应当只在安装包命令中排除它，不能给它设置全局 `export-ignore`。从发布提交执行 `git archive` 时，`.gitattributes` 的 `export-subst` 会将 `NOTICES.txt` 下载链接中的 `$Format:%H$` 替换为完整提交 SHA。发布时在 GitHub Release 和 CurseForge 的安装包下载处标出同一个免费源码链接，并在提供安装包期间保持可用。[Git 归档属性](https://git-scm.com/docs/gitattributes#_creating_an_archive) · [GPLv3 第 6(d) 节](https://opensource.org/license/gpl-3.0)

## 收到“更新任务数据库”时

1. 检查工作区并阅读[快照清单](../QuestDBSource/snapshot.json)及[上次更新报告](quest-db-state.json)。分别核对 QuestieDB、ATT 的最新 Forever 变动；将实际选用的提交、主库归档摘要、地图构建和修改日期写入清单。沿用已有手工修正并检查是否已被上游解决。
2. 在仓库外准备 ATT 检出目录和 QuestieDB 源码归档。核对许可与署名后，在 LitePlus 根目录执行下面的完整更新和离线复核。参数替换为实际路径。两条命令均不安装依赖。

```powershell
python -B QuestDBSource/update.py --questie-zip 'C:\snapshots\questie.zip' --att 'C:\snapshots\AllTheThings'
python -B QuestDBSource/update.py --verify-included
```

3. 对照前后报告检查每库 ID 数、收录与未收录数、经验采集值／估算值／缺失数及关键分歧。检查资格分歧已记录且主库明确值被采用，特别复验 `#97178`、`#97183` 这类 ATT 新增前置的任务。`pickupPins` 给出有坐标的任务数、地图数、同图去重后的位置数及未入点位表的原因。相同快照和规则应生成相同字节。用 Lua 5.1 加载运行时文件并核对字段、前置关系和命名空间。从源码归档的可编辑记录重建时运行 `python -B QuestDBSource/build.py`。
4. 抽查西部荒野 `#9`（所属、接取、交付地图均为 1436，最低 8 级、任务 15 级，此版采集经验 1,050）、`#14`（`preAny={13}`）和北郡 `#6`（`map=1429`）。核对 `#118` 和 `#119` 的接、交地图相反，且接取点分别出现在 1433 和 1429 的索引。报告两端各自覆盖数、同时已知数和其中的跨图数；其余资格、经验字段应只随上游数据或人工修正变化。角色可接与待交状态留给 Forever 客户端验收。
   对带法术条件的任务，核对上游符号与 `req.spell`／`req.notSpell` 的转换。用 `#96031` 验证其他门槛满足时，尚未学会法术 `1229432` 可接，已学会或状态不可读时不列为可接；检查 `SPELLS_CHANGED` 后推荐和标记更新。
   抽查黑海岸（1439）的物件任务 `#4730`，本版物件 `175227` 位于 `32.69, 80.79`。符合等级的联盟角色完成 `#4681` 后可见，接取后标记消失。核对同一地点的任务合并、跨图点位以及 `fieldSourceCounts.pickupPoints` 中的各来源覆盖数。
   抽查多 NPC 任务。当前快照中 `#109` 在艾尔文森林有 4 个点、西部荒野有 2 个点，接取后各图均应移除该任务。`#415` 两个点均在丹莫罗，写入 `startMap=1426`。`#737` 在铁炉堡和幽暗城的点分别限联盟和部落。`#249` 同时保留 NPC 和物件接取点。
5. 实际发布时验证两份安装 ZIP 内容完整、SHA-256 相同，并从包内 `NOTICES.txt` 的链接下载同版源码 ZIP。确认源码含 `QuestDBSource/`，重建的 `Data/Quests.lua` 与安装包逐字节一致。普通数据更新无需改 UI、升级插件版本或发布。
