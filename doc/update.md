# 变更归档（doc/update.md）

> 本文档是全仓库**变更细节的归档**（文档分层的归档层，AGENTS.md §5）：按日期倒序记录每次改动的
> 做法与踩坑，**只追加、不改写**——读它是为了追溯「某次改动当时是怎么做的」。
> - **本文件不承载现行口径**：现行规范见 doc/coding.md，仍然生效的关键决策与用户定夺见
>   doc/决策记录.md，里程碑与实验数据见《三打哈-Godot工程计划.md》；与它们冲突时以上述文档为准。
> - 2026-11-18 起为强制规范（doc/coding.md §2，test_architecture 机器守护）：**代码注释只描述当前
>   行为与规则出处，禁止日期戳与变更记录**，这类内容一律迁入本文档（令牌 [史]）。
> - **查阅方式**：按日期分节（`## YYYY-MM-DD`），先 grep 关键词或日期定位行号，再按行段阅读，勿整篇读入。
> - 条目按日期倒序，新条目置顶；每条注明涉及的文件。

## 2026-12-30

- **叫主面板合并：花色与点数同屏点选 + 确认键（用户定夺「这样可以防止误选花色或点数」）**
  （`script/table/trump_rank_picker.gd`、`script/table/game_table.gd`、`script/table/mobile/layout.gd`、
  `script/ui_style.gd`、`script/table/card_widget.gd`、`test/test_ui.gd`、`test/test_ui_occlusion.gd`、
  `test/test_flow.gd`、`test/test_online.gd`、`doc/coding.md`、`doc/决策记录.md`、`static/ui-mockup.svg`、
  `AGENTS.md`、`README.md`、`TODO.md`；定夺见 [决3]）：
  - **面板**：`TrumpRankPicker` 重做——上行 4 花色符号（♠→♥→♣→♦，♥♦ 红字 `SUIT_RED` = 卡面红提亮适配
    深色钮底；四钮 `EXPAND_FILL` 等分整行、与点数网格同宽）→ 10 点数每行 5（5 7 8 9 10 / J Q K A 2）→
    底部【确认叫主】。点选只高亮、两项齐备确认键才可用（就绪 = 金字）、点确认才发
    `trump_confirmed(suit, rank)`
  - **金框实现**：主题原样式四态（normal/hover/pressed/disabled）建钮时各留一份基样式（`_base_styles`，
    覆写前留存），选中时在副本上 `set_border_width_all(2)` + `UiStyle.SELECTED_COLOR`；**线宽常驻在留空带内**
    （留空 = 半字号 + 线宽），选中只换边框可见性 → 按钮尺寸不随选中变化、布局不跳。按钮一律 `FOCUS_NONE`
    （焦点框会与金框叠画）。悬停/按下态同样带金框，选中标识不丢
  - **控制器**：删 `_pending_trump_suit` / `_pick_trump_suit`（半成品选择不再落控制器），`_show_trump_picker`
    直接弹面板，`_submit_human_trump(suit, rank)` 一步提交；叫主期底部操作条无按钮
  - **手机分支**：`MobileLayout.TRUMP_*` 取 ≈1.2×（字号 24 / 钮高 63 / 间距 8）而非 1.5×，并另设居中锚
    `TRUMP_PANEL_CENTER`(0.5, 0.535)。**几何事实（旧注释有误）**：手机丙面板锚 (0.4297, 0.144) 是左上角 →
    面板占 y 104~204（不是 54~154），中央空白带实为 204~566（高 362）；≈335 高的面板以屏幕正中 360 为锚
    顶进丙面板 ~40px，以空白带中点 385 为锚上下各留 ~13px。面板底部盖住提示行（文案居中、整段落在面板
    横向范围内，引导由面板标题承担）
  - **选中金单一出处**：新增 `UiStyle.SELECTED_COLOR`，`CardWidget.SELECTED_COLOR` 改为其别名（手牌选中与
    叫主金框同色）
  - **用例**（210→211）：`test_trump_rank_picker_shows_all_ranks` 改锁 4 花色一行 + 每行 5 + 10 点数（牌堆
    树序锁保留）；新增 `test_trump_picker_confirm_gates_submit`（点花色/点数均不提交、未选齐确认键禁用、
    金框唯一且改选迁移、提交 = 面板当前选中）；遮挡矩阵 P3 改为叫主面板三类按钮顶命中 + **空间冲突锁**
    （不压座位面板 / 不压手牌牌面 / 横向在主牌桌区域内，桌面手机双口径）；`test_ui_online_table` 叫主改走
    面板真实路径（点选 → 确认 → 服务器回放进扣底）
  - **复活 `test_ui_online_table`**（TODO 既有条目）：该用例一直在 760 行静默中止却被计为通过——`_until`
    的 lambda 里给局部变量 `table` 赋值，GDScript lambda **按值捕获**局部变量，赋值出不了 lambda，外层
    `table` 恒 null → 访问 `.engine` 报 SCRIPT ERROR、后续断言全部跳过。修法 = 持有者字典回写 + 按房间码
    取房。复活后首次真正运行暴露 6 条陈旧断言，逐条甄别：4 条（弹层锚点 ×4、回主菜单）是**时序伪象**——
    其它联机用例 `_cleanup_room()` 关房弹出的累计分窗无人关闭，残留 root 被本用例按名命中（确定回调指向
    已释放客户端）→ `_free_clients()` 末尾统一清理 `ScoresDialog*`；1 条（补位电脑名「电脑·丙」vs 实际
    「丙」）是**命名漂移**——`game_start` 消息带 `members` 但客户端只在 ROOM_STATE 广播时更新
    `room_state`，而 `start_game(fill_ai)` 后并无该广播，真实流程同样显示缺省名：属联机层既有缺陷，本次
    不动 net 层，用例锁现行行为并记 TODO 待定夺；最后 1 条是推进对局前未等发牌动画走完 → 动画协程中途
    重灌触发 `DealAnimator.play` 越界（[码5] 既有纪律），用例改为等 `_deal_active` 清零
  - 对照基线：改动前并行全量日志有 2 处 SCRIPT ERROR（上述静默中止 + `test_flow` 内 `DealAnimator.play`
    越界），改动后剩 1 处（test_flow 那处为既有问题，记 TODO）
  - 视觉验收：窗口模式截图（`build/anim_capture/trump_picker_{desktop,mobile}_{idle,selected}.png`，脚本
    放仓库外不入库）；字体子集重跑后字节一致（新文案均在 GB2312 内），字体无变更
  - 踩坑：① 截图脚本把 `_ai_delay_scale` 设为 0 会让 `_ai_timer.wait_time = 0`（Timer 报错且 timeout
    永不触发 → AI 卡死、拍卖被别家成庄），须用非零小值（UI 用例口径 0.014）；② 首轮按布局注释估的
    「手机中央空白 y 56~444」定尺寸，遮挡矩阵的空间冲突锁直接抓红——几何以探针实测为准

## 2026-12-23

- **叫分收尾：换校准表（600 局/格 + 单调拟合）+ 放手签抽接受对手加叫证据（用户授权「按照你认为
  有利的方向迭代」）**（`core/ai_bidding.gd`、`test/calibrate_bidding.gd`、`test/test_ai_policy.gd`、
  `doc/决策记录.md`、`doc/coding.md`、`doc/三打哈-Godot工程计划.md`；数据见 [划3]「叫分收尾」节）：
  - **放手只豁免 EV、不豁免证据**：`choose_bid` 的 `ambitious` 增加一条「带对手加叫证据的扫荡把握
    ≥ `SWEEP_GATE_P`」——跌破即回落为普通手（走 EV/特批路径及时收手），证据压不下去的碾压手才
    叫到 200。对照（下限 0.7 / 0.6 / 0.5）见 [划3]，取 0.7（扫荡特批同门槛）
  - **校准工具**（`calibrate_bidding.gd`）：`TRIALS_PER_CELL` 200→600（`ATTEMPT_CAP` 同比）、新增
    `_isotonic_nonincreasing`（池化相邻违反者的单调不增最小二乘拟合）——规则 9 同一手牌低叫分的
    结果恒不差，收益沿档位不增；输出原始均值表（`===TABLE===`）与拟合表（`===TABLE_SMOOTH===`），
    `BID_CALIB` 取拟合表。单轮 200 局/格的漂移复跑连续三轮出现相邻档错位（135 反复在正负间翻），
    是加约束的缘由
  - **换表**：旧表为三轮出牌迭代前口径，四桶列均值整体下移约 0.45。行为位：扫荡概率 <0.7 的强牌
    135 开叫由确定参与变噪声区 40%；第三桶 135 起不再开叫；长套无王手特批止步 140。全 AI 4000 局：
    主动坐庄 EV 由负转正（+0.04），全体庄家 EV −0.23→−0.04，200 成交 1.65%→0.28%
  - 用例：叫分断言按新表改写（strong10 噪声区两种结果各锁一个种子、mid_long 不开叫、long_suit
    止步 140）；`test_sweep_top_charge_lottery` 改「资格手对 180/200 加叫证据收手 vs 碾压手对 195
    仍叫满」，新增碾压手夹具 `_sweep_monster_fire`（四王 + ♥ 五连对，P=1.0 且余量极大，签抽命中，
    证据下把握仍 ≈0.89），前提全部自锁断言
  - 踩坑：① 探针伪造对手加叫证据时，座位数组下标 0 是本家——证据值放进下标 0 会被当成本家叫分
    而忽略，表现为「证据不生效」；② Godot 的 `seed` 是内置全局函数名，作函数形参名会报
    「Nil + int」解析错误（循环变量同名则无事）；③ 多行文本替换用脚本做整段匹配容易因不可见
    差异落空，改用编辑器式精确替换更稳；④ 20 分钟级的后台校准用 run_in_background 可跑完，
    不受前台 10 分钟上限约束

- **AI 四项迭代：陪王 / 主对轮喂分 / 单张主让牌 / 叫分 165+ 奔 200（用户需求四项）**（`core/ai_play.gd`、
  `core/ai_bidding.gd`、`test/calibrate_play.gd`、`test/test_ai_policy.gd`、`doc/决策记录.md`、
  `doc/三打哈-Godot工程计划.md`、`AGENTS.md`、`README.md`；数据见 [划3]「AI 四项迭代」节）：
  - **陪王**（`AiPlay._pick_lost_follow`，开关 `lost_keep_joker_on`）：必输轮跟牌原「优先无分牌」只看分值
    不看牌力，手里只剩王加分牌时把王当无分小牌先扔。现行按最小代价选牌：无分小牌 → 带分小牌 → 王压轴
    （与垫牌「王最末」同口径），单张与对子轮同用
  - **主牌对/拖拉机轮喂分收口**（`pair_feed_gate`，默认 2 不喂；1 仅证据口径；0 旧口径）：`teammate_may_beat`
    原只看「未见牌里是否存在更高对子」，而其后无主闲家 76% 在垫分、99.5% 无人能压。证据口径
    `_later_mate_may_hold_trump_pair`：之后的队友公示无主、或在主牌对/拖轮里出过散主（有对必跟对）即
    恒无主牌对；台架显示不喂仍优于证据口径（剩余「未被判定」的队友里能压的也只有 4%），取不喂
  - **主牌单牌轮前置位喂分门槛**（`yield_p_trump` 0.25）：`_mate_beat_prob` 在主牌单牌轮系统性偏低
    （估 0.2~0.3 的桶实测 81%~100% 有队友能压），原 0.55 的喂分门槛让无副对的前置位 84% 直接抢。现行
    无副对 → 0.25 让牌喂分（有对仍按 `pair_keep_p` 抢、无人能压照旧抢）；整局台架中性，按用户口径保留
  - **叫分**（`AiBidding.choose_bid` / `_gate_floor`）：① 扫荡特批改按**实际加叫档**（现最高 +5）的校准
    收益判定，不再按「剩余档最大 EV」——旧口径下顶档 165~200 各档全在 −2.0 下限之上，特批手一路爬到
    200；② 自 165 档起特批下限收到噪声区下沿 −0.6（`SWEEP_GATE_TIGHT_FROM` / `SWEEP_GATE_FLOOR_HIGH`），
    非放手手至多叫到 160；③ 取消「P≥0.985 恒放手」——模型 P 顶端饱和（P=1.0 的手约一成），资格档
    P≥0.97 统一按 `SWEEP_TOP_CHANCE` 签抽。效果：200 成交率 7.4%→1.65%，残余全部来自两只签抽命中的
    手相遇（「承诺不回退」为用户定夺，未动）
  - 校准漂移复跑 60 格满格，顶档列与四桶列均值见 [划3]；**未换表**（沿用「行为位为用户定夺，换表须
    确认」先例）
  - 探针做法：诊断脚本放仓库外临时目录，`Godot --headless --path . -s <绝对路径>` 直接跑（可解析全局
    类名、不污染仓库、不产 .uid）；「出牌与叫分无关」使 200 成交局的收益反事实可以精确算（同一副牌同一
    打法换成交价重算 `Scoring.compute_outcome`）
  - 踩坑：① 门面与纯模块的调用别混——`AiPolicy.choose_play(engine, seat)` 才收引擎，`AiPlay.choose_play`
    收解包后的数据；② 喂分后的无分垫牌受守门避让影响（队友垫过两张 ♥ 时改垫 ♣8），夹具期望值须按
    历史轮逐张核对；③ 台架变体「局数分歧 0」先怀疑开关没生效——本轮是决策变而胜负不翻的真实现象
  - 测试：新增四用例（陪王 / 主牌对轮喂分 / 之后队友主牌对推断 / 主牌单牌轮前置位喂分）；
    `test_defender_feed_gate_pair_and_kill` 的副R对喂分断言翻转为不喂（旧口径经 `pair_feed_gate = 0`
    复现）；叫分五条断言按新口径改写（strong19/loaded/long_suit 止步 160、未放手手不再凭特批叫满）；
    206→210 用例

- **push + 试玩站重部署（用户需求「push并部署」）**（`AGENTS.md`、`README.md`、`tool/push_api.py`（新建）、
  `.agents/skills/zsite-deploy/`（SKILL.md / gotchas.md / assets/probe_online.gd）、`doc/决策记录.md`）：
  - push：并行全量 206/206 后直连 `git push` 被重置（Empty reply），改走 Git Data API 逐字节复刻 4 个提交
    （30 个 blob → 4 tree → 4 commit → PATCH ref），tree/commit sha 全部与本地一致，远端 main = e74622e。
    流程封装为 `tool/push_api.py`（sha 校验铁律内置；无可推提交时友好退出、带参数只打印用法）
  - 部署：build-stage（Web + Server 双导出）→ 本地 check `{"status":"live","httpStatus":200}` → 导出的
    server.pck 用编辑器版 Godot `--main-pack` 直接加载并起服、探针建房 `PROBE_OK` → deploy 成功
    （deploymentId 2135563400616075264，版本 28，42.5MB）
  - 云端验收：健康 200 / `/debug` listening 两栈 true / wss Upgrade 101 / 全链路探针 `PROBE_OK`；昵称在线
    占用 A/B（同昵称同时在线被拒「该昵称已在其他设备登录」、掉线 8s 后复用成功）；浏览器实测主菜单 →
    单机对局（发牌/叫分/叫主/扣底/出牌，电脑跟牌）→ 联机菜单地址预填 → 新建房间 → 补电脑开局，
    服务端 AI 叫分 165 并出牌
  - **发现 ①（平台）**：`stay` 长连接探针三次复测均在 **300–307s 被切断**（5s 心跳照发），客户端 1s 内
    自动重连回原房间——与此前记录的「300s 超时只作用于空闲连接、400s+ 稳定」不符；本次未改联机层，
    疑似平台侧对活跃连接也计时。探针原先在重连后重复建房、误报 `PROBE_ERR 你已在房间中`，已改为记
    `PROBE_RECONNECTED` 并以 `PROBE_CUT_RECONNECTED`（exit 2）收尾；决策记录 §5「长连接」条改写为现状
  - **发现 ②（本机）**：`zsite-cli.sh check` 在 Windows 上打印结果后不退出（start.sh 子进程树未被杀净），
    check 包 `timeout` 并事后清理 13000/9080 残留；check 跑的是源码工程而非导出 pck，补了「编辑器版
    Godot `--main-pack` 加载 server.pck 验证导出物」的做法。均写入 skill gotchas
  - 踩坑：应用内浏览器面板在后台时不产帧（rAF 为 0），Godot Web 的主循环与计时器随之停摆——表现为
    「等待电脑出牌」长时间不动，截图会强制出帧、随即推进；不是站点问题。截图在改视口/加载过程中会
    拼接错位，等几秒重拍即可

