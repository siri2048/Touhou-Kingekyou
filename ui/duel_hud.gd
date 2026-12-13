extends CanvasLayer

const CampaignSave := preload("res://common/campaign_save.gd")

const SCORE_PATH := "user://high_score.cfg"
const LEVEL_SELECT_SCENE := "res://ui/level_select.tscn"
const LIFE_FOLLOW_SECONDS := 1.0
const LIFE_RETURN_SECONDS := 0.45
const MAX_HEART_POP_SECONDS := 0.22
const MAX_HEART_FLY_SECONDS := 0.50

@onready var _overlay: ColorRect = $PauseOverlay
@onready var _settings: PanelContainer = $PauseOverlay/Center/SettingsPage
@onready var _result: Control = $Result
@onready var _title: Label = $Result/Center/Card/Copy/Title
@onready var _result_map_button: Button = $Result/Center/Card/Copy/MapButton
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
@onready var _berries: Control = _stats.get_node("Strawberries")
@onready var _riposte_status: Control = _keys.get_node("Controls/Combat/RiposteStatus")
@onready var _knife_label: Label = _stats.get_node("Skills/Knife/Text")
@onready var _step_label: Label = _stats.get_node("Skills/Step/Text")
@onready var _field_label: Label = _stats.get_node("Skills/Field/Text")
@onready var _life_slot: MarginContainer = _stats.get_node("Life/StatusSlot")
@onready var _life_status: Label = _life_slot.get_node("LifeStatus")
@onready var _hearts: HeartBar = _stats.get_node("Life/Hearts")
@onready var _life_anchor: Marker2D = _player.get_node("LifeHudAnchor") if is_instance_valid(_player) else null
@onready var _energy_label: Label = _stats.get_node("Meters/TimeEnergy/EnergyLabel")
@onready var _clocks: Control = _stats.get_node("Meters/TimeEnergy/Clocks")
@onready var _invincible_label: Label = _stats.get_node_or_null("InvincibleStatus") as Label

var _flying_berries := 0
var _shown_skills := -1
var _locked_icon := ShaderMaterial.new()
var _was_paused := false
var _score := 0
var _high_score := 0
var _score_config := ConfigFile.new()
var _scene_change_requested := false
var _level_navigation_enabled := false
var _campaign_enabled := false
var _life_flight_elapsed := -1.0
var _life_return_start := Vector2.ZERO
var _hidden_max_life_slots: int = 0
var _hidden_heal_lives: int = 0
var _max_heart_flights: Array[Dictionary] = []


func _align_stats() -> void:
	_stats.offset_top = _stats.position.x


func _ready() -> void:
	_stats.get_parent().resized.connect(_align_stats, CONNECT_DEFERRED)
	_align_stats()
	var grayscale := Shader.new()
	grayscale.code = """
shader_type canvas_item;
void fragment() {
	float gray = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114)) * 0.65;
	COLOR = vec4(vec3(gray), COLOR.a);
}
"""
	_locked_icon.shader = grayscale
	_settings.closed.connect(_resume)
	_settings.level_select_requested.connect(_return_to_map)
	_result_map_button.pressed.connect(_return_to_map)
	_portrait_hit_timer.timeout.connect(_set_portrait_hit.bind(false))
	if is_instance_valid(_player):
		_player.strawberry_collected.connect(_on_strawberry_collected)
		_player.life_lost.connect(_on_life_lost)
		_player.max_life_gained.connect(_on_max_life_gained)
	if _score_config.load(SCORE_PATH) == OK:
		_high_score = maxi(int(_score_config.get_value("score", "best", 0)), 0)


func _process(delta: float) -> void:
	_advance_life_flight(delta)
	_advance_max_heart_flights(delta)
	if not is_instance_valid(_player):
		return
	_berries.set_count(_player.strawberries.size() - _flying_berries)
	if _invincible_label != null:
		_invincible_label.visible = _player.invincible_mode
	_update_invincibility_monitor()
	_update_life(maxi(0, _player.lives_left - _hidden_heal_lives), maxi(1, _player.life_count - _hidden_max_life_slots))
	var basic_attack := _player.get_node_or_null("BasicAttack") as BasicAttack
	_riposte_status.visible = basic_attack != null and basic_attack._parry_followup_left > 0.0 and not _player.is_dead
	var arts = _player.time_arts
	_energy_label.text = "时能  %d / %d" % [arts.energy, arts.CAPACITY]
	_clocks.energy = arts.energy
	if _shown_skills != arts.unlocked_skills:
		_shown_skills = arts.unlocked_skills
		for label: Label in [_knife_label, _step_label, _field_label]:
			var icon := label.get_node("../Icon") as Control
			var unlocked: bool = arts.has_skill(icon.get("skill"))
			icon.material = null if unlocked else _locked_icon
			label.self_modulate = Color.WHITE if unlocked else Color("999999")
	if not arts.has_skill(0):
		_knife_label.text = "未解锁"
	elif arts.knife_cast_left > 0.0:
		_knife_label.text = "离剑之见 · 施法中"
	elif arts.has_active_knives():
		_knife_label.text = "离剑之见 · 飞刀在场"
	else:
		_knife_label.text = "离剑之见 · %d 时能" % arts.knife_cost
	if not arts.has_skill(1):
		_step_label.text = "未解锁"
	elif arts.step_cast_left > 0.0:
		_step_label.text = "停时瞬步 · 施法中"
	else:
		_step_label.text = "停时瞬步 · %.1f s 冲刺" % arts.step_dash_cost
	if not arts.has_skill(2):
		_field_label.text = "未解锁"
	elif arts.field_cast_left > 0.0:
		_field_label.text = "个人空间 · 施法中"
	elif arts.field_left > 0.0:
		_field_label.text = "个人空间 · %.1f s" % arts.field_left
	else:
		_field_label.text = "个人空间 · %d 时能" % arts.field_cost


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
	if label == _life_status.text and _hearts.remaining_lives == remaining and _hearts.max_lives == capacity:
		return
	_life_status.text = label
	_hearts.set_lives(remaining, capacity)


