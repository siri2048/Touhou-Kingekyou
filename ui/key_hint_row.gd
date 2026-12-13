class_name KeyHintRow
extends HBoxContainer

## 死亡结算提示行：保持与 Label 相同的 .text 读写接口，内部用 KeycapIcon 渲染 R 键三帧贴图。

const KEYCAP_SCRIPT := preload("res://ui/keycap_icon.gd")

@export var text: String = "按 R 键重新开始":
	set(value):
		text = value
		_sync_ui()
@export var font_size: int = 19:
	set(value):
		font_size = value
		_sync_ui()
@export var font_color: Color = Color(0.64, 0.84, 0.95, 1):
	set(value):
		font_color = value
		_sync_ui()

var _prefix_label: Label
var _key_icon: Control
var _suffix_label: Label


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 5)


func _ready() -> void:
	_ensure_children()
	_sync_ui()


func _ensure_children() -> void:
	if _prefix_label != null:
		return
	_prefix_label = Label.new()
	_prefix_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prefix_label)

	_key_icon = KEYCAP_SCRIPT.make("R", 1.0, 1.6)
	add_child(_key_icon)

	_suffix_label = Label.new()
	_suffix_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_suffix_label)


func _sync_ui() -> void:
	if _prefix_label == null:
		return
	var marker := " R "
	var idx := text.find(marker)
	if idx >= 0:
		_prefix_label.text = text.substr(0, idx)
		_suffix_label.text = text.substr(idx + marker.length())
		_prefix_label.visible = not _prefix_label.text.is_empty()
		_key_icon.visible = true
		_suffix_label.visible = not _suffix_label.text.is_empty()
	else:
		_prefix_label.text = text
		_prefix_label.visible = not text.is_empty()
		_key_icon.visible = false
		_suffix_label.visible = false
	for lbl in [_prefix_label, _suffix_label]:
		lbl.add_theme_font_size_override(&"font_size", font_size)
		lbl.add_theme_color_override(&"font_color", font_color)
