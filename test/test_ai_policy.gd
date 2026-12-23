extends TestBase
## AiPolicy 用例：单项策略 sanity + 30 局种子化自动对局不变量。
## 自动对局中引擎逐一校验 AI 输出，任何非法决策都会使测试失败。


## ============================= 单项策略 =============================

func test_choose_bid_levels(test) -> void:
	AiPolicy.rng.seed = 2026
	# 极强牌（四王 + ♠2 对 + ♥A 对 + ♣K 对，strength=107 → 校准桶 [65,∞)）。
	# 缩水手牌（10 张）假想定主 {♠, R=2}：主牌仅 6 张、扫荡概率 ≈0.45 → 无特批资格，
	# 135 档校准落噪声区（满编 19 张的扫荡特批见 test_sweep_bid_cap）
	var strong: Array = [
		C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1),
		C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 1),
		C(Card.Suit.SPADE, Card.RANK_2, 0), C(Card.Suit.SPADE, Card.RANK_2, 1),
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_K, 1)]
	# 弱牌（无大牌无对子）→ 完全不参与
	var weak: Array = [
		C(Card.Suit.CLUB, Card.RANK_5, 0), C(Card.Suit.CLUB, Card.RANK_7, 0),
		C(Card.Suit.DIAMOND, Card.RANK_8, 0), C(Card.Suit.DIAMOND, Card.RANK_9, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.HEART, Card.RANK_8, 0),
		C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_7, 0)]
	test.eq(AiPolicy.choose_bid(weak, 130), GameEngine.BID_PASS, "弱牌放弃")
	# 中等牌（大王 + A 对 + K 对 + 2；strength=56、扫荡概率 ≈0.20 不及任何门槛）
	var medium: Array = [
		C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.SPADE, Card.RANK_A, 0),
		C(Card.Suit.SPADE, Card.RANK_A, 1), C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1),
		C(Card.Suit.CLUB, Card.RANK_Q, 0), C(Card.Suit.DIAMOND, Card.RANK_2, 0),
		C(Card.Suit.SPADE, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_8, 0)]
	# 策略口径：校准 EV 定愿叫上限档、扫荡概率按档特批上探；
	# 叫分一律 最高+5 平滑递进，不跳档
	# 顶档 135 校准 −0.40 落噪声区（−0.6~0.2）→ 40% 概率参与（扫荡概率 ≈0.45 无特批）
	AiPolicy.rng.seed = 1
	test.eq(AiPolicy.choose_bid(strong, 130), 135, "强牌开叫：135 落噪声区，抽中即参与")
	AiPolicy.rng.seed = 2
	test.eq(AiPolicy.choose_bid(strong, 130), GameEngine.BID_PASS, "强牌开叫：噪声区未抽中 → 放弃")
	# 有人已叫 135 且我极强 → 140 档 −0.59 仍在噪声区 → 40% 概率参与或放弃（两可断言）
	AiPolicy.rng.seed = 7
	var near_cap: int = AiPolicy.choose_bid(strong, 135)
	test.check(near_cap == GameEngine.BID_PASS or near_cap == 140,
		"上限档附近：放弃或 +5 平滑（实际 %s）" % str(near_cap))
	test.eq(AiPolicy.choose_bid(strong, 165), GameEngine.BID_PASS, "剩余档全部明确负 → 165 起放弃")
	test.eq(AiPolicy.choose_bid(strong, 180), GameEngine.BID_PASS, "180 起越档 → 放弃")
	# 中等牌：135 档校准 −2.25 明确负、扫荡概率不足无特批 → 放弃
	test.eq(AiPolicy.choose_bid(medium, 130), GameEngine.BID_PASS, "中等牌负 EV 无特批 → 放弃")


## ── 扫荡模型 fixture（探针实测值定格；填充张不成对不计强度）──

func _filler9() -> Array:
	return [
		C(Card.Suit.DIAMOND, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0), C(Card.Suit.DIAMOND, Card.RANK_9, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0), C(Card.Suit.CLUB, Card.RANK_9, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.HEART, Card.RANK_8, 0), C(Card.Suit.SPADE, Card.RANK_7, 0)]


## 四王 + ♠2 对 + ♥A 对 + ♣K 对补满 19 张：假想定主 {♥, R=2}，主牌 10 张、P≈0.96
func _sweep_strong19() -> Array:
	return [
		C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1),
		C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 1),
		C(Card.Suit.SPADE, Card.RANK_2, 0), C(Card.Suit.SPADE, Card.RANK_2, 1),
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_K, 1)] + _filler9()


## ♥ 五连对（AA KK QQ JJ 1010）+ 大王对补满 19 张：主牌 14 张、P≈1.0（对加叫免疫）
func _sweep_loaded() -> Array:
	return [
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1),
		C(Card.Suit.HEART, Card.RANK_Q, 0), C(Card.Suit.HEART, Card.RANK_Q, 1),
		C(Card.Suit.HEART, Card.RANK_J, 0), C(Card.Suit.HEART, Card.RANK_J, 1),
		C(Card.Suit.HEART, Card.RANK_10, 0), C(Card.Suit.HEART, Card.RANK_10, 1),
		C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1)] + _filler9()


## 单王 + 双 A 对双 K 对散配补满 19 张：主牌仅 7 张、P≈0.38（强而主薄，不上探）
func _sweep_thin() -> Array:
	return [
		C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0),
		C(Card.Suit.SPADE, Card.RANK_A, 0), C(Card.Suit.SPADE, Card.RANK_A, 1),
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_K, 1),
		C(Card.Suit.DIAMOND, Card.RANK_K, 0), C(Card.Suit.DIAMOND, Card.RANK_K, 1)] + _filler9()


## ♥ 长套无王（AA KK QQ JJ 10 9 + ♥7♥8）补满 19 张：主牌 12 张四连对、P≈1.0、
## strength=65（集中手对子加分口径）
func _sweep_long_suit() -> Array:
	return [
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1),
		C(Card.Suit.HEART, Card.RANK_Q, 0), C(Card.Suit.HEART, Card.RANK_Q, 1),
		C(Card.Suit.HEART, Card.RANK_J, 0), C(Card.Suit.HEART, Card.RANK_J, 1),
		C(Card.Suit.HEART, Card.RANK_10, 0), C(Card.Suit.HEART, Card.RANK_9, 0)] + _filler9()


## 放手资格档 fixture：四王 + ♠2 对 + ♥A 对 + ♣K 对 + ♦A 补满 19 张（strength=112、
## 固有 P≈0.977 ≥ 0.97 资格档）；与 _sweep_top_miss 仅差一张填充牌
## （♦7/♦8 互换），签抽一中一未中（签抽前提由用例自锁断言，不写死数值）
func _sweep_top_fire() -> Array:
	return [
		C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1),
		C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 1),
		C(Card.Suit.SPADE, Card.RANK_2, 0), C(Card.Suit.SPADE, Card.RANK_2, 1),
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_K, 1),
		C(Card.Suit.DIAMOND, Card.RANK_A, 0),
		C(Card.Suit.DIAMOND, Card.RANK_8, 0), C(Card.Suit.DIAMOND, Card.RANK_9, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0), C(Card.Suit.CLUB, Card.RANK_9, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.HEART, Card.RANK_8, 0), C(Card.Suit.SPADE, Card.RANK_7, 0)]


## 放手资格档·签抽未中 fixture（结构与 _sweep_top_fire 相同、仅 ♦7/♦8 互换）
func _sweep_top_miss() -> Array:
	return [
		C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1),
		C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 1),
		C(Card.Suit.SPADE, Card.RANK_2, 0), C(Card.Suit.SPADE, Card.RANK_2, 1),
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_K, 1),
		C(Card.Suit.DIAMOND, Card.RANK_A, 0),
		C(Card.Suit.DIAMOND, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_9, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0), C(Card.Suit.CLUB, Card.RANK_9, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.HEART, Card.RANK_8, 0), C(Card.Suit.SPADE, Card.RANK_7, 0)]


## ♥ KQJ10 四连对 + ♠A 单张补满 19 张：主牌 9 张、P≈0.74，135 档校准 −2.12 跌破特批下限（不开叫 fixture）
func _sweep_mid_long() -> Array:
	return [
		C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1),
		C(Card.Suit.HEART, Card.RANK_Q, 0), C(Card.Suit.HEART, Card.RANK_Q, 1),
		C(Card.Suit.HEART, Card.RANK_J, 0), C(Card.Suit.HEART, Card.RANK_J, 1),
		C(Card.Suit.HEART, Card.RANK_10, 0), C(Card.Suit.HEART, Card.RANK_10, 1),
		C(Card.Suit.HEART, Card.RANK_9, 0),
		C(Card.Suit.SPADE, Card.RANK_A, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0), C(Card.Suit.CLUB, Card.RANK_9, 0),
		C(Card.Suit.DIAMOND, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0), C(Card.Suit.DIAMOND, Card.RANK_9, 0),
		C(Card.Suit.DIAMOND, Card.RANK_5, 0),
		C(Card.Suit.SPADE, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_8, 0)]


## 扫荡概率单调性：主牌越多/结构越强概率越高；
## 对手加叫即时压低——每次表态以最新叫分重算，即「及时更新预估概率」
func test_sweep_prob_monotonic(test) -> void:
	var strong19: Array = _sweep_strong19()
	var thin: Array = _sweep_thin()
	var p0: float = AiPolicy.sweep_prob(strong19)
	test.check(p0 >= 0.92, "四王长主手达 165 上探档（放手资格 0.97 / 200 上探档 0.985 均未达，实测 %.2f）" % p0)
	test.check(AiPolicy.sweep_prob(thin) < AiBidding.SWEEP_GATE_P, "散配强牌（主牌仅 7 张）不及特批门槛")
	test.check(AiPolicy.sweep_prob(strong19, [150]) < p0, "对手加叫 150 → 概率下调")
	test.check(AiPolicy.sweep_prob(strong19, [180]) < AiPolicy.sweep_prob(strong19, [150]), "加叫 180 继续下调")
	test.check(AiPolicy.sweep_prob(strong19, [200]) < AiPolicy.sweep_prob(strong19, [180]), "加叫 200 压得最低")


## 扫荡概率 → 愿叫上限上探 + 对手加叫证据压回（门槛与特批为用户定夺）：
## 特批按实际加叫档的校准收益判定、自 165 档收紧到噪声区下沿——扫荡手至多爬到 160，
## 不再凭「剩余档最大 EV」一路奔 200（用户体感「叫到 165 以上就奔着 200 去」）；
## 冲顶只余放手签抽一条通道（见 test_sweep_top_charge_lottery），签抽未中的满灌手不再恒冲顶
func test_sweep_bid_cap_follows_prob(test) -> void:
	AiPolicy.rng.seed = 2026
	var strong19: Array = _sweep_strong19()
	var loaded: Array = _sweep_loaded()
	var thin: Array = _sweep_thin()
	var mid_long: Array = _sweep_mid_long()
	var long_suit: Array = _sweep_long_suit()
	var ev200: Array = [{value = 130, passed = false}, {value = 200, passed = false},
		{value = 0, passed = false}, {value = 0, passed = false}]
	test.eq(AiPolicy.choose_bid(strong19, 130), 135, "扫荡手同样 +5 平滑递进（不跳档）")
	test.eq(AiPolicy.choose_bid(strong19, 155), 160, "扫荡特批：155 档跟叫 160（加叫档校准 −1.32 弱负放行）")
	test.eq(AiPolicy.choose_bid(strong19, 160), GameEngine.BID_PASS,
		"165 档起特批收紧（−1.61 属明确负）→ 收手，不再跟叫 170")
	test.eq(AiPolicy.choose_bid(strong19, 165), GameEngine.BID_PASS, "165 起放弃")
	test.eq(AiPolicy.choose_bid(strong19, 195), GameEngine.BID_PASS,
		"200 档（−2.39）不再凭特批上顶 → 放弃")
	# 对手已叫 200：证据斜率 0.06 压低概率至特批门槛（0.7）之下 → 放弃
	test.eq(AiPolicy.choose_bid(strong19, 155, 0, ev200), GameEngine.BID_PASS,
		"对手已叫 200 → 证据压制 + 特批门槛收紧 → 放弃")
	test.eq(AiPolicy.choose_bid(thin, 165), GameEngine.BID_PASS, "强而主薄（P≈0.38）不上探 → 165 仍放弃")
	# 长主无王：135 档校准 −2.12 已跌破特批下限（−2.0）→ 扫荡概率 0.74 也不开叫
	test.eq(AiPolicy.choose_bid(mid_long, 130), GameEngine.BID_PASS, "135 档跌破特批下限 → 不开叫")
	# 满灌长主手（P=1.0）：签抽未中 → 不再恒冲顶，与普通扫荡手一样止步 160
	test.check(AiBidding._hand_lottery(loaded) >= AiBidding.SWEEP_TOP_CHANCE, "loaded fixture 签抽未中前提")
	test.eq(AiPolicy.choose_bid(loaded, 155), 160, "签抽未中的满灌手：特批爬到 160")
	test.eq(AiPolicy.choose_bid(loaded, 160, 0, ev200), GameEngine.BID_PASS,
		"签抽未中的满灌手对 200 加叫证据收手（不再恒放手叫满）")
	test.eq(AiPolicy.choose_bid(loaded, 195), GameEngine.BID_PASS, "签抽未中：无证据亦不凭特批叫满")
	# 长套无王但结构极强（P=1.0、签抽未中、强度 65 桶间插值）：135/140 档弱负放行，
	# 145 档 −2.02 跌破下限 → 特批爬到 140 为止，不再极端探顶
	test.check(AiBidding._hand_lottery(long_suit) >= AiBidding.SWEEP_TOP_CHANCE, "long_suit fixture 签抽未中前提")
	test.eq(AiPolicy.choose_bid(long_suit, 130), 135, "长套无王：135 档弱负 → 开叫")
	test.eq(AiPolicy.choose_bid(long_suit, 135), 140, "长套无王：140 档弱负 → 跟叫")
	test.eq(AiPolicy.choose_bid(long_suit, 140), GameEngine.BID_PASS, "145 档跌破特批下限 → 收手")
	test.eq(AiPolicy.choose_bid(long_suit, 195), GameEngine.BID_PASS, "签抽未中 + 特批收紧 → 不探顶")


