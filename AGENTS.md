# 三打哈（三打一）项目规范

> 本文档是本仓库的**总体规范与协作约定**（常驻层：每次会话自动加载）——只保留**任何任务都要遵守的规则与文档索引**，
> 不写更新记录、不写实现细节（文档分层见 §5）：编码规范 → [doc/coding.md](./doc/coding.md)；
> 关键决策与用户定夺 → [doc/决策记录.md](./doc/决策记录.md)；变更细节归档 → [doc/update.md](./doc/update.md)。
> **随实现演进及时更新**——规则、目录、命令变更后同步修订对应章节。
> **代码引用文档一律用短令牌**（[规N]/[码N]/[构N]/[决N]/[史]/[划N]，禁止写路径）——解码表见 §5。

## 1. 项目概述

湘西扑克**三打哈（三打一）**的 Godot 版：单机（1 名人类玩家甲，座位 0，牌桌下方，对 3 名电脑玩家乙/丙/丁）
+ 联机对战（C/S，4 人房间可电脑补位）。规则依据：[doc/三打哈规则.md](./doc/三打哈规则.md)（唯一规则依据）。

- **里程碑**：M1 规则引擎、M2 单机完整对局、工程重构、M4 联机对战、公网试玩站均已完成；
  **M3**（AI 出牌强化——蒙特卡洛整局台架与残局留牌台架已落地，候选打分/单步评估待做）、**M5**（联机服务器公网部署）待启动。
  状态与实施记录以 [工程计划](./doc/三打哈-Godot工程计划.md) 为准。

## 2. 技术栈与环境

| 项 | 值 |
|---|---|
| 引擎 | Godot **4.7.2** stable（编辑器位于 `S:\Program\Godot\`，用户级环境变量 `GODOT_PATH` 已指向主程序） |
| 语言 | GDScript（无 C#）；渲染 gl_compatibility（兼容桌面/移动/Web） |
| 依赖 | 无第三方插件、无外部美术素材（全部程序化绘制）；**唯一例外：字体**——中文 UI 打包 Noto Sans SC 子集（OFL，Web 无系统字体回退所必需）；**联机存储**：本地单文件追加日志库 `user://sanhax_server/store.jsonl`（纯 GDScript，无第三方依赖） |
| 测试 | 自研轻量框架（`test/test_framework.gd`），headless 运行；支持并行分片与受影响套件选择（见下方命令） |

常用命令（在本仓库根目录执行）：

```bash
# 单元/规则测试（顺序全量，约 100s；全部通过退出码 0；当前 15 套件 213 用例，含联机回环与存储套件）
S:/Program/Godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . -s test/run_tests.gd

# 并行全量（push 前必跑；分片并发墙钟 ~25s，分片数默认 = 逻辑核数封顶 8，可 N=6 覆盖）
bash test/run_tests_parallel.sh

# 受影响测试（本地 commit 前跑：按改动文件映射套件，改动面大自动转并行全量；基线可传 HEAD~1 等）
bash test/run_affected.sh

# UI 冒烟（headless 自动打完一整局，约 1 分钟，退出码 0）
S:/Program/Godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . -s test/smoke_ui.gd

# 导入校验（改了脚本/场景后先跑）
S:/Program/Godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --import

# 打开游戏窗口
S:/Program/Godot/Godot_v4.7.2-stable_win64.exe --path .

# 启动联机服务器（M4，无头进程；端口默认 9080，可 --port 覆盖；或双击根目录「启动联机服务器.bat」）
S:/Program/Godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . res://server/server_main.tscn

# 导出 Web 版（视觉验收用；完整流程见 doc/重构规范.md 第 6 章）
S:/Program/Godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --export-release "Web"

# 导出联机服务器 pck（preset "Server"；Linux 无头运行时经 gs/ 分片进部署 stage）
S:/Program/Godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --export-release "Server" build/server/server.pck

# 本地静态服务（导出后浏览器打开 http://127.0.0.1:8765 验收）
cd build/web && python -m http.server 8765

# 公网试玩站部署/重部署 + 云端验收：走 .agents/skills/zsite-deploy 技能（全流程与平台坑见技能
# SKILL.md / references/gotchas.md；试玩站 https://three-beat-one-v425.zai.site）
.agents/skills/zsite-deploy/scripts/build-stage.sh                          # 导出 Web/Server + 组装 stage
.agents/skills/zsite-deploy/scripts/zsite-cli.sh check .zcode-site/stage    # 本地全栈验证
.agents/skills/zsite-deploy/scripts/zsite-cli.sh deploy .zcode-site/stage   # 部署（首建加 --new --name --prefix）
```

