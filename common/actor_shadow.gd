class_name ActorShadow
extends Node2D

## 通用二维角色/怪物影子组件：整合多光源距离与能量向量生成连续墙面投影剪影，并绘制脚底接地椭圆影。

@export var shadow_enabled: bool = true
@export_range(0.0, 1.0, 0.05) var ground_shadow_alpha: float = 0.72
@export_range(0.0, 1.0, 0.05) var wall_shadow_alpha: float = 0.78
@export_range(64.0, 600.0, 8.0) var max_light_distance: float = 340.0
@export_range(4.0, 48.0, 1.0) var max_wall_offset: float = 22.0
@export_range(8.0, 120.0, 2.0) var projection_height_floor: float = 40.0
@export_range(40.0, 400.0, 10.0) var max_ground_ray_distance: float = 200.0
@export_range(0.0, 60.0, 1.0) var smoothing_speed: float = 20.0
@export_range(6.0, 32.0, 1.0) var ground_radius_x: float = 14.0

var _actor: CharacterBody2D
var _sprite: Sprite2D
var _wall_container: Node2D
var _wall_sprite: Sprite2D
var _unshaded_mat: CanvasItemMaterial

var _torso_offset_y: float = -24.0
var _alpha_scale: float = 1.0
var _has_ground: bool = false
var _ground_point: Vector2 = Vector2.ZERO
var _height_above_ground: float = 0.0
var _smoothed_vec: Vector2 = Vector2.ZERO
var _smoothed_alpha: float = 0.0
var _initialized: bool = false


func _ready() -> void:
	z_as_relative = false
	z_index = -75

	_unshaded_mat = CanvasItemMaterial.new()
	_unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED

	_wall_container = Node2D.new()
	_wall_container.name = "WallProjectedShadows"
	_wall_container.z_as_relative = false
	_wall_container.z_index = -85
	add_child(_wall_container)

	_wall_sprite = Sprite2D.new()
	_wall_sprite.name = "ShadowSprite0"
	_wall_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_wall_sprite.material = _unshaded_mat
	_wall_sprite.visible = false
	_wall_container.add_child(_wall_sprite)


func bind_actor(target_actor: CharacterBody2D, alpha_scale: float = 1.0) -> void:
	_actor = target_actor
	_alpha_scale = maxf(0.0, alpha_scale)
	_sprite = _resolve_sprite(target_actor)
	_infer_dimensions(target_actor)


func update_with_lights(lights: Array[PointLight2D], delta: float = 0.0) -> void:
	if not shadow_enabled or not is_instance_valid(_actor) or not is_instance_valid(_sprite) \
			or not _actor.visible or not _sprite.visible \
			or ("state" in _actor and int(_actor.get("state")) == 2):
		_has_ground = false
		_smoothed_vec = Vector2.ZERO
		_smoothed_alpha = 0.0
		_initialized = false
		if _wall_sprite != null:
			_wall_sprite.visible = false
		queue_redraw()
		return

	var torso := _actor.global_position + Vector2(0.0, _torso_offset_y)
	var integrated := _integrate_lights(torso, lights)
	var eff_vec := integrated["vector"] as Vector2
	var target_alpha := float(integrated["alpha"])

	if delta > 0.0 and smoothing_speed > 0.0 and _initialized:
		var alpha_t := 1.0 - exp(-smoothing_speed * delta)
		_smoothed_vec = _smoothed_vec.lerp(eff_vec, alpha_t)
		_smoothed_alpha = lerpf(_smoothed_alpha, target_alpha, alpha_t)
	else:
		_smoothed_vec = eff_vec
		_smoothed_alpha = target_alpha
		_initialized = true

	_update_wall_shadow()
	_update_ground_ray()
	queue_redraw()


func _resolve_sprite(target_actor: CharacterBody2D) -> Sprite2D:
	if target_actor == null:
		return null
	var sprite := target_actor.get_node_or_null("Sprite") as Sprite2D
	if sprite != null:
		return sprite
	return target_actor.get_node_or_null("Sprite2D") as Sprite2D


func _infer_dimensions(target_actor: CharacterBody2D) -> void:
	_torso_offset_y = _sprite.position.y if _sprite != null else -24.0
	ground_radius_x = 14.0
	if target_actor == null:
		return
	var shape_node: CollisionShape2D = null
	for candidate_name in ["PhysicsBox", "CollisionShape2D", "Body"]:
		var node := target_actor.get_node_or_null(candidate_name) as CollisionShape2D
		if node != null and node.shape != null:
			shape_node = node
			break
	if shape_node == null:
		return
	_torso_offset_y = shape_node.position.y
	if shape_node.shape is RectangleShape2D:
		var half_w := (shape_node.shape as RectangleShape2D).size.x * 0.5
		ground_radius_x = clampf(half_w * 1.05, 10.0, 22.0)
	elif shape_node.shape is CircleShape2D:
		ground_radius_x = clampf((shape_node.shape as CircleShape2D).radius, 10.0, 22.0)


