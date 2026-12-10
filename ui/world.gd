extends Node2D

@export var opponent_scene: PackedScene
@export var opponent_spawn := Vector2(-210, 0)
@export_group("Combat Test")
@export_range(1, 8, 1) var enemy_count: int = 1
@export_range(1, 10, 1) var enemy_lives: int = 1
@export_range(1, 10, 1) var player_lives: int = 1
## 击杀全部敌人后隐藏胜利结算弹窗（便于清场后继续调试动作与特效）。
@export var hide_victory_ui: bool = false

@onready var _player: CharacterBody2D = $Player
@onready var _duel_hud: CanvasLayer = $DuelHUD

var _opponent_defeated := false
var enemies_remaining: int = 0


func _ready() -> void:
	_player.life_count = player_lives
	_player.lives_left = player_lives
	_player.died.connect(_queue_result)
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
