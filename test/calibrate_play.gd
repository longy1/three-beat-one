extends SceneTree
## 出牌策略权重蒙特卡洛 A/B 台架（M3 测量台，平衡用，不注册进测试套件）：
##   Godot --headless --path . -s test/calibrate_play.gd
## 同一组对局种子对每个策略变体整局复跑：同发牌 + 同叫分（AiPlay 出牌零随机、
## AiPolicy.rng 按局固定 → 拍卖结果逐种子一致），变体间只有出牌策略差异，
## 构成配对对照。统计庄家胜率/平均级数/庄家捉分/抠底率，并对基准变体做
## 逐种子配对分歧统计 → 打印对照表，供权重取舍。

const GAMES_PER_VARIANT := 2000
const STEP_LIMIT := 3000

## 变体组：现行策略为基准，其余为单项消融与门槛扰动
const VARIANTS := [
	{name = "late_gate+cover(候选)", capture = true, cover = true, all_void = true, late = true},
	{name = "void_gate+cover", capture = true, cover = true, all_void = true, late = false},
	{name = "no_capture+cover", capture = false, cover = true, all_void = false, late = false},
	{name = "capture全开(参考)", capture = true, cover = true, all_void = false, late = false},
]


func _initialize() -> void:
	var results := {}
	for v in VARIANTS:
		AiPlay.capture_suit_on = v.capture
		AiPlay.capture_all_void_only = v.all_void
		AiPlay.capture_late_only = v.late
		AiPlay.cover_ace_on = v.cover
		AiPlay.capture_gate_void = false
		AiPlay.capture_min_top = Card.RANK_K
		results[v.name] = _run_batch()
		print("done variant=%s n=%d win%%=%.2f" % [v.name, results[v.name].n,
			100.0 * results[v.name].wins / maxf(1.0, results[v.name].n)])
	# 恢复默认（现行策略），防串扰后续使用
	AiPlay.capture_suit_on = false
	AiPlay.capture_all_void_only = true
	AiPlay.capture_late_only = false
	AiPlay.cover_ace_on = true
	AiPlay.capture_gate_void = false
	AiPlay.capture_min_top = Card.RANK_K
	_print_report(results)
	quit(0)


func _run_batch() -> Dictionary:
	var eng := GameEngine.new()
	var rec := {n = 0, wins = 0, level = 0.0, capt = 0.0, gain = 0.0, koudi = 0, outcome = {},
		av_n = 0, av_wins = 0}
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
		if r.banker_won:
			rec.wins += 1
		rec.level += r.level
		rec.capt += r.captured_total
		rec.gain += r.payments[eng.banker_seat]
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
	print("===MC_PLAY n/variant=%d===" % GAMES_PER_VARIANT)
	var base_name: String = VARIANTS[0].name
	var base: Dictionary = results[base_name]
	for v in VARIANTS:
		var rec: Dictionary = results[v.name]
		var n := int(rec.n)
		if n == 0:
			continue
		var p := float(rec.wins) / n
		var se := sqrt(p * (1.0 - p) / n)
		var line := "V=%-18s n=%-4d 庄胜=%.2f%%±%.2f 平均级=%.2f 庄捉=%.1f 抠底=%.1f%% 庄收益=%.2f" % [
			v.name, n, 100.0 * p, 100.0 * se, rec.level / n, rec.capt / n,
			100.0 * float(rec.koudi) / n, rec.gain / n]
		if int(rec.av_n) > 0:
			line += " | 曾全员无主局: %d（庄胜 %.1f%%）" % [int(rec.av_n),
				100.0 * float(rec.av_wins) / int(rec.av_n)]
		if v.name != base_name:
			var same := 0
			var up := 0    # 本变体庄胜、基准庄负（对庄家更有利）
			var down := 0  # 本变体庄负、基准庄胜（对庄家更不利）
			for seed in rec.outcome:
				var a: int = rec.outcome[seed]
				var b: int = base.outcome.get(seed, -1)
				if a == b:
					same += 1
				elif a == 1:
					up += 1
				else:
					down += 1
			line += " | 配对: 分歧=%d(胜多%d/负多%d) 净胜差=%+d" % [up + down, up, down,
				int(rec.wins) - int(base.wins)]
		print(line)
	print("===END===")
