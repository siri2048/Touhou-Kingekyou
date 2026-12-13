extends Node2D

const CampaignSave := preload("res://common/campaign_save.gd")

const KEDAMA_SCENE := preload("res://enemies/kedama.tscn")
const KEDAMA_DEBUG := preload("res://ui/kedama_debug.tscn")
const TEST_ENEMY_SCENE := preload("res://enemies/enemy_melee.tscn")
const RUIN_HAZARD := preload("res://enemies/ruin_hazard.tscn")
const RUIN_FIGHTER := preload("res://enemies/ruin_fighter.tscn")
const RUIN_SWORD := preload("res://enemies/ruin_sword.tscn")
const KISUME_DIALOGUE := preload("res://begin story/kisume_dialogue.tscn")
const KISUME_SCENE := preload("res://enemies/kisume_boss.tscn")
const BOSS_ACTION_PANEL_SCRIPT := preload("res://ui/boss_action_panel.gd")
const KEDAMA_LIMIT := 5
const TEST_ENEMY_LIMIT := 8
const TERRAIN_MASK := 1
const SPAWN_CLEARANCE_MASK := TERRAIN_MASK | 2 | 4
const INVINCIBLE_CODE: Array[Key] = [
	KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFT, KEY_RIGHT, KEY_B, KEY_A,
]
enum Ruin { SPIDER, WISP, BUBBLE, SKELETON, SHIELD, SWORD, FAIRY }
const KEDAMA_SPAWN_COLUMNS := [65.0, 105.0, 145.0, 185.0, 225.0, 265.0, 85.0, 125.0, 205.0, 285.0]
const SPAWN_HEIGHT_OFFSETS := [-32.0, 0.0, 32.0, 64.0, 96.0, 128.0, -96.0, -160.0,
	-224.0, -288.0]

static var _last_debug_counts := PackedInt32Array()
static var _last_ruin_counts := PackedInt32Array()
static var _last_wisp_lifetime := 8.0

@export var opponent_scene: PackedScene
@export var opponent_spawn := Vector2(-210, 0)
@export_range(-1, 2, 1) var campaign_stage := -1
@export_group("Combat Test")
@export_range(0, TEST_ENEMY_LIMIT, 1) var enemy_count: int = 1
@export_range(1, 10, 1) var enemy_lives: int = 1
@export_range(1, 10, 1) var player_lives: int = 1
## 击杀全部敌人后隐藏胜利结算弹窗（便于清场后继续调试动作与特效）。
@export var hide_victory_ui: bool = false
@export var kedama_enabled := false
@export var kedama_counts := PackedInt32Array([2, 1, 1, 1])
@export var ruin_counts := PackedInt32Array([0, 0, 0, 0, 0, 0, 0])
@export var restore_debug_spawns := true
@export var level_exit: Area2D
@export_range(0.5, 60.0, 0.5) var wisp_lifetime := 8.0
@export_range(0, 1, 1) var kisume_count: int = 0
@export var start_invincible_mode: bool = false
@export var remove_dummy_enemy: bool = false
@export var show_boss_action_panel: bool = false

@onready var _player: CharacterBody2D = $Player
@onready var _duel_hud: CanvasLayer = $DuelHUD
@onready var _bgm: BackgroundMusic = get_node("/root/Bgm")
@onready var _save_points := get_node_or_null(^"SavePoints") as Node2D

var starting_skills := 0
var starting_life_count := 0
var starting_lives_left := 0
var _opponent_defeated := false
var enemies_remaining: int = 0
var _dialogue_pending := false
var _dialogue_layer: CanvasLayer
var _level_completed := false
var _active_point: Area2D
var _restoring_point := false
var _kedama: Array[Kedama] = []
var _ruin_enemies: Array[EnemyBase] = []
var _opponents: Array[EnemyBase] = []
var _kisume_bosses: Array[EnemyBase] = []
var _refresh_kedama := false
var _refresh_ruins := false
var _refresh_test_enemies := false
var _refresh_kisume := false
var _recent_keys: Array[Key] = []


