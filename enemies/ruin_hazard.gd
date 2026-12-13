extends EnemyBase

enum Kind { SPIDER, WISP, BUBBLE }

const SILK := preload("res://enemies/spider_silk.gd")
const HAZARD_SCENE_PATH := "res://enemies/ruin_hazard.tscn"
const SPIDER_SHEET := preload("res://assets/characters/ruins/spider.png")
const WISP_TEXTURE := preload("res://assets/characters/floating-flame.png")
const SPIRIT_COLOR := preload("res://assets/shaders/ruin_wisp.gdshader")
const FLAME_SHADER := preload("res://assets/shaders/ruin_flame.gdshader")
const BUBBLE_SHADER := preload("res://assets/shaders/ruin_bubble.gdshader")
const SPIDER_MOUTH := Vector2(0, -11)
const SPIDER_PATROL_RANGE := 62.0
const SPIDER_CHASE_RANGE := 116.0
const SPIDER_NOTICE_DISTANCE := 184.0
const SPIDER_CHASE_HEIGHT := 28.0
const SPIDER_STANDOFF := 42.0
const SILK_WINDUP := 0.28
const SILK_RETRY_INTERVAL := 0.2
const SILK_TARGET_HEIGHT := 32.0

@export var kind: Kind = Kind.SPIDER
@export_range(0.5, 60.0, 0.5) var wisp_lifetime := 8.0
@export_range(0.5, 10.0, 0.1) var silk_interval := 3.0
@export_range(SPIDER_NOTICE_DISTANCE, 512.0, 1.0) var spider_disengage_distance := 224.0
@export_range(1.0, 30.0, 0.5) var flame_fps := 10.0
@export_range(1.0, 10.0, 0.1) var flame_bloom_boost := 4.8
@export var wisp_light_color := Color(0.12, 0.52, 0.64, 1.0)
@export_range(0.0, 12.0, 0.05) var wisp_light_energy := 2.6
@export_range(0.1, 6.0, 0.05) var wisp_light_scale := 1.4
@export_range(0.0, 20.0, 0.5) var bubble_distortion_px := 7.5
@export_range(24.0, 128.0, 2.0) var bubble_diameter := 56.0
@export_range(0.0, 1.0, 0.05) var wisp_player_bias := 0.48
@export_range(0.0, 1.0, 0.05) var bubble_player_bias := 0.28
@export_range(16.0, 128.0, 2.0) var ground_clearance := 58.0
@export_range(16.0, 128.0, 2.0) var wall_clearance := 46.0

@onready var _sprite: Sprite2D = $Sprite
@onready var _contact: Hitbox = $Contact

static var _bubble_quad_texture: ImageTexture
static var _cached_wisp_hitbox: Dictionary = {}

var _origin := Vector2.ZERO
var _drift_anchor := Vector2.ZERO
var _age := 0.0
var _wisp_lifetime_started := false
var _wisp_visible_age := 0.0
var _silk_left := 0.8
var _silk_windup_left := 0.0
var _spider_engaged := false
var _drift_phase := 0.0
var _walk_direction := 1.0
var _flame_light: PointLight2D
var _bubble_overlay: Sprite2D
var _wisp_template_captured := false
var _wisp_sprite_base_pos := Vector2(0.0, -18.0)
var _wisp_sprite_scale := Vector2(1.05, 1.05)
var _wisp_hitbox_offset := Vector2(-1.0, 10.0)
var _wisp_hitbox_rotation := 0.0
var _wisp_hitbox_scale := Vector2.ONE
var _wisp_hitbox_shape: Shape2D
var _fire_audio: AudioStreamPlayer2D
var _fire_base_pitch: float = 1.0