func _integrate_lights(torso: Vector2, lights: Array[PointLight2D]) -> Dictionary:
	var total_weight := 0.0
	var weighted_vec := Vector2.ZERO

	for l in lights:
		if not is_instance_valid(l) or not l.visible or not l.enabled or l.energy <= 0.05:
			continue
		var delta := torso - l.global_position
		var dist := delta.length()
		if dist >= max_light_distance:
			continue
		var u_dist := 1.0 - clampf(dist / max_light_distance, 0.0, 1.0)
		var falloff := smoothstep(0.0, 1.0, u_dist)
		var w := falloff * falloff * clampf(l.energy / 5.2, 0.0, 1.25)
		var h := maxf(l.height, projection_height_floor)
		var v := delta / sqrt(dist * dist + h * h)
		total_weight += w
		weighted_vec += v * w

	var eff_vec := weighted_vec / (total_weight + 0.12)
	var vis := clampf(total_weight / (total_weight + 0.28), 0.0, 1.0)
	var dir_strength := clampf(eff_vec.length() * 1.35, 0.0, 1.0)
	var target_alpha := wall_shadow_alpha * _alpha_scale * vis * lerpf(0.55, 1.0, dir_strength)
	return {
		"vector": eff_vec,
		"alpha": target_alpha,
	}


func _update_wall_shadow() -> void:
	if _wall_sprite == null:
		return
	var src_tex: Texture2D = _sprite.texture
	if src_tex is CanvasTexture:
		src_tex = (src_tex as CanvasTexture).diffuse_texture
	if src_tex == null or _smoothed_alpha <= 0.01:
		_wall_sprite.visible = false
		return

	var vec_len := _smoothed_vec.length()
	var total_frames := maxi(1, _sprite.hframes * _sprite.vframes)
	_wall_sprite.visible = true
	_wall_sprite.texture = src_tex
	_wall_sprite.region_enabled = _sprite.region_enabled
	_wall_sprite.region_rect = _sprite.region_rect
	_wall_sprite.hframes = _sprite.hframes
	_wall_sprite.vframes = _sprite.vframes
	_wall_sprite.frame = clampi(_sprite.frame, 0, total_frames - 1)
	_wall_sprite.flip_h = _sprite.flip_h
	_wall_sprite.flip_v = _sprite.flip_v
	_wall_sprite.offset = _sprite.offset
	_wall_sprite.centered = _sprite.centered
	_wall_sprite.global_rotation = _sprite.global_rotation
	_wall_sprite.global_position = _sprite.global_position + _smoothed_vec * max_wall_offset
	_wall_sprite.scale = _sprite.global_scale * Vector2(1.0 + 0.06 * vec_len, 1.0 + 0.03 * vec_len)
	_wall_sprite.skew = clampf(_smoothed_vec.x * 0.28, -0.24, 0.24)
	_wall_sprite.modulate = Color(0.0, 0.0, 0.02, _smoothed_alpha)


func _update_ground_ray() -> void:
	var space := get_world_2d().direct_space_state
	if space == null:
		_has_ground = false
		return
	var origin := _actor.global_position + Vector2(0.0, -4.0)
	var target := _actor.global_position + Vector2(0.0, max_ground_ray_distance)
	var query := PhysicsRayQueryParameters2D.create(origin, target, 1)
	query.hit_from_inside = false
	query.exclude = [_actor.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_has_ground = false
		return
	_has_ground = true
	_ground_point = hit["position"]
	_height_above_ground = maxf(0.0, _ground_point.y - _actor.global_position.y)


func _draw() -> void:
	if not shadow_enabled or not _has_ground:
		return
	var h_factor := clampf(1.0 - _height_above_ground / 160.0, 0.0, 1.0)
	if h_factor <= 0.02:
		return
	var local_ground := to_local(_ground_point)
	local_ground.x += _smoothed_vec.x * 8.0
	var rx := lerpf(ground_radius_x * 0.43, ground_radius_x, h_factor)
	var ry := lerpf(1.8, 3.6, h_factor)
	var alpha := ground_shadow_alpha * _alpha_scale * h_factor
	draw_set_transform(local_ground, 0.0, Vector2(1.0, ry / rx))
	draw_circle(Vector2.ZERO, rx, Color(0.0, 0.0, 0.02, alpha * 0.45))
	draw_circle(Vector2.ZERO, rx * 0.65, Color(0.0, 0.0, 0.02, alpha * 0.75))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