func _ready() -> void:
	if campaign_stage >= 0:
		_player.time_arts.unlocked_skills = starting_skills
	else:
		for pickup in get_tree().get_nodes_in_group(&"skill_pickups"):
			if is_ancestor_of(pickup):
				_player.time_arts.unlocked_skills &= ~(1 << pickup.skill)
	if starting_lives_left > 0:
		_player.life_count = starting_life_count
		_player.lives_left = starting_lives_left
	else:
		_player.life_count = player_lives
		_player.lives_left = player_lives
	_player.died.connect(_queue_result)
	if campaign_stage >= 0:
		_duel_hud.enable_campaign_mode()
		_configure_save_points()
		_restore_saved_progress.call_deferred()
	if start_invincible_mode:
		set_invincible_mode(true)
	if remove_dummy_enemy:
		var dummy := get_node_or_null(^"DummyEnemy")
		if dummy != null:
			remove_child(dummy)
			dummy.queue_free()
	if show_boss_action_panel:
		_mount_boss_action_panel()
	set_physics_process(false)
	if level_exit != null:
		level_exit.body_entered.connect(_on_level_exit_entered)
		_duel_hud.enable_level_navigation()
	if kedama_enabled:
		var debug := KEDAMA_DEBUG.instantiate()
		add_child(debug)
		debug.counts_applied.connect(set_kedama_counts)
		debug.ruins_applied.connect(set_ruin_counts)
		debug.test_enemy_count_applied.connect(set_test_enemy_count)
		debug.kisume_count_applied.connect(set_kisume_count)
		if restore_debug_spawns and not _last_debug_counts.is_empty():
			set_kedama_counts(_last_debug_counts)
		else:
			set_kedama_counts(kedama_counts)
		if not restore_debug_spawns or _last_ruin_counts.is_empty():
			set_ruin_counts(ruin_counts, wisp_lifetime)
		else:
			set_ruin_counts(_last_ruin_counts, _last_wisp_lifetime)
	if opponent_scene != null:
		var spawns := [opponent_spawn, Vector2(210, 0), Vector2(-270, 0), Vector2(270, 0),
			Vector2(-145, 0), Vector2(145, 0), Vector2(-305, 0), Vector2(305, 0)]
		for index in range(enemy_count):
			var opponent := opponent_scene.instantiate() as EnemyBase
			opponent.position = spawns[index]
			_add_opponent(opponent)
	_play_battle_music()


func _play_battle_music() -> void:
	var scene := get_tree().current_scene
	if (scene != self and scene != get_parent()) or _player.is_dead or _level_completed:
		return
	for opponent in _kisume_bosses + _opponents:
		if is_instance_valid(opponent) and opponent is KisumeBoss and opponent.state != EnemyBase.State.DEAD:
			_bgm.play(BackgroundMusic.KISUME)
			return
	# 练习房和战斗调试场景沿用第一关曲目。
	_bgm.play(BackgroundMusic.STAGES[maxi(0, campaign_stage)])


func can_save_progress() -> bool:
	return not _player.is_dead and not _level_completed


func _configure_save_points() -> void:
	if _save_points == null:
		return
	for child in _save_points.get_children():
		var point := child as Area2D
		if point == null:
			continue
		# Ignore old flags that can reappear when a stale scene is saved in the editor.
		if [campaign_stage, String(point.name)] not in CampaignSave.MAP_CHECKPOINTS:
			_save_points.remove_child(point)
			point.queue_free()
		else:
			point.body_entered.connect(_on_point_entered.bind(point))


