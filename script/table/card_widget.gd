class_name CardWidget
extends Control
## 程序化卡牌控件（无外部素材）。花色着色、背面、选中高亮。
## 渲染机制：内部恒按 SIZE_NORMAL 基准布局（字号单一常量），所有视觉子件挂内容层
## `_content`——显示尺寸小于基准时内容层整体等比缩放呈现（小牌 = 缩小的大牌，
## 图像式缩放、无按档重建的小字体）；不小于基准（手机手牌 96×134）原生铺满保字体清晰。
## 例外：corner_chip（手机版顶栏主牌 chip）恒按显示尺寸原生铺排，仅角标内容。

const RED_COLOR := Color(0.78, 0.15, 0.15)
const BLACK_COLOR := Color(0.15, 0.15, 0.2)
const BACK_COLOR := Color(0.15, 0.24, 0.46)
const SELECTED_COLOR := UiStyle.SELECTED_COLOR
## 显示尺寸档（外框几何口径，渲染不分档）：NORMAL=手牌/出牌区≤2 张/揭主飞牌，
## MEDIUM=出牌区 3+ 张（拖拉机不遮挡姓名版），SMALL=历史面板/牌堆弹层/信息栏/底牌展示，
## BAR=手机版顶栏主牌位。小于 NORMAL 的档由内容层等比缩放呈现。
## iPhone 横屏（844×390pt，逻辑 1280×720 letterbox 缩放 ≈0.54）下手牌 ≈39×54pt 触摸目标。
const SIZE_NORMAL := Vector2(72, 100)
const SIZE_MEDIUM := Vector2(60, 86)
const SIZE_SMALL := Vector2(52, 76)
const SIZE_BAR := Vector2(36, 50)  ## 手机版顶栏主牌位（MobileTopBar 主牌槽）

## 角标与中央花色布局（NORMAL 基准常量，小牌经内容层等比缩放呈现同版式）：
## 角标 = 点数、花色两行，各居其半区水平居中（共享同一条竖直中轴——Noto 里花色字形
## 为全角、点数为半角，只有居中能保证竖线对齐）；卡牌旋转对称，右下角同款 180° 镜像
const CORNER_FONT := 15
const CORNER_WIDTH := 18.0    ## 角标列宽（两行共用的竖直中轴）
const CORNER_HEIGHT := 44.0   ## 角标区总高（每行各占一半）
const CENTER_FONT := 26       ## 中央花色字号（调小让位上下角标，牌面正中）

## 王牌装饰布局（NORMAL 基准常量）：
## 经典小丑牌版式——左右两列竖排 JOKER（右列 180° 倒置，无「大/王」角标，
## 红黑两色区分大小王），像素小丑居中（Balatro 像素风参考，纯色块程序化绘制）。
## 字母字号小于点数、字距紧凑；字母列贴左上角起排（右列镜像贴右下角）。
## 字母用等宽字体（Roboto Mono 子集，仅 J/O/K/E/R 五字形，1.2KB）——Noto 的比例
## 拉丁字形墨迹中心互有偏差，竖排会错位；等宽同 advance + 居中 = 墨迹成列
const JOKER_LETTER_FONT_FILE := preload("res://font/RobotoMono-Regular.subset.ttf")
const JOKER_LETTER_FONT := 11
const JOKER_LETTER_POS := Vector2(6, 3)
const JOKER_LETTER_SIZE := Vector2(16, 65)
const JOKER_JESTER_CELL := 3.0

var card: Card = null
var face_up := true
var selected := false
## 角标 chip 口径（手机版顶栏主牌位专用）：牌面仅展示角标内容——点数+花色两行
## （边框维持圆角方框不变），王无花色 → 单行「大王/小王」居中。内容层按显示
## 尺寸原生铺排（不走整卡等比缩放——小槽整卡缩放的角标字太小）；牌背/占位不适用
var corner_chip := false:
	set(v):
		if corner_chip == v:
			return
		corner_chip = v
		if _content != null:
			_refresh()

var _content: Control = null  ## 内容层：全部视觉子件挂其下，小牌时整体等比缩放


static func create(p_card: Card, p_face_up: bool, small := false) -> CardWidget:
	var w := CardWidget.new()
	w.card = p_card
	w.face_up = p_face_up
	var sz := SIZE_SMALL if small else SIZE_NORMAL
	w.custom_minimum_size = sz
	w.size = sz
	w._refresh()
	return w


