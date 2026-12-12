class_name KisumeWispBullet
extends Node2D

## 琪斯美二阶段螺旋鬼火弹幕：
## 1) CHARGING：沿 3 圈螺线依次生成，此时无任何碰撞体积，原地伴随青色火焰动画等待齐射；
## 2) LAUNCHED：Boss 蓄力结束红闪后全体激活不可弹反判定，由 0 平滑加速至中等速度上限向外飞出。

enum WispState { CHARGING, LAUNCHED }

const WISP_TEXTURE := preload("res://assets/characters/floating-flame.png")
const FLAME_SHADER := preload("res://assets/shaders/ruin_flame.gdshader")
const RUIN_HAZARD_SCRIPT := preload("res://enemies/ruin_hazard.gd")

@export_range(1, 30, 1) var damage: int = 10
@export_range(80.0, 800.0, 10.0) var max_speed: float = 300.0
@export_range(80.0, 2000.0, 20.0) var acceleration: float = 420.0
@export_range(1.0, 12.0, 0.5, "suffix:s") var max_flight_lifetime: float = 4.5
@export_range(200.0, 1400.0, 20.0) var max_travel_distance: float = 760.0
@export_range(1.0, 30.0, 0.5) var flame_fps: float = 10.0
@export_range(1.0, 10.0, 0.1) var flame_bloom_boost: float = 4.2
@export var outline_color: Color = Color(1.45, 0.16, 0.16, 1.0)

var wisp_state: WispState = WispState.CHARGING
var launch_dir: Vector2 = Vector2.RIGHT
var current_speed: float = 0.0

var _age: float = 0.0
var _launch_age: float = 0.0
var _launch_origin: Vector2 = Vector2.ZERO
var _frame_offset: float = 0.0
var _target_player: Node2D
var _sprite: Sprite2D
var _flame_material: ShaderMaterial
var _flame_light: PointLight2D
var _hitbox: Hitbox
var _hit_shape: CollisionShape2D
var _hitbox_offset := Vector2(-1.0, 10.0)
var _hitbox_rotation := 0.0
var _hitbox_scale := Vector2.ONE
var _hitbox_shape: Shape2D
var _target_sprite_scale := Vector2(1.05, 1.05)
var _fire_audio: AudioStreamPlayer2D
var _fire_base_pitch: float = 1.0


func _ready() -> void:
	add_to_group(&"kisume_spiral_wisps")
	z_index = 2
	process_physics_priority = -1
	_target_player = get_tree().get_first_node_in_group(&"player") as Node2D
	_frame_offset = randf() * 8.0
	var cfg: Dictionary = RUIN_HAZARD_SCRIPT.get_wisp_hitbox_config()
	_hitbox_shape = cfg["shape"]
	_hitbox_offset = cfg["offset"]
	_hitbox_rotation = float(cfg["rotation"])
	_hitbox_scale = cfg["scale"]
	_target_sprite_scale = cfg["sprite_scale"]
	_setup_visuals()
	_setup_hitbox()
	_setup_fire_audio()


func _setup_fire_audio() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx == null:
		return
	_fire_audio = sfx.attach_ambient_loop_2d(self, &"fire_burning", _hitbox_offset, -10.0, 260.0, 1.8)
	if is_instance_valid(_fire_audio):
		_fire_base_pitch = _fire_audio.pitch_scale


func _setup_visuals() -> void:
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	_sprite.texture = WISP_TEXTURE
	_sprite.hframes = 8
	_sprite.vframes = 1
	_sprite.frame = int(_frame_offset) % 8
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = _target_sprite_scale * 0.33

	_flame_material = ShaderMaterial.new()
	_flame_material.shader = FLAME_SHADER
	_flame_material.set_shader_parameter(&"use_dark_cyan", true)
	# 蓄力未发射时无碰撞体积也无红色描边，发射激活伤害后才亮起红色描边作为危险提示。
	_flame_material.set_shader_parameter(&"outline_enabled", false)
	_flame_material.set_shader_parameter(&"outline_color", outline_color)
	_flame_material.set_shader_parameter(&"outline_width", 1.0)
	_flame_material.set_shader_parameter(&"bloom_boost", flame_bloom_boost)
	_sprite.material = _flame_material
	add_child(_sprite)

	_flame_light = AttackLight.create(
		self, Color(0.12, 0.52, 0.64, 1.0), 1.15, 1.05, 24.0, _hitbox_offset
	)


