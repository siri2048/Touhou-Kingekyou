extends SceneTree

var checks: int = 0

func check(condition: bool, message: String) -> void:
	assert(condition, message)
	checks += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world := load("res://ui/main.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false
	var actor := world.get_node("Player") as CharacterBody2D
	actor.position = Vector2(0, -2000)
	actor.set_physics_process(false)
	var attack := actor.get_node("BasicAttack") as BasicAttack
	var thrust := actor.get_node("DashThrust") as DashThrust
	attack.set_physics_process(false)
	thrust.set_physics_process(false)
	attack.effect_intensity = 0.0
	var inputs := root.get_node("InputBuffer")
	inputs.preinput_window = 0.1
	for step in [1, 2]:
		for buffered in [false, true]:
			actor.is_dashing = false
			actor.can_dash = true
			actor.dash_cooldown_timer = 0.0
			actor.dash_buffer_timer = 0.0
			attack.cancel_attack()
			attack._start_attack(step)
			attack.advance_combat(attack.chain_time() - 0.001)
			check(not attack.can_chain_action(), "transition must not open before last beat")
			if buffered:
				actor.dash_buffer_timer = 0.001
				actor._try_start_dash()
				actor.dash_buffer_timer = 0.0
				check(not actor.is_dashing and inputs.has_action(actor, &"dash"),
					"preinput waits until exact combo boundary")
				attack.request_attack()
			attack.advance_combat(0.001)
			if not buffered:
				check(attack.can_chain_action() and attack.allows_dash(), "live dash is legal at combo frame")
				actor.dash_buffer_timer = 0.001
				actor._try_start_dash()
			check(actor.is_dashing and not thrust.active, "last-beat transition starts plain dash")
			check(not attack.is_attacking and attack.current_step == step,
				"slash ends immediately while preserving combo offset")
			check(is_equal_approx(attack._elapsed, attack.chain_time()), "dash starts at four beats, not five")
			check(not attack.hitboxes[step - 1].active, "old slash hitbox ends before dash")
			check(attack.visuals[step - 1].released, "old trail fades independently after transition")
			if buffered:
				check(inputs.peek(actor).action == &"attack", "transition retains attack queued behind dash")
			else:
				actor.dash_timer = 0.02
				attack.request_attack()
			actor._tick_dash(actor.dash_duration + 0.001)
			attack.advance_combat(0.001)
			check(attack.current_step == step + 1, "dash followup uses preserved combo offset")
			if attack.knives_in_flight:
				attack.flying_knives.set_physics_process(false)
				attack.flying_knives.begin_return()
				attack.flying_knives.advance_attack(1.0)
			attack.cancel_attack()
	print("DASH CHAIN FRAME: %d checks passed" % checks)
	world.queue_free()
	await process_frame
	quit()
