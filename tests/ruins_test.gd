extends SceneTree

const HAZARD := preload("res://enemies/ruin_hazard.tscn")
const SpiderSilk := preload("res://enemies/spider_silk.gd")
const FIGHTER := preload("res://enemies/ruin_fighter.tscn")
const SWORD := preload("res://enemies/ruin_sword.tscn")
const PLAYER := preload("res://player/player.tscn")
const SUSPENDED_KNIFE := preload("res://player/suspended_knife.gd")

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
	var test_cam := Camera2D.new()
	test_cam.position = Vector2.ZERO
	arena.add_child(test_cam)
	test_cam.make_current()
	_solid(Vector2(0, 16), Vector2(512, 32))
	_solid(Vector2(-241, -144), Vector2(20, 320))
	_solid(Vector2(241, -144), Vector2(20, 320))
	player = PLAYER.instantiate()
	arena.add_child(player)
	player.life_count = 30
	player.lives_left = 30
	player.set_physics_process(false)
	await _check_spider_ai()
	await _check_hazards()
	await _check_skeletons()
	await _check_shield_attack_range()
	test_cam.enabled = false
	await process_frame
	await _check_sword()
	await _check_fairy()
	await _check_fairy_cliff_attack()
	await _check_fairy_astar_navigation()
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
	var skeleton_only := PackedInt32Array([0, 0, 0, 1, 0, 0, 0])
	world.set_ruin_counts(skeleton_only, 2.5)
	await _frames(2)
	check(world._ruin_enemies.size() == 1, "the panel can replace the preset with one skeleton")
	if world._ruin_enemies.size() == 1:
		var before: int = world.enemies_remaining
		world._ruin_enemies[0].die()
		world.set_ruin_counts(skeleton_only, 2.5)
		await _frames(2)
		check(world._ruin_enemies.size() == 1 and world.enemies_remaining == before,
			"respawning a skeleton during its death animation counts the new enemy exactly once")
	root.remove_child(world)
	world.queue_free()
	await process_frame


func _check_spider_ai() -> void:
	_place_player(Vector2(208, 0))
	var spider := _spawn_hazard(0, Vector2(-90, -0.1))
	spider._silk_left = 0.0
	await _frames(25)
	check(spider.position.x > -82.0 and spider._silk_windup_left == 0.0
		and _silk_threads(spider).is_empty(), "the spider patrols without casting at a distant player")

	_place_player(Vector2(-140, 0))
	spider._silk_left = 10.0
	await _frames(8)
	check(spider.velocity.x < -38.0 and spider._sprite.flip_h, "the spider turns and pursues a visible player")
	await _frames(30)
	check(spider.velocity.x == 0.0 and absf(spider.position.x - player.position.x) >= 40.0,
		"the spider stops short of a nearby player")

	var wall := _solid(Vector2(-62, -40), Vector2(12, 80))
	_place_player(Vector2(-25, 0))
	spider._silk_left = 0.0
	await _frames(3)
	check(spider._silk_windup_left == 0.0, "the spider does not wind up for a target behind a wall")
	wall.queue_free()
	await _frames(2)

	_place_player(Vector2(-25, -105))
	player.velocity.y = -210.0
	spider._silk_left = 0.0
	await _frames(2)
	check(spider._silk_windup_left == 0.0, "a high player moving upward does not trigger silk")
	player.velocity.y = 210.0
	await _frames(2)
	check(spider._silk_windup_left > 0.0 and spider.velocity.x == 0.0
		and _silk_threads(spider).is_empty(), "the spider telegraphs silk as a player falls into range")
	_place_player(Vector2(spider.position.x - 72.0, 0))
	await _frames(35)
	var threads := _silk_threads(spider)
	check(threads.size() == 1 and threads[0].end_x > 0.0
		and spider._silk_left > 0.0, "the silk fires right after the player crosses behind during windup")
	check(player._web_hold_left == 0.0, "rightward silk does not catch a player on the left")
	spider.queue_free()
	await process_frame

	var ledge := _solid(Vector2(120, -82), Vector2(64, 12))
	_place_player(Vector2(205, -88))
	spider = _spawn_hazard(0, Vector2(120, -88.2))
	spider._silk_left = 10.0
	await _frames(55)
	check(spider._spider_engaged and spider.is_on_floor() and spider.position.x > 130.0 and spider.position.x < 138.0
		and spider.velocity.x == 0.0, "the spider stops at the ledge even when pursuing a visible player")
	_place_player(Vector2(-150, -88))
	await _frames(12)
	check(not spider._spider_engaged and spider.is_on_floor() and spider.velocity.x < 0.0,
		"the spider resumes patrol outside its disengage radius")
	spider.queue_free()
	ledge.queue_free()
	await process_frame


