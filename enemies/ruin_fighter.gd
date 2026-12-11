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
const SHIELD_IDLE := preload("res://assets/characters/skeleton/idle.png")
const SHIELD_WALK := preload("res://assets/characters/skeleton/walk.png")
const SHIELD_ATTACK := preload("res://assets/characters/skeleton/attack.png")
const SHIELD_GUARD := preload("res://assets/characters/skeleton/shield.png")
const SHIELD_HIT := preload("res://assets/characters/skeleton/take_hit.png")
const SHIELD_DEATH := preload("res://assets/characters/skeleton/death.png")
const OUTLINE_FLASH_SHADER := preload("res://assets/shaders/pixel_outline_flash.gdshader")
const SHIELD_BLOCK_VFX := preload("res://enemies/shield_block_vfx.gd")
const PIXEL_DEATH_VFX := preload("res://enemies/sprite_pixel_death_vfx.gd")
const SHIELD_SPRITE_SCALE := 1.25
const SHIELD_SPRITE_OFFSET_Y := -31.25
const SHIELD_FACE_OFFSET := Vector2(36.25, -38.125)
const SHIELD_GUARD_DURATION := 0.36
const SHIELD_DEATH_DURATION := 0.42

@export var kind: Kind = Kind.SKELETON

@onready var _held_weapon: Sprite2D = $HeldWeapon
@onready var _shield: Sprite2D = $Shield
var _strike := Strike.RUSH
var _strike_direction := Vector2.LEFT
var _windup_total := 0.0
var _swing_total := 0.23
var _sweep_next := false
var _guard_flash := 0.0
var _art_time := 0.0
var _death_time := 0.0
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
	if kind == Kind.SHIELD:
		var outline_material := ShaderMaterial.new()
		outline_material.shader = OUTLINE_FLASH_SHADER
		hit_flash_sprite.material = outline_material
		_set_shield_sheet(SHIELD_IDLE, 4, 0)
		hit_flash_sprite.scale = Vector2.ONE * SHIELD_SPRITE_SCALE
		hit_flash_sprite.position = Vector2(0.0, SHIELD_SPRITE_OFFSET_Y)
		_held_weapon.visible = false
		_shield.visible = false
	else:
		hit_flash_sprite.texture = FAIRY if kind == Kind.FAIRY else SKELETON
		hit_flash_sprite.scale = Vector2.ONE * (4.0 if kind == Kind.FAIRY else 2.75)
		_held_weapon.texture = (FAIRY_WEAPONS if kind == Kind.FAIRY else WORN_WEAPONS).pick_random()
		_using_club = _held_weapon.texture == FAIRY_WEAPONS[1]
		_held_weapon.scale = Vector2.ONE * (3.5 if kind == Kind.FAIRY else 2.4)
		_shield.texture = SHIELD
	enable_stomp($CollisionShape2D)


func _physics_process(delta: float) -> void:
	if kind == Kind.SHIELD and state == State.DEAD:
		_death_time += delta * _time_rate()
		_update_shield_pose()
		if _death_time >= SHIELD_DEATH_DURATION:
			var fx_parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
			PIXEL_DEATH_VFX.spawn_from_sprite(hit_flash_sprite, fx_parent)
			queue_free()
		return
	super._physics_process(delta)
	record_stomp_motion()
	_art_time += delta * _time_rate()
	_guard_flash = maxf(0.0, _guard_flash - delta * _time_rate())
	_update_pose()


