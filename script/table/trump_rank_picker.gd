class_name TrumpRankPicker
extends PanelContainer
## 叫主面板（居中弹层，[规3.2]）：主花色与常主点数 R 同屏点选——上行 4 个花色符号，
## 下行 10 个点数按钮（每行 5 个，R ∈ 5~2，不可为王），选中项金色边框，底部【确认叫主】。
## 防误选：点选与提交分离——花色与点数齐备后确认键才可用，点确认才发出
## trump_confirmed，此前可反复改选（选择态归本组件，[码1] 状态归一）。
## 点锚 = 主牌桌十字中心 + grow BOTH（居中规范，[码4]）；手机分支尺寸与居中锚取
## MobileLayout（面板落在丙面板与手牌之间的中央空白带）。


signal trump_confirmed(suit: int, rank: int)

## 桌面基准尺寸/字号（手机分支经 MobileLayout 放大）
const TITLE_FONT := 18
const SUIT_BUTTON_MIN := Vector2(92, 58)
const SUIT_BUTTON_FONT := 22
const RANK_BUTTON_MIN := Vector2(92, 48)
const RANK_BUTTON_FONT := 20
const CONFIRM_BUTTON_MIN := Vector2(160, 48)
const CONFIRM_BUTTON_FONT := 18
const SEPARATION := 6
## 红桃花色符号着色：卡面红（CardWidget.RED_COLOR）提亮以适配深色按钮底
const SUIT_RED := Color(0.96, 0.4, 0.4)
## 选中金框线宽：画在留空带内——选项按钮四向留空 = 半字号 + 线宽，选中前后尺寸不变
const SELECT_BORDER := 2
const SUIT_ORDER := [Card.Suit.SPADE, Card.Suit.HEART, Card.Suit.CLUB, Card.Suit.DIAMOND]
## 选项按钮需覆写的四态样式（焦点态不涉：按钮不取键盘焦点）
const STATES := ["normal", "hover", "pressed", "disabled"]
## 确认键字色随就绪与否切换的三态（未就绪 = 主题原色，就绪 = 金色主操作）
const CONFIRM_FONT_STATES := ["font_color", "font_hover_color", "font_pressed_color"]

var _suit := -1
var _rank := -1
var _suit_buttons: Dictionary = {}   # suit → Button
var _rank_buttons: Dictionary = {}   # rank → Button
var _base_styles: Dictionary = {}    # 按钮 instance_id → {state: StyleBoxFlat}（主题原样式，覆写前留存）
var _confirm: Button
var _confirm_font_colors: Dictionary = {}  # 确认键主题原字色（{state: Color}，未就绪时还原）


## 花色与点数是否均已选中（确认键可用条件）
func is_ready() -> bool:
	return _suit >= 0 and _rank >= 0