## 读取 ruin_hazard.tscn 中可视编辑节点 Contact/WispHitbox 的形状与相对 Sprite 焰心偏移，
## 供鬼火怪物（Kind.WISP）与 Boss 螺旋鬼火（KisumeWispBullet）共同使用。
static func get_wisp_hitbox_config(force_reload: bool = false) -> Dictionary:
	if not force_reload and not _cached_wisp_hitbox.is_empty():
		return {
			"shape": (_cached_wisp_hitbox["shape"] as Shape2D).duplicate(),
			"offset": _cached_wisp_hitbox["offset"],
			"rotation": _cached_wisp_hitbox["rotation"],
			"scale": _cached_wisp_hitbox["scale"],
			"sprite_scale": _cached_wisp_hitbox["sprite_scale"],
		}
	var shape: Shape2D = null
	var sprite_pos := Vector2.ZERO
	var sprite_scale := Vector2.ONE
	var contact_pos := Vector2.ZERO
	var hitbox_pos := Vector2.ZERO
	var hitbox_rot := 0.0
	var hitbox_scale := Vector2.ONE
	var packed := load(HAZARD_SCENE_PATH) as PackedScene
	if packed != null:
		var st := packed.get_state()
		for i in range(st.get_node_count()):
			var node_name := str(st.get_node_name(i))
			var node_path := str(st.get_node_path(i))
			if node_name == "Sprite":
				for p in range(st.get_node_property_count(i)):
					var pname := str(st.get_node_property_name(i, p))
					if pname == "position":
						sprite_pos = st.get_node_property_value(i, p)
					elif pname == "scale":
						sprite_scale = st.get_node_property_value(i, p)
			elif node_name == "Contact":
				for p in range(st.get_node_property_count(i)):
					if str(st.get_node_property_name(i, p)) == "position":
						contact_pos = st.get_node_property_value(i, p)
			elif node_name == "WispHitbox" or node_path.ends_with("WispHitbox"):
				for p in range(st.get_node_property_count(i)):
					var pname := str(st.get_node_property_name(i, p))
					if pname == "position":
						hitbox_pos = st.get_node_property_value(i, p)
					elif pname == "rotation":
						hitbox_rot = float(st.get_node_property_value(i, p))
					elif pname == "scale":
						hitbox_scale = st.get_node_property_value(i, p)
					elif pname == "shape":
						var s: Variant = st.get_node_property_value(i, p)
						if s is Shape2D:
							shape = s
	if shape == null:
		var fallback := RectangleShape2D.new()
		fallback.size = Vector2(12.0, 14.0)
		shape = fallback
	var offset := (contact_pos + hitbox_pos) - sprite_pos
	_cached_wisp_hitbox = {
		"shape": shape.duplicate(),
		"offset": offset,
		"rotation": hitbox_rot,
		"scale": hitbox_scale,
		"sprite_scale": sprite_scale,
	}
	return {
		"shape": shape.duplicate(),
		"offset": offset,
		"rotation": hitbox_rot,
		"scale": hitbox_scale,
		"sprite_scale": sprite_scale,
	}


func _capture_wisp_template() -> void:
	if _wisp_template_captured:
		return
	_wisp_template_captured = true
	var sprite_node := get_node_or_null(^"Sprite") as Sprite2D
	var contact_node := get_node_or_null(^"Contact") as Node2D
	var wisp_hitbox := get_node_or_null(^"Contact/WispHitbox") as CollisionShape2D
	if sprite_node != null and contact_node != null and wisp_hitbox != null and wisp_hitbox.shape != null:
		_wisp_sprite_base_pos = sprite_node.position
		_wisp_sprite_scale = sprite_node.scale
		_wisp_hitbox_offset = (contact_node.position + wisp_hitbox.position) - sprite_node.position
		_wisp_hitbox_rotation = wisp_hitbox.rotation
		_wisp_hitbox_scale = wisp_hitbox.scale
		_wisp_hitbox_shape = wisp_hitbox.shape.duplicate()
	else:
		var cfg := get_wisp_hitbox_config()
		_wisp_sprite_base_pos = Vector2(0.0, -18.0)
		_wisp_sprite_scale = cfg["sprite_scale"]
		_wisp_hitbox_offset = cfg["offset"]
		_wisp_hitbox_rotation = float(cfg["rotation"])
		_wisp_hitbox_scale = cfg["scale"]
		_wisp_hitbox_shape = cfg["shape"]


