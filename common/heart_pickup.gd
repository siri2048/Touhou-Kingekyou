class_name HeartPickup
extends CharacterBody2D

## 可拾取红心道具：横向 6 帧循环动画，落地弹性弹跳，玩家未满血时触碰回复 1 点生命，
## 并在玩家碰撞箱区域原地生成柔和的非像素红色光粒子（无重力、淡入淡出）。

const HEART_TEXTURE := preload("res://assets/heart_object.png")
const HEART_FRAMES := 6
const TERRAIN_MASK := 1
const PLAYER_MASK := 2

static var _heal_particle_texture: GradientTexture2D

@export_range(1, 10, 1) var heal_amount: int = 1
@export_range(1.0, 24.0, 1.0) var anim_fps: float = 10.0
@export_range(0.0, 1.0, 0.02) var pickup_delay: float = 0.12
@export_range(0.0, 1.0, 0.05) var bounce_restitution: float = 0.35
@export var affected_by_gravity: bool = true
@export_range(0.0, 24.0, 0.5, "suffix:px") var float_amplitude: float = 4.0
@export_range(0.2, 8.0, 0.1) var float_speed: float = 2.6

var _age: float = 0.0
var _base_y: float = 0.0
var _collected: bool = false
var _sprite: Sprite2D
var _pickup_area: Area2D
var _pickup_shape: CollisionShape2D


func _ready() -> void:
	add_to_group(&"heart_pickups")
	z_index = 4
	collision_layer = 0
	collision_mask = TERRAIN_MASK
	_base_y = position.y

	var body_col := get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if body_col == null:
		body_col = CollisionShape2D.new()
		body_col.name = "CollisionShape2D"
		var body_rect := RectangleShape2D.new()
		body_rect.size = Vector2(14.0, 14.0)
		body_col.shape = body_rect
		body_col.position = Vector2(0.0, -7.0)
		add_child(body_col)

	_sprite = get_node_or_null(^"Sprite") as Sprite2D
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "Sprite"
		_sprite.texture = HEART_TEXTURE
		_sprite.hframes = HEART_FRAMES
		_sprite.vframes = 1
		_sprite.frame = 0
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite.scale = Vector2(2.0, 2.0)
		_sprite.position = Vector2(0.0, -8.0)
		add_child(_sprite)
	else:
		_sprite.texture = HEART_TEXTURE
		_sprite.hframes = HEART_FRAMES
		_sprite.vframes = 1

	if get_node_or_null(^"AttackLight") == null:
		AttackLight.create(self, Color(1.0, 0.25, 0.32, 1.0), 0.9, 0.7, 20.0, Vector2(0.0, -8.0))

	_pickup_area = get_node_or_null(^"PickupArea") as Area2D
	if _pickup_area == null:
		_pickup_area = Area2D.new()
		_pickup_area.name = "PickupArea"
		_pickup_area.collision_layer = 0
		_pickup_area.collision_mask = PLAYER_MASK
		_pickup_area.monitorable = false
		_pickup_shape = CollisionShape2D.new()
		_pickup_shape.name = "CollisionShape2D"
		var sensor_rect := RectangleShape2D.new()
		sensor_rect.size = Vector2(24.0, 24.0)
		_pickup_shape.shape = sensor_rect
		_pickup_shape.position = Vector2(0.0, -8.0)
		_pickup_area.add_child(_pickup_shape)
		add_child(_pickup_area)
	else:
		_pickup_shape = _pickup_area.get_node_or_null(^"CollisionShape2D") as CollisionShape2D


func _physics_process(delta: float) -> void:
	if _collected:
		return
	_age += delta
	if _sprite != null:
		_sprite.frame = int(floor(_age * anim_fps)) % HEART_FRAMES

	if not affected_by_gravity:
		position.y = _base_y + sin(_age * float_speed) * float_amplitude
	else:
		var prev_vy := velocity.y
		if not is_on_floor():
			velocity.y += get_gravity().y * delta
		move_and_slide()

		if is_on_floor():
			if prev_vy > 90.0:
				velocity.y = -prev_vy * bounce_restitution
				velocity.x *= 0.65
			else:
				velocity.x = move_toward(velocity.x, 0.0, 520.0 * delta)
				if _sprite != null:
					_sprite.position.y = -8.0 + sin(_age * 4.5) * 2.0
		elif is_on_wall():
			velocity.x = -velocity.x * 0.5

	if _age >= pickup_delay:
		_try_collect()


