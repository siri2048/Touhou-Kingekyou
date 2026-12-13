extends "res://enemies/enemy_melee.gd"

enum Kind { SKELETON, SHIELD, FAIRY }
enum Strike { RUSH, UPPERCUT, HEAVY, SWEEP }

const WAVE := preload("res://enemies/ruin_wave.gd")
const FAIRY_IDLE := preload("res://assets/characters/old-capital-fairy/self.png")
const FAIRY_WALK := preload("res://assets/characters/old-capital-fairy/walk.png")
const FAIRY_FLY := preload("res://assets/characters/old-capital-fairy/fly.png")
const FAIRY_ATTACK := preload("res://assets/characters/old-capital-fairy/attack.png")
const FAIRY_WEAPON := preload("res://assets/characters/old-capital-fairy/weapon.png")
const SWORD_IDLE := preload("res://assets/characters/sword-skeleton/idle.png")
const SWORD_WALK := preload("res://assets/characters/sword-skeleton/walk.png")
const SWORD_ATTACK := preload("res://assets/characters/sword-skeleton/attack.png")
const SWORD_DEATH := preload("res://assets/characters/sword-skeleton/death.png")
const SHIELD_IDLE := preload("res://assets/characters/skeleton/idle.png")
const SHIELD_WALK := preload("res://assets/characters/skeleton/walk.png")
const SHIELD_ATTACK := preload("res://assets/characters/skeleton/attack.png")
const SHIELD_GUARD := preload("res://assets/characters/skeleton/shield.png")
const SHIELD_HIT := preload("res://assets/characters/skeleton/take_hit.png")
const SHIELD_DEATH := preload("res://assets/characters/skeleton/death.png")
const OUTLINE_FLASH_SHADER := preload("res://assets/shaders/pixel_outline_flash.gdshader")
const TIP_GLOW_SHADER := preload("res://assets/shaders/knife_tip_glow.gdshader")
const TIP_POINT_TEX := preload("res://assets/vfx/meac/light_point.png")
const TIP_HALO_TEX := preload("res://assets/vfx/meac/light_point_soft.png")
const SHIELD_BLOCK_VFX := preload("res://enemies/shield_block_vfx.gd")
const PIXEL_DEATH_VFX := preload("res://enemies/sprite_pixel_death_vfx.gd")
const AFTERIMAGE := preload("res://common/afterimage.gd")
const SLASH_SCENE := preload("res://player/slash_effect.tscn")
const SKELETON_SLASH_RADIUS := 120.0
const SKELETON_SPRITE_SCALE := 1.25
const SKELETON_SPRITE_OFFSET_Y := -31.25
const FAIRY_SPRITE_SCALE := 1.75
const FAIRY_SPRITE_OFFSET_Y := -36.75 # -42.0 * 0.5 * 1.75
const FAIRY_SHEET_COLS := 4
const FAIRY_SHEET_ROWS := 2
const FAIRY_WEAPON_SCALE := 1.5
const FAIRY_WEAPON_HANDLE_OFFSET := Vector2(17.5, -10.0)
const FAIRY_WEAPON_REST_ANGLE := -0.511
const SHIELD_FACE_OFFSET := Vector2(36.25, -38.125)
const SHIELD_GUARD_DURATION := 0.36
const SKELETON_DEATH_DURATION := 0.42
const SKELETON_ATTACK_TIP_OFFSETS := [
	Vector2(36.875, -51.875),
	Vector2(33.125, -59.375),
	Vector2(-26.875, -69.375),
	Vector2(-26.875, -69.375),
	Vector2(-26.875, -69.375),
	Vector2(-20.625, -69.375),
]

