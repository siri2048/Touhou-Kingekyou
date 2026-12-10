extends EnemyBase

enum Phase { WATCH, CHARGE, THRUST, RECOIL, ALIGN, CUT, REFLECTED, EMBEDDED }

const ART := preload("res://assets/characters/ruins/katana.png")
const AirNavigator := preload("res://enemies/air_navigator.gd")
const DETECTION_RANGE := 340.0
const PURSUIT_RANGE := 720.0
const APPROACH_SPEED := 165.0

@onready var _sprite: Sprite2D = $Sprite
@onready var _strike: Hitbox = $Contact
@onready var _strike_shape := $Contact/CollisionShape2D.shape as RectangleShape2D

var phase := Phase.WATCH
var parries := 0
var _left := 0.0
var _age := 0.0
var _anchor := Vector2.ZERO
var _attack_dir := Vector2.RIGHT
var _engaged := false
var _navigator := AirNavigator.new()


func _ready() -> void:
	super._ready()
	process_physics_priority = -1
	hurtbox.is_invincible = true
	_anchor = global_position
	_sprite.texture = ART
	_strike.owner_actor = self
	_strike.use_owner_origin = false
	_strike.allows_melee_trade = false
	_strike.set_physics_process(false)
	_navigator.configure(self, $Body)


func _physics_process(delta: float) -> void:
	var elapsed := delta * _time_rate()
	_age += elapsed
	_left -= elapsed
	match phase:
		Phase.WATCH:
			_watch(elapsed)
		Phase.CHARGE:
			if _left <= 0.0:
				_start_strike(Phase.THRUST, _attack_dir, 0.52)
		Phase.THRUST, Phase.CUT:
			_move_hostile(elapsed)
		Phase.RECOIL:
			move_and_collide(velocity * elapsed)
			velocity = velocity.move_toward(Vector2.ZERO, 580.0 * elapsed)
			if _left <= 0.0:
				phase = Phase.ALIGN
				_left = 0.58
		Phase.ALIGN:
			_align(elapsed)
		Phase.REFLECTED:
			_move_reflected(elapsed)
		Phase.EMBEDDED:
			if _left <= 0.0:
				die()
	_update_art()


func _watch(delta: float) -> void:
	if _left <= 0.0 and _player_is_alive():
		var target: Vector2 = target_player.hurtbox.global_position
		var offset := target - hurtbox.global_position
		var dist_sq := offset.length_squared()
		if not _engaged and dist_sq <= DETECTION_RANGE * DETECTION_RANGE:
			_engaged = true
		elif _engaged and dist_sq > PURSUIT_RANGE * PURSUIT_RANGE:
			_engaged = false
		if _engaged:
			if absf(offset.y) <= 23.0 and _strike.has_clear_path_to(target):
				_navigator.clear()
				_attack_dir = Vector2.LEFT if offset.x < 0.0 else Vector2.RIGHT
				phase = Phase.CHARGE
				_left = 0.56
				return
			var goal := global_position + offset
			var waypoint: Variant = _navigator.detour_to(goal, target, delta)
			var destination: Vector2 = goal if waypoint == null else waypoint
			var motion := (destination - global_position).limit_length(APPROACH_SPEED * delta)
			if not motion.is_zero_approx():
				_attack_dir = motion.normalized()
				move_and_collide(motion)
			return
	else:
		_engaged = false
	_navigator.clear()
	move_and_collide(((_anchor + Vector2(0, -17.0 + sin(_age * 5.0) * 5.0)) - global_position)
		.limit_length(70.0) * delta)


func _start_strike(next: Phase, direction: Vector2, duration: float) -> void:
	phase = next
	_left = duration
	_attack_dir = direction
	_strike.rotation = direction.angle()
	_strike.position = hurtbox.position
	_strike_shape.size = Vector2(53, 18)
	_strike.attack_direction = direction
	var data := AttackData.new()
	data.is_clashable = false
	_strike.activate(data)