func _try_collect() -> void:
	var candidate: Node2D = null
	if _pickup_area != null:
		for body in _pickup_area.get_overlapping_bodies():
			if body is Node2D and body.is_in_group(&"player"):
				candidate = body as Node2D
				break
	if candidate == null:
		var player := get_tree().get_first_node_in_group(&"player") as Node2D
		if is_instance_valid(player) and _overlaps_player_box(player):
			candidate = player
	if candidate == null:
		return
	if "is_dead" in candidate and bool(candidate.get("is_dead")):
		return
	if not ("lives_left" in candidate and "life_count" in candidate):
		return
	if int(candidate.get("lives_left")) >= int(candidate.get("life_count")):
		return
	if candidate.has_method(&"heal_life"):
		if not candidate.call(&"heal_life", heal_amount):
			return
	else:
		return
	_collected = true
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(&"heart_pickup")
	spawn_heal_particles(candidate)
	queue_free()


func _overlaps_player_box(player: Node2D) -> bool:
	var box_rect := _player_world_rect(player)
	var sensor_pos := global_position + Vector2(0.0, -8.0)
	var sensor_rect := Rect2(sensor_pos - Vector2(12.0, 12.0), Vector2(24.0, 24.0))
	return box_rect.intersects(sensor_rect)


func _player_world_rect(player: Node2D) -> Rect2:
	var col := player.get_node_or_null(^"PhysicsBox") as CollisionShape2D
	if col != null and col.shape is RectangleShape2D:
		var sz := (col.shape as RectangleShape2D).size
		return Rect2(col.global_position - sz * 0.5, sz)
	return Rect2(player.global_position + Vector2(-8.0, -56.0), Vector2(16.0, 56.0))


static func spawn_heal_particles(player: Node2D) -> CPUParticles2D:
	var col := player.get_node_or_null(^"PhysicsBox") as CollisionShape2D
	var box_center := Vector2(0.0, -28.0)
	var box_extents := Vector2(8.0, 28.0)
	if col != null and col.shape is RectangleShape2D:
		box_center = col.position
		box_extents = (col.shape as RectangleShape2D).size * 0.5

	var particles := CPUParticles2D.new()
	particles.name = "HeartHealParticles"
	particles.add_to_group(&"heart_heal_particles")
	particles.z_index = 6
	particles.local_coords = false
	particles.one_shot = true
	particles.explosiveness = 0.55
	particles.amount = 14
	particles.lifetime = 0.50
	particles.texture = _get_heal_particle_texture()
	particles.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	particles.material = mat

	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = box_extents
	particles.gravity = Vector2.ZERO
	particles.initial_velocity_min = 0.0
	particles.initial_velocity_max = 0.0
	particles.scale_amount_min = 0.12
	particles.scale_amount_max = 0.24

	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.0))
	scale_curve.add_point(Vector2(0.35, 1.0))
	scale_curve.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = scale_curve

	var color_ramp := Gradient.new()
	color_ramp.offsets = PackedFloat32Array([0.0, 0.28, 1.0])
	color_ramp.colors = PackedColorArray([
		Color(1.55, 0.62, 0.66, 0.0),
		Color(1.75, 0.72, 0.74, 0.98),
		Color(1.25, 0.36, 0.40, 0.0),
	])
	particles.color_ramp = color_ramp

	particles.position = box_center
	player.add_child(particles)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
	return particles


static func _get_heal_particle_texture() -> GradientTexture2D:
	if _heal_particle_texture != null:
		return _heal_particle_texture
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.42, 0.76, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 0.86, 0.88, 0.78),
		Color(1.0, 0.45, 0.48, 0.24),
		Color(1.0, 0.26, 0.30, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.width = 48
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = grad
	_heal_particle_texture = tex
	return tex
