extends Camera2D

const DEAD_ZONE_HEIGHT_RATIO := 0.2

@export var follow_target: Node2D
@export_range(0.1, 30.0, 0.1) var follow_speed := 10.0
## 场景加载时用主角出生位置初始化纵向取景。
@export var center_y_on_spawn := false

@export_group("Follow Boundaries")
## 可用 Marker2D 为瓦片墙补充左边界。
@export var left_limit_markers: Array[Marker2D] = []
## 可用 Marker2D 为瓦片墙补充右边界。
@export var right_limit_markers: Array[Marker2D] = []
## 横跨游戏画面的底部空气墙参与下缘限位。
@export var limit_to_floor := false

@export_group("Debug Free Camera")
@export var free_camera_enabled: bool = true
@export_range(60.0, 1200.0, 10.0) var free_pan_speed: float = 360.0
@export_range(0.1, 2.0, 0.05) var min_zoom: float = 0.25
@export_range(1.0, 8.0, 0.1) var max_zoom: float = 4.0
@export_range(1.02, 2.0, 0.02) var zoom_step: float = 1.12

var is_free_camera: bool = false
var _follow_y := 0.0
var _follow_zoom := Vector2.ONE
var _playfield: Control
var _static_wall_shapes: Array[CollisionShape2D] = []
var _is_dragging: bool = false
var _saved_target_state: Dictionary = {}
var _hint_layer: CanvasLayer


func _ready() -> void:
	var initial_y := global_position.y
	if center_y_on_spawn and is_instance_valid(follow_target):
		initial_y = follow_target.global_position.y
	_follow_y = roundf(initial_y)
	_follow_zoom = zoom
	_playfield = get_tree().get_first_node_in_group(&"playfield_frame") as Control
	get_viewport().size_changed.connect(_on_playfield_changed)
	if is_instance_valid(_playfield):
		_playfield.item_rect_changed.connect(_on_playfield_changed)
		_playfield.visibility_changed.connect(_on_playfield_changed)
	for node in get_parent().find_children("*", "CollisionShape2D", true, false):
		_track_static_wall(node)
	get_tree().node_added.connect(_track_static_wall)
	get_tree().node_removed.connect(_untrack_static_wall)
	_update_follow_view()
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
	if enabled:
		_set_target_control_suspended(true)
		if is_instance_valid(_hint_layer):
			_hint_layer.visible = true
	else:
		_set_target_control_suspended(false)
		_saved_target_state.clear()
		zoom = _follow_zoom
		_snap_follow_y()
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
	else:
		_update_follow_view(delta)


func set_feedback_offset(value: Vector2) -> void:
	offset = value
	if is_processing() and not is_free_camera:
		_update_follow_view()
	else:
		force_update_scroll()


func _on_playfield_changed() -> void:
	if is_processing() and not is_free_camera:
		_update_follow_view()


func snap_follow_center() -> void:
	_snap_follow_y()
	reset_smoothing()
	reset_physics_interpolation()
	force_update_scroll()


func _snap_follow_y() -> void:
	if is_instance_valid(follow_target):
		_follow_y = roundf(follow_target.global_position.y)
	_update_follow_view()


func _update_follow_view(delta: float = 0.0) -> void:
	if not is_inside_tree() or not is_instance_valid(follow_target):
		return
	var target := follow_target.global_position
	var viewport_rect := get_viewport_rect()
	var playfield_rect := viewport_rect
	if is_instance_valid(_playfield) and _playfield.is_visible_in_tree():
		var visible_rect := viewport_rect.intersection(_playfield.get_global_rect())
		if visible_rect.has_area():
			playfield_rect = visible_rect

	var target_body := follow_target as CollisionObject2D
	var collision_mask := target_body.collision_mask if target_body != null else 1
	var limits := _find_horizontal_limits(target, collision_mask)
	var left := limits.x
	var right := limits.y
	# 两堵墙之间放不下完整画面时，等比缩放到刚好放得下。
	var fit := maxf(1.0, playfield_rect.size.x / (maxf(right - left, 1.0) * _follow_zoom.x))
	var follow_zoom := _follow_zoom * fit
	if zoom != follow_zoom:
		zoom = follow_zoom
	if delta > 0.0:
		_advance_follow_y(target.y, viewport_rect.size.y, delta)
	var half_width := playfield_rect.size.x / (2.0 * zoom.x)
	var min_x := left + half_width
	var max_x := maxf(min_x, right - half_width)
	var target_x := roundf(target.x)
	# 与视野等宽或更窄的房间使用固定基准，保留横向震屏。
	var can_scroll_x := max_x - min_x > 1.0
	var unshaken_x := clampf(target_x, min_x, max_x) if can_scroll_x else min_x
	var vertical_limits := _find_vertical_limits(target.y, unshaken_x - half_width, unshaken_x + half_width, collision_mask)
	var half_height := playfield_rect.size.y / (2.0 * zoom.y)
	var min_y := vertical_limits.x + half_height
	var max_y := maxf(min_y, vertical_limits.y - half_height)
	_follow_y = clampf(_follow_y, min_y, max_y)
	# 纵向跟随基准独立于震屏，实际画面边缘也受限位约束。
	var center_y := clampf(roundf(_follow_y) + offset.y, min_y, max_y) - offset.y
	var center := Vector2(unshaken_x, center_y)
	if can_scroll_x:
		# 宽房间内用加上震屏的坐标限位，避免向外震屏越过空气墙。
		center.x = clampf(target_x + offset.x, min_x, max_x) - offset.x
	global_position = center + (viewport_rect.get_center() - playfield_rect.get_center()) / zoom
	force_update_scroll()


