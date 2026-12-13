class_name KeycapIcon
extends Control

## 使用 res://assets/ui/simple_keys/ 横向三帧像素按键贴图的提示图标。
## 第 0 帧：常态（顶部 y=0）
## 第 1 帧：完全按下（顶部 y=2，深蓝灰键面，字色 #868188）
## 第 2 帧：回弹/半按（顶部 y=1，字色 #b8b5b9）
## 图集无专属字母的键（如 F3、F5、[、]）自动使用 EMPTY1.png 三段拉伸并在键面居中绘字。

const KEY_DIR := "res://assets/ui/simple_keys/"
const EMPTY_KEY_PATH := "res://assets/ui/simple_keys/EMPTY1.png"

const MIN_PRESS_HOLD := 0.09
const RELEASE_FRAME_TIME := 0.07
const DEMO_PRESS_TIME := 0.14
const DEMO_RELEASE_TIME := 0.08

const COLOR_NORMAL := Color("#b8b5b9")
const COLOR_PRESSED := Color("#868188")

const KEYCODE_MAP := {
	"0": KEY_0, "1": KEY_1, "2": KEY_2, "3": KEY_3, "4": KEY_4,
	"5": KEY_5, "6": KEY_6, "7": KEY_7, "8": KEY_8, "9": KEY_9,
	"A": KEY_A, "B": KEY_B, "C": KEY_C, "D": KEY_D, "E": KEY_E,
	"F": KEY_F, "G": KEY_G, "H": KEY_H, "I": KEY_I, "J": KEY_J,
	"K": KEY_K, "L": KEY_L, "M": KEY_M, "N": KEY_N, "O": KEY_O,
	"P": KEY_P, "Q": KEY_Q, "R": KEY_R, "S": KEY_S, "T": KEY_T,
	"U": KEY_U, "V": KEY_V, "W": KEY_W, "X": KEY_X, "Y": KEY_Y,
	"Z": KEY_Z,
	"ARROWUP": KEY_UP, "ARROWDOWN": KEY_DOWN,
	"ARROWLEFT": KEY_LEFT, "ARROWRIGHT": KEY_RIGHT,
	"ESC": KEY_ESCAPE, "ESCAPE": KEY_ESCAPE,
	"F3": KEY_F3, "F5": KEY_F5,
	"[": KEY_BRACKETLEFT, "]": KEY_BRACKETRIGHT,
	"SPACE": KEY_SPACE, "ENTER": KEY_ENTER,
	"SHIFT": KEY_SHIFT, "CTRL": KEY_CTRL, "ALT": KEY_ALT,
	"TAB": KEY_TAB, "BACKSPACE": KEY_BACKSPACE,
}

const CUSTOM_KEY_LABELS := {
	"F3": "F3",
	"F5": "F5",
	"[": "[",
	"]": "]",
}

@export var key_name: String = "J":
	set(value):
		key_name = value
		_reload_texture()
@export var physical_keycode: Key = KEY_NONE
@export var extra_keycodes: Array[Key] = []
@export var action_name: StringName = &""
## 键帽整体纵向偏移，正值向下，负值向上。
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var icon_offset_y: int = 2:
	set(value):
		icon_offset_y = value
		queue_redraw()
@export var pixel_scale: float = 1.0:
	set(value):
		pixel_scale = maxf(value, 0.25)
		_update_min_size()
		queue_redraw()
@export var idle_demo_interval: float = 0.0:
	set(value):
		idle_demo_interval = maxf(value, 0.0)
		if idle_demo_interval <= 0.0:
			_demo_timer = 0.0
			_demo_phase = 0
@export var custom_label: String = "":
	set(value):
		custom_label = value
		_reload_texture()

var _tex: Texture2D
var _is_empty_fallback: bool = false
var _display_label: String = ""
var _frame_width: int = 19
var _frame_height: int = 21
var _src_width: int = 19

var _current_frame: int = 0
var _press_hold_left: float = 0.0
var _release_left: float = 0.0
var _was_physically_held: bool = false

