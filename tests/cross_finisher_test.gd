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
	var player := world.get_node("Player") as CharacterBody2D
	player.set_physics_process(false)
	player.position = Vector2(800, -100)
	var attack := player.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	attack.attack_buffer = 0
	check(is_equal_approx(attack.combo_followup_window, 0.3), "default followup window must be 0.3")
	attack.request_attack()
	for expected in [2, 3, 1]:
		attack.advance_combat(attack.attack_duration())
		attack.advance_combat(0.29)
		attack.request_attack()
		check(attack.current_step == expected, "three-step combo with post-animation grace")
	attack.advance_combat(attack.attack_duration() + 0.31)
	attack.request_attack()
	check(attack.current_step == 1, "expired grace resets to step one")
	attack._start_attack(3)
	var a := attack.visuals[2]
	var b := attack.cross_visual
	check(a != b and a.material != b.material, "cross uses independent instances and materials")
	check(a.cross_lane == -1 and b.cross_lane == 1, "opposite perspective slopes")
	for tick in range(21, 35):
		var pa := a.raw_vector_at(tick)
		var pb := b.raw_vector_at(tick)
		check(pa.x > 20 and pb.x > 20, "both blade paths stay ahead of actor")
		if tick > 21:
			check(pa.y > a.raw_vector_at(tick - 1).y and pb.y > b.raw_vector_at(tick - 1).y,
				"both blades cut downward")
	var ca := a.raw_vector_at(27).lerp(a.raw_vector_at(28), 0.5)
	var cb := b.raw_vector_at(27).lerp(b.raw_vector_at(28), 0.5)
	check(ca.distance_to(cb) < 0.5, "crossing centered and balanced")
	check(ca.x > 60 and absf(ca.y) < 1, "crossing is ahead of torso rather than below actor")
	attack.advance_combat(0.06)
	check(a.mesh != null and b.mesh != null, "both ribbons generate geometry")
	check(a.source_tick == b.source_tick, "dual blades use synchronized time")
	player.get_node("Sprite").flip_h = false
	attack._start_attack(3)
	check(attack.visuals[2].scale.x == -1 and attack.cross_visual.scale.x == -1, "cross mirrors with left facing")
	attack.advance_combat(attack.attack_duration())
	check(attack.visuals[2].released and attack.cross_visual.released, "both blades retain independent fade after attack")
	var dummy := world.get_node("DummyEnemy") as Node2D
	var damage_count := [0]
	dummy.hit_received.connect(func(_data: AttackData, _actor: Node2D): damage_count[0] += 1)
	player.get_node("Sprite").flip_h = true
	dummy.position = player.position + Vector2(attack.cross_forward * attack.slash_scale, 0)
	await physics_frame
	await physics_frame
	attack._start_attack(3)
	attack.advance_combat(attack.attack_duration())
	check(damage_count[0] == 1, "crossing blades share one damage registry per target")
	dummy.position.x = player.position.x - 100
	await physics_frame
	await physics_frame
	attack._start_attack(3)
	attack.advance_combat(attack.attack_duration())
	check(damage_count[0] == 1, "third attack does not damage a target behind actor")
	print("CROSS FINISHER: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
