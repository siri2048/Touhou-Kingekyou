extends Node2D

const SuspendedKnife := preload("res://player/suspended_knife.gd")
const SpriteFx := preload("res://common/skill_sprite_fx.gd")
const TimeFieldClock := preload("res://common/time_field_clock.gd")
const BLINK_DEPARTURE := preload("res://assets/vfx/time_arts/blink_departure.tres")
const BLINK_ARRIVAL := preload("res://assets/vfx/time_arts/blink_arrival.tres")
const KNIFE_WINDUP_FRAMES := preload("res://assets/vfx/time_arts/knife_windup.tres")
const STEP_WINDUP_FRAMES := preload("res://assets/vfx/time_arts/step_windup.tres")
const PARRY_WINDUP_FRAMES := preload("res://assets/vfx/time_arts/parry_windup.tres")
const CAPACITY := 100.0
const TILE_SIZE := 32.0
const FALLBACK_AIM_TILES := 1.5
const KNIFE_SCREEN_RANGE := 1.5
const KNIFE_COUNT := 3
const ACTIONS: Array[StringName] = [&"suspend_knives", &"time_step", &"private_square"]

@export_range(0.0, 100.0, 1.0) var starting_energy := 100.0
@export var parry_reward := 15.0
@export var kill_reward := 10.0
@export_group("Suspended Knives")
@export var knife_cost := 20.0
@export_range(0.01, 0.5, 0.01) var knife_place_windup := 0.15
@export_group("Time Step")
@export_range(0.01, 0.5, 0.01) var step_windup := 0.10
@export_range(32.0, 1024.0, 1.0, "suffix:px") var step_distance := 224.0
@export_range(0.1, 1.0, 0.01, "suffix:s") var step_trail_duration := 0.32
@export var step_dash_cost := 0.3
@export_group("Private Square")
@export var field_cost := 60.0
@export_range(0.0, 1.0, 0.01) var field_windup := 0.22
@export_range(0.1, 10.0, 0.1) var field_duration := 2.0
@export_range(16.0, 640.0, 1.0) var field_radius := 168.0

## 时停领域生成展开动画时长（秒）。
@export_range(0.05, 1.2, 0.01, "suffix:s") var field_spawn_duration := 0.26
## 时停领域结束消散动画时长（秒）。
@export_range(0.05, 1.5, 0.01, "suffix:s") var field_fade_out_duration := 0.34
## 时停领域边缘柔和羽化宽度（相对半径比例）。
@export_range(0.08, 0.5, 0.01) var field_edge_softness := 0.26

@onready var actor := get_parent() as CharacterBody2D
var energy := 0.0
var knife_cast_left := 0.0
var step_cast_left := 0.0
var field_left := 0.0
var field_cast_left := 0.0
var _field_center := Vector2.ZERO
var _frozen_modes: Dictionary = {}
var _collision_modes: Dictionary = {}
var _field_overlay: CanvasLayer
const TIME_STOP_SOURCE := &"private_square"
var _knives: Array[SuspendedKnife] = []
var _knife_facing := Vector2.RIGHT
var _knife_target := Vector2.ZERO
var _knife_target_enemy: EnemyBase = null
var _step_direction := Vector2.RIGHT
var _parry_rewarded := false
var _parry_cue: AnimatedSprite2D
var _knife_cue: AnimatedSprite2D
var _step_cue: AnimatedSprite2D
var _field_fx: TimeFieldClock
var _field_cue: TimeFieldClock
var _buffered: Array[StringName] = []
@export_flags("离剑之见", "停时瞬步", "个人空间") var unlocked_skills := 7


func has_skill(index: int) -> bool:
	return (unlocked_skills & (1 << index)) != 0


func _ready() -> void:
	process_physics_priority = 2
	z_index = 5
	energy = starting_energy
	actor.died.connect(_clear)
	get_node("/root/Juice").actions_flushed.connect(_buffer_actions)


func _buffer_actions(actions: Array) -> void:
	for action in actions:
		if action in ACTIONS and action not in _buffered:
			_buffered.append(action)


