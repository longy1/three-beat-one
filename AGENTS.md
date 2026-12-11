# 三打哈（三打一）项目规范

> 本文档是本仓库的**总体规范与协作约定**。**随实现演进及时更新**——任何行为、结构、流程变更后，须同步修订对应章节。
> **编码类规范已拆至 [doc/coding.md](./doc/coding.md)（架构 / GDScript / Godot 最佳实践 / UI 布局 / 测试，仅编码任务时查阅）**。
> 规则依据：[doc/三打哈规则.md](./doc/三打哈规则.md)（唯一规则依据）；里程碑与技术决策：[doc/三打哈-Godot工程计划.md](./doc/三打哈-Godot工程计划.md)；**重构类任务执行 [doc/重构规范.md](./doc/重构规范.md)**（兜底代码根治协议、模块拆分原则、HTML 导出验收工作流、C/S 预留约定）；代码变更史归档：[doc/update.md](./doc/update.md)（代码注释禁更新记录，doc/coding.md §2）。
> **代码引用文档一律用短令牌**（[规N]/[码N]/[构N]/[史]/[划N]，禁止写路径）——解码表见 §5 文档同步要求。

## 1. 项目概述

湘西扑克**三打哈（三打一）**的 Godot 单机版：1 名人类玩家（甲，座位 0，牌桌下方）对 3 名电脑玩家（乙/丙/丁）。

- **已完成**：M1 规则引擎（牌/牌型/跟杀垫/一轮结算）、M2 单机完整对局（拍卖→叫主→翻底扣底→逐轮出牌→抠底→分级收益→庄位轮换）+ 贪心 AI + 牌桌 UI；2026-11-16 完成全项目重构（死代码清理、兜底根治、core/UI 模块拆分、Web 导出与浏览器验收工作流）；2026-11-17 Web 验收闭环（根治静态 preload 致导出脚本失效）+ 规则 7.3（无主公示/主牌甩打）+ 交互改进（底牌入手即选中、选牌跨轮保留、主牌副花色分组排序）；2026-11-18 完成 M4 联机对战（C/S 架构：无头 Godot 服务器 + WebSocket + 可见性裁剪同步 + 超时托管 + 断线重连，见 doc/coding.md §1.10~12）+ 同日断线重连闭环（客户端自动重连等待弹层、服务端 180s 宽限 + 旧连接复活 + 离线快托管、底牌浮层层级修正）；2026-11-20 完成 TODO 批次（闲家垫牌守门按庄家剩牌量动态放宽、重连身份令牌化 + 占用文案、
  服务端进程重启不散房、存储升级单文件追加日志库、发牌动画、叫分对话气泡、设置面板、
  双击清选/两指出牌、联机菜单最近成功连接）；2026-11-21 完成牌桌表现层批次二
  （牌背程序化花背重绘、主牌标识守卫自愈、发牌逐张入手 + 排序同长平移 + AI 叫分
  挂起至排序完成、气泡尖角贴面板、手机版 UI 布局与调试入口）；2026-11-22 完成牌桌
  表现层批次三（揭主飞牌落点尺寸自适应 + 落位回调分支分派、移动端专用数据收拢
  MobileLayout 单独维护、test_mobile_more_panel 静默假绿根治）；2026-11-22 完成牌桌
  表现层依赖注入重构（TableLayoutProfile 布局档案 + InfoSurface 信息面策略：桌面/手机
  分支的数值与呈现差异全部注入化，控制器零分支判断、零布局字面量；根治「手机版经设置
  关闭后『更多』面板遮罩残留挡死输入」与「弹层锚点分支切换不重锚」两 bug；用例 170→174）
- **待启动**：M3 余项（蒙特卡洛出牌权重台架与首轮权重纠正已落地 2026-11-22，见工程计划；
  候选打分/单步评估待做）、M5 部署上线（联机服务器公网部署）

## 2. 技术栈与环境

| 项 | 值 |
|---|---|
| 引擎 | Godot **4.7.2** stable（编辑器位于 `S:\Program\Godot\`，用户级环境变量 `GODOT_PATH` 已指向主程序） |
| 语言 | GDScript（无 C#）；渲染 gl_compatibility（兼容桌面/移动/Web） |
| 依赖 | 无第三方插件、无外部美术素材（全部程序化绘制）；**唯一例外：字体**——中文 UI 打包 Noto Sans SC 子集（OFL，Web 无系统字体回退所必需）；**联机存储**：本地单文件追加日志库 `user://sanhax_server/store.jsonl`（纯 GDScript 无第三方依赖，SQLite 平替定位：变更追加 op 行 + 启动回放 + 快照压实 + 崩溃残行自愈；旧 store.json 首次载入自动迁移） |
| 测试 | 自研轻量框架（`test/test_framework.gd`），headless 运行；支持并行分片与受影响套件选择（见下方命令） |

常用命令（在本仓库根目录执行）：

```bash
# 单元/规则测试（顺序全量，约 100s；全部通过退出码 0；当前 15 套件 198 用例，含联机回环与存储套件）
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

# 公网试玩站部署/重部署 + 云端验收：走 .agents/skills/zsite-deploy 技能（SKILL.md 全流程：
# 导出/组包/本地 check/部署/云端探针；部署基建单源在技能 assets/，stage 是生成物；平台限制
# 与导出模板二进制的坑见技能 references/gotchas.md；2026-11-18 上线 https://three-beat-one-v425.zai.site）
.agents/skills/zsite-deploy/scripts/build-stage.sh                          # 导出 Web/Server + 组装 stage
.agents/skills/zsite-deploy/scripts/zsite-cli.sh check .zcode-site/stage    # 本地全栈验证
.agents/skills/zsite-deploy/scripts/zsite-cli.sh deploy .zcode-site/stage   # 部署（首建加 --new --name --prefix）
```

