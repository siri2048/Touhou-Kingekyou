extends Node2D

## 琪斯美砸地激起的单个地面碎石：
## 1) ERUPTING：从地面向上蹦出并附带灰土粒子，可被完美弹反；
## 2) REFLECTED：被弹反后亮起蓝色描边与 0.7 不透明度蓝色残影，高速飞向 Boss 撞破并造成少量伤害。

enum RockState { ERUPTING, REFLECTED }

const AFTERIMAGE := preload("res://common/afterimage.gd")
const PIXEL_DEATH_VFX := preload("res://enemies/sprite_pixel_death_vfx.gd")
const OUTLINE_SHADER := preload("res://assets/shaders/kisume_outline_unshaded.gdshader")
const ROCK_MAIN_COLOR := Color("#2a3642")
const ROCK_DARK_COLOR := Color("#1a222b")
const ROCK_LIGHT_COLOR := Color("#495b6c")
const DEBRIS_IMMUNITY_UNTIL_FRAME_META := &"kisume_debris_immune_until_frame"

static var _rock_texture: ImageTexture

@export_range(80.0, 650.0, 10.0) var hop_speed: float = 360.0
@export_range(0.2, 2.0, 0.05, "suffix:s") var max_erupt_lifetime: float = 1.05
@export_range(200.0, 1400.0, 20.0) var reflected_speed: float = 680.0
@export_range(0.3, 3.0, 0.1, "suffix:s") var max_reflected_lifetime: float = 1.6
@export_range(1, 30, 1) var damage_to_player: int = 10
@export_range(1, 30, 1) var reflected_damage: int = 5
@export_range(0.0, 2.0, 0.05, "suffix:s") var parry_debris_immunity_duration: float = 0.50
@export var erupt_outline_color: Color = Color(1.15, 0.86, 0.22, 1.0)
@export var reflected_color: Color = Color(0.28, 0.80, 1.0, 1.0)
@export_range(0.0, 1.0, 0.05) var reflected_afterimage_opacity: float = 0.7
@export_range(0.005, 0.1, 0.002, "suffix:s") var afterimage_interval: float = 0.018
@export_range(0.04, 0.5, 0.01, "suffix:s") var afterimage_lifetime: float = 0.16

var direction: float = 1.0
var source_boss: Node2D

var rock_state: RockState = RockState.ERUPTING
var _age: float = 0.0
var _start_y: float = 0.0
var _velocity := Vector2.ZERO
var _gravity_y: float = 980.0
var _spin_speed: float = 8.0
var _fly_dir := Vector2.UP
var _afterimage_clock: float = 0.0
var _target_player: Node2D
var _parrier: Node2D
var _hitbox := Hitbox.new()
var _sprite: Sprite2D
var _outline: Sprite2D
var _outline_material: ShaderMaterial
var _dust: CPUParticles2D
var _cleaned_up: bool = false
var _immunity_suppressed_player: bool = false


static func grant_debris_immunity(target: Node, duration_sec: float) -> void:
	if not is_instance_valid(target) or duration_sec <= 0.0:
		return
	var frames := maxi(1, ceili(duration_sec * float(Engine.physics_ticks_per_second)))
	var until_frame := Engine.get_physics_frames() + frames
	var current_until := int(target.get_meta(DEBRIS_IMMUNITY_UNTIL_FRAME_META, 0))
	target.set_meta(DEBRIS_IMMUNITY_UNTIL_FRAME_META, maxi(current_until, until_frame))


static func is_target_debris_immune(target: Node) -> bool:
	if not is_instance_valid(target) or not target.has_meta(DEBRIS_IMMUNITY_UNTIL_FRAME_META):
		return false
	return Engine.get_physics_frames() < int(target.get_meta(DEBRIS_IMMUNITY_UNTIL_FRAME_META, 0))


func _ready() -> void:
	add_to_group(&"kisume_debris_rocks")
	z_index = 4
	process_physics_priority = -1
	_target_player = get_tree().get_first_node_in_group(&"player") as Node2D
	_gravity_y = float(ProjectSettings.get_setting("physics/2d/default_gravity", 980.0))
	_start_y = global_position.y

	_setup_sprite_and_outline()
	_setup_dust_particles()
	_setup_hitbox()

	var dir_sign := 1.0 if direction >= 0.0 else -1.0
	_velocity = Vector2(dir_sign * 30.0, -hop_speed)
	_spin_speed = dir_sign * 9.5


func _physics_process(delta: float) -> void:
	var rate := _time_rate()
	var elapsed := delta * rate
	if elapsed <= 0.000001:
		return
	_age += elapsed

	if rock_state == RockState.ERUPTING:
		_sync_debris_immunity()
		_velocity.y += _gravity_y * elapsed
		global_position += _velocity * elapsed
		_sprite.rotation += _spin_speed * elapsed
		if (_velocity.y > 0.0 and global_position.y >= _start_y + 4.0) or _age >= max_erupt_lifetime:
			_cleanup()
	else:
		_tick_reflected(elapsed)