## 放手冲顶签抽（顶分不纯 EV 驱动）：资格档（固有 P ≥ SWEEP_TOP_P，无恒冲顶档——模型 P 在
## 顶端饱和，P=1.0 的手约占一成）按手牌签抽固定比例放手——放手只豁免 EV、不豁免对手加叫
## 证据：带证据的扫荡把握跌破扫荡特批门槛即回落为普通手（及时收手），证据压不下去的
## 碾压手才叫满；未中者走 EV/特批常规通道，特批自 165 档收紧故至多爬到 160。
## fixture 前提（档位、签抽与证据下的把握）全部自锁断言，常量再调不虚
func test_sweep_top_charge_lottery(test) -> void:
	var fire: Array = _sweep_top_fire()
	var miss: Array = _sweep_top_miss()
	var monster: Array = _sweep_monster_fire()
	var ev180: Array = [{value = 130, passed = false}, {value = 180, passed = false},
		{value = 0, passed = false}, {value = 0, passed = false}]
	var ev195: Array = [{value = 130, passed = false}, {value = 195, passed = false},
		{value = 0, passed = false}, {value = 0, passed = false}]
	var ev200: Array = [{value = 130, passed = false}, {value = 200, passed = false},
		{value = 0, passed = false}, {value = 0, passed = false}]
	for h in [fire, miss]:
		var own: float = AiPolicy.sweep_prob(h)
		test.check(own >= AiBidding.SWEEP_TOP_P and own < AiBidding.SWEEP_EXTREME_P,
			"fixture 固有 P=%.4f 应落放手资格档 [%.3f, %.3f)" % [own, AiBidding.SWEEP_TOP_P, AiBidding.SWEEP_EXTREME_P])
	test.check(AiBidding._hand_lottery(fire) < AiBidding.SWEEP_TOP_CHANCE, "fire fixture 签抽命中前提")
	test.check(AiBidding._hand_lottery(miss) >= AiBidding.SWEEP_TOP_CHANCE, "miss fixture 签抽未中前提")
	test.check(AiPolicy.sweep_prob(fire, [180]) < AiBidding.SWEEP_GATE_P, "资格档 fixture 对手 180 加叫后跌破特批门槛前提")
	test.check(AiPolicy.sweep_prob(monster) >= AiBidding.SWEEP_EXTREME_P
		and AiBidding._hand_lottery(monster) < AiBidding.SWEEP_TOP_CHANCE,
		"碾压手 fixture：P=1.0 且签抽命中前提")
	test.check(AiPolicy.sweep_prob(monster, [195]) >= AiBidding.SWEEP_GATE_P,
		"碾压手 fixture：对手 195 加叫证据下把握仍达特批门槛前提")
	# 无证据：放手手一路叫满
	test.eq(AiPolicy.choose_bid(fire, 195), 200, "资格档签抽命中、无证据 → 195 起放手叫满")
	# 对手 180 / 200 加叫证据：放手不豁免证据——资格手把握跌破门槛即收手，与未中手一致
	test.eq(AiPolicy.choose_bid(fire, 175, 0, ev180), GameEngine.BID_PASS,
		"放手手对 180 加叫证据收手（放手只豁免 EV）")
	test.eq(AiPolicy.choose_bid(miss, 175, 0, ev180), GameEngine.BID_PASS,
		"未放手手对 180 加叫证据及时收手")
	test.eq(AiPolicy.choose_bid(fire, 195, 0, ev200), GameEngine.BID_PASS,
		"放手手对 200 加叫证据收手")
	test.eq(AiPolicy.choose_bid(miss, 195, 0, ev200), GameEngine.BID_PASS,
		"未放手手被 200 加叫证据压回（特批门槛下）→ 放弃")
	# 碾压手：证据压不下去 → 对手 180 / 195 加叫仍继续叫满
	test.eq(AiPolicy.choose_bid(monster, 180, 0, ev180), 185, "碾压手对 180 加叫证据继续跟叫")
	test.eq(AiPolicy.choose_bid(monster, 195, 0, ev195), 200, "碾压手对 195 加叫证据仍叫满")
	# 未放手手凭特批只爬到 160——165 档起特批收紧，不奔 200
	test.eq(AiPolicy.choose_bid(miss, 155), 160, "未放手手凭特批爬到 160")
	test.eq(AiPolicy.choose_bid(miss, 160), GameEngine.BID_PASS,
		"未放手手：165 档起特批收紧 → 不奔 200")
	test.eq(AiPolicy.choose_bid(miss, 195), GameEngine.BID_PASS, "未放手手不再凭特批通道叫满")


## 碾压手 fixture：四王 + ♥AAKKQQJJ1010 五连对 + 五张散牌补满 19 张——P=1.0 且持主余量极大，
## 对手 195 加叫证据下带证据的把握仍 ≈0.89（资格档 fire 同口径为 ≈0.54）；签抽命中
func _sweep_monster_fire() -> Array:
	return [
		C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1),
		C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 1),
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1),
		C(Card.Suit.HEART, Card.RANK_Q, 0), C(Card.Suit.HEART, Card.RANK_Q, 1),
		C(Card.Suit.HEART, Card.RANK_J, 0), C(Card.Suit.HEART, Card.RANK_J, 1),
		C(Card.Suit.HEART, Card.RANK_10, 0), C(Card.Suit.HEART, Card.RANK_10, 1),
		C(Card.Suit.DIAMOND, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_9, 1), C(Card.Suit.SPADE, Card.RANK_8, 1)]


func test_choose_trump_prefers_long_suit(test) -> void:
	var hand: Array = [
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1),
		C(Card.Suit.HEART, Card.RANK_Q, 0), C(Card.Suit.HEART, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_9, 0),
		C(Card.Suit.SPADE, Card.RANK_5, 0)]
	var choice: Dictionary = AiPolicy.choose_trump(hand)
	test.eq(choice.suit, Card.Suit.HEART, "选最长最强花色为主")
	test.eq(choice.rank, Card.RANK_A, "R 选成对点数")


func test_choose_discard_prefers_side_points(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand: Array = [
		C(Card.Suit.SPADE, Card.RANK_A, 0), C(Card.Suit.SPADE, Card.RANK_A, 1),  # 主牌保留
		C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0),                              # 常主保留
		C(Card.Suit.CLUB, Card.RANK_10, 0), C(Card.Suit.HEART, Card.RANK_5, 0),  # 副牌分入底
		C(Card.Suit.DIAMOND, Card.RANK_K, 0), C(Card.Suit.DIAMOND, Card.RANK_K, 1),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.HEART, Card.RANK_8, 0),
		C(Card.Suit.DIAMOND, Card.RANK_9, 0), C(Card.Suit.DIAMOND, Card.RANK_J, 0),
		C(Card.Suit.CLUB, Card.RANK_Q, 0)]
	var discard := AiPolicy.choose_discard(hand, trump)
	test.eq(discard.size(), 8, "扣 8 张")
	for c in discard:
		test.check(not trump.is_trump(c), "不扣主牌：" + c.label())
	for key in [["♣", Card.Suit.CLUB, Card.RANK_10], ["♥5", Card.Suit.HEART, Card.RANK_5], ["♦K", Card.Suit.DIAMOND, Card.RANK_K]]:
		var found := false
		for c in discard:
			if c.suit == key[1] and c.rank == key[2]:
				found = true
				break
		test.check(found, "分牌 %s 入底" % key[0])


## 扣底保留一门（平衡细化）：顶牌最强的副花色整门尽量保留，
## 其余副牌分牌优先入底；保留门只在其余副牌凑不满时才从最弱处扣
func test_choose_discard_keeps_strongest_side_suit(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand: Array = [
		C(Card.Suit.DIAMOND, Card.RANK_A, 0), C(Card.Suit.DIAMOND, Card.RANK_K, 0),
		C(Card.Suit.DIAMOND, Card.RANK_Q, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0),
		C(Card.Suit.DIAMOND, Card.RANK_7, 0),
		C(Card.Suit.CLUB, Card.RANK_10, 0), C(Card.Suit.CLUB, Card.RANK_5, 0),
		C(Card.Suit.CLUB, Card.RANK_J, 0), C(Card.Suit.CLUB, Card.RANK_8, 0), C(Card.Suit.CLUB, Card.RANK_7, 0),
		C(Card.Suit.SPADE, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_8, 0), C(Card.Suit.SPADE, Card.RANK_J, 0),
		C(Card.Suit.HEART, Card.RANK_2, 0), C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)]
	var discard := AiPolicy.choose_discard(hand, trump)
	test.eq(discard.size(), 8, "扣 8 张")
	var buried := {}
	for c in discard:
		buried["%d_%d" % [c.suit, c.rank]] = true
	# ♦ 顶牌 A 最强 → 整门尽量保留：♦A/♦K 留在手（K 分牌随门保留），只从最弱处扣 ♦7♦8♦Q
	var expected := {}
	var spec := [
		[Card.Suit.CLUB, Card.RANK_10], [Card.Suit.CLUB, Card.RANK_5], [Card.Suit.CLUB, Card.RANK_J],
		[Card.Suit.CLUB, Card.RANK_8], [Card.Suit.CLUB, Card.RANK_7],
		[Card.Suit.DIAMOND, Card.RANK_Q], [Card.Suit.DIAMOND, Card.RANK_8], [Card.Suit.DIAMOND, Card.RANK_7]]
	for k in spec:
		expected["%d_%d" % [k[0], k[1]]] = true
	test.eq(buried, expected, "♣ 全部入底（分牌优先）+ ♦ 最弱三张，♦A♦K 留在手")
	for c in discard:
		test.check(not trump.is_trump(c), "不扣主牌：" + c.label())
	# 无 ≥2 张的副花色（不成「一种」）→ 退回旧口径：分牌优先入底
	var hand2: Array = [
		C(Card.Suit.DIAMOND, Card.RANK_A, 0), C(Card.Suit.CLUB, Card.RANK_5, 0),
		C(Card.Suit.SPADE, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_8, 0),
		C(Card.Suit.SPADE, Card.RANK_10, 0), C(Card.Suit.SPADE, Card.RANK_J, 0),
		C(Card.Suit.SPADE, Card.RANK_Q, 0), C(Card.Suit.SPADE, Card.RANK_K, 0),
		C(Card.Suit.HEART, Card.RANK_2, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0)]
	var discard2 := AiPolicy.choose_discard(hand2, trump)
	test.eq(discard2.size(), 8, "扣 8 张")
	test.check(discard2.has(hand2[1]), "分牌 ♣5 优先入底")
	test.check(discard2.has(hand2[0]), "无保留门时副牌 ♦A 顺手入底")


## 垫牌守门协调：队友（含人类 0 号位）累计垫 ≥2 张的副花色 =「在清该门」，
## 本家自由垫牌避开同门（分值打平时生效）——每门副牌至少留一家闲家，末局能压庄家剩牌
func test_defender_discard_avoids_teammate_shed_suit(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0)]
	# 庄家（座位 2）领小王单张；我（座位 1 闲家）无主 → 自由垫 1 张
	var plays := [{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)], role = FollowRule.Role.LEAD}]
	# 历史：♥ 对子轮中队友丁（座位 3）无 ♥ 垫了 ♣J♣8 → 推断其在清 ♣（♣9 是常主 R，不能作 ♣ 证据）
	var history := [{plays = [
		{seat = 2, cards = [C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1)], role = FollowRule.Role.LEAD},
		{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_Q, 0), C(Card.Suit.HEART, Card.RANK_Q, 1)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_J, 0), C(Card.Suit.HEART, Card.RANK_J, 1)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_J, 0), C(Card.Suit.CLUB, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD}], winner = 2}]
	var shed := AiPlay._teammate_shed_suits(history, trump, 1, 2)
	test.check(shed.has(Card.Suit.CLUB), "推断队友在清 ♣")
	test.check(not shed.has(Card.Suit.HEART), "跟牌花色不算垫牌清门")
	var play := AiPlay.choose_play(hand, trump, plays, 1, 2, history)
	test.eq(play, [hand[1]], "队友清 ♣ → 我垫 ♦8 不垫 ♣7（留 ♣ 守门）")
	# 无此情报 → 仍垫最低牌力 ♣7（旧行为）
	var play2 := AiPlay.choose_play(hand, trump, plays, 1, 2)
	test.eq(play2, [hand[0]], "无情报时仍垫最低 ♣7")
	# feed 喂分不受协调影响：队友领先时，avoid 同门的分牌照喂
	var hand3 := [C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_5, 0)]
	var plays3 := [{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_A, 0)], role = FollowRule.Role.LEAD}]
	var history3 := [{plays = [
		{seat = 2, cards = [C(Card.Suit.DIAMOND, Card.RANK_A, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_J, 0), C(Card.Suit.CLUB, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD},
		{seat = 0, cards = [C(Card.Suit.DIAMOND, Card.RANK_K, 0)], role = FollowRule.Role.DISCARD},
		{seat = 1, cards = [C(Card.Suit.DIAMOND, Card.RANK_Q, 0)], role = FollowRule.Role.DISCARD}], winner = 2}]
	var play3 := AiPlay.choose_play(hand3, trump, plays3, 1, 2, history3)
	test.eq(play3, [hand3[1]], "队友领先喂分：分牌优先压过 avoid（♣5 照喂）")


## 守门动态放宽（按庄家剩牌量）：守门价值随庄家剩余轮次递减——
## 开局全量避让（旧行为）、中盘只避让队友深清（≥4 张）的门、残局守门解除自由垫牌；
## banker_cards 缺省（-1 未知）保持全量口径
func test_defender_guard_relaxes_by_banker_cards(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0)]
	# 庄家（座位 2）领小王单张；我（座位 1 闲家）无主 → 自由垫 1 张（♣7 牌力最低）
	var plays := [{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)], role = FollowRule.Role.LEAD}]
	# 队友丁（座位 3）一轮垫 ♣J♣8 → 在清 ♣（浅清：2 张）
	var history := [{plays = [
		{seat = 2, cards = [C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1)], role = FollowRule.Role.LEAD},
		{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_Q, 0), C(Card.Suit.HEART, Card.RANK_Q, 1)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_J, 0), C(Card.Suit.HEART, Card.RANK_J, 1)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_J, 0), C(Card.Suit.CLUB, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD}], winner = 2}]
	# 开局（庄家 19 张 > 16）：全量避让 → 垫 ♦8 留 ♣ 守门
	test.eq(AiPlay.choose_play(hand, trump, plays, 1, 2, history, [false, false, false, false], 19),
		[hand[1]], "庄家剩牌 19：全量避让 ♣（旧行为）")
	# 中盘（12）且队友浅清 2 张（<4）：只避让深清门 → ♣ 不避让，垫最低牌力 ♣7
	test.eq(AiPlay.choose_play(hand, trump, plays, 1, 2, history, [false, false, false, false], 12),
		[hand[0]], "庄家剩牌 12 且浅清：避让解除 → 垫 ♣7")
	# 残局（≤8）：守门解除
	test.eq(AiPlay.choose_play(hand, trump, plays, 1, 2, history, [false, false, false, false], 8),
		[hand[0]], "庄家剩牌 8：守门解除 → 垫 ♣7")
	# 中盘但队友深清 4 张 ♣（两轮各 2 张）：仍避让
	var history2 := [history[0], {plays = [
		{seat = 2, cards = [C(Card.Suit.DIAMOND, Card.RANK_K, 0), C(Card.Suit.DIAMOND, Card.RANK_K, 1)], role = FollowRule.Role.LEAD},
		{seat = 0, cards = [C(Card.Suit.DIAMOND, Card.RANK_Q, 0), C(Card.Suit.DIAMOND, Card.RANK_Q, 1)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 1, cards = [C(Card.Suit.DIAMOND, Card.RANK_J, 0), C(Card.Suit.DIAMOND, Card.RANK_J, 1)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_Q, 0), C(Card.Suit.CLUB, Card.RANK_5, 0)], role = FollowRule.Role.DISCARD}], winner = 2}]
	test.eq(AiPlay.choose_play(hand, trump, plays, 1, 2, history2, [false, false, false, false], 12),
		[hand[1]], "庄家剩牌 12 且深清 4 张：仍避让 ♣")
	# 残局即使深清也解除
	test.eq(AiPlay.choose_play(hand, trump, plays, 1, 2, history2, [false, false, false, false], 5),
		[hand[0]], "庄家剩牌 5：守门解除（深清也不例外）")
	# 缺省（未知 -1）：保持全量口径（旧调用方行为不变）
	test.eq(AiPlay.choose_play(hand, trump, plays, 1, 2, history), [hand[1]], "未传庄家剩牌：全量避让（兼容口径）")


