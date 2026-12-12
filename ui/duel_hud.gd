extends CanvasLayer

const CampaignSave := preload("res://common/campaign_save.gd")

const HEART_TEXTURE := preload("res://ui/heart.svg")
const SCORE_PATH := "user://high_score.cfg"
const LEVEL_SELECT_SCENE := "res://ui/level_select.tscn"
const LIFE_FOLLOW_SECONDS := 1.0
const LIFE_RETURN_SECONDS := 0.45

@onready var _result: Control = $Result
@onready var _title: Label = $Result/Center/Card/Copy/Title
@onready var _invincibility_monitor: PanelContainer = get_node_or_null("InvincibilityMonitor") as PanelContainer
@onready var _invincibility_monitor_label: Label = get_node_or_null("InvincibilityMonitor/Label") as Label
@onready var _life_flight: Control = $LifeFlight
@onready var _portrait_hit_timer: Timer = $PortraitHitTimer
@onready var _player: CharacterBody2D = get_tree().get_first_node_in_group(&"player")
@onready var _left_contents: VBoxContainer = $"../ScreenLayout/Columns/LeftHUD/Contents"
@onready var _normal_portrait: TextureRect = _left_contents.get_node("Portrait/Normal")
@onready var _hit_portrait: TextureRect = _left_contents.get_node("Portrait/Hit")
@onready var _keys: VBoxContainer = _left_contents.get_node("Keys")
@onready var _stats: VBoxContainer = $"../ScreenLayout/Columns/RightHUD/Stats"
@onready var _parry_status: Label = _keys.get_node("Combat/ParryStatus")
@onready var _riposte_status: Label = _keys.get_node("Combat/RiposteStatus")
@onready var _knife_label: Label = _keys.get_node("Skills/Knife")
@onready var _step_label: Label = _keys.get_node("Skills/Step")
@onready var _field_label: Label = _keys.get_node("Skills/Field")
@onready var _score_label: Label = _stats.get_node("Scores/Score")
@onready var _high_score_label: Label = _stats.get_node("Scores/HighScore")
@onready var _life_slot: MarginContainer = _stats.get_node("Life/StatusSlot")
@onready var _life_status: Label = _life_slot.get_node("LifeStatus")
@onready var _hearts: HFlowContainer = _stats.get_node("Life/Hearts")
@onready var _life_anchor: Marker2D = _player.get_node("LifeHudAnchor") if is_instance_valid(_player) else null
@onready var _energy_label: Label = _stats.get_node("Meters/TimeEnergy/EnergyLabel")
@onready var _clocks: Control = _stats.get_node("Meters/TimeEnergy/Clocks")
@onready var _invincible_label: Label = _stats.get_node_or_null("InvincibleStatus") as Label

var _score := 0
var _high_score := 0
var _score_config := ConfigFile.new()
var _scene_change_requested := false
var _level_navigation_enabled := false
var _campaign_enabled := false
var _life_flight_elapsed := -1.0
var _life_return_start := Vector2.ZERO


func _ready() -> void:
	_portrait_hit_timer.timeout.connect(_set_portrait_hit.bind(false))
	if is_instance_valid(_player):
		_player.life_lost.connect(_on_life_lost)
	if _score_config.load(SCORE_PATH) == OK:
		_high_score = maxi(int(_score_config.get_value("score", "best", 0)), 0)
	_high_score_label.text = "最高得分：%d" % _high_score


func _process(delta: float) -> void:
	_advance_life_flight(delta)
	if not is_instance_valid(_player):
		return
	if _invincible_label != null:
		_invincible_label.visible = _player.invincible_mode
	_update_invincibility_monitor()
	_update_life(_player.lives_left, _player.life_count)
	var remaining: float = _player.parry_cooldown_left
	_parry_status.text = "弹反就绪" if remaining <= 0.0 else "弹反冷却 %.1f s" % remaining
	_parry_status.modulate = Color(0.6, 0.8, 0.9) if remaining <= 0.0 else Color(0.9, 0.65, 0.4)
	var basic_attack := _player.get_node_or_null("BasicAttack") as BasicAttack
	_riposte_status.visible = basic_attack != null and basic_attack._parry_followup_left > 0.0 and not _player.is_dead
	var arts = _player.time_arts
	_energy_label.text = "时能  %d / %d" % [arts.energy, arts.CAPACITY]
	_clocks.energy = arts.energy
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


func set_invincibility_monitor_visible(enabled: bool) -> void:
	if _invincibility_monitor == null:
		return
	_invincibility_monitor.visible = enabled
	if enabled:
		_update_invincibility_monitor()


func toggle_invincibility_monitor() -> void:
	if _invincibility_monitor == null:
		return
	set_invincibility_monitor_visible(not _invincibility_monitor.visible)


func is_invincibility_monitor_visible() -> bool:
	return _invincibility_monitor != null and _invincibility_monitor.visible


func _update_invincibility_monitor() -> void:
	if _invincibility_monitor == null or not _invincibility_monitor.visible or _invincibility_monitor_label == null:
		return
	var entries: Array[String] = []
	var hurtbox: Hurtbox = _player.hurtbox if is_instance_valid(_player) else null
	if is_instance_valid(hurtbox):
		var sources := hurtbox.get_active_invincibility_sources()
		for source in sources:
			var remaining := hurtbox.get_invincibility_remaining(source)
			var duration_text := "持久" if is_inf(remaining) else "%.2fs" % remaining
			var display_name := Invincibility.source_display_name(source)
			var label_prefix := display_name if display_name == String(source) else "%s(%s)" % [display_name, String(source)]
			entries.append("%s %s" % [label_prefix, duration_text])
	if is_instance_valid(_player) and _player.invincible_mode:
		entries.append("无敌模式(invincible_mode) 持久")
	if entries.is_empty():
		_invincibility_monitor_label.text = "无敌帧：无"
		_invincibility_monitor_label.add_theme_color_override(&"font_color", Color(0.68, 0.78, 0.85, 0.9))
	else:
		_invincibility_monitor_label.text = "无敌帧：" + "  |  ".join(entries)
		_invincibility_monitor_label.add_theme_color_override(&"font_color", Color(0.45, 0.96, 1.0, 1.0))


