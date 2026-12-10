class_name AttackLight
extends RefCounted

## 为发光攻击与战斗特效创建共用径向 PointLight2D，避免每次出刀重复构建渐变贴图。

static var _shared_texture: GradientTexture2D


static func create(
	parent: Node2D,
	light_color: Color,
	energy: float,
	light_scale: float,
	light_height: float = 32.0,
	local_pos: Vector2 = Vector2.ZERO
) -> PointLight2D:
	var light := PointLight2D.new()
	light.name = "AttackPointLight"
	light.position = local_pos
	light.color = light_color
	light.energy = maxf(0.0, energy)
	light.texture = _get_texture()
	light.texture_scale = maxf(0.05, light_scale)
	light.height = light_height
	light.range_item_cull_mask = 3
	light.shadow_enabled = false
	parent.add_child(light)
	return light


static func _get_texture() -> GradientTexture2D:
	if _shared_texture != null:
		return _shared_texture
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.62, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.75, 0.75, 0.75, 1.0),
		Color(0.20, 0.20, 0.20, 1.0),
		Color(0.0, 0.0, 0.0, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	_shared_texture = tex
	return _shared_texture
