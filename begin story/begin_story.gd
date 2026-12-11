extends Control

enum MenuItem { RESUME, RESTART, SKIP }

const Story := preload("res://begin story/scene_text.gd")
const PortraitArt := preload("res://begin story/portraits/portrait_art.gd")
const CHARACTERS_PER_SECOND := 44.0
const PORTRAIT_ENTER_SECONDS := 0.55
const PORTRAIT_EXIT_SECONDS := 0.43
const SCENE_FADE_SECONDS := 1.0
const SKIP_KEY := KEY_S
const SPEAKER_NAMES := {
	Story.Actor.SAKUYA: "十六夜咲夜",
	Story.Actor.REMILIA: "蕾米莉亚",
	Story.Actor.MEILING: "红美铃",
}
const DIMMED := Color(0.75, 0.72, 0.75)

@export_file("*.tscn") var next_scene_path: String

@onready var _background: TextureRect = %Background
@onready var _portraits: Dictionary[int, TextureRect] = {
	Story.Actor.SAKUYA: %Sakuya,
	Story.Actor.REMILIA: %Remilia,
	Story.Actor.MEILING: %Meiling,
}
@onready var _name_plate: PanelContainer = %NamePlate
@onready var _speaker_name: Label = %SpeakerName
@onready var _line: Label = %Line
@onready var _next: Button = %Next
@onready var _menu: MenuButton = %Menu
@onready var _fade: ColorRect = %SceneFade

var _beat_index := 0
var _reveal: Tween
var _portrait_motion: Tween
var _transitioning := true
var _skip_pending := false


func _ready() -> void:
	_next.pressed.connect(_advance)
	var popup := _menu.get_popup()
	popup.add_item("继续阅读", MenuItem.RESUME)
	popup.add_item("从头播放", MenuItem.RESTART)
	popup.add_item("跳过剧情", MenuItem.SKIP)
	popup.about_to_popup.connect(popup.set_focused_item.bind(0))
	popup.window_input.connect(_on_menu_input)
	popup.id_pressed.connect(_on_menu_item)
	_restart()
	_reveal.pause()
	await _fade_to(0.0)
	_fade.hide()
	_transitioning = false
	_reveal.play()
	if _skip_pending:
		_finish_story()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var key_pressed := key != null and key.pressed and not key.echo
	if key_pressed and key.physical_keycode == SKIP_KEY:
		get_viewport().set_input_as_handled()
		_finish_story()
		return
	if _transitioning or _menu.get_popup().visible:
		return
	if event.is_action_pressed("ui_cancel") or (key_pressed and key.physical_keycode == KEY_A):
		_menu.show_popup()
	elif event.is_action_pressed("ui_accept") \
			or (key_pressed and key.physical_keycode == KEY_J) \
			or (event is InputEventMouseButton and event.pressed
				and event.button_index == MOUSE_BUTTON_LEFT):
		_advance()
	else:
		return
	get_viewport().set_input_as_handled()


func _on_menu_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return

	var popup := _menu.get_popup()
	var index := maxi(popup.get_focused_item(), 0)
	match event.physical_keycode:
		SKIP_KEY:
			popup.set_input_as_handled()
			_finish_story()
			return
		KEY_A: popup.set_focused_item(maxi(index - 1, 0))
		KEY_D: popup.set_focused_item(mini(index + 1, popup.item_count - 1))
		KEY_J:
			popup.set_input_as_handled()
			popup.hide()
			_on_menu_item(popup.get_item_id(index))
			return
		_: return
	popup.set_input_as_handled()


func _on_menu_item(id: int) -> void:
	if _transitioning:
		return
	match id:
		MenuItem.RESTART: _restart()
		MenuItem.SKIP: _finish_story()


func _restart() -> void:
	if _portrait_motion != null:
		_portrait_motion.kill()
	for portrait in _portraits.values():
		portrait.hide()
	_beat_index = 0
	_show_beat()


func _advance() -> void:
	if _transitioning:
		return
	if _line.visible_ratio < 1.0:
		_reveal.kill()
		_line.visible_ratio = 1.0
		return

	if _portrait_motion != null and _portrait_motion.is_running():
		return

	var next_index := _beat_index + 1
	if next_index == Story.BEATS.size() or Story.BEATS[next_index].get("scene_cut", false):
		var exiting: Array[TextureRect] = []
		for portrait in _portraits.values():
			if portrait.visible:
				exiting.append(portrait)
		if not exiting.is_empty():
			_slide_portraits([], exiting)
			_portrait_motion.finished.connect(_advance_beat, CONNECT_ONE_SHOT)
			return

	_advance_beat()


