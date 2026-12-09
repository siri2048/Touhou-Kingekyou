extends Node2D

const SuspendedKnife := preload("res://player/suspended_knife.gd")
const CAPACITY := 100.0
const ACTIONS: Array[StringName] = [&"suspend_knives", &"time_step", &"private_square"]

@export_range(0.0, 100.0, 1.0) var starting_energy := 100.0
@export var parry_reward := 15.0
@export var kill_reward := 10.0
@export_group("Suspended Knives")
@export var knife_cost := 20.0
@export_range(0.1, 10.0, 0.1) var knife_hold_time := 3.0
@export_group("Time Step")
@export var step_distance := 112.0
@export var step_dash_cost := 0.3
@export_group("Private Square")
@export var field_cost := 60.0
@export_range(0.1, 10.0, 0.1) var field_duration := 2.0
@export_range(16.0, 640.0, 1.0) var field_radius := 168.0
@export_range(0.05, 1.0, 0.01) var field_rate := 0.35

@onready var actor := get_parent() as CharacterBody2D
var energy := 0.0
var knives_left := 0.0
var field_left := 0.0
var _field_center := Vector2.ZERO
var _knives: Array[SuspendedKnife] = []
var _parry_rewarded := false
var _step_origin := Vector2.ZERO
var _step_end := Vector2.ZERO
var _step_left := 0.0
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
	if knives_left > 0.0:
		knives_left = maxf(0.0, knives_left - delta)
		if knives_left == 0.0:
			_release_knives()
	if field_left > 0.0 or _step_left > 0.0:
		field_left = maxf(0.0, field_left - delta)
		_step_left = maxf(0.0, _step_left - delta)
		queue_redraw()
	for action in ACTIONS:
		if action not in _buffered and not Input.is_action_just_pressed(action):
			continue
		match action:
			&"suspend_knives": _toggle_knives()
			&"time_step": _time_step()
			&"private_square": _cast_field()
	_buffered.clear()


func begin_parry() -> void:
	_parry_rewarded = false


func reward_parry() -> void:
	if not _parry_rewarded:
		_parry_rewarded = true
		gain_energy(parry_reward)


func gain_energy(amount: float) -> void:
	energy = clampf(energy + amount, 0.0, CAPACITY)


func rate_at(point: Vector2) -> float:
	if field_left > 0.0 and point.distance_squared_to(_field_center) <= field_radius * field_radius:
		return field_rate
	return 1.0


func _toggle_knives() -> void:
	if not _knives.is_empty():
		_release_knives()
		return
	if energy < knife_cost:
		return
	var combat := actor.get_node(^"BasicAttack") as BasicAttack
	var direction := combat.input_attack_direction()
	var origin: Vector2 = actor.hurtbox.global_position
	var hit_targets: Array[Node] = []
	var space := actor.get_world_2d().direct_space_state
	for lane in [0.0, -14.0, 14.0]:
		var point := origin + direction * 30.0 + direction.orthogonal() * float(lane)
		var ray := PhysicsRayQueryParameters2D.create(origin, point, 1)
		ray.hit_from_inside = true
		if not space.intersect_ray(ray).is_empty():
			continue
		var knife := SuspendedKnife.new()
		knife.top_level = true
		knife.wielder = actor
		knife.direction = direction
		knife.hit_targets = hit_targets
		add_child(knife)
		knife.global_position = point
		knife.global_rotation = direction.angle()
		_knives.append(knife)
	if not _knives.is_empty():
		gain_energy(-knife_cost)
		knives_left = knife_hold_time


func _release_knives() -> void:
	for knife in _knives:
		knife.launch()
	_knives.clear()
	knives_left = 0.0


func _time_step() -> void:
	var combat := actor.get_node(^"BasicAttack") as BasicAttack
	if not actor._can_dash() or actor.dash_time_left + 0.000001 < step_dash_cost \
			or (combat.is_attacking and not combat.knives_in_flight) or combat.has_pending_attack():
		return
	var direction: Vector2 = actor._get_dash_direction()
	if actor.is_on_floor() and direction.y > 0.0:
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
	_step_origin = origin + Vector2(0, -28)
	_step_end = actor.hurtbox.global_position
	_step_left = 0.25
	queue_redraw()


func _cast_field() -> void:
	if field_left > 0.0 or energy < field_cost:
		return
	gain_energy(-field_cost)
	_field_center = actor.global_position
	field_left = field_duration
	queue_redraw()


func _clear() -> void:
	for knife in get_children():
		knife.queue_free()
	_knives.clear()
	_buffered.clear()
	knives_left = 0.0
	field_left = 0.0
	_step_left = 0.0
	queue_redraw()


func _draw() -> void:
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
	if _step_left > 0.0:
		var origin := to_local(_step_origin)
		var fade := _step_left / 0.25
		draw_line(origin, to_local(_step_end), Color(0.53, 0.82, 1, 0.6 * fade), 2.0, true)
		draw_rect(Rect2(origin - Vector2(5, 8), Vector2(10, 16)), Color(0.79, 0.91, 1, fade), false, 1.5)
