class_name HeartBar
extends Control

## 玩家红心条：使用 `assets/ui/heart.png`（左半 14x13 满心，右半 14x13 空心）。
## 始终保持单行显示：等间隔放得下时按 `heart_spacing` 等间隔排布，
## 血量上限过大放不下时自动压缩为单行叠放，绝不超过一行或溢出侧栏。

const HEART_SHEET := preload("res://assets/ui/heart.png")
const HEART_FRAME_SIZE := Vector2(14.0, 13.0)

## 单颗红心的显示尺寸（像素）；默认 2x 整数倍缩放以保持像素锐利。
@export var heart_size: Vector2 = Vector2(28.0, 26.0):
	set(value):
		heart_size = Vector2(maxf(value.x, 1.0), maxf(value.y, 1.0))
		_layout_hearts()
## 等间隔排布时相邻红心之间的水平间距（像素）。
@export_range(0.0, 24.0, 1.0, "suffix:px") var heart_spacing: float = 6.0:
	set(value):
		heart_spacing = maxf(value, 0.0)
		_layout_hearts()

## 当前剩余生命值。
var remaining_lives: int = 0
## 当前生命上限。
var max_lives: int = 0
## 当前是否因空间不足进入了叠放模式。
var is_overlapping: bool = false
## 当前相邻红心的水平步距（像素）。
var current_step_x: float = 0.0

var _full_texture: AtlasTexture
var _empty_texture: AtlasTexture


func _ready() -> void:
	_ensure_textures()
	custom_minimum_size.y = heart_size.y
	resized.connect(_layout_hearts)
	_layout_hearts()


func _ensure_textures() -> void:
	if _full_texture != null:
		return
	_full_texture = AtlasTexture.new()
	_full_texture.atlas = HEART_SHEET
	_full_texture.region = Rect2(Vector2.ZERO, HEART_FRAME_SIZE)
	_empty_texture = AtlasTexture.new()
	_empty_texture.atlas = HEART_SHEET
	_empty_texture.region = Rect2(Vector2(HEART_FRAME_SIZE.x, 0.0), HEART_FRAME_SIZE)


## 同步当前生命值与生命上限，并立即刷新单行排版。
func set_lives(remaining: int, capacity: int) -> void:
	_ensure_textures()
	max_lives = maxi(capacity, 0)
	remaining_lives = clampi(remaining, 0, max_lives)

	while get_child_count() > max_lives:
		var extra := get_child(get_child_count() - 1)
		remove_child(extra)
		extra.queue_free()

	while get_child_count() < max_lives:
		var heart := TextureRect.new()
		heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		heart.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(heart)

	for i in range(max_lives):
		var heart := get_child(i) as TextureRect
		if heart == null:
			continue
		heart.texture = _full_texture if i < remaining_lives else _empty_texture
		heart.visible = true

	_layout_hearts()


## 查询指定索引的红心当前是否为满红心。
func is_heart_filled(index: int) -> bool:
	if index < 0 or index >= get_child_count():
		return false
	var heart := get_child(index) as TextureRect
	return heart != null and heart.visible and heart.texture == _full_texture


func get_full_heart_texture() -> Texture2D:
	_ensure_textures()
	return _full_texture


func get_empty_heart_texture() -> Texture2D:
	_ensure_textures()
	return _empty_texture


## 预测指定容量下某个索引红心槽位的局部坐标（与 `_layout_hearts` 保持一致）。
func predict_heart_slot_local_position(index: int, capacity: int) -> Vector2:
	var count := maxi(capacity, 0)
	if count == 0:
		return Vector2.ZERO
	var clamped_index := clampi(index, 0, count - 1)
	var available_width := size.x
	var step_x := 0.0
	var clamp_right := false
	if count > 1:
		var natural_width := float(count) * heart_size.x + float(count - 1) * heart_spacing
		if available_width <= 0.0 or natural_width <= available_width:
			step_x = heart_size.x + heart_spacing
		else:
			clamp_right = true
			step_x = maxf(0.0, (available_width - heart_size.x) / float(count - 1))
	var max_x := maxf(0.0, available_width - heart_size.x)
	var x := roundf(step_x * float(clamped_index))
	if clamp_right and clamped_index == count - 1:
		x = roundf(max_x)
	return Vector2(x, 0.0)


func predict_heart_slot_global_position(index: int, capacity: int) -> Vector2:
	return get_global_transform_with_canvas().origin + predict_heart_slot_local_position(index, capacity)


func pulse_heart(index: int) -> void:
	if index < 0 or index >= get_child_count():
		return
	var heart := get_child(index) as TextureRect
	if heart == null:
		return
	heart.pivot_offset = heart_size * 0.5
	heart.scale = Vector2(1.30, 1.30)
	var tween := create_tween()
	tween.tween_property(heart, ^"scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _layout_hearts() -> void:
	custom_minimum_size.y = heart_size.y
	var count := get_child_count()
	if count == 0:
		is_overlapping = false
		current_step_x = 0.0
		return

	var available_width := size.x
	var step_x := 0.0
	var clamp_right := false
	if count <= 1:
		is_overlapping = false
		step_x = 0.0
	else:
		var natural_width := float(count) * heart_size.x + float(count - 1) * heart_spacing
		if available_width <= 0.0 or natural_width <= available_width:
			is_overlapping = false
			step_x = heart_size.x + heart_spacing
		else:
			clamp_right = true
			step_x = maxf(0.0, (available_width - heart_size.x) / float(count - 1))
			is_overlapping = step_x < heart_size.x

	current_step_x = step_x
	var max_x := maxf(0.0, available_width - heart_size.x)
	for i in range(count):
		var heart := get_child(i) as TextureRect
		if heart == null:
			continue
		heart.size = heart_size
		heart.pivot_offset = heart_size * 0.5
		var x := roundf(step_x * float(i))
		if clamp_right and i == count - 1:
			x = roundf(max_x)
		heart.position = Vector2(x, 0.0)
		heart.z_index = count - 1 - i
