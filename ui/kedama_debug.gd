extends CanvasLayer

signal counts_applied(counts: PackedInt32Array)
signal ruins_applied(counts: PackedInt32Array, wisp_lifetime: float)

const LABELS := ["白色毛玉", "带刺毛玉", "红色毛玉", "翻滚毛玉"]
const SWATCHES := [Color("#e3e5ee"), Color("#e9c3b5"), Color("#fe6458"), Color("#ba9aff")]
const RUIN_LABELS := ["黑谷山女的小蜘蛛", "青色鬼火", "巨大鬼火泡", "持刀骷髅", "刀盾骷髅", "怨灵附体的古剑", "旧都妖精"]
const RUIN_COLORS := [Color("#cb676a"), Color("#75efed"), Color("#7ebff2"), Color("#e5d6c4"),
	Color("#a7b3cf"), Color("#53d4b5"), Color("#f8b58f")]

@onready var _overlay: ColorRect = $Overlay
@onready var _rows: VBoxContainer = %Rows
@onready var _ruin_rows: VBoxContainer = %RuinRows
@onready var _tabs: TabContainer = %EnemyTabs
@onready var _wisp_lifetime: SpinBox = %WispLifetime
@onready var _toggle: Button = $Toggle

var _fields: Array[SpinBox] = []
var _ruin_fields: Array[SpinBox] = []


func _ready() -> void:
	_fields = _make_fields(_rows, LABELS, SWATCHES)
	_ruin_fields = _make_fields(_ruin_rows, RUIN_LABELS, RUIN_COLORS)
	_tabs.set_tab_title(0, "毛玉")
	_tabs.set_tab_title(1, "旧都小怪")
	_toggle.pressed.connect(_toggle_panel)
	%Close.pressed.connect(_close)
	%Apply.pressed.connect(_apply)
	%OneEach.pressed.connect(_spawn_one_each)


func _make_fields(parent: VBoxContainer, labels: Array, colors: Array) -> Array[SpinBox]:
	var fields: Array[SpinBox] = []
	for index in range(labels.size()):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		parent.add_child(row)
		var swatch := ColorRect.new()
		swatch.color = colors[index]
		swatch.custom_minimum_size = Vector2(8, 8)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(swatch)
		var label := Label.new()
		label.text = labels[index]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var field := SpinBox.new()
		field.name = "Count%d" % index
		field.suffix = "只"
		field.custom_minimum_size.x = 96
		field.max_value = get_parent().KEDAMA_LIMIT
		field.get_line_edit().tooltip_text = labels[index]
		row.add_child(field)
		fields.append(field)
	return fields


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
		var ruin_counts: PackedInt32Array = get_parent().ruin_counts
		for index in range(_ruin_fields.size()):
			_ruin_fields[index].value = ruin_counts[index] if index < ruin_counts.size() else 0
		_wisp_lifetime.value = get_parent().wisp_lifetime
		_toggle.hide()
		_overlay.show()
		%Apply.grab_focus()
		get_tree().paused = true


func _apply() -> void:
	var counts := PackedInt32Array()
	for field in (_fields if _tabs.current_tab == 0 else _ruin_fields):
		field.apply()
		counts.append(roundi(field.value))
	if _tabs.current_tab == 0:
		counts_applied.emit(counts)
	else:
		_wisp_lifetime.apply()
		ruins_applied.emit(counts, _wisp_lifetime.value)
	_close()


func _spawn_one_each() -> void:
	var counts := PackedInt32Array()
	counts.resize(_ruin_fields.size())
	counts.fill(1)
	_wisp_lifetime.apply()
	ruins_applied.emit(counts, _wisp_lifetime.value)
	_close()


func _close() -> void:
	_overlay.hide()
	_toggle.show()
	get_tree().paused = false


func _exit_tree() -> void:
	if is_instance_valid(_overlay) and _overlay.visible:
		get_tree().paused = false