func _on_point_entered(body: Node2D, point: Area2D) -> void:
	if body != _player or not can_save_progress():
		return
	# Loading places the player inside the trigger. Skip only that first overlap.
	if _restoring_point:
		_restoring_point = false
		if point == _active_point:
			return
	_refill_at_checkpoint()
	var progress := capture_save_progress()
	progress["checkpoint"] = String(point.name)
	progress["position"] = to_local(point.global_position)
	progress["velocity"] = Vector2.ZERO
	var result := CampaignSave.save(CampaignSave.autosave_slot(), progress)
	if result != OK:
		push_warning("Could not save checkpoint: %s" % error_string(result))
		return
	_set_active_point(point)


func _refill_at_checkpoint() -> void:
	_player.heal_life(_player.life_count)
	_player.time_arts.energy = _player.time_arts.CAPACITY


func _set_active_point(point: Area2D) -> void:
	if _active_point != null:
		_active_point.set_active(false)
	_active_point = point
	point.set_active(true)


func capture_save_progress() -> Dictionary:
	var data: Dictionary = _player.capture_progress()
	data["scene"] = CampaignSave.MAIN_SCENE if campaign_stage >= 0 else scene_file_path
	data["stage"] = campaign_stage
	data["score"] = _duel_hud.current_score()
	data["defeated"] = _saved_enemy_progress()
	return data


func _saved_enemy_progress() -> PackedStringArray:
	return PackedStringArray()


func _restore_enemy_progress(_defeated: PackedStringArray) -> void:
	pass


func _restore_saved_progress() -> void:
	if not is_inside_tree():
		return
	var data := CampaignSave.take_pending(campaign_stage)
	if data.is_empty():
		_player.restore_collected_items(CampaignSave.collected_items(_player.capture_collected_items()))
		return
	var checkpoint: String = data.get("checkpoint", "")
	var restored_point: Area2D
	if _save_points != null and [campaign_stage, checkpoint] in CampaignSave.MAP_CHECKPOINTS:
		restored_point = _save_points.get_node_or_null(NodePath(checkpoint)) as Area2D
	if restored_point != null:
		data["position"] = to_local(restored_point.global_position)
		data["velocity"] = Vector2.ZERO
		_set_active_point(restored_point)
		_restoring_point = true
	elif not checkpoint.is_empty():
		# 旧存档若来自已移除的旗杆，保留进度并从本关入口出发。
		data["position"] = _player.position
		data["velocity"] = Vector2.ZERO
	_restore_enemy_progress(data["defeated"])
	data.merge(CampaignSave.collected_items(data), true)
	_player.restore_progress(data)
	if restored_point != null:
		_refill_at_checkpoint()
	$Camera2D.snap_follow_center()
	_duel_hud.restore_score(data["score"])
	if data.get("fade_in_on_load", false):
		_reveal_checkpoint()


func _reveal_checkpoint() -> void:
	var layer := CanvasLayer.new()
	layer.name = "CheckpointFade"
	layer.layer = 102
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var overlay := ColorRect.new()
	overlay.color = Color.BLACK
	layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	get_tree().paused = true
	_duel_hud.set_process_unhandled_input(false)
	await get_tree().create_timer(0.1, true, false, true).timeout
	await SceneTransition.fade(overlay, 0.0).finished
	layer.queue_free()
	_duel_hud.set_process_unhandled_input(true)
	get_tree().paused = false


func set_kedama_counts(counts: PackedInt32Array) -> void:
	if not kedama_enabled or counts.size() != Kedama.Kind.size():
		return
	kedama_counts = counts.duplicate()
	for kind in range(kedama_counts.size()):
		kedama_counts[kind] = clampi(kedama_counts[kind], 0, KEDAMA_LIMIT)
	if restore_debug_spawns:
		_last_debug_counts = kedama_counts.duplicate()
	_refresh_kedama = true
	set_physics_process(true)


func set_ruin_counts(counts: PackedInt32Array, lifetime: float) -> void:
	if not kedama_enabled or counts.size() != Ruin.size():
		return
	ruin_counts = counts.duplicate()
	for kind in range(ruin_counts.size()):
		ruin_counts[kind] = clampi(ruin_counts[kind], 0, KEDAMA_LIMIT)
	wisp_lifetime = clampf(lifetime, 0.5, 60.0)
	if restore_debug_spawns:
		_last_ruin_counts = ruin_counts.duplicate()
		_last_wisp_lifetime = wisp_lifetime
	_refresh_ruins = true
	set_physics_process(true)


