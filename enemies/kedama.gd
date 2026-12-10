class_name Kedama
extends EnemyBase

enum Kind { WHITE, SPIKED, RED, ROLLING }

const AirNavigator := preload("res://enemies/air_navigator.gd")
const BLOBS := preload("res://assets/characters/kedama/blobs.png")
const FLAME := preload("res://assets/characters/kedama/flame.png")
const BODY_HALF_WIDTH := 12.0
const BODY_HEIGHT := 20.0
const PATROL_RADIUS := 56.0
const HOVER_HEIGHT := 28.0
const HOVER_SPEED := 84.0
const CHASE_FLIGHT_SPEED := 118.0
const WHITE_SPEED := 38.0
const RED_SPEED := 82.0
const RED_JUMP_SPEED := 310.0
const RED_JUMP_MIN_DISTANCE := 112.0
const DETECTION_RANGE := 280.0
const ROLL_SPEED := 172.0
const ROLL_TURN_PAUSE := 0.30
const ROLL_LEVEL_TOLERANCE := 24.0
const ROLL_FLIGHT_TRIGGER_HEIGHT := 48.0
const WALL_RETREAT_TIME := 0.5

@export var kind: Kind = Kind.WHITE

@onready var _sprite: Sprite2D = $Sprite
@onready var _flame: Sprite2D = $Flame
@onready var _contact: Hitbox = $Contact

var _contact_data := AttackData.new()
var _patrol_origin := Vector2.ZERO
var _direction := 1.0
var _jump_cooldown := 0.0
var _red_leaping := false
var _red_alerted := false
var _red_following_detour := false
var _roll_started := false
var _roll_flying := false
var _roll_following_detour := false
var _roll_takeoff_y := 0.0
var _turn_left := 0.0
var _wall_retreat_left := 0.0
var _animation_time := 0.0
var _last_moved_frame := -1
var _air_nav: AirNavigator


func _ready() -> void:
	super._ready()
	# 先移动毛玉，玩家随后用双方本帧的位移检查踩踏。
	process_physics_priority = -1
	_patrol_origin = global_position
	_direction = -1.0 if _patrol_origin.x > 0.0 else 1.0
	if kind == Kind.WHITE or kind == Kind.ROLLING:
		add_to_group(&"stompable")
	_sprite.texture = BLOBS
	_flame.texture = FLAME
	_flame.visible = kind == Kind.RED
	_contact.owner_actor = self
	_contact.allows_melee_trade = false
	_contact_data.is_clashable = false
	_contact_data.is_parryable = false
	if kind == Kind.RED or kind == Kind.ROLLING:
		_air_nav = AirNavigator.new()
		_air_nav.configure(self, $Body)
	if kind != Kind.WHITE:
		_contact.activate(_contact_data)
		_contact.hit_confirmed.connect(_on_contact_hit)
	_update_art(0.0, 0.0)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	var rate := _time_rate()
	var elapsed := delta * rate
	var before_x := global_position.x
	_jump_cooldown = maxf(0.0, _jump_cooldown - elapsed)
	_wall_retreat_left = maxf(0.0, _wall_retreat_left - elapsed)
	if kind == Kind.ROLLING:
		_choose_roll_speed(elapsed)
	elif kind != Kind.RED or _wall_retreat_left > 0.0 or not _fly_red(elapsed):
		_fly_patrol()
	var requested_x := velocity.x
	_move_at_time_rate(rate)
	_last_moved_frame = Engine.get_physics_frames()
	var moved_x := global_position.x - before_x
	if is_on_wall() and requested_x * get_wall_normal().x < -0.01:
		_direction = signf(get_wall_normal().x)
		_red_leaping = false
		_wall_retreat_left = WALL_RETREAT_TIME
		if _air_nav != null:
			_air_nav.clear()
		if kind == Kind.ROLLING:
			_turn_left = ROLL_TURN_PAUSE
	_contact_data.is_parryable = kind == Kind.ROLLING and absf(moved_x) > 0.001
	_update_art(elapsed, moved_x)
	if kind == Kind.SPIKED:
		queue_redraw()


