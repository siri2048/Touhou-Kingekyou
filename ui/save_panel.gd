extends CanvasLayer

signal closed

const CampaignSave := preload("res://common/campaign_save.gd")

@export var slot_style: StyleBox
@export var selected_slot_style: StyleBox

@onready var _title: Label = %Title
@onready var _slots: VBoxContainer = %Slots
@onready var _status: Label = %Status
@onready var _save_button: Button = %SaveButton
@onready var _load_button: Button = %LoadButton
@onready var _back_button: Button = %BackButton

var world: Node
var _was_paused := false
var _selected_slot := 0
var _slot_buttons: Array[Button] = []
var _slot_has_file: Array[bool] = []
var _slot_can_load: Array[bool] = []


func _ready() -> void:
	for slot in range(1, CampaignSave.SLOT_COUNT + 1):
		var button := Button.new()
		button.custom_minimum_size.y = 62.0
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_size_override(&"font_size", 17)
		button.add_theme_stylebox_override(&"normal", slot_style)
		button.add_theme_stylebox_override(&"hover", slot_style)
		button.add_theme_stylebox_override(&"pressed", selected_slot_style)
		button.add_theme_stylebox_override(&"hover_pressed", selected_slot_style)
		button.pressed.connect(_select_slot.bind(slot))
		_slots.add_child(button)
		_slot_buttons.append(button)


func show_menu() -> void:
	_was_paused = get_tree().paused
	_title.text = "存档 / 读档" if is_instance_valid(world) else "读取存档"
	_save_button.visible = is_instance_valid(world)
	_save_button.disabled = not _save_button.visible or not world.can_save_progress()
	_status.text = ""
	_selected_slot = CampaignSave.active_slot
	_refresh_slots()
	show()
	if is_instance_valid(world):
		get_tree().paused = true
	_focus_default_action()


func _focus_default_action() -> void:
	if not _load_button.disabled:
		_load_button.grab_focus()
	elif not _save_button.disabled:
		_save_button.grab_focus()
	else:
		_back_button.grab_focus()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var viewport := get_viewport()
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code == KEY_F5 and is_instance_valid(world):
		if visible:
			_close_menu()
		elif not get_tree().paused or not world.can_save_progress():
			show_menu()
		else:
			return
	elif visible:
		match code:
			KEY_ESCAPE:
				_close_menu()
			KEY_J:
				var button := get_viewport().gui_get_focus_owner() as Button
				if button != null and not button.disabled:
					button.pressed.emit()
			KEY_W, KEY_UP, KEY_S, KEY_DOWN:
				var direction := -1 if code == KEY_W or code == KEY_UP else 1
				_select_slot(clampi(_selected_slot + direction, 1, CampaignSave.SLOT_COUNT))
			KEY_A, KEY_D:
				var focused := get_viewport().gui_get_focus_owner()
				if focused != null:
					var neighbor := focused.find_valid_focus_neighbor(SIDE_LEFT if code == KEY_A else SIDE_RIGHT)
					if neighbor != null:
						neighbor.grab_focus()
			_:
				if code in [KEY_LEFT, KEY_RIGHT, KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
					return
	else:
		return
	viewport.set_input_as_handled()


func _refresh_slots() -> void:
	_slot_has_file.clear()
	_slot_can_load.clear()
	for slot in range(1, CampaignSave.SLOT_COUNT + 1):
		var has_file := FileAccess.file_exists(CampaignSave.slot_path(slot))
		var data := CampaignSave.read_slot(slot)
		_slot_has_file.append(has_file)
		_slot_can_load.append(not data.is_empty())
		_slot_buttons[slot - 1].text = _slot_text(slot, has_file, data)
	if _selected_slot == 0:
		var preferred := _slot_has_file.find(false) if not _save_button.disabled else _slot_can_load.find(true)
		_selected_slot = maxi(1, preferred + 1)
	_update_selection()


func _slot_text(slot: int, has_file: bool, data: Dictionary) -> String:
	if data.is_empty():
		return "存档 %d    %s" % [slot, "无法读取" if has_file else "空存档"]
	var level := CampaignSave.LEVELS.find(data["scene"])
	return "存档 %d    第 %d 关 · %s\n生命 %d 格   ·   %s" % [
		slot, level + 1, CampaignSave.LEVEL_NAMES[level], data["lives"], str(data.get("saved_at", "")),
	]


func _select_slot(slot: int) -> void:
	_selected_slot = slot
	_status.text = ""
	_update_selection()
	_focus_default_action()


func _update_selection() -> void:
	for index in range(_slot_buttons.size()):
		_slot_buttons[index].set_pressed_no_signal(index == _selected_slot - 1)
	_load_button.disabled = not _slot_can_load[_selected_slot - 1]
	_save_button.text = "覆盖存档" if _slot_has_file[_selected_slot - 1] else "保存游戏"


func _save_game() -> void:
	if not is_instance_valid(world) or not world.can_save_progress():
		return
	var result := CampaignSave.save(_selected_slot, world.capture_save_progress())
	if result == OK:
		_status.text = "已保存到存档 %d" % _selected_slot
		_refresh_slots()
	else:
		_status.text = "保存失败，请重试"
		push_warning("Could not save campaign: %s" % error_string(result))


func _load_game() -> void:
	var juice := get_node("/root/Juice")
	var result := CampaignSave.load_into(get_tree(), _selected_slot)
	if result == OK:
		juice.reset_feedback()
	else:
		_status.text = "读档失败"
		_refresh_slots()
		if _load_button.disabled:
			_back_button.grab_focus()


func _close_menu() -> void:
	hide()
	if is_instance_valid(world):
		get_tree().paused = _was_paused
	closed.emit()
