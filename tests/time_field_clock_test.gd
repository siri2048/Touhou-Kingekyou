extends SceneTree

const TimeFieldClock := preload("res://common/time_field_clock.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	change_scene_to_file("res://tests/practice_room.tscn")
	await scene_changed
	root.get_node("Juice").hitstop_enabled = false

	var player := current_scene.get_node("Player") as CharacterBody2D
	player.set_physics_process(false)
	player.position = Vector2(-100, -1500)
	var arts: Node2D = player.time_arts
	arts.energy = 100.0
	await physics_frame

	# 1. 前摇阶段生成 PrivateSquareWindup 并随进度展开。
	arts._start_field_cast()
	var cue := arts.get_node_or_null("PrivateSquareWindup") as TimeFieldClock
	check(cue != null and cue.phase == TimeFieldClock.Phase.WINDUP,
		"windup spawns TimeFieldClock in WINDUP phase")
	var initial_alpha := cue.alpha
	var initial_scale := cue.radius_scale
	arts._physics_process(arts.field_windup * 0.5)
	check(cue.progress > 0.4 and cue.progress < 0.6
		and cue.alpha > initial_alpha and cue.radius_scale > initial_scale,
		"windup advances progress, alpha, and radius_scale")

	# 2. 前摇结束进入 ACTIVE，校验着色器参数与生成展开动画。
	arts._physics_process(arts.field_windup * 0.6)
	await process_frame
	var fx := arts.get_node_or_null("PrivateSquareCircle") as TimeFieldClock
	check(fx != null and fx.phase == TimeFieldClock.Phase.ACTIVE,
		"activation spawns PrivateSquareCircle in ACTIVE phase")
	check(fx._backdrop != null and fx._shader_mat != null,
		"TimeFieldClock creates Backdrop ColorRect and ShaderMaterial")
	var edge_softness_param: Variant = fx._shader_mat.get_shader_parameter("u_edge_softness")
	check(edge_softness_param != null and is_equal_approx(float(edge_softness_param), arts.field_edge_softness),
		"shader u_edge_softness matches field_edge_softness")
	check(is_equal_approx(fx.field_radius, arts.field_radius),
		"active clock field radius matches TimeArts field_radius")

	# 验证生成展开动画：spawn_progress 从 0 推进至 1，radius_scale 收敛至 1.0。
	fx.set_process(false)
	fx.setup_active(arts.field_radius, arts.field_duration, 0.26, 0.34, arts.field_edge_softness)
	check(is_equal_approx(fx.spawn_progress, 0.0)
		and is_equal_approx(fx.minute_angle, 0.0)
		and is_equal_approx(fx.hour_angle, -TAU / 12.0),
		"active phase starts with spawn_progress=0, minute at 12:00, hour at 11:00")
	fx.step(0.13)
	check(fx.spawn_progress > 0.45 and fx.spawn_progress < 0.55 and fx.alpha > 0.5,
		"mid-spawn advances spawn_progress and fades in alpha")
	fx.step(0.20)
	check(is_equal_approx(fx.spawn_progress, 1.0)
		and is_equal_approx(fx.radius_scale, 1.0)
		and is_equal_approx(fx.alpha, 1.0),
		"spawn animation completes cleanly at radius_scale=1.0 and alpha=1.0")

	# 3. 验证运转期间指针从 12:00/11:00 旋转到 12:00/12:00。
	fx.set_active_time_left(arts.field_duration * 0.5, arts.field_duration)
	check(is_equal_approx(fx.minute_angle, PI)
		and is_equal_approx(fx.hour_angle, -TAU / 24.0),
		"at halfway duration minute hand is at 6:00 and hour hand is halfway to 12:00")
	fx.set_active_time_left(0.0, arts.field_duration)
	check(is_equal_approx(fx.minute_angle, TAU)
		and is_equal_approx(fx.hour_angle, 0.0),
		"at expiry minute hand reaches TAU and hour hand reaches 0 (12:00)")

	# 4. 验证领域到期后逻辑立即恢复 1.0，但视觉进入 DISAPPEAR 并自动释放。
	arts._field_fx = fx
	arts.field_left = 0.05
	arts._physics_process(0.10)
	check(arts.field_left == 0.0 and is_equal_approx(arts.rate_at(player.global_position), 1.0),
		"field expiry immediately restores time rate to 1.0")
	check(is_instance_valid(fx) and fx.phase == TimeFieldClock.Phase.DISAPPEAR,
		"expired PrivateSquareCircle enters DISAPPEAR phase instead of snapping away")
	fx.step(0.17)
	check(is_instance_valid(fx) and fx.fade_out_progress > 0.45 and fx.alpha < 0.8 and fx.alpha > 0.05,
		"disappear animation smoothly fades out alpha")
	fx.step(0.25)
	await process_frame
	check(not is_instance_valid(fx),
		"disappear animation frees PrivateSquareCircle when complete")

	# 5. 验证玩家死亡 _clear() 会清理生效中或消散中的领域节点。
	arts.energy = 100.0
	arts._start_field_cast()
	arts._physics_process(arts.field_windup + 0.01)
	var live_fx := arts.get_node_or_null("PrivateSquareCircle") as TimeFieldClock
	check(live_fx != null, "second field spawns for death cleanup check")
	arts._clear()
	await process_frame
	check(not is_instance_valid(live_fx) and arts.field_left == 0.0 and arts.field_cast_left == 0.0,
		"TimeArts._clear() frees active field and resets timers")

	# Reproduce a lethal skeleton hit and a surviving melee hit under global freeze,
	# including normal attack hitstop and a freed node in the freeze registry.
	var skeleton := preload("res://enemies/ruin_fighter.tscn").instantiate()
	skeleton.position = player.position + Vector2(120, 0)
	current_scene.add_child(skeleton)
	var survivor := preload("res://enemies/enemy_melee.tscn").instantiate()
	survivor.life_count = 2
	survivor.position = player.position + Vector2(-120, 0)
	current_scene.add_child(survivor)
	var doomed := preload("res://enemies/ruin_hazard.tscn").instantiate()
	doomed.position = player.position + Vector2(180, 0)
	current_scene.add_child(doomed)
	var survivor_mode: int = survivor.process_mode
	var skeleton_mode: int = skeleton.process_mode
	await physics_frame
	root.get_node("Juice").hitstop_enabled = true
	arts.field_duration = 0.4
	arts._activate_field()
	var hit := AttackData.new()
	check(skeleton.hurtbox.receive_hit(hit, player, skeleton.hurtbox.global_position),
		"frozen skeleton can be damaged")
	check(survivor.hurtbox.receive_hit(hit, player, survivor.hurtbox.global_position),
		"frozen melee enemy can be damaged nonlethally")
	doomed.queue_free()
	player.get_node("BasicAttack").play_hit_feedback(skeleton.hurtbox.global_position, Vector2.RIGHT)
	var frozen_velocity := Vector2(43.0, -20.0)
	survivor.velocity = frozen_velocity
	var frozen_position: Vector2 = survivor.global_position
	survivor._move_at_time_rate(0.0)
	check(survivor.velocity == frozen_velocity and survivor.global_position == frozen_position,
		"zero-rate movement keeps finite momentum and position")
	check(skeleton.state == EnemyBase.State.DEAD and survivor.state == EnemyBase.State.STAGGERED,
		"damage records death and stagger during time stop")
	for i in range(40):
		await physics_frame
	check(arts.field_left == 0.0 and not paused, "time stop ends after attack hitstop")
	check(is_instance_valid(skeleton) and skeleton.process_mode == skeleton_mode and skeleton.can_process(),
		"dead skeleton resumes its death animation after the thaw")
	check(survivor.process_mode == survivor_mode and survivor.can_process() and survivor.velocity.is_finite(),
		"survivor restores processing and finite velocity")
	for i in range(60):
		await physics_frame
	check(not is_instance_valid(skeleton), "skeleton death animation completes and removes corpse")
	check(get_nodes_in_group(&"enemy_defeat_poses").is_empty(),
		"defeat sprite copied during time stop does not remain frozen forever")
	check(survivor.state == EnemyBase.State.IDLE and not survivor.hurtbox.is_invincible and survivor.velocity.is_finite(),
		"survivor recovers from stagger and temporary invulnerability")
	# Player-owned effects already present or spawned during a field must advance.
	root.get_node("Juice").hitstop_enabled = false
	var combat := player.get_node("BasicAttack") as BasicAttack
	combat.cancel_attack()
	arts.energy = 100.0
	combat._start_attack(1, Vector2.RIGHT)
	var slash := combat.visuals[0] as SlashVisual
	combat._launch_knives(Vector2.RIGHT)
	var spinning := combat.flying_knives
	arts._deploy_knives()
	var suspended: Node2D = arts._knives[0]
	var old_spin := spinning.spin_angle
	var old_slash_time := slash._effect_time
	var old_knives_position := suspended.global_position
	arts.field_duration = 2.0
	arts._activate_field()
	check(slash.can_process() and slash._particles.can_process(),
		"already active player slash and particles are exempt from field freeze")
	check(spinning.can_process() and spinning._particles.can_process() and suspended.can_process(),
		"already flying player skill projectiles and their particles are exempt")
	check(not survivor.can_process(), "enemy still freezes while player effects advance")
	for i in range(6):
		await physics_frame
	check(arts.field_left > 0.0 and slash._effect_time > old_slash_time
		and spinning.spin_angle != old_spin and suspended.global_position != old_knives_position,
		"slash, riposte and suspended knives advance while field is active")
	combat.cancel_attack()
	combat._start_attack(1, Vector2.RIGHT)
	var new_slash := combat.visuals[0] as SlashVisual
	combat.play_hit_feedback(player.hurtbox.global_position + Vector2(40, 0), Vector2.RIGHT)
	var impact: AttackImpact
	for effect in get_nodes_in_group(&"player_time_active"):
		if effect is AttackImpact:
			impact = effect
	combat._launch_knives(Vector2.RIGHT)
	var new_spinning := combat.flying_knives
	for blade in arts._knives:
		if is_instance_valid(blade):
			blade.queue_free()
	await physics_frame
	arts._deploy_knives()
	var new_suspended: Node2D = arts._knives[0]
	var new_knife_origin := new_suspended.global_position
	check(new_slash.can_process() and new_spinning.can_process() and new_suspended.can_process()
		and is_instance_valid(impact) and impact.can_process(),
		"attacks, skills and hit effects spawned during stop are also exempt")
	for i in range(6):
		await physics_frame
	check(arts.field_left > 0.0 and new_slash._effect_time > 0.0
		and new_spinning._ticks > 0 and new_suspended.global_position != new_knife_origin
		and impact._elapsed > 0.0,
		"new player attack and skill effects animate before the field expires")
	arts._clear()
	print("TIME FIELD CLOCK: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
