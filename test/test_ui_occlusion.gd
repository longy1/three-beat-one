extends UiTestBase
## UI 遮挡冲突回归套件（桌面 + 手机全量矩阵；**任何 UI 调整必跑**——run_affected.sh
## 已把表现层文件映射到本套件，作为规范维护）。三层检查：
## 1. z 阶梯锁定：全桌绘制层级逐元素断言（game_table.gd「层级约定」注释 = 单一
##    事实源），同 z 元素加锁树序（中央牌堆 < 叫主面板）；
## 2. 同屏相对遮挡：按对局阶段断言「谁必须盖住谁」（z 或树序）与「谁不许相交」
##    （矩形空间冲突），桌面/手机双口径各跑完整阶段链（发牌→拍卖→叫主面板→
##    揭主同屏→扣底稳定→出牌→结算）；
## 3. 输入遮挡扫描：人类待操作的每类时刻，扫描可见的全屏 STOP 滤镜控件（遮罩
##    残留类 bug 的通用形态），并对关键可点控件做命中测试（顶命中 = 目标控件）。
## 布局/层级调整后本套件红：先改本套件预期（连同层级约定注释与 ui-mockup 视觉稿）
## 再动实现——本套件就是「层级约定注释」的机器守护形态。


## ── 检查基建 ──────────────────────────────────────────────

## 有效 z（z_as_relative 链上累加；绝对 z 截断继承）
func _eff_z(c: CanvasItem) -> int:
	var chain := []
	var cur: CanvasItem = c
	while cur != null:
		chain.push_front(cur)
		cur = cur.get_parent() as CanvasItem
	var z := 0
	var abs_set := false
	for item in chain:
		if item.z_as_relative and not abs_set:
			z += item.z_index
		else:
			z = item.z_index
			abs_set = true
	return z


## 先序遍历 = 同 z 内的绘制次序（父先子后、兄弟按 child index）
func _draw_order(root: Control) -> Array:
	var out := []
	var stack := [root]
	while not stack.is_empty():
		var c: Control = stack.pop_back()
		out.append(c)
		var kids := c.get_children()
		kids.reverse()
		for k in kids:
			if k is Control:
				stack.push_back(k)
	return out


## 命中测试：point 处的顶命中控件（有效 z 高者在上；同 z 后绘在上；
## 只认可见且滤镜非 IGNORE 的控件）
func _topmost_at(root: Control, point: Vector2) -> Control:
	var best: Control = null
	var best_z := -2147483647
	var best_idx := -1
	var order := _draw_order(root)
	for i in order.size():
		var c: Control = order[i]
		if not c.is_visible_in_tree() or c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if not c.get_global_rect().has_point(point):
			continue
		var z := _eff_z(c)
		if z > best_z or (z == best_z and i > best_idx):
			best = c
			best_z = z
			best_idx = i
	return best


## 可见的全屏 STOP 滤镜控件名（遮罩残留类 bug 的通用形态；root 自身除外）
func _fullscreen_stops(root: Control) -> Array:
	var out := []
	var area: Rect2 = root.get_global_rect()
	for c in _draw_order(root):
		# Background（牌桌底色）为全屏 STOP 属设计：树序最底、不遮任何内容，排除
		if c == root or not (c is Control) or String(c.name) == "Background":
			continue
		if not c.is_visible_in_tree() or c.mouse_filter != Control.MOUSE_FILTER_STOP:
			continue
		var inter: Rect2 = c.get_global_rect().intersection(area)
		if inter.get_area() > 0.0 and inter.get_area() >= area.get_area() * 0.9:
			out.append(String(c.name))
	return out


func _wait_deal_done(table, timeout_ms := 8000) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var deadline := Time.get_ticks_msec() + timeout_ms
	while table._deal_active and Time.get_ticks_msec() < deadline:
		await tree.process_frame


## ── 用例 1：SeatPanel 无主印章（z=5 档）──────────────────────

