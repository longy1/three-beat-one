extends RefCounted
## 组件用例：各可复用 UI 组件的功能与关联（[码4] 组件复用）。
## 组件自带统一尺寸/样式，实例只定位——改组件一处全部生效（规范见 [码3]）。


## 收集卡牌内容层中的全部 Label（视觉子件挂 _content 下：小牌经内容层等比缩放呈现；
## 过滤 queue_free 待删子件——控件不在树中时旧子件当帧仍在 children，重刷后计数才真实）
func _card_labels(w: CardWidget) -> Array:
	var out: Array = []
	for c in w._content.get_children():
		if c is Label and not c.is_queued_for_deletion():
			out.append(c)
	return out


## CardWidget：正面角标/花色、红黑着色、牌背、翻面
func test_card_widget_face(test) -> void:
	var spade_k := CardWidget.create(Card.new(Card.Suit.SPADE, Card.RANK_K), true)
	var texts: Array[String] = []
	for c in _card_labels(spade_k):
		texts.append(c.text)
	test.check("K" in texts and "♠" in texts, "角标点数/花色分行显示（各行居中同轴）")
	test.check(texts.count("♠") >= 2, "花色至少两处（角标 + 中央；角标含左上/右下镜像两份）")
	# 黑桃着黑色、红桃着红色（label modulate）
	var black_ok := true
	for c in _card_labels(spade_k):
		if c.modulate.r > 0.5:
			black_ok = false
	test.check(black_ok, "黑桃着黑色")
	var heart := CardWidget.create(Card.new(Card.Suit.HEART, Card.RANK_9), true)
	var heart_red := false
	for c in _card_labels(heart):
		if c.modulate.r > 0.5:
			heart_red = true
	test.check(heart_red, "红桃着红色")
	# 大王着红色（约定）
	var big_joker := CardWidget.create(Card.new(Card.Suit.JOKER, Card.RANK_BIG_JOKER), true)
	var joker_red := false
	for c in _card_labels(big_joker):
		if c.modulate.r > 0.5:
			joker_red = true
	test.check(joker_red, "大王着红色")


## CardWidget：牌背（程序化花背纹样，无文字标记）与空牌安全渲染
func test_card_widget_back(test) -> void:
	var w := CardWidget.create(Card.new(Card.Suit.SPADE, Card.RANK_A), false)
	var has_pattern := false
	var has_text := false
	for c in w._content.get_children():
		if c is CardWidget.CardBackPattern:
			has_pattern = true
		if c is Label and c.text != "":
			has_text = true
	test.check(has_pattern, "牌背为程序化纹样（CardBackPattern）")
	test.check(not has_text, "牌背无文字标记（旧版「哈」字已移除）")
	var hidden := CardWidget.create(null, false)  # card=null 也走背面
	var hidden_ok := hidden.get_child_count() > 0
	test.check(hidden_ok, "null 牌安全渲染背面")


