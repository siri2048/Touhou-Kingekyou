extends EnemyBase

const PlatformNavigator := preload("res://enemies/platform_navigator.gd")
const AttackVfx := preload("res://enemies/enemy_attack_vfx.gd")
enum AttackPhase { CHASE, WINDUP, SWING, RECOVER }

@export var move_speed: float = 135.0
@export var attack_distance: float = 64.0
@export var windup_time: float = 0.30
@export var swing_time: float = 0.16
@export var recovery_time: float = 0.55
@export var jump_speed: float = 360.0
@export var flight_speed: float = 190.0
@export var flight_duration: float = 1.6
@export var flight_recovery_rate: float = 0.8
@export_range(0.1, 5.0, 0.1) var parry_stagger_duration: float = 1.2
## 每次攻击命中消耗一条命，生命条数不改变攻击伤害。
@export_range(1, 10, 1) var life_count: int = 1
@export_group("Navigation")
@export_range(1.0, 2048.0, 1.0) var engage_distance := 512.0
@export_range(1.0, 2048.0, 1.0) var disengage_distance := 640.0
## 基础活动范围；纵向搜索空间会包含当前敌人和目标所在的楼层。
@export var navigation_bounds := Rect2(-320, -312, 640, 632)
@export_range(0.2, 3.0, 0.1) var repath_interval: float = 0.8
@export_range(256, 10000, 128) var navigation_search_limit: int = 2400
@export_range(1, 96, 1) var navigation_nodes_per_frame: int = 24
@export var show_navigation_path: bool = false

@onready var weapon: Hitbox = $AttackHitbox
@onready var _weapon_shape := $AttackHitbox/CollisionShape2D.shape as RectangleShape2D

var phase := AttackPhase.CHASE
var _phase_time: float = 0.0
var _facing: float = -1.0
var flight_time_left: float = 0.0
var lives_left: int = 1
var _life_invulnerability: float = 0.0
var _engaged := false
var _navigator := PlatformNavigator.new()
var _route: Array[Dictionary] = []
var _route_index := 0
var _action_left := 0.0
var _repath_left := 0.0
var _route_age := 0.0
var _route_target := Vector2.ZERO
var _attack_vfx: Node2D


func _ready() -> void:
	super._ready()
	# 在玩家的攻击判定和双方伤害查询之前更新本帧的出刀状态。
	process_physics_priority = -1
	weapon.owner_actor = self
	weapon.set_melee_body($CollisionShape2D)
	hurtbox.trade_weapon = weapon
	flight_time_left = flight_duration
	lives_left = life_count
	_setup_attack_vfx()


func _setup_attack_vfx() -> void:
	_attack_vfx = AttackVfx.new()
	add_child(_attack_vfx)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	var time_rate := _time_rate()
	delta *= time_rate
	if _life_invulnerability > 0.0:
		_life_invulnerability = maxf(0.0, _life_invulnerability - delta)
		hurtbox.is_invincible = _life_invulnerability > 0.0
	velocity += get_gravity() * delta
	if is_on_floor():
		flight_time_left = minf(flight_duration, flight_time_left + delta * flight_recovery_rate)
	if state == State.STAGGERED:
		stagger_time_left = maxf(0.0, stagger_time_left - delta)
		velocity.x = 0.0
		if stagger_time_left == 0.0:
			state = State.IDLE
	elif _tracks_player():
		_update_attack(delta)
	else:
		weapon.deactivate()
		phase = AttackPhase.CHASE
		velocity.x = 0.0
	_move_at_time_rate(time_rate)
	if _attack_vfx != null:
		_attack_vfx.advance(phase, _phase_time, _facing)
	queue_redraw()


func is_ai_engaged() -> bool:
	return _engaged

func _tracks_player() -> bool:
	var distance_limit := maxf(engage_distance, disengage_distance) if _engaged else engage_distance
	if is_instance_valid(target_player) and not target_player.is_dead \
			and global_position.distance_squared_to(target_player.global_position) <= distance_limit * distance_limit:
		_engaged = true
		return true
	if _engaged:
		_engaged = false
		_reset_navigation()
	return false


func _update_attack(delta: float) -> void:
	if phase == AttackPhase.CHASE:
		var offset := target_player.global_position - global_position
		if absf(offset.x) > 1.0:
			_facing = signf(offset.x)
		hit_flash_sprite.flip_h = _facing > 0.0
		var blocked := not weapon.has_clear_path_to(target_player.hurtbox.global_position)
		if absf(offset.x) <= attack_distance and absf(offset.y) <= 30.0 and not blocked:
			velocity.x = 0.0
			_reset_navigation()
			# 从身体中心向前延伸半个碰撞箱，让近身与远端都有效。
			weapon.position.x = _facing * _weapon_shape.size.x * 0.5
			weapon.attack_direction = Vector2(_facing, 0.0)
			phase = AttackPhase.WINDUP
			_phase_time = windup_time
		else:
			_follow_route(delta)
		return
	_phase_time -= delta
	if _phase_time > 0.000001:
		return
	match phase:
		AttackPhase.WINDUP:
			phase = AttackPhase.SWING
			_phase_time = swing_time
			weapon.activate()
			var sfx := get_node_or_null("/root/Sfx")
			if sfx != null:
				sfx.play(&"enemy_slash")
		AttackPhase.SWING:
			weapon.deactivate()
			phase = AttackPhase.RECOVER
			_phase_time = recovery_time
		AttackPhase.RECOVER:
			phase = AttackPhase.CHASE
			_reset_navigation()


