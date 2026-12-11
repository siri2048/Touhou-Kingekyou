class_name KisumeBoss
extends EnemyBase

## Boss 琪斯美（Kisume）：一/二阶段状态机、尖刺下砸、弹墙滚动、弹力球弹射与带权刷怪。

signal phase_changed(new_phase: int)
signal action_started(action_kind: int)
signal minion_spawned(minion: Node)
signal debris_spawned(debris_nodes: Array)

enum ActionKind { NONE, SLAM, ROLL, RICOCHET }
enum BossState {
	IDLE,
	TUCK_IN,
	SLAM_RISE,
	SLAM_LOCK,
	SLAM_FALL,
	SLAM_STUCK,
	SLAM_RECOVER,
	ROLL_WINDUP,
	ROLL_ACTIVE,
	ROLL_WALL_BOUNCE,
	RICOCHET_WINDUP,
	RICOCHET_ACTIVE,
	STUNNED,
	PHASE_TRANSITION,
}
enum GlowMode { NONE, RED, WHITE }

const BARREL_TEX := preload("res://assets/characters/kisume/barrel.png")
const BARREL_ROLL_TEX := preload("res://assets/characters/kisume/barrel_roll.png")
const SPIKE_TEX := preload("res://assets/spike.png")
const DEBRIS_WAVE_SCRIPT := preload("res://enemies/kisume_debris_wave.gd")
const AFTERIMAGE := preload("res://common/afterimage.gd")
const DASH_TRAIL := preload("res://enemies/muramasa_dash_trail.gd")
const KEDAMA_SCENE := preload("res://enemies/kedama.tscn")
const RUIN_HAZARD_SCENE := preload("res://enemies/ruin_hazard.tscn")
const RUIN_FIGHTER_SCENE := preload("res://enemies/ruin_fighter.tscn")
const RUIN_SWORD_SCENE := preload("res://enemies/ruin_sword.tscn")
const TIP_GLOW_SHADER := preload("res://assets/shaders/knife_tip_glow.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/kisume_outline_unshaded.gdshader")
const TIP_POINT_TEX := preload("res://assets/vfx/meac/light_point.png")
const TIP_HALO_TEX := preload("res://assets/vfx/meac/light_point_soft.png")

const BARREL_VISUAL_OFFSET := Vector2(0.0, -28.0)
const BARREL_ROLL_FRAMES := 12
const PEEK_INTRO_FRAMES := 32
const PEEK_INTRO_FPS := 16.0
const PEEK_INTRO_DURATION := PEEK_INTRO_FRAMES / PEEK_INTRO_FPS
const PEEK_INTRO_OFFSET := Vector2(0.0, -8.0)
const SPIKE_COUNT_PER_RING := 6
const TERRAIN_MASK := 1

@export_group("Boss Core")
@export_range(0.1, 0.9, 0.05) var phase2_hp_ratio: float = 0.5
@export_range(0.2, 2.0, 0.05, "suffix:s") var phase_transition_duration: float = 0.85
@export_range(0.0, 2.0, 0.05, "suffix:s") var action_cooldown: float = 0.35
@export_range(0.0, 1.0, 0.05) var repeat_action_chance: float = 0.45
@export_range(1, 5, 1) var max_consecutive_same_action: int = 2
@export_range(0.2, 3.0, 0.1, "suffix:s") var stun_duration: float = 1.0
@export var show_boss_hp_bar: bool = true
## 32 张横排的 48×64 登场帧，桶底与原木桶贴图对齐。
@export var peek_intro_texture: Texture2D

@export_group("Tuck-In Reserve")
## 预留缩进木桶动画时长；设为 0 时直接跳过动画，仍会经过 TUCK_IN 状态槽位。
@export_range(0.0, 1.0, 0.01, "suffix:s") var tuck_in_duration: float = 0.0
@export var idle_texture: Texture2D = BARREL_TEX
@export var tuck_in_texture: Texture2D

@export_group("Arena Bounds")
## 井室边界（留空时自动沿四向地形射线探测井室壁）。
@export var arena_rect_override: Rect2 = Rect2()
@export_range(160.0, 720.0, 16.0) var max_arena_height: float = 340.0
@export_range(16.0, 64.0, 2.0) var barrel_half_extent: float = 23.0

@export_group("Action 1 - Slam (Phase 1)")
@export_range(64.0, 320.0, 8.0) var slam_hover_height: float = 176.0
@export_range(0.1, 2.0, 0.05, "suffix:s") var p1_slam_windup_time: float = 0.48
@export_range(0.05, 1.5, 0.05, "suffix:s") var p1_slam_lock_time: float = 0.18
@export_range(200.0, 2000.0, 20.0) var p1_slam_fall_speed: float = 900.0
@export_range(0.2, 3.0, 0.05, "suffix:s") var p1_slam_stuck_time: float = 1.0
@export_range(0.1, 1.5, 0.05, "suffix:s") var p1_slam_recover_time: float = 0.35
@export_range(40.0, 600.0, 10.0) var p1_slam_track_start_speed: float = 260.0
@export_range(120.0, 1400.0, 20.0) var p1_slam_track_max_speed: float = 820.0
@export_range(200.0, 5000.0, 50.0) var p1_slam_track_accel: float = 2200.0

@export_group("Action 1 - Slam (Phase 2)")
@export_range(0.1, 2.0, 0.05, "suffix:s") var p2_slam_windup_time: float = 0.32
@export_range(0.05, 1.5, 0.05, "suffix:s") var p2_slam_lock_time: float = 0.11
@export_range(200.0, 2400.0, 20.0) var p2_slam_fall_speed: float = 1180.0
@export_range(0.1, 2.0, 0.05, "suffix:s") var p2_slam_stuck_time: float = 0.60
@export_range(0.05, 1.5, 0.05, "suffix:s") var p2_slam_recover_time: float = 0.22
@export_range(60.0, 800.0, 10.0) var p2_slam_track_start_speed: float = 360.0
@export_range(160.0, 1600.0, 20.0) var p2_slam_track_max_speed: float = 1040.0
@export_range(200.0, 6000.0, 50.0) var p2_slam_track_accel: float = 3200.0
@export_range(16.0, 160.0, 4.0) var slam_track_slow_radius: float = 52.0

@export_group("Action 1 - Debris Wave")
@export_range(14.0, 64.0, 2.0) var debris_step_distance: float = 32.0
@export_range(0.02, 0.5, 0.005, "suffix:s") var p1_debris_wave_interval: float = 0.14
@export_range(0.02, 0.5, 0.005, "suffix:s") var p2_debris_wave_interval: float = 0.099
@export_range(1.0, 30.0, 0.5) var debris_max_range_tiles: float = 7.0
@export_range(1, 30, 1) var debris_reflected_damage: int = 5

@export_group("Action 2 - Barrel Roll")
@export_range(0.1, 2.0, 0.05, "suffix:s") var roll_windup_time: float = 0.45
@export_range(40.0, 400.0, 10.0) var roll_start_speed: float = 120.0
@export_range(160.0, 900.0, 10.0) var roll_max_speed: float = 460.0
@export_range(80.0, 2000.0, 20.0) var roll_acceleration: float = 420.0
@export_range(1, 6, 1) var roll_min_bounces: int = 2
@export_range(1, 8, 1) var roll_max_bounces: int = 3
@export_range(0.5, 14.0, 0.2, "suffix:s") var roll_max_duration: float = 8.0
@export_range(100.0, 600.0, 10.0) var roll_bounce_up_speed: float = 310.0
@export_range(60.0, 500.0, 10.0) var roll_bounce_horiz_speed: float = 195.0
@export_range(20.0, 250.0, 5.0) var roll_mini_hop_speed: float = 95.0

