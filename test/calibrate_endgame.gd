extends SceneTree
## 残局留牌台架（M3 测量台，不注册进测试套件）：
##   Godot --headless --path . -s test/calibrate_endgame.gd
## 从完整 AI 对局抽取残局快照——轮到庄家领出、剩牌 ≤ END_CARDS、庄家握有现存最高主牌且
## 仍有副牌（扫荡残局：主牌领出无人能压，副牌是闲家仅有的捉分机会），历史轮次与无主公示
## 随快照保留；对同一批残局用各留牌策略变体重放到终局，统计庄家副牌被捉率（张数 / 分值）
## 与闲家残局捉分——同残局配对对照。另算「理论可捉上限」：庄家每张副牌在快照时点是否有
## 闲家持有同花色严格更大的牌（忽略时序，衡量提升空间）。

const GAMES := 2000          # 抽样对局数（每局取首个达标的轮次边界）
const END_CARDS := 7         # 残局剩牌上限
const STEP_LIMIT := 3000

## 变体组：现行残局留牌（死门先垫 + 工具牌 + 10/K 保护，全员无主门禁）为基准，其余为
## 消融；oracle = 上帝视角留牌（把庄家手牌告诉闲家垫牌排序），量留牌侧的理论上限
const VARIANTS := [
	{name = "现行", dead = true, gate = true, tool = true, pt = true, oracle = false},
	{name = "旧留牌", dead = false, gate = true, tool = false, pt = false, oracle = false},
	{name = "仅死门", dead = true, gate = true, tool = false, pt = false, oracle = false},
	{name = "死门+工具", dead = true, gate = true, tool = true, pt = false, oracle = false},
	{name = "死门+10/K", dead = true, gate = true, tool = false, pt = true, oracle = false},
	{name = "现行(不设门禁)", dead = true, gate = false, tool = true, pt = true, oracle = false},
	{name = "现行+上帝视角", dead = true, gate = true, tool = true, pt = true, oracle = true},
	{name = "仅上帝视角", dead = true, gate = true, tool = false, pt = false, oracle = true},
]

const STATES_PATH := "user://endgame_states.json"

var oracle := false  ## 上帝视角留牌（把庄家手牌告诉闲家垫牌排序），量留牌侧理论上限


func _apply_variant(v: Dictionary) -> void:
	AiPlay.dump_dead_suit_on = v.dead
	AiPlay.keep_all_void_only = v.gate
	AiPlay.tool_protect_on = v.tool
	AiPlay.point_keep_on = v.pt
	oracle = v.oracle


func _restore() -> void:
	AiPlay.dump_dead_suit_on = true
	AiPlay.keep_all_void_only = true
	AiPlay.tool_protect_on = true
	AiPlay.point_keep_on = true
	oracle = false


func _initialize() -> void:
	var states: Array = []
	if FileAccess.file_exists(STATES_PATH) and not OS.get_cmdline_user_args().has("--refresh"):
		var loaded = JSON.parse_string(FileAccess.get_file_as_string(STATES_PATH))
		if loaded is Array and not (loaded as Array).is_empty():
			for st in loaded:
				states.append(_normalize(st))
			print("复用残局快照 %s（--refresh 重抽）" % ProjectSettings.globalize_path(STATES_PATH))
	if states.is_empty():
		states = _collect_states()
		var f := FileAccess.open(STATES_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(states))
	print("残局快照 %d 个（%d 局，庄家领出、握现存最高主牌、剩牌 ≤%d、仍有副牌）" % [
		states.size(), GAMES, END_CARDS])
	var bound := _capturable_bound(states)
	print("理论可捉上限：副牌 %d 张 / %d 分，其中快照时点有闲家更大同花牌可捉 %d 张 / %d 分" % [
		bound.cards, bound.pts, bound.cap_cards, bound.cap_pts])
	var results := {}
	for v in VARIANTS:
		_apply_variant(v)
		results[v.name] = _replay_all(states)
		print("done variant=%s" % v.name)
	_restore()
	_print_report(results, bound)
	quit(0)


