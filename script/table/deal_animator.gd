class_name DealAnimator
extends RefCounted
## 发牌动画（表现层，不阻塞对局逻辑）：开局牌桌中央出现背面牌堆——整副 84 张
## （[规1]）以少数视觉薄牌叠成一摞（纵向扇出恰约一张牌宽、底边固定、间隔极小，
## 像几张薄纸叠在一起），逐拍一张一张发牌——每拍约 0.2 秒，牌堆从顶端减少
## （四家各 1 张，顶边下移；84 张游戏牌按比例映射视觉张数，零头进累加器），
## 自己手牌多一张（在汇聚槽翻正面，自槽位上方约 70% 牌高处下落 + 淡入入场，
## 各拍错峰起跳即 stagger；按发牌顺序排成紧凑行），各家座位面板的牌数计数经
## on_tick 回调同步逐拍增加（无飞行牌）；发完牌堆剩底牌 8 张厚度（[规2]）的
## 薄摞保留在场，至庄家拿到底牌（discard_required）时整体淡出消失（fade_deck，
## 控制器触发；快照恢复无发牌也无牌堆）。全部到齐后从两边往中间收拢到一张，
## 最后展开到真实牌序布局——
## 展开前把牌按目标位 x 升序重排容器子节点（途中牌与牌的遮盖关系与排序后一致），
## 每张以【相同时长】平移至应处位置（目标位取自 HandArea 已渲染的真实卡牌位——
## 控制器先做一次测量渲染并隐藏，动画结束回调里重渲放行；不复制布局数学，
## 单一事实源仍是 HandArea._do_render [码4]）。
## speed 为时长缩放（UI 测试调大以加速）；场景退出/清理时安全早退（[构3.3]）。
## play_cards_entry 为同款入场的复用入口（底牌入手：给定牌飞入各自测量位）。


const TICK := 0.2          ## 发牌节拍：每张约 0.2 秒一张
const ENTRY_DROP := 0.7    ## 入场起点：汇聚槽位上方 70% 牌高
const ENTRY_DUR := 0.18    ## 单张入场时长（下落 + 淡入并行；≤ TICK，落定后下一张才起跳）
const CLUMP_DELAY := 0.25  ## 到齐后收拢前的停顿
const COLLAPSE_DUR := 0.4  ## 收拢时长
const EXPAND_DUR := 0.55   ## 展开时长（各牌同长平移，同时起步同时到位）
const DECK_TOTAL := 84     ## 牌堆初始厚度 = 整副牌数（[规1]）
const DECK_KEEP := 8       ## 发完保留的牌堆厚度 = 底牌数（[规2]）
const DECK_VISUAL := 10    ## 视觉薄牌张数（很薄的几张纸叠在一起；相邻张纵向错位 =
                           ## 牌宽 ÷ (DECK_VISUAL−1)，整摞扇出厚度恰约一张牌宽）
const DECK_REMOVE_FADE := 0.15  ## 逐拍移除的顶张淡出时长（≤ TICK，渐消不闪烁）
const DECK_FADE := 0.4     ## 拿到底牌时余牌堆整体淡出时长

var speed := 1.0  ## 时长缩放（>1 加速；UI 测试与 smoke 用）
var active := false