> **部署须用户明确要求才执行**（「部署/上线/重新发布/更新站点」等指令）：本地 `--export-release "Web"` +
> 本地 serve 的浏览器验收只是验证环节，**不等于部署**，验证流程照常做，但绝不自动触发 deploy。

**每次改动后的验证顺序**：`--import`（无脚本错误）→ `bash test/run_affected.sh`（本地 commit 前必跑；改动面大自动转并行全量）→ `smoke_ui.gd`（若动了 UI/引擎流程）→ **push 前跑 `bash test/run_tests_parallel.sh` 并行全量** → **Web 导出 + 浏览器截图验收**（若动了视觉/布局/字体）。本地提交与 push 的约定见第 4 节。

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
               trick_history_panel 出牌历史 / action_bar 操作按钮条 / trump_rank_picker 叫主面板 /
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
tool/     subset_font.py（字体子集化脚本；文案新增字符后重跑）
test/     test_framework.gd + test_base.gd/ui_test_base.gd（共享基类）+ suite_registry.gd（套件注册单一事实源）
          + test_*.gd（15 套件 198 用例，含 test_architecture.gd 架构守护、test_online.gd 联机回环、
          test_store.gd 存储套件、test_ui_occlusion.gd UI 遮挡回归（桌面+手机七阶段矩阵，UI 调整必跑））+ run_tests.gd + smoke_ui.gd
          + calibrate_bidding.gd（叫分校准工具，独立 -s 入口）
          + calibrate_play.gd（出牌策略蒙特卡洛 A/B 台架，同种子配对对照，独立 -s 入口）
doc/      三打哈规则.md（唯一规则依据）、三打哈-Godot工程计划.md、重构规范.md、coding.md（编码规范，编码时查阅）、update.md（代码变更史归档）
static/   ui-mockup.svg（界面区域图视觉稿，布局变更须同步更新；含 .gdignore 不参与引擎导入）
build/    导出产物（不入库；_font_src/ 为字体源本地缓存；导出模板在编辑器安装目录 S:\Program\Godot\editor_data\export_templates\，self-contained 模式由 exe 旁 ._sc_ 标记启用）
```

`.uid` 文件由 Godot 生成，**必须与对应 `.gd`/`.tscn` 一同提交**；`.godot/`、`.zcode/`、`build/` 已忽略；`export_presets.cfg` **入库**。根目录 `TODO.md` 为迭代想法 backlog（按模块分节、复选框管理，使用约定见文件头；负向结论/失败迭代不走这里，归工程计划与 update.md）。**@TODO.md 的消息默认只是记录**（把想法写入对应分节即完成，不展开实现）；仅当用户明确要求实现/动手时才开工。**换行符约定**：仓库与工作区一律 LF，由 `.gitattributes` 强制（`* text=auto eol=lf`；bat 按 `-text` 保持仓库原样、字体/二进制显式标记），本仓库本地 `core.autocrlf=false`/`core.eol=lf`——Windows 默认 autocrlf=true 会在 checkout 注入 CRLF 与 AI 写盘的 LF 打架，禁止改回。

**命名规范：目录名一律用单数**（core / doc / font / scene / script / static / test / theme / tool），不用复数；新增目录同样遵守。静态设计资产放 static/（含 .gdignore，不参与引擎导入）。

架构 / GDScript / Godot 最佳实践 / UI 布局 / 测试等编码规范见 [doc/coding.md](./doc/coding.md)。

## 4. Git 与推送规范

- 提交信息：`类型: 中文摘要`，类型 ∈ feat/fix/ui/ai/docs/test/chore/refactor；一个主题一个提交。
- **本地提交约定（2026-11-19）**：日常开发改动完成即按主题**本地 commit**（无需用户指示），**默认不 push**；push 仅在用户显式要求（「push/推送/推远端」）时执行。push 前必须先 `bash test/run_tests_parallel.sh` 并行全量确认全绿（本地 commit 前只需 `bash test/run_affected.sh` 受影响测试）。
- **推送流程**（github.com 直连经常被重置，push 可能失败）：失败时改走 gh CLI 的 Git Data API **逐字节复刻提交**（树 → 提交 → PATCH refs/heads/main），保证远端 SHA 与本地一致：
  1. `git ls-tree -r -z HEAD`（**必须 -z**，否则中文文件名被转义成乱码字面量——踩过坑）+ `git cat-file blob` 构造 tree payload；**blob 一律 base64**（树里有字体/图标/GBK bat 等二进制）
  2. `POST /git/trees`、`POST /git/commits`（作者/时间戳取自 `git cat-file commit HEAD`；**时区要 ISO 带冒号 `+08:00`**；**message 必须带尾随 `