func stomp_motion() -> Vector2:
	return get_position_delta() if _last_moved_frame == Engine.get_physics_frames() else Vector2.ZERO


func _fly_patrol() -> void:
	if _wall_retreat_left <= 0.0 and (global_position.x - _patrol_origin.x) * _direction >= PATROL_RADIUS:
		_direction *= -1.0
	var hover_y := _patrol_origin.y - HOVER_HEIGHT + sin(_animation_time * 5.0) * 3.0
	velocity.x = (RED_SPEED if kind == Kind.RED else WHITE_SPEED) * _direction
	velocity.y = clampf((hover_y - global_position.y) * 6.0, -HOVER_SPEED, HOVER_SPEED)


func _fly_red(delta: float) -> bool:
	if _red_leaping:
		if _jump_cooldown > 0.2 and not is_on_floor() and not is_on_wall():
			velocity.y += get_gravity().y * delta
			return true
		_red_leaping = false
	if not _player_is_alive():
		_air_nav.clear()
		return false
	var offset := target_player.global_position - global_position
	if not _red_alerted:
		if offset.length() > DETECTION_RANGE or not _contact.has_clear_path_to(target_player.hurtbox.global_position):
			return false
		_red_alerted = true

	var waypoint = _air_nav.detour_to(_flight_goal(), target_player.hurtbox.global_position, delta)
	if waypoint != null:
		_red_following_detour = true
		_steer_to_waypoint(waypoint, CHASE_FLIGHT_SPEED, delta)
		return true
	if offset.length() < 28.0:
		_red_following_detour = false

	if _red_following_detour or target_player.global_position.y < _patrol_origin.y - 56.0:
		velocity.x = clampf(offset.x * 4.0, -RED_SPEED, RED_SPEED)
		velocity.y = clampf(offset.y * 6.0, -CHASE_FLIGHT_SPEED, HOVER_SPEED)
		if absf(offset.x) > 2.0:
			_direction = signf(offset.x)
		return true
	if _jump_cooldown <= 0.0 and absf(offset.x) >= RED_JUMP_MIN_DISTANCE and absf(offset.y) <= 96.0:
		_direction = signf(offset.x)
		velocity = Vector2(RED_SPEED * 1.5 * _direction, -RED_JUMP_SPEED)
		_jump_cooldown = 0.9
		_red_leaping = true
		return true
	return false