## 垫牌牌力分级：花色顶牌三档——≤10 尽早清理、J~Q 中性、K/A 级更多保留；
## 分级优先于守门避让与逐张牌力（弱门无守门价值），分牌保护仍最优先
func test_defender_discard_clears_weak_suits_first(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var probe := [C(Card.Suit.DIAMOND, Card.RANK_A, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_8, 0), C(Card.Suit.CLUB, Card.RANK_7, 0),
		C(Card.Suit.HEART, Card.RANK_J, 0)]
	var classes := AiPlay._suit_classes(probe, trump)
	test.eq(classes[Card.Suit.DIAMOND], 2, "♦ 顶 A → K/A 级强门（档 2）")
	test.eq(classes[Card.Suit.HEART], 1, "♥ 顶 J → 中性门（档 1）")
	test.eq(classes[Card.Suit.CLUB], 0, "♣ 顶 ≤10 → 弱门（档 0）")
	# 弱门 ♣ 先清，中性 ♥ 次之，强门 ♦ 压轴：♦A 最后才动
	# （填充小牌用无分的 7/8/J；♣9 是常主 R 不能作 ♣ 门成员）
	var hand := [C(Card.Suit.DIAMOND, Card.RANK_A, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_8, 0), C(Card.Suit.CLUB, Card.RANK_7, 0),
		C(Card.Suit.HEART, Card.RANK_J, 0), C(Card.Suit.HEART, Card.RANK_8, 0)]
	test.eq(AiPlay.build_discard(hand, trump, 2), [hand[3], hand[2]], "弱门 ♣ 先清（♣7♣8）")
	test.eq(AiPlay.build_discard(hand, trump, 4), [hand[3], hand[2], hand[5], hand[4]], "中性 ♥ 次之（♥8 先于 ♥J）")
	test.eq(AiPlay.build_discard(hand, trump, 5), [hand[3], hand[2], hand[5], hand[4], hand[1]], "强门最后从小牌 ♦8 动起（♦A 压轴）")

## 回归（用户报告）：mate_void 降档曾把带分主牌（K/10）排进零损失档——垫牌时
## 主牌大分牌抢在真实副牌之前被垫出；且降档对庄家也生效（闲家无主公示反而让
## 庄家垫掉自己的必胜赢张）。修复：降档仅闲家生效 + 降档主牌独立档（排真实副牌
## 之后：小主牌按点数/牌力升序先垫、10 分大分牌压轴）
func test_mate_void_dump_keeps_big_trumps(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	# 主牌 ♠K（10 分）/♠5（5 分）；副牌 ♥A（无分）/♥5（5 分）/♣10（10 分）
	var hand := [C(Card.Suit.SPADE, Card.RANK_K, 0), C(Card.Suit.SPADE, Card.RANK_5, 0),
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_5, 0),
		C(Card.Suit.CLUB, Card.RANK_10, 0)]
	# 闲家（mate_void）：其它副牌先行（♥A 无分 → ♥5/♣10 分牌），小主牌 ♠5 次之，♠K 压轴
	test.eq(AiPlay.build_discard(hand, trump, 1, false, [], [], true, true), [hand[2]],
		"mate_void 首垫其它副牌（不掉主牌 K）")
	test.eq(AiPlay.build_discard(hand, trump, 4, false, [], [], true, true),
		[hand[2], hand[1], hand[3], hand[4]], "mate_void 垫序=无分→5 分小主牌→副牌，♠K 压轴")
	# 庄家（for_defender=false）：主牌永不降档——垫的全是副牌，♠K/♠5 留到最后
	test.eq(AiPlay.build_discard(hand, trump, 3, false, [], [], true, false),
		[hand[2], hand[3], hand[4]], "庄家垫牌不掉主牌（闲家无主公示时主牌恰是赢张）")


## 垫牌主牌组：大小王是绝对赢张，被迫垫主时排带分主牌（10/K）之后最末保留
## （用户纠正：R=10/K 时整门 10/K 皆常主，点数升序曾把王先垫出去）；喂分与
## mate_void 降档口径不变
func test_dump_keeps_jokers_over_point_trumps(test) -> void:
	# R=10：♣10 是副R（10 分常主）——被迫垫主先垫无分小主，♣10 次之，小王最末
	var t10 := TrumpInfo.new(Card.Suit.HEART, Card.RANK_10)
	var hand := [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0), C(Card.Suit.CLUB, Card.RANK_10, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0)]
	test.eq(AiPlay.build_discard(hand, t10, 1), [hand[2]], "被迫垫主先垫无分小主 ♥7")
	test.eq(AiPlay.build_discard(hand, t10, 2), [hand[2], hand[1]],
		"10 分副R 先于小王垫出（王最末保留）")
	# R≠10/K：主花色 K（10 分）同样先于王
	var t9 := TrumpInfo.new(Card.Suit.HEART, Card.RANK_9)
	var hand2 := [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0), C(Card.Suit.HEART, Card.RANK_K, 0)]
	test.eq(AiPlay.build_discard(hand2, t9, 1), [hand2[1]], "10 分主花色 K 先于小王垫出")
	# 喂分口径不变：带分主牌先喂（王仍最末）
	test.eq(AiPlay.build_discard(hand2, t9, 1, true), [hand2[1]], "喂分口径：带分主牌先喂")
	# mate_void 降档口径不变：带分主牌降为可垫档先垫，王照旧不垫
	test.eq(AiPlay.build_discard(hand, t10, 1, false, [], [], true, true), [hand[1]],
		"mate_void：10 分副R 降档先垫，王照旧保留")


## 捕获门（用户口径「主花色」）：每家闲家认本家最强副花色（顶 ≥K）为捕获门，
## 垫牌留牌优先级高于其它所有副花色——门内顶张压轴、门内分牌随顶张保留，
## 别门牌（含分牌）先清尽；门内无分非顶张照旧先垫；顶 <K 不设捕获门（旧行为）。
## 生产默认开启但带全员无主门禁（用户定夺）——本用例绕过门禁直测排序机制，
## 结束恢复默认
func test_defender_capture_suit_retention(test) -> void:
	AiPlay.capture_all_void_only = false  # 直测垫牌排序：绕过全员无主门禁
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	# 捕获门 = ♦（顶 A > ♥ 顶 K 之类别门）：♦A 压轴、♦10 随顶张保留；
	# 旧行为里 ♦A 是 0 分牌，会在别门分牌 ♣5 之前被垫掉（赢张早丢的病灶）
	var hand := [C(Card.Suit.DIAMOND, Card.RANK_A, 0), C(Card.Suit.DIAMOND, Card.RANK_10, 0),
		C(Card.Suit.DIAMOND, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_5, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_7, 0)]
	var cs := AiPlay._capture_suit(hand, trump)
	test.eq(cs.suit, Card.Suit.DIAMOND, "顶 A 的 ♦ 当选捕获门")
	test.eq(AiPlay.build_discard(hand, trump, 2), [hand[4], hand[2]],
		"无分组照旧先垫（♣7 → 捕获门无分非顶张 ♦7）")
	test.eq(AiPlay.build_discard(hand, trump, 3), [hand[4], hand[2], hand[3]],
		"别门分牌 ♣5 先于捕获门牌垫出（旧行为此处垫 ♦A）")
	test.eq(AiPlay.build_discard(hand, trump, 5), [hand[4], hand[2], hand[3], hand[1], hand[0]],
		"♦10 随顶张保留、♦A 压轴（末局庄家剩 ♦ 时抓得住）")
	# 顶 <K：不设捕获门，保持旧口径（0 分牌先垫）
	var hand2 := [C(Card.Suit.HEART, Card.RANK_Q, 0), C(Card.Suit.HEART, Card.RANK_7, 0),
		C(Card.Suit.CLUB, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_7, 0)]
	test.eq(AiPlay._capture_suit(hand2, trump).suit, -1, "♥ 顶 Q < K → 不设捕获门")
	test.eq(AiPlay.build_discard(hand2, trump, 1), [hand2[1]], "无捕获门 → 旧行为垫 ♥7")
	# 平手裁决：顶牌同大先比 ≥K 赢张数，再比持牌数
	var hand3 := [C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_K, 0),
		C(Card.Suit.CLUB, Card.RANK_A, 0), C(Card.Suit.CLUB, Card.RANK_5, 0)]
	test.eq(AiPlay._capture_suit(hand3, trump).suit, Card.Suit.HEART,
		"顶同大（A）：♥ 有 A+K 两赢张 > ♣ 单 A → ♥ 当选")
	# （♣9 是常主 R 不能作 ♣ 门成员，与守门用例同口径）
	var hand4 := [C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_5, 0),
		C(Card.Suit.CLUB, Card.RANK_A, 0), C(Card.Suit.CLUB, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0)]
	test.eq(AiPlay._capture_suit(hand4, trump).suit, Card.Suit.CLUB,
		"顶/赢张全平：♣ 持 3 张 > ♥ 2 张 → ♣ 当选")
	# feed 喂分档位不受捕获门影响：分牌大者在前
	var hand5 := [C(Card.Suit.DIAMOND, Card.RANK_A, 0), C(Card.Suit.DIAMOND, Card.RANK_10, 0),
		C(Card.Suit.CLUB, Card.RANK_5, 0)]
	test.eq(AiPlay.build_discard(hand5, trump, 1, true), [hand5[1]],
		"feed：♦10 照喂（捕获门档位跳过）")
	AiPlay.capture_suit_on = true   # 恢复默认（用户定夺口径）
	AiPlay.capture_all_void_only = true


## 队友赢轮的顶张压制：队友打副牌且庄家尚未出手时，我握门内绝对顶张 A 且能
## 严格压过当前牌 → 直接压上（同点后出不压前出，先出否认庄家复本，夺轮只能杀主；
## 副牌无 2——所有 2 皆常主归主牌类）；压不过（队友已领同点 A）、K 级非顶张、
## 庄家已出手、主牌轮 → 照旧跟最小不拆台
func test_defender_covers_teammate_side_lead_with_ace(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	# 队友丁（座位 3）领 ♥K，庄家（座位 2）未出手；我（座位 1）握 ♥5 + ♥A
	var plays := [{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_K, 0)], role = FollowRule.Role.LEAD}]
	var hand := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_A, 0),
		C(Card.Suit.SPADE, Card.RANK_7, 0)]
	test.eq(AiPlay.choose_play(hand, trump, plays, 1, 2), [hand[1]],
		"队友领副牌、庄家未出：♥A 压上（旧行为出最小 ♥5）")
	# 对子轮同理：AA 压上否认庄家 AA 复本
	var plays_pair := [{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_K, 0),
		C(Card.Suit.HEART, Card.RANK_K, 1)], role = FollowRule.Role.LEAD}]
	var hand2 := [C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.SPADE, Card.RANK_7, 0)]
	test.eq(AiPlay.choose_play(hand2, trump, plays_pair, 1, 2), [hand2[0], hand2[1]],
		"队友领 ♥K 对：AA 压上")
	# 队友已领同点 ♥A（复本同点压不过，后出不压前出）：不白扔第二张 A
	var plays_a := [{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_A, 0)], role = FollowRule.Role.LEAD}]
	var hand3 := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_A, 0),
		C(Card.Suit.SPADE, Card.RANK_7, 0)]
	test.eq(AiPlay.choose_play(hand3, trump, plays_a, 1, 2), [hand3[0]],
		"队友已领 ♥A：同点压不过 → 跟最小 ♥5（不白扔复本）")
	# K 非绝对顶张（会再被庄家 A 压）：不构成压制，照旧跟最小
	var plays_q := [{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_Q, 0)], role = FollowRule.Role.LEAD}]
	var hand4 := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_K, 0),
		C(Card.Suit.SPADE, Card.RANK_7, 0)]
	test.eq(AiPlay.choose_play(hand4, trump, plays_q, 1, 2), [hand4[0]],
		"握 ♥K 非顶张：照旧跟最小 ♥5")
	# 庄家领出被队友压过（庄家已出手）：轮局已稳，不浪费顶张
	var plays_banker := [
		{seat = 2, cards = [C(Card.Suit.HEART, Card.RANK_8, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_K, 0)], role = FollowRule.Role.FOLLOW_TYPE}]
	test.eq(AiPlay.choose_play(hand, trump, plays_banker, 1, 2), [hand[0]],
		"庄家已出手、队友赢轮：跟最小 ♥5（♥A 留作后手捕获）")
	# 主牌轮不适用（保杀牌）：队友领主牌，照旧跟最小
	var plays_trump := [{seat = 3, cards = [C(Card.Suit.SPADE, Card.RANK_7, 0)], role = FollowRule.Role.LEAD}]
	var hand5 := [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_A, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0)]
	test.eq(AiPlay.choose_play(hand5, trump, plays_trump, 1, 2), [hand5[0]],
		"队友领主牌单张：照旧跟最小 ♠5")