func _check_hazards() -> void:
	var spider := _spawn_hazard(0, Vector2(-104, -0.2))
	spider.set_physics_process(false)
	player.position = Vector2(18, -110)
	await _frames(3)
	check(spider._cast_silk() and _silk_threads(spider).size() == 1, "the spider anchors silk to the wall on the right")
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
	_check_stomp_ignored(spider, spider.get_node(^"Body"), "the spider")
	spider.queue_free()
	await process_frame

	var left_spider := _spawn_hazard(0, Vector2(320, -0.2))
	left_spider.set_physics_process(false)
	left_spider._sprite.flip_h = true
	_place_player(Vector2(370, 0))
	await _frames(2)
	var wall_distance := 251.0 - left_spider.global_position.x
	var cast_left: bool = left_spider._cast_silk()
	var left_threads := _silk_threads(left_spider)
	check(cast_left and left_threads.size() == 1 and is_equal_approx(left_threads[0].end_x, wall_distance),
		"leftward silk reaches the first wall in front even with no wall behind")
	await _frames(16)
	check(player._web_hold_left == 0.0, "leftward silk does not catch a player on the right")
	_place_player(Vector2(282, 0))
	await _frames(2)
	check(player._web_hold_left > 0.0, "leftward silk catches a player on the left")
	left_spider.queue_free()
	await process_frame

	var distant_wisp := _spawn_hazard(1, Vector2(0, 2000), 0.5)
	await _frames(40)
	check(is_instance_valid(distant_wisp) and not distant_wisp._wisp_lifetime_started
		and distant_wisp._sprite.modulate.a > 0.99,
		"offscreen wisp survives its configured lifetime without fading")
	distant_wisp.global_position = Vector2(0, -100)
	distant_wisp._origin = distant_wisp.global_position
	await _frames(3)
	check(distant_wisp._wisp_lifetime_started and distant_wisp._wisp_visible_age > 0.0,
		"wisp lifetime starts on screen entry")
	distant_wisp.global_position = Vector2(0, 2000)
	distant_wisp._origin = distant_wisp.global_position
	await _frames(40)
	check(not is_instance_valid(distant_wisp), "wisp lifetime continues after leaving the screen")

	_place_player(Vector2(-180, -140))
	var wisp := _spawn_hazard(1, Vector2(28, -1), 0.5)
	var origin := wisp.position
	check(not wisp.hurtbox.receive_hit(AttackData.new(), player, wisp.hurtbox.global_position),
		"a cyan wisp rejects a weapon hit")
	await _frames(12)
	check(is_equal_approx(wisp.position.x, origin.x) and absf(wisp.position.y - origin.y) > 2.0, "the cyan wisp bobs vertically at its placed origin")
	_place_player(wisp.position)
	lives = player.lives_left
	await _frames(2)
	wisp._contact._physics_process(0.0)
	check(player.lives_left == lives - 1, "a cyan wisp inflicts contact damage")
	await _frames(24)
	check(not is_instance_valid(wisp), "the cyan wisp expires at its configured lifetime")

	wisp = _spawn_hazard(1, Vector2(20, -55))
	wisp.set_physics_process(false)
	var wisp_body := wisp.get_node(^"Body") as CollisionShape2D
	var round_wisp_shape := CircleShape2D.new()
	round_wisp_shape.radius = 6.0
	wisp_body.shape = round_wisp_shape
	var wisp_top := wisp_body.global_position - Vector2(0, round_wisp_shape.radius)
	_place_player(wisp_top - Vector2(0, 4))
	lives = player.lives_left
	player.velocity.y = 520.0
	player.set_physics_process(true)
	await _frames(2)
	check(is_instance_valid(wisp) and wisp.state != EnemyBase.State.DEAD
		and not wisp.is_in_group(&"stompable"),
		"a cyan wisp cannot be dispelled by stomping")
	player.set_physics_process(false)
	check(player.velocity.y >= 0.0, "falling onto a cyan wisp does not bounce")
	# Test the actual body sweep separately from contact damage.
	_place_player(Vector2(wisp.global_position.x - 60.0, wisp_body.global_position.y + 28.0))
	player.is_dashing = true
	player.hurtbox.grant_invincibility(Invincibility.SOURCE_DASH_DODGE, 0.3)
	await physics_frame
	check(not player.test_move(player.global_transform, Vector2(120, 0)),
		"dash dodge passes through a cyan wisp body")
	check(player.test_move(player.global_transform, Vector2(-300, 0)),
		"dash dodge still collides with terrain")
	var dash_lives: int = player.lives_left
	check(not player.hurtbox.receive_hit(wisp._contact.attack_data, wisp, player.global_position)
		and player.lives_left == dash_lives and player.is_dashing,
		"wisp contact does not damage or interrupt an invincible dash")
	player.hurtbox.grant_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION, 0.4)
	player.hurtbox.tick_invincibility(0.3)
	check(not player.get_collision_mask_value(3), "remaining damage protection still permits a dash through")
	player.hurtbox.clear_invincibility()
	check(player.test_move(player.global_transform, Vector2(120, 0)),
		"a vulnerable dash is blocked by a cyan wisp body")
	player.is_dashing = false
	check(not player.get_collision_mask_value(3), "dash end restores normal movement mask")
	wisp.queue_free()
	await process_frame

	var bubble := _spawn_hazard(2, Vector2(20, -30))
	bubble.set_physics_process(false)
	_place_player(Vector2(20, -68))
	player._set_dash_time(0.0)
	player.air_jumps_left = 0
	player.is_dashing = true
	player.hurtbox.grant_invincibility(Invincibility.SOURCE_DASH_DODGE, 0.3)
	player._try_stomp(Vector2(20, -78))
	check(bubble.state != EnemyBase.State.DEAD and player.is_dashing,
		"dash dodge passes through a stompable bubble without interruption")
	player.is_dashing = false
	player.hurtbox.clear_invincibility()
	player._try_stomp(Vector2(20, -78))
	check(bubble.state == EnemyBase.State.DEAD and player.velocity.y == -470.0,
		"a bubble stomp gives exactly twice the usual rebound")
	check(player.dash_time_left == player.dash_capacity and player.air_jumps_left == player.max_air_jumps,
		"bubble stomp refills dash and air jumps")
	await process_frame
	bubble = _spawn_hazard(2, Vector2(51, -2))
	bubble.set_physics_process(false)
	_place_player(Vector2(0, 0))
	var attack := player.get_node(^"BasicAttack") as BasicAttack
	attack.set_physics_process(false)
	await _frames(2)
	player._set_dash_time(0.0)
	player.air_jumps_left = 0
	attack._start_attack(1, Vector2.RIGHT)
	attack.advance_combat(0.18)
	check(bubble.state == EnemyBase.State.DEAD and player.velocity.x < -450.0,
		"an actual right-facing swing bursts the bubble and launches the player left")
	check(player.dash_time_left == player.dash_capacity and player.air_jumps_left == player.max_air_jumps,
		"bubble slash refills dash and air jumps")
	attack.cancel_attack()
	await process_frame
	bubble = _spawn_hazard(2, Vector2(51, -2))
	bubble.set_physics_process(false)
	_place_player(Vector2(0, 0))
	player._enemy_impulse_left = 0.0
	await _frames(2)
	attack._start_attack(2, Vector2.RIGHT)
	attack.advance_combat(0.18)
	check(bubble.state == EnemyBase.State.DEAD and player.velocity.x < -450.0,
		"the second basic slash bursts the bubble and launches the player left")
	attack.cancel_attack()
	await process_frame
	bubble = _spawn_hazard(2, Vector2(0, -10))
	bubble.set_physics_process(false)
	_place_player(Vector2(0, -68))
	player._enemy_impulse_left = 0.0
	await _frames(2)
	attack._start_attack(1, Vector2.DOWN)
	attack.advance_combat(0.18)
	check(bubble.state == EnemyBase.State.DEAD and player.velocity.y < -450.0,
		"a downward slash bursts the bubble and launches the player upward")
	attack.cancel_attack()
	await process_frame
	bubble = _spawn_hazard(2, Vector2(0, -64))
	bubble.set_physics_process(false)
	_place_player(Vector2(0, -10))
	player._enemy_impulse_left = 0.0
	attack._vertical_recovery_left = 0.0
	await _frames(2)
	attack._start_attack(1, Vector2.UP)
	attack.advance_combat(0.18)
	check(bubble.state == EnemyBase.State.DEAD and player.velocity.y > 450.0,
		"an upward slash bursts the bubble and launches the player downward (%s, %s)" %
			[bubble.state, player.velocity])
	attack.cancel_attack()
	await process_frame
	bubble = _spawn_hazard(2, Vector2(84, -20))
	bubble.set_physics_process(false)
	_place_player(Vector2(0, 0))
	player._enemy_impulse_left = 0.0
	var knife := SUSPENDED_KNIFE.new()
	knife.wielder = player
	knife.rear_offset = Vector2(-24, -10)
	knife.hit_targets = []
	knife.resolve_target = func() -> Vector2: return bubble.hurtbox.global_position
	arena.add_child(knife)
	knife.set_physics_process(false)
	knife.global_position = Vector2(56, bubble.hurtbox.global_position.y)
	knife.direction = Vector2.RIGHT
	knife.target_point = bubble.hurtbox.global_position
	knife._begin_thrust()
	await _frames(2)
	player._set_dash_time(0.0)
	player.air_jumps_left = 0
	knife._advance_thrust(0.05)
	check(bubble.state == EnemyBase.State.DEAD and player.velocity == Vector2.ZERO
		and player._enemy_impulse_left <= 0.0,
		"suspended knife bursts the bubble without pushing the player (%s, %s, %.2f)" %
			[bubble.state, player.velocity, player._enemy_impulse_left])
	check(player.dash_time_left == player.dash_capacity and player.air_jumps_left == player.max_air_jumps,
		"bubble knife refills dash and air jumps")
	if is_instance_valid(knife):
		knife.queue_free()
	await process_frame


