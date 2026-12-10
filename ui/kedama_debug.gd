extends CanvasLayer

signal counts_applied(counts: PackedInt32Array)

const LABELS := ["白色毛玉", "带刺毛玉", "红色毛玉", "翻滚毛玉"]
const SWATCHES := [Color("#e3e5ee"), Color("#e9c3b5"), Color("#fe6458"), Color("#ba9aff")]

@onready var _overlay: ColorRect = $Overlay
@onready var _rows: VBoxContainer = %Rows
@onready var _toggle: Button = $Toggle

var _fields: Array[SpinBox] = []


func _ready() -> void:
	for index in range(LABELS.size()):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_rows.add_child(row)
		var swatch := ColorRect.new()
		swatch.color = SWATCHES[index]
		swatch.custom_minimum_size = Vector2(8, 8)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(swatch)
		var label := Label.new()
		label.text = LABELS[index]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var field := SpinBox.new()
		field.name = "Count%d" % index
		field.suffix = "只"
		field.custom_minimum_size.x = 96
		field.min_value = 0
		field.max_value = get_parent().KEDAMA_LIMIT
		field.get_line_edit().tooltip_text = LABELS[index]
		row.add_child(field)
		_fields.append(field)
	_toggle.pressed.connect(_toggle_panel)
	%Close.pressed.connect(_close)
	%Apply.pressed.connect(_apply)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_F3:
		_toggle_panel()
	elif event.physical_keycode == KEY_ESCAPE and _overlay.visible:
		_close()
	else:
		return
	get_viewport().set_input_as_handled()


func _toggle_panel() -> void:
	if _overlay.visible:
		_close()
	elif not get_tree().paused:
		var counts: PackedInt32Array = get_parent().kedama_counts
		for index in range(_fields.size()):
			_fields[index].value = counts[index] if index < counts.size() else 0
		_toggle.hide()
		_overlay.show()
		%Apply.grab_focus()
		get_tree().paused = true


func _apply() -> void:
	var counts := PackedInt32Array()
	for field in _fields:
		field.apply()
		counts.append(roundi(field.value))
	counts_applied.emit(counts)
	_close()


func _close() -> void:
	_overlay.hide()
	_toggle.show()
	get_tree().paused = false


func _exit_tree() -> void:
	if is_instance_valid(_overlay) and _overlay.visible:
		get_tree().paused = false