`**——git 规范，缺了 API 提交 sha 会与本地不一致）
  3. **校验铁律（2026-11-18 踩坑）**：`POST /git/trees` 返回 sha 必须等于本地 `git rev-parse HEAD^{tree}`，`POST /git/commits` 返回 sha 必须等于本地 `git rev-parse HEAD`——任一不等**立即中止并报告**，禁止拿不一致的 sha 改引用（曾因 API 树与本地树不一致 + 盲目 `reset --hard` 把 main 回退一个提交，最终以 cherry-pick 恢复 + 直连重试收场）
  4. 校验通过后 `PATCH /git/refs/heads/main`，本地 `git update-ref refs/remotes/origin/main <sha>` 对齐
- 网络恢复后 `git push` 应显示无差异；若远端落后可随时用上述流程补推。

## 5. 文档同步要求（重要）

**文档引用令牌（代码注释引文档的唯一合法形式）**：代码注释需要指向上游文档时用下列短令牌、**禁止写路径**——路径只存在于本表（文档改名/搬迁只改注册表一处）；代理每次会话自动加载本文档即持有解码表，读代码见令牌即可查此表定位；人类开发者从本文件/README 头部一行进入。`test_doc_tokens_valid` 机器守护：未注册令牌或悬空节号即红。

| 令牌 | 指向 | 说明 |
|---|---|---|
| [规N] | doc/三打哈规则.md 第 N 节 | 规则出处（如 [规7.3]；自然语言「规则 7.3」仍可，令牌为显式形式） |
| [码N] | doc/coding.md §N | 编码规范：1 架构 / 2 GDScript / 3 Godot 最佳实践 / 4 UI 布局 / 5 测试 |
| [构N] | doc/重构规范.md §N | 重构任务规则（裸令牌 [构] = 全文；如 [构7] 联机预留约定） |
| [史] | doc/update.md | 变更史（仅裸令牌，按日期归档；代码注释禁更新记录的唯一出口） |
| [划N] | doc/三打哈-Godot工程计划.md §N | 技术决策 / 里程碑实施记录 |

以下文档**必须随实现保持一致**，改动后逐项检查：

| 文档 | 触发更新的改动 |
|---|---|
| 本文档（AGENTS.md） | 目录结构、命令、推送规范、AI 策略描述、已知简化与约束 |
| doc/coding.md | 架构原则、GDScript/Godot 编码实践、UI 布局、测试规范（编码任务先读，改完核对） |
| doc/三打哈-Godot工程计划.md | 里程碑状态、技术决策、实施记录、规则文档笔误清单 |
| doc/update.md | 任何原本会写进代码注释的日期戳/变更记录内容（新条目置顶；代码注释禁更新记录，doc/coding.md §2） |
| doc/重构规范.md | 兜底白名单/拆分原则/验收工作流的演进（重构任务结束后核对） |
| README.md | 运行方式、玩法说明、目录结构、里程碑状态 |
| TODO.md | 迭代想法随手记录（backlog，无实现同步义务；负向结论/失败迭代不走这里，归工程计划与 update.md） |
| static/ui-mockup.svg | 任何 UI 布局/区域变更（先改稿后施工） |
| .agents/skills/zsite-deploy/ | 部署流程/部署基建（assets 单源）/平台与引擎坑（gotchas）演进 |

## 6. 已知简化与约束

- 人类固定 0 号位（甲）；基底分 B 固定 1；无悔棋/复盘/历史记录（规则文档第 3 节待定项）
- AI 无深度推理但含角色化启发（2026-11-17 迭代，2026-11-18 扫荡叫分增补，2026-12-04
  收紧 150+ 出现率，2026-12-10 冲顶放手签抽 + 强度/扫荡/校准全档位重锚）：叫分 =
  强度评分（王/2/A/K 加权 + 对子 + 潜在拖；**集中手对子加分**——主攻花色 ≥6 张且
  潜在副牌（手牌−主攻门−王−其余门的 2）≤8 时该门对子 +10 分）+
  EV 校准表定「愿叫上限档」（**BID_CALIB 全档位 130~200 每 5 分一档 × 4 强度桶
  60 格无空缺，200 局/格**；choose_bid 全档扫描 argmax，不再只测 5 档）+
  扫荡概率上探（`AiBidding.sweep_prob`：假想定主复用
  `AiPlay.choose_trump`，按 7.2 跟牌强制估「以对/拖抽干闲家主牌」概率——底牌期望主 +
  对手最大持主估计 + 常主/对/拖控制系数 + **闯底补对**（真主类单张的价值对 mate
  落底 8 张命中期望 ×对子权重并入控制，单张长门手拿底后结构升级）；
  对手加叫按 Δ=(叫分−130)×0.06 折算常主证据即时压低，
  每次表态以最新 bids 重算即「及时更新」；P≥0.92/0.97/0.985 → 上探 165/180/200，
  P≥0.7 且 EV>−2.0 特批参与均为用户定夺；新口径实测 P 分布——mean 0.73、
  51% 手 ≥0.75、22% ≥0.92、9% ≥0.985，旧锚点见 [史]）；**冲顶放手签抽
  （2026-12-10，用户定夺「顶分不纯 EV 驱动」）**：
  固有（无证据）P≥0.985 恒放手、P∈[0.97,0.985) 按 `_hand_lottery` 手牌签抽
  0.35 放手——放手后无视 EV 与对手加叫证据一路叫满（承诺不回退），未放手路径仍
  带证据及时更新，实际叫分一律当前最高 +5 平滑递进（不再一手跳档）；出牌 = AiPlay 角色策略
  （数据进/决策出，choose_play 额外收 history 轮次与 trump_void 公示）：
  - 闲家：不主动领主牌对/拖（例外：无副牌、庄家已公示无主）；副牌领出优先队友缺门花色
    （历史推断 S 领出轮未出 S 牌 → 缺门），避开庄家缺门花色（防小杀）
  - 闲家下分（2026-11-17 迭代）：庄家当前领先且未现身牌中仍存在能压过其当前牌的同型牌
    （未见 = 全副牌 − 已出 − 我手牌，底牌不可知按仍在计；副牌轮的未现身主牌同型视作可杀，
    `_unseen_can_beat`）→ 提前垫分；确定无人能压（如双大王已现身、庄家出小王）→ 保留分牌，
    跟牌优先无分牌、垫牌保留分牌
  - 闲家垫牌守门协调（2026-11-17）：历史中队友（含人类 0 号位）以垫牌角色累计 ≥2 张的副花色
    视为「在清该门」（`_teammate_shed_suits`），本家自由垫牌避开同门（分值打平时生效，
    feed 喂分不受影响）——每门副牌至少留一家闲家守门，末局庄家剩余副牌有人能压；
    **按庄家剩牌量动态放宽（2026-11-20）**：剩牌 >16 全量避让 / 9~16 只避队友深清（≥4 张）的门 /
    ≤8 守门解除自由垫牌（`_guard_avoid_suits`；banker_cards 经 choose_play 新参传入，
    缺省 -1 未知保持全量口径）；
    垫牌并按花色顶牌牌力分级（`_suit_classes`）：顶 ≤10 无赢张的门尽早清理，顶 J/Q 中性，
    含 K/A 的门更多保留——分级优先于守门避让与逐张牌力（弱门无守门价值），分牌保护仍最优先
  - 闲家无主垫牌（2026-11-18 迭代）：**无主时 5 与无分牌同档尽早甩出**（无赢张价值，
    留 5 意义不大；有主闲家与 feed 喂分档位不变）；**聚焦清一门** `_defender_focus_suit`——
    选队友已垫大牌（≥K）且本家顶 ≤Q（自己握赢张的门保留作捕获门）的副花色整门最先清，
    守门避让对该门失效（无主守门不成立），此后该门领出全是自由垫牌机会
  - 闲家捕获门（2026-11-22 迭代，用户口径「主花色」；**默认开启 + 全员无主门禁**）：
    每家闲家认本家最强副花色（顶 ≥K 才设；平手比 ≥K 赢张数、再比持牌数；聚焦门
    排除）为捕获门（`_capture_suit`），垫牌留牌优先级高于其它所有副花色
    （`_dump_key_asc`/`_dump_tier` 侧牌四档：无分 → 别门分牌 → 捕获门分牌 →
    捕获门顶张压轴；capture_defenders_only / top_only / gate_void / late_only /
    min_top 子开关可调）——**仅所有闲家（含本家）无主的残局生效**（用户定夺：
    有主常态留牌配合跟喂守，不随便清别门）；MC 七轮 2000 局/变体配对注记：该
    机制各形态净利庄家 ~2 分百分点（全员无主状态覆盖 ~80% 对局、真残局加严门禁
    几无差异——强制垫牌的边际替代使别门分牌提前喂进庄家赢轮），保留为用户定夺
    口径，M3 可再精化（feed 喂分档位不受影响，顶 <K 不设门）
  - 闲家队友赢轮顶张压制（2026-11-22 迭代，**默认开启**）：队友打副牌且庄家尚未
    出手（庄家座位不在本轮 plays 中）时，我方同型跟牌选项含门内绝对顶张 A 且能
    严格压过当前牌 → 直接出该顶张压上（`_teammate_cover_option` 按牌面 rank 判顶）
    ——同点后出不压前出，先出 A 即否认庄家手里的另一复本，庄家夺轮只能动主牌杀
    （耗其主控）；压不过（队友已领同点 A）、仅 K 级（会再被庄家 A 压）、庄家已
    出手（轮局已稳）、主牌轮（保杀牌）照旧跟最小不拆台；副牌无 2（所有 2 皆常主
    归主牌类）；MC 复测弱利闲家（噪声边缘）维持开启
  - 闲家单牌轮让牌/抢权（2026-12-11 迭代，用户需求「前置位别总用大牌抢接庄家单牌，
    牌力浪费且剥夺队友接牌甩对」；**默认开启**）：庄家当前领先的单牌轮能压过时，
    先估「之后队友可压概率」（`_mate_beat_prob` 超几何近似——未见压制牌 = 同类
    更高单牌 + 未现身主牌杀；公示无主/历史缺门队友按人数比例折减；底牌死牌与
    庄家剩牌摊薄抽样，P = 1 − Π(N−k−i)/(N−i)），阈值三档：持副牌对子 pair_keep_p
    （0.70，先手价值 = 下轮领对，更愿意抢）> 喂分 yield_p（0.55，分牌可能被庄家
    收走）> 纯让位 yield_p_junk（0.35，无分可喂最坏只丢先手）；让牌出同型压不过
    的小牌（分牌优先喂分进队友赢轮、无分垫最小），省我方赢张；桌面 ≥10 分、末家
    全信息、对子/拖拉机轮、庄家本家照旧直接抢下，闲家必胜轮优先含分选项骑分
    （`_pick_winning_grab`，庄家压闲家仍可能被反压 → 保持最小牌力不骑分）；
    闲家末位杀主门槛同步细化：桌面 ≥5 分才杀、零分轮不空耗主牌（旧口径末位必杀），
    持副对例外可杀主夺先手下轮领对；开关组 follow_yield_on / yield_p /
    yield_p_junk / pair_keep_p / point_ride_on / kill_pair_lead_on 供 MC 台架消融；
    MC 注记（2000 局 × 阈值扫描，同种子配对）：触发率 ~0.7 次/局（AI 庄家少领低
    单牌，多领对/拖/顶张），各阈值档配对期望差 +0.0025~+0.0045（z 0.7~1.0，噪声级
    偏正向、无回归）——机制主要面向人类庄家/真实对手的单牌试探习惯，阈值留台架再调
  - 队友无主后的垫牌（2026-11-18 迭代；2026-12-09 细化，用户报告「主牌打 K 时
    缺门一方垫牌误垫主牌大分牌」）：闲家有主但队友已公示无主时，主牌集中在我与
    庄家手中——庄家领主逼牌必抽走小分主、拿分主杀也会被更大的主盖掉 → **带分主牌
    降为可垫档**（`build_discard` mate_void 通道，**仅闲家降档**——庄家闲家无主公示时
    主牌恰是必胜赢张）；降档主牌独立档排真实副牌之后（5 分小主牌随无分组先垫，
    10 分大分牌 K/10 压轴——不许先垫主牌大分牌），无分大牌主（A/2/王等）照旧最后
    保留；feed 喂分档位不变
  - 垫牌主牌组王最末（2026-12-11 迭代，用户纠正「R=10/K 时大小王优先级须高于
    10/K」）：非喂分被迫垫主时，大小王是绝对赢张排带分主牌（10/K——含 R=10/K 时
    整门常主 10/K）之后最末保留（旧口径按点数升序把 0 分的王排在带分主牌之前，
    R=10/K 时被系统性先垫）；喂分口径不变（带分主牌先喂，王仍最末）；
    mate_void 降档路径不受影响（王从不降档）
  - 庄家扣底（2026-11-17 平衡细化）：保留顶牌最强（平手取更长）且 ≥2 张的副花色整门作赢张引擎，
    其分牌随门保留在手；其余副牌分牌优先入底（8.2 策略注记）；保留门仅在凑不满 8 张时
    才从最弱处扣起；常主不扣
  - 庄家：**三家公示无主 → 7.3 甩主牌，每次最多 4 张**（2026-11-17 用户定夺，太多看不清；
    甩 n 张逼三家各垫 n 张，闲家分牌被强制垫出而作废；主牌更多时下一轮继续甩）；握顶张（大王对/四王）先出最高常主对勾引（藏强牌）；弱主（无王 ≤5 张）先出
    最小主单逼闲家放主；≥2 闲家公示无主后改闯最大副牌组合；开局（手牌 ≥12）提前闯 Q 以上副对
  - 闲家破坏庄家副牌（领出试探）：副牌组合加成「庄家还持有」的花色（历史跟/领过且未缺门，
    `_banker_held_suits`）；无组合时单张试探——确定庄家剩某副花色 → 领该门最大牌
    （带分即出分试探）；不确定 → 领 A/Q 级大牌（庄家跟牌减薄或被迫杀主）
  - 甩打（7.3）：AI **不主动甩打**（贪心基线逐轮出牌），仅在他人甩打轮按垫牌策略跟牌（`build_discard`，队友甩打时喂分）；引擎甩打路径由迷你剧本测试覆盖
  - M3 蒙特卡洛首块已落地（2026-11-22）：出牌权重 A/B 台架 test/calibrate_play.gd
    （同种子配对对照——AiPlay 出牌零随机 + AiPolicy.rng 按局固定，变体间纯出牌
    差异；AiPlay 静态开关组即生产默认值）；评分口径 = 综合期望（闲家侧单局收益
    ±B×级数，规则 10）+ 配对期望差 z 检验，辅以胜率与输局/胜局均级；候选打分/
    单步评估待做。
- 30 局自动对局中抠底极少出现（贪心庄家扣底常留主牌），8.2 路径由迷你剧本确定性覆盖
- 扫荡概率为启发式模型（`AiBidding` 扫荡常量组可调）；上探与特批是刻意的策略加注，
  BID_CALIB 口径 = 测「强制叫分 × 出牌策略」条件期望——精调极端档阈值/斜率后建议
  重跑校准验证收益；60 局观察：200 出现率 2%~20% 随边界手翻转波动，庄家胜率
  40%→37% 基本守恒；2026-11-18 复跑（4200 局满格）基线无漂移、表维持不动；
  **2026-11-23 重训**（出牌层捕获门/顶张压制等迭代后，按既定口径 200 局/格重测）：
  顶档高叫 EV 升 ~0.6、中弱手低叫跌 ~1，各行为位（argmax/噪声区/特批下限）不变，
  既有断言零改动（详见工程计划校准重训节）
- 推送依赖 gh API 复刻流程（见第 4 节）
- Web 导出本地 serve 验收照旧；另有 ZCode Sites 公网试玩站（2026-11-18，命令见第 2 节）：
  平台只暴露一个端口 → 单 Node 进程分流三服务（`/` 游戏；`/files/` 只读文件浏览/下载，
  浏览根限部署包 `/app` 与运行数据 `/data`；WebSocket Upgrade 代理到同实例 Godot 无头联机
  服务器 127.0.0.1:9080 子进程，server.mjs 守护重启）；`index.wasm` 预 gzip 成 `index.wasm.gz`
  与 Linux 模板分片（gs/*.part）规避平台单文件 ≤25MB；客户端 Web 端联机地址自动预填
  `wss://<当前站点>`（online_menu.gd，手动输入 host[:端口]/ws(s):// 照常可用）；
  **链接公开、文件浏览无令牌**，任何人可浏览下载容器文件（容器为临时沙箱、不存机密，用户定夺）；
  长连接实测 400s+ 稳定（应用层 5s 心跳保活；平台文档称请求 300s 超时，实测只作用于空闲连接）；
  房间与累计分随实例 /data 存亡（实例回收即丢）；独立公网服务器部署仍归 M5。联机浏览器验收覆盖
  引导/入口/渲染/字体与客户端校验路径，**文本输入流程需真实键盘**（Godot Web 对合成输入免疫，见
  doc/coding.md §3）——桌面双实例人工验收含完整联机流程
