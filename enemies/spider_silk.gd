extends Node2D

const EXTEND_TIME := 0.22
const HOLD_TIME := 0.28
const LIFETIME := 2.7
const THREAD_COLOR := Color(0.70, 0.69, 0.64, 1.0)

var player: CharacterBody2D
var end_x := 0.0
var _age := 0.0


func _ready() -> void:
	process_physics_priority = 8
	z_index = 3
	var thread_material := CanvasItemMaterial.new()
	thread_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = thread_material


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME or not is_instance_valid(player):
		queue_free()
		return
	queue_redraw()
	if player.is_dead or _age < EXTEND_TIME:
		return
	var hurtbox: Hurtbox = player.hurtbox
	if player.is_dashing and hurtbox.is_invincible:
		return
	var collider := hurtbox.get_node(^"CollisionShape2D") as CollisionShape2D
	var size := (collider.shape as RectangleShape2D).size
	var current := Rect2(collider.global_position - size * 0.5, size)
	var motion: Vector2 = player.motion_this_physics_frame()
	var previous := Rect2(current.position - motion, size)
	var thread := Rect2(global_position + Vector2(minf(end_x, 0.0), -2.0), Vector2(absf(end_x), 4.0))
	if thread.intersects(current.merge(previous)):
		player.catch_spider_silk(HOLD_TIME)
		queue_free()


func _draw() -> void:
	var growth := minf(1.0, _age / EXTEND_TIME)
	var length := absf(end_x) * growth
	if length < 1.0:
		return
	var direction := signf(end_x)
	var sag := minf(length * 0.018, 1.5)
	var alpha := minf(1.0, (LIFETIME - _age) / 0.3)
	var thread := PackedVector2Array()
	for index in range(7):
		var progress := float(index) / 6.0
		thread.append(Vector2(direction * length * progress, sin(PI * progress) * sag))
	draw_polyline(thread, Color(THREAD_COLOR, alpha * 0.85), 1.0, true)

	for distance in range(14, floori(length) - 12, 31):
		var x := direction * distance
		var y := sin(PI * float(distance) / length) * sag
		var fiber_length := 7 + distance % 6
		var fiber := PackedVector2Array([
			Vector2(x, y),
			Vector2(x + direction * fiber_length * 0.5, y + 1.0),
			Vector2(x + direction * fiber_length, y),
		])
		draw_polyline(fiber, Color(THREAD_COLOR, alpha * 0.40), 1.0, true)