## 敌人变种类型（持刀骷髅、刀盾骷髅或旧都妖精）。
@export var kind: Kind = Kind.SKELETON
## 骷髅前摇刀尖白色闪光的缩放倍率。
@export_range(0.2, 4.0, 0.05) var windup_glint_scale: float = 2.5
## 骷髅前摇刀尖白色闪光的亮度倍率。
@export_range(0.2, 4.0, 0.1) var windup_glint_energy: float = 1.2
## 触发骷髅穿墙大跳的纵向高度差阈值（像素）。
@export_range(10.0, 120.0, 2.0) var leap_height_threshold: float = 28.0
## 骷髅大跳落地后的冷却时间（秒）。
@export_range(0.2, 1.5, 0.05) var leap_cooldown: float = 0.25
## 骷髅穿墙大跳的参考速度（像素/秒），用于计算跳跃时长。
@export_range(180.0, 700.0, 10.0) var leap_speed: float = 360.0
## 骷髅穿墙大跳期间生成红色残影的时间间隔（秒）。
@export_range(0.015, 0.2, 0.005) var leap_afterimage_interval: float = 0.035
## 骷髅穿墙大跳红色残影的初始不透明度。
@export_range(0.05, 1.0, 0.05) var leap_afterimage_opacity: float = 0.35
## 骷髅纯白刀光特效的缩放倍率（同步决定水平攻击判定半径 120 * scale）。
@export_range(0.25, 1.2, 0.05) var skeleton_slash_scale: float = 0.55
## 骷髅纯白刀光特效的发光强度（经 BloomControl 限制不产生泛光）。
@export_range(0.5, 6.0, 0.1) var skeleton_slash_glow_energy: float = 2.6
## 骷髅刀光与水平判定框相对身体中心沿朝向的前移偏移（像素）。
@export_range(-20.0, 40.0, 1.0) var skeleton_slash_forward_offset: float = 10.0
## 骷髅刀光与水平判定框相对身体中心的向上偏移（像素，正值向上）。
@export_range(-40.0, 60.0, 1.0) var skeleton_slash_up_offset: float = 18.0
## 骷髅刀光从起始角度划过的采样 tick 数（越小收尾越早，最大 21）。
@export_range(4, 21, 1) var skeleton_slash_sweep_ticks: int = 11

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
var custom_windup_glint := false
var disable_trail_bloom := false
var custom_attack_trail := false
var _active_slash: SlashVisual
var _white_slash_palette: Texture2D
var _tip_glow: Node2D
var _tip_glow_material: ShaderMaterial
var _leap_active := false
var _leap_start := Vector2.ZERO
var _leap_target := Vector2.ZERO
var _leap_elapsed := 0.0
var _leap_duration := 0.5
var _leap_arc_height := 72.0
var _leap_cooldown_left := 0.0
var _leap_afterimage_timer := 0.0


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
	attack_distance = (SKELETON_SLASH_RADIUS * skeleton_slash_scale) if kind != Kind.FAIRY else 71.0
	super._ready()
	hurtbox.trade_weapon = null
	weapon.allows_melee_trade = false
	hurtbox.accepts_hit = _accept_strike
	if _is_skeleton_sheet():
		custom_windup_glint = true
		disable_trail_bloom = true
		custom_attack_trail = true
		var outline_material := ShaderMaterial.new()
		outline_material.shader = OUTLINE_FLASH_SHADER
		hit_flash_sprite.material = outline_material
		_set_sprite_sheet(_skeleton_idle_tex(), 4, 0)
		hit_flash_sprite.scale = Vector2.ONE * SKELETON_SPRITE_SCALE
		hit_flash_sprite.position = Vector2(0.0, SKELETON_SPRITE_OFFSET_Y)
		_held_weapon.visible = false
		_shield.visible = false
		_setup_tip_glow()
	else:
		_set_sprite_sheet(FAIRY_IDLE, 1, 0, 1)
		hit_flash_sprite.scale = Vector2.ONE * FAIRY_SPRITE_SCALE
		hit_flash_sprite.position = Vector2(0.0, FAIRY_SPRITE_OFFSET_Y)
		_held_weapon.texture = FAIRY_WEAPON
		_held_weapon.offset = FAIRY_WEAPON_HANDLE_OFFSET
		_held_weapon.scale = Vector2.ONE * FAIRY_WEAPON_SCALE
		_held_weapon.visible = true
		_shield.visible = false


func _physics_process(delta: float) -> void:
	if _is_skeleton_sheet() and state == State.DEAD:
		_leap_active = false
		_death_time += delta * _time_rate()
		_update_skeleton_pose()
		if _death_time >= SKELETON_DEATH_DURATION:
			var fx_parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
			PIXEL_DEATH_VFX.spawn_from_sprite(hit_flash_sprite, fx_parent)
			queue_free()
		return
	var time_rate := _time_rate()
	if _is_skeleton_sheet() and _leap_active and not _tracks_player():
		_leap_active = false
		velocity = Vector2.ZERO
	if _is_skeleton_sheet() and _leap_active:
		_art_time += delta * time_rate
		_guard_flash = maxf(0.0, _guard_flash - delta * time_rate)
		_advance_skeleton_leap(delta * time_rate)
		_update_pose()
		return
	_leap_cooldown_left = maxf(0.0, _leap_cooldown_left - delta * time_rate)
	super._physics_process(delta)
	if is_instance_valid(_active_slash):
		if phase == AttackPhase.SWING and state == State.IDLE:
			_active_slash.advance_active(delta * time_rate)
		else:
			_release_active_slash()
	if _is_skeleton_sheet():
		_eject_from_wall()
	_art_time += delta * time_rate
	_guard_flash = maxf(0.0, _guard_flash - delta * time_rate)
	_update_pose()


