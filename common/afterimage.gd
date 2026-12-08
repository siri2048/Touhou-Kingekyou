class_name Afterimage
extends Sprite2D

# One frozen copy of the character, painted as a flat silhouette. The emitter
# fills in texture/frame/transform from the live sprite at spawn time, so the
# ghost always shows exactly the pose the character was in at that instant.

const SHADER := preload("res://assets/shaders/afterimage.gdshader")

## Silhouette colour. Only the sprite's alpha mask is used.
var tint: Color = Color(0.839, 0.941, 1.0, 1.0)
## Seconds before this ghost is gone. The fade is front-loaded, so it is already
## half transparent a third of the way through.
var lifetime: float = 0.24

var _age: float = 0.0
var _opacity: float = 1.0


func _ready() -> void:
	add_to_group("afterimages")
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = SHADER
	_push(tint, 1.0)


func _process(delta: float) -> void:
	_age += delta
	var t := clampf(_age / maxf(lifetime, 0.001), 0.0, 1.0)
	_opacity = pow(1.0 - t, 1.6)
	_push(tint, _opacity)
	if t >= 1.0:
		queue_free()


## Current opacity, for callers that want to assert on the fade.
func opacity() -> float:
	return _opacity


func _push(colour: Color, alpha: float) -> void:
	var shader_material := material as ShaderMaterial
	shader_material.set_shader_parameter("tint", colour)
	shader_material.set_shader_parameter("opacity", alpha)
