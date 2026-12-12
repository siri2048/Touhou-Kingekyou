extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _send_key(keycode: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()


func _run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false
	await physics_frame
	await process_frame

	var player := world.get_node("Player") as CharacterBody2D
	player.set_physics_process(false)
	player.life_count = 5
	player.lives_left = 5
	var hurtbox: Hurtbox = player.hurtbox

	# 1. 多来源无敌并行生效、独立倒计时、互不误清。
	var added_log: Array[StringName] = []
	var removed_log: Array[StringName] = []
	hurtbox.invincibility_source_added.connect(func(src: StringName, _dur: float): added_log.append(src))
	hurtbox.invincibility_source_removed.connect(func(src: StringName): removed_log.append(src))

	hurtbox.grant_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION, 0.2)
	hurtbox.grant_invincibility(Invincibility.SOURCE_DASH_DODGE, 0.3)
	check(hurtbox.is_invincible, "multi-source invincibility activates hurtbox.is_invincible")
	check(hurtbox.has_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION)
		and hurtbox.has_invincibility(Invincibility.SOURCE_DASH_DODGE),
		"both damage_protection and dash_dodge are tracked simultaneously")
	check(hurtbox.get_active_invincibility_sources().size() == 2,
		"active source list contains both sources")
	check(added_log == [Invincibility.SOURCE_DAMAGE_PROTECTION, Invincibility.SOURCE_DASH_DODGE],
		"invincibility_source_added emits for each newly added source")

	# 推进 0.2s：damage_protection 过期，dash_dodge 仍在生效。
	hurtbox.tick_invincibility(0.2)
	check(not hurtbox.has_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION),
		"damage_protection expires after 0.2s")
	check(hurtbox.has_invincibility(Invincibility.SOURCE_DASH_DODGE)
		and is_equal_approx(hurtbox.get_invincibility_remaining(Invincibility.SOURCE_DASH_DODGE), 0.1),
		"dash_dodge retains 0.1s after damage_protection expires")
	check(hurtbox.is_invincible, "overall invincibility stays active while dash_dodge remains")

	# EXTEND 模式不会用更短时长缩短现有来源；REPLACE 模式会覆盖。
	hurtbox.grant_invincibility(Invincibility.SOURCE_DASH_DODGE, 0.05, Invincibility.RefreshMode.EXTEND)
	check(is_equal_approx(hurtbox.get_invincibility_remaining(Invincibility.SOURCE_DASH_DODGE), 0.1),
		"EXTEND refresh keeps the longer remaining duration")
	hurtbox.grant_invincibility(Invincibility.SOURCE_DASH_DODGE, 0.05, Invincibility.RefreshMode.REPLACE)
	check(is_equal_approx(hurtbox.get_invincibility_remaining(Invincibility.SOURCE_DASH_DODGE), 0.05),
		"REPLACE refresh overrides remaining duration")

	# 持久来源与限时来源同时存在：限时过期不影响持久来源。
	hurtbox.grant_invincibility(&"custom_shield", INF)
	hurtbox.tick_invincibility(0.1)
	check(not hurtbox.has_invincibility(Invincibility.SOURCE_DASH_DODGE),
		"timed dash_dodge expires on tick")
	check(hurtbox.has_invincibility(&"custom_shield") and is_inf(hurtbox.get_invincibility_remaining(&"custom_shield")),
		"persistent source stays active across ticks")
	check(hurtbox.is_invincible, "hurtbox remains invincible while persistent source is active")
	check(hurtbox.revoke_invincibility(&"custom_shield"), "revoking persistent source succeeds")
	check(not hurtbox.is_invincible and hurtbox.get_active_invincibility_sources().is_empty(),
		"hurtbox leaves invincibility once all sources are removed")
	check(removed_log.has(Invincibility.SOURCE_DAMAGE_PROTECTION)
		and removed_log.has(Invincibility.SOURCE_DASH_DODGE)
		and removed_log.has(&"custom_shield"),
		"invincibility_source_removed emitted for all expired/revoked sources")

	# 2. 玩家冲刺开头 0.3s 闪避无敌帧（dash_dodge）。
	check(is_equal_approx(player.dash_dodge_invincibility_duration, 0.3),
		"dash_dodge_invincibility_duration defaults to 0.3s")
	var inputs := root.get_node("InputBuffer")
	player.dash_time_left = player.dash_capacity
	inputs.enqueue(player, &"dash", 0.1, {"direction": Vector2.RIGHT})
	player._try_start_dash()
	check(player.is_dashing, "dash starts for dodge i-frame check")
	check(hurtbox.has_invincibility(Invincibility.SOURCE_DASH_DODGE)
		and is_equal_approx(hurtbox.get_invincibility_remaining(Invincibility.SOURCE_DASH_DODGE), 0.3),
		"starting dash grants 0.3s dash_dodge invincibility")

	# 在 0.3s 内受击应被闪避，不扣命且不打断冲刺。
	var lives_before: int = player.lives_left
	player._physics_process(0.15)
	check(hurtbox.has_invincibility(Invincibility.SOURCE_DASH_DODGE)
		and is_equal_approx(hurtbox.get_invincibility_remaining(Invincibility.SOURCE_DASH_DODGE), 0.15),
		"dash_dodge remains active at 0.15s")
	var hit_during_dodge := hurtbox.receive_hit(AttackData.new(), world, hurtbox.global_position)
	check(not hit_during_dodge and player.lives_left == lives_before,
		"attack during opening 0.3s of dash is dodged without losing life")

	# 推进剩余 0.15s 后闪避无敌过期，此时受击会扣血并赋予 damage_protection。
	player._physics_process(0.15)
	check(not hurtbox.has_invincibility(Invincibility.SOURCE_DASH_DODGE) and not hurtbox.is_invincible,
		"dash_dodge expires cleanly at 0.3s")
	var hit_after_dodge := hurtbox.receive_hit(AttackData.new(), world, hurtbox.global_position)
	check(hit_after_dodge and player.lives_left == lives_before - 1,
		"attack after 0.3s dash dodge window deals damage")
	check(is_equal_approx(player.damage_protection_duration, 0.5),
		"damage_protection_duration defaults to 0.5s")
	check(hurtbox.has_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION)
		and is_equal_approx(player._damage_protection_left, 0.5),
		"taking nonfatal damage grants 0.5s damage_protection source")

	# 受击保护无敌帧生效期间人物精灵闪烁，结束后恢复不透明。
	var sprite: Sprite2D = player.animated_sprite
	player._update_damage_protection_blink(player.damage_protection_blink_interval + 0.005)
	check(is_equal_approx(sprite.modulate.a, player.damage_protection_blink_min_alpha),
		"player sprite dims during damage_protection blink dark phase")
	player._update_damage_protection_blink(player.damage_protection_blink_interval)
	check(is_equal_approx(sprite.modulate.a, 1.0),
		"player sprite alternates back to full alpha during damage_protection blink")

	# 受击保护期间再次冲刺：同时持有 damage_protection 与 dash_dodge，清除前者不影响后者且停止受击闪烁。
	player._update_damage_protection_blink(player.damage_protection_blink_interval)
	player.is_dashing = false
	player.dash_time_left = player.dash_capacity
	inputs.enqueue(player, &"dash", 0.1, {"direction": Vector2.RIGHT})
	player._try_start_dash()
	check(hurtbox.has_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION)
		and hurtbox.has_invincibility(Invincibility.SOURCE_DASH_DODGE),
		"dashing during damage protection stacks dash_dodge alongside damage_protection")
	player._damage_protection_left = 0.0
	player._update_damage_protection_blink(0.01)
	check(not hurtbox.has_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION)
		and hurtbox.has_invincibility(Invincibility.SOURCE_DASH_DODGE)
		and hurtbox.is_invincible,
		"clearing _damage_protection_left only revokes damage_protection and preserves dash_dodge")
	check(is_equal_approx(sprite.modulate.a, 1.0),
		"sprite restores full alpha once damage_protection ends even if dash_dodge remains")

	# 3. 顶部无敌帧显示器（数字键 7 切换）。
	var monitor := world.get_node("DuelHUD/InvincibilityMonitor") as PanelContainer
	var monitor_label := world.get_node("DuelHUD/InvincibilityMonitor/Label") as Label
	check(monitor != null and monitor_label != null and not monitor.visible,
		"invincibility monitor exists at top HUD and is hidden by default")

	hurtbox.clear_invincibility()
	_send_key(KEY_7)
	await process_frame
	check(monitor.visible and monitor_label.text == "无敌帧：无",
		"key 7 shows monitor and displays 无敌帧：无 when inactive")

	hurtbox.grant_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION, 0.2)
	hurtbox.grant_invincibility(Invincibility.SOURCE_DASH_DODGE, 0.3)
	await process_frame
	check(monitor_label.text.contains("受击保护(damage_protection)")
		and monitor_label.text.contains("闪避(dash_dodge)"),
		"monitor displays all simultaneously active invincibility sources")

	_send_key(KEY_KP_7)
	await process_frame
	check(not monitor.visible, "numpad 7 hides invincibility monitor")

	# 4. 金光攻击穿透 dash_dodge 闪避无敌帧（但仍受其他无敌来源保护，且仍可弹反）。
	hurtbox.clear_invincibility()
	var gold_data := AttackData.new()
	gold_data.is_parryable = true
	gold_data.ignores_dodge_invincibility = true

	hurtbox.grant_invincibility(Invincibility.SOURCE_DASH_DODGE, 0.3, Invincibility.RefreshMode.REPLACE)
	check(not hurtbox.invincibility.is_active_excluding([Invincibility.SOURCE_DASH_DODGE]),
		"is_active_excluding ignores dash_dodge when it is the only active source")
	check(not hurtbox.is_invincible_to(gold_data),
		"hurtbox is NOT invincible to gold-flash attack while only dash_dodge is active")
	check(hurtbox.is_invincible_to(AttackData.new()),
		"hurtbox remains invincible to normal attack while dash_dodge is active")

	player.lives_left = 4
	player.hurtbox.is_parrying = false
	var gold_hit_landed := hurtbox.receive_hit(gold_data, world, hurtbox.global_position)
	check(gold_hit_landed and player.lives_left == 3
		and hurtbox.has_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION),
		"gold-flash attack damages player through dash_dodge and grants damage_protection")
	check(hurtbox.invincibility.is_active_excluding([Invincibility.SOURCE_DASH_DODGE])
		and hurtbox.is_invincible_to(gold_data),
		"gold-flash attack is still blocked when damage_protection is active")

	hurtbox.clear_invincibility()
	hurtbox.grant_invincibility(Invincibility.SOURCE_MANUAL, INF)
	check(hurtbox.is_invincible_to(gold_data), "gold-flash attack is still blocked by manual invincibility")

	hurtbox.clear_invincibility()
	hurtbox.grant_invincibility(Invincibility.SOURCE_DEATH, INF)
	check(hurtbox.is_invincible_to(gold_data), "gold-flash attack is still blocked by death invincibility")

	hurtbox.clear_invincibility()
	hurtbox.grant_invincibility(Invincibility.SOURCE_DASH_DODGE, 0.3, Invincibility.RefreshMode.REPLACE)
	player.lives_left = 4
	player.hurtbox.is_parrying = true
	var parried_count := [0]
	var on_parry := func(_d: AttackData, _a: Node2D, _p: Vector2) -> void: parried_count[0] += 1
	hurtbox.parried.connect(on_parry)
	var parry_hit_landed := hurtbox.receive_hit(gold_data, world, hurtbox.global_position)
	hurtbox.parried.disconnect(on_parry)
	player.hurtbox.is_parrying = false
	check(not parry_hit_landed and parried_count[0] == 1 and player.lives_left == 4,
		"player can still parry gold-flash attack while dash_dodge is active")

	# 实际验证古剑与琪斯美 Boss 招式生成的 AttackData 标志位。
	var sword := (load("res://enemies/ruin_sword.tscn") as PackedScene).instantiate()
	world.add_child(sword)
	sword.set_physics_process(false)
	sword._begin_dash()
	check(sword._strike.attack_data != null and sword._strike.attack_data.ignores_dodge_invincibility,
		"RuinSword dash thrust sets ignores_dodge_invincibility = true")
	sword.queue_free()

	var boss := (load("res://enemies/kisume_boss.tscn") as PackedScene).instantiate()
	world.add_child(boss)
	boss.set_physics_process(false)
	boss._arena_rect = Rect2(Vector2(-320, -240), Vector2(640, 240))
	boss._zigzag_waypoints = PackedVector2Array([Vector2(0, -100), Vector2(100, 0)])
	boss._zigzag_seg_index = 0
	boss._zigzag_seg_dist = 0.0
	boss._begin_zigzag_dash_move()
	check(boss._contact_hitbox.attack_data != null and boss._contact_hitbox.attack_data.ignores_dodge_invincibility,
		"Kisume ZIGZAG_DASH sets ignores_dodge_invincibility = true")
	boss._begin_swoop_dash()
	check(boss._contact_hitbox.attack_data != null and boss._contact_hitbox.attack_data.ignores_dodge_invincibility,
		"Kisume SWOOP_DASH sets ignores_dodge_invincibility = true")
	boss._begin_slam_fall()
	check(boss._contact_hitbox.attack_data != null and not boss._contact_hitbox.attack_data.ignores_dodge_invincibility,
		"Kisume red-flash SLAM_FALL keeps ignores_dodge_invincibility = false")
	boss.queue_free()
	await process_frame

	# 兼容旧接口：hurtbox.is_invincible = false 清空全部来源，死亡授予 death 持久来源。
	hurtbox.is_invincible = false
	check(not hurtbox.is_invincible and hurtbox.get_active_invincibility_sources().is_empty(),
		"setting hurtbox.is_invincible = false clears all sources for legacy compatibility")
	player.lives_left = 1
	hurtbox.receive_hit(AttackData.new(), world, hurtbox.global_position)
	check(player.is_dead and hurtbox.has_invincibility(Invincibility.SOURCE_DEATH)
		and is_inf(hurtbox.get_invincibility_remaining(Invincibility.SOURCE_DEATH)),
		"player death grants persistent death invincibility source")

	print("INVINCIBILITY SYSTEM: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