var _root: Control = null
var _hand_area: HandArea = null
var _deck_stack: Control = null
var _deck_backs: Array = []   ## 牌堆背面控件（底→顶序；pop_back = 自顶端移除）
var _deck_thickness := 0      ## 当前牌堆厚度（游戏牌张数，随发牌递减至 DECK_KEEP）
var _deck_accum := 0.0        ## 逐拍移除的视觉张数累计（游戏牌 → 视觉张数换算零头）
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
	# 中央牌堆：整副 84 张以 DECK_VISUAL 张视觉薄牌叠成一摞（相邻张纵向错位 =
	# 牌宽 ÷ (DECK_VISUAL−1)，整摞扇出厚度恰约一张牌宽；0 号在最底、末号在顶端
	# 后绘盖前张；底边固定居中起始），逐拍随发牌从顶端减少，发完剩底牌厚度的
	# 薄摞保留到 fade_deck（拿到底牌）。
	# z 保持默认 0：凭树序（后于场景节点加入）只比桌面高一层，低于一切后加弹层
	# （叫主点数面板/底牌面板/历史牌堆弹层等）——层级抬高会遮挡叫主按钮（用户报告）
	_deck_stack = Control.new()
	_deck_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_deck_stack)
	var deck_center: Vector2 = UiStyle.table_center(root) * root.size
	var first: CardWidget = CardWidget.create(null, false, true)
	first.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var deck_step: float = first.size.x / float(DECK_VISUAL - 1)
	var fan: float = deck_step * float(DECK_VISUAL - 1)  # 整摞扇出厚度 = 一张牌宽
	_deck_backs.clear()
	_deck_accum = 0.0
	_deck_thickness = DECK_TOTAL
	for i in DECK_VISUAL:
		var back: CardWidget = first if i == 0 else CardWidget.create(null, false, true)
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.position = Vector2(deck_center.x - back.size.x / 2.0,
			deck_center.y + fan / 2.0 - i * deck_step - back.size.y / 2.0)
		_deck_stack.add_child(back)
		_deck_backs.append(back)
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
		# 牌堆厚度随发牌减少：每拍四家各 1 张（共 4 张厚度），只从顶端移除（底边
		# 固定、顶边下移）；发完剩 DECK_KEEP（底牌 8 张）保留到 fade_deck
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


## 给定牌的 stagger 入场（底牌入手，与发牌同款入场机制）：前提 = 控制器已完成
## 含这些牌的真实渲染（最终位 = HandArea 测量位，其余手牌已在最终位置）并隐藏
## 其真实控件；这些牌自各自测量位上方 70% 牌高处下落 + 淡入错峰飞入（selected =
## 入场牌带选中视觉——底牌入手即预选，动画牌同态保证落位零跳变），结束清场并
## 回调放行（控制器重渲收敛到引擎权威状态）。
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
		w.position = slot - card_size / 2.0 - Vector2(0.0, card_size.y * ENTRY_DROP)
		_clump_holder.add_child(w)
		_clump.append(w)
		_clump_cards.append(card)
		_clump_slots.append(slot)
	for i in n:
		if not _guard():
			return
		_enter_card(root, _clump[i], _clump_slots[i], card_size)
		if i < n - 1:
			await tree.create_timer(TICK / speed).timeout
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


## 牌堆收缩到目标厚度（游戏牌张数 → 视觉张数按比例换算，零头进累加器）：
## 只从顶端移除（pop_back = 最顶张），底边固定不动——顶边随发牌逐拍下移，
## 移除的顶张快速淡出（厚度感渐消不闪烁）
func _shrink_deck_to(target: int) -> void:
	_deck_accum += float(_deck_thickness - target) * float(DECK_VISUAL) / float(DECK_TOTAL)
	_deck_thickness = target
	while _deck_accum >= 1.0 and _deck_backs.size() > 1:
		var w: CardWidget = _deck_backs.pop_back()
		_deck_accum -= 1.0
		var tw := w.create_tween()  # 绑定被移除控件：随其释放自动终止
		tw.tween_property(w, "modulate:a", 0.0, DECK_REMOVE_FADE / speed)
		tw.tween_callback(w.queue_free)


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
	_deck_backs.clear()
	var tw := stack.create_tween()  # 绑定牌堆：淡出完成后自毁；随场景退出一并消亡
	tw.tween_property(stack, "modulate:a", 0.0, DECK_FADE / speed)
	tw.tween_callback(stack.queue_free)


func _free_deck() -> void:
	if _deck_stack != null and is_instance_valid(_deck_stack):
		_deck_stack.queue_free()
	_deck_stack = null
	_deck_backs.clear()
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