## 指定尺寸创建（出牌区按张数自适应：拖拉机等 4 张用中号，避免遮挡姓名版）
static func create_sized(p_card: Card, p_face_up: bool, p_size: Vector2) -> CardWidget:
	var w := CardWidget.new()
	w.card = p_card
	w.face_up = p_face_up
	w.custom_minimum_size = p_size
	w.size = p_size
	w._refresh()
	return w


func _refresh() -> void:
	if _content == null:
		_content = Control.new()
		_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_content)
	for child in _content.get_children():
		child.queue_free()

	# 布局基准：显示尺寸不小于 NORMAL（手机手牌 96×134）→ 内容层按显示尺寸原生
	# 铺满（字体按实尺寸清晰呈现，不放大插值）；小于 NORMAL → 内容层恒按
	# SIZE_NORMAL 基准布局，再整体等比缩放呈现（小牌 = 缩小的大牌）；
	# 角标 chip 恒原生铺排（chip 版式本就按显示尺寸设计，无整卡缩放）
	var show := custom_minimum_size
	var face := face_up and card != null
	var native := (corner_chip and face) \
		or (show.x >= SIZE_NORMAL.x and show.y >= SIZE_NORMAL.y)
	var basis := show if native else SIZE_NORMAL

	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(6)
	style.set_border_width_all(2)
	if selected:
		style.border_color = SELECTED_COLOR
	else:
		style.border_color = Color(0.5, 0.5, 0.55)

	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", style)
	_content.add_child(panel)

	if not face_up or card == null:
		style.bg_color = BACK_COLOR
		var pattern := CardBackPattern.new()
		pattern.set_anchors_preset(Control.PRESET_FULL_RECT)
		pattern.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(pattern)
		_apply_content_transform(basis, native)
		return

	var is_red: bool = card.suit == Card.Suit.HEART or card.suit == Card.Suit.DIAMOND \
		or (card.is_joker() and card.rank == Card.RANK_BIG_JOKER)
	var color := RED_COLOR if is_red else BLACK_COLOR
	style.bg_color = Color(0.98, 0.97, 0.93)

	# 角标 chip（corner_chip）：仅展示牌面左上方的角标内容——点数+花色两行，版式
	# 沿用角标口径（点数上/花色下、共用同一条竖直中轴、各居其半区水平居中）按
	# 显示尺寸铺排；边框即上面的圆角方框（样式与整卡同 tokens）。王无花色角标 →
	# 单行「大王/小王」居中（沿用点数字符与红黑着色）
	if corner_chip:
		var rows: Array[String] = [card.rank_label()]
		if not card.is_joker():
			rows.append(card.suit_label())
		for i in rows.size():
			var row := Label.new()
			row.text = rows[i]
			if card.is_joker():
				row.set_anchors_preset(Control.PRESET_FULL_RECT)
			else:
				row.position = Vector2(0, basis.y * i / 2.0)
				row.size = Vector2(basis.x, basis.y / 2.0)
			row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_theme_font_size_override("font_size", CORNER_FONT)
			row.modulate = color
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_content.add_child(row)
		_apply_content_transform(basis, native)
		return

	# 角标：点数上、花色下，两行各居其半区水平居中，共用同一条竖直中轴；
	# 卡牌旋转对称——右下角同款角标 180° 镜像（定位按布局基准计算）。
	# 王牌无角标（经典小丑牌只有 JOKER 字样，红黑两色区分大小王）
	if not card.is_joker():
		var corner_lines: Array[String] = [card.rank_label(), card.suit_label()]
		for flip in 2:
			var base := Vector2(4, 2)
			if flip == 1:
				base = Vector2(basis.x - CORNER_WIDTH - 4, basis.y - CORNER_HEIGHT - 2)
			for i in 2:
				var line := Label.new()
				line.text = corner_lines[i]
				line.position = base + Vector2(0, CORNER_HEIGHT * i / 2.0)
				line.size = Vector2(CORNER_WIDTH, CORNER_HEIGHT / 2.0)
				line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				line.add_theme_font_size_override("font_size", CORNER_FONT)
				line.modulate = color
				line.mouse_filter = Control.MOUSE_FILTER_IGNORE
				if flip == 1:
					line.pivot_offset = line.size / 2.0
					line.rotation_degrees = 180
				_content.add_child(line)

	if card.is_joker():
		# 王牌：经典小丑牌版式——左右两列竖排 JOKER（右列整列 180° 倒置，
		# 大王红/小王黑沿用着色区分），中央像素小丑（帽色同步红/黑）
		for flip in 2:
			var col_x := JOKER_LETTER_POS.x
			var base_y := JOKER_LETTER_POS.y  # 左列贴左上角；右列镜像贴右下角
			if flip == 1:
				col_x = basis.x - JOKER_LETTER_POS.x - JOKER_LETTER_SIZE.x
				base_y = basis.y - JOKER_LETTER_POS.y - JOKER_LETTER_SIZE.y
			for i in 5:
				var ch := Label.new()
				ch.text = "JOKER"[i]
				ch.add_theme_font_override("font", JOKER_LETTER_FONT_FILE)  # 等宽：竖排墨迹成列
				ch.add_theme_font_size_override("font_size", JOKER_LETTER_FONT)
				ch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				ch.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				ch.position = Vector2(col_x, base_y + JOKER_LETTER_SIZE.y * (i if flip == 0 else 4 - i) / 5.0)
				ch.size = Vector2(JOKER_LETTER_SIZE.x, JOKER_LETTER_SIZE.y / 5.0)
				ch.modulate = color
				ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
				if flip == 1:
					ch.pivot_offset = ch.size / 2.0
					ch.rotation_degrees = 180
				_content.add_child(ch)
		var jester := PixelJester.new()
		jester.hat_color = BLACK_COLOR if card.rank == Card.RANK_SMALL_JOKER else RED_COLOR
		jester.cell = JOKER_JESTER_CELL
		jester.size = Vector2(8, 11) * jester.cell
		jester.position = basis / 2.0 - jester.size / 2.0  # 牌面正中（按布局基准）
		jester.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(jester)
	else:
		var center := Label.new()
		center.text = _center_char()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)  # 牌面正中（横竖都居中）
		center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		center.add_theme_font_size_override("font_size", CENTER_FONT)
		center.modulate = color
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(center)

	_apply_content_transform(basis, native)


