class_name AiBidding
extends RefCounted
## AI 叫分策略（M2 基线；M3 可升级为蒙特卡洛评估）。
## 数据进/决策出：不持有引擎引用、不读引擎内部状态，随机源由调用方注入——
## 联机服务端可按玩家独立实例化（M4 预留）。


const BID_PASS := -1  ## 放弃标识（与 GameEngine.BID_PASS 同值；此处自持以解耦引擎）
const BASE_BID := 130  ## 抓牌庄家底叫（与 Auction.DEALER_BASE_BID 同值；自持解耦）


## ── 扫荡概率模型（探 200 与放宽参与为用户定夺；上探三档门槛按实测 P 分布
## 设定——mean P≈0.68、39% 手 ≥0.75，远高于旧设计锚点 0.4~0.55，见 [史]）──
## 规则依据 7.2 跟牌强制：庄家连续领主牌对/拖拉机，闲家有主必须跟，每轮按领出
## 张数 1:1 抽干——扫荡成立 ⇔ 我方持主 ≥ 每家闲家持主。概率抬升愿叫上限档
## （≥0.92→165 / ≥0.97→180 / ≥0.985→200）并在 ≥0.7 时特批参与（EV 弱负也叫）。
## 规则 9 胜线 205：叫 200 时闲家只需捉 5 分，即使扫荡成功也几乎守不住，
## 故 200 仅由资格档（≥SWEEP_TOP_P）按手牌签抽比例冲顶（顶分不纯 EV 驱动）。
## 实测锚点（1200 手探针，闯底补对口径）：平均 P≈0.73、
## P≥0.75 约 51%、P≥0.55 约 59%、P≥0.92 约 22%；四王/长主强手 ≈0.9+；对手加叫压低明显。
## 模型 P 在顶端饱和（P≥0.985 与 P=1.0 的手同为约 10%，无法再分档），且「抽干主牌」
## 的把握不等于「闲家零捉分」：200 成交局的庄家零捉分率实测仅约 25%，故不设恒冲顶档。
const SWEEP_SLOPE := 0.10         ## 持主余量（张）→ 概率斜率
const SWEEP_SPREAD := 2.0         ## 「最大一家持主」高于均摊的散布余量
const EVIDENCE_SLOPE := 0.06      ## 对手加叫每 1 分折算的期望持主增量
const CTRL_BASE := 0.30           ## 控制系数基底（全低散主牌时领出压不住）
const CTRL_PER_PAIR := 0.08       ## 每个主牌对子的控制加成
const CTRL_PER_TRACTOR := 0.20    ## 每个主牌拖拉机的控制加成
const CTRL_PER_PERMANENT := 0.06  ## 每张常主（王/2/R）的控制加成
const CTRL_PERMANENT_CAP := 8     ## 常主控制加成封顶张数
const SWEEP_GATE_P := 0.7         ## 扫荡特批参与门槛（概率）：低于此概率的手不因
                                  ## 扫荡而参与叫分（用户定夺收紧，控 150+ 出现率）
const SWEEP_GATE_FLOOR := -2.0    ## 扫荡特批允许的 EV 下限，按**实际加叫档**（现最高 +5）
                                  ## 的校准收益判定：加叫即按该档成交，不必为剩余档里
                                  ## 噪声抬高的某一档买单；特批参与的手爬到加叫档 EV
                                  ## 跌破本下限为止
const SWEEP_GATE_TIGHT_FROM := 165  ## 特批收紧起点档：≥ 此档只认噪声区下沿（校准表顶档
                                    ## 165 及以上各档 −1.0~−2.1 互相矛盾、无可信梯度，
                                    ## 统称明确负）——不再凭特批爬向 200
const SWEEP_GATE_FLOOR_HIGH := -0.6
const SWEEP_EXTREME_P := 0.985     ## 扫荡上探 200 档的资格门槛（_sweep_cap；只抬愿叫上限，
                                    ## 是否跟到顶仍取决于 EV/特批/放手）