func _tick_reflected(elapsed: float) -> void:
	if is_instance_valid(source_boss) and (not "state" in source_boss or int(source_boss.get("state")) != EnemyBase.State.DEAD):
		var boss_aim := _boss_aim_position()
		var to_boss := boss_aim - global_position
		if to_boss.length_squared() > 1.0:
			_fly_dir = to_boss.normalized()
		global_position += _fly_dir * (reflected_speed * elapsed)
		_sprite.rotation += _spin_speed * 2.0 * elapsed
		_step_afterimages(elapsed)
		if global_position.distance_to(boss_aim) <= 30.0:
			_impact_boss(boss_aim)
			return
	else:
		if not is_instance_valid(source_boss):
			source_boss = null
		global_position += _fly_dir * (reflected_speed * elapsed)
		_sprite.rotation += _spin_speed * 2.0 * elapsed
		_step_afterimages(elapsed)

	if _age >= max_reflected_lifetime:
		_cleanup()


func on_parried(parrier: Node2D) -> void:
	if rock_state != RockState.ERUPTING:
		return
	grant_debris_immunity(parrier, parry_debris_immunity_duration)
	var tree := get_tree()
	if tree != null:
		for rock in tree.get_nodes_in_group(&"kisume_debris_rocks"):
			if is_instance_valid(rock) and rock != self and rock.has_method(&"_sync_debris_immunity"):
				rock._sync_debris_immunity()
	rock_state = RockState.REFLECTED
	_parrier = parrier if is_instance_valid(parrier) else null
	_age = 0.0
	_afterimage_clock = 0.0
	_hitbox.deactivate()
	if _outline != null:
		_outline.visible = true
	if _outline_material != null:
		_outline_material.set_shader_parameter(&"outline_color", Color(reflected_color.r, reflected_color.g, reflected_color.b, 1.0))
	if is_instance_valid(source_boss):
		_fly_dir = (_boss_aim_position() - global_position).normalized()
	else:
		source_boss = null
		_fly_dir = Vector2(0.0, -1.0)
	_spawn_afterimage()


func _impact_boss(impact_pos: Vector2) -> void:
	if is_instance_valid(source_boss):
		var boss_hurtbox := source_boss.get_node_or_null(^"Hurtbox") as Hurtbox
		if boss_hurtbox != null and not boss_hurtbox.is_invincible:
			var data := AttackData.new()
			data.damage = reflected_damage
			data.knockback = Vector2.ZERO
			data.is_parryable = false
			data.is_clashable = false
			data.set_meta(&"damage_source", &"kisume_debris")
			var attacker: Node2D = _parrier if is_instance_valid(_parrier) else self
			boss_hurtbox.receive_hit(data, attacker, impact_pos, _fly_dir)
	var juice := get_node_or_null("/root/Juice")
	if juice != null:
		juice.shake(1.6, 0.08, _fly_dir)
	_spawn_shatter_particles()
	_cleanup()


func _on_hit_confirmed(_data: AttackData, _target: Node2D, _hit_pos: Vector2) -> void:
	_cleanup()


func _cleanup() -> void:
	if _cleaned_up:
		return
	_cleaned_up = true
	_hitbox.deactivate()
	var parent := get_parent()
	if parent != null and is_instance_valid(_sprite):
		var vfx := PIXEL_DEATH_VFX.spawn_from_sprite(_sprite, parent)
		if is_instance_valid(vfx):
			vfx.global_position = _sprite.global_position
	queue_free()


func _boss_aim_position() -> Vector2:
	var hb := source_boss.get_node_or_null(^"Hurtbox") as Node2D
	if hb != null:
		return hb.global_position
	return source_boss.global_position + Vector2(0.0, -24.0)


func _setup_sprite_and_outline() -> void:
	var tex := _get_rock_texture()
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	_sprite.texture = tex
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2(1.75, 1.75)
	_sprite.position = Vector2(0.0, -12.0)
	add_child(_sprite)

	_outline = Sprite2D.new()
	_outline.name = "Outline"
	_outline.texture = tex
	_outline.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_outline.show_behind_parent = true
	_outline.visible = true
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	mat.set_shader_parameter(&"outline_color", erupt_outline_color)
	mat.set_shader_parameter(&"outline_width", 1.0)
	mat.set_shader_parameter(&"use_8_way", true)
	mat.set_shader_parameter(&"hframes", 1)
	mat.set_shader_parameter(&"frame_index", 0)
	_outline.material = mat
	_outline_material = mat
	_sprite.add_child(_outline)


