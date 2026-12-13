extends ProgressBar

## 用 dark_ages_ui_32px.png 里的像素条做边框的进度条。
## center_ornament_width == 0 时分左端、中段、右端三段拼接；
## center_ornament_width > 0 时分左端、左平段、居中装饰、右平段、右端五段拼接，
## 以保证顶部皇冠等中央装饰不会随宽度拉伸变形。
## 填充可以是图集里的一段贴图（如冲刺条绿色条、Boss 血条红条），也可以是纯色。

@export var atlas: Texture2D = preload("res://assets/ui/dark_ages_ui_32px.png")
## 边框在图集中的区域（像素）。默认是图集里的深色金边条。
@export var frame_region := Rect2(102, 141, 84, 7)
## 边框左右端盖在图集里占的宽度（像素）。
@export var cap_width := 14
## 边框正中不拉伸装饰的宽度（图集像素）；为 0 时使用三段拼接。
@export var center_ornament_width := 0
## 图集像素放大倍数。
@export_range(1, 6, 1) var pixel_scale := 3
## 填充区离左右边框的距离（图集像素）。
@export var fill_inset_x := 11
## 填充区离上边框的距离（图集像素）。
@export var fill_inset_top := 1
## 填充区离下边框的距离（图集像素）。
@export var fill_inset_bottom := 1
## 填充贴图在图集中的区域；宽高为 0 时改用纯色填充。
@export var fill_region := Rect2(0, 0, 0, 0)
## 填充贴图左右圆角端盖宽度（图集像素）。
@export var fill_cap_width := 2
## 填充贴图着色。
@export var fill_tint := Color.WHITE
@export var fill_color := Color(0.9, 0.28, 0.26, 1.0)
## 在填充区该比例处画一条分隔线；小于 0 时不画。
@export_range(-1.0, 1.0, 0.001) var marker_ratio := -1.0
@export var marker_color := Color(1.0, 0.95, 0.7, 0.9)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	show_percentage = false
	var empty := StyleBoxEmpty.new()
	add_theme_stylebox_override(&"background", empty)
	add_theme_stylebox_override(&"fill", empty)
	custom_minimum_size.y = maxf(custom_minimum_size.y, frame_region.size.y * pixel_scale)
	value_changed.connect(func(_value: float) -> void: queue_redraw())


func set_fill_color(color: Color) -> void:
	fill_color = color
	queue_redraw()


func set_fill_tint(color: Color) -> void:
	fill_tint = color
	queue_redraw()


func set_marker_ratio(ratio: float) -> void:
	marker_ratio = ratio
	queue_redraw()


