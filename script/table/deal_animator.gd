class_name DealAnimator
extends RefCounted
## 发牌动画（表现层，不阻塞对局逻辑）：开局牌桌中央出现斜二测牌堆——顶面是唯一
## 露花纹的牌背（复用牌背花纹子件，与手牌背面同版式），其余视觉层只露沿 45° 斜轴
## 错位的纸边厚度（越深越暗 + 桌面软投影；整副 84 张 [规1] 映射 DECK_VISUAL 层），
## 逐拍一张一张发牌——每拍约 0.15 秒，牌堆自顶端减层（四家各 1 张，最底层贴桌恒定、
## 顶面逐拍下沉；84 张游戏牌按比例映射视觉层数，零头进累加器），自己手牌多
## 一张（在汇聚槽翻正面，自槽位上方约 70% 牌高处下落 + 淡入入场，各拍错峰起跳即
## stagger；按发牌顺序排成紧凑行），各家座位面板的牌数计数经 on_tick 回调同步
## 逐拍增加（无飞行牌）；发完牌堆剩底牌 8 张厚度（[规2]）的薄摞保留在场，至庄家
## 拿到底牌（discard_required）时整体淡出消失（fade_deck，控制器触发；快照恢复
## 无发牌也无牌堆）。全部到齐后从两边往中间收拢到一张，最后展开到真实牌序布局——
## 展开前把牌按目标位 x 升序重排容器子节点（途中牌与牌的遮盖关系与排序后一致），
## 每张以【相同时长】平移至应处位置（目标位取自 HandArea 已渲染的真实卡牌位——
## 控制器先做一次测量渲染并隐藏，动画结束回调里重渲放行；不复制布局数学，
## 单一事实源仍是 HandArea._do_render [码4]）。
## speed 为时长缩放（UI 测试调大以加速）；场景退出/清理时安全早退（[构3.3]）。
## play_cards_entry 为底牌入手入口（最终位原地整组淡入 + 选中态，与发牌逐张
## 下落抓牌区分）。


const TICK := 0.15          ## 发牌节拍：每张约 0.15 秒一张
const ENTRY_DROP := 0.7    ## 入场起点：汇聚槽位上方 70% 牌高
const ENTRY_DUR := 0.13    ## 单张入场时长（下落 + 淡入并行；≤ TICK，落定后下一张才起跳）
const KITTY_FADE_DUR := 0.3  ## 底牌入手时长（最终位原地整组淡入，无下落无错峰）
const CLUMP_DELAY := 0.25  ## 到齐后收拢前的停顿
const COLLAPSE_DUR := 0.4  ## 收拢时长
const EXPAND_DUR := 0.55   ## 展开时长（各牌同长平移，同时起步同时到位）
const DECK_TOTAL := 84     ## 牌堆初始厚度 = 整副牌数（[规1]）
const DECK_KEEP := 8       ## 发完保留的牌堆厚度 = 底牌数（[规2]）
const DECK_VISUAL := 10    ## 视觉层数（斜透视薄摞：顶面 1 层露花纹 + 其余纸边层）
const DECK_KEEP_LAYERS := 2  ## 发完保留的视觉层数（底牌 8 张 ≈ 顶面 + 1 层纸边的薄摞）
const DECK_FADE := 0.4     ## 拿到底牌时余牌堆整体淡出时长

var speed := 1.0  ## 时长缩放（>1 加速；UI 测试与 smoke 用）
var active := false

var _root: Control = null
var _hand_area: HandArea = null
var _deck_stack: DeckStackView = null
var _deck_layers := 0         ## 牌堆当前视觉层数（随发牌递减至 DECK_KEEP_LAYERS）
var _deck_thickness := 0      ## 当前牌堆厚度（游戏牌张数，随发牌递减至 DECK_KEEP）
var _deck_accum := 0.0        ## 逐拍移除的视觉层数累计（游戏牌 → 视觉层换算零头）
var _clump_holder: Control = null  ## 我方牌容器（子节点序即 z 序，展开前重排）
var _clump: Array = []             ## 我方到手牌控件（汇聚/收拢/展开阶段）
var _clump_cards: Array = []       ## 与 _clump 对齐的牌引用（展开目标位对号）
var _clump_slots: Array = []       ## 与 _clump 对齐的汇聚槽全局中心（提前算好）
var _on_done: Callable