## 无主闲家垫牌：①5 与无分牌同档尽早甩出（无主时 5 无赢张价值，留 5 意义不大）；
## ②聚焦门 = 队友已垫大牌（≥K）且本家顶 ≤Q 的花色整门先清（守门对该门失效）；
## 有主闲家与 feed 喂分档位不变
func test_defender_no_trump_demotes_five_and_focuses_suit(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	# ① 无主：♥5 降为无分档 → 牌力 5<7 反超 ♣7 先垫（旧行为垫 ♣7）
	var hand1 := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.CLUB, Card.RANK_7, 0)]
	test.eq(AiPlay.build_discard(hand1, trump, 1), [hand1[0]], "无主：5 同档无分 → 牌力更低的 ♥5 先垫")
	# 有主（手握 ♠7）：5 保护不变，仍先垫无分 ♥7
	var hand2 := [C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_5, 0),
		C(Card.Suit.SPADE, Card.RANK_7, 0)]
	test.eq(AiPlay.build_discard(hand2, trump, 1), [hand2[0]], "有主：先垫无分 ♥7（♣5 分牌保护照旧）")
	# ② 聚焦：队友丁（座位 3）垫过 ♥A（大牌）→ 我 ♥ 顶 ≤Q → ♥ 为聚焦门
	var history := [{plays = [
		{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_K, 1)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_A, 0)], role = FollowRule.Role.DISCARD}], winner = 2}]
	var hand3 := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.CLUB, Card.RANK_7, 0),
		C(Card.Suit.DIAMOND, Card.RANK_5, 0)]
	test.eq(AiPlay._defender_focus_suit(history, trump, 1, 2, hand3), [Card.Suit.HEART],
		"队友垫过 ♥A 且我 ♥ 无赢张 → 聚焦 ♥")
	# 领出用大王（无人能压 → 提前下分判定关闭，feed=false 才测普通垫牌档）
	var plays_void := [{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0)], role = FollowRule.Role.LEAD}]
	var play3 := AiPlay.choose_play(hand3, trump, plays_void, 1, 2, history)
	test.eq(play3, [hand3[0]], "聚焦 ♥ → 垫 ♥5（旧行为垫 ♦5）")
	# 我自己握 ♥K（赢张）→ ♥ 不聚焦（保留捕获门），先垫无分的 ♣7
	var hand4 := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_K, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0)]
	test.eq(AiPlay._defender_focus_suit(history, trump, 1, 2, hand4), [],
		"我握 ♥K → ♥ 不聚焦")
	var play4 := AiPlay.choose_play(hand4, trump, plays_void, 1, 2, history)
	test.eq(play4, [hand4[2]], "不聚焦 → 先垫 ♣7（♥5/K 整门保留）")
	# 队友只垫过小牌（<K）不构成聚焦证据
	var history2 := [{plays = [
		{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_J, 0)], role = FollowRule.Role.DISCARD}], winner = 2}]
	test.eq(AiPlay._defender_focus_suit(history2, trump, 1, 2, hand3), [],
		"队友只垫 ♥J（<K）→ 无聚焦门")
	# feed 喂分档位不变：队友领先时仍 10 先于 5
	var hand6 := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_10, 0)]
	var plays_feed := [{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_A, 0)], role = FollowRule.Role.LEAD}]
	var play6 := AiPlay.choose_play(hand6, trump, plays_feed, 1, 2)
	test.eq(play6, [hand6[1]], "喂分档位不变：♥10 先于 ♥5")


## 队友已公示无主：主牌集中在我与庄家手中，庄家领主逼牌必抽走小分主、杀分也会被
## 更大的主盖掉——主牌分降为可垫档，无分大牌主与副牌大牌照旧保留；feed 档位不变
func test_defender_mate_void_demotes_trump_points(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	# 垫牌档位：主5 降为可垫档先出（旧行为垫 ♥5），♥K 大牌压轴
	var hand9 := [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_5, 0),
		C(Card.Suit.HEART, Card.RANK_K, 0)]
	var d9 := AiPlay.build_discard(hand9, trump, 2, false, [], [], true, true)
	test.eq(d9, [hand9[0], hand9[1]], "队友无主：主5 降为可垫档先出，♥K 大牌压轴")
	# 无分大牌主不降档：♠A 照旧最后保留
	var hand10 := [C(Card.Suit.SPADE, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_5, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0)]
	var d10 := AiPlay.build_discard(hand10, trump, 2, false, [], [], true)
	test.eq(d10, [hand10[2], hand10[1]], "无分大牌主 ♠A 照旧最后保留（♣7、♥5 先垫）")
	# feed 档位不变：队友领先时主牌分仍靠后，先喂 ♥10
	var hand11 := [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_10, 0)]
	var d11 := AiPlay.build_discard(hand11, trump, 1, true, [], [], true)
	test.eq(d11, [hand11[1]], "feed 档位不变：♥10 先喂（主5 靠后）")
	# choose_play 层的 trump_void 传参管线由甩牌用例与自动对局覆盖；
	# 此处垫牌末手会被杀牌分支拦截（末手必以最小主杀），mate_void 档位以直测为准


## ============================= 自动对局不变量 =============================

func _run_auto_game(test, engine: GameEngine) -> void:
	var steps := 0
	while engine.phase != Phase.SETTLED:
		steps += 1
		if steps > 3000:
			test.check(false, "步数超限（种子卡死）")
			return
		match engine.phase:
			Phase.AUCTION:
				var seat: int = engine.auction.turn
				var verdict := engine.submit_bid(seat, AiPolicy.choose_bid(engine.hands[seat], engine.current_highest_bid(), seat, engine.auction.bids))
				test.check(verdict.ok, "AI 叫分合法：" + verdict.error)
			Phase.TRUMP:
				var choice: Dictionary = AiPolicy.choose_trump(engine.hands[engine.banker_seat])
				var verdict := engine.submit_trump(engine.banker_seat, choice.suit, choice.rank)
				test.check(verdict.ok, "AI 叫主合法：" + verdict.error)
			Phase.DISCARD:
				var cards := AiPolicy.choose_discard(engine.hands[engine.banker_seat], engine.trump)
				var verdict := engine.submit_discard(engine.banker_seat, cards)
				test.check(verdict.ok, "AI 扣底合法：" + verdict.error)
			Phase.TRICKS:
				var seat: int = engine.turn_seat
				var play := AiPolicy.choose_play(engine, seat)
				var verdict: Dictionary = engine.submit_play(seat, play)
				test.check(verdict.legal, "AI（座位 %d）出牌合法：%s" % [seat, verdict.text])


func test_auto_games_invariants(test) -> void:
	var koudi_games := 0
	for seed in range(1, 31):
		var engine := GameEngine.new()
		engine.start_session(seed)
		_run_auto_game(test, engine)
		var r: Dictionary = engine.last_game_result
		test.check(not r.is_empty(), "种子 %d：对局完整结束" % seed)
		if r.is_empty():
			continue
		test.check(r.level >= 1 and r.level <= 3, "种子 %d：级数 1~3" % seed)
		test.check(r.total_score == r.contract + r.captured_total, "种子 %d：总分 = 叫分 + 捉分" % seed)
		test.check(r.captured_total <= 200 + r.buried_points, "种子 %d：捉分不超过 200+底牌分" % seed)
		test.check(r.captured_points % 5 == 0, "种子 %d：捉分为 5 的倍数" % seed)
		if r.koudi_points > 0:
			koudi_games += 1
			test.check(r.koudi_points == r.buried_points or r.koudi_points == r.buried_points * 2,
				"种子 %d：抠底为底牌分 ×1/×2" % seed)
		var payment_sum := 0
		for p in r.payments:
			payment_sum += p
		test.eq(payment_sum, 0, "种子 %d：收支守恒" % seed)
		# 胜负与级数互检（规则 9）
		var expect := Scoring.compute_outcome(r.contract, r.captured_total)
		test.eq(r.banker_won, expect.banker_won, "种子 %d：胜负判定" % seed)
		test.eq(r.level, expect.level, "种子 %d：级数判定" % seed)
	# 说明：贪心 AI 庄家扣底常留主牌，末轮多由庄家赢下，抠底路径由
	# test_game.gd 的强制剧本确定性覆盖；此处仅在出现时校验算术
	print("  · 自动对局：抠底出现 %d/30 局" % koudi_games)


func test_multi_game_session(test) -> void:
	var engine := GameEngine.new()
	engine.start_session(42)
	_run_auto_game(test, engine)
	var first := engine.last_game_result
	for game in range(2, 4):
		test.check(engine.start_next_game(), "第 %d 局可开始" % game)
		test.eq(engine.round_index, game, "局数递增")
		var expected_dealer: int = first.banker_seat if first.banker_won else (first.banker_seat + 1) % 4
		test.eq(engine.dealer_seat, expected_dealer, "第 %d 局庄位轮换" % game)
		_run_auto_game(test, engine)
		first = engine.last_game_result
	# 累计收益守恒
	var total := 0
	for v in engine.cumulative:
		total += v
	test.eq(total, 0, "三局累计收支守恒")


## 甩打轮 AI 跟牌（7.3）：领出者必胜 → 纯垫牌，张数与甩打一致；队友领出喂分
func test_choose_play_dump_follow(test) -> void:
	var hand := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_7, 0),
		C(Card.Suit.DIAMOND, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0)]
	# 领出者 3 = 闲家队友；自己 1 = 闲家；庄家 = 2
	var plays := [{seat = 3, cards = [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_7, 0)], role = FollowRule.Role.LEAD}]
	var play := AiPlay.choose_play(hand, trump, plays, 1, 2)
	test.eq(play.size(), 2, "垫牌张数 = 甩打张数")
	for c in play:
		test.check(hand.has(c), "垫牌来自手牌：%s" % c.label())
	test.check(play.has(hand[0]), "队友甩打时优先垫分喂队友（♥5）")


## 甩打轮 AI 跟牌：领出者是庄家（敌对）→ 不喂分，垫最小分
func test_choose_play_dump_follow_no_feed(test) -> void:
	var hand := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_7, 0),
		C(Card.Suit.DIAMOND, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0)]
	var plays := [{seat = 2, cards = [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_7, 0)], role = FollowRule.Role.LEAD}]
	var play := AiPlay.choose_play(hand, trump, plays, 1, 2)  # 自己 1 = 闲家，领出者 2 = 庄家
	test.eq(play.size(), 2, "垫牌张数 = 甩打张数")
	# 无主闲家 5 降权：♥5 不再受「无分牌先行」保护，随首批垫出（留 5 无赢张价值）
	test.check(play.has(hand[0]), "无主 5 降权：庄家甩打轮 ♥5 也随首批垫出")
	test.check(not play.has(hand[3]), "♦8 牌力最高垫在最后")


## 常主对子领出（非主花色）+ 无任何主牌 → AI 自由垫最低散张，无对子/花色强制（7.2）
## 庄家领顶张大王对（未现身牌无一能压过 → 提前下分关闭）；闲家手牌全副牌且垫出的
## 两张不成对——引擎校验放行
func test_choose_play_permanent_pair_lead_no_trump(test) -> void:
	var hand := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_7, 0),
		C(Card.Suit.DIAMOND, Card.RANK_8, 0), C(Card.Suit.DIAMOND, Card.RANK_10, 0)]
	var lead_cards := [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1)]
	var lead := Combo.detect(lead_cards, trump)
	test.eq(lead.suit, TrumpInfo.CLASS_TRUMP, "大王对为常主对（主牌类）")
	var plays := [{seat = 2, cards = lead_cards, role = FollowRule.Role.LEAD}]
	var play := AiPlay.choose_play(hand, trump, plays, 1, 2, [])
	test.eq(play, [hand[0], hand[1]], "无主 5 降权：♥5 与 ♥7 随首批垫出（♦10 分牌保留；垫牌不成对亦合法）")
	var v := FollowRule.is_legal(hand, play, lead, trump)
	test.check(v.legal, "AI 垫牌通过引擎校验")
	test.eq(v.role, FollowRule.Role.DISCARD, "角色 = 自由垫牌")


## ============================= 角色化领出策略 =============================

## 闲家不主动领主牌对：有副牌对 → 领副牌；庄家公示无主 / 无副牌 → 例外许可
func test_defender_avoids_trump_pair_lead(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.SPADE, Card.RANK_9, 0), C(Card.Suit.SPADE, Card.RANK_9, 1),
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.CLUB, Card.RANK_5, 0), C(Card.Suit.DIAMOND, Card.RANK_7, 0)]
	var lead := AiPlay.choose_play(hand, t, [], 1, 2)
	test.eq(lead, [hand[2], hand[3]], "闲家有副牌对 → 领 ♥AA，不主动领主牌对")
	var lead2 := AiPlay.choose_play(hand, t, [], 1, 2, [], [false, false, true, false])
	test.eq(lead2, [hand[0], hand[1]], "庄家公示无主（7.3）→ 领主牌对必赢")
	var trump_only := [C(Card.Suit.SPADE, Card.RANK_9, 0), C(Card.Suit.SPADE, Card.RANK_9, 1),
		C(Card.Suit.SPADE, Card.RANK_J, 0)]
	var lead3 := AiPlay.choose_play(trump_only, t, [], 1, 2)
	test.eq(lead3, [trump_only[0], trump_only[1]], "实在没有副牌 → 领主牌对")


## 闲家副牌领出优先队友已缺失的花色（从历史推断）
func test_defender_prefers_teammate_void_suit(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_A, 1),
		C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_K, 1),
		C(Card.Suit.DIAMOND, Card.RANK_5, 0)]
	var no_history := AiPlay.choose_play(hand, t, [], 1, 2)
	test.eq(no_history, [hand[0], hand[1]], "无情报 → 领更大的 ♥AA")
	var history := [{plays = [
		{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_7, 1)], role = FollowRule.Role.LEAD},
		{seat = 0, cards = [C(Card.Suit.CLUB, Card.RANK_J, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 3, cards = [C(Card.Suit.DIAMOND, Card.RANK_K, 0), C(Card.Suit.DIAMOND, Card.RANK_9, 0)], role = FollowRule.Role.DISCARD},
		{seat = 1, cards = [C(Card.Suit.CLUB, Card.RANK_5, 0)], role = FollowRule.Role.FOLLOW_TYPE}], winner = 2}]
	var lead := AiPlay.choose_play(hand, t, [], 1, 2, history)
	test.eq(lead, [hand[2], hand[3]], "队友（丁）已无 ♣ → 优先领 ♣KK（可放心喂分）")


