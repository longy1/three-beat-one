class_name AiPlay
extends RefCounted
## AI 出牌侧策略（M2 贪心基线）：叫主 / 扣底 / 领出 / 跟杀垫。
## 数据进/决策出：不持有引擎引用，不读引擎内部状态——联机服务端
## 可绕过 AiPolicy 门面直接调用（M4 预留）。
##
## 策略概要：
## - 叫主：花色按张数/大牌/对子加权；R 选持有最多（成对额外加成）的点数
## - 扣底：保留顶牌最强的副花色整门（赢张引擎），其余分牌优先入底（规则 8.2 策略注记），不扣常主
## - 领出：手中牌力最大的完整牌型（拖拉机 > 对子 > 单张）
## - 跟牌：有同型 → 队友赢轮且庄家未出手、副牌轮握门内绝对顶张（A/2）→ 压上
##   （先出否认庄家同点复本，见 _teammate_cover_option）；其余队友领先出最小
##   （不拆台）；能压过庄家当前牌 → 分够大 / 收官位直接抢下（必胜轮优先含分选项
##   骑分，见 _pick_winning_grab），单牌轮前置位先估「之后队友可压概率」
##   （_mate_beat_prob）：大概率能大 → 让牌垫分（省我方牌力，分随队友赢轮落袋；
##   持副牌对子抬阈值——先手价值在下轮领对，见 follow_yield_on 开关组；主牌单牌轮
##   喂分门槛下调 yield_p_trump——前置位有对才抢权，否则让后面先大拿牌权）；
##   压不住且队友也难压 → 最小代价跟牌，王压轴不陪王（_pick_lost_follow）
## - 下分：庄家当前领先且未现身牌中仍有同型能压过其当前牌（队友可能握有）→ 垫分进该轮；
##   确定无人能压（如双大王已现身、庄家出小王）→ 保留分牌；主牌对子/拖拉机轮
##   之后的队友几乎不可能握有更高主牌对 → 不提前喂分（pair_feed_gate）
## - 队友明显更强时尽量下分（见 feed_mate_win_on / mate_certain_feed_on）：队友已赢轮且
##   庄家已出手或已无法压过（_banker_cannot_beat）→ 跟牌出分最多的选项；庄家领先的主牌
##   单牌轮，之后的队友必持压制牌（_mate_beat_certain 数牌定位）→ 压不过时下最多的分、
##   能压时喂分不少于骑分则让牌留赢张
## - 杀/垫：无领出花色时，桌面 ≥10 分或最后一手且能压过 → 最小杀
##   （闲家收官位桌面零分且无副牌对不空杀——主牌留给大分轮；持副对可杀主夺先手
##   领对，见 kill_pair_lead_on）；否则垫最差牌
##   （防守方在队友领先时垫分喂队友）；垫牌避开队友已清的副花色（每门留一家闲家守门，
##   按庄家剩牌量动态放宽：残局守门无意义则解除避让），并按花色顶牌分级：
##   顶 ≤10 无赢张的门尽早清理，含 K/A 的门更多保留
## - 捕获门（用户口径「主花色」，见 _capture_suit）：每家闲家认一门本家最强副花色
##   （顶 ≥K）留牌聚焦，仅在所有闲家无主的残局生效（capture_all_void_only 门禁，
##   用户定夺：有主常态留牌配合跟喂守，不随便清别门）。MC 测注：该机制各形态
##   净利庄家 ~2 分百分点（门禁覆盖 ~80% 对局），保留为定夺口径；顶张压制
##   （队友赢轮 A 要压不留，见 _teammate_cover_option）弱正向默认开启
## 全部输出交由 GameEngine 校验；自动对局测试（test_ai_policy.gd）即其正确性验证。


## ============================= 叫主 =============================

## 选主花色 + 常主点数 R（花色重张数/大牌/对子；R 重持有量与成对）
static func choose_trump(hand: Array) -> Dictionary:
	var best_suit := Card.Suit.SPADE
	var best_suit_score := -1
	for s in Card.NORMAL_SUITS:
		var count := 0
		var pairs := 0
		var big := 0
		var groups := Combo.pair_groups(hand)
		for key in groups:
			var g: Array = groups[key]
			if g[0].suit != s:
				continue
			count += g.size()
			if g[0].rank >= Card.RANK_A:
				big += g.size()
			if g.size() >= 2:
				pairs += 1
		var score := count * 2 + big * 2 + pairs * 5
		if score > best_suit_score:
			best_suit_score = score
			best_suit = s
	var best_rank := Card.RANK_A
	var best_rank_score := -1
	var groups := Combo.pair_groups(hand)
	for r in Card.RANKS:
		var copies := 0
		var pairs := 0
		for key in groups:
			var g: Array = groups[key]
			if g[0].rank == r:
				copies += g.size()
				if g.size() >= 2:
					pairs += 1
		var score := copies + pairs * 3
		if score >= best_rank_score:  # 平手取较高点数（RANKS 顺序靠后者更大）
			best_rank_score = score
			best_rank = r
	return {suit = best_suit, rank = best_rank}


## ============================= 扣底 =============================

## 扣底（8.2 策略注记，平衡细化）：
## - 保留一门副花色整门在手作赢张引擎：选顶牌牌力最强（平手取更长）且 ≥2 张的门，
##   其分牌随整门保留（顶张赢面大，不必白扣入底）
## - 其余副牌：分牌优先入底（底牌分闲家极难得），再按牌力补足
## - 保留门仅在其余副牌凑不满时才从最弱处扣起（尽量保整门）；常主始终不扣
static func choose_discard(hand: Array, trump: TrumpInfo, bottom_size: int) -> Array:
	var side: Array = []
	for c in hand:
		if not trump.is_trump(c):
			side.append(c)
	# 选保留门：按花色分组，顶牌牌力最大者当选
	var by_suit := {}
	for c in side:
		var s: int = trump.effective_suit(c)
		if not by_suit.has(s):
			by_suit[s] = []
		by_suit[s].append(c)
	var kept_suit := -1
	var best_top := -1
	var best_size := 0
	for s in by_suit:
		var cards: Array = by_suit[s]
		if cards.size() < 2:
			continue
		var top := 0
		for c in cards:
			top = maxi(top, trump.card_power(c))
		if top > best_top or (top == best_top and cards.size() > best_size):
			best_top = top
			best_size = cards.size()
			kept_suit = s
	# 保留门之外的副牌：分牌优先入底、牌力弱优先
	var pool: Array = []
	for c in side:
		if trump.effective_suit(c) != kept_suit:
			pool.append(c)
	pool.sort_custom(func(a: Card, b: Card) -> bool:
		if a.points() != b.points():
			return a.points() > b.points()
		return trump.card_power(a) < trump.card_power(b))
	var discard: Array = []
	for c in pool:
		if discard.size() >= bottom_size:
			break
		discard.append(c)
	# 保留门凑数：从最弱处扣起，尽量少破整门
	if discard.size() < bottom_size and kept_suit != -1:
		var kept_cards: Array = by_suit[kept_suit]
		kept_cards.sort_custom(func(a: Card, b: Card) -> bool:
			return trump.card_power(a) < trump.card_power(b))
		for c in kept_cards:
			if discard.size() >= bottom_size:
				break
			discard.append(c)
	# 副牌不足：补最弱的主花色普通牌（仍不扣常主）
	if discard.size() < bottom_size:
		var main_normal: Array = []
		for c in hand:
			if trump.is_trump(c) and not trump.is_permanent_trump(c) and not discard.has(c):
				main_normal.append(c)
		main_normal.sort_custom(func(a: Card, b: Card) -> bool:
			return trump.card_power(a) < trump.card_power(b))
		for c in main_normal:
			if discard.size() >= bottom_size:
				break
			discard.append(c)
	# 极端情况仍不足：按牌力补最低的牌
	for c in hand:
		if discard.size() >= bottom_size:
			break
		if not discard.has(c):
			discard.append(c)
	return discard


## ============================= 出牌 =============================

