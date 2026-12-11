class_name NormalMapTorch
extends Node2D

## 带 8 帧火把动画与焰心点光源的可复用测试火把节点。

@export var light_color: Color = Color(1.0, 0.78, 0.28, 1.0)
@export_range(0.0, 12.0, 0.05) var base_energy: float = 5.2
@export_range(1.0, 200.0, 1.0) var light_height: float = 56.0
@export_range(0.2, 6.0, 0.05) var light_scale: float = 2.3
@export var shadows_enabled: bool = true
@export var flicker_enabled: bool = true
@export_range(0.0, 0.6, 0.01) var flicker_energy_amplitude: float = 0.24
@export_range(0.0, 4.0, 0.05) var flicker_position_amplitude: float = 1.1
@export_range(0.5, 20.0, 0.1) var flicker_speed: float = 9.0
## 焰心位置偏移（32x64 居中精灵中对应像素 (15.5, 30.0)）。
@export var flame_core_offset: Vector2 = Vector2(-0.5, -2.0)

@onready var _sprite: AnimatedSprite2D = $TorchSprite
@onready var _light: PointLight2D = $FlameLight

var _phase: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	_phase = fmod(absf(global_position.x * 0.037 + global_position.y * 0.053), TAU)
	_apply_static_light_properties()
	if _sprite != null and not _sprite.is_playing():
		_sprite.play("burn")


func _process(delta: float) -> void:
	if _light == null:
		return
	if not flicker_enabled:
		_apply_static_light_properties()
		return
	_time += delta
	var t := _time * flicker_speed + _phase
	var wave := sin(t) * 0.55 + sin(t * 2.17 + 1.3) * 0.30 + cos(t * 3.73) * 0.15
	_light.energy = maxf(0.0, base_energy * (1.0 + wave * flicker_energy_amplitude))
	_light.height = maxf(1.0, light_height + wave * 3.5)
	_light.position = flame_core_offset + Vector2(
		sin(t * 1.9 + 0.4) * flicker_position_amplitude,
		cos(t * 2.3 + 0.9) * flicker_position_amplitude
	)


func apply_light_settings(energy: float, height: float, scale_value: float) -> void:
	base_energy = energy
	light_height = height
	light_scale = scale_value
	if is_node_ready():
		_apply_static_light_properties()


func _apply_static_light_properties() -> void:
	if _light == null:
		return
	_light.color = light_color
	_light.energy = base_energy
	_light.height = light_height
	_light.texture_scale = light_scale
	_light.shadow_enabled = shadows_enabled
	_light.position = flame_core_offset
