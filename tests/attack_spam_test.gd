extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var world := load("res://tests/practice_room.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	var juice := root.get_node("Juice")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false
	var actor := world.get_node("Player") as CharacterBody2D
	actor.set_physics_process(false)
	actor.position = Vector2(0,-200)
	var attack := actor.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	attack._start_attack(2)
	attack.advance_combat(attack.frame_duration * 2)
	attack.request_attack()
	attack.advance_combat(attack.attack_duration() - attack.frame_duration * 2
		+ attack.attack_recovery + attack.attack_windup + 0.001)
	assert(attack.current_step == 1 and not attack.knives_in_flight, "buffered second swing returns to the first swing")
	attack._start_attack(3)
	var knife := attack.flying_knives
	knife.set_physics_process(false)
	for i in range(100):
		attack.request_attack()
		attack.advance_combat(0.008)
	assert(attack.flying_knives == knife, "spam cannot spawn additional knives")
	knife.begin_return()
	knife.advance_attack(1)
	assert(not attack.knives_in_flight, "return unlocks controller")
	attack.cancel_attack()
	attack.request_attack()
	var delay := attack._pending_attack
	attack.advance_combat(delay * 0.5)
	for i in range(100):
		attack.request_attack()
	attack.advance_combat(delay * 0.5 + attack.attack_windup + 0.001)
	assert(attack.is_attacking, "repeated inputs cannot keep resetting initial buffer")
	for i in range(1200):
		attack.request_attack()
		attack.advance_combat(1.0 / 120.0)
		assert(not attack.knives_in_flight, "rapid normal attacks never launch the old finisher")
	print("ATTACK SPAM: transition, flight lock, initial buffer and 1200 rapid input ticks passed")
	world.queue_free()
	await process_frame
	quit()