## 出牌决策（数据进/决策出）。plays 为本轮已出记录 [{ seat, cards, role }]，
## plays[0] 为领出；空数组表示本手领出。
## history = 已结算轮次（可空）、trump_void = 7.3 无主公示（seat → bool，可空）、
## banker_cards = 庄家剩牌张数（守门放宽依据，见 _guard_avoid_suits；缺省 -1 = 未知，
## 守门按全量口径）：供领出角色策略做情报推断，缺省时退化为纯手牌贪心。
static func choose_play(hand: Array, trump: TrumpInfo, plays: Array, seat: int, banker_seat: int,
		history: Array = [], trump_void: Array = [false, false, false, false],
		banker_cards: int = -1) -> Array:
	if plays.is_empty():
		return _choose_lead(hand, trump, seat, banker_seat, history, trump_void)

	# 捕获门门禁判定（用户定夺）：所有闲家（含本家）都无主 → 残局聚焦清别门；
	# 有主常态不聚焦、留牌配合（跟牌/喂分/守门）。本家无主按手牌自判（公示滞后无妨）。
	# capture_late_only 时再加严：庄家剩牌 ≤ 守门解除阈值（真残局，末局轮次已有限）。
	var all_defenders_void := trump_void.size() == 4
	if all_defenders_void:
		for c in hand:
			if trump.is_trump(c):
				all_defenders_void = false
				break
		if all_defenders_void:
			for d in 4:
				if d != banker_seat and d != seat and not trump_void[d]:
					all_defenders_void = false
					break
	if all_defenders_void and capture_late_only:
		all_defenders_void = banker_cards >= 0 and banker_cards <= GUARD_PARTIAL_MIN

	# 残局留牌保护键：上帝视角（台架专用）+ 闲家留牌保护（全员无主残局，见 _keep_protect）
	var protect := _oracle_protect(hand, trump)
	if seat != banker_seat and (all_defenders_void or not keep_all_void_only):
		var keeps := _keep_protect(hand, history, plays, trump, seat, trump_void, banker_seat,
			banker_cards)
		for k in keeps:
			protect[k] = true

	var lead := Combo.detect(plays[0].cards, trump)
	if lead == null:
		# 主牌甩打轮（7.3）：领出为不成型多张主牌，领出者必胜——纯垫牌；
		# 领出者是闲家队友时优先垫分喂队友
		var leader_seat: int = plays[0].seat
		var feed: bool = seat != banker_seat and leader_seat != banker_seat and leader_seat != seat
		return build_discard(hand, trump, plays[0].cards.size(), feed,
			_guard_avoid_suits(history, trump, seat, banker_seat, banker_cards),
			_defender_focus_suit(history, trump, seat, banker_seat, hand),
			false, seat != banker_seat, _banker_void_suits(history, trump, banker_seat),
			all_defenders_void, protect)
	# 部分结算判定"当前最大者"：settle 与 plays 同构（键名 seat），直接传入
	var cur: Dictionary = Trick.settle(plays, trump)
	if not cur.ok:
		return [hand[0]]
	var winner_combo := Combo.detect(plays[cur.winner].cards, trump)
	var beat_power := Combo.power(winner_combo, trump)
	var i_am_defender := seat != banker_seat
	var winner_is_teammate: bool = i_am_defender and cur.seat != banker_seat and cur.seat != seat
	var trick_points := 0
	for p in plays:
		for c in p.cards:
			trick_points += c.points()
	var last_seat := plays.size() >= 3
	var s_class: int = lead.suit

	# 提前下分：当前庄家领先、且未现身牌中仍存在能压过其当前牌的
	# 同型牌（队友手里可能还握着）→ 把分牌垫进这轮；确定压不住（如双大王已现身、
	# 庄家出小王）→ 保留分牌。判定见 _unseen_can_beat。
	# 主牌对子/拖拉机轮收口：之后的队友只能用更高的完整主牌对压，未见更高对子
	# 几乎从不凑成队友手里的对子（实测可压率不足 1%）——pair_feed_gate 默认不喂分；
	# 证据口径（1）仅当之后的队友未被判无主牌对（_later_mate_may_hold_trump_pair）才喂
	var teammate_may_beat: bool = i_am_defender and cur.seat == banker_seat and plays.size() <= 2 \
		and _unseen_can_beat(winner_combo, history, plays, hand, trump)
	if teammate_may_beat and pair_feed_gate > 0 and s_class == TrumpInfo.CLASS_TRUMP \
			and lead.type != Combo.Type.SINGLE:
		teammate_may_beat = pair_feed_gate == 1 \
			and _later_mate_may_hold_trump_pair(history, plays, trump, trump_void, seat, banker_seat)

	# 胜局已定的尽量下分（用户需求「队友明显强于庄家时尽量下分」）：
	# ① 队友当前领先，庄家已出手（剩余出手者全是队友）或已无法压过队友的牌
	# ② 庄家当前领先的主牌单牌轮，之后的队友必持压制牌（数牌定位）——两种情形
	# 都按「本轮分归闲家」处理，跟牌不再出最小牌力而是出分最多的选项
	var banker_played := false
	for p in plays:
		if p.seat == banker_seat:
			banker_played = true
			break
	var mate_sure_win: bool = winner_is_teammate and feed_mate_win_on and (banker_played \
		or _banker_cannot_beat(winner_combo, history, plays, hand, trump, trump_void, banker_seat))
	var mate_certain: bool = mate_certain_feed_on and i_am_defender and cur.seat == banker_seat \
		and s_class == TrumpInfo.CLASS_TRUMP and lead.type == Combo.Type.SINGLE \
		and _mate_beat_certain(beat_power, history, plays, hand, trump, seat, trump_void,
			banker_seat, banker_cards)

	# 1) 有同牌型 → 必须跟：队友赢轮且庄家尚未出手、副牌轮握门内绝对顶张（A/2）
	#   → 直接压上（否认庄家同点复本，见 _teammate_cover_option）；
	#   其余队友领先出最小（不拆台）；压不住时跟牌优先无分（不在庄家赢轮白送分）
	if FollowRule.has_type(hand, s_class, lead.type, trump):
		var options := list_type_options(hand, s_class, lead.type, trump)
		options.sort_custom(_option_power_asc)
		if winner_is_teammate:
			if mate_sure_win:
				return _pick_feed_follow(options)  # 胜局已定：分最多的跟牌喂进队友赢轮
			if cover_ace_on and not banker_played and s_class != TrumpInfo.CLASS_TRUMP:
				var cover := _teammate_cover_option(options, beat_power)
				if not cover.is_empty():
					return cover.cards
			return options[0].cards
		var winning: Array = []
		for opt in options:
			if opt.power > beat_power:
				winning.append(opt)
		if winning.is_empty():
			if mate_certain:
				return _pick_feed_follow(options)  # 之后的队友必压：下最多的分
			# 压不住且队友也难压：必输轮按最小代价跟牌（无分小牌先出、王压轴，
			# 见 _pick_lost_follow）——不在庄家赢轮白送分
			if not teammate_may_beat:
				return _pick_lost_follow(options, lost_keep_joker_on)
			return options[0].cards
		# 能压过当前牌：闲家压庄家后必胜（队友不压己方胜牌、庄家已出手）→
		# 含分选项骑分（5/10/K 随稳赢轮落袋，见 _pick_winning_grab）；
		# 庄家压闲家后仍可能被后位闲家反压（骑分 = 送分）→ 保持最小牌力。
		# 分够大（≥10）稳收、收官位全信息、对子/拖拉机轮与庄家本家 → 直接抢下；
		# 单牌轮前置位估「之后队友可压概率」（_mate_beat_prob）——够高则让牌
		# 出同型小牌省赢张（分牌优先喂进队友赢轮）
		var grab: Dictionary = _pick_winning_grab(winning) if i_am_defender else winning[0]
		if mate_certain:
			# 之后的队友必压：喂分不少于骑分则让牌（赢张留手，分随队友赢轮落袋），
			# 否则骑分抢下——两种着法本轮都归闲家，只比桌面下分多少
			var non_winning: Array = []
			for opt in options:
				if opt.power <= beat_power:
					non_winning.append(opt)
			if not non_winning.is_empty():
				var feed_cards := _pick_feed_follow(non_winning)
				if _cards_points(feed_cards) >= _cards_points(grab.cards):
					return feed_cards
			return grab.cards
		if not i_am_defender or trick_points >= 10 or last_seat \
				or lead.type != Combo.Type.SINGLE:
			return grab.cards
		# 让牌阈值分档：持副牌对子（先手领对价值）> 喂分（分可能被庄家收走）
		# > 纯让位（无分可喂，最坏只丢先手——低门槛多省赢张）。主牌单牌轮的喂分档
		# 下调到 yield_p_trump：前置位有对才抢权，否则垫分让后面先大拿牌权——
		# 庄家上家接手领出对庄家威胁最大（用户口径）；末家全信息与桌面 ≥10 分照旧直接抢
		var yield_p_here: float
		var feed_p: float = yield_p_trump if s_class == TrumpInfo.CLASS_TRUMP else yield_p
		if _holds_side_pair(hand, trump):
			yield_p_here = pair_keep_p
		else:
			yield_p_here = yield_p_junk
			for opt in options:
				if opt.power > beat_power:
					break
				var feedable := false
				for c in opt.cards:
					if c.points() > 0:
						feedable = true
						break
				if feedable:
					yield_p_here = feed_p
					break
		if follow_yield_on and _mate_beat_prob(beat_power, s_class, history, plays,
				hand, trump, trump_void, banker_seat, banker_cards) >= yield_p_here:
			return _pick_yield_follow(options, beat_power)
		return grab.cards

	# 2) 有该类牌但不成型 → 打尽（含优先对子），必输本轮
	var class_cards := FollowRule.filter_class(hand, s_class, trump)
	if not class_cards.is_empty():
		return build_exhaust_play(class_cards, hand, lead.cards.size(), s_class, trump)

	# 3) 无该类牌：杀（可选，桌面有分或值得时才动用）或垫
	var kills := list_type_options(hand, TrumpInfo.CLASS_TRUMP, lead.type, trump)
	if not kills.is_empty() and not winner_is_teammate:
		kills.sort_custom(_option_power_asc)
		var may_kill := trick_points >= 10 or last_seat
		if may_kill and i_am_defender and last_seat and trick_points < 5 \
				and not (kill_pair_lead_on and _holds_side_pair(hand, trump)):
			may_kill = false  # 闲家收官零分不空耗主牌（持副对例外：杀主夺先手下轮领对）
		if may_kill:
			for opt in kills:
				if opt.power > beat_power:
					return opt.cards
	var feed: bool = (winner_is_teammate and i_am_defender) or teammate_may_beat or mate_certain
	var mate_void := false
	for s in 4:
		if s != seat and s != banker_seat and trump_void[s]:
			mate_void = true
	return build_discard(hand, trump, lead.cards.size(), feed,
		_guard_avoid_suits(history, trump, seat, banker_seat, banker_cards),
		_defender_focus_suit(history, trump, seat, banker_seat, hand), mate_void,
		i_am_defender, _banker_void_suits(history, trump, banker_seat),
		all_defenders_void, protect)


## 上帝视角保护键（台架专用 oracle_banker_hand 非空时生效）：手里能压过庄家现存副牌的牌
static func _oracle_protect(hand: Array, trump: TrumpInfo) -> Dictionary:
	var out := {}
	if oracle_banker_hand.is_empty():
		return out
	for c in hand:
		if trump.is_trump(c):
			continue
		for d in oracle_banker_hand:
			if not trump.is_trump(d) and trump.effective_suit(d) == trump.effective_suit(c) \
					and trump.card_power(d) < trump.card_power(c):
				out[c.key()] = true
				break
	return out