## CardWidget 小牌 = 整卡等比缩放（用户定夺：图像式缩小，不按档位重建小字体）——
## 内部恒按 SIZE_NORMAL 基准布局（字号单一常量），内容层整体等比缩放呈现
func test_card_widget_small_uniform_scale(test) -> void:
	# BAR 档（36×50）：纵横比与 NORMAL 完全一致 → 恰好 0.5 等比、零留边
	var bar := CardWidget.create_sized(Card.new(Card.Suit.HEART, Card.RANK_9), true, CardWidget.SIZE_BAR)
	test.eq(bar._content.scale, Vector2(0.5, 0.5), "BAR 小牌内容层等比缩放 0.5")
	test.eq(bar._content.position, Vector2.ZERO, "BAR 等比恰合槽位（无留边）")
	# SMALL 档（52×76）：两轴同值等比（min 拟合），垂直居中留边
	var small := CardWidget.create_sized(Card.new(Card.Suit.HEART, Card.RANK_9), true, CardWidget.SIZE_SMALL)
	var s: float = CardWidget.SIZE_SMALL.x / CardWidget.SIZE_NORMAL.x
	test.check(small._content.scale.is_equal_approx(Vector2(s, s)), "SMALL 内容层两轴同值等比（min 拟合）")
	test.check(small._content.position.y > 0.0, "SMALL 等比后垂直居中留边")
	# 内部恒 NORMAL 基准字号（无小字体重建——角标 15 / 中央 26）
	var corner_font := 0
	var center_font := 0
	for c in _card_labels(bar):
		if c.text == "9":
			corner_font = c.get_theme_font_size("font_size")
		if c.text == "♥" and c.get_theme_font_size("font_size") == CardWidget.CENTER_FONT:
			center_font = c.get_theme_font_size("font_size")
	test.eq(corner_font, CardWidget.CORNER_FONT, "小牌角标字号 = NORMAL 基准（无档位小字体）")
	test.eq(center_font, CardWidget.CENTER_FONT, "小牌中央字号 = NORMAL 基准")
	# 手牌档（96×134 > NORMAL）：原生铺满不缩放（字体清晰优先，不放大插值）
	var hand := CardWidget.create_sized(Card.new(Card.Suit.HEART, Card.RANK_9), true, Vector2(96, 134))
	test.eq(hand._content.scale, Vector2.ONE, "大于基准走原生布局（不放大插值）")
	test.eq(hand._content.size, Vector2(96, 134), "原生布局内容层铺满显示尺寸")


## CardWidget 角标 chip（corner_chip，手机版顶栏主牌位专用）：仅展示牌面左上方的
## 角标内容——点数+花色两行（版式沿用角标口径：点数上/花色下、共用竖直中轴、
## 各居其半区水平居中），边框维持圆角方框；王无花色 → 单行点数字符居中；
## 内容层按显示尺寸原生铺排（不走整卡等比缩放——小槽整卡缩放的角标字太小）
func test_card_widget_corner_chip(test) -> void:
	var bar := CardWidget.create_sized(Card.new(Card.Suit.HEART, Card.RANK_9), true, CardWidget.SIZE_BAR)
	bar.corner_chip = true
	test.eq(bar._content.scale, Vector2.ONE, "chip 内容层原生铺排（不走整卡等比缩放）")
	var labels := _card_labels(bar)
	test.eq(labels.size(), 2, "chip 仅点数/花色两行（无中央花色与右下镜像）")
	var texts: Array[String] = []
	for c in labels:
		texts.append(c.text)
	test.check(texts == ["9", "♥"], "chip 两行 = 点数上/花色下（角标同序）")
	test.eq(labels[0].get_theme_font_size("font_size"), CardWidget.CORNER_FONT, "chip 沿用角标字号")
	test.eq(labels[0].size, Vector2(CardWidget.SIZE_BAR.x, CardWidget.SIZE_BAR.y / 2.0), "点数行占上半区")
	test.eq(labels[1].position, Vector2(0, CardWidget.SIZE_BAR.y / 2.0), "花色行占下半区（共用中轴）")
	# 王无花色角标 → 单行「大王」居中（沿用点数字符与红黑着色）
	var joker := CardWidget.create_sized(Card.new(Card.Suit.JOKER, Card.RANK_BIG_JOKER), true, CardWidget.SIZE_BAR)
	joker.corner_chip = true
	var joker_labels := _card_labels(joker)
	test.eq(joker_labels.size(), 1, "王 chip 仅单行")
	test.eq(joker_labels[0].text, "大王", "王 chip 展示点数字符")
	test.check(joker_labels[0].modulate.r > 0.5, "王 chip 着色沿用红黑约定（大王红）")
	# 牌背/占位不适用 chip 口径（未叫主占位态整卡背面照旧）
	var back := CardWidget.create_sized(Card.new(Card.Suit.SPADE, Card.RANK_A), false, CardWidget.SIZE_BAR)
	back.corner_chip = true
	var has_pattern := false
	for c in back._content.get_children():
		if c is CardWidget.CardBackPattern:
			has_pattern = true
	test.check(has_pattern, "牌背不受 chip 口径影响（占位态照旧）")


