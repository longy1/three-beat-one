extends SceneTree
## 出牌策略权重蒙特卡洛 A/B 台架（M3 测量台，平衡用，不注册进测试套件）：
##   Godot --headless --path . -s test/calibrate_play.gd
## 同一组对局种子对每个策略变体整局复跑：同发牌 + 同叫分（AiPlay 出牌零随机、
## AiPolicy.rng 按局固定 → 拍卖结果逐种子一致），变体间只有出牌策略差异，
## 构成配对对照。统计庄家胜率/平均级数/庄家捉分/抠底率，并对基准变体做
## 逐种子配对分歧统计 → 打印对照表，供权重取舍。

const GAMES_PER_VARIANT := 2000
const STEP_LIMIT := 3000

## 变体组：旧口径为基准（三项新规则全关 = 改动前的行为），其余为逐项叠加与口径对照
## 本次实验：必输轮王压轴（lost_keep_joker_on）/ 主牌对·拖拉机轮提前喂分收口
## （pair_feed_gate：0 旧口径未见更高对子即喂 / 1 仅队友未被判定无主牌对才喂 / 2 不喂）/
## 主牌单牌轮前置位喂分门槛（yield_p_trump）
const VARIANTS := [
	{name = "旧口径", joker = false, gate = 0, yp = 0.55},
	{name = "王压轴", joker = true, gate = 0, yp = 0.55},
	{name = "主对不喂", joker = false, gate = 2, yp = 0.55},
	{name = "主对证据口径", joker = false, gate = 1, yp = 0.55},
	{name = "主单喂分.25", joker = false, gate = 0, yp = 0.25},
	{name = "主单喂分.15", joker = false, gate = 0, yp = 0.15},
	{name = "主单喂分.35", joker = false, gate = 0, yp = 0.35},
	{name = "三项全开", joker = true, gate = 2, yp = 0.25},
]


func _initialize() -> void:
	var results := {}
	for v in VARIANTS:
		AiPlay.capture_suit_on = true
		AiPlay.capture_all_void_only = true
		AiPlay.capture_late_only = false
		AiPlay.cover_ace_on = true
		AiPlay.capture_gate_void = false
		AiPlay.capture_min_top = Card.RANK_K
		AiPlay.follow_yield_on = true
		AiPlay.point_ride_on = true
		AiPlay.kill_pair_lead_on = true
		AiPlay.yield_p = 0.55
		AiPlay.yield_p_junk = 0.35
		AiPlay.pair_keep_p = 0.70
		AiPlay.feed_mate_win_on = true
		AiPlay.mate_certain_feed_on = true
		AiPlay.infer_single_lead_on = false
		AiPlay.safe_bait_on = true
		AiPlay.dump_dead_suit_on = true
		AiPlay.keep_all_void_only = true
		AiPlay.tool_protect_on = true
		AiPlay.point_keep_on = true
		AiPlay.lost_keep_joker_on = v.joker
		AiPlay.pair_feed_gate = v.gate
		AiPlay.yield_p_trump = v.yp
		results[v.name] = _run_batch()
		print("done variant=%s n=%d win%%=%.2f" % [v.name, results[v.name].n,
			100.0 * results[v.name].wins / maxf(1.0, results[v.name].n)])
	# 恢复默认（现行策略），防串扰后续使用
	AiPlay.lost_keep_joker_on = true
	AiPlay.pair_feed_gate = 2
	AiPlay.yield_p_trump = 0.25
	_print_report(results)
	quit(0)