## 庄家藏强勾引：握顶张（大王对）另有常主对 → 先出常主对勾引、藏强牌——
## 只出数牌确认 100% 最大的（未现身牌里没有能压过它的对子）；更高的对子仍可能凑在
## 闲家手里时不赌，照常领顶张（大王对）。用户需求：不要尝试赌运气
func test_banker_baits_from_permanent_pair(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1),
		C(Card.Suit.SPADE, Card.RANK_9, 0), C(Card.Suit.SPADE, Card.RANK_9, 1),
		C(Card.Suit.CLUB, Card.RANK_5, 0), C(Card.Suit.DIAMOND, Card.RANK_7, 0)]
	# 无情报：两张小王都未现身，闲家可能凑成小王对压过正R对 → 不赌，直接领大王对
	var lead := AiPlay.choose_play(hand, t, [], 2, 2)
	test.eq(lead, [hand[0], hand[1]], "小王对未现身 → 不赌勾引，直接领大王对")
	# 一张小王已现身：闲家凑不齐小王对，大王对又在本家 → 正R对 100% 最大 → 勾引
	var sj_seen := [{plays = [
		{seat = 0, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)], role = FollowRule.Role.LEAD},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_2, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 2, cards = [C(Card.Suit.SPADE, Card.RANK_7, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 3, cards = [C(Card.Suit.SPADE, Card.RANK_8, 0)], role = FollowRule.Role.FOLLOW_TYPE}], winner = 0}]
	test.eq(AiPlay.choose_play(hand, t, [], 2, 2, sj_seen), [hand[2], hand[3]],
		"小王已现身一张 → 正R对 100% 最大 → 先出 ♠RR 对勾引（藏大王对）")
	# 更低的常主对同理：大王对 + 副R对（♥99），正R对与小王对都未现身 → 不赌；
	# 正R 与小王各现身一张 → ♥99 100% 最大 → 勾引
	var hand_low := [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1),
		C(Card.Suit.HEART, Card.RANK_9, 0), C(Card.Suit.HEART, Card.RANK_9, 1),
		C(Card.Suit.CLUB, Card.RANK_5, 0), C(Card.Suit.DIAMOND, Card.RANK_7, 0)]
	test.eq(AiPlay.choose_play(hand_low, t, [], 2, 2), [hand_low[0], hand_low[1]],
		"副R对之上正R对/小王对都未现身 → 不赌，领大王对")
	var r_seen := [{plays = [
		{seat = 0, cards = [C(Card.Suit.SPADE, Card.RANK_9, 0)], role = FollowRule.Role.LEAD},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_2, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 2, cards = [C(Card.Suit.SPADE, Card.RANK_7, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 3, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)], role = FollowRule.Role.FOLLOW_TYPE}], winner = 3}]
	test.eq(AiPlay.choose_play(hand_low, t, [], 2, 2, r_seen), [hand_low[2], hand_low[3]],
		"正R 与小王各现身一张 → 副R对 100% 最大 → 先出 ♥99 勾引")
	# 开关关闭 → 旧口径：不看已出牌，无条件先出最高常主对
	AiPlay.safe_bait_on = false
	test.eq(AiPlay.choose_play(hand, t, [], 2, 2), [hand[2], hand[3]],
		"safe_bait_on 关闭 → 旧口径直接勾引")
	AiPlay.safe_bait_on = true
	var top_only := [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1),
		C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 1),
		C(Card.Suit.CLUB, Card.RANK_5, 0)]
	var lead2 := AiPlay.choose_play(top_only, t, [], 2, 2)
	test.eq(lead2, [top_only[0], top_only[1], top_only[2], top_only[3]], "无常主对可出 → 领四王（最大拖）")


## 庄家弱主逼主：先出最小主牌单张消耗闲家主牌；逼空后改闯最大副牌
func test_banker_bleeds_low_trump_then_charges(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_J, 0),
		C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1),
		C(Card.Suit.DIAMOND, Card.RANK_7, 0)]
	var lead := AiPlay.choose_play(hand, t, [], 2, 2)
	test.eq(lead, [hand[0]], "弱主（无王 2 张）+ 有副对 → 先出最小主牌单张逼主")
	# 三家全公示无主 → 触发 7.3 甩牌（甩出全部主牌压缩闲家）
	var dump := AiPlay.choose_play(hand, t, [], 2, 2, [], [true, true, false, true])
	test.eq(dump, [hand[0], hand[1]], "三家公示无主 → 甩出全部主牌（7.3）")
	# 仅逼空 2 家（尚有一家可能有主）→ 不甩牌，改闯最大副牌
	var drained := AiPlay.choose_play(hand, t, [], 2, 2, [], [true, true, false, false])
	test.eq(drained, [hand[2], hand[3]], "≥2 闲家公示无主但未全空 → 改闯最大副牌 ♥KK")


## 庄家开局提前闯中坚副对（防主牌不够大时被闲家单张拆散）
func test_banker_charges_side_pair_early(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand: Array = [
		C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_7, 0),
		C(Card.Suit.SPADE, Card.RANK_8, 0), C(Card.Suit.SPADE, Card.RANK_9, 0),
		C(Card.Suit.SPADE, Card.RANK_J, 0), C(Card.Suit.SPADE, Card.RANK_A, 0),
		C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1),
		C(Card.Suit.DIAMOND, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_9, 0), C(Card.Suit.CLUB, Card.RANK_Q, 0)]
	var lead := AiPlay.choose_play(hand, t, [], 2, 2)
	test.eq(lead, [hand[6], hand[7]], "开局（12 张）有 Q 以上副对 → 提前闯 ♥KK")


## 闲家提前下分：庄家当前领先但队友或能压（场上还有未现身的王）→ 垫分；
## 大牌已全部现身（确定压不住）→ 保留分牌
func test_defender_feeds_points_when_teammate_may_beat(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_K, 0)]
	# 庄家领 ♠5 低单张：未现身牌里仍有很多能压过它（含未见的大王）→ 提前垫 ♦K 下分
	var plays := [{seat = 2, cards = [C(Card.Suit.SPADE, Card.RANK_5, 0)], role = FollowRule.Role.LEAD}]
	var feed := AiPlay.choose_play(hand, t, plays, 1, 2, [])
	test.eq(feed, [hand[1]], "庄家领先 + 未见牌仍可能压过 → 提前垫 ♦K 下分")
	# 用户示例：双大王已现身、庄家出小王 → 未现身牌无一能压过 → 不下分
	var jokers_out := [{plays = [
		{seat = 0, cards = [
			C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1)],
			role = FollowRule.Role.DISCARD}], winner = 0}]
	var plays_sj := [{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)], role = FollowRule.Role.LEAD}]
	var hold := AiPlay.choose_play(hand, t, plays_sj, 1, 2, jokers_out)
	test.eq(hold, [hand[0]], "双大王已现身、庄家出小王 → 无人能压 → 垫无分 ♥7 保留分牌")


## 下分门槛的对子/杀主维度：副牌领出时未现身主牌对能压过庄家当前对子才下分；
## 主牌对子领出不按「未现身更高对子」喂分（pair_feed_gate，旧口径 0 才喂）；
## 顶张全现身则无人能压（保留）
func test_defender_feed_gate_pair_and_kill(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_K, 0)]
	# 庄家领 ♥99（副R对 500）：♠99（正R对）两张都未现身——主牌对轮默认不喂分
	var plays_pair := [{seat = 2, cards = [C(Card.Suit.HEART, Card.RANK_9, 0), C(Card.Suit.HEART, Card.RANK_9, 1)], role = FollowRule.Role.LEAD}]
	var hold_pair := AiPlay.choose_play(hand, t, plays_pair, 1, 2, [])
	test.eq(hold_pair, [hand[0], hand[1]], "主牌对轮：未见更高对子也不喂分（♥7 先垫）")
	AiPlay.pair_feed_gate = 0
	var feed := AiPlay.choose_play(hand, t, plays_pair, 1, 2, [])
	test.eq(feed, [hand[1], hand[0]], "旧口径：正R对未现身 → 可能压过副R对 → 下分 ♦K（feed 分牌优先）")
	AiPlay.pair_feed_gate = 2
	# 顶张全现身（双大王对/双小王对/正R对均已出）→ 副R对已是现存最高 → 无人能压 → 保留分牌
	var all_top_out := [
		{plays = [
			{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1)], role = FollowRule.Role.LEAD},
			{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.DIAMOND, Card.RANK_A, 0)], role = FollowRule.Role.DISCARD}], winner = 2},
		{plays = [
			{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 1)], role = FollowRule.Role.LEAD},
			{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD},
			{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.DIAMOND, Card.RANK_K, 0)], role = FollowRule.Role.DISCARD},
			{seat = 1, cards = [C(Card.Suit.SPADE, Card.RANK_9, 0), C(Card.Suit.SPADE, Card.RANK_9, 1)], role = FollowRule.Role.FOLLOW_TYPE}], winner = 2},
	]
	var hold := AiPlay.choose_play(hand, t, plays_pair, 1, 2, all_top_out)
	test.eq(hold, [hand[0], hand[1]], "正R对与王对均已现身 → 无人能压 → 保留分牌（♥7 先垫）")
	# 杀主维度：庄家领 ♣KK（副牌对）→ 未现身主牌对即可杀 → 下分
	var plays_club := [{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_K, 1)], role = FollowRule.Role.LEAD}]
	var feed_kill := AiPlay.choose_play(hand, t, plays_club, 1, 2, [])
	test.check(feed_kill.has(hand[1]), "副牌领出 + 未现身主牌对可杀 → 下分 ♦K")


## 主牌对子/拖拉机轮的提前喂分收口（用户报告「庄家出主牌对、其它闲家明显没对子时，
## 无主闲家仍垫分」）：之后的队友只能用更高的完整主牌对压，未见「更高对子」几乎从不
## 凑在队友手里 → 默认不喂分；旧口径（pair_feed_gate 0）见未见更高对子即喂；
## 证据口径（1）仅当之后的队友未被判定无主牌对才喂
func test_trump_pair_lead_void_defender_holds_points(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	# 本家（座位 1）无主，握 ♦K；庄家（座位 2）领 ♠KK（未现身的更高主牌对很多）
	var hand := [C(Card.Suit.DIAMOND, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_7, 0),
		C(Card.Suit.CLUB, Card.RANK_8, 0)]
	var plays := [{seat = 2, cards = [C(Card.Suit.SPADE, Card.RANK_K, 0), C(Card.Suit.SPADE, Card.RANK_K, 1)],
		role = FollowRule.Role.LEAD}]
	var voids := [false, true, false, false]
	var hold: Array = [hand[1], hand[2]]
	var feed: Array = [hand[0], hand[1]]
	test.eq(AiPlay.choose_play(hand, t, plays, 1, 2, [], voids), hold, "主牌对轮：无情报也不按未见更高对子喂分")
	test.eq(AiPlay.choose_play(hand, t, plays, 1, 2, _pair_hist_exhaust(), voids), hold,
		"之后的队友均已被判无主牌对 → 不喂分")
	# 证据口径：队友情况未知 / 曾亮主牌对 → 喂；全部出过散主 → 不喂
	# （甲随后出散主的夹具里队友丁垫过两张 ♥ → 守门避让，喂分后的无分牌改垫 ♣8）
	var feed_after_shed: Array = [hand[0], hand[2]]
	AiPlay.pair_feed_gate = 1
	test.eq(AiPlay.choose_play(hand, t, plays, 1, 2, [], voids), feed, "证据口径：队友未被判定 → 喂 ♦K")
	test.eq(AiPlay.choose_play(hand, t, plays, 1, 2, _pair_hist_exhaust(), voids), feed,
		"证据口径：甲曾亮主牌对 → 仍可能压 → 喂 ♦K")
	test.eq(AiPlay.choose_play(hand, t, plays, 1, 2, _pair_hist_exhaust() + [_pair_hist_all_exhaust()], voids), hold,
		"证据口径：甲随后也出散主 → 全被判无 → 不喂")
	# 旧口径：见未见更高对子即喂
	AiPlay.pair_feed_gate = 0
	test.eq(AiPlay.choose_play(hand, t, plays, 1, 2, _pair_hist_exhaust() + [_pair_hist_all_exhaust()], voids), feed_after_shed,
		"旧口径：未见更高对子即喂 ♦K")
	AiPlay.pair_feed_gate = 2


## 历史轮夹具：庄家（2）领 ♥99（副R对）；丁（3）出 ♠7+♦8 散主 → 已无主牌对；
## 甲（0）跟 ♠88 对子 → 曾持有主牌对；我（1）垫 ♦7♣7 → 公示无主
func _pair_hist_exhaust() -> Array:
	return [{plays = [
		{seat = 2, cards = [C(Card.Suit.HEART, Card.RANK_9, 0), C(Card.Suit.HEART, Card.RANK_9, 1)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.SPADE, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0)], role = FollowRule.Role.EXHAUST_FILL},
		{seat = 0, cards = [C(Card.Suit.SPADE, Card.RANK_8, 0), C(Card.Suit.SPADE, Card.RANK_8, 1)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 1, cards = [C(Card.Suit.DIAMOND, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_7, 0)], role = FollowRule.Role.DISCARD}],
		winner = 2}]


## 历史轮夹具：庄家（2）领 ♦22（副2对）；甲（0）出 ♠J+♠Q 散主 → 已无主牌对；
## 丁（3）与我（1）垫牌 → 公示无主
func _pair_hist_all_exhaust() -> Dictionary:
	return {plays = [
		{seat = 2, cards = [C(Card.Suit.DIAMOND, Card.RANK_2, 0), C(Card.Suit.DIAMOND, Card.RANK_2, 1)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD},
		{seat = 0, cards = [C(Card.Suit.SPADE, Card.RANK_J, 0), C(Card.Suit.SPADE, Card.RANK_Q, 0)], role = FollowRule.Role.EXHAUST_FILL},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_Q, 0), C(Card.Suit.CLUB, Card.RANK_7, 1)], role = FollowRule.Role.DISCARD}],
		winner = 2}


## 之后的队友是否仍可能握有主牌对（_later_mate_may_hold_trump_pair）：公示无主、
## 在主牌对/拖轮里出过散主（有对必跟对，规则 7.2）的队友恒无；曾亮主牌对且未再
## 出散主者仍计入；主牌单牌轮与前置队友的出牌不构成证据
func test_later_mate_trump_pair_inference(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var plays := [{seat = 2, cards = [C(Card.Suit.SPADE, Card.RANK_K, 0), C(Card.Suit.SPADE, Card.RANK_K, 1)],
		role = FollowRule.Role.LEAD}]
	var voids := [false, true, false, false]
	test.check(AiPlay._later_mate_may_hold_trump_pair([], plays, t, [false, false, false, false], 1, 2),
		"无情报：之后的队友（3、0）未被判无")
	test.check(not AiPlay._later_mate_may_hold_trump_pair([], plays, t, [true, true, false, true], 1, 2),
		"之后的队友全部公示无主 → 无人可能压")
	test.check(AiPlay._later_mate_may_hold_trump_pair(_pair_hist_exhaust(), plays, t, voids, 1, 2),
		"丁出过散主被判无，甲曾亮主牌对 → 仍可能")
	test.check(not AiPlay._later_mate_may_hold_trump_pair(
		_pair_hist_exhaust() + [_pair_hist_all_exhaust()], plays, t, voids, 1, 2),
		"甲随后也出散主 → 全被判无")
	# 本家是甲（座位 0）：之后的队友只剩丁（3）→ 被判无
	test.check(not AiPlay._later_mate_may_hold_trump_pair(_pair_hist_exhaust(), plays, t, voids, 0, 2),
		"本家 0 的之后队友只有丁 → 被判无")
	# 末位（plays 已三家）：之后无队友
	var plays3 := plays + [
		{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD},
		{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_Q, 0), C(Card.Suit.HEART, Card.RANK_J, 0)], role = FollowRule.Role.DISCARD}]
	test.check(not AiPlay._later_mate_may_hold_trump_pair([], plays3, t, [false, false, false, false], 1, 2),
		"末位无之后队友 → 无人可能压")