@export_group("Action 3 - Ricochet (Phase 2)")
@export_range(0.1, 2.0, 0.05, "suffix:s") var ricochet_windup_time: float = 0.40
@export_range(200.0, 1200.0, 10.0) var ricochet_speed: float = 520.0
@export_range(2, 20, 1) var ricochet_max_bounces: int = 8
@export_range(1.0, 12.0, 0.5, "suffix:s") var ricochet_max_duration: float = 5.0
@export_range(0.0, 1.0, 0.05) var p2_ricochet_from_slam_chance: float = 0.85
@export_range(0.0, 1.0, 0.05) var p2_ricochet_repeat_chance: float = 0.25

@export_group("Minion Spawning")
@export var minion_spawn_table: Array[KisumeSpawnEntry] = []
@export_range(0, 12, 1) var max_active_minions: int = 4
@export var despawn_minions_on_death: bool = true

@export_group("VFX")
@export_range(0.3, 4.0, 0.05) var glow_scale: float = 1.65
@export_range(0.3, 5.0, 0.1) var glow_energy: float = 2.0
@export_range(0.0, 4.0, 0.05) var white_glow_light_energy: float = 0.85
@export_range(0.2, 4.0, 0.05) var white_glow_light_scale: float = 0.75
@export_range(0.0, 2.0, 0.05) var spike_bloom_strength: float = 0.1
@export_range(0.0, 0.25, 0.01, "suffix:s") var spike_retract_duration: float = 0.05
@export var red_outline_color: Color = Color(1.15, 0.22, 0.18, 1.0)
@export var white_outline_color: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var idle_outline_color: Color = Color(0.85, 0.85, 0.90, 0.85)
@export_range(0.005, 0.1, 0.002, "suffix:s") var afterimage_interval: float = 0.018
@export_range(0.04, 0.5, 0.01, "suffix:s") var afterimage_lifetime: float = 0.14
@export_range(0.0, 1.0, 0.05) var afterimage_opacity: float = 0.78
@export var afterimage_color: Color = Color(1.0, 0.22, 0.20, 1.0)
@export_range(8.0, 64.0, 2.0) var slam_trail_half_width: float = 28.0
@export_range(0.5, 6.0, 0.1) var slam_trail_energy: float = 2.6
@export var slam_trail_color: Color = Color(1.0, 0.24, 0.18, 1.0)

@onready var _sprite: Sprite2D = $Sprite
@onready var _contact_hitbox: Hitbox = $ContactHitbox

var boss_phase: int = 1
var boss_state: BossState = BossState.IDLE
var current_action: ActionKind = ActionKind.NONE
var pending_action: ActionKind = ActionKind.NONE

var _state_time: float = 0.0
var _glow_time: float = 0.0
var _glow_mode: GlowMode = GlowMode.NONE
var _spike_extension: float = 0.0
var _slam_locked_x: float = 0.0
var _slam_target_y: float = 0.0
var _slam_hit_player: bool = false
var _slam_track_speed: float = 0.0
var _slam_current_vx: float = 0.0
var _roll_dir_x: float = 1.0
var _roll_distance: float = 0.0
var _roll_bounces: int = 0
var _roll_target_bounces: int = 2
var _roll_current_speed: float = 0.0
var _roll_bounce_stage: int = 0
var _roll_bounce_left_floor: bool = false
var _roll_bounce_elapsed: float = 0.0
var _roll_bounce_cooldown: float = 0.0
var _ricochet_dir: Vector2 = Vector2(0.707, -0.707)
var _ricochet_bounces: int = 0
var _ricochet_bounce_cooldown: float = 0.0
var _last_action: ActionKind = ActionKind.NONE
var _consecutive_same_action: int = 0
var _arena_rect: Rect2 = Rect2(-260.0, -300.0, 520.0, 300.0)
var _arena_initialized: bool = false

var _spikes_container: Node2D
var _spikes_bloom_control: BloomControl
var _top_spikes: Array[Sprite2D] = []
var _bottom_spikes: Array[Sprite2D] = []
var _outline: Sprite2D
var _outline_material: ShaderMaterial
var _afterimage_clock: float = 0.0
var _active_slam_trail: MeshInstance2D
var _red_glow: Node2D
var _red_glow_material: ShaderMaterial
var _white_glow: Node2D
var _white_glow_material: ShaderMaterial
var _white_glow_light: PointLight2D
var _spawned_minions: Array[Node] = []

var _hp_canvas: CanvasLayer
var _hp_fill: ColorRect
var _hp_label: Label
var _phase_label: Label
var _lock_marker: ColorRect

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	max_hp = 200
	knockback_resistance = 0.0
	rage_reward = 50.0


func _ready() -> void:
	super._ready()
	add_to_group(&"boss")
	process_physics_priority = -1
	_rng.randomize()
	_ensure_default_spawn_table()

	if _sprite.texture == null:
		_sprite.texture = idle_texture if idle_texture != null else BARREL_TEX
	_sprite.hframes = 1
	_sprite.vframes = 1
	_sprite.frame = 0

	_contact_hitbox.owner_actor = self
	_contact_hitbox.use_owner_origin = false
	_contact_hitbox.allows_melee_trade = false
	_contact_hitbox.blocked_by_terrain = false
	_contact_hitbox.deactivate()
	_contact_hitbox.hit_confirmed.connect(_on_contact_hit_confirmed)

	_setup_outline()
	_setup_spikes()
	_setup_glow_nodes()
	_setup_boss_hp_bar()
	_refresh_arena_bounds()

	_begin_idle(PEEK_INTRO_DURATION if peek_intro_texture != null else 0.25)
	if peek_intro_texture != null:
		_sprite.texture = peek_intro_texture
		_sprite.hframes = PEEK_INTRO_FRAMES
		_sprite.offset = PEEK_INTRO_OFFSET
		_sync_outline_visual()


func _exit_tree() -> void:
	_release_slam_trail()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	var time_rate := _time_rate()
	var elapsed := delta * time_rate
	if elapsed <= 0.000001:
		return
	_glow_time += elapsed
	_roll_bounce_cooldown = maxf(0.0, _roll_bounce_cooldown - elapsed)
	_ricochet_bounce_cooldown = maxf(0.0, _ricochet_bounce_cooldown - elapsed)

	if not _arena_initialized:
		_refresh_arena_bounds()

	_tick_boss_state(elapsed, time_rate)
	_step_afterimages(elapsed)
	_sync_outline_visual()
	_update_glow_visuals()
	_update_boss_hp_bar()
	queue_redraw()