func _physics_process(delta: float) -> void:
	if actor.is_dead:
		return
	if knife_cast_left > 0.0:
		knife_cast_left = maxf(0.0, knife_cast_left - delta)
		if knife_cast_left <= 0.000001:
			knife_cast_left = 0.0
			_deploy_knives()
	if step_cast_left > 0.0:
		step_cast_left = maxf(0.0, step_cast_left - delta)
		if step_cast_left <= 0.000001:
			step_cast_left = 0.0
			_time_step(_step_direction)
	if field_left > 0.0:
		field_left = maxf(0.0, field_left - delta)
		if field_left == 0.0:
			_end_freeze()
			if is_instance_valid(_field_fx):
				_field_fx.begin_disappear()
				_field_fx = null
		elif is_instance_valid(_field_fx):
			_field_fx.set_active_time_left(field_left, field_duration)
	if field_cast_left > 0.0:
		_advance_field_cast(delta)
	for action in ACTIONS:
		if not has_skill(ACTIONS.find(action)):
			continue
		if action not in _buffered and not Input.is_action_just_pressed(action):
			continue
		match action:
			&"suspend_knives": _start_knife_cast()
			&"time_step": _start_step_cast()
			&"private_square": _start_field_cast()
	_buffered.clear()


func begin_parry() -> void:
	_parry_rewarded = false
	_clear_cue(_parry_cue)
	_parry_cue = _play_charge(PARRY_WINDUP_FRAMES, Vector2(32, 28), Vector2(0, -30),
		1.8, minf(actor.parry_window, 0.15))
	_parry_cue.name = "PerfectMaidWindup"


## 一次主动弹反只结算一次奖励与玩家反馈，包括随后自动挡下的攻击。
func reward_parry() -> bool:
	if _parry_rewarded:
		return false
	_parry_rewarded = true
	_clear_cue(_parry_cue)
	_parry_cue = null
	gain_energy(parry_reward)
	return true


func gain_energy(amount: float) -> void:
	energy = clampf(energy + amount, 0.0, CAPACITY)


func rate_at(_point: Vector2) -> float:
	return 0.0 if field_left > 0.0 else 1.0


func _start_knife_cast() -> void:
	if knife_cast_left > 0.0 or has_active_knives() or energy < knife_cost:
		return
	_knife_facing = _horizontal_facing()
	knife_cast_left = knife_place_windup
	_knife_cue = _play_charge(KNIFE_WINDUP_FRAMES, Vector2(32, 28),
		Vector2(0, -28), 1.3, knife_cast_left)
	_knife_cue.name = "KnifePlaceWindup"


func has_active_knives() -> bool:
	for knife in _knives:
		if is_instance_valid(knife):
			return true
	return false


func _horizontal_facing() -> Vector2:
	return Vector2.RIGHT if actor.animated_sprite.flip_h else Vector2.LEFT


func _deploy_knives() -> void:
	_clear_cue(_knife_cue)
	_knife_cue = null
	if energy < knife_cost:
		return
	gain_energy(-knife_cost)
	_knives.clear()
	_knife_target_enemy = null
	var hit_targets: Array[Node] = []
	# 每个等宽扇区抽一个角度，沿整个 90° 范围均匀分布。
	var sector := PI / (2.0 * KNIFE_COUNT)
	for i in range(KNIFE_COUNT):
		var angle := -PI / 4.0 + sector * (float(i) + randf())
		var knife := SuspendedKnife.new()
		knife.top_level = true
		knife.wielder = actor
		knife.rear_offset = (-_knife_facing).rotated(angle) * (3.0 * TILE_SIZE)
		knife.resolve_target = _resolve_knife_target
		knife.hit_targets = hit_targets
		add_child(knife)
		_knives.append(knife)


func _is_lockable_enemy(enemy: Variant) -> bool:
	if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not enemy is EnemyBase:
		return false
	if enemy.state == EnemyBase.State.DEAD or not enemy.is_in_group(&"enemies") \
			or not enemy.is_ai_engaged() or not is_instance_valid(enemy.hurtbox):
		return false
	var target: Hurtbox = enemy.hurtbox
	if target.is_invincible or not target.monitorable or not target.get_collision_layer_value(7):
		return false
	# Expand the real playfield (excluding HUD) around the current camera center.
	var screen: Rect2 = enemy._screen_rect()
	var extent := screen.size * KNIFE_SCREEN_RANGE
	return Rect2(screen.get_center() - extent * 0.5, extent).has_point(target.global_position)