- **联机（M4）已知简化**：反作弊止步于可见性裁剪（不下发隐藏信息；服务端逻辑仍可被逆向，定位为本地/可信小服）；**服务端进程重启不散房（2026-11-20）**：进行中房间全量落盘（成员含会话令牌 + 引擎状态），启动恢复——成员离线、令牌保留、宽限计时与待办回合重挂，客户端自动重连凭令牌回房续打；**重连身份 = 会话令牌（2026-11-20）**：客户端每实例生成、hello 必带，token 命中存活房间成员即回房（在线成员不可被同昵称顶座——同昵称无令牌提示「该昵称已在其他设备登录」）；**掉线不立即释放**：宽限期内随房间保留（同令牌回房；离线成员同昵称可承接——覆盖应用重启/页面刷新丢令牌的合法回归；旧连接任意消息复活覆盖断连未被扫出的窗口期），房间解散/主动退出或未进房连接静默清理后才释放复用，不持久化（旧版全局注册制已废）；断线重连闭环参数：心跳判定 60s / 离线宽限 180s / 离线座位回合 5s 快托管 / 客户端重试 3s × 150s 窗口；无复盘、无观战、无操作时长配置化；昵称不校验字符集（GB2312 外生僻字/emoji 在 Web 端豆腐，字体子集以 GB2312 保障昵称渲染——统一字符规则见 doc/coding.md §3）
- **牌桌表现层批次（2026-11-20）**：发牌动画为纯表现层（开局/下一局播放、重连快照不播；期间
  `_render_hand` 挂起、动画结束统一放行，不阻塞对局逻辑）；叫分气泡只展示当前最高叫分
  （低分被更高分取代即消失、放弃气泡保留到拍卖结束；状态驱动幂等 apply，重连恢复同路径生效）；
  设置两项仅影响呈现（主牌框在左/右、牌序从大到小/从小到大，花色分组从左到右不变；
  AppSettings 即时保存 user://settings.cfg）；双击空白清空选择、触屏两指单击出牌
  （首指按下即快照选择，恢复快照撤销触摸模拟点选副作用）；联机菜单「最近成功连接」
  连接成功即记录（去重置顶、封顶 5 条）
