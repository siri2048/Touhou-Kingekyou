extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)


func run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false

	var actor := world.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.get_node("Sprite").flip_h = true
	var combat := actor.get_node("BasicAttack") as BasicAttack
	combat.set_physics_process(false)

	await physics_frame
	await physics_frame

	# 1. 默认 1.2s 导出窗口校验
	check(is_equal_approx(combat.parry_followup_window, 1.2), "parry_followup_window defaults to 1.2s")

	# 2. 弹反成功后 0.5s 内按下攻击触发飞刀派生，且不禁用玩家武器
	actor._on_parried(AttackData.new(), null, actor.global_position + Vector2(20, -28))
	combat.advance_combat(0.45)
	combat.request_attack(Vector2.RIGHT)
	var knife := combat.flying_knives
	check(is_instance_valid(knife), "attack within 0.5s after parry launches FlyingKnives")
	check(not combat.knives_in_flight and not combat.is_attacking, "launching FlyingKnives does not lock player weapon")

	if is_instance_valid(knife):
		knife.set_physics_process(false)
		# 金色刀光特效校验
		var riposte_palette := load("res://assets/vfx/riposte_palette.tres")
		check((knife._trails[0].material as ShaderMaterial).get_shader_parameter("color_palette") == riposte_palette,
			"FlyingKnives trail uses golden palette")
		check((knife._particles.material as ShaderMaterial).get_shader_parameter("color_palette") == riposte_palette,
			"FlyingKnives sweep particles use golden palette")
		check(knife._blade_lights[0].color.r > knife._blade_lights[0].color.b,
			"FlyingKnives blade light is golden")
		# 3. 刀光尖端对齐 aqua_knife.png 尖端
		var expected_tex := load("res://assets/vfx/aqua_knife.png")
		for i in range(2):
			var blade := knife._blades[i]
			var vec := FlyingKnives.project_vector(knife.spin_angle + i * PI)
			check(blade is Sprite2D and blade.texture == expected_tex,
				"FlyingKnives blade %d uses aqua_knife.png Sprite2D" % i)
			check(blade.offset.is_equal_approx(Vector2(22.0, 0.0)),
				"FlyingKnives blade %d uses tip offset (22, 0)" % i)
			check(blade.position.is_equal_approx(vec * knife.knife_scale),
				"FlyingKnives blade %d tip aligns with slash tip" % i)
			check(is_equal_approx(blade.rotation, vec.angle() + PI),
				"FlyingKnives blade %d rotation matches SlashVisual alignment" % i)

		# 4. 飞刀飞行期间玩家依然可以攻击，且不打断飞刀
		combat.request_attack(Vector2.RIGHT)
		combat.advance_combat(combat.attack_buffer + combat.attack_windup + 0.001)
		check(combat.is_attacking and combat.current_step == 1,
			"player can perform melee attack while FlyingKnives are in flight")
		check(is_instance_valid(knife) and not knife.is_queued_for_deletion(),
			"melee attack while knives are in flight does not destroy FlyingKnives")
		knife.abort_attack()
		combat.cancel_attack()

	# 5. 超出窗口后不再触发飞刀派生
	combat.parry_followup_window = 0.2
	actor._on_parried(AttackData.new(), null, actor.global_position + Vector2(20, -28))
	combat.advance_combat(0.25)
	combat.flying_knives = null
	combat.request_attack(Vector2.RIGHT)
	combat.advance_combat(combat.attack_buffer + combat.attack_windup + 0.001)
	check(combat.flying_knives == null and combat.is_attacking,
		"attack after configurable parry_followup_window expires does not launch FlyingKnives")
	combat.cancel_attack()

	# 6. 弹反蓝环缩放与非线性淡出校验
	actor._auto_parry_time = 0.0
	actor.hurtbox.is_parrying = false
	actor._start_parry()
	var p0: float = actor._parry_ring_progress()
	var s0: float = actor._parry_ring_scale(p0)
	var o0: float = actor._parry_ring_opacity(p0)
	check(is_zero_approx(p0) and s0 > 0.5 and s0 < 1.0 and is_equal_approx(o0, 1.0),
		"parry ring starts smaller than 1.0 (not 0) with opacity 1.0")
	actor._physics_process(actor.parry_window * 0.5)
	var p_mid: float = actor._parry_ring_progress()
	var s_mid: float = actor._parry_ring_scale(p_mid)
	var o_mid: float = actor._parry_ring_opacity(p_mid)
	var linear_mid := lerpf(actor.parry_ring_start_scale, actor.parry_ring_end_scale, 0.5)
	check(s_mid > linear_mid and s_mid < actor.parry_ring_end_scale,
		"parry ring scale expands fast at first then slows down (ease-out)")
	check(o_mid > 0.75 and o_mid < 1.0,
		"parry ring opacity decays slowly at first and remains clearly visible halfway")
	actor._physics_process(actor.parry_window * 0.5)
	check(not actor.hurtbox.is_parrying and is_zero_approx(actor._parry_ring_opacity(1.0)),
		"parry ring reaches opacity 0.0 when parry window ends")

	print("PARRY FLYING KNIVES: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
