class_name Afterimage
extends Sprite2D

# 角色某一瞬间的纯色剪影。生成器在创建时复制当前纹理、帧与变换，确保残影准确保留当时的姿态。

const SHADER := preload("res://assets/shaders/afterimage.gdshader")

## 剪影颜色；仅使用精灵的透明度遮罩。
var tint: Color = Color(0.62, 0.83, 1.0, 1.0)
## 残影消失前的存活秒数。淡出在前段较快，经过约三分之一寿命时已接近半透明。
var lifetime: float = 0.24
var initial_opacity: float = 1.0

var _age: float = 0.0
var _opacity: float = 1.0


func _ready() -> void:
	add_to_group("afterimages")
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = SHADER
	_opacity = initial_opacity
	_push(tint, _opacity)


func _process(delta: float) -> void:
	_age += delta
	var t := clampf(_age / maxf(lifetime, 0.001), 0.0, 1.0)
	_opacity = initial_opacity * pow(1.0 - t, 1.6)
	_push(tint, _opacity)
	if t >= 1.0:
		queue_free()


## 当前透明度，供调用方检查淡出进度。
func opacity() -> float:
	return _opacity


func _push(colour: Color, alpha: float) -> void:
	var shader_material := material as ShaderMaterial
	shader_material.set_shader_parameter("tint", colour)
	shader_material.set_shader_parameter("opacity", alpha)
