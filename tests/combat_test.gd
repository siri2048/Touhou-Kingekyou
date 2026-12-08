extends SceneTree

var failures: int = 0
var checks: int = 0
var world: Node2D
var player: CharacterBody2D
var combat: BasicAttack
var dummy: DummyEnemy
var hits: int = 0
var juice: Node


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)


func fresh_combat() -> BasicAttack:
	var actor := preload("res://player/player.tscn").instantiate() as CharacterBody2D
	world.add_child(actor)
	actor.position = Vector2(800, -100)
	actor.set_physics_process(false)
	var attack := actor.get_node("BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	# The swing-timing tests measure the slash itself, not the input pipeline,
	# so they run with the pre-swing buffer switched off.
	attack.attack_buffer = 0.0
	return attack


## Simulates a real dash the way player.gd does, so the attack controllers react
## exactly as they would in play. Returns false when the attack window refuses
## the dash, mirroring player.gd's _can_dash().
func start_dash(actor: CharacterBody2D, direction: Vector2) -> bool:
	var attack := actor.get_node_or_null("BasicAttack") as BasicAttack
	if attack != null and not attack.allows_dash():
		return false
	actor.is_dashing = true
	actor.dash_dir = direction
	actor.dash_timer = actor.dash_duration
	actor.dash_sequence += 1
	actor.dash_started.emit(direction)
	return true


## Waits for a hitstop to release the scene instead of guessing a duration.
func _await_unpaused() -> void:
	var guard := 0
	while paused and guard < 400:
		await create_timer(0.004, true, false, true).timeout
		guard += 1


func _run() -> void:
	juice = root.get_node("Juice")
	world = preload("res://ui/main.tscn").instantiate() as Node2D
	root.add_child(world)
	current_scene = world
	player = world.get_node("Player") as CharacterBody2D
	combat = player.get_node("BasicAttack") as BasicAttack
	dummy = world.get_node("DummyEnemy") as DummyEnemy
	player.set_physics_process(false)
	combat.set_physics_process(false)
	combat.attack_buffer = 0.0
	dummy.hit_received.connect(func(_data: AttackData, _attacker: Node2D): hits += 1)
	await physics_frame
	await physics_frame
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false
	check(root.use_hdr_2d, "HDR 2D rendering enabled")
	check(world.get_node("WorldEnvironment").environment.glow_enabled, "bloom enabled")
	_test_source_trace()
	_test_combo()
	await _test_input_action()
	await _test_hits()
	_test_delta_sampling()
	_test_sword_cancellation()
	await _test_detached_tails()
	await _test_arbitration()
	_test_enemy_base()
	await _test_hitstop_and_shake()
	await _test_dash_juice()
	await _test_dash_thrust_through_hitstop()
	await _test_dash_jet()
	await _test_afterimages()
	await _test_attack_buffer()
	await _test_dash_directions()
	await _test_dash_claims_strike()
	await _test_dash_windows()
	await _test_thrust()
	await _test_thrust_length()
	await _test_blocked_thrust()
	await _test_effect_intensity()
	await create_timer(0.85).timeout
	check(_blood_count() == 0, "blood bursts clean up")
	check(get_nodes_in_group("attack_impacts").is_empty(), "impact bursts clean up")
	check(get_nodes_in_group("slash_effects").is_empty(), "all independent slash instances clean up")
	check(get_nodes_in_group("thrust_effects").is_empty(), "all thrust beams clean up")
	print("COMBAT TESTS: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _test_source_trace() -> void:
	var reference: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/meac_terra_blade_reference.json"))
	var model := TerraBladeSwing.new()
	check(reference.size() == 42, "independent C# trace contains full source attack")
	for tick in range(reference.size()):
		var row: Array = reference[tick]
		check(model.vectors[tick].distance_to(Vector2(row[1], row[2])) < 0.002,
			"source sword vector matches C# float32 matrices at tick %d" % tick)
		check(model.centers[tick].distance_to(Vector2(row[3], row[4])) < 0.0002,
			"projectile center matches source evaluation order at tick %d" % tick)
		check(model.histories[tick].size() == int(row[6]), "source trail count at tick %d" % tick)
	var attack := fresh_combat()
	check(is_equal_approx(attack.attack_duration(), 21.0 / 120.0), "default duration excludes source windup")
	check(is_equal_approx(attack.chain_time(), attack.attack_duration() * 0.8), "next attack begins on fifth timing beat")
	attack.request_attack()
	check(attack.visuals[0].direction == 1.0, "step 1 uses source downward swing")
	attack.advance_combat(7.0 / 120.0)
	var visual := attack.visuals[0]
	var arrays := visual.mesh.surface_get_arrays(0)
	var vertices: PackedVector2Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	check(vertices.size() == 18, "nine source trail records form inner/outer vertex strip")
	for j in range(9):
		var row: Array = reference[28 - j]
		var vector := Vector2(row[1], row[2])
		var center_row: Array = reference[28]
		var center := Vector2(center_row[3], center_row[4])
		check(vertices[j * 2].distance_to(center + vector * 0.15 * 1.2) < 0.002,
			"source 15 percent inner trail vertex %d" % j)
		check(vertices[j * 2 + 1].distance_to(center + vector * 1.2) < 0.002,
			"source outer trail vertex %d" % j)
		check(uvs[j * 2].is_equal_approx(Vector2(1.0 - float(j) / 9.0, 1.0)),
			"source trail UV and age weight %d" % j)
	attack.current_step = 0
	attack._start_attack(2)
	attack.advance_combat(7.0 / 120.0)
	var row: Array = reference[28]
	check(attack.visuals[1].main_vector.distance_to(Vector2(row[1], -row[2])) < 0.002,
		"step 2 reverses the same source cut vertically")
	attack.get_parent().queue_free()


func _test_combo() -> void:
	var attack := fresh_combat()
	var duration := attack.attack_duration()
	var chain := attack.chain_time()
	var buffer_start := attack.frame_duration * 2.0
	attack.request_attack()
	check(attack.current_step == 1 and is_zero_approx(attack.visuals[0].phase), "first press starts active slash immediately")
	attack.advance_combat(buffer_start - 0.001)
	attack.request_attack()
	attack.advance_combat(chain - buffer_start + 0.001)
	check(attack.current_step == 1, "early press is ignored")
	attack.advance_combat(duration - chain)
	check(not attack.is_attacking and attack.visuals[0].released and attack.visuals[0].visible, "unbuffered swing releases a visible fading tail")
	attack.advance_combat(0.099)
	attack.request_attack()
	check(attack.current_step == 2, "0.1 second continuation window preserved")
	attack.advance_combat(duration + 0.101)
	attack.request_attack()
	check(attack.current_step == 1, "expired window restarts step 1")
	attack.get_parent().queue_free()

	attack = fresh_combat()
	attack.request_attack()
	attack.advance_combat(buffer_start)
	attack.request_attack()
	attack.request_attack()
	attack.advance_combat(chain - buffer_start)
	check(attack.current_step == 2, "buffered input continues at fifth timing beat")
	check(attack.visuals[0].visible and attack.visuals[0].released, "outgoing tail independently fades")
	check(attack.visuals[1].visible and is_zero_approx(attack.visuals[1].phase), "incoming active slash starts immediately")
	check(not attack.hitboxes[0].active and attack.hitboxes[1].active, "next slash owns immediate damage while old tail is cosmetic")
	for i in range(12):
		var previous := attack.current_step
		attack.advance_combat(buffer_start)
		attack.request_attack()
		attack.advance_combat(chain - buffer_start)
		check(attack.current_step == 3 - previous, "unlimited alternating combo %d" % i)
	attack.get_parent().queue_free()

	attack = fresh_combat()
	attack.frame_duration = 0.05
	attack.combo_followup_window = 0.18
	attack.request_attack()
	attack.advance_combat(attack.attack_duration())
	attack.advance_combat(0.17)
	attack.request_attack()
	check(attack.current_step == 2, "custom followup window used")
	attack.advance_combat(0.25 * 7.0 / 21.0)
	check(attack.visuals[1].source_tick == 28, "timing adjustment keeps clipped source trajectory aligned")
	attack.get_parent().queue_free()

	attack = fresh_combat()
	attack.request_attack()
	attack.advance_combat(buffer_start)
	attack.request_attack()
	attack.advance_combat(chain - buffer_start + 0.013)
	check(attack.current_step == 2 and is_equal_approx(attack.visuals[1].phase, 0.013 / duration), "large delta carries residual time into next slash")
	attack.get_parent().queue_free()

	attack = fresh_combat()
	attack.request_attack()
	attack.advance_combat(chain + 0.001)
	attack.request_attack()
	check(attack.current_step == 2, "fresh press in final source tick chains immediately")
	attack.get_parent().queue_free()

	attack = fresh_combat()
	attack.combo_followup_window = 0.0
	attack.request_attack()
	attack.advance_combat(duration)
	attack.request_attack()
	check(attack.current_step == 1, "zero followup window resets after attack")
	attack.get_parent().queue_free()


func _test_input_action() -> void:
	var attack := fresh_combat()
	attack.set_physics_process(true)
	Input.action_press("attack")
	await physics_frame
	await physics_frame
	await process_frame
	Input.action_release("attack")
	check(attack.current_step == 1 and attack.is_attacking, "configured attack input reaches controller")
	attack.get_parent().queue_free()


func _test_hits() -> void:
	var data := AttackData.new()
	player.position = Vector2(-100, 0)
	player.get_node("Sprite").flip_h = false
	await physics_frame
	await physics_frame
	combat.request_attack()
	check(combat.hitboxes[0].active and combat.visuals[0].source_tick == 21, "no preparation before damage is enabled")
	check(combat.visuals[0].mesh != null and combat.visuals[0].get_node_or_null("Sword") == null,
		"first active frame renders only a slash, without a sword")
	combat.advance_combat(0.06)
	check(hits == 1, "actual downward sword sweep hits dummy")
	check(dummy.animation_player.current_animation == "hit_front" and dummy.sprite.frame == 5, "front hit restarts frame 6")
	check(_blood_count() == 1, "source hit retains blood")
	var impacts := get_nodes_in_group("attack_impacts")
	check(impacts.size() == 1, "one hit spawns one luminous impact")
	var impact := impacts[0] as AttackImpact
	check(impact.sparks.amount + impact.motes.amount == combat.impact_particle_count, "dense impact particle count preserved")
	check(impact.sparks.emitting and impact.motes.emitting, "both GPU emitters active")
	check(combat.visuals[0].hit_flash > 0.0, "source trail retains hit flash")
	check((dummy.sprite.material as ShaderMaterial).get_shader_parameter("flash_amount") == 1.0, "target flashes white")
	check(impact.get_parent() == world and impact.global_position == dummy.hurtbox.global_position, "impact stays at world contact")
	check((impact.sparks.material as ShaderMaterial).get_shader_parameter("energy") > 1.0, "particles retain HDR bloom")
	combat.advance_combat(0.04)
	check(hits == 1, "multiple sword substeps do not duplicate damage")
	combat.request_attack()
	combat.advance_combat(combat.chain_time() - 0.10)
	combat.advance_combat(0.07)
	check(hits == 2, "reversed second sweep hits same target again")
	check(get_nodes_in_group("attack_impacts").size() == 2, "consecutive hits preserve independent bursts")
	combat.advance_combat(combat.attack_duration())

	dummy.animation_player.advance(0.12)
	dummy.take_damage(data, player)
	check(dummy.sprite.frame == 5, "repeated front hit resets frame 6")
	player.position.x = -200
	dummy.take_damage(data, player)
	check(dummy.animation_player.current_animation == "hit_back" and dummy.sprite.frame == 0, "back hit switches immediately to frame 1")
	dummy.animation_player.advance(0.1)
	dummy.take_damage(data, player)
	check(dummy.sprite.frame == 0, "repeated back hit resets frame 1")
	dummy.animation_player.advance(1.0)
	check(dummy.sprite.frame == 0, "dummy returns to first frame")
	var anchored_position := dummy.position
	for i in range(50):
		dummy.take_damage(data, player)
		dummy._physics_process(0.016)
	check(dummy.position == anchored_position and dummy.velocity == Vector2.ZERO, "dummy remains anchored without velocity")
	check(dummy.current_hp == dummy.max_hp and not dummy.is_queued_for_deletion(), "dummy survives indefinitely")
	check(dummy.collision_layer == 4 and player.collision_layer == 2 and player.collision_mask == 1, "body collision layers preserved")

	player.position = Vector2(-200, 0)
	player.get_node("Sprite").flip_h = true
	await physics_frame
	await physics_frame
	var before := hits
	combat.current_step = 0
	combat._start_attack(1)
	combat.advance_combat(0.06)
	check(hits == before + 1 and dummy.animation_player.current_animation == "hit_back", "mirrored sword sweep connects from dummy back")
	combat.advance_combat(combat.attack_duration())
	player.position = Vector2(100, -180)
	await physics_frame
	await physics_frame
	before = hits
	combat._start_attack(2)
	combat.advance_combat(combat.attack_duration())
	check(hits == before, "out of range sweep does not hit")
	player.velocity = Vector2(10, 100)
	player.can_dash = false
	player.dash_cooldown_timer = 0.3
	combat._on_hit_confirmed(data, dummy, dummy.global_position)
	check(player.velocity.y == -220 and player.can_dash and player.dash_cooldown_timer == 0, "air hit retains bounce and dash refresh")


func _test_delta_sampling() -> void:
	for fps in [30, 60, 144]:
		var attack := fresh_combat()
		attack.get_parent().position = Vector2(-100, 0)
		attack.body_sprite.flip_h = false
		var before := hits
		attack.request_attack()
		var elapsed := 0.0
		while elapsed < attack.attack_duration() - 0.000001:
			var delta := minf(1.0 / fps, attack.attack_duration() - elapsed)
			attack.advance_combat(delta)
			elapsed += delta
		check(hits == before + 1, "sword hits once at %d Hz without skipping active substeps" % fps)
		check(not attack.is_attacking, "source duration remains stable at %d Hz" % fps)
		check(attack.visuals[0].source_tick == 41, "same final source pose at %d Hz" % fps)
		attack.get_parent().queue_free()


func _test_sword_cancellation() -> void:
	var attack := fresh_combat()
	attack.request_attack()
	attack.advance_combat(0.01)
	check(attack.hitboxes[0].active, "first source cut enters active phase")
	attack.hitboxes[0].clashed.emit(attack.hitboxes[1], Vector2.ZERO)
	attack.advance_combat(0.025)
	check(not attack.hitboxes[0].active, "clashed cut stays cancelled on subsequent source substeps")
	attack._start_attack(2)
	attack.advance_combat(0.01)
	check(attack.hitboxes[1].active, "next source cut starts with its own cancellation state")
	attack.hitboxes[1].attack_parried.emit(dummy, Vector2.ZERO)
	attack.advance_combat(0.025)
	check(not attack.hitboxes[1].active, "parried cut stays cancelled on subsequent source substeps")
	attack.get_parent().queue_free()


func _test_detached_tails() -> void:
	var attack := fresh_combat()
	attack.request_attack()
	var old := attack.visuals[0]
	old.set_physics_process(false)
	check(old.get_parent() == world, "slash is instantiated in world instead of under player")
	attack.advance_combat(attack.attack_duration())
	check(old.released and old.trail_opacity == 1.0 and old.mesh != null,
		"stopping attack retains its full outgoing tail")
	var frozen_position := old.global_position
	attack.get_parent().position += Vector2(90, -20)
	old.advance_tail(0.035)
	check(old.global_position == frozen_position, "released tail does not follow actor motion")
	check(old.trail_opacity > 0.0 and old.trail_opacity < 1.0, "tail fades gradually after attack ends")
	check(old.emitted_particle_count == attack.sweep_particle_count, "sweep distributes the complete particle budget over active path")
	attack.request_attack()
	check(attack.visuals[1] != old and attack.visuals[1].material != old.material,
		"next attack has its own mesh and shader state")
	attack.advance_combat(attack.chain_time())
	attack._start_attack(1)
	check(attack.visuals[0] != old and is_instance_valid(old), "reusing combo step does not erase its old instance")
	old.advance_tail(0.5)
	attack.get_parent().queue_free()
	await physics_frame
	await physics_frame
	await create_timer(0.5).timeout
	check(not is_instance_valid(old), "detached tail frees itself after fading")


func _test_hitstop_and_shake() -> void:
	juice.hitstop_enabled = true
	juice.screen_shake_enabled = true
	player.position = Vector2(-100, 0)
	player.get_node("Sprite").flip_h = false
	await physics_frame
	await physics_frame
	combat._start_attack(1)
	combat.advance_combat(0.06)
	check(paused and juice.hitstop_remaining > 0.0 and combat._elapsed < 0.06,
		"real confirmed hit freezes at contact instead of spending the remaining frame")
	check(juice.shake_remaining > 0.0, "real confirmed hit also triggers camera shake")
	await _await_unpaused()
	combat.advance_combat(combat.attack_duration())
	player.position = Vector2(800, -100)
	await physics_frame
	await physics_frame
	combat._start_attack(1)
	combat.advance_combat(0.09)
	combat.set_physics_process(true)
	var phase_before := combat.visuals[0].phase
	juice.hitstop(0.035)
	check(paused and juice.hitstop_remaining > 0.0, "hitstop pauses scene immediately")
	await create_timer(0.012, true, false, true).timeout
	check(paused and is_equal_approx(combat.visuals[0].phase, phase_before), "slash stays frozen during hitstop")
	var event := InputEventAction.new()
	event.action = "attack"
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	check(paused and not combat._queued,
		"an attack pressed during a freeze is held, not applied mid-freeze")
	event = InputEventAction.new()
	event.action = "attack"
	event.pressed = false
	Input.parse_input_event(event)
	await _await_unpaused()
	check(not paused and juice.hitstop_remaining == 0.0, "hitstop resumes scene automatically")
	check(combat._queued, "the held attack is settled the moment the freeze ends")
	combat.set_physics_process(false)
	combat.advance_combat(combat.attack_duration() * 2.0)
	var camera := world.get_node("Camera2D") as Camera2D
	camera.offset = Vector2(3, -2)
	juice.shake(1.2, 0.1)
	await create_timer(0.025, true, false, true).timeout
	var displacement := camera.offset - Vector2(3, -2)
	check(displacement.length() > 0.0 and displacement.length() <= 1.7, "camera shake is subtle and bounded")
	await create_timer(0.12, true, false, true).timeout
	check(camera.offset == Vector2(3, -2), "camera shake restores exact original offset")
	camera.offset = Vector2.ZERO
	paused = true
	juice.hitstop(0.01)
	await create_timer(0.02, true, false, true).timeout
	check(paused, "hitstop cannot release an externally owned pause")
	paused = false
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false


func _test_dash_juice() -> void:
	# A dash should land with a short freeze and a camera shove that follows the
	# dash axis, so the jolt reads as "you went that way".
	juice.hitstop_enabled = true
	juice.screen_shake_enabled = true
	var thrust := player.get_node("DashThrust") as DashThrust
	thrust.finish()
	player.position = Vector2(800, -100)
	player.velocity = Vector2.ZERO
	player.is_dashing = false
	player.dash_timer = 0.0
	player.dash_cooldown_timer = 0.0
	player.can_dash = true
	await physics_frame
	Input.action_press("move_right")
	Input.action_press("dash")
	# The press has to reach the input state before _try_start_dash() reads it.
	await physics_frame
	player._try_start_dash()
	Input.action_release("dash")
	Input.action_release("move_right")
	check(player.is_dashing and player.dash_dir == Vector2.RIGHT, "the dash follows the pressed axis")
	check(player.dash_hitstop > 0.0, "dash hitstop is set up in the inspector")
	check(paused and juice.hitstop_remaining > 0.0, "a dash freezes the scene briefly")
	check(juice.shake_axis() == Vector2.RIGHT, "the camera is shoved along the dash direction")
	await _await_unpaused()
	player.is_dashing = false
	player.dash_timer = 0.0
	player.dash_cooldown_timer = 0.0
	player.can_dash = true
	thrust.finish()

	# A vertical dash shoves the camera vertically instead.
	await physics_frame
	Input.action_press("move_up")
	Input.action_press("dash")
	await physics_frame
	player._try_start_dash()
	Input.action_release("dash")
	Input.action_release("move_up")
	check(juice.shake_axis() == Vector2.UP, "a vertical dash shoves the camera vertically")
	await _await_unpaused()
	check(not paused, "dash hitstop releases the scene")
	player.is_dashing = false
	player.dash_timer = 0.0
	player.dash_cooldown_timer = 0.0
	player.can_dash = true
	thrust.finish()
	await physics_frame

	# The shake must actually travel along one axis, not jitter both.
	var camera := world.get_node("Camera2D") as Camera2D
	camera.offset = Vector2.ZERO
	juice.shake(3.0, 0.2, Vector2.RIGHT)
	await create_timer(0.03, true, false, true).timeout
	check(absf(camera.offset.x) > 0.0 and absf(camera.offset.y) < 0.001,
		"a directional shake only moves along its axis")
	await create_timer(0.25, true, false, true).timeout
	check(camera.offset == Vector2.ZERO, "a directional shake restores the camera")
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false


func _test_dash_thrust_through_hitstop() -> void:
	# The reported bug: attack and dash on the same frame. The dash freezes the
	# scene, the attack press lands inside that freeze, and it used to be
	# swallowed - so the intended thrust came out as a plain dash.
	juice.hitstop_enabled = true
	juice.screen_shake_enabled = false
	var thrust := player.get_node("DashThrust") as DashThrust
	thrust.finish()
	combat.cancel_attack()
	player.position = Vector2(800, -100)
	player.velocity = Vector2.ZERO
	player.is_dashing = false
	player.dash_timer = 0.0
	player.dash_cooldown_timer = 0.0
	player.dash_buffer_timer = 0.0
	player.can_dash = true
	await physics_frame
	player.set_physics_process(true)
	await physics_frame
	await physics_frame

	var original_hitstop: float = player.dash_hitstop
	player.dash_hitstop = 0.12
	Input.action_press("attack")
	Input.action_press("dash")
	await physics_frame
	await physics_frame
	check(player.is_dashing, "the dash started from the pressed dash key")
	check(paused, "the dash froze the scene before the attack could be read")
	check(not thrust.active, "the attack is held, not fired mid-freeze")
	Input.action_release("attack")
	Input.action_release("dash")

	var guard := 0
	while guard < 90 and not thrust.active:
		await physics_frame
		guard += 1
	check(thrust.active, "an attack held through the dash freeze still becomes a thrust")
	check(player.is_dashing, "the thrust did not cancel or restart the dash")
	await _await_unpaused()
	thrust.finish()
	if is_instance_valid(thrust.visual):
		# Do not leave a fading beam behind: later tests count the group.
		thrust.visual.queue_free()
	player.dash_hitstop = original_hitstop
	player.is_dashing = false
	player.dash_timer = 0.0
	player.dash_cooldown_timer = 0.0
	player.can_dash = true
	player.dash_buffer_timer = 0.0
	player.set_physics_process(false)
	combat.cancel_attack()
	combat.set_physics_process(false)
	await physics_frame

	# The same buffer has to carry a dash press, not just an attack.
	player.dash_buffer_timer = 0.0
	juice.hitstop(0.05)
	Input.action_press("dash")
	await physics_frame
	Input.action_release("dash")
	await _await_unpaused()
	check(player.dash_buffer_timer > 0.0,
		"a dash pressed during a freeze is buffered for the player")
	player.dash_buffer_timer = 0.0
	await physics_frame
	juice.hitstop_enabled = false
	juice.screen_shake_enabled = false


func _test_dash_jet() -> void:
	# Air waves belong to every dash; the particle jet and the perpendicular
	# streaks only to a plain dash, because a dash attack already has its beam.
	var jet := player.get_node("DashJet") as DashJet
	player.position = Vector2(800, -100)
	jet.fire(Vector2.RIGHT, true)
	check(jet._rings.size() == 3, "a dash spawns three air-wave rings")
	check(jet._particles != null and jet._bars != null,
		"a plain dash adds the jet particles and the perpendicular streaks")
	check(is_instance_valid(jet._root) and jet._root.get_parent() == world,
		"the exhaust lives in the world, not under the player")
	check(is_zero_approx(jet._root.rotation), "the rings line up with a horizontal dash")
	var first := jet._rings[0]
	var start_radius := first.scale.x
	jet._time = 0.0
	jet._process(0.02)
	check(first.visible and not jet._rings[2].visible,
		"the three rings are staggered, not fired together")
	jet._process(0.1)
	check(first.scale.x > start_radius, "the ring grows from small to large")
	check(first.position.x < 0.0, "the ring drifts opposite the dash")
	# The speed spread is what separates the three rings into a fan.
	jet._finish()
	await process_frame

	# A ring is born where the character is at that moment, not at the dash origin.
	player.position = Vector2(800, -100)
	jet.fire(Vector2.RIGHT, true)
	jet._process(0.02)
	var first_born := jet._rings[0].position.x
	player.position += Vector2.RIGHT * 60.0
	jet._process(0.09)
	check(jet._rings[2].position.x > first_born + 20.0,
		"each ring is emitted at the character's current position")
	jet._finish()
	await process_frame

	var original_spread := jet.ring_speed_spread
	jet.ring_speed_spread = 0.0
	jet.fire(Vector2.RIGHT, true)
	jet._process(0.15)
	var flat_x := jet._rings[2].position.x
	jet._finish()
	await process_frame

	jet.ring_speed_spread = 0.7
	jet.fire(Vector2.RIGHT, true)
	jet._process(0.15)
	var spread_x := jet._rings[2].position.x
	check(spread_x < flat_x - 1.0,
		"the speed spread pushes the later rings further behind")
	jet._finish()
	jet.ring_speed_spread = original_spread
	await process_frame

	jet.fire(Vector2.UP, false)
	check(jet._rings.size() == 3, "a dash attack still gets the air waves")
	check(jet._particles == null and jet._bars == null,
		"a dash attack skips the jet that would fight its beam")
	check(is_equal_approx(jet._root.rotation, -PI / 2.0), "a vertical dash turns the rings upright")
	jet._finish()
	await process_frame
	check(not is_instance_valid(jet._root), "the exhaust cleans itself up")


func _test_afterimages() -> void:
	var trail := player.get_node("AfterimageTrail") as AfterimageTrail
	var sprite := player.get_node("Sprite") as Sprite2D
	for ghost in get_nodes_in_group("afterimages"):
		ghost.free()
	# Drive the trail by hand: its own physics pass would double up with the
	# manual ticks below.
	trail.set_physics_process(false)
	player.is_dashing = false
	trail._physics_process(0.016)
	player.position = Vector2(800, -100)
	await process_frame
	player.is_dashing = true
	for i in range(3):
		player.position += Vector2.RIGHT * 30.0
		await process_frame
		trail._physics_process(trail.interval)

	var ghosts := get_nodes_in_group("afterimages")
	check(ghosts.size() == 3, "one afterimage per interval while dashing")
	var ghost := ghosts[0] as Sprite2D
	check(ghost.texture == sprite.texture, "afterimage copies the frame texture")
	check(ghost.hframes == sprite.hframes and ghost.frame == sprite.frame,
		"afterimage copies the current frame index")
	check(ghost.material is ShaderMaterial, "afterimage is drawn with the flat-colour shader")
	check(ghost.z_index < player.z_index, "afterimage sits behind the character")
	var on_spot := false
	for candidate in ghosts:
		if (candidate as Node2D).global_position.distance_to(sprite.global_position) < 1.0:
			on_spot = true
	check(on_spot, "the newest afterimage lands on the character's actual position")

	# A dash that stopped moving must not stack ghosts in one spot.
	trail._physics_process(trail.interval)
	trail._physics_process(trail.interval)
	check(get_nodes_in_group("afterimages").size() == 3,
		"a dash that stops moving stops dropping afterimages")

	ghost._process(ghost.lifetime)
	await process_frame
	check(get_nodes_in_group("afterimages").size() == 2,
		"an afterimage frees itself after its lifetime")

	for leftover in get_nodes_in_group("afterimages"):
		leftover.free()
	player.is_dashing = false
	trail.set_physics_process(true)
	await process_frame


func _test_arbitration() -> void:
	var a := Node2D.new()
	var b := Node2D.new()
	a.position = Vector2(900, -200)
	b.position = a.position
	world.add_child(a)
	world.add_child(b)
	var player_box := _box(a, 8, 80)
	var enemy_box := _box(b, 16, 40)
	var player_hurt := Hurtbox.new()
	player_hurt.owner_actor = a
	player_hurt.collision_layer = 32
	player_hurt.monitoring = false
	a.add_child(player_hurt)
	var collision := CollisionShape2D.new()
	collision.shape = RectangleShape2D.new()
	collision.shape.size = Vector2(30, 30)
	player_hurt.add_child(collision)
	await physics_frame
	await physics_frame
	player_box.activate()
	enemy_box.activate()
	player_box._physics_process(0.0)
	check(not player_box.active and not enemy_box.active, "clash cancels both weapons")
	var parries := [0]
	player_hurt.parried.connect(func(_d: AttackData, _a: Node2D, _p: Vector2): parries[0] += 1)
	player_hurt.is_parrying = true
	player_box.activate()
	enemy_box.activate()
	player_box._physics_process(0.0)
	check(parries[0] == 1 and not enemy_box.active and player_box.active, "parry takes precedence over clash")
	player_hurt.is_parrying = false
	player_hurt.is_invincible = true
	check(not player_hurt.receive_hit(AttackData.new(), b, b.position), "invincibility rejects damage")
	a.queue_free()
	b.queue_free()


func _box(actor: Node2D, layer: int, mask: int) -> Hitbox:
	var box := Hitbox.new()
	box.owner_actor = actor
	box.attack_data = AttackData.new()
	box.collision_layer = layer
	box.collision_mask = mask
	var collision := CollisionShape2D.new()
	collision.name = "CollisionShape2D"
	collision.shape = RectangleShape2D.new()
	collision.shape.size = Vector2(30, 30)
	box.add_child(collision)
	actor.add_child(box)
	box.set_physics_process(false)
	return box


func _test_enemy_base() -> void:
	var enemy := EnemyBase.new()
	world.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.on_parried(player)
	enemy.take_damage(AttackData.new(), player)
	check(enemy.state == EnemyBase.State.STAGGERED and enemy.current_hp == 15, "enemy parry stagger and 1.5 multiplier preserved")
	enemy.take_damage(AttackData.new(), player)
	check(enemy.state == EnemyBase.State.DEAD and enemy.is_queued_for_deletion(), "enemy base dies at zero HP")


func _test_attack_buffer() -> void:
	var attack := fresh_combat()
	attack.attack_buffer = 0.05
	attack.request_attack()
	check(attack.has_pending_attack() and not attack.is_attacking,
		"attack press waits out its buffer instead of swinging at once")
	check(attack.visuals[0] == null, "no slash exists while the buffer runs")
	attack.advance_combat(0.03)
	check(not attack.is_attacking, "buffer still holding after 30 ms")
	attack.advance_combat(0.03)
	check(attack.is_attacking and attack.current_step == 1, "slash starts once the buffer expires")
	attack.get_parent().queue_free()


func _test_dash_directions() -> void:
	# The dash is four-way: left/right beats up/down, up/down beats the facing
	# direction, and no combination may ever produce a diagonal (a diagonal aimed
	# into the floor is what used to slide along the ground).
	var probe := fresh_combat()
	var actor := probe.get_parent() as CharacterBody2D
	var sprite := actor.get_node("Sprite") as Sprite2D
	sprite.flip_h = false
	var cases := [
		{"keys": ["move_right"], "expect": Vector2.RIGHT, "why": "right dashes right"},
		{"keys": ["move_left"], "expect": Vector2.LEFT, "why": "left dashes left"},
		{"keys": ["move_up"], "expect": Vector2.UP, "why": "up alone dashes up"},
		{"keys": ["move_down"], "expect": Vector2.DOWN, "why": "down alone dashes down"},
		{"keys": ["move_left", "move_up"], "expect": Vector2.LEFT, "why": "left beats up"},
		{"keys": ["move_right", "move_down"], "expect": Vector2.RIGHT, "why": "right beats down"},
		{"keys": ["move_right", "move_up"], "expect": Vector2.RIGHT, "why": "right beats up-right"},
	]
	for entry in cases:
		for key in entry["keys"]:
			Input.action_press(key)
		var dir: Vector2 = actor._get_dash_direction()
		for key in entry["keys"]:
			Input.action_release(key)
		check(dir == entry["expect"], entry["why"])
		check(dir.x == 0.0 or dir.y == 0.0, "no diagonal dash for %s" % str(entry["keys"]))
	# flip_h = true is "facing right" here, the same convention player.gd uses.
	sprite.flip_h = false
	check(actor._get_dash_direction() == Vector2.LEFT, "no input dashes where the sprite faces (left)")
	sprite.flip_h = true
	check(actor._get_dash_direction() == Vector2.RIGHT, "no input dashes where the sprite faces (right)")
	sprite.flip_h = false
	Input.action_press("jump")
	check(actor._get_dash_direction() == Vector2.UP, "jump alone still aims the dash up")
	Input.action_press("move_right")
	check(actor._get_dash_direction() == Vector2.RIGHT,
		"a held side key keeps the dash horizontal even while jump is down")
	Input.action_release("move_right")
	Input.action_release("jump")
	check(not Input.is_action_pressed("jump") and not Input.is_action_pressed("move_right"),
		"dash direction probes release their input")
	probe.get_parent().queue_free()
	await process_frame


func _test_dash_claims_strike() -> void:
	# Attack and dash pressed together: the dash takes the strike as a thrust and
	# no slash is ever created.
	var attack := fresh_combat()
	var actor := attack.get_parent() as CharacterBody2D
	actor.position = Vector2(-40, 0)
	actor.get_node("Sprite").flip_h = false
	attack.attack_buffer = 0.05
	attack.request_attack()
	start_dash(actor, Vector2.RIGHT)
	var thrust := actor.get_node("DashThrust") as DashThrust
	check(not attack.has_pending_attack(), "dash consumes the buffered press")
	check(not attack.is_attacking and attack.current_step == 0, "buffered press never becomes a slash")
	check(thrust.active, "simultaneous attack and dash becomes a thrust")
	check(get_nodes_in_group("thrust_effects").size() == 1, "thrust beam is alive")
	thrust.finish()
	await process_frame
	attack.get_parent().queue_free()
	await process_frame

	# Same frame, but the dash lands first: pressing attack on an already-dashing
	# actor must also become a thrust rather than a slash.
	attack = fresh_combat()
	actor = attack.get_parent() as CharacterBody2D
	actor.position = Vector2(-40, 0)
	actor.get_node("Sprite").flip_h = false
	attack.attack_buffer = 0.05
	start_dash(actor, Vector2.RIGHT)
	attack.request_attack()
	thrust = actor.get_node("DashThrust") as DashThrust
	check(not attack.has_pending_attack() and not attack.is_attacking,
		"attack pressed during a dash does not start a slash")
	check(thrust.active, "attack pressed during a dash becomes a thrust")
	thrust.finish()
	await process_frame
	attack.get_parent().queue_free()
	await process_frame

	# A dash arriving mid-slash stops it immediately and chains into the thrust.
	attack = fresh_combat()
	actor = attack.get_parent() as CharacterBody2D
	actor.position = Vector2(-40, 0)
	actor.get_node("Sprite").flip_h = false
	attack.request_attack()
	attack.advance_combat(0.02)
	check(attack.is_attacking, "slash is running before the dash")
	var old := attack.visuals[0]
	start_dash(actor, Vector2.RIGHT)
	thrust = actor.get_node("DashThrust") as DashThrust
	check(not attack.is_attacking and attack.current_step == 0, "dash cancels the running slash")
	check(old.released and old.trail_opacity == 1.0, "cancelled slash releases its visible tail")
	check(thrust.active, "cancelled slash chains straight into the thrust")
	check(attack.hitboxes[0].active == false, "cancelled slash no longer owns damage")
	thrust.finish()
	await process_frame
	attack.get_parent().queue_free()
	await process_frame


func _test_dash_windows() -> void:
	# 1) A dash past its opening frames refuses the attack: no thrust, and no
	# slash either, because the dash is already committed.
	var attack := fresh_combat()
	var actor := attack.get_parent() as CharacterBody2D
	var thrust := actor.get_node("DashThrust") as DashThrust
	start_dash(actor, Vector2.RIGHT)
	check(thrust.can_claim_dash(), "a fresh dash still accepts an attack")
	actor.dash_timer = actor.dash_duration - (thrust.dash_attack_window + 0.02)
	check(not thrust.can_claim_dash(), "dash past its window refuses the thrust")
	var beams := get_nodes_in_group("thrust_effects").size()
	attack.request_attack()
	check(not thrust.active, "attack pressed late in the dash does not thrust")
	check(not attack.is_attacking and not attack.has_pending_attack(),
		"attack pressed late in the dash does not start a slash")
	check(get_nodes_in_group("thrust_effects").size() == beams,
		"the refused press spawns no beam")
	actor.is_dashing = false
	attack.get_parent().queue_free()
	await process_frame

	# 2) A swing past its opening frames refuses the dash outright, so the dash
	# never starts and nothing has to be cancelled.
	attack = fresh_combat()
	actor = attack.get_parent() as CharacterBody2D
	thrust = actor.get_node("DashThrust") as DashThrust
	attack.request_attack()
	attack.advance_combat(attack.attack_dash_window + 0.03)
	check(attack.is_attacking, "the swing is running")
	check(not attack.allows_dash(), "swing past its window refuses a dash")
	check(not actor._can_dash(), "player will not start a dash mid-swing")
	check(not start_dash(actor, Vector2.RIGHT) and not actor.is_dashing,
		"dash pressed mid-swing never starts")
	check(attack.is_attacking and not thrust.active,
		"the refused dash leaves the swing running and spawns no thrust")
	attack.get_parent().queue_free()
	await process_frame

	# 3) Inside the window the dash still takes over the swing.
	attack = fresh_combat()
	actor = attack.get_parent() as CharacterBody2D
	thrust = actor.get_node("DashThrust") as DashThrust
	attack.request_attack()
	attack.advance_combat(0.01)
	check(attack.allows_dash(), "dash inside the attack window is allowed")
	check(start_dash(actor, Vector2.RIGHT), "dash inside the window starts")
	check(thrust.active, "dash inside the window becomes a thrust")
	check(not attack.is_attacking, "the opening swing is replaced by the thrust")
	thrust.finish()
	actor.is_dashing = false
	attack.get_parent().queue_free()
	await process_frame

	# 4) A press still in the buffer always accepts the dash: no swing exists
	# yet, so the window has nothing to protect.
	attack = fresh_combat()
	actor = attack.get_parent() as CharacterBody2D
	thrust = actor.get_node("DashThrust") as DashThrust
	attack.attack_buffer = 0.04
	attack.attack_dash_window = 0.0
	attack.request_attack()
	check(attack.has_pending_attack(), "press is buffered")
	check(attack.allows_dash(), "a buffered press accepts the dash regardless of the window")
	start_dash(actor, Vector2.RIGHT)
	check(not attack.has_pending_attack() and not attack.is_attacking,
		"the dash consumes the buffered press instead of swinging")
	check(thrust.active, "buffered press becomes a thrust")
	thrust.finish()
	actor.is_dashing = false
	attack.get_parent().queue_free()
	await process_frame


func _test_thrust_length() -> void:
	# length_per_dash stretches both ends of the band: past the actor AND back
	# behind the dash origin. At 1.0 there must be no overhang at all, so the
	# streak ends exactly where the actor stands.
	var attack := fresh_combat()
	var actor := attack.get_parent() as CharacterBody2D
	var thrust := actor.get_node("DashThrust") as DashThrust
	var dash_travel: float = actor.dash_speed * actor.dash_duration
	var start := Vector2(700, -100)
	actor.position = start

	thrust.length_per_dash = 1.0
	start_dash(actor, Vector2.RIGHT)
	thrust.request_attack()
	var beam := thrust.visual
	actor.position = start + Vector2.RIGHT * dash_travel
	beam.advance_active(0.0)
	check(is_equal_approx(beam.band_span(), dash_travel),
		"length_per_dash 1.0 keeps the band exactly on the dash path")
	check(is_zero_approx(beam.front_reach()),
		"1.0 leaves no overhang past the actor")
	thrust.finish()
	actor.is_dashing = false
	await process_frame

	thrust.length_per_dash = 1.6
	actor.position = start
	start_dash(actor, Vector2.RIGHT)
	thrust.request_attack()
	beam = thrust.visual
	actor.position = start + Vector2.RIGHT * dash_travel
	beam.advance_active(0.0)
	check(is_equal_approx(beam.band_span(), dash_travel * 1.6),
		"length_per_dash 1.6 multiplies the whole band")
	check(beam.front_reach() > 1.0,
		"the extra length reaches past the actor")
	check(beam.back_reach() > dash_travel + 1.0,
		"the extra length also reaches behind the dash origin")
	check(is_equal_approx(beam.front_reach(), beam.back_reach() - dash_travel),
		"the extra length is split evenly between the two ends")
	thrust.finish()
	actor.is_dashing = false
	await process_frame

	# An attack pressed a couple of frames into the dash must still anchor the
	# band at the dash origin, not at the press.
	var late := fresh_combat()
	var late_actor := late.get_parent() as CharacterBody2D
	var late_thrust := late_actor.get_node("DashThrust") as DashThrust
	var late_start := Vector2(600, -100)
	late_actor.position = late_start
	late_thrust.length_per_dash = 1.0
	start_dash(late_actor, Vector2.RIGHT)
	late_actor.position = late_start + Vector2.RIGHT * 30.0
	late_thrust.request_attack()
	late_actor.position = late_start + Vector2.RIGHT * dash_travel
	late_thrust.visual.advance_active(0.0)
	check(is_equal_approx(late_thrust.visual.back_reach(), dash_travel),
		"a late press still anchors the band at the dash origin")
	late_thrust.finish()
	late_actor.is_dashing = false
	late.get_parent().queue_free()
	await process_frame

	attack.get_parent().queue_free()
	await process_frame


func _test_blocked_thrust() -> void:
	# A dash pressed against a wall covers no ground, so there is no streak to
	# draw - not even with length_per_dash cranked up.
	var attack := fresh_combat()
	var actor := attack.get_parent() as CharacterBody2D
	var thrust := actor.get_node("DashThrust") as DashThrust
	thrust.length_per_dash = 1.6
	start_dash(actor, Vector2.RIGHT)
	thrust.request_attack()
	var beam := thrust.visual
	beam.advance_active(0.05)
	check(is_zero_approx(beam.band_span()),
		"a dash with no travel collapses the band")
	check(not beam.is_band_visible(),
		"a dash with no travel draws nothing, whatever length_per_dash says")
	thrust.finish()
	actor.is_dashing = false
	attack.get_parent().queue_free()
	await process_frame


func _test_thrust() -> void:
	var attack := fresh_combat()
	var actor := attack.get_parent() as CharacterBody2D
	# Stand to the right of the dummy and thrust left, straight through it.
	actor.position = Vector2(-60, 0)
	actor.get_node("Sprite").flip_h = true
	var thrust := actor.get_node("DashThrust") as DashThrust
	var before_hits := hits
	start_dash(actor, Vector2.LEFT)
	thrust.request_attack()
	check(thrust.active, "thrust fires on the dash")
	var beam := thrust.visual
	check(is_instance_valid(beam) and beam.get_parent() == world, "beam is added to the world, not the actor")
	var dash_travel: float = actor.dash_speed * actor.dash_duration
	check(is_equal_approx(beam.travel, dash_travel),
		"beam is sized to the dash travel distance")
	check(beam.band_span() <= dash_travel + 0.001,
		"band never covers more ground than the dash travelled")
	check(beam.width >= 20.0, "beam is visibly wider than a basic slash")
	check(beam.get_child_count() == 4,
		"beam stacks refraction, speed lines, core and particles only")
	check(thrust.hitbox.get_node("CollisionShape2D").shape.radius >= 12.0,
		"thrust hitbox matches the beam width")

	# Damage: the sweep follows the dash, so move the actor the way the dash does
	# and let the capsule cover the path it travelled.
	actor.position = Vector2(-160, 0)
	thrust._sweep()
	check(hits == before_hits + 1, "thrust sweep hits the dummy on the dash path")
	check(thrust.hit_reach < beam.travel * 0.5,
		"hit range stays far shorter than the streak, like the MEAC dash")
	check(thrust.last_dash_sequence == actor.dash_sequence, "one thrust per dash")
	check(not thrust.request_attack(), "the same dash cannot thrust twice")

	# The dash keeps its own timer and velocity: a thrust must not extend it.
	var dash_timer: float = actor.dash_timer
	var velocity: Vector2 = actor.velocity
	thrust._physics_process(0.016)
	check(actor.dash_timer == dash_timer and actor.velocity == velocity,
		"thrust does not prolong or alter the dash")

	thrust.finish()
	check(not thrust.active and not thrust.hitbox.active, "thrust ends its hitbox")
	check(beam.released, "beam detaches and fades after the dash")
	var frozen := beam.global_position
	actor.position += Vector2(60, 0)
	beam.advance_fade(0.05)
	check(beam.global_position == frozen, "released beam stays where the thrust ended")
	await create_timer(0.6).timeout
	check(not is_instance_valid(beam), "beam frees itself after fading")
	actor.is_dashing = false
	attack.get_parent().queue_free()
	await process_frame


func _test_effect_intensity() -> void:
	# The single dial must actually reach every layer, otherwise tuning it does
	# nothing visible.
	var attack := fresh_combat()
	attack.effect_intensity = 0.5
	attack.request_attack()
	var slash := attack.visuals[0]
	check(slash.sweep_particle_count == roundi(attack.sweep_particle_count * 0.5),
		"slash intensity scales the sweep particle budget")
	check(is_equal_approx(slash.distortion_strength, attack.distortion_strength * 0.5),
		"slash intensity scales the refraction")
	attack.cancel_attack()
	await process_frame
	attack.get_parent().queue_free()
	await process_frame

	var actor := preload("res://player/player.tscn").instantiate() as CharacterBody2D
	world.add_child(actor)
	actor.set_physics_process(false)
	actor.position = Vector2(600, -100)
	var thrust := actor.get_node("DashThrust") as DashThrust
	thrust.effect_intensity = 0.0
	start_dash(actor, Vector2.RIGHT)
	thrust.request_attack()
	check(is_zero_approx(thrust.visual.intensity),
		"thrust intensity 0 is carried into the beam")
	check(thrust.active and thrust.hitbox.active,
		"intensity 0 hides the beam but keeps the hitbox")
	thrust.finish()
	await process_frame
	thrust.effect_intensity = 1.6
	start_dash(actor, Vector2.RIGHT)
	thrust.request_attack()
	check(is_equal_approx(thrust.visual.intensity, 1.6),
		"thrust intensity above 1 is carried into the beam")
	thrust.finish()
	await process_frame
	actor.queue_free()
	await process_frame


func _blood_count() -> int:
	var count := 0
	for node in world.get_children():
		if node is GPUParticles2D:
			count += 1
	return count