- **闲家残局留牌：死门先垫 + 工具牌 + 10/K（用户需求「想办法跑一些庄家扫荡但有个别副牌的残局场景，
  尝试深化闲家互相根据出牌内容的留牌策略，提高捉到庄家副牌的概率」）**（`core/ai_play.gd`、
  `test/calibrate_endgame.gd`（新建）、`test/calibrate_play.gd`、`test/test_ai_policy.gd`、
  `doc/决策记录.md`、`doc/三打哈-Godot工程计划.md`）：
  - 残局台架 `calibrate_endgame.gd`（SceneTree -s 入口）：跑 2000 局完整 AI 对局，在轮次边界取首个达标
    快照（庄家领出、剩牌 ≤7、握现存最高主牌、仍有副牌；797 个），手牌 / 历史 / 无主公示序列化到
    `user://endgame_states.json` 缓存复用（`--refresh` 重抽）；各变体重放到终局（引擎同款校验、
    `Trick.settle` 结算、主牌轮未出主即公示无主），统计庄家副牌被捉张数 / 分值、闲家残局捉分、庄家失
    先手，同残局配对差 ±SE 与 z；上帝视角变体经 `AiPlay.oracle_banker_hand` 把庄家手牌交给垫牌排序量上限
  - 诊断先行：先按「庄家领出的副牌被放走」拆因——有人能压却没出 / 留牌时垫掉 / 本就无人能压，再按
    「快照可捉 × 庄家是否领出过该门 × 是否出过该门」拆花色信号（庄家没出过的门 90% 捉到、出过的门
    33%）；再加工具牌识别诊断（启发式保护键 vs 上帝视角键逐张分类），定位到漏保集中在「没人领过的
    花色」与「分牌工具」两类，10/K 规则由此而来
  - 生产规则（开关均默认开）：`dump_dead_suit_on` 死门先垫（`_dump_key_asc` 分牌比较之前、仅闲家）；
    `_keep_protect` 留牌保护键 = 工具牌（`tool_protect_on`）∪ 未缺门的 10/K（`point_keep_on`），门禁
    `keep_all_void_only`（复用 `choose_play` 的 all_defenders_void），命中键在比较器里排到一切副牌之后
    ——工具牌保护原在档位比较之后，那个位置上 10/K 规则零效果（K 本就在分牌末尾），前移后才生效
  - 数据与已否决清单见工程计划「残局留牌」节；叫分校准漂移复跑见同节
  - 用例 +4（死门先垫 / 捕获池 / 留牌保护四开关组合垫序与门禁 / 喂分口径不受影响），206/206 绿、
    smoke 通过
  - 踩坑：
    - JSON 读回数字全是浮点（座位号 2.0 查不到字典键 2）——`_normalize` 逐字段 int 还原；漏了不报错，
      只是推断全失效（死门收益从 +0.82 掉到 +0.01）
    - Edit 替换吃掉下一函数结尾 `return` 的一级缩进 → 解析错误；台架无输出曾误判为死循环，
      `--check-only` 一查即知——台架无输出先查解析
    - 台架脚本残留已删变体字段 → 启动即报错且不退出（SceneTree 未走到 quit）→ 台架命令一律加
      `timeout`；`_apply_variant` 读缺失键会报错但继续执行，诊断开关因此「粘」到后续变体——变体字段
      用 `v.get(k, 默认)`；拆分实验后核对「与基准逐位相同」的变体是否真在改变行为（一轮位掩码编码
      写错，「仅 10」两组实为空操作，险些下错结论）
    - Python 非原始三引号字符串里反斜杠 + 换行是续行（吞掉换行）——写含续行的 GDScript 用 Edit 工具或
      raw 字符串；GDScript 数组推导式内不能嵌 `%` 格式化；`Dictionary` / 无类型数组取值不能 `:=` 推断
    - 首版诊断把庄家领主牌赢的轮次算成「放走副牌」→ 改为按庄家实际领出中的副牌统计

## 2026-12-22

- **AI 单次甩牌上限 4 → 5 张（用户需求「AI单次甩牌上限修正为5张」）**（`core/ai_play.gd`、
  `test/test_ai_policy.gd`、`doc/决策记录.md`）：庄家 7.3 甩主牌的单次张数上限原为代码字面量 4，
  收成常量 `AiPlay.DUMP_CAP = 5`（领出 ⓪ 与注释同源）；引擎侧甩打本就不设上限（任意张主牌
  单牌），只动 AI 领出策略。用例改名 `test_banker_dump_capped_at_five`（6 张主牌 → 甩前 5 张
  + 常量断言）；决策记录 §1.4 同步。未上台架：只影响三家全无主且庄家余 ≥6 张主牌的残局，
  属观感口径

- **庄家藏强勾引只出数牌确认 100% 最大的牌（用户需求「修正 AI 出牌中的【先出略小的牌勾引闲家
  尝试垫分】策略，只能出 100% 明显最大的牌来尝试勾引，需要计算已经出过的牌，不要尝试赌运气」）**
  （`core/ai_play.gd`、`test/test_ai_policy.gd`、`test/calibrate_play.gd`、`doc/决策记录.md`）：
  - 病灶：庄家领出口径 ①「握大王对/四王 → 先出最高常主对勾引」不看已出过的牌——例如出正R对
    勾引时小王对若还没现身且恰在闲家手里，就被压掉丢了先手，属于赌闲家凑不齐更高对子
  - 修正：勾引领出前经 `_unseen_can_beat` 数牌——未现身牌（全副 − 历史 − 本手牌；底牌不可知
    按仍在计，保守）里不存在能压过该对子的对子才出；仍可能有更高对子则不赌，照常走后续领出
    口径（②弱主逼主 → ③逼空闯副 → ④早局闯副对 → ⑤最强组合，通常即领大王对本身）。同点对子
    先出者大（规则 3.1），只须排除严格更高的对子；开关 `safe_bait_on` 默认开（关 = 旧口径）
  - 勾引仍成立的机理不变：大王对藏在本家，闲家按「未现身的更高对子可能在队友手里」的宽松门槛
    垫分，实则无人能压
  - MC 台架（calibrate_play 变体组改为本实验，2000 局/变体同种子配对，配对差相对旧口径）：
不赌勾引（现行）庄胜 46.40% / 闲家期望 −0.056 vs 旧口径赌勾引 45.40% / −0.018，
    旧口径相对现行 **+0.0375±0.0080（z=4.7，显著利闲家）**——即无条件勾引净亏：赌输时
    白丢最高常主对又失先手；分歧仅 26 局（庄胜多 3 / 庄负多 23），触发少但翻转强。
    结论：不赌既是用户口径也是更强策略，`safe_bait_on` 默认开
  - 测试：test_banker_baits_from_permanent_pair 改写（小王对未现身 → 领大王对；小王现身一张 →
    正R对勾引；副R对在正R/小王各现身一张后勾引；开关关闭回旧口径；四王领拖不变），受影响 51/51 绿

- **闲家「队友明显更强时尽量下分」（用户需求「当闲家队友已经明显大于庄家牌力时，应该尽量下分」，
  分两种情况：① 队友在自己后面出牌，但很明显队友有更强的牌，如庄家出单张大王则表示另一张在
  其它闲家手里；② 队友已经出牌的牌力大于庄家出牌，此时应尽可能下分）**
  （`core/ai_play.gd`、`test/test_ai_policy.gd`、`test/calibrate_play.gd`、`doc/决策记录.md`）：
  - 病灶：队友赢轮时跟牌一律出最小牌力（`options[0]`），手里 ♥5/♥10 只下 ♥5；庄家领先时只有
    「未见牌里存在能压的牌」的松门槛（垫牌喂最大分、跟牌仍出最小）与让牌概率估计，没有基于
    数牌的确定性推断
  - 情况 2（`feed_mate_win_on`）：队友当前赢轮且胜局已定——庄家已出手（剩余出手者全是队友）、
    或庄家已无法压过队友的牌（`_banker_cannot_beat`：未见牌无一能压 / 庄家公示无主且主牌轮、
    缺领出花色、或门内顶张 A·AA / 主牌单牌轮未见的更高主牌全已知在闲家手中）→ 跟牌走
    `_pick_feed_follow` 出分最多的选项（分同取牌力小者，留大牌），胜局未定时照旧最小跟 +
    顶张压制
  - 情况 1（`mate_certain_feed_on`，`_mate_beat_certain` 数牌定位）：仅主牌单牌轮、庄家当前领先、
    我之后还有队友。能压庄家的未见**常主**只可能分布在 之后的队友 / 已出手的前置队友 / 庄家余牌
    三处（常主不扣底，底牌位置可直接排除）；`_known_defender_trumps` 标出已知在闲家手中的牌
    （庄家公示无主 → 全部常主；庄家曾单张领出常主 X → 另一张复本不在庄家余牌——用户口径
    「持对会领对子不拆单张」），已知牌不占庄家余牌名额；前置队友公示无主不占名额、否则按其
    持牌量计（= 我手牌数 − 1）。压制牌总数 > min(未定位牌数, 庄家余牌数) + 前置队友持牌数
    → 之后的队友必有持有。成立时：压不过 → 下最多的分；能压 → 压不过的选项里分最多者
    不少于骑分则让牌（赢张留手），否则骑分抢下。副牌轮 / 对子拖拉机轮 / 前置队友未公示无主的
    第二跟牌位仍走原让牌概率口径
  - `infer_single_lead_on`（庄家领出口径推断，**默认关闭**的可选加严）：庄家单张领出过非王
    主牌 → 王不在庄家余牌（AI 庄家弱主逼主的前提是无王、最强组合领出时单张是手中最大牌）；
    单张领出过王 → 比它大的王不在。对 AI 庄家是精确事实，但台架零增益（见下）且人类庄家
    藏王单领主牌可反向利用 → 不进生产默认，留开关供台架再试
  - 只算常主的理由：底牌 8 张不可知，副牌与主花色普通牌无法排除在底，确定性结论只能建立在
    「不扣底」的常主上；副牌轮另有杀主门槛（非末位 <10 分不杀）使「队友有杀牌 ≠ 会杀」
  - 踩坑：① 反例夹具手牌只给 2 张时，「庄家余牌 1 张装不下两张大王」被正确推断成必压——
    名额推断依赖手牌张数，反例须给真实张数并显式传 banker_cards；② 领出王的推断初版写成
    「王不在庄家余牌」，但最强组合分支单张领出大王时手里可能还留一张单张小王 → 收紧为
    「比领出王更大的王不在」；③ `led_joker_power` 初值 −1 曾让「未领过王」时全部王误判为
    已知在闲家手中——反例用例（庄家跟牌领先）抓出，补 `>= 0` 守卫
  - MC 台架（calibrate_play 变体组改为本实验四级叠加，2000 局/变体同种子配对，综合期望口径；
    配对期望差相对「全关」基准）：全关基准 庄胜 46.40% / 闲家期望 −0.048 → 仅情况 2
    45.55% / +0.0290±0.0076（**z=3.8 显著利闲家**，分歧 39 局：庄胜多 11 / 庄负多 28）→
    加情况 1 45.40% / +0.0295±0.0081（z=3.6；相对仅情况 2 +0.0005，中性）→ 再加领出口径
    推断 45.55% / +0.0295±0.0086（零增益）。级数深度不变（输局均级 1.88 / 胜局均级 1.54）。
    **生产默认 = 情况 2 + 情况 1（`feed_mate_win_on` / `mate_certain_feed_on` 开，
    `infer_single_lead_on` 关）**：情况 2 是收益主体；情况 1 按用户需求保留、无回归；
    领出口径推断留开关。300 局探针（各开关相对关闭时改变决策的次数）：情况 2 每局 0.45 次、
    情况 1 每局 0.12 次、领出口径推断每局 0.03 次
  - 叫分校准漂移复跑（60 格 × 200 局满格）：顶档列整体下移 ~0.2（方向与本次改动一致），
    但逐格非单调跳动 ±0.5~1.8，换表会动顶档行为位（argmax 135→140、130/135 掉入噪声区、
    200 跌破特批下限）→ **未换表**，数据与建议归工程计划「队友明显更强时尽量下分 +
    校准漂移复跑」节，换表待用户定夺
  - 测试：test_ai_policy +4（情况 2 跟牌下最多分 / 情况 1 数牌定位正反例与开关 /
    `_known_defender_trumps` 情报源与领出王收紧 / `_pick_feed_follow` 选牌），受影响套件 51/51 绿

## 2026-12-15

- **文档分层重构：AGENTS.md 瘦身 + 决策记录独立 + update.md 定位为归档**（`AGENTS.md`、
  `doc/决策记录.md` 新建、`doc/update.md`、`test/test_architecture.gd`、`doc/coding.md`、
  `doc/重构规范.md`、`README.md`；用户需求「agents 里不要保留一些更新记录，把关键记录与决策
  独立文档，而更新细节用归档文档记录，不要全都放在一起——最终目的是分层提供给 AI，降低上下文
  消耗」）：
  - 新建 `doc/决策记录.md`：仍然生效的关键决策与用户定夺的单一出口，按领域分节——§1 AI 策略 /
    §2 联机 / §3 牌桌表现层 / §4 工程与协作 / §5 部署与试玩站；只写「结论 + 理由 + 出处」，决策
    被推翻时原地改写；表现层节附「已被否决或替换的方案」清单。内容提炼自 AGENTS.md 原 §6，
    阈值已对照 `core/ai_bidding.gd`、`core/ai_play.gd` 现值核过
  - AGENTS.md 453 行 48.5KB → 197 行 18.5KB：删去原 §1「已完成」的日期流水（里程碑状态改为一行
    带过）与原 §6 的全部更新记录类条目——牌桌表现层批次一~四、依赖注入重构、揭主飞牌落籍、
    整卡等比缩放、AI 代打、按钮 1.5×、中央牌堆生命周期/斜二测改版/锚底、遮挡回归套件、角标
    chip 等。这些条目的现行做法本就由 doc/coding.md §4 完整承载、过程细节在本文件对应日期
    条目，未另存原文（需要逐字原文时查本条目所在提交的父提交）；§6 收敛为四行硬约束 + 指针
  - AGENTS.md §5 改题「文档分层与同步要求」：新增「文档分层」表（常驻 / 按需 / 归档三层，何时读
    哪份）与「内容归属」规则（规则→规范文档、决策→决策记录、细节→本文件）；文档同步表随之调整
    （AGENTS.md 行不再含「AI 策略描述」，新增决策记录行）；§4 推送流程补 quotePath 一条
    （原只记在本文件 2026-11-20 经验条目）
  - update.md：头注重写为归档定位（只追加不改写、不承载现行口径、grep 定位分段读），正文未动
  - 令牌注册表新增 `[决N]` → doc/决策记录.md：`test_doc_tokens_valid` 的注册表与正则同步（注册表
    单一事实源仍在 AGENTS.md §5）；coding.md §2 令牌清单同步，§3「脚本」补两条此前只记在本文件
    的坑（GDScript 三元表达式右值无类型 Array、Button 无 get_theme_font_size_override）
  - 重构规范 §8、README 文档清单同步；仅文档与测试注册表改动，无行为变化

## 2026-12-11