const SWEEP_TOP_P := 0.97          ## 冲顶放手资格门槛（无证据口径，与 180 上探档同档）
const SWEEP_TOP_CHANCE := 0.35     ## 资格手放手冲 200 的签抽比例：资格档按手牌签抽固定
                                   ## 比例无视 EV 冲顶（顶分不纯 EV 驱动，用户定夺）；
                                   ## 放手只豁免 EV、不豁免对手加叫证据（带证据的把握跌破
                                   ## SWEEP_GATE_P 即回落为普通手）


## 手牌强度评分（叫主前，不区分主副）：王/2/A/K 加权 + 对子 + 潜在拖拉机；
## 集中手按高分计对子——主攻花色牌多、潜在副牌少（定主后 2 全归主牌类）的手
## 持主占比高、闲家主牌散薄，更少的对子即可扫荡完其它家
static func hand_strength(hand: Array) -> int:
	var score := 0
	var groups := Combo.pair_groups(hand)
	for key in groups:
		var g: Array = groups[key]
		var c: Card = g[0]
		match c.rank:
			Card.RANK_BIG_JOKER: score += 30
			Card.RANK_SMALL_JOKER: score += 24
			Card.RANK_2: score += 7
			Card.RANK_A: score += 5
			Card.RANK_K: score += 2
	# 集中度：普通花色张数最多者为主攻门；潜在副牌 = 手牌 − 主攻门 − 王 − 其余门的 2
	var suit_count := {}
	var jokers := 0
	for c in hand:
		if c.suit == Card.Suit.JOKER:
			jokers += 1
		else:
			var k := "%d" % c.suit
			suit_count[k] = int(suit_count.get(k, 0)) + 1
	var dominant := 0
	var dominant_key := ""
	for k in suit_count:
		if int(suit_count[k]) > dominant:
			dominant = int(suit_count[k])
			dominant_key = k
	var side := hand.size() - dominant - jokers
	for c in hand:
		if c.suit != Card.Suit.JOKER and c.rank == Card.RANK_2 and "%d" % c.suit != dominant_key:
			side -= 1
	var concentrated := dominant >= 6 and side <= 8
	for key in groups:
		var g: Array = groups[key]
		if g.size() >= 2:
			score += 10 if concentrated and "%d" % g[0].suit == dominant_key else 6
	# 同花色相邻对（潜在拖拉机；K~A 禁连不计）
	var pairs_by_suit := {}
	for key in groups:
		var g: Array = groups[key]
		if g.size() >= 2:
			var k := str(g[0].suit)
			if not pairs_by_suit.has(k):
				pairs_by_suit[k] = []
			pairs_by_suit[k].append(g[0].rank)
	for k in pairs_by_suit:
		var ranks: Array = pairs_by_suit[k]
		ranks.sort()
		for i in ranks.size() - 1:
			if ranks[i + 1] - ranks[i] == 1 and not (ranks[i] == Card.RANK_K and ranks[i + 1] == Card.RANK_A):
				score += 9
	return score