func _find_nearest_enemy(center: Vector2) -> EnemyBase:
	var nearest: EnemyBase = null
	var nearest_distance := INF
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		if not _is_lockable_enemy(enemy):
			continue
		var candidate := enemy as EnemyBase
		var point: Vector2 = candidate.hurtbox.global_position
		var distance := center.distance_squared_to(point)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = candidate
	return nearest


func _resolve_knife_target() -> Vector2:
	var center: Vector2 = actor.hurtbox.global_position
	if not _is_lockable_enemy(_knife_target_enemy):
		_knife_target_enemy = _find_nearest_enemy(center)
	if _knife_target_enemy != null:
		_knife_target = _knife_target_enemy.hurtbox.global_position
	else:
		_knife_target = center + _horizontal_facing() * (FALLBACK_AIM_TILES * TILE_SIZE)
	return _knife_target


func _can_step(direction: Vector2) -> bool:
	var combat := actor.get_node(^"BasicAttack") as BasicAttack
	return actor._can_dash() and actor.dash_time_left + 0.000001 >= step_dash_cost \
		and (not combat.is_attacking or combat.knives_in_flight) and not combat.has_pending_attack() \
		and (not actor.is_on_floor() or direction.y <= 0.0)


func _start_step_cast() -> void:
	var direction: Vector2 = actor._get_dash_direction()
	if step_cast_left > 0.0 or not _can_step(direction):
		return
	_step_direction = direction
	step_cast_left = step_windup
	_step_cue = _play_charge(STEP_WINDUP_FRAMES, Vector2(32, 34), Vector2(0, -28), 1.55, step_cast_left)
	_step_cue.name = "TimeStepWindup"


func _time_step(direction: Vector2) -> void:
	_clear_cue(_step_cue)
	_step_cue = null
	if not _can_step(direction):
		return
	var origin := actor.global_position
	# 使用身体的连续碰撞检测，在第一个障碍前结束瞬步。
	actor.move_and_collide(direction * step_distance)
	if origin.distance_squared_to(actor.global_position) < 4.0:
		return
	actor._set_dash_time(actor.dash_time_left - step_dash_cost)
	actor.velocity = Vector2.ZERO
	actor.can_cut_jump = false
	if direction.x != 0.0:
		actor.animated_sprite.flip_h = direction.x > 0.0
	var scene := self
	_draw_step_trail(origin, actor.global_position)
	var depart := SpriteFx.play_at(scene, BLINK_DEPARTURE, origin, Vector2(32, 72), 1.0, 2.4)
	depart.name = "TimeStepDeparture"
	depart.set_frame_and_progress(1, 0.0)
	var arrive := SpriteFx.play_at(scene, BLINK_ARRIVAL, actor.global_position, Vector2(20, 57), 1.1, 2.5)
	arrive.name = "TimeStepArrival"
	arrive.set_frame_and_progress(5, 0.0)