> **部署须用户明确要求才执行**（「部署/上线/重新发布/更新站点」等指令）：本地 `--export-release "Web"` +
> 本地 serve 的浏览器验收只是验证环节，**不等于部署**，验证流程照常做，但绝不自动触发 deploy。

**每次改动后的验证顺序**：`--import`（无脚本错误）→ `bash test/run_affected.sh`（本地 commit 前必跑；改动面大
自动转并行全量；UI 调整会自动带上遮挡回归套件）→ `smoke_ui.gd`（若动了 UI/引擎流程）→ **push 前跑
`bash test/run_tests_parallel.sh` 并行全量** → **Web 导出 + 浏览器截图验收**（若动了视觉/布局/字体）。
本地提交与 push 的约定见第 4 节。

## 3. 目录结构

```
core/     纯逻辑层（禁止任何 Node/场景/时序/IO 依赖；test_architecture.gd 机器守护）
  card.gd          Card：牌表示、84 张牌堆、分牌分值、值身份键 key()（规则 1、8.1）
  trump.gd         TrumpInfo：主花色+常主 R；3.1 牌力全序；常主脱离花色（3.3）
  combo.gd         Combo：单/对/拖拉机识别、6.2 邻接链、6.3 比较与四王特例
  follow_rule.gd   FollowRule：7.2 跟/杀/垫判定（含两处强制项）；着法枚举；对子公共口径
  trick.gd         Trick：一轮结算（出入参键名 seat，与 current_plays 同构；支持部分结算 B.2）
  auction.gd       Auction：叫分拍卖子状态机（规则 5：校验/轮转/结标，bids/turn 归其所有）
  scoring.gd       Scoring：分级与收益纯函数（规则 9/10：compute_outcome/compute_payments）
  game.gd          GameEngine：对局状态机编排（委托 Auction/Scoring；submit_* 唯一变更入口）
  ai_bidding.gd    AiBidding：叫分纯策略（强度评分 + EV 校准表；数据进/决策出）
  ai_play.gd       AiPlay：叫主/扣底/出牌纯策略（贪心启发式；数据进/决策出）
  ai_policy.gd     AiPolicy：AI 门面（共享 rng + 引擎状态解包；单机适配层，M4 服务端绕过）
net/      联机客户端层（进 Web 导出包；协议/连接/视图，全部与具体 UI 解耦）
  protocol.gd      NetProto：消息契约（种类常量、牌键编解码、座位旋转 rot/unrot、昵称校验）
  net_client.gd    NetClient：WebSocket 连接/心跳/重连、房间状态缓存、场景路由、
                   挂 tree.root（名 "NetClient"）跨场景存活；测试钩子 standalone/debug_record
  table_view.gd    TableView：可见性裁剪的对局视图状态——信号/查询面与 GameEngine 同构，
                   竞叫用真实 Auction、结算用真实 Trick.settle（公开数据同源）；
                   只持有本人手牌 + 公开回放，隐藏信息不可推导（doc/coding.md §1.10）
script/   表现层脚本（按模块划分子目录；ui_style.gd 为跨模块共享规范工具）
  table/       牌桌模块：game_table.gd 控制器 + hand_area 手牌区 / pile_viewer 牌堆弹层 /
               trick_history_panel 出牌历史 / action_bar 操作按钮条 / trump_rank_picker 叫主面板（花色+点数同屏，确认提交） /
               crown_animator 皇冠动画 / trump_reveal 揭主双飞 / card_widget 卡牌 / crown_badge 皇冠 /
               void_stamp 无主印章 / dashed_frame 虚线框 / seat_panel 座位面板 / info_sidebar 信息栏 /
               bid_bubbles 叫分对话气泡 / deal_animator 发牌动画 /
               layout_profile 布局档案（桌面 capture 自场景 / 手机取 MobileLayout；组件 apply_layout 注入）/
               info_surface 信息面策略（Desktop=顶栏+中央提示+信息栏 / Mobile=顶栏 bar+「更多」面板）
  mobile/        手机版 UI 分支：layout 布局常量组（手机数值单一事实源，经 TableLayoutProfile.mobile 汇入）/
               top_bar 当局信息顶栏 / more_panel「更多」面板
  menu/        界面流程模块：main_menu 主菜单 / online_menu 联机入口 / room_lobby 房间大厅 /
               scores_dialog 累计分数弹层 / reconnect_overlay 断线等待重连弹层 /
               settings_dialog 游戏设置弹层
  app_settings.gd  AppSettings：游戏设置单一事实源（主牌框左右/排序方向/手机版 UI 调试开关，ConfigFile 持久化）
  ui_style.gd  UiStyle：跨模块共享的布局锚点常量（MAIN_TABLE_CENTER）与半字号按钮留空
scene/    场景（与 script/ 子模块一一对应）
  table/       game_table.tscn（内引 seat_panel/info_sidebar 子场景与牌桌组件脚本）
  menu/        main_menu.tscn / online_menu.tscn / room_lobby.tscn
font/     NotoSansSC-Regular.subset.otf（中文子集 ~1.9MB，字集=源码递归扫描+GB2312 全集；重生成走 tool/subset_font.py）
theme/    default.tres（项目默认字体主题，project.godot gui/theme/custom 引用）
tool/     subset_font.py（字体子集化脚本；文案新增字符后重跑）/ push_api.py（直连被重置时的补推：Git Data API 逐字节复刻）
test/     test_framework.gd + test_base.gd/ui_test_base.gd（共享基类）+ suite_registry.gd（套件注册单一事实源）
          + test_*.gd（15 套件 213 用例，含 test_architecture.gd 架构守护、test_online.gd 联机回环、
          test_store.gd 存储套件、test_ui_occlusion.gd UI 遮挡回归（桌面+手机七阶段矩阵，UI 调整必跑））+ run_tests.gd + smoke_ui.gd
          + calibrate_bidding.gd（叫分校准工具，独立 -s 入口）
          + calibrate_play.gd（出牌策略蒙特卡洛 A/B 台架，同种子配对对照，独立 -s 入口）
          + calibrate_endgame.gd（残局留牌台架：扫荡残局快照重放，同残局配对对照，独立 -s 入口）
doc/      三打哈规则.md（唯一规则依据）、三打哈-Godot工程计划.md（里程碑/技术决策/实验数据）、coding.md（编码规范）、
          重构规范.md、决策记录.md（关键决策与用户定夺，按领域分节）、update.md（变更细节归档，按日期倒序）
static/   ui-mockup.svg（界面区域图视觉稿，布局变更须同步更新；含 .gdignore 不参与引擎导入）
build/    导出产物（不入库；_font_src/ 为字体源本地缓存；导出模板在编辑器安装目录 S:\Program\Godot\editor_data\export_templates\，self-contained 模式由 exe 旁 ._sc_ 标记启用）
```