## ============================= 单牌轮前置让牌 / 抢牌权 =============================

## 前置位让牌下分：庄家领先单牌 + 之后队友大概率可压（开局未现身压制牌多）→
## 压不过的小分牌喂分进队友赢轮、无分小牌纯让位，大牌力赢张留在手里
func test_defender_yields_when_mate_likely_beats(test) -> void:
	var t := TrumpInfo.new(Card.Suit.HEART, Card.RANK_9)
	# 庄家（2）领 ♣7；我（3）第一位跟牌，之后还有 0、1 两位队友
	var plays := [{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_7, 0)], role = FollowRule.Role.LEAD}]
	var feed_hand := [C(Card.Suit.CLUB, Card.RANK_5, 0), C(Card.Suit.CLUB, Card.RANK_A, 0)]
	test.eq(AiPlay.choose_play(feed_hand, t, plays, 3, 2), [feed_hand[0]],
		"前置位 ♣A 能压但队友大概率能大 → 让牌垫 ♣5 喂分，♣A 留手")
	# 庄家改领 ♣9：♣7 成压不过的无分小牌 → 纯让位
	var plays9 := [{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_9, 0)], role = FollowRule.Role.LEAD}]
	var junk_hand := [C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_A, 0)]
	test.eq(AiPlay.choose_play(junk_hand, t, plays9, 3, 2), [junk_hand[0]],
		"无分可喂 → 让牌垫最小 ♣7 纯让位")
	# 开关关闭 → 旧口径最小牌力直接抢
	AiPlay.follow_yield_on = false
	test.eq(AiPlay.choose_play(feed_hand, t, plays, 3, 2), [feed_hand[1]],
		"follow_yield_on 关闭 → ♣A 直接抢下（旧口径）")
	AiPlay.follow_yield_on = true


## 庄家弱主逼主（单牌探主）：闲家让牌垫小分主牌，高主牌留手反消耗
func test_defender_yields_on_trump_probe(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_A, 0)]
	# 庄家领 ♠J：♠5（5 分主）压不过，♠A 能压——队友大概率有更高主 → 垫 ♠5 喂分留 ♠A
	var plays := [{seat = 2, cards = [C(Card.Suit.SPADE, Card.RANK_J, 0)], role = FollowRule.Role.LEAD}]
	test.eq(AiPlay.choose_play(hand, t, plays, 3, 2), [hand[0]],
		"探主单牌轮：让牌垫 ♠5（分随队友赢轮），♠A 不空耗在逼主上")


## 主牌单牌轮前置位「有对才抢权」（用户口径「庄家出单张主不要一直抢着大：有对子才需要
## 抢牌权，否则垫分让后面先大拿牌权——庄家上家拿牌权对庄家威胁最大」）：无副对时喂分
## 门槛下调到 yield_p_trump，赢张留手；持副牌对子仍按 pair_keep_p 抢先手；之后队友
## 压不住（p=0）照旧直接抢
func test_trump_single_front_feeds_without_side_pair(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	# 庄家（2）领小王；丁（3）跟 ♠7；我（0）第二位跟牌，之后只剩队友 1。
	# 我握大王 → 能压小王的未见牌只剩另一张大王（k=1），之后队友可压概率 p≈0.30
	var plays := [
		{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.SPADE, Card.RANK_7, 0)], role = FollowRule.Role.FOLLOW_TYPE}]
	var big := C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0)
	var hand := [big, C(Card.Suit.SPADE, Card.RANK_K, 0), C(Card.Suit.SPADE, Card.RANK_5, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0)]
	var p: float = AiPlay._mate_beat_prob(t.card_power(plays[0].cards[0]), TrumpInfo.CLASS_TRUMP, [],
		plays, hand, t, [false, false, false, false], 2, -1)
	test.check(p >= AiPlay.yield_p_trump and p < AiPlay.yield_p, "fixture p=%.2f 落在新旧门槛之间" % p)
	test.eq(AiPlay.choose_play(hand, t, plays, 0, 2), [hand[2]],
		"无副对：垫 ♠5 让后面先大拿牌权，大王留手")
	# 持副牌对子 → 先手领对价值，阈值 pair_keep_p → 抢下
	var pair_hand := [big, C(Card.Suit.SPADE, Card.RANK_K, 0), C(Card.Suit.SPADE, Card.RANK_5, 0),
		C(Card.Suit.DIAMOND, Card.RANK_K, 0), C(Card.Suit.DIAMOND, Card.RANK_K, 1)]
	test.eq(AiPlay.choose_play(pair_hand, t, plays, 0, 2), [big], "持 ♦KK 副对 → 抢牌权（下轮领对）")
	# 之后队友无人能压（两张大王都在我手里）→ 照旧直接抢
	var both := C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1)
	var sure_hand := [big, both, C(Card.Suit.SPADE, Card.RANK_K, 0), C(Card.Suit.SPADE, Card.RANK_5, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0)]
	test.eq(AiPlay.choose_play(sure_hand, t, plays, 0, 2), [big], "p=0 → 大王直接抢下")
	# 门槛回调到旧值（喂分门槛 0.55）→ 旧口径直接抢
	AiPlay.yield_p_trump = 0.55
	test.eq(AiPlay.choose_play(hand, t, plays, 0, 2), [big], "旧门槛 0.55 → 直接抢大王")
	AiPlay.yield_p_trump = 0.25


## 桌面 ≥10 分稳收：不让牌（分值大到不值得赌队友）直接抢下
func test_defender_grabs_when_trick_worth_ten(test) -> void:
	var t := TrumpInfo.new(Card.Suit.HEART, Card.RANK_9)
	var hand := [C(Card.Suit.CLUB, Card.RANK_J, 0), C(Card.Suit.CLUB, Card.RANK_A, 0)]
	# 庄家领 ♣K（10 分）：p 再高也不让——♣A 直接压，稳收 10 分
	var plays := [{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_K, 0)], role = FollowRule.Role.LEAD}]
	test.eq(AiPlay.choose_play(hand, t, plays, 3, 2), [hand[1]],
		"庄家领 10 分牌 → 不让牌，♣A 抢下稳收")


## 收官位（末家跟牌）全信息直接抢下：必胜轮优先含分选项骑分
func test_defender_last_seat_grabs_with_point_ride(test) -> void:
	var t := TrumpInfo.new(Card.Suit.HEART, Card.RANK_9)
	var hand := [C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_A, 0)]
	var plays := [
		{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_Q, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_7, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 0, cards = [C(Card.Suit.CLUB, Card.RANK_7, 1)], role = FollowRule.Role.FOLLOW_TYPE}]
	# 末家（1）能压 → 直接抢；winning = [♣K, ♣A]，含分骑 ♣K（+10 随稳赢轮落袋，留 ♣A）
	test.eq(AiPlay.choose_play(hand, t, plays, 1, 2), [hand[0]],
		"末家全信息 → 抢下并骑 ♣K 的 10 分")


## 持副牌对子抬让牌阈值：更愿意抢先手（下轮领对）——阈值抬到不可达即直接抢
func test_defender_side_pair_raises_yield_bar(test) -> void:
	var t := TrumpInfo.new(Card.Suit.HEART, Card.RANK_9)
	var hand := [C(Card.Suit.CLUB, Card.RANK_5, 0), C(Card.Suit.CLUB, Card.RANK_A, 0),
		C(Card.Suit.DIAMOND, Card.RANK_K, 0), C(Card.Suit.DIAMOND, Card.RANK_K, 1)]
	var plays := [{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_7, 0)], role = FollowRule.Role.LEAD}]
	# 持 ♦KK：让牌阈值抬到 pair_keep_p；抬到不可达 → 直接抢 ♣A（先手领对）
	AiPlay.pair_keep_p = 2.0
	test.eq(AiPlay.choose_play(hand, t, plays, 3, 2), [hand[1]],
		"持副对 + 阈值不可达 → 直接抢 ♣A（先手领对）")
	# 阈值归零 → 有对也让牌喂分
	AiPlay.pair_keep_p = 0.0
	test.eq(AiPlay.choose_play(hand, t, plays, 3, 2), [hand[0]],
		"pair_keep_p=0 → 有对也让牌（喂分优先）")
	AiPlay.pair_keep_p = 0.70


## 收官位杀主门槛：桌面 ≥5 分才杀；零分不空耗主牌（持副对例外：夺先手下轮领对）
func test_defender_last_seat_kill_gate(test) -> void:
	var t := TrumpInfo.new(Card.Suit.HEART, Card.RANK_9)
	var kill_hand := [C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_K, 0)]
	var pair_hand := [C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_K, 0),
		C(Card.Suit.SPADE, Card.RANK_K, 1)]
	# 首位跟牌（非末家）桌面 5 分：不杀——之后队友可能更省地接走（垫分喂分）
	var first_pos := [{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_5, 0)], role = FollowRule.Role.LEAD}]
	test.eq(AiPlay.choose_play(kill_hand, t, first_pos, 3, 2), [kill_hand[1]],
		"非末家 5 分轮不杀主 → 垫 ♠K 留主给后面队友")
	# 末家 5 分：最小杀稳收（♣5 随记录进桌面凑 5 分；记录均不压过庄家领出 ♣8）
	var last_pos := [
		{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_8, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_5, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 0, cards = [C(Card.Suit.CLUB, Card.RANK_7, 1)], role = FollowRule.Role.FOLLOW_TYPE}]
	test.eq(AiPlay.choose_play(kill_hand, t, last_pos, 1, 2), [kill_hand[0]],
		"末家 5 分 → 最小杀 ♥7 稳收")
	# 末家零分：不空耗主牌 → 垫 ♠K
	var last_zero := [
		{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_8, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_7, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 0, cards = [C(Card.Suit.CLUB, Card.RANK_7, 1)], role = FollowRule.Role.FOLLOW_TYPE}]
	test.eq(AiPlay.choose_play(kill_hand, t, last_zero, 1, 2), [kill_hand[1]],
		"末家零分 → 不空杀，垫 ♠K")
	# 末家零分但持副对：杀主夺先手，下轮领 ♠KK
	test.eq(AiPlay.choose_play(pair_hand, t, last_zero, 1, 2), [pair_hand[0]],
		"末家零分持 ♠KK → 杀主夺先手以领对")


## 队友可压概率估计：压制牌全现身 + 队友公示无主 → 0；开局压制牌充足 → 1
func test_mate_beat_prob_bounds(test) -> void:
	var t := TrumpInfo.new(Card.Suit.HEART, Card.RANK_9)
	var hand := [C(Card.Suit.CLUB, Card.RANK_A, 0), C(Card.Suit.CLUB, Card.RANK_7, 0)]
	var plays := [{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_5, 0)], role = FollowRule.Role.LEAD}]
	# 比 ♣5 大的副牌 ♣ 全现身（♣9/♣2 是常主不算；♣A 另一副本也在历史）+
	# 之后队友（0、1）公示无主 → k = 0 → p = 0
	var seen_clubs: Array = []
	for r in [Card.RANK_7, Card.RANK_8, Card.RANK_10, Card.RANK_J,
			Card.RANK_Q, Card.RANK_K]:
		seen_clubs.append(C(Card.Suit.CLUB, r, 0))
		seen_clubs.append(C(Card.Suit.CLUB, r, 1))
	seen_clubs.append(C(Card.Suit.CLUB, Card.RANK_A, 1))
	var history := [{plays = [{seat = 0, cards = seen_clubs, role = FollowRule.Role.DISCARD}], winner = 0}]
	var voids := [true, true, false, false]
	test.eq(AiPlay._mate_beat_prob(5, Card.Suit.CLUB, history, plays, hand, t, voids, 2, 18), 0.0,
		"高♣全现身 + 队友无主 → 之后队友不可压（p=0）")
	test.eq(AiPlay._mate_beat_prob(5, Card.Suit.CLUB, [], plays, hand, t,
		[false, false, false, false], 2, 18), 1.0, "开局压制牌充足 → 必有队友可压（p=1）")


## ============================= 队友明显更强时尽量下分 =============================

## 情况 2（用户需求「队友已经出牌的牌力大于庄家出牌，应该尽可能下分」）：队友当前
## 赢轮且胜局已定——庄家已出手（剩余出手者全是队友）、或庄家已无法压过队友的牌
## （顶张领出 / 庄家公示无主且门内顶张）→ 跟牌出分最多的选项（分同留大牌），
## 不再出最小牌力；庄家尚未出手且仍可能压过时照旧出最小
func test_mate_win_feeds_max_points_follow(test) -> void:
	# 队友丁（座位 0）领 ♣K；庄家（座位 1）跟 ♣J 压不过；我（座位 2）握 ♣5/♣10/♣Q
	var plays := [
		{seat = 0, cards = [C(Card.Suit.CLUB, Card.RANK_K, 0)], role = FollowRule.Role.LEAD},
		{seat = 1, cards = [C(Card.Suit.CLUB, Card.RANK_J, 0)], role = FollowRule.Role.FOLLOW_TYPE}]
	var hand := [C(Card.Suit.CLUB, Card.RANK_5, 0), C(Card.Suit.CLUB, Card.RANK_10, 0),
		C(Card.Suit.CLUB, Card.RANK_Q, 0)]
	test.eq(AiPlay.choose_play(hand, trump, plays, 2, 1), [hand[1]],
		"队友赢轮 + 庄家已出手 → 跟 ♣10（10 分），不再出最小 ♣5")
	# 对子轮同理：♣10♣10（20 分）优先于 ♣55
	var plays_pair := [
		{seat = 0, cards = [C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_K, 1)], role = FollowRule.Role.LEAD},
		{seat = 1, cards = [C(Card.Suit.CLUB, Card.RANK_J, 0), C(Card.Suit.CLUB, Card.RANK_J, 1)], role = FollowRule.Role.FOLLOW_TYPE}]
	var hand_pair := [C(Card.Suit.CLUB, Card.RANK_5, 0), C(Card.Suit.CLUB, Card.RANK_5, 1),
		C(Card.Suit.CLUB, Card.RANK_10, 0), C(Card.Suit.CLUB, Card.RANK_10, 1)]
	test.eq(AiPlay.choose_play(hand_pair, trump, plays_pair, 2, 1),
		[hand_pair[2], hand_pair[3]], "对子轮：♣10♣10（20 分）优先于 ♣55")
	# 庄家尚未出手且仍可能压过 ♣J（未见 ♣Q/K/A 与主牌）→ 照旧出最小 ♣5
	var plays_open := [{seat = 0, cards = [C(Card.Suit.CLUB, Card.RANK_J, 0)], role = FollowRule.Role.LEAD}]
	var hand2 := [C(Card.Suit.CLUB, Card.RANK_5, 0), C(Card.Suit.CLUB, Card.RANK_10, 0)]
	test.eq(AiPlay.choose_play(hand2, trump, plays_open, 1, 2), [hand2[0]],
		"庄家未出手且可能压过 → 仍出最小 ♣5")
	# 队友领大王（无人能压）+ 庄家未出手：我握 ♠5/♠K → 胜局已定，下 ♠K
	var plays_bj := [{seat = 0, cards = [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0)], role = FollowRule.Role.LEAD}]
	var hand3 := [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_K, 0)]
	test.eq(AiPlay.choose_play(hand3, trump, plays_bj, 1, 2), [hand3[1]],
		"队友领大王无人能压 → 下 ♠K（旧行为 ♠5）")
	# 庄家公示无主 + 队友领门内顶张 ♥A：杀不了也跟不小 → 下 ♥K（不压过队友的 A）
	var voids := [false, false, true, false]
	var plays_ace := [{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_A, 0)], role = FollowRule.Role.LEAD}]
	var hand4 := [C(Card.Suit.HEART, Card.RANK_5, 0), C(Card.Suit.HEART, Card.RANK_K, 0)]
	test.eq(AiPlay.choose_play(hand4, trump, plays_ace, 1, 2, [], voids), [hand4[1]],
		"庄家无主 + 队友领 ♥A → 下 ♥K")
	test.eq(AiPlay.choose_play(hand4, trump, plays_ace, 1, 2), [hand4[0]],
		"庄家有主可能杀 ♥A → 仍出最小 ♥5")
	# 开关关闭 → 旧口径最小牌力
	AiPlay.feed_mate_win_on = false
	test.eq(AiPlay.choose_play(hand, trump, plays, 2, 1), [hand[0]],
		"feed_mate_win_on 关闭 → 旧口径出最小 ♣5")
	AiPlay.feed_mate_win_on = true