func _tick_boss_state(elapsed: float, time_rate: float) -> void:
	match boss_state:
		BossState.IDLE:
			_apply_gravity(elapsed)
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * elapsed)
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			if _state_time <= 0.0:
				_start_action(_pick_next_action())
			elif peek_intro_texture != null and _sprite.texture == peek_intro_texture:
				var intro_elapsed := PEEK_INTRO_DURATION - _state_time
				_sprite.frame = clampi(int(intro_elapsed * PEEK_INTRO_FPS), 0, PEEK_INTRO_FRAMES - 1)

		BossState.TUCK_IN:
			_apply_gravity(elapsed)
			velocity.x = 0.0
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			var progress := 1.0 - clampf(_state_time / maxf(tuck_in_duration, 0.001), 0.0, 1.0)
			_update_tuck_in_visual(progress)
			if _state_time <= 0.0:
				_enter_action_after_tuck_in(pending_action)

		BossState.SLAM_RISE:
			_state_time -= elapsed
			var windup_total := _slam_windup_time()
			var progress := 1.0 - clampf(_state_time / maxf(windup_total, 0.001), 0.0, 1.0)
			_set_spikes_extension(lerpf(0.25, 1.0, smoothstep(0.0, 0.75, progress)))
			var desired_y := _slam_target_y
			var track_x := _clamped_arena_x(target_player.global_position.x) if _has_alive_player() else global_position.x
			_slam_track_speed = minf(_slam_track_max_speed(), _slam_track_speed + _slam_track_accel() * elapsed)
			var dx := track_x - global_position.x
			var dist := absf(dx)
			var proximity := smoothstep(0.0, maxf(slam_track_slow_radius, 1.0), dist)
			var desired_vx := 0.0 if dist < 0.5 else signf(dx) * _slam_track_speed * proximity
			_slam_current_vx = move_toward(_slam_current_vx, desired_vx, _slam_track_accel() * 3.2 * elapsed)
			var max_vx := dist / maxf(elapsed, 0.0001)
			var step_vx := clampf(_slam_current_vx, -max_vx, max_vx)
			var step_vy := clampf((desired_y - global_position.y) * 12.0, -780.0, 780.0)
			velocity = Vector2(step_vx, step_vy)
			_move_at_time_rate(time_rate)
			if _state_time <= 0.0:
				_begin_slam_lock()

		BossState.SLAM_LOCK:
			_state_time -= elapsed
			_set_spikes_extension(1.0)
			# 锁定已追踪到的位置并悬停蓄力抖动，不再瞬移
			velocity = Vector2.ZERO
			_move_at_time_rate(time_rate)
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(sin(_glow_time * 55.0) * 2.0, -3.0)
			if _state_time <= 0.0:
				_begin_slam_fall()

		BossState.SLAM_FALL:
			_state_time += elapsed
			_set_spikes_extension(1.0)
			velocity = Vector2(0.0, _slam_fall_speed())
			_move_at_time_rate(time_rate)
			if is_on_floor() or _state_time >= 1.5:
				_on_slam_landed()

		BossState.SLAM_STUCK:
			_apply_gravity(elapsed)
			velocity.x = 0.0
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			_step_spike_retract(elapsed)
			var total := _slam_stuck_time()
			var wobble := sin(_glow_time * 32.0) * (1.0 - clampf(1.0 - _state_time / maxf(total, 0.001), 0.0, 1.0))
			_sprite.rotation = wobble * 0.16
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(wobble * 2.5, 4.0)
			if _state_time <= 0.0:
				_sprite.rotation = 0.0
				_sprite.position = BARREL_VISUAL_OFFSET
				_set_spikes_extension(0.0)
				_begin_idle(action_cooldown)

		BossState.SLAM_RECOVER:
			_apply_gravity(elapsed)
			velocity.x = 0.0
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			_step_spike_retract(elapsed)
			if _state_time <= 0.0:
				_set_spikes_extension(0.0)
				_begin_idle(action_cooldown)

		BossState.ROLL_WINDUP:
			_apply_gravity(elapsed)
			velocity.x = 0.0
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(-_roll_dir_x * 2.0, 0.0)
			if _state_time <= 0.0:
				_begin_roll_active()

		BossState.ROLL_ACTIVE:
			_state_time += elapsed
			_apply_gravity(elapsed)
			_roll_current_speed = minf(roll_max_speed, _roll_current_speed + roll_acceleration * elapsed)
			velocity.x = _roll_dir_x * _roll_current_speed
			var before_x := global_position.x
			_move_at_time_rate(time_rate)
			_advance_roll_sprite(global_position.x - before_x, _roll_dir_x)
			if is_on_wall() and _roll_bounce_cooldown <= 0.0:
				var wall_n := get_wall_normal()
				if absf(wall_n.x) > 0.2 and signf(wall_n.x) != signf(_roll_dir_x):
					_on_roll_wall_bounce(signf(wall_n.x))
					return
			if _state_time >= roll_max_duration:
				_end_roll_naturally()

		BossState.ROLL_WALL_BOUNCE:
			_state_time += elapsed
			_roll_bounce_elapsed += elapsed
			_apply_gravity(elapsed)
			var horiz_mult := 0.85 if _roll_bounce_stage == 1 else 1.0
			velocity.x = _roll_dir_x * roll_bounce_horiz_speed * horiz_mult
			var before_x := global_position.x
			_move_at_time_rate(time_rate)
			_advance_roll_sprite(global_position.x - before_x, _roll_dir_x)
			if is_on_wall() and _roll_bounce_cooldown <= 0.0:
				var wall_n := get_wall_normal()
				if absf(wall_n.x) > 0.2 and signf(wall_n.x) != signf(_roll_dir_x):
					_roll_dir_x = signf(wall_n.x)
					_roll_bounce_cooldown = 0.08
					_contact_hitbox.impact_direction = Vector2(_roll_dir_x, -0.25).normalized()
			if not is_on_floor():
				_roll_bounce_left_floor = true
			if _roll_bounces >= _roll_target_bounces:
				if (_roll_bounce_left_floor or _roll_bounce_elapsed >= 0.05) and (velocity.y >= -40.0 or _roll_bounce_elapsed >= 0.18):
					_finish_roll_in_air()
					return
			elif _roll_bounce_stage == 0:
				if is_on_floor() and (_roll_bounce_left_floor or _roll_bounce_elapsed >= 0.08):
					_roll_bounce_stage = 1
					_roll_bounce_left_floor = false
					_roll_bounce_elapsed = 0.0
					velocity.y = -roll_mini_hop_speed
			else:
				if is_on_floor() and (_roll_bounce_left_floor or _roll_bounce_elapsed >= 0.05):
					boss_state = BossState.ROLL_ACTIVE
					_roll_current_speed = maxf(roll_start_speed, roll_bounce_horiz_speed * 0.85)
					_contact_hitbox._hit_targets.clear()
			if _state_time >= roll_max_duration:
				_end_roll_naturally()

		BossState.RICOCHET_WINDUP:
			_state_time -= elapsed
			var target_lift_y := _arena_floor_y() - 24.0
			velocity = Vector2(0.0, clampf((target_lift_y - global_position.y) * 8.0, -240.0, 240.0))
			_move_at_time_rate(time_rate)
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(sin(_glow_time * 48.0) * 1.5, cos(_glow_time * 48.0) * 1.5)
			if _state_time <= 0.0:
				_begin_ricochet_active()

		BossState.RICOCHET_ACTIVE:
			_state_time += elapsed
			_step_ricochet_motion(elapsed)
			if _ricochet_bounces >= ricochet_max_bounces or _state_time >= ricochet_max_duration:
				_end_ricochet_naturally()

		BossState.STUNNED:
			_apply_gravity(elapsed)
			velocity.x = move_toward(velocity.x, 0.0, 1100.0 * elapsed)
			_move_at_time_rate(time_rate)
			stagger_time_left = maxf(0.0, stagger_time_left - elapsed)
			_sprite.rotation = sin(_glow_time * 24.0) * 0.1
			if stagger_time_left <= 0.0:
				state = State.IDLE
				_sprite.rotation = 0.0
				_begin_idle(action_cooldown)

		BossState.PHASE_TRANSITION:
			_apply_gravity(elapsed)
			velocity.x = 0.0
			_move_at_time_rate(time_rate)
			_state_time -= elapsed
			_sprite.position = BARREL_VISUAL_OFFSET + Vector2(sin(_glow_time * 64.0) * 3.0, 0.0)
			if _state_time <= 0.0:
				hurtbox.is_invincible = false
				_sprite.position = BARREL_VISUAL_OFFSET
				_start_action(ActionKind.SLAM)


func _begin_idle(wait_time: float) -> void:
	boss_state = BossState.IDLE
	current_action = ActionKind.NONE
	_state_time = wait_time
	_contact_hitbox.deactivate()
	_set_glow_mode(GlowMode.NONE)
	if spike_retract_duration <= 0.001:
		_set_spikes_extension(0.0)
	_use_barrel_idle_sprite()


func _pick_next_action() -> ActionKind:
	var pool: Array[ActionKind]
	if boss_phase == 1:
		pool = [ActionKind.SLAM, ActionKind.ROLL]
	else:
		pool = [ActionKind.SLAM, ActionKind.RICOCHET]
	if _last_action == ActionKind.NONE or not (_last_action in pool):
		return ActionKind.SLAM
	var other: ActionKind = pool[1] if _last_action == pool[0] else pool[0]
	if _consecutive_same_action >= max_consecutive_same_action:
		return other
	if boss_phase == 2:
		if _last_action == ActionKind.RICOCHET:
			return ActionKind.RICOCHET if _rng.randf() < p2_ricochet_repeat_chance else ActionKind.SLAM
		return ActionKind.RICOCHET if _rng.randf() < p2_ricochet_from_slam_chance else ActionKind.SLAM
	if _rng.randf() < repeat_action_chance:
		return _last_action
	return other


