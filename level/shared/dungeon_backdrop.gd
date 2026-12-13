@tool
extends Node2D

## Fixed scenic groups. The three large rooms use the top left of a 640 px view as
## their origin. Smaller pieces can be placed independently in the level editor.
const STONE := preload("res://assets/dungeon_32px.png")
const IRON := preload("res://assets/dungeon-tileset-32px.png")
const WINDOW_TINT := Color(0.81, 0.81, 0.81)
const WINDOW_BRIGHTNESS := 0.56
const LINK_PITCH := 6.0

@export_enum("Shaft Hall", "Wind Hall", "Furnace", "Window", "Vent", "Chains",
	"Banner", "Pillar", "Grille", "Pottery", "Crates", "Flues", "Chute") var design := "Shaft Hall":
	set(value):
		design = value
		queue_redraw()
		if is_node_ready():
			_light.queue_redraw()

## Distance between hooks. Each link keeps the atlas pixel size.
@export_range(48, 512, 2, "suffix:px") var chain_span := 152:
	set(value):
		chain_span = value
		queue_redraw()

## Includes the capital and foot. Only the shaft repeats.
@export_range(64, 4096, 1, "suffix:px") var pillar_height := 320:
	set(value):
		pillar_height = value
		queue_redraw()

@onready var _light: Node2D = $Light


func _ready() -> void:
	_light.draw.connect(_draw_lighting)


func _draw() -> void:
	match design:
		"Shaft Hall":
			_shaft_hall()
		"Wind Hall":
			_wind_hall()
		"Furnace":
			_furnace()
		"Flues":
			for x in [-192, -64, 64, 192]:
				draw_rect(Rect2(x - 32, -22, 64, 44), Color("100d16"))
				for offset in range(-26, 27, 12):
					_pane(Rect2(x + offset, -17, 7, 34), Color("230f1d"), Color("933919"))
		"Window":
			_arch(0, -84, 76, 168, "9aacc4", "6094ac", "172e48")
		"Vent":
			_vent(Vector2.ZERO, 1.5)
		"Chains":
			var half_span := chain_span >> 1
			var sag := clampi(roundi(chain_span * 0.26), 25, 82)
			_drape(-half_span, half_span, 0, sag, "66718a")
			_chain(-half_span, 0, sag + 78, "66718a")
			_chain(half_span, 0, sag + 30, "66718a")
		"Chute":
			for x in [-48, 48]:
				_chain(x, 0, 524, "61748a")
		"Banner":
			_flag(0, 0, 42, 94, 0, "ffa997")
			_flag(40, 0, 30, 40, 1, "ba8c88")
		"Pillar":
			_column(0, 0, pillar_height, 1, "768398")
		"Grille":
			_arch(0, -128, 96, 256, "bc7461", "391525", "993a14", 3)
		"Pottery":
			_pots(-30, -37, "92776b")
		"Crates":
			_piece(STONE, Rect2(322, 416, 60, 42), Rect2(-44, -42, 60, 42), "bda287")
			_small_crate(17, -28)


func _shaft_hall() -> void:
	_column(96, 38, 844, 2, "627e9b")
	_column(520, 38, 492, 1, "627e9b")
	_column(164, 42, 460, 1, "b8b7ac")
	_column(464, 42, 492, 1, "b8b7ac")
	_drape(63, 164, 52, 54, "64718a")
	_drape(464, 520, 52, 33, "64718a")
	for x in [212, 428]:
		_flag(x, 54, 42, 99, 0, "ffbaa1")
	_chain(63, 48, 232, "46536c")
	_chain(520, 52, 154, "46536c")
	for x in [260, 380]:
		_arch(x, 148, 64, 120, "8699b5", "497689", "11233b")
	_arch(320, 100, 76, 168, "9aacc4", "6995b1", "1a354e")
	_pots(192, 417, "796257")
	_small_crate(516, 460)


func _wind_hall() -> void:
	for x in [126, 366, 528]:
		_column(x, -334, 520, 1, "70839b")
	_vent(Vector2(442, 154), 2)
	_vent(Vector2(248, 176), 1)
	_chain(117, -8, 169, "57657a")
	_drape(117, 248, -8, 59, "63728c")
	_drape(248, 366, -8, 39, "63728c")
	_drape(366, 555, -8, 70, "647194")
	_chain(555, -10, 227, "5b6974")
	_chain(580, -10, 173, "505965")
	_flag(300, 110, 34, 62, 2, "9d8169")
	_flag(142, 276, 44, 96, 0, "ffd5bc")
	_flag(544, 336, 36, 54, 1, "ed9784")
	_drape(176, 312, 276, 54, "677390")
	_chain(312, 276, 343, "555878")
	_chain(482, 334, 396, "555878")
	_pots(115, 475, "967669")
	_piece(IRON, Rect2(320, 416, 32, 32), Rect2(512, 480, 32, 32), "b69085")
	_piece(IRON, Rect2(354, 384, 28, 32), Rect2(545, 480, 28, 32), "b79885")