func _tracks_player() -> bool:
	if not _is_skeleton_sheet():
		return super._tracks_player()
	if not is_instance_valid(target_player) or target_player.is_dead or _three_screens_away():
		if _engaged:
			_engaged = false
			_reset_navigation()
		return false
	if _engaged:
		return true
	if global_position.distance_squared_to(target_player.global_position) > engage_distance * engage_distance:
		return false
	if not _is_skeleton_on_screen() or not _has_line_of_sight_to_player():
		return false
	_engaged = true
	return true


func _is_skeleton_on_screen() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var inv := vp.get_canvas_transform().affine_inverse()
	var rect := vp.get_visible_rect()
	var p0 := inv * rect.position
	var p1 := inv * rect.end
	var world_rect := Rect2(p0, p1 - p0).abs()
	return world_rect.has_point(hurtbox.global_position)


func _has_line_of_sight_to_player() -> bool:
	if not is_instance_valid(target_player) or target_player.hurtbox == null:
		return false
	var ray := PhysicsRayQueryParameters2D.create(
		hurtbox.global_position,
		target_player.hurtbox.global_position,
		collision_mask
	)
	ray.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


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
			var above := kind == Kind.FAIRY and offset.y < -22.0 and offset.y > -105.0 and absf(offset.x) < 37.0
			var horizontal_range := (attack_distance + 10.0) if kind == Kind.SHIELD else (
				118.0 if kind != Kind.FAIRY else (200.0 if _sweep_next else 116.0))
			var side := absf(offset.y) < 42.0 and absf(offset.x) < horizontal_range
			if kind == Kind.SHIELD:
				if side and _shield_can_hit(Strike.RUSH, Vector2(_facing, 0.0)):
					_begin_windup(Strike.RUSH)
				else:
					_follow_skeleton_route()
				return
			if (above or side) and weapon.has_clear_path_to(target):
				var attack := Strike.RUSH
				if above:
					attack = Strike.UPPERCUT
				elif kind == Kind.FAIRY:
					attack = Strike.SWEEP if _sweep_next else Strike.HEAVY
					_sweep_next = not _sweep_next
				_begin_windup(attack)
			elif kind == Kind.SKELETON:
				_follow_skeleton_route()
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
				_release_active_slash()
				weapon.deactivate()
				velocity.x = 0.0
				phase = AttackPhase.RECOVER
				_phase_time = 0.64 if kind == Kind.FAIRY else 0.49
		AttackPhase.RECOVER:
			_phase_time -= delta
			if _phase_time <= 0.0:
				phase = AttackPhase.CHASE


func _find_ground_below_player() -> Vector2:
	var origin: Vector2 = target_player.global_position + Vector2(0.0, -8.0)
	var dest: Vector2 = target_player.global_position + Vector2(0.0, 640.0)
	var ray := PhysicsRayQueryParameters2D.create(origin, dest, collision_mask)
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		return hit.position
	return target_player.global_position


func _has_ground_ahead(dir_x: float) -> bool:
	var foot := global_position + Vector2(dir_x * 16.0, 0.0)
	var ray := PhysicsRayQueryParameters2D.create(foot + Vector2(0.0, -4.0), foot + Vector2(0.0, 12.0), collision_mask)
	return not get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func _follow_skeleton_route() -> void:
	_reset_navigation()
	if not is_instance_valid(target_player):
		velocity.x = 0.0
		return
	var landing := _find_ground_below_player()
	var dx := target_player.global_position.x - global_position.x
	var dy := landing.y - global_position.y
	var dir_x := signf(dx)
	if is_zero_approx(dir_x):
		dir_x = _facing
	var need_leap := absf(dy) > leap_height_threshold
	if not need_leap and is_on_floor() and absf(dx) > 16.0:
		var wall_ahead := test_move(global_transform, Vector2(dir_x * 12.0, 0.0))
		if wall_ahead or not _has_ground_ahead(dir_x):
			need_leap = true
	if need_leap and is_on_floor() and _leap_cooldown_left <= 0.0:
		_start_skeleton_leap(landing)
		return
	velocity.x = dir_x * move_speed if absf(dx) > 2.0 else 0.0


