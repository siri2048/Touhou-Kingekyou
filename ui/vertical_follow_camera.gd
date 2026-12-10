extends Camera2D

const DEAD_ZONE_HEIGHT_RATIO := 0.2

@export var follow_target: Node2D
@export_range(0.1, 30.0, 0.1) var follow_speed := 10.0

@export_group("Debug Free Camera")
@export var free_camera_enabled: bool = true
@export_range(60.0, 1200.0, 10.0) var free_pan_speed: float = 360.0
@export_range(0.1, 2.0, 0.05) var min_zoom: float = 0.25
@export_range(1.0, 8.0, 0.1) var max_zoom: float = 4.0
@export_range(1.02, 2.0, 0.02) var zoom_step: float = 1.12

var is_free_camera: bool = false
var _subpixel_y := 0.0
var _follow_x: float = 0.0
var _follow_zoom := Vector2.ONE
var _is_dragging: bool = false
var _saved_target_state: Dictionary = {}
var _hint_layer: CanvasLayer


func _ready() -> void:
	_follow_x = global_position.x
	_follow_zoom = zoom
	global_position.y = roundf(global_position.y)
	_build_hint_layer()


func _exit_tree() -> void:
	if is_free_camera:
		_set_target_control_suspended(false)


func toggle_free_camera() -> void:
	set_free_camera(not is_free_camera)


func set_free_camera(enabled: bool) -> void:
	if enabled == is_free_camera:
		return
	is_free_camera = enabled
	_is_dragging = false
	_subpixel_y = 0.0
	if enabled:
		_set_target_control_suspended(true)
		if is_instance_valid(_hint_layer):
			_hint_layer.visible = true
	else:
		_set_target_control_suspended(false)
		_saved_target_state.clear()
		zoom = _follow_zoom
		global_position.x = _follow_x
		if is_instance_valid(follow_target):
			global_position.y = roundf(follow_target.global_position.y)
		force_update_scroll()
		if is_instance_valid(_hint_layer):
			_hint_layer.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not free_camera_enabled:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (
				key.keycode == KEY_9 or key.physical_keycode == KEY_9
				or key.keycode == KEY_KP_9 or key.physical_keycode == KEY_KP_9):
			toggle_free_camera()
			get_viewport().set_input_as_handled()
			return
	if not is_free_camera:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			if mb.pressed:
				_is_dragging = true
			else:
				_is_dragging = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
					or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) \
					or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_apply_zoom(zoom.x * zoom_step)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_apply_zoom(zoom.x / zoom_step)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _is_dragging:
		var motion := event as InputEventMouseMotion
		global_position -= motion.relative / zoom
		force_update_scroll()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if is_free_camera:
		_process_free_camera(delta)
		return
	if not is_instance_valid(follow_target):
		return
	var camera_y := global_position.y
	var half_zone := maxf(0.5, get_viewport_rect().size.y * DEAD_ZONE_HEIGHT_RATIO * 0.5 / zoom.y)
	var player_y := follow_target.global_position.y
	# 把目标对齐到死区内最近的整像素，确保小幅越界也能回到边缘。
	var target_y := clampf(camera_y, ceilf(player_y - half_zone), floorf(player_y + half_zone))
	if target_y == camera_y:
		_subpixel_y = 0.0
		return

	# 累积不足一像素的缓动位移，避免镜头在接近目标时提前停住。
	var smoothed_y := lerpf(camera_y + _subpixel_y, target_y, 1.0 - exp(-follow_speed * delta))
	var snapped_y := roundf(smoothed_y)
	_subpixel_y = smoothed_y - snapped_y
	if snapped_y != camera_y:
		global_position.y = snapped_y
		force_update_scroll()


func _process_free_camera(delta: float) -> void:
	var pan := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		pan.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		pan.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		pan.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		pan.y += 1.0
	if pan == Vector2.ZERO:
		return
	var speed_mult := 2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0
	global_position += pan.normalized() * (free_pan_speed * speed_mult / zoom.x) * delta
	force_update_scroll()


func _apply_zoom(target_zoom: float) -> void:
	var old_zoom := zoom.x
	var next_zoom := clampf(target_zoom, min_zoom, max_zoom)
	if is_equal_approx(old_zoom, next_zoom):
		return
	var viewport := get_viewport()
	if viewport != null:
		var mouse_offset := viewport.get_mouse_position() - get_viewport_rect().size * 0.5
		global_position += mouse_offset * (1.0 / old_zoom - 1.0 / next_zoom)
	zoom = Vector2(next_zoom, next_zoom)
	force_update_scroll()


func _set_target_control_suspended(suspended: bool) -> void:
	if not is_instance_valid(follow_target):
		return
	var basic_attack := follow_target.get_node_or_null(^"BasicAttack")
	var time_arts := follow_target.get_node_or_null(^"TimeArts")
	if suspended:
		_saved_target_state = {
			"physics": follow_target.is_physics_processing(),
			"input": follow_target.is_processing_input(),
			"attack_physics": basic_attack.is_physics_processing() if basic_attack != null else false,
			"arts_physics": time_arts.is_physics_processing() if time_arts != null else false,
		}
		follow_target.set_physics_process(false)
		follow_target.set_process_input(false)
		if basic_attack != null:
			basic_attack.set_physics_process(false)
		if time_arts != null:
			time_arts.set_physics_process(false)
		var input_buffer := get_node_or_null("/root/InputBuffer")
		if input_buffer != null and input_buffer.has_method(&"clear"):
			input_buffer.clear(follow_target)
	else:
		if _saved_target_state.is_empty():
			return
		follow_target.set_physics_process(_saved_target_state.get("physics", true))
		follow_target.set_process_input(_saved_target_state.get("input", true))
		if basic_attack != null:
			basic_attack.set_physics_process(_saved_target_state.get("attack_physics", true))
		if time_arts != null:
			time_arts.set_physics_process(_saved_target_state.get("arts_physics", true))


func _build_hint_layer() -> void:
	_hint_layer = CanvasLayer.new()
	_hint_layer.name = "FreeCameraHint"
	_hint_layer.layer = 10
	_hint_layer.visible = false
	var anchor := Control.new()
	anchor.set_anchors_preset(Control.PRESET_TOP_WIDE)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_layer.add_child(anchor)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	center.offset_top = 10.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(center)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.11, 0.84)
	style.border_color = Color(0.42, 0.72, 0.92, 0.9)
	style.set_border_width_all(1)
	style.set_content_margin_all(6)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(panel)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = "自由视角  [9] 跟随玩家  [WASD/方向键/拖拽] 移动  [滚轮] 缩放"
	label.add_theme_font_size_override(&"font_size", 14)
	label.add_theme_color_override(&"font_color", Color(0.86, 0.95, 1.0, 1.0))
	panel.add_child(label)
	add_child(_hint_layer)
