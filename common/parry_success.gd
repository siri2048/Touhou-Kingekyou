extends Node2D

const LIFETIME := 0.46
const SpriteFx := preload("res://common/skill_sprite_fx.gd")
const PARRY_FRAMES := preload("res://assets/vfx/time_arts/perfect_maid_parry.tres")
const AttackLightHelper := preload("res://common/attack_light.gd")
var _age := 0.0
var _light: PointLight2D


func _ready() -> void:
	add_to_group(&"parry_effects")
	z_index = 12
	var sparks := SpriteFx.make(PARRY_FRAMES, Vector2(100, 66))
	sparks.name = "ParrySparks"
	add_child(sparks)
	sparks.play(&"default", 1.35)
	_light = AttackLightHelper.create(self, Color(1.0, 0.76, 0.26, 1.0), 4.2, 1.9, 36.0)


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	if _light != null:
		_light.energy = 4.2 * pow(1.0 - clampf(_age / LIFETIME, 0.0, 1.0), 2.0)
	queue_redraw()


func _draw() -> void:
	var progress := clampf(_age / LIFETIME, 0.0, 1.0)
	var fade := pow(1.0 - progress, 2.0)
	var radius := lerpf(10.0, 85.0, 1.0 - pow(1.0 - progress, 3.0))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 80,
		Color(2.5, 1.65, 0.5, fade), 3.0 * (1.0 - progress) + 0.5, true)
	draw_arc(Vector2.ZERO, radius * 0.75, 0.0, TAU, 64,
		Color(1.4, 0.85, 0.25, fade * 0.6), 1.0, true)
	for ray in range(12):
		var direction := Vector2.from_angle(float(ray) * TAU / 12.0 + 0.12)
		var tip := radius + lerpf(30.0, 8.0, progress)
		draw_line(direction * radius * 0.8, direction * tip,
			Color(3.0, 2.2, 0.8, fade), 2.0, true)
	var hand_color := Color(2.4, 1.75, 0.65, fade)
	draw_line(Vector2.ZERO, Vector2.UP.rotated(progress * TAU) * radius * 0.65, hand_color, 2.0, true)
	draw_line(Vector2.ZERO, Vector2.UP.rotated(1.8) * radius * 0.42, hand_color, 2.0, true)
