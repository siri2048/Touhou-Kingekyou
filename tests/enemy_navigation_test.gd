extends SceneTree

const FairyNavigator := preload("res://enemies/fairy_astar_navigator.gd")

var checks := 0
var failures := 0
var world: Node2D
var player: CharacterBody2D
var enemy: CharacterBody2D


func _initialize() -> void:
	call_deferred(&"_run")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)


func block(center: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = center
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	shape.shape = rectangle
	body.add_child(shape)
	world.add_child(body)
	return body


func arena(start: Vector2, goal: Vector2, fuel: float = 1.6, floor_y: float = 0.0) -> void:
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	world = Node2D.new()
	root.add_child(world)
	current_scene = world
	block(Vector2(0, floor_y + 16.0), Vector2(640, 32))
	player = load("res://player/player.tscn").instantiate()
	player.position = goal
	world.add_child(player)
	player.set_physics_process(false)
	player.get_node("BasicAttack").set_physics_process(false)
	player.hurtbox.is_invincible = true
	enemy = load("res://enemies/enemy_melee.tscn").instantiate()
	enemy.position = start
	enemy.flight_duration = fuel
	world.add_child(enemy)
	for _frame in range(4):
		await physics_frame


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	# 顶棚挡住直接上升，必须先远离右侧目标，退出顶棚再越过高墙。
	await arena(Vector2(-100, 0), Vector2(110, 0))
	block(Vector2(-100, -88), Vector2(144, 16))
	block(Vector2(0, -100), Vector2(32, 200))
	var retreated := false
	var crossed := false
	var attacked := false
	var moved_target_in_air := false
	var retained_air_route := false
	for frame in range(1200):
		await physics_frame
		if not moved_target_in_air and not enemy.is_on_floor() and enemy._route_index < enemy._route.size():
			player.position.x += 60.0
			enemy._follow_route(0.0)
			retained_air_route = not enemy._route.is_empty() and not enemy._navigator.searching
			moved_target_in_air = true
		retreated = retreated or enemy.position.x < -180.0
		crossed = crossed or enemy.position.x > 30.0
		attacked = attacked or enemy.weapon.active
		if attacked:
			break
	check(retreated, "enemy first retreats from the target to escape a low ceiling")
	check(crossed, "enemy flies around the ceiling and high wall with full-body clearance")
	check(attacked, "enemy resumes attacking after a non-greedy detour")
	check(moved_target_in_air and retained_air_route,
		"moving the target does not cancel an in-flight pursuit route")

	# 小飞行条无法一次直飞到顶，需要借助中间平台。
	await arena(Vector2(-220, 0), Vector2(90, -176), 0.35)
	block(Vector2(-80, -88), Vector2(96, 16))
	block(Vector2(80, -168), Vector2(96, 16))
	var landed := false
	var recharged := false
	var last_fuel := enemy.flight_time_left as float
	attacked = false
	for frame in range(1800):
		await physics_frame
		landed = landed or (enemy.is_on_floor() and enemy.position.y < -90.0)
		recharged = recharged or (landed and enemy.flight_time_left > last_fuel + 0.001)
		last_fuel = enemy.flight_time_left
		attacked = attacked or enemy.weapon.active
		if attacked:
			break
	check(landed, "enemy lands on an intermediate platform")
	check(recharged, "enemy recovers flight resource on a platform")
	check(attacked, "enemy reaches a higher target using multiple platforms with limited flight")
	check(enemy.flight_time_left >= 0.0, "planned movement never creates negative flight resource")

	# 目标换边后放弃旧路线；新增碰撞墙会让旧路线失效。
	await arena(Vector2(-240, 0), Vector2(240, 0))
	for _frame in range(30):
		await physics_frame
	block(Vector2(-20, -64), Vector2(32, 128))
	attacked = false
	for _frame in range(900):
		await physics_frame
		attacked = attacked or enemy.weapon.active
		if attacked:
			break
	check(attacked and enemy.position.x > 20.0, "enemy replans around a newly added obstacle")
	player.position = Vector2(-240, 0)
	attacked = false
	for _frame in range(900):
		await physics_frame
		attacked = attacked or (enemy.weapon.active and enemy.weapon._combat_overlaps().has(player.hurtbox))
		if attacked:
			break
	check(attacked, "enemy abandons the old destination when the target moves")

	# 先看到玩家，再被墙遮挡；玩家在墙后不断移动，不能反复取消路线而停止追击。
	await arena(Vector2(-240, 0), Vector2(-80, 0))
	for _frame in range(30):
		await physics_frame
	block(Vector2(0, -64), Vector2(32, 128))
	var hidden_moving_frames := 0
	var pursued_behind_wall := false
	for frame in range(900):
		player.position = Vector2(180.0 + 70.0 * sin(frame * 0.08), 0)
		await physics_frame
		if not enemy.weapon.has_clear_path_to(player.hurtbox.global_position) and absf(enemy.velocity.x) > 1.0:
			hidden_moving_frames += 1
		pursued_behind_wall = pursued_behind_wall or enemy.position.x > 40.0
		if pursued_behind_wall:
			break
	check(hidden_moving_frames > 20 and pursued_behind_wall,
		"enemy keeps pursuing a moving player after losing line of sight")
	check(enemy.target_player == player, "obstacles never erase the acquired player target")

	# 一次搜索预算不足时，先执行能安全落脚的接近路线，不能永久原地等待。
	await arena(Vector2(-260, 0), Vector2(220, 0))
	block(Vector2(0, -100), Vector2(32, 200))
	enemy.navigation_search_limit = 12
	for _frame in range(240):
		await physics_frame
	check(enemy.position.x > -220.0, "limited searches still make safe progress toward an obscured target")

	# 狭窄竖井只能容纳身体，不能用点寻路误判身体会穿过顶板。
	await arena(Vector2(-120, 0), Vector2(120, -128))
	block(Vector2(-155, -72), Vector2(330, 16)) # 右边缘 x=10
	block(Vector2(177, -72), Vector2(286, 16)) # 左边缘 x=34，井宽 24
	var passed_chimney := false
	attacked = false
	for _frame in range(1200):
		await physics_frame
		passed_chimney = passed_chimney or (enemy.position.y < -80.0 and enemy.position.x > 10.0)
		attacked = attacked or enemy.weapon.active
		if attacked:
			break
	check(passed_chimney and attacked, "enemy aligns its full body with a narrow chimney before ascending")

	await arena(Vector2(-160, 0), Vector2(80, 0))
	block(Vector2(80, -96), Vector2(112, 16))
	block(Vector2(24, -48), Vector2(16, 96))
	block(Vector2(136, -48), Vector2(16, 96))
	var entered_box := false
	var hit_through_wall := false
	for _frame in range(600):
		await physics_frame
		entered_box = entered_box or (enemy.position.x > 32.0 and enemy.position.x < 128.0
			and enemy.position.y > -32.0)
		hit_through_wall = hit_through_wall or enemy.weapon.active
	check(not hit_through_wall and not entered_box,
		"a sealed target does not produce a route through solid terrain")
	check(enemy._navigator.expanded <= enemy.navigation_search_limit,
		"unreachable searches respect their expansion limit")

	await arena(Vector2(-110, 560), Vector2(110, 560), 1.6, 560)
	block(Vector2(0, 496), Vector2(32, 128))
	attacked = false
	for _frame in range(900):
		await physics_frame
		if enemy.weapon.active:
			attacked = true
			break
	check(attacked and enemy.position.x > 20.0, "melee navigation follows a detour on a deep dungeon floor")

	await arena(Vector2(-100, 0), Vector2(110, 0))
	block(Vector2(-100, -88), Vector2(144, 16))
	block(Vector2(0, -100), Vector2(32, 200))
	var crowd: Array[CharacterBody2D] = [enemy]
	for _index in range(7):
		var other := load("res://enemies/enemy_melee.tscn").instantiate() as CharacterBody2D
		other.position = Vector2(-100, 0)
		world.add_child(other)
		crowd.append(other)
	var arrived: Dictionary = {}
	for _frame in range(1200):
		await physics_frame
		for member in crowd:
			if member.weapon.active:
				arrived[member.get_instance_id()] = true
		if arrived.size() == crowd.size():
			break
	check(arrived.size() == 8, "eight enemies can independently navigate the same complex detour")
	await _check_ground_disengagement()
	await _check_simultaneous_searches()
	print("ENEMY NAVIGATION: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check_ground_disengagement() -> void:
	await arena(Vector2(-200, 0), Vector2(-65, 0))
	check(enemy._engaged and enemy.velocity.x > 0.0, "a ground enemy engages and chases a nearby player")
	player.position = enemy.position + Vector2(0, -580)
	await physics_frame
	await physics_frame
	check(enemy._engaged and enemy._navigator.searching, "the pursuit continues inside the disengage radius")
	player.position = enemy.position + Vector2(0, -680)
	await physics_frame
	await physics_frame
	check(not enemy._engaged and not enemy._navigator.searching and enemy._route.is_empty()
		and is_zero_approx(enemy.velocity.x) and not enemy.weapon.active,
		"leaving the disengage radius cancels a ground enemy's route and attack")
	player.position = enemy.position + Vector2(0, -580)
	await physics_frame
	await physics_frame
	check(not enemy._engaged, "the enemy remains idle until the player re-enters the engage radius")
	player.position = enemy.position + Vector2(140, 0)
	await physics_frame
	await physics_frame
	check(enemy._engaged and enemy.velocity.x > 0.0, "the enemy resumes pursuit when the player returns")


func _check_simultaneous_searches() -> void:
	# 让所有搜索器同时面对一道无法直达的长墙。记录耗时，不把硬件速度写进断言。
	await arena(Vector2(-180, -160), Vector2(180, -160))
	enemy.set_physics_process(false)
	block(Vector2.ZERO, Vector2(32, 5000))
	var planners: Array[FairyNavigator] = []
	for i in 12:
		var planner := FairyNavigator.new()
		planner.configure(enemy, enemy.get_node(^"CollisionShape2D"))
		planners.append(planner)
	var samples: Array[int] = []
	for frame in 45:
		await physics_frame
		var start := Time.get_ticks_usec()
		for planner in planners:
			planner.step(player.global_position, player.hurtbox.global_position, 116.0, 1.0 / 60.0)
		samples.append(Time.get_ticks_usec() - start)
	samples.sort()
	print("12 simultaneous searches, median ", samples[22], " us, p95 ", samples[42], " us")
	check(planners.all(func(nav): return nav._expanded > 0), "every concurrent search gets time to advance")