func _advance_follow_y(player_y: float, viewport_height: float, delta: float) -> void:
	var camera_y := roundf(_follow_y)
	var half_zone := maxf(0.5, viewport_height * DEAD_ZONE_HEIGHT_RATIO * 0.5 / zoom.y)
	# 玩家离开死区时，只移动到让玩家回到死区内的最近整像素。
	var target_y := clampf(camera_y, ceilf(player_y - half_zone), floorf(player_y + half_zone))
	if target_y == camera_y:
		_follow_y = camera_y
	else:
		# 保留不足一像素的位移，避免缓动提前停住。
		_follow_y = lerpf(_follow_y, target_y, 1.0 - exp(-follow_speed * delta))


func _track_static_wall(node: Node) -> void:
	if node is CollisionShape2D and node.get_parent() is StaticBody2D \
			and is_inside_tree() and get_parent().is_ancestor_of(node):
		_static_wall_shapes.append(node)


func _untrack_static_wall(node: Node) -> void:
	if node is CollisionShape2D:
		_static_wall_shapes.erase(node)


func _is_blocking_wall(collider: CollisionShape2D, collision_mask: int) -> bool:
	var body := collider.get_parent() as StaticBody2D
	return not collider.disabled and not collider.one_way_collision \
		and (body.collision_layer & collision_mask) != 0


func _find_horizontal_limits(target: Vector2, collision_mask: int) -> Vector2:
	var limits := Vector2(-INF, INF)
	for marker in left_limit_markers:
		if is_instance_valid(marker) and marker.global_position.x <= target.x:
			limits.x = maxf(limits.x, marker.global_position.x)
	for marker in right_limit_markers:
		if is_instance_valid(marker) and marker.global_position.x >= target.x:
			limits.y = minf(limits.y, marker.global_position.x)

	for collider in _static_wall_shapes:
		if not _is_blocking_wall(collider, collision_mask):
			continue
		var shape := collider.shape
		if shape is RectangleShape2D:
			var bounds: Rect2 = collider.global_transform * shape.get_rect()
			# 用玩家所在高度找左右的墙面，开放的通道仍可卷动。
			if target.y <= bounds.position.y or target.y >= bounds.end.y:
				continue
			if bounds.end.x <= target.x:
				limits.x = maxf(limits.x, bounds.end.x)
			elif bounds.position.x >= target.x:
				limits.y = minf(limits.y, bounds.position.x)
		elif shape is WorldBoundaryShape2D:
			var tangent := collider.global_transform.basis_xform(shape.normal.orthogonal())
			if not is_zero_approx(tangent.x):
				continue
			var wall_x := collider.to_global(shape.normal * shape.distance).x
			var inward_x := collider.global_transform.basis_xform(shape.normal).x
			if inward_x > 0.0 and wall_x <= target.x:
				limits.x = maxf(limits.x, wall_x)
			elif inward_x < 0.0 and wall_x >= target.x:
				limits.y = minf(limits.y, wall_x)
	return limits


func _find_vertical_limits(player_y: float, view_left: float, view_right: float, collision_mask: int) -> Vector2:
	var limits := Vector2(-INF, INF)
	for collider in _static_wall_shapes:
		if not _is_blocking_wall(collider, collision_mask):
			continue
		var shape := collider.shape
		if shape is RectangleShape2D:
			var bounds: Rect2 = collider.global_transform * shape.get_rect()
			# 只采用横跨游戏画面的顶墙和底墙。
			if bounds.position.x > view_left or bounds.end.x < view_right:
				continue
			if bounds.end.y <= player_y:
				limits.x = maxf(limits.x, bounds.end.y)
			elif limit_to_floor and bounds.position.y >= player_y:
				limits.y = minf(limits.y, bounds.position.y)
		elif shape is WorldBoundaryShape2D:
			var tangent := collider.global_transform.basis_xform(shape.normal.orthogonal())
			if not is_zero_approx(tangent.y):
				continue
			var inward_y := collider.global_transform.basis_xform(shape.normal).y
			var wall_y := collider.to_global(shape.normal * shape.distance).y
			if inward_y > 0.0 and wall_y <= player_y:
				limits.x = maxf(limits.x, wall_y)
			elif limit_to_floor and inward_y < 0.0 and wall_y >= player_y:
				limits.y = minf(limits.y, wall_y)
	return limits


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
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.add_theme_stylebox_override(&"panel", preload("res://ui/dark_ages/frame_small.tres"))
	center.add_child(panel)
	var keycap_script := preload("res://ui/keycap_icon.gd")
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 4)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var make_lbl := func(t: String) -> Label:
		var lbl := Label.new()
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.text = t
		lbl.add_theme_font_size_override(&"font_size", 14)
		lbl.add_theme_color_override(&"font_color", Color(0.86, 0.95, 1.0, 1.0))
		return lbl
	var make_gap := func(w: float) -> Control:
		var g := Control.new()
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.custom_minimum_size = Vector2(w, 0.0)
		return g
	row.add_child(make_lbl.call("自由视角"))
	row.add_child(make_gap.call(6.0))
	var kp9: Array[Key] = [KEY_KP_9]
	row.add_child(keycap_script.make("9", 0.95, 0.0, kp9))
	row.add_child(make_lbl.call("跟随玩家"))
	row.add_child(make_gap.call(6.0))
	for k in ["W", "A", "S", "D"]:
		row.add_child(keycap_script.make(k, 0.95))
	row.add_child(make_lbl.call("/"))
	for k in ["ARROWUP", "ARROWLEFT", "ARROWDOWN", "ARROWRIGHT"]:
		row.add_child(keycap_script.make(k, 0.95))
	row.add_child(make_lbl.call("/拖拽 移动"))
	row.add_child(make_gap.call(6.0))
	row.add_child(make_lbl.call("滚轮 缩放"))
	panel.add_child(row)
	add_child(_hint_layer)