func _is_position_clear(pos: Vector2) -> bool:
	var col := get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if col == null or col.shape == null:
		return true
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = col.shape
	query.transform = Transform2D(0.0, pos + col.position + Vector2(0.0, -1.0))
	query.collision_mask = collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.margin = 0.0
	query.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func _find_safe_position(candidate: Vector2, prefer_dir_x: float = 1.0) -> Vector2:
	if _is_position_clear(candidate):
		return candidate
	var dir := 1.0 if prefer_dir_x >= 0.0 else -1.0
	var directions := [
		Vector2(dir, 0.0),
		Vector2(-dir, 0.0),
		Vector2(0.0, -1.0),
		Vector2(dir, -1.0).normalized(),
		Vector2(-dir, -1.0).normalized(),
		Vector2(0.0, 1.0),
	]
	for radius in [8.0, 16.0, 24.0, 32.0, 44.0, 56.0, 72.0, 92.0]:
		for d in directions:
			var test_pos: Vector2 = candidate + d * radius
			if _is_position_clear(test_pos):
				return test_pos
	if _is_position_clear(_leap_start):
		return _leap_start
	if is_instance_valid(target_player) and _is_position_clear(target_player.global_position):
		return target_player.global_position
	return candidate


func _eject_from_wall() -> void:
	if _is_position_clear(global_position):
		return
	var prefer_dir := -_facing
	if is_instance_valid(target_player) and absf(target_player.global_position.x - global_position.x) > 1.0:
		prefer_dir = signf(target_player.global_position.x - global_position.x)
	global_position = _find_safe_position(global_position, prefer_dir)
	velocity.y = minf(velocity.y, 0.0)


func _spawn_leap_afterimage() -> void:
	if not is_inside_tree() or hit_flash_sprite == null or hit_flash_sprite.texture == null:
		return
	var parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	if parent == null:
		return
	var ghost := AFTERIMAGE.new()
	ghost.texture = hit_flash_sprite.texture
	ghost.hframes = hit_flash_sprite.hframes
	ghost.vframes = hit_flash_sprite.vframes
	ghost.frame = hit_flash_sprite.frame
	ghost.flip_h = hit_flash_sprite.flip_h
	ghost.flip_v = hit_flash_sprite.flip_v
	ghost.texture_filter = hit_flash_sprite.texture_filter
	ghost.global_position = hit_flash_sprite.global_position
	ghost.global_rotation = hit_flash_sprite.global_rotation
	ghost.global_scale = hit_flash_sprite.global_scale
	ghost.z_as_relative = false
	ghost.z_index = -1
	ghost.tint = Color(1.0, 0.22, 0.18, 1.0)
	ghost.lifetime = 0.26
	ghost.initial_opacity = leap_afterimage_opacity
	parent.add_child(ghost)
	parent.move_child(ghost, 0)


func _start_skeleton_leap(landing: Vector2) -> void:
	_reset_navigation()
	_leap_active = true
	_leap_start = global_position
	var back_dir := -signf(landing.x - _leap_start.x)
	if is_zero_approx(back_dir):
		back_dir = -_facing
	_leap_target = _find_safe_position(landing, back_dir)
	_leap_elapsed = 0.0
	_leap_afterimage_timer = 0.0
	var dy := _leap_target.y - _leap_start.y
	_leap_arc_height = maxf(72.0, -dy * 0.35 + 56.0) if dy < 0.0 else 52.0
	var dist := _leap_start.distance_to(_leap_target)
	_leap_duration = clampf(dist / maxf(leap_speed, 100.0), 0.38, 0.85)
	if absf(_leap_target.x - _leap_start.x) > 2.0:
		_facing = signf(_leap_target.x - _leap_start.x)
	velocity = Vector2(_facing * move_speed, 0.0)
	_spawn_leap_afterimage()