## JSON 读回的数字全是浮点（座位号 2.0 查不到字典键 2）——逐字段还原为整数
func _normalize(st: Dictionary) -> Dictionary:
	var hands: Array = st.hands.duplicate()
	var history: Array = []
	for th in st.history:
		var plays: Array = []
		for p in th.plays:
			plays.append({seat = int(p.seat), cards = p.cards, role = int(p.role)})
		history.append({plays = plays, winner = int(th.winner)})
	return {hands = hands, history = history, trump_void = st.trump_void,
		banker = int(st.banker), leader = int(st.leader),
		trump_suit = int(st.trump_suit), trump_rank = int(st.trump_rank)}


## 跑完整 AI 对局，在轮次边界抽取首个达标的残局快照
func _collect_states() -> Array:
	var states: Array = []
	var eng := GameEngine.new()
	for seed in range(1, GAMES + 1):
		eng.start_session(seed)
		AiPolicy.rng.seed = seed * 1000003 + 41
		var steps := 0
		var taken := false
		while eng.phase != GameEngine.Phase.SETTLED and steps < STEP_LIMIT:
			steps += 1
			match eng.phase:
				GameEngine.Phase.AUCTION:
					var seat: int = eng.auction.turn
					eng.submit_bid(seat, AiPolicy.choose_bid(eng.hands[seat],
						eng.current_highest_bid(), seat, eng.auction.bids))
				GameEngine.Phase.TRUMP:
					var ch: Dictionary = AiPolicy.choose_trump(eng.hands[eng.banker_seat])
					eng.submit_trump(eng.banker_seat, ch.suit, ch.rank)
				GameEngine.Phase.DISCARD:
					eng.submit_discard(eng.banker_seat,
						AiPolicy.choose_discard(eng.hands[eng.banker_seat], eng.trump))
				GameEngine.Phase.TRICKS:
					var seat: int = eng.turn_seat
					eng.submit_play(seat, AiPolicy.choose_play(eng, seat))
					if not taken and eng.phase == GameEngine.Phase.TRICKS \
							and eng.current_plays.is_empty() \
							and _qualifies(eng):
						states.append(_snapshot(eng))
						taken = true
	return states


## 残局达标：轮到庄家领出、剩牌 ≤ END_CARDS、庄家握有现存最高主牌（底牌除外）且仍有副牌
func _qualifies(eng: GameEngine) -> bool:
	var banker: int = eng.banker_seat
	if eng.leader_seat != banker:
		return false
	var hand: Array = eng.hands[banker]
	if hand.size() > END_CARDS or hand.size() < 2:
		return false
	var has_side := false
	var has_trump := false
	for c in hand:
		if eng.trump.is_trump(c):
			has_trump = true
		else:
			has_side = true
	if not (has_side and has_trump):
		return false
	var banker_top := 0
	for c in hand:
		if eng.trump.is_trump(c):
			banker_top = maxi(banker_top, eng.trump.card_power(c))
	for s in 4:
		if s == banker:
			continue
		for c in eng.hands[s]:
			if eng.trump.is_trump(c) and eng.trump.card_power(c) > banker_top:
				return false
	return true


func _snapshot(eng: GameEngine) -> Dictionary:
	var hands: Array = []
	for s in 4:
		var keys: Array = []
		for c in eng.hands[s]:
			keys.append(c.key())
		hands.append(keys)
	var history: Array = []
	for th in eng.trick_history:
		history.append(_trick_to_keys(th))
	return {
		hands = hands, history = history, trump_void = eng.trump_void_seats.duplicate(),
		banker = eng.banker_seat, leader = eng.leader_seat,
		trump_suit = eng.trump.suit, trump_rank = eng.trump.rank,
	}


func _trick_to_keys(th: Dictionary) -> Dictionary:
	var plays: Array = []
	for p in th.plays:
		var keys: Array = []
		for c in p.cards:
			keys.append(c.key())
		plays.append({seat = p.seat, cards = keys, role = p.role})
	return {plays = plays, winner = th.winner}


## 理论可捉上限：庄家每张副牌在快照时点是否有闲家持同花色严格更大的牌（同点后出不压先出）
func _capturable_bound(states: Array) -> Dictionary:
	var cards := 0
	var pts := 0
	var cap_cards := 0
	var cap_pts := 0
	for st in states:
		var trump := _trump_of(st)
		var banker: int = st.banker
		for key in st.hands[banker]:
			var c := Card.from_key(key)
			if trump.is_trump(c):
				continue
			cards += 1
			pts += c.points()
			for s in 4:
				if s == banker:
					continue
				var beaten := false
				for k2 in st.hands[s]:
					var d := Card.from_key(k2)
					if trump.effective_suit(d) == trump.effective_suit(c) \
							and trump.card_power(d) > trump.card_power(c):
						beaten = true
						break
				if beaten:
					cap_cards += 1
					cap_pts += c.points()
					break
	return {cards = cards, pts = pts, cap_cards = cap_cards, cap_pts = cap_pts}