func _setup_hitbox() -> void:
	_hitbox = Hitbox.new()
	_hitbox.name = "Hitbox"
	_hit_shape = CollisionShape2D.new()
	_hit_shape.name = "CollisionShape2D"
	_hit_shape.shape = _hitbox_shape
	_hit_shape.position = _hitbox_offset
	_hit_shape.rotation = _hitbox_rotation
	_hit_shape.scale = _hitbox_scale
	# 生成阶段无碰撞体积，直到 Boss 发射时才开启判定。
	_hit_shape.disabled = true
	_hitbox.add_child(_hit_shape)
	_hitbox.owner_actor = self
	_hitbox.collision_layer = 16
	_hitbox.collision_mask = 32
	_hitbox.monitoring = false
	_hitbox.monitorable = false
	_hitbox.use_owner_origin = false
	_hitbox.allows_melee_trade = false
	_hitbox.blocked_by_terrain = false
	_hitbox.attack_direction = Vector2.ZERO
	_hitbox.hit_confirmed.connect(_on_hit_confirmed)
	add_child(_hitbox)


func launch(dir: Vector2, target_max_speed: float = -1.0, accel: float = -1.0) -> void:
	if wisp_state == WispState.LAUNCHED:
		return
	wisp_state = WispState.LAUNCHED
	launch_dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	if target_max_speed > 0.0:
		max_speed = target_max_speed
	if accel > 0.0:
		acceleration = accel
	current_speed = 0.0
	_launch_age = 0.0
	_launch_origin = global_position
	if _flame_material != null:
		_flame_material.set_shader_parameter(&"outline_enabled", true)

	if _hit_shape != null:
		_hit_shape.disabled = false
	if _hitbox != null:
		var data := AttackData.new()
		data.damage = damage
		data.is_parryable = false
		data.is_clashable = false
		data.knockback = Vector2(launch_dir.x * 160.0, -100.0)
		_hitbox.impact_direction = launch_dir
		_hitbox.activate(data)


func has_active_collision() -> bool:
	return _hitbox != null and _hitbox.active and _hit_shape != null and not _hit_shape.disabled


func _physics_process(delta: float) -> void:
	var rate := _time_rate()
	var elapsed := delta * rate
	if is_instance_valid(_fire_audio):
		if elapsed <= 0.000001:
			_fire_audio.stream_paused = true
		else:
			_fire_audio.stream_paused = false
			_fire_audio.pitch_scale = clampf(_fire_base_pitch * rate, 0.35, 2.0)
	if elapsed <= 0.000001:
		return
	_age += elapsed
	if _sprite != null:
		_sprite.frame = int(floor(_age * flame_fps + _frame_offset)) % 8
		var pop := clampf(_age / 0.12, 0.0, 1.0)
		_sprite.scale = _target_sprite_scale * lerpf(0.33, 1.0, pop)

	if wisp_state == WispState.LAUNCHED:
		_launch_age += elapsed
		current_speed = minf(max_speed, current_speed + acceleration * elapsed)
		global_position += launch_dir * (current_speed * elapsed)
		if _hitbox != null:
			_hitbox.impact_direction = launch_dir
		if _launch_age >= max_flight_lifetime \
				or global_position.distance_squared_to(_launch_origin) >= max_travel_distance * max_travel_distance:
			queue_free()


func _on_hit_confirmed(_data: AttackData, _target: Node2D, _hit_pos: Vector2) -> void:
	if _hitbox != null:
		_hitbox.deactivate()
	queue_free()


func _time_rate() -> float:
	if is_instance_valid(_target_player):
		var arts := _target_player.get_node_or_null(^"TimeArts")
		if arts != null:
			return arts.rate_at(global_position)
	return 1.0