func prepare_variant() -> void:
	_capture_wisp_template()
	var wisp_hitbox := get_node_or_null(^"Contact/WispHitbox") as CollisionShape2D
	if wisp_hitbox != null:
		wisp_hitbox.disabled = true
		wisp_hitbox.visible = false
	for area: CollisionShape2D in [$Body, $Hurtbox/CollisionShape2D, $Contact/CollisionShape2D]:
		area.visible = true
	if kind == Kind.WISP:
		var wisp_shape: Shape2D = _wisp_hitbox_shape.duplicate()
		for area: CollisionShape2D in [$Body, $Hurtbox/CollisionShape2D, $Contact/CollisionShape2D]:
			area.shape = wisp_shape
			area.rotation = _wisp_hitbox_rotation
			area.scale = _wisp_hitbox_scale
		var core_pos := _wisp_sprite_base_pos + _wisp_hitbox_offset
		$Body.position = core_pos
		$Hurtbox.position = core_pos
		$Contact.position = core_pos
		return
	var size := Vector2(28, 20)
	if kind == Kind.BUBBLE:
		size = Vector2(42, 42)
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	for area: CollisionShape2D in [$Body, $Hurtbox/CollisionShape2D, $Contact/CollisionShape2D]:
		area.shape = rectangle
		area.rotation = 0.0
		area.scale = Vector2.ONE
	$Body.position = Vector2(0.0, -size.y * 0.5)
	$Hurtbox.position = $Body.position
	$Contact.position = $Body.position


func _ready() -> void:
	prepare_variant()
	super._ready()
	process_physics_priority = -1
	_origin = global_position
	_drift_anchor = _origin + Vector2(0, -42 if kind == Kind.BUBBLE else -76)
	_drift_phase = randf() * TAU
	_sprite.position = _wisp_sprite_base_pos if kind == Kind.WISP else $Body.position
	if kind == Kind.SPIDER:
		_sprite.texture = SPIDER_SHEET
		_sprite.hframes = 1
		_sprite.vframes = 1
		_sprite.scale = Vector2.ONE * 2.5
		var material := ShaderMaterial.new()
		material.shader = SPIRIT_COLOR
		material.set_shader_parameter("tint_as_flame", false)
		_sprite.material = material
		_sprite.region_enabled = true
		_sprite.region_rect = Rect2(0, 12, 12, 8)
		var bloom_control := BloomControl.new()
		bloom_control.name = "BloomControl"
		bloom_control.bloom_enabled = false
		_sprite.add_child(bloom_control)
	else:
		_sprite.texture = WISP_TEXTURE
		_sprite.hframes = 8
		_sprite.vframes = 1
		_sprite.frame = 0
		_sprite.region_enabled = false
		_sprite.scale = _wisp_sprite_scale if kind == Kind.WISP else Vector2.ONE * 1.15
		var flame_mat := ShaderMaterial.new()
		flame_mat.shader = FLAME_SHADER
		flame_mat.set_shader_parameter("use_dark_cyan", true)
		flame_mat.set_shader_parameter("outline_enabled", kind == Kind.WISP)
		if kind == Kind.BUBBLE:
			flame_mat.set_shader_parameter("dark_cyan_outer", Color(0.10, 0.48, 0.68))
			flame_mat.set_shader_parameter("dark_cyan_mid", Color(0.24, 0.78, 1.00))
			flame_mat.set_shader_parameter("dark_cyan_core", Color(0.42, 1.15, 1.38))
		flame_mat.set_shader_parameter("bloom_boost", flame_bloom_boost)
		_sprite.material = flame_mat
		if kind == Kind.WISP:
			_flame_light = AttackLight.create(
				self, wisp_light_color, wisp_light_energy, wisp_light_scale, 32.0, $Body.position
			)
		else:
			_flame_light = AttackLight.create(
				self, Color(0.28, 0.82, 1.0, 1.0), 1.8, 1.5, 32.0, $Body.position
			)
			_setup_bubble_overlay()
		_setup_fire_audio()
	if kind != Kind.SPIDER:
		remove_from_group(&"enemies")
	if kind == Kind.WISP or kind == Kind.BUBBLE:
		enable_stomp($Body)
	if kind == Kind.WISP:
		hurtbox.is_invincible = true
	if kind == Kind.BUBBLE:
		rage_reward = 0.0
		_contact.monitoring = false
		_contact.monitorable = false
		$Contact/CollisionShape2D.disabled = true
	else:
		var data := AttackData.new()
		data.is_parryable = false
		data.is_clashable = false
		_contact.owner_actor = self
		_contact.allows_melee_trade = false
		_contact.hit_confirmed.connect(_on_contact_hit)
		_contact.activate(data)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	var rate := _time_rate()
	var elapsed := delta * rate
	if is_instance_valid(_fire_audio):
		if elapsed <= 0.000001:
			_fire_audio.stream_paused = true
		else:
			_fire_audio.stream_paused = false
			_fire_audio.pitch_scale = clampf(_fire_base_pitch * rate, 0.35, 2.0)
	_age += elapsed
	if kind == Kind.WISP:
		if not _wisp_lifetime_started:
			_wisp_lifetime_started = _screen_rect().has_point(_sprite.global_position)
		if _wisp_lifetime_started:
			_wisp_visible_age += elapsed
			if _wisp_visible_age >= wisp_lifetime:
				queue_free()
				return
	if kind == Kind.SPIDER:
		_update_spider(elapsed)
	else:
		_update_drift(elapsed)
	_move_at_time_rate(rate)
	if kind == Kind.SPIDER:
		queue_redraw()
	else:
		record_stomp_motion()