func _advance_skeleton_leap(delta: float) -> void:
	if state == State.DEAD or state == State.STAGGERED or not is_instance_valid(target_player) or target_player.is_dead:
		_leap_active = false
		_eject_from_wall()
		velocity = Vector2.ZERO
		return
	_leap_elapsed += delta
	_leap_afterimage_timer += delta
	var t := clampf(_leap_elapsed / maxf(_leap_duration, 0.01), 0.0, 1.0)
	var next_pos := _leap_start.lerp(_leap_target, t)
	next_pos.y -= 4.0 * _leap_arc_height * t * (1.0 - t)
	global_position = next_pos
	velocity = Vector2(_facing * move_speed, 0.0)
	if _leap_afterimage_timer >= leap_afterimage_interval:
		_leap_afterimage_timer = 0.0
		_spawn_leap_afterimage()
	if t >= 1.0:
		_leap_active = false
		global_position = _find_safe_position(_leap_target, -_facing)
		_eject_from_wall()
		velocity = Vector2.ZERO
		_leap_cooldown_left = leap_cooldown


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


func _shield_can_hit(attack: Strike, direction: Vector2) -> bool:
	# 与实际出刀共用命中范围和地形检查，避免在够不到的距离反复挥空。
	_position_strike_hitbox(attack, direction)
	return weapon._combat_overlaps().has(target_player.hurtbox)