func set_test_enemy_count(count: int) -> void:
	if not kedama_enabled:
		return
	enemy_count = clampi(count, 0, TEST_ENEMY_LIMIT)
	_refresh_test_enemies = true
	set_physics_process(true)


func set_kisume_count(count: int) -> void:
	if not kedama_enabled:
		return
	kisume_count = clampi(count, 0, 1)
	_refresh_kisume = true
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	set_physics_process(false)
	_opponent_defeated = false
	if not _player.is_dead:
		_duel_hud.hide_result()
	if _refresh_kedama:
		_refresh_kedama = false
		_respawn_kedama()
	if _refresh_ruins:
		_refresh_ruins = false
		_respawn_ruins()
	if _refresh_test_enemies:
		_refresh_test_enemies = false
		_respawn_test_enemies()
	if _refresh_kisume:
		_refresh_kisume = false
		_respawn_kisume()
	_play_battle_music()


func _add_opponent(opponent: EnemyBase) -> void:
	if "life_count" in opponent:
		opponent.life_count = enemy_lives
	opponent.died.connect(_on_opponent_died)
	if opponent is KisumeBoss:
		opponent.died.connect(_on_kisume_defeated)
	add_child(opponent)
	_opponents.append(opponent)
	enemies_remaining += 1


func _respawn_test_enemies() -> void:
	for opponent in _opponents:
		if is_instance_valid(opponent) and opponent.state != EnemyBase.State.DEAD:
			enemies_remaining -= 1
			remove_child(opponent)
			opponent.queue_free()
	_opponents.clear()

	var first_slot := KEDAMA_SPAWN_COLUMNS.size() * 2 - TEST_ENEMY_LIMIT
	for index in range(enemy_count):
		var opponent := TEST_ENEMY_SCENE.instantiate() as EnemyBase
		var body := opponent.get_node(^"CollisionShape2D") as CollisionShape2D
		var spawn = _find_enemy_spawn(first_slot + index, body)
		if spawn == null:
			opponent.free()
			continue
		opponent.position = to_local(spawn)
		_add_opponent(opponent)


func _respawn_kisume() -> void:
	for boss in _kisume_bosses:
		if is_instance_valid(boss) and not boss.is_queued_for_deletion():
			if boss.state != EnemyBase.State.DEAD:
				enemies_remaining -= 1
			remove_child(boss)
			boss.queue_free()
	_kisume_bosses.clear()
	for _index in range(kisume_count):
		var boss := KISUME_SCENE.instantiate() as EnemyBase
		var body := boss.get_node(^"CollisionShape2D") as CollisionShape2D
		var spawn: Variant = null
		for try_slot in [8, 9, 10, 11, 6, 7, 4, 5, 2, 3, 0, 1]:
			spawn = _find_enemy_spawn(try_slot, body)
			if spawn != null:
				break
		if spawn == null:
			boss.free()
			continue
		boss.position = to_local(spawn)
		boss.died.connect(_on_opponent_died)
		boss.died.connect(_on_kisume_defeated)
		add_child(boss)
		_kisume_bosses.append(boss)
		enemies_remaining += 1


func _respawn_kedama() -> void:
	for enemy in _kedama:
		if is_instance_valid(enemy) and enemy.state != EnemyBase.State.DEAD:
			enemies_remaining -= 1
			remove_child(enemy)
			enemy.queue_free()
	_kedama.clear()

	var slot := 0
	for kind in range(kedama_counts.size()):
		for _index in range(kedama_counts[kind]):
			var enemy := KEDAMA_SCENE.instantiate() as Kedama
			enemy.kind = kind as Kedama.Kind
			var spawn = _find_enemy_spawn(slot, enemy.get_node(^"Body") as CollisionShape2D)
			slot += 1
			if spawn == null:
				enemy.free()
				continue
			enemy.position = to_local(spawn)
			enemy.died.connect(_on_opponent_died)
			add_child(enemy)
			_kedama.append(enemy)
			enemies_remaining += 1