func _update_spider(delta: float) -> void:
	_silk_left = maxf(0.0, _silk_left - delta)
	velocity.x = 0.0
	if not is_on_floor():
		_silk_windup_left = 0.0
		velocity.y += get_gravity().y * delta
	elif _silk_windup_left > 0.0:
		_silk_windup_left = maxf(0.0, _silk_windup_left - delta)
		if _silk_windup_left == 0.0:
			_silk_left = silk_interval if _cast_silk() else SILK_RETRY_INTERVAL
	else:
		_update_spider_intent()
	_sprite.region_rect.position.x = (int(_age * 9.0) % 3) * 13 if velocity.x != 0.0 else 0.0


func _update_spider_intent() -> void:
	var player := target_player as CharacterBody2D
	var distance_limit := spider_disengage_distance if _spider_engaged else SPIDER_NOTICE_DISTANCE
	_spider_engaged = is_instance_valid(player) and not player.is_dead \
		and global_position.distance_squared_to(player.global_position) <= distance_limit * distance_limit
	if _spider_engaged:
		var offset := player.global_position - global_position
		if _silk_left == 0.0 and _try_silk_windup(player, offset):
			return
		if absf(offset.y) <= SPIDER_CHASE_HEIGHT and _spider_sees(player.global_position):
			var direction := signf(offset.x)
			if direction != 0.0:
				_sprite.flip_h = direction < 0.0
			if absf(offset.x) > SPIDER_STANDOFF and _can_spider_walk(direction, SPIDER_CHASE_RANGE):
				velocity.x = direction * 68.0
			return

	if not _can_spider_walk(_walk_direction, SPIDER_PATROL_RANGE):
		if not _can_spider_walk(-_walk_direction, SPIDER_PATROL_RANGE):
			return
		_walk_direction *= -1.0
	velocity.x = _walk_direction * 38.0
	_sprite.flip_h = _walk_direction < 0.0