func _check_skeletons() -> void:
	_place_player(Vector2(0, 0))
	var skeleton := _spawn_fighter(0, Vector2(-90, -0.1))
	var approach: Vector2 = player.position
	_check_stomp_ignored(skeleton, skeleton.get_node(^"CollisionShape2D"), "the sword skeleton")
	_place_player(approach)
	check(skeleton.hit_flash_sprite.texture == load("res://assets/characters/sword-skeleton/idle.png")
		and skeleton.hit_flash_sprite.hframes == 4
		and not skeleton._held_weapon.visible and not skeleton._shield.visible,
		"the sword skeleton uses the new idle sprite sheet")
	check(skeleton.hit_flash_sprite.material is ShaderMaterial
		and (skeleton.hit_flash_sprite.material as ShaderMaterial).shader == load("res://assets/shaders/pixel_outline_flash.gdshader"),
		"the sword skeleton uses the outline flash shader")
	await _frames(5)
	var tip_offset: Vector2 = skeleton.SKELETON_ATTACK_TIP_OFFSETS[skeleton.hit_flash_sprite.frame]
	check(skeleton.phase == skeleton.AttackPhase.WINDUP and skeleton._windup_total >= 0.7
		and skeleton.hit_flash_sprite.texture == load("res://assets/characters/sword-skeleton/attack.png")
		and skeleton.hit_flash_sprite.hframes == 8 and skeleton.hit_flash_sprite.frame <= 5,
		"the skeleton raises its weapon for a long windup before lunging")
	check(skeleton._tip_glow != null and skeleton._tip_glow.visible
		and skeleton._tip_glow.position.is_equal_approx(Vector2(skeleton._facing * tip_offset.x, tip_offset.y))
		and skeleton._attack_vfx == null,
		"the sword skeleton displays the white MEAC LightStar glint at its blade tip during windup")
	var tip_bloom := skeleton._tip_glow.get_node_or_null(^"BloomControl") as BloomControl
	check(tip_bloom != null and not tip_bloom.bloom_enabled,
		"skeleton tip glint disables bloom via BloomControl to avoid HDR hard edges")
	for _frame in range(65):
		await physics_frame
		if skeleton.weapon.active:
			break
	check(skeleton.weapon.active and skeleton.velocity.x > 260.0
		and skeleton.hit_flash_sprite.texture == load("res://assets/characters/sword-skeleton/attack.png")
		and skeleton.hit_flash_sprite.frame >= 6
		and not skeleton._tip_glow.visible,
		"the skeleton lunges quickly and swings")
	var slashes := get_nodes_in_group(&"slash_effects")
	var slash_node := slashes.back() as SlashVisual if not slashes.is_empty() else null
	var slash_bloom := slash_node.get_node_or_null(^"BloomControl") as BloomControl if slash_node != null else null
	check(slash_node != null and slash_node.custom_palette != null and not slash_node.show_sword_sprite
		and is_equal_approx(skeleton._weapon_shape.size.x, skeleton.SKELETON_SLASH_RADIUS * skeleton.skeleton_slash_scale)
		and slash_bloom != null and not slash_bloom.bloom_enabled,
		"skeleton attack spawns white SlashVisual aligned with hitbox and disables bloom via BloomControl")
	_key(KEY_I)
	for _frame in range(20):
		await physics_frame
		if skeleton.state == EnemyBase.State.STAGGERED:
			break
	check(skeleton.state == EnemyBase.State.STAGGERED and not skeleton.weapon.active
		and not skeleton._held_weapon.visible, "a parried skeleton becomes stunned")
	skeleton.hurtbox.receive_hit(AttackData.new(), player, skeleton.hurtbox.global_position)
	check(skeleton.state == EnemyBase.State.DEAD
		and skeleton.hit_flash_sprite.texture == load("res://assets/characters/sword-skeleton/death.png")
		and is_equal_approx(skeleton.hit_flash_sprite.modulate.a, 1.0),
		"one follow-up hit kills the parried skeleton and plays death.png")
	for _frame in range(32):
		if not is_instance_valid(skeleton):
			break
		await physics_frame
	var sword_death_fx := get_nodes_in_group(&"pixel_death_effects")
	check(not is_instance_valid(skeleton) and sword_death_fx.size() >= 1,
		"sword skeleton converts into pixel death particles on finish")
	for fx in sword_death_fx:
		fx.queue_free()
	await process_frame

	_place_player(Vector2(57, 0))
	var shield := _spawn_fighter(1, Vector2(0, 0))
	shield.set_physics_process(false)
	shield._facing = 1.0
	_check_stomp_ignored(shield, shield.get_node(^"CollisionShape2D"), "the shield skeleton from behind", -4.0)
	_place_player(Vector2(57, 0))
	check(shield.hit_flash_sprite.texture == load("res://assets/characters/skeleton/idle.png")
		and shield.hit_flash_sprite.hframes == 4
		and not shield._held_weapon.visible and not shield._shield.visible,
		"the shield skeleton uses the new idle sprite sheet")
	check(shield.hit_flash_sprite.material is ShaderMaterial
		and (shield.hit_flash_sprite.material as ShaderMaterial).shader == load("res://assets/shaders/pixel_outline_flash.gdshader"),
		"the shield skeleton uses the player-matching outline flash shader")
	shield._begin_windup(shield.Strike.RUSH)
	shield._begin_swing()
	check(is_zero_approx(shield.velocity.x), "shield skeleton swing does not lunge forward")
	var block_sfx_ids: Array[StringName] = []
	var sfx_node := root.get_node_or_null("Sfx")
	var on_sfx := func(id: StringName, _pitch: float, _vol: float) -> void:
		block_sfx_ids.append(id)
	if sfx_node != null:
		sfx_node.reset_cooldowns()
		sfx_node.sfx_played.connect(on_sfx)
	check(not shield.hurtbox.receive_hit(AttackData.new(), player, shield.hurtbox.global_position, Vector2.LEFT),
		"the shield blocks frontal damage")
	if sfx_node != null:
		sfx_node.sfx_played.disconnect(on_sfx)
	check(block_sfx_ids.has(&"shield_block"),
		"blocking a frontal hit plays shield_block sfx")
	check(shield.phase == shield.AttackPhase.CHASE and not shield.weapon.active and shield._guard_flash > 0.0,
		"blocking a hit resets the shield skeleton state machine out of attack")
	check(shield.hit_flash_sprite.texture == load("res://assets/characters/skeleton/shield.png"),
		"blocking a frontal hit switches the shield skeleton to shield.png")
	check(get_nodes_in_group(&"shield_block_effects").size() >= 1,
		"blocking spawns a ShieldBlockVfx semi-ellipse effect")
	check(shield.hurtbox.receive_hit(AttackData.new(), player, shield.hurtbox.global_position, Vector2.RIGHT)
		and shield.state == EnemyBase.State.DEAD, "a back strike kills a guarded skeleton")
	check(shield.hit_flash_sprite.texture == load("res://assets/characters/skeleton/death.png")
		and is_equal_approx(shield.hit_flash_sprite.modulate.a, 1.0),
		"killing the shield skeleton plays death.png without fading out")
	shield.set_physics_process(true)
	for _frame in range(32):
		if not is_instance_valid(shield):
			break
		await physics_frame
	var pixel_effects := get_nodes_in_group(&"pixel_death_effects")
	check(not is_instance_valid(shield) and pixel_effects.size() >= 1,
		"shield skeleton converts into pixel death particles on finish")
	if not pixel_effects.is_empty():
		var death_fx: Node = pixel_effects.back()
		var death_particles := death_fx.get_node_or_null("PixelDeathParticles") as GPUParticles2D
		check(death_fx.pixel_count > 0 and death_particles != null
			and death_particles.one_shot and death_particles.emitting,
			"pixel death VFX emits GPU particles for extracted opaque pixels")
		death_fx.queue_free()
	await process_frame

	var reactive_shield := _spawn_fighter(1, Vector2(0, 0))
	reactive_shield._facing = 1.0
	_place_player(Vector2(45, 0))
	reactive_shield._begin_windup(reactive_shield.Strike.RUSH)
	var player_attack := player.get_node(^"BasicAttack") as BasicAttack
	player_attack.set_physics_process(true)
	player_attack.request_attack(Vector2.LEFT)
	await _frames(3)
	check(reactive_shield.phase == reactive_shield.AttackPhase.CHASE
		and reactive_shield._guard_flash > 0.0
		and reactive_shield.hit_flash_sprite.texture == load("res://assets/characters/skeleton/shield.png"),
		"shield skeleton cancels windup into guard when player is about to hit it")
	player_attack.cancel_attack()
	player_attack.set_physics_process(false)
	reactive_shield.queue_free()
	await process_frame

	shield = _spawn_fighter(1, Vector2(0, 0))
	shield._facing = 1.0
	_place_player(Vector2(0, -63))
	await _frames(6)
	check(shield._strike != shield.Strike.UPPERCUT and shield.phase != shield.AttackPhase.WINDUP,
		"the shield skeleton no longer attacks upward")
	_place_player(Vector2(45, 0))
	await _frames(3)
	check(shield._strike == shield.Strike.RUSH and shield.phase == shield.AttackPhase.WINDUP,
		"the shield skeleton winds up horizontally against a player in front")
	check(shield.hit_flash_sprite.texture == load("res://assets/characters/skeleton/attack.png")
		and shield.hit_flash_sprite.hframes == 8 and shield.hit_flash_sprite.frame <= 5,
		"shield windup plays the attack.png preparation frames")
	shield._begin_swing()
	shield._update_pose()
	check(shield.hit_flash_sprite.texture == load("res://assets/characters/skeleton/attack.png")
		and shield.hit_flash_sprite.frame >= 6,
		"shield swing plays the attack.png strike frames")
	_key(KEY_I)
	shield.weapon.parry_by(player.hurtbox)
	check(shield.state == EnemyBase.State.STAGGERED and shield.hurtbox.receive_hit(AttackData.new(), player,
		shield.hurtbox.global_position, Vector2.LEFT), "the shield opens to frontal damage after a parry")
	shield.queue_free()
	await process_frame

	var parried_shield := _spawn_fighter(1, Vector2(0, 0))
	parried_shield.set_physics_process(false)
	parried_shield._facing = 1.0
	parried_shield.on_parried(player)
	check(parried_shield.state == EnemyBase.State.STAGGERED
		and parried_shield.hit_flash_sprite.texture == load("res://assets/characters/skeleton/take_hit.png")
		and parried_shield.hit_flash_sprite.frame >= 2,
		"parry stagger switches the shield skeleton to take_hit.png")
	parried_shield.queue_free()
	await process_frame

	# A time-stopped shield accepts frontal damage without entering guard.
	_place_player(Vector2(45, 0))
	var frozen_shield := _spawn_fighter(1, Vector2.ZERO)
	frozen_shield.set_physics_process(false)
	frozen_shield._facing = 1.0
	var surviving_shield := _spawn_fighter(1, Vector2(-100, 0))
	surviving_shield.set_physics_process(false)
	surviving_shield._facing = 1.0
	var arts: Node2D = player.time_arts
	arts._activate_field()
	var guard_effect_count := get_nodes_in_group(&"shield_block_effects").size()
	check(frozen_shield.hurtbox.receive_hit(AttackData.new(), player,
		frozen_shield.hurtbox.global_position, Vector2.LEFT)
		and frozen_shield.state == EnemyBase.State.DEAD,
		"frontal hit kills a time-stopped shield skeleton")
	check(is_zero_approx(frozen_shield._guard_flash)
		and get_nodes_in_group(&"shield_block_effects").size() == guard_effect_count,
		"time-stopped shield does not enter guard or spawn block effect")
	arts._physics_process(arts.field_duration + 0.01)
	check(not surviving_shield.hurtbox.receive_hit(AttackData.new(), player,
		surviving_shield.hurtbox.global_position, Vector2.LEFT)
		and surviving_shield._guard_flash > 0.0,
		"surviving shield blocks frontal damage again after time stop")
	frozen_shield.queue_free()
	surviving_shield.queue_free()
	await process_frame


