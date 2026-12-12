extends Control

const SakuyaSkinSettings := preload("res://player/sakuya_skin_settings.gd")
const OPENING_STORY_SCENE := "res://begin story/begin_story_game.tscn"
const CampaignSave := preload("res://common/campaign_save.gd")
const TRANSITION_DURATION := 2.0
const CHARACTER_FOCUS := Vector2(0.5, 0.5)
const FINAL_ZOOM := Vector2(2.4, 2.4)

@onready var _menu: Control = %Menu
@onready var _bgm: BackgroundMusic = get_node("/root/Bgm")
@onready var _empty_page: CenterContainer = %EmptyPage
@onready var _settings_page: PanelContainer = %SettingsPage
@onready var _modern_skin_button: Button = %ModernSkinButton
@onready var _classic_skin_button: Button = %ClassicSkinButton
@onready var _music_volume: HSlider = %MusicVolume
@onready var _music_value: Label = %MusicValue
@onready var _settings_back_button: Button = %SettingsBackButton
@onready var _settings_status: Label = %SettingsStatus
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
var _classic_skin := false


func _ready() -> void:
	_bgm.play(BackgroundMusic.TITLE)
	_music_volume.set_value_no_signal(_bgm.volume_percent)
	_music_value.text = "%d%%" % _bgm.volume_percent
	_music_volume.value_changed.connect(_on_music_volume_changed)
	_artwork.resized.connect(_update_zoom_pivot)
	_update_zoom_pivot()
	_save_panel.closed.connect(_close_save_panel)
	_start_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if (_empty_page.visible or _settings_page.visible) and event.is_action_pressed("ui_cancel"):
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
	if _settings_page.visible and focused != null:
		if focused == _music_volume and event.physical_keycode in [KEY_A, KEY_D]:
			_music_volume.value += _music_volume.step * (1 if event.physical_keycode == KEY_D else -1)
			get_viewport().set_input_as_handled()
			return
		var side: Side
		match event.physical_keycode:
			KEY_A: side = SIDE_LEFT
			KEY_D: side = SIDE_RIGHT
			KEY_W: side = SIDE_TOP
			KEY_S: side = SIDE_BOTTOM
			_: return
		var neighbor := focused.find_valid_focus_neighbor(side)
		if neighbor != null:
			neighbor.grab_focus()
		get_viewport().set_input_as_handled()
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

	var transition := create_tween().set_parallel()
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
	_classic_skin = SakuyaSkinSettings.load_classic()
	_update_skin_buttons()
	_settings_status.hide()
	_menu.hide()
	_settings_page.show()
	var selected_button := _classic_skin_button if _classic_skin else _modern_skin_button
	selected_button.grab_focus()


func _select_skin(classic: bool) -> void:
	if classic != _classic_skin:
		var result := SakuyaSkinSettings.save_classic(classic)
		_settings_status.visible = result != OK
		if result == OK:
			_classic_skin = classic
	_update_skin_buttons()


func _update_skin_buttons() -> void:
	_modern_skin_button.set_pressed_no_signal(not _classic_skin)
	_classic_skin_button.set_pressed_no_signal(_classic_skin)
	var selected_button := _classic_skin_button if _classic_skin else _modern_skin_button
	_music_volume.focus_neighbor_top = _music_volume.get_path_to(selected_button)


func _on_music_volume_changed(value: float) -> void:
	_bgm.set_volume_percent(roundi(value))
	_music_value.text = "%d%%" % _bgm.volume_percent
	_settings_status.visible = _bgm.save_volume() != OK


func _open_credits() -> void:
	_page_opener = _credits_button
	_menu.hide()
	_empty_page.show()
	_back_button.grab_focus()


func _close_page() -> void:
	_empty_page.hide()
	_settings_page.hide()
	_menu.show()
	_page_opener.grab_focus()


func _quit_game() -> void:
	get_tree().quit()
