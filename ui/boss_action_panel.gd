class_name BossActionPanel
extends VBoxContainer

## Boss 测试场景右侧 HUD 招式列表：高亮当前招式，支持点击与 [ / ] 切换。

const ACTION_KINDS := KisumeBoss.ACTION_LIST

var _buttons: Dictionary = {}
var _action_order: Array[int] = []
var _active_action: int = KisumeBoss.ActionKind.NONE
var _last_action_index: int = -1
var _boss: KisumeBoss

var _style_normal: StyleBoxFlat
var _style_hover: StyleBoxFlat
var _style_pressed: StyleBoxFlat
var _style_active: StyleBoxFlat
var _style_active_hover: StyleBoxFlat


func _ready() -> void:
	name = "BossActionPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 8)
	_build_styles()
	_build_ui()
	_refresh_highlight(KisumeBoss.ActionKind.NONE, true)


func _build_styles() -> void:
	_style_normal = _make_style(
		Color(0.058, 0.078, 0.114, 0.95),
		Color(0.18, 0.24, 0.34, 1.0),
		1
	)
	_style_hover = _make_style(
		Color(0.10, 0.145, 0.215, 0.98),
		Color(0.36, 0.56, 0.72, 1.0),
		1
	)
	_style_pressed = _make_style(
		Color(0.14, 0.20, 0.29, 1.0),
		Color(0.55, 0.78, 0.94, 1.0),
		1
	)
	_style_active = _make_style(
		Color(0.30, 0.20, 0.06, 0.98),
		Color(1.0, 0.82, 0.32, 1.0),
		3
	)
	_style_active_hover = _make_style(
		Color(0.37, 0.25, 0.08, 1.0),
		Color(1.0, 0.89, 0.48, 1.0),
		3
	)


func _make_style(bg: Color, border: Color, left_border_width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = left_border_width
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.corner_radius_bottom_left = 3
	sb.corner_radius_bottom_right = 3
	sb.content_margin_left = 10.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


func _build_ui() -> void:
	var divider := ColorRect.new()
	divider.name = "Divider"
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.color = Color(0.18, 0.24, 0.33, 1.0)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(divider)

	var header := HBoxContainer.new()
	header.name = "Header"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header)

	var title := Label.new()
	title.name = "Title"
	title.text = "Boss 招式"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override(&"font_size", 16)
	title.add_theme_color_override(&"font_color", Color(0.76, 0.90, 1.0, 1.0))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(title)

	var hint := Label.new()
	hint.name = "Hint"
	hint.text = "[ / ] 切换"
	hint.add_theme_font_size_override(&"font_size", 13)
	hint.add_theme_color_override(&"font_color", Color(0.55, 0.68, 0.80, 1.0))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(hint)

	var list := VBoxContainer.new()
	list.name = "ActionList"
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_theme_constant_override(&"separation", 5)
	add_child(list)

	_buttons.clear()
	_action_order.clear()
	for i in range(ACTION_KINDS.size()):
		var kind: int = ACTION_KINDS[i]
		_action_order.append(kind)
		var btn := Button.new()
		btn.name = "Action_%d" % kind
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.custom_minimum_size = Vector2(0.0, 28.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override(&"font_size", 14)
		btn.pressed.connect(_on_action_button_pressed.bind(kind))
		list.add_child(btn)
		_buttons[kind] = btn


func _process(_delta: float) -> void:
	var boss := _resolve_boss()
	var active: int = boss.get_active_action() if boss != null else KisumeBoss.ActionKind.NONE
	if active != KisumeBoss.ActionKind.NONE:
		var idx := _action_order.find(active)
		if idx >= 0:
			_last_action_index = idx
	if active != _active_action:
		_refresh_highlight(active, false)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused or not is_visible_in_tree():
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_BRACKETLEFT or key.physical_keycode == KEY_BRACKETLEFT or key.unicode == 91:
		if cycle_action(-1):
			get_viewport().set_input_as_handled()
	elif key.keycode == KEY_BRACKETRIGHT or key.physical_keycode == KEY_BRACKETRIGHT or key.unicode == 93:
		if cycle_action(1):
			get_viewport().set_input_as_handled()


func _resolve_boss() -> KisumeBoss:
	if is_instance_valid(_boss) and not _boss.is_queued_for_deletion():
		return _boss
	_boss = get_tree().get_first_node_in_group(&"boss") as KisumeBoss
	return _boss


func _on_action_button_pressed(kind: int) -> void:
	select_action(kind)


func select_action(kind: int) -> bool:
	var boss := _resolve_boss()
	if boss == null:
		return false
	if not boss.force_action(kind as KisumeBoss.ActionKind):
		return false
	var idx := _action_order.find(kind)
	if idx >= 0:
		_last_action_index = idx
	_refresh_highlight(boss.get_active_action(), true)
	return true


func cycle_action(step: int) -> bool:
	if _action_order.is_empty():
		return false
	var boss := _resolve_boss()
	if boss == null or boss.state == EnemyBase.State.DEAD:
		return false
	var active := boss.get_active_action()
	var current_idx := _action_order.find(active) if active != KisumeBoss.ActionKind.NONE else _last_action_index
	var target_idx := 0
	if current_idx < 0:
		target_idx = 0 if step >= 0 else _action_order.size() - 1
	else:
		target_idx = posmod(current_idx + step, _action_order.size())
	return select_action(_action_order[target_idx])


func get_action_kinds() -> Array[int]:
	return _action_order.duplicate()


func get_action_button(kind: int) -> Button:
	return _buttons.get(kind, null) as Button


func is_action_highlighted(kind: int) -> bool:
	return _active_action == kind and kind != KisumeBoss.ActionKind.NONE


func _refresh_highlight(active_kind: int, force: bool) -> void:
	if not force and active_kind == _active_action:
		return
	_active_action = active_kind
	for i in range(_action_order.size()):
		var kind := _action_order[i]
		var btn := _buttons.get(kind, null) as Button
		if btn == null:
			continue
		var label_name := KisumeBoss.get_action_display_name(kind as KisumeBoss.ActionKind)
		var is_active := kind == _active_action and active_kind != KisumeBoss.ActionKind.NONE
		btn.text = ("▶ %d. %s" if is_active else "   %d. %s") % [i + 1, label_name]
		if is_active:
			btn.add_theme_stylebox_override(&"normal", _style_active)
			btn.add_theme_stylebox_override(&"hover", _style_active_hover)
			btn.add_theme_stylebox_override(&"pressed", _style_active_hover)
			btn.add_theme_color_override(&"font_color", Color(1.0, 0.96, 0.78, 1.0))
			btn.add_theme_color_override(&"font_hover_color", Color(1.0, 0.98, 0.86, 1.0))
			btn.add_theme_color_override(&"font_pressed_color", Color(1.0, 0.98, 0.86, 1.0))
		else:
			btn.add_theme_stylebox_override(&"normal", _style_normal)
			btn.add_theme_stylebox_override(&"hover", _style_hover)
			btn.add_theme_stylebox_override(&"pressed", _style_pressed)
			btn.add_theme_color_override(&"font_color", Color(0.68, 0.78, 0.88, 1.0))
			btn.add_theme_color_override(&"font_hover_color", Color(0.90, 0.96, 1.0, 1.0))
			btn.add_theme_color_override(&"font_pressed_color", Color(0.95, 0.98, 1.0, 1.0))