`.uid` 文件由 Godot 生成，**必须与对应 `.gd`/`.tscn` 一同提交**；`.godot/`、`.zcode/`、`build/` 已忽略；`export_presets.cfg` **入库**。根目录 `TODO.md` 为迭代想法 backlog（按模块分节、复选框管理，使用约定见文件头；负向结论/失败迭代不走这里，归工程计划与 update.md）。**@TODO.md 的消息默认只是记录**（把想法写入对应分节即完成，不展开实现）；仅当用户明确要求实现/动手时才开工。**换行符约定**：仓库与工作区一律 LF，由 `.gitattributes` 强制（`* text=auto eol=lf`；bat 按 `-text` 保持仓库原样、字体/二进制显式标记），本仓库本地 `core.autocrlf=false`/`core.eol=lf`——Windows 默认 autocrlf=true 会在 checkout 注入 CRLF 与 AI 写盘的 LF 打架，禁止改回。

**命名规范：目录名一律用单数**（core / doc / font / scene / script / static / test / theme / tool），不用复数；新增目录同样遵守。静态设计资产放 static/（含 .gdignore，不参与引擎导入）。

## 4. Git 与推送规范

- 提交信息：`类型: 中文摘要`，类型 ∈ feat/fix/ui/ai/docs/test/chore/refactor；一个主题一个提交。
- **本地提交约定**：日常开发改动完成即按主题**本地 commit**（无需用户指示），**默认不 push**；push 仅在用户显式要求（「push/推送/推远端」）时执行。push 前必须先 `bash test/run_tests_parallel.sh` 并行全量确认全绿（本地 commit 前只需 `bash test/run_affected.sh` 受影响测试）。
- **推送流程**（github.com 直连经常被重置，push 可能失败）：失败时改走 gh CLI 的 Git Data API **逐字节复刻提交**（树 → 提交 → PATCH refs/heads/main），保证远端 SHA 与本地一致。已封装为 `python tool/push_api.py`（下列步骤与校验铁律的脚本化，直接运行即可；手动执行时按下列步骤）：
  1. `git ls-tree -r -z HEAD`（**必须 -z**，否则中文文件名被转义成乱码字面量）+ `git cat-file blob` 构造 tree payload；**blob 一律 base64**（树里有字体/图标/GBK bat 等二进制）。多提交链式推送时，变更文件清单用 `git -c core.quotePath=false diff --name-only`（默认 quotePath 会把中文路径转义成字面量，漏建 blob 致远端引用悬空）
  2. `POST /git/trees`、`POST /git/commits`（作者/时间戳取自 `git cat-file commit HEAD`；**时区要 ISO 带冒号 `+08:00`**；**message 必须带尾随换行符**——git 规范，缺了 API 提交 sha 会与本地不一致）
  3. **校验铁律**：`POST /git/trees` 返回 sha 必须等于本地 `git rev-parse HEAD^{tree}`，`POST /git/commits` 返回 sha 必须等于本地 `git rev-parse HEAD`——任一不等**立即中止并报告**，禁止拿不一致的 sha 改引用（更不得 `reset --hard`）
  4. 校验通过后 `PATCH /git/refs/heads/main`，本地 `git update-ref refs/remotes/origin/main <sha>` 对齐