func _update_life(remaining: int, capacity: int) -> void:
	var label := "生命  %d / %d" % [remaining, capacity]
	if label == _life_status.text and _hearts.get_child_count() >= capacity:
		return
	_life_status.text = label
	while _hearts.get_child_count() < capacity:
		var heart := TextureRect.new()
		heart.texture = HEART_TEXTURE
		heart.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hearts.add_child(heart)
	for heart in _hearts.get_children():
		heart.visible = heart.get_index() < remaining


func _on_life_lost() -> void:
	_set_portrait_hit(true)
	_portrait_hit_timer.start()
	_update_life(_player.lives_left, _player.life_count)
	if _player.lives_left == 0:
		_dock_life_status()
		return
	if _life_status.get_parent() == _life_slot:
		_life_slot.custom_minimum_size.y = _life_status.size.y
		_life_status.reparent(_life_flight, false)
	_life_status.reset_size()
	_life_flight_elapsed = 0.0
	_place_life_above_player()


func _set_portrait_hit(show_hit: bool) -> void:
	_normal_portrait.visible = not show_hit
	_hit_portrait.visible = show_hit


func _advance_life_flight(delta: float) -> void:
	if _life_flight_elapsed < 0.0:
		return
	if not is_instance_valid(_life_anchor):
		_dock_life_status()
		return
	var was_following := _life_flight_elapsed < LIFE_FOLLOW_SECONDS
	_life_flight_elapsed += delta
	if was_following:
		_place_life_above_player()
		_life_return_start = _life_status.position
	if _life_flight_elapsed >= LIFE_FOLLOW_SECONDS + LIFE_RETURN_SECONDS:
		_dock_life_status()
	elif _life_flight_elapsed >= LIFE_FOLLOW_SECONDS:
		var weight := smoothstep(0.0, LIFE_RETURN_SECONDS, _life_flight_elapsed - LIFE_FOLLOW_SECONDS)
		var destination := _life_slot.get_global_transform_with_canvas().origin
		_life_status.position = _life_return_start.lerp(destination, weight)


func _place_life_above_player() -> void:
	var head := _life_anchor.get_global_transform_with_canvas().origin
	_life_status.position = head - Vector2(_life_status.size.x * 0.5, _life_status.size.y)


func _dock_life_status() -> void:
	if _life_status.get_parent() != _life_slot:
		_life_status.reparent(_life_slot, false)
	_life_status.position = Vector2.ZERO
	_life_slot.custom_minimum_size.y = 0.0
	_life_flight_elapsed = -1.0


func record_defeat() -> void:
	restore_score(_score + 1)
	if _score > _high_score:
		_high_score = _score
		_high_score_label.text = "最高得分：%d" % _high_score
		_score_config.set_value("score", "best", _high_score)
		var error := _score_config.save(SCORE_PATH)
		if error != OK:
			push_warning("Could not save high score: %s" % error_string(error))


func current_score() -> int:
	return _score


func restore_score(score: int) -> void:
	_score = score
	_score_label.text = "得分：%d" % _score


func enable_save_hint() -> void:
	_campaign_enabled = true
	_keys.get_node("SaveMenu").show()


func show_result(title: String) -> void:
	_title.text = title
	var restart_hint := $Result/Center/Card/Copy/Restart as Label
	restart_hint.text = "按 R 键读取最近存档" if _can_retry_from_save() and CampaignSave.latest_slot() != 0 \
		else "按 R 键重新开始"
	_result.show()


func hide_result() -> void:
	_result.hide()


func enable_level_navigation() -> void:
	_level_navigation_enabled = true
	_keys.get_node("LevelSelect").show()
	$Result/Center/Card/Copy/LevelSelect.show()


func _unhandled_input(event: InputEvent) -> void:
	if _scene_change_requested:
		return
	var return_to_select := _level_navigation_enabled and event.is_action_pressed(&"ui_cancel")
	if not return_to_select and (not _result.visible or not event.is_action_pressed(&"restart")):
		return
	_scene_change_requested = true
	get_viewport().set_input_as_handled()
	if return_to_select:
		_change_scene.call_deferred(LEVEL_SELECT_SCENE)
	else:
		_restart.call_deferred()


func _restart() -> void:
	if _can_retry_from_save():
		var slot := CampaignSave.latest_slot()
		if slot != 0:
			var juice := get_node("/root/Juice")
			if CampaignSave.load_into(get_tree(), slot) == OK:
				juice.reset_feedback()
				return
	_change_scene()


func _can_retry_from_save() -> bool:
	return _campaign_enabled and is_instance_valid(_player) and _player.is_dead


func _change_scene(scene_path := "") -> void:
	get_node("/root/Juice").reset_feedback()
	var was_paused := get_tree().paused
	get_tree().paused = false
	var result := get_tree().reload_current_scene() if scene_path.is_empty() \
		else get_tree().change_scene_to_file(scene_path)
	if result != OK:
		get_tree().paused = was_paused
		_scene_change_requested = false
		push_error("Could not change level: %s" % error_string(result))
