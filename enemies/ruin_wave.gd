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
	data.is_parryable = false
	data.is_clashable = false
	_strike.attack_direction = direction
	_strike.activate(data)
	AttackLight.create(self, Color(1.0, 0.20, 0.16, 1.0), 0.75, 1.1, 22.0)


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0 or move_and_collide(direction * 375.0 * delta) != null:
		_strike.deactivate()
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var alpha := minf(1.0, _life * 8.0)
	var steps := 12
	var front_pts := PackedVector2Array()
	var back_pts := PackedVector2Array()
	var mist_back_pts := PackedVector2Array()
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var y := lerpf(-22.0, 22.0, t)
		var front_x := 12.0 - (y * y) / 38.0
		var taper := cos((t - 0.5) * PI)
		front_pts.append(Vector2(front_x, y))
		if i > 0 and i < steps:
			back_pts.append(Vector2(front_x - 11.0 * taper, y))
			mist_back_pts.append(Vector2(front_x - 20.0 * taper, y))

	var mist_poly := PackedVector2Array(front_pts)
	for i in range(mist_back_pts.size() - 1, -1, -1):
		mist_poly.append(mist_back_pts[i])
	draw_colored_polygon(mist_poly, Color(0.95, 0.14, 0.14, alpha * 0.34))

	var blade_poly := PackedVector2Array(front_pts)
	for i in range(back_pts.size() - 1, -1, -1):
		blade_poly.append(back_pts[i])
	draw_colored_polygon(blade_poly, Color(1.08, 0.18, 0.16, alpha * 0.92))

	for i in range(5):
		var t := float(i + 1) / 6.0
		var y := lerpf(-18.0, 18.0, t)
		var x := 10.0 - (y * y) / 38.0
		var streak_len := 10.0 + sin(t * PI) * 14.0
		draw_line(Vector2(x - streak_len, y), Vector2(x - 2.0, y),
			Color(1.05, 0.28, 0.22, alpha * 0.55), 2.0)

	draw_polyline(front_pts, Color(1.45, 0.42, 0.32, alpha), 2.5, true)