func _check_shield_attack_range() -> void:
	for point: Vector2 in [Vector2(85, 0), Vector2(-85, 0)]:
		_place_player(point)
		var shield := _spawn_fighter(1, Vector2.ZERO)
		var lives := int(player.lives_left)
		for _frame in range(100):
			await physics_frame
			if player.lives_left < lives:
				break
		check(shield.position.x * signf(point.x) > 1.0 and shield._strike == shield.Strike.RUSH
			and player.lives_left == lives - 1,
			"the shield skeleton closes the gap and hits a target at %s" % point)
		shield.queue_free()
		await process_frame

	_place_player(Vector2(45, 0))
	var shield := _spawn_fighter(1, Vector2.ZERO)
	await _frames(3)
	check(shield.phase == shield.AttackPhase.WINDUP and shield._strike_direction == Vector2.RIGHT,
		"the shield skeleton winds up facing the initial target")
	_place_player(Vector2(-45, 0))
	var lives := int(player.lives_left)
	var swung_initial_way := false
	for _frame in range(60):
		await physics_frame
		if shield.weapon.active:
			swung_initial_way = shield.weapon.attack_direction == Vector2.RIGHT
			break
	check(swung_initial_way and shield._facing == 1.0
		and player.lives_left == lives,
		"the shield skeleton finishes its initial swing direction when the player crosses behind during windup")
	shield.queue_free()
	await process_frame

	_place_player(Vector2(200, 0))
	var runner := _spawn_fighter(0, Vector2(-100, 0))
	await _frames(3)
	check(not runner._navigator.searching and is_equal_approx(runner.velocity.x, runner.move_speed),
		"the sword skeleton walks smoothly toward a distant same-floor player without A* pauses")
	runner.queue_free()
	await process_frame

	_place_player(Vector2(100, 0))
	var leaper := _spawn_fighter(1, Vector2(-100, -140))
	for ghost in get_nodes_in_group(&"afterimages"):
		ghost.queue_free()
	leaper._start_skeleton_leap(leaper._find_ground_below_player())
	check(leaper._leap_active and absf(leaper._leap_target.y) < 4.0,
		"the shield skeleton leaps toward the ground below a lower player")
	var saw_red_afterimage := false
	var afterimage_below_enemy := true
	var afterimage_low_opacity := true
	for _frame in range(60):
		await physics_frame
		for ghost in get_nodes_in_group(&"afterimages"):
			if ghost.tint.r > ghost.tint.g and ghost.tint.r > ghost.tint.b:
				saw_red_afterimage = true
			if ghost.z_index >= leaper.z_index or ghost.z_as_relative:
				afterimage_below_enemy = false
			if ghost.initial_opacity > 0.4:
				afterimage_low_opacity = false
		if not leaper._leap_active:
			break
	check(saw_red_afterimage and afterimage_below_enemy and afterimage_low_opacity,
		"skeleton leap spawns lower-opacity red afterimages below the enemy layer")
	check(not leaper._leap_active and leaper.global_position.distance_to(Vector2(100, 0)) < 12.0
		and leaper._is_position_clear(leaper.global_position),
		"the shield skeleton lands accurately on clear ground below the player after leaping")
	leaper.global_position = Vector2(100, 18)
	leaper._eject_from_wall()
	check(leaper._is_position_clear(leaper.global_position),
		"eject_from_wall forces a stuck skeleton out of solid geometry")
	for ghost in get_nodes_in_group(&"afterimages"):
		ghost.queue_free()
	leaper.queue_free()
	await process_frame

	_place_player(Vector2(0, 0))
	var offscreen_skel := _spawn_fighter(0, Vector2(0, 900))
	await _frames(3)
	check(not offscreen_skel._engaged and is_zero_approx(offscreen_skel.velocity.x),
		"skeleton stays idle when outside the screen")
	offscreen_skel.queue_free()
	for kind in [0, 1]:
		var skel := _spawn_fighter(kind, Vector2.ZERO)
		skel._engaged = true
		_place_player(Vector2(root.get_visible_rect().size.x * 3.0 - 1.0, 0))
		check(skel._tracks_player(), "skeleton keeps pursuing just inside three screens")
		_place_player(Vector2(root.get_visible_rect().size.x * 3.0, 0))
		check(not skel._tracks_player() and not skel._engaged, "skeleton drops pursuit at three screens")
		_place_player(Vector2(2400, 0))
		check(not skel._tracks_player(), "skeleton waits until the player returns to sight")
		skel.queue_free()
	await process_frame