func _trump_of(st: Dictionary) -> TrumpInfo:
	return TrumpInfo.new(st.trump_suit, st.trump_rank)


## 全部残局重放：返回聚合指标与逐残局结果（配对对照用）
func _replay_all(states: Array) -> Dictionary:
	var rec := {n = 0, side_cards = 0, cap_cards = 0, side_pts = 0, cap_pts = 0,
		def_pts = 0.0, lead_lost = 0, per_state = {}, cap_per_state = {}, lead_types = {}, sig_stats = {}}
	for i in states.size():
		var r := _replay(states[i])
		rec.n += 1
		rec.side_cards += r.side_cards
		rec.cap_cards += r.cap_cards
		rec.side_pts += r.side_pts
		rec.cap_pts += r.cap_pts
		rec.def_pts += r.def_pts
		if r.lead_lost:
			rec.lead_lost += 1
		for k in ["miss_follow", "miss_keep", "miss_none", "side_leads", "cap_leads", "side_leads_with_trumps"]:
			rec[k] = int(rec.get(k, 0)) + int(r[k])
		for t in r.side_lead_types:
			rec.lead_types[t] = int(rec.lead_types.get(t, 0)) + int(r.side_lead_types[t])
		for k in r.sig_stats:
			if not rec.sig_stats.has(k):
				rec.sig_stats[k] = {"n": 0, "cap": 0}
			rec.sig_stats[k].n += int(r.sig_stats[k].n)
			rec.sig_stats[k].cap += int(r.sig_stats[k].cap)
		rec.per_state[i] = r.def_pts
		rec.cap_per_state[i] = r.cap_pts
	return rec