func _start_action(kind: ActionKind) -> void:
	_refresh_arena_bounds()
	if kind == _last_action:
		_consecutive_same_action += 1
	else:
		_last_action = kind
		_consecutive_same_action = 1
	current_action = kind
	pending_action = kind
	action_started.emit(kind)

	if tuck_in_duration > 0.0:
		boss_state = BossState.TUCK_IN
		_state_time = tuck_in_duration
		_contact_hitbox.deactivate()
		_update_tuck_in_visual(0.0)
		return
	_enter_action_after_tuck_in(kind)


func _enter_action_after_tuck_in(kind: ActionKind) -> void:
	_use_barrel_idle_sprite()
	match kind:
		ActionKind.SLAM:
			_begin_slam_rise()
		ActionKind.ROLL:
			_begin_roll_windup()
		ActionKind.RICOCHET:
			_begin_ricochet_windup()


func _update_tuck_in_visual(_progress: float) -> void:
	if tuck_in_texture != null:
		_sprite.texture = tuck_in_texture
		_sprite.hframes = 1
		_sprite.vframes = 1
		_sprite.frame = 0
		_sprite.offset = Vector2.ZERO
	else:
		_use_barrel_idle_sprite()


func _begin_slam_rise() -> void:
	boss_state = BossState.SLAM_RISE
	_state_time = _slam_windup_time()
	_slam_hit_player = false
	_slam_track_speed = _slam_track_start_speed()
	_slam_current_vx = 0.0
	_afterimage_clock = 0.0
	_contact_hitbox.deactivate()
	_set_glow_mode(GlowMode.RED)
	_set_spikes_extension(0.25)
	var floor_y := _arena_floor_y()
	var min_ceiling_y := _arena_rect.position.y + barrel_half_extent + 24.0
	_slam_target_y = maxf(min_ceiling_y, floor_y - slam_hover_height)


func _begin_slam_lock() -> void:
	boss_state = BossState.SLAM_LOCK
	_state_time = _slam_lock_time()
	_slam_current_vx = 0.0
	_slam_locked_x = _clamped_arena_x(global_position.x)


func _begin_slam_fall() -> void:
	boss_state = BossState.SLAM_FALL
	_state_time = 0.0
	_afterimage_clock = 0.0
	_sprite.position = BARREL_VISUAL_OFFSET
	var data := AttackData.new()
	data.damage = 10
	data.is_parryable = false
	data.is_clashable = false
	data.knockback = Vector2(180.0, -140.0)
	_contact_hitbox.attack_direction = Vector2.DOWN
	_contact_hitbox.impact_direction = Vector2.DOWN
	_contact_hitbox.activate(data)
	_spawn_slam_trail()


func _on_slam_landed() -> void:
	# 保证落地帧精确结算一次重叠伤害后再关闭判定。
	if _contact_hitbox.active:
		_contact_hitbox._physics_process(0.0)
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_set_glow_mode(GlowMode.NONE)
	if spike_retract_duration <= 0.001:
		_set_spikes_extension(0.0)
	velocity = Vector2.ZERO
	_spawn_slam_debris()

	var juice := get_node_or_null("/root/Juice")
	if juice != null:
		juice.shake(3.8, 0.16, Vector2.DOWN)

	if not _slam_hit_player:
		boss_state = BossState.SLAM_STUCK
		_state_time = _slam_stuck_time()
	else:
		boss_state = BossState.SLAM_RECOVER
		_state_time = _slam_recover_time()


func _spawn_slam_debris() -> void:
	var parent_node := _spawn_parent()
	if parent_node == null:
		return
	var wave_interval := p2_debris_wave_interval if boss_phase >= 2 else p1_debris_wave_interval
	var floor_y := _arena_floor_y()
	var spawned: Array = []
	for dir in [-1.0, 1.0]:
		var wave := Node2D.new()
		wave.set_script(DEBRIS_WAVE_SCRIPT)
		wave.direction = dir
		wave.source_boss = self
		wave.arena_rect = _arena_rect
		wave.origin_x = global_position.x
		wave.max_travel_distance = debris_max_range_tiles * 32.0
		wave.step_distance = debris_step_distance
		wave.step_interval = wave_interval
		wave.reflected_damage = debris_reflected_damage
		var world_pos := Vector2(global_position.x + dir * debris_step_distance, floor_y)
		wave.position = parent_node.to_local(world_pos) if parent_node is Node2D else world_pos
		parent_node.add_child(wave)
		spawned.append(wave)
	debris_spawned.emit(spawned)


func _begin_roll_windup() -> void:
	boss_state = BossState.ROLL_WINDUP
	_state_time = roll_windup_time
	_roll_bounces = 0
	var lo := mini(roll_min_bounces, roll_max_bounces)
	var hi := maxi(roll_min_bounces, roll_max_bounces)
	_roll_target_bounces = _rng.randi_range(lo, hi)
	_roll_current_speed = roll_start_speed
	_roll_distance = 0.0
	_roll_bounce_cooldown = 0.0
	_roll_dir_x = _resolve_sakuya_attack_dir_x()
	_contact_hitbox.deactivate()
	_set_spikes_extension(0.0)
	_set_glow_mode(GlowMode.WHITE)


func _begin_roll_active() -> void:
	boss_state = BossState.ROLL_ACTIVE
	_state_time = 0.0
	_roll_current_speed = roll_start_speed
	_afterimage_clock = 0.0
	_set_glow_mode(GlowMode.WHITE)
	_use_barrel_roll_sprite()
	var data := AttackData.new()
	data.damage = 10
	data.is_parryable = true
	data.is_clashable = false
	data.knockback = Vector2(210.0, -130.0)
	# attack_direction 置零，保证玩家面向任意一侧在碰撞瞬间都能完美弹反。
	_contact_hitbox.attack_direction = Vector2.ZERO
	_contact_hitbox.impact_direction = Vector2(_roll_dir_x, -0.15).normalized()
	_contact_hitbox.activate(data)


func _on_roll_wall_bounce(new_dir_x: float) -> void:
	_roll_dir_x = new_dir_x
	_roll_bounces += 1
	_roll_bounce_cooldown = 0.08
	_roll_bounce_stage = 0
	_roll_bounce_left_floor = false
	_roll_bounce_elapsed = 0.0
	boss_state = BossState.ROLL_WALL_BOUNCE
	velocity = Vector2(_roll_dir_x * roll_bounce_horiz_speed, -roll_bounce_up_speed)
	_contact_hitbox._hit_targets.clear()
	_contact_hitbox.impact_direction = Vector2(_roll_dir_x, -0.25).normalized()
	var juice := get_node_or_null("/root/Juice")
	if juice != null:
		juice.shake(2.6, 0.12, Vector2(_roll_dir_x, 0.0))
	# 撞墙反弹后在另一侧刷新随机小怪（撞右墙向左弹 -> new_dir_x < 0，则在左侧刷新）。
	spawn_random_minion(new_dir_x)


func _finish_roll_in_air() -> void:
	_contact_hitbox.deactivate()
	_set_glow_mode(GlowMode.NONE)
	_use_barrel_idle_sprite()
	_start_action(_pick_next_action())


func _end_roll_naturally() -> void:
	_contact_hitbox.deactivate()
	_set_glow_mode(GlowMode.NONE)
	velocity.x = 0.0
	_use_barrel_idle_sprite()
	_begin_idle(action_cooldown)