## 残局留牌保护键（闲家垫牌排序用，喂分口径不生效，门禁 keep_all_void_only）：全员
## 无主后庄家甩主扫荡，闲家每轮被迫垫牌、喂出的每一分都是纯损失；庄家主牌打光后把
## 剩余副牌由大到小依次领出，闲家捉牌靠的是「比庄家剩余副牌大的同花牌」。留到最后的
## 应是能捉牌的牌（残局台架配对结论，见 [决1]）：
## - 工具牌（tool_protect_on）：庄家出过的花色（_banker_held_suits：跟过/领过且未缺门）
##   大牌多已现身、余牌偏低，本家在这几门里能压过至少一张未见同花牌（_capture_pool > 0）
##   的无分牌就是工具牌，哪怕只是 J/Q——按门顶分级会把它们当弱门先清掉
## - 10/K（point_keep_on）：庄家未缺门的花色里压得住未见牌的 10/K 同样压到最后——它们
##   捉牌时连本带分落袋，喂出去则是白送 10 分；须与工具牌一起后置（只留 K 则 10 先喂、
##   只留 10 则 K 先喂，残局台架均无增益），组内次序沿用后续键（无分工具牌 → 10 → K）
## 庄家已缺门的花色无可捉（归死门先垫）；庄家已无副牌时不保护：其余闲家全部公示无主的
## 前提下 庄家副牌数 = 剩牌 −（未见主牌 − 本家主牌）。门禁取全员无主：残局台架不设门禁
## 无差异、整局台架 +0.0095±0.0043 可忽略，取行为变化范围小的口径。
static func _keep_protect(hand: Array, history: Array, plays: Array, trump: TrumpInfo,
		seat: int, trump_void: Array, banker_seat: int, banker_cards: int) -> Dictionary:
	var out := {}
	if banker_cards >= 0 and trump_void.size() == 4:
		var others_void := true
		for s in 4:
			if s != banker_seat and s != seat and not trump_void[s]:
				others_void = false
				break
		if others_void:
			var seen := _seen_keys(history, plays, hand)
			var unseen_trumps := 0
			var my_trumps := 0
			for c in Card.full_deck():
				if not seen.has(c.key()) and trump.is_trump(c):
					unseen_trumps += 1
			for c in hand:
				if trump.is_trump(c):
					my_trumps += 1
			if banker_cards - (unseen_trumps - my_trumps) <= 0:
				return out  # 庄家已无副牌：无可捉、不保护
	var dead := _banker_void_suits(history, trump, banker_seat)
	var held := _banker_held_suits(history, trump, banker_seat, _infer_suit_voids(history, trump))
	var pools := _capture_pool(hand, history, plays, trump)
	for c in hand:
		if trump.is_trump(c):
			continue
		var s: int = trump.effective_suit(c)
		if dead.has(s) or int(pools.get(c.key(), 0)) == 0:
			continue
		if tool_protect_on and c.points() == 0 and held.has(s):
			out[c.key()] = true
		elif point_keep_on and (c.rank == Card.RANK_K or c.rank == Card.RANK_10):
			out[c.key()] = true
	return out


## 未现身牌中是否仍存在能压过 beat_combo 的同型牌（下分前置条件）。
## 未见 = 全副牌 − 历史已出 − 本轮已出 − 我的手牌（底牌不可知，按仍可能在队友手中计）。
## 单张：同类更高单牌；对子：同身份两张未见且更高；拖拉机：相邻两对未见且更高；
## 副牌轮另计主牌杀（未现身主牌同型即可压过一切副牌）。
## 全部不存在（如双大王已现身、庄家出小王）→ 无人再能压过 → 不应下分。
static func _unseen_can_beat(beat_combo: Combo, history: Array, current_plays: Array,
		my_hand: Array, trump: TrumpInfo) -> bool:
	var seen := {}
	for th in history:
		for p in th.plays:
			for c in p.cards:
				seen[c.key()] = true
	for p in current_plays:
		for c in p.cards:
			seen[c.key()] = true
	for c in my_hand:
		seen[c.key()] = true
	var unseen: Array = []
	for c in Card.full_deck():
		if not seen.has(c.key()):
			unseen.append(c)
	var s_class: int = beat_combo.suit
	match beat_combo.type:
		Combo.Type.SINGLE:
			var ref_power: int = trump.card_power(beat_combo.cards[0])
			for c in FollowRule.filter_class(unseen, s_class, trump):
				if trump.card_power(c) > ref_power:
					return true
			if s_class != TrumpInfo.CLASS_TRUMP \
					and not FollowRule.filter_class(unseen, TrumpInfo.CLASS_TRUMP, trump).is_empty():
				return true  # 未现身主牌单张即可杀副牌
			return false
		Combo.Type.PAIR:
			var ref_power: int = trump.card_power(beat_combo.cards[0])
			for pair in FollowRule.list_pairs(unseen, s_class, trump):
				if trump.card_power(pair[0]) > ref_power:
					return true
			if s_class != TrumpInfo.CLASS_TRUMP \
					and not FollowRule.list_pairs(unseen, TrumpInfo.CLASS_TRUMP, trump).is_empty():
				return true  # 未现身主牌对即可杀副牌对子
			return false
		Combo.Type.TRACTOR:
			var ref_power: int = Combo.power(beat_combo, trump)
			for t in FollowRule.list_tractors(unseen, s_class, trump):
				if Combo.power(Combo.detect(t, trump), trump) > ref_power:
					return true
			if s_class != TrumpInfo.CLASS_TRUMP \
					and not FollowRule.list_tractors(unseen, TrumpInfo.CLASS_TRUMP, trump).is_empty():
				return true  # 未现身主牌拖拉机即可杀副牌拖拉机
			return false
	return false


## 已现身牌键集合（历史轮次 + 本轮 + 我的手牌）
static func _seen_keys(history: Array, current_plays: Array, my_hand: Array) -> Dictionary:
	var seen := {}
	for th in history:
		for p in th.plays:
			for c in p.cards:
				seen[c.key()] = true
	for p in current_plays:
		for c in p.cards:
			seen[c.key()] = true
	for c in my_hand:
		seen[c.key()] = true
	return seen


## 主牌对子/拖拉机轮（庄家当前领先）之后是否还有队友可能握有主牌对：之后的队友
## 公示无主（7.3）即无；曾在主牌对/拖轮里出了主牌却不构成对子者亦无——有主牌
## 同型必须跟（规则 7.2），出散主即证明当轮已无主牌对，手牌只减不增故此后恒无。
## 未被判无的队友（此前亮过主牌对）仍计入。plays[0] 为庄家领出。
static func _later_mate_may_hold_trump_pair(history: Array, plays: Array, trump: TrumpInfo,
		trump_void: Array, seat: int, banker_seat: int) -> bool:
	var candidates := {}
	for pos in range(plays.size() + 1, 4):
		var t: int = (plays[0].seat + pos) % 4
		if t != banker_seat and t != seat and not (trump_void.size() == 4 and trump_void[t]):
			candidates[t] = true
	for th in history:
		var hp: Array = th.plays
		if hp.is_empty():
			continue
		var lead := Combo.detect(hp[0].cards, trump)
		if lead == null or lead.suit != TrumpInfo.CLASS_TRUMP or lead.type == Combo.Type.SINGLE:
			continue
		for p in hp:
			if not candidates.has(p.seat):
				continue
			var trumps := 0
			for c in p.cards:
				if trump.is_trump(c):
					trumps += 1
			if trumps > 0 and FollowRule.list_pairs(p.cards, TrumpInfo.CLASS_TRUMP, trump).is_empty():
				candidates.erase(p.seat)
	return not candidates.is_empty()


## 牌的总分值
static func _cards_points(cards: Array) -> int:
	var pts := 0
	for c in cards:
		pts += c.points()
	return pts


## 捕获池：手牌每张副牌能压过的未见同花牌张数（未见 = 全副 − 历史 − 本轮 − 本手牌，
## 含队友手牌与底牌——庄家副牌是捕获对象，这里只是「可能被压的牌」的上界口径）。
## 返回 { 牌键: 张数 }，残局留牌保护判定用（_keep_protect）。
static func _capture_pool(hand: Array, history: Array, current_plays: Array,
		trump: TrumpInfo) -> Dictionary:
	var seen := _seen_keys(history, current_plays, hand)
	var unseen_lower_total := {}   # suit → 未见牌牌力列表
	for c in Card.full_deck():
		if seen.has(c.key()):
			continue
		var s: int = trump.effective_suit(c)
		if s == TrumpInfo.CLASS_TRUMP:
			continue
		if not unseen_lower_total.has(s):
			unseen_lower_total[s] = []
		unseen_lower_total[s].append(trump.card_power(c))
	var pools := {}
	for c in hand:
		if trump.is_trump(c):
			continue
		var n := 0
		var s: int = trump.effective_suit(c)
		for p in unseen_lower_total.get(s, []):
			if p < trump.card_power(c):
				n += 1
		pools[c.key()] = n
	return pools


## 已知落在闲家手中（本家或队友）的未见常主，返回键集合：未见牌只分布在其余三家
## 手里与底牌，常主不扣底（8.2 策略注记：扣底走副牌分牌与弱牌）→ 只须排除
## 「庄家余牌」这一处。排除依据（历史轮次 + 本轮领出）：
## - 庄家已公示无主（7.3）：庄家余牌无主牌类，全部未见常主都在闲家手中
## - 庄家曾单张领出常主 X：持对会领对子而不拆单张，另一张同点复本不在庄家余牌
## - infer_single_lead_on（庄家领出口径推断）：庄家单张领出过非王主牌 → 王不在庄家余牌
##   （弱主逼主的前提是无王；最强组合领出时单张是手中最大牌）；单张领出过王 → 比它
##   大的王不在庄家余牌（最强组合领出口径，领出王即手中最大牌——小王单张领出时
##   大王必不在庄家余牌，反之不成立）
static func _known_defender_trumps(history: Array, current_plays: Array, banker_seat: int,
		trump: TrumpInfo, trump_void: Array) -> Dictionary:
	var banker_void: bool = trump_void.size() == 4 and trump_void[banker_seat]
	var led_single := {}   # 庄家单张领出的牌键
	var led_non_joker_trump := false
	var led_joker_power := -1
	var all_tricks: Array = history.duplicate()
	if not current_plays.is_empty():
		all_tricks.append({plays = current_plays})
	for th in all_tricks:
		var kind: int = _note_single_lead(th.plays, banker_seat, trump, led_single)
		if kind == 1:
			led_non_joker_trump = true
		elif kind == 2:
			led_joker_power = maxi(led_joker_power, trump.card_power(th.plays[0].cards[0]))
	var known := {}
	for c in Card.full_deck():
		if not trump.is_permanent_trump(c):
			continue
		if banker_void:
			known[c.key()] = true
			continue
		if led_single.has(Card.new(c.suit, c.rank, 1 - c.copy).key()):
			known[c.key()] = true  # 同点复本被庄家单张领出 → 本张不在庄家余牌
		elif infer_single_lead_on and c.is_joker() and (led_non_joker_trump \
				or (led_joker_power >= 0 and trump.card_power(c) > led_joker_power)):
			known[c.key()] = true
	return known