func test_void_stamp_ladder(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var panel: SeatPanel = load("res://scene/table/seat_panel.tscn").instantiate()
	tree.root.add_child(panel)
	await tree.process_frame
	panel.setup(1)
	panel.set_void_trump(true)
	await tree.process_frame
	# 印章压在座位面板内容之上（z=5），低于历史/牌堆弹层（z=10）——层级约定 z=5 档
	test.eq(panel._void_stamp.z_index, 5, "无主印章 z=5（压面板内容、低于弹层）")
	test.check(panel._void_stamp.visible, "无主印章公示后可见")
	panel.queue_free()
	await tree.process_frame


## ── 用例 2：共享弹窗（z=60 档，盖过一切桌面内容）─────────────

func test_overlay_dialogs_ladder(test) -> void:
	var table = await _spawn_table()
	# 三类共享弹窗（设置/累计分/断线重连）z=60 + 全屏 STOP 遮罩：
	# 须盖过桌面（含中央牌堆 z=0、弹层 z=10）——顶命中落在弹窗面板上
	SettingsDialog.create(table, Callable())
	var scores := ScoresDialog.create(table, [], "", "", Callable())
	ReconnectOverlay.create(table, Callable(), Callable())
	await tree_pause()
	var center: Vector2 = UiStyle.table_center(table) * table.size
	test.eq(_eff_z(scores), 60, "共享弹窗 z=60")
	for name in ["SettingsDialogDim", "ScoresDialogDim", "ReconnectDim"]:
		var dim = table.get_node_or_null(name)
		test.check(dim != null and dim.visible and dim.mouse_filter == Control.MOUSE_FILTER_STOP,
			"弹窗遮罩 %s 可见且全屏 STOP" % name)
	var top := _topmost_at(table, center)
	test.check(top != null and top != table and not String(top.name).begins_with("Bottom"),
		"牌桌中心顶命中 = 弹窗（后开者在上，不落回桌面）")
	test.check(_fullscreen_stops(table).size() >= 3, "三个弹窗遮罩都在全屏 STOP 名单")
	for name in ["SettingsDialogDim", "SettingsDialog", "ScoresDialogDim", "ScoresDialog",
			"ReconnectDim", "ReconnectOverlay"]:
		var n = table.get_node_or_null(name)
		if n != null:
			n.queue_free()
	await _release_table(table)


## ── 用例 3/4：全阶段遮挡矩阵（桌面 / 手机）───────────────────

func test_occlusion_matrix_desktop(test) -> void:
	var table = await _spawn_table()
	await _run_matrix(test, table, false)


func test_occlusion_matrix_mobile(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var table = await _spawn_table()
	AppSettings.mobile_ui = true  # spawn 后覆写（_spawn_table 强制桌面口径防污染）
	table._apply_layout_mode()
	await tree.process_frame
	await _run_matrix(test, table, true)


func _run_matrix(test, table, mobile: bool) -> void:
	var eng: GameEngine = table.engine
	# 先等 _ready 自开局动画彻底结束：其协程与新动画共用 active 标志——未走完就
	# 重播会双重驱动，且旧协程结束时的守卫清场会误删新牌堆（测试须遵守控制器
	# 同款纪律：动画未完不重播）
	await _wait_deal_done(table)
	# 庄家=3 → 首叫轮 = 0（人类，auction.begin 按 (dealer+1)%4 轮转）：拍卖期
	# 无任何 AI 计时器可串场，阶段推进完全确定；底叫 130 已挂庄家 3 名下
	_deal(eng, 3)
	# 注入发牌只重置引擎、不重播动画——显式按当前 UI 分支重播（牌堆锚点：
	# 桌面=十字中心/手机=正中）；动画期 auction 表态挂起（_deal_active），人类
	# 首叫悬至动画结束——恰为 P2 的拍卖期静态
	table._deal_animator.speed = 10.0
	table._start_deal_animation()

	# P1 发牌中：中央牌堆（z=0）在场，动画牌容器（z=42）压住牌堆
	var tree: SceneTree = Engine.get_main_loop()
	var deadline := Time.get_ticks_msec() + 8000
	while (table._deal_animator._deck_stack == null
			or table._deal_animator._clump_holder == null) \
			and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	var deck: Control = table._deal_animator._deck_stack
	var clump: Control = table._deal_animator._clump_holder
	test.check(deck != null and clump != null, "P1 发牌中：牌堆与动画牌容器在场")
	if deck != null and clump != null:
		test.eq(_eff_z(deck), 0, "P1 牌堆 z=0（只比桌面高一层）")
		test.eq(_eff_z(clump), 42, "P1 动画牌 z=42（压住牌堆与一切桌面内容）")
		# 底层牌心锚定居中锚（桌面 = 十字中心 / 手机 = 屏幕正中）
		var anchor: Vector2 = UiStyle.table_center(table) * table.size
		test.check((deck.position + deck.bottom_center()).distance_to(anchor) < 0.5,
			"P1 牌堆底层牌心钉在居中锚")
	await _wait_deal_done(table)

	# P2 拍卖期（牌堆薄摞在场，人类首叫待表态）：叫分文本 z=1 / 叫分气泡 z=4
	# 都须浮于牌堆 z=0 之上
	await tree_pause()
	deck = table._deal_animator._deck_stack
	test.check(deck != null, "P2 拍卖期牌堆在场（底牌厚度薄摞）")
	var bid_center: Label = table.bid_center_label
	if mobile:
		test.check(not bid_center.is_visible_in_tree(),
			"P2 手机分支无中央叫分文本（顶栏 bar 承担）")
	else:
		test.check(bid_center.is_visible_in_tree() and bid_center.text != "",
			"P2 中央叫分文本可见且有内容")
		test.eq(_eff_z(bid_center), 1, "P2 叫分文本 z=1（拍卖期与牌堆同屏须浮于其上）")
	var bubble_ok := false
	for seat in 4:
		var b: Control = table.get_node_or_null("BidBubble%d" % seat)
		if b != null and b.is_visible_in_tree() and _eff_z(b) == 4:
			bubble_ok = true
	test.check(bubble_ok, "P2 底叫气泡可见且 z=4（浮于牌堆/叫分文本之上）")
	test.check(_fullscreen_stops(table).is_empty(),
		"P2 人类待叫分：无全屏 STOP 遮挡")

	# P3 人类 135 成庄（四连提交同帧完成，AI 计时器来不及插队）→ 叫主面板（花色 + 点数
	# 同屏 + 确认键；牌堆在场）：同 z=0 凭树序压住牌堆——按钮命中不被牌堆吃掉；
	# 面板须落在中央空白带内（不压座位面板、不压手牌牌面：选花色/点数要看手牌）
	eng.submit_bid(0, 135)
	eng.submit_bid(1, GameEngine.BID_PASS)
	eng.submit_bid(2, GameEngine.BID_PASS)
	eng.submit_bid(3, GameEngine.BID_PASS)
	await tree_pause()
	test.eq(eng.banker_seat, 0, "P3 人类 135 成庄（散落 AI 叫分未串场）")
	var picker: PanelContainer = table.get_node_or_null("TrumpRankPicker")
	test.check(picker != null and picker.visible, "P3 叫主面板显示")
	if picker != null and picker.visible:
		if deck != null:
			test.check(deck.get_index() < picker.get_index(),
				"P3 牌堆树序低于叫主面板（同 z=0 靠树序，层级抬高会遮按钮——用户报告回归锁）")
		for path in ["VBox/SuitRow/Suit1", "VBox/Grid/Rank10", "VBox/Confirm"]:
			var btn: Button = picker.get_node_or_null(path)
			if btn != null:
				test.check(_topmost_at(table, btn.get_global_rect().get_center()) == btn,
					"P3 %s 顶命中 = 按钮自身" % path)
		var picker_rect: Rect2 = picker.get_global_rect()
		for seat in table.seat_panels:
			var sp: Control = table.seat_panels[seat]
			test.check(not picker_rect.intersects(sp.get_global_rect()),
				"P3 叫主面板不压座位面板 %d（空间冲突锁）" % seat)
		var hand: Control = table.hand_area
		var cards_top: float = hand.get_global_rect().position.y + hand.hand_base_y
		test.check(picker_rect.end.y <= cards_top, "P3 叫主面板不压手牌牌面（空间冲突锁）")
		# 面板横向不越出主牌桌区域（桌面 = 右侧信息栏左缘 0.828 / 手机 = 全屏）
		var right_limit: float = table.size.x * (1.0 if mobile else 0.828)
		test.check(picker_rect.position.x >= 0.0 and picker_rect.end.x <= right_limit,
			"P3 叫主面板横向在主牌桌区域内")
		test.check(_fullscreen_stops(table).is_empty(),
			"P3 人类叫主：无全屏 STOP 遮挡")

	# P4 揭主同屏（最密时刻：揭主飞牌 + 皇冠 + 底牌浮层 + 底牌动画牌 + 余牌堆淡出）
	table._trump_reveal.fly_duration = 1.2  # 拉长飞行观察同屏
	table._deal_animator.speed = 2.0  # 底牌整组渐入 0.15s 仍可取样
	table._submit_human_trump(Card.Suit.SPADE, Card.RANK_9)
	await tree.process_frame
	await tree.process_frame
	test.check(table._trump_reveal.active and table._trump_reveal._card_widget != null
		and _eff_z(table._trump_reveal._card_widget) == 60,
		"P4 揭主飞牌 z=60")
	test.check(table._crown_anim._crown != null and _eff_z(table._crown_anim._crown) == 60,
		"P4 皇冠 z=60")
	var bottom_cards: Control = table.trick_area.get_node_or_null("BottomCards")
	test.check(bottom_cards != null and bottom_cards.is_visible_in_tree()
		and _eff_z(bottom_cards) == 1, "P4 翻底浮层可见且 z=1")
	# 底牌入手直接驱动真实手牌控件（无高 z 换装容器）：树序=最终遮挡关系——
	# 动画中的底牌按最终 x 序后绘于左邻之上（插入途中遮盖即正确）
	clump = table._deal_animator._clump_holder
	test.check(clump == null, "P4 底牌入手无高 z 换装容器（直接驱动真实控件）")
	var kitty_ws: Array = []
	for c in eng.kitty:
		var w: CardWidget = table.hand_area.card_widget(c)
		if w != null:
			kitty_ws.append(w)
	if kitty_ws.size() >= 2:
		kitty_ws.sort_custom(func(a, b): return a.position.x < b.position.x)
		var order := _draw_order(table)
		var ileft: int = order.find(kitty_ws[0])
		var iright: int = order.find(kitty_ws[kitty_ws.size() - 1])
		test.check(ileft != -1 and iright != -1 and ileft < iright,
			"P4 底牌动画牌树序=最终遮挡关系（右牌后绘于上，插入途中即正确）")
	test.check(_eff_z(table._trump_reveal._card_widget) > _eff_z(bottom_cards)
		and _eff_z(table._crown_anim._crown) > _eff_z(bottom_cards),
		"P4 揭主飞牌/皇冠压住翻底浮层（z=60 > z=1）")
	test.check(_topmost_at(table, table._discard_button.get_global_rect().get_center())
		== table._discard_button, "P4 扣底按钮顶命中 = 按钮（揭主飞牌不拦截输入）")

	# P5 扣底稳定期（底牌动画已落选中位）：翻底浮层不压操作条、按钮可命中
	await _wait_deal_done(table, 5000)
	test.check(_topmost_at(table, table._discard_button.get_global_rect().get_center())
		== table._discard_button, "P5 扣底按钮顶命中 = 按钮")
	var action_bar: Control = table.get_node("BottomArea/ActionBar")
	test.check(not bottom_cards.get_global_rect().intersects(action_bar.get_global_rect()),
		"P5 翻底浮层与扣底操作条矩形不相交（空间冲突锁）")
	test.check(_fullscreen_stops(table).is_empty(),
		"P5 人类选扣底：无全屏 STOP 遮挡")

	# P6 出牌期：手牌顶命中 = 卡牌控件；历史弹层（z=10）设计性盖住手牌、关闭即恢复
	eng.submit_discard(eng.banker_seat, AiPolicy.choose_discard(eng.hands[eng.banker_seat], eng.trump))
	deadline = Time.get_ticks_msec() + 5000
	while eng.phase != Phase.TRICKS and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	await tree_pause()
	deadline = Time.get_ticks_msec() + 5000
	while table._deal_animator._deck_stack != null and Time.get_ticks_msec() < deadline:
		await tree.process_frame  # 余牌堆若在场也须淡出（发牌路径结束）
	var positions: Dictionary = table.hand_area.card_positions()
	var card_point: Vector2 = positions.values()[0]
	test.check(_topmost_at(table, card_point) == table.hand_area._widgets[
			table.hand_area._widgets.keys()[0]] or _is_descendant_of(
			_topmost_at(table, card_point), table.hand_area),
		"P6 手牌顶命中落在手牌区（无遮挡拦截）")
	table._piles.history_chip.pressed.emit()  # 真实路径打开历史弹层
	await tree_pause()
	test.check(_eff_z(table._trick_history.popup) == 10
		and _eff_z(table._trick_history.backdrop) == 10, "P6 历史弹层/遮罩 z=10")
	test.check(_topmost_at(table, card_point) == table._trick_history.backdrop,
		"P6 历史打开时全屏遮罩顶命中（设计性盖住手牌）")
	table._trick_history.close()
	await tree_pause()
	test.check(_topmost_at(table, card_point) != table._trick_history.backdrop,
		"P6 历史关闭后手牌恢复顶命中（遮罩无残留）")
	test.check(_fullscreen_stops(table).is_empty(),
		"P6 出牌待操作：无全屏 STOP 遮挡残留")

	# P7 结算期：直驱引擎到终局（AI 座位由控制器计时器代打，人类座位直驱提交）
	deadline = Time.get_ticks_msec() + 30000
	while eng.phase != Phase.SETTLED and Time.get_ticks_msec() < deadline:
		await tree.create_timer(0.05).timeout
		match eng.phase:
			Phase.AUCTION:
				if eng.auction.turn == 0:
					eng.submit_bid(0, AiPolicy.choose_bid(
						eng.hands[0], eng.current_highest_bid(), 0, eng.auction.bids))
			Phase.TRUMP:
				if eng.banker_seat == 0:
					var ch: Dictionary = AiPolicy.choose_trump(eng.hands[0])
					eng.submit_trump(0, ch.suit, ch.rank)
			Phase.DISCARD:
				if eng.banker_seat == 0:
					eng.submit_discard(0, AiPolicy.choose_discard(eng.hands[0], eng.trump))
			Phase.TRICKS:
				if eng.turn_seat == 0:
					eng.submit_play(0, AiPolicy.choose_play(eng, 0))
	test.eq(eng.phase, Phase.SETTLED, "P7 一局完整打完（deadline 内）")
	# 结算面板经 _on_game_over 的末轮停留后弹出（0.01s 计时 + 一帧），须等它落地
	deadline = Time.get_ticks_msec() + 3000
	while not table.result_panel.visible and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	test.check(table.result_panel.visible, "P7 结算面板可见")
	test.check(_topmost_at(table, table.result_next_button.get_global_rect().get_center())
		== table.result_next_button, "P7 「下一局」按钮顶命中 = 按钮")
	test.check(_fullscreen_stops(table).is_empty(),
		"P7 结算：无全屏 STOP 遮挡残留")
	await _release_table(table)


## 命中控件是否为目标区域的后代（卡牌控件结构较深时放宽到「落在手牌区」）
func _is_descendant_of(node: Node, ancestor: Node) -> bool:
	var cur := node
	while cur != null:
		if cur == ancestor:
			return true
		cur = cur.get_parent()
	return false
