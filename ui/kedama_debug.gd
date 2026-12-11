extends CanvasLayer

signal counts_applied(counts: PackedInt32Array)
signal ruins_applied(counts: PackedInt32Array, wisp_lifetime: float)
signal test_enemy_count_applied(count: int)
signal kisume_count_applied(count: int)

enum Tab { KEDAMA, RUINS, TEST, BOSS }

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
var _test_enemy_field: SpinBox
var _kisume_field: SpinBox


func _ready() -> void:
	var count_limit: int = get_parent().KEDAMA_LIMIT
	_fields = _make_fields(_rows, LABELS, SWATCHES, count_limit)
	_ruin_fields = _make_fields(_ruin_rows, RUIN_LABELS, RUIN_COLORS, count_limit)
	_test_enemy_field = _make_fields(%TestRows, ["橙色方块"], [Color("#ffab50")],
		get_parent().TEST_ENEMY_LIMIT)[0]
	_kisume_field = _make_fields(%BossRows, ["琪斯美 (Boss)"], [Color("#d96352")], 1)[0]
	_tabs.set_tab_title(Tab.KEDAMA, "毛玉")
	_tabs.set_tab_title(Tab.RUINS, "旧都小怪")
	_tabs.set_tab_title(Tab.TEST, "测试敌人")
	_tabs.set_tab_title(Tab.BOSS, "Boss")
	_toggle.pressed.connect(_toggle_panel)
	%Close.pressed.connect(_close)
	%Apply.pressed.connect(_apply)
	%OneEach.pressed.connect(_spawn_one_each)


func _make_fields(parent: VBoxContainer, labels: Array, colors: Array,
		count_limit: int) -> Array[SpinBox]:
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
		field.max_value = count_limit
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
		_test_enemy_field.value = get_parent().enemy_count
		_kisume_field.value = get_parent().kisume_count
		_toggle.hide()
		_overlay.show()
		%Apply.grab_focus()
		get_tree().paused = true


func _apply() -> void:
	match _tabs.current_tab:
		Tab.KEDAMA:
			counts_applied.emit(_read_counts(_fields))
		Tab.RUINS:
			_wisp_lifetime.apply()
			ruins_applied.emit(_read_counts(_ruin_fields), _wisp_lifetime.value)
		Tab.TEST:
			_test_enemy_field.apply()
			test_enemy_count_applied.emit(roundi(_test_enemy_field.value))
		Tab.BOSS:
			_kisume_field.apply()
			kisume_count_applied.emit(roundi(_kisume_field.value))
	_close()


func _read_counts(fields: Array[SpinBox]) -> PackedInt32Array:
	var counts := PackedInt32Array()
	for field in fields:
		field.apply()
		counts.append(roundi(field.value))
	return counts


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
