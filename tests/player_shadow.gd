extends Node2D

## 人物影子测试组件：整合多光源的距离与能量向量平滑投影墙面剪影，并绘制脚底接地椭圆影。
## 仅挂载于测试场景，不改动 player.tscn 与正式关卡。

@export var shadow_enabled: bool = true
@export var player_path: NodePath = ^"../Player"
@export var light_roots: Array[NodePath] = [NodePath("../FixedTorches"), NodePath("../CursorTorch")]
@export_range(0.0, 1.0, 0.05) var ground_shadow_alpha: float = 0.72
@export_range(0.0, 1.0, 0.05) var wall_shadow_alpha: float = 0.78
@export_range(64.0, 600.0, 8.0) var max_light_distance: float = 340.0
@export_range(4.0, 48.0, 1.0) var max_wall_offset: float = 22.0
@export_range(8.0, 120.0, 2.0) var projection_height_floor: float = 40.0
@export_range(40.0, 400.0, 10.0) var max_ground_ray_distance: float = 200.0
@export_range(0.0, 60.0, 1.0) var smoothing_speed: float = 20.0

var _player: CharacterBody2D
var _player_sprite: Sprite2D
var _wall_container: Node2D
var _wall_sprite: Sprite2D
var _unshaded_mat: CanvasItemMaterial

var _has_ground: bool = false
var _ground_point: Vector2 = Vector2.ZERO
var _height_above_ground: float = 0.0
var _smoothed_vec: Vector2 = Vector2.ZERO
var _smoothed_alpha: float = 0.0
var _initialized: bool = false


func _ready() -> void:
	z_as_relative = false
	z_index = -75
	_player = get_node_or_null(player_path) as CharacterBody2D
	if _player != null:
		_player_sprite = _player.get_node_or_null("Sprite") as Sprite2D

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


func _process(delta: float) -> void:
	update_shadow(delta)


func update_shadow(delta: float = 0.0) -> void:
	if not shadow_enabled or not is_instance_valid(_player) or not is_instance_valid(_player_sprite):
		_has_ground = false
		_smoothed_vec = Vector2.ZERO
		_smoothed_alpha = 0.0
		_initialized = false
		if _wall_sprite != null:
			_wall_sprite.visible = false
		queue_redraw()
		return

	var torso := _player.global_position + Vector2(0.0, -28.0)
	var integrated := _integrate_lights(torso)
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


func _integrate_lights(torso: Vector2) -> Dictionary:
	var acc := {
		"total_weight": 0.0,
		"weighted_vec": Vector2.ZERO,
	}
	for path in light_roots:
		var root_node := get_node_or_null(path)
		if root_node == null or not _is_node_visible_in_tree(root_node):
			continue
		_accumulate_lights_recursive(root_node, torso, acc)

	var total_weight := float(acc["total_weight"])
	var weighted_vec := acc["weighted_vec"] as Vector2
	var eff_vec := weighted_vec / (total_weight + 0.12)
	var vis := clampf(total_weight / (total_weight + 0.28), 0.0, 1.0)
	var dir_strength := clampf(eff_vec.length() * 1.35, 0.0, 1.0)
	var target_alpha := wall_shadow_alpha * vis * lerpf(0.55, 1.0, dir_strength)
	return {
		"vector": eff_vec,
		"alpha": target_alpha,
	}


func _accumulate_lights_recursive(node: Node, torso: Vector2, acc: Dictionary) -> void:
	if node is PointLight2D:
		var l := node as PointLight2D
		if l.visible and l.enabled and l.energy > 0.05:
			var delta := torso - l.global_position
			var dist := delta.length()
			if dist < max_light_distance:
				var u_dist := 1.0 - clampf(dist / max_light_distance, 0.0, 1.0)
				var falloff := smoothstep(0.0, 1.0, u_dist)
				var w := falloff * falloff * clampf(l.energy / 5.2, 0.0, 1.25)
				var h := maxf(l.height, projection_height_floor)
				var v := delta / sqrt(dist * dist + h * h)
				acc["total_weight"] = float(acc["total_weight"]) + w
				acc["weighted_vec"] = (acc["weighted_vec"] as Vector2) + v * w
	for child in node.get_children():
		if child is CanvasItem and not (child as CanvasItem).visible:
			continue
		_accumulate_lights_recursive(child, torso, acc)


func _update_wall_shadow() -> void:
	if _wall_sprite == null:
		return
	var src_tex: Texture2D = _player_sprite.texture
	if src_tex is CanvasTexture:
		src_tex = (src_tex as CanvasTexture).diffuse_texture
	if src_tex == null or _smoothed_alpha <= 0.01:
		_wall_sprite.visible = false
		return

	var vec_len := _smoothed_vec.length()
	_wall_sprite.visible = true
	_wall_sprite.texture = src_tex
	_wall_sprite.region_enabled = _player_sprite.region_enabled
	_wall_sprite.region_rect = _player_sprite.region_rect
	_wall_sprite.flip_h = _player_sprite.flip_h
	_wall_sprite.flip_v = _player_sprite.flip_v
	_wall_sprite.offset = _player_sprite.offset
	_wall_sprite.centered = _player_sprite.centered
	_wall_sprite.global_position = _player_sprite.global_position + _smoothed_vec * max_wall_offset
	_wall_sprite.scale = _player_sprite.scale * Vector2(1.0 + 0.06 * vec_len, 1.0 + 0.03 * vec_len)
	_wall_sprite.skew = clampf(_smoothed_vec.x * 0.28, -0.24, 0.24)
	_wall_sprite.modulate = Color(0.0, 0.0, 0.02, _smoothed_alpha)


func _update_ground_ray() -> void:
	var space := get_world_2d().direct_space_state
	if space == null:
		_has_ground = false
		return
	var origin := _player.global_position + Vector2(0.0, -4.0)
	var target := _player.global_position + Vector2(0.0, max_ground_ray_distance)
	var query := PhysicsRayQueryParameters2D.create(origin, target, 1)
	query.hit_from_inside = false
	query.exclude = [_player.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_has_ground = false
		return
	_has_ground = true
	_ground_point = hit["position"]
	_height_above_ground = maxf(0.0, _ground_point.y - _player.global_position.y)


func _is_node_visible_in_tree(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur is CanvasItem and not (cur as CanvasItem).visible:
			return false
		cur = cur.get_parent()
	return true


func _draw() -> void:
	if not shadow_enabled or not _has_ground:
		return
	var h_factor := clampf(1.0 - _height_above_ground / 160.0, 0.0, 1.0)
	if h_factor <= 0.02:
		return
	var local_ground := to_local(_ground_point)
	local_ground.x += _smoothed_vec.x * 8.0
	var rx := lerpf(6.0, 14.0, h_factor)
	var ry := lerpf(1.8, 3.6, h_factor)
	var alpha := ground_shadow_alpha * h_factor
	# 两层叠加：外层柔边 + 内层实心核心。
	draw_set_transform(local_ground, 0.0, Vector2(1.0, ry / rx))
	draw_circle(Vector2.ZERO, rx, Color(0.0, 0.0, 0.02, alpha * 0.45))
	draw_circle(Vector2.ZERO, rx * 0.65, Color(0.0, 0.0, 0.02, alpha * 0.75))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