func _setup_dust_particles() -> void:
	_dust = CPUParticles2D.new()
	_dust.name = "DustParticles"
	_dust.z_index = -1
	_dust.position = Vector2(0.0, -2.0)
	_dust.amount = 10
	_dust.lifetime = 0.38
	_dust.one_shot = true
	_dust.explosiveness = 0.9
	_dust.direction = Vector2(signf(direction) * 0.25, -1.0).normalized()
	_dust.spread = 48.0
	_dust.gravity = Vector2(0.0, 260.0)
	_dust.initial_velocity_min = 45.0
	_dust.initial_velocity_max = 120.0
	_dust.scale_amount_min = 2.0
	_dust.scale_amount_max = 4.0
	_dust.color = Color(0.32, 0.38, 0.44, 0.80)
	_dust.emitting = true
	add_child(_dust)


func _setup_hitbox() -> void:
	var hit_shape := CollisionShape2D.new()
	hit_shape.name = "CollisionShape2D"
	hit_shape.position = Vector2(0.0, -12.0)
	var hit_rect := RectangleShape2D.new()
	hit_rect.size = Vector2(28.0, 26.0)
	hit_shape.shape = hit_rect
	_hitbox.add_child(hit_shape)
	# owner_actor 指向碎石自身，保证弹反碎石只弹飞碎石本身，不会误击晕琪斯美。
	_hitbox.owner_actor = self
	_hitbox.collision_layer = 16
	_hitbox.collision_mask = 32
	_hitbox.monitoring = false
	_hitbox.use_owner_origin = false
	_hitbox.allows_melee_trade = false
	_hitbox.blocked_by_terrain = false
	_hitbox.attack_direction = Vector2.ZERO
	_hitbox.impact_direction = Vector2(signf(direction) * 0.35, -0.9).normalized()
	add_child(_hitbox)

	var data := AttackData.new()
	data.damage = damage_to_player
	data.is_parryable = true
	data.is_clashable = false
	data.knockback = Vector2(90.0, -100.0)
	_hitbox.activate(data)
	_hitbox.hit_confirmed.connect(_on_hit_confirmed)
	_sync_debris_immunity()


func _sync_debris_immunity() -> void:
	if rock_state != RockState.ERUPTING or not is_instance_valid(_target_player):
		return
	if is_target_debris_immune(_target_player):
		if not (_target_player in _hitbox._hit_targets):
			_hitbox._hit_targets.append(_target_player)
		_immunity_suppressed_player = true
	elif _immunity_suppressed_player:
		_hitbox._hit_targets.erase(_target_player)
		_immunity_suppressed_player = false


func _step_afterimages(delta: float) -> void:
	_afterimage_clock -= delta
	while _afterimage_clock <= 0.0:
		_afterimage_clock += maxf(afterimage_interval, 0.005)
		_spawn_afterimage()


func _spawn_afterimage() -> void:
	var parent := get_parent()
	if parent == null or _sprite == null or _sprite.texture == null:
		return
	var ghost := AFTERIMAGE.new()
	ghost.texture = _sprite.texture
	ghost.offset = _sprite.offset
	ghost.centered = _sprite.centered
	ghost.flip_h = _sprite.flip_h
	ghost.flip_v = _sprite.flip_v
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.tint = reflected_color
	ghost.lifetime = afterimage_lifetime
	ghost.initial_opacity = reflected_afterimage_opacity
	ghost.z_as_relative = false
	ghost.z_index = z_index - 1
	parent.add_child(ghost)
	ghost.global_transform = Transform2D(_sprite.global_rotation, _sprite.global_scale, 0.0, _sprite.global_position)


func _spawn_shatter_particles() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var burst := CPUParticles2D.new()
	burst.name = "ShatterBurst"
	burst.global_position = global_position
	burst.z_index = z_index + 1
	burst.amount = 10
	burst.lifetime = 0.25
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.spread = 180.0
	burst.gravity = Vector2(0.0, 320.0)
	burst.initial_velocity_min = 70.0
	burst.initial_velocity_max = 160.0
	burst.scale_amount_min = 1.8
	burst.scale_amount_max = 3.2
	burst.color = Color(0.55, 0.85, 1.0, 0.9)
	parent.add_child(burst)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


func _time_rate() -> float:
	if is_instance_valid(_target_player):
		var arts := _target_player.get_node_or_null(^"TimeArts")
		if arts != null:
			return arts.rate_at(global_position)
	return 1.0


static func _get_rock_texture() -> ImageTexture:
	if _rock_texture != null:
		return _rock_texture
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(4, 20):
		for x in range(4, 20):
			var dx := absf(float(x) - 11.5)
			var dy := absf(float(y) - 11.5)
			if dx + dy * 1.1 <= 8.5 and (dx <= 7.0 and dy <= 6.5):
				if x <= 8 and y <= 9:
					img.set_pixel(x, y, ROCK_LIGHT_COLOR)
				elif x >= 15 or y >= 16:
					img.set_pixel(x, y, ROCK_DARK_COLOR)
				else:
					img.set_pixel(x, y, ROCK_MAIN_COLOR)
	_rock_texture = ImageTexture.create_from_image(img)
	return _rock_texture