func _update_attack(delta: float) -> void:
	if kind == Kind.SHIELD and _guard_flash > 0.0:
		velocity.x = 0.0
		return
	match phase:
		AttackPhase.CHASE:
			var target: Vector2 = target_player.hurtbox.global_position
			var offset := target - hurtbox.global_position
			if absf(offset.x) > 2.0:
				_facing = signf(offset.x)
			var above := kind != Kind.SKELETON and offset.y < -22.0 and offset.y > -105.0 and absf(offset.x) < 37.0
			var horizontal_range := (attack_distance + 10.0) if kind == Kind.SHIELD else (
				118.0 if kind != Kind.FAIRY else (200.0 if _sweep_next else 116.0))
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
			if kind == Kind.SHIELD and _should_cancel_windup_to_guard():
				_enter_guard(false)
				return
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
	_swing_total = 0.23 if _strike == Strike.RUSH else 0.17
	_phase_time = _swing_total
	var reach := attack_distance if _strike != Strike.UPPERCUT else 75.0
	_weapon_shape.size = Vector2(reach, 46.0)
	weapon.position = hurtbox.position + _strike_direction * reach * 0.5
	weapon.rotation = _strike_direction.angle()
	weapon.attack_direction = _strike_direction
	var data := AttackData.new()
	data.is_clashable = false
	data.is_parryable = _strike != Strike.SWEEP
	weapon.activate(data)
	if kind == Kind.SHIELD:
		velocity.x = 0.0
	elif _strike == Strike.RUSH or _strike == Strike.HEAVY:
		velocity.x = _facing * (335.0 if _strike == Strike.RUSH else 210.0)
	if _strike == Strike.SWEEP:
		var wave := WAVE.new()
		wave.top_level = true
		wave.wielder = self
		wave.direction = _strike_direction
		wave.position = hurtbox.global_position + _strike_direction * 26.0
		add_child(wave)


func _should_cancel_windup_to_guard() -> bool:
	if not is_instance_valid(target_player) or target_player.is_dead or target_player.hurtbox == null:
		return false
	var offset: Vector2 = target_player.hurtbox.global_position - hurtbox.global_position
	if offset.x * _facing < -4.0 or absf(offset.x) > 95.0 or absf(offset.y) > 56.0:
		return false
	var basic := target_player.get_node_or_null(^"BasicAttack")
	if basic != null and (basic.has_pending_attack() or basic.is_attacking):
		return true
	var thrust := target_player.get_node_or_null(^"DashThrust")
	return thrust != null and thrust.active


func _enter_guard(spawn_vfx: bool) -> void:
	weapon.deactivate()
	_reset_navigation()
	phase = AttackPhase.CHASE
	_phase_time = 0.0
	velocity.x = 0.0
	_guard_flash = SHIELD_GUARD_DURATION
	if spawn_vfx and is_inside_tree():
		var fx_parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
		if fx_parent != null:
			var fx := SHIELD_BLOCK_VFX.new()
			fx.facing = _facing
			fx.global_position = global_position + Vector2(_facing * SHIELD_FACE_OFFSET.x, SHIELD_FACE_OFFSET.y)
			fx_parent.add_child(fx)
	_update_shield_pose()
	queue_redraw()


func _accept_strike(_data: AttackData, attacker: Node2D, direction: Vector2) -> bool:
	if kind != Kind.SHIELD or state == State.STAGGERED:
		return true
	var incoming := direction
	if incoming.is_zero_approx() and is_instance_valid(attacker):
		incoming = global_position - attacker.global_position
	if incoming.x * _facing > 0.001:
		return true
	_enter_guard(true)
	return false


func can_be_stomped(player_x: float) -> bool:
	return super.can_be_stomped(player_x) and (kind != Kind.SHIELD or state == State.STAGGERED
		or (player_x - global_position.x) * _facing < -1.0)


func on_parried(parrier: Node2D) -> void:
	if state == State.DEAD or _strike == Strike.SWEEP:
		return
	parry_stagger_duration = 1.55 if kind == Kind.FAIRY else 1.25
	super.on_parried(parrier)
	if kind == Kind.SKELETON:
		_drop_weapon()
	elif kind == Kind.SHIELD:
		_update_shield_pose()


