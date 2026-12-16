# AGENTS.md

## 1. 项目定位

LitePlus 是一个面向个人需求的轻量级 World of Warcraft（魔兽世界）插件，集合各种实用工具、游戏体验优化（QoL）和杂项功能，计划通过 GitHub 和 CurseForge 免费分享。

- 没有固定的功能路线图。优先保证维护者日常使用的功能可靠。其他玩家的配置和用法，等有实际反馈且维护者愿意投入更多精力时再考虑。
- 目前仅支持 **World of Warcraft: Forever**。API、事件和 UI 行为以维护者使用的 Forever 客户端构建为准。
- 核心原则：轻量、简单、稳定、实用、易于维护。

## 2. AI 工作方式

- 开始前检查工作区已有修改，阅读 README，并按任务查看已有的 `.toc`、相关模块和开发配置。
- 遇到“帮我更新任务数据库”、首次生成任务库或修改其字段时，按[Forever 任务数据库维护指南](docs/forever-quest-database.md)执行。QuestieDB 的 Forever 明确值优先，ATT 的 Camelot 数据补充缺项，来源分歧写入报告。按文档固定两个上游的提交并离线重建。
- 遇到“帮我更新装备权重”、更新装备评分或同步属性权重时，按[Forever 装备权重维护指南](docs/forever-gear-weights.md)执行。固定 wow-mcp 提交，保留原始快照，离线核对 27 个专精的练级和 60 级 PvE 权重，并复核物品属性单位、署名与打包范围。
- 先理解需求、现有实现和 README 约定的行为，再采用最小改动。为特殊事件顺序或第三方插件增加分支、状态或重试前，先说明它解决了哪个受支持操作中的实际问题。
- 开发功能或排查问题时，先看成熟插件在同一客户端、同一操作下如何处理，沿事件、数据更新和界面刷新路径核对关键逻辑。必要时用相同输入回放双方实现，确认参考方案能解决实际问题。结合 LitePlus 的使用范围和许可条件，借鉴有效做法并独立实现，保留已有的可靠性保护，避免引入无关依赖。
- 审核时写清触发操作、预期结果和实际影响，可依据实机观察、Lua 回放或明确的代码路径。对维护者已接受的限制直接跳过，例如只支持圆形小地图、关银行后显示上次记录。范围外但值得跟进的建议标为可选。
- 对有明确依据的存档丢失、违反第 5 节安全限制或显示误导性数据的问题，即使少见也应处理。例如把当前背包数与上次银行数相加后标成准确合计。
- 遵循仓库已有约定；不要擅自重构无关代码、调整目录、重命名模块或改变现有功能行为。
- 不清楚的低风险细节可以采用合理默认值并说明；涉及兼容性、数据丢失或重大架构变更时，先确认维护者意图。
- 引用 API、文件路径或已实现的功能前，核对对应的文档或代码。
- 默认使用简体中文与维护者沟通；代码标识符使用英文，注释及文档遵循现有语言约定。

## 3. 项目结构与模块设计

以仓库实际结构为准。若项目尚未形成约定，可按需采用以下组织方式，不要求提前创建空目录：

```text
LitePlus/
├── AGENTS.md
├── README.md
├── LICENSE
├── NOTICES.txt
├── LitePlus.toc
├── Core.lua          # 初始化、共享状态与必要的公共逻辑
├── Modules/          # 独立功能，按职责拆分
├── Locales.lua       # 简体中文文案及英文翻译
└── Media/            # 按需添加图标、纹理等资源
```

- 简单功能直接实现；功能明显独立或变复杂时，再拆分为模块。
- 核心层只负责必要的共享逻辑，不堆积具体业务功能。
- 尽量减少模块间耦合。可选功能应在合理情况下支持独立启用或禁用，并管理自己的事件、计时器和 UI 状态。
- 新增、移动或删除 Lua/XML 文件时，同步检查 `.toc` 中的加载顺序、路径和依赖。
- 优先原生 Lua 和 Blizzard UI API。除非有明确收益且经维护者同意，不引入第三方库、复杂模块框架或构建工具链。

## 4. Lua 与 WoW API