## 单个残局重放到终局（引擎同款校验 / 结算 / 无主公示口径，不记底牌抠底）：
## side_* = 快照时庄家副牌张数与分值；cap_* = 其中落在闲家赢轮里的张数与分值；
## def_pts = 闲家残局捉分；lead_lost = 庄家是否丢失过领出权
func _replay(st: Dictionary) -> Dictionary:
	var trump := _trump_of(st)
	var banker: int = st.banker
	var hands: Array = []
	for s in 4:
		var hand: Array = []
		for key in st.hands[s]:
			hand.append(Card.from_key(key))
		hands.append(hand)
	var history: Array = []
	for th in st.history:
		var plays: Array = []
		for p in th.plays:
			var cards: Array = []
			for key in p.cards:
				cards.append(Card.from_key(key))
			plays.append({seat = p.seat, cards = cards, role = p.role})
		history.append({plays = plays, winner = th.winner})
	var trump_void: Array = st.trump_void.duplicate()
	var side_cards := 0
	var side_pts := 0
	for c in hands[banker]:
		if not trump.is_trump(c):
			side_cards += 1
			side_pts += c.points()
	var cap_cards := 0
	var cap_pts := 0
	var def_pts := 0
	var lead_lost := false
	# 诊断：庄家领出的副牌单张被放走时，是「有人持更大同花牌却没出」还是「留牌时垫掉了」
	var miss_follow := 0
	var miss_keep := 0
	var miss_none := 0
	var side_leads := 0
	var cap_leads := 0
	var side_lead_types := {}
	var side_leads_with_trumps := 0
	var sig_stats := {}
	var leader: int = st.leader
	var guard := 0
	while hands[0].size() > 0 and guard < 40:
		guard += 1
		var current: Array = []
		var seat := leader
		# 诊断：庄家实际领出里的副牌（单/对/拖），领出时点是否有闲家能压（同花更大牌或主牌）
		var diag := {}
		for i in 4:
			AiPlay.oracle_banker_hand = hands[banker] if oracle else []
			var cards: Array = AiPlay.choose_play(hands[seat], trump, current, seat, banker,
				history, trump_void, hands[banker].size())
			AiPlay.oracle_banker_hand = []
			var role := _validate(hands, seat, cards, current, trump, trump_void)
			if leader == banker and current.is_empty():
				var led_side: Array = []
				for c in cards:
					if not trump.is_trump(c):
						led_side.append(c)
				if not led_side.is_empty():
					var combo := Combo.detect(cards, trump)
					var tname: String = ["单", "对", "拖"][combo.type] if combo != null else "甩"
					side_lead_types[tname] = int(side_lead_types.get(tname, 0)) + 1
					side_leads += 1
					diag = {cards = led_side, tool_now = _has_tool_now(hands, banker, trump, led_side)}
					if _trump_count(hands[banker], trump) > 0:
						side_leads_with_trumps += 1
					# 花色信号：庄家此前是否领出过该门副牌组合（保留门线索）/ 是否出过该门牌
					var s_led: int = trump.effective_suit(led_side[0])
					var kept_sig := false
					var held_sig := false
					for th in history:
						var first: Dictionary = th.plays[0]
						if trump.effective_suit(first.cards[0]) != s_led:
							continue
						if first.cards.size() > 1 and first.seat == banker:
							kept_sig = true
						for p in th.plays:
							if p.seat == banker:
								held_sig = true
					diag.kept_sig = kept_sig
					diag.held_sig = held_sig
			current.append({seat = seat, cards = cards, role = role})
			for c in cards:
				for k in hands[seat].size():
					if hands[seat][k].key() == c.key():
						hands[seat].remove_at(k)
						break
			seat = (seat + 1) % 4
		var r: Dictionary = Trick.settle(current, trump)
		if not r.ok:
			push_error("残局重放结算失败：" + r.error)
			break
		var winner_is_defender: bool = r.seat != banker
		if not diag.is_empty():
			var sig_key: String = "%s/%s/%s" % ["可捉" if _had_tool_snapshot(st, trump, diag.cards) else "不可捉",
				"保留门" if diag.kept_sig else "-", "出过" if diag.held_sig else "-"]
			sig_stats[sig_key] = {"n": int(sig_stats.get(sig_key, {}).get("n", 0)) + 1,
				"cap": int(sig_stats.get(sig_key, {}).get("cap", 0)) + (1 if winner_is_defender else 0)}
			if winner_is_defender:
				cap_leads += 1
			elif diag.tool_now:
				miss_follow += 1
			elif _had_tool_snapshot(st, trump, diag.cards):
				miss_keep += 1
			else:
				miss_none += 1
		if winner_is_defender:
			def_pts += r.points
			if leader == banker:
				lead_lost = true
			for p in current:
				if p.seat != banker:
					continue
				for c in p.cards:
					if not trump.is_trump(c):
						cap_cards += 1
						cap_pts += c.points()
		history.append({plays = current, winner = r.seat})
		leader = r.seat
	return {side_cards = side_cards, side_pts = side_pts, cap_cards = cap_cards,
		cap_pts = cap_pts, def_pts = def_pts, lead_lost = lead_lost,
		miss_follow = miss_follow, miss_keep = miss_keep, miss_none = miss_none, sig_stats = sig_stats,
		side_leads = side_leads, cap_leads = cap_leads, side_lead_types = side_lead_types,
		side_leads_with_trumps = side_leads_with_trumps}


func _trump_count(hand: Array, trump: TrumpInfo) -> int:
	var n := 0
	for c in hand:
		if trump.is_trump(c):
			n += 1
	return n


## 领出时点是否有闲家持有能压过这些副牌的牌（同花更大牌，或主牌）
func _has_tool_now(hands: Array, banker: int, trump: TrumpInfo, side: Array) -> bool:
	var suit := trump.effective_suit(side[0])
	var top := 0
	for c in side:
		top = maxi(top, trump.card_power(c))
	for s in 4:
		if s == banker:
			continue
		for c in hands[s]:
			if trump.is_trump(c):
				return true
			if trump.effective_suit(c) == suit and trump.card_power(c) > top:
				return true
	return false


## 快照时点是否有闲家持有比这些副牌更大的同花牌（时序忽略的「本可捉」）
func _had_tool_snapshot(st: Dictionary, trump: TrumpInfo, side: Array) -> bool:
	var suit := trump.effective_suit(side[0])
	var top := 0
	for c in side:
		top = maxi(top, trump.card_power(c))
	for s in 4:
		if s == st.banker:
			continue
		for key in st.hands[s]:
			var d := Card.from_key(key)
			if trump.effective_suit(d) == suit and trump.card_power(d) > top:
				return true
	return false


