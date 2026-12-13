extends Node

# 游戏手感：顿帧、震屏与顿帧输入缓存。
# 此单例统一管理冻结与镜头位移，调用方无需自行处理暂停。
# Juice.hitstop(0.035)：冻结整个游戏 35 毫秒。
# Juice.shake(2.0, 0.12, Vector2.RIGHT)：沿指定轴震屏。
# Juice.shake(1.2, 0.1)：沿两个轴震屏。
# 支持多个震屏源同时叠加（各自独立计时衰减，位移向量求和）；传入非空 source_key 可复用同一持续震屏槽位。
# 冻结期间再次请求顿帧时，取剩余时长与新请求中的较大值，避免冲刺的轻顿帧缩短重击顿帧。
# 场景树暂停时，游戏节点不会执行 _physics_process，因此必须额外记录冻结期间的按键。
# 冻结结束时通过 actions_flushed 按顺序一次性分发这些指令。

## 冻结结束时发出一次信号，包含冻结期间的按键，每种动作最多一次。
## 接收方应将其视为新的缓存请求，而非按键仍被按住。
signal actions_flushed(actions: Array)
## 首次捕获冻结期间的按键时发出，供输入系统同时保存方向快照。
signal action_buffered(action: StringName)

## 物理步内轮询的动作。跳跃和弹反由输入事件处理，不能重放触发顿帧的按键。
const TRACKED_ACTIONS: Array[StringName] = [&"attack", &"dash",
	&"suspend_knives", &"time_step", &"private_square"]
const DAMAGE_VIGNETTE_SHADER := preload("res://assets/shaders/damage_vignette.gdshader")
const MAX_SHAKE_OFFSET := 24.0

@export var hitstop_enabled: bool = true
@export var screen_shake_enabled: bool = true

var hitstop_remaining: float = 0.0
var shake_remaining: float = 0.0

var _owns_pause: bool = false
var _buffered: Array[StringName] = []
## 上次采样的按键状态。使用边沿检测补充 just_pressed，兼容渲染帧与物理帧之间的按键时序。
var _held: Dictionary = {}

var _camera: Camera2D
var _camera_base_offset := Vector2.ZERO
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
## 当前主导震屏源的单位轴向；零向量表示沿两个轴抖动。
var _shake_axis := Vector2.ZERO
## 当前活跃的震屏源列表；每项独立计时与衰减，逐帧将位移向量叠加到镜头上。
var _shake_sources: Array[Dictionary] = []

var _vignette_layer: CanvasLayer
var _vignette_rect: ColorRect
var _vignette_material: ShaderMaterial
var _vignette_remaining: float = 0.0
var _vignette_duration: float = 0.0
var _vignette_peak: float = 0.0
var _vignette_current: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 在所有游戏节点完成当前物理步后采样输入。
	# 冲刺可能在玩家的 _physics_process 中暂停场景，使后续攻击控制器无法读到按键；
	# 因此采样必须安排在最后，才能保留触发冻结这一帧的输入。
	process_physics_priority = 100
	_setup_damage_vignette()


# 顿帧管理。

## 冻结整个场景树 duration 秒，并保留期间的按键，在冻结结束后分发。
## 禁用顿帧、时长无效或其他系统已占用暂停时拒绝请求，返回 false。
func hitstop(duration: float = 0.035) -> bool:
	if not hitstop_enabled or duration <= 0.0:
		return false
	# 不接管菜单或其他系统发起的暂停。
	if get_tree().paused and not _owns_pause:
		return false
	hitstop_remaining = maxf(hitstop_remaining, duration)
	_owns_pause = true
	get_tree().paused = true
	return true


func is_hitstopping() -> bool:
	return _owns_pause and hitstop_remaining > 0.0


# 震屏管理。

## 震动镜头；传入方向时只沿该轴位移，适合表现冲刺、撞墙或滚地等方向性震动。
## 不传方向时沿两个轴抖动，适合没有明确方向的命中反馈。
## 多个震屏请求会作为独立震屏源叠加；若传入非空 source_key，则更新对应持续震屏源而不重复堆叠。
## frequency_scale 可按倍率调节该震屏源的振荡频率（1.0 为默认频率，<1.0 为更低沉缓慢的震动）。
func shake(intensity: float = 1.2, duration: float = 0.1,
		direction: Vector2 = Vector2.ZERO, source_key: StringName = &"",
		frequency_scale: float = 1.0) -> void:
	if not screen_shake_enabled or intensity <= 0.0 or duration <= 0.0:
		return
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	if camera != _camera or _shake_sources.is_empty():
		_restore_camera()
		_camera = camera
		_camera_base_offset = camera.offset
	var axis := direction.normalized() if direction != Vector2.ZERO else Vector2.ZERO
	var freq := maxf(frequency_scale, 0.05)
	if source_key != &"":
		for src in _shake_sources:
			if src["key"] == source_key:
				src["strength"] = intensity
				src["duration"] = duration
				src["remaining"] = duration
				src["axis"] = axis
				src["freq_scale"] = freq
				_sync_shake_summary()
				return
	_shake_sources.append({
		"key": source_key,
		"strength": intensity,
		"duration": duration,
		"remaining": duration,
		"clock": 0.0,
		"axis": axis,
		"freq_scale": freq,
	})
	_sync_shake_summary()


