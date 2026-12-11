extends SceneTree

const KISUME_SCENE := preload("res://enemies/kisume_boss.tscn")
const PLAYER_SCENE := preload("res://player/player.tscn")
const KisumeScript := preload("res://enemies/kisume_boss.gd")
const DebrisRockScript := preload("res://enemies/kisume_debris.gd")
const DebrisWaveScript := preload("res://enemies/kisume_debris_wave.gd")

var checks := 0
var failures := 0
var arena: Node2D
var player: CharacterBody2D


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	root.get_node("Juice").hitstop_enabled = false
	await _check_debug_panel_boss_spawn()
	await _check_boss_test_scene()
	_setup_arena()
	await _check_action1_slam_miss_and_debris_parry()
	await _check_debris_parry_reflect_to_boss()
	await _check_slam_no_teleport_and_vfx()
	await _check_action1_slam_hit_unparryable()
	await _check_action2_roll_and_parry()
	await _check_phase2_lock_and_faster_slam()
	await _check_action3_ricochet_and_parry()
	await _check_weighted_table_and_interleaving()
	print("KISUME BOSS TEST: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _setup_arena() -> void:
	if is_instance_valid(arena):
		arena.queue_free()
		await process_frame
	arena = Node2D.new()
	root.add_child(arena)
	current_scene = arena
	# 封闭井室：底板、左墙、右墙、顶壁
	_solid(Vector2(0.0, 16.0), Vector2(600.0, 32.0))
	_solid(Vector2(-260.0, -160.0), Vector2(24.0, 360.0))
	_solid(Vector2(260.0, -160.0), Vector2(24.0, 360.0))
	_solid(Vector2(0.0, -320.0), Vector2(600.0, 24.0))

	player = PLAYER_SCENE.instantiate()
	arena.add_child(player)
	player.life_count = 50
	player.lives_left = 50
	player.set_physics_process(false)
	player.set_process_input(false)
	player.global_position = Vector2(-120.0, 0.0)


func _check_debug_panel_boss_spawn() -> void:
	change_scene_to_file("res://ui/main.tscn")
	await scene_changed
	await _frames(4)
	var world := current_scene
	var panel := world.get_node("KedamaDebug")
	var tabs: TabContainer = panel.get_node("%EnemyTabs")
	check(tabs.get_tab_count() == 4, "debug panel includes Boss as the 4th tab")
	panel._toggle_panel()
	tabs.current_tab = 3
	panel._kisume_field.value = 1
	panel._kisume_field.get_line_edit().text = "1"
	panel._apply()
	await _frames(4)
	check(world._kisume_bosses.size() == 1 and is_instance_of(world._kisume_bosses[0], KisumeScript),
		"F3 debug panel spawns Kisume Boss in main.tscn (count=%d, bosses=%d)" % [world.kisume_count, world._kisume_bosses.size()])
	root.remove_child(world)
	world.queue_free()
	await process_frame


func _check_boss_test_scene() -> void:
	change_scene_to_file("res://tests/boss_test.tscn")
	await scene_changed
	await _frames(4)
	var world := current_scene
	var p := world.get_node_or_null(^"Player")
	var bosses := get_nodes_in_group(&"boss")
	check(p != null and p.invincible_mode, "boss_test.tscn enables invincible mode by default")
	check(world.get_node_or_null(^"DummyEnemy") == null, "boss_test.tscn removes DummyEnemy")
	check(bosses.size() == 1 and is_instance_of(bosses[0], KisumeScript),
		"boss_test.tscn spawns Kisume Boss directly on load")
	if bosses.size() == 1 and bosses[0] is KisumeBoss:
		var boss := bosses[0] as KisumeBoss
		await _frames(60)
		check(boss.boss_state == KisumeScript.BossState.IDLE and boss._sprite.texture == boss.peek_intro_texture
			and boss._sprite.frame >= 16 and boss._sprite.frame < 23 and boss._outline.frame == boss._sprite.frame
			and boss._outline.offset == boss._sprite.offset,
			"Kisume plays the revealed intro frames with an aligned outline")
		await _wait_until(func(): return boss._sprite.frame == KisumeScript.PEEK_INTRO_FRAMES - 1, 1.5)
		check(boss._sprite.texture == boss.peek_intro_texture and boss._sprite.frame == KisumeScript.PEEK_INTRO_FRAMES - 1,
			"Kisume tucks back into the barrel before the first attack")
		await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SLAM_RISE, 0.5)
		check(boss.boss_state == KisumeScript.BossState.SLAM_RISE and boss._sprite.texture == KisumeScript.BARREL_TEX
			and boss._sprite.offset == Vector2.ZERO and boss._sprite.hframes == 1,
			"Kisume restores the original barrel for the first slam")
	root.remove_child(world)
	world.queue_free()
	await process_frame