func _respawn_ruins() -> void:
	for enemy in _ruin_enemies:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			if enemy.state != EnemyBase.State.DEAD and enemy.is_in_group(&"ruins_opponents"):
				enemies_remaining -= 1
			remove_child(enemy)
			enemy.queue_free()
	_ruin_enemies.clear()
	var slot := 6
	for kind in range(ruin_counts.size()):
		for _index in range(ruin_counts[kind]):
			var enemy: EnemyBase
			var body: CollisionShape2D
			if kind <= Ruin.BUBBLE:
				enemy = RUIN_HAZARD.instantiate()
				enemy.kind = kind
				enemy.wisp_lifetime = wisp_lifetime
				enemy.prepare_variant()
				body = enemy.get_node(^"Body")
			elif kind == Ruin.SWORD:
				enemy = RUIN_SWORD.instantiate()
				body = enemy.get_node(^"Body")
			else:
				enemy = RUIN_FIGHTER.instantiate()
				enemy.kind = kind - Ruin.SKELETON if kind < Ruin.FAIRY else 2
				enemy.prepare_variant()
				body = enemy.get_node(^"CollisionShape2D")
			var spawn = _find_enemy_spawn(slot % 20, body, 72.0 * floorf(slot / 20.0))
			slot += 1
			if spawn == null:
				enemy.free()
				continue
			enemy.position = to_local(spawn)
			if kind != Ruin.WISP and kind != Ruin.BUBBLE:
				enemy.add_to_group(&"ruins_opponents")
				enemy.died.connect(_on_opponent_died)
				enemies_remaining += 1
			add_child(enemy)
			_ruin_enemies.append(enemy)


func _find_enemy_spawn(slot: int, body: CollisionShape2D, below := 0.0) -> Variant:
	var side := -1.0 if slot % 2 == 0 else 1.0
	var x: float = global_position.x + side * KEDAMA_SPAWN_COLUMNS[floori(slot * 0.5)]
	var player_position := _player.global_position
	var columns := [x, x - 16.0, x + 16.0, x - 32.0, x + 32.0, x - 48.0, x + 48.0,
		x - 64.0, x + 64.0, player_position.x + side * 32.0, player_position.x]
	var space := get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = body.shape
	query.margin = 0.5
	for y_offset in SPAWN_HEIGHT_OFFSETS:
		for column in columns:
			var start := Vector2(column, player_position.y + y_offset + below)
			query.transform = Transform2D(0, start) * body.transform
			query.motion = Vector2.ZERO
			query.collision_mask = TERRAIN_MASK
			if not space.intersect_shape(query, 1).is_empty():
				continue
			# 用整个身体找地，避免中心刚好悬在台阶外沿，外侧却插进墙。
			query.motion = Vector2(0, 128)
			var safe_fraction := space.cast_motion(query)[0]
			var feet := start
			if safe_fraction < 1.0:
				feet.y += maxf(0.0, safe_fraction * query.motion.y - 1.0)
			query.motion = Vector2.ZERO
			query.transform = Transform2D(0, feet) * body.transform
			query.collision_mask = SPAWN_CLEARANCE_MASK
			if space.intersect_shape(query, 1).is_empty():
				return feet
	return null


func _on_opponent_died() -> void:
	_player.time_arts.gain_energy(_player.time_arts.kill_reward)
	_duel_hud.record_defeat()
	enemies_remaining -= 1
	_opponent_defeated = enemies_remaining == 0
	_queue_result()


func _on_kisume_defeated() -> void:
	_dialogue_pending = true
	_queue_result()


