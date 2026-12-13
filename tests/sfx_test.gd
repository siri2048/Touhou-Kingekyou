extends SceneTree

const PLAYER := preload("res://player/player.tscn")
const DUMMY := preload("res://enemies/dummy_enemy.tscn")

var checks := 0
var failures := 0
var played_events: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _on_sfx_played(id: StringName, pitch_scale: float, volume_db: float) -> void:
	played_events.append({
		"id": id,
		"pitch_scale": pitch_scale,
		"volume_db": volume_db,
	})


func _count_id(id: StringName) -> int:
	var total := 0
	for ev in played_events:
		if ev["id"] == id:
			total += 1
	return total


func _pitches_for(id: StringName) -> Array[float]:
	var result: Array[float] = []
	for ev in played_events:
		if ev["id"] == id:
			result.append(float(ev["pitch_scale"]))
	return result


func _clear_events(sfx: Node) -> void:
	played_events.clear()
	sfx.reset_cooldowns()


func _send_jump(pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_SPACE
	ev.physical_keycode = KEY_SPACE
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	if pressed:
		Input.action_press(&"jump")
	else:
		Input.action_release(&"jump")


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false

	var sfx := root.get_node_or_null("Sfx")
	check(sfx != null, "Sfx autoload exists")
	if sfx == null:
		print("SFX_TEST checks=%d failures=%d" % [checks, failures])
		quit(1)
		return

	sfx.sfx_played.connect(_on_sfx_played)

	# 1. 配置完整性与播放器池 pause 模式检查。
	var expected_ids: Array[StringName] = [
		&"combat_sword_light",
		&"combat_hit_enemy",
		&"combat_parry",
		&"combat_warning",
		&"ancient_sword_thrust",
		&"enemy_slash",
		&"player_hurt",
		&"move_dash",
		&"move_jump",
		&"move_land_heavy",
		&"barrel_rolling",
		&"barrel_hit_wall",
		&"barrel_break",
		&"generate_fire",
		&"fire_burning",
		&"heart_pickup",
		&"max_health_pickup",
		&"skill_pickup",
	]
	check(sfx.process_mode == Node.PROCESS_MODE_ALWAYS, "Sfx autoload runs during pause/hitstop")
	for id in expected_ids:
		check(sfx.has_sfx(id), "Sfx has registered id: %s" % id)
	var sword_stream := load("res://assets/sfx/sword_swing_01.wav") as AudioStream
	check(sword_stream != null and sword_stream.get_length() <= 1.01,
		"sword_swing_01.wav loads and is truncated to <= 1.0s")
	var pool_count := 0
	var all_always := true
	for child in sfx.get_children():
		if child is AudioStreamPlayer:
			pool_count += 1
			if child.process_mode != Node.PROCESS_MODE_ALWAYS:
				all_always = false
	check(pool_count >= 16 and all_always, "Sfx has 16+ AudioStreamPlayers all with PROCESS_MODE_ALWAYS")

	# 构建测试场地。
	var arena := Node2D.new()
	root.add_child(arena)
	current_scene = arena

	var floor_body := StaticBody2D.new()
	floor_body.position.y = 16.0
	var floor_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(1600.0, 32.0)
	floor_shape.shape = rectangle
	floor_body.add_child(floor_shape)
	arena.add_child(floor_body)

	var player := PLAYER.instantiate() as CharacterBody2D
	arena.add_child(player)
	var dummy := DUMMY.instantiate() as EnemyBase
	dummy.position = Vector2(40.0, 0.0)
	arena.add_child(dummy)
	var attack := player.get_node("BasicAttack") as BasicAttack
	await physics_frame
	await physics_frame

	# 2. 地面跳跃与二段跳不播放 move_jump 音效。
	player.position = Vector2(0.0, 0.0)
	player.velocity = Vector2.ZERO
	for _f in range(5):
		await physics_frame
	_clear_events(sfx)
	_send_jump(true)
	await physics_frame
	_send_jump(false)
	await physics_frame
	check(_count_id(&"move_jump") == 0, "ground jump does not play move_jump")
	_clear_events(sfx)
	_send_jump(true)
	await physics_frame
	_send_jump(false)
	await physics_frame
	check(_count_id(&"move_jump") == 0, "double jump does not play move_jump")

	# 3. 冲刺音效。
	player.position = Vector2(0.0, 0.0)
	player.velocity = Vector2.ZERO
	player.dash_time_left = player.dash_capacity
	for _f in range(5):
		await physics_frame
	_clear_events(sfx)
	Input.action_press(&"move_right")
	Input.action_press(&"dash")
	await physics_frame
	await physics_frame
	Input.action_release(&"dash")
	Input.action_release(&"move_right")
	check(_count_id(&"move_dash") == 1, "dash plays move_dash once")
	player.is_dashing = false
	player.velocity = Vector2.ZERO
	for _f in range(4):
		await physics_frame

	# 4. 普攻 1/2 段挥剑 + 命中敌人 + 高频节流。
	player.position = Vector2(0.0, 0.0)
	player.velocity = Vector2.ZERO
	player.animated_sprite.flip_h = true
	dummy.position = Vector2(40.0, 0.0)
	for _f in range(5):
		await physics_frame
	_clear_events(sfx)
	attack._start_attack(1, Vector2.RIGHT)
	for _f in range(15):
		await physics_frame
		if not attack.is_attacking:
			break
	check(_count_id(&"combat_sword_light") >= 1, "basic attack step 1 plays combat_sword_light")
	check(_count_id(&"combat_hit_enemy") >= 1, "hitting dummy plays combat_hit_enemy")
	attack.cancel_attack()
	_clear_events(sfx)
	attack._start_attack(2, Vector2.RIGHT)
	await physics_frame
	check(_count_id(&"combat_sword_light") >= 1, "basic attack step 2 plays combat_sword_light")
	attack.cancel_attack()

	# 同帧高频命中节流。
	_clear_events(sfx)
	var p1: AudioStreamPlayer = sfx.play(&"combat_hit_enemy")
	var p2: AudioStreamPlayer = sfx.play(&"combat_hit_enemy")
	check(p1 != null and p2 == null and _count_id(&"combat_hit_enemy") == 1,
		"combat_hit_enemy is throttled by min_interval")

	# 5. 弹反成功音效。
	_clear_events(sfx)
	player._on_parried(AttackData.new(), dummy, player.global_position)
	check(_count_id(&"combat_parry") == 1, "parry success plays combat_parry")

	# 5b. 玩家受伤音效（保留足够生命以便后续测试继续运行）。
	var saved_lives: int = player.lives_left
	player.lives_left = 2
	_clear_events(sfx)
	player._on_damaged(AttackData.new(), dummy, player.global_position)
	check(_count_id(&"player_hurt") == 1, "taking damage plays player_hurt")
	player.lives_left = saved_lives
	player.hurtbox.revoke_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION)

	# 6a. 下冲砸地不播放 move_land_heavy。
	player.position = Vector2(0.0, -70.0)
	player.velocity = Vector2.ZERO
	player.dash_time_left = player.dash_capacity
	await physics_frame
	_clear_events(sfx)
	Input.action_press(&"move_down")
	Input.action_press(&"dash")
	await physics_frame
	await physics_frame
	Input.action_release(&"dash")
	Input.action_press(&"attack")
	await physics_frame
	await physics_frame
	Input.action_release(&"attack")
	Input.action_release(&"move_down")
	for _i in range(30):
		if player.is_on_floor():
			break
		await physics_frame
	check(player.is_on_floor() and _count_id(&"move_land_heavy") == 0,
		"dive slam does not play move_land_heavy")

	# 6b. 高速无砸地重落地不播放 move_land_heavy。
	player.position = Vector2(0.0, -18.0)
	player.velocity = Vector2(0.0, 380.0)
	await physics_frame
	_clear_events(sfx)
	for _i in range(15):
		if player.is_on_floor():
			break
		await physics_frame
	check(player.is_on_floor() and _count_id(&"move_land_heavy") == 0,
		"high speed landing does not play move_land_heavy")

	# 6c. 低高度轻落不触发 move_land_heavy。
	player.position = Vector2(0.0, -10.0)
	player.velocity = Vector2(0.0, 20.0)
	await physics_frame
	_clear_events(sfx)
	for _i in range(20):
		if player.is_on_floor():
			break
		await physics_frame
	check(player.is_on_floor() and _count_id(&"move_land_heavy") == 0,
		"low speed landing does not play move_land_heavy")

	# 7. 随机音高偏移范围与非恒定性检查。
	_clear_events(sfx)
	var sample_pitches: Array[float] = []
	var in_range := true
	for _i in range(12):
		sfx.reset_cooldowns()
		sfx.play(&"combat_sword_light")
	for p in _pitches_for(&"combat_sword_light"):
		sample_pitches.append(p)
		if p < 0.93 - 0.0001 or p > 1.07 + 0.0001:
			in_range = false
	check(sample_pitches.size() == 12 and in_range,
		"combat_sword_light pitch samples stay within [0.93, 1.07]")
	var has_variation := false
	for i in range(1, sample_pitches.size()):
		if not is_equal_approx(sample_pitches[i], sample_pitches[0]):
			has_variation = true
			break
	check(has_variation, "combat_sword_light pitch samples vary randomly")

	# 8. 循环音效播放、暂停与停止检查（barrel_rolling）。
	_clear_events(sfx)
	var loop_key := &"test_barrel_roll_loop"
	var loop_player: AudioStreamPlayer = sfx.play_loop(&"barrel_rolling", loop_key, 1.0, 0.0)
	check(loop_player != null and loop_player.process_mode == Node.PROCESS_MODE_ALWAYS,
		"play_loop creates always-processing AudioStreamPlayer")
	check(sfx.is_loop_playing(loop_key) and _count_id(&"barrel_rolling") == 1,
		"play_loop starts barrel_rolling and emits sfx_played once")
	sfx.play_loop(&"barrel_rolling", loop_key, 1.12, 0.0)
	check(_count_id(&"barrel_rolling") == 1 and is_equal_approx(loop_player.pitch_scale, 1.12),
		"repeated play_loop updates pitch without re-emitting sfx_played")
	sfx.update_loop(loop_key, 1.0, 0.0, true)
	check(not sfx.is_loop_playing(loop_key) and loop_player.stream_paused,
		"update_loop with paused=true pauses barrel_rolling")
	sfx.update_loop(loop_key, 0.95, 0.0, false)
	check(sfx.is_loop_playing(loop_key) and is_equal_approx(loop_player.pitch_scale, 0.95),
		"update_loop with paused=false resumes barrel_rolling")
	sfx.stop_loop(loop_key)
	check(not sfx.is_loop_playing(loop_key), "stop_loop stops barrel_rolling")

	sfx.sfx_played.disconnect(_on_sfx_played)
	arena.queue_free()
	print("SFX_TEST checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