func _check_action1_slam_miss_and_debris_parry() -> void:
	var boss := _spawn_kisume(Vector2(80.0, 0.0))
	boss.tuck_in_duration = 0.05
	var spawned_debris: Array = []
	boss.debris_spawned.connect(func(list: Array): spawned_debris.append_array(list))

	player.global_position = Vector2(-100.0, 0.0)
	player.hurtbox.is_parrying = false
	player.hurtbox.is_invincible = false
	boss._start_action(KisumeScript.ActionKind.SLAM)
	check(boss.boss_state == KisumeScript.BossState.TUCK_IN,
		"tuck-in reserve enters TUCK_IN slot when tuck_in_duration > 0")

	await _frames(6)
	check(boss.boss_state == KisumeScript.BossState.SLAM_RISE,
		"action 1 enters SLAM_RISE after tuck-in")
	check(boss._red_glow.visible and not boss._white_glow.visible,
		"action 1 activates red glow and keeps white glow hidden")
	check(boss._spikes_container.visible, "action 1 extends spikes around barrel")
	check(boss._spikes_bloom_control != null and boss._spikes_bloom_control.bloom_enabled
		and is_equal_approx(boss._spikes_bloom_control.bloom_strength, 0.1),
		"spikes use BloomControl with bloom_strength = 0.1")
	check(boss._outline != null and boss._outline_material != null
		and boss._outline_material.get_shader_parameter(&"outline_color") == boss.red_outline_color,
		"action 1 applies unshaded red outline on barrel")
	var bottom_flipped := true
	for sp: Sprite2D in boss._bottom_spikes:
		if not sp.flip_v:
			bottom_flipped = false
	var top_upright := true
	for sp: Sprite2D in boss._top_spikes:
		if sp.flip_v:
			top_upright = false
	check(bottom_flipped and top_upright,
		"bottom ring spikes are vertically flipped downward and top spikes point upward")

	# 移动玩家X，验证升空追踪并在锁定阶段锁定
	player.global_position = Vector2(-40.0, 0.0)
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SLAM_LOCK, 1.5)
	check(boss.boss_state == KisumeScript.BossState.SLAM_LOCK, "action 1 enters SLAM_LOCK")
	var locked_x := boss._slam_locked_x
	check(absf(locked_x - (-40.0)) < 8.0, "SLAM_LOCK captures Sakuya's current X position")

	# 玩家走开以躲避下砸
	player.global_position = Vector2(-175.0, 0.0)
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SLAM_FALL, 1.0)
	check(boss.boss_state == KisumeScript.BossState.SLAM_FALL, "action 1 enters SLAM_FALL")
	check(boss._contact_hitbox.active and not boss._contact_hitbox.attack_data.is_parryable,
		"slam fall hitbox is active and NOT parryable")
	await _frames(3)
	var trails := get_nodes_in_group(&"muramasa_dash_trails")
	var red_afterimages := 0
	for ghost in get_nodes_in_group(&"afterimages"):
		if is_instance_valid(ghost) and ghost.tint.r > ghost.tint.b and ghost.tint.r > ghost.tint.g:
			red_afterimages += 1
	check(not trails.is_empty(), "slam fall spawns Muramasa-style dash trail")
	check(red_afterimages > 0, "slam motion spawns red afterimages")

	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SLAM_STUCK, 1.5)
	check(boss.boss_state == KisumeScript.BossState.SLAM_STUCK,
		"missing Sakuya causes Kisume to get stuck on ground")
	check(not boss._red_glow.visible, "red glow disappears once slammed and stuck on ground")
	var all_released := true
	for t in trails:
		if is_instance_valid(t) and not t.released:
			all_released = false
	check(all_released, "slam trail releases to fade out upon landing")
	check(is_equal_approx(boss._state_time, boss.p1_slam_stuck_time) or boss._state_time > 0.85,
		"Phase 1 slam stuck duration is ~1.0s")
	check(spawned_debris.size() == 2, "slam impact spawns two debris waves (left and right)")
	await _frames(5)
	check(not boss._spikes_container.visible and boss.spike_retract_duration <= 0.06,
		"spikes retract almost immediately upon landing in SLAM_STUCK")

	# 卡地期间可受击扣血
	var hp_before := boss.current_hp
	var sword_hit := AttackData.new()
	sword_hit.damage = 15
	boss.hurtbox.receive_hit(sword_hit, player, boss.global_position)
	check(boss.current_hp == hp_before - 15, "Sakuya can damage Kisume while stuck on ground")

	# 验证左右波浪依次向外侧场景边界蹦出多个带灰土粒子的碎石
	var left_xs: Array[float] = []
	var right_xs: Array[float] = []
	var dust_rocks: Array[int] = []
	for wave in spawned_debris:
		if is_instance_valid(wave):
			wave.rock_spawned.connect(func(rock: Node2D):
				if rock.get_node_or_null(^"DustParticles") != null:
					dust_rocks.append(1)
				if wave.direction < 0.0:
					left_xs.append(rock.global_position.x)
				else:
					right_xs.append(rock.global_position.x))
	await _frames(64)
	var left_monotone := left_xs.size() >= 3 and left_xs[left_xs.size() - 1] < left_xs[0]
	var right_monotone := right_xs.size() >= 3 and right_xs[right_xs.size() - 1] > right_xs[0]
	check(left_monotone and right_monotone,
		"left and right debris waves sequentially erupt outward toward arena bounds (%d left, %d right)" % [left_xs.size(), right_xs.size()])
	check(not dust_rocks.is_empty(), "erupting debris rocks emit dust particles")
	var p1_wave_speed := boss.debris_step_distance / boss.p1_debris_wave_interval
	var p2_wave_speed := boss.debris_step_distance / boss.p2_debris_wave_interval
	check(absf(p1_wave_speed - 163.265 * 1.4) < 2.0,
		"Phase 1 debris wave speed is ~140%% of previous (%.1f px/s)" % p1_wave_speed)
	check(absf(p2_wave_speed - 231.884 * 1.4) < 2.5,
		"Phase 2 debris wave speed is ~140%% of previous (%.1f px/s)" % p2_wave_speed)
	check(is_equal_approx(boss.debris_max_range_tiles, 7.0),
		"debris wave max range defaults to 7.0 tiles")
	_cleanup_kisume(boss)


