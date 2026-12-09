extends EnemyBase

enum AttackPhase { CHASE, WINDUP, SWING, RECOVER }

@export var move_speed: float = 135.0
@export var attack_distance: float = 53.0
@export var windup_time: float = 0.42
@export var swing_time: float = 0.16
@export var recovery_time: float = 0.55
@export var jump_speed: float = 360.0
@export var flight_speed: float = 190.0
@export var flight_duration: float = 1.6
@export var flight_recovery_rate: float = 0.8
@export_range(0.1, 5.0, 0.1) var parry_stagger_duration: float = 1.2
## 每次攻击命中消耗一条命，生命条数不改变攻击伤害。
@export_range(1, 10, 1) var life_count: int = 1

@onready var weapon: Hitbox = $AttackHitbox

var phase := AttackPhase.CHASE
var _phase_time: float = 0.0
var _facing: float = -1.0
var flight_time_left: float = 0.0
var lives_left: int = 1
var _life_invulnerability: float = 0.0


func _ready() -> void:
	super._ready()
	# 在玩家的攻击判定和双方伤害查询之前更新本帧的出刀状态。
	process_physics_priority = -1
	weapon.owner_actor = self
	hurtbox.trade_weapon = weapon
	flight_time_left = flight_duration
	lives_left = life_count


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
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
	elif not is_instance_valid(target_player) or target_player.is_dead:
		weapon.deactivate()
		phase = AttackPhase.CHASE
		velocity.x = 0.0
	else:
		_update_attack(delta)
	move_and_slide()
	queue_redraw()


func _update_attack(delta: float) -> void:
	if phase == AttackPhase.CHASE:
		var offset := target_player.global_position - global_position
		if absf(offset.x) > 1.0:
			_facing = signf(offset.x)
		hit_flash_sprite.flip_h = _facing > 0.0
		var blocked := not weapon.has_clear_path_to(target_player.hurtbox.global_position)
		var needs_ascent := offset.y < -35.0 or (is_on_wall() and absf(offset.x) > 16.0) or blocked
		if is_on_floor() and needs_ascent:
			velocity.y = -jump_speed
		elif not is_on_floor() and needs_ascent and flight_time_left > 0.0:
			velocity.y = minf(velocity.y, -flight_speed)
			flight_time_left = maxf(0.0, flight_time_left - delta)
		if absf(offset.x) <= attack_distance:
			velocity.x = 0.0
			if absf(offset.y) <= 30.0 and not blocked:
				weapon.position.x = _facing * 36.0
				weapon.attack_direction = Vector2(_facing, 0.0)
				phase = AttackPhase.WINDUP
				_phase_time = windup_time
		else:
			velocity.x = _facing * move_speed
		return
	_phase_time -= delta
	if _phase_time > 0.0:
		return
	match phase:
		AttackPhase.WINDUP:
			phase = AttackPhase.SWING
			_phase_time = swing_time
			weapon.activate()
		AttackPhase.SWING:
			weapon.deactivate()
			phase = AttackPhase.RECOVER
			_phase_time = recovery_time
		AttackPhase.RECOVER:
			phase = AttackPhase.CHASE


func on_parried(_parrier: Node2D) -> void:
	if state == State.DEAD:
		return
	weapon.deactivate()
	phase = AttackPhase.CHASE
	velocity.x = 0.0
	state = State.STAGGERED
	stagger_time_left = parry_stagger_duration
	queue_redraw()


func take_damage(data: AttackData, attacker: Node2D) -> void:
	if state == State.DEAD:
		return
	lives_left -= 1
	hit_received.emit(data, attacker)
	flash_hit()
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
	var bar_width := 48.0 / float(maxi(life_count, 1))
	for life in range(life_count):
		var color := Color(0.95, 0.35, 0.32) if life < lives_left else Color(0.14, 0.12, 0.14)
		draw_rect(Rect2(-24.0 + life * bar_width, -66.0, bar_width - 2.0, 4.0), color)
	if state == State.STAGGERED:
		draw_arc(Vector2(0, -76), 6.0, 0.0, TAU, 16, Color(1.0, 0.83, 0.3), 2.0)
		return
	var angle := 0.0 if _facing > 0.0 else PI
	var center := Vector2(0, -28)
	if phase == AttackPhase.WINDUP:
		var charge := 1.0 - clampf(_phase_time / maxf(windup_time, 0.01), 0.0, 1.0)
		draw_arc(center, 28.0, angle - 0.7, angle + 0.7, 20,
			Color(1.0, 0.62, 0.28, 0.5 + charge * 0.5), 2.0 + charge, true)
	elif phase == AttackPhase.SWING:
		draw_arc(center, 61.0, angle - 0.44, angle + 0.44, 24,
			Color(1.5, 0.28, 0.19, 0.75), 8.0, true)
		draw_arc(center, 62.0, angle - 0.34, angle + 0.34, 24,
			Color(1.5, 0.78, 0.64, 1), 2.0, true)