func _follow_route(delta: float) -> void:
	_repath_left = maxf(0.0, _repath_left - delta)
	_route_age += delta
	var goal := target_player.global_position
	# 平地走近无需启动全图搜索；身体能通过且一路有地面才走直线。
	if _can_walk_directly(goal):
		_reset_navigation()
		velocity.x = signf(goal.x - global_position.x) * move_speed
		return
	# 遮挡不取消目标；玩家移动也不立即丢弃正在执行的跳跃/飞行路线。
	# 先完成当前动作，在可落脚处再更新目的地，避免反复规划却始终不移动。
	if _navigator.searching:
		velocity.x = 0.0
		if global_position.distance_to(_navigator.origin) > 20.0:
			_start_navigation(goal)
			return
		_navigator.advance(navigation_nodes_per_frame)
		if not _navigator.searching:
			if global_position.distance_to(_navigator.origin) <= 20.0:
				_route = _navigator.path.duplicate()
			_route_index = 0
			_action_left = 0.0
			_route_age = 0.0
			_repath_left = 0.6 if _route.is_empty() else (repath_interval if _navigator.path_complete else 0.0)
		return
	if _route_index >= _route.size():
		velocity.x = 0.0
		if _repath_left <= 0.0:
			_start_navigation(goal)
		return
	var action := _route[_route_index]
	if _action_left <= 0.0:
		_action_left = action.duration
	velocity.x = float(action.direction) * move_speed
	if float(action.direction) != 0.0:
		_facing = action.direction
		hit_flash_sprite.flip_h = _facing > 0.0
	if action.boost:
		if is_on_floor():
			velocity.y = -jump_speed
		elif flight_time_left > 0.0 and velocity.y > -flight_speed:
			velocity.y = -flight_speed
			flight_time_left = maxf(0.0, flight_time_left - delta)
	_action_left -= delta
	if _action_left <= 0.0001:
		# 执行偏差（新增障碍、被击退等）不能继续沿过期路线顶墙。
		if global_position.distance_to(action.p) > 26.0 or (
			is_on_floor() and _route_age > repath_interval and goal.distance_to(_route_target) > 16.0):
			_reset_navigation()
		else:
			_route_index += 1


func _can_walk_directly(goal: Vector2) -> bool:
	if not is_on_floor() or absf(goal.y - global_position.y) > 4.0:
		return false
	var distance := goal.x - global_position.x
	if test_move(global_transform, Vector2(distance, 0.0)):
		return false
	var space := get_world_2d().direct_space_state
	var samples := maxi(1, ceili(absf(distance) / 16.0))
	for sample in range(1, samples + 1):
		var foot := global_position + Vector2(distance * float(sample) / samples, 0.0)
		var ray := PhysicsRayQueryParameters2D.create(foot + Vector2(0, -2), foot + Vector2(0, 6), collision_mask)
		if space.intersect_ray(ray).is_empty():
			return false
	return true


func _start_navigation(goal: Vector2) -> void:
	_route_target = goal
	_route_age = 0.0
	var left := minf(navigation_bounds.position.x, minf(global_position.x, goal.x) - 160.0)
	var right := maxf(navigation_bounds.end.x, maxf(global_position.x, goal.x) + 160.0)
	var top := minf(navigation_bounds.position.y, minf(global_position.y, goal.y) - 128.0)
	var bottom := maxf(navigation_bounds.end.y, maxf(global_position.y, goal.y) + 128.0)
	var search_bounds := Rect2(left, top, right - left, bottom - top)
	_navigator.begin(self, goal, search_bounds, navigation_search_limit)


func _reset_navigation() -> void:
	_navigator.searching = false
	_route.clear()
	_route_index = 0
	_action_left = 0.0
	_repath_left = 0.0


func on_parried(_parrier: Node2D) -> void:
	if state == State.DEAD:
		return
	weapon.deactivate()
	_reset_navigation()
	phase = AttackPhase.CHASE
	velocity.x = 0.0
	state = State.STAGGERED
	stagger_time_left = parry_stagger_duration
	queue_redraw()


func take_damage(data: AttackData, attacker: Node2D) -> void:
	if state == State.DEAD:
		return
	lives_left -= 1
	show_hit_reaction(attacker, lives_left <= 0)
	hit_received.emit(data, attacker)
	if lives_left <= 0:
		current_hp = 0
		die()
	else:
		# 损失一条命后短暂保护，避免同一刀或多段粒子连续消耗复活次数。
		on_parried(attacker)
		stagger_time_left = 0.35
		_life_invulnerability = 0.2
		hurtbox.is_invincible = true
	queue_redraw()


func die() -> void:
	weapon.deactivate()
	velocity = Vector2.ZERO
	super.die()


func _draw() -> void:
	if show_navigation_path and not _route.is_empty():
		var previous := Vector2.ZERO
		for index in range(_route_index, _route.size()):
			var point := to_local(_route[index].p)
			draw_line(previous, point, Color(0.25, 0.9, 1.0, 0.8), 2.0)
			draw_circle(point, 2.0, Color(0.25, 0.9, 1.0))
			previous = point
	var bar_width := 48.0 / float(maxi(life_count, 1))
	for life in range(life_count):
		var color := Color(0.95, 0.35, 0.32) if life < lives_left else Color(0.14, 0.12, 0.14)
		draw_rect(Rect2(-24.0 + life * bar_width, -66.0, bar_width - 2.0, 4.0), color)


func _stagger_clock_offset() -> Vector2:
	return Vector2(0.0, -80.0)


func _stagger_clock_radius() -> float:
	return 11.0
