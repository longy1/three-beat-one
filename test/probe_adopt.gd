extends SceneTree
## 一次性探针：复现手机揭主落籍全路径，逐步打印牌面 size


func _init() -> void:
	AppSettings.mobile_ui = true
	var table: Control = load("res://scene/table/game_table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	await process_frame
	var eng: GameEngine = table.engine
	table._ai_delay_scale = 1e9
	table._trump_reveal.fly_duration = 0.1
	var deck := Card.full_deck()
	var hands: Array = []
	for s in 4:
		hands.append(deck.slice(s * 19, (s + 1) * 19))
	eng.start_session_with_deal(0, hands, deck.slice(76, 84))
	var deadline := Time.get_ticks_msec() + 8000
	while table._deal_active and Time.get_ticks_msec() < deadline:
		await process_frame
	for s in [1, 2, 3]:
		eng.submit_bid(s, GameEngine.BID_PASS)
	eng.submit_bid(0, GameEngine.BID_PASS)
	eng.submit_trump(0, Card.Suit.DIAMOND, Card.RANK_K)
	var bar: MobileTopBar = table._info.mobile_bar()
	var flying: CardWidget = table._trump_reveal._card_widget
	print("飞行中 flying.size=", flying.size, " scale=", flying.scale)
	deadline = Time.get_ticks_msec() + 3000
	while table._trump_reveal.active and Time.get_ticks_msec() < deadline:
		await process_frame
	await process_frame
	await process_frame
	print("落位后 slot 子件数=", bar._slot.get_child_count())
	for c in bar._slot.get_children():
		print("  子件 size=", c.size, " min=", c.custom_minimum_size,
			" scale=", c.scale, " is_flying=", c == flying)
	print("flying 引用 size=", flying.size, " min=", flying.custom_minimum_size,
		" parent=", flying.get_parent())
	quit(0)