- **牌桌表现层批次二（2026-11-21）**：牌背去「哈」字改程序化经典花背纹样（CardBackPattern：
  内框 + 45° 菱形格纹 + 中央徽章，`CardWidget` 移除 back_mark，零素材约束维持）；信息栏主牌
  标识守卫自愈（`_refresh_top_bar` 以 `engine.trump != _last_trump_shown and not
  _trump_reveal.active` 放行——揭主落位回调渲染，飞行被 clear() 打断时 active 复位自愈重渲，
  根治标识消失）；发牌动画逐拍一张（TICK 0.15s/张，2026-12-08 由 0.2 调快，
  无飞行牌：手牌自汇聚槽上方
  70% 牌高处下落 + 淡入 stagger 入场——2026-12-04 由原地现身改此口径，
  ENTRY_DUR 0.13s ≤ TICK 落定后下一张才起跳，各家面板张数经 on_tick 同步逐拍
  +1），展开前按目标位 x 升序重排 z、各牌同长平移
  （途中遮盖与排序后一致）；
  拍卖表态挂起至排序完成（`_on_auction_required` 动画期仅状态刷新，`_on_deal_done` 按引擎
  当前轮转补跑；下一局/game_start 先置 `_deal_active` 再触发引擎信号）；叫分气泡（含庄家
  底叫 130）同样挂起至排序完成；发牌动画期间手牌虚线框隐藏、汇聚行与实际手牌行同 y、
  无飞牌（各家面板张数经 on_tick 逐拍 +1）；叫分气泡尖角贴近玩家面板（面板缘 6~12px）；
  **手机版 UI 独立分支（2026-11-21，用户定夺：仅规则/流程复用，布局/尺寸/组件与桌面解耦）**：
  顶栏当局信息 bar（局况/主牌小牌面/捉分 + 「更多」按钮）+ MorePanel（局数/累计/手牌统计/
  设置/菜单）+ 大手牌贴底（96×134、步距 40·12、宽 ≈90% 屏）+ 出牌十字居中；常量组
  `script/table/mobile/layout.gd`，应用器 `game_table._apply_layout_mode`（桌面原值捕获还原，
  桌面版不动），移动端特性自动启用 + 设置「手机版 UI（调试）」PC 入口