func _check_sword() -> void:
	for node in get_nodes_in_group(&"pixel_death_effects"):
		node.queue_free()
	await process_frame

	_place_player(Vector2(4, 0))
	player.animated_sprite.flip_h = true
	var offscreen_sword: EnemyBase = SWORD.instantiate()
	offscreen_sword.position = Vector2(-450, 0)
	arena.add_child(offscreen_sword)
	await _frames(4)
	check(offscreen_sword.phase == offscreen_sword.Phase.IDLE
		and offscreen_sword.get_node("Sprite").texture == load("res://assets/characters/muramasa.png")
		and offscreen_sword.z_index > -80,
		"the reworked ancient sword uses muramasa.png, starts idle offscreen above walls")
	var outline_node := offscreen_sword.get_node_or_null("Sprite/Outline") as Sprite2D
	check(outline_node != null and outline_node.material is ShaderMaterial
		and (outline_node.material as ShaderMaterial).shader == load("res://assets/shaders/cyan_outline_unshaded.gdshader"),
		"the sword has an unshaded cyan outline shader")
	var y_before: float = offscreen_sword.position.y
	await _frames(10)
	var idle_ghosts := get_nodes_in_group(&"afterimages")
	check(offscreen_sword.phase == offscreen_sword.Phase.IDLE
		and not is_equal_approx(offscreen_sword.position.y, y_before)
		and idle_ghosts.size() >= 1
		and is_equal_approx(idle_ghosts[0].initial_opacity, 0.8)
		and idle_ghosts[0].opacity() < 0.8,
		"the offscreen sword bobs vertically and always spawns fading 0.8-opacity cyan afterimages")
	offscreen_sword.phase = offscreen_sword.Phase.ALIGN
	offscreen_sword.global_position = player.global_position + Vector2(0, root.get_visible_rect().size.y * 3.0)
	var stop := offscreen_sword.global_position
	offscreen_sword._physics_process(0.016)
	check(offscreen_sword.phase == offscreen_sword.Phase.IDLE and offscreen_sword.global_position == stop,
		"sword waits at its current location before camera clamping at three screens")
	offscreen_sword.queue_free()
	await process_frame

	var first: EnemyBase = SWORD.instantiate()
	first.position = Vector2(-240, 0)
	arena.add_child(first)
	await _frames(22)
	var second: EnemyBase = SWORD.instantiate()
	second.position = Vector2(120, 0)
	second.preferred_attack_distance = 155.0
	arena.add_child(second)
	for frame in range(120):
		await physics_frame
		if first.phase == first.Phase.FLASH or second.phase == second.Phase.FLASH:
			break
	check(first.phase == first.Phase.FLASH and second.phase == second.Phase.FLASH,
		"staggered sword activations flash on the same frame")
	var late: EnemyBase = SWORD.instantiate()
	late.position = Vector2(210, 0)
	arena.add_child(late)
	for frame in range(25):
		await physics_frame
		if first.phase == first.Phase.DASH or second.phase == second.Phase.DASH:
			break
	check(first.phase == first.Phase.DASH and second.phase == second.Phase.DASH,
		"swords at different distances thrust on the same frame")
	check(late.phase == late.Phase.ALIGN, "a late sword cannot thrust without its own warning")
	first.queue_free()
	second.queue_free()
	for frame in range(100):
		await physics_frame
		if late.phase == late.Phase.FLASH:
			break
	check(late.phase == late.Phase.FLASH, "removed swords do not block the next volley")
	late.queue_free()
	await _frames(16)

	var sword: EnemyBase = SWORD.instantiate()
	sword.position = Vector2(-136, 0)
	arena.add_child(sword)
	await _frames(3)
	var tip_glow := sword.get_node_or_null("TipGlow") as Node2D
	check(sword.phase == sword.Phase.ALIGN and sword._side == -1.0 and sword.align_speed >= 600.0
		and sword.flash_duration <= 0.22 and sword.flash_circle_radius > 0.0
		and sword.flash_cylinder_length > 0.0
		and sword.flash_color.r >= 0.85 and sword.flash_color.g >= 0.6
		and sword.flash_color.g > sword.flash_color.b * 2.5
		and tip_glow != null and not tip_glow.visible,
		"entering the screen triggers fast alignment, exposes gold flash parameters, and hides TipGlow")

	var min_screen_fraction := 1.0
	var saw_charge := false
	var saw_flash := false
	var charge_start_x := 0.0
	var max_pull_x := 0.0
	for _frame in range(95):
		await physics_frame
		min_screen_fraction = minf(min_screen_fraction, sword.in_screen_fraction())
		if sword.phase == sword.Phase.CHARGE:
			if not saw_charge:
				saw_charge = true
				charge_start_x = sword.position.x
				max_pull_x = charge_start_x
			else:
				max_pull_x = minf(max_pull_x, sword.position.x)
		if sword.phase == sword.Phase.FLASH:
			saw_flash = true
			break
	check(saw_charge and max_pull_x < charge_start_x - 10.0,
		"the sword pulls backward nonlinearly during charge")
	var flash_fx: Node = null
	var flash_spawn_pos := Vector2.ZERO
	if not get_nodes_in_group(&"muramasa_flash_effects").is_empty():
		flash_fx = get_nodes_in_group(&"muramasa_flash_effects").back()
		flash_spawn_pos = flash_fx.global_position
	check(saw_flash and flash_fx != null and flash_fx.duration <= 0.22
		and flash_fx.circle_radius > 0.0 and flash_fx.circle_radius <= 10.0
		and flash_fx.cylinder_length <= 180.0 and flash_fx.cylinder_length > flash_fx.circle_radius * 8.0
		and flash_fx._circle_bloom.modulate.r > flash_fx._circle_bloom.modulate.b * 3.0
		and flash_fx._circle_bloom.modulate.g > flash_fx._circle_bloom.modulate.b * 2.5
		and flash_spawn_pos.distance_to(sword._blade_tip_position()) <= 1.5,
		"charge finishes with a compact single gold parry flash VFX at the sword tip")

	for _frame in range(25):
		await physics_frame
		min_screen_fraction = minf(min_screen_fraction, sword.in_screen_fraction())
		if sword.phase == sword.Phase.DASH:
			break
	check(sword.phase == sword.Phase.DASH and sword.dash_speed >= 1500.0
		and not sword._sprite.flip_h and not sword._outline.flip_h,
		"the sword launches an even faster high-speed dash unflipped when facing right")
	await _frames(2)
	check((not is_instance_valid(flash_fx) or flash_fx.global_position.is_equal_approx(flash_spawn_pos)),
		"the flash VFX flashes in place without moving with the dashing sword")
	var dash_trails := get_nodes_in_group(&"muramasa_dash_trails")
	var active_trail: MeshInstance2D = dash_trails.back() if not dash_trails.is_empty() else null
	var trail_tip_ok := false
	var trail_pointed_ok := false
	if active_trail != null and active_trail.mesh != null and not active_trail._points.is_empty():
		trail_tip_ok = active_trail._points[0].distance_to(sword._blade_tip_position()) <= 2.0
		var verts: PackedVector2Array = active_trail.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		if verts.size() >= 6:
			var tip_w := verts[0].distance_to(verts[1])
			var mid_idx := (verts.size() / 4) * 2
			var body_w := verts[mid_idx].distance_to(verts[mid_idx + 1])
			trail_pointed_ok = tip_w <= 1.0 and body_w > 8.0
	check(active_trail != null and active_trail.max_points >= 32 and trail_tip_ok and trail_pointed_ok
		and get_nodes_in_group(&"afterimages").size() >= 2
		and tip_glow.visible and tip_glow.global_position.distance_to(sword._blade_tip_position()) <= 2.0
		and sword.tip_glow_energy <= 1.8,
		"dashing produces a longer pointed trail reaching the blade tip, moderate cyan TipGlow, and afterimages")

	for _frame in range(30):
		if sword.position.x > -140.0:
			break
		await physics_frame
	_key(KEY_I)
	for _frame in range(25):
		await physics_frame
		if sword.parries == 1:
			break
	check(sword.parries == 1 and sword.phase == sword.Phase.PARRY_RECOIL,
		"the first live parry deflects the sword into parry recoil")

	player.hurtbox.is_parrying = false
	var wobble_ok := true
	for _frame in range(60):
		await physics_frame
		min_screen_fraction = minf(min_screen_fraction, sword.in_screen_fraction())
		if sword.phase == sword.Phase.PARRY_RECOIL:
			var axis: float = (sword._player_aim_pos() - (sword.global_position + sword.hurtbox.position)).angle()
			if absf(angle_difference(sword._facing_angle, axis)) > deg_to_rad(20.5):
				wobble_ok = false
		if sword.phase == sword.Phase.CHARGE:
			break
	check(wobble_ok and sword.phase == sword.Phase.CHARGE and sword.position.x < player.position.x
		and min_screen_fraction >= 0.7,
		"recoil wobbles within +/-20 deg, returns to the same side, and keeps >=70%% in screen")

	for _frame in range(70):
		await physics_frame
		if sword.phase == sword.Phase.FLASH:
			break
	check(sword.phase == sword.Phase.FLASH, "second attack shows the parry flash before dashing")
	for _frame in range(25):
		await physics_frame
		if sword.phase == sword.Phase.DASH:
			break
	check(sword.phase == sword.Phase.DASH, "second dash starts after parry recoil charge")

	for _frame in range(25):
		if sword.global_position.distance_to(player.global_position) <= 140.0:
			break
		await physics_frame
	_key(KEY_I)
	for _frame in range(25):
		await physics_frame
		if sword.parries == 2:
			break
	check(sword.parries == 2 and sword.phase == sword.Phase.REFLECTED,
		"the second live parry reflects the sword backward")

	var victims: Array[EnemyBase] = []
	for distance in [55.0, 110.0]:
		var point: Vector2 = sword.position + sword._dash_dir * distance
		var victim := _spawn_hazard(0, point)
		victim.set_physics_process(false)
		victims.append(victim)
	for _frame in range(40):
		await physics_frame
		if sword.phase == sword.Phase.EMBEDDED:
			break
	check(not is_instance_valid(victims[0]) and not is_instance_valid(victims[1]),
		"the reflected sword kills enemies along its path")
	check(sword.phase == sword.Phase.EMBEDDED and absf(sword.position.x) > 220.0
		and sword.z_index < -80,
		"the reflected sword embeds into the wall with z_index behind SolidBlocks")
	for _frame in range(75):
		await physics_frame
		if not is_instance_valid(sword):
			break
	var death_fx_nodes := get_nodes_in_group(&"pixel_death_effects")
	check(not is_instance_valid(sword) and death_fx_nodes.size() >= 1,
		"the embedded sword pauses then shatters into pixel GPU particles")
	for node in death_fx_nodes:
		node.queue_free()
	await process_frame

	# 强制两次弹反分支：若玩家没有弹反，古剑持续从左右两侧交替冲刺，不会离开。
	_place_player(Vector2(4, 0))
	player.hurtbox.is_invincible = true
	var unparried: EnemyBase = SWORD.instantiate()
	unparried.position = Vector2(-136, 0)
	arena.add_child(unparried)
	var reached_opposite_align := false
	for _frame in range(180):
		await physics_frame
		if is_instance_valid(unparried) and unparried.attack_index == 1 and unparried.phase == unparried.Phase.ALIGN:
			reached_opposite_align = true
			break
	var left_charge := false
	for _frame in range(60):
		await physics_frame
		if is_instance_valid(unparried) and unparried.attack_index == 1 and unparried.phase == unparried.Phase.CHARGE:
			left_charge = true
			break
	check(reached_opposite_align and unparried._side == 1.0 and left_charge
		and unparried._sprite.flip_h and unparried._outline.flip_h,
		"a sword attacking from the right flips horizontally right-side up when facing left")
	var looped_back_left := false
	var unparried_min_fraction := 1.0
	for _frame in range(220):
		await physics_frame
		if is_instance_valid(unparried):
			unparried_min_fraction = minf(unparried_min_fraction, unparried.in_screen_fraction())
		if is_instance_valid(unparried) and unparried.attack_index == 2 and unparried.phase == unparried.Phase.ALIGN:
			looped_back_left = true
			break
	check(is_instance_valid(unparried) and looped_back_left and unparried._side == -1.0
		and unparried_min_fraction >= 0.7,
		"without two parries, the sword loops side-to-side while staying >=70%% inside screen")
	if is_instance_valid(unparried):
		unparried.queue_free()
	await process_frame

	# 边缘逼近分支：当玩家压向屏幕边缘导致古剑后方空间不足时，古剑悬停到玩家上方一点并保持 >=70% 在屏内。
	var edge_cam := Camera2D.new()
	edge_cam.position = Vector2(0, -28)
	arena.add_child(edge_cam)
	edge_cam.make_current()
	var left_edge: float = -root.get_visible_rect().size.x * 0.5
	_place_player(Vector2(left_edge + 75.0, 0))
	var corner_sword: EnemyBase = SWORD.instantiate()
	corner_sword.position = Vector2(left_edge + 110.0, -20)
	arena.add_child(corner_sword)
	for _frame in range(45):
		await physics_frame
		if corner_sword.phase == corner_sword.Phase.CHARGE:
			break
	check(corner_sword.global_position.y < player.global_position.y - 60.0
		and not corner_sword._horizontal_attack and corner_sword.in_screen_fraction() >= 0.7,
		"when player corners the sword at screen edge, it hovers above the player while staying >=70%% in screen")
	corner_sword.queue_free()
	edge_cam.queue_free()
	await process_frame

	# 冲刺期间被玩家击中也计为弹反成功，非冲刺阶段依旧免疫玩家攻击。
	_place_player(Vector2(4, 0))
	player.hurtbox.is_invincible = true
	var hit_sword: EnemyBase = SWORD.instantiate()
	hit_sword.position = Vector2(-136, 0)
	arena.add_child(hit_sword)
	await _frames(3)
	check(not hit_sword.hurtbox.receive_hit(AttackData.new(), player, hit_sword.hurtbox.global_position)
		and hit_sword.parries == 0 and hit_sword.hurtbox.is_invincible,
		"non-dash phases keep the ancient sword immune to player attacks")
	for _frame in range(120):
		await physics_frame
		if hit_sword.phase == hit_sword.Phase.DASH:
			break
	check(hit_sword.phase == hit_sword.Phase.DASH and not hit_sword.hurtbox.is_invincible,
		"the ancient sword becomes hittable during DASH")
	var first_hit_ok := hit_sword.hurtbox.receive_hit(AttackData.new(), player, hit_sword.hurtbox.global_position)
	check(first_hit_ok and hit_sword.parries == 1 and hit_sword.phase == hit_sword.Phase.PARRY_RECOIL
		and hit_sword.hurtbox.is_invincible and hit_sword.state != EnemyBase.State.DEAD,
		"hitting the dashing sword counts as the first parry and enters PARRY_RECOIL")
	check(not hit_sword.hurtbox.receive_hit(AttackData.new(), player, hit_sword.hurtbox.global_position)
		and hit_sword.parries == 1,
		"parry recoil restores immunity so a single dash cannot be double-counted")
	for _frame in range(120):
		await physics_frame
		if hit_sword.phase == hit_sword.Phase.DASH:
			break
	var second_hit_ok := hit_sword.hurtbox.receive_hit(AttackData.new(), player, hit_sword.hurtbox.global_position)
	check(second_hit_ok and hit_sword.parries == 2 and hit_sword.phase == hit_sword.Phase.REFLECTED
		and hit_sword.hurtbox.is_invincible,
		"hitting the second dash counts as the second parry and enters REFLECTED")
	hit_sword.queue_free()
	await process_frame
	player.hurtbox.is_invincible = false