func _check_debris_parry_reflect_to_boss() -> void:
	var boss := _spawn_kisume(Vector2(100.0, 0.0))
	boss.set_physics_process(false)
	boss.max_hp = 200
	boss.current_hp = 200
	boss.hurtbox.is_invincible = false
	var rock := Node2D.new()
	rock.set_script(DebrisRockScript)
	rock.direction = -1.0
	rock.source_boss = boss
	rock.reflected_damage = boss.debris_reflected_damage
	rock.global_position = Vector2(-20.0, 0.0)
	arena.add_child(rock)

	player.global_position = Vector2(-20.0, 0.0)
	player.hurtbox.is_parrying = true
	player.hurtbox.is_invincible = false
	player.time_arts.energy = 20.0
	var energy_before: float = player.time_arts.energy
	var hp_before := boss.current_hp

	await _frames(3)
	check(is_instance_valid(rock) and rock.rock_state == DebrisRockScript.RockState.REFLECTED,
		"parrying debris puts rock into REFLECTED state")
	check(is_instance_valid(rock) and rock._outline != null and rock._outline.visible,
		"reflected debris turns on blue outline")
	check(player.time_arts.energy > energy_before, "parrying debris grants time energy")
	check(boss.state != EnemyBase.State.STAGGERED, "parrying debris does not stun Kisume herself")

	var found_blue_afterimage := false
	var opacity_matches := false
	for ghost in get_nodes_in_group(&"afterimages"):
		if is_instance_valid(ghost) and ghost.tint.b > ghost.tint.r:
			found_blue_afterimage = true
			if is_equal_approx(ghost.initial_opacity, 0.7):
				opacity_matches = true
	check(found_blue_afterimage and opacity_matches,
		"reflected debris spawns blue afterimages with opacity 0.7")

	check(is_instance_valid(rock) and rock._sprite.texture.get_size() == Vector2(24, 24)
		and rock._sprite.scale.x >= 1.7 and rock.hop_speed >= 330.0,
		"debris rock uses larger 24x24 texture, >=1.7x scale, and higher hop speed")
	check(is_instance_valid(rock) and rock._sprite.texture.get_image().get_pixel(11, 11).is_equal_approx(Color("#2a3642")),
		"debris rock main color is #2a3642")

	var rock_id := rock.get_instance_id()
	await _wait_until(func(): return instance_from_id(rock_id) == null, 1.5)
	check(boss.current_hp == hp_before - boss.debris_reflected_damage,
		"reflected debris flies into Kisume and deals %d damage" % boss.debris_reflected_damage)
	player.hurtbox.is_parrying = false

	# 测 7 格 (224 px) 扩散上限：起点在 -200 向右扩散，最多蹦出 7 块（<= 224 px）即停止
	var range_wave := Node2D.new()
	range_wave.set_script(DebrisWaveScript)
	range_wave.direction = 1.0
	range_wave.origin_x = -200.0
	range_wave.max_travel_distance = boss.debris_max_range_tiles * 32.0
	range_wave.step_distance = boss.debris_step_distance
	range_wave.step_interval = 0.02
	range_wave.arena_rect = Rect2(-248.0, -300.0, 496.0, 300.0)
	range_wave.global_position = Vector2(-200.0 + boss.debris_step_distance, 0.0)
	var range_xs: Array[float] = []
	range_wave.rock_spawned.connect(func(r: Node2D): range_xs.append(r.global_position.x))
	arena.add_child(range_wave)
	var wave_id := range_wave.get_instance_id()
	await _wait_until(func(): return instance_from_id(wave_id) == null, 1.5)
	var max_dist := 0.0
	for rx in range_xs:
		max_dist = maxf(max_dist, absf(rx - (-200.0)))
	check(range_xs.size() == 7 and max_dist <= 224.01 and is_equal_approx(max_dist, 224.0),
		"debris wave stops within 7 tiles (224 px, spawned %d rocks, max %.1f px)" % [range_xs.size(), max_dist])
	_cleanup_kisume(boss)