- **牌桌表现层批次三（2026-11-22）**：揭主飞牌落点尺寸自适应（`play` 增 `target_size`，
  缩放终点=目标槽位尺寸/`SIZE_NORMAL`、pivot 居中，落位零跳变；落点/尺寸查询分支感知
  `_trump_slot_center/_trump_slot_size`——桌面信息栏 52×76、手机顶栏 36×50；落位回调走
  `_set_trump_display` 分派，根治写死 `sidebar.set_trump` 致手机顶栏主牌槽整局问号占位）；
  **移动端专用数据收拢 MobileLayout（单一事实源，控制器禁内联手机字面量）**：BottomArea
  子件偏移/甲家无主印章位入常量组；历史/牌堆入口按钮位 `PileViewer.set_entry_offsets`
  （桌面还原 `_ready` 捕获原值）；甲家皇冠落点 `CrownAnimator.human_target` 实例化覆写；
  气泡尺度 `BidBubbles.set_metrics`（手机字号 15/36/13、上限 360×130 ≈ 中央空白 1/3）；
  出牌区步距改读实例 `hand_area.spacing_max`（与手牌同口径）；发牌牌叠按实际尺寸居中；
  测试：`test_mobile_more_panel` 改 spawn 后覆写修复静默假绿（脚本中止不计失败的框架
  弱点记 TODO），新增手机揭主落位用例与桌面落位尺寸同源断言
- **牌桌表现层依赖注入重构（2026-11-22）**：桌面/手机双 UI 的适配从「控制器 if/else 摆布
  30 余项属性」重构为两端注入——**TableLayoutProfile 布局档案**（数据端：桌面档案 `_ready`
  时 capture 自场景现值，tscn 与组件类常量即桌面事实源、代码零处复写桌面数值；手机档案取
  MobileLayout；HandArea/ActionBar/BidBubbles/PileViewer/TrickHistoryPanel/CrownAnimator 六组件
  各自 `apply_layout(profile)` 接收 own 字段）+ **InfoSurface 信息面策略**（行为端：
  Desktop/Mobile 两实现收拢顶栏局况/中央叫分提示/信息栏 vs 顶栏 bar/「更多」面板的全部
  呈现差异，`_refresh_top_bar/_refresh_stats` 零分支喂数据；「更多」面板生命周期归手机面，
  teardown 走 `close()` 连全屏 STOP 遮罩一并清理——根治用户报告的「手机版经设置关闭后
  阴影盖住整体无法操作」）；`_apply_layout_mode` 只做拆旧面→应用档案→装配新面，分支未变
  早退；弹层（牌堆/历史）锚随档案重锚（根治切手机后弹层仍停桌面十字中心的潜在 bug）。
  用例：遮罩回归（真实路径：面板设置入口→切换→遮罩清理）、弹层重锚、档案数值逐项锁、
  早退不重建、手机口径全流程（发牌→拍卖→叫主→扣底→出牌落位）——174 例全量绿
- **揭主落位改飞牌落籍（2026-11-22，用户报告顶栏主牌飞入后显示异常）**：旧落位销毁飞牌
  + 槽内重建，浏览器帧节流下时序脆弱（顶栏残留大牌）；改 `take_widget()` 落籍——飞牌
  同一控件实例移入主牌槽并归一化（`CardWidget.retarget` 按档位重建内部布局），视觉零
  跳变、无残留态；坑：已父控件须先 remove_child、**曾设 scale 的已出树控件树外赋 size
  不可靠须先入槽再树内归一**（探针实证）