- **垫牌主牌组王最末（用户纠正「当主牌 R 是 10 或 K 时，闲家手中大小王的优先级
  要比 10、K 更高」）**（`core/ai_play.gd`、`test/test_ai_policy.gd`）：
  - 病灶：`_dump_key_asc` 非喂分主牌组按点数升序——大小王 0 分，排在带分主牌
    （10/K）之前被先垫；R=10/K 时整门 10/K 皆常主（8 张副R/正R 各 10 分），
    AI 被迫垫主时系统性地先甩王、捂着带分常主
  - 纠正：非喂分被迫垫主时王排最末（绝对赢张：唯一压得住一切杀/逼牌，赢轮还能
    收全场喂分）——垫序 = 无分小主 → 5 分主 → 10 分主（K/10）→ 王；
    喂分口径不变（带分主牌先喂、王仍最末）；mate_void 降档路径不受影响
    （王从不降档，该口径本就王优先）；build_exhaust_play 补牌同款排序自动生效
  - 测试：test_ai_policy +1（R=10 副R 场景垫序、R≠10/K 主花色 K、喂分口径、
    mate_void 口径四断言）；suite 42/42、受影响门槛 47/47 绿

- **闲家单牌轮让牌/抢权策略（用户需求「不管什么情况，庄家出单牌时第一个闲家都
  尝试用大牌接下，牌力浪费且让其它闲家失去接牌甩副牌对子的机会，负期望」）**
  （`core/ai_play.gd`、`test/test_ai_policy.gd`、`test/calibrate_play.gd`）：
  - 跟牌能压过庄家当前牌时不再无条件最小牌力抢下——分够大（≥10）/ 末家全信息 /
    对子拖拉机轮 / 庄家本家照旧抢下；单牌轮前置位新增 `_mate_beat_prob` 超几何
    估计（未见压制牌 = 同类更高单牌 + 未现身主牌杀；公示无主/历史缺门队友按人数
    折减；底牌死牌与庄家剩牌摊薄抽样，P = 1 − Π(N−k−i)/(N−i)）。阈值三档：
    持副牌对子 pair_keep_p 0.70（先手价值 = 下轮领对）> 喂分 yield_p 0.55
    （分牌可能被庄家收走）> 纯让位 yield_p_junk 0.35（最坏只丢先手）；让牌出
    同型压不过的小牌（`_pick_yield_follow`，分牌优先喂进队友赢轮、无分垫最小）
  - 必胜跟牌骑分 `_pick_winning_grab`：闲家压庄家后必胜（队友不压己方胜牌、庄家
    已出手）→ 含分选项优先骑分（5/10/K 随稳赢轮落袋）；庄家压闲家仍可能被后位
    闲家反压（骑分 = 送分）→ 保持最小牌力
  - 闲家末位杀主门槛细化：桌面 ≥5 分才杀（旧口径末位必杀），零分轮不空耗主牌；
    持副对例外可杀主夺先手下轮领对（kill_pair_lead_on）
  - 开关组 follow_yield_on / yield_p / yield_p_junk / pair_keep_p / point_ride_on /
    kill_pair_lead_on 供台架消融；MC 探针：让牌判定 ~0.7 次/局（AI 庄家少领低
    单牌，多领对/拖/顶张），判定内让牌占 12.6%（300 局：判定 223、让牌 28）
  - MC 台架（2000 局/变体同种子配对）：机制消融 +0.0015~+0.0035（z 0.4~0.9）、
    阈值扫描 uniform0.55 / junk0.35 / junk0.25 = +0.0025 / +0.0045 / +0.0035
    （z 0.7~1.0）——噪声级偏正向、无回归，定档 0.55/0.35/0.70；机制主要面向
    人类庄家/真实对手的单牌试探习惯
  - 测试：test_ai_policy +8（让牌喂分/纯让位/探主让牌/≥10 稳收/末家骑分/对子抬阈/
    杀主门槛四态/_mate_beat_prob 边界/骑分开关），并行全量 197/197 绿

## 2026-12-10

- **主牌轮对子优先扩及主花色普通对（规则修订 + 引擎/AI 同步）**
  （`core/follow_rule.gd`、`core/ai_play.gd`、`doc/三打哈规则.md` §7.2、
  `test/test_follow.gd`、`test/test_ai_policy.gd`；用户报告「庄家出主牌拖拉机，
  闲家有主花色对 + 副R对两对不成拖，却可以只垫副R对 + 2 单张、留住主花色对，
  期望两对都要垫上」）：
  - 定位：非引擎 bug——恰 4 张主牌时「主牌打尽」本就强制两对全出（非法候选被
    MUST_EXHAUST_TRUMP 拒绝）；主牌**多于**领出张数时 AI 按旧文档「常主对优先、
    主花色普通对不强制优先」出 副R对 + 2 散主（合法但与用户预期/common 规则
    「无拖有对跟对」不符），分歧在规则口径本身
  - 修订：主牌轮对子优先与副牌轮 S 对子优先同口径——对子池 = 类内全部对子，
    须选出对子数 = min(⌊领出张数/2⌋，池中对子数)；「常主对先于主花色普通对」
    仅约束挑选顺序，校验只看对子数；规则文档废止原豁免条款（留修订注记）
  - 实现：`FollowRule._pair_priority_ok` 去掉 permanent_only 分歧（主副同口径，
    判据 `count_identity_pairs(play) ≥ required_pair_count`）；原因枚举
    PERMANENT_PAIR_PRIORITY → PAIR_PRIORITY（文案「对子必须优先选出」）；
    `AiPlay.build_exhaust_play` 对子挑选改 常主对先（牌力升序）→ 其余对子
    （牌力升序）→ 散张补位
  - 测试：test_follow +1（副R对+2散主留住主花色对 → PAIR_PRIORITY 非法、两对
    全出合法、仅一对主牌对时 required 已满足合法；既有「拆大王对」断言改新枚举）；
    test_ai_policy +1（AI 两对全跟出 + 引擎校验互检）；189 用例全绿

- **叫分模型重锚：集中手对子加分 + 闯底补对 + 全档位校准**
  （`core/ai_bidding.gd`、`test/calibrate_bidding.gd`、`test/test_ai_policy.gd`；
  用户需求「①单张多的花色估算闯底命中对子概率并更新扫荡概率；②单张多潜在副牌
  少的集中手对子分值应提升；③校准表覆盖 130~200 每 5 分档不留空缺」）：
  - hand_strength：普通花色张数最多者为主攻门，潜在副牌 = 手牌 − 主攻门 − 王 −
    其余门的 2；主攻门 ≥6 且潜在副牌 ≤8 的集中手该门对子 +10（散配 +6 不变）
  - sweep_prob：闯底补对——真主类单张的价值对 mate 落底 8 张命中期望
    （8/unseen 边际 × 对手加叫证据的主池余量折扣）按 CTRL_PER_PAIR 并入控制系数
    （只计成对不外推拖）；1200 手探针 P 分布上移：mean 0.68→0.73、≥0.985 占
    4.9%→9%、≥0.92 占 13%→22%
  - 校准全档位化：工具扩到 130 底叫 + 135~200 每 5 分档（60 格 × 200 局），
    并修复 total_target 旧公式少算 130 行三格（旧 4200 局目标下 130 行罕见桶可能
    不满即停）；换新 BID_CALIB（15 行）+ choose_bid 全档扫描 argmax（不再只测
    5 档）；新表顶档整体回升（135 +0.54 转正、200 −1.41 回特批下限上、165+ 仍负）
  - 行为对照（800 局同种子探针）：150+ 成交率 20.8%→30.0%、200 成交率 1.4%→6.8%
    （争叫 200 庄胜率 15%，显著差于校准的无争叫 38.5%——特批循 EV 上顶依赖
    无条件校准值的已知局限；130/135 占比 63.5%→47.9%）；调参口径见工程计划
    「叫分模型重锚」节
  - 测试重钉：强牌开叫 135 转确定性参与、140 噪声区两可、中等牌收紧为放弃；
    strong19 @195 改叫满；放手签抽用例改「证据压力下区分」口径（放手承诺不回退
    vs 未中手被证据压回，无证据两手续共用特批通道）；long_suit 强度注释 49→65；
    工具产出追加 BID_CALIB 直贴段；187 用例全绿 + smoke 通过（既有 test_two_finger
    偶发 flake 与本次无关——干净 main 同样 1/4 复现）

- **AI 叫分新增「冲顶放手」签抽（顶分不再纯 EV 驱动）**
  （`core/ai_bidding.gd`、`test/test_ai_policy.gd`；用户需求「再略微提高 AI 顶分的
  概率，而不是完全根据期望值叫分」）：
  - 根因：对手加叫证据逐轮压低扫荡概率，≥0.985 的「无视 EV 放手」路径在拍卖中段
    即被打断——200 档实际绝迹（800 局同种子探针成交率 0%，尽管固有 P≥0.985 的
    手占 4.9%）
  - 机制：`_hand_lottery` 手牌身份签抽（牌值键含副号集合哈希 → [0,1)，同一手牌
    整场拍卖判定一致）+ 常量组 `SWEEP_TOP_P=0.97`（资格档与 180 上探档同档）/
    `SWEEP_TOP_CHANCE=0.35`：固有（无证据）P≥0.985 恒放手、P∈[0.97,0.985) 签抽
    放手——放手后无视 EV 与对手加叫证据一路 +5 叫满（承诺不回退）；未放手的手
    EV/上限/特批路径零改动，仍按带证据概率及时更新
  - 效果（800 局全 AI 探针前后对照）：200 成交率 **0%→1.4%**（庄家胜率 9%，刻意
    赌性）；185 档 0.5%→1.0%（放手手赢下对手封顶 180 的竞叫）；150+ 总成交率
    20.1%→20.8% 基本不动；调参口径与机理详见工程计划「叫分冲顶放手签抽」节
  - 测试：新增 `test_sweep_top_charge_lottery`（同结构两手签抽一中一未中，档位与
    签抽前提自锁断言；命中手 195 起放手叫满 + 对手 200 加叫证据不回退 vs 未中手
    越档放弃 + 证据压回即收手的对照）；`test_sweep_bid_cap_follows_prob` 满灌长主手
    「对 200 加叫证据亦被压至特批门槛之下 → 放弃」断言改「恒放手叫满」口径；
    186→187 用例全绿（受影响 37/37 + 并行 8 分片 187/187 + smoke 通过）

## 2026-12-09

- **移动端顶栏主牌改角标 chip（仅移动分支，桌面整卡不变）**
  （`script/table/card_widget.gd`、`info_surface.gd`、`trump_reveal.gd`、
  `game_table.gd`、`mobile/top_bar.gd`、`test/test_components.gd`、
  `test/test_ui.gd`；用户需求「手机端上方主牌不展示完整牌面，仅展示牌面左上方
  那部分花色+数字，边框保持四面弧形的方框」）：
  - CardWidget 新增 corner_chip 属性（setter 即刷）：chip 版式仅渲染角标内容
    ——点数+花色两行（点数上/花色下、共用竖直中轴、各居半区水平居中，沿用
    角标字号与红黑着色），王无花色 → 单行「大王/小王」；边框维持圆角方框
    （与整卡同 tokens）；内容层按显示尺寸原生铺排，不走整卡等比缩放
    （BAR 档整卡缩放的角标字太小）；牌背/占位不适用
  - 呈现差异归 InfoSurface 策略层：新增 trump_corner_chip() 分支查询（桌面
    false/手机 true）；揭主链路 play(...corner_chip)（手机飞牌即 chip，飞行至
    落位版式连贯、零内容跳变）→ adopt_trump_widget 增 corner_chip 参数落籍切
    chip；MobileTopBar.set_trump 重建路径（重连快照/守卫重渲）同口径；
    桌面 set_trump_widget/信息栏整卡不动
  - 坑：GDScript 三元表达式右值为无类型 Array，不能赋给 Array[String] 变量
    （refresh 在 chip 分支入口中止、遗留旧子件——已改 append 写法）；test_ui
    旧断言「落籍内容层等比 0.5」随手机口径改 chip 语义（内容层 ONE + 仅两行）
  - 测试：新增 test_card_widget_corner_chip（两行/王单行/牌背不适用/_card_labels
    过滤待删子件）；test_mobile_trump_reveal_lands_bar_slot 断言改 chip 口径
    （飞牌 chip、内容层 ONE、仅两行、set_trump 重建同口径）；桌面落位用例补
    「仍整卡牌面」负断言；受影响 64/64 绿 + smoke 通过 + 窗口化抓帧双端验收
    （build/anim_capture/mobile_trump_chip.png、desktop_trump_card.png，脚本不入库）

- **mate_void 垫牌不再误垫主牌大分牌（仅闲家降档 + 大分牌压轴）**
  （`core/ai_play.gd`、`test/test_ai_policy.gd`；用户报告「主牌打 K，闲家出副牌时
  缺门一方会尝试垫主牌里的 K，期望垫其它副牌或小主牌，不应直接垫这么大的
  分牌」）：
  - 根因：mate_void 降档把带分主牌（5/10/K）整体排进「零损失」tier 1，主牌
    大分牌抢在真实副牌的分牌之前被垫；且降档对庄家同样生效（闲家无主公示时
    庄家主牌恰是必胜赢张，降档方向反了）
  - 修复：降档仅闲家生效（`mate_void and for_defender`）；降档主牌独立档排
    真实副牌之后——5 分小主牌随无分组先垫（保留 2026-11-18「主5 先出」口径），
    10 分大分牌 K/10 压轴；`_dump_tier` 增 no_trump 参数（无主 5 分视同无分，
    档位判定与比较口径一致）；`_dump_key_asc` 档位门改为非喂分的全部 at==0 牌
  - 回归用例 test_mate_void_dump_keeps_big_trumps（闲家垫序=其它副牌→小主牌→
    ♠K 压轴；庄家垫的全是副牌）；旧用例 test_defender_mate_void_demotes_trump_points
    补 for_defender=true 传参（主5 先出口径保留）

## 2026-12-08

- **中央牌堆改斜二测薄摞（顶面唯一露花纹）**
  （`script/table/deal_animator.gd`；用户需求「加一些斜向的透视，牌堆的牌之间
  不要能看到花纹，只有牌堆顶能看到，其它牌都是盖在他下面的，只能看到侧面的
  厚度」；初版两处被同日纠偏：锚定顶面致收缩读作「从下往上」——应为底层贴桌
  恒定、自顶端减层；整摞 −4° 微倾不自然——改斜二测画法）：
  - 牌堆由 DECK_VISUAL 张完整背面 CardWidget 纵向扇出，改为 `DeckStackView`
    单控件整体自绘的斜二测薄摞：正面真形不旋转，厚度沿 45° 斜轴逐层错位；
    顶面 = 唯一露花纹的牌背（复用 `CardBackPattern` 子件，SIZE_NORMAL 基准与
    手牌背面同版式同密度），其余层只露沿斜轴错位的纸边厚度（纸边色随深度
    压暗 + 桌面双层软投影）
  - 发牌逐拍自顶端减层（最底层贴桌恒定、顶面逐拍下沉；层数 setter 触发重绘
    并让顶面花纹随动），顶张淡出机制废除（DECK_REMOVE_FADE 删除），发完保留
    DECK_KEEP_LAYERS 2 层薄摞至 fade_deck；`_deck_backs` 控件数组退役为
    `_deck_layers` 整数
- **底牌入手改原地整组淡入（区别发牌抓牌）**
  （`script/table/deal_animator.gd`、`script/table/game_table.gd`；用户需求
  「底牌进入手牌的动画要区别抓牌动画——底牌入手后默认选中、终点位置不同；
  所有入手效果应是淡入不是淡出」；初版复用发牌下落入场，半透明牌自手牌上方
  飘落压在已有牌上，观感近「淡出」）：
  - `play_cards_entry` 由复用发牌「自测量位上方 70% 牌高下落 + 淡入错峰逐拍
    飞入」改为各牌最终位原地整组同时淡入（KITTY_FADE_DUR 0.3s；无下落起点、
    无逐拍错峰）；选中态自淡入即呈现（动画牌 `selected=true` 不变）
  - 发牌抓牌路径不变（逐张下落 + 淡入 stagger 仍为抓牌专属节奏）