func _can_spider_walk(direction: float, max_distance: float) -> bool:
	if (global_position.x - _origin.x) * direction >= max_distance:
		return false
	if is_on_wall() and get_wall_normal().x * direction < -0.5:
		return false
	var foot := global_position + Vector2(direction * 18.0, 0)
	var ray := PhysicsRayQueryParameters2D.create(foot - Vector2(0, 3), foot + Vector2(0, 12), 1)
	return not get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func _spider_sees(player_position: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(global_position + SPIDER_MOUTH,
		player_position + SPIDER_MOUTH, 1)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func _try_silk_windup(player: CharacterBody2D, offset: Vector2) -> bool:
	var aim_x := offset.x
	if absf(offset.y) > SILK_TARGET_HEIGHT:
		# A falling target must be close to the silk when its extension finishes.
		var lead := SILK_WINDUP + SILK.EXTEND_TIME
		var predicted_y := offset.y + player.velocity.y * lead
		if offset.y > 0.0 or player.velocity.y <= 0.0 or absf(predicted_y) > SILK_TARGET_HEIGHT:
			return false
		aim_x += player.velocity.x * lead
	if is_zero_approx(aim_x):
		return false
	var direction := signf(aim_x)
	if absf(aim_x) >= absf(_find_silk_end(direction)):
		_silk_left = SILK_RETRY_INTERVAL
		return false
	_sprite.flip_h = direction < 0.0
	_silk_windup_left = SILK_WINDUP
	return true


func _find_silk_end(direction: float) -> float:
	var mouth := global_position + SPIDER_MOUTH
	var ray := PhysicsRayQueryParameters2D.create(mouth, mouth + Vector2(direction * 640, 0), 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	return 0.0 if hit.is_empty() else hit.position.x - mouth.x


func _cast_silk() -> bool:
	if not is_instance_valid(target_player) or target_player.is_dead:
		return false
	var end_x := _find_silk_end(-1.0 if _sprite.flip_h else 1.0)
	if is_zero_approx(end_x):
		return false
	var silk := SILK.new()
	silk.top_level = true
	silk.position = global_position + SPIDER_MOUTH
	silk.end_x = end_x
	silk.player = target_player
	add_child(silk)
	return true


func _update_drift(delta: float) -> void:
	var is_bubble := kind == Kind.BUBBLE
	var pace := 0.55 if is_bubble else 1.6
	var max_speed := 26.0 if is_bubble else 92.0
	var wander_radius := 24.0 if is_bubble else 60.0
	var player_bias := bubble_player_bias if is_bubble else wisp_player_bias
	var repulsion := _compute_terrain_repulsion(global_position + $Body.position)
	if is_instance_valid(target_player) and not target_player.is_dead and player_bias > 0.0:
		var player_goal := target_player.global_position + Vector2(0, -48)
		_drift_anchor = _drift_anchor.move_toward(player_goal, max_speed * player_bias * delta)
	if not repulsion.is_zero_approx():
		_drift_anchor += repulsion * (max_speed * 0.65 * delta)
	var phase_angle := _age * pace + _drift_phase
	var shift := Vector2(
		sin(phase_angle) * 0.72 + cos(phase_angle * 2.13 + 0.7) * 0.28,
		sin(phase_angle * 1.37 + 1.4) * 0.72 + cos(phase_angle * 1.79 - 0.5) * 0.28
	)
	var goal := _drift_anchor + shift * wander_radius + repulsion * (36.0 if is_bubble else 72.0)
	velocity = (goal - global_position).limit_length(max_speed)
	if is_bubble:
		_sprite.position.y = $Body.position.y + sin(_age * 8.0) * 1.5
		if _flame_light != null:
			_flame_light.position = _sprite.position
		if _bubble_overlay != null:
			_bubble_overlay.position = _sprite.position
	else:
		_sprite.position = _wisp_sprite_base_pos + Vector2(0.0, sin(_age * 8.0) * 1.5)
		if _flame_light != null:
			_flame_light.position = _sprite.position + _wisp_hitbox_offset
	_sprite.frame = int(floor(_age * flame_fps)) % 8
	if not is_bubble:
		_sprite.modulate.a = minf(1.0, (wisp_lifetime - _wisp_visible_age) / 0.4)
		if _flame_light != null:
			_flame_light.energy = wisp_light_energy * _sprite.modulate.a


func _compute_terrain_repulsion(center: Vector2) -> Vector2:
	var space := get_world_2d().direct_space_state
	var repulsion := Vector2.ZERO
	var probes := [
		[Vector2.DOWN, ground_clearance, 1.35],
		[Vector2.UP, wall_clearance, 1.0],
		[Vector2.LEFT, wall_clearance, 1.0],
		[Vector2.RIGHT, wall_clearance, 1.0],
	]
	for probe in probes:
		var dir: Vector2 = probe[0]
		var dist: float = probe[1]
		var weight: float = probe[2]
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(center, center + dir * dist, 1))
		if not hit.is_empty():
			var hit_dist := center.distance_to(hit.position)
			var strength := clampf((dist - hit_dist) / dist, 0.0, 1.0)
			repulsion -= dir * (strength * weight)
	return repulsion


func _setup_bubble_overlay() -> void:
	if _bubble_quad_texture == null:
		var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_bubble_quad_texture = ImageTexture.create_from_image(image)
	_bubble_overlay = Sprite2D.new()
	_bubble_overlay.name = "BubbleOverlay"
	_bubble_overlay.texture = _bubble_quad_texture
	_bubble_overlay.position = $Body.position
	_bubble_overlay.scale = Vector2.ONE * (bubble_diameter * 0.5)
	_bubble_overlay.z_index = 1
	var bubble_mat := ShaderMaterial.new()
	bubble_mat.shader = BUBBLE_SHADER
	bubble_mat.set_shader_parameter("distortion_px", bubble_distortion_px)
	_bubble_overlay.material = bubble_mat
	add_child(_bubble_overlay)


func take_damage(data: AttackData, attacker: Node2D) -> void:
	if state == State.DEAD or kind == Kind.WISP or data.damage <= 0:
		return
	if kind == Kind.BUBBLE and is_instance_valid(attacker) \
			and attacker.has_method(&"apply_enemy_impulse") \
			and hurtbox != null and hurtbox.last_hit_source != null \
			and hurtbox.last_hit_source.is_basic_slash:
		var direction := hurtbox.impact_direction
		if direction.is_zero_approx():
			direction = attacker.global_position.direction_to(global_position)
		attacker.apply_enemy_impulse(-direction.normalized() * 465.0)
	_reward_bubble_pop(attacker)
	show_hit_reaction(attacker, true)
	hit_received.emit(data, attacker)
	die()


func _reward_bubble_pop(actor: Node2D) -> void:
	if kind == Kind.BUBBLE and is_instance_valid(actor) and actor.has_method(&"refill_dash_and_air_jumps"):
		actor.refill_dash_and_air_jumps()


func on_stomped() -> float:
	if state != State.DEAD:
		_reward_bubble_pop(target_player)
	super.on_stomped()
	return 2.0 if kind == Kind.BUBBLE else 1.0


func die() -> void:
	_contact.deactivate()
	if is_instance_valid(_fire_audio):
		_fire_audio.stop()
	super.die()


func _setup_fire_audio() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx == null:
		return
	var vol_offset := 0.0 if kind == Kind.WISP else -1.0
	var max_dist := 260.0 if kind == Kind.WISP else 300.0
	_fire_audio = sfx.attach_ambient_loop_2d(self, &"fire_burning", $Body.position, vol_offset, max_dist, 1.8)
	if is_instance_valid(_fire_audio):
		_fire_base_pitch = _fire_audio.pitch_scale


func _on_contact_hit(_data: AttackData, _victim: Node2D, _point: Vector2) -> void:
	_contact._hit_targets.clear()


func _draw() -> void:
	if kind != Kind.SPIDER or _silk_windup_left <= 0.0:
		return
	var charge := 1.0 - _silk_windup_left / SILK_WINDUP
	var cue_center := SPIDER_MOUTH + Vector2(0, -12)
	var direction := -1.0 if _sprite.flip_h else 1.0
	var cue_length := direction * lerpf(8.0, 24.0, charge)
	var cue := PackedVector2Array([
		cue_center,
		cue_center + Vector2(cue_length * 0.5, 1.5),
		cue_center + Vector2(cue_length, 0),
	])
	draw_polyline(cue, Color(SILK.THREAD_COLOR, lerpf(0.5, 0.85, charge)), 1.0, true)