func _choose_roll_speed(delta: float) -> void:
	velocity.x = 0.0
	if not is_on_floor():
		velocity.y += get_gravity().y * delta
	if not _player_is_alive():
		_roll_flying = false
		_roll_following_detour = false
		_air_nav.clear()
		return
	var offset := target_player.global_position - global_position
	if not _roll_started:
		if absf(offset.y) > ROLL_LEVEL_TOLERANCE or absf(offset.x) > DETECTION_RANGE:
			return
		if not _contact.has_clear_path_to(target_player.hurtbox.global_position):
			return
		_roll_started = true
		_direction = -1.0 if offset.x < 0.0 else 1.0
	var turning := _turn_left > 0.0
	if turning:
		_turn_left = maxf(0.0, _turn_left - delta)
	if _wall_retreat_left <= 0.0 and (is_on_floor() or _roll_flying or _air_nav.has_route()):
		var waypoint = _air_nav.detour_to(_flight_goal(), target_player.hurtbox.global_position, delta)
		if waypoint == null and _roll_following_detour:
			if offset.length() > 20.0:
				waypoint = _flight_goal()
			else:
				_roll_following_detour = false
		if waypoint != null:
			var step: Vector2 = waypoint - global_position
			if step.length_squared() <= 0.01:
				velocity.y = 0.0 if _roll_flying else get_gravity().y * delta
				return
			if not _roll_flying:
				_roll_flying = true
				_roll_takeoff_y = global_position.y
			_roll_following_detour = true
			if turning:
				velocity.y = 0.0
				return
			if absf(step.x) > 2.0 and signf(step.x) != _direction:
				_direction = signf(step.x)
				_turn_left = ROLL_TURN_PAUSE
				velocity.y = 0.0
				return
			_steer_to_waypoint(waypoint, CHASE_FLIGHT_SPEED, delta)
			return
	# 只有从地面起飞。滚出平台的毛玉会先下落，抵达下层后才可以重新飞起。
	if not _roll_flying and is_on_floor() and offset.y < -ROLL_FLIGHT_TRIGGER_HEIGHT \
			and offset.length() <= DETECTION_RANGE and _contact.has_clear_path_to(target_player.hurtbox.global_position):
		_roll_flying = true
		_roll_takeoff_y = global_position.y
	if _roll_flying:
		_roll_flying = target_player.global_position.y < _roll_takeoff_y - ROLL_LEVEL_TOLERANCE \
			and offset.length() <= DETECTION_RANGE
		if _roll_flying:
			velocity.y = clampf(offset.y * 6.0, -CHASE_FLIGHT_SPEED, HOVER_SPEED)
	if turning:
		return
	# 穿过玩家后有一小段转向停顿。保留死区，避免重叠时每帧反复掉头。
	if _wall_retreat_left <= 0.0 and absf(offset.x) > 10.0 and offset.x * _direction < 0.0:
		_direction *= -1.0
		_turn_left = ROLL_TURN_PAUSE
		return
	velocity.x = _direction * ROLL_SPEED


func _flight_goal() -> Vector2:
	# 目标脚底可能紧贴地面，给寻路碰撞体留一点起落间隙。
	return target_player.global_position + Vector2(0, -2.0)


func _steer_to_waypoint(point: Vector2, speed: float, delta: float) -> void:
	var offset := point - global_position
	velocity = offset.limit_length(speed * delta) / maxf(delta, 0.000001)
	if absf(offset.x) > 2.0:
		_direction = signf(offset.x)


func _player_is_alive() -> bool:
	return is_instance_valid(target_player) and not target_player.is_dead


func take_damage(data: AttackData, attacker: Node2D) -> void:
	if state == State.DEAD or attacker != target_player or data.damage <= 0:
		return
	hit_received.emit(data, attacker)
	die()


func on_parried(parrier: Node2D) -> void:
	if kind == Kind.ROLLING and parrier == target_player and _contact_data.is_parryable:
		die()


func die() -> void:
	_contact.deactivate()
	super.die()


func _on_contact_hit(_data: AttackData, _victim: Node2D, _point: Vector2) -> void:
	# 受击无敌由玩家管理。身体持续接触时可在无敌结束后再次造成伤害。
	_contact._hit_targets.clear()


func _update_art(delta: float, moved_x: float) -> void:
	_animation_time += delta
	var row := 7
	if kind == Kind.RED:
		row = 5
	elif kind == Kind.ROLLING:
		row = 3
		_sprite.rotation = wrapf(_sprite.rotation + moved_x / BODY_HALF_WIDTH, -PI, PI)
	var frame := 0
	if kind != Kind.ROLLING:
		frame = int(_animation_time * 9.0) % 8
		_sprite.flip_h = _direction < 0.0
	_sprite.region_rect = Rect2(frame * 16, row * 16 + 4, 16, 12)
	if kind == Kind.RED:
		_flame.region_rect = Rect2(0, (int(_animation_time * 20.0) % 8) * 8, 8, 8)


func _draw() -> void:
	if kind != Kind.SPIKED:
		return
	for x in [-8, 0, 8]:
		draw_colored_polygon(PackedVector2Array([Vector2(x - 4, -15), Vector2(x, -26),
			Vector2(x + 4, -15)]), Color("#342639"))
		draw_colored_polygon(PackedVector2Array([Vector2(x - 2, -16), Vector2(x, -24),
			Vector2(x + 2, -16)]), Color("#f0d2c2"))