- **牌堆锚底 + 全桌 z 阶梯遮挡排查**
  （`script/table/deal_animator.gd`、`scene/table/game_table.tscn`、
  `script/table/game_table.gd`、`test/test_ui.gd`；用户反馈「牌堆效果不错，但
  牌堆底要留在牌桌中央而不是牌堆顶，发完牌之后底牌看起来是歪的；所有 UI 重新
  检查有没有可能在正常游戏过程中互相遮挡」）：
  - 牌堆改**底层牌心锚定主牌桌十字中心**（`DeckStackView.bottom_center`，
    锚底不锚顶：整摞自中央向右上伸展、发完的底牌薄摞恰好停在中央，歪斜感
    消除；此前画布几何中心对桌心，薄摞停在中心偏左下且顶面斜叠显歪）；
    test_ui 新增锚点断言（牌堆 position + bottom_center 距十字中心 < 0.5px）
  - 遮挡排查（z 阶梯全表落 game_table「层级约定」注释）：唯一真遮挡 =
    **拍卖期中央叫分文本 BidCenterLabel**——z=0 场景件、矩形罩住十字中心，
    被运行时后挂的牌堆压住 → tscn 提 z_index=1；其余同屏对皆有显式 z
    （叫分气泡 4/无主印章 5/历史牌堆弹层 10/动画牌 42/弹窗·皇冠·揭主 60）
    或时序天然错开（结算面板先隐藏再开新局、出牌区在牌堆淡出后才有牌、
    ToastLabel 几何不与牌堆相交）
- **发牌节拍 TICK 0.2s → 0.15s**
  （`script/table/deal_animator.gd`；用户要求「发牌 tick 调整到 0.15s 看看」）：
  - TICK 0.2 → 0.15（发牌全程 19 张 ≈ 3.6s → 2.7s）；ENTRY_DUR 同步
    0.18 → 0.13（保持 ≤ TICK、落定后下一张才起跳的约束）；真实速度逐帧
    验收每帧恰增一张、无半空重叠
- **牌堆去桌面投影**
  （`script/table/deal_animator.gd`；用户要求「去掉牌堆的牌周围的阴影」）：
  DeckStackView 删除双层软投影绘制与画布投影留白（MARGIN 常量删除），层板 /
  花纹 / 锚底不变（position 以 bottom_center 对齐，屏幕位置不变）
- **底牌入手改整组渐入直落选中位**
  （`script/table/deal_animator.gd`、`script/table/game_table.gd`；用户需求
  「提前计算好底牌被选中后的位置，让底牌从上方渐入直接到达那个位置，而不是先和
  所有手牌平齐，再重新选中出去」；当日初版整组原地淡入落**平齐位**，动画结束
  重渲后跳上选中上浮位，正是用户描述的「先平齐再选中出去」跳变）：
  - 控制器调用次序对调：`_start_kitty_entry`（平齐位测量 + 隐藏真实控件）先于
    `select_cards`——选中上浮只发生在已隐藏的真实控件上
  - 动画牌终点解析式直落**选中位** = 平齐位 − 20% 牌高（SELECT_LIFT_RATIO），
    自选中位上方 30% 牌高（KITTY_ENTRY_DROP 新常量）整组同时下落渐入
    （TRANS_CUBIC/EASE_OUT + 淡入并行）；终点与重渲后的选中布局逐像素一致
- **底牌入手改直接驱动真实手牌控件（插入途中遮挡即正确）**
  （`script/table/deal_animator.gd`、`script/table/hand_area.gd`、
  `script/table/game_table.gd`、`test/test_ui_occlusion.gd`、`test/test_ui.gd`；
  用户需求「插入过程中就要与其它牌形成正确的遮挡关系，而不是完全进入之后再
  调整遮挡」）：
  - `play_cards_entry` 不再建 z=42 换装容器（动画牌整批盖住手牌、落定重渲才修正
    遮挡），改为直接 tween 真实手牌控件——树序即最终遮挡关系；`HandArea` 新增
    `card_widget` 访问器、`select_cards(cards, animate_lift := false)`（选中态先行、
    不启动上浮 tween），`set_cards_visible` API 移除（唯一调用方消失）
  - 控制器 `_start_kitty_entry` 选中先行（原「选中后置」次序废除——真实控件被
    动画后，选中只差边框、运动全由入场接管）
  - 遮挡回归套件 P4 断言改「无换装容器 + 底牌动画牌树序=最终遮挡关系」；
    test_two_finger 补等 `_deal_active` 清零（固定停等在负载下不足）
- **牌堆层板去米白改蓝系**
  （`script/table/deal_animator.gd`；用户问「牌堆底部为什么有一小块显眼的白色
  区域，牌背应该没有白色区域的」——初版层板用米白「纸边色」（0.93,0.91,0.85），
  在牌背正下方累积成高亮楔形、读作牌背渲染出了白色）：
  - 层板填充改牌背深蓝随深度压暗（DEPTH_DARKEN 0.035→0.045，越深越暗 = 厚度
    阴影），层间以亮蓝细线分界（SLAB_BORDER 新常量）——整摞蓝色系无白色侧面，
    底部近白像素统计 263→0

- **新增 UI 遮挡冲突回归套件（test/test_ui_occlusion.gd，4 用例；桌面+手机全量）**
  （`test/test_ui_occlusion.gd`、`test/suite_registry.gd`、`test/run_affected.sh`、
  `doc/coding.md` §5；用户要求「搭建全量 UI 遮挡冲突的回归用例，包括桌面端与
  移动端，每次如果有 UI 调整都要跑此用例，作为规范维护」）：
  - 三层检查：z 阶梯逐元素断言（game_table「层级约定」注释的机器守护形态）+
    七阶段同屏矩阵（发牌→拍卖→点数面板→揭主同屏→扣底→出牌→结算；桌面/手机
    双口径：相对遮挡、矩形空间冲突、全屏 STOP 输入扫描、关键控件命中测试）+
    无主印章 z=5 与共享弹窗 z=60 档位锁
  - run_affected.sh 表现层映射追加本套件（UI 调整自动执行）；coding.md §5 新增
    「UI 遮挡回归」小节（规范、自建基建、测试纪律与已知基建坑）
  - 矩阵口径：注入发牌后显式 `_start_deal_animation()` 重播（注入只重置引擎，
    _ready 自开局已在 spawn 口径播过；重播前须等旧协程走完——共用 active 标志
    会双重驱动）；庄家取 3 使首叫轮=人类（auction 按 (dealer+1)%4 轮转），
    人工四连叫分同帧提交，杜绝散落 AI 叫分串场

## 2026-12-04

- **发牌动画改 stagger 入场（下落 + 淡入）**
  （`script/table/deal_animator.gd`；用户需求「每一张牌依次从上方出现，fade +
  stagger 进入手牌对应位置，后续不变」；初版起点 20% 牌高，用户反馈「高度还
  差点」后调至 70%）：
  - 逐拍发牌由「汇聚槽原地淡入」改为「自槽位上方 70% 牌高处下落 + 淡入并行
    tween（TRANS_CUBIC/EASE_OUT，ENTRY_DUR 0.18s ≤ TICK 0.2s——落定后下一张
    才起跳，错峰即 stagger）」；原 LAND_FADE 常量删除，`_clump_slots` 由只写
    不读变为入场落点对号依据
  - 收拢/展开及后续流程不变；浏览器连拍验收逐帧可见半透明 + 高于行基线的
    入场中间帧，发牌结束后整屏布局正常
- **底牌入手 stagger 入场 + 出牌上滑离手**
  （`script/table/deal_animator.gd`、`script/table/hand_area.gd`、
  `script/table/game_table.gd`；用户需求「底牌入手动画用相同方式，其余手牌
  先瞬间归最终位，8 张底牌同款进入」「出牌用更短动画上滑出去增强手感」）：
  - 入场机制抽单张 `_enter_card`（发牌/底牌共用单一事实源）；新增
    `DealAnimator.play_cards_entry`：控制器整排重渲后底牌真实控件隐藏
    （`HandArea.set_cards_visible`），8 张自测量位上方 70% 牌高错峰飞入，
    动画牌同预选态零跳变；期间复用 `_deal_active` 挂起 `_render_hand`，
    结束回调重渲收敛
  - 选中上浮缓动（用户纠偏：上条「选出牌上滑」实指**选中牌的上提过程要
    动画**，而非出牌淡出——误实现的出牌幽灵牌淡出整体撤除）：选中上浮/落下
    走 0.12s 短促缓动（`HandArea._animate_lift`，TRANS_CUBIC/EASE_OUT），
    快速连点先杀旧 tween 自当前高度续动；`capture_rects` 快照 API 随撤
  - test_mobile_play_interaction_flow 手牌计数补等 `_deal_active` 清零
    （渲染挂起点复用所致的时序适配）；窗口化抓帧工具逐帧验收底牌入场
    （0→14 帧覆盖下落淡入全程）
- **移动端按钮整体 1.5× 触屏放大**
  （`script/ui_style.gd`、`script/table/mobile/layout.gd`、`script/table/layout_profile.gd`、
  `script/table/{trump_rank_picker,pile_viewer,game_table}.gd`、`script/table/mobile/{top_bar,more_panel}.gd`、
  `script/menu/{settings_dialog,scores_dialog,reconnect_overlay}.gd`；用户需求「移动端按钮
  整体放大 1.5 倍，当前太难点到了」）：
  - 缩放系数单一出处 `UiStyle.BUTTON_SCALE = 1.5`：操作按钮 225×78/28、叫主点数
    138×72/30、「历史/牌堆」入口 69×45·78×45/21、顶栏「更多」78 宽/21（高度受 bar
    56 约束取 44）、「更多」面板按钮 225×66/22 与 × 60×48/27、结算按钮字号 24；
    共享弹层（设置/累计分/重连）走 `UiStyle.button_for_branch` 分支放大；桌面零改动
  - 档案加字段接线：`entry_button_font/result_button_font`（桌面 capture/0、手机
    21/24）；皇冠人类落点随入口行 1.5× 同步（0.146, 0.7188）；test_components
    档案数值锁补手机三字段断言；test_mobile_layout_mode 入口按钮位断言换新值
  - 坑：Godot 4 Button 无 `get_theme_font_size_override`（capture 中止致 `_desktop_profile`
    为 Nil、桌面还原全崩）——改用 `get_theme_font_size`（有覆盖时即覆盖值）；
    架构守护拦下两处注释日期戳，按规范去戳（用户定夺记录归 [史]）；
    窗口化抓帧验收手机分支三态（叫分条/扣底条/点数面板）按钮放大生效
- **中央牌堆生命周期（摊开 → 逐拍减 → 剩 8 张 → 拿底牌淡出）**
  （`script/table/deal_animator.gd`、`script/table/game_table.gd`；用户需求「发牌时
  中间的牌堆先摊成一条长方形，随发牌慢慢减少，直至留下最后 8 张厚度的牌堆，
  庄家叫主后拿到底牌过程中淡出消失」）：
  - 牌堆由 3 张示意背面改为整副 84 张背面（[规1]）：开局自中央错位小堆摊开成
    长条（0.35s，步距随屏宽 clamp 居中对称），逐拍从两端对称减 4 张厚度（四家
    各 1 张，边张 0.15s 快速淡出），发完保留底牌 8 张厚度（[规2]）在场
  - 发牌结束 `_finish_play`（新，区别于 `clear()`）只清手牌过渡控件、牌堆与
    `_root` 保留；discard_required（任意庄家座位）控制器触发 `fade_deck()`：
    余牌堆 0.4s 整体淡出自毁；快照恢复无牌堆 → 空操作；新局/退出 `clear()`
    立即释放（`_free_deck` 收拢）
  - 形制回调两轮（用户反馈「长条太夸张」→「还是太厚」）：定稿**视觉薄牌薄摞**——
    整副 84 张映射 DECK_VISUAL=10 张视觉薄牌（相邻张纵向错位 = 牌宽 ÷ 9，整摞
    扇出厚度恰约一张牌宽，「很薄的几张纸」质感），x 居中、底边固定；逐拍只从
    顶端移除（pop_back，游戏牌→视觉张数换算零头进累加器，顶边下移），两端
    对称与摊开动画整体撤除（DECK_SPREAD 删）
  - 层级修正（用户报告「底牌层级太高挡住叫主按钮」）：保留牌堆 z 40 → 默认 0，
    凭树序（后于场景节点加入）只比桌面高一层、低于一切后加弹层；拾取面板
    同屏回归锁（test_trump_rank_picker_shows_all_ranks 断言树序低于面板）；
    窗口化抓帧同屏确认 10 个点数按钮完整可点
  - test_kitty_preselected_after_flip 补断言「拿到底牌后牌堆已淡出转交」；
    窗口化抓帧验收四态（长条 72 张 → 逐拍减 → keep8 小扇 → 半透明淡出/消失；
    抓帧脚本拍卖需轮询人类轮次再提交——立即提交会撞 AI 表态节拍被引擎拒）
  - 层级修正（用户报告「底牌层级太高挡住叫主按钮」）：保留牌堆 z 40 → 默认 0，
    凭树序（后于场景节点加入）只比桌面高一层、低于一切后加弹层；拾取面板
    同屏回归锁（test_trump_rank_picker_shows_all_ranks 断言树序低于面板）；
    窗口化抓帧同屏确认 10 个点数按钮完整可点
- **扫荡叫分门槛收紧（150+ 成交率 71% → 39.5%）**
  （`core/ai_bidding.gd`、`test/test_ai_policy.gd`；用户需求「AI 叫到 150+ 以上的分
  概率有些高，略微调低点」）：
  - 探针实证：400 局种子化拍卖成交 ≥150 占 **71%**；1200 手 P 分布 mean 0.683、
    ≥0.75 占 39%——远高于代码注释旧锚点「平均 ≈0.4~0.55」（出牌层多轮迭代推高）
  - 结构性发现：`choose_bid` 的 argmax 只评估高于现最高的档，阶梯上升时剩余档的
    相对最优持续抬升 best_b——上探三档门槛形同虚设，频率真杠杆是**特批参与门槛**
    （旧 P≥0.5 → 72% 手够格）
  - 收紧（现状值）：特批 P≥0.7（旧 0.5）；上探档 ≥0.92/0.97/0.985 → 165/180/200
    （旧 0.30/0.60/0.85）；证据斜率 ×0.06（旧 0.04）；FLOOR −2.0 不变；
    BID_CALIB 未动（不涉及强制叫分期望）
  - 测试钉值断言按新定夺翻转三条（极端档探 200 / 对手 200 压回跟 180 / 满灌手
    对 200 免疫），180 用例全绿、并行 8 分片全绿、冒烟通过；架构守护拦下注释
    日期戳一处，按规范去戳（用户定夺记录归 [史]/工程计划扫荡节）

## 2026-11-23

- **叫分校准重训（BID_CALIB 换表）**
  （`core/ai_bidding.gd`、`test/test_ai_policy.gd`；用户需求「整体跑一下蒙特卡洛
  纠正叫分逻辑」；出牌层自上次校准后已迭代，按既定口径 200 局/格重测，数据与
  行为位检查归工程计划「叫分校准重训」节）：
  - BID_CALIB 24 格全量换新：顶档高叫（180/200）EV 升 ~0.6、中弱手低叫
    （130/135 桶2）跌 ~1——方向与顶张压制上线吻合
  - 各行为位（argmax/噪声区/特批下限）不变 → test_ai_policy 叫分断言零改动，
    仅注释中 EV 引用值同步（−0.12/−0.69/−0.85/−1.38）；架构守护拦下注释日期戳
    两次，按规范去戳（重训史归 [史]/工程计划）
  - 35/35 套件绿；整局 MC（calibrate_play 2000 局×4 变体）与换表前基线一致

## 2026-11-22