- 网络恢复后 `git push` 应显示无差异；若远端落后可随时用上述流程补推。

## 5. 文档分层与同步要求（重要）

**文档分层**——常驻层每次会话自动加载，其余按任务需要再读，**不要一次性读入全部文档**：

| 层 | 文档 | 何时读 |
|---|---|---|
| 常驻 | 本文档 | 每次会话自动加载：规则 + 索引 |
| 按需 | [doc/coding.md](./doc/coding.md)（[码N]） | **编码任务开始前**：架构 / GDScript / Godot 最佳实践 / UI 布局 / 测试 |
| 按需 | [doc/决策记录.md](./doc/决策记录.md)（[决N]） | 改动触及既有决策时**只读相关节**：1 AI 策略 / 2 联机 / 3 牌桌表现层 / 4 工程与协作 / 5 部署与试玩站 |
| 按需 | [doc/重构规范.md](./doc/重构规范.md)（[构N]） | 重构类任务：兜底代码根治协议、模块拆分原则、导出验收工作流、C/S 预留约定 |
| 按需 | [工程计划](./doc/三打哈-Godot工程计划.md)（[划N]） | 查里程碑状态、技术决策与实验数据 |
| 按需 | [doc/三打哈规则.md](./doc/三打哈规则.md)（[规N]） | 涉及规则判定 |
| 归档 | [doc/update.md](./doc/update.md)（[史]） | 追溯某次改动的细节与踩坑：按日期/关键词 grep 定位后分段读，**勿整篇读入** |

