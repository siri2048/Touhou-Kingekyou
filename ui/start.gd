extends Control

const OPENING_STORY_SCENE := "res://begin story/begin_story_game.tscn"
const CampaignSave := preload("res://common/campaign_save.gd")
const TRANSITION_DURATION := 2.0
const CHARACTER_FOCUS := Vector2(0.5, 0.5)
const FINAL_ZOOM := Vector2(2.4, 2.4)

@onready var _menu: Control = %Menu
@onready var _bgm: BackgroundMusic = get_node("/root/Bgm")
@onready var _credits_page: CenterContainer = %CreditsPage
@onready var _settings_page: PanelContainer = %SettingsPage
@onready var _start_button: Button = %StartButton
@onready var _load_button: Button = %LoadButton
@onready var _save_panel: CanvasLayer = $SavePanel
@onready var _settings_button: Button = %SettingsButton
@onready var _credits_button: Button = %CreditsButton
@onready var _back_button: Button = %BackButton
@onready var _artwork: ColorRect = %Artwork
@onready var _fade: ColorRect = %Fade

var _starting := false
var _page_opener: Button


func _ready() -> void:
	_bgm.play(BackgroundMusic.TITLE)
	_artwork.resized.connect(_update_zoom_pivot)
	_update_zoom_pivot()
	_save_panel.closed.connect(_close_save_panel)
	_settings_page.closed.connect(_close_page)
	_start_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if _credits_page.visible and event.is_action_pressed("ui_cancel"):
		_close_page()
		get_viewport().set_input_as_handled()
		return
	if _starting or _save_panel.visible or not event is InputEventKey or not event.pressed or event.echo:
		return

	var focused := get_viewport().gui_get_focus_owner()
	if event.physical_keycode == KEY_J:
		if focused is Button:
			get_viewport().set_input_as_handled()
			focused.pressed.emit()
		return
	if not _menu.visible:
		return

	match event.physical_keycode:
		KEY_A, KEY_D:
			if focused == null:
				focused = _start_button
			var side := SIDE_LEFT if event.physical_keycode == KEY_A else SIDE_RIGHT
			var neighbor := focused.find_valid_focus_neighbor(side)
			if neighbor != null:
				neighbor.grab_focus()
		KEY_W: _settings_button.grab_focus()
		KEY_S: _credits_button.grab_focus()
		_: return
	get_viewport().set_input_as_handled()


func _start_game() -> void:
	if _starting:
		return
	_starting = true
	_menu.hide()
	_fade.show()

	var transition := create_tween().set_parallel().set_ignore_time_scale(true)
	transition.tween_property(_fade, "color:a", 1.0, TRANSITION_DURATION)
	transition.tween_property(_artwork, "scale", FINAL_ZOOM, TRANSITION_DURATION) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await transition.finished

	# Give the fully opaque fade a frame to draw before replacing the scene.
	await get_tree().process_frame
	await get_tree().process_frame
	var result := get_tree().change_scene_to_file(OPENING_STORY_SCENE)
	if result == OK:
		CampaignSave.begin_new_game()
	else:
		push_error("Could not open the opening story: %s" % error_string(result))
		_artwork.scale = Vector2.ONE
		_fade.color.a = 0.0
		_fade.hide()
		_menu.show()
		_start_button.grab_focus()
		_starting = false


func _update_zoom_pivot() -> void:
	_artwork.pivot_offset = _artwork.size * CHARACTER_FOCUS


func _open_save_panel() -> void:
	_menu.hide()
	_save_panel.show_menu()


func _close_save_panel() -> void:
	_menu.show()
	_load_button.grab_focus()


func _open_settings() -> void:
	_page_opener = _settings_button
	_menu.hide()
	_settings_page.open()


func _open_credits() -> void:
	_page_opener = _credits_button
	_menu.hide()
	_credits_page.show()
	_back_button.grab_focus()


func _close_page() -> void:
	_credits_page.hide()
	_menu.show()
	_page_opener.grab_focus()


func _quit_game() -> void:
	get_tree().quit()