func die() -> void:
	if kind != Kind.SHIELD:
		super.die()
		return
	if state == State.DEAD:
		return
	state = State.DEAD
	_death_time = 0.0
	weapon.deactivate()
	velocity = Vector2.ZERO
	collision_layer = 0
	remove_from_group(&"stompable")
	if hurtbox != null:
		hurtbox.is_invincible = true
	var events := get_node_or_null("/root/Events")
	if events != null and events.has_signal("enemy_killed"):
		events.emit_signal("enemy_killed", self, rage_reward)
	died.emit()
	_update_shield_pose()
	queue_redraw()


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


func _set_shield_sheet(tex: Texture2D, count: int, frame_idx: int) -> void:
	if hit_flash_sprite.texture != tex:
		hit_flash_sprite.texture = tex
	if hit_flash_sprite.hframes != count:
		hit_flash_sprite.hframes = count
	if hit_flash_sprite.vframes != 1:
		hit_flash_sprite.vframes = 1
	hit_flash_sprite.frame = clampi(frame_idx, 0, count - 1)


func _update_shield_pose() -> void:
	_held_weapon.visible = false
	_shield.visible = false
	hit_flash_sprite.position = Vector2(0.0, SHIELD_SPRITE_OFFSET_Y)
	hit_flash_sprite.rotation = 0.0
	hit_flash_sprite.flip_h = _facing < 0.0
	if state == State.DEAD:
		var death_progress := clampf(_death_time / SHIELD_DEATH_DURATION, 0.0, 1.0)
		_set_shield_sheet(SHIELD_DEATH, 4, mini(3, int(death_progress * 4.0)))
		hit_flash_sprite.modulate.a = 1.0
		return
	hit_flash_sprite.modulate.a = 1.0
	if state == State.STAGGERED:
		var hit_frame := 2 if stagger_time_left > parry_stagger_duration - 0.15 else 3
		_set_shield_sheet(SHIELD_HIT, 4, hit_frame)
	elif _guard_flash > 0.0:
		var guard_progress := 1.0 - clampf(_guard_flash / SHIELD_GUARD_DURATION, 0.0, 1.0)
		_set_shield_sheet(SHIELD_GUARD, 4, mini(3, int(guard_progress * 4.0)))
	elif phase == AttackPhase.WINDUP:
		var windup_progress := 1.0 - clampf(_phase_time / maxf(_windup_total, 0.01), 0.0, 1.0)
		_set_shield_sheet(SHIELD_ATTACK, 8, mini(5, int(windup_progress * 6.0)))
	elif phase == AttackPhase.SWING:
		var swing_progress := 1.0 - clampf(_phase_time / maxf(_swing_total, 0.01), 0.0, 1.0)
		_set_shield_sheet(SHIELD_ATTACK, 8, 6 if swing_progress < 0.5 else 7)
	elif absf(velocity.x) > 10.0:
		_set_shield_sheet(SHIELD_WALK, 4, int(_art_time * 8.0) % 4)
	else:
		_set_shield_sheet(SHIELD_IDLE, 4, int(_art_time * 6.0) % 4)


func _update_pose() -> void:
	if kind == Kind.SHIELD:
		_update_shield_pose()
		return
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
	if state == State.DEAD:
		return
	var center := hurtbox.position
	if kind == Kind.SHIELD and state == State.IDLE and phase == AttackPhase.WINDUP:
		var glint := center + Vector2(-_facing * 14.0, -24.0)
		var glint_color := _strike_color()
		draw_line(glint + Vector2(-7.0, 0.0), glint + Vector2(7.0, 0.0), glint_color, 2.0, true)
		draw_line(glint + Vector2(0.0, -7.0), glint + Vector2(0.0, 7.0), glint_color, 2.0, true)
	if kind == Kind.FAIRY:
		_draw_wings(center)
		if _using_club and _held_weapon.visible:
			var head := _held_weapon.position + Vector2(0, -15).rotated(_held_weapon.rotation)
			for x in [-7, 0, 7]:
				draw_line(head + Vector2(x, 0), head + Vector2(x * 1.4, -6), Color("#9298a2"), 2.0)
	if _guard_flash > 0.0 and kind != Kind.SHIELD:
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