## ── 叫分校准模型（test/calibrate_bidding.gd 产出：全档位口径——130 底叫 +
## 135~200 每 5 分档 × 4 强度桶 = 60 格无空缺，600 局/格 + 沿档位单调不增拟合）──
## 庄家平均收益（B=1）按「叫分档 × 手牌强度桶」查表；桶 [0,35)/[35,50)/[50,65)/[65,∞)，
## 插值中心近似 17.5/42.5/57.5/82.5。单调拟合依据规则 9：同一手牌下低叫分的结果恒
## 不差于高叫分，期望收益沿档位不增——逐格独立采样的噪声尖峰不再牵引 argmax。
## 校准结论：顶档（[65,∞)）130 持平（+0.01）、135 落噪声区（−0.40）、140~145 −0.59、
## 150 −0.71、155~160 −1.32、165~175 −1.61、180~190 −1.97、195~200 −2.39——主动档
## 全负，强手开叫靠扫荡特批与噪声区；第三桶 135 起 −2.16 已跌破特批下限（−2.0），
## 中低桶各档全负。
## 实际叫分仍 最高+5 平滑递进。校准值受出牌策略水平约束：出牌策略迭代后需重跑。
## 叫分校准表（工具 test/calibrate_bidding.gd；值 = 强制叫分下庄家平均收支 B（三人合计
## ±3×级数）；重训史归 [史] 与工程计划校准节）
const BID_CALIB := {
	130: [-4.42, -2.83, -1.8, 0.01],
	135: [-4.43, -3.11, -2.16, -0.4],
	140: [-4.52, -3.13, -2.24, -0.59],
	145: [-4.52, -3.34, -2.64, -0.59],
	150: [-4.87, -3.81, -3.07, -0.71],
	155: [-4.87, -3.81, -3.29, -1.32],
	160: [-5.16, -3.88, -3.29, -1.32],
	165: [-5.4, -3.99, -3.54, -1.61],
	170: [-5.45, -4.36, -3.74, -1.61],
	175: [-5.46, -4.56, -3.95, -1.61],
	180: [-5.51, -4.56, -3.95, -1.97],
	185: [-5.51, -4.67, -3.96, -1.97],
	190: [-6.09, -4.67, -4.15, -1.97],
	195: [-6.09, -4.67, -4.2, -2.39],
	200: [-6.09, -5.16, -4.84, -2.39],
}
const CALIB_CENTERS := [17.5, 42.5, 57.5, 82.5]


## 查表插值：给定叫分与手牌强度，返回校准的庄家平均收益
static func _calib_gain(b: int, s: float) -> float:
	var row: Array = BID_CALIB[b]
	if s <= CALIB_CENTERS[0]:
		return row[0]
	for i in range(CALIB_CENTERS.size() - 1):
		if s <= CALIB_CENTERS[i + 1]:
			var t: float = (s - CALIB_CENTERS[i]) / (CALIB_CENTERS[i + 1] - CALIB_CENTERS[i])
			return lerp(row[i], row[i + 1], t)
	return row[3]


