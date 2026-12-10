extends Node2D

const SuspendedKnife := preload("res://player/suspended_knife.gd")
const SpriteFx := preload("res://common/skill_sprite_fx.gd")
const BLINK_DEPARTURE := preload("res://assets/vfx/time_arts/blink_departure.tres")
const BLINK_ARRIVAL := preload("res://assets/vfx/time_arts/blink_arrival.tres")
const TIME_FIELD := preload("res://assets/vfx/time_arts/time_field.tres")
const FIELD_WINDUP_FRAMES := preload("res://assets/vfx/time_arts/field_windup.tres")
const KNIFE_WINDUP_FRAMES := preload("res://assets/vfx/time_arts/knife_windup.tres")
const STEP_WINDUP_FRAMES := preload("res://assets/vfx/time_arts/step_windup.tres")
const PARRY_WINDUP_FRAMES := preload("res://assets/vfx/time_arts/parry_windup.tres")
const CAPACITY := 100.0
const TILE_SIZE := 32.0
const FALLBACK_AIM_TILES := 1.5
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
@export var step_distance := 112.0
@export var step_dash_cost := 0.3
@export_group("Private Square")
@export var field_cost := 60.0
@export_range(0.0, 1.0, 0.01) var field_windup := 0.22
@export_range(0.1, 10.0, 0.1) var field_duration := 2.0
@export_range(16.0, 640.0, 1.0) var field_radius := 168.0
@export_range(0.05, 1.0, 0.01) var field_rate := 0.35

@onready var actor := get_parent() as CharacterBody2D
var energy := 0.0
var knife_cast_left := 0.0
var step_cast_left := 0.0
var field_left := 0.0
var field_cast_left := 0.0
var _field_center := Vector2.ZERO
var _knives: Array[SuspendedKnife] = []
var _knife_facing := Vector2.RIGHT
var _knife_target := Vector2.ZERO
var _knife_target_enemy: EnemyBase = null
var _step_direction := Vector2.RIGHT
var _parry_rewarded := false
var _parry_cue: AnimatedSprite2D
var _knife_cue: AnimatedSprite2D
var _step_cue: AnimatedSprite2D
var _field_fx: AnimatedSprite2D
var _field_cue: AnimatedSprite2D
var _buffered: Array[StringName] = []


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
		if field_left == 0.0 and is_instance_valid(_field_fx):
			_field_fx.hide()
			_field_fx.queue_free()
			_field_fx = null
		queue_redraw()
	if field_cast_left > 0.0:
		_advance_field_cast(delta)
	for action in ACTIONS:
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


func reward_parry() -> void:
	_clear_cue(_parry_cue)
	_parry_cue = null
	if not _parry_rewarded:
		_parry_rewarded = true
		gain_energy(parry_reward)


func gain_energy(amount: float) -> void:
	energy = clampf(energy + amount, 0.0, CAPACITY)


func rate_at(point: Vector2) -> float:
	if field_left > 0.0 and point.distance_squared_to(_field_center) <= field_radius * field_radius:
		return field_rate
	return 1.0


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
	return is_instance_valid(enemy) and not enemy.is_queued_for_deletion() \
		and enemy is EnemyBase and enemy.state != EnemyBase.State.DEAD \
		and is_instance_valid(enemy.hurtbox)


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
	if origin.distance_squared_to(actor.global_position) < 1.0:
		return
	actor._set_dash_time(actor.dash_time_left - step_dash_cost)
	actor.velocity = Vector2.ZERO
	actor.can_cut_jump = false
	if direction.x != 0.0:
		actor.animated_sprite.flip_h = direction.x > 0.0
	var scene := get_tree().current_scene
	var depart := SpriteFx.play_at(scene, BLINK_DEPARTURE, origin, Vector2(32, 72), 1.0, 2.4)
	depart.name = "TimeStepDeparture"
	depart.set_frame_and_progress(1, 0.0)
	var arrive := SpriteFx.play_at(scene, BLINK_ARRIVAL, actor.global_position, Vector2(20, 57), 1.1, 2.5)
	arrive.name = "TimeStepArrival"
	arrive.set_frame_and_progress(5, 0.0)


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
	_field_cue = SpriteFx.make(FIELD_WINDUP_FRAMES, Vector2(48, 32))
	_field_cue.name = "PrivateSquareWindup"
	_field_cue.top_level = true
	_field_cue.z_as_relative = false
	_field_cue.z_index = -1
	_field_cue.scale = Vector2(field_radius / 43.0, field_radius / 25.0)
	add_child(_field_cue)
	_field_cue.global_position = _field_center
	queue_redraw()


func _advance_field_cast(delta: float) -> void:
	field_cast_left = maxf(0.0, field_cast_left - delta)
	if field_cast_left <= 0.000001:
		field_cast_left = 0.0
		_field_cue.hide()
		_field_cue.queue_free()
		_field_cue = null
		_activate_field()
		return
	var progress := 1.0 - field_cast_left / field_windup
	var count := FIELD_WINDUP_FRAMES.get_frame_count(&"default")
	_field_cue.frame = clampi(floori(progress * count), 0, count - 1)
	queue_redraw()


func _activate_field() -> void:
	field_left = field_duration
	_field_fx = SpriteFx.make(TIME_FIELD, Vector2(48, 31))
	_field_fx.name = "PrivateSquareCircle"
	_field_fx.top_level = true
	_field_fx.z_as_relative = false
	_field_fx.z_index = -1
	# 贴图内侧的椭圆拉成圆形，实际边界由上方倒计时环标明。
	_field_fx.scale = Vector2(field_radius / 43.0, field_radius / 25.0)
	_field_fx.modulate = Color(0.75, 0.95, 1.15, 0.65)
	add_child(_field_fx)
	_field_fx.global_position = _field_center
	_field_fx.play(&"default")
	queue_redraw()


func _clear() -> void:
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
	queue_redraw()


func _draw() -> void:
	if field_cast_left > 0.0:
		var cast_progress := 1.0 - field_cast_left / field_windup
		draw_arc(to_local(_field_center), field_radius, -PI / 2, -PI / 2 + TAU * cast_progress,
			72, Color(0.62, 0.92, 1.0, 0.85), 2.0, true)
	if field_left > 0.0:
		var center := to_local(_field_center)
		var timer := field_left / maxf(field_duration, 0.01)
		draw_circle(center, field_radius, Color(0.17, 0.49, 0.82, 0.09))
		draw_arc(center, field_radius, 0, TAU, 96, Color(0.44, 0.76, 1, 0.36), 1.0, true)
		draw_arc(center, field_radius - 5, -PI / 2, -PI / 2 + TAU * timer,
			96, Color(0.60, 0.86, 1.0, 0.78), 2.0, true)
		for tick in range(12):
			var axis := Vector2.from_angle(TAU * tick / 12.0)
			draw_line(center + axis * (field_radius - 15), center + axis * (field_radius - 9),
				Color(0.64, 0.85, 1.0, 0.55), 1.0, true)