- **MC 台架评分口径升级为综合期望（胜率 × 级数）**
  （`test/calibrate_play.gd`；用户反馈「评分方式可能还有问题，要结合胜率与输掉的
  级数综合期望」）：一级指标改为闲家侧单局收益 ±B×级数（规则 10，B=1），变体
  对比输出配对期望差（逐种子收益差 ± 配对 SE、z 检验）替代仅胜局差；辅列输局
  均级（输掉的级数深度）/胜局均级。第八轮复测：级数深度几乎不随策略变
  （输局均级 2.01~2.05 / 胜局均级 1.59~1.62）→ 期望排序与胜率一致——no_capture
  对现行捕获门门禁版 +0.0475±0.0175 B/局（z=2.7 显著）、门禁两档无差（z=−0.6）；
  现行默认维持用户定夺口径不变，代价量化留档工程计划专节
- **捕获门加「全员无主」门禁（用户定夺：残局才聚焦清别门）**
  （`core/ai_play.gd`、`test/calibrate_play.gd`、`test/test_ai_policy.gd`；用户
  修正捕获门设计：「要判断当前局面，不是随便乱垫其它不是最强的副牌，这个只有在
  所有闲家无主牌时生效，其它时间需要留牌打一些配合」）：
  - 门禁实现：`capture_all_void_only` 开关（默认 true）——所有闲家（含本家）
    公示无主 + 本家手牌确无主牌时捕获门才生效；另备 `capture_late_only` 加严
    开关（庄家剩牌 ≤ 守门解除阈值）；`build_discard` 增 `all_defenders_void`
    传参，`choose_play` 两处垫牌调用传入
  - 默认值随用户定夺翻转：`capture_suit_on` false → **true**（门禁版开启）
  - 复测注记（工程计划专节）：全员无主状态覆盖 ~80% 对局（庄家逼主积极），
    门禁版与全开几乎等效（净胜差 −42 vs −45）；「庄家 ≤8」加严门禁与仅无主
    门禁仅 11 局分歧；全员无主子群体内捕获门仍利庄家（51.7% vs 49.1%）——
    机制各形态均净利庄家 ~2 分百分点，按用户定夺保留开启，数据留档
  - 捕获门用例改绕门禁直测（capture_all_void_only=false + 结束恢复默认）
- **蒙特卡洛出牌权重台架与首轮权重纠正（M3 首块）**
  （`core/ai_play.gd`、`test/calibrate_play.gd` 新建、`test/test_ai_policy.gd`；
  用户需求「整体跑一下蒙特卡洛纠正权重」；数据与处置详归工程计划
  「蒙特卡洛出牌权重台架与首轮纠正」节）：
  - 台架：同种子配对对照（AiPlay 出牌零随机、AiPolicy.rng 按局固定 → 同发牌
    同叫分，变体间纯出牌策略差异），每变体 2000 局，输出庄家胜率 ±SE/级数/
    捉分/抠底率/庄家收益 + 逐种子配对分歧
  - AiPlay 新增静态策略开关组（默认值即生产策略）：`capture_suit_on` /
    `capture_defenders_only` / `capture_top_only` / `capture_gate_void` /
    `cover_ace_on` / `capture_min_top`；`build_discard` 增 `for_defender`、
    `banker_void` 传参（choose_play 两处垫牌调用传入）
  - 纠正结论：捕获门（含仅闲家/仅护顶张/庄缺门门禁等全部精化变体）净利于庄家
    （闲家方 −2 分百分点量级、z≈3.9σ）→ **`capture_suit_on` 默认 false**，
    机制与档位保留待 M3 精化；顶张压制弱利闲家（噪声边缘）→ `cover_ace_on`
    默认 true 维持
  - 捕获门用例改为显式开启+结束恢复（默认关后直测需开开关）
- **闲家队友赢轮顶张压制（A 要压不留）**
  （`core/ai_play.gd`、`test/test_ai_policy.gd`；用户反馈「队友打副牌时有 A 要压，
  不应该留」）：
  - 根因：`winner_is_teammate` 分支一律跟最小——队友领副牌后我出小牌，庄家后手
    用另一张 A 复本反超夺轮；同点后出不压前出，先出 A 即否认庄家复本，庄家
    要夺轮只能动主牌杀（耗其主控）
  - 机制：新增 `_teammate_cover_option`（按牌面 rank 判顶，规避拖拉机 power 是
    另一量纲不可与 RANK_A 直接比的坑）：副牌轮 + 庄家尚未出手（庄家座位不在
    本轮 plays 中）+ 存在严格压过当前牌且含 A 的同型选项 → 出最小的顶张压上；
    其余（压不过同点复本 / 仅 K 级 / 庄家已出手轮局已稳 / 主牌轮保杀牌）
    照旧跟最小不拆台
  - 规则澄清（测试踩坑两次记此）：①`Card.RANK_3/RANK_4` 常量不存在（牌值常量
    仅 5/7/8/9/10/J/Q/K/A/2）；②所有 2 皆常主脱离花色（3.2/3.3），副牌里
    不存在 2，「A 压不过队友副牌 2」场景不成立，顶张判定即 A 本身
  - 测试：新增 `test_defender_covers_teammate_side_lead_with_ace`（单张压上/
    AA 对压上/同点不白扔/K 不算顶张/庄家已出手/主牌轮不适用），用例 179→180
- **闲家捕获门留牌策略（用户口径「主花色」）**
  （`core/ai_play.gd`、`test/test_ai_policy.gd`；用户反馈「闲家留牌各种颜色都留，
  最后庄家剩一种颜色又抓不住」，定夺方向：每家 AI 认自己的最强花色为主花色，
  其评分优先级高于其它花色）：
  - 根因：垫牌排序的分牌保护档压在花色档位之前——各门 5/10/K 分牌全保留，
    而 0 分的门内顶张（A 等赢张）先被垫掉；闲家「各门都留一点分牌、赢张早丢」，
    末局庄家剩一门时无人压得住
  - 机制：新增 `_capture_suit`（本家最强副花色且顶 ≥K 才设；平手比 ≥K 赢张数、
    再比持牌数、NORMAL_SUITS 顺序定谳；聚焦门排除）+ `_dump_tier` 侧牌四档
    （1 无分 → 2 别门分牌 → 3 捕获门分牌 → 4 捕获门顶张），`build_discard`
    非喂分时启用——别门牌（含分牌）先清尽使本家尽早变别门缺门可杀，
    门内顶张与随行分牌留到最末
  - 不变项：feed 喂分档位（分牌大者在前，捕获门档位跳过）、mate_void 降档
    主牌分（归档 1）、无主 5 同档与聚焦门、守门避让与花色分级（档内细分）、
    exhaust 填充（缺省无捕获门）；顶 <K 不设捕获门，弱门/中性门行为与旧一致
  - 测试：新增 `test_defender_capture_suit_retention`（捕获门选定/门内 junk 照垫/
    别门分牌先于门内牌/顶张压轴/无捕获门旧口径/平手裁决/feed 不变），用例 178→179
- **界面关闭叉与中文昵称「乱码」根治 + 字体子集统一字符规则**
  （`tool/subset_font.py`、`script/table/mobile/more_panel.gd`、`trick_history_panel.gd`、
  `test/test_ui.gd`、`font/NotoSansSC-Regular.subset.otf`；用户报告「更多」面板关闭按钮
  与联机中文名昵称显示为乱码，问编码是否有统一 unicode 规则）：
  - 根因排查：**都不是编码问题，是字体子集缺字形**——①子集语料扫描模式只覆盖两层
    目录（`script/*.gd`、`script/*/*.gd`），深层 `script/table/mobile/`（2026-11-21 新建）
    从未被扫入；②更根本的是源字体 Noto Sans SC **不含 ✕/✗ 等叉形 dingbat 字形**
    （仅含 ✓ U+2713 与 × U+00D7），故两处关闭按钮的 ✕ 在 Web 端一直是豆腐块，
    语料层面无法修复；③中文昵称乱码 = `NetProto.check_nick` 不限字符集而子集
    只含 UI 语料用字，任意用户输入汉字大概率无字形
  - 修复：两处关闭按钮字符 ✕ → **×（U+00D7，源字体有字形）**并加大字号（历史 14→16、
    更多 15→18；测试与注释中的 ✕ 引用同步替换，测试只引用按钮节点不断言文本）；
    语料扫描改**递归**（`core/**/*.gd`、`script/**/*.gd`、`scene/**/*.tscn|tres`）根治
    深层目录遗漏
  - **统一字符规则确立**（doc/coding.md §3）：子集字集 = UI 源码全字符（递归扫描）+
    ASCII + 全角符号缓冲 + **GB2312 全集**（`gb2312_chars()` 枚举 6763 汉字 + 682 全角
    符号）——UI 固定文案随源码扫描覆盖、用户输入（昵称）由 GB2312 保障渲染；
    GB2312 外极生僻字/emoji 仍豆腐（已知约束，昵称校验不拦字符集）；`BUFFER_CHARS`
    移除无效的 ✕✗ 并注明「界面关闭叉用 ×」
  - 字体实测：7559 字符 / **1.94MB**（gzip 传输 ~1.7MB；旧 230KB），7560→7559 因移除
    ✕✗ 缓冲；`--import` 无错误、并行全量 178/178 绿；浏览器验收「更多」面板 × 关闭
    按钮渲染正常
- **小牌渲染改「整卡等比缩放」**（`script/table/card_widget.gd`、`trump_reveal.gd`、
  `info_surface.gd`、`test/test_components.gd`、`test/test_ui.gd`；用户报告手机顶栏
  主牌小牌面仍错乱并定夺机制：「缩放应该是等比例直接缩放图片……而不是用小字体
  导致缩放问题」）：
  - 旧机制 = 按四档尺寸（NORMAL/SMALL/MEDIUM/BAR）从字号数组选档全量重建内部
    布局——BAR 档 36×50 用 11px 角标挤 12×26 角标区，顶栏小牌面文字重叠/裁切
  - 新机制 = CardWidget 内部**恒按 SIZE_NORMAL 基准布局**（角标/中央/王牌字号
    单一常量，删四档字号数组与 size_kind 判档），视觉子件全部挂内容层 `_content`；
    显示尺寸小于基准时内容层整体等比缩放（min 拟合两轴同值 + 居中留边，BAR 恰
    0.5 零留边）——**小牌 = 缩小的大牌（图像式）**；不小于基准（手机手牌 96×134）
    内容层原生铺满、字体按实尺寸清晰呈现（不放大插值）；角标/JOKER 镜像定位与
    像素小丑居中改按布局基准（NORMAL 或显示尺寸）计算
  - 揭主飞牌渐缩终点同步改**等比系数**（旧两轴独立 (0.72, 0.76) → 0.72 同值），
    与落籍后内容层缩放同一口径、落位零跳变；`adopt_trump_widget` 逻辑不变
    （`retarget` 语义改为改显示尺寸 + 重算内容层变换）；全部小牌消费方（顶栏/
    信息栏/历史/牌堆/扣底展示/出牌区 MEDIUM）零代码改动自动生效
  - 用例：新增 `test_card_widget_small_uniform_scale`（BAR 等比 0.5 零留边 / SMALL
    等比居中留边 / 字号恒 NORMAL 基准 / 手牌档原生不缩放）；手机揭主用例增「落籍
    牌内容层等比 0.5」断言；CardWidget 子件遍历类断言改经 `_content`
- **揭主落位改「飞牌落籍」**（`script/table/trump_reveal.gd`、`card_widget.gd`、
  `info_surface.gd`、`game_table.gd`、`test/test_ui.gd`；用户报告「顶栏主牌飞入后显示
  有点问题……就用缩放的那张牌就可以了」）：
  - 旧落位 = 销毁飞牌 + 槽内按槽位尺寸重建新牌——浏览器帧节流下该路径时序脆弱
    （用户截图：落位后顶栏残留约牌面原尺寸的大牌盖住槽位）；改为**落籍**：落位回调
    `InfoSurface.set_trump_widget(TrumpReveal.take_widget())` 把已按目标槽位尺寸缩放
    到位的飞牌**同一控件实例**移入主牌槽并归一化（`CardWidget.retarget` 按新档位重建
    内部布局），视觉零跳变、飞牌要么完整飞完落籍要么被 clear 销毁、不存在残留态
  - 两个实现坑（探针实证）：①控件已有父时须先 `remove_child` 再 `add_child`；
    ②**`Control.size` 赋值对「曾设过 scale 的已出树控件」不可靠**（`retarget` 的
    size=槽位尺寸被忽略、size 保持牌面原尺寸——与 scale 残留相关，树内赋值正常），
    故顺序为**先入槽再树内归一**（同帧修正，渲染发生在帧末、无错帧）
  - 守卫自愈路径（`set_trump` 重建）保留：飞行被打断时槽位重建占位/重渲仍走它
  - 用例：两个揭主用例增断言「飞牌落籍 = 同一控件实例 + 档位归一 + 槽内单子件」；
    浏览器代打局复现验证落位后顶栏小牌面正常
- **AI 代打（测试辅助）**（新增能力，`script/app_settings.gd`、`script/menu/settings_dialog.gd`、
  `script/table/game_table.gd`、`test/test_ui.gd`；用户需求：真实测试牌局应注入现成 AI 代打
  而非大模型逐张判牌，太耗 token）：
  - `AppSettings.autopilot`（默认关，ConfigFile 持久化）+ 设置弹层第四行「AI 代打（测试）」
    循环开关；牌桌新增 `_is_ai_seat(seat)`——人类 0 号位在代打开启时与 AI 三家走**同一条**
    `AiPolicy + submit_*` 链路（四个 `*_required` 处理器的人类分支改判 `not _is_ai_seat`，
    AI lambda 本就按 seat 参数化、零新代码路径）；仅单机生效（`_online` 禁用——联机由
    服务端权威驱动），终局结算面板交互保留人工
  - 用例：`test_autopilot_plays_full_game`（代打端到端打完一局：结算面板弹出、无引擎
    fault、四家累计收益守恒）、`test_autopilot_off_restores_human_panel`（关闭后人类回合
    恢复操作面板）；设置弹层断言 3→4 按钮。浏览器验证：开代打后全自动打完一局（人类
    零操作）→「下一局」连打第二局 ✓