func _check_slam_no_teleport_and_vfx() -> void:
	var boss := _spawn_kisume(Vector2(180.0, 0.0))
	player.global_position = Vector2(-180.0, 0.0)
	player.hurtbox.is_parrying = false
	boss._start_action(KisumeScript.ActionKind.SLAM)

	var prev_x := boss.global_position.x
	var max_dx := 0.0
	var speed_samples: Array[float] = []
	var near_speeds: Array[float] = []
	for _i in range(70):
		await physics_frame
		if boss.boss_state != KisumeScript.BossState.SLAM_RISE and boss.boss_state != KisumeScript.BossState.SLAM_LOCK:
			break
		var step_dx := absf(boss.global_position.x - prev_x)
		max_dx = maxf(max_dx, step_dx)
		prev_x = boss.global_position.x
		if boss.boss_state == KisumeScript.BossState.SLAM_RISE:
			speed_samples.append(boss._slam_track_speed)
			if absf(boss.global_position.x - player.global_position.x) < boss.slam_track_slow_radius * 0.5:
				near_speeds.append(absf(boss.velocity.x))
		if boss.boss_state == KisumeScript.BossState.SLAM_LOCK:
			break
	# 单帧移动上限约 max_speed / 60 (~9px)，绝不会瞬移跨屏
	check(max_dx <= boss.p1_slam_track_max_speed / 60.0 + 2.5,
		"slam rise and lock never teleport horizontally (max step %.2f px)" % max_dx)
	check(speed_samples.size() >= 4 and speed_samples[speed_samples.size() - 1] > speed_samples[0],
		"slam horizontal tracking speed accelerates over windup")

	# 测近距插值防抖：让玩家与已经接近的 boss 处于极近 X，验证速度平稳衰减
	var close_boss := _spawn_kisume(Vector2(-10.0, 0.0))
	player.global_position = Vector2(0.0, 0.0)
	close_boss._start_action(KisumeScript.ActionKind.SLAM)
	await _frames(15)
	check(absf(close_boss.velocity.x) < close_boss.p1_slam_track_max_speed * 0.5,
		"slam tracking slows down smoothly near player X to avoid jitter")
	_cleanup_kisume(close_boss)
	_cleanup_kisume(boss)


