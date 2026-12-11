class_name ShieldBlockVfx
extends Node2D

const AttackLightHelper := preload("res://common/attack_light.gd")
const LIFETIME := 0.20
const ARC_SEGMENTS := 28
const HALF_ARC_RAD := deg_to_rad(70.0)

var facing: float = 1.0
var _age: float = 0.0
var _light: PointLight2D


func _ready() -> void:
	add_to_group(&"shield_block_effects")
	z_index = 6
	scale.x = 1.0 if facing >= 0.0 else -1.0
	_light = AttackLightHelper.create(self, Color(0.55, 0.9, 1.0, 1.0), 0.7, 0.65, 24.0)
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	if _light != null:
		var t := clampf(_age / LIFETIME, 0.0, 1.0)
		_light.energy = 0.7 * (1.0 - t) * (1.0 - t)
	queue_redraw()


func _draw() -> void:
	var t := clampf(_age / LIFETIME, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)
	var fade := pow(1.0 - t, 1.6)
	var rx := lerpf(5.0, 9.5, eased)
	var ry := lerpf(14.4, 17.5, eased)
	var center := Vector2(lerpf(0.0, 3.0, eased), 0.0)
	var points := PackedVector2Array()
	for i in range(ARC_SEGMENTS + 1):
		var angle := lerpf(-HALF_ARC_RAD, HALF_ARC_RAD, float(i) / float(ARC_SEGMENTS))
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	draw_polyline(points, Color(0.55, 0.82, 1.0, fade * 0.35), 2.2, true)
	draw_polyline(points, Color(0.82, 0.94, 1.0, fade * 0.85), 1.2, true)