## 内容层变换（_refresh 末尾调用）：小牌 = 恒 NORMAL 基准的内容层整体等比缩放
## （min 拟合两轴同值）并居中留边——图像式缩小，外观与缩小的大牌逐像素同构；
## 原生档 = 内容层铺满显示尺寸（scale ONE），字体清晰优先
func _apply_content_transform(basis: Vector2, native: bool) -> void:
	_content.size = basis
	if native:
		_content.scale = Vector2.ONE
		_content.position = Vector2.ZERO
	else:
		var s := minf(custom_minimum_size.x / SIZE_NORMAL.x, custom_minimum_size.y / SIZE_NORMAL.y)
		_content.scale = Vector2(s, s)
		_content.position = (custom_minimum_size - SIZE_NORMAL * s) / 2.0


func _center_char() -> String:
	if card.is_joker():
		return "王"
	return ["♠", "♥", "♣", "♦"][card.suit]


func set_selected(v: bool) -> void:
	if selected == v:
		return
	selected = v
	_refresh()


## 改变显示尺寸（落籍/复用场景）：同步 min size 与实际尺寸并重算内容层变换
## （渲染恒 NORMAL 基准，小牌经内容层等比缩放呈现，无档位重建）；外观语义（牌面/朝向）不变
func retarget(p_size: Vector2) -> void:
	custom_minimum_size = p_size
	size = p_size
	_refresh()


## 像素小丑（王牌装饰）：8×11 色块网格——黄铃红帽（小王黑帽）、白脸、蓝身，
## Balatro 像素风参考的程序化重绘；整簇先铺一圈深色底再叠色块（像素风描边，
## 与米色牌面分离），无图片素材。
class PixelJester:
	extends Control

	var hat_color := Color(0.78, 0.15, 0.15)  ## 帽色：大王红 / 小王黑
	var cell := 3.0                           ## 单格边长（NORMAL 基准；小牌经内容层等比缩放）

	## 0 空 / 1 帽 / 2 铃 / 3 脸 / 4 眼 / 5 身（8 列 × 11 行）
	const MAP := [
		"20000002",
		"01100110",
		"01100110",
		"01111110",
		"03333330",
		"03433430",
		"03333330",
		"00333300",
		"05355350",
		"05555550",
		"00555500",
	]

	func _draw() -> void:
		var outline := maxf(1.0, cell * 0.4)
		for y in MAP.size():
			var row: String = MAP[y]
			for x in row.length():
				if row[x] == "0":
					continue
				draw_rect(Rect2(x * cell - outline, y * cell - outline, cell + outline * 2.0, cell + outline * 2.0),
						Color(0.2, 0.2, 0.25))
		for y in MAP.size():
			var row: String = MAP[y]
			for x in row.length():
				var kind := row[x].to_int()
				if kind == 0:
					continue
				draw_rect(Rect2(x * cell, y * cell, cell, cell), _color_for(kind))

	func _color_for(kind: int) -> Color:
		match kind:
			1:
				return hat_color
			2:
				return Color(0.95, 0.78, 0.3)  # 铃（黄）
			3:
				return Color(1, 1, 1)          # 脸（白）
			4:
				return Color(0.15, 0.15, 0.2)  # 眼（深）
			_:
				return Color(0.36, 0.52, 0.78)  # 身（蓝）


