extends Control

## 单行图标。宽度不足时先缩小间距，再让左侧图标盖住右侧图标。
@export var icon_texture: Texture2D
var icon_size := Vector2(20, 26)
var spacing := 6.0

var is_overlapping := false
var current_step_x := 0.0


func _ready() -> void:
	resized.connect(_layout_icons)
	_layout_icons()


func create_icon() -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = icon_texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size = icon_size
	icon.pivot_offset = icon_size * 0.5
	return icon


func set_count(count: int) -> void:
	count = maxi(count, 0)
	if count == get_child_count():
		return
	while get_child_count() > count:
		var extra := get_child(-1)
		remove_child(extra)
		extra.queue_free()
	while get_child_count() < count:
		add_child(create_icon())
	_layout_icons()


func _step(count: int) -> float:
	if count <= 1:
		return 0.0
	var natural := icon_size.x + spacing
	if size.x <= 0.0:
		return natural
	return clampf((size.x - icon_size.x) / (count - 1), 0.0, natural)


func slot_position(index: int, count: int) -> Vector2:
	return Vector2(roundf(_step(count) * clampi(index, 0, maxi(count - 1, 0))), 0)


func _layout_icons() -> void:
	custom_minimum_size.y = icon_size.y
	var count := get_child_count()
	current_step_x = _step(count)
	is_overlapping = count > 1 and current_step_x < icon_size.x
	for i in count:
		var icon := get_child(i) as TextureRect
		icon.size = icon_size
		icon.pivot_offset = icon_size * 0.5
		icon.position = Vector2(roundf(current_step_x * i), 0)
		icon.z_index = count - 1 - i