## 播放完整发牌动画。前提：控制器已做一次真实渲染（布局就绪）并隐藏真实牌面。
## my_hand 为本地玩家手牌（引擎数组序 = 发牌顺序）；on_tick = 逐拍回调
## （参数 = 已发张数，控制器驱动各家座位面板计数随发牌增长）。
func play(root: Control, hand_area: HandArea, my_hand: Array,
		on_done: Callable, on_tick: Callable = Callable()) -> void:
	clear()
	_root = root
	_hand_area = hand_area
	_on_done = on_done
	active = true
	var tree: SceneTree = root.get_tree()
	# 等测量渲染落地（首帧布局/挂起渲染未就绪时多等几帧）
	var positions: Dictionary = hand_area.card_positions()
	var tries := 0
	while positions.is_empty() and tries < 60 and is_instance_valid(root):
		await tree.process_frame
		positions = hand_area.card_positions()
		tries += 1
	if not _guard():
		return
	# 中央牌堆：斜二测薄摞（DeckStackView 单控件整体自绘）——顶面是唯一露花纹的
	# 牌背，其余层只露沿 45° 斜轴错位的纸边厚度；发牌自顶端减层（底层贴桌恒定、
	# 顶面逐拍下沉），发完剩底牌厚度的薄摞保留到 fade_deck（拿到底牌）。
	# z 保持默认 0：凭树序（后于场景节点加入）只比桌面高一层，低于一切后加弹层
	# （叫主点数面板/底牌面板/历史牌堆弹层等）——层级抬高会遮挡叫主按钮（用户报告）
	var deck_center: Vector2 = UiStyle.table_center(root) * root.size
	_deck_stack = DeckStackView.new(DECK_VISUAL)
	_deck_stack.position = deck_center - _deck_stack.bottom_center()  # 底层牌心锚定牌桌中央
	root.add_child(_deck_stack)
	_deck_layers = DECK_VISUAL
	_deck_accum = 0.0
	_deck_thickness = DECK_TOTAL
	# 我方汇聚槽（提前算好：发牌顺序紧凑行，居中于手牌区）与预建正面牌（隐藏待落位）。
	# 卡尺寸/步距随 HandArea（手机分支 96×134、步距 40·12）；行基线 y 与真实手牌行
	# 同步（取测量位任一牌的全局中心 y——同排固定基线）
	var card_size: Vector2 = hand_area.hand_card_size
	var clump_center := Vector2(hand_area.get_global_rect().get_center().x,
		hand_area.get_global_rect().get_center().y)
	for pos: Vector2 in positions.values():
		clump_center.y = pos.y
		break
	var n := my_hand.size()
	var gather_spacing: float = hand_area.spacing_max
	if n > 1:
		gather_spacing = clampf(
			(hand_area.get_global_rect().size.x - 2.0 * card_size.x) / (n - 1.0),
			hand_area.spacing_min, hand_area.spacing_max)
	_clump_holder = Control.new()
	_clump_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clump_holder.z_index = 42
	root.add_child(_clump_holder)
	for i in n:
		var card: Card = my_hand[i]
		var w := CardWidget.create_sized(card, true, card_size)
		w.mouse_filter = Control.MOUSE_FILTER_IGNORE
		w.modulate.a = 0.0
		var slot := clump_center + Vector2((i - (n - 1) / 2.0) * gather_spacing, 0)
		# 入场起点：槽位上方 70% 牌高（发牌拍里下落 + 淡入进场，建牌即隐藏待起跳）
		w.position = slot - card_size / 2.0 - Vector2(0.0, card_size.y * ENTRY_DROP)
		_clump_holder.add_child(w)
		_clump.append(w)
		_clump_cards.append(card)
		_clump_slots.append(slot)
	# 逐拍发牌（无飞行牌，用户需求：只保留手牌一张一张变多）：每拍我方牌自槽位
	# 上方下落 + 淡入入场（stagger：各拍错峰起跳，落定后下一张才起跳），各家牌数
	# 计数经 on_tick 同步 +1（控制器刷新座位面板张数）
	if on_tick.is_valid():
		on_tick.call(0)
	for i in n:
		if not _guard():
			return
		_enter_card(root, _clump[i], _clump_slots[i], card_size)
		if on_tick.is_valid():
			on_tick.call(i + 1)
		# 牌堆厚度随发牌减少：每拍四家各 1 张（共 4 张厚度），只减层不重排（底层
		# 贴桌恒定、顶面逐拍下沉）；发完剩 DECK_KEEP_LAYERS 层薄摞保留到 fade_deck
		var target: int = DECK_TOTAL - int(round(
			float(DECK_TOTAL - DECK_KEEP) * (i + 1) / float(n)))
		_shrink_deck_to(target)
		if i < n - 1:
			await tree.create_timer(TICK / speed).timeout
	if not _guard():
		return
	# 停顿后两边往中间收拢到一张（牌堆保留：底牌厚度在场直至 fade_deck）
	await tree.create_timer(CLUMP_DELAY / speed).timeout
	if not _guard():
		return
	for w in _clump:
		var tw := root.create_tween()
		tw.tween_property(w, "position", clump_center - card_size / 2.0, \
			COLLAPSE_DUR / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await tree.create_timer(COLLAPSE_DUR / speed).timeout
	if not _guard():
		return
	# 展开到真实牌序布局：先按目标位 x 升序重排容器子节点（途中遮盖关系与排序后
	# 一致：右牌盖左牌，与 HandArea 渲染 z 序相同），再每张同长平移至测量位；
	# 结束后清场并由回调放行真实渲染（位置与 z 序均已一致，替换无跳变）
	var targets: Array = []
	for idx in _clump.size():
		targets.append(_clump_target(positions, _clump_cards[idx], idx))
	var order: Array = []
	for idx in _clump.size():
		order.append(idx)
	order.sort_custom(func(a: int, b: int) -> bool: return targets[a].x < targets[b].x)
	for k in order.size():
		_clump_holder.move_child(_clump[order[k]], k)
	for idx in _clump.size():
		var tw := root.create_tween()
		tw.tween_property(_clump[idx], "position", targets[idx] - card_size / 2.0, \
			EXPAND_DUR / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tree.create_timer(EXPAND_DUR / speed).timeout
	if not _guard():
		return
	_finish_play()
	if _on_done.is_valid():
		_on_done.call()


## 底牌入手（区别于发牌抓牌的原地整组淡入）：前提 = 控制器已完成含这些牌的真实
## 渲染（最终位 = HandArea 测量位，其余手牌已在最终位置）并隐藏其真实控件；这些
## 牌在各自最终位【原地同时淡入】——无下落起点、无逐拍错峰（底牌是一组带选中态
## 的整体入手，与发牌逐张下落抓牌的节奏区分；selected = 入手牌带选中视觉——底牌
## 入手即预选，淡入即选中态），结束清场并回调放行（控制器重渲收敛到引擎权威状态）。
func play_cards_entry(root: Control, hand_area: HandArea, cards: Array,
		on_done: Callable, selected := false) -> void:
	clear()
	_root = root
	_hand_area = hand_area
	_on_done = on_done
	active = true
	var tree: SceneTree = root.get_tree()
	var positions: Dictionary = hand_area.card_positions()
	var tries := 0
	while positions.is_empty() and tries < 60 and is_instance_valid(root):
		await tree.process_frame
		positions = hand_area.card_positions()
		tries += 1
	if not _guard():
		return
	var card_size: Vector2 = hand_area.hand_card_size
	_clump_holder = Control.new()
	_clump_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clump_holder.z_index = 42
	root.add_child(_clump_holder)
	var n := cards.size()
	for i in n:
		var card: Card = cards[i]
		var w := CardWidget.create_sized(card, true, card_size)
		w.mouse_filter = Control.MOUSE_FILTER_IGNORE
		w.modulate.a = 0.0
		if selected:
			w.set_selected(true)
		var slot: Vector2 = _clump_target(positions, card, i)
		w.position = slot - card_size / 2.0  # 原地：起点即最终位（无下落）
		_clump_holder.add_child(w)
		_clump.append(w)
		_clump_cards.append(card)
		_clump_slots.append(slot)
	# 整组同时淡入（发牌是逐张下落抓牌；底牌一组牌同起同落即「翻开并入手中」）
	for w in _clump:
		var tw := root.create_tween()
		tw.tween_property(w, "modulate:a", 1.0, KITTY_FADE_DUR / speed)
	await tree.create_timer(KITTY_FADE_DUR / speed).timeout
	if not _guard():
		return
	clear()
	if _on_done.is_valid():
		_on_done.call()


## 单张入场（下落 + 淡入并行 tween；发牌与底牌入手共用，错峰由调用方逐拍驱动）
func _enter_card(root: Control, w: CardWidget, slot: Vector2, card_size: Vector2) -> void:
	var entry := root.create_tween()
	entry.set_parallel(true)
	entry.tween_property(w, "position", slot - card_size / 2.0, ENTRY_DUR / speed) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	entry.tween_property(w, "modulate:a", 1.0, ENTRY_DUR / speed)


## 展开目标位：按牌对号取测量位（发牌时引擎手牌序 = 动画顺序），缺失时
## 按索引均布于手牌区（防御；y 仍取测量行基线，与真实手牌行同步）
func _clump_target(positions: Dictionary, card: Card, idx: int) -> Vector2:
	if positions.has(card):
		return positions[card]
	var rect: Rect2 = _hand_area.get_global_rect()
	var y := rect.get_center().y
	for pos: Vector2 in positions.values():
		y = pos.y
		break
	return Vector2(rect.position.x + 36 + idx * _hand_area.spacing_max, y)


## 牌堆收缩到目标厚度（游戏牌张数 → 视觉层按比例换算，零头进累加器）：
## 只减层不重排——最底层（贴桌）恒定不动，顶面（唯一露花纹的牌背）随减层
## 逐拍下沉，整摞向下落薄；发完剩 DECK_KEEP_LAYERS 层薄摞在场
func _shrink_deck_to(target: int) -> void:
	_deck_accum += float(_deck_thickness - target) * float(DECK_VISUAL) / float(DECK_TOTAL)
	_deck_thickness = target
	while _deck_accum >= 1.0 and _deck_layers > DECK_KEEP_LAYERS:
		_deck_accum -= 1.0
		_deck_layers -= 1
	if _deck_stack != null and is_instance_valid(_deck_stack):
		_deck_stack.layers = _deck_layers


## 庄家拿到底牌（discard_required）：中央余牌堆（底牌 8 张厚度）淡出消失。
## 发牌结束后牌堆保留（_finish_play 不清牌堆），本方法是正常消散路径；
## 场景退出/新局走 clear() 立即释放；快照恢复无发牌 → 无牌堆 → 空操作
func fade_deck() -> void:
	if _deck_stack == null:
		return
	if _root == null or not is_instance_valid(_root) or not _root.is_inside_tree():
		_free_deck()
		return
	var stack := _deck_stack
	_deck_stack = null
	var tw := stack.create_tween()  # 绑定牌堆：淡出完成后自毁；随场景退出一并消亡
	tw.tween_property(stack, "modulate:a", 0.0, DECK_FADE / speed)
	tw.tween_callback(stack.queue_free)


func _free_deck() -> void:
	if _deck_stack != null and is_instance_valid(_deck_stack):
		_deck_stack.queue_free()
	_deck_stack = null
	_deck_layers = 0
	_deck_thickness = 0
	_deck_accum = 0.0


## 每个等待点后的安全守卫：场景退出/被清理即终止动画链
func _guard() -> bool:
	if not active or _root == null or not is_instance_valid(_root) or not _root.is_inside_tree():
		clear()
		return false
	return true


## 发牌结束的收尾（区别于 clear()：牌堆保留——底牌 8 张厚度在场，至 fade_deck
## 消散；_root/_hand_area 保留供 fade_deck 校验场景有效性）
func _finish_play() -> void:
	active = false
	if _clump_holder != null and is_instance_valid(_clump_holder):
		_clump_holder.queue_free()
	_clump_holder = null
	_clump.clear()
	_clump_cards.clear()
	_clump_slots.clear()


## 清场（所有动画控件释放；结束/中断共用；我方牌随容器一并释放）
func clear() -> void:
	active = false
	_free_deck()
	if _clump_holder != null and is_instance_valid(_clump_holder):
		_clump_holder.queue_free()
	_clump_holder = null
	_clump.clear()
	_clump_cards.clear()
	_clump_slots.clear()
	_root = null
	_hand_area = null


## 中央牌堆的斜二测（正面真形 + 45° 厚度轴）薄摞绘制：顶面是唯一露花纹的牌背
## （复用 CardBackPattern 子件，SIZE_NORMAL 基准与手牌背面同版式同密度），其余层
## 只露沿斜轴错位的纸边厚度，纸边色随深度压暗；最底层（贴桌）恒定不动——发牌
## 自顶端抽走、顶面逐拍下沉、整摞向下落薄；桌面双层软投影。单控件整体自绘：
## 层数变化只 queue_redraw（无逐层控件）。
class DeckStackView:
	extends Control

	const EDGE := Vector2(-2.1, 2.1)   ## 斜二测厚度轴：每层沿 45° 斜向错位（下层往左下沉）
	const MARGIN := 6.0                ## 画布外扩留白（容纳投影软边）
	const SLAB_RADIUS := 6.0           ## 层板圆角（与卡牌面板同款）
	const EDGE_COLOR := Color(0.93, 0.91, 0.85)   ## 纸边色（扑克侧面的米白）
	const EDGE_BORDER := Color(0.52, 0.52, 0.58)  ## 纸边描边
	const DEPTH_DARKEN := 0.035        ## 每深一层的压暗系数（层间明暗梯度 = 厚度感）

	var card_size := CardWidget.SIZE_NORMAL  ## 顶面尺寸（与手牌背面同款，花纹同密度）
	var layers := 1:                 ## 当前视觉层数（setter 触发重绘 + 顶面花纹随动）
		set(v):
			layers = v
			if _pattern != null:
				_pattern.position = _top_origin()
			queue_redraw()

	var _base_origin := Vector2.ZERO  ## 最底层（贴桌）左上角：画布内恒定的锚
	var _pattern: CardWidget.CardBackPattern = null  ## 顶层花纹子件（唯一露背纹处）

	## p_max_layers 决定画布尺寸（容纳整摞最大错位 + 投影留白），构造后恒定
	func _init(p_max_layers: int) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var span := Vector2(absf(EDGE.x), absf(EDGE.y)) * float(p_max_layers - 1)
		_base_origin = Vector2(MARGIN, MARGIN + span.y)
		size = card_size + span + Vector2(MARGIN, MARGIN) * 2.0
		custom_minimum_size = size
		_pattern = CardWidget.CardBackPattern.new()
		_pattern.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pattern.size = card_size
		add_child(_pattern)
		layers = p_max_layers  # 走 setter：顶面花纹落位 + 首绘

	## 顶面（唯一露花纹的牌背）左上角：底层恒定，层数减少即逐拍向底层下沉
	func _top_origin() -> Vector2:
		return _base_origin - EDGE * float(layers - 1)

	## 底层牌心（贴桌锚）：控制器以它对齐牌桌中央——整摞自中央向右上伸展，
	## 发牌减层时顶面向中央下沉，发完的底牌薄摞恰好停在牌桌中央（锚底不锚顶）
	func bottom_center() -> Vector2:
		return _base_origin + card_size / 2.0

	func _draw() -> void:
		var top := _top_origin()
		# 整摞包围盒（顶面右上起、底层贴桌左下止；错位两轴同幅）
		var d := float(layers - 1)
		var span_rect := Rect2(Vector2(_base_origin.x, top.y),
			card_size + Vector2(absf(EDGE.x), absf(EDGE.y)) * d)
		# 桌面投影：两层低透明圆角矩形叠出软影（落桌的接地感，随减层同步收缩）
		for i in 2:
			var shadow := StyleBoxFlat.new()
			shadow.bg_color = Color(0, 0, 0, 0.11 - 0.05 * i)
			shadow.set_corner_radius_all(12 + i * 4)
			var soft := float(MARGIN + i * 4)
			draw_style_box(shadow, Rect2(span_rect.position - Vector2(soft, soft) \
				+ Vector2(3, 5), span_rect.size + Vector2(soft, soft) * 2.0))
		# 层板自底向顶（j = 距顶面步数，底层贴桌最先画）：斜二测正面真形——每层
		# 同尺寸圆角矩形沿 45° 斜轴错位，不旋转不剪切，深处纸边压暗
		for j in range(layers - 1, 0, -1):
			var slab := StyleBoxFlat.new()
			slab.bg_color = EDGE_COLOR.darkened(DEPTH_DARKEN * j)
			slab.border_color = EDGE_BORDER.darkened(DEPTH_DARKEN * j)
			slab.set_border_width_all(1)
			slab.set_corner_radius_all(int(SLAB_RADIUS))
			draw_style_box(slab, Rect2(top + EDGE * float(j), card_size))
		# 顶面：与手牌背面同款面板（蓝底 + 灰描边圆角），花纹由 CardBackPattern 子件叠加
		var face := StyleBoxFlat.new()
		face.bg_color = CardWidget.BACK_COLOR
		face.border_color = Color(0.5, 0.5, 0.55)
		face.set_border_width_all(2)
		face.set_corner_radius_all(int(SLAB_RADIUS))
		draw_style_box(face, Rect2(top, card_size))