func _advance_beat() -> void:
	if _transitioning:
		return
	if _beat_index == Story.BEATS.size() - 1:
		_finish_story()
		return

	_beat_index += 1
	_show_beat()


func _finish_story() -> void:
	if _transitioning:
		_skip_pending = true
		return
	_skip_pending = false
	_transitioning = true
	_menu.get_popup().hide()
	await _fade_to(1.0)
	# Render the opaque frame before switching scenes.
	await get_tree().process_frame

	if next_scene_path.is_empty():
		get_tree().quit()
		return

	var result := get_tree().change_scene_to_file(next_scene_path)
	if result != OK:
		push_error("Could not open the scene after the story: %s" % error_string(result))
		await _fade_to(0.0)
		_fade.hide()
		_transitioning = false
		_skip_pending = false


func _fade_to(opacity: float) -> void:
	_fade.show()
	var transition := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	transition.tween_property(_fade, "color:a", opacity, SCENE_FADE_SECONDS)
	await transition.finished


func _show_beat() -> void:
	if _reveal != null:
		_reveal.kill()

	var beat := Story.BEATS[_beat_index]
	var speaker: int = beat.get("speaker", Story.Actor.NARRATOR)
	var poses: Dictionary = beat.get("poses", {})
	if _beat_index == 0 or beat.get("scene_cut", false):
		_background.texture = beat.get("background")

	var leaving: int = beat.get("leave", Story.Actor.NARRATOR)
	var entering: Array[TextureRect] = []
	var exiting: Array[TextureRect] = []
	for actor in _portraits:
		var portrait := _portraits[actor]
		if poses.has(actor):
			PortraitArt.apply_expression(portrait, actor, poses[actor])
			if not portrait.visible:
				entering.append(portrait)
		elif actor == leaving and portrait.visible:
			exiting.append(portrait)
		portrait.modulate = Color.WHITE if actor == speaker else DIMMED
	_slide_portraits(entering, exiting)

	_speaker_name.text = SPEAKER_NAMES.get(speaker, "")
	_name_plate.visible = not _speaker_name.text.is_empty()

	_line.text = beat["text"]
	_line.visible_ratio = 0.0
	_next.text = "结束" if _beat_index == Story.BEATS.size() - 1 else "继续  ›"

	_reveal = create_tween()
	_reveal.tween_property(_line, "visible_ratio", 1.0, _line.text.length() / CHARACTERS_PER_SECOND)


func _slide_portraits(entering: Array[TextureRect], exiting: Array[TextureRect]) -> void:
	if entering.is_empty() and exiting.is_empty():
		return

	_portrait_motion = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for portrait in entering:
		portrait.self_modulate.a = 1.0
		_set_portrait_slide(1.0, portrait, false)
		portrait.show()
		_portrait_motion.tween_method(
			_set_portrait_slide.bind(portrait, false), 1.0, 0.0, PORTRAIT_ENTER_SECONDS
		).set_ease(Tween.EASE_OUT)
	for portrait in exiting:
		_portrait_motion.tween_method(
			_set_portrait_slide.bind(portrait, true), 0.0, 0.5, PORTRAIT_EXIT_SECONDS
		).set_ease(Tween.EASE_IN)
		_portrait_motion.tween_property(
			portrait, "self_modulate:a", 0.0, PORTRAIT_EXIT_SECONDS
		).set_ease(Tween.EASE_OUT)

	if not exiting.is_empty():
		_portrait_motion.chain().tween_callback(func() -> void:
			for portrait in exiting:
				portrait.hide()
		)


func _set_portrait_slide(travel: float, portrait: TextureRect, exiting: bool) -> void:
	var offstage_x := (1.0 - portrait.anchor_left) * size.x
	if (portrait.anchor_left + portrait.anchor_right) * 0.5 < 0.5:
		offstage_x = -portrait.anchor_right * size.x
	var slide_x := offstage_x * travel
	var step_y := -5.0 * absf(sin(travel * TAU * 2.0)) if exiting else 0.0
	portrait.offset_left = slide_x
	portrait.offset_right = slide_x
	portrait.offset_top = step_y
	portrait.offset_bottom = step_y
