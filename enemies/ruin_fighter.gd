extends "res://enemies/enemy_melee.gd"

enum Kind { SKELETON, SHIELD, FAIRY }
enum Strike { RUSH, UPPERCUT, HEAVY, SWEEP }

const WAVE := preload("res://enemies/ruin_wave.gd")
const SKELETON := preload("res://assets/characters/ruins/skeleton.png")
const FAIRY := preload("res://assets/characters/ruins/fairy.png")
const SHIELD := preload("res://assets/characters/ruins/shield.png")
const WORN_WEAPONS := [preload("res://assets/characters/ruins/pipe.png"),
	preload("res://assets/characters/ruins/cleaver.png"), preload("res://assets/characters/ruins/short-sword.png")]
const FAIRY_WEAPONS := [preload("res://assets/characters/ruins/long-sword.png"),
	preload("res://assets/characters/ruins/club.png")]

@export var kind: Kind = Kind.SKELETON

@onready var _held_weapon: Sprite2D = $HeldWeapon
@onready var _shield: Sprite2D = $Shield
var _strike := Strike.RUSH
var _strike_direction := Vector2.LEFT
var _windup_total := 0.0
var _sweep_next := false
var _guard_flash := 0.0
var _art_time := 0.0
var _using_club := false


func prepare_variant() -> void:
	var size := Vector2(26, 39) if kind != Kind.FAIRY else Vector2(42, 61)
	var shape := RectangleShape2D.new()
	shape.size = size
	$CollisionShape2D.shape = shape
	$CollisionShape2D.position.y = -size.y * 0.5
	$Hurtbox.position.y = -size.y * 0.5
	$Hurtbox/CollisionShape2D.shape = shape


func _ready() -> void:
	prepare_variant()
	life_count = 1
	move_speed = 218.0 if kind != Kind.FAIRY else 153.0
	attack_distance = 52.0 if kind != Kind.FAIRY else 71.0
	super._ready()
	hurtbox.trade_weapon = null
	weapon.allows_melee_trade = false
	hurtbox.accepts_hit = _accept_strike
	hit_flash_sprite.texture = FAIRY if kind == Kind.FAIRY else SKELETON
	hit_flash_sprite.scale = Vector2.ONE * (4.0 if kind == Kind.FAIRY else 2.75)
	_held_weapon.texture = (FAIRY_WEAPONS if kind == Kind.FAIRY else WORN_WEAPONS).pick_random()
	_using_club = _held_weapon.texture == FAIRY_WEAPONS[1]
	_held_weapon.scale = Vector2.ONE * (3.5 if kind == Kind.FAIRY else 2.4)
	_shield.texture = SHIELD
	enable_stomp($CollisionShape2D)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	record_stomp_motion()
	_art_time += delta * _time_rate()
	_guard_flash = maxf(0.0, _guard_flash - delta)
	_update_pose()


func _update_attack(delta: float) -> void:
	match phase:
		AttackPhase.CHASE:
			var target: Vector2 = target_player.hurtbox.global_position
			var offset := target - hurtbox.global_position
			if absf(offset.x) > 2.0:
				_facing = signf(offset.x)
			var above := kind != Kind.SKELETON and offset.y < -22.0 and offset.y > -105.0 and absf(offset.x) < 37.0
			var horizontal_range := 118.0 if kind != Kind.FAIRY else (200.0 if _sweep_next else 116.0)
			var side := absf(offset.y) < 42.0 and absf(offset.x) < horizontal_range
			if (above or side) and weapon.has_clear_path_to(target):
				var attack := Strike.RUSH
				if above:
					attack = Strike.UPPERCUT
				elif kind == Kind.FAIRY:
					attack = Strike.SWEEP if _sweep_next else Strike.HEAVY
					_sweep_next = not _sweep_next
				_begin_windup(attack)
			else:
				_follow_route(delta)
		AttackPhase.WINDUP:
			_phase_time -= delta
			if _phase_time <= 0.0:
				_begin_swing()
		AttackPhase.SWING:
			_phase_time -= delta
			if _phase_time <= 0.0:
				weapon.deactivate()
				velocity.x = 0.0
				phase = AttackPhase.RECOVER
				_phase_time = 0.64 if kind == Kind.FAIRY else 0.49
		AttackPhase.RECOVER:
			_phase_time -= delta
			if _phase_time <= 0.0:
				phase = AttackPhase.CHASE


func _begin_windup(attack: Strike) -> void:
	_reset_navigation()
	_strike = attack
	_strike_direction = Vector2.UP if attack == Strike.UPPERCUT else Vector2(_facing, 0)
	velocity.x = 0.0
	phase = AttackPhase.WINDUP
	match _strike:
		Strike.RUSH: _windup_total = 0.78
		Strike.UPPERCUT: _windup_total = 0.12 if kind == Kind.FAIRY else 0.52
		Strike.HEAVY: _windup_total = 0.92
		Strike.SWEEP: _windup_total = 1.0
	_phase_time = _windup_total


func _begin_swing() -> void:
	phase = AttackPhase.SWING
	_phase_time = 0.23 if _strike == Strike.RUSH else 0.17
	var reach := attack_distance if _strike != Strike.UPPERCUT else 75.0
	_weapon_shape.size = Vector2(reach, 46.0)
	weapon.position = hurtbox.position + _strike_direction * reach * 0.5
	weapon.rotation = _strike_direction.angle()
	weapon.attack_direction = _strike_direction
	var data := AttackData.new()
	data.is_clashable = false
	data.is_parryable = _strike != Strike.SWEEP
	weapon.activate(data)
	if _strike == Strike.RUSH or _strike == Strike.HEAVY:
		velocity.x = _facing * (335.0 if _strike == Strike.RUSH else 210.0)
	if _strike == Strike.SWEEP:
		var wave := WAVE.new()
		wave.top_level = true
		wave.wielder = self
		wave.direction = _strike_direction
		wave.position = hurtbox.global_position + _strike_direction * 26.0
		add_child(wave)


