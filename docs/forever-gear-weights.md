# Forever 装备评分权重维护指南

LitePlus 使用 [sam-dumont/wow-mcp 的 Forever 权重](https://github.com/sam-dumont/wow-mcp/blob/main/data/level-weights.json)和[套装数据](https://github.com/sam-dumont/wow-mcp/blob/main/data/item-sets.json)。玩家安装包自带 Lua 表。同步、转换和联网下载只发生在开发阶段。

## 新会话更新入口

在 LitePlus 项目中新开聊天，可以直接说「帮我更新装备权重，按 AGENTS.md 和 docs/forever-gear-weights.md 执行，完成来源核对、离线重建和评分回归检查，并汇报权重变化。」

该请求使用下文的更新流程。先看上游权重、套装和 Forever 物品收录范围的实际变化，再固定需要采用的提交。任务数据库有自己的维护流程。

## 当前快照与离线重建

[快照清单](../GearWeightSource/snapshot.json)记录 [wow-mcp 固定提交 fecd3ab](https://github.com/sam-dumont/wow-mcp/tree/fecd3abf17d999e4ace9eac73c4f572d554bd228)和三份原始 JSON 的 SHA-256。[权重模型](../GearWeightSource/level-weights.json)、[套装表](../GearWeightSource/item-sets.json)与[单件属性表](../GearWeightSource/game-items.json.gz)均使用 Forever 构建 1.60.1.71427。套装和单件属性包含该构建的热修正。单件属性表用 gzip 无损压缩，校验解压后的原始字节。[转换脚本](../GearWeightSource/build.py)使用 Python 3 标准库，在仓库根目录运行。

```powershell
python -B GearWeightSource/build.py
python -B GearWeightSource/build.py --check
```

第一条从快照生成 [Data/GearWeights.lua](../Data/GearWeights.lua) 和 [Data/GearSets.lua](../Data/GearSets.lua)。第二条只读检查原始文件摘要、覆盖范围和两份生成物的字节一致性。游戏会为当前职业读取三个天赋树的对应行。1–10、11–20、21–30、31–40、41–50、51–59 级取 `specs[class/spec].brackets[].weights`，60 级取 `cap.pve`。

[GearScore.lua](../Modules/GearScore.lua) 读取属性、选择权重、计算装备和套装变化，并缓存已穿戴的套装部件。[ItemTips.lua](../Modules/ItemTips.lua) 负责加载缺失的物品、刷新缓存和绘制提示。评分模块返回未缓存的对照物品链接时，提示模块只在原物品仍显示时刷新。

修改评分或提示布局后，在仓库根目录运行 `lua GearWeightSource/check-tooltips.lua`（Lua 5.1）。回放先独立检查评分，再通过实际提示回调检查 API 字段映射、单位、法伤与治疗累加、对照物品延迟加载、不同语言及原生和补充物品等级布局。其余回放见[回归测试说明](../tests/README.md)。

## 更新到新提交

1. 检查 `git status --short`，保留已有工作。查看[权重文件历史](https://github.com/sam-dumont/wow-mcp/commits/main/data/level-weights.json)、[套装文件历史](https://github.com/sam-dumont/wow-mcp/commits/main/data/item-sets.json)、[单件属性历史](https://github.com/sam-dumont/wow-mcp/commits/main/data/game-items.json)及[评分说明](https://sam-dumont.github.io/wow-mcp/game-data/gear-reference/)。核对选定提交的 `LICENSE`、`THIRD_PARTY.md`、来源构建、属性单位、武器处理及套装计算（`wowstats/gear.py` 和 `wowstats/gearsets.py`）。若只更新了上游项目的其他功能，可继续使用现有快照。
2. 将下面的变量替换为选定提交的 **40 位完整 SHA**。需要确认主分支的当前提交时，运行 `git ls-remote https://github.com/sam-dumont/wow-mcp.git refs/heads/main`。下载及结构验证通过后，脚本才替换快照、清单和生成物。

   ```powershell
   $weightsCommit = 'fecd3abf17d999e4ace9eac73c4f572d554bd228'
   python -B GearWeightSource/build.py --sync $weightsCommit
   if ($LASTEXITCODE -ne 0) { throw 'Gear weight synchronization failed' }
   python -B GearWeightSource/build.py --check
   ```

3. 对比 `GearWeightSource/snapshot.json`、原始数据和生成物。预期为 9 职业、27 专精、162 行练级权重和 27 行满级 PvE 权重。脚本遇到新专精、等级区间或属性键会报错。先查明上游定义，再同步调整转换脚本、[装备评分模块](../Modules/GearScore.lua)、本地化与本文。新键需要确认单位以及客户端能否读到对应数据。
4. 对照过滤后的套装部件、激活件数和奖励属性。当前有 173 套、1,212 个物品 ID 和 312 档可评分奖励。用两三个实物链接复核换装方向。更新 `NOTICES.txt` 中的修改日期、固定来源与适用声明，按需更新 changelog。玩家包须包含 `Data/GearWeights.lua`、`Data/GearSets.lua`、`Modules/GearScore.lua` 和 `Modules/ItemTips.lua`，并按此顺序加载。对应源码 ZIP 还包含完整 `GearWeightSource/`，应能离线执行上面的检查。[发行命令](../AGENTS.md)

## 评分口径

- 每个专精单独累加「属性数量 × 该专精权重」。百分比为 `(候选分 − 现有分) / 现有分 × 100`，比较对象是游戏原生比较提示选中的第一件装备。双手武器换主副手，以及游戏指定背包武器配对时，按原生组合计算两侧总分。戒指和饰品沿用游戏首选的比较栏位。
- 读取实际物品链接的静态数值。命中、爆击、急速等保留 API 的等级点数，直接配合 wow-mcp 的每点权重。法术强度同时增加伤害和治疗，并与各自独立字段累加；两者总值相等时按合并属性计一次。护甲及回蓝的多个支持字段累加。格挡值和武器 DPS 直接取 API 字段。武器区分主手、副手、远程和魔杖。上游练级猎人的 `dps` 表示远程 DPS。缺省副手系数是主手的一半，上游明确给出的零值保留其含义。
- [上游练级模型](https://github.com/sam-dumont/wow-mcp/blob/fecd3abf17d999e4ace9eac73c4f572d554bd228/docs/level-weights.md#L45-L59)按同级目标和推荐天赋路线逐级估算装备命中的收益，再取各等级段的平均值。当前表中，冰霜法师和痛苦术士在 21–59 级、增强萨满在 41–59 级、暗影牧师在 51–59 级的命中权重为零。物品提示和「装备选购」都使用固定权重，不随角色实际天赋或已穿装备的命中总值调整。
- [智力和耐力的练级权重](https://github.com/sam-dumont/wow-mcp/blob/fecd3abf17d999e4ace9eac73c4f572d554bd228/docs/level-weights.md#L65-L69)考虑击杀同级野外怪物时的法力与生命消耗、战后恢复时间和额外引怪的风险。构建 71427 的客户端表已包含饮水回蓝和野外怪物伤害的热修正，上游不再重复套用这两个倍率。五个治疗专精沿用副本治疗模型。LitePlus 直接使用各等级段的结果，不在游戏中模拟战斗。
- 这是一项静态属性估算。使用或触发特效、抗性、技能强化、玩家当前属性上限和不同战斗情景不参与打分。数据尚未载入或含受限值时不计算百分比。
- 三个专精的最终评分变化均为 0% 时，隐藏整个评分区及其前置空行。部分专精同分时保留三行，同分显示灰色 0%。没有对照或基准为零时仍显示文字。同一物品 ID 的不同后缀按实际属性比较。
- `NOTICES.txt` 列出本表的 GPLv3 来源和相关第三方声明。核对归档时，不要对 `GearWeightSource/` 设置全局 `export-ignore`。

## 套装部件筛选与评分

离线转换时，从 `item-sets.json` 的 `sets[].pieces` 读取部件 ID，用 `game-items.json.gz` 过滤缺少物品记录或仅有 Classic Era 补录（`from: "era"`）的部件。过滤后件数不足的档位也会排除。合并同档的 `bonuses[].stats`，忽略单件均摊值 `share`、仅限特定专精的奖励、未量化效果和没有权重的 `hp5`。`Data/GearSets.lua` 保存套装 ID、部件 ID 列表、各档静态奖励和已知专业要求。

上游快照未记录套装的专业门槛。`build.py` 的 `SET_SKILLS` 按 Forever 套装提示补充 `{skillID, rank}`。更新快照时，复核套装奖励的要求，区分制作配方和穿戴奖励。

| 套装 | 专业要求 |
| --- | --- |
| [血藤 421](https://zephras.com/forever/enUS/item-set/421/) | 裁缝 197，300 点 |
| [原始蝙蝠皮 441](https://www.wowhead.com/forever/item=19685/primal-batskin-jerkin)、[血虎 442](https://www.wowhead.com/forever/item=19688/blood-tiger-breastplate) | 制皮 165，300 点。441 当前没有可评分的奖励 |
| [黑暗之魂 444](https://www.wowhead.com/forever/item=19693/darksoul-breastplate) | 锻造 164，300 点 |

仅在跨过套装奖励档位时读取 [`C_SkillInfo.GetSkillLineInfoByID` 的 `rank`](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/SkillInfoDocumentation.lua)。未学习、未达标或数据不可读时，跳过该奖励，保留单件评分。专业等级变化后通过 `SKILL_LINES_CHANGED` 刷新已打开的物品提示。

[Pawn 的提示解析](https://github.com/VgerMods/Pawn/blob/main/TooltipParsing.lua)在套装段落前停止，[Forever 评分配置](https://github.com/VgerMods/Pawn/blob/main/ClassicHawsJon.lua)区分物理与法术暴击。LitePlus 沿用 wow-mcp 的数值和单位，按法术 ID 区分套装奖励的适用范围。更新时若遇到新的暴击法术，先核对 Forever 提示再补充 `CRIT_BY_SPELL`。

- [7597](https://www.wowhead.com/forever/spell=7597/increased-critical-1) 和 [7598](https://www.wowhead.com/forever/item-set=489/black-dragon-mail) 计物理暴击，[18382](https://www.wowhead.com/forever/spell=18382/increased-critical-spell) 和 [18384](https://www.wowhead.com/forever/spell=18384/increased-critical-spell) 计法术暴击。[帝王板甲](https://www.wowhead.com/forever/item-set=321/imperial-plate)和[角斗士](https://www.wowhead.com/forever/item=11726/savage-gladiator-chain)的通用暴击直接使用 `critRating`。同一档等量的物理与法术暴击合并为一次通用暴击，血虎两件套计 14 点。
- [艾斯卡达尔之魂三件套（法术 1314828）](https://www.wowhead.com/forever/spell=1314828/spirit-of-eskhandar)按基础 1% 通用暴击计入 `critRating = 14`。游戏内夜间效果翻倍，LitePlus 全天按基础值评分。两件套对人型生物的攻强和四件套的触发效果不计分。
- 按快照中的专精 `family` 生成 `setCrit`。施法与治疗专精取法术暴击，战士、盗贼、野性德鲁伊和猎人取物理暴击。增强萨满、防护和惩戒圣骑士的 `mana melee` 权重无法拆分，跳过仅限一种类型的套装暴击。通用暴击和单件属性照常评分。

登录、换装或重新启用后，第一次涉及套装的比较才读取身上装备。按物品 ID 去重，保留副本数以便换掉两枚相同戒指中的一枚。用原生比较的两侧物品一次算出换装前后件数。新激活的档位加到候选侧，失去的档位加到现有侧，两边都保持的档位不加分。鬼雾 2→3 件获得 18 法术强度，4→3 件保留该奖励，6→5 件仅失去每 5 秒 8 点回蓝。雷德双刀合计一次 50 攻强。

[71346 的 API 定义](https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua#L1004-L1018)没有说明 `C_Item.GetItemStats` 是否包含已激活的套装奖励。[GearMatic 6.23.0](https://www.curseforge.com/wow/addons/gearmatic/files/10272682) 的 `StatExtract.lua` 和 `Compare.lua`、[GearSetImprover Forever 2.1.0](https://www.curseforge.com/wow/addons/gearsetimprover/files/10265911) 的 `TooltipScanner.lua` 和 `SetBonus.lua` 分开处理物品属性和套装加成。这些代码路径不能替代本构建的实测。

LitePlus 按 `C_Item.GetItemStats` 返回的实际链接属性计算单件分数，另计套装奖励。回放覆盖现有装备、候选装备和背包配对物品的属性变化。穿戴数据不可读或缺少应被替换的套装部件时，跳过本次评分，保留其余提示。

## 属性读取依据

2026-12-11 参照 Forever++ 固定提交 `025753faff864311ff778539a12a42bf5ddf5f1c` 的 `ItemStats.KEYS`、`Normalize` 和 `Get` 简化读取。上游注释记录了构建 70425 的 Gear Probe 观察，`GetItemStats` 已包含装备效果和武器 DPS；其回归样本也覆盖法术强度与独立法伤相加。单系伤害的键名另有构建 71139 的客户端字段和 Forever API 枚举作为依据。[属性读取源码](https://github.com/xIGBClutchIx/ForeverPlusPlus/blob/025753faff864311ff778539a12a42bf5ddf5f1c/ForeverPlusPlus/Lib/ItemStats.lua) · [上游测试](https://github.com/xIGBClutchIx/ForeverPlusPlus/blob/025753faff864311ff778539a12a42bf5ddf5f1c/tests/spec/items.lua)

LitePlus 当前使用结构化属性表，已移除 `GEAR_STAT_LINES`、单系伤害和武器 DPS 的文字补读。Forever++ 中 `LineStat`、`ShortEffect` 的文本规则服务于提示着色与改写，其评分入口直接调用 `Normalize(GetItemStats(...))`。以后新增文本补读，应记录缺少哪个 API 字段的具体依据、适用构建和回归样本。

只映射现有 wow-mcp 权重支持的属性。通用攻强和远程攻强仍遵循该权重表的字段语义。武器技能、特定生物类型加成和缺少明确字段映射的固定武器伤害等不参与评分。数据表不可读或武器缺少 DPS 时跳过评分，避免将缺失值计为零。这里的回放验证结构化读取逻辑；上游记录的实机观察对应上述构建。

## Forever 客户端验收

用带命中等级的装备对照物品提示和「装备选购」的评分。冰霜法师和痛苦术士跨越 20/21 级、增强萨满跨越 40/41 级、暗影牧师跨越 50/51 级时，确认命中部分的分数降至零。升到 60 级后复核 PvE 权重。

用裁缝不足 300 和已达 300 的角色分别比较第三件血藤，核对原生套装提示和双向评分。制皮 300 的角色换上第二件血虎时，确认等效暴击只增加 1%。检查专业升到 300 后已打开的物品链接能更新。

用艾斯卡达尔之魂的第三件装备对照物品提示和「装备选购」。白天和夜间从两件换到三件都应增加 14 点暴击等级，反向换装失去同样的奖励。从四件换到三件时保留奖励。

要验证已激活套装的 API 行为，可固定鬼雾面具和腰带，战斗外穿脱第三件鬼雾，每次待属性刷新后运行 `/dump C_Item.GetItemStats(GetInventoryItemLink("player", 1))`。确认原生套装提示在两件与三件之间切换，比较同一面具前后的法术强度、法伤和治疗字段，记录构建及结果。若单件返回值也随套装激活而增加，需复核是否重复计分。另查鬼雾第三件的得失、两套互换、相同戒指及雷德双刀与双手武器的双向比较。

开启 `/console scriptErrors 1` 并 `/reload`。悬停背包装备、任务奖励和聊天物品链接，确认原生物品等级保留原位置、原文、颜色和预览说明。原生没有等级行时，在物品名称下方补上等级；缺少名称行类型的提示在 LitePlus 价格区之前补充。专精评分位于商人和拍卖价格之后，三个专精连续各占一行，名称靠左、百分比靠右，各非空功能区之间留一个空行。用劣质平衡石这类消耗品检查补充等级位于价格上方，并且只显示等级及可用的价格、库存信息。检查正负变化、同分、空栏位、零分、两个戒指、双手与主副手、魔杖和不同后缀的同 ID 物品。跨越 10/11、50/51、59/60 级时复核选表。分别开关价格、「物品Tips增强」和库存追踪，并检查加载中、重建及战斗内外的受限提示。