func _get_white_slash_palette() -> Texture2D:
	if _white_slash_palette != null:
		return _white_slash_palette
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.65, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.55),
		Color(1.0, 1.0, 1.0, 0.9),
		Color(1.0, 1.0, 1.0, 1.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.width = 128
	tex.height = 3
	_white_slash_palette = tex
	return tex


func _spawn_skeleton_slash() -> void:
	_release_active_slash()
	if not is_inside_tree():
		return
	var parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	if parent == null:
		return
	var slash := SLASH_SCENE.instantiate() as SlashVisual
	slash.follow_actor = self
	slash.follow_offset = hurtbox.position + Vector2(_facing * skeleton_slash_forward_offset, -skeleton_slash_up_offset)
	slash.slash_scale = skeleton_slash_scale
	slash.sweep_tick_limit = skeleton_slash_sweep_ticks
	slash.direction = 1.0
	slash.rotation = _strike_direction.angle() if _strike_direction.y != 0.0 else 0.0
	slash.scale = Vector2.ONE if _strike_direction.y != 0.0 else Vector2(_facing, 1.0)
	slash.fade_duration = 0.14
	slash.sweep_particle_count = 48
	slash.distortion_strength = 0.0
	slash.custom_palette = _get_white_slash_palette()
	slash.light_color = Color.WHITE
	slash.show_sword_sprite = false
	slash.disable_bloom = true
	parent.add_child(slash)
	slash.global_position = global_position + slash.follow_offset
	slash.start(_swing_total, skeleton_slash_glow_energy)
	_active_slash = slash


func _release_active_slash() -> void:
	if is_instance_valid(_active_slash):
		_active_slash.release()
	_active_slash = null


func _position_strike_hitbox(attack: Strike, direction: Vector2) -> void:
	var reach := 75.0 if attack == Strike.UPPERCUT else (
		SKELETON_SLASH_RADIUS * skeleton_slash_scale if _is_skeleton_sheet() else attack_distance
	)
	var height := 46.0 if not _is_skeleton_sheet() else maxf(34.0, SKELETON_SLASH_RADIUS * skeleton_slash_scale * 0.72)
	var slash_offset := Vector2(_facing * skeleton_slash_forward_offset, -skeleton_slash_up_offset) if (_is_skeleton_sheet() and attack != Strike.UPPERCUT) else Vector2.ZERO
	_weapon_shape.size = Vector2(reach, height)
	weapon.position = hurtbox.position + slash_offset + direction * reach * 0.5
	weapon.rotation = direction.angle()
	weapon.attack_direction = direction


func _begin_swing() -> void:
	phase = AttackPhase.SWING
	_swing_total = 0.23 if _strike == Strike.RUSH else 0.17
	_phase_time = _swing_total
	_position_strike_hitbox(_strike, _strike_direction)
	var data := AttackData.new()
	data.is_clashable = false
	data.is_parryable = _strike != Strike.SWEEP
	weapon.activate(data)
	if _is_skeleton_sheet():
		_spawn_skeleton_slash()
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		var pitch_mult := 0.90 if (_strike == Strike.HEAVY or _strike == Strike.RUSH) else 1.0
		sfx.play(&"enemy_slash", pitch_mult)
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


func _spawn_guard_vfx() -> void:
	if not is_inside_tree():
		return
	var fx_parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	if fx_parent != null:
		var fx := SHIELD_BLOCK_VFX.new()
		fx.facing = _facing
		fx.global_position = global_position + Vector2(_facing * SHIELD_FACE_OFFSET.x, SHIELD_FACE_OFFSET.y)
		fx_parent.add_child(fx)


func _enter_guard(spawn_vfx: bool) -> void:
	_release_active_slash()
	weapon.deactivate()
	_reset_navigation()
	phase = AttackPhase.CHASE
	_phase_time = 0.0
	velocity.x = 0.0
	_guard_flash = SHIELD_GUARD_DURATION
	if spawn_vfx:
		_spawn_guard_vfx()
	_update_skeleton_pose()
	queue_redraw()


func _accept_strike(_data: AttackData, attacker: Node2D, direction: Vector2) -> bool:
	if kind != Kind.SHIELD or state == State.STAGGERED:
		return true
	var incoming := direction
	if incoming.is_zero_approx() and is_instance_valid(attacker):
		incoming = global_position - attacker.global_position
	if incoming.x * _facing > 0.001:
		return true
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(&"shield_block")
	_enter_guard(true)
	return false


func on_parried(parrier: Node2D) -> void:
	if state == State.DEAD or _strike == Strike.SWEEP:
		return
	_release_active_slash()
	_leap_active = false
	parry_stagger_duration = 1.55 if kind == Kind.FAIRY else 1.25
	super.on_parried(parrier)
	_update_pose()


func die() -> void:
	if not _is_skeleton_sheet():
		super.die()
		return
	if state == State.DEAD:
		return
	state = State.DEAD
	_release_active_slash()
	_leap_active = false
	_death_time = 0.0
	weapon.deactivate()
	velocity = Vector2.ZERO
	collision_layer = 0
	if hurtbox != null:
		hurtbox.is_invincible = true
	var events := get_node_or_null("/root/Events")
	if events != null and events.has_signal("enemy_killed"):
		events.emit_signal("enemy_killed", self, rage_reward)
	died.emit()
	_update_skeleton_pose()
	queue_redraw()


func _is_skeleton_sheet() -> bool:
	return kind == Kind.SKELETON or kind == Kind.SHIELD


func _skeleton_idle_tex() -> Texture2D:
	return SWORD_IDLE if kind == Kind.SKELETON else SHIELD_IDLE


func _skeleton_walk_tex() -> Texture2D:
	return SWORD_WALK if kind == Kind.SKELETON else SHIELD_WALK


func _skeleton_attack_tex() -> Texture2D:
	return SWORD_ATTACK if kind == Kind.SKELETON else SHIELD_ATTACK


func _skeleton_death_tex() -> Texture2D:
	return SWORD_DEATH if kind == Kind.SKELETON else SHIELD_DEATH


func _set_sprite_sheet(tex: Texture2D, h_count: int, frame_idx: int, v_count: int = 1) -> void:
	if hit_flash_sprite.texture != tex:
		hit_flash_sprite.texture = tex
	if hit_flash_sprite.hframes != h_count:
		hit_flash_sprite.hframes = h_count
	if hit_flash_sprite.vframes != v_count:
		hit_flash_sprite.vframes = v_count
	hit_flash_sprite.frame = clampi(frame_idx, 0, h_count * v_count - 1)


func _setup_tip_glow() -> void:
	# 复刻 MEAC LightStar 双交叉光条与 BloomLight 柔光（纯白前摇闪光）。
	_tip_glow = Node2D.new()
	_tip_glow.name = "TipGlow"
	_tip_glow.z_index = 4
	_tip_glow.visible = false
	add_child(_tip_glow)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE])
	var white_palette := GradientTexture2D.new()
	white_palette.gradient = gradient
	white_palette.width = 16
	white_palette.height = 2
	_tip_glow_material = ShaderMaterial.new()
	_tip_glow_material.shader = TIP_GLOW_SHADER
	_tip_glow_material.set_shader_parameter(&"color_palette", white_palette)
	_tip_glow_material.set_shader_parameter(&"energy", 1.8)
	var specs := [
		[TIP_HALO_TEX, Vector2(42.0, 42.0), 0.48],
		[TIP_POINT_TEX, Vector2(48.0, 8.0), 0.95],
		[TIP_POINT_TEX, Vector2(8.0, 36.0), 0.85],
	]
	for spec in specs:
		var tex: Texture2D = spec[0]
		var dims: Vector2 = spec[1]
		var alpha: float = spec[2]
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sp.material = _tip_glow_material
		sp.scale = dims / tex.get_size()
		sp.modulate.a = alpha
		_tip_glow.add_child(sp)
	var tip_bloom := BloomControl.new()
	tip_bloom.name = "BloomControl"
	tip_bloom.bloom_enabled = false
	_tip_glow.add_child(tip_bloom)