func _draw() -> void:
	if atlas == null:
		return
	var s := float(pixel_scale)
	var bar_height := frame_region.size.y * s
	var top := (size.y - bar_height) * 0.5
	var width := size.x
	var cap := minf(float(cap_width), frame_region.size.x * 0.5)
	var cap_px := cap * s
	if width < cap_px * 2.0:
		return

	var src_x := frame_region.position.x
	var src_y := frame_region.position.y
	var src_w := frame_region.size.x
	var src_h := frame_region.size.y

	var orn_w := float(center_ornament_width)
	var orn_px := orn_w * s
	var inner_frame_w := src_w - cap * 2.0
	if orn_w > 0.0 and orn_w < inner_frame_w and width >= cap_px * 2.0 + orn_px:
		# 五段拼接：左端、左平段、居中不拉伸装饰、右平段、右端。
		var left_flat_src_w := floorf((inner_frame_w - orn_w) * 0.5)
		var right_flat_src_w := inner_frame_w - orn_w - left_flat_src_w
		var orn_src_x := src_x + cap + left_flat_src_w
		var right_flat_src_x := orn_src_x + orn_w
		var flat_dest_total := width - cap_px * 2.0 - orn_px
		var left_flat_dest_w := flat_dest_total * 0.5
		var right_flat_dest_w := flat_dest_total - left_flat_dest_w
		draw_texture_rect_region(atlas, Rect2(0.0, top, cap_px, bar_height),
			Rect2(src_x, src_y, cap, src_h))
		if left_flat_dest_w > 0.0 and left_flat_src_w > 0.0:
			draw_texture_rect_region(atlas, Rect2(cap_px, top, left_flat_dest_w, bar_height),
				Rect2(src_x + cap, src_y, left_flat_src_w, src_h))
		draw_texture_rect_region(atlas, Rect2(cap_px + left_flat_dest_w, top, orn_px, bar_height),
			Rect2(orn_src_x, src_y, orn_w, src_h))
		if right_flat_dest_w > 0.0 and right_flat_src_w > 0.0:
			draw_texture_rect_region(atlas, Rect2(cap_px + left_flat_dest_w + orn_px, top, right_flat_dest_w, bar_height),
				Rect2(right_flat_src_x, src_y, right_flat_src_w, src_h))
		draw_texture_rect_region(atlas, Rect2(width - cap_px, top, cap_px, bar_height),
			Rect2(src_x + src_w - cap, src_y, cap, src_h))
	else:
		# 三段拼接：左端、中段、右端。
		draw_texture_rect_region(atlas, Rect2(0.0, top, cap_px, bar_height),
			Rect2(src_x, src_y, cap, src_h))
		draw_texture_rect_region(atlas, Rect2(cap_px, top, width - cap_px * 2.0, bar_height),
			Rect2(src_x + cap, src_y, src_w - cap * 2.0, src_h))
		draw_texture_rect_region(atlas, Rect2(width - cap_px, top, cap_px, bar_height),
			Rect2(src_x + src_w - cap, src_y, cap, src_h))

	var inner_left := fill_inset_x * s
	var inner_width := width - inner_left * 2.0
	if inner_width <= 0.0:
		return
	var fill_top := top + fill_inset_top * s
	var fill_height := (src_h - fill_inset_top - fill_inset_bottom) * s
	if fill_height <= 0.0:
		return
	var ratio := clampf(get_as_ratio(), 0.0, 1.0)
	if ratio > 0.0:
		var draw_w := inner_width * ratio
		if fill_region.size.x > 0.0 and fill_region.size.y > 0.0:
			var f_cap := minf(float(fill_cap_width), fill_region.size.x * 0.5)
			var f_cap_px := f_cap * s
			if f_cap > 0.0 and draw_w >= f_cap_px * 2.0:
				var f_mid_src_w := fill_region.size.x - f_cap * 2.0
				draw_texture_rect_region(atlas,
					Rect2(inner_left, fill_top, f_cap_px, fill_height),
					Rect2(fill_region.position.x, fill_region.position.y, f_cap, fill_region.size.y),
					fill_tint)
				if draw_w > f_cap_px * 2.0 and f_mid_src_w > 0.0:
					draw_texture_rect_region(atlas,
						Rect2(inner_left + f_cap_px, fill_top, draw_w - f_cap_px * 2.0, fill_height),
						Rect2(fill_region.position.x + f_cap, fill_region.position.y, f_mid_src_w, fill_region.size.y),
						fill_tint)
				draw_texture_rect_region(atlas,
					Rect2(inner_left + draw_w - f_cap_px, fill_top, f_cap_px, fill_height),
					Rect2(fill_region.position.x + fill_region.size.x - f_cap, fill_region.position.y, f_cap, fill_region.size.y),
					fill_tint)
			else:
				var crop_src_w := minf(fill_region.size.x, draw_w / s)
				draw_texture_rect_region(atlas,
					Rect2(inner_left, fill_top, draw_w, fill_height),
					Rect2(fill_region.position.x, fill_region.position.y, maxf(crop_src_w, 1.0), fill_region.size.y),
					fill_tint)
		else:
			draw_rect(Rect2(inner_left, fill_top, draw_w, fill_height), fill_color)
	if marker_ratio >= 0.0:
		draw_rect(Rect2(inner_left + inner_width * marker_ratio - s * 0.5, fill_top, s, fill_height),
			marker_color)