func _ready() -> void:
	# 居中规范：锚点 = 主牌桌十字中心，grow 向四周自适应（尺寸随内容）；手机分支取
	# 中央空白带中心（MobileLayout.TRUMP_PANEL_CENTER）
	var mobile := AppSettings.effective_mobile_ui()
	var center: Vector2 = MobileLayout.TRUMP_PANEL_CENTER if mobile else UiStyle.table_center(self)
	anchor_left = center.x
	anchor_right = center.x
	anchor_top = center.y
	anchor_bottom = center.y
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var suit_min: Vector2 = MobileLayout.TRUMP_SUIT_MIN if mobile else SUIT_BUTTON_MIN
	var suit_font: int = MobileLayout.TRUMP_SUIT_FONT if mobile else SUIT_BUTTON_FONT
	var rank_min: Vector2 = MobileLayout.TRUMP_RANK_MIN if mobile else RANK_BUTTON_MIN
	var rank_font: int = MobileLayout.TRUMP_RANK_FONT if mobile else RANK_BUTTON_FONT
	var confirm_min: Vector2 = MobileLayout.TRUMP_CONFIRM_MIN if mobile else CONFIRM_BUTTON_MIN
	var confirm_font: int = MobileLayout.TRUMP_CONFIRM_FONT if mobile else CONFIRM_BUTTON_FONT
	var title_font: int = MobileLayout.TRUMP_TITLE_FONT if mobile else TITLE_FONT
	var sep: int = MobileLayout.TRUMP_SEPARATION if mobile else SEPARATION
	# 面板底色沿用翻底面板口径；四向留空 = 最大字号的一半（半字号留空，[码4]）
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.24, 0.17)
	style.set_corner_radius_all(10)
	var margin: float = maxf(maxi(suit_font, maxi(rank_font, title_font)) / 2.0, 6.0)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	add_theme_stylebox_override("panel", style)
	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.add_theme_constant_override("separation", sep)
	add_child(vbox)
	var title := Label.new()
	title.name = "Title"
	title.text = "请选择主花色与常主点数 R"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", title_font)
	title.add_theme_color_override("font_color", Color(1, 0.9, 0.4))
	vbox.add_child(title)
	# 花色行：4 个符号按钮等分整行（与下方点数网格同宽）
	var suit_row := HBoxContainer.new()
	suit_row.name = "SuitRow"
	suit_row.add_theme_constant_override("separation", sep)
	vbox.add_child(suit_row)
	for suit in SUIT_ORDER:
		var s: int = suit
		var b := _option_button("Suit%d" % s, Card.new(s, Card.RANK_5).suit_label(),
			suit_font, suit_min)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if s == Card.Suit.HEART or s == Card.Suit.DIAMOND:
			for color_state in ["font_color", "font_hover_color", "font_pressed_color",
					"font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
				b.add_theme_color_override(color_state, SUIT_RED)
		b.pressed.connect(func(): _select_suit(s))
		suit_row.add_child(b)
		_suit_buttons[s] = b
	# 点数网格：每行 5 个（5 7 8 9 10 / J Q K A 2）
	var grid := GridContainer.new()
	grid.name = "Grid"
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", sep)
	grid.add_theme_constant_override("v_separation", sep)
	vbox.add_child(grid)
	for r in Card.RANKS:
		var rank: int = r
		var b := _option_button("Rank%d" % rank, Card.new(Card.Suit.JOKER, rank).rank_label(),
			rank_font, rank_min)
		b.pressed.connect(func(): _select_rank(rank))
		grid.add_child(b)
		_rank_buttons[rank] = b
	# 确认键：居中，花色与点数齐备才可用
	_confirm = Button.new()
	_confirm.name = "Confirm"
	_confirm.text = "确认叫主"
	_confirm.custom_minimum_size = confirm_min
	_confirm.add_theme_font_size_override("font_size", confirm_font)
	_confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_confirm.focus_mode = Control.FOCUS_NONE
	UiStyle.pad_button(_confirm)
	for color_state in CONFIRM_FONT_STATES:
		_confirm_font_colors[color_state] = _confirm.get_theme_color(color_state)
	_confirm.pressed.connect(_on_confirm)
	vbox.add_child(_confirm)
	_apply_selection()


## 建一个选项按钮（花色/点数同款）：尺寸/字号 + 主题原样式留存 + 留空带预留金框线宽
func _option_button(node_name: String, text: String, font: int, min_size: Vector2) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font)
	b.focus_mode = Control.FOCUS_NONE
	var bases: Dictionary = {}
	for state in STATES:
		var sb := b.get_theme_stylebox(state) as StyleBoxFlat
		if sb != null:
			bases[state] = sb.duplicate()
	_base_styles[b.get_instance_id()] = bases
	_stroke(b, false)
	return b


func _select_suit(suit: int) -> void:
	_suit = suit
	_apply_selection()


func _select_rank(rank: int) -> void:
	_rank = rank
	_apply_selection()


## 选中态全量幂等刷新：选中项金框、其余无边框；确认键随齐备与否启用/禁用
func _apply_selection() -> void:
	for suit in _suit_buttons:
		_stroke(_suit_buttons[suit], suit == _suit)
	for rank in _rank_buttons:
		_stroke(_rank_buttons[rank], rank == _rank)
	_confirm.disabled = not is_ready()
	for color_state in CONFIRM_FONT_STATES:
		_confirm.add_theme_color_override(color_state,
				Color(1, 0.9, 0.4) if is_ready() else _confirm_font_colors[color_state])


## 选项按钮四态样式：四向留空 = 半字号 + 金框线宽（[码4] 半字号留空；线宽常驻，
## 选中只换边框可见性，按钮尺寸不随选中变化）；选中 = 四态一律金色边框，悬停/按下
## 不丢选中标识
func _stroke(b: Button, selected: bool) -> void:
	var fs: int = b.get_theme_font_size("font_size")
	var m: float = maxf(fs / 2.0, 6.0) + SELECT_BORDER
	var bases: Dictionary = _base_styles[b.get_instance_id()]
	for state in STATES:
		if not bases.has(state):
			continue
		var sb := bases[state].duplicate() as StyleBoxFlat
		sb.content_margin_left = m
		sb.content_margin_right = m
		sb.content_margin_top = m
		sb.content_margin_bottom = m
		sb.set_border_width_all(SELECT_BORDER if selected else 0)
		if selected:
			sb.border_color = UiStyle.SELECTED_COLOR
		b.add_theme_stylebox_override(state, sb)


func _on_confirm() -> void:
	if not is_ready():
		return  # 双保险：未选齐时按钮本就禁用
	trump_confirmed.emit(_suit, _rank)