- **牌桌表现层依赖注入重构 + 手机版关闭遮罩残留根治**（新增 `script/table/layout_profile.gd`、
  `script/table/info_surface.gd`；改 `script/table/game_table.gd`、`hand_area.gd`、`action_bar.gd`、
  `bid_bubbles.gd`、`pile_viewer.gd`、`trick_history_panel.gd`、`crown_animator.gd`、
  `script/table/mobile/layout.gd`、`test/test_ui.gd`、`test/test_components.gd`；用户需求：
  「PC/移动端两份 UI 的适配用更优雅的依赖注入实现、对 UI 整体方案有足够抽象」+ 修复
  「移动端经设置关闭手机版 UI 后阴影界面盖住整体、无法任何操作」）：
  - **TableLayoutProfile 布局档案**（数据端）：桌面/手机全部布局数值的单一载体——桌面档案
    `capture()` 在 `_ready` 从场景现值捕获（tscn 与组件类常量即事实源），手机档案 `mobile()`
    取自 MobileLayout；组件各自实现 `apply_layout(profile)` 接收属于自己的字段
    （HandArea/ActionBar/BidBubbles/PileViewer/TrickHistoryPanel/CrownAnimator 六件）。
    根治三处硬编码：控制器 else 分支的桌面还原字面量（48/54/80/86/-12/958… 与 tscn 重复）、
    四个 `_desktop_*` 捕获散字段、`set_entry_offsets/set_anchors/set_metrics` 逐项摆布
  - **InfoSurface 信息面策略**（行为端）：桌面（顶栏局况+中央叫分提示+InfoSidebar）与手机
    （MobileTopBar+「更多」面板）的呈现差异收进 `DesktopInfoSurface/MobileInfoSurface`——
    `_refresh_top_bar/_refresh_stats` 的全部 `if _mobile_ui` 分支判断删除，控制器只喂数据；
    面板入口经 `settings_requested/menu_requested/refresh_requested` 信号接控制器；`_toggle_more_panel`、
    `_mobile_bar/_more_panel` 字段与 `_set_trump_display/_trump_slot_center/_trump_slot_size` 分派助手移除
  - **分支切换呈现值重喂**（视觉验收发现）：对局中途经设置切分支后信息面为全新节点，
    旧码只重渲手牌未走 `_refresh` → 手机顶栏局况空白、主牌槽退回问号占位——
    `_apply_layout_mode` 分支实际切换后统一 `_refresh()`（唯一刷新入口，全部呈现值
    重喂数据）；`test_mobile_mode_switch_midgame` 补顶栏局况重喂断言
  - **遮罩残留 bug 根治**（用户报告）：旧版 `_apply_layout_mode` 对「更多」面板裸 `queue_free`，
    其全屏 `MOUSE_FILTER_STOP` 遮罩 `MorePanelDim`（由面板 `close()` 负责清理）残留桌面——
    手机版经设置关闭后阴影盖住全部 UI、任何点击无效。根治 = 面板生命周期归
    `MobileInfoSurface`，分支切换 teardown 统一走 `close()`；回归用例
    `test_mobile_mode_off_via_settings_clears_dim` 走完整真实路径（☰ 开面板 → 面板设置入口 →
    切「手机版 UI」→ 断言遮罩清理 + 桌面信息面就位 + 二次切换同样干净）
  - **分支切换重锚弹层**（顺手根治的潜在 bug）：牌堆/历史弹层锚点旧版在 `setup` 时按当时
    分支烘焙，对局中途切手机后弹层仍停桌面十字中心（偏右让位信息栏处）——`apply_layout`
    增弹层重锚；`test_mobile_mode_switch_midgame` 补断言
  - **分支未变早退**：`_apply_layout_mode` 检测模式未变直接返回（设置面板其它项变更不再
    无谓重建顶栏/重置主牌守卫基线）；`test_apply_layout_mode_noop_when_mode_unchanged` 守护
  - **用例增补**（170→174）：上述回归三例 + `test_mobile_play_interaction_flow`
    （手机口径全流程：发牌动画→拍卖→叫主→扣底→出牌落位手机锚点带）+
    `test_layout_profile_capture_and_mobile`（档案数值逐项锁）；
    `test_mobile_layout_mode` 桌面还原段补捕获值回归锁（旧硬编码值全部改由捕获回放）
- **揭主飞牌落点尺寸自适应**（`script/table/trump_reveal.gd`、`script/table/game_table.gd`、
  `script/table/info_sidebar.gd`、`script/table/mobile/top_bar.gd`、`test/test_ui.gd`；用户报告
  「移动端 R 牌相对更小，飞行要越来越小直到和目标图形匹配」）：
  - `play()` 增 `target_size` 参数，缩放终点由硬编码 `Vector2.ONE` 改为 `target_size / SIZE_NORMAL`
    （桌面 52×76、手机 36×50），落位视觉尺寸=目标槽位尺寸、落位零跳变（旧版恒缩回 72×100：
    桌面与槽位 1.38 倍、手机 2 倍跳变）；飞牌补 `pivot_offset = SIZE_NORMAL/2`（缩放围绕牌心，
    旧版缺省左上角、×2.2 时起点视觉中心偏右下 43×60px，皇冠本就有、飞牌漏了）；
    落点/尺寸查询对称分支感知：`trump_slot_size()`（InfoSidebar 实测 / MobileTopBar 返 SLOT_SIZE）
    + 控制器 `_trump_slot_size()`
  - **落位回调分支分派**（`game_table._on_discard_required`）：`sidebar.set_trump` 写死 →
    `_set_trump_display`——旧版手机分支把真牌写进隐藏侧栏、顶栏主牌槽整局停在问号占位
    （`_last_trump_shown` 同帧被置同引用、守卫永久跳过）
  - **测试基建假绿根治**（`test/test_ui.gd`、`test/ui_test_base.gd` 关联）：`test_mobile_more_panel`
    在 `_spawn_table()`（内部强制 mobile_ui=false 防污染）前置 true → 桌面实例化 →
    `_mobile_bar` null 首断言处脚本中止、后续断言从未执行（框架不把脚本中止计失败）——
    setup 改为 spawn 后置 true + `_apply_layout_mode()`；新增 `test_mobile_trump_reveal_lands_bar_slot`
    （pivot/起点缩放/落点目标尺寸/BAR 档落位）与桌面落位尺寸同源断言
- **移动端专用数据收拢 MobileLayout**（`script/table/mobile/layout.gd`、`script/table/game_table.gd`、
  `script/table/pile_viewer.gd`、`script/table/crown_animator.gd`、`script/table/bid_bubbles.gd`；
  「检查类似问题、移动端专用数据单独维护一套」）：
  - `_apply_layout_mode` 手机分支字面量入常量组（值不变）：BottomArea 子件偏移
    （操作按钮条 52、提示行 56/84、手牌区 92/-8）、甲家无主印章位（1120/-250/1176/-194）
  - **入口按钮手机位**：`PileViewer.set_entry_offsets(history, bottom)`（控制器搬移，
    桌面还原 `_ready` 捕获原值）——手机手牌框顶更低，按钮上移至距底 210~180 留隙
  - **甲家皇冠落点**：`CrownAnimator.human_target` 实例化（默认=桌面常量），手机覆写
    `MobileLayout.CROWN_HUMAN_TARGET (0.108, 0.729)`（对齐手机入口按钮行）
  - **叫分气泡尺度**：`BidBubbles` 字号/上限参数化（`font_min/font_max/font_pass/max_size` +
    `set_metrics` 下发气泡），手机 15/36/13 与 360×130（≈手机中央空白 y 56~444 的 1/3，
    桌面还原回类常量）
  - 出牌区步距口径统一（`game_table._refresh_trick_area`）：`HandArea.SPACING_MAX` 类常量 →
    实例 `hand_area.spacing_max`（桌面还原后同值行为不变；手机出牌步距 40 与手牌一致）
  - 发牌动画中央牌叠居中修正（`deal_animator.gd`）：SIZE_SMALL 牌按实际尺寸定位（旧版按
    SIZE_NORMAL/2 偏右下 10×12px，桌面亦有偏差）

## 2026-11-21

- TODO.md 牌桌表现层批次二实现（用户需求：修复 6 项 TODO、本地提交后清理，分三提交落地）：
  - **牌背重绘**（`script/table/card_widget.gd`、`script/table/info_sidebar.gd`、`test/test_components.gd`）：
    背面去「哈」字，新增 `CardBackPattern` 内部类程序化经典花背（浅色内缩圆角内框 + 45° 双向
    斜线菱形格纹 + 中央菱形徽章，斜线与内框矩形求交裁剪不出格）；`create/create_sized` 移除
    back_mark 参数（唯一显式传参方 info_sidebar 未叫主态同步）；牌背用例改断言「纹样存在 +
    无文字标记」
  - **主牌标识守卫自愈**（`script/table/game_table.gd`、`script/table/trump_reveal.gd`）：
    `_on_discard_required` 移除 `_last_trump_shown` 预标记、`_trump_reveal.play` 提前到
    `_refresh` 之前，落位回调记 `_last_trump_shown` 并 `set_trump`；`_refresh_top_bar` 守卫加
    `not _trump_reveal.active` 条件（飞行中跳过、打断后自愈重渲）；`TrumpReveal` 存 tween 引用、
    `clear()` kill——根治「落位回调丢失 + 引用比较永久跳过」的标识消失（旧版 `active` 标记声明未用）
  - **发牌逐张 + 排序平滑 + AI 挂起**（`script/table/deal_animator.gd` 重写、`script/table/game_table.gd`）：
    逐拍一张（TICK 0.2s / FLIGHT 0.18s，替代整轮飞入后一次性成坨），汇聚槽提前计算
    （发牌顺序紧凑行），落位 0.08s 淡入现身；展开前按目标位 x 升序 `move_child` 重排
    `_clump_holder` 子节点（途中遮盖 = 排序后遮盖）、各牌同长 EXPAND_DUR 平移；拍卖表态挂起：
    `_on_auction_required` 在 `_deal_active` 时仅刷新即返回、`_on_deal_done` 按引擎轮转补跑
    （下一局/game_start 先置 `_deal_active` 再触发引擎信号——旧版 `_on_next_game` 在信号后才置位）
  - **气泡尖角贴面板**（`script/table/bid_bubbles.gd`）：ANCHORS 调整——甲 (0.419,0.640)→(0.419,0.669)、
    乙 (0.520,0.408)→(0.678,0.408)、丙 (0.419,0.230)→(0.419,0.208)、丁 (0.316,0.408)→(0.159,0.408)
    （锚点即尾巴尖角，距玩家面板/手牌区缘 6~12px）
  - **手机版 UI**（`script/app_settings.gd`、`script/menu/settings_dialog.gd`、
    `script/table/game_table.gd`、`test/test_ui.gd`、`static/ui-mockup.svg`、字体子集重跑）：
    `AppSettings.mobile_ui`（"ui" 分区持久化）+ `is_mobile_device`（android/ios/web_android/
    web_ios）+ `effective_mobile_ui`；设置第三行「手机版 UI（调试）：关/开」（设置弹层用例
    2→3 按钮同步）；`game_table._apply_layout_mode`：手机版手牌区右缘 -220→-128（≈90% 屏宽）+
    信息栏默认收起 + 右上角「信息/收起」切换按钮；新增 `test_mobile_layout_mode`（含桌面还原口径）
  - **发牌期间隐藏手牌虚线框**（`script/table/hand_area.gd`、`script/table/game_table.gd`、
    `test/test_ui.gd`；用户报告截图）：汇聚/收拢/展开阶段牌未分区排序、双虚线框位与牌不对齐——
    动画期间整体隐藏（`HandArea.set_frames_visible`，测量渲染后即藏），`_on_deal_done` 放行
    真实渲染（排序完成）后再展现；新增 `test_deal_animation_hides_frames` 用例
  - **发牌汇聚行与实际手牌行同 y**（`script/table/deal_animator.gd`）：行基线由「手牌区
    中心上方 8px」改为取测量位任一牌的全局中心 y（HAND_BASE_Y 同排）——汇聚/收拢/展开
    与最终手牌位置完全同步，展开落位无纵向跳动（`_clump_target` 防御分支同口径）
  - **叫分气泡挂起至排序完成**（`script/table/game_table.gd`、`test/test_ui.gd`）：底叫 130
    此前在发牌动画期间即出现（`_refresh_seats` 状态驱动 apply 未被门控）——气泡 apply 加
    `not _deal_active` 条件，排序完成后随拍卖呈现一起出现；用例改断言「动画期挂起 →
    排序完成后 130 出现」，并以放大 `_ai_delay_scale` 挂起 UI AI 避免补跑竞速
  - **移除发牌飞牌动画、面板张数逐拍增长**（`script/table/deal_animator.gd`、
    `script/table/game_table.gd`、`test/test_ui.gd`；用户需求：只保留手牌一张一张变多）：
    删除中央到座位面板的背面飞牌（`_fliers` 池/`FLIGHT`/`_seat_target` 整体移除，
    中央牌叠保留作发牌来源示意），逐拍循环改为手牌在汇聚槽直接现身 + `on_tick(已发张数)`
    回调——控制器 `_deal_shown_count`/`_refresh_seats` 使各家座位面板张数从 0 张
    逐拍增长到 19 张（动画结束回归引擎权威值）；新增 `test_deal_animation_counts_tick`
  - **手机版 UI 重做为独立分支**（`script/table/mobile/` 新增 layout/top_bar/more_panel、
    `script/table/hand_area.gd`、`script/table/deal_animator.gd`、`script/table/action_bar.gd`、
    `script/table/bid_bubbles.gd`、`script/table/card_widget.gd`、`script/table/game_table.gd`、
    `test/test_ui.gd`、ui-mockup.svg；用户定夺：移动端是完全另一套 UI 规范，仅规则与流程复用）：
    顶栏当局信息 bar（局况/主牌小牌面/捉分 + 「更多」按钮）——局数/四家累计/手牌统计/
    设置/菜单收进 MobileMorePanel 居中弹层；大手牌 96×134 贴底、步距 40·12（用户调整：
    间距更大）、宽 ≈90% 屏宽；出牌十字居中、乙/丁贴缘、按钮 150×52；CardWidget 新增
    BAR 第四档（36×50 主牌槽）；HandArea/DealAnimator/ActionBar/BidBubbles 参数化
    （hand_card_size/spacing/base_y/button_min/anchors，桌面默认不变）；替换旧版
    「加宽+信息栏折叠」半套实现；`_apply_layout_mode` 变分支应用器（桌面原值捕获还原）；
    重写 test_mobile_layout_mode + 新增 test_mobile_more_panel；修复新组件两处
    （close 变量遮蔽方法名的编译错、_apply_layout_mode 开局 hands 未发时 _render_hand 越界）
  - **手机版虚线框错位与 ⛶ 全屏黑边修复**（`script/table/hand_area.gd`、`export_presets.cfg`
    head_include；用户报告）：①框基线 `frame_y` 由写死 6.0 改为 `hand_base_y - LAYOUT_PAD`
    （手机贴底基线 30 时框同步下移，桌面值 6 不变）——手机分支框与牌错位 24px 根治；
    ②⛶ 全屏切换（fullscreenchange/webkitfullscreenchange）全平台三拍+补发合成 resize，
    每拍自检 canvas style 与视口不符则硬设再补发——全屏过渡期引擎读瞬态 clientWidth 把
    canvas CSS 锁死在错误尺寸（画面占左上 62.5%、下方右侧黑边，IAB 复现）；
    **IAB 全屏行为非标准，真机复验为准**
  - **手机版居中锚与主牌重建防御**（`script/ui_style.gd`、`script/table/` 七处、
    `script/table/game_table.gd`；用户报告：结算面板偏左、顶栏主牌占位）：新增
    `UiStyle.table_center`（桌面=十字中心不变，手机=屏幕正中），牌桌内七处
    MAIN_TABLE_CENTER 硬编码全部切换（结算面板/底牌弹层/牌堆与历史弹层/叫主面板/
    中央牌叠/皇冠/揭主出现点）；`_apply_layout_mode` 切换结算面板锚并置
    `_last_trump_shown = null`（重建顶栏后守卫自愈重渲主牌）
  - **测试基建防污染**（`test/ui_test_base.gd`）：`_spawn_table` 显式
    `AppSettings.mobile_ui = false`——用户真实 settings.cfg 试用写入的
    mobile_ui=true 会经 _static_init 污染全部桌面 spawn（曾致 23 个捉分断言空/
    印章位置假失败）；移动端用例覆盖扩充：test_mobile_frame_alignment（框牌
    对齐回归锁）、test_mobile_mode_switch_midgame（对局中切分支）、揭主落位
    集成断言（顶栏槽显示正 R 牌面）与更多面板 toggle/✕/设置入口断言；
    修复 MobileMorePanel 入口未接线（settings/menu_pressed 未连 Callable——
    面板按钮点了无反应的产品级 bug）
  - **手机顶栏加手牌统计**（`script/table/mobile/top_bar.gd`、`script/table/game_table.gd`；
    用户需求：图标+数字展示）：花色图标着色（主花色金色突出/红门亮红/黑门浅白，深底可读）
    + 数字 ×4 恒 4 组——未叫主=四门花色数（王不计入），叫主后=主花色数（含王）+ 三门副；
    `_refresh_stats` 组装 entries 分派 set_suit_stats，桌面信息栏口径不变
  - **气泡尾巴与框一体化**（`script/table/bid_bubbles.gd`；用户报告接缝有描边横线）：
    尾巴填充三角底边向框体内推进越过边框（盖掉接缝段的框描边），描边只走两条斜边且
    起点取斜边与框外缘的交点——与框描边自然相接，接缝处整块填充无横线

## 2026-11-20