func _begin_ricochet_windup() -> void:
	boss_state = BossState.RICOCHET_WINDUP
	_state_time = ricochet_windup_time
	_ricochet_bounces = 0
	_roll_distance = 0.0
	_ricochet_bounce_cooldown = 0.0
	var horiz := -1.0 if _rng.randf() < 0.5 else 1.0
	var angle := _rng.randf_range(0.49, 0.91) # ~28° ~ 52° 斜向初角
	_ricochet_dir = Vector2(horiz * cos(angle), -sin(angle)).normalized()
	_contact_hitbox.deactivate()
	_set_spikes_extension(0.0)
	_set_glow_mode(GlowMode.WHITE)
	# 二阶段动作3启动时左右两侧同时刷新随机小怪。
	spawn_random_minion(-1.0)
	spawn_random_minion(1.0)


func _begin_ricochet_active() -> void:
	boss_state = BossState.RICOCHET_ACTIVE
	_state_time = 0.0
	_afterimage_clock = 0.0
	_use_barrel_roll_sprite()
	var data := AttackData.new()
	data.damage = 10
	data.is_parryable = true
	data.is_clashable = false
	data.knockback = Vector2(220.0, -140.0)
	_contact_hitbox.attack_direction = Vector2.ZERO
	_contact_hitbox.impact_direction = _ricochet_dir
	_contact_hitbox.activate(data)


func _step_ricochet_motion(elapsed: float) -> void:
	var remaining := _ricochet_dir * (ricochet_speed * elapsed)
	var bounced := false
	for _step in range(3):
		if remaining.length_squared() < 0.0001:
			break
		var collision := move_and_collide(remaining)
		if collision != null:
			var normal := collision.get_normal()
			var reflected := _ricochet_dir.bounce(normal)
			_ricochet_dir = _clamp_diagonal_dir(reflected)
			remaining = _ricochet_dir * collision.get_remainder().length()
			bounced = true
		else:
			# 兼顾未放置实体天花板时的井室虚拟顶壁边界反弹
			var top_limit := _arena_rect.position.y + barrel_half_extent * 2.0
			if global_position.y < top_limit and _ricochet_dir.y < 0.0:
				global_position.y = top_limit
				_ricochet_dir = _clamp_diagonal_dir(Vector2(_ricochet_dir.x, absf(_ricochet_dir.y)))
				bounced = true
			break

	_advance_roll_sprite(ricochet_speed * elapsed * signf(_ricochet_dir.x), signf(_ricochet_dir.x))
	if bounced and _ricochet_bounce_cooldown <= 0.0:
		_ricochet_bounces += 1
		_ricochet_bounce_cooldown = 0.04
		_contact_hitbox._hit_targets.clear()
		_contact_hitbox.impact_direction = _ricochet_dir
		var juice := get_node_or_null("/root/Juice")
		if juice != null:
			juice.shake(2.4, 0.10, _ricochet_dir)


func _clamp_diagonal_dir(dir: Vector2) -> Vector2:
	var norm := dir.normalized()
	if norm.is_zero_approx():
		norm = Vector2(0.707, -0.707)
	var sx := 1.0 if norm.x >= 0.0 else -1.0
	var sy := 1.0 if norm.y >= 0.0 else -1.0
	var ax := maxf(absf(norm.x), 0.35)
	var ay := maxf(absf(norm.y), 0.35)
	return Vector2(sx * ax, sy * ay).normalized()


func _end_ricochet_naturally() -> void:
	_contact_hitbox.deactivate()
	_set_glow_mode(GlowMode.NONE)
	velocity = Vector2.ZERO
	_use_barrel_idle_sprite()
	_begin_idle(action_cooldown)


func _resolve_sakuya_attack_dir_x() -> float:
	if is_instance_valid(target_player):
		var basic := target_player.get_node_or_null(^"BasicAttack")
		if basic != null and (basic.is_attacking or basic.is_winding_up() or basic.is_recovering()):
			var atk_dir: Vector2 = basic.attack_direction
			if not is_zero_approx(atk_dir.x):
				return signf(atk_dir.x)
		var player_sprite := target_player.get_node_or_null(^"Sprite") as Sprite2D
		if player_sprite != null:
			# player/player.gd 约定：Sprite.flip_h == true 表示朝右
			return 1.0 if player_sprite.flip_h else -1.0
	return -1.0 if global_position.x > _arena_rect.get_center().x else 1.0


func phase2_hp_threshold() -> int:
	return maxi(1, int(ceil(float(max_hp) * phase2_hp_ratio)))


func take_damage(attack_data: AttackData, attacker: Node2D) -> void:
	if state == State.DEAD or boss_state == BossState.PHASE_TRANSITION:
		return
	var damage := attack_data.damage
	if state == State.STAGGERED:
		damage = roundi(damage * 1.5)

	var threshold := phase2_hp_threshold()
	if boss_phase == 1 and current_hp - damage <= threshold:
		# 一阶段在 50% 血量强制锁血并进入二阶段。
		current_hp = threshold
		show_hit_reaction(attacker, false)
		hit_received.emit(attack_data, attacker)
		_enter_phase_two()
		return

	current_hp = maxi(0, current_hp - damage)
	show_hit_reaction(attacker, current_hp <= 0)
	hit_received.emit(attack_data, attacker)
	if current_hp <= 0:
		die()


func _enter_phase_two() -> void:
	boss_phase = 2
	boss_state = BossState.PHASE_TRANSITION
	current_action = ActionKind.NONE
	state = State.IDLE
	stagger_time_left = 0.0
	_state_time = phase_transition_duration
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_set_glow_mode(GlowMode.NONE)
	if spike_retract_duration <= 0.001:
		_set_spikes_extension(0.0)
	_use_barrel_idle_sprite()
	_sprite.rotation = 0.0
	velocity = Vector2.ZERO
	hurtbox.is_invincible = true
	_last_action = ActionKind.NONE
	_consecutive_same_action = 0

	var juice := get_node_or_null("/root/Juice")
	if juice != null:
		juice.shake(4.5, 0.25)

	phase_changed.emit(2)


func on_parried(_parrier: Node2D) -> void:
	if state == State.DEAD or boss_state == BossState.PHASE_TRANSITION:
		return
	if boss_state != BossState.ROLL_ACTIVE and boss_state != BossState.ROLL_WALL_BOUNCE \
			and boss_state != BossState.RICOCHET_ACTIVE:
		return
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_set_glow_mode(GlowMode.NONE)
	if spike_retract_duration <= 0.001:
		_set_spikes_extension(0.0)
	_use_barrel_idle_sprite()
	_sprite.rotation = 0.0
	velocity = Vector2.ZERO
	state = State.STAGGERED
	stagger_time_left = stun_duration
	boss_state = BossState.STUNNED
	queue_redraw()


func _on_contact_hit_confirmed(_data: AttackData, target: Node2D, _hit_pos: Vector2) -> void:
	if target == target_player and boss_state == BossState.SLAM_FALL:
		_slam_hit_player = true
	# 持续运动招式（滚动/弹射）允许反弹或跨帧后再次判定（玩家自有 0.2s 受击保护）。
	if boss_state == BossState.ROLL_ACTIVE or boss_state == BossState.ROLL_WALL_BOUNCE \
			or boss_state == BossState.RICOCHET_ACTIVE:
		_contact_hitbox._hit_targets.clear()


func die() -> void:
	_contact_hitbox.deactivate()
	_release_slam_trail()
	_set_glow_mode(GlowMode.NONE)
	if spike_retract_duration <= 0.001:
		_set_spikes_extension(0.0)
	if despawn_minions_on_death:
		for minion in _spawned_minions:
			if is_instance_valid(minion):
				minion.queue_free()
		_spawned_minions.clear()
	if is_instance_valid(_hp_canvas):
		_hp_canvas.queue_free()
	super.die()