## 记录 banker_seat 单张领出的牌键到 led_single；返回该领出的类别：
## 0 非庄家单张领出 / 1 非王主牌 / 2 王
static func _note_single_lead(plays: Array, banker_seat: int, trump: TrumpInfo,
		led_single: Dictionary) -> int:
	if plays.is_empty() or plays[0].seat != banker_seat or plays[0].cards.size() != 1:
		return 0
	var c: Card = plays[0].cards[0]
	led_single[c.key()] = true
	if not trump.is_trump(c):
		return 0
	return 2 if c.is_joker() else 1


## 之后的队友是否必持能压过庄家当前牌的常主（主牌单牌轮的数牌定位）：
## 能压过的未见常主只可能分布在 之后的队友 / 已出手的前置队友 / 庄家余牌 三处
## （常主不入底）；已知在闲家手中的（_known_defender_trumps）不占庄家余牌名额，
## 前置队友公示无主则不可能持有、否则按其持牌量计名额——压制牌总数超过
## 「前置队友 + 庄家余牌」的名额上限时，之后的队友必有持有。只算常主（底牌不可知，
## 副牌与主花色普通牌无法排除在底），故仅主牌轮可下确定性结论；出牌决策零随机。
static func _mate_beat_certain(beat_power: int, history: Array, plays: Array, my_hand: Array,
		trump: TrumpInfo, seat: int, trump_void: Array, banker_seat: int, banker_cards: int) -> bool:
	var lead_seat: int = plays[0].seat
	var mates_after := 0
	var before_cap := 0
	for pos in range(1, plays.size()):
		var t: int = (lead_seat + pos) % 4
		if t == banker_seat or t == seat:
			continue
		if not (trump_void.size() == 4 and trump_void[t]):
			before_cap += my_hand.size() - 1
	for pos in range(plays.size() + 1, 4):
		var t: int = (lead_seat + pos) % 4
		if t != banker_seat:
			mates_after += 1
	if mates_after == 0:
		return false
	var seen := _seen_keys(history, plays, my_hand)
	var known := _known_defender_trumps(history, plays, banker_seat, trump, trump_void)
	var total := 0
	var banker_cap := 0
	for c in Card.full_deck():
		if seen.has(c.key()) or not trump.is_permanent_trump(c) \
				or trump.card_power(c) <= beat_power:
			continue
		total += 1
		if not known.has(c.key()):
			banker_cap += 1
	var banker_hand := banker_cards
	if banker_hand < 0:
		banker_hand = my_hand.size() - 1  # 庄家本轮已出手（当前领先者）
	return total > mini(banker_cap, banker_hand) + before_cap


## 庄家是否已无法压过当前赢牌（队友领先、庄家尚未出手时的胜局判定）：
## ① 未见牌中已无同型能压过（队友手里的也算，保守口径）；
## ② 庄家公示无主（7.3）且领出为主牌轮、或庄家已被历史推断缺领出花色 → 跟压与杀都不行；
## ③ 主牌单牌轮：未见的更高牌全部已知在闲家手中（_known_defender_trumps）
static func _banker_cannot_beat(winner_combo: Combo, history: Array, plays: Array,
		my_hand: Array, trump: TrumpInfo, trump_void: Array, banker_seat: int) -> bool:
	if not _unseen_can_beat(winner_combo, history, plays, my_hand, trump):
		return true
	if trump_void.size() == 4 and trump_void[banker_seat]:
		# 庄家无主不能杀；主牌轮无主不能跟；副牌轮缺门不能跟，门内顶张 A/AA 也无人能压
		# （副牌无 2——2 皆常主，A 即门内顶张，同点后出不压前出）
		if winner_combo.suit == TrumpInfo.CLASS_TRUMP:
			return true
		var voids := _infer_suit_voids(history, trump)
		if voids.has(banker_seat) and voids[banker_seat].has(winner_combo.suit):
			return true
		if winner_combo.cards[0].rank >= Card.RANK_A:
			return true
	if winner_combo.suit == TrumpInfo.CLASS_TRUMP and winner_combo.type == Combo.Type.SINGLE:
		var seen := _seen_keys(history, plays, my_hand)
		var known := _known_defender_trumps(history, plays, banker_seat, trump, trump_void)
		var ref_power: int = trump.card_power(winner_combo.cards[0])
		for c in Card.full_deck():
			if seen.has(c.key()) or trump.card_power(c) <= ref_power:
				continue
			if not trump.is_permanent_trump(c) or not known.has(c.key()):
				return false
		return true
	return false


## 从历史推断各座位缺失的副花色：某副花色 S 领出的轮次里，
## 该座位未打出任何 S 牌（无论垫牌还是杀主）→ 其已无 S。返回 { seat: { suit: true } }
static func _infer_suit_voids(history: Array, trump: TrumpInfo) -> Dictionary:
	var voids := {}
	for th in history:
		var plays: Array = th.plays
		if plays.is_empty():
			continue
		var lead := Combo.detect(plays[0].cards, trump)
		if lead == null or lead.suit == TrumpInfo.CLASS_TRUMP:
			continue
		var s: int = lead.suit
		for p in plays:
			var has_s := false
			for c in p.cards:
				if trump.effective_suit(c) == s:
					has_s = true
					break
			if not has_s:
				if not voids.has(p.seat):
					voids[p.seat] = {}
				voids[p.seat][s] = true
	return voids