- TODO.md 批量实现（用户需求：把指定 10 项 TODO 全部实现后 push 并部署，过程与经验统一记录本文档）。
  分主题：
  - **AI 守门动态放宽**（`core/ai_play.gd`、`core/ai_policy.gd`、test/test_ai_policy.gd）：垫牌守门
    避让按庄家剩牌量三档——剩牌 >16 全量避让（旧行为）、9~16 只避让队友深清（≥4 张）的门、
    ≤8 守门解除自由垫牌（残局守门无意义）；`choose_play` 新增 `banker_cards` 参（缺省 -1 =
    未知保持全量口径，旧调用方/测试零改动），AiPolicy/服务端传 `engine.hand_count(banker_seat)`；
    `_teammate_shed_suits` 拆出计数版 `_teammate_shed_counts` 供深清判定（避免镜像实现）
  - **存储层升级**（`server/store.gd` 重写、test/test_store.gd 新增套件）：store.json 整文件 JSON →
    **单文件追加日志库**（SQLite 平替定位：纯 GDScript 无第三方依赖）——每次变更追加一行 JSON op，
    启动顺序回放重建内存态，行数超 256 压实为单行快照（临时文件 + rename 原子替换），末行残缺
    （写入中途崩溃）回放自动截断并自愈重写；旧版 store.json 首次载入自动迁移；接口面不变
    （record_room/add_scores/room_scores）并新增 live_rooms 三接口（save/clear/load，供房间恢复）；
    套件注册表 13→14 套件，run_affected.sh 补映射（store.gd → test_store+test_online、
    app_settings.gd → test_components）
  - **重连身份令牌化 + 占用文案**（`net/protocol.gd`、`net/net_client.gd`、`server/room_manager.gd`、
    `server/host_room.gd`）：客户端每实例生成会话令牌（32 位 hex，会话级防顶座凭据，非加密强度——
    服务定位为本地/可信小服），每条 hello 必带、hello_ok 回执签发后保存；服务端 hello 流程重排——
    同 token 命中存活房间成员即回房（掉线宽限与旧连接静默窗口都承接，无需再判静默时长，
    `TAKEOVER_STALE`/`takeover_stale` 整体废除）；同昵称但 token 不符 = 其他设备在使用，
    在线成员一律拒绝，文案「昵称已被占用」→「该昵称已在其他设备登录」（用例断言同步）；
    离线成员（宽限期）同昵称无令牌可承接——覆盖应用重启/页面刷新丢令牌的合法回归
    （等待扫描判离线 ≤ 探测周期，原来的 15s 接管静默阈不再需要）
  - **服务端进程重启不散房**（同批文件）：host_room 全量序列化（成员含令牌 + 引擎全量，
    牌走 Card.key() 串与协议同构）+ `restore_from`（成员离线、令牌保留、宽限计时重挂、
    `_resume_pending_turn` 按阶段重新调度 AI 代打/离线快托管）；RoomManager 启动时
    `_restore_rooms` 经 store.live_rooms 重建（新 store 实例 = 日志回放，端到端即真实重启路径）；
    每次成功变更即 `_persist()` 落盘、close 时 clear；测试 test_server_restart_keeps_rooms：
    销毁服务端 → 同端口同存储重建 → 房间恢复 → 客户端凭 token 自动重连 → 快照恢复 → 打完
  - **设置面板**（`script/app_settings.gd`、`script/menu/settings_dialog.gd` 新增，main_menu、
    info_sidebar 加入口，`script/table/hand_area.gd` 呈现感知）：两项设置——手牌区主牌框在左/右
    （框序对调）、牌点数从大到小/从小到大（花色分组从左到右不变）；AppSettings 静态状态 +
    ConfigFile user://settings.cfg 即时保存生效（cfg_path 可重定向供测试）；弹层程序化构建
    （遮罩 + UiStyle.center_anchor 居中 + 循环切换按钮 + 完成）
  - **便捷操作**（hand_area + game_table）：双击手牌区空白（未命中任何牌的条带）清空选择，
    双击牌桌空白（Background 层）同款；触摸设备两指单击 = 右键出牌——首指按下即快照当前选择
    （先于触摸模拟的鼠标点选副作用），第二指按下（至少一指在手牌区内）确认手势，两指全抬时
    恢复快照撤销模拟点选、出牌模式下提交 play_requested
  - **叫分对话气泡**（`script/table/bid_bubbles.gd` 新增）：各家叫分/放弃改以带尾巴的气泡呈现
    （你=手牌上方尾朝下、乙=面板左侧尾朝右、丙=面板下方尾朝上、丁=面板右侧尾朝左），
    姓名版状态行腾空；气泡全量幂等 apply（_refresh_seats 状态驱动，重连快照恢复同路径生效）——
    只有当前最高叫分的气泡在展示（低分被更高分取代即消失）、放弃气泡保留到拍卖结束、
    无表态座位隐藏（新局不留残影）；字号随分值 130→200 线性 17→44px，封顶约中央牌桌 1/3 面积
  - **发牌动画**（`script/table/deal_animator.gd` 新增）：开局（单机开局/下一局、联机 game_start；
    重连快照不播）中央出现背面牌叠 → 19 轮按 4 张/轮背面飞入各家（闲家到座位面板隐没）→
    我的牌翻正面逐张淡入、按发牌顺序挤成一坨（未排序未分常主）→ 两边向中间收拢 →
    按牌对号展开到真实牌序布局（目标位取自 HandArea 测量渲染的真实卡牌位——控制器先渲一次
    并隐藏真实牌面，动画结束回调重渲放行）；播放期间 `_render_hand` 统一挂起（`_deal_active`）；
    表现层不阻塞对局（test_deal_animation_non_blocking）；speed 缩放供测试（ui_test_base =80）
  - **联机菜单最近成功连接**（`script/menu/online_menu.gd`）：连接成功（hello_ok）即记录规范化地址
    （去重置顶、封顶 5 条、ConfigFile 落盘），地址框下方渲染条目按钮、点按填入地址框
    （cfg_path 可重定向供测试）
- 经验/踩坑记录（本轮）：
  - `run_tests.gd --tests` 多值过滤把无类型 Array 直接赋给 `Array[String]`，解析期报错令
    `_initialize` 中断、进程永不退出（表现为「测试卡死」）——修为逐个 str() 转换；测试协程内
    运行时错误会静默中断该用例且被计为通过（框架 await 对中断协程立即返回），test_components
    三处旧场景路径（重构前 `res://scene/seat_panel.tscn`）因此长期静默空转——修为
    `scene/table/` 并借此确认用例真实跑通
  - UI 直驱引擎的测试与牌桌自身 `_run_ai` 计时存在竞速：用例中插入 `await tree_pause()` 再按
    固定座位提交会被 AI 抢先——新用例要么同帧完成全部提交（无 await），要么自适应当前回合/
    用结算历史做健壮断言；叫分气泡用例曾因「dealer 在 _deal 之前读取」拿到随机局的庄家而假失败
  - 令牌化后自动重连「首试即回房」，服务端未及扫出掉线时不再有 member_offline 广播——
    test_client_auto_reconnect 的离线/上线 presence 断言移除（行为更优，避免竞态假失败）
  - store 每次追加 `flush()` 强制刷盘在高频对局动作下开销过大（联机套件 95s→205s），
    改为 close 即落盘后回到 98s
  - ZCode 内嵌浏览器（IAB）验收时页面非前台会节流 rAF：游戏画面停滞、状态不推进，均在与页面
    交互的瞬间恢复——为环境节流而非游戏缺陷（headless smoke 完整跑通一局、同一 await 计时
    机制的 AI 节拍在交互间隙正常推进）；自动化验收需周期性保持页面活跃，真实用户前台标签页不受影响
  - gh API 复刻推送链式多提交时需按提交 diff 出变更文件清单建 blob——`git diff --name-only`
    默认 quotePath 会把中文路径转义成 `"doc/ä¸..."` 字面量，与 ls-tree -z 的原始
    字节路径不匹配，中文名文件的变更被漏建 blob（远端引用悬空 422）——diff 加
    `-c core.quotePath=false` 输出原始路径即愈；Git 对象按内容寻址，重跑幂等
- 视觉稿 static/ui-mockup.svg 同步：丙/丁叫分气泡示意（姓名版状态行腾空）、信息栏【设置】按钮、
  联机菜单「最近成功连接」条目与令牌化文案、联机牌桌态注记参数更新（宽限 180s/心跳 60s）、
  发牌动画流程注记——原 static/ui-mockup.svg
- 配套文档同步：AGENTS.md（目录/套件计数/已知简化）、doc/coding.md（§1.12 令牌化、§4 气泡/发牌
  动画/设置/手牌交互、§5 新套件）、README.md（联机重连口径与新功能）、工程计划（技术决策与
  实施记录）、TODO.md（10 项勾选）——各文件本体

## 2026-11-19

- 测试基建提速与分级（用户需求：①分析全量测试性能并优化、考虑并发；②push 前才跑全量、
  本地 commit 只跑受影响；③日常开发默认本地提交、显式要求才 push）：逐套件/慢用例计时
  诊断（[suite]/[slow] 行）显示 89% 耗时在 test_online 联机回环（80s，完整对局类用例绑
  服务端缩放节拍与宽限等待，轮询收紧无感）；**并行分片**——run_tests.gd 接受用户参数
  （--suite/--tests/--shard=k/n/--result-file），分片按「文件名::用例名」稳定哈希（新用例
  自动纳入分片，零维护），test_online 端口/存储按 TEST_PORT_OFFSET 偏移（分片进程不撞
  端口）；新增 run_tests_parallel.sh（默认分片 = 逻辑核数封顶 8，7700X 实测 6 分片墙钟
  ~24s vs 顺序 ~100s，4.2×）与 run_affected.sh（改动文件→套件映射，触测试基建/全局配置/
  未知路径自动转并行全量）；AGENTS.md §2 命令与验证顺序、§4 本地提交约定（默认本地
  commit 不 push，push 前并行全量）——原 test/test_framework.gd、test/run_tests.gd、
  test/test_online.gd、test/run_tests_parallel.sh（新）、test/run_affected.sh（新）、
  AGENTS.md §2/§4、doc/coding.md §5
- JOKER 字母改等宽字体（用户反馈：五个字母看着没对齐，建议等宽字体）：根因是字母用 Noto 的
  比例拉丁字形——各字形墨迹中心相对步进中心有偏差，居中盒对齐的是步进中心不是墨迹中心，
  竖排即错位；等宽拉丁字体无 ♠♥♣♦，故角标花色维持 Noto+居中方案不变。新增第二字体
  `font/RobotoMono-Regular.subset.ttf`（仅 J/O/K/E/R 五字形，1.2KB，Apache-2.0，源字体缓存
  build/_font_src/，重切命令记入 coding.md 资源与字体节），王牌字母 Label 加 font override；
  渲染复核竖排墨迹成列，147/147——原 script/table/card_widget.gd、font/（新增子集+.import）、
  doc/coding.md 资源与字体节
- 手牌命中范围改露出条带（用户报告：点击和拖动选牌会意外选中隔一张的牌，要求除最右一张外
  只把露出部分作为可点范围）：根因双处——拖动的 `_input` 全局命中取「最左包含」的牌（鼠标在
  牌 i 的可见区命中被压住两张的 i−2，正好隔一张）；点击虽有顶层路由但卡牌整张矩形可收输入，
  重叠区边界易误触。改为卡牌控件 `mouse_filter IGNORE`，点击与拖动统一走 `HandArea._hit_card_at`
  条带命中（每张牌只有到下一张牌左缘的露出部分可命中，各框末张整张；`_gui_input` 分发点击），
  `test_components` 补条带命中回归用例（147 用例）；连带修复 `to_local()` 误用（Control 无此
  Node2D 方法，曾致 HandArea 编译失败拖垮全部牌桌用例）——原 script/table/hand_area.gd、
  test/test_components.gd、doc/coding.md §4
- JOKER 字母列贴角 + 牌堆弹层假失败根治（用户反馈：JOKER 要贴近左上角；随发现牌堆延迟隐藏
  用例在后台负载下假失败）：王牌字母列 y 从纵向居中改**贴左上角起排**（右列镜像贴右下角，
  上下边距 3px 与普通牌角标一致）；test_ui 牌堆延迟隐藏用例的检查点由 0.05s 定时等待改
  **单帧等待**（await process_frame）——后台负载的慢帧会把检查恢复与 0.1s 隐藏计时器挤进
  同一帧造成假失败，单帧等待与负载无关且仍能抓住「移出即隐藏」回归；coding.md §5 收
  「计时敏感断言用单帧等待」规范——原 script/table/card_widget.gd、test/test_ui.gd、
  doc/coding.md §4/§5
- 中央花色回正中 + JOKER 字距收紧（用户反馈：①中央图标看着不居中；②JOKER 五字母太散、
  字号不必与点数一样大，要贴实牌的紧凑感）：中央花色去掉 0.30 下沉偏移回牌面横竖正中
  （字号维持 26/18/22）；JOKER 字母字号 12/9/10→11/8/9、列高 96/72/82→65/50/55
  （整列纵向居中，五字母间距紧凑）——原 script/table/card_widget.gd、doc/coding.md §4
- 王牌去「大/王」角标，改经典小丑牌版式（用户反馈：不要大王小王字样，正常 joker 牌就是
  JOKER，并给出实牌参照——左右两列竖排 JOKER、右列倒置、红黑分大小王、中央小丑）：
  王牌不再绘制角标，JOKER 字样由单列改**左右两列**（右列整列 180° 倒置，逐字母落位镜像），
  像素小丑移到正中；大小王区分仅靠红黑着色（字母与小丑帽同色），与实牌惯例一致；
  普通牌角标/镜像不受影响——原 script/table/card_widget.gd、doc/coding.md §4
- 角标重做 + 旋转对称 + 中央花色调小（用户三点需求：①花色标记与点数不在一条竖线上、
  建议试等宽字体；②中央花色离角标太近应调小；③卡牌应旋转对称、右下角补标记）：
  角标由单 Label「点数\n花色」拆成**每行一个 Label、各居其半区水平居中**——Noto 里花色字形
  全角、点数半角，左对齐必错位，居中才能同轴（等宽拉丁字体不含 ♠♥♣♦ 字形，不采用）；
  卡牌**旋转对称**：右下角同款角标 180° 镜像（pivot_offset=size/2 + rotation 180°），
  王牌角标「大/王」「小/王」同样镜像；中央花色字号 34/26/30→**26/18/22** 并按
  `CENTER_TOP_RATIO` 0.30 下沉（远离上下角标）；像素小丑移到右上（避开右下镜像角标）；
  test_components 角标断言同步新结构（点数/花色分行 + 花色 ≥2 处）——
  原 script/table/card_widget.gd、test/test_components.gd、doc/coding.md §4
- 王牌牌面竖排 JOKER 字样 + 像素小丑（用户需求：大王/小王改竖排 Joker 字样；随后从 3 张
  网络示例图中选定 Balatro 像素小丑作设计参考，程序化重绘不引入图片素材）：`CardWidget`
  王牌面 = 左列竖排 J→O→K→E→R（大王红/小王黑沿用角标着色）+ 右侧 `PixelJester` 8×11 色块
  网格小丑（黄铃帽色区分大小王：大王红帽/小王黑帽；白脸蓝身；整簇先铺深色底再叠色块＝
  像素风描边）；字母逐个 Label 落位（列高五等分，间距确定）——单 Label 的 \n 换行受主题行距
  影响实测行高 ≈1.8× 字号，五行必溢出牌底；角标同步拆「大/王」「小/王」两行竖排（与普通牌
  「点数上花色下」同构，此前大王/小王角标横排两字在紧凑重叠下被后牌盖住）。JOKER 为 ASCII
  字母，子集字集本就含可打印 ASCII，无需重跑字体子集；三档尺寸窗口直摆截图复核
  （test_components 大王红色断言不变仍通过）——原 script/table/card_widget.gd、doc/coding.md §4