## 扫荡对手主牌的概率估计。
## opponent_raises 为对手主动加叫值列表（>130，每座位取最新值，可空 = 无证据）。
## 流程：假想定主（复用 AiPlay.choose_trump，即拍后我会做的选择）→ 手中主牌 m →
## 底牌期望主（底牌 8 张来自未见牌，按比例取期望；加叫者常主「锁」在手不落底 →
## 即时下调）→ 我方期望持主 M（扣底策略不扣常主，仅被迫时扣 → 19 封顶）→
## 闯底补对（真主类单张的价值对落底命中期望，按对子权重并入控制）→
## 对手最大持主估计 est_max（加叫者按 均摊+增量 抬升，其余对手分摊剩余）→
## 控制系数 C（常主与对/拖决定领出能否持续压制）→ P = 基础概率 × C。
static func sweep_prob(hand: Array, opponent_raises: Array = []) -> float:
	var hypo: Dictionary = AiPlay.choose_trump(hand)
	var hypo_suit: int = hypo.suit
	var hypo_rank: int = hypo.rank
	var trump := TrumpInfo.new(hypo_suit, hypo_rank)
	var trump_cards: Array = []
	for c in hand:
		if trump.is_trump(c):
			trump_cards.append(c)
	# 全副牌主数：R=2 时 2 与 R 重合（王 4 + 二/R 8 + 主花色普通 18）；否则 36
	var total_trump := 30 if trump.rank == Card.RANK_2 else 36
	# 加叫证据：对手叫分 r → 期望持主增量 Δ=(r−130)×0.04，汇总为「锁走」的持主
	var deltas: Array = []
	var locked := 0.0
	for r in opponent_raises:
		var rv: int = r
		var d: float = float(rv - BASE_BID) * EVIDENCE_SLOPE
		deltas.append(d)
		locked += d
	# 底牌期望主：底牌 8 张来自 84−手牌数 张未见牌；加叫者锁走的常主不在其中
	var unseen := 84 - hand.size()
	var pool := float(total_trump - trump_cards.size())
	var kitty0: float = 8.0 * pool / float(unseen)
	var kitty: float = 8.0 * maxf(pool - locked, 0.0) / float(unseen)
	var m_expect: float = minf(19.0, float(trump_cards.size()) + kitty)
	var opp_total: float = float(total_trump) - m_expect
	# 对手最大持主估计：无证据均摊为锚，加叫者抬升 Δ，其余对手分摊剩余（主牌总量固定）
	var base_mu: float = (float(total_trump) - minf(19.0, float(trump_cards.size()) + kitty0)) / 3.0
	var sum_mu_raise := 0.0
	var mu_max := base_mu
	for d in deltas:
		var dv: float = d
		sum_mu_raise += base_mu + dv
		mu_max = maxf(mu_max, base_mu + dv)
	var mu_others: float = maxf(opp_total - sum_mu_raise, 0.0) / float(maxi(3 - deltas.size(), 1))
	var est_max: float = maxf(mu_max, mu_others) + SWEEP_SPREAD
	# 闯底补对：真主类单张的价值对 mate 落底 8 张的命中期望——赢下拍卖即拿底并入，
	# 命中就升级为真对子（还可能接长拖拉机，此处只计成对不外推拖）。每张 mate 在
	# 未见牌中的落底概率 = 8/unseen（超几何边际），对手加叫证据按主池余量折扣
	var value_count := {}
	for c in trump_cards:
		var vk := "%d_%d" % [c.suit, c.rank]
		value_count[vk] = int(value_count.get(vk, 0)) + 1
	var singletons := 0
	for vk in value_count:
		if int(value_count[vk]) == 1:
			singletons += 1
	var kitty_pairs := 0.0
	if pool > 0.0:
		kitty_pairs = float(singletons) * (8.0 / float(unseen)) * (maxf(pool - locked, 0.0) / pool)
	# 控制系数：常主越多领出越必胜；对/拖每轮抽得更多且更难被闲家压过；
	# 闯底补对按对子权重并入（真主类单张多 → 拿底后结构升级的期望）
	var pair_count: float = float(FollowRule.list_pairs(trump_cards, TrumpInfo.CLASS_TRUMP, trump).size()) + kitty_pairs
	var permanent := 0
	for c in trump_cards:
		if trump.is_permanent_trump(c):
			permanent += 1
	var control: float = CTRL_BASE + CTRL_PER_PAIR * pair_count \
		+ CTRL_PER_TRACTOR * float(FollowRule.list_tractors(trump_cards, TrumpInfo.CLASS_TRUMP, trump).size()) \
		+ CTRL_PER_PERMANENT * float(mini(permanent, CTRL_PERMANENT_CAP))
	control = clampf(control, CTRL_BASE, 1.0)
	var margin: float = m_expect - est_max
	return clampf(0.5 + margin * SWEEP_SLOPE, 0.0, 1.0) * control


## 座位叫分值数组 → 对手主动加叫列表。底叫 130 为强制表态不算证据；
## 已放弃对手的历史加叫仍算证据（其确曾持有相应实力）。
static func _opponent_raises(my_seat: int, seat_bids: Array) -> Array:
	var raises: Array = []
	for s in seat_bids.size():
		if s == my_seat:
			continue
		var v: int = seat_bids[s]
		if v > BASE_BID:
			raises.append(v)
	return raises


## 扫荡概率 → 愿叫上限上探档（用户定夺：允许探至封顶 200；门槛 0.92/0.97/0.985
## 为用户体感调低 150+ 出现率后的收紧值（按实测 P 分布重锚：均值 ≈0.73，
## 每手 P≥0.92 约两成；P 分布远高于旧锚点 0.4~0.55——出牌层多轮迭代推高，
## 门槛只能适配现状、模型重锚归 M3））。
## 返回 0 表示不上探（maxi 后维持 EV 表选出的上限档）。
static func _sweep_cap(p: float) -> int:
	if p >= SWEEP_EXTREME_P:
		return 200
	if p >= 0.97:
		return 180
	if p >= 0.92:
		return 165
	return 0