## 当前主导震屏源使用的轴向；零向量表示沿两个轴抖动。
func shake_axis() -> Vector2:
	return _shake_axis


## 当前正在叠加的活跃震屏源数量。
func active_shake_count() -> int:
	return _shake_sources.size()


## 清除指定 key 的持续震屏源；传空则清空全部震屏源并复位镜头。
func clear_shake(source_key: StringName = &"") -> void:
	if source_key == &"":
		_restore_camera()
		return
	for i in range(_shake_sources.size() - 1, -1, -1):
		if _shake_sources[i]["key"] == source_key:
			_shake_sources.remove_at(i)
	if _shake_sources.is_empty():
		_restore_camera()
	else:
		_sync_shake_summary()


func flash_damage_vignette(strength: float = 0.34, duration: float = 0.25,
		inner_radius: float = 0.62, outer_radius: float = 1.15) -> void:
	if strength <= 0.0 or duration <= 0.0:
		return
	_sync_vignette_rect()
	if is_instance_valid(_vignette_material):
		var inner := clampf(inner_radius, 0.0, 1.0)
		var outer := maxf(clampf(outer_radius, 0.2, 1.8), inner + 0.01)
		_vignette_material.set_shader_parameter(&"inner_radius", inner)
		_vignette_material.set_shader_parameter(&"outer_radius", outer)
	_vignette_peak = maxf(_vignette_current, clampf(strength, 0.0, 1.0))
	_vignette_duration = maxf(_vignette_remaining, duration)
	_vignette_remaining = _vignette_duration
	_set_vignette_strength(_vignette_peak)


func damage_vignette_strength() -> float:
	return _vignette_current


# 逐帧更新。

func _process(delta: float) -> void:
	_tick_hitstop(delta)
	_tick_shake(delta)
	_tick_vignette(delta)


func _physics_process(_delta: float) -> void:
	_poll_actions()


func _input(event: InputEvent) -> void:
	if not _owns_pause or event.is_echo():
		return
	if event.is_action_pressed(&"parry"):
		_buffer_action(&"parry")
	if event.is_action_pressed(&"jump"):
		_buffer_action(&"jump")


func _tick_hitstop(delta: float) -> void:
	if not _owns_pause:
		return
	hitstop_remaining = maxf(0.0, hitstop_remaining - delta)
	if hitstop_remaining > 0.0:
		return
	_owns_pause = false
	get_tree().paused = false
	# 场景恢复运行，将暂停期间收集的指令交还给游戏逻辑。
	_flush_actions()


## 记录会被冻结吞掉的按键；非冻结期间由各节点自行读取输入。
## 此方法在物理步末尾执行，即使场景在当前物理步才被冻结，也能保留同一步中的输入。
func _poll_actions() -> void:
	for action in TRACKED_ACTIONS:
		var held := Input.is_action_pressed(action)
		var was_held: bool = _held.get(action, false)
		var pressed_now := held and not was_held
		_held[action] = held
		if not _owns_pause:
			continue
		if not pressed_now and not Input.is_action_just_pressed(action):
			continue
		_buffer_action(action)


func _buffer_action(action: StringName) -> void:
	if not _buffered.has(action):
		_buffered.append(action)
		action_buffered.emit(action)


func _flush_actions() -> void:
	if _buffered.is_empty():
		return
	var actions := _buffered.duplicate()
	_buffered.clear()
	actions_flushed.emit(actions)


func _tick_shake(delta: float) -> void:
	if _shake_sources.is_empty():
		if shake_remaining > 0.0 or _camera != null:
			_restore_camera()
		return
	var total_offset := Vector2.ZERO
	for i in range(_shake_sources.size() - 1, -1, -1):
		var src := _shake_sources[i]
		var remaining := maxf(0.0, float(src["remaining"]) - delta)
		var duration := maxf(float(src["duration"]), 0.0001)
		var clock := float(src["clock"]) + delta
		if remaining <= 0.0:
			_shake_sources.remove_at(i)
			continue
		src["remaining"] = remaining
		src["clock"] = clock
		var envelope := pow(remaining / duration, 2.0)
		var axis: Vector2 = src["axis"]
		var freq: float = float(src.get("freq_scale", 1.0))
		var wave: Vector2
		if axis == Vector2.ZERO:
			wave = Vector2(sin(clock * 140.0 * freq), cos(clock * 173.0 * freq))
		else:
			# 只沿指定轴位移，使镜头冲击方向与冲刺、撞墙或滚地方向一致。
			wave = axis * sin(clock * 130.0 * freq)
		total_offset += wave * float(src["strength"]) * envelope
	if total_offset.length() > MAX_SHAKE_OFFSET:
		total_offset = total_offset.limit_length(MAX_SHAKE_OFFSET)
	_sync_shake_summary()
	if _shake_sources.is_empty():
		_restore_camera()
	elif is_instance_valid(_camera):
		_set_camera_offset(_camera_base_offset + total_offset)