- 手牌与出牌紧凑化（用户需求：①手牌再紧凑些；②出的牌照手牌摆法重叠摆、不要摊成全宽横排）：
  手牌相邻牌步距上限 `HandArea.SPACING_MAX` 40→24（露出条宽 = 步距，宽度不足仍向
  SPACING_MIN 8 收紧）；出牌区各家组合弃 HBoxContainer 平铺（separation 4）改手工
  重叠横排——步距直接引用 `HandArea.SPACING_MAX` 保持两处同口径，出牌行与卡牌控件
  均 `MOUSE_FILTER_IGNORE`（重叠区不挡点击）；静态视觉稿 ui-mockup.svg 同步
  （手牌双框收窄 + 牌面条带示意、四家出牌改重叠示意）；test_ui 出牌区断言由
  「数 HBoxContainer 行」改为「数 TrickArea 内真实 CardWidget 牌面」（按内容而非
  结构计数，摆法变动不再破坏断言，BottomCards 翻底弹层按名排除）——
  原 script/table/hand_area.gd、script/table/game_table.gd、test/test_ui.gd、
  static/ui-mockup.svg、doc/coding.md §4
- 卡牌移动端触控调整（用户需求：①花色点数同行改竖排以缩短牌间距；②适当加大牌尺寸，
  兼顾画面与主流移动设备触摸目标）：三档尺寸上调——NORMAL 60×86→72×100、MEDIUM
  50×72→60×86、SMALL 44×64→52×76（iPhone 横屏 letterbox 缩放 ≈0.54 下手牌 ≈39×54pt）；
  角标改竖排（点数上、花色下；王无花色仅单字），`Card` 拆出 `rank_label()`/`suit_label()`
  供角标取值；字号随牌放大（中心 30/22/26→34/26/30、背面哈 32/24/28→36/28/32）；
  连锁同步：信息栏 TrumpSlot 场景 min size 44×64→52×76、出牌区/手牌/揭主飞牌均经
  SIZE_* 常量自动跟随；手牌区布局数学复核（HandRow 高 118px 容纳 NORMAL+BASE_Y，
  27 张扣底阶段最小间距仍可行）——原 core/card.gd、script/table/card_widget.gd、
  script/table/info_sidebar.gd 关联场景 info_sidebar.tscn、
  script/table/trick_history_panel.gd 注记、test/test_components.gd（竖排角标断言）
- iOS 视口看门狗（用户报告：iOS Safari 转屏/回前台后画布偏移黑边——Safari 视口在地址栏
  收合/转屏后分多帧才稳定甚至不触发 resize，Godot 画布按旧视口定格）：export_presets.cfg
  的 html/head_include 追加 iOS UA 门控脚本——orientationchange/visualViewport resize/
  visibilitychange(可见) 触发 scrollTo(0,0) 复位页面偏移并合成 window resize（250/700/
  1500ms 三拍补发），让引擎按稳定后的视口重算画布；仅补发引擎自身监听的事件，无此前
  rAF 垫片的反作用风险；桌面/安卓路径被 UA 门控跳过零影响；产物 grep 验证注入生效——
  原 export_presets.cfg、README.md 移动端节、doc/coding.md §3 ⑥、TODO.md iOS 项
- 居中弹层锚点按场景取（用户报告：房间界面退出时累计分数弹窗歪斜——硬编码桌面十字锚点
  在菜单/大厅场景无意义）：新增 `UiStyle.center_anchor(node)` 统一规则——当前场景为联机
  牌桌（挂 `_net`）用桌面十字中心、非牌桌场景（主菜单/联机菜单/房间大厅）用屏幕正中；
  ScoresDialog/ReconnectOverlay/大厅补电脑确认框三处改走该规则；回归用例补进
  test_ui_online_table（牌桌内=桌面锚点、主菜单下=屏幕正中两断言）——原 script/ui_style.gd、
  script/menu/scores_dialog.gd、script/menu/reconnect_overlay.gd、script/menu/room_lobby.gd、
  doc/coding.md §4、test/test_online.gd
- 换行符统一（用户需求：审查中反复出现换行符修改，保持 AI 写盘与仓库一致）：根因是 Windows
  默认 `core.autocrlf=true`（Git 安装器写入系统级配置）在 checkout 时把仓库 LF 注入成 CRLF
  ——仓库 blob 本就全 LF，工作区却 57 个 CRLF 与 AI 写盘的 LF 混杂；新增 `.gitattributes`
  （`* text=auto eol=lf` 强制 LF；`*.bat -text` 保持仓库原样；otf/png 等显式 binary）+
  本仓库 local `core.autocrlf=false`/`core.eol=lf`（不动全局配置）+ 工作区 55 个文本文件
  CRLF→LF 原地归一（内容零变化仅行尾；bat 保持仓库原样不动；git checkout 类命令对内容
  等价文件不写盘，故用 sed 原地转换）+ `git add --renormalize` 重归一 index 消除假 M——
  原 .gitattributes（新增）、.git/config（local）、55 个工作区文件（仅行尾）
- 大厅选座（用户需求：座位旁加落座按钮，点击挪到那个位置）：协议新增 `sit { seat }`（大厅
  内落座——空位挪入、他人占座互换，成员字典整体对调、昵称/离线态随人走，对局中拒绝）；
  房主座位跟人不跟座（owner_seat 按房主昵称推导，开局/下一局权限校验本就按昵称不受影响）；
  大厅成员行右侧加【落座】按钮（自己所在行不显示、对局中不显示，room_state 广播驱动刷新；
  视觉稿大厅区域同步）——原 net/protocol.gd、server/room_manager.gd（_on_sit）、
  server/host_room.gd（sit/owner_seat）、net/net_client.gd（request_sit）、
  script/menu/room_lobby.gd（_member_row 行改造）、static/ui-mockup.svg、
  test/test_online.gd（test_seat_sit）
- 同昵称快速接管与昵称保留口径（用户需求：断连后凭昵称重建连接，昵称为其保留重连窗口）：
  服务端 `_on_hello` 增加「静默在线成员接管」分支——同昵称 hello 命中在线成员且其 peer
  静默超阈（TAKEOVER_STALE=15s，客户端 5s 心跳 ×3）时释放旧 peer 映射并立即回房，覆盖
  「断连未被扫描判出（半开 TCP 发送不报错）」窗口期内重连首试被「昵称已被占用」阻塞约
  60s 的问题；昵称保留口径明确为「保留窗口 = 重连窗口」（宽限期内随房间保留，重连分支
  先于占用拒绝；房间解散/主动退出或未进房连接静默清理后才释放复用）——原
  server/room_manager.gd（_on_hello/_peer_stale/_release_peer）、net/protocol.gd 注释、
  test/test_online.gd（test_nick_takeover_on_stale）、doc/coding.md §1.12/§5、
  AGENTS.md §6、README.md 联机段

## 2026-11-18

- 联机断线重连闭环（用户需求三项）：①服务端心跳判定阈值 15s→60s（Web 后台标签页暂停
  主循环、心跳停发但连接由浏览器维持，真断连靠探测发送失败即时判定）；掉线成员经旧连接
  发来的任意消息按 pid 匹配离线成员直接复活回房（room_manager._try_revive，无需重新
  hello）；②客户端自动重连：NetClient 掉线（在房间/对局中）不再直接弹窗回菜单，改进
  等待重连弹层（script/menu/reconnect_overlay.gd 新增）+ 3s 定时重试（窗口 150s 与服务端
  宽限对齐），成功依据 hello_ok 新增 rejoined 字段；回前台补发 hello（FOCUS_IN）为 Web
  后台恢复的复活入口；期间 ERR 视为「服务端尚未扫出掉线」留待下轮重试（昵称占用未释放
  的竞态窗口自愈）；服务端离线宽限 120s→180s（用户定夺 3 分钟）、member_offline 附带
  grace 秒数、离线座位回合 5s 快托管（他人不必干等）、回连时在走的回合计时重挂满正常
  时长；牌桌/大厅新增掉线等待与重连提示（member_presence 信号）；③底牌浮层遮挡修复：
  扣底阶段底牌展示 z_index 50→1（只比桌面高一层），出牌历史面板/牌堆弹层显式 z=10
  ——原 server/room_manager.gd、server/host_room.gd、net/protocol.gd、net/net_client.gd、
  script/menu/reconnect_overlay.gd（新增）、script/menu/room_lobby.gd、
  script/table/game_table.gd、script/table/trick_history_panel.gd、script/table/pile_viewer.gd、
  test/test_online.gd（自动重连/复活/快托管三用例；既有 drop 用例经 auto_reconnect=false
  保持旧路径）、test/test_ui.gd（底牌层级回归用例）
- Web 壳清理与主菜单文案：移除导出壳注入的左上角诊断角标 #sbd-diag（墙钟/rAF/分辨率
  统计，CSS 规则、DOM 创建与计数循环整体删除，一并清掉历史遗留的残串行；全屏按钮与
  iOS 提示保留）；主菜单标题「三打一单机版」改「三打一」——原 export_presets.cfg
  （html/head_include）、scene/menu/main_menu.tscn
- 昵称改在线占用制：只与同时在线的玩家互斥（活跃 peer；存活房间成员含离线宽限期经
  重连分支承接），掉线经扫描清理即释放、可随时复用；废除全局永久注册表（store.gd 删
  players 表与 has_player/register_player，载入旧文件即丢弃遗留 players 键；房间留档
  与累计分持久化不变）——原 server/room_manager.gd（_on_hello 拒绝条件）、
  server/store.gd、server/server_main.gd 与 server/host_room.gd 注记、
  scene/menu/online_menu.tscn（标签文案）、test/test_online.gd（存储用例去注册断言、
  昵称用例改在线占用语义并新增掉线释放复用断言）
- 队友无主后垫牌迭代：闲家有主但队友已公示无主时，主牌分（带分主牌）降为可垫档、
  无分大牌主照旧保留（主牌集中在我与庄家手中，小分主守不住）——原 core/ai_play.gd
  垫牌排序新增 mate_void 通道
- 闲家无主垫牌迭代：无主时 5 与无分牌同档尽早甩出（留 5 无赢张价值）；聚焦清一门
  「队友已垫大牌（≥K）且本家无赢张（顶 ≤Q）」的副花色（守门对该门失效）——原
  core/ai_play.gd 两处垫牌断言与甩打轮断言按新基准更新（♥5 不再受无分牌保护）
- 叫分扫荡概率模型（`AiBidding.sweep_prob`）落地：假想定主估「以对/拖抽干闲家主牌」
  概率，上探档 P≥0.30/0.60/0.85 → 165/180/200；特批参与 P≥0.5 且 EV>−2.0；极端
  P≥0.85 无视 EV 放手（探 200 与放宽参与均为用户定夺）。原注记散于
  core/ai_bidding.gd、test/test_ai_policy.gd
- 行为翻转：165/180 档旧版「全负 EV 一律放弃」→ 扫荡概率高的手逐级跟叫（满编四王手
  跟至封顶 200；对手加叫按 Δ=(叫分−130)×0.04 折算常主证据即时压回）。原注记于
  test/test_ai_policy.gd
- 校准复跑验证：出牌层自 83cb294 换表后零改动，4200 局满格复测 24 格差异均在采样噪声
  内 → 基线无漂移，BID_CALIB 维持不动；校准工具样本量 60→200 局/格（详见工程计划
  「校准复跑验证」节）
- 规范建立：代码文件禁更新记录式注释，历史注记迁入本文档（本条即迁出动作本身）
- 文档引用令牌制落地：代码注释引用文档一律用短令牌（[规N]/[码N]/[构N]/[史]/[划N]），
  不再写完整路径——注册表单一事实源在 AGENTS.md §5（代理每次会话自动加载 = 天然解码表），
  `test_doc_tokens_valid` 校验令牌已注册且节号真实存在于目标文档「## N.」标题；原 12 处
  路径式引用迁为令牌（ui_style / trump_rank_picker / hand_area / table_view / store /
  host_room / test_components / test_architecture / ui_test_base / test_ui）

## 2026-11-17

- AI 角色化策略迭代（core/ai_play.gd、test/test_ai_policy.gd）：
  - 闲家提前下分门槛 `_unseen_can_beat`：未现身牌中仍有同型能压过庄家当前牌才下分
    （单张比牌力 / 对子同身份两张更高 / 拖拉机相邻两对更高；副牌轮未现身主牌同型可杀）
  - 庄家扣底平衡细化：保留顶牌最强（平手取更长）且 ≥2 张的副花色整门作赢张引擎，
    分牌随门保留；常主不扣
  - 闲家垫牌守门协调 `_teammate_shed_suits`：队友以垫牌角色累计 ≥2 张的副花色视为
    「在清该门」，本家自由垫牌避开同门
  - 垫牌花色牌力三档分级：顶 ≤10 尽早清理 / 顶 J~Q 中性 / 含 K~A 更多保留；
    分级优先于守门避让与逐张牌力
  - 领出角色化重写 + 增补：7.3 甩牌（三家公示无主甩主牌）、庄家持有花色加成（持续消耗
    其副牌）、无组合时单张试探（确定剩牌领该门最大带分试探 / 不确定领 A/Q 大牌）
  - 甩牌上限（用户定夺：太多看不清）：一次最多 4 张，主牌更多时下一轮继续甩
- 叫分平滑化：EV 校准表只定「愿叫上限档」，实际叫分一律当前最高 +5 逐轮递进（弃跳档）
  （core/ai_bidding.gd）
- 叫分重校准：守门协调 + 牌力分级 + 下分门槛细化出牌策略下 ×2 轮加权定稿 BID_CALIB
  （强牌 130/135/150 = +0.17/+0.15/+0.33，150 档最优；165+ 明确负，愿叫上限档 150）
- 规则 7.3 无主公示/主牌甩打增补（core/follow_rule.gd、core/game.gd、core/trick.gd、
  test/test_follow.gd、test/test_game.gd）：领出者之外三家均无主牌时可一次甩出多张
  主牌单牌，等同连续单张；甩打轮其余三家垫相同张数
- UI（script/table/）：
  - 揭主双飞 `TrumpReveal`：叫主完成瞬间主 R 牌面与皇冠同现中央，牌面飞至信息栏
    主牌位，落位回调才把主牌放进信息栏（此前即时出现无过程）
  - AI 庄家扣底节奏 `AI_DISCARD_DELAY=1.0`：关键决策点多停约 1 秒，太快看不清翻底
  - 皇冠人类落点 `CROWN_HUMAN_TARGET=(0.108,0.749)`：手牌上方按钮行、牌堆按钮右侧，
    不遮挡手牌（原落点遮手牌）
  - 「牌堆」入口移至「历史」右侧同一行（原皇冠下方会遮挡手牌）；`PileViewer` 重做：
    原按座位悬停/钉住的自身历史弹层移除，悬停粘滞 `HIDE_DELAY=0.1s`（用户定夺 0.1s）
  - `SeatPanel` 悬停查看历史路径移除，出牌历史改走 `TrickHistoryPanel`（重做：十字
    摆位一轮四家出牌、翻轮次四按钮、✕/点击窗口外遮罩关闭、状态驱动就地收敛页码）
- 修复/回归（test/test_ui.gd、test/test_components.gd）：
  - `HandArea.render` 剪除陈旧选中引用：「牌不在手中」整局卡死（快速连打/暂停期出牌
    的渲染竞争留下已打出牌的引用，后续提交全被 NOT_IN_HAND 拒绝）
  - `VoidStamp` 用 `top_level` 脱离布局树：曾是 PanelContainer 直接子件被整面填充布局
    拽到左上角压住姓名
  - 底牌入手即选中（人类庄家翻底后 `select_cards(engine.kitty)` 预选）
  - 选牌跨轮保留：`begin_select` 仅模式切换时清空，同模式续轮不清
  - 出牌提交成功后按钮立即隐藏：结算停留期内下一个 `*_required` 处理器 await 挂起，
    旧「出牌」按钮曾挂满整个停留期且可再点

## 2026-11-16

- 规则修订（R=A 特例）：R 为 A 时 A 即常主，同花色的 A 对与 2 对相邻（A~2 连，含副
  花色 AA22 与主花色 AA22 同判合法）；AA22 在其花色的同类拖拉机中排最小（如主牌
  AA22 < 主牌 7788）。原注记于 core/combo.gd、test/test_combo.gd
