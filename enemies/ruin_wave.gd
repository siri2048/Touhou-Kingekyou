extends CharacterBody2D

var wielder: Node2D
var direction := Vector2.RIGHT
var _life := 1.25
var _strike := Hitbox.new()


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	z_index = 5
	rotation = direction.angle()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(22, 34)
	var collider := CollisionShape2D.new()
	collider.shape = shape
	add_child(collider)
	var strike_shape := CollisionShape2D.new()
	strike_shape.name = "CollisionShape2D"
	strike_shape.shape = shape
	_strike.add_child(strike_shape)
	_strike.owner_actor = wielder
	_strike.collision_layer = 16
	_strike.collision_mask = 32
	_strike.monitoring = false
	_strike.use_owner_origin = false
	_strike.allows_melee_trade = false
	add_child(_strike)
	var data := AttackData.new()
	data.is_parryable = true
	data.is_clashable = false
	_strike.attack_direction = direction
	_strike.activate(data)


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0 or move_and_collide(direction * 375.0 * delta) != null:
		_strike.deactivate()
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var alpha := minf(1.0, _life * 8.0)
	for i in range(9):
		var t := float(i) / 8.0
		var y := lerpf(-23.0, 23.0, t)
		var x := 10.0 - (y * y) / 34.0
		draw_line(Vector2(x - (9.0 + sin(t * PI) * 12.0), y), Vector2(x, y),
			Color(0.66, 0.89, 1.18, alpha * 0.53), 3.0)
	draw_arc(Vector2(-15.0, 0.0), 26.0, -0.94, 0.94, 24, Color(1.3, 1.35, 1.42, alpha), 2.5, true)