func _ensure_default_spawn_table() -> void:
	if not minion_spawn_table.is_empty():
		return
	var defaults := [
		[KisumeSpawnEntry.MinionKind.KEDAMA_WHITE, 3.0],
		[KisumeSpawnEntry.MinionKind.KEDAMA_ROLLING, 2.5],
		[KisumeSpawnEntry.MinionKind.RUIN_SKELETON, 2.0],
		[KisumeSpawnEntry.MinionKind.RUIN_BUBBLE, 1.5],
		[KisumeSpawnEntry.MinionKind.KEDAMA_SPIKED, 1.0],
	]
	for spec in defaults:
		var entry := KisumeSpawnEntry.new()
		entry.kind = spec[0]
		entry.weight = spec[1]
		minion_spawn_table.append(entry)


func pick_weighted_spawn_entry() -> KisumeSpawnEntry:
	var total_weight := 0.0
	for entry in minion_spawn_table:
		if entry != null and entry.weight > 0.0:
			total_weight += entry.weight
	if total_weight <= 0.0:
		return null
	var roll := _rng.randf() * total_weight
	var acc := 0.0
	for entry in minion_spawn_table:
		if entry == null or entry.weight <= 0.0:
			continue
		acc += entry.weight
		if roll <= acc:
			return entry
	return minion_spawn_table[minion_spawn_table.size() - 1]


func spawn_random_minion(side: float) -> Node:
	_prune_spawned_minions()
	if _spawned_minions.size() >= max_active_minions:
		return null
	var entry := pick_weighted_spawn_entry()
	if entry == null:
		return null
	var minion := _instantiate_minion(entry)
	if minion == null:
		return null
	var spawn_pos := _find_minion_spawn_position(side)
	var parent_node := _spawn_parent()
	if parent_node == null:
		minion.free()
		return null
	minion.position = parent_node.to_local(spawn_pos) if parent_node is Node2D else spawn_pos
	parent_node.add_child(minion)
	_spawned_minions.append(minion)
	minion_spawned.emit(minion)
	return minion


func _instantiate_minion(entry: KisumeSpawnEntry) -> Node2D:
	match entry.kind:
		KisumeSpawnEntry.MinionKind.KEDAMA_WHITE:
			var k := KEDAMA_SCENE.instantiate() as Kedama
			k.kind = Kedama.Kind.WHITE
			return k
		KisumeSpawnEntry.MinionKind.KEDAMA_SPIKED:
			var k := KEDAMA_SCENE.instantiate() as Kedama
			k.kind = Kedama.Kind.SPIKED
			return k
		KisumeSpawnEntry.MinionKind.KEDAMA_RED:
			var k := KEDAMA_SCENE.instantiate() as Kedama
			k.kind = Kedama.Kind.RED
			return k
		KisumeSpawnEntry.MinionKind.KEDAMA_ROLLING:
			var k := KEDAMA_SCENE.instantiate() as Kedama
			k.kind = Kedama.Kind.ROLLING
			return k
		KisumeSpawnEntry.MinionKind.RUIN_SPIDER:
			var h := RUIN_HAZARD_SCENE.instantiate()
			h.kind = 0
			h.prepare_variant()
			return h
		KisumeSpawnEntry.MinionKind.RUIN_WISP:
			var h := RUIN_HAZARD_SCENE.instantiate()
			h.kind = 1
			h.prepare_variant()
			return h
		KisumeSpawnEntry.MinionKind.RUIN_BUBBLE:
			var h := RUIN_HAZARD_SCENE.instantiate()
			h.kind = 2
			h.prepare_variant()
			return h
		KisumeSpawnEntry.MinionKind.RUIN_SKELETON:
			var f := RUIN_FIGHTER_SCENE.instantiate()
			f.kind = 0
			f.prepare_variant()
			return f
		KisumeSpawnEntry.MinionKind.RUIN_SHIELD:
			var f := RUIN_FIGHTER_SCENE.instantiate()
			f.kind = 1
			f.prepare_variant()
			return f
		KisumeSpawnEntry.MinionKind.RUIN_SWORD:
			return RUIN_SWORD_SCENE.instantiate() as Node2D
		KisumeSpawnEntry.MinionKind.RUIN_FAIRY:
			var f := RUIN_FIGHTER_SCENE.instantiate()
			f.kind = 2
			f.prepare_variant()
			return f
		KisumeSpawnEntry.MinionKind.CUSTOM_SCENE:
			if entry.custom_scene != null:
				return entry.custom_scene.instantiate() as Node2D
	return null


func _find_minion_spawn_position(side: float) -> Vector2:
	_refresh_arena_bounds()
	var side_sign := -1.0 if side < 0.0 else 1.0
	var left_edge := _arena_rect.position.x + 36.0
	var right_edge := _arena_rect.end.x - 36.0
	var candidate_xs := [
		clampf(left_edge if side_sign < 0.0 else right_edge, left_edge, right_edge),
		clampf(left_edge + 32.0 if side_sign < 0.0 else right_edge - 32.0, left_edge, right_edge),
		clampf(left_edge + 68.0 if side_sign < 0.0 else right_edge - 68.0, left_edge, right_edge),
	]
	var chosen_x: float = candidate_xs[0]
	if _has_alive_player():
		for x in candidate_xs:
			if absf(x - target_player.global_position.x) >= 48.0:
				chosen_x = x
				break

	var floor_y := _arena_floor_y()
	var space := get_world_2d().direct_space_state
	if space != null:
		var probe_start := Vector2(chosen_x, _arena_rect.get_center().y)
		var ray := PhysicsRayQueryParameters2D.create(probe_start, Vector2(chosen_x, floor_y + 64.0), TERRAIN_MASK)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			floor_y = hit.position.y
	return Vector2(chosen_x, floor_y - 1.0)


func _prune_spawned_minions() -> void:
	var alive: Array[Node] = []
	for minion in _spawned_minions:
		if is_instance_valid(minion) and not minion.is_queued_for_deletion():
			if "state" in minion and int(minion.get("state")) == State.DEAD:
				continue
			alive.append(minion)
	_spawned_minions = alive


func active_minion_count() -> int:
	_prune_spawned_minions()
	return _spawned_minions.size()


func _refresh_arena_bounds() -> void:
	if arena_rect_override.size.x > 0.0 and arena_rect_override.size.y > 0.0:
		_arena_rect = arena_rect_override
		_arena_initialized = true
		return
	var space := get_world_2d().direct_space_state
	if space == null:
		return
	var probe := global_position + Vector2(0.0, -24.0)
	var left_x := probe.x - 280.0
	var right_x := probe.x + 280.0
	var bottom_y := global_position.y
	var top_y := global_position.y - max_arena_height

	var hit_left := space.intersect_ray(PhysicsRayQueryParameters2D.create(probe, probe + Vector2.LEFT * 900.0, TERRAIN_MASK))
	if not hit_left.is_empty():
		left_x = hit_left.position.x
	var hit_right := space.intersect_ray(PhysicsRayQueryParameters2D.create(probe, probe + Vector2.RIGHT * 900.0, TERRAIN_MASK))
	if not hit_right.is_empty():
		right_x = hit_right.position.x
	var hit_down := space.intersect_ray(PhysicsRayQueryParameters2D.create(probe, probe + Vector2.DOWN * 600.0, TERRAIN_MASK))
	if not hit_down.is_empty():
		bottom_y = hit_down.position.y
	var hit_up := space.intersect_ray(PhysicsRayQueryParameters2D.create(probe, probe + Vector2.UP * max_arena_height, TERRAIN_MASK))
	if not hit_up.is_empty():
		top_y = maxf(top_y, hit_up.position.y)

	_arena_rect = Rect2(left_x, top_y, maxf(64.0, right_x - left_x), maxf(120.0, bottom_y - top_y))
	_arena_initialized = true


func _arena_floor_y() -> float:
	return _arena_rect.end.y


func _clamped_arena_x(x: float) -> float:
	return clampf(x, _arena_rect.position.x + barrel_half_extent + 4.0, _arena_rect.end.x - barrel_half_extent - 4.0)


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta


func _has_alive_player() -> bool:
	return is_instance_valid(target_player) and (not "is_dead" in target_player or not target_player.is_dead)