## 领出策略（角色化：甩牌与破坏副牌增补）：
## - 庄家：⓪三家均已公示无主 → 7.3 甩主牌（每次最多 DUMP_CAP 张，逼三家各垫 n 张压缩闲家牌力）
##   ①握顶张（大王对/四王）先出最高常主对勾引（藏强牌诱闲家下分/耗牌）——
##     只出数牌确认闲家无人能压的（未现身牌里无更高对子），不赌
##   ②弱主（无王 ≤5 张）且有副对 → 先出最小主牌单张逼闲家放主
##   ③逼空（≥2 闲家公示无主）→ 出最大副牌组合闯
##   ④开局（手牌 ≥12）有 Q 以上副对 → 提前闯（防主牌不够大时被单张拆散）
##   ⑤默认：最强完整组合（拖 > 对 > 单）
## - 闲家：不主动领主牌对/拖（除非无副牌、庄家已公示无主）；副牌组合优先
##   队友已缺失的花色（可放心喂分），避开庄家已缺失的花色（防小杀），
##   并加成「庄家还持有」的花色（持续磨其副牌）；无组合时单张试探破坏庄家副牌：
##   确定庄家剩某副花色 → 领该门最大牌（带分即出分试探）；不确定 → 领 A/Q 级大牌
static func _choose_lead(hand: Array, trump: TrumpInfo, seat: int, banker_seat: int,
		history: Array = [], trump_void: Array = [false, false, false, false]) -> Array:
	var trump_pairs := FollowRule.list_pairs(hand, TrumpInfo.CLASS_TRUMP, trump)
	var trump_tractors := FollowRule.list_tractors(hand, TrumpInfo.CLASS_TRUMP, trump)
	var side_combos: Array = []  # [{ cards, power, suit }]（副牌对子与拖拉机）
	var has_side := false
	var trump_count := 0
	var has_joker := false
	for c in hand:
		if trump.is_trump(c):
			trump_count += 1
			if c.is_joker():
				has_joker = true
		else:
			has_side = true
	for suit_class in Card.NORMAL_SUITS:
		for pair in FollowRule.list_pairs(hand, suit_class, trump):
			side_combos.append({cards = pair, power = trump.card_power(pair[0]), suit = suit_class})
		for t in FollowRule.list_tractors(hand, suit_class, trump):
			side_combos.append({cards = t, power = Combo.power(Combo.detect(t, trump), trump), suit = suit_class})

	# 主牌组合里的顶张标记：大王对 / 四王
	var holds_joker_pair := false
	for pair in trump_pairs:
		if pair[0].is_joker() and pair[0].rank == Card.RANK_BIG_JOKER:
			holds_joker_pair = true
	for t in trump_tractors:
		var jokers := 0
		for c in t:
			if c.is_joker():
				jokers += 1
		if jokers == 4:
			holds_joker_pair = true

	# ================= 庄家 =================
	if seat == banker_seat:
		var defenders_void := 0
		for d in 4:
			if d != banker_seat and trump_void.size() == 4 and trump_void[d]:
				defenders_void += 1
		var permanent_pairs: Array = []
		for pair in trump_pairs:
			if not pair[0].is_joker() and trump.is_permanent_trump(pair[0]):
				permanent_pairs.append(pair)
		# ⓪ 7.3 甩牌：三家均已公示无主 → 甩主牌。
		# 甩 n 张逼三家各垫 n 张（一轮挤压 3n 张），闲家手里的分牌会被强制垫出而作废；
		# 闲家皆无主后我方余下的副牌组合本就稳赢，无须再留主配合。
		# 每次最多甩 DUMP_CAP 张（用户定夺：一次太多看不清）；主牌更多时下一轮继续甩。
		if defenders_void >= 3 and trump_count >= 2:
			var dump: Array = []
			for c in hand:
				if trump.is_trump(c):
					dump.append(c)
			return dump.slice(0, DUMP_CAP)
		# ① 藏强勾引：握顶张且另有常主对 → 先出最高常主对（顶张留到后手收割）。
		# 只出数牌确认 100% 最大的：未现身牌（全副 − 已出 − 本手牌）里没有能压过它的
		# 对子——闲家按「未现身的更高对子可能在队友手里」垫分，实则全在本家手中；
		# 更高的对子仍可能凑在闲家手里时不赌，照常走后续领出口径（通常即领顶张）
		if holds_joker_pair and not permanent_pairs.is_empty():
			permanent_pairs.sort_custom(_pair_power_desc(trump))
			if not safe_bait_on or not _unseen_can_beat(
					Combo.detect(permanent_pairs[0], trump), history, [], hand, trump):
				return permanent_pairs[0]
		# ② 弱主逼主：先出最小主牌单张，逼闲家放主消耗
		if trump_count >= 1 and trump_count <= 5 and not has_joker \
				and not side_combos.is_empty() and defenders_void < 2:
			var lowest: Card = null
			for c in hand:
				if trump.is_trump(c) and (lowest == null or trump.card_power(c) < trump.card_power(lowest)):
					lowest = c
			return [lowest]
		# ③ 逼空闯副：闲家主牌已耗干 → 最大副牌组合冲分
		if defenders_void >= 2 and not side_combos.is_empty():
			side_combos.sort_custom(_combo_power_desc)
			return side_combos[0].cards
		# ④ 早局闯中坚副对：趁主牌控制力尚在提前兑现，防被单张拆散
		if hand.size() >= 12 and not side_combos.is_empty():
			var big_side: Dictionary = side_combos[0]
			for sc in side_combos:
				if sc.power > big_side.power:
					big_side = sc
			if big_side.power >= Card.RANK_Q:
				return big_side.cards
		# ⑤ 默认：最强完整组合
		return _best_combo(hand, trump, trump_pairs, trump_tractors, side_combos)

	# ================= 闲家 =================
	var banker_void: bool = trump_void.size() == 4 and trump_void[banker_seat]
	if banker_void:
		# 庄家已公示无主：主牌组合必赢，优先领主牌对（单张威胁已失）
		var best_trump := _best_combo(hand, trump, trump_pairs, trump_tractors, [])
		if best_trump.size() == 2 and not trump_pairs.is_empty():
			return best_trump
		if not trump_tractors.is_empty():
			return best_trump
	# 副牌组合评分：队友缺失花色加成（可放心喂分），庄家缺失花色减分（防小杀），
	# 庄家还持有的花色加成（持续消耗其副牌，直到底牌被磨干）
	if not side_combos.is_empty():
		var voids := _infer_suit_voids(history, trump)
		var banker_held: Dictionary = _banker_held_suits(history, trump, banker_seat, voids)
		var best_side: Dictionary = side_combos[0]
		var best_score := -1.0
		for sc in side_combos:
			var score: float = float(sc.power)
			for mate in 4:
				if mate == seat or mate == banker_seat:
					continue
				if voids.has(mate) and voids[mate].has(sc.suit):
					score += 300.0
			if voids.has(banker_seat) and voids[banker_seat].has(sc.suit):
				score -= 200.0
			if banker_held.has(sc.suit):
				score += 150.0
			if score > best_score:
				best_score = score
				best_side = sc
		return best_side.cards
	# 无副牌组合 → 单张试探破坏庄家副牌：
	#   确定庄家剩某副花色 → 领该花色最大牌（带分即为出分试探，逼庄家杀分或持续跟牌减薄）
	#   不确定庄家剩什么 → 领 A/Q 级大牌试探（庄家跟牌减薄，或被迫杀主消耗）
	var probe_voids := _infer_suit_voids(history, trump)
	var probe := _banker_probe_card(hand, trump, banker_seat,
		_banker_held_suits(history, trump, banker_seat, probe_voids), probe_voids)
	if not probe.is_empty():
		return probe
	if not has_side and (not trump_pairs.is_empty() or not trump_tractors.is_empty()):
		# 无副牌可打：领主牌组合（例外许可）
		return _best_combo(hand, trump, trump_pairs, trump_tractors, [])
	return _best_combo(hand, trump, trump_pairs, trump_tractors, [])


## 从历史收集「庄家持有过」的副花色（跟/领/打尽过该花色即算持有证据）；
## 已被推断缺门的排除。返回 { suit: true }
static func _banker_held_suits(history: Array, trump: TrumpInfo, banker_seat: int,
		voids: Dictionary) -> Dictionary:
	var held := {}
	for th in history:
		var plays: Array = th.plays
		if plays.is_empty():
			continue
		var lead := Combo.detect(plays[0].cards, trump)
		if lead == null or lead.suit == TrumpInfo.CLASS_TRUMP:
			continue
		var s: int = lead.suit
		for p in plays:
			if p.seat != banker_seat:
				continue
			for c in p.cards:
				if trump.effective_suit(c) == s:
					held[s] = true
	if voids.has(banker_seat):
		for s in voids[banker_seat]:
			held.erase(s)
	return held


## 单张试探领出（破坏庄家副牌）：返回试探牌或空数组
static func _banker_probe_card(hand: Array, trump: TrumpInfo, banker_seat: int,
		banker_held: Dictionary, voids: Dictionary) -> Array:
	var best_by_suit := {}  # suit -> Card（我方该副花色最大牌）
	for c in hand:
		var s := trump.effective_suit(c)
		if s == TrumpInfo.CLASS_TRUMP:
			continue
		if not best_by_suit.has(s) or trump.card_power(c) > trump.card_power(best_by_suit[s]):
			best_by_suit[s] = c
	if best_by_suit.is_empty():
		return []
	# 确定庄家还剩的花色：挑我方顶牌最强的一门（顶牌带分即为出分试探）
	var probe: Card = null
	for s in banker_held:
		if voids.has(banker_seat) and voids[banker_seat].has(s):
			continue  # 已被推断缺门 → 不再试探该门
		var c: Card = best_by_suit.get(s)
		if c == null:
			continue
		if probe == null or trump.card_power(c) > trump.card_power(probe):
			probe = c
	if probe != null:
		return [probe]
	# 不确定庄家剩什么：领 A/Q 级大牌试探
	var top: Card = null
	for s in best_by_suit:
		var c: Card = best_by_suit[s]
		if top == null or trump.card_power(c) > trump.card_power(top):
			top = c
	if top != null and top.rank >= Card.RANK_Q:
		return [top]
	return []


## 最强完整组合（拖拉机 > 对子 > 单张；原始贪心口径）
static func _best_combo(hand: Array, trump: TrumpInfo, trump_pairs: Array, trump_tractors: Array,
		side_combos: Array) -> Array:
	var best: Array = []
	var best_score := -1
	for c in hand:
		var s := trump.card_power(c)
		if s > best_score:
			best_score = s
			best = [c]
	for pair in trump_pairs:
		var s2 := trump.card_power(pair[0]) + 1000
		if s2 > best_score:
			best_score = s2
			best = pair
	for t in trump_tractors:
		var s3 := Combo.power(Combo.detect(t, trump), trump) + 100000
		if s3 > best_score:
			best_score = s3
			best = t
	for sc in side_combos:
		var s4: int = sc.power + 1000
		if s4 > best_score:
			best_score = s4
			best = sc.cards
	return best


static func _pair_power_desc(trump: TrumpInfo) -> Callable:
	return func(a: Array, b: Array) -> bool:
		return trump.card_power(a[0]) > trump.card_power(b[0])


static func _combo_power_desc(a, b) -> bool:
	return a.power > b.power


## ============================= 出牌构造件（策略内部使用） =============================

## 列出指定类中某牌型的全部选择：[{ cards: Array[Card], power: int }]
static func list_type_options(cards: Array, suit_class: int, type: int, trump: TrumpInfo) -> Array:
	var options: Array = []
	match type:
		Combo.Type.SINGLE:
			for c in FollowRule.filter_class(cards, suit_class, trump):
				options.append({cards = [c], power = trump.card_power(c)})
		Combo.Type.PAIR:
			for pair in FollowRule.list_pairs(cards, suit_class, trump):
				options.append({cards = pair, power = trump.card_power(pair[0])})
		Combo.Type.TRACTOR:
			for t in FollowRule.list_tractors(cards, suit_class, trump):
				options.append({cards = t, power = Combo.power(Combo.detect(t, trump), trump)})
	return options


## 队友赢轮的顶张压制（副牌轮）：同型跟牌选项里能严格压过当前牌、且含门内绝对
## 顶张 A 的最小选项（副牌无 2——所有 2 皆常主归主牌类，3.2/3.3）——同点数后出
## 不压前出，先出 A 即否认庄家手里的另一复本，庄家要夺轮只能动主牌杀（耗其主控）。
## K 级不算（会再被庄家 A 压），压不过当前牌（如队友已领同点 A）也不压（白扔）。
## options 须已按牌力升序；按牌面 rank 判顶（拖拉机 power 是另一量纲，不可与
## RANK_A 直接比）。无候选返回空字典。
static func _teammate_cover_option(options: Array, beat_power: int) -> Dictionary:
	for opt in options:
		if opt.power <= beat_power:
			continue
		for c in opt.cards:
			if c.rank >= Card.RANK_A:
				return opt
	return {}


## 必胜抢下的选牌：本轮我压过庄家后队友不会再压己方胜牌、庄家已出手 → 胜负已定，
## 优先含分牌的牌力最小选项（5/10/K 天然排在 J/Q/A 之下）让分随稳赢轮落袋，
## 无分选项退最小牌力。winning 须已按牌力升序。
static func _pick_winning_grab(winning: Array) -> Dictionary:
	if point_ride_on:
		for opt in winning:
			for c in opt.cards:
				if c.points() > 0:
					return opt
	return winning[0]