## HandArea：条带命中——每张牌只有露出的条带可点（各框末张整张）
## 回归（用户报告）：旧实现点击/拖动按整张 72px 矩形取「最左包含」的牌，
## 重叠区会隔张选中（点到牌 i 的可见区实际选中它下面两张的 i-2）
func test_hand_area_hit_strips(test) -> void:
	var area := HandArea.new()
	area.size = Vector2(400, 118)
	var hand := [
		Card.new(Card.Suit.SPADE, Card.RANK_8),
		Card.new(Card.Suit.SPADE, Card.RANK_7),
		Card.new(Card.Suit.SPADE, Card.RANK_5),
	]
	area.render(hand, null)
	# 单组 3 张布局：x0 = (400 − (72 + 2×24 + 20)) / 2 + 10(pad) = 140，步距 24 → 140/164/188
	test.eq(area._hit_card_at(Vector2(141, 60)), hand[0], "露出的条带命中自身（8♠）")
	test.eq(area._hit_card_at(Vector2(170, 60)), hand[1], "重叠区命中上层可见牌（7♠，旧实现误中 5♠）")
	test.eq(area._hit_card_at(Vector2(200, 60)), hand[2], "5♠ 条带命中自身")
	test.eq(area._hit_card_at(Vector2(249, 60)), hand[2], "末张无遮挡，整张可点")
	test.check(area._hit_card_at(Vector2(139, 60)) == null, "条带之外（框内留空）不命中")
	test.check(area._hit_card_at(Vector2(141, 8)) == null, "牌面上缘之外不命中")