- **小牌渲染改整卡等比缩放（2026-11-22，用户报告顶栏小牌面仍错乱，定夺「等比例直接
  缩放图片」而非小字体）**：CardWidget 内部恒按 SIZE_NORMAL 基准布局（字号单一常量，
  删四档字号数组与 size_kind 判档），视觉子件全挂内容层 `_content`——显示尺寸小于
  基准时内容层整体等比缩放居中（小牌 = 缩小的大牌，根治 BAR 档 36×50 角标重叠/裁切），
  不小于基准（手机手牌 96×134）原生铺满保字体清晰；揭主飞牌渐缩终点同步改等比系数
  （与落籍内容层缩放同口径，落位零跳变）；全部小牌消费方零代码改动自动生效（用例
  177→178，顺带修正过期总数 174）
- **AI 代打（测试辅助，2026-11-22）**：`AppSettings.autopilot`（默认关）+ 设置弹层「AI 代打
  （测试）」开关；开启后人类 0 号位与 AI 三家走同一条 `AiPolicy + submit_*` 链路（`_is_ai_seat`
  统一判定，仅单机、终局交互保留人工）——浏览器端到端测试牌局免人工逐张出牌；修复
  「移动端结算面板下一局点不动」（空 ActionBar 整行 STOP 容器与按钮行重叠拦截点击，
  容器改 IGNORE）；同日发现 `test_ui_online_table` 既有静默假绿（lambda 按值捕获 +
  `_test_room()` 跨用例取房隐患，记 TODO.md 待根治）。浏览器验收工作流：设置开代打 →
  泵帧看局终 → 点结算按钮，全程零人工决策
- **牌桌表现层批次四（2026-12-04）**：发牌逐拍入场改 stagger（自汇聚槽上方 70% 牌高
  下落 + 淡入错峰，`DealAnimator._enter_card` 单一入场机制，用户两轮定夺高度 20%→70%）；
  底牌入手复用同款入场（`DealAnimator.play_cards_entry`：人类庄家 discard_required 整排
  重渲即其余手牌瞬时归最终布局，底牌 8 张真实控件隐藏后自测量位错峰飞入，动画牌同预选
  态零跳变；期间复用 `_deal_active` 挂起 `_render_hand`，结束回调重渲收敛——期间提交/
  重渲一并落引擎权威态；`HandArea.set_cards_visible` 按牌显隐新 API）；选中上浮改
  0.12s 短促缓动（`HandArea._animate_lift`，用户定夺「上提过程要动画不要瞬移」——
  误实现的出牌幽灵牌淡出整体撤除；快速连点先杀旧 tween 自当前高度续动）；
  test_mobile_play_interaction_flow 手牌计数补等 `_deal_active` 清零；窗口化抓帧工具
  （临时脚本不入库）逐帧验收：入场 0→14 帧覆盖下落淡入全程
- **移动端按钮 1.5× 触屏放大（2026-12-04，用户定夺「太难点到」）**：缩放系数单一出处
  `UiStyle.BUTTON_SCALE`——操作按钮 225×78/28、叫主点数 138×72/30、「历史/牌堆」入口
  69×45·78×45/21、顶栏「更多」78 宽/21（高度受 bar 56 约束取 44、右缘避让 Web ⛶ 不动）、
  「更多」面板 225×66/22、结算按钮字号 24、共享弹层（设置/累计分/重连）经
  `UiStyle.button_for_branch` 分支放大；档案新字段 `entry_button_font/result_button_font`
  接线（桌面 capture/0），皇冠人类落点随入口行同步；桌面零改动。坑：Button 无
  `get_theme_font_size_override`（capture 中止致桌面还原全崩）→ 用 `get_theme_font_size`
- **中央牌堆生命周期（2026-12-04，用户需求「叠成一摞随发减少、剩底牌 8 张、拿底牌淡出」；
  两轮回调：初版摊开长条「太夸张」→ 纵向一摞「太厚」→ 定稿视觉薄牌薄摞）**：
  牌堆由 3 张示意背面改整副 84 张（[规1]）映射 10 张视觉薄牌——相邻张纵向错位
  = 牌宽 ÷ 9（整摞扇出厚度恰约一张牌宽、「很薄的几张纸」质感、x 居中、底边固定），
  逐拍自顶端减 4 张游戏牌厚度（换算零头进累加器），发完保留 8 张厚度（[规2] ≈
  1~2 张视觉薄牌）至
  discard_required（任意庄家）控制器触发 `DealAnimator.fade_deck()` 0.4s 整体淡出；
  牌堆 z 默认 0 凭树序只比桌面高一层（层级抬高遮挡叫主按钮——用户报告修正，
  test_trump_rank_picker_shows_all_ranks 断言树序低于面板）；
  发牌结束 `_finish_play` 区别于 `clear()`（不清牌堆，`_root` 保留）；快照恢复无牌堆
  （fade_deck 空操作），新局/退出 `clear()` 立即释放；test_kitty_preselected_after_flip
  补牌堆转交断言
