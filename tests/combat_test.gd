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
	return attack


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
	await create_timer(0.85).timeout
	check(_blood_count() == 0, "blood bursts clean up")
	check(get_nodes_in_group("attack_impacts").is_empty(), "impact bursts clean up")
	check(get_nodes_in_group("slash_effects").is_empty(), "all independent slash instances clean up")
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
	await create_timer(0.05, true, false, true).timeout
	combat.advance_combat(combat.attack_duration())
	player.position = Vector2(800, -100)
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
	check(combat._queued, "attack input is preserved while scene is hitstopped")
	event = InputEventAction.new()
	event.action = "attack"
	event.pressed = false
	Input.parse_input_event(event)
	await create_timer(0.06, true, false, true).timeout
	check(not paused and juice.hitstop_remaining == 0.0, "hitstop resumes scene automatically")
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


func _blood_count() -> int:
	var count := 0
	for node in world.get_children():
		if node is GPUParticles2D:
			count += 1
	return count