func _run_batch() -> Dictionary:
	var eng := GameEngine.new()
	var rec := {n = 0, wins = 0, level = 0.0, capt = 0.0, koudi = 0, outcome = {},
		av_n = 0, av_wins = 0, value = {}, win_level = 0, lose_level = 0}
	for seed in range(1, GAMES_PER_VARIANT + 1):
		eng.start_session(seed)
		AiPolicy.rng.seed = seed * 1000003 + 41  # 叫分随机流按局固定（变体间一致）
		var steps := 0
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
		if eng.phase != GameEngine.Phase.SETTLED:
			push_warning("种子 %d 未在 %d 步内结算" % [seed, STEP_LIMIT])
			continue
		var r: Dictionary = eng.last_game_result
		rec.n += 1
		# 闲家侧单局收益（规则 10，B=1）：庄家胜 L 级各付 B×L（输掉的级数），
		# 庄家负 L 级各收 B×L —— 胜率 × 级数深度构成综合期望
		var v: int = (-1 if r.banker_won else 1) * int(r.level)
		rec.value[seed] = v
		if r.banker_won:
			rec.wins += 1
			rec.win_level += r.level
		else:
			rec.lose_level += r.level
		rec.level += r.level
		rec.capt += r.captured_total
		if r.koudi_points > 0:
			rec.koudi += 1
		rec.outcome[seed] = 1 if r.banker_won else 0
		# 子群体：本局曾出现「所有闲家公示无主」（公示 7.3 本局内持续有效）
		var all_void := true
		for d in 4:
			if d != eng.banker_seat and not eng.trump_void_seats[d]:
				all_void = false
				break
		if all_void:
			rec.av_n += 1
			if r.banker_won:
				rec.av_wins += 1
	return rec


func _print_report(results: Dictionary) -> void:
	print("===MC_PLAY n/variant=%d（综合期望口径：闲家侧单局收益 ±B×级数，B=1）===" % GAMES_PER_VARIANT)
	var base_name: String = VARIANTS[0].name
	var base: Dictionary = results[base_name]
	for v in VARIANTS:
		var rec: Dictionary = results[v.name]
		var n := int(rec.n)
		if n == 0:
			continue
		var p := float(rec.wins) / n
		var se := sqrt(p * (1.0 - p) / n)
		var ev := 0.0
		for seed in rec.value:
			ev += rec.value[seed]
		ev /= n
		var line := "V=%-16s n=%-4d 庄胜=%.2f%%±%.2f 闲家期望=%+.3f（输局均级 %.2f / 胜局均级 %.2f）庄捉=%.1f 抠底=%.1f%%" % [
			v.name, n, 100.0 * p, 100.0 * se, ev,
			float(rec.win_level) / maxf(1.0, rec.wins),
			float(rec.lose_level) / maxf(1.0, n - rec.wins),
			rec.capt / n, 100.0 * float(rec.koudi) / n]
		if int(rec.av_n) > 0:
			line += " | 曾全员无主局: %d（庄胜 %.1f%%）" % [int(rec.av_n),
				100.0 * float(rec.av_wins) / int(rec.av_n)]
		print(line)
		if v.name != base_name:
			# 配对综合期望差：逐种子（闲家收益变体 − 基准），均值 ± 配对 SE
			var diffs: Array = []
			var sum := 0.0
			for seed in rec.value:
				if base.value.has(seed):
					var d: float = float(rec.value[seed]) - float(base.value[seed])
					diffs.append(d)
					sum += d
			if not diffs.is_empty():
				var m := sum / diffs.size()
				var varian := 0.0
				for d in diffs:
					varian += (d - m) * (d - m)
				varian /= maxf(1.0, diffs.size() - 1)
				var dse := sqrt(varian / diffs.size())
				var extra := "    配对期望差=%+.4f±%.4f (z=%.1f)" % [m, dse, m / maxf(0.0001, dse)]
				var up := 0
				var down := 0
				for seed in rec.outcome:
					var a: int = rec.outcome[seed]
					var b: int = base.outcome.get(seed, -1)
					if a != b:
						if a == 1:
							up += 1
						else:
							down += 1
				extra += " 局数分歧=%d(庄胜多%d/庄负多%d)" % [up + down, up, down]
				print(extra)
	print("===END===")