## 情况 1（用户需求「队友在自己后面出牌，但很明显队友有更强的牌；如庄家出单张大王，
## 则另一张在其它闲家手里」）：庄家领先的主牌单牌轮，数牌定位出「之后的队友必持
## 压制牌」——能压庄家的未见常主只可能在 之后的队友 / 已出手的前置队友 / 庄家余牌
## 三处（常主不入底）；庄家单张领出过的常主复本不在庄家余牌（_known_defender_trumps），
## 名额不够分时之后的队友必有持有 → 压不过时下最多的分、能压时喂分不少于骑分则让牌
func test_mate_certain_feeds_when_mate_holds_top_trump(test) -> void:
	# 庄家（座位 2）曾单张领出大王 → 另一张大王已知在闲家手中
	var history := [{plays = [
		{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.SPADE, Card.RANK_7, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_7, 0)], role = FollowRule.Role.DISCARD},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD}], winner = 2}]
	var no_void := [false, false, false, false]
	var big_joker_copy1 := C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1)
	var known := AiPlay._known_defender_trumps(history, [], 2, trump, no_void)
	test.check(known.has(big_joker_copy1.key()), "庄家单张领大王 → 另一张大王已知在闲家手中")
	# 庄家领小王；我（座位 3）首位跟牌，之后还有队友 0、1；我握 ♠5/♠K 压不过
	# （庄家剩 12 张：反例里两张大王都可能仍在庄家余牌）
	var plays := [{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)], role = FollowRule.Role.LEAD}]
	var hand := [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_K, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.HEART, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0)]
	test.eq(AiPlay.choose_play(hand, trump, plays, 3, 2, history), [hand[1]],
		"另一张大王必在之后队友手里 → 下 ♠K（旧行为 ♠5）")
	test.eq(AiPlay.choose_play(hand, trump, plays, 3, 2, [], no_void, 12), [hand[0]],
		"无复本情报：两张大王可能都在庄家余牌 → 不下分（旧口径 ♠5）")
	AiPlay.infer_single_lead_on = true  # 可选加严：庄家单张领主牌 → 王不在庄家余牌
	test.eq(AiPlay.choose_play(hand, trump, plays, 3, 2), [hand[1]],
		"领出口径推断开启 → 王必在闲家手中 → 下 ♠K")
	AiPlay.infer_single_lead_on = false
	# 我是第二位跟牌（座位 0），前置队友 3 已跟 ♠5 且未公示无主：大王可能就在他手里 → 不确定
	var plays_second := [
		{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.SPADE, Card.RANK_5, 1)], role = FollowRule.Role.FOLLOW_TYPE}]
	test.eq(AiPlay.choose_play(hand, trump, plays_second, 0, 2), [hand[0]],
		"前置队友未公示无主：大王可能在他手里 → 不确定（旧口径 ♠5）")
	# 前置队友 3 垫 ♥7 公示无主 → 大王必在之后的队友 1 手里 → 下 ♠K
	var plays_void := [
		{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_7, 0)], role = FollowRule.Role.DISCARD}]
	test.eq(AiPlay.choose_play(hand, trump, plays_void, 0, 2, history, [false, false, false, true]), [hand[1]],
		"前置队友公示无主 → 之后的队友必持大王 → 下 ♠K")
	# 能压过时：庄家领正R（♠9），我握 ♠5/♠K/小王；另一张大王已知在闲家、小王复本
	# 可能在庄家余牌 → 压制牌 2 > 庄家名额 1 → 之后队友必压 → 喂 ♠K 留小王
	var plays_r := [{seat = 2, cards = [C(Card.Suit.SPADE, Card.RANK_9, 0)], role = FollowRule.Role.LEAD}]
	var hand_r := [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_K, 0),
		C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.HEART, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0)]
	test.eq(AiPlay.choose_play(hand_r, trump, plays_r, 3, 2, history, no_void, 12), [hand_r[1]],
		"能压但之后队友必压 → 喂 ♠K 留小王（旧行为直接小王抢下）")
	# 喂分不及骑分 → 骑分抢下：庄家领 ♠J，我握 ♠K（10 分赢张）/♠7，压制牌充足必在队友
	var plays_j := [{seat = 2, cards = [C(Card.Suit.SPADE, Card.RANK_J, 0)], role = FollowRule.Role.LEAD}]
	var hand_j := [C(Card.Suit.SPADE, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_K, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.HEART, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0)]
	test.eq(AiPlay.choose_play(hand_j, trump, plays_j, 3, 2, [], no_void, 12), [hand_j[1]],
		"喂分 0 < 骑分 10 → ♠K 抢下骑分")
	# 庄家是跟牌压过队友而非领出（可能还藏着大王）→ 推断不成立
	var plays_follow := [
		{seat = 0, cards = [C(Card.Suit.SPADE, Card.RANK_5, 0)], role = FollowRule.Role.LEAD},
		{seat = 1, cards = [C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)], role = FollowRule.Role.FOLLOW_TYPE}]
	var hand_f := [C(Card.Suit.SPADE, Card.RANK_5, 1), C(Card.Suit.SPADE, Card.RANK_K, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.HEART, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0)]
	test.eq(AiPlay.choose_play(hand_f, trump, plays_follow, 2, 1, history, no_void, 12), [hand_f[0]],
		"庄家跟牌领先：大王可能仍在庄家余牌 → 不确定（旧口径 ♠5）")
	# 开关关闭 → 旧口径
	AiPlay.mate_certain_feed_on = false
	test.eq(AiPlay.choose_play(hand, trump, plays, 3, 2, history), [hand[0]],
		"mate_certain_feed_on 关闭 → 旧口径 ♠5")
	AiPlay.mate_certain_feed_on = true


## 已知在闲家手中的常主：庄家公示无主 → 全部未见常主；庄家单张领出 ♥2 → 另一张 ♥2
## 不在庄家余牌；可选的领出口径推断：单张领出非王主牌 → 王不在庄家余牌，单张领出王 →
## 只有比它大的王不在（领出大王时单张小王仍可能在余牌）
func test_known_defender_trumps_sources(test) -> void:
	var no_void := [false, false, false, false]
	var bj0 := C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0)
	var sj0 := C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)
	var sj1 := C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 1)
	var all := AiPlay._known_defender_trumps([], [], 2, trump, [false, false, true, false])
	test.check(all.has(C(Card.Suit.HEART, Card.RANK_2, 1).key()) and all.has(C(Card.Suit.CLUB, Card.RANK_9, 0).key()),
		"庄家公示无主 → 全部常主已知在闲家手中")
	var history := [{plays = [
		{seat = 2, cards = [C(Card.Suit.HEART, Card.RANK_2, 0)], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.SPADE, Card.RANK_7, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_7, 0)], role = FollowRule.Role.DISCARD},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD}], winner = 2}]
	var known := AiPlay._known_defender_trumps(history, [], 2, trump, no_void)
	test.check(known.has(C(Card.Suit.HEART, Card.RANK_2, 1).key()), "单张领出 ♥2 → 另一张 ♥2 不在庄家余牌")
	test.check(not known.has(C(Card.Suit.CLUB, Card.RANK_2, 0).key()), "♣2 复本未领出 → 仍可能在庄家余牌")
	test.check(not known.has(bj0.key()), "领出口径推断默认关闭 → 王仍可能在庄家余牌")
	AiPlay.infer_single_lead_on = true
	var known2 := AiPlay._known_defender_trumps(history, [], 2, trump, no_void)
	test.check(known2.has(bj0.key()), "推断开启：庄家单张领非王主牌 → 王不在庄家余牌")
	# 单张领出小王 → 大王不在庄家余牌；单张领出大王 → 小王仍可能在
	var sj_history := [{plays = [
		{seat = 2, cards = [sj0], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.SPADE, Card.RANK_7, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_7, 0)], role = FollowRule.Role.DISCARD},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD}], winner = 2}]
	var known_sj := AiPlay._known_defender_trumps(sj_history, [], 2, trump, no_void)
	test.check(known_sj.has(bj0.key()) and known_sj.has(sj1.key()),
		"单张领小王 → 大王不在庄家余牌（复本推断另盖小王复本）")
	var bj_history := [{plays = [
		{seat = 2, cards = [bj0], role = FollowRule.Role.LEAD},
		{seat = 3, cards = [C(Card.Suit.SPADE, Card.RANK_7, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_7, 0)], role = FollowRule.Role.DISCARD},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD}], winner = 2}]
	var known_bj := AiPlay._known_defender_trumps(bj_history, [], 2, trump, no_void)
	test.check(not known_bj.has(sj0.key()) and not known_bj.has(sj1.key()),
		"单张领大王 → 小王仍可能在庄家余牌（只排除更大的王）")
	AiPlay.infer_single_lead_on = false
	# 队友单张领出不构成庄家情报
	var mate_history := [{plays = [
		{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_2, 0)], role = FollowRule.Role.LEAD},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_7, 0)], role = FollowRule.Role.DISCARD},
		{seat = 2, cards = [C(Card.Suit.HEART, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD},
		{seat = 3, cards = [C(Card.Suit.HEART, Card.RANK_Q, 0)], role = FollowRule.Role.DISCARD}], winner = 0}]
	test.check(AiPlay._known_defender_trumps(mate_history, [], 2, trump, no_void).is_empty(),
		"队友领出 → 无庄家情报")


## 胜局已定跟牌选牌：分最多者优先，分同取牌力最小者
func test_pick_feed_follow_prefers_most_points(test) -> void:
	var options := [
		{cards = [C(Card.Suit.CLUB, Card.RANK_5, 0)], power = 5},
		{cards = [C(Card.Suit.CLUB, Card.RANK_10, 0)], power = 10},
		{cards = [C(Card.Suit.CLUB, Card.RANK_K, 0)], power = 13},
		{cards = [C(Card.Suit.CLUB, Card.RANK_A, 0)], power = 14}]
	var feed: Array = AiPlay._pick_feed_follow(options)
	test.eq(feed, [options[1].cards[0]], "10 与 K 同分 → 取牌力更小的 ♣10（留 ♣K）")


## 必胜跟牌骑分：同型能压且必胜 → 含分选项优先（5/10/K 随稳赢轮落袋）
func test_point_ride_prefers_point_bearing_option(test) -> void:
	var winning := [
		{cards = [C(Card.Suit.CLUB, Card.RANK_J, 0)], power = 11},
		{cards = [C(Card.Suit.CLUB, Card.RANK_K, 0)], power = 13}]
	test.eq(AiPlay._pick_winning_grab(winning).cards, [winning[1].cards[0]],
		"必胜轮骑分：♣K（10 分）优先于 ♣J")
	AiPlay.point_ride_on = false
	test.eq(AiPlay._pick_winning_grab(winning).cards, [winning[0].cards[0]],
		"point_ride_on 关闭 → 最小牌力 ♣J")
	AiPlay.point_ride_on = true


## 必输轮跟牌王压轴（用户报告「庄家出大王，闲家陪大王而不出 5/10/K」）：压不住且队友
## 也压不住时按最小代价跟牌——手里只剩王加分牌时宁送分，王是绝对赢张留到后面赢轮；
## 无分小主牌照旧先出；开关关闭回旧口径（王与无分小牌同档先出）
func test_lost_follow_keeps_jokers_over_points(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var big1 := C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1)
	var small0 := C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0)
	var plays := [{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0)], role = FollowRule.Role.LEAD}]
	# 大王 + ♠K + ♠5：旧口径把大王当「无分牌」先扔（陪王）；现行送 ♠5
	var hand := [big1, C(Card.Suit.SPADE, Card.RANK_K, 0), C(Card.Suit.SPADE, Card.RANK_5, 0)]
	test.eq(AiPlay.choose_play(hand, t, plays, 3, 2), [hand[2]], "必输轮：送 ♠5 不陪大王")
	# 大王 + 小王 + ♠K：两王都留，送 ♠K
	var hand2 := [big1, small0, C(Card.Suit.SPADE, Card.RANK_K, 0)]
	test.eq(AiPlay.choose_play(hand2, t, plays, 3, 2), [hand2[2]], "大小王都在：送 ♠K")
	# 有无分小主牌照旧先出（王的优先级只在分牌之后）
	var hand3 := [big1, C(Card.Suit.SPADE, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_5, 0)]
	test.eq(AiPlay.choose_play(hand3, t, plays, 3, 2), [hand3[1]], "无分小主 ♠7 仍先于 ♠5 与王")
	# 只剩王：被迫出（小王先于大王）
	var hand4 := [big1, small0]
	test.eq(AiPlay.choose_play(hand4, t, plays, 3, 2), [small0], "只剩两王 → 小王先出")
	# 对子轮同理：大王对领出，小王对 + ♠55 → 送 ♠55 留小王对
	var plays_pair := [{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 1)],
		role = FollowRule.Role.LEAD}]
	var hand5 := [small0, C(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 1),
		C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_5, 1)]
	var play5 := AiPlay.choose_play(hand5, t, plays_pair, 3, 2)
	test.eq(play5, [hand5[2], hand5[3]], "对子轮：送 ♠55 留小王对")
	test.check(FollowRule.is_legal(hand5, play5, Combo.detect(plays_pair[0].cards, t), t).legal, "跟对通过引擎校验")
	# 开关关闭 → 旧口径：王作无分小牌先出
	AiPlay.lost_keep_joker_on = false
	test.eq(AiPlay.choose_play(hand, t, plays, 3, 2), [big1], "开关关闭：旧口径陪大王")
	AiPlay.lost_keep_joker_on = true