func _draw_step_trail(origin: Vector2, destination: Vector2) -> void:
	var trail := Node2D.new()
	trail.name = "TimeStepTrail"
	trail.top_level = true
	trail.z_index = 6
	add_child(trail)
	trail.global_position = origin + Vector2(0, -28)
	var end := destination - origin
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 0.05))
	taper.add_point(Vector2(0.18, 0.85))
	taper.add_point(Vector2(0.85, 1.0))
	taper.add_point(Vector2(1.0, 0.05))
	for i in range(3):
		var line := Line2D.new()
		line.points = PackedVector2Array([Vector2.ZERO, end * 0.18, end * 0.5, end * 0.85, end])
		line.width = [22.0, 10.0, 3.0][i]
		line.default_color = [Color(0.2, 0.55, 1.0, 0.22), Color(0.4, 0.85, 1.0, 0.65), Color(0.9, 0.98, 1.0, 0.95)][i]
		line.width_curve = taper
		line.antialiased = true
		var mat := CanvasItemMaterial.new()
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		line.material = mat
		trail.add_child(line)
	var tween := trail.create_tween()
	tween.tween_property(trail, "modulate:a", 0.0, step_trail_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(trail.queue_free)


func _play_charge(frames: SpriteFrames, pivot: Vector2, offset: Vector2, size: float, duration: float) -> AnimatedSprite2D:
	var cue := SpriteFx.make(frames, pivot)
	cue.position = offset
	cue.scale = Vector2.ONE * size
	cue.z_index = 1
	add_child(cue)
	cue.animation_finished.connect(cue.queue_free)
	var length := frames.get_frame_count(&"default") / frames.get_animation_speed(&"default")
	cue.play(&"default", length / maxf(duration, 0.001))
	return cue


func _clear_cue(cue: Variant) -> void:
	if is_instance_valid(cue):
		cue.hide()
		cue.queue_free()


func _start_field_cast() -> void:
	if field_cast_left > 0.0 or field_left > 0.0 or energy < field_cost:
		return
	gain_energy(-field_cost)
	_field_center = actor.global_position
	if field_windup <= 0.0:
		_activate_field()
		return
	field_cast_left = field_windup
	_field_cue = TimeFieldClock.new()
	_field_cue.name = "PrivateSquareWindup"
	add_child(_field_cue)
	_field_cue.global_position = _field_center
	_field_cue.setup_windup(field_radius, field_edge_softness)


func _advance_field_cast(delta: float) -> void:
	field_cast_left = maxf(0.0, field_cast_left - delta)
	if field_cast_left <= 0.000001:
		field_cast_left = 0.0
		if is_instance_valid(_field_cue):
			_field_cue.hide()
			_field_cue.queue_free()
		_field_cue = null
		_activate_field()
		return
	var progress := 1.0 - field_cast_left / field_windup
	if is_instance_valid(_field_cue):
		_field_cue.set_windup_progress(progress)


func _activate_field() -> void:
	field_left = field_duration
	_field_fx = TimeFieldClock.new()
	_field_fx.name = "PrivateSquareCircle"
	add_child(_field_fx)
	_field_fx.global_position = _field_center
	_field_fx.setup_active(field_radius, field_duration, field_spawn_duration, field_fade_out_duration, field_edge_softness)
	actor.hurtbox.grant_invincibility(TIME_STOP_SOURCE, INF)
	# Keep the actual physics world intact while suspending gameplay processing.
	var scene := get_tree().current_scene
	_freeze_branch(scene)
	_field_overlay = CanvasLayer.new()
	_field_overlay.layer = 1
	add_child(_field_overlay)
	var tint := ColorRect.new()
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field_overlay.add_child(tint)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(0.26, 0.47, 0.78, 0.0)
	tint.create_tween().tween_property(tint, "color:a", 0.18, field_spawn_duration)


func _freeze_branch(node: Node) -> void:
	# World-space player attacks and effects are explicitly pausable, not frozen.
	if node.is_in_group(&"player_time_active"):
		return
	if node == actor or node is Camera2D or node is CanvasLayer or node is TileMapLayer:
		_frozen_modes[node] = node.process_mode
		if node.process_mode == Node.PROCESS_MODE_INHERIT:
			node.process_mode = Node.PROCESS_MODE_PAUSABLE
		return
	if node is CollisionObject2D:
		_collision_modes[node] = node.disable_mode
		node.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	_frozen_modes[node] = node.process_mode
	for child in node.get_children():
		_freeze_branch(child)
	node.process_mode = Node.PROCESS_MODE_DISABLED


func _end_freeze() -> void:
	for node in _frozen_modes:
		if is_instance_valid(node):
			node.process_mode = _frozen_modes[node]
	_frozen_modes.clear()
	for node in _collision_modes:
		if is_instance_valid(node):
			node.disable_mode = _collision_modes[node]
	_collision_modes.clear()
	if is_instance_valid(actor) and is_instance_valid(actor.hurtbox):
		actor.hurtbox.revoke_invincibility(TIME_STOP_SOURCE)
	if is_instance_valid(_field_overlay):
		_field_overlay.queue_free()
		_field_overlay = null


func _exit_tree() -> void:
	_end_freeze()


func _clear() -> void:
	_end_freeze()
	for child in get_children():
		child.queue_free()
	_knives.clear()
	_knife_target_enemy = null
	_buffered.clear()
	knife_cast_left = 0.0
	step_cast_left = 0.0
	field_left = 0.0
	field_cast_left = 0.0
	_field_fx = null
	_field_cue = null
	_parry_cue = null
	_knife_cue = null
	_step_cue = null