- 使用目标 WoW 客户端实际支持的 Lua 语法和标准库（以 Lua 5.1 风格为基础，不假设桌面 Lua 的完整运行环境）。
- 优先 `local`；已有插件私有命名空间时复用它，新代码可采用 `local addonName, ns = ...`。避免污染 `_G`，必须全局注册的名称使用 `LitePlus` 前缀。
- 遵循现有格式和命名风格；没有约定时使用 4 空格缩进，变量与局部函数使用清晰的英文名称。
- 函数职责清晰，优先提前返回，避免过深嵌套、重复逻辑、无意义的抽象与注释。
- 不假设 API、事件参数、返回值、全局 Frame 或加载时机一定存在；根据实际 API 契约处理 nil、异步和状态变化。
- 不将所有代码包进 `pcall` 来掩盖错误；处理预期失败，保留有价值的错误信息。
- 填写 `.toc` 的 `## Interface` 时，可在 Forever 客户端用 `/dump (select(4, GetBuildInfo()))` 核对接口号。不要仅为消除过期提示而提高接口号。

## 5. 安全执行、战斗限制与兼容性

- 遵守 Blizzard 的插件开发政策和游戏 API 安全限制，不实现违规自动化、挂机、注入、内存读取或绕过受保护操作的逻辑。
- 修改受保护 Frame、属性或布局时，遵守战斗锁定及硬件事件要求。需要时使用 `InCombatLockdown()` 判断，并在 `PLAYER_REGEN_ENABLED` 等适当时机处理允许延后的操作。
- 避免覆盖 Blizzard 全局函数或引入 taint；优先考虑受支持的扩展点、`hooksecurefunc` 或 `HookScript`，但不把 hook 当成获得安全权限或解除战斗限制的方式。
- 涉及 Secret Values 时，按对应 Forever 构建的 API 文档，仅以明确允许的方式传递或显示受限值，禁止推断隐藏数据。
- 无法在当前客户端合法实现的功能，应安全降级、禁用或明确报告限制，而不是绕过保护机制。

## 6. 性能与生命周期

- 优先事件驱动；只有确实需要连续刷新时才使用 `OnUpdate`，并控制频率和运行范围。
- 避免高频事件中的重复扫描、大量临时表、重复创建 Frame 或无意义的 UI 刷新。
- 在合理范围内复用 Frame 和资源；不要为了微小的理论性能收益牺牲可读性。
- 按实际需要注册事件、创建计时器；功能关闭时停止无用的回调、计时器和更新逻辑，不能解除的 hook 必须检查启用状态。
- 注意 `ADDON_LOADED`、`PLAYER_LOGIN`、按需加载的 Blizzard 模块及 `/reload` 等生命周期，不重复初始化。

## 7. 配置、UI 与本地化

- 优先复用现有配置机制；若尚未建立数据库且确实需要持久化，再使用 `.toc` 声明的 SavedVariables，例如 `LitePlusDB`。
- 在数据库初始化后读取配置；区分 nil 与 false，保留用户已有设置及合法的 false/0 值。
- 新增配置提供合理默认值；改变原有游戏行为的功能优先提供显式开关，不擅自修改已有默认设置。
- 配置结构变更必须考虑向后兼容；不得未经授权清空或覆盖用户数据库、角色配置或 WTF 文件。
- UI 优先沿用 Blizzard 原生视觉与交互风格，使用目标客户端支持的设置接口。避免无关的界面改造。
- 游戏内界面文案集中在 `Locales.lua`，模块通过 `ns.L` 读取。新增文案先写简体中文，英文客户端按键覆盖已有翻译，缺少翻译时沿用简体中文。
- 调试输出应可控，避免刷屏；不记录或上传不必要的个人数据。

## 8. 测试与验证

