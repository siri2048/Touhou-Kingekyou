extends Node2D

## 近战敌人的视觉层：参考 MEAC 历史顶点条带和 LightStar 交叉星芒，不参与伤害判定。
const TRAIL := preload("res://enemies/enemy_attack_trail.gd")
const STAR := preload("res://assets/vfx/meac/light_point.png")
const GLOW := preload("res://assets/shaders/knife_tip_glow.gdshader")
var _previous_phase := -1
var _charge: Node2D
var _charge_material: ShaderMaterial

func _ready() -> void:
	z_index = 4
	_charge = Node2D.new()
	add_child(_charge)
	_charge_material = ShaderMaterial.new()
	_charge_material.shader = GLOW
	_charge_material.set_shader_parameter("color_palette", TRAIL.palette(Color(1.0, 0.4, 0.13)))
	for size in [Vector2(38, 7), Vector2(7, 28)]:
		var sprite := Sprite2D.new()
		sprite.texture = STAR
		sprite.scale = size / STAR.get_size()
		sprite.material = _charge_material
		_charge.add_child(sprite)
	_charge.hide()

func advance(phase: int, remaining: float, facing: float) -> void:
	var enemy := get_parent()
	var center: Vector2 = enemy.hurtbox.position
	var direction: Vector2 = enemy.weapon.attack_direction
	if direction.is_zero_approx():
		direction = Vector2(facing, 0)
	var shape := enemy.weapon.get_node("CollisionShape2D").shape as RectangleShape2D
	var color: Color = enemy._strike_color() if enemy.has_method("_strike_color") else Color(1.0, 0.4, 0.13)
	_charge.visible = phase == 1 and enemy.state == 0 and enemy.get("custom_windup_glint") != true
	if _charge.visible:
		var progress := 1.0 - clampf(remaining / maxf(enemy.windup_time, remaining), 0.0, 1.0)
		_charge.position = center + Vector2(facing * shape.size.x * 0.55, -8)
		_charge.scale = Vector2.ONE * lerpf(0.35, 1.2, progress)
		_charge.rotation = -0.25 + progress * 0.5
		_charge_material.set_shader_parameter("energy", 0.8 + progress * 2.4)
	if phase == 2 and _previous_phase != 2 and enemy.get("custom_attack_trail") != true:
		var cut := TRAIL.new()
		cut.wielder = enemy
		cut.attack_direction = direction
		cut.reach = shape.size.x
		cut.half_width = shape.size.y * 0.5
		cut.duration = maxf(0.04, remaining)
		cut.tint = color
		cut.disable_bloom = enemy.get("disable_trail_bloom") == true
		get_tree().current_scene.add_child(cut)
		cut.global_position = enemy.global_position + center
	_previous_phase = phase