func _check_action1_slam_hit_unparryable() -> void:
	var boss := _spawn_kisume(Vector2(0.0, 0.0))
	player.global_position = Vector2(0.0, 0.0)
	player._damage_protection_left = 0.0
	player.hurtbox.is_invincible = false
	player.hurtbox.is_parrying = true
	var lives_before: int = player.lives_left
	boss._start_action(KisumeScript.ActionKind.SLAM)

	await _wait_until(func():
		return boss.boss_state == KisumeScript.BossState.SLAM_RECOVER \
			or boss.boss_state == KisumeScript.BossState.SLAM_STUCK, 2.5)
	check(player.lives_left < lives_before,
		"slam damages Sakuya even when parrying (cannot be parried)")
	check(boss.boss_state == KisumeScript.BossState.SLAM_RECOVER,
		"hitting Sakuya enters short SLAM_RECOVER instead of 1s stuck")
	check(boss.state != EnemyBase.State.STAGGERED, "slam cannot be parried to stun Kisume")
	await _frames(5)
	check(boss.boss_state == KisumeScript.BossState.SLAM_RECOVER and not boss._spikes_container.visible,
		"spikes retract quickly in SLAM_RECOVER before recovery ends")
	player.hurtbox.is_parrying = false
	player.hurtbox.is_invincible = false
	player._damage_protection_left = 0.0
	_cleanup_kisume(boss)