## SeatPanel：统一尺寸、信息更新、悬停信号携带座位号
func test_seat_panel_component(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var panel: SeatPanel = load("res://scene/table/seat_panel.tscn").instantiate()
	tree.root.add_child(panel)
	await tree.process_frame
	# 组件自带统一尺寸（规范：实例只定位）
	test.eq(panel.custom_minimum_size, Vector2(180, 100), "组件自带 180×100")
	panel.setup(3)
	panel.set_info("丁（电脑）", "17 张", "叫 135")
	test.eq(panel.get_node("VBox/NameLabel").text, "丁（电脑）", "姓名更新")
	test.eq(panel.get_node("VBox/CountLabel").text, "17 张", "牌数更新")
	test.eq(panel.get_node("VBox/StatusLabel").text, "叫 135", "状态更新")
	# 行动指示：淡金色边框（不改透明度）
	panel.set_highlight(true)
	var hl: StyleBox = panel.get_theme_stylebox("panel")
	test.check(hl is StyleBoxFlat and (hl as StyleBoxFlat).border_color.r > 0.9
		and (hl as StyleBoxFlat).border_width_left >= 2, "高亮 = 淡金边框")
	test.check(panel.modulate == Color.WHITE, "高亮不改变透明度")
	panel.set_highlight(false)
	var normal: StyleBox = panel.get_theme_stylebox("panel")
	test.check(normal is StyleBoxFlat and (normal as StyleBoxFlat).border_width_left < 2, "非高亮恢复常规边")
	panel.queue_free()
	await tree.process_frame


## InfoSidebar：统计行（含灰显）、局面、主牌展示、菜单信号
func test_info_sidebar_component(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var sb: InfoSidebar = load("res://scene/table/info_sidebar.tscn").instantiate()
	tree.root.add_child(sb)
	await tree.process_frame
	sb.update_stats("主 3 ｜ 副 ♥2 ♣1", [["5×1", true], ["大王×0", false]])
	test.eq(sb.get_node("VBox/MainLabel").text, "主 3 ｜ 副 ♥2 ♣1", "主副行更新")
	var grid: GridContainer = sb.get_node("VBox/RankGrid")
	test.eq(grid.get_child_count(), 2, "点数行数")
	test.check(grid.get_child(0).modulate.a > 0.9, "有牌行正常显示")
	test.check(grid.get_child(1).modulate.a < 0.6, "无牌行灰显")
	sb.set_state("闲家捉分 45", "累计：甲 +3")
	test.eq(sb.get_node("VBox/CapturedLabel").text, "闲家捉分 45", "捉分行")
	test.eq(sb.get_node("VBox/CumulativeLabel").text, "累计：甲 +3", "累计行")
	# 主牌展示：未叫主态 → 无字牌背微透明+问号（无哈字）；叫主后 → 正 R 牌面
	sb.set_trump(null)
	var stack: VBoxContainer = sb.get_node("VBox/TrumpRow/TrumpStack")
	test.check("未叫主" in stack.get_node("TrumpStateLabel").text, "未叫主注字")
	var slot: Control = stack.get_node("TrumpSlot")
	var has_back := false
	var has_question := false
	var has_ha_mark := false
	for c in slot.get_children():
		if c is CardWidget and c.card == null:
			has_back = true
		if c is Label:
			if c.text == "?":
				has_question = true
			if c.text == "哈":
				has_ha_mark = true
	test.check(has_back, "未叫主显示无字牌背")
	test.check(has_question and not has_ha_mark, "问号展示且无哈字")
	test.check(has_question and has_back and slot.get_child_count() >= 2, "问号叠于牌背")
	sb.set_trump(Card.new(Card.Suit.SPADE, Card.RANK_9))
	var has_trump := false
	for c in slot.get_children():
		if c is CardWidget and c.card != null and c.card.rank == Card.RANK_9:
			has_trump = true
	test.check(has_trump, "叫主后显示正 R 牌面")
	# 菜单信号
	var menu_pressed := [false]
	sb.menu_pressed.connect(func(): menu_pressed[0] = true)
	sb.get_node("VBox/MenuButton").pressed.emit()
	test.check(menu_pressed[0], "主菜单信号转发")
	sb.queue_free()
	await tree.process_frame


## UiStyle：按钮四向内边距 = 字号/2（半字号留空规范）
func test_ui_style_button_padding(test) -> void:
	var b := Button.new()
	b.add_theme_font_size_override("font_size", 18)
	UiStyle.pad_button(b)
	var sb: StyleBox = b.get_theme_stylebox("normal")
	test.eq(sb.content_margin_left, 9.0, "左留空 = 半字号")
	test.eq(sb.content_margin_top, 9.0, "上留空 = 半字号")
	test.eq(sb.content_margin_right, 9.0, "右留空 = 半字号")
	test.eq(sb.content_margin_bottom, 9.0, "下留空 = 半字号")
	b.free()


## 程序化绘制组件：设置尺寸后绘制流程不崩
func test_drawn_components(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var crown := CrownBadge.new()
	crown.size = Vector2(24, 18)
	tree.root.add_child(crown)
	var frame := DashedRoundedFrame.new()
	frame.size = Vector2(100, 80)
	tree.root.add_child(frame)
	var tiny := DashedRoundedFrame.new()
	tiny.size = Vector2(4, 4)  # 小于 2× 圆角半径，_draw 早退分支
	tree.root.add_child(tiny)
	await tree.process_frame
	test.eq(crown.size, Vector2(24, 18), "皇冠尺寸")
	test.check(frame.corner_radius > 0, "虚线框圆角参数")
	crown.queue_free()
	frame.queue_free()
	tiny.queue_free()
	await tree.process_frame


## 关联：牌桌控制器中三块 SeatPanel 实例的座位号注入正确
func test_table_seat_wiring(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var table = load("res://scene/table/game_table.tscn").instantiate()
	tree.root.add_child(table)
	await tree.process_frame
	await tree.process_frame
	test.eq(table.get_node("SeatTop").seat, 2, "丙 = 2")
	test.eq(table.get_node("SeatLeft").seat, 3, "丁 = 3")
	test.eq(table.get_node("SeatRight").seat, 1, "乙 = 1")
	table.queue_free()
	await tree.process_frame


## VoidStamp：【无主】印章默认隐藏，set_void_trump 点亮；SeatPanel 集成锚定右下角
## 回归（用户报告）：印章曾是 PanelContainer 直接子件，容器整面填充布局
## 会把 position 重置回内容区原点——印章被拽到左上角压住姓名。修复用 top_level 脱离布局树
func test_void_stamp_component(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var panel: SeatPanel = load("res://scene/table/seat_panel.tscn").instantiate()
	tree.root.add_child(panel)
	await tree.process_frame
	var stamp: VoidStamp = panel.get_node("VoidStamp")
	test.check(stamp != null, "面板自带无主印章子节点")
	test.check(not stamp.visible, "印章默认隐藏")
	test.check(stamp.top_level, "印章 top_level 脱离容器布局树（回归：曾遭 PanelContainer 整面布局拽位）")
	panel.set_info("丁（电脑）", "3 张", "")
	panel.set_void_trump(true)
	test.check(stamp.visible, "公示后印章显示")
	await tree.process_frame
	await tree.process_frame  # 容器排序后再断言（布局曾把印章拽回左上角）
	var expected: Vector2 = panel.global_position + panel.size \
		- VoidStamp.STAMP_SIZE - Vector2(SeatPanel.STAMP_MARGIN, SeatPanel.STAMP_MARGIN)
	test.check(stamp.position.distance_to(expected) < 4.0,
		"印章锚定面板右下角（期望 %s，实际 %s）" % [expected, stamp.position])
	panel.queue_free()
	# 独立实例绘制不崩（headless 下 _draw 早退/正常均不得报错）
	var solo := VoidStamp.new()
	tree.root.add_child(solo)
	await tree.process_frame
	solo.visible = true
	await tree.process_frame
	test.check(solo.visible, "独立印章可显示")
	solo.queue_free()


## HandArea：同模式连续轮次保留选择、模式切换清空、consume_selected 移除已打出
func test_hand_area_selection_retention(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var ha := HandArea.new()
	tree.root.add_child(ha)
	ha.size = Vector2(1000, 160)
	await tree.process_frame
	var hand := [Card.new(Card.Suit.SPADE, Card.RANK_A, 0), Card.new(Card.Suit.HEART, Card.RANK_7, 0), Card.new(Card.Suit.CLUB, Card.RANK_8, 0)]
	var trump_info := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	ha.render(hand, trump_info)
	await tree.process_frame
	ha.begin_select("play")
	ha._toggle_select(hand[0])
	ha._toggle_select(hand[1])
	test.eq(ha.selected.size(), 2, "选中 2 张")
	ha.begin_select("play")  # 新一轮同模式：不重置（选牌跨轮保留需求）
	test.eq(ha.selected.size(), 2, "同模式续轮保留选择")
	ha.consume_selected([hand[0]])  # 打出 ♠A
	test.eq(ha.selected.size(), 1, "已打出的牌从选择移除")
	test.check(ha.selected.has(hand[1]), "未打出的选择保留")
	ha.begin_select("discard")  # 模式切换：清空
	test.eq(ha.selected.size(), 0, "切换模式清空选择")
	ha.queue_free()


## HandArea：编程式 select_cards（扣底 8 张封顶）——底牌入手即选中的组件基础
func test_hand_area_select_cards_cap(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var ha := HandArea.new()
	tree.root.add_child(ha)
	ha.size = Vector2(1100, 160)
	await tree.process_frame
	var hand: Array = []
	for r in [Card.RANK_5, Card.RANK_7, Card.RANK_8, Card.RANK_9, Card.RANK_10, Card.RANK_J, Card.RANK_Q, Card.RANK_K, Card.RANK_A]:
		hand.append(Card.new(Card.Suit.HEART, r, 0))
	hand.append(Card.new(Card.Suit.CLUB, Card.RANK_5, 0))
	ha.render(hand, null)
	await tree.process_frame
	ha.begin_select("discard")
	ha.select_cards(hand.slice(0, 9))  # 传 9 张，封顶 8
	test.eq(ha.selected.size(), 8, "扣底模式选牌封顶 8 张")
	ha.begin_select("play")
	ha.select_cards(hand)
	test.eq(ha.selected.size(), 10, "出牌模式无封顶")
	ha.queue_free()


## HandArea：主牌区牌力并列的副 R 按花色分组相邻（♠→♥→♣→♦）
func test_hand_area_trump_side_suit_grouping(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var ha := HandArea.new()
	tree.root.add_child(ha)
	ha.size = Vector2(1100, 160)
	await tree.process_frame
	var trump_info := TrumpInfo.new(Card.Suit.SPADE, Card.RANK_9)
	var hand := [
		Card.new(Card.Suit.JOKER, Card.RANK_BIG_JOKER, 0), Card.new(Card.Suit.JOKER, Card.RANK_SMALL_JOKER, 0),
		Card.new(Card.Suit.SPADE, Card.RANK_9, 0),
		Card.new(Card.Suit.DIAMOND, Card.RANK_9, 1), Card.new(Card.Suit.CLUB, Card.RANK_9, 0),
		Card.new(Card.Suit.HEART, Card.RANK_9, 1), Card.new(Card.Suit.CLUB, Card.RANK_9, 1),
		Card.new(Card.Suit.HEART, Card.RANK_9, 0), Card.new(Card.Suit.DIAMOND, Card.RANK_9, 0),
		Card.new(Card.Suit.SPADE, Card.RANK_2, 0),
	]
	ha.render(hand, trump_info)
	await tree.process_frame
	var labels: Array[String] = []
	for c in ha.get_children():
		if c is CardWidget and not c.is_queued_for_deletion():
			labels.append(c.card.label())
	test.eq(labels, ["大王", "小王", "♠9", "♥9", "♥9", "♣9", "♣9", "♦9", "♦9", "♠2"],
		"副R 同花色相邻（♥♥♣♣♦♦），正R/正2 按牌力各归其位")
	ha.queue_free()


## 回归（用户报告「牌不在手中」整局卡死）：快速出牌+马上连打的渲染
## 竞争可在 selected 留下已打出牌的陈旧引用，此后所有提交都被引擎 NOT_IN_HAND 拒绝。
## 修复：render 以当前权威手牌为准自动剪除陈旧引用（结构性自愈，不依赖复现竞态）
func test_hand_area_render_prunes_stale_selection(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var ha := HandArea.new()
	tree.root.add_child(ha)
	ha.size = Vector2(1000, 160)
	await tree.process_frame
	var kept := Card.new(Card.Suit.HEART, Card.RANK_7, 0)   # 仍在手
	var played := Card.new(Card.Suit.SPADE, Card.RANK_A, 0)  # 已打出（引擎已移出）
	var hand := [kept, played]
	ha.render(hand, null)
	await tree.process_frame
	ha.begin_select("play")
	ha._toggle_select(kept)
	ha._toggle_select(played)
	test.eq(ha.selected.size(), 2, "两张均选中（含即将打出的牌）")
	# 引擎侧 ♠A 已被移出手牌 → 新一帧渲染以权威手牌为准
	hand.erase(played)
	ha.render(hand, null)
	await tree.process_frame
	test.eq(ha.selected.size(), 1, "陈旧引用（已打出的牌）被渲染剪除")
	test.check(ha.selected.has(kept), "保留仍在手中的选中")
	ha.queue_free()


## AppSettings 持久化往返（重定向临时文件，不触真实用户设置）
func test_app_settings_roundtrip(test) -> void:
	var path := "user://test_app_settings.cfg"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var prev_path: String = AppSettings.cfg_path
	AppSettings.cfg_path = path
	AppSettings.main_side = AppSettings.MainSide.LEFT
	AppSettings.sort_order = AppSettings.SortOrder.BIG_FIRST
	AppSettings.save_settings()
	AppSettings.main_side = AppSettings.MainSide.RIGHT
	AppSettings.sort_order = AppSettings.SortOrder.SMALL_FIRST
	AppSettings.load_settings()
	test.eq(int(AppSettings.main_side), int(AppSettings.MainSide.LEFT), "持久化往返：主牌框位置")
	test.eq(int(AppSettings.sort_order), int(AppSettings.SortOrder.BIG_FIRST), "持久化往返：排序方向")
	AppSettings.cfg_path = prev_path
	AppSettings.main_side = AppSettings.MainSide.LEFT
	AppSettings.sort_order = AppSettings.SortOrder.BIG_FIRST
	DirAccess.remove_absolute(path)


## TableLayoutProfile（布局档案）：桌面档案 capture 自场景现值（tscn 与组件类常量
## 即事实源——桌面数值不在代码第二处复写）；手机档案字段与 MobileLayout 常量一致
func test_layout_profile_capture_and_mobile(test) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var table = load("res://scene/table/game_table.tscn").instantiate()
	tree.root.add_child(table)
	await tree.process_frame
	var p: TableLayoutProfile = table._desktop_profile
	test.eq(p.bottom_offsets, Vector4(12.0, -230.0, -220.0, -14.0), "桌面底部区偏移捕获自场景")
	test.eq(Vector2(p.hint_offset_top, p.hint_offset_bottom), Vector2(54.0, 80.0), "桌面提示行偏移捕获")
	test.eq(Vector2(p.hand_offset_top, p.hand_offset_bottom), Vector2(86.0, -12.0), "桌面手牌区偏移捕获")
	test.eq(p.action_bar_offset_bottom, 48.0, "桌面按钮条底缘捕获")
	test.eq(p.void_stamp_offsets, Vector4(958.0, -232.0, 1014.0, -176.0), "桌面无主印章位捕获")
	test.eq(p.entry_history_offs, Vector4(12.0, -196.0, 58.0, -166.0), "桌面「历史」按钮位捕获")
	test.eq(p.entry_bottom_offs, Vector4(66.0, -196.0, 118.0, -166.0), "桌面「牌堆」按钮位捕获")
	test.eq(p.result_anchor, UiStyle.MAIN_TABLE_CENTER, "桌面结算面板锚捕获")
	test.eq(p.table_center, UiStyle.MAIN_TABLE_CENTER, "桌面居中锚")
	test.check(p.trick_anchors == table.TRICK_ANCHORS, "桌面出牌锚点捕获")
	test.check(p.bubble_anchors == BidBubbles.ANCHORS, "气泡锚点桌面缺省")
	test.eq(p.crown_human_target, CrownAnimator.CROWN_HUMAN_TARGET, "皇冠人类落点桌面缺省")
	test.eq(p.button_min, Vector2(120.0, 44.0), "按钮尺寸桌面缺省")
	test.eq(p.entry_button_font, 14, "入口按钮字号桌面缺省")
	test.eq(p.result_button_font, 0, "结算按钮字号桌面=主题默认不覆盖")
	test.eq(p.hand_card_size, CardWidget.SIZE_NORMAL, "手牌卡尺寸桌面缺省")
	# 手机档案 = MobileLayout 常量组逐项一致（单一事实源）
	var m := TableLayoutProfile.mobile()
	test.eq(m.table_center, UiStyle.SCREEN_CENTER, "手机居中锚=屏幕正中")
	test.eq(m.hand_card_size, MobileLayout.HAND_CARD_SIZE, "手机手牌卡尺寸")
	test.eq(Vector2(m.spacing_max, m.spacing_min), Vector2(MobileLayout.SPACING_MAX, MobileLayout.SPACING_MIN), "手机步距")
	test.eq(m.bubble_max_size, MobileLayout.BUBBLE_MAX_SIZE, "手机气泡上限")
	test.eq(m.crown_human_target, MobileLayout.CROWN_HUMAN_TARGET, "手机皇冠落点")
	test.eq(m.entry_history_offs, MobileLayout.ENTRY_HISTORY_OFFS, "手机「历史」按钮位")
	test.eq(m.void_stamp_offsets, Vector4(MobileLayout.VOID_STAMP_LEFT, MobileLayout.VOID_STAMP_TOP,
		MobileLayout.VOID_STAMP_RIGHT, MobileLayout.VOID_STAMP_BOTTOM), "手机无主印章位")
	test.check(m.trick_anchors == MobileLayout.TRICK_ANCHORS, "手机出牌锚点组")
	test.check(m.seat_anchors == MobileLayout.SEAT_ANCHORS, "手机座位锚点组")
	test.check(m.bubble_anchors == MobileLayout.BUBBLE_ANCHORS, "手机气泡锚点组")
	test.eq(m.button_min, Vector2(225.0, 78.0), "手机操作按钮 1.5×（UiStyle.BUTTON_SCALE）")
	test.eq(m.entry_button_font, 21, "手机入口按钮字号 1.5×")
	test.eq(m.result_button_font, 24, "手机结算按钮字号 1.5×")
	table.queue_free()
	await tree.process_frame