- **牌堆斜二测改版（2026-12-08，用户需求「加一些斜向的透视；只有牌堆顶能看到花纹，
  其它牌都是盖在他下面的，只能看到侧面的厚度」+ 两轮纠偏「发牌方向反了 / 歪斜
  不自然，用斜二测画法」）**：中央牌堆由「DECK_VISUAL 张完整背面控件纵向扇出」
  改为 **DeckStackView 单控件整体自绘的斜二测薄摞**（`deal_animator.gd` 内嵌类：
  正面真形不旋转，厚度沿 45° 斜轴逐层错位）——顶面是唯一露花纹的牌背（复用
  `CardBackPattern` 子件，SIZE_NORMAL 基准与手牌背面同版式同密度），其余层只露
  沿斜轴错位的层板厚度（填充=牌背深蓝随深度压暗 + 亮蓝细线分界——初版米白「纸边」
  在牌背正下方显眼成白色区域，同日按用户口径改蓝系；桌面投影亦同日去除）；发牌逐拍
  **自顶端
  减层**（最底层贴桌恒定、顶面逐拍下沉，层数 setter 触发重绘并让顶面花纹随动——
  顶张淡出机制与 `_deck_backs` 控件数组废除，DECK_REMOVE_FADE 删除），发完保留
  DECK_KEEP_LAYERS 2 层薄摞至 fade_deck；z 序与树序约定不变（test_ui 牌堆树序/
  转交断言原样通过）；窗口化抓帧三态同位对比验收（收缩方向 = 底边固定顶面下沉，
  build/anim_capture/deck3_states.png，临时脚本不入库）
- **底牌入手改整组渐入直落选中位 + 真实控件驱动（2026-12-08，用户三轮定夺：
  「提前计算好底牌被选中后的位置，从上方渐入直接到达那个位置——不许先平齐再
  选中出去」→「**插入过程中就要与其它牌形成正确的遮挡关系**，不是进完再调」）**：
  `DealAnimator.play_cards_entry` **直接 tween 真实手牌控件**（`HandArea.card_widget`
  访问；z=42 换装容器与 `_deck_backs` 式隐藏-重渲链废除，`set_cards_visible` API
  移除）——控件树序即最终遮挡关系，下降全程与左右邻牌遮盖已正确；**选中态先行**
  （`select_cards(kitty, false)` 新参数：边框+集合+计数、不启动上浮 tween，运动由
  入场 tween 一站式接管）；终点解析式 = 平齐位 − 20% 牌高（`SELECT_LIFT_RATIO`），
  起点 = 终点上方 30% 牌高（KITTY_ENTRY_DROP），整组同时渐入（下落+淡入并行，
  发牌逐张下落仍为抓牌专属节奏）；test_ui_occlusion P4 断言同步改为「无换装容器 +
  动画牌树序=最终遮挡关系（右牌后绘于上）」；test_two_finger 补等 `_deal_active`
  清零（入手直接驱动真实控件后，固定 0.05s 停等在负载下不够收敛——批次四同款纪律）

- **牌堆锚底 + 全桌遮挡排查（2026-12-08，用户反馈「牌堆底留在牌桌中央而非牌堆顶，
  发完后底牌歪；所有 UI 检查正常游戏过程有无互相遮挡」）**：DeckStackView 改
  **底层牌心锚定主牌桌十字中心**（`bottom_center`，锚底不锚顶——整摞向右上伸展、
  发完薄摞恰好停在中央不再歪斜；test_ui 新增锚点断言）；全桌 z 阶梯梳理（阶梯
  全表见 game_table「层级约定」注释）后唯一真遮挡 = **拍卖期中央叫分文本
  BidCenterLabel**（z=0 场景件被运行时后挂的牌堆压住）→ tscn 提 z=1；其余同屏对
  均有显式 z（气泡 4/印章 5/弹层 10/动画牌 42/弹窗皇冠揭主 60）或时序错开
  （结算面板先隐藏再开局、出牌区在牌堆淡出后才有牌）
- **UI 遮挡回归套件（2026-12-08，用户要求「搭建全量 UI 遮挡冲突回归用例，桌面+移动
  端，每次 UI 调整都要跑，作为规范维护」）**：test_ui_occlusion.gd（4 用例，已入
  suite_registry 与 run_affected 表现层映射——**任何 UI 调整自动随 run_affected
  执行**）。三层：z 阶梯逐元素锁定（= game_table「层级约定」注释的机器守护形态）/
  七阶段同屏矩阵（发牌→拍卖→点数面板→揭主同屏→扣底→出牌→结算；桌面+手机各一遍；
  相对遮挡 + 矩形空间冲突 + 全屏 STOP 输入扫描 + 关键控件命中测试）/ 印章与共享
  弹窗档位锁。测试基建自持：有效 z 链式累加、先序 DFS 定同 z 绘制序、顶命中取
  (z, DFS) 最大；纪律同控制器（注入发牌后显式 _start_deal_animation 重播且先等旧
  协程走完——共用 active 标志会双重驱动；庄家取 3 使首叫轮=人类，杜绝散落 AI 叫分
  串场）。坑：Rect2 无 is_empty/offset；协程中途脚本错误静默中止剩余断言（框架
  弱点已在 TODO）
- **移动端顶栏主牌改角标 chip（2026-12-09，用户需求「手机端上方主牌不展示完整
  牌面，仅展示左上方花色+数字，边框保持四面弧形方框」；仅移动分支，桌面不动）**：
  CardWidget 新增 corner_chip 口径——牌面仅渲染角标内容两行（点数上/花色下、
  共用竖直中轴、各居半区水平居中，沿用角标字号），王无花色 → 单行「大王/小王」，
  边框维持圆角方框同 tokens；内容层按显示尺寸原生铺排（不走整卡等比缩放——
  BAR 档缩放的角标字太小），牌背/占位不适用。呈现差异归 InfoSurface 策略层：
  trump_corner_chip() 分支查询（桌面 false/手机 true）喂揭主链路——飞牌即 chip
  （飞行至落位版式连贯，落位经 adopt_trump_widget 增参切 chip）+ MobileTopBar
  .set_trump 重建路径同口径；桌面信息栏整卡牌面不变。坑：GDScript 三元表达式
  右值是无类型 Array、不能赋 Array[String]（refresh 中止遗留旧子件，改 append）；
  测试：chip 组件用例 + 手机落位断言改 chip 口径（含 set_trump 重建路径）+
  桌面整卡负断言，受影响 64/64 绿，窗口化抓帧双端验收（build/anim_capture/，
  脚本不入库）
