extends Control

const ENERGY_PER_CLOCK := 20.0
const CLOCK_SIZE := 24.0
const CLOCK_GAP := 6.0
# One 16px frame per energy point, from 1/20 to a full clock.
const CLOCKS := preload("res://assets/ui/time_energy_clocks.png")
const FRAME_SIZE := 16

var energy := 0.0:
	set(value):
		if energy != value:
			energy = value
			queue_redraw()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)


func _draw() -> void:
	var capacity := preload("res://player/time_arts.gd").CAPACITY
	var clock_slots := ceili(capacity / ENERGY_PER_CLOCK)
	var diameter := minf(CLOCK_SIZE, (size.x - (clock_slots - 1) * CLOCK_GAP) / clock_slots)
	if diameter <= 2.0:
		return
	for index in range(ceili(energy / ENERGY_PER_CLOCK)):
		var points := clampi(ceili(energy - index * ENERGY_PER_CLOCK), 1, int(ENERGY_PER_CLOCK))
		var src := Rect2((points - 1) * FRAME_SIZE, 0, FRAME_SIZE, FRAME_SIZE)
		var dest := Rect2(index * (diameter + CLOCK_GAP), (size.y - diameter) * 0.5, diameter, diameter)
		draw_texture_rect_region(CLOCKS, dest, src)