func _on_life_lost() -> void:
	_set_portrait_hit(true)
	_portrait_hit_timer.start()
	_update_life(maxi(0, _player.lives_left - _hidden_heal_lives), maxi(1, _player.life_count - _hidden_max_life_slots))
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


func _on_strawberry_collected(world_pos: Vector2) -> void:
	_flying_berries += 1
	var count: int = _player.strawberries.size()
	var icon: TextureRect = _berries.create_icon()
	_life_flight.add_child(icon)
	icon.global_position = get_viewport().get_canvas_transform() * world_pos - icon.pivot_offset
	icon.scale = Vector2.ONE * 0.5
	var pop := icon.global_position + Vector2.UP * 30.0
	var tween := icon.create_tween()
	tween.tween_property(icon, "global_position", pop, MAX_HEART_POP_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(icon, "scale", Vector2.ONE * 1.24, MAX_HEART_POP_SECONDS)
	tween.tween_method(func(t: float) -> void:
		var dest: Vector2 = _berries.global_position + _berries.slot_position(count - 1, count)
		icon.global_position = _max_heart_flight_position(pop, dest, t)
	, 0.0, 1.0, MAX_HEART_FLY_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(icon, "scale", Vector2.ONE, MAX_HEART_FLY_SECONDS)
	await tween.finished
	_flying_berries -= 1
	icon.queue_free()


func _on_max_life_gained(pickup_world_pos: Vector2, amount: int, healed: bool) -> void:
	if not is_instance_valid(_player) or _hearts == null or _life_flight == null:
		return
	var tex := _hearts.get_full_heart_texture() if healed else _hearts.get_empty_heart_texture()
	var heart_sz := _hearts.heart_size
	var canvas_origin := get_viewport().get_canvas_transform() * pickup_world_pos
	for i in range(amount):
		var target_capacity: int = int(_player.life_count) - amount + 1 + i
		var target_index := target_capacity - 1
		_hidden_max_life_slots += 1
		if healed:
			_hidden_heal_lives += 1

		var icon := TextureRect.new()
		icon.name = "FlyingHeartSlot"
		icon.add_to_group(&"hud_flying_hearts")
		icon.texture = tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.size = heart_sz
		icon.pivot_offset = heart_sz * 0.5
		icon.scale = Vector2(0.5, 0.5)
		var start_pos := canvas_origin - heart_sz * 0.5 + Vector2(float(i) * 10.0, 0.0)
		icon.position = start_pos
		_life_flight.add_child(icon)

		_max_heart_flights.append({
			"icon": icon,
			"start_pos": start_pos,
			"pop_pos": start_pos + Vector2(0.0, -30.0),
			"target_index": target_index,
			"target_capacity": target_capacity,
			"healed": healed,
			"elapsed": 0.0,
		})
	_update_life(maxi(0, _player.lives_left - _hidden_heal_lives), maxi(1, _player.life_count - _hidden_max_life_slots))


func _advance_max_heart_flights(delta: float) -> void:
	if _max_heart_flights.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for flight in _max_heart_flights:
		var raw_icon: Variant = flight.get("icon")
		if not is_instance_valid(raw_icon):
			_hidden_max_life_slots = maxi(0, _hidden_max_life_slots - 1)
			if bool(flight.get("healed", false)):
				_hidden_heal_lives = maxi(0, _hidden_heal_lives - 1)
			continue
		var icon := raw_icon as TextureRect
		var elapsed := float(flight.get("elapsed", 0.0)) + delta
		flight["elapsed"] = elapsed
		var start_pos: Vector2 = flight["start_pos"]
		var pop_pos: Vector2 = flight["pop_pos"]
		var target_index := int(flight["target_index"])
		var target_capacity := int(flight["target_capacity"])
		var dest := _hearts.predict_heart_slot_global_position(target_index, target_capacity)

		if elapsed < MAX_HEART_POP_SECONDS:
			var t := clampf(elapsed / MAX_HEART_POP_SECONDS, 0.0, 1.0)
			var ease_t := 1.0 - pow(1.0 - t, 3.0)
			icon.position = start_pos.lerp(pop_pos, ease_t)
			var s := lerpf(0.5, 1.24, ease_t)
			icon.scale = Vector2(s, s)
			remaining.append(flight)
		elif elapsed < MAX_HEART_POP_SECONDS + MAX_HEART_FLY_SECONDS:
			var t := clampf((elapsed - MAX_HEART_POP_SECONDS) / MAX_HEART_FLY_SECONDS, 0.0, 1.0)
			var ease_t := t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
			icon.position = _max_heart_flight_position(pop_pos, dest, ease_t)
			var s := lerpf(1.24, 1.0, ease_t)
			icon.scale = Vector2(s, s)
			remaining.append(flight)
		else:
			_hidden_max_life_slots = maxi(0, _hidden_max_life_slots - 1)
			if bool(flight.get("healed", false)):
				_hidden_heal_lives = maxi(0, _hidden_heal_lives - 1)
			icon.queue_free()
			if is_instance_valid(_player):
				_update_life(maxi(0, _player.lives_left - _hidden_heal_lives), maxi(1, _player.life_count - _hidden_max_life_slots))
			_hearts.pulse_heart(target_index)
	_max_heart_flights = remaining


func _max_heart_flight_position(start: Vector2, dest: Vector2, weight: float) -> Vector2:
	var travel := dest - start
	var side := travel.normalized().orthogonal()
	if side.y > 0.0:
		side = -side
	var arc := clampf(travel.length() * 0.38, 65.0, 160.0)
	var control_a := start + travel * 0.18 + side * arc
	var control_b := start + travel * 0.72 + side * arc * 0.65
	return start.bezier_interpolate(control_a, control_b, dest, weight)


func record_defeat() -> void:
	restore_score(_score + 1)
	if _score > _high_score:
		_high_score = _score
		_score_config.set_value("score", "best", _high_score)
		var error := _score_config.save(SCORE_PATH)
		if error != OK:
			push_warning("Could not save high score: %s" % error_string(error))


func current_score() -> int:
	return _score


func restore_score(score: int) -> void:
	_score = score


func enable_campaign_mode() -> void:
	_campaign_enabled = true


func show_result(title: String) -> void:
	_title.text = title
	var restart_hint := $Result/Center/Card/Copy/Restart
	restart_hint.text = "按 R 键读取最近存档" if _can_retry_from_save() and CampaignSave.latest_slot() != 0 \
		else "按 R 键重新开始"
	_result.show()
	if _result_map_button.visible and not _overlay.visible and not _scene_change_requested:
		_result_map_button.grab_focus()


func hide_result() -> void:
	_result.hide()


func enable_level_navigation() -> void:
	_level_navigation_enabled = true
	_keys.get_node("Settings").show()
	$Result/Center/Card/Copy/Settings.show()
	_result_map_button.show()


func _unhandled_input(event: InputEvent) -> void:
	if _scene_change_requested:
		return
	if _overlay.visible:
		return
	if _level_navigation_enabled and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_was_paused = get_tree().paused
		get_tree().paused = true
		_overlay.show()
		_settings.open(true)
	elif _result_map_button.is_visible_in_tree() and event is InputEventKey and event.pressed \
			and not event.echo and event.physical_keycode == KEY_J:
		get_viewport().set_input_as_handled()
		_return_to_map()
	elif _result.visible and event.is_action_pressed(&"restart"):
		get_viewport().set_input_as_handled()
		_scene_change_requested = true
		_restart.call_deferred()


func _resume() -> void:
	_overlay.hide()
	get_tree().paused = _was_paused
	if _result_map_button.is_visible_in_tree():
		_result_map_button.grab_focus()


func _return_to_map() -> void:
	if not _scene_change_requested:
		_scene_change_requested = true
		_open_map.call_deferred()


func _open_map() -> void:
	var scene := get_tree().current_scene
	if not scene.has_method(&"show_checkpoint_map"):
		_change_scene(LEVEL_SELECT_SCENE)
		return
	_settings.hide()
	_result_map_button.release_focus()
	scene.show_checkpoint_map(_close_map)


func _close_map() -> void:
	_scene_change_requested = false
	if _overlay.visible:
		_settings.open(true)
	elif _result_map_button.is_visible_in_tree():
		_result_map_button.grab_focus()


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
	var result: Error
	if not scene_path.is_empty():
		result = get_tree().change_scene_to_file(scene_path)
	elif get_tree().current_scene.has_method(&"restart_stage"):
		result = get_tree().current_scene.restart_stage()
	else:
		result = get_tree().reload_current_scene()
	if result != OK:
		get_tree().paused = was_paused
		_scene_change_requested = false
		push_error("Could not change level: %s" % error_string(result))