## 手牌身份签抽：由牌值键（含副号）集合派生的稳定伪随机值 [0,1)——同一手牌在
## 整场拍卖中抽签结果一致（放手承诺不因逐轮重算而中途反悔）；键集含副号，
## 不相交的两手牌签必不同。
static func _hand_lottery(hand: Array) -> float:
	var keys: Array = []
	for c in hand:
		keys.append(c.key())
	keys.sort()
	return float(absi(hash("_".join(keys))) % 100000) / 100000.0


## 扫荡特批在某加叫档的 EV 下限：< SWEEP_GATE_TIGHT_FROM 放行弱负（SWEEP_GATE_FLOOR）；
## 自该档起收到噪声区下沿——顶档手 165 及以上各档校准值均为明确负，特批不再抬升
static func _gate_floor(step: int) -> float:
	return SWEEP_GATE_FLOOR_HIGH if step >= SWEEP_GATE_TIGHT_FROM else SWEEP_GATE_FLOOR


## 返回意向叫分或 BID_PASS。
## 策略：校准 EV 只用来选出「愿叫上限档」
## ——期望 > 0.2 才愿意叫；-0.6~0.2 噪声区 40% 概率参与；扫荡概率 ≥ SWEEP_GATE_P
## 且**实际加叫档**（现最高 +5）EV 高于该档下限（_gate_floor）时扫荡特批参与。
## 实际叫分 = 当前最高 + 5，逐轮平滑递进到上限档；固有扫荡概率 ≥ SWEEP_TOP_P 的
## 强主手按手牌签抽比例「放手冲顶」（判定不随对手加叫变化、放手后无视 EV 直上 200，
## 资格档一律签抽、无恒冲顶档）；未放手的手按带证据的 _sweep_cap 抬升上限（对手加叫
## 即时压低概率）。my_seat/seat_bids 提供拍卖叫分证据（缺省 = 无拍卖证据）。
static func choose_bid(hand: Array, highest_bid: int, rng: RandomNumberGenerator,
		my_seat := -1, seat_bids: Array = []) -> int:
	var s: float = float(hand_strength(hand))
	var best_b := BID_PASS
	var best_gain := -999.0
	for b in range(BASE_BID + 5, 205, 5):  # 全档位：校准表覆盖 130~200 每 5 分档
		if b <= highest_bid:
			continue
		var g: float = _calib_gain(b, s)
		if g > best_gain:
			best_gain = g
			best_b = b
	if best_b == BID_PASS:
		return BID_PASS
	var sweep_own := sweep_prob(hand)
	var sweep := sweep_prob(hand, _opponent_raises(my_seat, seat_bids))
	# 冲顶放手：资格 = **无证据**的自身扫荡把握 ≥ SWEEP_TOP_P + 手牌签抽命中（两者逐轮稳定）；
	# 放手只豁免 EV，不豁免对手加叫证据——带证据的把握跌破扫荡特批门槛 SWEEP_GATE_P 即回落
	# 为普通手（走 EV/特批路径，及时收手）。签抽保留「顶分不纯 EV 驱动」的赌性通道，
	# 证据门槛使叫到顶的只剩碾压级的手；EV/上限/特批路径同样用带证据的 sweep
	var ambitious := sweep_own >= SWEEP_TOP_P and _hand_lottery(hand) < SWEEP_TOP_CHANCE \
		and sweep >= SWEEP_GATE_P
	var willing := best_gain > 0.2 or (best_gain > -0.6 and rng.randf() < 0.4)
	if not willing and ambitious:
		willing = true  # 放手冲顶：抽干对手主牌的把握足以无视弱负期望（用户定夺）
	if not willing and sweep >= SWEEP_GATE_P and _calib_gain(highest_bid + 5, s) > _gate_floor(highest_bid + 5):
		willing = true  # 扫荡特批：抽干对手主牌的把握足以补偿弱负期望
	if not willing:
		return BID_PASS
	best_b = maxi(best_b, 200 if ambitious else _sweep_cap(sweep))
	var step: int = highest_bid + 5
	if step > 200 or step > best_b:
		return BID_PASS  # 超封顶，或现最高已越过愿叫上限
	return step