func _check_fairy() -> void:
	_place_player(Vector2(58, 0))
	var fairy := _spawn_fighter(2, Vector2(0, 0))
	_check_stomp_ignored(fairy, fairy.get_node(^"CollisionShape2D"), "the Old Capital fairy")
	_place_player(Vector2(58, 0))
	check(fairy.hit_flash_sprite.texture == load("res://assets/characters/old-capital-fairy/self.png")
		and fairy.hit_flash_sprite.hframes == 1 and fairy.hit_flash_sprite.vframes == 1
		and fairy._held_weapon.texture == load("res://assets/characters/old-capital-fairy/weapon.png")
		and fairy.life_count == 3 and fairy.lives_left == 3,
		"old capital fairy uses self.png and weapon.png with 3 lives on spawn")
	await _frames(4)
	check(fairy._strike == fairy.Strike.HEAVY and fairy._windup_total > 0.8,
		"the fairy starts with the slower gold heavy strike")
	check(fairy.hit_flash_sprite.texture == load("res://assets/characters/old-capital-fairy/attack.png")
		and fairy.hit_flash_sprite.hframes == 4 and fairy.hit_flash_sprite.vframes == 2
		and fairy.hit_flash_sprite.frame <= 4 and fairy.hit_flash_sprite.flip_h,
		"fairy heavy windup plays attack.png preparation frames facing right")
	check(fairy._tip_glow.visible and fairy._attack_vfx == null,
		"fairy heavy windup shows custom club-head glint instead of generic orange charge")
	for old_flash in get_nodes_in_group(&"muramasa_flash_effects"):
		if is_instance_valid(old_flash):
			old_flash.queue_free()
	await process_frame
	fairy._phase_time = 0.14
	await _frames(2)
	var heavy_peak_head_y: float = fairy._fairy_weapon_head_local.y
	var windup_end_angle: float = fairy._fairy_weapon_angle
	var heavy_flashes := get_nodes_in_group(&"muramasa_flash_effects")
	check(heavy_flashes.size() == 1
		and heavy_flashes[0].flash_color.r > 0.9 and heavy_flashes[0].flash_color.g > 0.6 and heavy_flashes[0].flash_color.b < 0.35,
		"fairy heavy windup fires a gold MuramasaFlashVfx warning")
	fairy._begin_swing()
	fairy._update_pose()
	check(absf(windup_end_angle - fairy._fairy_weapon_angle) < 0.35,
		"fairy heavy weapon angle transitions continuously from windup to swing")
	check(fairy.hit_flash_sprite.texture == load("res://assets/characters/old-capital-fairy/attack.png")
		and fairy.hit_flash_sprite.hframes == 4 and fairy.hit_flash_sprite.vframes == 2
		and fairy.hit_flash_sprite.frame >= 5,
		"fairy heavy swing plays attack.png strike frames")
	player.hurtbox.is_invincible = true
	await _frames(9)
	check(fairy._fairy_impact_triggered and not get_nodes_in_group(&"fairy_impact_dust").is_empty(),
		"fairy heavy smash spawns ground impact dust particles")
	player.hurtbox.clear_invincibility()
	_key(KEY_I)
	fairy.weapon.parry_by(player.hurtbox)
	check(fairy.state == EnemyBase.State.STAGGERED, "parrying the heavy strike stuns the fairy")
	check(fairy._fairy_parried_heavy, "parrying heavy strike triggers self-bonk stagger state")
	check(fairy.hit_flash_sprite.texture == load("res://assets/characters/old-capital-fairy/self.png")
		and fairy.hit_flash_sprite.hframes == 1 and fairy.hit_flash_sprite.vframes == 1,
		"parried fairy switches back to self.png during stagger")
	await _frames(16)
	check(fairy._fairy_self_bonk_played, "parried heavy fairy bonks herself dizzy after rebound")
	fairy.state = EnemyBase.State.IDLE
	fairy.position = Vector2.ZERO
	fairy.velocity = Vector2.ZERO
	fairy.set_physics_process(false)
	_place_player(Vector2(143, 0))
	player.animated_sprite.flip_h = false
	await _frames(3)
	for old_flash in get_nodes_in_group(&"muramasa_flash_effects"):
		if is_instance_valid(old_flash):
			old_flash.queue_free()
	await process_frame
	fairy._facing = 1.0
	fairy._begin_windup(fairy.Strike.SWEEP)
	fairy._phase_time = 0.14
	fairy._physics_process(1.0 / 60.0)
	var sweep_flashes := get_nodes_in_group(&"muramasa_flash_effects")
	check(fairy._tip_glow.visible
		and fairy._fairy_weapon_head_local.y > heavy_peak_head_y + 20.0
		and sweep_flashes.size() == 1
		and sweep_flashes[0].flash_color.r > 0.9 and sweep_flashes[0].flash_color.g < 0.35,
		"fairy charged sweep uses a lower rear-coil silhouette with red warning glint and flash")
	fairy._begin_swing()
	var lives := int(player.lives_left)
	player.get_node("BasicAttack")._parry_followup_left = 0.0
	player.parry_cooldown_left = 0.0
	player._start_parry()
	var waves := fairy.get_children().filter(func(node: Node): return node.get_script() == load("res://enemies/ruin_wave.gd"))
	var wave: Node = waves.back()
	var wave_light := wave.get_node_or_null(^"AttackPointLight") as PointLight2D
	check(not wave._strike.attack_data.is_parryable
		and wave_light != null and wave_light.color.r > 0.9 and wave_light.color.g < 0.35 and wave_light.color.b < 0.35,
		"妖精远程剑气为红光且标记为不可弹反")
	wave._strike.parry_by(player.hurtbox)
	var hit_with_parry: bool = player.hurtbox.receive_hit(wave._strike.attack_data, fairy, player.hurtbox.global_position, Vector2.RIGHT, wave._strike)
	check(hit_with_parry and player.lives_left == lives - 1 and wave._strike.active and is_zero_approx(player.get_node("BasicAttack")._parry_followup_left),
		"开启弹反窗口时也无法弹反红色剑气，且仍正常造成伤害")
	player.hurtbox.is_parrying = false
	player.hurtbox.clear_invincibility()
	player._damage_protection_left = 0.0
	fairy._begin_swing()
	waves = fairy.get_children().filter(func(node: Node): return node.get_script() == load("res://enemies/ruin_wave.gd"))
	wave = waves.back()
	player.hurtbox.receive_hit(wave._strike.attack_data, fairy, player.hurtbox.global_position, Vector2.RIGHT, wave._strike)
	check(player.lives_left == lives - 2, "没有弹反窗口时红色剑气正常造成伤害")
	for old_flash in get_nodes_in_group(&"muramasa_flash_effects"):
		if is_instance_valid(old_flash):
			old_flash.queue_free()
	await process_frame
	await physics_frame
	_place_player(Vector2(0, -70))
	fairy.phase = fairy.AttackPhase.CHASE
	fairy._update_attack(1.0 / 60.0)
	fairy._physics_process(1.0 / 60.0)
	check(fairy._strike == fairy.Strike.UPPERCUT and fairy._windup_total <= 0.15
		and not fairy._tip_glow.visible and get_nodes_in_group(&"muramasa_flash_effects").is_empty(),
		"the fairy's anti-air has a short windup with no large telegraph flash")
	fairy.state = EnemyBase.State.IDLE
	fairy.phase = fairy.AttackPhase.CHASE
	fairy.velocity = Vector2(-120.0, 0.0)
	fairy._facing = -1.0
	fairy._update_pose()
	check(fairy.hit_flash_sprite.texture == load("res://assets/characters/old-capital-fairy/walk.png")
		and fairy.hit_flash_sprite.hframes == 4 and fairy.hit_flash_sprite.vframes == 2
		and not fairy.hit_flash_sprite.flip_h,
		"grounded moving fairy plays 4x2 walk.png facing left")
	_place_player(Vector2(2400, 0))
	fairy.position = Vector2(0, -120)
	fairy.velocity = Vector2(-120.0, -40.0)
	fairy.set_physics_process(true)
	await physics_frame
	check(fairy.hit_flash_sprite.texture == load("res://assets/characters/old-capital-fairy/fly.png")
		and fairy.hit_flash_sprite.hframes == 4 and fairy.hit_flash_sprite.vframes == 2,
		"airborne fairy plays 4x2 fly.png")

	# 羽翼缓降滑翔：脱战或未主动飞行时下落速度受限，并继续播放 fly.png
	fairy.position = Vector2(0, -180)
	fairy.velocity = Vector2(0.0, 500.0)
	await _frames(4)
	check(fairy.velocity.y <= fairy.fairy_glide_max_fall_speed + 20.0
		and fairy.hit_flash_sprite.texture == load("res://assets/characters/old-capital-fairy/fly.png"),
		"disengaged airborne fairy glides with capped fall speed and fly.png")

	# 主动起飞追击高处玩家：离开地面并进入飞行状态，播放 4x2 fly.png、机身后倾/前倾与羽翼粒子
	fairy.position = Vector2(0, 0)
	fairy.velocity = Vector2.ZERO
	await _frames(2)
	_place_player(Vector2(160, -110))
	var prev_fly_phase: float = fairy._fairy_fly_phase
	await _frames(18)
	check(fairy._fairy_flying
		and fairy.position.y < -10.0
		and fairy.hit_flash_sprite.texture == load("res://assets/characters/old-capital-fairy/fly.png")
		and absf(fairy.hit_flash_sprite.rotation) > 0.01
		and fairy._fairy_wing_particles.emitting
		and fairy._fairy_fly_phase != prev_fly_phase,
		"fairy takes off to pursue elevated player with banking fly animation and wing particles")

	# 同层中远距离疾飞突进
	fairy.position = Vector2(-180, 0)
	fairy.velocity = Vector2.ZERO
	fairy._fairy_flying = false
	fairy.phase = fairy.AttackPhase.CHASE
	await _frames(2)
	_place_player(Vector2(140, 0))
	await _frames(4)
	check(fairy._fairy_flying,
		"fairy takes off into winged rush when pursuing from beyond takeoff distance")

	# 旧都妖精拥有 3 点生命：前两次命中扣血不致死且不误触发自砸晕眩，第三次命中死亡
	var dmg := AttackData.new()
	dmg.damage = 10
	fairy.state = EnemyBase.State.IDLE
	fairy._strike = fairy.Strike.HEAVY
	fairy.hurtbox.clear_invincibility()
	fairy._life_invulnerability = 0.0
	fairy.take_damage(dmg, player)
	check(fairy.lives_left == 2 and fairy.state != EnemyBase.State.DEAD and not fairy._fairy_parried_heavy,
		"first hit reduces fairy lives from 3 to 2 without triggering self-bonk")
	fairy.hurtbox.clear_invincibility()
	fairy._life_invulnerability = 0.0
	fairy.take_damage(dmg, player)
	check(fairy.lives_left == 1 and fairy.state != EnemyBase.State.DEAD,
		"second hit reduces fairy lives from 2 to 1")
	fairy.hurtbox.clear_invincibility()
	fairy._life_invulnerability = 0.0
	fairy.take_damage(dmg, player)
	check(fairy.lives_left == 0 and fairy.state == EnemyBase.State.DEAD,
		"third hit defeats the 3-life fairy")
	if is_instance_valid(fairy):
		fairy.queue_free()