## 前置让牌的选牌：出同型压不过的小牌——分牌优先喂分（分随队友赢轮落袋，
## 点数小者先垫：留 K/10 作后续赢张），无分垫最小（纯让位，不喂白分）。
## options 须已按牌力升序；beat_power 为庄家当前牌力。
static func _pick_yield_follow(options: Array, beat_power: int) -> Array:
	for opt in options:
		if opt.power > beat_power:
			break
		for c in opt.cards:
			if c.points() > 0:
				return opt.cards
	for opt in options:
		if opt.power <= beat_power:
			return opt.cards
	return options[0].cards


## 必输轮跟牌的最小代价选牌（压不住、之后的队友也压不住），options 须已按牌力
## 升序：无分小牌先出、带分小牌次之；keep_joker 时王排到一切分牌之后——大小王是
## 绝对赢张（垫牌「王最末」同口径），宁可送 5/10/K 分也不陪王（庄家领大王、手里
## 只剩王加分牌时，王不是「无分小牌」）；关闭则王与其它无分牌同档先出。
static func _pick_lost_follow(options: Array, keep_joker: bool) -> Array:
	var best: Dictionary = options[0]
	for opt in options:
		if keep_joker and _has_joker(opt.cards):
			continue
		if _cards_points(opt.cards) == 0:
			return opt.cards
		if _has_joker(best.cards):
			best = opt  # 首个非王带分选项（牌力最低）
	return best.cards


static func _has_joker(cards: Array) -> bool:
	for c in cards:
		if c.is_joker():
			return true
	return false


## 胜局已定的跟牌选牌：分最多的选项（5/10/K 尽量随队友赢轮落袋），分同取牌力
## 最小者（同分留大牌）。options 须已按牌力升序（首个命中即最小牌力）。
static func _pick_feed_follow(options: Array) -> Array:
	var best: Dictionary = options[0]
	var best_pts := -1
	for opt in options:
		var pts: int = _cards_points(opt.cards)
		if pts > best_pts:
			best = opt
			best_pts = pts
	return best.cards


## 本家是否持有副牌对子（含领出花色内的对——跟单用一张，留一对下轮领）
static func _holds_side_pair(hand: Array, trump: TrumpInfo) -> bool:
	for s in Card.NORMAL_SUITS:
		if not FollowRule.list_pairs(hand, s, trump).is_empty():
			return true
	return false


## 之后队友仍能压过庄家当前牌的概率（0~1，单牌轮让牌前置条件，超几何近似）：
## 未见 = 全副牌 − 历史 − 本轮 − 我手牌（含底牌死牌）；压制牌 = 同类更高单牌
## ＋（领出为副牌时）未现身主牌杀。这些牌只有落进之后队友手里才有效：
## 庄家已出手（其手中压制牌本轮无用）、底牌死牌、公示无主的队友不能杀
## （主牌压制按可杀人数比例折减）、历史推断缺门的队友不能跟同型
## （同型压制按比例折减）。之后队友持牌量 ≈ 总其他玩家持牌 − 庄家剩牌，
## 按人数均摊（未知庄家剩牌按均值估）；抽样槽位 s 张里一张压制牌都没有的
## 概率 = Π (N−k−i)/(N−i)，P = 1 − 该积。出牌决策零随机，此估计同种子可复现。
static func _mate_beat_prob(ref_power: int, s_class: int, history: Array, current_plays: Array,
		my_hand: Array, trump: TrumpInfo, trump_void: Array, banker_seat: int,
		banker_cards: int) -> float:
	var seen := {}
	var played := 0
	for th in history:
		for p in th.plays:
			for c in p.cards:
				seen[c.key()] = true
				played += 1
	for p in current_plays:
		for c in p.cards:
			seen[c.key()] = true
			played += 1
	for c in my_hand:
		seen[c.key()] = true
	# 之后出手的队友座位（领出起顺时针轮转；庄家已出手不算）
	var lead_seat: int = current_plays[0].seat
	var mates_after: Array = []
	for pos in range(current_plays.size() + 1, 4):
		var t: int = (lead_seat + pos) % 4
		if t != banker_seat:
			mates_after.append(t)
	if mates_after.is_empty():
		return 0.0
	var m := mates_after.size()
	# 压制牌计数：同类更高单牌 + 未现身主牌（副牌轮任意主牌单张即可杀）
	var k_side := 0
	var k_trump := 0
	for c in Card.full_deck():
		if seen.has(c.key()):
			continue
		if trump.is_trump(c):
			if s_class != TrumpInfo.CLASS_TRUMP or trump.card_power(c) > ref_power:
				k_trump += 1
		elif trump.effective_suit(c) == s_class and trump.card_power(c) > ref_power:
			k_side += 1
	# 公示无主的队友不能杀主、缺门的队友不能跟同型：按可用人比例折减
	var voids := _infer_suit_voids(history, trump)
	var side_capable := 0
	var trump_capable := 0
	for t in mates_after:
		var v: Dictionary = voids.get(t, {})
		if not v.has(s_class):
			side_capable += 1
		if trump_void.size() == 4 and trump_void[t]:
			continue
		trump_capable += 1
	var k := 0
	if s_class == TrumpInfo.CLASS_TRUMP:
		k = int(k_trump * float(trump_capable) / m + 0.5)
	else:
		k = int(k_side * float(side_capable) / m + 0.5) \
				+ int(k_trump * float(trump_capable) / m + 0.5)
	if k <= 0:
		return 0.0
	# 抽样槽位：未见牌分布在之后队友 / 庄家剩牌 / 底牌之间（底牌 8 张死牌不进手）
	var unseen_total: int = 84 - played - my_hand.size()
	var others_total: int = unseen_total - 8
	var banker_est: int = banker_cards
	if banker_est < 0:
		banker_est = others_total / 3
	var mate_total: int = maxi(0, others_total - banker_est)
	var slots: int = int(round(float(mate_total) * m / 2.0))
	if slots <= 0:
		return 0.0
	var no_beat := 1.0
	for i in slots:
		var denom: int = unseen_total - i
		if denom <= 0:
			break
		no_beat *= float(maxi(0, unseen_total - k - i)) / denom
		if no_beat <= 0.0:
			break
	return 1.0 - no_beat


## 打尽出牌：类牌不足张数 → 全出 + 补最差牌；多于张数 → 强制对子优先 + 最小牌
## （对子池 = 类内全部对子；主牌轮常主对先于主花色普通对挑出，与
## FollowRule._pair_priority_ok 同口径：required_pair_count）
static func build_exhaust_play(class_cards: Array, hand: Array, n: int, suit_class: int, trump: TrumpInfo) -> Array:
	var play: Array = []
	if class_cards.size() < n:
		play = class_cards.duplicate()
		var fillers: Array = []
		for c in hand:
			if not class_cards.has(c):
				fillers.append(c)
		fillers.sort_custom(_dump_key_asc(trump, false, [], _suit_classes(hand, trump)))
		for c in fillers:
			if play.size() >= n:
				break
			play.append(c)
		return play
	# 类牌不少于张数：强制对子优先（对子数下限按类内全部对子计；主牌轮常主对先挑）
	var required_pairs := FollowRule.required_pair_count(n, FollowRule.count_identity_pairs(class_cards))
	var chosen: Array = []
	if required_pairs > 0:
		var perm_pairs: Array = []
		var other_pairs: Array = []
		for pair in FollowRule.list_pairs(class_cards, suit_class, trump):
			if suit_class == TrumpInfo.CLASS_TRUMP and trump.is_permanent_trump(pair[0]):
				perm_pairs.append(pair)
			else:
				other_pairs.append(pair)
		var cmp := _pair_power_asc(trump)
		perm_pairs.sort_custom(cmp)
		other_pairs.sort_custom(cmp)
		for pair in perm_pairs + other_pairs:
			if chosen.size() / 2 >= required_pairs:
				break
			chosen.append(pair[0])
			chosen.append(pair[1])
	var singles: Array = []
	for c in class_cards:
		if not chosen.has(c):
			singles.append(c)
	singles.sort_custom(_card_power_asc(trump))
	for c in singles:
		if chosen.size() >= n:
			break
		chosen.append(c)
	return chosen


## 垫牌：优先非主牌、非分牌；花色按顶牌牌力分级（弱门先清、K/A 强门留）；
## feed_teammate 时优先垫分牌喂队友；avoid_suits 的花色最后才垫（守门协调）；
## focus_suits 为无主闲家的聚焦门（整门最先清，见 _defender_focus_suit）；
## mate_void = 队友已公示无主（仅闲家生效：带分主牌降为可垫档，排真实副牌之后、
## 点数/牌力升序——小主牌先垫、10 分大分牌压轴，见 _dump_tier/_dump_key_asc；
## 庄家永不降档——闲家无主时庄家主牌恰是必胜赢张）；
## for_defender = 本手是闲家（choose_play 传入；直调旧口径缺省 false）；
## banker_void = 庄家已知缺门的副花色（choose_play 传 _infer_suit_voids 推断结果，
## capture_gate_void 时排除这些候选——庄家已不领的胜张无捕获价值）；
## all_defenders_void = 所有闲家（含本家）已无主（choose_play 按公示 + 本家手牌判定；
## capture_all_void_only 时捕获门仅此残局生效——有主常态留牌配合，用户定夺）；
## 非喂分时按 _capture_suit 设捕获门（capture_defenders_only 时仅闲家生效）：
## 门内顶张与分牌留牌优先级高于其它副花色
static func build_discard(hand: Array, trump: TrumpInfo, n: int, feed_teammate := false,
		avoid_suits: Array = [], focus_suits: Array = [], mate_void := false,
		for_defender := false, banker_void: Array = [], all_defenders_void := false,
		protect_keys: Dictionary = {}) -> Array:
	var has_trump := false
	for c in hand:
		if trump.is_trump(c):
			has_trump = true
			break
	var capture := {suit = -1, top = -1}
	if not feed_teammate and capture_suit_on \
			and (not capture_all_void_only or all_defenders_void) \
			and (not capture_defenders_only or for_defender):
		capture = _capture_suit(hand, trump, focus_suits, banker_void)
	var dump: Array = hand.duplicate()
	dump.sort_custom(_dump_key_asc(trump, feed_teammate, avoid_suits,
		_suit_classes(hand, trump), focus_suits, not has_trump,
		mate_void and for_defender, capture.suit, capture.top,
		banker_void if dump_dead_suit_on and for_defender else [], protect_keys))
	return dump.slice(0, n)


