extends Node2D


func _ready() -> void:
	z_index = -100


func _draw() -> void:
	# A quiet ruined shaft: repeated masonry, inset columns and dim narrow seams
	# provide spatial detail that makes the local refraction easy to see.
	draw_rect(Rect2(-4096, -4096, 8192, 8192), Color(0.045, 0.055, 0.085))
	for row in range(-128, 129):
		var y := row * 24.0
		draw_line(Vector2(-4096, y), Vector2(4096, y), Color(0.105, 0.13, 0.18), 1.0)
		for column in range(-65, 66):
			var x := column * 64.0 + (32.0 if row % 2 == 0 else 0.0)
			draw_line(Vector2(x, y), Vector2(x, y + 24), Color(0.09, 0.115, 0.16), 1.0)
	for column in range(-24, 25):
		var x := column * 160.0
		draw_rect(Rect2(x - 13, -4096, 26, 8192), Color(0.065, 0.085, 0.125))
		draw_line(Vector2(x - 13, -4096), Vector2(x - 13, 4096), Color(0.16, 0.19, 0.25), 2.0)
		draw_line(Vector2(x + 13, -4096), Vector2(x + 13, 4096), Color(0.10, 0.14, 0.21), 1.0)
		for row in range(-20, 21):
			var y := row * 192.0 - 110.0
			draw_arc(Vector2(x + 80, y), 64, PI, TAU, 24, Color(0.15, 0.18, 0.24), 2.0)
			draw_line(Vector2(x + 16, y), Vector2(x + 16, y + 78), Color(0.1, 0.14, 0.2), 1.0)
			draw_line(Vector2(x + 144, y), Vector2(x + 144, y + 78), Color(0.1, 0.14, 0.2), 1.0)
