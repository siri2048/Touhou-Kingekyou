@tool
extends Control

const FRAME := preload("res://ui/dark_ages/frame_small.tres")
const COLORS := [Color("69dcff"), Color("65f3cf"), Color("cc9aff")]

@export_enum("Knife", "Step", "Field") var skill := 0:
	set(value):
		skill = value
		queue_redraw()


func _draw() -> void:
	draw_style_box(FRAME, Rect2(Vector2.ZERO, size))
	draw_set_transform(size * 0.5)
	var tint: Color = COLORS[skill]
	var white := Color("fff9df")
	match skill:
		0:
			draw_colored_polygon(PackedVector2Array([Vector2(-5, 2), Vector2(2, -5), Vector2(10, -10), Vector2(6, -2), Vector2(-2, 5)]), tint)
			draw_line(Vector2(-4, 2), Vector2(9, -9), white, 2)
			draw_line(Vector2(-4, 4), Vector2(-9, 9), Color("e38b96"), 3)
			draw_line(Vector2(-8, 0), Vector2(0, 8), white, 2)
		1:
			for x in [-6, 1]:
				draw_polyline(PackedVector2Array([Vector2(x, -7), Vector2(x + 7, 0), Vector2(x, 7)]), white if x == 1 else tint, 3)
			draw_line(Vector2(-10, 0), Vector2(-4, 0), tint, 2)
		2:
			draw_arc(Vector2.ZERO, 8, 0, TAU, 32, tint, 2)
			draw_line(Vector2.ZERO, Vector2(0, -5), white, 2)
			draw_line(Vector2.ZERO, Vector2(4, 2), white, 2)
			for axis in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_circle(axis * 9, 1.5, white)
