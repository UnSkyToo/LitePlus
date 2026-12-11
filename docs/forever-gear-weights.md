# Forever 装备评分权重维护指南

LitePlus 使用 [sam-dumont/wow-mcp 的 Forever 权重](https://github.com/sam-dumont/wow-mcp/blob/main/data/level-weights.json)。玩家安装包自带 Lua 表。同步、转换和联网下载只发生在开发阶段。

## 新会话更新入口

在 LitePlus 项目中新开聊天，可以直接说「帮我更新装备权重，按 AGENTS.md 和 docs/forever-gear-weights.md 执行，完成来源核对、离线重建和评分回归检查，并汇报权重变化。」

该请求使用下文的更新流程。先看上游权重文件的实际变化，再固定需要采用的提交；代码和映射验证参照本文记录的 Forever++ 来源。任务数据库有自己的维护流程。

## 当前快照与离线重建

[快照清单](../GearWeightSource/snapshot.json)记录完整提交 SHA 和原始 JSON 的 SHA-256。首次引入的提交为 [ee81dfb](https://github.com/sam-dumont/wow-mcp/tree/ee81dfb0af9d86c3e19be5eefc4f279691b1ab38)，其模型引用的客户端数据构建为 1.60.1.71139。[原始输入](../GearWeightSource/level-weights.json)和[转换脚本](../GearWeightSource/build.py)随对应源码保留。在仓库根目录使用 Python 3，无需第三方依赖。

```powershell
python -B GearWeightSource/build.py
python -B GearWeightSource/build.py --check
```

第一条从快照生成 [Data/GearWeights.lua](../Data/GearWeights.lua)。第二条只读检查原始文件摘要、覆盖范围和生成物的字节一致性。游戏会为当前职业读取三个天赋树的对应行。1–10、11–20、21–30、31–40、41–50、51–59 级取 `specs[class/spec].brackets[].weights`；60 级取 `cap.pve`。

修改物品属性读取或提示布局后，若环境已提供 Lua 5.1，可在仓库根目录运行 `lua GearWeightSource/check-tooltips.lua`。回放通过实际提示回调检查 API 字段映射、单位、法伤与治疗累加、不同语言提示内容的独立性和缺失数据，同时检查原生及补充物品等级两种布局。

## 更新到新提交

1. 检查 `git status --short`，保留已有工作。查看[权重文件历史](https://github.com/sam-dumont/wow-mcp/commits/main/data/level-weights.json)及[上游方法说明](https://sam-dumont.github.io/wow-mcp/game-data/level-weights/)，选定确实包含所需 Forever 数据的提交。核对该提交的 `LICENSE`、`THIRD_PARTY.md`、来源构建、属性单位和武器处理逻辑（`wowstats/gear.py`）。若只更新了上游项目的其他功能，可继续使用现有快照。
2. 将下面的变量替换为选定提交的 **40 位完整 SHA**。需要确认主分支的当前提交时，运行 `git ls-remote https://github.com/sam-dumont/wow-mcp.git refs/heads/main`。下载及结构验证通过后，脚本才替换快照、清单和生成物。

   ```powershell
   $weightsCommit = 'ee81dfb0af9d86c3e19be5eefc4f279691b1ab38'
   python -B GearWeightSource/build.py --sync $weightsCommit
   if ($LASTEXITCODE -ne 0) { throw 'Gear weight synchronization failed' }
   python -B GearWeightSource/build.py --check
   ```

3. 对比 `GearWeightSource/snapshot.json`、原始数据和生成物。预期为 9 职业、27 专精、162 行练级权重和 27 行满级 PvE 权重。脚本遇到新专精、等级区间或属性键会报错。先查明上游定义，再同步调整转换脚本、[物品Tips增强模块](../Modules/ItemTips.lua)、本地化与本文。新键需要确认单位以及客户端能否读到对应数据。
4. 对照两三个实物链接复核换装方向。更新 `NOTICES.txt` 中的修改日期、固定来源与适用声明，按需更新 changelog。玩家包包含两个运行时文件 `Data/GearWeights.lua` 和 `Modules/ItemTips.lua`；对应源码 ZIP 还包含完整 `GearWeightSource/`，应能离线执行上面的检查。[发行命令](../AGENTS.md)

## 评分口径

- 每个专精单独累加「属性数量 × 该专精权重」。百分比为 `(候选分 − 现有分) / 现有分 × 100`，比较对象是游戏原生比较提示选中的第一件装备。双手武器换主副手，以及游戏指定背包武器配对时，按原生组合计算两侧总分。戒指和饰品沿用游戏首选的比较栏位。
- 读取实际物品链接的静态数值。命中、爆击、急速等保留 API 的等级点数，直接配合 wow-mcp 的每点权重。法术强度同时增加伤害和治疗，并与各自独立字段累加；两者总值相等时按合并属性计一次。护甲及回蓝的多个支持字段累加。格挡值和武器 DPS 直接取 API 字段。武器区分主手、副手、远程和魔杖。上游练级猎人的 `dps` 表示远程 DPS。缺省副手系数是主手的一半，上游明确给出的零值保留其含义。
- 这是一项静态属性估算。套装组合、使用或触发特效、玩家当前属性上限和不同战斗情景不参与打分。相同分数显示灰色 0%，没有对照或基准为零时显示文字。数据尚未载入或含受限值时不计算百分比。
- `NOTICES.txt` 列出本表的 GPLv3 来源和相关第三方声明。核对归档时，不要对 `GearWeightSource/` 设置全局 `export-ignore`。

## 属性读取依据

2026-12-11 参照 Forever++ 固定提交 `025753faff864311ff778539a12a42bf5ddf5f1c` 的 `ItemStats.KEYS`、`Normalize` 和 `Get` 简化读取。上游注释记录了构建 70425 的 Gear Probe 观察，`GetItemStats` 已包含装备效果和武器 DPS；其回归样本也覆盖法术强度与独立法伤相加。单系伤害的键名另有构建 71139 的客户端字段和 Forever API 枚举作为依据。[属性读取源码](https://github.com/xIGBClutchIx/ForeverPlusPlus/blob/025753faff864311ff778539a12a42bf5ddf5f1c/ForeverPlusPlus/Lib/ItemStats.lua) · [上游测试](https://github.com/xIGBClutchIx/ForeverPlusPlus/blob/025753faff864311ff778539a12a42bf5ddf5f1c/tests/spec/items.lua)

LitePlus 当前使用结构化属性表，已移除 `GEAR_STAT_LINES`、单系伤害和武器 DPS 的文字补读。Forever++ 中 `LineStat`、`ShortEffect` 的文本规则服务于提示着色与改写，其评分入口直接调用 `Normalize(GetItemStats(...))`。以后新增文本补读，应记录缺少哪个 API 字段的具体依据、适用构建和回归样本。

只映射现有 wow-mcp 权重支持的属性。通用攻强和远程攻强仍遵循该权重表的字段语义。武器技能、特定生物类型加成和缺少明确字段映射的固定武器伤害等不参与评分。数据表不可读或武器缺少 DPS 时跳过评分，避免将缺失值计为零。这里的回放验证结构化读取逻辑；上游记录的实机观察对应上述构建。

## Forever 客户端验收

开启 `/console scriptErrors 1` 并 `/reload`。悬停背包装备、任务奖励和聊天物品链接，确认原生物品等级保留原位置、原文、颜色和预览说明。原生没有等级行时，在物品名称下方补上等级；缺少名称行类型的提示在 LitePlus 价格区之前补充。专精评分位于商人和拍卖价格之后，三个专精连续各占一行，名称靠左、百分比靠右，各非空功能区之间留一个空行。用劣质平衡石这类消耗品检查补充等级位于价格上方，并且只显示等级及可用的价格、库存信息。检查正负变化、同分、空栏位、零分、两个戒指、双手与主副手、魔杖和不同后缀的同 ID 物品。跨越 10/11、50/51、59/60 级时复核选表。分别开关价格、「物品Tips增强」和库存追踪，并检查加载中、重建及战斗内外的受限提示。