func _start_kisume_dialogue() -> void:
	_dialogue_pending = false
	_dialogue_layer = CanvasLayer.new()
	_dialogue_layer.name = "BossDialogue"
	_dialogue_layer.layer = 100
	_dialogue_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_dialogue_layer)
	var dialogue := KISUME_DIALOGUE.instantiate()
	dialogue.finished.connect(_on_kisume_dialogue_finished)
	_dialogue_layer.tree_exited.connect(_finish_kisume_dialogue)
	_dialogue_layer.add_child(dialogue)


func _on_kisume_dialogue_finished() -> void:
	_dialogue_layer.queue_free()


func _finish_kisume_dialogue() -> void:
	_dialogue_layer = null
	_queue_result()


func _queue_result() -> void:
	# 两个死亡信号可能来自同一对命中，等这次结算完成再决定文案。
	_show_result.call_deferred()


func _show_result() -> void:
	if _level_completed or not is_inside_tree() or _dialogue_layer != null:
		return
	if _dialogue_pending or (_opponent_defeated and (_player.is_dead or not hide_victory_ui)):
		var animation := get_tree().get_first_node_in_group(KisumeBoss.DEFEAT_VISUAL_GROUP)
		if animation != null:
			if not animation.tree_exited.is_connected(_queue_result):
				animation.tree_exited.connect(_queue_result, CONNECT_ONE_SHOT)
			return
	if _player.is_dead:
		_dialogue_pending = false
		_bgm.play(BackgroundMusic.FALL)
		_duel_hud.show_result("同归于尽" if _opponent_defeated else "你已倒下")
	elif _dialogue_pending:
		_start_kisume_dialogue()
	elif _opponent_defeated and not hide_victory_ui:
		_bgm.play(BackgroundMusic.CLEAR)
		_duel_hud.show_result("敌人已击败")
	else:
		_play_battle_music()


func _on_level_exit_entered(body: Node2D) -> void:
	if body != _player or _player.is_dead or _level_completed:
		return
	_level_completed = true
	get_node("/root/Juice").reset_feedback()
	get_tree().paused = true
	_bgm.play(BackgroundMusic.CLEAR)
	_duel_hud.show_result("关卡完成")


func next_stage_after_exit() -> int:
	var next_stage := campaign_stage + 1
	return next_stage if _level_completed and next_stage < CampaignSave.LEVEL_NAMES.size() else -1


func _mount_boss_action_panel() -> void:
	var stats := get_node_or_null(^"ScreenLayout/Columns/RightHUD/Stats") as VBoxContainer
	if stats == null or stats.get_node_or_null(^"BossActionPanel") != null:
		return
	var panel := BOSS_ACTION_PANEL_SCRIPT.new() as VBoxContainer
	stats.add_child(panel)


func set_invincible_mode(enabled: bool) -> void:
	if is_instance_valid(_player):
		_player.invincible_mode = enabled


func toggle_invincible_mode() -> void:
	if is_instance_valid(_player):
		set_invincible_mode(not _player.invincible_mode)


func set_invincibility_monitor(enabled: bool) -> void:
	if is_instance_valid(_duel_hud):
		_duel_hud.set_invincibility_monitor_visible(enabled)


func toggle_invincibility_monitor() -> void:
	if is_instance_valid(_duel_hud):
		_duel_hud.toggle_invincibility_monitor()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	# 只匹配最近十次按下，输错后可以直接从头重试。
	_recent_keys.append(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
	if _recent_keys.size() > INVINCIBLE_CODE.size():
		_recent_keys.pop_front()

	if key.keycode in [KEY_7, KEY_KP_7] or key.physical_keycode in [KEY_7, KEY_KP_7]:
		toggle_invincibility_monitor()
	elif key.keycode in [KEY_8, KEY_KP_8] or key.physical_keycode in [KEY_8, KEY_KP_8] \
			or _recent_keys == INVINCIBLE_CODE:
		toggle_invincible_mode()
	else:
		return
	_recent_keys.clear()
	get_viewport().set_input_as_handled()