func _spawn_parent() -> Node:
	if get_parent() != null:
		return get_parent()
	return get_tree().current_scene


func _slam_windup_time() -> float:
	return p2_slam_windup_time if boss_phase >= 2 else p1_slam_windup_time


func _slam_lock_time() -> float:
	return p2_slam_lock_time if boss_phase >= 2 else p1_slam_lock_time


func _slam_fall_speed() -> float:
	return p2_slam_fall_speed if boss_phase >= 2 else p1_slam_fall_speed


func _slam_stuck_time() -> float:
	return p2_slam_stuck_time if boss_phase >= 2 else p1_slam_stuck_time


func _slam_recover_time() -> float:
	return p2_slam_recover_time if boss_phase >= 2 else p1_slam_recover_time


func _slam_track_start_speed() -> float:
	return p2_slam_track_start_speed if boss_phase >= 2 else p1_slam_track_start_speed


func _slam_track_max_speed() -> float:
	return p2_slam_track_max_speed if boss_phase >= 2 else p1_slam_track_max_speed


func _slam_track_accel() -> float:
	return p2_slam_track_accel if boss_phase >= 2 else p1_slam_track_accel


func _setup_outline() -> void:
	var outline := Sprite2D.new()
	outline.name = "Outline"
	outline.texture = _sprite.texture
	outline.hframes = _sprite.hframes
	outline.vframes = _sprite.vframes
	outline.frame = _sprite.frame
	outline.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	outline.show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	mat.set_shader_parameter(&"outline_color", idle_outline_color)
	mat.set_shader_parameter(&"outline_width", 1.0)
	mat.set_shader_parameter(&"use_8_way", true)
	mat.set_shader_parameter(&"hframes", maxi(_sprite.hframes, 1))
	mat.set_shader_parameter(&"frame_index", _sprite.frame)
	outline.material = mat
	_outline = outline
	_outline_material = mat
	_sprite.add_child(outline)


func _sync_outline_visual() -> void:
	if _outline == null or _outline_material == null:
		return
	if _outline.texture != _sprite.texture:
		_outline.texture = _sprite.texture
	if _outline.hframes != _sprite.hframes:
		_outline.hframes = _sprite.hframes
	if _outline.vframes != _sprite.vframes:
		_outline.vframes = _sprite.vframes
	_outline.frame = _sprite.frame
	_outline.offset = _sprite.offset
	_outline.flip_h = _sprite.flip_h
	_outline.flip_v = _sprite.flip_v
	_outline_material.set_shader_parameter(&"hframes", maxi(_sprite.hframes, 1))
	_outline_material.set_shader_parameter(&"frame_index", _sprite.frame)
	var col := idle_outline_color
	if _glow_mode == GlowMode.RED or boss_state == BossState.SLAM_RISE \
			or boss_state == BossState.SLAM_LOCK or boss_state == BossState.SLAM_FALL:
		col = red_outline_color
	elif _glow_mode == GlowMode.WHITE or boss_state == BossState.ROLL_WINDUP \
			or boss_state == BossState.ROLL_ACTIVE or boss_state == BossState.ROLL_WALL_BOUNCE \
			or boss_state == BossState.RICOCHET_WINDUP or boss_state == BossState.RICOCHET_ACTIVE:
		col = white_outline_color
	_outline_material.set_shader_parameter(&"outline_color", col)


func _step_afterimages(delta: float) -> void:
	var moving_fast := boss_state == BossState.SLAM_RISE \
		or boss_state == BossState.SLAM_FALL \
		or boss_state == BossState.ROLL_ACTIVE \
		or boss_state == BossState.ROLL_WALL_BOUNCE \
		or boss_state == BossState.RICOCHET_ACTIVE
	if not moving_fast:
		_afterimage_clock = 0.0
		return
	_afterimage_clock -= delta
	while _afterimage_clock <= 0.0:
		_afterimage_clock += maxf(afterimage_interval, 0.005)
		_spawn_afterimage()


func _spawn_afterimage() -> void:
	var parent := _spawn_parent()
	if parent == null or _sprite.texture == null:
		return
	var ghost := AFTERIMAGE.new()
	ghost.texture = _sprite.texture
	ghost.hframes = _sprite.hframes
	ghost.vframes = _sprite.vframes
	ghost.frame = _sprite.frame
	ghost.offset = _sprite.offset
	ghost.centered = _sprite.centered
	ghost.flip_h = _sprite.flip_h
	ghost.flip_v = _sprite.flip_v
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.tint = afterimage_color
	ghost.lifetime = afterimage_lifetime
	ghost.initial_opacity = afterimage_opacity
	ghost.z_as_relative = false
	ghost.z_index = z_index - 1
	parent.add_child(ghost)
	ghost.global_transform = Transform2D(_sprite.global_rotation, _sprite.global_scale, 0.0, _sprite.global_position)