func _check_action2_roll_and_parry() -> void:
	var boss := _spawn_kisume(Vector2(-20.0, 0.0))
	player.global_position = Vector2(60.0, 0.0)
	# 验证 flip_h 约定：flip_h == true 朝右，false 朝左
	player.animated_sprite.flip_h = true
	check(boss._resolve_sakuya_attack_dir_x() > 0.0,
		"roll direction resolves RIGHT (+1) when Sakuya Sprite.flip_h == true")
	player.animated_sprite.flip_h = false
	check(boss._resolve_sakuya_attack_dir_x() < 0.0,
		"roll direction resolves LEFT (-1) when Sakuya Sprite.flip_h == false")

	# 测试往右滚动撞右墙后在左侧刷怪，然后再弹反击晕
	player.animated_sprite.flip_h = true
	player.global_position = Vector2(-180.0, 0.0)
	player.hurtbox.is_parrying = false
	var spawned_minions: Array[Node] = []
	boss.minion_spawned.connect(func(m: Node): spawned_minions.append(m))
	boss._start_action(KisumeScript.ActionKind.ROLL)

	check(boss.boss_state == KisumeScript.BossState.ROLL_WINDUP, "action 2 enters ROLL_WINDUP")
	check(boss._white_glow.visible and not boss._red_glow.visible,
		"action 2 flashes white glow")
	check(boss._outline_material.get_shader_parameter(&"outline_color") == boss.white_outline_color,
		"action 2 applies unshaded white outline on barrel")

	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ROLL_ACTIVE, 1.0)
	check(boss.boss_state == KisumeScript.BossState.ROLL_ACTIVE, "action 2 enters ROLL_ACTIVE")
	check(boss._white_glow.visible and boss._white_glow_light != null and boss._white_glow_light.enabled
		and boss._white_glow_light.energy > 0.0,
		"rolling active phase shows white glow with bound subtle PointLight2D")
	check(boss._sprite.hframes == 12 and boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX,
		"action 2 uses 12-frame barrel_roll.png spritesheet")
	check(boss._outline_material.get_shader_parameter(&"hframes") == 12,
		"outline shader syncs 12-frame rolling spritesheet")
	check(boss._roll_dir_x > 0.0, "action 2 rolls right matching Sakuya facing")

	var speed_start := boss._roll_current_speed
	await _frames(18)
	var speed_mid := boss._roll_current_speed
	check(speed_mid > speed_start and speed_mid <= boss.roll_max_speed,
		"action 2 accelerates nonlinearly from roll_start_speed toward roll_max_speed (%.1f -> %.1f)" % [speed_start, speed_mid])

	# 等待撞击右侧墙体向上弹起，并在另一侧（左侧）刷怪
	await _wait_until(func(): return boss._roll_bounces >= 1, 2.5)
	check(boss._roll_bounces >= 1 and boss._roll_dir_x < 0.0,
		"action 2 bounces off right wall and reverses horizontal direction")
	check(boss.boss_state == KisumeScript.BossState.ROLL_WALL_BOUNCE and boss.velocity.y < 0.0,
		"first wall bounce launches barrel upward into ROLL_WALL_BOUNCE")
	check(spawned_minions.size() == 1, "wall bounce spawns 1 random minion")
	if spawned_minions.size() == 1:
		check(spawned_minions[0].global_position.x < 0.0,
			"bouncing off right wall spawns minion on the opposite (left) side")

	# 等待落地触发微小二次弹起，再落地继续滚动
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ROLL_WALL_BOUNCE and boss._roll_bounce_stage == 1, 2.0)
	check(boss._roll_bounce_stage == 1 and boss.velocity.y < 0.0 and absf(boss.velocity.y) < boss.roll_bounce_up_speed * 0.5,
		"landing from first wall bounce triggers a tiny secondary bounce")
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ROLL_ACTIVE, 1.5)
	check(boss.boss_state == KisumeScript.BossState.ROLL_ACTIVE,
		"after secondary mini-bounce lands, barrel resumes accelerating roll")

	# 把玩家移到继续滚动路径上并开启弹反
	player.global_position = Vector2(boss.global_position.x - 56.0, 0.0)
	player.hurtbox.is_parrying = true
	player.hurtbox.is_invincible = false
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.STUNNED, 1.5)
	check(boss.boss_state == KisumeScript.BossState.STUNNED and boss.state == EnemyBase.State.STAGGERED,
		"perfect parry stuns rolling Kisume")
	check(not boss._white_glow.visible and not boss._white_glow_light.enabled,
		"white glow and its point light turn off when stunned")
	check(absf(boss.stagger_time_left - 1.0) < 0.12, "parry stun lasts 1.0 second")

	player.hurtbox.is_parrying = false
	_cleanup_kisume(boss)

	# 另开一轮验证第 2/3 次撞墙弹起后在空中切回木桶并接下一次攻击
	var finish_boss := _spawn_kisume(Vector2(180.0, 0.0))
	finish_boss.roll_min_bounces = 2
	finish_boss.roll_max_bounces = 2
	finish_boss.repeat_action_chance = 0.0
	player.global_position = Vector2(-180.0, 0.0)
	player.animated_sprite.flip_h = true
	finish_boss._start_action(KisumeScript.ActionKind.ROLL)
	var switched_actions: Array[int] = []
	finish_boss.action_started.connect(func(kind: int): switched_actions.append(kind))
	await _wait_until(func(): return not switched_actions.is_empty(), 6.0)
	check(not switched_actions.is_empty() and switched_actions[0] == KisumeScript.ActionKind.SLAM,
		"after final wall bounce, barrel transitions to next attack")
	check(finish_boss._sprite.texture == KisumeScript.BARREL_TEX and not finish_boss.is_on_floor(),
		"barrel switches back to barrel.png while airborne before next attack")
	_cleanup_kisume(finish_boss)


func _check_phase2_lock_and_faster_slam() -> void:
	var boss := _spawn_kisume(Vector2(40.0, 0.0))
	boss.max_hp = 200
	boss.current_hp = 200
	var p2_events: Array[int] = []
	boss.phase_changed.connect(func(p: int):
		if p == 2:
			p2_events.append(p))

	# 造成超高溢出伤害，必须锁在 50% (100 HP) 并转入二阶段
	var nuke := AttackData.new()
	nuke.damage = 999
	boss.hurtbox.receive_hit(nuke, player, boss.global_position)
	check(boss.current_hp == 100, "Phase 1 lethal/overflow hit locks HP strictly at 50% (100)")
	check(boss.boss_phase == 2 and not p2_events.is_empty(), "crossing 50% HP triggers Phase 2")
	check(boss.boss_state == KisumeScript.BossState.PHASE_TRANSITION and boss.hurtbox.is_invincible,
		"Phase 2 transition protects locked HP with brief invincibility")

	# 转阶段期间再次受击不会穿血
	boss.hurtbox.receive_hit(nuke, player, boss.global_position)
	check(boss.current_hp == 100, "locked HP cannot be bypassed during transition")

	# 对比一二阶段动作 1 速度与停顿参数
	check(boss.p2_slam_windup_time < boss.p1_slam_windup_time
		and boss.p2_slam_lock_time < boss.p1_slam_lock_time
		and boss.p2_slam_stuck_time < boss.p1_slam_stuck_time
		and boss.p2_slam_fall_speed > boss.p1_slam_fall_speed,
		"Phase 2 action 1 has faster windup, faster lock, faster slam, and shorter ground stay")

	await _wait_until(func(): return boss.boss_state != KisumeScript.BossState.PHASE_TRANSITION, 1.5)
	check(boss.current_action == KisumeScript.ActionKind.SLAM and not boss.hurtbox.is_invincible,
		"after transition, Phase 2 begins with accelerated Slam and removes invincibility")
	_cleanup_kisume(boss)


