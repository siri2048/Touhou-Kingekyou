extends PanelContainer

signal closed
signal level_select_requested

const SakuyaSkinSettings := preload("res://player/sakuya_skin_settings.gd")
@onready var _bgm: BackgroundMusic = get_node("/root/Bgm")
@onready var _modern_skin_button: Button = %ModernSkinButton
@onready var _classic_skin_button: Button = %ClassicSkinButton
@onready var _music_volume: HSlider = %MusicVolume
@onready var _music_value: Label = %MusicValue
@onready var _settings_back_button: Button = %SettingsBackButton
@onready var _settings_status: Label = %SettingsStatus

var _classic_skin := false


func _ready() -> void:
	_music_volume.set_value_no_signal(_bgm.volume_percent)
	_music_value.text = "%d%%" % _bgm.volume_percent
	_music_volume.value_changed.connect(_on_music_volume_changed)
	%LevelSelectButton.pressed.connect(level_select_requested.emit)


func open(in_game := false) -> void:
	%LevelSelectButton.visible = in_game
	if in_game:
		$Content/SkinLabel.text = "咲夜皮肤（下次进入关卡生效）"
		_settings_back_button.text = "继续游戏"
		_settings_back_button.focus_neighbor_bottom = ^"%LevelSelectButton"
	_classic_skin = SakuyaSkinSettings.load_classic()
	_update_skin_buttons()
	_settings_status.hide()
	show()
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


func _close_page() -> void:
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_page()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if event.physical_keycode == KEY_J and focused is Button:
		get_viewport().set_input_as_handled()
		focused.pressed.emit()
		return
	if focused != null:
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
