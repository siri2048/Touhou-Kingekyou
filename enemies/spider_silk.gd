extends Node2D

const EXTEND_TIME := 0.22
const HOLD_TIME := 0.28
const LIFETIME := 2.7

var player: CharacterBody2D
var span := Vector2.ZERO
var _age := 0.0


func _ready() -> void:
	process_physics_priority = 8
	z_index = 3


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME or not is_instance_valid(player):
		queue_free()
		return
	queue_redraw()
	if player.is_dead or _age < EXTEND_TIME:
		return
	var hurtbox: Hurtbox = player.hurtbox
	var collider := hurtbox.get_node(^"CollisionShape2D") as CollisionShape2D
	var size := (collider.shape as RectangleShape2D).size
	var current := Rect2(collider.global_position - size * 0.5, size)
	var motion: Vector2 = player.motion_this_physics_frame()
	var previous := Rect2(current.position - motion, size)
	var thread := Rect2(global_position + Vector2(span.x, -2.0), Vector2(span.y - span.x, 4.0))
	if thread.intersects(current.merge(previous)):
		player.catch_spider_silk(HOLD_TIME)
		queue_free()


func _draw() -> void:
	var growth := minf(1.0, _age / EXTEND_TIME)
	var left := Vector2(span.x * growth, 0)
	var right := Vector2(span.y * growth, 0)
	var alpha := minf(1.0, (LIFETIME - _age) / 0.3)
	draw_line(left, right, Color(0.55, 0.76, 0.92, alpha * 0.45), 5.0)
	draw_line(left, right, Color(1.2, 1.2, 1.2, alpha), 1.5)
	for x in range(ceili(left.x) + 12, floori(right.x) - 6, 24):
		draw_line(Vector2(x - 3, 3), Vector2(x + 3, -3), Color(0.91, 0.96, 1, alpha), 1.0)