var _demo_timer: float = 0.0
var _demo_phase: int = 0 # 0=wait, 1=press, 2=release
var _demo_phase_left: float = 0.0


static func setup_door_prompt(prompt: Panel) -> void:
	prompt.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	prompt.get_node(^"Key").hide()
	var icon := make("R", 1.0, 1.6)
	icon.name = "KeycapIcon"
	icon.use_parent_material = true
	icon.position = (prompt.size - icon.custom_minimum_size) * 0.5
	prompt.add_child(icon)


static func make(p_key_name: String, p_scale: float = 1.0, p_demo_interval: float = 0.0,
		p_extra_keys: Array[Key] = []) -> KeycapIcon:
	var icon := KeycapIcon.new()
	icon.key_name = p_key_name
	icon.pixel_scale = p_scale
	icon.idle_demo_interval = p_demo_interval
	icon.extra_keycodes = p_extra_keys
	return icon


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_reload_texture()


func get_current_frame() -> int:
	return _current_frame


func trigger_press() -> void:
	_demo_phase = 0
	_demo_timer = 0.0
	_demo_phase_left = 0.0
	_press_hold_left = MIN_PRESS_HOLD
	_release_left = RELEASE_FRAME_TIME
	_set_frame(1)


func _reload_texture() -> void:
	var upper := key_name.to_upper()
	var tex_key := "ESC" if upper == "ESCAPE" else upper
	_display_label = custom_label
	var direct_path := KEY_DIR + tex_key + ".png"
	if CUSTOM_KEY_LABELS.has(tex_key) or not ResourceLoader.exists(direct_path):
		_tex = load(EMPTY_KEY_PATH) as Texture2D
		_is_empty_fallback = true
		if _display_label.is_empty():
			_display_label = String(CUSTOM_KEY_LABELS.get(tex_key, key_name))
	else:
		_tex = load(direct_path) as Texture2D
		_is_empty_fallback = false
	if _tex != null:
		_frame_width = maxi(int(_tex.get_width() / 3), 1)
		_frame_height = maxi(_tex.get_height(), 1)
	else:
		_frame_width = 19
		_frame_height = 21
	if _is_empty_fallback:
		var len := _display_label.length()
		if len <= 1:
			_src_width = 19
		elif len == 2:
			_src_width = 27
		else:
			_src_width = 31 + maxi(len - 3, 0) * 6
	else:
		_src_width = _frame_width
	_update_min_size()
	queue_redraw()


func _update_min_size() -> void:
	custom_minimum_size = Vector2(roundf(float(_src_width) * pixel_scale),
		roundf(float(_frame_height) * pixel_scale))


func _resolve_primary_keycode() -> Key:
	if physical_keycode != KEY_NONE:
		return physical_keycode
	var upper := key_name.to_upper()
	if KEYCODE_MAP.has(upper):
		return KEYCODE_MAP[upper] as Key
	return KEY_NONE


func _matches_event_key(event_key: InputEventKey) -> bool:
	var primary := _resolve_primary_keycode()
	var code := event_key.physical_keycode
	if code == KEY_NONE:
		code = event_key.keycode
	if primary != KEY_NONE and code == primary:
		return true
	for extra in extra_keycodes:
		if extra != KEY_NONE and code == extra:
			return true
	if action_name != &"" and event_key.is_action_pressed(action_name):
		return true
	return false


func _is_physically_held() -> bool:
	if not is_inside_tree():
		return false
	var primary := _resolve_primary_keycode()
	if primary != KEY_NONE and Input.is_physical_key_pressed(primary):
		return true
	for extra in extra_keycodes:
		if extra != KEY_NONE and Input.is_physical_key_pressed(extra):
			return true
	if action_name != &"" and Input.is_action_pressed(action_name):
		return true
	return false


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _matches_event_key(key):
		trigger_press()


