class_name AttackDistortion
extends MeshInstance2D

const DISTORT_SHADER := preload("res://assets/shaders/attack_distortion.gdshader")
const SHAPE := preload("res://assets/vfx/meac/warp_shape.png")


func _ready() -> void:
	add_to_group("attack_distortions")
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = DISTORT_SHADER
	(material as ShaderMaterial).set_shader_parameter("warp_shape", SHAPE)


func configure(strength: float, center: Vector2, opacity: float, time: float, thrust: bool = false) -> void:
	var shader_material := material as ShaderMaterial
	shader_material.set_shader_parameter("strength_px", strength)
	shader_material.set_shader_parameter("effect_center", center)
	shader_material.set_shader_parameter("trail_opacity", opacity)
	shader_material.set_shader_parameter("effect_time", time)
	shader_material.set_shader_parameter("thrust_mode", thrust)
