extends Node2D

@export var speed := 720.0
@export var range_limit := 320.0
var direction := Vector2.RIGHT
var wielder: CharacterBody2D
var hit_targets: Array[Node]
var waiting := true
var _distance_left: float
var _hitbox := Hitbox.new()
var _shape := RectangleShape2D.new()
var _collider := CollisionShape2D.new()


func _ready() -> void:
	_distance_left = range_limit
	_collider.shape = _shape
	_collider.name = "CollisionShape2D"
	_hitbox.collision_layer = 8
	_hitbox.collision_mask = 64
	_hitbox.monitoring = false
	_hitbox.owner_actor = wielder
	_hitbox.use_owner_origin = false
	_hitbox.attack_direction = direction
	_hitbox.add_child(_collider)
	add_child(_hitbox)
	_hitbox.set_physics_process(false)
	_hitbox.hit_confirmed.connect(_on_hit)


func launch() -> void:
	waiting = false
	var data := AttackData.new()
	data.is_clashable = false
	_hitbox.activate(data)
	_hitbox._hit_targets = hit_targets
	queue_redraw()


func _physics_process(delta: float) -> void:
	if waiting or wielder.is_dead:
		return
	var start := global_position
	var distance := minf(speed * delta, _distance_left)
	var end := start + direction * distance
	var ray := PhysicsRayQueryParameters2D.create(start, end, 1)
	ray.hit_from_inside = true
	var wall := get_world_2d().direct_space_state.intersect_ray(ray)
	if not wall.is_empty():
		end = wall.position
	var travel := start.distance_to(end)
	if travel > 0.01:
		# 查询飞刀经过的整段路径，避免高速运动漏过受击框。
		_shape.size = Vector2(travel, 6.0)
		_collider.position.x = travel * 0.5
		_hitbox._physics_process(0.0)
	global_position = end
	_distance_left -= travel
	if not wall.is_empty() or _distance_left <= 0.01:
		_hitbox.deactivate()
		queue_free()


func _draw() -> void:
	if waiting:
		draw_arc(Vector2.ZERO, 10, 0, TAU, 24, Color(0.46, 0.82, 1, 0.58), 1.0, true)
		draw_line(Vector2(11, 0), Vector2(24, 0), Color(0.46, 0.82, 1, 0.58), 1.0, true)
	else:
		draw_line(Vector2(-32, 0), Vector2(-3, 0), Color(0.39, 0.78, 1.0, 0.5), 2.0, true)
	draw_colored_polygon(PackedVector2Array([Vector2(-8, -2), Vector2(3, -3),
		Vector2(12, 0), Vector2(3, 3), Vector2(-8, 2)]), Color(0.81, 0.94, 1.0))


func _on_hit(_data: AttackData, _target: Node2D, hit_pos: Vector2) -> void:
	var combat := wielder.get_node(^"BasicAttack") as BasicAttack
	combat.play_hit_feedback(hit_pos, direction)