func _sync_shake_summary() -> void:
	if _shake_sources.is_empty():
		shake_remaining = 0.0
		_shake_duration = 0.0
		_shake_strength = 0.0
		_shake_axis = Vector2.ZERO
		return
	var max_remaining := 0.0
	var dominant_amp := -1.0
	var dominant_strength := 0.0
	var dominant_duration := 0.0
	var dominant_axis := Vector2.ZERO
	for src in _shake_sources:
		var rem: float = float(src["remaining"])
		var dur: float = maxf(float(src["duration"]), 0.0001)
		var strength: float = float(src["strength"])
		max_remaining = maxf(max_remaining, rem)
		var amp := strength * pow(rem / dur, 2.0)
		if amp >= dominant_amp:
			dominant_amp = amp
			dominant_strength = strength
			dominant_duration = dur
			dominant_axis = src["axis"]
	shake_remaining = max_remaining
	_shake_strength = dominant_strength
	_shake_duration = dominant_duration
	_shake_axis = dominant_axis


func _restore_camera() -> void:
	if is_instance_valid(_camera):
		_set_camera_offset(_camera_base_offset)
	_camera = null
	_shake_sources.clear()
	shake_remaining = 0.0
	_shake_duration = 0.0
	_shake_strength = 0.0
	_shake_axis = Vector2.ZERO


func _set_camera_offset(value: Vector2) -> void:
	if _camera.has_method(&"set_feedback_offset"):
		_camera.set_feedback_offset(value)
	else:
		_camera.offset = value
		_camera.force_update_scroll()


func _setup_damage_vignette() -> void:
	_vignette_layer = CanvasLayer.new()
	_vignette_layer.name = "DamageVignetteLayer"
	_vignette_layer.layer = 5
	_vignette_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_vignette_layer)

	_vignette_rect = ColorRect.new()
	_vignette_rect.name = "DamageVignette"
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_rect.visible = false
	_vignette_rect.anchor_left = 0.0
	_vignette_rect.anchor_top = 0.0
	_vignette_rect.anchor_right = 1.0
	_vignette_rect.anchor_bottom = 1.0
	_vignette_rect.offset_left = 0.0
	_vignette_rect.offset_top = 0.0
	_vignette_rect.offset_right = 0.0
	_vignette_rect.offset_bottom = 0.0
	_vignette_material = ShaderMaterial.new()
	_vignette_material.shader = DAMAGE_VIGNETTE_SHADER
	_vignette_material.set_shader_parameter(&"strength", 0.0)
	_vignette_rect.material = _vignette_material
	_vignette_layer.add_child(_vignette_rect)


func _sync_vignette_rect() -> void:
	if not is_instance_valid(_vignette_rect):
		return
	var playfield := get_tree().get_first_node_in_group(&"playfield_frame") as Control
	if is_instance_valid(playfield) and playfield.is_visible_in_tree():
		var rect := playfield.get_global_rect()
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			_vignette_rect.anchor_left = 0.0
			_vignette_rect.anchor_top = 0.0
			_vignette_rect.anchor_right = 0.0
			_vignette_rect.anchor_bottom = 0.0
			_vignette_rect.position = rect.position
			_vignette_rect.size = rect.size
			return
	_vignette_rect.anchor_left = 0.0
	_vignette_rect.anchor_top = 0.0
	_vignette_rect.anchor_right = 1.0
	_vignette_rect.anchor_bottom = 1.0
	_vignette_rect.offset_left = 0.0
	_vignette_rect.offset_top = 0.0
	_vignette_rect.offset_right = 0.0
	_vignette_rect.offset_bottom = 0.0


func _set_vignette_strength(value: float) -> void:
	_vignette_current = clampf(value, 0.0, 1.0)
	if is_instance_valid(_vignette_material):
		_vignette_material.set_shader_parameter(&"strength", _vignette_current)
	if is_instance_valid(_vignette_rect):
		_vignette_rect.visible = _vignette_current > 0.001


func _tick_vignette(delta: float) -> void:
	if _vignette_remaining <= 0.0:
		return
	_sync_vignette_rect()
	_vignette_remaining = maxf(0.0, _vignette_remaining - delta)
	if _vignette_remaining <= 0.0 or _vignette_duration <= 0.0:
		_vignette_peak = 0.0
		_set_vignette_strength(0.0)
		return
	var progress := clampf(1.0 - _vignette_remaining / _vignette_duration, 0.0, 1.0)
	var envelope := pow(1.0 - progress, 1.8)
	_set_vignette_strength(_vignette_peak * envelope)


func reset_feedback() -> void:
	_restore_camera()
	shake_remaining = 0.0
	hitstop_remaining = 0.0
	_vignette_remaining = 0.0
	_vignette_duration = 0.0
	_vignette_peak = 0.0
	_set_vignette_strength(0.0)
	_buffered.clear()
	if _owns_pause:
		_owns_pause = false
		get_tree().paused = false


func _exit_tree() -> void:
	_restore_camera()
	if _owns_pause:
		get_tree().paused = false
