extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred(&"_run")

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(msg)
	else:
		print("  PASS: %s" % msg)

func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	await _test_main_scene_floors()
	await _test_synthetic_obstacles()
	print("HEIGHT OBSTACLE NAV: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _test_main_scene_floors() -> void:
	change_scene_to_file("res://ui/main.tscn")
	await scene_changed
	for _i in range(4):
		await physics_frame
	var world := current_scene as Node2D
	var player := world.get_node("Player") as CharacterBody2D
	player.set_physics_process(false)
	player.get_node("BasicAttack").set_physics_process(false)
	player.hurtbox.is_invincible = true
	for child in world.get_children():
		if child is EnemyBase:
			child.queue_free()
	await process_frame

	# 1) Main F0 (player above) vs F1 (enemy below), separated by floor with right shaft
	for spec in [
		["MeleeEnemy", "res://enemies/enemy_melee.tscn", -1],
		["Skeleton", "res://enemies/ruin_fighter.tscn", 0],
		["Shield", "res://enemies/ruin_fighter.tscn", 1],
		["Fairy", "res://enemies/ruin_fighter.tscn", 2],
		["Kedama_RED", "res://enemies/kedama.tscn", 2],
		["Kedama_ROLL", "res://enemies/kedama.tscn", 3],
		["RuinSword", "res://enemies/ruin_sword.tscn", -1],
	]:
		var ok := await _run_one(world, player, spec, Vector2(-100, -1), Vector2(40, 190), 480)
		check(ok, "main.tscn F1->F0 climb: %s reaches player" % spec[0])

	# 2) Main F1 (player below) vs F0 (enemy above), separated by floor with right shaft
	for spec in [
		["MeleeEnemy", "res://enemies/enemy_melee.tscn", -1],
		["Skeleton", "res://enemies/ruin_fighter.tscn", 0],
		["Fairy", "res://enemies/ruin_fighter.tscn", 2],
		["Kedama_RED", "res://enemies/kedama.tscn", 2],
		["RuinSword", "res://enemies/ruin_sword.tscn", -1],
	]:
		var ok := await _run_one(world, player, spec, Vector2(40, 190), Vector2(-100, -1), 480)
		check(ok, "main.tscn F0->F1 descend: %s reaches player" % spec[0])

	world.queue_free()
	await process_frame

func _test_synthetic_obstacles() -> void:
	var arena := Node2D.new()
	root.add_child(arena)
	current_scene = arena
	# 负坐标的模拟楼层需要位于镜头内，骷髅才允许进入警戒。
	var camera := Camera2D.new()
	camera.position = Vector2(0, -144)
	arena.add_child(camera)
	camera.make_current()
	_solid(arena, Vector2(0, 16), Vector2(640, 32))
	_solid(arena, Vector2(-304, -200), Vector2(32, 464))
	_solid(arena, Vector2(304, -200), Vector2(32, 464))
	# Wide mid platform spanning x=-288..160 (opening right x=160..288)
	_solid(arena, Vector2(-64, -112), Vector2(448, 32))
	# Wide upper platform spanning x=-160..288 (opening left x=-288..-160)
	_solid(arena, Vector2(64, -240), Vector2(448, 32))

	var player: CharacterBody2D = load("res://player/player.tscn").instantiate()
	arena.add_child(player)
	player.set_physics_process(false)
	player.get_node("BasicAttack").set_physics_process(false)
	player.hurtbox.is_invincible = true

	# Wide 1-floor up (player directly above enemy separated by 448px platform)
	for spec in [
		["MeleeEnemy", "res://enemies/enemy_melee.tscn", -1],
		["Skeleton", "res://enemies/ruin_fighter.tscn", 0],
		["Fairy", "res://enemies/ruin_fighter.tscn", 2],
		["Kedama_RED", "res://enemies/kedama.tscn", 2],
		["Kedama_ROLL", "res://enemies/kedama.tscn", 3],
		["RuinSword", "res://enemies/ruin_sword.tscn", -1],
	]:
		var ok := await _run_one(arena, player, spec, Vector2(-120, -129), Vector2(-120, -1), 660)
		check(ok, "wide 1F up detour: %s reaches player" % spec[0])

	# Wide 1-floor down (player directly below enemy separated by 448px platform)
	for spec in [
		["MeleeEnemy", "res://enemies/enemy_melee.tscn", -1],
		["Fairy", "res://enemies/ruin_fighter.tscn", 2],
		["Kedama_ROLL", "res://enemies/kedama.tscn", 3],
		["RuinSword", "res://enemies/ruin_sword.tscn", -1],
	]:
		var ok := await _run_one(arena, player, spec, Vector2(-120, -1), Vector2(-120, -129), 660)
		check(ok, "wide 1F down detour: %s reaches player" % spec[0])

	# The sword should align and charge with the player on the upper floor.
	var ok_sw := await _run_one(arena, player, ["RuinSword", "res://enemies/ruin_sword.tscn", -1],
		Vector2(-220, -129), Vector2(-220, -1), 660)
	check(ok_sw, "RuinSword aligns and begins charging across a wide platform")

	# 2-floor S-curve up & down
	var ok_2f_up := await _run_one(arena, player, ["MeleeEnemy", "res://enemies/enemy_melee.tscn", -1],
		Vector2(120, -257), Vector2(-120, -1), 1300)
	check(ok_2f_up, "2-floor S-curve up: MeleeEnemy reaches player")

	var ok_2f_dn := await _run_one(arena, player, ["Skeleton", "res://enemies/ruin_fighter.tscn", 0],
		Vector2(-120, -1), Vector2(120, -257), 900)
	check(ok_2f_dn, "2-floor S-curve down: Skeleton reaches player")

func _run_one(world: Node2D, player: CharacterBody2D, spec: Array, p_pos: Vector2, e_pos: Vector2, frames: int) -> bool:
	player.global_position = p_pos
	var e: EnemyBase = load(spec[1]).instantiate()
	if spec[2] >= 0:
		e.kind = spec[2]
	e.global_position = e_pos
	world.add_child(e)
	await physics_frame
	# 骷髅隔层不可见时不会主动追击。先在同层真实触发警戒，再让目标跨层。
	if spec[0] in ["Skeleton", "Shield"]:
		check(not e.is_ai_engaged(), "%s does not detect the player through the floor" % spec[0])
		player.global_position = e_pos + Vector2(-signf(e_pos.x) * 152.0, 0)
		for i in 10:
			await physics_frame
			if e.is_ai_engaged():
				break
		check(e.is_ai_engaged() and e.phase == e.AttackPhase.CHASE,
			"%s starts chasing the visible player before the floor change" % spec[0])
		player.global_position = p_pos
	var ok := false
	for _f in range(frames):
		await physics_frame
		if spec[0] in ["MeleeEnemy", "Skeleton", "Shield", "Fairy"]:
			if e.phase != e.AttackPhase.CHASE:
				ok = true
				break
		elif spec[0] == "RuinSword":
			if e.phase == e.Phase.CHARGE:
				ok = true
				break
		else:
			if e.global_position.distance_to(p_pos) < 32.0:
				ok = true
				break
	if not ok:
		print("    DEBUG FAIL %s end=%s goal=%s" % [spec[0], e.global_position, p_pos])
	e.queue_free()
	await process_frame
	return ok

func _solid(parent: Node2D, center: Vector2, size: Vector2) -> void:
	var b := StaticBody2D.new()
	b.position = center
	var c := CollisionShape2D.new()
	var s := RectangleShape2D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	parent.add_child(b)