static func _option_power_asc(a, b) -> bool:
	return a.power < b.power


## 守门避让三档阈值（按庄家剩牌量，见 _guard_avoid_suits）
const DUMP_CAP := 5            ## 7.3 甩主牌单次张数上限（用户定夺：一次太多看不清）
const GUARD_FULL_MAX := 16    ## 剩牌 > 此值：全量避让
const GUARD_PARTIAL_MIN := 8  ## 剩牌 ≤ 此值：守门解除；中间档只避让深清门
const GUARD_DEEP_SHED := 4    ## 中间档的「深清」判定：队友垫牌累计张数下限


## 策略开关（蒙特卡洛 A/B 台架 test/calibrate_play.gd 运行期改写；出牌决策本身
## 零随机、同种子配对可复现）。捕获门默认开启但带「全员无主」门禁（用户定夺：
## 有主常态留牌配合跟喂守，全员无主残局才聚焦清别门）——MC 七轮配对注记：该
## 机制各形态（含全员无主/真残局门禁）都净利庄家 ~2 分百分点（门禁覆盖 ~80% 对局，
## 两档门禁几无差异），保留为用户定夺口径；顶张压制弱正向（闲家方 +0.3pp）默认开启
static var capture_suit_on := true         ## 捕获门（最强副花色留牌聚焦）总开关（用户定夺开启）
static var capture_all_void_only := true   ## 捕获门仅全员无主残局生效（用户定夺：有主常态留牌配合）
static var capture_late_only := false      ## 门禁再加严：庄家剩牌 ≤ 守门解除阈值（可选加严）
static var capture_defenders_only := false ## 捕获门仅闲家生效（庄家垫牌保持旧口径）
static var capture_top_only := false       ## 仅保护捕获门顶张（门内分牌与别门分牌同档旧口径）
static var capture_gate_void := false      ## 捕获门候选排除庄家已知缺门（缺门胜张无捕获价值）
static var cover_ace_on := true            ## 队友赢轮顶张压制总开关
static var capture_min_top := Card.RANK_K  ## 捕获门设立门槛（候选门顶牌牌力下限）
static var follow_yield_on := true         ## 单牌轮前置让牌下分总开关（庄家领先 + 队友可压 → 垫分省牌力）
static var yield_p := 0.55                 ## 喂分让牌阈值：之后队友可压概率 ≥ 此值才喂（分可能被庄家收走）
static var yield_p_junk := 0.35            ## 纯让位阈值：无分可喂时垫小牌省赢张（最坏只丢先手，门槛更低）
static var yield_p_trump := 0.25          ## 主牌单牌轮喂分让牌阈值（前置位无副对：让后面先大拿牌权；同型估计偏低故下调）
static var pair_keep_p := 0.70             ## 持副牌对子时的让牌阈值（抬高 → 更愿意抢先手下轮领对）
static var point_ride_on := true           ## 必胜跟牌优先含分选项骑分（5/10/K 随稳赢轮落袋）
static var kill_pair_lead_on := true       ## 闲家收官位持副对杀主夺先手（零分轮不空杀的例外许可）
static var feed_mate_win_on := true        ## 队友赢轮胜局已定（庄家已出手/已无法压过）跟牌出分最多的选项
static var mate_certain_feed_on := true    ## 主牌单牌轮之后的队友必持压制牌（数牌定位）→ 尽量下分
static var lost_keep_joker_on := true      ## 必输轮跟牌王压轴（宁送 5/10/K 分不陪王；关 = 王与无分小牌同档）
static var pair_feed_gate := 2             ## 主牌对/拖轮提前喂分口径：0 未见更高对子即喂（旧）/ 1 仅队友未被判定无主牌对才喂 / 2 不喂
static var infer_single_lead_on := false   ## 庄家单张主牌领出 → 推断王不在庄家余牌（可选加严，台架零增益默认关）
static var safe_bait_on := true            ## 藏强勾引只出数牌确认 100% 最大的常主对（不赌闲家无更高对子）
## 残局留牌（闲家垫牌，[决1]）：庄家扫荡期留到最后的应是能捉庄家剩余副牌的牌
static var dump_dead_suit_on := true         ## 闲家垫牌：庄家已缺门花色的无分牌最先垫（对庄家无捕获价值）
static var keep_all_void_only := true        ## 留牌保护仅全员无主残局生效（关 = 任意阶段，台架消融用）
static var tool_protect_on := true           ## 工具牌保护：庄家出过的花色里能压未见牌的无分牌
static var point_keep_on := true             ## 10/K 保护：庄家未缺门花色里压得住未见牌的 10/K 留到末尾
static var oracle_banker_hand: Array = []    ## 台架专用上帝视角：庄家手牌（非空时垫牌绝不垫出能压庄家现存副牌的牌）


static func _card_power_asc(trump: TrumpInfo) -> Callable:
	return func(a: Card, b: Card) -> bool:
		return trump.card_power(a) < trump.card_power(b)


static func _pair_power_asc(trump: TrumpInfo) -> Callable:
	return func(a: Array, b: Array) -> bool:
		return trump.card_power(a[0]) < trump.card_power(b[0])


## 垫牌排序：非主牌在前 →（喂队友：分牌大者在前 / 普通：分牌小者在前）
## → 无主闲家特例：5 与无分牌同档（留 5 无赢张价值，尽早甩出）、聚焦门最先清
## → 队友已无主特例：主牌分（带分主牌）降为可垫档——此时主牌集中在我与庄家手中，
##   庄家领主逼牌必抽走小分主、拿去杀也会被更大的主盖掉，留分不如留大牌
##   （无分大牌主照旧最后保留）
## → 非喂分主牌组：大小王绝对赢张垫最末（带分主牌 10/K 先于王，见排序体内注）
## → 花色强弱分级（弱门先清，按顶牌牌力细化）
## → avoid_suits 花色靠后（守门协调）→ 牌力低者在前
## 捕获门（capture_suit ≥ 0 且非喂分）：门内顶张（档 4）与门内分牌（档 3）插到
## 别门分牌（档 2）之后垫出、主牌（档 5）之前——留牌优先级高于一切其它副花色，
## 见 _capture_suit 与 _dump_tier；feed 喂分与缺省口径（-1）不受影响。
## 垫牌保护键（protect_keys，非喂分）：残局留牌保护（_keep_protect）与台架上帝视角，
## 命中的牌排到一切副牌之后保留（先于档位比较）；死门（dead_suits，dump_dead_suit_on）：
## 庄家已缺门花色的无分牌最先垫——在分牌比较之前生效
static func _dump_key_asc(trump: TrumpInfo, feed: bool, avoid_suits: Array,
		suit_classes: Dictionary = {}, focus_suits: Array = [], no_trump := false,
		mate_void := false, capture_suit := -1, capture_top := -1,
		dead_suits: Array = [], protect_keys: Dictionary = {}) -> Callable:
	return func(a: Card, b: Card) -> bool:
		var at := 1 if trump.is_trump(a) else 0
		var bt := 1 if trump.is_trump(b) else 0
		if mate_void and not feed:
			if at == 1 and a.points() > 0:
				at = 0
			if bt == 1 and b.points() > 0:
				bt = 0
		if at != bt:
			return at < bt
		# 垫牌保护键（protect_keys，非喂分）：残局留牌的工具牌与 10/K（_keep_protect）
		# 及台架上帝视角——命中的牌排到一切副牌之后保留（先于垫牌档位比较：扫荡期
		# 喂出的分是纯损失，留牌捉牌时连本带分落袋）；组内次序沿用后续键（分牌少者先）
		if not protect_keys.is_empty() and not feed:
			var ra := 1 if protect_keys.has(a.key()) else 0
			var rb := 1 if protect_keys.has(b.key()) else 0
			if ra != rb:
				return ra < rb
		if at == 0 and not feed:
			var ta := _dump_tier(trump, a, capture_suit, capture_top, no_trump)
			var tb := _dump_tier(trump, b, capture_suit, capture_top, no_trump)
			if ta != tb:
				return ta < tb
		# 非喂分的主牌组：大小王是绝对赢张（唯一压得住一切杀/逼牌的存在，
		# 赢轮还能收下全场喂分）——被迫垫主时排在带分主牌（10/K，含 R=10/K 时
		# 整门常主 10/K）之后最末保留；点数升序口径会把王排在带分主牌之前，
		# R=10/K 时误序被放大（用户定夺纠正）。喂分口径不变：喂分先甩带分主牌，
		# 王仍最末；mate_void 降档路径（带分主牌降为可垫档）不受影响
		if at == 1 and not feed:
			var aj := 1 if a.is_joker() else 0
			var bj := 1 if b.is_joker() else 0
			if aj != bj:
				return aj < bj
		var ap: int = a.points()
		var bp: int = b.points()
		if no_trump and not feed:
			if ap == 5:
				ap = 0
			if bp == 5:
				bp = 0
		# 死门优先（dump_dead_suit_on，非喂分）：庄家已缺门的副花色对庄家毫无捕获价值，
		# 其无分牌最先垫（先于别门无分牌与一切分牌）；分牌照旧受分牌保护
		if not dead_suits.is_empty() and not feed and at == 0:
			var ad := 1 if ap == 0 and dead_suits.has(trump.effective_suit(a)) else 0
			var bd := 1 if bp == 0 and dead_suits.has(trump.effective_suit(b)) else 0
			if ad != bd:
				return ad > bd
		if ap != bp:
			if feed:
				return ap > bp
			return ap < bp
		if no_trump and not feed:
			var af := 0 if focus_suits.has(trump.effective_suit(a)) else 1
			var bf := 0 if focus_suits.has(trump.effective_suit(b)) else 1
			if af != bf:
				return af < bf
		var ca: int = suit_classes.get(trump.effective_suit(a), 1)
		var cb: int = suit_classes.get(trump.effective_suit(b), 1)
		if ca != cb:
			return ca < cb
		var av := 1 if avoid_suits.has(trump.effective_suit(a)) else 0
		var bv := 1 if avoid_suits.has(trump.effective_suit(b)) else 0
		if av != bv:
			return av < bv
		return trump.card_power(a) < trump.card_power(b)


