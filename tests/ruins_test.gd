extends SceneTree

const HAZARD := preload("res://enemies/ruin_hazard.tscn")
const FIGHTER := preload("res://enemies/ruin_fighter.tscn")
const SWORD := preload("res://enemies/ruin_sword.tscn")
const PLAYER := preload("res://player/player.tscn")

var checks := 0
var failures := 0
var arena: Node2D
var player: CharacterBody2D


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	await _check_debug()
	arena = Node2D.new()
	root.add_child(arena)
	current_scene = arena
	_solid(Vector2(0, 16), Vector2(512, 32))
	_solid(Vector2(-241, -144), Vector2(20, 320))
	_solid(Vector2(241, -144), Vector2(20, 320))
	player = PLAYER.instantiate()
	arena.add_child(player)
	player.life_count = 30
	player.lives_left = 30
	player.set_physics_process(false)
	await _check_hazards()
	await _check_skeletons()
	await _check_sword()
	await _check_fairy()
	print("RUINS ENEMIES: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check_debug() -> void:
	change_scene_to_file("res://ui/main.tscn")
	await scene_changed
	await _frames(4)
	var world := current_scene
	var panel := world.get_node("KedamaDebug")
	check(world._ruin_enemies.is_empty(), "new enemies are available individually in the debug panel")
	_key(KEY_F3)
	panel.get_node("%EnemyTabs").current_tab = 1
	panel.get_node("%WispLifetime").get_line_edit().text = "2.5"
	panel.get_node("%OneEach").pressed.emit()
	await _frames(4)
	check(not paused and world._ruin_enemies.size() == 7 and world._kedama.size() == 5,
		"the Old Capital preset spawns all seven types (%s, %s)" % [world.ruin_counts, world._ruin_enemies.size()])
	check(world.wisp_lifetime == 2.5 and world._ruin_enemies.size() >= 2
		and world._ruin_enemies[1].wisp_lifetime == 2.5,
		"the panel changes the wisp lifetime")
	root.remove_child(world)
	world.queue_free()
	await process_frame


func _check_hazards() -> void:
	var spider := _spawn_hazard(0, Vector2(-104, -0.2))
	spider.set_physics_process(false)
	player.position = Vector2(18, -110)
	await _frames(3)
	spider._cast_silk()
	check(spider.get_child_count() == 5, "the spider anchors white silk between the walls")
	await _frames(18)
	player.position.y = -78.0
	player.velocity = Vector2(40, 620)
	player.set_physics_process(true)
	var lives := int(player.lives_left)
	var caught := false
	for _frame in range(18):
		await physics_frame
		if player._web_hold_left > 0.0:
			caught = true
			break
	check(caught and player.velocity == Vector2.ZERO and player.lives_left == lives,
		"falling into spider silk clears momentum without HP loss (%s, %s, %d, %d, y=%.1f)" %
			[caught, player.velocity, player.lives_left, lives, player.position.y])
	await _frames(24)
	check(player._web_hold_left <= 0.0, "spider silk releases the player automatically")
	player.set_physics_process(false)
	_place_player(spider.position)
	await _frames(2)
	spider._contact._physics_process(0.0)
	check(player.lives_left == lives - 1, "the spider itself causes contact damage")
	_place_player(spider.position + Vector2(0, -11))
	player._try_stomp(spider.position + Vector2(0, -27))
	check(spider.state == EnemyBase.State.DEAD and player.velocity.y == -235.0,
		"one spider stomp uses the standard rebound")
	await process_frame

	_place_player(Vector2(-180, -140))
	var wisp := _spawn_hazard(1, Vector2(28, -1), 0.5)
	wisp._drift_phase = PI
	var origin := wisp.position
	check(not wisp.hurtbox.receive_hit(AttackData.new(), player, wisp.hurtbox.global_position),
		"a cyan wisp rejects a weapon hit")
	await _frames(12)
	check(wisp.position.distance_to(origin) > 4.0, "the cyan wisp drifts")
	_place_player(wisp.position)
	lives = player.lives_left
	await _frames(2)
	wisp._contact._physics_process(0.0)
	check(player.lives_left == lives - 1, "a cyan wisp inflicts contact damage")
	await _frames(24)
	check(not is_instance_valid(wisp), "the cyan wisp expires at its configured lifetime")

	var bubble := _spawn_hazard(2, Vector2(20, -30))
	bubble.set_physics_process(false)
	_place_player(Vector2(20, -68))
	player._try_stomp(Vector2(20, -78))
	check(bubble.state == EnemyBase.State.DEAD and player.velocity.y == -470.0,
		"a bubble stomp gives exactly twice the usual rebound")
	await process_frame
	bubble = _spawn_hazard(2, Vector2(51, -2))
	bubble.set_physics_process(false)
	_place_player(Vector2(0, 0))
	var attack := player.get_node(^"BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	await _frames(2)
	attack._start_attack(1, Vector2.RIGHT)
	attack.advance_combat(0.18)
	check(bubble.state == EnemyBase.State.DEAD and player.velocity.x < -450.0,
		"an actual right-facing swing bursts the bubble and launches the player left")
	attack.cancel_attack()
	await process_frame


func _check_skeletons() -> void:
	_place_player(Vector2(0, 0))
	var skeleton := _spawn_fighter(0, Vector2(-90, -0.1))
	await _frames(5)
	check(skeleton.phase == skeleton.AttackPhase.WINDUP and skeleton._windup_total >= 0.7
		and skeleton._held_weapon.position.y < skeleton.hurtbox.position.y,
		"the skeleton raises its weapon for a long windup before lunging")
	for _frame in range(65):
		await physics_frame
		if skeleton.weapon.active:
			break
	check(skeleton.weapon.active and skeleton.velocity.x > 260.0, "the skeleton lunges quickly and swings")
	_key(KEY_I)
	for _frame in range(20):
		await physics_frame
		if skeleton.state == EnemyBase.State.STAGGERED:
			break
	check(skeleton.state == EnemyBase.State.STAGGERED and not skeleton.weapon.active
		and not skeleton._held_weapon.visible, "a parried skeleton drops its weapon and becomes stunned")
	skeleton.hurtbox.receive_hit(AttackData.new(), player, skeleton.hurtbox.global_position)
	check(skeleton.state == EnemyBase.State.DEAD, "one follow-up hit kills the parried skeleton")
	await process_frame

	_place_player(Vector2(57, 0))
	var shield := _spawn_fighter(1, Vector2(0, 0))
	shield.set_physics_process(false)
	shield._facing = 1.0
	check(not shield.hurtbox.receive_hit(AttackData.new(), player, shield.hurtbox.global_position, Vector2.LEFT)
		and not shield.can_be_stomped(3.0), "the shield blocks frontal damage and frontal stomps")
	check(shield.hurtbox.receive_hit(AttackData.new(), player, shield.hurtbox.global_position, Vector2.RIGHT)
		and shield.state == EnemyBase.State.DEAD, "a back strike kills a guarded skeleton")
	await process_frame
	shield = _spawn_fighter(1, Vector2(0, 0))
	shield._facing = 1.0
	_place_player(Vector2(0, -63))
	await _frames(6)
	check(shield._strike == shield.Strike.UPPERCUT and shield.phase == shield.AttackPhase.WINDUP,
		"the shield skeleton can aim above itself")
	shield._begin_swing()
	_key(KEY_I)
	shield.weapon.parry_by(player.hurtbox)
	check(shield.state == EnemyBase.State.STAGGERED and shield.hurtbox.receive_hit(AttackData.new(), player,
		shield.hurtbox.global_position, Vector2.LEFT), "the shield opens to frontal damage after a parry")
	await process_frame


func _check_sword() -> void:
	_place_player(Vector2(4, 0))
	player.animated_sprite.flip_h = true
	var sword: EnemyBase = SWORD.instantiate()
	sword.position = Vector2(-136, 0)
	arena.add_child(sword)
	await _frames(8)
	check(sword.phase == sword.Phase.CHARGE and sword.parries == 0, "the ancient sword starts with a gold charge")
	for _frame in range(65):
		await physics_frame
		if sword.phase == sword.Phase.THRUST and sword.position.x > -85.0:
			break
	_key(KEY_I)
	for _frame in range(32):
		await physics_frame
		if sword.parries == 1:
			break
	check(sword.parries == 1 and sword.phase == sword.Phase.RECOIL,
		"the first live parry deflects the thrust into a slowing recoil")
	player.hurtbox.is_parrying = false
	for _frame in range(85):
		await physics_frame
		if sword.phase == sword.Phase.CUT:
			break
	check(sword.phase == sword.Phase.CUT and sword._attack_dir == Vector2.DOWN,
		"after the recoil, the sword attacks downward")
	_key(KEY_I)
	for _frame in range(30):
		await physics_frame
		if sword.parries == 2:
			break
	check(sword.parries == 2 and sword.phase == sword.Phase.REFLECTED,
		"the second live parry turns the blade against enemies")
	var victims: Array[EnemyBase] = []
	for distance in [55.0, 113.0]:
		var point: Vector2 = sword.position + sword._attack_dir * distance
		var victim := _spawn_hazard(0, point)
		victim.set_physics_process(false)
		victims.append(victim)
	await _frames(38)
	check(not is_instance_valid(victims[0]) and not is_instance_valid(victims[1]),
		"the reflected sword hits multiple enemies on its path")
	check(sword.phase == sword.Phase.EMBEDDED and absf(sword.position.x) > 195.0,
		"the reflected sword stops embedded in the wall")
	await _frames(76)
	check(not is_instance_valid(sword), "the embedded sword eventually clears the encounter")


func _check_fairy() -> void:
	_place_player(Vector2(58, 0))
	var fairy := _spawn_fighter(2, Vector2(0, 0))
	await _frames(4)
	check(fairy._strike == fairy.Strike.HEAVY and fairy._windup_total > 0.8,
		"the fairy starts with the slower gold heavy strike")
	fairy._begin_swing()
	_key(KEY_I)
	fairy.weapon.parry_by(player.hurtbox)
	check(fairy.state == EnemyBase.State.STAGGERED, "parrying the heavy strike stuns the fairy")
	fairy.state = EnemyBase.State.IDLE
	fairy.set_physics_process(false)
	_place_player(Vector2(143, 0))
	player.animated_sprite.flip_h = false
	await _frames(3)
	fairy._facing = 1.0
	fairy._begin_windup(fairy.Strike.SWEEP)
	fairy._begin_swing()
	var lives := int(player.lives_left)
	player.parry_cooldown_left = 0.0
	player._start_parry()
	var waves := fairy.get_children().filter(func(node: Node): return node.get_script() == load("res://enemies/ruin_wave.gd"))
	var wave: Node = waves.back()
	wave._strike.parry_by(player.hurtbox)
	check(player.lives_left == lives and not wave._strike.active and player.riposte_ready,
		"原本只能防御的白色剑波现在可被现有弹反窗口弹反")
	player.hurtbox.is_parrying = false
	fairy._begin_swing()
	waves = fairy.get_children().filter(func(node: Node): return node.get_script() == load("res://enemies/ruin_wave.gd"))
	wave = waves.back()
	player.hurtbox.receive_hit(wave._strike.attack_data, fairy, player.hurtbox.global_position, Vector2.RIGHT, wave._strike)
	check(player.lives_left == lives - 1, "没有弹反窗口时剑波正常造成伤害")
	_place_player(Vector2(0, -70))
	fairy.phase = fairy.AttackPhase.CHASE
	fairy._update_attack(1.0 / 60.0)
	check(fairy._strike == fairy.Strike.UPPERCUT and fairy._windup_total <= 0.15,
		"the fairy's anti-air has a short windup")


func _place_player(point: Vector2) -> void:
	player.position = point
	player.velocity = Vector2.ZERO
	player.hurtbox.is_invincible = false
	player.hurtbox.is_parrying = false
	player.parry_cooldown_left = 0.0
	player._damage_protection_left = 0.0
	player._enemy_impulse_left = 0.0
	player._web_hold_left = 0.0


func _spawn_hazard(kind: int, point: Vector2, lifetime := 8.0) -> EnemyBase:
	var enemy: EnemyBase = HAZARD.instantiate()
	enemy.kind = kind
	enemy.position = point
	enemy.wisp_lifetime = lifetime
	arena.add_child(enemy)
	return enemy


func _spawn_fighter(kind: int, point: Vector2) -> EnemyBase:
	var enemy: EnemyBase = FIGHTER.instantiate()
	enemy.kind = kind
	enemy.position = point
	arena.add_child(enemy)
	return enemy


func _solid(point: Vector2, size: Vector2) -> void:
	var solid := StaticBody2D.new()
	solid.position = point
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	collider.shape = shape
	solid.add_child(collider)
	arena.add_child(solid)


func _key(code: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	if code != KEY_L and pressed:
		_key(code, false)


func _frames(count: int) -> void:
	for _frame in range(count):
		await physics_frame


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)