- 优先运行仓库已有的 lint、测试、打包或 CI 检查，不虚构命令，不擅自安装依赖。
- 新增或修改 Lua 回放测试时，先查阅[公共模拟说明](tests/README.md#shared-wow-api-mocks)，优先复用 `tests/support/` 中的 WoW API 模拟。先加载 `common.lua`，再按需加载 `frames.lua`（控件与事件）和 `timers.lua`（时钟与计时器）。
- 场景数据、特殊行为和断言留在对应的回放脚本中。多个回放需要相同的模拟逻辑时，扩展公共实现，避免重复编写。源码 ZIP 不含 `tests/`，因此 `GearWeightSource/check-tooltips.lua` 需保持独立可运行。
- 若环境已提供兼容的 Lua 5.1 编译器，可使用 `luac -p path/to/file.lua` 检查修改文件的语法；语法通过不代表 WoW API 或游戏行为已验证。
- 以日常操作和已知回归为主要验收场景，按改动范围检查资源路径、事件及 API 调用、初始化顺序和配置兼容性。
- 游戏内验证时，按功能选择以下场景：开启 `/console scriptErrors 1`、执行 `/reload`、首次加载、重复登录、功能启停、战斗内外切换、相关场景及旧配置升级。
- 涉及安全执行或 UI 修改时，检查受保护操作被阻止、taint 及相关受限值错误。

## 9. Git、文档与发布

- 保留用户已有修改，不覆盖或撤销无关变更，不擅自执行破坏性 Git 操作。
- 不主动 commit、push、创建 tag、发布 GitHub Release 或上传 CurseForge，除非维护者明确要求。
- 用户可见功能或配置发生变化时，按需更新 README 和现有 changelog；不要在普通修复中擅自提升版本号。
- 插件源码、`LICENSE` 和 `NOTICES.txt` 放在仓库根目录。用 `.gitattributes` 的 `export-ignore` 排除开发文件、项目展示资源和发布产物。新增开发文件时同步检查排除规则。
- 每次发布从同一个提交生成两份内容相同的 ZIP。`LitePlus-<版本>.zip` 用于 CurseForge 和手动安装，`LitePlus-<版本>-forever.zip` 用作 GitHub Release 附件，供 WoWUp 按文件名识别 Forever。
- 在仓库根目录运行以下命令，从发布提交的 `LitePlus.toc` 读取版本号。只在玩家安装包的归档命令中排除 `QuestDBSource/` 和 `GearWeightSource/`。两者都保留在按提交下载的完整源码 ZIP 中，以便离线重建。

  ```powershell
  $releaseCommit = git rev-parse --verify HEAD
  if ($LASTEXITCODE -ne 0) { throw 'Cannot resolve release commit' }
  $versionLine = @(git show "${releaseCommit}:LitePlus.toc" | Select-String '^## Version:\s*(\S+)\s*$')
  if ($LASTEXITCODE -ne 0 -or $versionLine.Count -ne 1) { throw 'Expected one ## Version in the release TOC' }
  $version = $versionLine[0].Matches[0].Groups[1].Value
  $zip = "LitePlus-$version.zip"
  git archive --format=zip --prefix=LitePlus/ --output="$zip" $releaseCommit -- . ':(top,exclude)QuestDBSource' ':(top,exclude)GearWeightSource'
  if ($LASTEXITCODE -ne 0) { throw 'git archive failed' }
  Copy-Item -LiteralPath $zip -Destination "LitePlus-$version-forever.zip" -ErrorAction Stop
  $sourceUrl = "https://github.com/UnSkyToo/LitePlus/archive/${releaseCommit}.zip"
  ```

- 打包后核对两份 ZIP 的 SHA-256 一致，并检查归档完整性。确认顶层只有 `LitePlus/`，TOC 版本、运行时文件（含 `Data/Quests.lua` 和 `Data/GearWeights.lua`）、资源和两份许可文件齐全，且无上述两个开发数据目录。包内 `NOTICES.txt` 中的源码链接应已由 Git 展开为 `$sourceUrl`。发布时核实该提交可公开下载，源码 ZIP 含两个开发数据目录并能重建包内任务表和权重表。在 GitHub Release 和 CurseForge 两处安装包下载说明中都列出该固定链接。
- 根目录 `LICENSE` 存放完整发行版和合并任务库的 GPLv3 全文。`NOTICES.txt` 集中保留维护者自写代码的 MIT 授权、上游署名与许可原文。更新任务库或打包时，按[发行许可与打包清单](docs/forever-quest-database.md#发行许可与打包清单)核对这两个文件和同一提交的对应源码。
- 引用第三方代码或资源前确认授权并保留必要声明。
- 插件保持免费、代码可读，不包含付费功能、广告、混淆代码或隐藏遥测。

## 10. 参考资料

核对 API 时，优先查阅与目标 Forever 构建匹配的 API 定义和 Blizzard UI 源码。社区示例仅作参考。

- [WoW UI 源码镜像](https://github.com/Gethe/wow-ui-source) — 查看对应分支或 tag，重点参考 `Blizzard_APIDocumentationGenerated` 及相关 FrameXML/Blizzard 模块。
- [Warcraft Wiki](https://warcraft.wiki.gg/) — API、事件、Widget 和版本变更。
- [Secret Values](https://warcraft.wiki.gg/wiki/Secret_Values) — 现代客户端的受保护值机制。
- [Blizzard 插件开发政策](https://eu.forums.blizzard.com/en/wow/t/wow-user-interface-add-on-development-policy/1642)。

## 11. 完成任务时

简述改动及关键决定，报告实际执行的检查和结果，并列出仍需在 Forever 客户端验证的场景。