func _process(delta: float) -> void:
	var held := _is_physically_held()
	if held and not _was_physically_held:
		trigger_press()
	_was_physically_held = held

	if held:
		_press_hold_left = maxf(_press_hold_left - delta, 0.0)
		_release_left = RELEASE_FRAME_TIME
		_demo_phase = 0
		_demo_timer = 0.0
		_set_frame(1)
		return
	if _press_hold_left > 0.0:
		var overflow := maxf(delta - _press_hold_left, 0.0)
		_press_hold_left = maxf(_press_hold_left - delta, 0.0)
		if _press_hold_left > 0.0:
			_set_frame(1)
			return
		_release_left = maxf(_release_left - overflow, 0.0)
		_set_frame(2 if _release_left > 0.0 else 0)
		return
	if _release_left > 0.0:
		_release_left = maxf(_release_left - delta, 0.0)
		_set_frame(2 if _release_left > 0.0 else 0)
		return

	if idle_demo_interval > 0.0 and is_visible_in_tree():
		if _demo_phase == 0:
			_demo_timer += delta
			if _demo_timer >= idle_demo_interval:
				_demo_timer = 0.0
				_demo_phase = 1
				_demo_phase_left = DEMO_PRESS_TIME
				_set_frame(1)
		elif _demo_phase == 1:
			_demo_phase_left -= delta
			if _demo_phase_left <= 0.0:
				_demo_phase = 2
				_demo_phase_left = DEMO_RELEASE_TIME
				_set_frame(2)
		elif _demo_phase == 2:
			_demo_phase_left -= delta
			if _demo_phase_left <= 0.0:
				_demo_phase = 0
				_demo_phase_left = 0.0
				_set_frame(0)
	else:
		_demo_phase = 0
		_demo_timer = 0.0
		_set_frame(0)


func _set_frame(frame: int) -> void:
	if _current_frame == frame:
		return
	_current_frame = frame
	queue_redraw()


func _draw() -> void:
	if _tex == null:
		return
	draw_set_transform(Vector2(0, icon_offset_y))
	var s := pixel_scale
	var dst_w := float(_src_width) * s
	var dst_h := float(_frame_height) * s
	var src_x := float(_current_frame * _frame_width)
	var src_h := float(_frame_height)

	if _is_empty_fallback and _src_width > _frame_width:
		var cap := 5.0
		var cap_px := cap * s
		var mid_src_w := float(_frame_width) - cap * 2.0
		var mid_dst_w := dst_w - cap_px * 2.0
		draw_texture_rect_region(_tex, Rect2(0.0, 0.0, cap_px, dst_h),
			Rect2(src_x, 0.0, cap, src_h))
		if mid_dst_w > 0.0 and mid_src_w > 0.0:
			draw_texture_rect_region(_tex, Rect2(cap_px, 0.0, mid_dst_w, dst_h),
				Rect2(src_x + cap, 0.0, mid_src_w, src_h))
		draw_texture_rect_region(_tex, Rect2(dst_w - cap_px, 0.0, cap_px, dst_h),
			Rect2(src_x + float(_frame_width) - cap, 0.0, cap, src_h))
	else:
		draw_texture_rect_region(_tex, Rect2(0.0, 0.0, dst_w, dst_h),
			Rect2(src_x, 0.0, float(_frame_width), src_h))

	if _is_empty_fallback and not _display_label.is_empty():
		var font := get_theme_default_font()
		if font == null:
			return
		var y_shift := 0.0
		if _current_frame == 1:
			y_shift = 2.0 * s
		elif _current_frame == 2:
			y_shift = 1.0 * s
		var col := COLOR_PRESSED if _current_frame == 1 else COLOR_NORMAL
		var fsize := maxi(roundi(10.0 * s), 8)
		var text_size := font.get_string_size(_display_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
		var tx := roundf((dst_w - text_size.x) * 0.5)
		var ty := roundf((dst_h - 6.0 * s) * 0.5 + font.get_ascent(fsize) * 0.35 + y_shift)
		draw_string(font, Vector2(tx, ty), _display_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