**内容归属**（写文档前先判断属于哪一层）：

- **规则与现行做法**（怎么做）→ 对应规范文档；本文档只收常驻规则与索引，**不写更新记录与实现细节**。
- **关键决策与用户定夺**（为什么、谁定的）→ doc/决策记录.md，结论式、原地改写。
- **里程碑 / 技术决策 / 实验数据** → 工程计划。
- **逐次变更的细节**（做法、踩坑）→ doc/update.md，按日期追加。
- **代码注释**只描述当前行为与规则出处，禁止日期戳与变更记录（doc/coding.md §2，`test_no_changelog_comments` 守护）。

**文档引用令牌（代码注释引文档的唯一合法形式）**：代码注释需要指向上游文档时用下列短令牌、**禁止写路径**——路径只存在于本表（文档改名/搬迁只改注册表一处）；代理每次会话自动加载本文档即持有解码表，读代码见令牌即可查此表定位；人类开发者从本文件/README 头部一行进入。`test_doc_tokens_valid` 机器守护：未注册令牌或悬空节号即红。

| 令牌 | 指向 | 说明 |
|---|---|---|
| [规N] | doc/三打哈规则.md 第 N 节 | 规则出处（如 [规7.3]；自然语言「规则 7.3」仍可，令牌为显式形式） |
| [码N] | doc/coding.md §N | 编码规范：1 架构 / 2 GDScript / 3 Godot 最佳实践 / 4 UI 布局 / 5 测试 |
| [构N] | doc/重构规范.md §N | 重构任务规则（裸令牌 [构] = 全文；如 [构7] 联机预留约定） |
| [决N] | doc/决策记录.md §N | 关键决策与用户定夺：1 AI 策略 / 2 联机 / 3 牌桌表现层 / 4 工程与协作 / 5 部署与试玩站 |
| [史] | doc/update.md | 变更细节归档（仅裸令牌，按日期归档；代码注释禁更新记录的唯一出口） |
| [划N] | doc/三打哈-Godot工程计划.md §N | 技术决策 / 里程碑实施记录 |

以下文档**必须随实现保持一致**，改动后逐项检查：

| 文档 | 触发更新的改动 |
|---|---|
| 本文档（AGENTS.md） | 目录结构、命令、协作与推送规则、套件计数、令牌注册表、文档分层表 |
| doc/决策记录.md | 新增/推翻/替代决策或用户定夺；行为口径变化时原地改写为现行结论 |
| doc/coding.md | 架构原则、GDScript/Godot 编码实践、UI 布局、测试规范（编码任务先读，改完核对） |
| doc/三打哈-Godot工程计划.md | 里程碑状态、技术决策、实施记录、实验数据、规则文档笔误清单 |
| doc/update.md | 每次改动完成后追加细节条目（新条目置顶）；任何原本会写进代码注释的日期戳/变更记录内容 |
| doc/重构规范.md | 兜底白名单/拆分原则/验收工作流的演进（重构任务结束后核对） |
| README.md | 运行方式、玩法说明、目录结构、里程碑状态 |
| TODO.md | 迭代想法随手记录（backlog，无实现同步义务；负向结论/失败迭代不走这里，归工程计划与 update.md） |
| static/ui-mockup.svg | 任何 UI 布局/区域变更（先改稿后施工） |
| .agents/skills/zsite-deploy/ | 部署流程/部署基建（assets 单源）/平台与引擎坑（gotchas）演进 |

## 6. 已知简化与约束

- 人类固定 0 号位（甲）；基底分 B 固定 1；无悔棋/复盘/观战。
- AI 为贪心启发式（无深度推理）；策略口径、用户定夺与校准纪律见 [决策记录 §1](./doc/决策记录.md)。
- 联机反作弊止步于可见性裁剪（定位本地/可信小服）；重连、宽限、存储的取舍见 [决策记录 §2](./doc/决策记录.md)。
- 牌桌表现层的定夺与已否决方案、工程协作规则的缘由、试玩站取舍见决策记录 §3~§5。
