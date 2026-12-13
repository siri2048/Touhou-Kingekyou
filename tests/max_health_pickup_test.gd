extends SceneTree

const PICKUP_SCENE := preload("res://common/max_health_pickup.tscn")
const HEART_SCENE := preload("res://common/heart_pickup.tscn")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: " + label)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run() -> void:
	change_scene_to_file("res://ui/main.tscn")
	await scene_changed
	await _frames(4)

	var world := current_scene
	var player := world.get_node("Player") as CharacterBody2D
	var basic_attack := player.get_node("BasicAttack") as BasicAttack
	var hud := world.get_node("DuelHUD")
	var heart_bar := hud._hearts as HeartBar
	var sfx := root.get_node_or_null("Sfx")

	var dummy := world.get_node_or_null(^"DummyEnemy")
	if dummy != null:
		dummy.queue_free()
	for sp in get_nodes_in_group(&"skill_pickups"):
		if is_instance_valid(sp):
			sp.queue_free()
	player.set_physics_process(false)
	player.set_process_input(false)
	player.invincible_mode = true
	player.life_count = 3
	player.lives_left = 2
	await _frames(2)
	await process_frame
	await process_frame
	check(heart_bar.max_lives == 3 and heart_bar.remaining_lives == 2,
		"initial HeartBar shows 2 / 3 (got %d / %d)" % [heart_bar.remaining_lives, heart_bar.max_lives])

	# 1. 验证道具不受重力影响，上下缓慢漂浮，并播放 6 帧横向动画。
	var pickup := PICKUP_SCENE.instantiate() as Node2D
	pickup.position = Vector2(player.global_position.x + 180.0, -80.0)
	world.add_child(pickup)
	await process_frame
	var start_y := pickup.position.y
	var sprite := pickup.get_node("Sprite") as Sprite2D
	check(sprite != null and sprite.hframes == 6 and sprite.texture != null
		and sprite.texture.resource_path.ends_with("max_health_object.png"),
		"MaxHealthPickup uses 6-frame horizontal max_health_object.png spritesheet")

	var min_y := start_y
	var max_y := start_y
	var seen_frames: Dictionary = {}
	for _i in range(90):
		await physics_frame
		min_y = minf(min_y, pickup.position.y)
		max_y = maxf(max_y, pickup.position.y)
		seen_frames[sprite.frame] = true
	check(min_y < start_y - 2.0 and max_y > start_y + 2.0
		and absf((min_y + max_y) * 0.5 - start_y) < 3.0,
		"MaxHealthPickup floats gently up and down without falling (min=%.1f, max=%.1f, base=%.1f)" % [min_y, max_y, start_y])
	check(seen_frames.size() >= 5, "MaxHealthPickup cycles through 6-frame animation (seen=%d)" % seen_frames.size())

	# 2. 身体触碰不会触发 MaxHealthPickup。
	var pickup_world_pos := pickup.global_position
	player.global_position = pickup_world_pos + Vector2(0.0, 28.0)
	await _frames(4)
	check(is_instance_valid(pickup) and player.life_count == 3 and player.lives_left == 2,
		"touching MaxHealthPickup with player body does NOT trigger it")

	# 3. 非普攻攻击（如非 BasicAttack 来源的 Hitbox）会被静默忽略。
	var mock_box := Hitbox.new()
	mock_box.owner_actor = player
	mock_box.is_basic_slash = false
	var blocked_events: Array[int] = []
	mock_box.attack_blocked.connect(func(_d, _p): blocked_events.append(1))
	world.add_child(mock_box)
	var hb := pickup.get_node("Hurtbox") as Hurtbox
	var mock_data := AttackData.new()
	mock_data.damage = 10
	var mock_landed := hb.receive_hit(mock_data, player, pickup.global_position, Vector2.RIGHT, mock_box)
	mock_box.queue_free()
	check(not mock_landed and blocked_events.is_empty() and is_instance_valid(pickup) and player.life_count == 3,
		"non-basic-attack hit is silently ignored without blocking or consuming MaxHealthPickup")

	# 4. 玩家普攻命中后触发：heart_pickup 音效、竖向细长亮红光粒子、UI 红心槽弹出并飞入新槽位。
	var sfx_events: Array[StringName] = []
	var sfx_listener := func(id: StringName, _pitch: float, _vol: float) -> void:
		sfx_events.append(id)
	if sfx != null:
		sfx.reset_cooldowns()
		sfx.sfx_played.connect(sfx_listener)

	pickup_world_pos = pickup.global_position
	player.global_position = pickup_world_pos + Vector2(-42.0, 28.0)
	player.animated_sprite.flip_h = true
	var expected_canvas_start := world.get_viewport().get_canvas_transform() * pickup_world_pos
	var expected_dest := heart_bar.predict_heart_slot_global_position(3, 4)

	basic_attack._start_attack(1, Vector2.RIGHT)
	for _i in range(18):
		await physics_frame
		if not is_instance_valid(pickup):
			break
	if sfx != null:
		sfx.sfx_played.disconnect(sfx_listener)

	check(not is_instance_valid(pickup), "player basic attack triggers and consumes MaxHealthPickup")
	check(player.life_count == 4 and player.lives_left == 4,
		"MaxHealthPickup increases player max lives and fully heals (lives=%d/%d)" % [player.lives_left, player.life_count])
	check(sfx_events.has(&"max_health_pickup"), "MaxHealthPickup plays max_health_pickup SFX")

	var fx_nodes := get_nodes_in_group(&"heart_heal_particles")
	check(not fx_nodes.is_empty(), "MaxHealthPickup spawns shared heart heal particles")
	if not fx_nodes.is_empty():
		var p := fx_nodes[fx_nodes.size() - 1] as CPUParticles2D
		check(p != null
			and p.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR
			and p.texture != null and p.texture.get_width() < p.texture.get_height()
			and p.texture.get_height() == 64
			and p.gravity == Vector2.ZERO
			and is_zero_approx(p.initial_velocity_max),
			"MaxHealthPickup particles match HeartPickup (slender vertical 24x64, LINEAR, zero-gravity, stationary)")

	var flying := get_nodes_in_group(&"hud_flying_hearts")
	check(flying.size() == 1, "basic-attack pickup spawns 1 flying UI heart slot")
	check(heart_bar.max_lives == 3 and heart_bar.remaining_lives == 3,
		"HeartBar refills existing hearts immediately but waits for the new slot")
	if flying.size() == 1:
		var icon := flying[0] as TextureRect
		var icon_center := icon.position + icon.size * 0.5
		check(icon_center.distance_to(expected_canvas_start) < 60.0,
			"flying heart slot pops near pickup screen position (icon=%s, expected=%s)" % [icon_center, expected_canvas_start])
		check(icon.texture == heart_bar.get_full_heart_texture(),
			"flying heart slot uses full heart texture when also_heal=true")

	var arc_start := Vector2(100.0, 300.0)
	var arc_end := Vector2(100.0, 30.0)
	var arc_mid: Vector2 = hud._max_heart_flight_position(arc_start, arc_end, 0.5)
	check(absf(arc_mid.x - arc_start.x) > 40.0,
		"heart flight visibly curves even when the target is directly above")
	check(hud._max_heart_flight_position(arc_start, arc_end, 0.0).is_equal_approx(arc_start)
		and hud._max_heart_flight_position(arc_start, arc_end, 1.0).is_equal_approx(arc_end),
		"curved heart flight preserves exact endpoints")

	var deadline_ms := Time.get_ticks_msec() + 2500
	var last_icon_pos := Vector2.ZERO
	while Time.get_ticks_msec() < deadline_ms and not get_nodes_in_group(&"hud_flying_hearts").is_empty():
		var current_flying := get_nodes_in_group(&"hud_flying_hearts")
		if not current_flying.is_empty():
			last_icon_pos = (current_flying[0] as TextureRect).position
		await process_frame
	await process_frame
	check(get_nodes_in_group(&"hud_flying_hearts").is_empty(),
		"flying heart slot finishes and removes itself on arrival")
	check(last_icon_pos.distance_to(expected_dest) < 40.0,
		"flying heart slot travels to the next HeartBar slot position (last=%s, dest=%s)" % [last_icon_pos, expected_dest])
	check(heart_bar.max_lives == 4 and heart_bar.remaining_lives == 4,
		"HeartBar updates to 4 / 4 upon arrival of the flying heart slot (got %d / %d)" % [heart_bar.remaining_lives, heart_bar.max_lives])

	# 5. 验证 also_heal = false 时由普攻触发仅增加上限且飞出空心槽位。
	basic_attack.cancel_attack()
	var empty_pickup := PICKUP_SCENE.instantiate() as Node2D
	empty_pickup.also_heal = false
	empty_pickup.position = player.global_position + Vector2(42.0, -28.0)
	world.add_child(empty_pickup)
	await _frames(2)
	basic_attack._start_attack(1, Vector2.RIGHT)
	for _i in range(18):
		await physics_frame
		if not is_instance_valid(empty_pickup):
			break
	check(not is_instance_valid(empty_pickup) and player.life_count == 5 and player.lives_left == 4,
		"also_heal=false increases max lives without healing current lives (lives=%d/%d)" % [player.lives_left, player.life_count])
	var empty_flying := get_nodes_in_group(&"hud_flying_hearts")
	check(empty_flying.size() == 1 and (empty_flying[0] as TextureRect).texture == heart_bar.get_empty_heart_texture(),
		"also_heal=false flies the empty heart slot texture")

	# 6. 验证可放置预制场景 heart_pickup.tscn 支持悬空漂浮模式（affected_by_gravity = false）。
	var placed_heart := HEART_SCENE.instantiate() as CharacterBody2D
	placed_heart.affected_by_gravity = false
	placed_heart.position = Vector2(player.global_position.x - 160.0, -90.0)
	world.add_child(placed_heart)
	await process_frame
	var heart_base_y := placed_heart.position.y
	var h_min_y := heart_base_y
	var h_max_y := heart_base_y
	for _i in range(120):
		await physics_frame
		h_min_y = minf(h_min_y, placed_heart.position.y)
		h_max_y = maxf(h_max_y, placed_heart.position.y)
	check(h_min_y < heart_base_y - 1.5 and h_max_y > heart_base_y + 1.5
		and absf((h_min_y + h_max_y) * 0.5 - heart_base_y) < 3.0,
		"heart_pickup.tscn supports floating mode without gravity (min=%.1f, max=%.1f)" % [h_min_y, h_max_y])

	# 7. 验证技能拾取触发 skill_pickup 音效。
	var skill_script := preload("res://common/skill_pickup.gd")
	var skill_node := Node2D.new()
	skill_node.set_script(skill_script)
	skill_node.skill = 0
	world.add_child(skill_node)
	var skill_sfx_events: Array[StringName] = []
	var skill_sfx_listener := func(id: StringName, _pitch: float, _vol: float) -> void:
		skill_sfx_events.append(id)
	if sfx != null:
		sfx.reset_cooldowns()
		sfx.sfx_played.connect(skill_sfx_listener)
	var slash_box := Hitbox.new()
	slash_box.owner_actor = player
	slash_box.is_basic_slash = true
	world.add_child(slash_box)
	var skill_data := AttackData.new()
	skill_data.damage = 1
	skill_node.hurtbox.receive_hit(skill_data, player, skill_node.global_position, Vector2.RIGHT, slash_box)
	slash_box.queue_free()
	if sfx != null:
		sfx.sfx_played.disconnect(skill_sfx_listener)
	check(skill_node.struck and skill_sfx_events.has(&"skill_pickup"),
		"SkillPickup hit by basic slash plays skill_pickup SFX")
	skill_node.queue_free()

	print("MAX HEALTH PICKUP: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