func _check_action3_ricochet_and_parry() -> void:
	var boss := _spawn_kisume(Vector2(0.0, 0.0))
	boss.boss_phase = 2
	boss.current_hp = 100
	var spawned: Array[Node] = []
	boss.minion_spawned.connect(func(m: Node): spawned.append(m))
	player.global_position = Vector2(-180.0, 0.0)
	player.hurtbox.is_parrying = false

	boss._start_action(KisumeScript.ActionKind.RICOCHET)
	check(boss.boss_state == KisumeScript.BossState.RICOCHET_WINDUP,
		"Phase 2 action 3 enters RICOCHET_WINDUP")
	check(boss._white_glow.visible, "action 3 flashes white glow")
	check(spawned.size() == 2, "action 3 spawns random minions on BOTH sides simultaneously")
	if spawned.size() == 2:
		var xs := [spawned[0].global_position.x, spawned[1].global_position.x]
		xs.sort()
		check(xs[0] < 0.0 and xs[1] > 0.0,
			"action 3 minions appear on left and right sides (%s)" % [xs])

	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.RICOCHET_ACTIVE, 1.0)
	check(boss.boss_state == KisumeScript.BossState.RICOCHET_ACTIVE,
		"action 3 enters RICOCHET_ACTIVE")
	check(absf(boss._ricochet_dir.x) >= 0.3 and absf(boss._ricochet_dir.y) >= 0.3,
		"action 3 launches diagonally")

	# 普通攻击命中不能击晕弹射中的琪斯美
	var hp_before := boss.current_hp
	var hit := AttackData.new()
	hit.damage = 12
	boss.hurtbox.receive_hit(hit, player, boss.global_position)
	check(boss.current_hp == hp_before - 12 and boss.boss_state == KisumeScript.BossState.RICOCHET_ACTIVE,
		"normal attack deals damage during ricochet but does NOT stun Kisume")

	# 等待高速在井室壁之间弹跳多次
	await _wait_until(func(): return boss._ricochet_bounces >= 2, 2.5)
	check(boss._ricochet_bounces >= 2,
		"action 3 ricochets across well walls (%d bounces)" % boss._ricochet_bounces)

	# 完美弹反击晕动作 3（放置在场地中央安全地面位置，避免贴壁/入地干扰）
	player.global_position = Vector2(0.0, 0.0)
	player.hurtbox.is_parrying = true
	player.hurtbox.is_invincible = false
	boss.global_position = Vector2(12.0, -4.0)
	await _frames(3)
	check(boss.boss_state == KisumeScript.BossState.STUNNED and boss.state == EnemyBase.State.STAGGERED,
		"perfect parry stuns ricocheting Kisume")
	check(not boss._white_glow.visible, "white glow disappears after parrying action 3")
	player.hurtbox.is_parrying = false
	_cleanup_kisume(boss)