## 主牌拖拉机轮跟牌（用户报告回归）：两对不成拖、主牌多于张数 → 两对都跟出
## （副R对先挑、主花色普通对次之——不出散张留住主花色对）
func test_main_tractor_follow_exhausts_pairs(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var lead_cards := [C(Card.Suit.SPADE, Card.RANK_7, 0), C(Card.Suit.SPADE, Card.RANK_7, 1),
		C(Card.Suit.SPADE, Card.RANK_8, 0), C(Card.Suit.SPADE, Card.RANK_8, 1)]
	var plays := [{seat = 2, cards = lead_cards, role = FollowRule.Role.LEAD}]
	var hand := [C(Card.Suit.HEART, Card.RANK_9, 0), C(Card.Suit.HEART, Card.RANK_9, 1),
		C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_5, 1),
		C(Card.Suit.SPADE, Card.RANK_J, 0), C(Card.Suit.SPADE, Card.RANK_Q, 0),
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.CLUB, Card.RANK_K, 0)]
	var play := AiPlay.choose_play(hand, t, plays, 1, 2)
	test.eq(play, [hand[0], hand[1], hand[2], hand[3]],
		"两对不成拖：副R对 + 主花色对全跟出（不出散张留对）")
	# 与引擎校验互检
	var lead := Combo.detect(lead_cards, t)
	test.check(FollowRule.is_legal(hand, play, lead, t).legal, "AI 跟牌过引擎校验")


## 甩牌含主牌对子时拆为单张一并甩出（7.3：任意张主牌单牌）
func test_banker_dump_includes_trump_pair(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.SPADE, Card.RANK_9, 0), C(Card.Suit.SPADE, Card.RANK_9, 1),
		C(Card.Suit.SPADE, Card.RANK_J, 0), C(Card.Suit.HEART, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_K, 1)]
	var dump := AiPlay.choose_play(hand, t, [], 2, 2, [], [true, true, false, true])
	test.eq(dump, [hand[0], hand[1], hand[2]], "甩牌 = 全部主牌（主牌对拆作两张单张）")
	test.eq(dump.size(), hand.size() - 2, "副牌 ♥KK 留待甩后稳赢轮次")


## 闲家单张试探 ①：确定庄家还剩 ♣ → 领该门最大牌 ♣K（出分试探）
func test_defender_probes_banker_held_suit(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.CLUB, Card.RANK_K, 0), C(Card.Suit.CLUB, Card.RANK_5, 0),
		C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.DIAMOND, Card.RANK_7, 0)]
	var history := [{plays = [
		{seat = 0, cards = [C(Card.Suit.CLUB, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_7, 1)], role = FollowRule.Role.LEAD},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_8, 0), C(Card.Suit.DIAMOND, Card.RANK_J, 0)], role = FollowRule.Role.DISCARD},
		{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_J, 0), C(Card.Suit.CLUB, Card.RANK_Q, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_8, 0), C(Card.Suit.CLUB, Card.RANK_9, 0)], role = FollowRule.Role.FOLLOW_TYPE}], winner = 2}]
	var lead := AiPlay.choose_play(hand, t, [], 1, 2, history)
	test.eq(lead, [hand[0]], "庄家跟过 ♣（确定还剩）→ 领 ♣K 出分试探")


## 闲家单张试探 ②：不确定庄家剩什么 → 领 A 级大牌试探
func test_defender_probes_uncertain_high_card(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.CLUB, Card.RANK_7, 0),
		C(Card.Suit.DIAMOND, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_5, 0)]
	var lead := AiPlay.choose_play(hand, t, [], 1, 2)
	test.eq(lead, [hand[0]], "无庄家花色情报 → 领 ♠ 之外最大的 ♥A 试探（旧版会领主牌 ♠5）")


## 闲家单张试探 ③：无 A/Q 级牌可试探 → 回退默认（最强单张）
func test_defender_no_probe_with_low_cards(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_8, 0)]
	var lead := AiPlay.choose_play(hand, t, [], 1, 2)
	test.eq(lead, [hand[1]], "无 A/Q 试探资本 → 回退默认最强单张 ♣8")


## 甩牌上限（用户定夺）：一次最多甩 5 张，主牌更多时分多轮甩
func test_banker_dump_capped_at_five(test) -> void:
	var t := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.SPADE, Card.RANK_5, 0), C(Card.Suit.SPADE, Card.RANK_7, 0),
		C(Card.Suit.SPADE, Card.RANK_8, 0), C(Card.Suit.SPADE, Card.RANK_10, 0),
		C(Card.Suit.SPADE, Card.RANK_J, 0), C(Card.Suit.SPADE, Card.RANK_Q, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0)]
	test.eq(AiPlay.DUMP_CAP, 5, "甩牌上限常量为 5")
	var dump := AiPlay.choose_play(hand, t, [], 2, 2, [], [true, true, false, true])
	test.eq(dump.size(), 5, "6 张主牌在手 → 一次只甩前 5 张")
	test.eq(dump, [hand[0], hand[1], hand[2], hand[3], hand[4]], "甩出的是前 5 张主牌（余下轮次继续）")


## ============================= 残局留牌（庄家扫荡期闲家垫牌） =============================

## 死门先垫（dump_dead_suit_on）：庄家已缺门花色的牌对庄家毫无捕获价值，其无分牌最先垫
## （先于别门无分牌与一切分牌）；分牌照旧受分牌保护；庄家垫牌不走此规则；开关关闭回旧口径
func test_defender_dump_clears_banker_void_suit_first(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	# ♦ 为庄家缺门；♣ 顶 Q（中性门）、♥ 顶 K（强门）
	var hand := [C(Card.Suit.DIAMOND, Card.RANK_A, 0), C(Card.Suit.DIAMOND, Card.RANK_8, 0),
		C(Card.Suit.CLUB, Card.RANK_Q, 0), C(Card.Suit.HEART, Card.RANK_7, 0),
		C(Card.Suit.HEART, Card.RANK_K, 0)]
	var dead := [Card.Suit.DIAMOND]
	test.eq(AiPlay.build_discard(hand, trump, 2, false, [], [], false, true, dead),
		[hand[1], hand[0]], "死门无分牌先垫：♦8 → ♦A（强门 ♦ 不再压轴）")
	test.eq(AiPlay.build_discard(hand, trump, 5, false, [], [], false, true, dead),
		[hand[1], hand[0], hand[2], hand[3], hand[4]], "死门之后照旧：♣Q → ♥7 → 分牌 ♥K 压轴")
	test.eq(AiPlay.build_discard(hand, trump, 2, false, [], [], false, false, dead),
		[hand[2], hand[3]], "庄家垫牌不走死门先垫（♣Q → ♥7 旧口径）")
	AiPlay.dump_dead_suit_on = false
	test.eq(AiPlay.build_discard(hand, trump, 2, false, [], [], false, true, dead),
		[hand[2], hand[3]], "开关关闭：旧口径 ♣Q → ♥7")
	AiPlay.dump_dead_suit_on = true
	# 死门分牌照旧受保护：不因花色死门而先垫
	var hand2 := [C(Card.Suit.DIAMOND, Card.RANK_K, 0), C(Card.Suit.HEART, Card.RANK_A, 0),
		C(Card.Suit.HEART, Card.RANK_7, 0), C(Card.Suit.CLUB, Card.RANK_Q, 0)]
	test.eq(AiPlay.build_discard(hand2, trump, 3, false, [], [], false, true, dead),
		[hand2[3], hand2[2], hand2[1]], "死门分牌 ♦K 不先垫：♣Q → ♥7 → ♥A")


## 捕获池：手牌每张副牌能压过的未见同花牌张数（常主不计；已出牌与本手牌不算未见）
func test_capture_pool_counts_unseen_lower_cards(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [C(Card.Suit.HEART, Card.RANK_A, 0), C(Card.Suit.HEART, Card.RANK_7, 0)]
	var pools := AiPlay._capture_pool(hand, [], [], trump)
	test.eq(int(pools[hand[0].key()]), 13, "♥A：未见 ♥ 里比它小的 13 张（♥9 是常主不计）")
	test.eq(int(pools[hand[1].key()]), 2, "♥7：只剩两张 ♥5 可压")


## 残局留牌台夹具：庄家（座位 2）在 ♣ 轮跟过 ♣7 → ♣ 是庄家出过的门；本家（座位 3）握
## 工具牌 ♣J、未缺门的 ♥10、无关注牌 ♦7、捕获门顶张 ♦A。三家闲家公示无主，庄家领大王
## （绝对主牌，无人能压 → 纯垫牌）
func _keep_fixture() -> Dictionary:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var history := [{plays = [
		{seat = 0, cards = [C(Card.Suit.CLUB, Card.RANK_10, 0)], role = FollowRule.Role.LEAD},
		{seat = 1, cards = [C(Card.Suit.HEART, Card.RANK_7, 0)], role = FollowRule.Role.DISCARD},
		{seat = 2, cards = [C(Card.Suit.CLUB, Card.RANK_7, 0)], role = FollowRule.Role.FOLLOW_TYPE},
		{seat = 3, cards = [C(Card.Suit.CLUB, Card.RANK_5, 0)], role = FollowRule.Role.FOLLOW_TYPE}],
		winner = 2}]
	var hand := [C(Card.Suit.CLUB, Card.RANK_J, 0), C(Card.Suit.HEART, Card.RANK_10, 0),
		C(Card.Suit.DIAMOND, Card.RANK_7, 0), C(Card.Suit.DIAMOND, Card.RANK_A, 0)]
	var leads := [{seat = 2, cards = [C(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0)],
		role = FollowRule.Role.LEAD}]
	return {trump = trump, history = history, hand = hand, leads = leads,
		voids = [true, true, false, true]}


## 同一局面连续垫牌到空（每轮都是庄家领大王、本家被迫垫 1 张），返回垫序
func _dump_sequence(fx: Dictionary, voids: Array) -> Array:
	var out: Array = []
	var hand: Array = (fx.hand as Array).duplicate()
	while not hand.is_empty():
		var cards: Array = AiPlay.choose_play(hand, fx.trump, fx.leads, 3, 2, fx.history, voids)
		out.append(cards[0])
		for k in hand.size():
			if hand[k].key() == cards[0].key():
				hand.remove_at(k)
				break
	return out


## 残局留牌保护键（_keep_protect，全员无主门禁）：工具牌与未缺门的 10/K 压到一切副牌
## 之后（无关注牌与捕获门顶张先行）；四种开关组合垫序互不相同；门禁关闭时回旧口径
func test_defender_keep_protect_orders_dump_tail(test) -> void:
	var fx := _keep_fixture()
	var hand: Array = fx.hand
	# 现行：无关注牌 ♦7 → 捕获门顶张 ♦A → 工具牌 ♣J → 10 分牌 ♥10
	test.eq(_dump_sequence(fx, fx.voids), [hand[2], hand[3], hand[0], hand[1]],
		"现行：工具牌与 10/K 垫到最后")
	# 消融：只留工具牌 → ♥10 不后置（在捕获门顶张之前）；只留 10/K → ♣J 按门类别先清
	AiPlay.point_keep_on = false
	test.eq(_dump_sequence(fx, fx.voids), [hand[2], hand[1], hand[3], hand[0]],
		"只留工具牌：♥10 先于 ♦A 垫出，♣J 压轴")
	AiPlay.point_keep_on = true
	AiPlay.tool_protect_on = false
	test.eq(_dump_sequence(fx, fx.voids), [hand[0], hand[2], hand[3], hand[1]],
		"只留 10/K：♣J 按门类别先清，♥10 压轴")
	AiPlay.tool_protect_on = true
	# 门禁：无公示（默认全 false）→ 保护不生效、捕获门也不设 → 旧垫序（分牌压轴）
	test.eq(_dump_sequence(fx, [false, false, false, false]),
		[hand[0], hand[2], hand[3], hand[1]], "无全员无主公示 → 不保护，旧垫序")
	AiPlay.keep_all_void_only = false
	test.eq(_dump_sequence(fx, [false, false, false, false]), [hand[2], hand[3], hand[0], hand[1]],
		"不设门禁：无公示也保护")
	AiPlay.keep_all_void_only = true
	# 保护键本身：♣J（工具牌）+ ♥10（未缺门的 10）；庄家已无副牌 → 无可捉、不保护
	var keeps: Dictionary = AiPlay._keep_protect(hand, fx.history, fx.leads, fx.trump, 3, fx.voids, 2, -1)
	test.check(keeps.has(hand[0].key()) and keeps.has(hand[1].key()), "工具牌 ♣J 与 ♥10 入选")
	test.check(not keeps.has(hand[2].key()) and not keeps.has(hand[3].key()), "无关注牌 ♦7 / ♦A 不入选")
	test.check(AiPlay._keep_protect(hand, fx.history, fx.leads, fx.trump, 3, fx.voids, 2, 6).is_empty(),
		"庄家剩牌 ≤ 未见主牌（已无副牌）→ 不保护")


## 喂分口径不受留牌保护影响：队友领先（庄家已垫牌）时分最多的照喂
func test_defender_keep_protect_not_in_feed(test) -> void:
	var trump := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	# 队友甲（座位 0）领 ♥A，庄家（座位 2）已垫牌；本家（座位 3）无 ♥
	var plays := [
		{seat = 0, cards = [C(Card.Suit.HEART, Card.RANK_A, 0)], role = FollowRule.Role.LEAD},
		{seat = 1, cards = [C(Card.Suit.CLUB, Card.RANK_10, 0)], role = FollowRule.Role.DISCARD},
		{seat = 2, cards = [C(Card.Suit.DIAMOND, Card.RANK_8, 0)], role = FollowRule.Role.DISCARD}]
	var hand := [C(Card.Suit.HEART, Card.RANK_10, 0), C(Card.Suit.DIAMOND, Card.RANK_K, 0),
		C(Card.Suit.CLUB, Card.RANK_8, 0)]
	test.eq(AiPlay.choose_play(hand, trump, plays, 3, 2, [], [true, true, false, true]), [hand[0]],
		"队友赢轮：♥10 照喂（留牌保护仅非喂分口径）")