## 引擎 submit_play 同款校验（返回角色）；非法即报错（AI 输出交引擎校验的契约）
func _validate(hands: Array, seat: int, cards: Array, current: Array, trump: TrumpInfo,
		trump_void: Array) -> int:
	var verdict: Dictionary
	if current.is_empty():
		verdict = FollowRule.is_legal(hands[seat], cards, null, trump)
		if not verdict.legal:
			var others_void := true
			for s in 4:
				if s == seat:
					continue
				for c in hands[s]:
					if trump.is_trump(c):
						others_void = false
			if FollowRule.is_trump_dump(cards, trump) and others_void:
				verdict = {legal = true, reason = FollowRule.Reason.OK, role = FollowRule.Role.LEAD}
	else:
		var lead := Combo.detect(current[0].cards, trump)
		if lead == null:
			verdict = FollowRule.is_legal_dump_follow(hands[seat], cards, current[0].cards.size())
			trump_void[seat] = true
		else:
			verdict = FollowRule.is_legal(hands[seat], cards, lead, trump)
			# 无主公示：主牌轮跟牌未打出任何主牌 → 已无主牌（引擎 _mark_trump_void_if_discarded）
			if lead.suit == TrumpInfo.CLASS_TRUMP:
				var has_trump := false
				for c in cards:
					if trump.is_trump(c):
						has_trump = true
				if not has_trump:
					trump_void[seat] = true
	if not verdict.legal:
		push_error("残局重放非法出牌（座位 %d）：%s → %s" % [seat,
			Card.cards_to_string(cards), verdict.text])
		return FollowRule.Role.DISCARD
	return verdict.role


func _print_report(results: Dictionary, bound: Dictionary) -> void:
	print("===MC_ENDGAME 残局=%d（庄家副牌被捉口径：落在闲家赢轮里的张数/分值；配对差相对基准）===" % [
		results[VARIANTS[0].name].n])
	var base: Dictionary = results[VARIANTS[0].name]
	for v in VARIANTS:
		var rec: Dictionary = results[v.name]
		var n := int(rec.n)
		var line := "V=%-22s 副牌被捉 %d/%d 张(%.1f%%)  %d/%d 分(%.1f%%)  闲家残局捉分 %.2f/局  庄家失先手 %d 局" % [
			v.name, rec.cap_cards, rec.side_cards, 100.0 * rec.cap_cards / maxf(1.0, rec.side_cards),
			rec.cap_pts, rec.side_pts, 100.0 * rec.cap_pts / maxf(1.0, rec.side_pts),
			rec.def_pts / maxf(1, n), rec.lead_lost]
		print(line)
		print("    庄家副牌领出 %d 次（类型 %s，其中领出后仍有主 %d）：捉到 %d / 有人能压却没出 %d / 留牌时垫掉 %d / 本就无人能压 %d" % [
			int(rec.side_leads), str(rec.lead_types), int(rec.side_leads_with_trumps), int(rec.cap_leads),
			int(rec.miss_follow), int(rec.miss_keep), int(rec.miss_none)])
		var sigs: Array = rec.sig_stats.keys()
		sigs.sort()
		var sig_parts: Array = []
		for k in sigs:
			var cell: Dictionary = rec.sig_stats[k]
			sig_parts.append("%s %d:%d" % [k, cell.n, cell.cap])
		print("    花色信号拆分（快照可捉/庄家领出过该门组合/庄家出过该门 → 领出次数:捉到）: " + " | ".join(sig_parts))
		if v.name != VARIANTS[0].name:
			print("    捉分配对差=%s  被捉分配对差=%s" % [
				_paired(rec.per_state, base.per_state), _paired(rec.cap_per_state, base.cap_per_state)])
	print("===END===")


## 逐残局配对差：均值 ± 配对 SE（z）
func _paired(mine: Dictionary, base: Dictionary) -> String:
	var sum := 0.0
	var diffs: Array = []
	for i in mine:
		var d: float = float(mine[i]) - float(base[i])
		diffs.append(d)
		sum += d
	if diffs.is_empty():
		return "n/a"
	var m := sum / diffs.size()
	var varian := 0.0
	for d in diffs:
		varian += (d - m) * (d - m)
	varian /= maxf(1.0, diffs.size() - 1)
	var dse := sqrt(varian / diffs.size())
	return "%+.4f±%.4f (z=%.1f)" % [m, dse, m / maxf(0.0001, dse)]