func _update_tip_glow() -> void:
	if _tip_glow == null:
		return
	var show := state == State.IDLE and phase == AttackPhase.WINDUP
	_tip_glow.visible = show
	if not show:
		return
	var tip_idx := clampi(hit_flash_sprite.frame, 0, SKELETON_ATTACK_TIP_OFFSETS.size() - 1)
	var tip: Vector2 = SKELETON_ATTACK_TIP_OFFSETS[tip_idx]
	_tip_glow.position = Vector2(_facing * tip.x, tip.y)
	var progress := 1.0 - clampf(_phase_time / maxf(_windup_total, 0.01), 0.0, 1.0)
	_tip_glow.scale = Vector2.ONE * (lerpf(0.55, 1.35, progress) * windup_glint_scale)
	_tip_glow.rotation = -0.2 + progress * 0.45
	_tip_glow_material.set_shader_parameter(&"energy", lerpf(1.4, 3.2, progress) * windup_glint_energy)


func _update_skeleton_pose() -> void:
	_held_weapon.visible = false
	_shield.visible = false
	hit_flash_sprite.position = Vector2(0.0, SKELETON_SPRITE_OFFSET_Y)
	hit_flash_sprite.rotation = 0.0
	hit_flash_sprite.flip_h = _facing < 0.0
	hit_flash_sprite.modulate.a = 1.0
	if state == State.DEAD:
		var death_progress := clampf(_death_time / SKELETON_DEATH_DURATION, 0.0, 1.0)
		_set_sprite_sheet(_skeleton_death_tex(), 4, mini(3, int(death_progress * 4.0)))
		_update_tip_glow()
		return
	if state == State.STAGGERED:
		if kind == Kind.SHIELD:
			var hit_frame := 2 if stagger_time_left > parry_stagger_duration - 0.15 else 3
			_set_sprite_sheet(SHIELD_HIT, 4, hit_frame)
		else:
			_set_sprite_sheet(SWORD_IDLE, 4, 0)
			hit_flash_sprite.rotation = _facing * 0.28
	elif kind == Kind.SHIELD and _guard_flash > 0.0:
		var guard_progress := 1.0 - clampf(_guard_flash / SHIELD_GUARD_DURATION, 0.0, 1.0)
		_set_sprite_sheet(SHIELD_GUARD, 4, mini(3, int(guard_progress * 4.0)))
	elif phase == AttackPhase.WINDUP:
		var windup_progress := 1.0 - clampf(_phase_time / maxf(_windup_total, 0.01), 0.0, 1.0)
		_set_sprite_sheet(_skeleton_attack_tex(), 8, mini(5, int(windup_progress * 6.0)))
	elif phase == AttackPhase.SWING:
		var swing_progress := 1.0 - clampf(_phase_time / maxf(_swing_total, 0.01), 0.0, 1.0)
		_set_sprite_sheet(_skeleton_attack_tex(), 8, 6 if swing_progress < 0.5 else 7)
	elif absf(velocity.x) > 10.0:
		_set_sprite_sheet(_skeleton_walk_tex(), 4, int(_art_time * 8.0) % 4)
	else:
		_set_sprite_sheet(_skeleton_idle_tex(), 4, int(_art_time * 6.0) % 4)
	_update_tip_glow()