func _build_slam_trail_palette() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.13, 0.35, 0.65, 0.88, 1.0])
	var c := slam_trail_color
	g.colors = PackedColorArray([
		Color(c.r * 0.15, c.g * 0.05, c.b * 0.05, 0.0),
		Color(c.r * 0.48, c.g * 0.12, c.b * 0.10, 0.18),
		Color(c.r * 0.85, c.g * 0.28, c.b * 0.22, 0.42),
		Color(c.r, c.g * 0.55, c.b * 0.45, 0.72),
		Color(1.0, 0.75, 0.68, 0.92),
		Color(1.0, 0.96, 0.94, 1.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 128
	tex.height = 3
	return tex


func _spawn_slam_trail() -> void:
	_release_slam_trail()
	var parent := _spawn_parent()
	if parent == null:
		return
	var trail := DASH_TRAIL.new()
	trail.follow_node = self
	trail.follow_offset = BARREL_VISUAL_OFFSET + Vector2(0.0, 20.0)
	trail.initial_direction = Vector2.DOWN
	trail.half_width = slam_trail_half_width
	trail.color_palette = _build_slam_trail_palette()
	trail.energy = slam_trail_energy
	trail.global_position = global_position + trail.follow_offset
	parent.add_child(trail)
	_active_slam_trail = trail


func _release_slam_trail() -> void:
	if is_instance_valid(_active_slam_trail):
		_active_slam_trail.release()
	_active_slam_trail = null


func _use_barrel_idle_sprite() -> void:
	var tex := idle_texture if idle_texture != null else BARREL_TEX
	if _sprite.texture != tex:
		_sprite.texture = tex
	_sprite.hframes = 1
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.offset = Vector2.ZERO
	_sprite.flip_h = false


func _use_barrel_roll_sprite() -> void:
	if _sprite.texture != BARREL_ROLL_TEX:
		_sprite.texture = BARREL_ROLL_TEX
	_sprite.hframes = BARREL_ROLL_FRAMES
	_sprite.vframes = 1
	_sprite.frame = clampi(_sprite.frame, 0, BARREL_ROLL_FRAMES - 1)


func _advance_roll_sprite(moved_x: float, fallback_dir: float) -> void:
	_roll_distance += absf(moved_x)
	var frame_idx := posmod(int(floor(_roll_distance / 10.0)), BARREL_ROLL_FRAMES)
	if fallback_dir < 0.0:
		frame_idx = (BARREL_ROLL_FRAMES - frame_idx) % BARREL_ROLL_FRAMES
	_sprite.frame = frame_idx


func _setup_spikes() -> void:
	_spikes_container = Node2D.new()
	_spikes_container.name = "SpikesContainer"
	_spikes_container.z_index = 2
	_spikes_container.visible = false
	add_child(_spikes_container)

	_spikes_bloom_control = BloomControl.new()
	_spikes_bloom_control.name = "BloomControl"
	_spikes_bloom_control.bloom_enabled = true
	_spikes_bloom_control.bloom_strength = spike_bloom_strength
	_spikes_container.add_child(_spikes_bloom_control)

	_top_spikes.clear()
	_bottom_spikes.clear()
	for i in range(SPIKE_COUNT_PER_RING):
		var top_sp := Sprite2D.new()
		top_sp.texture = SPIKE_TEX
		top_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		top_sp.flip_v = false
		top_sp.scale = Vector2(2.0, 2.2)
		top_sp.modulate = Color(1.3, 0.72, 0.72, 1.0)
		_spikes_container.add_child(top_sp)
		_top_spikes.append(top_sp)

		var bot_sp := Sprite2D.new()
		bot_sp.texture = SPIKE_TEX
		bot_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# assets/spike.png 原图朝上，下圈尖刺必须垂直翻转朝下。
		bot_sp.flip_v = true
		bot_sp.scale = Vector2(2.0, 2.2)
		bot_sp.modulate = Color(1.3, 0.72, 0.72, 1.0)
		_spikes_container.add_child(bot_sp)
		_bottom_spikes.append(bot_sp)
	_set_spikes_extension(0.0)


func _set_spikes_extension(amount: float) -> void:
	_spike_extension = clampf(amount, 0.0, 1.0)
	if _spikes_container == null:
		return
	_spikes_container.visible = _spike_extension > 0.01
	if not _spikes_container.visible:
		return
	var center := BARREL_VISUAL_OFFSET
	var span := 17.5
	for i in range(SPIKE_COUNT_PER_RING):
		var u := -1.0 + 2.0 * float(i) / float(SPIKE_COUNT_PER_RING - 1)
		var x := u * span
		var arc := (1.0 - u * u) * 3.0
		var top_sp := _top_spikes[i]
		top_sp.position = center + Vector2(x, -22.0 - arc - _spike_extension * 10.0)
		top_sp.rotation = u * 0.16
		var bot_sp := _bottom_spikes[i]
		bot_sp.position = center + Vector2(x, 22.0 + arc + _spike_extension * 10.0)
		bot_sp.rotation = -u * 0.16


func _step_spike_retract(elapsed: float) -> void:
	if _spike_extension <= 0.0:
		return
	if spike_retract_duration <= 0.001:
		_set_spikes_extension(0.0)
		return
	_set_spikes_extension(_spike_extension - elapsed / spike_retract_duration)


func _setup_glow_nodes() -> void:
	var red_res := _create_glow_node("RedGlow", Color(1.0, 0.16, 0.14))
	_red_glow = red_res[0]
	_red_glow_material = red_res[1]

	var white_res := _create_glow_node("WhiteGlow", Color.WHITE)
	_white_glow = white_res[0]
	_white_glow_material = white_res[1]
	_white_glow_light = AttackLight.create(
		_white_glow,
		Color(0.92, 0.96, 1.0, 1.0),
		white_glow_light_energy,
		white_glow_light_scale,
		32.0,
		Vector2.ZERO
	)
	_white_glow_light.enabled = false


func _create_glow_node(node_name: String, tint: Color) -> Array:
	# 复用持刀/刀盾骷髅（ruin_fighter.gd）的 MEAC LightStar + BloomLight 闪光管线改色。
	var glow := Node2D.new()
	glow.name = node_name
	glow.position = BARREL_VISUAL_OFFSET
	glow.z_index = 4
	glow.visible = false
	add_child(glow)

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([tint, tint])
	var palette := GradientTexture2D.new()
	palette.gradient = gradient
	palette.width = 16
	palette.height = 2

	var mat := ShaderMaterial.new()
	mat.shader = TIP_GLOW_SHADER
	mat.set_shader_parameter(&"color_palette", palette)
	mat.set_shader_parameter(&"energy", glow_energy)

	var specs := [
		[TIP_HALO_TEX, Vector2(54.0, 54.0), 0.50],
		[TIP_POINT_TEX, Vector2(64.0, 10.0), 0.95],
		[TIP_POINT_TEX, Vector2(10.0, 48.0), 0.85],
	]
	for spec in specs:
		var tex: Texture2D = spec[0]
		var dims: Vector2 = spec[1]
		var alpha: float = spec[2]
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sp.material = mat
		sp.scale = dims / tex.get_size()
		sp.modulate.a = alpha
		glow.add_child(sp)

	return [glow, mat]


func _set_glow_mode(mode: GlowMode) -> void:
	_glow_mode = mode
	if _red_glow != null:
		_red_glow.visible = mode == GlowMode.RED
	if _white_glow != null:
		_white_glow.visible = mode == GlowMode.WHITE
	if _white_glow_light != null:
		_white_glow_light.enabled = mode == GlowMode.WHITE
	_sync_outline_visual()


func _update_glow_visuals() -> void:
	var pulse := 0.5 + 0.5 * sin(_glow_time * 13.0)
	var active_glow: Node2D = null
	var active_mat: ShaderMaterial = null
	if _glow_mode == GlowMode.RED:
		active_glow = _red_glow
		active_mat = _red_glow_material
	elif _glow_mode == GlowMode.WHITE:
		active_glow = _white_glow
		active_mat = _white_glow_material
	if active_glow == null or active_mat == null:
		return
	active_glow.position = _sprite.position
	active_glow.scale = Vector2.ONE * (lerpf(0.8, 1.35, pulse) * glow_scale)
	active_glow.rotation = sin(_glow_time * 4.5) * 0.22
	active_mat.set_shader_parameter(&"energy", lerpf(1.3, 3.0, pulse) * glow_energy)
	if _glow_mode == GlowMode.WHITE and _white_glow_light != null:
		_white_glow_light.energy = lerpf(0.75, 1.15, pulse) * white_glow_light_energy


func _setup_boss_hp_bar() -> void:
	if not show_boss_hp_bar:
		return
	_hp_canvas = CanvasLayer.new()
	_hp_canvas.name = "KisumeBossBar"
	_hp_canvas.layer = 6
	add_child(_hp_canvas)

	var anchor := Control.new()
	anchor.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	anchor.offset_top = -54.0
	anchor.offset_bottom = -14.0
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_canvas.add_child(anchor)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(420.0, 0.0)
	vbox.add_theme_constant_override(&"separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(vbox)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)

	_hp_label = Label.new()
	_hp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_label.text = "琪斯美"
	_hp_label.add_theme_font_size_override(&"font_size", 15)
	_hp_label.add_theme_color_override(&"font_color", Color(0.95, 0.9, 0.85))
	header.add_child(_hp_label)

	_phase_label = Label.new()
	_phase_label.text = "一阶段"
	_phase_label.add_theme_font_size_override(&"font_size", 13)
	_phase_label.add_theme_color_override(&"font_color", Color(0.75, 0.85, 0.95))
	header.add_child(_phase_label)

	var bar_bg := ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(420.0, 10.0)
	bar_bg.color = Color(0.08, 0.06, 0.09, 0.88)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar_bg)

	_hp_fill = ColorRect.new()
	_hp_fill.size = Vector2(420.0, 10.0)
	_hp_fill.color = Color(0.9, 0.28, 0.26, 1.0)
	_hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(_hp_fill)

	_lock_marker = ColorRect.new()
	_lock_marker.size = Vector2(2.0, 10.0)
	_lock_marker.position = Vector2(420.0 * phase2_hp_ratio - 1.0, 0.0)
	_lock_marker.color = Color(1.0, 0.95, 0.7, 0.9)
	_lock_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(_lock_marker)


func _update_boss_hp_bar() -> void:
	if _hp_fill == null:
		return
	var ratio := clampf(float(current_hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
	_hp_fill.size.x = 420.0 * ratio
	_hp_fill.color = Color(0.95, 0.32, 0.24) if boss_phase == 1 else Color(0.92, 0.20, 0.42)
	_phase_label.text = "一阶段" if boss_phase == 1 else "二阶段"
	_lock_marker.visible = boss_phase == 1


func _draw() -> void:
	if state == State.DEAD:
		return
	if state == State.STAGGERED:
		draw_arc(BARREL_VISUAL_OFFSET + Vector2(0.0, -34.0), 8.0, 0.0, TAU, 20, Color(1.15, 0.95, 0.35), 2.0, true)
