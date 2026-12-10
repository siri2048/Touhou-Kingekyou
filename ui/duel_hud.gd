extends CanvasLayer

@onready var _result: Control = $Result
@onready var _title: Label = $Result/Center/Card/Copy/Title
@onready var _parry_status: Label = $ParryStatus
@onready var _riposte_status: Label = $RiposteStatus
@onready var _life_status: Label = $LifeStatus
@onready var _player: CharacterBody2D = get_tree().get_first_node_in_group(&"player")
@onready var _energy_label: Label = $TimeArts/EnergyLabel
@onready var _energy_bar: ProgressBar = $TimeArts/EnergyBar
@onready var _knife_label: Label = $TimeArts/Knife
@onready var _step_label: Label = $TimeArts/Step
@onready var _field_label: Label = $TimeArts/Field

var _restart_requested := false


func _process(_delta: float) -> void:
	if not is_instance_valid(_player):
		return
	_life_status.text = "生命  %d / %d" % [_player.lives_left, _player.life_count]
	var remaining: float = _player.parry_cooldown_left
	_parry_status.text = "弹反就绪" if remaining <= 0.0 else "弹反冷却 %.1f s" % remaining
	_parry_status.modulate = Color(0.6, 0.8, 0.9) if remaining <= 0.0 else Color(0.9, 0.65, 0.4)
	_riposte_status.visible = _player.riposte_ready and not _player.is_dead
	var arts = _player.time_arts
	_energy_label.text = "时能  %d / %d" % [arts.energy, arts.CAPACITY]
	_energy_bar.max_value = arts.CAPACITY
	_energy_bar.value = arts.energy
	if arts.knife_cast_left > 0.0:
		_knife_label.text = "E  离剑之见 · 施法中"
	elif arts.has_active_knives():
		_knife_label.text = "E  离剑之见 · 飞刀在场"
	else:
		_knife_label.text = "E  离剑之见 · %d 时能" % arts.knife_cost
	_step_label.text = "Q  停时瞬步 · 施法中" if arts.step_cast_left > 0.0 \
		else "Q  停时瞬步 · %.1f s 冲刺" % arts.step_dash_cost
	if arts.field_cast_left > 0.0:
		_field_label.text = "F  个人空间 · 施法中"
	elif arts.field_left > 0.0:
		_field_label.text = "F  个人空间 · %.1f s" % arts.field_left
	else:
		_field_label.text = "F  个人空间 · %d 时能" % arts.field_cost


func show_result(title: String) -> void:
	_title.text = title
	_result.show()


func hide_result() -> void:
	_result.hide()


func _unhandled_input(event: InputEvent) -> void:
	if not _result.visible or _restart_requested or not event.is_action_pressed(&"restart"):
		return
	_restart_requested = true
	get_viewport().set_input_as_handled()
	_restart.call_deferred()


func _restart() -> void:
	get_node("/root/Juice").reset_feedback()
	get_tree().reload_current_scene()
