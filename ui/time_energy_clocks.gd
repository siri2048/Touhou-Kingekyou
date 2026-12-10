extends Control

const ENERGY_PER_CLOCK := 20.0
const CLOCK_SIZE := 24.0
const CLOCK_GAP := 6.0
const FACE_COLOR := Color("#1d2a37")
const FILL_COLOR := Color("#8cc9ed")
const RIM_COLOR := Color("#779eb7")
const HAND_COLOR := Color("#eef8ff")

var energy := 0.0:
	set(value):
		if energy != value:
			energy = value
			queue_redraw()


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var capacity := preload("res://player/time_arts.gd").CAPACITY
	var clock_slots := ceili(capacity / ENERGY_PER_CLOCK)
	var diameter := minf(CLOCK_SIZE, (size.x - (clock_slots - 1) * CLOCK_GAP) / clock_slots)
	if diameter <= 2.0:
		return
	var radius := diameter * 0.5 - 0.5
	for index in range(ceili(energy / ENERGY_PER_CLOCK)):
		var fill := minf((energy - index * ENERGY_PER_CLOCK) / ENERGY_PER_CLOCK, 1.0)
		var center := Vector2(diameter * 0.5 + index * (diameter + CLOCK_GAP), size.y * 0.5)
		_draw_clock(center, radius, fill)


func _draw_clock(center: Vector2, radius: float, fill: float) -> void:
	var sweep := TAU * fill
	if fill >= 1.0:
		draw_circle(center, radius, FILL_COLOR, true, -1.0, true)
	else:
		draw_circle(center, radius, FACE_COLOR, true, -1.0, true)
		var segments := ceili(48.0 * fill)
		var wedge := PackedVector2Array([center])
		for point in range(segments + 1):
			wedge.append(center + Vector2.UP.rotated(sweep * point / segments) * radius)
		draw_colored_polygon(wedge, FILL_COLOR)
	draw_arc(center, radius, 0.0, TAU, 48, RIM_COLOR, 1.0, true)
	var hand_tip := center + Vector2.UP.rotated(sweep) * radius
	draw_line(center, hand_tip, HAND_COLOR, 1.5, true)
	draw_circle(center, 1.5, HAND_COLOR, true, -1.0, true)