func _check_fairy_cliff_attack() -> void:
	var ledge := _solid(Vector2(140, -110), Vector2(180, 24))
	await _frames(2)
	_place_player(Vector2(66, -122))
	player.life_count = 30
	player.lives_left = 30
	var start_lives := int(player.lives_left)

	var fairy := _spawn_fighter(2, Vector2(-20, 0))
	var entered_windup := false
	for _i in range(180):
		await physics_frame
		if fairy.phase == fairy.AttackPhase.WINDUP:
			entered_windup = true
			break
	check(entered_windup and fairy._fairy_air_attack_hover and fairy._fairy_wing_particles.emitting,
		"fairy flying up to a cliff-edge player hovers with wings instead of dropping during windup")

	var max_y_during_attack := fairy.global_position.y
	var swing_y := INF
	var entered_swing := false
	for _i in range(100):
		await physics_frame
		if fairy.phase == fairy.AttackPhase.WINDUP or fairy.phase == fairy.AttackPhase.SWING:
			max_y_during_attack = maxf(max_y_during_attack, fairy.global_position.y)
		if fairy.phase == fairy.AttackPhase.SWING and not entered_swing:
			entered_swing = true
			swing_y = fairy.global_position.y
		if fairy.phase == fairy.AttackPhase.RECOVER:
			break
	check(entered_swing
		and max_y_during_attack <= player.global_position.y + 44.0
		and absf(swing_y - player.global_position.y) < 28.0
		and player.lives_left < start_lives,
		"fairy maintains cliff height during windup/swing and lands the attack (max_y=%.1f, swing_y=%.1f, lives=%d/%d)" % [max_y_during_attack, swing_y, player.lives_left, start_lives])

	# 悬空重砸被弹反时退出悬停并受重力下落
	fairy.queue_free()
	await process_frame
	_place_player(Vector2(54, -122))
	var hover_fairy := _spawn_fighter(2, Vector2(-12, -122))
	hover_fairy.phase = hover_fairy.AttackPhase.CHASE
	hover_fairy._facing = 1.0
	hover_fairy._begin_windup(hover_fairy.Strike.HEAVY)
	await _frames(2)
	check(hover_fairy._fairy_air_attack_hover, "mid-air heavy windup enters attack hover")
	hover_fairy._begin_swing()
	player.parry_cooldown_left = 0.0
	player._start_parry()
	hover_fairy.weapon.parry_by(player.hurtbox)
	await _frames(10)
	check(hover_fairy.state == EnemyBase.State.STAGGERED
		and not hover_fairy._fairy_air_attack_hover
		and hover_fairy.global_position.y > -118.0,
		"parrying a hovering fairy clears attack hover so she falls during stagger")

	hover_fairy.queue_free()
	ledge.queue_free()
	await process_frame