func _check_weighted_table_and_interleaving() -> void:
	var boss := _spawn_kisume(Vector2(0.0, 0.0))
	# 检查默认带权表不包含“太阴”的小怪（鬼火、蜘蛛、古剑、旧都妖精、刀盾骷髅）
	var forbidden := [
		KisumeSpawnEntry.MinionKind.RUIN_SPIDER,
		KisumeSpawnEntry.MinionKind.RUIN_WISP,
		KisumeSpawnEntry.MinionKind.RUIN_SHIELD,
		KisumeSpawnEntry.MinionKind.RUIN_SWORD,
		KisumeSpawnEntry.MinionKind.RUIN_FAIRY,
	]
	var has_forbidden := false
	for entry in boss.minion_spawn_table:
		if entry.kind in forbidden:
			has_forbidden = true
	check(boss.minion_spawn_table.size() >= 3 and not has_forbidden,
		"default exported weighted spawn table excludes overly punishing minions")

	# 自定义权重验证：仅白色毛玉权重大于 0，验证必出白色毛玉及数量上限
	var e_white := KisumeSpawnEntry.new()
	e_white.kind = KisumeSpawnEntry.MinionKind.KEDAMA_WHITE
	e_white.weight = 10.0
	var e_zero := KisumeSpawnEntry.new()
	e_zero.kind = KisumeSpawnEntry.MinionKind.KEDAMA_SPIKED
	e_zero.weight = 0.0
	boss.minion_spawn_table = [e_white, e_zero]
	boss.max_active_minions = 2
	var m1 := boss.spawn_random_minion(-1.0)
	var m2 := boss.spawn_random_minion(1.0)
	var m3 := boss.spawn_random_minion(-1.0)
	check(m1 is Kedama and m1.kind == Kedama.Kind.WHITE
		and m2 is Kedama and m2.kind == Kedama.Kind.WHITE
		and m3 == null and boss.active_minion_count() == 2,
		"weighted spawn respects weights and max_active_minions cap")

	# 验证一阶段/二阶段动作穿插不会连续无限卡死同一动作
	boss.boss_phase = 1
	boss._last_action = KisumeScript.ActionKind.SLAM
	boss._consecutive_same_action = boss.max_consecutive_same_action
	check(boss._pick_next_action() == KisumeScript.ActionKind.ROLL,
		"Phase 1 interleaves Action 2 (ROLL) after consecutive Action 1")
	boss.boss_phase = 2
	boss._last_action = KisumeScript.ActionKind.SLAM
	boss._consecutive_same_action = boss.max_consecutive_same_action
	check(boss._pick_next_action() == KisumeScript.ActionKind.RICOCHET,
		"Phase 2 interleaves Action 3 (RICOCHET) after consecutive Action 1")

	# 固定种子模拟二阶段 600 次选招：弹力球总占比仍高于下砸 (0.50~0.60)，但连续弹力球比例降低 (< 0.35)
	boss._rng.seed = 20260412
	boss.boss_phase = 2
	boss._last_action = KisumeScript.ActionKind.NONE
	boss._consecutive_same_action = 0
	var sim_steps := 600
	var ricochet_count := 0
	var ricochet_repeats := 0
	for _i in range(sim_steps):
		var picked := boss._pick_next_action()
		if picked == KisumeScript.ActionKind.RICOCHET:
			ricochet_count += 1
			if boss._last_action == KisumeScript.ActionKind.RICOCHET:
				ricochet_repeats += 1
		if picked == boss._last_action:
			boss._consecutive_same_action += 1
		else:
			boss._consecutive_same_action = 1
		boss._last_action = picked
	var ricochet_ratio := float(ricochet_count) / float(sim_steps)
	var ricochet_repeat_rate := float(ricochet_repeats) / float(maxi(1, ricochet_count))
	check(ricochet_ratio > 0.50 and ricochet_ratio < 0.60 and ricochet_repeat_rate < 0.35,
		"Phase 2 ricochet ratio %.3f (> 0.50, < 0.60) and repeat rate %.3f (< 0.35)" % [ricochet_ratio, ricochet_repeat_rate])
	_cleanup_kisume(boss)


func _spawn_kisume(pos: Vector2) -> KisumeBoss:
	var boss := KISUME_SCENE.instantiate() as KisumeBoss
	boss.show_boss_hp_bar = false
	boss.position = pos
	arena.add_child(boss)
	boss.set_physics_process(true)
	return boss


func _cleanup_kisume(boss: KisumeBoss) -> void:
	if is_instance_valid(boss):
		boss.die()
	for child in arena.get_children():
		if child != player and not (child is StaticBody2D):
			child.queue_free()


func _solid(pos: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = pos
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	arena.add_child(body)
	return body


func _wait_until(predicate: Callable, timeout: float) -> void:
	var max_frames := ceili(timeout * 60.0)
	for _i in range(max_frames):
		if predicate.call():
			return
		await physics_frame


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)