func _update_fairy_pose() -> void:
	_shield.visible = false
	hit_flash_sprite.position = Vector2(0.0, FAIRY_SPRITE_OFFSET_Y)
	hit_flash_sprite.flip_h = _facing > 0.0
	hit_flash_sprite.rotation = -_facing * 0.22 if state == State.STAGGERED else 0.0
	hit_flash_sprite.modulate.a = 1.0

	var airborne := not is_on_floor()
	var walking := not airborne and absf(velocity.x) > 10.0
	var windup_progress := 0.0
	var swing_progress := 0.0
	if state == State.STAGGERED:
		_set_sprite_sheet(FAIRY_IDLE, 1, 0, 1)
	elif phase == AttackPhase.WINDUP:
		windup_progress = 1.0 - clampf(_phase_time / maxf(_windup_total, 0.01), 0.0, 1.0)
		_set_sprite_sheet(FAIRY_ATTACK, FAIRY_SHEET_COLS, mini(4, int(windup_progress * 5.0)), FAIRY_SHEET_ROWS)
	elif phase == AttackPhase.SWING:
		swing_progress = 1.0 - clampf(_phase_time / maxf(_swing_total, 0.01), 0.0, 1.0)
		_set_sprite_sheet(FAIRY_ATTACK, FAIRY_SHEET_COLS, 5 + mini(2, int(swing_progress * 3.0)), FAIRY_SHEET_ROWS)
	elif airborne:
		_set_sprite_sheet(FAIRY_FLY, FAIRY_SHEET_COLS, int(_art_time * 12.0) % 8, FAIRY_SHEET_ROWS)
	elif walking:
		_set_sprite_sheet(FAIRY_WALK, FAIRY_SHEET_COLS, int(_art_time * 10.0) % 8, FAIRY_SHEET_ROWS)
	else:
		_set_sprite_sheet(FAIRY_IDLE, 1, 0, 1)

	_held_weapon.visible = state != State.DEAD
	var target_angle := 0.0
	if state == State.STAGGERED:
		_held_weapon.position = Vector2(_facing * 14.0, -24.0)
		target_angle = Vector2(_facing * 0.65, 1.0).angle()
	elif phase == AttackPhase.WINDUP:
		if _strike == Strike.UPPERCUT:
			_held_weapon.position = Vector2(_facing * 14.0, -24.0)
			target_angle = Vector2(_facing * 0.8, 0.65).angle()
		else:
			_held_weapon.position = Vector2(
				-_facing * lerpf(6.0, 14.0, windup_progress),
				lerpf(-40.0, -48.0, windup_progress)
			)
			target_angle = Vector2(-_facing * lerpf(0.55, 0.95, windup_progress), -1.0).angle()
	elif phase == AttackPhase.SWING:
		if _strike == Strike.HEAVY:
			var arc := lerpf(-1.2, 0.55, smoothstep(0.0, 0.78, swing_progress))
			var dir := Vector2(cos(arc) * _facing, sin(arc))
			_held_weapon.position = Vector2(_facing * 14.0, -34.0) + dir * 6.0
			target_angle = dir.angle()
		elif _strike == Strike.UPPERCUT:
			var arc := lerpf(0.35, -1.55, smoothstep(0.0, 0.75, swing_progress))
			var dir := Vector2(cos(arc) * _facing, sin(arc))
			_held_weapon.position = Vector2(_facing * 14.0, -38.0)
			target_angle = dir.angle()
		else:
			var arc := lerpf(-0.45, 0.25, smoothstep(0.0, 0.8, swing_progress))
			var dir := Vector2(cos(arc) * _facing, sin(arc))
			_held_weapon.position = Vector2(_facing * 18.0, -34.0)
			target_angle = dir.angle()
	else:
		var bob := sin(_art_time * 12.0) * 1.5 if walking else (sin(_art_time * 14.0) * 2.0 if airborne else 0.0)
		var sway := sin(_art_time * 10.0) * 0.14 if walking else (sin(_art_time * 12.0) * 0.1 if airborne else 0.0)
		_held_weapon.position = Vector2(_facing * 20.0, -39.0 + bob)
		target_angle = Vector2(_facing * 0.65, -1.0).angle() + _facing * sway
	_held_weapon.rotation = target_angle - FAIRY_WEAPON_REST_ANGLE


func _update_pose() -> void:
	if _is_skeleton_sheet():
		_update_skeleton_pose()
		return
	if kind == Kind.FAIRY:
		_update_fairy_pose()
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
	if _guard_flash > 0.0 and kind != Kind.SHIELD:
		draw_arc(center + Vector2(_facing * 18, 0), 17, 0, TAU, 28, Color(0.7, 1.2, 1.7), 2.0, true)


func _stagger_clock_offset() -> Vector2:
	var center := hurtbox.position if hurtbox != null else Vector2.ZERO
	return center + Vector2(0.0, -38.0 if kind == Kind.FAIRY else -31.0)


func _stagger_clock_radius() -> float:
	return 12.0


func _strike_color() -> Color:
	if _strike == Strike.SWEEP:
		return Color(1.45, 0.24, 0.21) if phase == AttackPhase.WINDUP else Color(1.25, 1.3, 1.4)
	if _strike == Strike.HEAVY:
		return Color(1.4, 1.05, 0.3)
	return Color(1.26, 1.28, 1.45)