## 捕获门（用户口径「主花色」）：本家最强的副花色，闲家垫牌的留牌聚焦门——
## 顶牌牌力最高者当选（平手先比 ≥K 赢张数、再比持牌数，NORMAL_SUITS 顺序定谳），
## 且顶牌须 ≥ capture_min_top（默认 K）才设（Q 以下顶张无捕获价值，设了反而错保
## junk）。聚焦门（无主整门清空，见 _defender_focus_suit）排除在外。
## 无候选返回 {suit = -1, top = -1}。
## 捕获门的留牌优先级高于一切其它副花色（档位见 _dump_tier）：别门牌先清尽，
## 本家尽早变成别门缺门可杀；门内顶张与随行分牌保留到最末——闲家不再「各门都留
## 一点」，末局庄家只剩一门时总有一家握着能压住的手牌。
static func _capture_suit(hand: Array, trump: TrumpInfo, focus_suits: Array = [],
		banker_void: Array = []) -> Dictionary:
	var top := {}
	var winners := {}
	var count := {}
	for c in hand:
		var s: int = trump.effective_suit(c)
		if s == TrumpInfo.CLASS_TRUMP or focus_suits.has(s):
			continue
		if capture_gate_void and banker_void.has(s):
			continue  # 庄家已知缺门：该门胜张无捕获价值，不作候选
		var power := trump.card_power(c)
		top[s] = maxi(top.get(s, 0), power)
		count[s] = count.get(s, 0) + 1
		if power >= capture_min_top:
			winners[s] = winners.get(s, 0) + 1
	var best := -1
	var best_top := -1
	var best_winners := -1
	var best_count := -1
	for s in Card.NORMAL_SUITS:
		if not top.has(s) or int(top[s]) < capture_min_top:
			continue
		var t := int(top[s])
		var w := int(winners.get(s, 0))
		var nc := int(count[s])
		if t > best_top or (t == best_top and w > best_winners) \
				or (t == best_top and w == best_winners and nc > best_count):
			best = s
			best_top = t
			best_winners = w
			best_count = nc
	return {suit = best, top = best_top}


## 垫牌侧牌的捕获档位（_dump_key_asc 排序用；非喂分的 at == 0 牌都会走到这里）：
## 按「保护确定性」分五档——
## 1 无分牌（含捕获门无分非顶张与 mate_void 降档的 5 分小主牌）：最安全先垫
## 2 捕获门以外花色的分牌：其它副牌的分（capture_top_only 时捕获门分牌也归此档）
## 3 捕获门分牌：随门内顶张赢轮计分，确定性保护
## 4 mate_void 降档的 10 分大分主牌（K/10，仅闲家降档）：排真实副牌之后压轴
##   （用户定夺：不许先垫主牌大分牌，其它副牌与 5 分小主牌先行）
## 5 捕获门顶张：门内最高牌力（≥K），绝对赢张压轴
static func _dump_tier(trump: TrumpInfo, card: Card, capture_suit: int, capture_top: int,
		no_trump := false) -> int:
	if trump.is_trump(card):
		# 仅 mate_void 降档路径（at==0）会传入主牌：5 分小主牌随无分组先垫，
		# 10 分大分牌（K/10）排真实副牌之后压轴（用户定夺：不许先垫主牌大分牌）
		return 1 if card.points() == 5 else 4
	var pts := card.points()
	if no_trump and pts == 5:
		pts = 0
	if trump.effective_suit(card) == capture_suit:
		if capture_top >= 0 and trump.card_power(card) >= capture_top:
			return 5
		if not capture_top_only and pts > 0:
			return 3
	return 2 if pts > 0 else 1


## 垫牌的花色强弱分级（按花色顶牌牌力三档）：
## 0 = 顶 ≤10（无赢张，尽早清理）；1 = 顶 J/Q（中性）；2 = 顶 ≥K（有 K/A 级赢张，更多保留）。
## 副花色 card_power 即点数值（3.1），弱门留之无守门价值，分级优先于守门避让。
static func _suit_classes(hand: Array, trump: TrumpInfo) -> Dictionary:
	var top := {}
	for c in hand:
		var s: int = trump.effective_suit(c)
		if s == TrumpInfo.CLASS_TRUMP:
			continue
		top[s] = maxi(top.get(s, 0), trump.card_power(c))
	var classes := {}
	for s in top:
		classes[s] = 0 if top[s] <= Card.RANK_10 else (1 if top[s] <= Card.RANK_Q else 2)
	return classes


## 庄家已知缺门的副花色列表（历史领出推断，capture_gate_void 捕获门候选门禁用）
static func _banker_void_suits(history: Array, trump: TrumpInfo, banker_seat: int) -> Array:
	var out: Array = []
	var voids := _infer_suit_voids(history, trump)
	if voids.has(banker_seat):
		for s in voids[banker_seat]:
			out.append(s)
	return out


## 队友（其余闲家，含人类 0 号位）垫牌清掉的副花色：以垫牌角色累计 ≥2 张视为在清该门。
## 我方自由垫牌避开同门——每门副牌至少留一家闲家守门，末局庄家剩余副牌有人能压。
static func _teammate_shed_suits(history: Array, trump: TrumpInfo, seat: int, banker_seat: int) -> Array:
	var counts := _teammate_shed_counts(history, trump, seat, banker_seat)
	var out: Array = []
	for s in counts:
		if int(counts[s]) >= 2:
			out.append(s)
	return out


## 守门避让（按庄家剩牌量动态放宽）：守门的价值在于庄家未来还会领副牌、
## 末局该门有人能压——庄家剩牌越少，剩余轮次越少，守门越无意义，此时自由垫牌
## 甩掉弱牌反而优先。三档：
## - 剩牌 > GUARD_FULL_MAX（开局/中盘，轮次还多）：全量避让（队友清 ≥2 张的门都避开）
## - 剩牌 GUARD_PARTIAL_MIN~GUARD_FULL_MAX：只避让队友深清（≥GUARD_DEEP_SHED 张）的门
##   （队友投入越深越接近清空，同门再垫才会真正无人守）
## - 剩牌 ≤ GUARD_PARTIAL_MIN（残局）：守门解除，avoid 清空
## banker_cards 缺省 -1（未知）保持全量口径（旧调用方/测试兼容）。
static func _guard_avoid_suits(history: Array, trump: TrumpInfo, seat: int, banker_seat: int,
		banker_cards: int) -> Array:
	var shed := _teammate_shed_suits(history, trump, seat, banker_seat)
	if banker_cards < 0 or banker_cards > GUARD_FULL_MAX:
		return shed
	if banker_cards <= GUARD_PARTIAL_MIN:
		return []
	var shed_counts := _teammate_shed_counts(history, trump, seat, banker_seat)
	var out: Array = []
	for s in shed:
		if int(shed_counts.get(s, 0)) >= GUARD_DEEP_SHED:
			out.append(s)
	return out


## 队友各副花色的垫牌累计张数（_teammate_shed_suits 的计数版，深清判定用）
static func _teammate_shed_counts(history: Array, trump: TrumpInfo, seat: int, banker_seat: int) -> Dictionary:
	var counts := {}
	for th in history:
		var plays: Array = th.plays
		for p in plays:
			if p.seat == seat or p.seat == banker_seat:
				continue
			if p.role != FollowRule.Role.DISCARD:
				continue
			for c in p.cards:
				var s: int = trump.effective_suit(c)
				if s == TrumpInfo.CLASS_TRUMP:
					continue
				counts[s] = counts.get(s, 0) + 1
	return counts


## 无主闲家的聚焦门（整门优先清空）：队友以垫牌角色甩过大牌（≥K）的副花色——
## 该门大牌已不在团队手中，本家小牌既无赢张、守门也不成立（无主杀不了，末局
## 压不住庄家该门），守门避让对它失效、转为整门清空：此后该门领出全是自由垫牌机会。
## 只选本家顶牌 ≤Q 的门（自己握 K/A 赢张的门保留作捕获门）；候选按队友甩牌进度
## 取最深，平手取本家持牌更少者（最快清空）。有主返回空，守门协调照旧。
static func _defender_focus_suit(history: Array, trump: TrumpInfo, seat: int, banker_seat: int,
		hand: Array) -> Array:
	for c in hand:
		if trump.is_trump(c):
			return []
	var shed_counts := {}
	for th in history:
		for p in th.plays:
			if p.seat == seat or p.seat == banker_seat:
				continue
			if p.role != FollowRule.Role.DISCARD:
				continue
			for c in p.cards:
				var s: int = trump.effective_suit(c)
				if s == TrumpInfo.CLASS_TRUMP:
					continue
				if trump.card_power(c) >= Card.RANK_K:
					shed_counts[s] = shed_counts.get(s, 0) + 1
	if shed_counts.is_empty():
		return []
	var mine := {}
	var my_top := {}
	for c in hand:
		var s: int = trump.effective_suit(c)
		if s == TrumpInfo.CLASS_TRUMP:
			continue
		mine[s] = mine.get(s, 0) + 1
		my_top[s] = maxi(my_top.get(s, 0), trump.card_power(c))
	var best := -1
	var best_shed := 0
	var best_mine := 999
	for s in shed_counts:
		var suit: int = s
		if int(my_top.get(s, 0)) >= Card.RANK_K:
			continue  # 自己握赢张的门保留，不聚焦
		if int(shed_counts[s]) > best_shed \
				or (int(shed_counts[s]) == best_shed and int(mine.get(s, 0)) < best_mine):
			best = suit
			best_shed = int(shed_counts[s])
			best_mine = int(mine.get(s, 0))
	if best >= 0:
		return [best]
	return []