## 牌背纹样（经典扑克花背的程序化重绘，无图片素材 [码4]）：深蓝底上浅色内缩
## 圆角内框 + 内区 45° 双向斜线菱形格纹 + 中央菱形徽章。全部按所在内容层尺寸
## 自绘（内容层 = 布局基准，小牌经等比缩放呈现），任意卡牌尺寸通吃（与 PixelJester 同手法）。
class CardBackPattern:
	extends Control

	const FRAME_COLOR := Color(0.72, 0.8, 0.95, 0.8)   ## 内框与徽章描边（浅蓝）
	const LATTICE_COLOR := Color(0.72, 0.8, 0.95, 0.3) ## 格纹斜线（更淡）
	const MEDAL_FILL := Color(0.1, 0.17, 0.34)         ## 徽章底（比牌背更深）

	func _draw() -> void:
		var inset := 5.0
		var inner := Rect2(Vector2(inset, inset), size - Vector2(inset * 2.0, inset * 2.0))
		if inner.size.x < 8.0 or inner.size.y < 8.0:
			return
		# 浅色内缩圆角内框（只描边）
		var frame := StyleBoxFlat.new()
		frame.bg_color = Color(0, 0, 0, 0)
		frame.set_border_width_all(1.5)
		frame.border_color = FRAME_COLOR
		frame.set_corner_radius_all(4)
		draw_style_box(frame, inner)
		# 内区 45° 双向斜线（与矩形边界求交裁剪，不出格）：
		# y = x + c 的有效截距 c ∈ [t−r, b−l]；y = −x + c 的有效截距 c ∈ [t+l, b+r]
		var step := 7.0
		var c := inner.position.y - inner.end.x
		var c_end := inner.end.y - inner.position.x
		while c <= c_end:
			var seg := _diag_points(inner, c, false)
			if seg.size() == 2:
				draw_line(seg[0], seg[1], LATTICE_COLOR, 1.0)
			c += step
		c = inner.position.x + inner.position.y
		c_end = inner.end.x + inner.end.y
		while c <= c_end:
			var seg := _diag_points(inner, c, true)
			if seg.size() == 2:
				draw_line(seg[0], seg[1], LATTICE_COLOR, 1.0)
			c += step
		# 中央菱形徽章
		var center := inner.get_center()
		var r := minf(inner.size.x, inner.size.y) * 0.16
		var pts := PackedVector2Array([
			center + Vector2(0, -r), center + Vector2(r, 0),
			center + Vector2(0, r), center + Vector2(-r, 0),
		])
		draw_colored_polygon(pts, MEDAL_FILL)
		draw_polyline(pts + PackedVector2Array([pts[0]]), FRAME_COLOR, 1.5)

	## 直线 y = x + c（down=false）或 y = -x + c（down=true）与 rect 的交点
	## （0 或 2 个，角点相交时去重）
	func _diag_points(rect: Rect2, c: float, down: bool) -> Array:
		var pts: Array = []
		var l := rect.position.x
		var t := rect.position.y
		var r := rect.end.x
		var b := rect.end.y
		if down:
			if t <= c - l and c - l <= b: pts.append(Vector2(l, c - l))
			if t <= c - r and c - r <= b: pts.append(Vector2(r, c - r))
			if l <= c - t and c - t <= r: pts.append(Vector2(c - t, t))
			if l <= c - b and c - b <= r: pts.append(Vector2(c - b, b))
		else:
			if t <= l + c and l + c <= b: pts.append(Vector2(l, l + c))
			if t <= r + c and r + c <= b: pts.append(Vector2(r, r + c))
			if l <= t - c and t - c <= r: pts.append(Vector2(t - c, t))
			if l <= b - c and b - c <= r: pts.append(Vector2(b - c, b))
		var uniq: Array = []
		for p in pts:
			var dup := false
			for q in uniq:
				if q.distance_squared_to(p) < 0.01:
					dup = true
					break
			if not dup:
				uniq.append(p)
		return uniq