func _move_hostile(delta: float) -> void:
	var speed := 565.0 if phase == Phase.THRUST else 460.0
	var collision := move_and_collide(_attack_dir * speed * delta)
	_strike._physics_process(0.0)
	if phase != Phase.THRUST and phase != Phase.CUT:
		return
	if _left <= 0.0 or collision != null:
		_strike.deactivate()
		phase = Phase.ALIGN if parries == 1 else Phase.WATCH
		_left = 0.54


func _align(delta: float) -> void:
	if not _player_is_alive():
		return
	var target_position: Vector2 = target_player.global_position + Vector2(0, -105)
	var offset := target_position - global_position
	move_and_collide(offset.limit_length(230.0 * delta))
	_attack_dir = Vector2.DOWN
	if _left <= 0.0:
		_start_strike(Phase.CUT, Vector2.DOWN, 0.32)


func on_parried(parrier: Node2D) -> void:
	if phase != Phase.THRUST and phase != Phase.CUT:
		return
	_strike.deactivate()
	parries += 1
	var horizontal := signf(global_position.x - parrier.global_position.x)
	if absf(global_position.x - parrier.global_position.x) < 3.0:
		horizontal = -_attack_dir.x if _attack_dir.x != 0.0 else (1.0 if parrier.animated_sprite.flip_h else -1.0)
	if parries == 1:
		phase = Phase.RECOIL
		_left = 0.38
		velocity = Vector2(horizontal * 185.0, -117.0)
		return
	phase = Phase.REFLECTED
	_left = 2.1
	_attack_dir = Vector2(horizontal, -0.06).normalized()
	_strike.owner_actor = parrier
	_strike.collision_mask = 64
	_strike.attack_direction = Vector2.ZERO
	_strike.impact_direction = _attack_dir
	var data := AttackData.new()
	data.is_clashable = false
	data.is_parryable = false
	_strike.activate(data)


func _move_reflected(delta: float) -> void:
	var before := global_position
	var collision := move_and_collide(_attack_dir * 675.0 * delta)
	var travelled := global_position.distance_to(before)
	_strike.rotation = _attack_dir.angle()
	_strike.position = hurtbox.position - _attack_dir * travelled * 0.5
	_strike_shape.size = Vector2(54.0 + travelled, 20)
	_strike._physics_process(0.0)
	if collision != null or _left <= 0.0:
		_strike.deactivate()
		phase = Phase.EMBEDDED
		_left = 1.05


func _player_is_alive() -> bool:
	return is_instance_valid(target_player) and not target_player.is_dead


func _update_art() -> void:
	_sprite.position = hurtbox.position
	if phase == Phase.CHARGE or phase == Phase.ALIGN:
		_sprite.position.x += sin(_age * 125.0) * 2.5
	# 图标中的剑尖朝左上。
	_sprite.rotation = _attack_dir.angle() + PI * 0.75
	queue_redraw()


func _draw() -> void:
	var center := hurtbox.position
	var aura := Color(0.15, 1.24, 1.1, 0.62 if phase != Phase.EMBEDDED else minf(0.62, _left))
	for i in range(6):
		var angle := _age * -8.0 + i * TAU / 6.0
		var drift := Vector2.from_angle(angle) * (18.0 + 4.0 * sin(angle * 2.0))
		draw_circle(center + drift, 1.6 + (i % 3), aura)
	if phase == Phase.CHARGE or phase == Phase.ALIGN:
		var gold := Color(1.55, 1.07, 0.28, 0.65 + 0.25 * sin(_age * 48.0))
		draw_arc(center, 23.0, 0, TAU, 28, gold, 2.0, true)
		draw_line(center - Vector2(17, 0), center + Vector2(17, 0), gold, 2.0, true)
	elif phase == Phase.THRUST or phase == Phase.CUT or phase == Phase.REFLECTED:
		draw_line(center, center - _attack_dir * 66.0, aura, 6.0, true)
		draw_line(center, center - _attack_dir * 43.0, Color(0.76, 1.45, 1.26, 0.9), 2.0, true)