func _check_fairy_astar_navigation() -> void:
	# 1) 高墙绕飞 + A* 路径点可观测
	var tall_wall := _solid(Vector2(0, -65), Vector2(24, 130))
	await _frames(2)
	_place_player(Vector2(110, 0))
	var fairy := _spawn_fighter(2, Vector2(-110, 0))
	var saw_astar_path := false
	var cleared_wall := false
	for _i in range(240):
		await physics_frame
		if fairy.get_fairy_navigation_path().size() >= 1:
			saw_astar_path = true
		if fairy.phase != fairy.AttackPhase.CHASE:
			cleared_wall = true
			break
	check(saw_astar_path and cleared_wall,
		"fairy A* builds an active path and navigates over a tall dividing wall (saw_path=%s, pos=%s)" % [saw_astar_path, fairy.global_position])
	fairy.queue_free()
	tall_wall.queue_free()
	await process_frame

	# 2) 双层 S 型错位平台迷宫
	var mid_platform := _solid(Vector2(-60, -108), Vector2(342, 24))
	var top_platform := _solid(Vector2(60, -216), Vector2(342, 24))
	await _frames(2)
	_place_player(Vector2(110, -228))
	fairy = _spawn_fighter(2, Vector2(-110, 0))
	var climbed_s_curve := false
	for _i in range(720):
		await physics_frame
		if fairy.phase != fairy.AttackPhase.CHASE:
			climbed_s_curve = true
			break
	check(climbed_s_curve,
		"fairy A* navigates a 2-floor S-curve maze to engage upper player (end=%s)" % fairy.global_position)
	fairy.queue_free()
	mid_platform.queue_free()
	top_platform.queue_free()
	await process_frame

	# 3) 目标位于 48px 低矮夹角（妖精 42x61 身体无法重叠终点，仍应在攻击距离内停稳并出招）
	var mid_barrier := _solid(Vector2(0, -45), Vector2(20, 90))
	var low_overhang := _solid(Vector2(170, -60), Vector2(122, 24))
	await _frames(2)
	_place_player(Vector2(160, 0))
	fairy = _spawn_fighter(2, Vector2(-110, 0))
	var reached_nook_range := false
	for _i in range(360):
		await physics_frame
		if fairy.phase != fairy.AttackPhase.CHASE:
			reached_nook_range = true
			break
	check(reached_nook_range,
		"fairy A* reaches attack range when player sits inside a low-ceiling wall nook (end=%s)" % fairy.global_position)
	fairy.queue_free()
	mid_barrier.queue_free()
	low_overhang.queue_free()
	await process_frame

	# 4) 移动目标动态重规划不卡死悬停
	var divider := _solid(Vector2(0, -60), Vector2(24, 120))
	await _frames(2)
	var dynamic_targets := [Vector2(80, 0), Vector2(125, 0), Vector2(170, 0), Vector2(125, 0)]
	_place_player(dynamic_targets[0])
	fairy = _spawn_fighter(2, Vector2(-140, 0))
	var caught_moving_target := false
	for frame_idx in range(480):
		if frame_idx > 0 and frame_idx % 30 == 0:
			var slot := int(frame_idx / 30) % dynamic_targets.size()
			_place_player(dynamic_targets[slot])
		await physics_frame
		if fairy.phase != fairy.AttackPhase.CHASE:
			caught_moving_target = true
			break
	check(caught_moving_target,
		"fairy A* keeps moving and reaches a shifting target across a wall without stalling (end=%s)" % fairy.global_position)
	fairy.queue_free()
	divider.queue_free()
	await process_frame

	# 5) 接战后在三屏内持续追击（突破原 640px 上限），超过三屏才脱战
	_place_player(Vector2(0, 0))
	fairy = _spawn_fighter(2, Vector2.ZERO)
	fairy._engaged = true
	_place_player(Vector2(1000, 0))
	check(fairy._tracks_player(), "engaged fairy keeps pursuing beyond 640px (at 1000px)")
	var screen_width: float = fairy._screen_rect().size.x
	_place_player(Vector2(screen_width * 3.0 - 1.0, 0))
	check(fairy._tracks_player(), "engaged fairy keeps pursuing just inside three screens")
	_place_player(Vector2(screen_width * 3.0, 0))
	check(not fairy._tracks_player() and not fairy._engaged, "engaged fairy disengages at three screens")
	fairy.queue_free()
	await process_frame

	# 6) 远距离（~1100px）跨双高墙追击持续跑动的玩家（不脱战、不在半途悬停卡死）
	var long_floor := _solid(Vector2(590, -404), Vector2(1420, 32))
	var wall_a := _solid(Vector2(280, -480), Vector2(24, 120))
	var wall_b := _solid(Vector2(680, -480), Vector2(24, 120))
	await _frames(2)
	_place_player(Vector2(360, -420))
	fairy = _spawn_fighter(2, Vector2(-40, -420))
	await _frames(4)
	_place_player(Vector2(760, -420))
	var shifted_far := false
	var caught_long_range := false
	for frame_idx in range(720):
		if not shifted_far and frame_idx >= 45:
			shifted_far = true
			_place_player(Vector2(1060, -420))
		await physics_frame
		if fairy.phase != fairy.AttackPhase.CHASE:
			caught_long_range = true
			break
	check(caught_long_range and fairy._engaged,
		"fairy A* sustains ~1100px multi-wall pursuit of a running target (pos=%s, engaged=%s)" % [fairy.global_position, fairy._engaged])
	fairy.queue_free()
	long_floor.queue_free()
	wall_a.queue_free()
	wall_b.queue_free()
	await process_frame


func _check_stomp_ignored(enemy: EnemyBase, body: CollisionShape2D, label: String, offset_x := 0.0) -> void:
	var top := _body_top(body) + Vector2(offset_x, 0)
	_place_player(top + Vector2(0, 4))
	player.velocity.y = 240.0
	player._try_stomp(top - Vector2(0, 4))
	check(enemy.state != EnemyBase.State.DEAD and player.velocity.y == 240.0,
		"a falling player cannot stomp or bounce off %s" % label)


func _body_top(body: CollisionShape2D) -> Vector2:
	var shape := body.shape as RectangleShape2D
	return body.global_position - Vector2(0, shape.size.y * body.global_scale.abs().y * 0.5)


func _place_player(point: Vector2) -> void:
	player.position = point
	player.velocity = Vector2.ZERO
	player.hurtbox.is_invincible = false
	player.hurtbox.is_parrying = false
	player.parry_cooldown_left = 0.0
	player._damage_protection_left = 0.0
	player._enemy_impulse_left = 0.0
	player._web_hold_left = 0.0


func _silk_threads(spider: EnemyBase) -> Array[SpiderSilk]:
	var threads: Array[SpiderSilk] = []
	for child in spider.get_children():
		if child is SpiderSilk:
			threads.append(child)
	return threads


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


func _solid(point: Vector2, size: Vector2) -> StaticBody2D:
	var solid := StaticBody2D.new()
	solid.position = point
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	collider.shape = shape
	solid.add_child(collider)
	arena.add_child(solid)
	return solid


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
