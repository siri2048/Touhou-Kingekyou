extends Control

const BACKGROUND := preload("res://assets/level-map-background.png")
const KEYCAP_SCRIPT := preload("res://ui/keycap_icon.gd")
const ART_SIZE := Vector2(1672, 941)
const CampaignSave := preload("res://common/campaign_save.gd")
const STAGE_NAMES := CampaignSave.LEVEL_NAMES
const STAGE_SCENES := CampaignSave.LEVELS
const STAGE_POSITIONS := [Vector2(760, 225), Vector2(900, 465), Vector2(792, 806)]

var _selected_stage := 0

@onready var _body_font: Font = get_theme_default_font()
@onready var _bold_font: FontVariation = _make_bold_font()
@onready var _label_shade: GradientTexture2D = _make_label_shade()
var _confirm_keycap: Control


func _ready() -> void:
	var bgm: BackgroundMusic = get_node("/root/Bgm")
	if scene_file_path == "res://level/Level1/exit_map.tscn":
		bgm.play(BackgroundMusic.CLEAR, BackgroundMusic.MAP)
	else:
		bgm.play(BackgroundMusic.MAP)
	_confirm_keycap = KEYCAP_SCRIPT.make("J", 1.65, 1.8)
	add_child(_confirm_keycap)
	_position_confirm_keycap()
	resized.connect(_on_resized)


func _on_resized() -> void:
	_position_confirm_keycap()
	queue_redraw()


func _position_confirm_keycap() -> void:
	if _confirm_keycap == null:
		return
	var art_scale := minf(size.x / ART_SIZE.x, size.y / ART_SIZE.y)
	var offset := (size - ART_SIZE * art_scale) * 0.5
	_confirm_keycap.pixel_scale = 1.65 * art_scale
	_confirm_keycap.position = offset + Vector2(1584.0, 854.0) * art_scale


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_A:
			_selected_stage = maxi(0, _selected_stage - 1)
		KEY_D:
			_selected_stage = mini(STAGE_NAMES.size() - 1, _selected_stage + 1)
		KEY_J:
			get_viewport().set_input_as_handled()
			var scene_path: String = STAGE_SCENES[_selected_stage]
			var result := get_tree().change_scene_to_file(scene_path)
			if result != OK:
				push_error("Could not open %s: %s" % [scene_path, error_string(result)])
			return
		_:
			return
	get_viewport().set_input_as_handled()
	queue_redraw()


func _draw() -> void:
	var art_scale := minf(size.x / ART_SIZE.x, size.y / ART_SIZE.y)
	var offset := (size - ART_SIZE * art_scale) * 0.5
	draw_rect(Rect2(Vector2.ZERO, size), Color("#050e26"))
	draw_set_transform(offset, 0.0, Vector2.ONE * art_scale)
	draw_texture_rect(BACKGROUND, Rect2(Vector2.ZERO, ART_SIZE), false)

	_draw_route(Vector2(836, 131), Vector2(835, 167), Vector2(754, 168),
		STAGE_POSITIONS[0], Color("#bbedff"))
	_draw_route(STAGE_POSITIONS[0], Vector2(762, 359), Vector2(900, 334),
		STAGE_POSITIONS[1], Color("#a9c9e8a5"))
	_draw_route(STAGE_POSITIONS[1], Vector2(900, 624), Vector2(776, 651),
		STAGE_POSITIONS[2], Color("#a9c9e8a5"))
	for index in range(STAGE_POSITIONS.size()):
		_draw_stage(index)

	draw_texture_rect(_label_shade, Rect2(42, 112, 392, 114), false)
	draw_line(Vector2(45, 123), Vector2(45, 210), Color("#32dfff"), 2.0, true)
	draw_string(_body_font, Vector2(67, 141), "关卡选择", HORIZONTAL_ALIGNMENT_LEFT,
		-1, 17, Color("#a7d0ee"))
	draw_string(_bold_font, Vector2(67, 186), "通往旧地狱", HORIZONTAL_ALIGNMENT_LEFT,
		-1, 42, Color("#eef5ff"))
	_draw_confirm_hint()


func _draw_route(start: Vector2, bend_out: Vector2, bend_in: Vector2, finish: Vector2,
		color: Color) -> void:
	var route := Curve2D.new()
	route.bake_interval = 3.0
	route.add_point(start, Vector2.ZERO, bend_out - start)
	route.add_point(finish, bend_in - finish)
	var length := route.get_baked_length()
	var distance := 10.0
	while distance < length:
		draw_circle(route.sample_baked(distance), 2.3, color, true, -1.0, true)
		distance += 11.5


func _draw_stage(index: int) -> void:
	var center: Vector2 = STAGE_POSITIONS[index]
	var selected := index == _selected_stage
	var radius := 40.0 if selected else 38.0
	var rim := Color("#31e2ff") if selected else Color("#8daed0")
	var text_color := Color("#f5fbff") if selected else Color("#d2e1f1")
	var font: Font = _bold_font if selected else _body_font
	if selected:
		for glow in range(1, 8):
			var color := Color(0.08, 0.73, 1.0, (8 - glow) * 0.014)
			draw_circle(center, radius + glow * 2, color, false, 2.0, true)
	draw_circle(center, radius, Color("#091c3b"), true, -1.0, true)
	draw_circle(center, radius, rim, false, 2.3 if selected else 1.5, true)
	draw_circle(center, radius - 6, Color("#416589"), false, 1.0, true)
	if selected:
		draw_circle(center, radius - 8, Color("#14345c"), true, -1.0, true)
	_draw_centered_text(font, center, "%02d" % (index + 1), 26, text_color)

	draw_texture_rect(_label_shade, Rect2(center + Vector2(46, -37), Vector2(236, 74)), false)
	var baseline := (_body_font.get_ascent(27) - _body_font.get_descent(27)) * 0.5
	draw_string(font, center + Vector2(62, baseline), STAGE_NAMES[index],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 27, text_color)


func _draw_confirm_hint() -> void:
	draw_string(_body_font, Vector2(1534, 880), "确认", HORIZONTAL_ALIGNMENT_LEFT,
		-1, 20, Color("#f1f6ff"))


func _draw_centered_text(font: Font, center: Vector2, text: String, font_size: int,
		color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var origin := center + Vector2(-width * 0.5, baseline)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _make_bold_font() -> FontVariation:
	var font := FontVariation.new()
	font.base_font = _body_font
	font.variation_embolden = 0.6
	return font


func _make_label_shade() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("#050e26eb"), Color("#050e2600")])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(1, 0)
	return texture
