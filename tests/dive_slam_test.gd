extends SceneTree

const PLAYER := preload("res://player/player.tscn")
const DUMMY := preload("res://enemies/dummy_enemy.tscn")
const DiveSlamVfx := preload("res://player/dive_slam_vfx.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	root.get_node("Juice").screen_shake_enabled = false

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
	dummy.position = Vector2(36.0, 0.0)
	arena.add_child(dummy)
	var dummy_hits := [0]
	dummy.hit_received.connect(func(_data: AttackData, _attacker: Node2D): dummy_hits[0] += 1)
	var attack := player.get_node("BasicAttack") as BasicAttack
	var slam_count := [0]
	var last_impact := [Vector2.ZERO]
	attack.dive_slam_triggered.connect(func(pos: Vector2):
		slam_count[0] += 1
		last_impact[0] = pos
	)
	await physics_frame

	check(attack.slam_preland_window > 0.0, "slam_preland_window is exposed and positive by default")

	# 1. 空中向正下方冲刺并在落地前窗口内按下攻击，落地时触发砸地特效。
	player.position = Vector2(0.0, -70.0)
	player.velocity = Vector2.ZERO
	player.dash_time_left = player.dash_capacity
	await physics_frame
	Input.action_press(&"move_down")
	Input.action_press(&"dash")
	await physics_frame
	await physics_frame
	Input.action_release(&"dash")
	check(player.is_dashing and player.dash_dir.is_equal_approx(Vector2.DOWN),
		"player enters straight downward dash in air")
	Input.action_press(&"attack")
	await physics_frame
	await physics_frame
	Input.action_release(&"attack")
	Input.action_release(&"move_down")
	for _i in range(25):
		if player.is_on_floor():
			break
		await physics_frame
	check(player.is_on_floor() and slam_count[0] == 1,
		"landing within window after downward dash attack triggers dive slam")

	var effects := get_nodes_in_group(&"dive_slam_effects")
	check(effects.size() == 1, "one DiveSlamVfx node is spawned")
	var vfx := effects[0] as DiveSlamVfx
	check(vfx.global_position.is_equal_approx(last_impact[0]),
		"DiveSlamVfx spawns at landing impact position")
	check(vfx.get_node_or_null("SlamRing") == null, "SlamRing has been removed")
	var blue_left := vfx.get_node_or_null("BlueSlamParticles") as GPUParticles2D
	var blue_right := vfx.get_node_or_null("BlueSlamParticlesRight") as GPUParticles2D
	var stone_left := vfx.get_node_or_null("StoneSlamParticles") as GPUParticles2D
	var stone_right := vfx.get_node_or_null("StoneSlamParticlesRight") as GPUParticles2D
	check(blue_left != null and blue_right != null and stone_left != null and stone_right != null,
		"DiveSlamVfx spawns left and right outward blue and stone particle emitters")
	check(blue_left.one_shot and blue_left.emitting and is_equal_approx(blue_left.explosiveness, 1.0)
		and blue_right.one_shot and blue_right.emitting and is_equal_approx(blue_right.explosiveness, 1.0)
		and stone_left.one_shot and stone_left.emitting and is_equal_approx(stone_left.explosiveness, 1.0)
		and stone_right.one_shot and stone_right.emitting and is_equal_approx(stone_right.explosiveness, 1.0),
		"all four particle emitters burst via one_shot restart")
	check(DiveSlamVfx.PARTICLE_LIFETIME < 0.72
		and blue_left.process_material is ShaderMaterial
		and stone_left.process_material is ShaderMaterial,
		"DiveSlamVfx uses shortened lifetime and custom particle process shader")
	var blue_left_dir: Vector3 = (blue_left.process_material as ShaderMaterial).get_shader_parameter("direction")
	var blue_right_dir: Vector3 = (blue_right.process_material as ShaderMaterial).get_shader_parameter("direction")
	var stone_left_dir: Vector3 = (stone_left.process_material as ShaderMaterial).get_shader_parameter("direction")
	var stone_right_dir: Vector3 = (stone_right.process_material as ShaderMaterial).get_shader_parameter("direction")
	check(blue_left_dir.x < 0.0 and blue_left_dir.y < 0.0
		and blue_right_dir.x > 0.0 and blue_right_dir.y < 0.0
		and stone_left_dir.x < 0.0 and stone_left_dir.y < 0.0
		and stone_right_dir.x > 0.0 and stone_right_dir.y < 0.0,
		"particles burst outward to both sides with upward lift")
	check(dummy_hits[0] == 1, "dive slam deals damage once to nearby grounded enemy")
	await physics_frame
	await physics_frame
	check(dummy_hits[0] == 1, "dive slam does not double-hit the same enemy across frames")
	for _i in range(70):
		if not is_instance_valid(vfx):
			break
		await physics_frame
	check(not is_instance_valid(vfx), "DiveSlamVfx cleans itself up after finishing")

	# 2. 非冲刺状态在空中向下按攻击落地，不触发下砸特效。
	attack.cancel_attack()
	player.is_dashing = false
	player.position = Vector2(0.0, -40.0)
	player.velocity = Vector2(0.0, 200.0)
	await physics_frame
	Input.action_press(&"move_down")
	Input.action_press(&"attack")
	await physics_frame
	await physics_frame
	Input.action_release(&"attack")
	Input.action_release(&"move_down")
	for _i in range(40):
		if player.is_on_floor():
			break
		await physics_frame
	check(player.is_on_floor() and slam_count[0] == 1,
		"normal airborne downward attack without dash does not trigger dive slam")

	# 3. 空中斜下方冲刺按攻击落地，不触发下砸特效。
	attack.cancel_attack()
	player.position = Vector2(0.0, -60.0)
	player.velocity = Vector2.ZERO
	player.dash_time_left = player.dash_capacity
	await physics_frame
	Input.action_press(&"move_right")
	Input.action_press(&"move_down")
	Input.action_press(&"dash")
	await physics_frame
	await physics_frame
	Input.action_release(&"dash")
	Input.action_press(&"attack")
	await physics_frame
	await physics_frame
	Input.action_release(&"attack")
	Input.action_release(&"move_right")
	Input.action_release(&"move_down")
	for _i in range(30):
		if player.is_on_floor():
			break
		await physics_frame
	check(player.is_on_floor() and slam_count[0] == 1,
		"diagonal downward dash attack does not trigger dive slam")

	# 4. 超过落地前窗口后才落地，不触发下砸特效。
	attack.cancel_attack()
	attack.slam_preland_window = 0.05
	player.position = Vector2(0.0, -280.0)
	player.velocity = Vector2.ZERO
	player.dash_time_left = player.dash_capacity
	await physics_frame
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
	for _i in range(60):
		if player.is_on_floor():
			break
		await physics_frame
	check(player.is_on_floor() and slam_count[0] == 1,
		"expired pre-land window does not trigger dive slam")

	print("DIVE SLAM: %d checks, %d failures" % [checks, failures])
	arena.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