func _accept_strike(_data: AttackData, attacker: Node2D, direction: Vector2) -> bool:
	if kind != Kind.SHIELD or state == State.STAGGERED:
		return true
	var incoming := direction
	if incoming.is_zero_approx() and is_instance_valid(attacker):
		incoming = global_position - attacker.global_position
	if incoming.x * _facing > 0.001:
		return true
	_guard_flash = 0.16
	queue_redraw()
	return false


func can_be_stomped(player_x: float) -> bool:
	return super.can_be_stomped(player_x) and (kind != Kind.SHIELD or state == State.STAGGERED
		or (player_x - global_position.x) * _facing < -1.0)


func on_parried(parrier: Node2D) -> void:
	if state == State.DEAD or _strike == Strike.SWEEP:
		return
	parry_stagger_duration = 1.55 if kind == Kind.FAIRY else 1.25
	super.on_parried(parrier)
	if kind != Kind.FAIRY:
		_drop_weapon()


func _drop_weapon() -> void:
	_held_weapon.hide()
	var dropped := Sprite2D.new()
	dropped.top_level = true
	dropped.texture = _held_weapon.texture
	dropped.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dropped.scale = _held_weapon.scale
	dropped.position = _held_weapon.global_position
	add_child(dropped)
	var tween := dropped.create_tween().set_parallel()
	tween.tween_property(dropped, "position", dropped.position + Vector2(-_facing * 29, 33), 0.54)
	tween.tween_property(dropped, "rotation", -_facing * TAU * 0.77, 0.54)
	tween.tween_property(dropped, "modulate:a", 0.0, 0.25).set_delay(0.48)
	tween.chain().tween_callback(dropped.queue_free)


func _update_pose() -> void:
	var center := hurtbox.position
	var walking := absf(velocity.x) > 10.0
	hit_flash_sprite.position = center + Vector2(0, sin(_art_time * 20.0) * 2.0 if walking else 0.0)
	hit_flash_sprite.flip_h = _facing < 0.0
	hit_flash_sprite.rotation = _facing * 0.28 if state == State.STAGGERED else 0.0
	_shield.visible = kind == Kind.SHIELD
	_shield.position = center + Vector2(_facing * (19.0 if state != State.STAGGERED else 9.0), 6.0)
	_shield.modulate = Color(0.52, 0.54, 0.6) if state == State.STAGGERED else Color.WHITE
	_held_weapon.visible = kind == Kind.FAIRY or state != State.STAGGERED
	_held_weapon.position = center + Vector2(_facing * 15.0, 2.0)
	_held_weapon.rotation = _facing * (sin(_art_time * 15.0) * 0.75 if walking else 0.65)
	if phase == AttackPhase.WINDUP:
		_held_weapon.position = center + Vector2(-_facing * 11.0, -24.0)
		_held_weapon.rotation = -_facing * 0.5
	elif phase == AttackPhase.SWING:
		_held_weapon.position = center + _strike_direction * 29.0
		_held_weapon.rotation = _strike_direction.angle() + PI * 0.5
		if _strike == Strike.HEAVY:
			var progress := 1.0 - clampf(_phase_time / 0.17, 0.0, 1.0)
			var angle := lerpf(-1.0, 1.24, smoothstep(0.0, 0.73, progress))
			_held_weapon.position = center + Vector2(cos(angle) * _facing, sin(angle)) * 31.0
			_held_weapon.rotation = Vector2(cos(angle) * _facing, sin(angle)).angle() + PI * 0.5


func _draw() -> void:
	var center := hurtbox.position
	if kind == Kind.FAIRY:
		_draw_wings(center)
		if _using_club and _held_weapon.visible:
			var head := _held_weapon.position + Vector2(0, -15).rotated(_held_weapon.rotation)
			for x in [-7, 0, 7]:
				draw_line(head + Vector2(x, 0), head + Vector2(x * 1.4, -6), Color("#9298a2"), 2.0)
	if _guard_flash > 0.0:
		draw_arc(center + Vector2(_facing * 18, 0), 17, 0, TAU, 28, Color(0.7, 1.2, 1.7), 2.0, true)
	if state == State.STAGGERED:
		draw_arc(center + Vector2(0, -31), 10, 0, TAU, 18, Color(1.25, 0.8, 0.24), 2.0, true)
		return


func _strike_color() -> Color:
	if _strike == Strike.SWEEP:
		return Color(1.45, 0.24, 0.21) if phase == AttackPhase.WINDUP else Color(1.25, 1.3, 1.4)
	if _strike == Strike.HEAVY:
		return Color(1.4, 1.05, 0.3)
	return Color(1.26, 1.28, 1.45)


func _draw_wings(center: Vector2) -> void:
	var wing_span := 41.0 + sin(_art_time * 16.0) * 7.0
	for side in [-1, 1]:
		draw_colored_polygon(PackedVector2Array([center, center + Vector2(side * wing_span, -29),
			center + Vector2(side * 30, 2), center + Vector2(side * 13, 11)]), Color(0.39, 0.75, 1.0, 0.49))
