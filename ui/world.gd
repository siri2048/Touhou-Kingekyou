extends Node2D

const KEDAMA_SCENE := preload("res://enemies/kedama.tscn")
const KEDAMA_DEBUG := preload("res://ui/kedama_debug.tscn")
const KEDAMA_LIMIT := 5
const KEDAMA_SPAWN_COLUMNS := [65.0, 105.0, 145.0, 185.0, 225.0, 265.0, 85.0, 125.0, 205.0, 285.0]

static var _last_debug_counts := PackedInt32Array()

@export var opponent_scene: PackedScene
@export var opponent_spawn := Vector2(-210, 0)
@export_group("Combat Test")
@export_range(1, 8, 1) var enemy_count: int = 1
@export_range(1, 10, 1) var enemy_lives: int = 1
@export_range(1, 10, 1) var player_lives: int = 1
## 击杀全部敌人后隐藏胜利结算弹窗（便于清场后继续调试动作与特效）。
@export var hide_victory_ui: bool = false
@export var kedama_enabled := false
@export var kedama_counts := PackedInt32Array([2, 1, 1, 1])

@onready var _player: CharacterBody2D = $Player
@onready var _duel_hud: CanvasLayer = $DuelHUD

var _opponent_defeated := false
var enemies_remaining: int = 0
var _kedama: Array[Kedama] = []


func _ready() -> void:
	_player.life_count = player_lives
	_player.lives_left = player_lives
	_player.died.connect(_queue_result)
	set_physics_process(false)
	if kedama_enabled:
		var debug := KEDAMA_DEBUG.instantiate()
		add_child(debug)
		debug.counts_applied.connect(set_kedama_counts)
		set_kedama_counts(_last_debug_counts if not _last_debug_counts.is_empty() else kedama_counts)
	if opponent_scene == null:
		return
	var spawns := [opponent_spawn, Vector2(210, 0), Vector2(-270, 0), Vector2(270, 0),
		Vector2(-145, 0), Vector2(145, 0), Vector2(-305, 0), Vector2(305, 0)]
	enemies_remaining = enemy_count
	for index in range(enemy_count):
		var opponent := opponent_scene.instantiate() as EnemyBase
		opponent.position = spawns[index]
		if "life_count" in opponent:
			opponent.life_count = enemy_lives
		opponent.died.connect(_on_opponent_died)
		add_child(opponent)


func set_kedama_counts(counts: PackedInt32Array) -> void:
	if not kedama_enabled or counts.size() != Kedama.Kind.size():
		return
	kedama_counts = counts.duplicate()
	for kind in range(kedama_counts.size()):
		kedama_counts[kind] = clampi(kedama_counts[kind], 0, KEDAMA_LIMIT)
	_last_debug_counts = kedama_counts.duplicate()
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	set_physics_process(false)
	for enemy in _kedama:
		if is_instance_valid(enemy) and enemy.state != EnemyBase.State.DEAD:
			enemies_remaining -= 1
			remove_child(enemy)
			enemy.queue_free()
	_kedama.clear()
	_opponent_defeated = false
	if not _player.is_dead:
		_duel_hud.hide_result()

	var slot := 0
	for kind in range(kedama_counts.size()):
		for _index in range(kedama_counts[kind]):
			var enemy := KEDAMA_SCENE.instantiate() as Kedama
			enemy.kind = kind as Kedama.Kind
			var spawn = _kedama_spawn(slot, enemy.get_node(^"Body") as CollisionShape2D)
			slot += 1
			if spawn == null:
				enemy.free()
				continue
			enemy.position = to_local(spawn)
			enemy.died.connect(_on_opponent_died)
			add_child(enemy)
			_kedama.append(enemy)
			enemies_remaining += 1


func _kedama_spawn(slot: int, body: CollisionShape2D) -> Variant:
	var side := -1.0 if slot % 2 == 0 else 1.0
	var x: float = side * KEDAMA_SPAWN_COLUMNS[floori(slot * 0.5)]
	var player_position := _player.global_position
	var space := get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = body.shape
	query.collision_mask = 1
	query.margin = 0.5
	for y_offset in [-32.0, 0.0, 32.0, 64.0, 96.0, 128.0]:
		for column in [x, x - 16.0, x + 16.0, player_position.x + side * 32.0, player_position.x]:
			var start := Vector2(column, player_position.y + y_offset)
			query.transform = Transform2D(0, start) * body.transform
			query.motion = Vector2.ZERO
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
			if space.intersect_shape(query, 1).is_empty():
				return feet
	return null


func _on_opponent_died() -> void:
	_player.time_arts.gain_energy(_player.time_arts.kill_reward)
	_duel_hud.record_defeat()
	enemies_remaining -= 1
	_opponent_defeated = enemies_remaining == 0
	_queue_result()


func _queue_result() -> void:
	# 两个死亡信号可能来自同一对命中，等这次结算完成再决定文案。
	_show_result.call_deferred()


func _show_result() -> void:
	if _player.is_dead:
		_duel_hud.show_result("同归于尽" if _opponent_defeated else "你已倒下")
	elif _opponent_defeated and not hide_victory_ui:
		_duel_hud.show_result("敌人已击败")
