class_name ActionBar
extends HBoxContainer
## 操作按钮条（自 game_table.gd 拆出）：按钮生命周期的唯一所有者。
## 各 show_* 面板开头调用 reset()（幂等清理）——按钮界面只由 *_required
## 信号处理器重建，submit 提交方法不做任何清理（根治旧版同步信号重入时
## 「不得清理，否则把新按钮一并删掉」的竞态补丁）。
## 按钮尺寸/字号可分支覆写（手机版加大触屏目标，桌面默认不变）。

var button_min := Vector2(120, 44)
var button_font := 18


func _ready() -> void:
	# 容器自身不吃输入（按钮子件各自接收点击，与 InfoSidebar mouse_filter=IGNORE 的
	# 既有模式一致）：空条带的整行矩形在手机布局与结算面板按钮行重叠，STOP 会
	# 把「下一局/返回主菜单」的点击全部拦截——透明容器只作布局槽位
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 应用布局档案（分支切换）：按钮触屏目标尺寸/字号 + 本条于 BottomArea 内的底缘
func apply_layout(p: TableLayoutProfile) -> void:
	button_min = p.button_min
	button_font = p.button_font
	offset_bottom = p.action_bar_offset_bottom


func reset() -> void:
	for child in get_children():
		child.queue_free()


func add_button(text: String, handler: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", button_font)
	b.custom_minimum_size = button_min
	b.disabled = disabled
	UiStyle.pad_button(b)  # 文字与按钮边框留空 ≥ 半字号（UI 规范）
	b.pressed.connect(handler)
	add_child(b)
	return b