func _furnace() -> void:
	for x in [227, 427]:
		_arch(x, 276, 96, 385, "bb7663", "3c1727", "963b18", 3)
	_arch(327, 189, 128, 472, "d58474", "4c1820", "c85321", 3)
	for x in [186, 270, 383, 467]:
		_column(x, 319, 663, 1, "c4866e")
	for x in range(166, 486, 32):
		_piece(STONE, Rect2(224, 311, 32, 9), Rect2(x, 659, 32, 9), "905347")
	_chain(138, -10, 242, "73525d")
	_chain(492, -10, 118, "73525d")
	_drape(138, 330, 40, 73, "875d64")
	_drape(330, 492, 40, 54, "825866")
	_chain(330, 0, 97, "6e505c")
	_chain(568, 0, 430, "534252")
	_chain(44, 234, 510, "66454b")
	_flag(203, 108, 36, 52, 1, "f97b6b")
	_flag(425, 87, 42, 94, 0, "ff9a6c")
	_pots(53, 131, "ae8169")
	_piece(IRON, Rect2(354, 384, 28, 32), Rect2(140, 390, 28, 32), "916350")


func _piece(atlas: Texture2D, source: Rect2, destination: Rect2, tint: String) -> void:
	draw_texture_rect_region(atlas, destination, source, Color(tint))


func _pots(x: int, y: int, tint: String) -> void:
	_piece(STONE, Rect2(419, 421, 60, 37), Rect2(x, y, 60, 37), tint)


func _small_crate(x: int, y: int) -> void:
	_piece(STONE, Rect2(384, 430, 32, 28), Rect2(x, y, 32, 28), "b39676")


func _flag(x: int, y: int, width: int, height: int, variant: int, tint: String) -> void:
	var source := Rect2(128 + 32 * variant, 480, 32, 32 if variant == 1 else 64)
	_piece(STONE, source, Rect2(x - width * 0.5, y, width, height), tint)


func _chain(x: int, top: int, bottom: int, tint: String) -> void:
	_piece(IRON, Rect2(72, 384, 16, 10), Rect2(x - 8, top, 16, 10), tint)
	for y in range(top + 10, bottom - 3, int(LINK_PITCH)):
		_piece(IRON, Rect2(76, 394, 6, 6), Rect2(x - 3, y, 6, 6), tint)


func _drape(left: int, right: int, top: int, sag: int, tint: String) -> void:
	# Sample by arc length so the links stay equally spaced along the steep ends.
	var cable := Curve2D.new()
	var handle := Vector2((right - left) * 0.27, sag * 4.0 / 3.0)
	cable.add_point(Vector2(left, top + 5), Vector2.ZERO, handle)
	cable.add_point(Vector2(right, top + 5), Vector2(-handle.x, handle.y))
	var length := cable.get_baked_length()
	var count := ceili(length / LINK_PITCH)
	for i in count:
		var link := cable.sample_baked_with_rotation(length * (i + 0.5) / count)
		draw_set_transform(link.origin.round(), link.get_rotation() - PI * 0.5)
		_piece(IRON, Rect2(76, 394, 6, 8), Rect2(-3, -4, 6, 8), tint)
	draw_set_transform(Vector2.ZERO)
	for x in [left, right]:
		_piece(IRON, Rect2(72, 384, 16, 10), Rect2(x - 8, top, 16, 10), tint)


func _column(x: int, top: int, bottom: int, zoom: int, tint: String) -> void:
	var left := x - 16 * zoom
	var width := 32 * zoom
	_piece(STONE, Rect2(224, 178, 32, 20), Rect2(left, top, width, 20 * zoom), tint)
	var foot := bottom - 22 * zoom
	for y in range(top + 20 * zoom, foot, 104 * zoom):
		var height := mini(104 * zoom, foot - y)
		_piece(STONE, Rect2(224, 198, 32, float(height) / zoom), Rect2(left, y, width, height), tint)
	_piece(STONE, Rect2(224, 304, 32, 23), Rect2(left, foot, width, 23 * zoom), tint)


# Repeat only the masonry flanking the opening so the curved cap stays round.
func _arch(x: int, y: int, width: int, height: int, stone: String, high: String, low: String,
		bars: int = 1) -> void:
	var zoom := width / 64.0
	var left := x - width * 0.5
	var top := y + 32 * zoom
	var bottom := y + height - 8 * zoom
	_piece(STONE, Rect2(192, 372, 64, 32), Rect2(left, y, width, 32 * zoom), stone)
	for side in [0, 51]:
		var row := top
		while row < bottom:
			var length := minf(42 * zoom, bottom - row)
			_piece(STONE, Rect2(192 + side, 404, 13, length / zoom),
				Rect2(left + side * zoom, row, 13 * zoom, length), stone)
			row += length
	_piece(STONE, Rect2(192, 450, 64, 10), Rect2(left, bottom - 2 * zoom, width, 10 * zoom), stone)

	var radius := 20 * zoom
	var tint := WINDOW_TINT if design in ["Window", "Shaft Hall"] else Color.WHITE
	draw_circle(Vector2(x, top), radius, Color(high) * tint)
	_pane(Rect2(x - radius, top, radius * 2, bottom - top), Color(high) * tint, Color(low) * tint)
	for i in range(1, bars + 1):
		var offset := (2.0 * i / (bars + 1) - 1.0) * radius
		var start := top - sqrt(radius * radius - offset * offset)
		draw_rect(Rect2(x + roundf(offset) - 2, start, 4, bottom - start), Color("101722"))
	draw_rect(Rect2(x - radius, top + 18 * zoom, radius * 2, 3), Color("101722"))
	if bars > 1:
		for row in range(int(top) + 80, int(bottom), 83):
			draw_rect(Rect2(x - radius, row, radius * 2, 5), Color("160d17"))


func _pane(rect: Rect2, upper: Color, lower: Color) -> void:
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y)])
	draw_polygon(corners, PackedColorArray([upper, upper, lower, lower]))


func _vent(center: Vector2, zoom: float) -> void:
	# Clip the round rim out of its square tile, leaving the existing wall visible around it.
	var rim := PackedVector2Array()
	var uvs := PackedVector2Array()
	var glass := PackedVector2Array()
	var shades := PackedColorArray()
	for i in 48:
		var radial := Vector2.from_angle(TAU * i / 48.0)
		rim.append(center + radial * 31.5 * zoom)
		uvs.append((Vector2(352, 128) + radial * 31.5) / IRON.get_size())
		glass.append(center + radial * 26 * zoom)
		shades.append(Color("18363f").lerp(Color("48787e"), (radial.y + 1.0) * 0.5) * WINDOW_TINT)
	draw_polygon(rim, PackedColorArray([Color("9aafc9")]), uvs, IRON)
	draw_polygon(glass, shades)
	for x in [-16, 0, 16]:
		var half_height := sqrt(26 * 26 - x * x)
		draw_rect(Rect2(center + Vector2(x - 2, -half_height) * zoom,
			Vector2(4, half_height * 2) * zoom), Color("14232c"))


# Keep the additive pass below the solid tiles, torches, doors and combat effects.
func _draw_lighting() -> void:
	match design:
		"Shaft Hall":
			_glow(330, 210, 380, 335, "26446633", WINDOW_BRIGHTNESS)
			_glow(318, 168, 172, 175, "488acf45", WINDOW_BRIGHTNESS)
			_spill(Vector2(256, 187), Vector2(-65, 175), 43, "6cbee316")
			_spill(Vector2(322, 155), Vector2(-99, 274), 65, "6cbee31d")
			_spill(Vector2(378, 179), Vector2(-69, 202), 48, "6cbee314")
			_glow(165, 320, 142, 156, "b4562332")
			_glow(470, 320, 142, 156, "b4562332")
		"Wind Hall":
			_glow(418, 195, 327, 311, "204f6458", WINDOW_BRIGHTNESS)
			_vent_light(Vector2(442, 154), 2)
			_vent_light(Vector2(248, 176), 1)
			_glow(226, 461, 104, 119, "2239486a")
		"Furnace":
			_glow(333, 462, 401, 400, "6b281788")
			for x in [217, 427, 327]:
				_glow(x, 606, 152, 352, "bb431920")
			_glow(340, 465, 194, 320, "92331125")
		"Window":
			_glow(0, -18, 166, 180, "438dba52", WINDOW_BRIGHTNESS)
			_spill(Vector2(-9, -42), Vector2(-70, 193), 52, "6cbee31b")
			_spill(Vector2(14, -36), Vector2(-40, 157), 32, "79bbdb0e")
		"Vent":
			_vent_light(Vector2.ZERO, 1.5)
		"Grille":
			_glow(0, 62, 192, 245, "b7390b4a")
		"Flues":
			for x in [-192, -64, 64, 192]:
				_glow(x, 12, 70, 72, "bc3c1135")
		"Chute":
			# The two ends of the vertical passage share a faint rim behind the player.
			_glow(0, 260, 106, 510, "36777d32", 0.56)


func _vent_light(center: Vector2, zoom: float) -> void:
	_glow(center.x, center.y, 110 * zoom, 100 * zoom, "42839555", WINDOW_BRIGHTNESS)
	_spill(center, Vector2(-95, 150) * zoom, 46 * zoom, "70c2ce1b")
	_spill(center + Vector2(16, 0) * zoom, Vector2(-66, 122) * zoom, 25 * zoom, "70c2ce11")


func _glow(x: float, y: float, width: float, height: float, tint: String, brightness: float = 0.95) -> void:
	var color := Color(tint)
	color.a *= brightness
	_light.draw_rect(Rect2(x - width, y - height, width * 2, height * 2), color)


func _spill(origin: Vector2, direction: Vector2, radius: float, tint: String) -> void:
	# Overlap two soft pools: light widens and dissipates away from the opening.
	var length := direction.length()
	_light.draw_set_transform(origin, direction.angle())
	_glow(length * 0.24, 0, length * 0.40, radius * 0.64, tint, WINDOW_BRIGHTNESS)
	_glow(length * 0.54, 0, length * 0.52, radius, tint, WINDOW_BRIGHTNESS)
	_light.draw_set_transform(Vector2.ZERO)
