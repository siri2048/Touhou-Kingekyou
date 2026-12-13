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
	await _check_debris_parry_short_immunity()
	await _check_debris_dynamic_dr_and_3s_cap()
	await _check_slam_no_teleport_and_vfx()
	await _check_action1_slam_hit_unparryable()
	await _check_action2_roll_and_parry()
	await _check_phase2_lock_and_faster_slam()
	await _check_phase2_heart_pickups()
	await _check_action3_ricochet_and_parry()
	await _check_phase2_zigzag_dash()
	await _check_phase2_spiral_wisp()
	await _check_phase2_swoop_combo()
	await _check_weighted_table_and_interleaving()
	await _check_minion_heart_drops()
	await _check_barrel_sfx()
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
	check(world.get_node_or_null(^"ScreenLayout/Columns/RightHUD/Stats/BossActionPanel") == null,
		"main.tscn does not show BossActionPanel by default")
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

		var right_hud := world.get_node_or_null(^"ScreenLayout/Columns/RightHUD") as Control
		var action_panel: Control = world.get_node_or_null(^"ScreenLayout/Columns/RightHUD/Stats/BossActionPanel") as Control
		await process_frame
		check(action_panel != null and action_panel.visible and action_panel.get_action_kinds().size() == 6,
			"boss_test.tscn mounts BossActionPanel in RightHUD with all 6 Boss actions")
		if action_panel != null and right_hud != null:
			var panel_rect: Rect2 = action_panel.get_global_rect()
			var hud_rect: Rect2 = right_hud.get_global_rect()
			check(panel_rect.end.y <= hud_rect.end.y + 1.0 and panel_rect.position.x >= hud_rect.position.x - 1.0,
				"BossActionPanel fits cleanly inside RightHUD blank area (panel=%.0f..%.0f, hud=%.0f..%.0f)" % [
					panel_rect.position.y, panel_rect.end.y, hud_rect.position.y, hud_rect.end.y])
			var slam_btn: Button = action_panel.get_action_button(KisumeScript.ActionKind.SLAM)
			check(action_panel.is_action_highlighted(KisumeScript.ActionKind.SLAM)
				and slam_btn != null and slam_btn.text.begins_with("▶"),
				"BossActionPanel highlights the currently executing action (SLAM)")

			# Pressing ']' cycles to the next move (ROLL)
			var next_ev := InputEventKey.new()
			next_ev.pressed = true
			next_ev.keycode = KEY_BRACKETRIGHT
			next_ev.physical_keycode = KEY_BRACKETRIGHT
			action_panel._unhandled_input(next_ev)
			await process_frame
			check(boss.current_action == KisumeScript.ActionKind.ROLL
				and boss.boss_state == KisumeScript.BossState.ROLL_WINDUP
				and action_panel.is_action_highlighted(KisumeScript.ActionKind.ROLL),
				"pressing ']' switches to next action (ROLL) and highlights it")

			# Pressing '[' cycles back to SLAM, and again wraps to SWOOP_COMBO
			var prev_ev := InputEventKey.new()
			prev_ev.pressed = true
			prev_ev.keycode = KEY_BRACKETLEFT
			prev_ev.physical_keycode = KEY_BRACKETLEFT
			action_panel._unhandled_input(prev_ev)
			await process_frame
			check(boss.current_action == KisumeScript.ActionKind.SLAM
				and action_panel.is_action_highlighted(KisumeScript.ActionKind.SLAM),
				"pressing '[' switches back to previous action (SLAM)")
			action_panel._unhandled_input(prev_ev)
			await process_frame
			check(boss.current_action == KisumeScript.ActionKind.SWOOP_COMBO
				and boss.boss_state == KisumeScript.BossState.SWOOP_POSITION
				and action_panel.is_action_highlighted(KisumeScript.ActionKind.SWOOP_COMBO),
				"pressing '[' from first action wraps to last action (SWOOP_COMBO)")

			# Pressing ']' from last action wraps back to SLAM
			action_panel._unhandled_input(next_ev)
			await process_frame
			check(boss.current_action == KisumeScript.ActionKind.SLAM
				and action_panel.is_action_highlighted(KisumeScript.ActionKind.SLAM),
				"pressing ']' from last action wraps to first action (SLAM)")

			# Clicking button switches directly to ZIGZAG_DASH, then clicking SPIRAL_WISP cleans up warning lines
			var zigzag_btn: Button = action_panel.get_action_button(KisumeScript.ActionKind.ZIGZAG_DASH)
			check(zigzag_btn != null and zigzag_btn.focus_mode == Control.FOCUS_NONE,
				"action list buttons use FOCUS_NONE so mouse clicks do not steal gameplay focus")
			if zigzag_btn != null:
				zigzag_btn.pressed.emit()
				await process_frame
				check(boss.current_action == KisumeScript.ActionKind.ZIGZAG_DASH
					and boss.boss_state == KisumeScript.BossState.ZIGZAG_POSITION
					and action_panel.is_action_highlighted(KisumeScript.ActionKind.ZIGZAG_DASH),
					"clicking ZIGZAG_DASH button switches Boss directly to ZIGZAG_DASH")
				await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ZIGZAG_WARN, 1.5)
				var spiral_btn: Button = action_panel.get_action_button(KisumeScript.ActionKind.SPIRAL_WISP)
				if spiral_btn != null:
					spiral_btn.pressed.emit()
					await process_frame
					check(boss.current_action == KisumeScript.ActionKind.SPIRAL_WISP
						and boss.boss_state == KisumeScript.BossState.SPIRAL_POSITION
						and boss._zigzag_line_root == null
						and action_panel.is_action_highlighted(KisumeScript.ActionKind.SPIRAL_WISP),
						"clicking SPIRAL_WISP button cleanly cancels ZIGZAG_WARN and switches to SPIRAL_WISP")
		await _check_defeat_animation(boss, world)
	root.remove_child(world)
	world.queue_free()
	await process_frame


func _check_defeat_animation(boss: KisumeBoss, world: Node) -> void:
	var player_node := world.get_node(^"Player") as Node2D
	var damage := AttackData.new()
	damage.damage = boss.max_hp
	boss.take_damage(damage, player_node)
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SLAM_LOCK, 2.0)
	var start := boss.to_global(KisumeScript.BARREL_VISUAL_OFFSET)
	var result := world.get_node(^"DuelHUD/Result") as Control
	var defeat_texture := boss.defeat_texture
	boss.take_damage(damage, player_node)
	var pose := get_first_node_in_group(KisumeScript.DEFEAT_VISUAL_GROUP) as Sprite2D
	check(boss.state == EnemyBase.State.DEAD and boss.is_queued_for_deletion()
		and not boss._contact_hitbox.active and world.enemies_remaining == 0,
		"Kisume stops combat and counts as defeated as soon as the lethal hit lands")
	check(pose != null and pose.texture == defeat_texture and pose.frame == 0
		and pose.global_position.is_equal_approx(start),
		"The defeat animation starts at Kisume's barrel anchor on the lethal frame")
	await _frames(60)
	check(is_instance_valid(pose) and pose.frame > 0 and pose.global_position.y > start.y and not result.visible,
		"The airborne defeat animation settles to the ground before displaying the result")
	var pose_id := pose.get_instance_id() if is_instance_valid(pose) else 0
	await _wait_until(func(): return not is_instance_id_valid(pose_id), 2.5)
	check(get_first_node_in_group(KisumeScript.DEFEAT_VISUAL_GROUP) == null and not result.visible,
		"The broken barrel pose ends without a pixel burst")
	await _wait_until(func(): return world.has_node(^"BossDialogue"), 0.2)
	var dialogue := world.get_node_or_null(^"BossDialogue/KisumeDialogue")
	check(paused and dialogue != null and not result.visible,
		"Dialogue pauses combat immediately after the defeat pose")
	if dialogue != null:
		var speaker := dialogue.get_node(^"Dialogue/NamePlate/SpeakerName") as Label
		var portrait := dialogue.get_node(^"Kisume") as TextureRect
		var sakuya := dialogue.get_node(^"Sakuya") as TextureRect
		for expected in ["", "琪斯美", "琪斯美", "十六夜咲夜"]:
			await _frames(60)
			check(paused and speaker.text == expected and speaker.get_parent().visible == (expected != ""),
				"Dialogue shows the correct nameplate for " + ("narration" if expected == "" else expected))
			check(portrait.visible and portrait.texture is AtlasTexture and portrait.material is ShaderMaterial,
				"Kisume uses the expressive defeat portrait")
			check(sakuya.visible and (sakuya.modulate == Color.WHITE) == (expected == "十六夜咲夜"),
				"Sakuya stays beside Kisume and lights up for her reply")
			var key := InputEventKey.new()
			key.physical_keycode = KEY_J
			key.pressed = true
			root.push_input(key)
	await _wait_until(func(): return result.visible, 1.0)
	check(not paused and result.visible
		and result.get_node(^"Center/Card/Copy/Title").text == "敌人已击败",
		"Victory appears after the last line")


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
	check(boss.get_node_or_null(^"RedGlow") == null and boss.get_node_or_null(^"WhiteGlow") == null,
		"Kisume removes persistent red/white glow nodes")
	check(get_nodes_in_group(&"muramasa_flash_effects").is_empty(),
		"pre-slam flash has not fired yet during SLAM_RISE")
	check(boss._spikes_container.visible, "action 1 extends spikes around barrel")
	check(boss._spikes_bloom_control != null and boss._spikes_bloom_control.bloom_enabled
		and is_equal_approx(boss._spikes_bloom_control.bloom_strength, 0.1),
		"spikes use BloomControl with bloom_strength = 0.1")
	check(boss._outline != null and boss._outline_material != null and boss._outline.visible
		and boss._outline_material.get_shader_parameter(&"outline_color") == boss.red_outline_color,
		"Kisume keeps persistent unshaded red outline on barrel")
	check(KisumeScript.OUTLINE_SHADER.code.contains("v_modulate")
		and not KisumeScript.OUTLINE_SHADER.code.contains("outline_color.a * COLOR.a"),
		"outline shader uses vertex modulate alpha instead of transparent-pixel COLOR.a")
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
	var slam_flashes := get_nodes_in_group(&"muramasa_flash_effects")
	var has_red_flash := false
	for f in slam_flashes:
		if is_instance_valid(f) and f is MuramasaFlashVfx:
			var fc: Color = f.flash_color
			var cc: Color = f.core_color
			if fc.r > fc.g * 2.0 and fc.r > fc.b * 2.0 and cc.r > cc.g * 2.0 and cc.r > cc.b * 2.0:
				has_red_flash = true
	check(has_red_flash, "SLAM_LOCK fires one-shot red MuramasaFlashVfx before slamming")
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
	check(not trails.is_empty() and is_equal_approx(trails[0].half_width, boss.slam_trail_half_width)
		and boss.slam_trail_half_width >= 44.0,
		"slam fall dash trail is enlarged (half_width >= 44.0)")
	check(red_afterimages > 0, "slam motion spawns red afterimages")

	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SLAM_STUCK, 1.5)
	check(boss.boss_state == KisumeScript.BossState.SLAM_STUCK,
		"missing Sakuya causes Kisume to get stuck on ground")
	check(get_nodes_in_group(&"muramasa_flash_effects").is_empty(),
		"pre-slam red flash finishes and frees before/upon landing")
	check(boss._outline.visible and boss._outline_material.get_shader_parameter(&"outline_color") == boss.red_outline_color,
		"persistent red outline stays active while stuck on ground")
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
	check(rock._outline != null and rock._outline.visible and rock._outline_material != null
		and rock._outline_material.get_shader_parameter(&"outline_color") == rock.erupt_outline_color,
		"erupting debris shows golden outline")

	player.global_position = Vector2(-20.0, 0.0)
	player.hurtbox.is_parrying = true
	player.hurtbox.is_invincible = false
	player.time_arts.energy = 20.0
	var energy_before: float = player.time_arts.energy
	var hp_before := boss.current_hp

	await _frames(3)
	check(is_instance_valid(rock) and rock.rock_state == DebrisRockScript.RockState.REFLECTED,
		"parrying debris puts rock into REFLECTED state")
	check(is_instance_valid(rock) and rock._outline != null and rock._outline.visible
		and rock._outline_material != null
		and rock._outline_material.get_shader_parameter(&"outline_color") == Color(rock.reflected_color.r, rock.reflected_color.g, rock.reflected_color.b, 1.0),
		"reflected debris switches outline to blue")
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
	var impact_vfx_count := 0
	var has_pixels := false
	for fx in get_nodes_in_group(&"pixel_death_effects"):
		if is_instance_valid(fx) and fx is SpritePixelDeathVfx and fx.pixel_count > 0:
			impact_vfx_count += 1
			has_pixels = true
	check(impact_vfx_count >= 1 and has_pixels,
		"debris rock spawns SpritePixelDeathVfx upon free")
	player.hurtbox.is_parrying = false

	# 验证未弹反的碎石在落地/销毁时也会触发像素碎裂特效
	var before_cleanup_vfx := get_nodes_in_group(&"pixel_death_effects").size()
	var erupt_rock := Node2D.new()
	erupt_rock.set_script(DebrisRockScript)
	erupt_rock.direction = 1.0
	erupt_rock.source_boss = boss
	erupt_rock.global_position = Vector2(-60.0, 0.0)
	arena.add_child(erupt_rock)
	await _frames(1)
	erupt_rock._cleanup()
	var after_cleanup_vfx := get_nodes_in_group(&"pixel_death_effects")
	check(after_cleanup_vfx.size() > before_cleanup_vfx
		and after_cleanup_vfx[after_cleanup_vfx.size() - 1] is SpritePixelDeathVfx
		and after_cleanup_vfx[after_cleanup_vfx.size() - 1].pixel_count > 0,
		"erupting debris rock spawns SpritePixelDeathVfx on cleanup")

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

	# 回归测试：Boss 在碎石波生成过程中被释放后，后续碎石不再报错且弹反可安全向上飞走
	var dying_boss := Node2D.new()
	arena.add_child(dying_boss)
	var freed_wave := Node2D.new()
	freed_wave.set_script(DebrisWaveScript)
	freed_wave.direction = 1.0
	freed_wave.source_boss = dying_boss
	freed_wave.origin_x = -120.0
	freed_wave.max_travel_distance = 96.0
	freed_wave.step_distance = 32.0
	freed_wave.step_interval = 0.03
	freed_wave.arena_rect = Rect2(-248.0, -300.0, 496.0, 300.0)
	freed_wave.global_position = Vector2(-88.0, 0.0)
	var freed_rocks: Array[Node2D] = []
	freed_wave.rock_spawned.connect(func(r: Node2D): freed_rocks.append(r))
	arena.add_child(freed_wave)
	dying_boss.free()
	await _frames(4)
	var has_null_source_rock := false
	for r in freed_rocks:
		if is_instance_valid(r) and r.source_boss == null:
			has_null_source_rock = true
			r.on_parried(player)
	await _frames(3)
	check(freed_rocks.size() >= 2 and has_null_source_rock,
		"debris wave clears freed source_boss and allows safe parry reflection")
	_cleanup_kisume(boss)


func _check_debris_dynamic_dr_and_3s_cap() -> void:
	var boss := _spawn_kisume(Vector2(100.0, 0.0))
	boss.set_physics_process(false)
	boss.max_hp = 200
	boss.current_hp = 200
	boss.hurtbox.is_invincible = false
	boss._anim_time = 10.0

	var basic_dmg := int(player.get_node(^"BasicAttack").attack_data.damage)
	var cap := boss.debris_window_damage_cap()
	check(is_equal_approx(boss.debris_dr_window, 3.0) and cap == basic_dmg * 2,
		"debris DR window defaults to 3.0s and cap equals 2x basic attack (%d)" % cap)

	var hit_signals := [0]
	boss.hit_received.connect(func(_d: AttackData, _a: Node2D): hit_signals[0] += 1)

	var per_hit_losses: Array[int] = []
	var start_hp := boss.current_hp
	var capped_vfx_ok := false
	for i in range(10):
		boss._anim_time += 0.12
		var hp_before := boss.current_hp
		var hits_before: int = hit_signals[0]
		var fx_before := get_nodes_in_group(&"pixel_death_effects").size()
		var shatter_before := 0
		for child in arena.get_children():
			if child is CPUParticles2D:
				shatter_before += 1

		var rock := Node2D.new()
		rock.set_script(DebrisRockScript)
		rock.direction = -1.0
		rock.source_boss = boss
		rock.reflected_damage = boss.debris_reflected_damage
		rock.global_position = boss.global_position + Vector2(-10.0, -24.0)
		arena.add_child(rock)
		rock.on_parried(player)
		rock._impact_boss(boss.hurtbox.global_position)

		var loss := hp_before - boss.current_hp
		per_hit_losses.append(loss)
		if i == 9:
			var flash_mat := boss._sprite.material as ShaderMaterial
			var flash_amt: float = float(flash_mat.get_shader_parameter(&"flash_amount")) if flash_mat != null else 0.0
			var fx_after := get_nodes_in_group(&"pixel_death_effects").size()
			var shatter_after := 0
			for child in arena.get_children():
				if child is CPUParticles2D:
					shatter_after += 1
			capped_vfx_ok = (loss == 0 and hit_signals[0] == hits_before + 1
				and flash_amt > 0.5 and fx_after > fx_before and shatter_after > shatter_before)

	var total_loss := start_hp - boss.current_hp
	check(per_hit_losses[0] == boss.debris_reflected_damage,
		"first reflected debris deals full damage (%d)" % per_hit_losses[0])
	check(per_hit_losses[1] < per_hit_losses[0] and per_hit_losses[1] > 0,
		"second reflected debris suffers dynamic DR (%d < %d)" % [per_hit_losses[1], per_hit_losses[0]])
	check(total_loss <= cap and total_loss == cap,
		"10 rapid reflected debris within 3s strictly capped at %d (got %d: %s)" % [cap, total_loss, str(per_hit_losses)])
	check(capped_vfx_ok,
		"0-damage capped debris still triggers Boss hit flash, hit_received, shatter burst, and pixel VFX")

	# 碎石减伤达到上限时，玩家正常普攻不受影响
	var hp_pre_basic := boss.current_hp
	var basic_hit := AttackData.new()
	basic_hit.damage = basic_dmg
	boss.hurtbox.receive_hit(basic_hit, player, boss.hurtbox.global_position, Vector2.RIGHT)
	check(boss.current_hp == hp_pre_basic - basic_dmg,
		"normal player attack still deals full %d damage when debris cap is saturated" % basic_dmg)

	# 超过 3s 窗口后恢复；且即便在 STAGGERED (1.5x) 状态下依然严格不超过 2 倍普攻上限
	boss._anim_time += 3.05
	boss.state = EnemyBase.State.STAGGERED
	boss.stagger_time_left = 2.0
	var stagger_start_hp := boss.current_hp
	for _j in range(8):
		boss._anim_time += 0.1
		var rock := Node2D.new()
		rock.set_script(DebrisRockScript)
		rock.direction = -1.0
		rock.source_boss = boss
		rock.reflected_damage = boss.debris_reflected_damage
		rock.global_position = boss.global_position + Vector2(-10.0, -24.0)
		arena.add_child(rock)
		rock.on_parried(player)
		rock._impact_boss(boss.hurtbox.global_position)
	var stagger_loss := stagger_start_hp - boss.current_hp
	check(stagger_loss <= cap and stagger_loss > 0,
		"staggered Boss still strictly obeys 3s debris cap <= %d (got %d)" % [cap, stagger_loss])

	# 再过 3.05s 且恢复常态后，单颗碎石恢复满额伤害
	boss.state = EnemyBase.State.IDLE
	boss._anim_time += 3.05
	var hp_after_reset := boss.current_hp
	var fresh_rock := Node2D.new()
	fresh_rock.set_script(DebrisRockScript)
	fresh_rock.direction = -1.0
	fresh_rock.source_boss = boss
	fresh_rock.reflected_damage = boss.debris_reflected_damage
	fresh_rock.global_position = boss.global_position + Vector2(-10.0, -24.0)
	arena.add_child(fresh_rock)
	fresh_rock.on_parried(player)
	fresh_rock._impact_boss(boss.hurtbox.global_position)
	check(boss.current_hp == hp_after_reset - boss.debris_reflected_damage,
		"reflected debris recovers full %d damage after 3s window expires" % boss.debris_reflected_damage)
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
	var cam := Camera2D.new()
	arena.add_child(cam)
	cam.make_current()
	var juice := root.get_node("Juice")
	juice.reset_feedback()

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
	check(boss.get_node_or_null(^"WhiteGlow") == null, "action 2 has no white glow node")
	check(boss._outline.visible and boss._outline_material.get_shader_parameter(&"outline_color") == boss.red_outline_color,
		"action 2 windup keeps persistent red outline on barrel")

	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ROLL_ACTIVE, 1.0)
	check(boss.boss_state == KisumeScript.BossState.ROLL_ACTIVE, "action 2 enters ROLL_ACTIVE")
	check(boss._outline.visible and boss._outline_material.get_shader_parameter(&"outline_color") == boss.red_outline_color,
		"rolling active phase keeps persistent red outline on barrel")
	check(boss._sprite.hframes == 12 and boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX,
		"action 2 uses 12-frame barrel_roll.png spritesheet")
	check(boss._outline_material.get_shader_parameter(&"hframes") == 12,
		"outline shader syncs 12-frame rolling spritesheet")
	check(boss._roll_dir_x > 0.0, "action 2 rolls right matching Sakuya facing")

	var speed_start := boss._roll_current_speed
	var rumble_active_frames := 0
	var rumble_strength_ok := true
	var rumble_vertical_ok := true
	var stone_particles_emitting := false
	for _r in range(18):
		await physics_frame
		if boss.boss_state == KisumeScript.BossState.ROLL_ACTIVE and boss.is_on_floor():
			if juice.shake_remaining > 0.0:
				rumble_active_frames += 1
				var strength: float = float(juice.get("_shake_strength"))
				var axis: Vector2 = juice.shake_axis()
				if strength > boss.roll_rumble_shake_intensity + 0.05:
					rumble_strength_ok = false
				if absf(axis.x) > 0.01 or absf(axis.y) < 0.99 or absf(cam.offset.x) > 0.01:
					rumble_vertical_ok = false
			if is_instance_valid(boss._roll_arena_particles) and boss._roll_arena_particles.emitting \
					and is_instance_valid(boss._roll_barrel_particles) and boss._roll_barrel_particles.emitting:
				stone_particles_emitting = true
	var speed_mid := boss._roll_current_speed
	check(speed_mid > speed_start and speed_mid <= boss.roll_max_speed,
		"action 2 accelerates nonlinearly from roll_start_speed toward roll_max_speed (%.1f -> %.1f)" % [speed_start, speed_mid])
	check(rumble_active_frames >= 14 and rumble_strength_ok and rumble_vertical_ok
		and boss.roll_rumble_shake_intensity <= 0.65 and boss.roll_rumble_shake_freq_scale <= 0.6,
		"rolling on floor produces gentle low-frequency vertical screen shake (frames=%d/18, strength=%.2f, freq=%.2f)" % [
			rumble_active_frames, boss.roll_rumble_shake_intensity, boss.roll_rumble_shake_freq_scale
		])
	check(stone_particles_emitting and is_instance_valid(boss._roll_arena_particles)
		and boss._roll_arena_particles.emission_shape == CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		and boss._roll_arena_particles.color_initial_ramp != null
		and boss._roll_arena_particles.color_initial_ramp.get_color(0).is_equal_approx(Color("#404839")),
		"rolling on floor emits #404839 stone-colored particles across arena ground and barrel")

	# 等待撞击右侧墙体向上弹起，并在另一侧（左侧）刷怪
	await _wait_until(func(): return boss._roll_bounces >= 1, 2.5)
	var wall_shake_strength: float = float(juice.get("_shake_strength"))
	var wall_shake_axis: Vector2 = juice.shake_axis()
	var wall_shake_sources: int = juice.active_shake_count()
	check(boss._roll_bounces >= 1 and boss._roll_dir_x < 0.0,
		"action 2 bounces off right wall and reverses horizontal direction")
	check(boss.boss_state == KisumeScript.BossState.ROLL_WALL_BOUNCE and boss.velocity.y < 0.0,
		"first wall bounce launches barrel upward into ROLL_WALL_BOUNCE")
	check(juice.shake_remaining > 0.0 and wall_shake_strength >= 5.0
		and absf(wall_shake_axis.x) > 0.99 and absf(wall_shake_axis.y) < 0.01
		and wall_shake_sources >= 2,
		"wall impact triggers medium horizontal screen shake stacking over rolling rumble (strength=%.2f, axis=%s, sources=%d)" % [wall_shake_strength, str(wall_shake_axis), wall_shake_sources])
	check(is_instance_valid(boss._roll_arena_particles) and not boss._roll_arena_particles.emitting,
		"rolling ground particles pause emitting while airborne in ROLL_WALL_BOUNCE")
	check(spawned_minions.size() == 1, "wall bounce spawns 1 random minion")
	if spawned_minions.size() == 1:
		var m := spawned_minions[0] as Node2D
		var cam_top := boss._camera_top_y()
		var expected_sky_limit := minf(cam_top, boss._arena_rect.position.y)
		check(m.global_position.x < 0.0,
			"bouncing off right wall spawns minion on the opposite (left) side")
		check(m.global_position.y < expected_sky_limit,
			"wall bounce minion spawns above camera top and arena ceiling (y=%.1f < %.1f)" % [m.global_position.y, expected_sky_limit])
		check(m is CharacterBody2D and (m.collision_mask & 1) == 0,
			"sky-dropped minion initially disables terrain collision to pass through ceiling")
		check("kind" in m and (int(m.kind) == 0 or int(m.kind) == 1),
			"Phase 1 roll bounce spawns sword skeleton (0) or shield skeleton (1)")

	# 等待落地触发微小二次弹起，再落地继续滚动
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ROLL_WALL_BOUNCE and boss._roll_bounce_stage == 1, 2.0)
	check(boss._roll_bounce_stage == 1 and boss.velocity.y < 0.0 and absf(boss.velocity.y) < boss.roll_bounce_up_speed * 0.5,
		"landing from first wall bounce triggers a tiny secondary bounce")
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ROLL_ACTIVE, 1.5)
	check(boss.boss_state == KisumeScript.BossState.ROLL_ACTIVE,
		"after secondary mini-bounce lands, barrel resumes accelerating roll")

	# 把玩家移到继续滚动路径上并开启弹反
	for minion in spawned_minions:
		if is_instance_valid(minion):
			minion.queue_free()
	await process_frame
	player.global_position = Vector2(boss.global_position.x + boss._roll_dir_x * 56.0, 0.0)
	player.hurtbox.is_parrying = true
	player.hurtbox.is_invincible = false
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.STUNNED, 1.5)
	check(boss.boss_state == KisumeScript.BossState.STUNNED and boss.state == EnemyBase.State.STAGGERED,
		"perfect parry stuns rolling Kisume")
	check(boss._outline.visible and boss._outline_material.get_shader_parameter(&"outline_color") == boss.red_outline_color,
		"persistent red outline stays visible when stunned")
	check(absf(boss.stagger_time_left - 1.0) < 0.12, "parry stun lasts 1.0 second")
	check(is_instance_valid(boss._roll_arena_particles) and not boss._roll_arena_particles.emitting,
		"rolling ground particles stop emitting when stunned")

	player.hurtbox.is_parrying = false
	_cleanup_kisume(boss)
	juice.reset_feedback()
	cam.queue_free()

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


func _check_phase2_heart_pickups() -> void:
	for old_h in get_nodes_in_group(&"heart_pickups"):
		if is_instance_valid(old_h):
			old_h.queue_free()
	await process_frame

	var boss := _spawn_kisume(Vector2(0.0, 0.0))
	player.global_position = Vector2(-180.0, 0.0)
	player.life_count = 50
	player.lives_left = 50
	player.hurtbox.clear_invincibility()

	boss._enter_phase_two()
	await _frames(2)
	var hearts := get_nodes_in_group(&"heart_pickups")
	check(hearts.size() == 2, "Phase 2 transition pops out 2 heart pickups (count=%d)" % hearts.size())
	if hearts.size() != 2:
		_cleanup_kisume(boss)
		return
	var h1 := hearts[0] as CharacterBody2D
	var h2 := hearts[1] as CharacterBody2D
	var h1_sprite := h1.get_node_or_null(^"Sprite") as Sprite2D
	check(h1_sprite != null and h1_sprite.hframes == 6 and h1_sprite.texture != null
		and h1_sprite.texture.resource_path.ends_with("heart_object.png"),
		"heart pickup uses 6-frame horizontal heart_object.png spritesheet")

	# 等待红心落到地面并超过 pickup_delay
	await _wait_until(func(): return is_instance_valid(h1) and h1.is_on_floor() and h1._age >= h1.pickup_delay, 2.0)

	# 满血触碰不吸收红心
	player.global_position = h1.global_position
	await _frames(4)
	check(is_instance_valid(h1) and player.lives_left == player.life_count,
		"touching heart pickup at full HP does NOT absorb the heart")

	# 未满血触碰回复 1 血量，吸收红心，播放 heart_pickup 音效，并在碰撞箱区域生成竖向细长亮红光粒子
	var sfx := root.get_node_or_null("Sfx")
	var heart_sfx_events: Array[StringName] = []
	var sfx_listener := func(id: StringName, _pitch: float, _vol: float) -> void:
		if id == &"heart_pickup":
			heart_sfx_events.append(id)
	if sfx != null:
		sfx.reset_cooldowns()
		sfx.sfx_played.connect(sfx_listener)
	player.lives_left = player.life_count - 2
	await _frames(4)
	if sfx != null:
		sfx.sfx_played.disconnect(sfx_listener)
	check(not is_instance_valid(h1) and player.lives_left == player.life_count - 1,
		"touching heart pickup below full HP heals 1 life and consumes the heart (lives=%d/%d)" % [player.lives_left, player.life_count])
	check(heart_sfx_events.size() == 1, "picking up heart plays heart_pickup SFX once")

	var heal_fx := get_nodes_in_group(&"heart_heal_particles")
	check(not heal_fx.is_empty(), "picking up heart spawns red glow heal particles")
	if not heal_fx.is_empty():
		var p := heal_fx[heal_fx.size() - 1] as CPUParticles2D
		check(p != null
			and p.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR
			and p.texture != null and p.texture.get_width() < p.texture.get_height()
			and p.texture.get_height() == 64
			and p.gravity == Vector2.ZERO
			and is_zero_approx(p.initial_velocity_max)
			and p.emission_shape == CPUParticles2D.EMISSION_SHAPE_RECTANGLE,
			"heal particles are non-pixel (LINEAR), slender vertical (24x64), zero-gravity, stationary, and emitted across player box")

	# 拾取第 2 颗红心回复至满血
	await _wait_until(func(): return is_instance_valid(h2) and h2.is_on_floor() and h2._age >= h2.pickup_delay, 2.0)
	player.global_position = h2.global_position
	await _frames(4)
	check(not is_instance_valid(h2) and player.lives_left == player.life_count,
		"picking up second heart heals back to full HP (lives=%d/%d)" % [player.lives_left, player.life_count])

	for fx in get_nodes_in_group(&"heart_heal_particles"):
		if is_instance_valid(fx):
			fx.queue_free()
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
	check(boss.get_node_or_null(^"WhiteGlow") == null
		and boss._outline.visible and boss._outline_material.get_shader_parameter(&"outline_color") == boss.red_outline_color,
		"action 3 windup keeps persistent red outline without white glow")
	var wave_ok := false
	if spawned.size() == 2:
		var xs := [spawned[0].global_position.x, spawned[1].global_position.x]
		xs.sort()
		wave_ok = xs[0] < 0.0 and xs[1] > 0.0 \
			and spawned[0].global_position.y < boss._arena_rect.position.y \
			and spawned[1].global_position.y < boss._arena_rect.position.y \
			and "kind" in spawned[0] and int(spawned[0].kind) == 0 \
			and "kind" in spawned[1] and int(spawned[1].kind) == 0
	elif spawned.size() == 1:
		wave_ok = spawned[0].global_position.y < boss._arena_rect.position.y \
			and "_anchor" in spawned[0] and "phase" in spawned[0]
	check(wave_ok, "action 3 spawns either 2 sword skeletons from both sides above ceiling OR 1 ancient sword from above (count=%d)" % spawned.size())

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

	# 清除杂兵后，在下一帧弹射路径上接触判定，避开贴壁或入地干扰。
	for minion in spawned:
		if is_instance_valid(minion):
			minion.queue_free()
	await process_frame
	boss.global_position = Vector2(-40.0, -80.0)
	player.global_position = boss.global_position + boss._ricochet_dir * 24.0
	player.hurtbox.is_parrying = true
	player.hurtbox.is_invincible = false
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.STUNNED, 0.25)
	check(boss.boss_state == KisumeScript.BossState.STUNNED and boss.state == EnemyBase.State.STAGGERED,
		"perfect parry stuns ricocheting Kisume")
	check(boss.get_node_or_null(^"WhiteGlow") == null
		and boss._outline.visible and boss._outline_material.get_shader_parameter(&"outline_color") == boss.red_outline_color,
		"persistent red outline remains after parrying action 3")
	player.hurtbox.is_parrying = false
	_cleanup_kisume(boss)


func _check_phase2_zigzag_dash() -> void:
	# 放置在靠近右端的位置 (x = 120)，验证会优先飞向更近的右端上方
	var boss := _spawn_kisume(Vector2(120.0, 0.0))
	boss.boss_phase = 2
	boss.action_cooldown = 10.0
	player.global_position = Vector2(0.0, 0.0)
	boss._start_action(KisumeScript.ActionKind.ZIGZAG_DASH)

	check(boss.boss_state == KisumeScript.BossState.ZIGZAG_POSITION and boss._zigzag_dir_x < 0.0,
		"zigzag dash flies to closer right end top and sets leftward direction")
	check(boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX and boss.zigzag_dash_speed >= 1800.0,
		"zigzag dash uses barrel_roll sprite from preparation and has high dash speed (%.0f)" % boss.zigzag_dash_speed)

	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ZIGZAG_WARN, 2.0)
	check(boss.boss_state == KisumeScript.BossState.ZIGZAG_WARN
		and is_equal_approx(boss.zigzag_warn_duration, 1.2)
		and is_equal_approx(boss._state_time, 1.2),
		"zigzag dash enters ZIGZAG_WARN and holds for 1.2s")

	# 刚进入蓄力预警时，预警线从 Boss 处开始射出，尚未到达终点
	var initial_revealed: float = boss._zigzag_revealed_length
	var warn_frame_0: int = boss._sprite.frame
	var t0_flow: float = float(boss._zigzag_trail_material.get_shader_parameter(&"effect_time"))
	var warn_frames := 6
	await _frames(warn_frames)
	var mid_revealed: float = boss._zigzag_revealed_length
	var t1_flow: float = float(boss._zigzag_trail_material.get_shader_parameter(&"effect_time"))
	check(boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX and boss._sprite.frame == warn_frame_0,
		"zigzag preparation holds a single barrel_roll frame (%d)" % warn_frame_0)
	check(initial_revealed < 1.0 and mid_revealed > 50.0 and mid_revealed < boss._zigzag_total_length * 0.9,
		"zigzag warning trail shoots out progressively from Boss (%.1f -> %.1f / %.1f px)" % [initial_revealed, mid_revealed, boss._zigzag_total_length])

	var warn_lines := get_nodes_in_group(&"kisume_warning_lines")
	var line_root: Node2D = warn_lines[0] if not warn_lines.is_empty() else null
	var trail_mesh: MeshInstance2D = boss._zigzag_trail_mesh
	var trail_mat: ShaderMaterial = boss._zigzag_trail_material
	var trail_ok := line_root != null \
		and trail_mesh != null \
		and trail_mat != null \
		and trail_mat.shader == KisumeScript.ZIGZAG_WARNING_TRAIL_SHADER \
		and boss.zigzag_warning_half_width <= 10.0 \
		and is_equal_approx(float(trail_mat.get_shader_parameter(&"trail_opacity")), boss.zigzag_warning_opacity) \
		and float(trail_mat.get_shader_parameter(&"flow_speed")) > 0.0 \
		and t1_flow > t0_flow
	var below_boss := line_root != null and not line_root.z_as_relative and line_root.z_index < boss.z_index
	check(warn_lines.size() == 1 and trail_ok and below_boss,
		"zigzag warning uses narrow animated flowing Trail below Boss (hw=%.1f, z=%d < %d)" % [boss.zigzag_warning_half_width, line_root.z_index if line_root else 99, boss.z_index])

	# 验证 MEAC 白色光点覆盖所有锐角拐角与尾端终点，并随预警线延长逐个点亮
	var expected_corners: int = boss._zigzag_waypoints.size() - 1
	var mid_visible_corners := 0
	var corner_tex_ok := boss._zigzag_corner_points.size() == expected_corners and expected_corners >= 11 \
		and line_root.get_node_or_null(^"EndLightPoint") != null
	for corner in boss._zigzag_corner_points:
		if corner.visible:
			mid_visible_corners += 1
		if corner.get_child_count() < 3:
			corner_tex_ok = false
	check(corner_tex_ok and mid_visible_corners < expected_corners,
		"MEAC white light points cover all %d corners+endpoint and reveal progressively (%d lit mid-extend)" % [expected_corners, mid_visible_corners])

	var b: Dictionary = boss._zigzag_bounds()
	var floor_y: float = float(b["floor_y"])
	var floor_bounces := 0
	var strict_slope := true
	for i in range(boss._zigzag_waypoints.size() - 1):
		var d := boss._zigzag_waypoints[i + 1] - boss._zigzag_waypoints[i]
		if absf(d.x) <= 0.01 or not is_equal_approx(absf(d.y / d.x), boss._zigzag_active_slope):
			strict_slope = false
	for i in range(1, boss._zigzag_waypoints.size()):
		if absf(boss._zigzag_waypoints[i].y - floor_y) < 1.0:
			floor_bounces += 1
	check(strict_slope and floor_bounces >= 6 and boss.zigzag_slope >= 5.2,
		"zigzag path has strict |slope|=%.2f and %d >= 6 floor bounces" % [boss._zigzag_active_slope, floor_bounces])

	# 验证实景 Boss 场宽 (582px x 272.66px) 下默认斜率也能触发至少 6 次底部反弹
	var real_pts: PackedVector2Array = boss._build_zigzag_waypoints(Vector2(-291.0, -262.0), 291.0, 1.0, -262.0, 10.664)
	var real_floor_bounces := 0
	for i in range(1, real_pts.size()):
		if absf(real_pts[i].y - 10.664) < 1.0:
			real_floor_bounces += 1
	check(is_equal_approx(boss._zigzag_active_slope, boss.zigzag_slope) and real_floor_bounces >= 6,
		"default zigzag_slope=%.1f achieves %d >= 6 floor bounces in boss_test arena" % [boss.zigzag_slope, real_floor_bounces])
	# 恢复当前测试场地的有效斜率与累计长度供后续断言使用
	boss._zigzag_waypoints = boss._build_zigzag_waypoints(boss._zigzag_target_pos, float(b["min_x"]), boss._zigzag_dir_x, float(b["ceiling_y"]), floor_y)
	boss._recompute_zigzag_lengths()

	# 等待预警线延长到终点，再等待金色闪光与冲刺开始
	var saw_full_extend := false
	var saw_gold_flash := false
	for _i in range(Engine.physics_ticks_per_second * 2):
		if not saw_full_extend and boss.boss_state == KisumeScript.BossState.ZIGZAG_WARN \
				and is_equal_approx(boss._zigzag_revealed_length, boss._zigzag_total_length):
			var all_corners_lit := true
			for corner in boss._zigzag_corner_points:
				if not corner.visible:
					all_corners_lit = false
					break
			if all_corners_lit:
				saw_full_extend = true
		if not saw_gold_flash:
			for f in get_nodes_in_group(&"muramasa_flash_effects"):
				if f.flash_color.r > 0.85 and f.flash_color.g > 0.6 and f.flash_color.b < 0.35:
					saw_gold_flash = true
					break
		if boss.boss_state == KisumeScript.BossState.ZIGZAG_DASH:
			break
		await physics_frame
		warn_frames += 1
	var warn_elapsed := float(warn_frames) / Engine.physics_ticks_per_second
	check(saw_full_extend, "zigzag warning trail reaches full endpoint and lights all corner light points before dash")
	check(saw_gold_flash, "golden MuramasaFlashVfx fires right before zigzag dash starts")
	check(boss.boss_state == KisumeScript.BossState.ZIGZAG_DASH
		and absf(warn_elapsed - 1.2) <= 2.0 / Engine.physics_ticks_per_second,
		"zigzag dash starts after ~1.2s warning hold (%.2fs)" % warn_elapsed)
	check(boss._contact_hitbox.attack_data != null and boss._contact_hitbox.attack_data.is_parryable,
		"zigzag dash contact hitbox is parryable")

	# 冲刺期间验证持续滚筒动画、贴线前进、拐角闪光掩盖及已过拐角光点消失
	var dash_frames_seen: Dictionary = {}
	var saw_corner_flash := false
	var corner_flash_toned_down := false
	var saw_passed_corner_hidden := false
	dash_frames_seen[boss._sprite.frame] = true
	for _f in range(25):
		await physics_frame
		if boss.boss_state != KisumeScript.BossState.ZIGZAG_DASH:
			break
		dash_frames_seen[boss._sprite.frame] = true
		var corner_flashes := get_nodes_in_group(&"kisume_corner_flashes")
		if not corner_flashes.is_empty():
			saw_corner_flash = true
			var cf: MuramasaFlashVfx = corner_flashes[0] as MuramasaFlashVfx
			if cf != null and cf._shader_material != null:
				var aura_r: float = float(cf._shader_material.get_shader_parameter(&"aura_radius"))
				var inten: float = float(cf._shader_material.get_shader_parameter(&"intensity"))
				if cf.peak_circle_radius <= 5.5 and cf.bloom_alpha <= 0.25 and aura_r < 30.0 and inten < 0.75:
					corner_flash_toned_down = true
		if boss._zigzag_seg_index >= 1 and not boss._zigzag_corner_points.is_empty():
			if not boss._zigzag_corner_points[0].visible:
				saw_passed_corner_hidden = true
	check(boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX and dash_frames_seen.size() >= 3,
		"zigzag dash rolls barrel_roll frames continuously (%d distinct frames)" % dash_frames_seen.size())
	check(saw_corner_flash and corner_flash_toned_down and saw_passed_corner_hidden,
		"zigzag dash spawns toned-down corner flash at acute bounce and hides passed corner light points")

	if boss.boss_state == KisumeScript.BossState.ZIGZAG_DASH:
		var seg_idx := mini(boss._zigzag_seg_index, boss._zigzag_waypoints.size() - 2)
		var closest := Geometry2D.get_closest_point_to_segment(
			boss.global_position,
			boss._zigzag_waypoints[seg_idx],
			boss._zigzag_waypoints[seg_idx + 1]
		)
		var on_track := boss.global_position.distance_to(closest) < 0.5
		var expected_end := boss._zigzag_waypoints[boss._zigzag_waypoints.size() - 1] + KisumeScript.BARREL_VISUAL_OFFSET
		var trimmed_behind := boss._zigzag_visible_start_world.distance_to(boss.global_position + KisumeScript.BARREL_VISUAL_OFFSET) < 1.0
		var ahead_kept := boss._zigzag_visible_end_world.distance_to(expected_end) < 1.0
		check(on_track and trimmed_behind and ahead_kept,
			"zigzag dash stays strictly on warning trail and erases trail only behind Boss")

	# 等待第一趟抵达左端并切换到第二趟反向重复攻击
	await _wait_until(func(): return boss._zigzag_pass == 1 and boss.boss_state == KisumeScript.BossState.ZIGZAG_POSITION, 3.0)
	check(boss._zigzag_pass == 1 and boss._zigzag_dir_x > 0.0,
		"zigzag pass 2 repositions at opposite end with reversed direction")

	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ZIGZAG_WARN, 2.0)
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ZIGZAG_DASH, 2.0)
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.IDLE, 3.5)
	await _frames(2)
	check(boss.boss_state == KisumeScript.BossState.IDLE
		and boss._sprite.texture == KisumeScript.BARREL_TEX
		and get_nodes_in_group(&"kisume_warning_lines").is_empty(),
		"zigzag dash returns to IDLE, restores barrel sprite, and clears warning lines after 2 passes")

	# 额外验证：完美弹反直接打断折线冲刺并使 Boss 进入常规眩晕状态
	boss.action_cooldown = 10.0
	boss._start_action(KisumeScript.ActionKind.ZIGZAG_DASH)
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.ZIGZAG_DASH, 3.5)
	player.hurtbox.is_parrying = true
	player.hurtbox.is_invincible = false
	var first_floor_wp: Vector2 = boss._zigzag_waypoints[1]
	player.global_position = Vector2(first_floor_wp.x, 0.0)
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.STUNNED, 1.5)
	await _frames(2)
	check(boss.boss_state == KisumeScript.BossState.STUNNED
		and boss.state == EnemyBase.State.STAGGERED
		and boss._sprite.texture == KisumeScript.BARREL_TEX
		and get_nodes_in_group(&"kisume_warning_lines").is_empty(),
		"perfect parry interrupts zigzag dash, clears warning trail, and stuns Kisume (state=%d, lines=%d)" % [boss.boss_state, get_nodes_in_group(&"kisume_warning_lines").size()])
	player.hurtbox.is_parrying = false
	_cleanup_kisume(boss)


func _check_phase2_spiral_wisp() -> void:
	var boss := _spawn_kisume(Vector2(-120.0, 0.0))
	boss.boss_phase = 2
	boss.action_cooldown = 10.0
	player.global_position = Vector2(0.0, 0.0)
	boss._start_action(KisumeScript.ActionKind.SPIRAL_WISP)

	check(boss.boss_state == KisumeScript.BossState.SPIRAL_POSITION
		and boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX
		and is_equal_approx(boss.spiral_turns, 3.0),
		"spiral wisp flies to top-center using barrel_roll sprite for 3-turn spiral")

	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SPIRAL_ORBIT, 2.5)
	check(boss.boss_state == KisumeScript.BossState.SPIRAL_ORBIT
		and boss.global_position.distance_to(boss._spiral_start_pos) < 4.0,
		"spiral wisp begins 3-turn inward orbit from arena top-center")

	# 螺旋阶段应持续滚动并每隔一定距离生成无碰撞体积的青色红描边鬼火
	var orbit_frames_seen: Dictionary = {}
	for _f in range(30):
		await physics_frame
		if boss.boss_state == KisumeScript.BossState.SPIRAL_ORBIT:
			orbit_frames_seen[boss._sprite.frame] = true
	var mid_wisps := get_nodes_in_group(&"kisume_spiral_wisps")
	var valid_charging_wisps := mid_wisps.size() >= 3
	for w in mid_wisps:
		if not (w is KisumeWispBullet) or (w is EnemyBase) or w.has_active_collision():
			valid_charging_wisps = false
		if w._flame_material == null \
				or not bool(w._flame_material.get_shader_parameter(&"use_dark_cyan")) \
				or bool(w._flame_material.get_shader_parameter(&"outline_enabled")):
			valid_charging_wisps = false
	check(boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX and orbit_frames_seen.size() >= 4,
		"spiral orbit continuously rolls barrel_roll frames (%d distinct)" % orbit_frames_seen.size())
	check(valid_charging_wisps,
		"spiral spawns distinct cyan wisps with NO collision and NO red outline while charging (%d spawned mid-orbit)" % mid_wisps.size())

	# 等待 3 圈螺线结束到达场地中央进入 1.2s 蓄力
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SPIRAL_CHARGE, 3.5)
	check(boss.boss_state == KisumeScript.BossState.SPIRAL_CHARGE
		and boss.global_position.distance_to(boss._spiral_center) < 4.0
		and is_equal_approx(boss.spiral_charge_duration, 1.2),
		"spiral reaches arena center and enters 1.2s SPIRAL_CHARGE")

	var charge_frame_0: int = boss._sprite.frame
	var total_spawned: int = get_nodes_in_group(&"kisume_spiral_wisps").size()
	var saw_tremble := false
	var charge_frames := 10
	for _f in range(charge_frames):
		await physics_frame
		if absf(boss._sprite.position.x - KisumeScript.BARREL_VISUAL_OFFSET.x) > 0.2:
			saw_tremble = true
	check(boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX and boss._sprite.frame == charge_frame_0 and saw_tremble,
		"spiral charge freezes barrel_roll on frame %d while trembling horizontally" % charge_frame_0)
	check(total_spawned >= 12,
		"3-turn spiral spawned %d cyan wisps around arena" % total_spawned)

	# 等待 1.2s 蓄力结束 -> 红闪 -> 所有鬼火加速飞出（不可弹反）-> 进入 SPIRAL_WAIT
	for _f in range(Engine.physics_ticks_per_second * 2):
		if boss.boss_state == KisumeScript.BossState.SPIRAL_WAIT:
			break
		await physics_frame
		charge_frames += 1
	var charge_elapsed := float(charge_frames) / Engine.physics_ticks_per_second
	var saw_red_flash := false
	for f in get_nodes_in_group(&"muramasa_flash_effects"):
		if f.flash_color.r > 0.85 and f.flash_color.g < 0.35 and f.flash_color.b < 0.35:
			saw_red_flash = true
			break
	check(boss.boss_state == KisumeScript.BossState.SPIRAL_WAIT
		and absf(charge_elapsed - 1.2) <= 2.0 / Engine.physics_ticks_per_second,
		"spiral charge enters SPIRAL_WAIT after ~1.2s (%.2fs)" % charge_elapsed)
	check(saw_red_flash, "spiral charge fires a red MuramasaFlashVfx before releasing the wisps")

	# 验证所有鬼火同时发射、开启不可弹反碰撞、且有从低速平滑加速到中等速度上限的过程
	var launched_wisps := get_nodes_in_group(&"kisume_spiral_wisps")
	var sample_wisp: KisumeWispBullet = launched_wisps[0] as KisumeWispBullet if not launched_wisps.is_empty() else null
	var all_launched_unparryable := not launched_wisps.is_empty()
	for w in launched_wisps:
		var wb := w as KisumeWispBullet
		if wb == null or wb.wisp_state != KisumeWispBullet.WispState.LAUNCHED \
				or not wb.has_active_collision() \
				or wb._flame_material == null \
				or not bool(wb._flame_material.get_shader_parameter(&"outline_enabled")) \
				or wb._hitbox.attack_data == null or wb._hitbox.attack_data.is_parryable:
			all_launched_unparryable = false
	check(all_launched_unparryable,
		"all %d spiral wisps launch together with red outline and active unparryable hitboxes" % launched_wisps.size())

	# 验证 Boss 螺旋鬼火与鬼火怪物共享 ruin_hazard.tscn 中的 Contact/WispHitbox 焰心碰撞箱配置
	var wisp_hazard := KisumeScript.RUIN_HAZARD_SCENE.instantiate()
	wisp_hazard.kind = 1 # Kind.WISP
	wisp_hazard.prepare_variant()
	wisp_hazard.prepare_variant() # 验证重复调用幂等
	var hazard_contact_shape: CollisionShape2D = wisp_hazard.get_node("Contact/CollisionShape2D")
	var hazard_offset: Vector2 = wisp_hazard.get_node("Contact").position - wisp_hazard.get_node("Sprite").position
	var cfg: Dictionary = wisp_hazard.get_wisp_hitbox_config(true)
	check(is_instance_valid(sample_wisp)
		and sample_wisp._hit_shape.position.is_equal_approx(cfg["offset"])
		and hazard_offset.is_equal_approx(cfg["offset"])
		and hazard_offset.y > 5.0
		and sample_wisp._hit_shape.shape.get_class() == hazard_contact_shape.shape.get_class()
		and (sample_wisp._hit_shape.shape as RectangleShape2D).size.is_equal_approx((hazard_contact_shape.shape as RectangleShape2D).size),
		"Boss spiral wisp and RuinHazard WISP share identical WispHitbox aligned to flame core (offset=%s, size=%s)" % [
			str(hazard_offset), str((hazard_contact_shape.shape as RectangleShape2D).size)
		])
	wisp_hazard.free()

	var speed_early: float = sample_wisp.current_speed if is_instance_valid(sample_wisp) else -1.0
	await _frames(15)
	var speed_mid: float = sample_wisp.current_speed if is_instance_valid(sample_wisp) else -1.0
	await _frames(35)
	var speed_capped: float = sample_wisp.current_speed if is_instance_valid(sample_wisp) else -1.0
	check(speed_early >= 0.0 and speed_early < boss.spiral_wisp_max_speed * 0.5
		and speed_mid > speed_early + 40.0
		and is_equal_approx(speed_capped, boss.spiral_wisp_max_speed),
		"spiral wisps accelerate smoothly toward medium speed cap (%.1f -> %.1f -> %.1f)" % [speed_early, speed_mid, speed_capped])

	# 等待发射后约 1.2s 返回自由态 IDLE 并恢复默认木桶贴图
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.IDLE, 2.0)
	check(boss.boss_state == KisumeScript.BossState.IDLE and boss._sprite.texture == KisumeScript.BARREL_TEX,
		"spiral wisp returns to IDLE and restores barrel sprite ~1.2s after launch")
	_cleanup_kisume(boss)


func _check_phase2_swoop_combo() -> void:
	# 场景 1：完整 3 连冲（第 1、3 次按真实 0.20s 人类反应时间按下弹反 -> 次数=2 且第 3 次弹反成功 -> 进入僵直）
	var boss := _spawn_kisume(Vector2(0.0, 0.0))
	boss.boss_phase = 2
	boss.action_cooldown = 10.0
	player.global_position = Vector2(0.0, 0.0)
	player.hurtbox.is_parrying = false
	player.hurtbox.is_invincible = false
	boss._start_action(KisumeScript.ActionKind.SWOOP_COMBO)

	var rel: Vector2 = boss._swoop_hover_pos - player.global_position
	var angle_deg := rad_to_deg(atan2(-rel.y, absf(rel.x)))
	check(boss.boss_state == KisumeScript.BossState.SWOOP_POSITION
		and rel.y < -40.0 and angle_deg >= 44.5 and angle_deg <= 60.5
		and boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX,
		"swoop combo selects upper-left/right hover at %.1f deg (45-60 deg) with barrel_roll" % angle_deg)

	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SWOOP_HOVER, 2.0)
	check(boss.boss_state == KisumeScript.BossState.SWOOP_HOVER
		and is_equal_approx(boss.swoop_first_hover_duration, 0.84)
		and is_equal_approx(boss.swoop_followup_hover_duration, 0.56)
		and is_equal_approx(boss._state_time, 0.84)
		and not boss._contact_hitbox.active,
		"swoop pass 1 hovers 0.84s with NO contact damage")

	# 悬停期间：无高频精灵抖动、保持单帧静止，但玩家站立不动时 Boss 仍平滑在 X/Y 轴晃动
	var hover_frame_0: int = boss._sprite.frame
	var steady_hover := true
	var sway_min_x: float = boss.global_position.x
	var sway_max_x: float = boss.global_position.x
	var sway_min_y: float = boss.global_position.y
	var sway_max_y: float = boss.global_position.y
	var prev_hover_pos: Vector2 = boss.global_position
	var max_hover_step: float = 0.0
	for _f in range(45):
		await physics_frame
		if boss.boss_state == KisumeScript.BossState.SWOOP_HOVER:
			if boss._sprite.position.distance_to(KisumeScript.BARREL_VISUAL_OFFSET) > 0.01 \
					or boss._sprite.frame != hover_frame_0:
				steady_hover = false
			sway_min_x = minf(sway_min_x, boss.global_position.x)
			sway_max_x = maxf(sway_max_x, boss.global_position.x)
			sway_min_y = minf(sway_min_y, boss.global_position.y)
			sway_max_y = maxf(sway_max_y, boss.global_position.y)
			max_hover_step = maxf(max_hover_step, boss.global_position.distance_to(prev_hover_pos))
			prev_hover_pos = boss.global_position
	var sway_span_x := sway_max_x - sway_min_x
	var sway_span_y := sway_max_y - sway_min_y
	check(steady_hover and boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX,
		"swoop hover holds a single barrel_roll frame without sprite trembling")
	check(sway_span_x >= 14.0 and sway_span_y >= 10.0 and max_hover_step < 10.0,
		"swoop hover sways smoothly on X & Y while player is still (dx=%.1f px, dy=%.1f px, max_step=%.2f px)" % [
			sway_span_x, sway_span_y, max_hover_step])

	# 第 1 次冲刺：等待金光出现 -> 验证共用柔化 MuramasaFlashVfx + 闪光期间速度平滑减速至 0 -> 模拟 0.20s 反应时间按弹反
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SWOOP_FLASH, 2.0)
	var saw_gold_1 := false
	var saw_soft_quad := false
	for f in get_nodes_in_group(&"muramasa_flash_effects"):
		if f is MuramasaFlashVfx and f.flash_color.r > 0.85 and f.flash_color.g > 0.6 and f.flash_color.b < 0.35:
			saw_gold_1 = true
			var q := f.get_node_or_null(^"SoftFlashQuad") as ColorRect
			if q != null and q.material is ShaderMaterial:
				saw_soft_quad = true
	check(saw_gold_1 and saw_soft_quad,
		"swoop pass 1 fires shared soft-feathered golden MuramasaFlashVfx before dashing")

	var flash_start_speed: float = boss._swoop_flash_start_vel.length()
	var flash_speeds: Array[float] = [boss.velocity.length()]
	var flash_end_pos: Vector2 = boss.global_position
	var flash_monotonic := true
	var flash_guard := 0
	while boss.boss_state == KisumeScript.BossState.SWOOP_FLASH and flash_guard < 30:
		flash_guard += 1
		await physics_frame
		if boss.boss_state == KisumeScript.BossState.SWOOP_FLASH:
			var cur_spd: float = boss.velocity.length()
			if cur_spd > flash_speeds[flash_speeds.size() - 1] + 0.01:
				flash_monotonic = false
			flash_speeds.append(cur_spd)
			flash_end_pos = boss.global_position
	check(boss.boss_state == KisumeScript.BossState.SWOOP_DASH
		and flash_monotonic
		and (flash_start_speed <= 1.0 or flash_speeds[flash_speeds.size() - 1] < flash_start_speed * 0.35)
		and boss._swoop_dash_start.distance_to(flash_end_pos) < 8.0,
		"swoop flash decelerates smoothly toward 0 speed and launches continuously (start=%.1f -> end=%.1f)" % [
			flash_start_speed, flash_speeds[flash_speeds.size() - 1]])
	var p1_line_mid: Vector2 = (boss._swoop_dash_start + boss._swoop_dash_end) * 0.5
	var p1_curve_mid: Vector2 = boss._eval_swoop_bezier(0.5)
	check(p1_curve_mid.y < p1_line_mid.y - 20.0,
		"swoop pass 1 curves diagonally upward (mid_y=%.1f < line_y=%.1f)" % [p1_curve_mid.y, p1_line_mid.y])

	# 从金光出现算起约 0.20s（已过 0.08s flash lead，再等 0.12s ≈ 7 帧）按下玩家真实弹反
	var dash_frames_seen: Dictionary = {}
	for _f in range(7):
		await physics_frame
		if boss.boss_state == KisumeScript.BossState.SWOOP_DASH:
			dash_frames_seen[boss._sprite.frame] = true
	player.hurtbox.is_invincible = false
	player.parry_cooldown_left = 0.0
	player._start_parry()
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SWOOP_RETURN, 1.0)
	check(boss._sprite.texture == KisumeScript.BARREL_ROLL_TEX and dash_frames_seen.size() >= 3,
		"swoop dash rolls barrel_roll continuously (%d distinct frames)" % dash_frames_seen.size())
	check(boss.boss_state == KisumeScript.BossState.SWOOP_RETURN and boss._swoop_parry_count == 1,
		"reaction-timed parry (0.20s after gold flash) parries pass 1 and returns linearly without stunning")

	# 第 2 次冲刺：悬停 0.56s -> 玩家移动时实时渐进追随右上/左上锚点 -> 闪光刹停至 0 -> 向下凸曲线
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SWOOP_HOVER and boss._swoop_pass == 1, 2.0)
	check(is_equal_approx(boss._state_time, 0.56) and boss.global_position.distance_to(boss._swoop_hover_pos) < 2.0,
		"swoop pass 2 returns to original hover spot and hovers 0.56s")
	var move_shift := -70.0 if boss._swoop_side > 0.0 else 70.0
	var old_anchor_x: float = boss._swoop_hover_pos.x
	player.global_position.x += move_shift
	var follow_prev_x: float = boss.global_position.x
	var follow_max_step: float = 0.0
	for _f in range(25):
		await physics_frame
		if boss.boss_state == KisumeScript.BossState.SWOOP_HOVER:
			follow_max_step = maxf(follow_max_step, absf(boss.global_position.x - follow_prev_x))
			follow_prev_x = boss.global_position.x
	var moved_toward_new_anchor: bool = signf(boss.global_position.x - old_anchor_x) == signf(move_shift) \
		and absf(boss.global_position.x - old_anchor_x) >= 25.0
	check(moved_toward_new_anchor and follow_max_step < 10.0,
		"swoop hover progressively follows player's real-time anchor without jitter (dx=%.1f, max_step=%.2f)" % [
			boss.global_position.x - old_anchor_x, follow_max_step])
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SWOOP_DASH and boss._swoop_pass == 1, 2.0)
	var p2_line_mid: Vector2 = (boss._swoop_dash_start + boss._swoop_dash_end) * 0.5
	var p2_curve_mid: Vector2 = boss._eval_swoop_bezier(0.5)
	check(p2_curve_mid.y > p2_line_mid.y + 20.0,
		"swoop pass 2 curves diagonally downward (mid_y=%.1f > line_y=%.1f)" % [p2_curve_mid.y, p2_line_mid.y])
	# 第 2 次冲刺期间玩家持续高速移动（水平+垂直），验证实时追踪终点并保证命中
	player.hurtbox.is_parrying = false
	player.hurtbox.is_invincible = false
	player._damage_protection_left = 0.0
	var lives_before_p2: int = player.lives_left
	var dash_move_dir := -boss._swoop_side
	var p2_guard := 0
	while boss.boss_state == KisumeScript.BossState.SWOOP_DASH and boss._swoop_pass == 1 and p2_guard < 40:
		p2_guard += 1
		player.global_position += Vector2(dash_move_dir * 5.0, -3.0)
		await physics_frame
	check(player.lives_left < lives_before_p2 and boss.boss_state == KisumeScript.BossState.SWOOP_RETURN,
		"swoop dash tracks moving player in real time and guarantees hit (lives %d -> %d)" % [
			lives_before_p2, player.lives_left])
	player.global_position = Vector2(0.0, 0.0)
	player.hurtbox.is_invincible = false
	player._damage_protection_left = 0.0
	check(boss._swoop_parry_count == 1,
		"unparried pass 2 still linearly returns to hover spot")

	# 第 3 次冲刺：悬停 0.56s -> 直线轨迹 -> 弹反成功（总次数=2 且第 3 次成功）-> 进入僵直 STUNNED
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SWOOP_HOVER and boss._swoop_pass == 2, 2.0)
	check(is_equal_approx(boss._state_time, 0.56), "swoop pass 3 hovers 0.56s")
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.SWOOP_DASH and boss._swoop_pass == 2, 2.0)
	var p3_line_mid: Vector2 = (boss._swoop_dash_start + boss._swoop_dash_end) * 0.5
	var p3_curve_mid: Vector2 = boss._eval_swoop_bezier(0.5)
	check(p3_curve_mid.distance_to(p3_line_mid) < 0.5,
		"swoop pass 3 dashes along a strict straight line")
	await _frames(7)
	player.hurtbox.is_invincible = false
	player.parry_cooldown_left = 0.0
	player._start_parry()
	await _wait_until(func(): return boss.boss_state == KisumeScript.BossState.STUNNED, 1.5)
	check(boss.boss_state == KisumeScript.BossState.STUNNED
		and boss.state == EnemyBase.State.STAGGERED
		and boss._swoop_parry_count == 2
		and boss._swoop_third_parried
		and boss._sprite.texture == KisumeScript.BARREL_TEX,
		"parrying >=2 times including 3rd dash stuns Kisume and restores barrel sprite")
	_cleanup_kisume(boss)

	# 场景 2：前 2 次弹反成功但第 3 次未弹反 -> 次数虽=2 但第 3 次未中 -> 不僵直，回到 IDLE
	var boss2 := _spawn_kisume(Vector2(0.0, 0.0))
	boss2.boss_phase = 2
	boss2.action_cooldown = 10.0
	boss2.swoop_first_hover_duration = 0.2
	boss2.swoop_followup_hover_duration = 0.2
	player.global_position = Vector2(0.0, 0.0)
	boss2._start_action(KisumeScript.ActionKind.SWOOP_COMBO)
	for pass_i in range(3):
		await _wait_until(func(): return boss2.boss_state == KisumeScript.BossState.SWOOP_DASH and boss2._swoop_pass == pass_i, 2.5)
		if pass_i < 2:
			player.hurtbox.is_invincible = false
			player.hurtbox.is_parrying = true
		else:
			player.hurtbox.is_parrying = false
			player.hurtbox.is_invincible = true
		await _wait_until(func(): return boss2.boss_state == KisumeScript.BossState.SWOOP_RETURN or boss2.boss_state == KisumeScript.BossState.STUNNED, 1.5)
	await _wait_until(func(): return boss2.boss_state == KisumeScript.BossState.IDLE, 1.5)
	check(boss2.boss_state == KisumeScript.BossState.IDLE
		and boss2._swoop_parry_count == 2
		and not boss2._swoop_third_parried,
		"2 parries WITHOUT parrying 3rd dash returns Boss to IDLE instead of stunning")
	_cleanup_kisume(boss2)

	# 场景 3：仅第 3 次弹反成功（总次数=1 < 2）-> 不僵直，回到 IDLE
	var boss3 := _spawn_kisume(Vector2(0.0, 0.0))
	boss3.boss_phase = 2
	boss3.action_cooldown = 10.0
	boss3.swoop_first_hover_duration = 0.2
	boss3.swoop_followup_hover_duration = 0.2
	player.global_position = Vector2(0.0, 0.0)
	boss3._start_action(KisumeScript.ActionKind.SWOOP_COMBO)
	for pass_i in range(3):
		await _wait_until(func(): return boss3.boss_state == KisumeScript.BossState.SWOOP_DASH and boss3._swoop_pass == pass_i, 2.5)
		if pass_i == 2:
			player.hurtbox.is_invincible = false
			player.hurtbox.is_parrying = true
		else:
			player.hurtbox.is_parrying = false
			player.hurtbox.is_invincible = true
		await _wait_until(func(): return boss3.boss_state == KisumeScript.BossState.SWOOP_RETURN or boss3.boss_state == KisumeScript.BossState.STUNNED, 1.5)
	await _wait_until(func(): return boss3.boss_state == KisumeScript.BossState.IDLE, 1.5)
	check(boss3.boss_state == KisumeScript.BossState.IDLE
		and boss3._swoop_parry_count == 1
		and boss3._swoop_third_parried,
		"parrying ONLY 3rd dash (count=1 < 2) returns Boss to IDLE instead of stunning")
	player.hurtbox.is_parrying = false
	player.hurtbox.is_invincible = false
	_cleanup_kisume(boss3)


func _check_weighted_table_and_interleaving() -> void:
	var boss := _spawn_kisume(Vector2(0.0, 0.0))
	# 检查一阶段默认出怪表：70% 持剑骷髅、30% 持盾骷髅
	var skel_weight := 0.0
	var shield_weight := 0.0
	for entry in boss.minion_spawn_table:
		if entry.kind == KisumeSpawnEntry.MinionKind.RUIN_SKELETON:
			skel_weight += entry.weight
		elif entry.kind == KisumeSpawnEntry.MinionKind.RUIN_SHIELD:
			shield_weight += entry.weight
	var total_w := skel_weight + shield_weight
	check(boss.minion_spawn_table.size() == 2 and total_w > 0.0
		and is_equal_approx(skel_weight / total_w, 0.7)
		and is_equal_approx(shield_weight / total_w, 0.3),
		"Phase 1 default spawn table is 70%% sword skeleton and 30%% shield skeleton (skel=%.1f, shield=%.1f)" % [skel_weight, shield_weight])

	# 天降穿透天花板验证：从封闭顶壁上方生成持剑骷髅，前段无墙壁碰撞，落地前恢复并稳稳落到地面
	boss.max_active_minions = 6
	var drop_skel := boss.spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SKELETON, -1.0) as CharacterBody2D
	check(drop_skel != null and drop_skel.global_position.y < boss._arena_rect.position.y
		and (drop_skel.collision_mask & 1) == 0,
		"sky-dropped skeleton spawns above ceiling with terrain collision disabled")
	if drop_skel != null:
		await _wait_until(func(): return is_instance_valid(drop_skel) and drop_skel.is_on_floor(), 2.5)
		check(is_instance_valid(drop_skel) and drop_skel.is_on_floor()
			and (drop_skel.collision_mask & 1) != 0 and absf(drop_skel.global_position.y) <= 2.5,
			"sky-dropped skeleton passes through ceiling, restores terrain collision, and lands on floor (y=%.1f, mask=%d)" % [drop_skel.global_position.y, drop_skel.collision_mask])
		if is_instance_valid(drop_skel):
			drop_skel.queue_free()
		await process_frame

	# 二阶段出怪验证（0% 古剑 -> 两只持剑骷髅；100% 古剑 -> 一只古剑并落入场内）
	boss.p2_sword_spawn_chance = 0.0
	var p2_skels := boss.spawn_phase2_wave()
	check(p2_skels.size() == 2
		and "kind" in p2_skels[0] and int(p2_skels[0].kind) == 0
		and "kind" in p2_skels[1] and int(p2_skels[1].kind) == 0
		and p2_skels[0].global_position.x < 0.0 and p2_skels[1].global_position.x > 0.0
		and p2_skels[0].global_position.y < boss._arena_rect.position.y
		and p2_skels[1].global_position.y < boss._arena_rect.position.y,
		"Phase 2 wave spawns 2 sword skeletons from left/right skies when sword chance is 0")
	for m in p2_skels:
		if is_instance_valid(m):
			m.queue_free()
	await process_frame

	boss.p2_sword_spawn_chance = 1.0
	var p2_swords := boss.spawn_phase2_wave()
	check(p2_swords.size() == 1 and "_anchor" in p2_swords[0] and "phase" in p2_swords[0]
		and p2_swords[0].global_position.y < boss._arena_rect.position.y,
		"Phase 2 wave spawns 1 ancient sword from above when sword chance is 1")
	if p2_swords.size() == 1:
		var sw := p2_swords[0] as Node2D
		await _wait_until(func(): return is_instance_valid(sw) and (int(sw.get("phase")) != 0 or sw.global_position.y > boss._arena_rect.position.y), 1.5)
		check(is_instance_valid(sw) and (int(sw.get("phase")) != 0 or sw.global_position.y > boss._arena_rect.position.y),
			"sky-dropped ancient sword descends into the arena (y=%.1f, phase=%d)" % [sw.global_position.y, int(sw.get("phase"))])
		if is_instance_valid(sw):
			sw.queue_free()
		await process_frame

	# 防止堆怪上限验证：场上存在 2 只持剑骷髅 / 1 只持盾骷髅 / 1 只古剑任一条件即停止出怪
	boss.max_active_minions = 6
	var s1 := boss.spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SKELETON, -1.0)
	check(s1 != null and not boss.is_minion_spawn_blocked(),
		"1 sword skeleton on field does NOT block further spawns")
	var s2 := boss.spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SKELETON, 1.0)
	check(s2 != null and boss.is_minion_spawn_blocked()
		and boss.spawn_random_minion(-1.0) == null
		and boss.spawn_phase2_wave().is_empty(),
		"2 sword skeletons on field block further minion spawns")
	for m in [s1, s2]:
		if is_instance_valid(m):
			m.queue_free()
	await process_frame

	var sh := boss.spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SHIELD, -1.0)
	check(sh != null and boss.is_minion_spawn_blocked()
		and boss.spawn_random_minion(1.0) == null,
		"1 shield skeleton on field blocks further minion spawns")
	if is_instance_valid(sh):
		sh.queue_free()
	await process_frame

	var sw_cap := boss.spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SWORD, 1.0)
	check(sw_cap != null and boss.is_minion_spawn_blocked()
		and boss.spawn_random_minion(-1.0) == null,
		"1 ancient sword on field blocks further minion spawns")
	if is_instance_valid(sw_cap):
		sw_cap.queue_free()
	await process_frame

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
	var p2_after_slam := boss._pick_next_action()
	check(p2_after_slam == KisumeScript.ActionKind.RICOCHET
		or p2_after_slam == KisumeScript.ActionKind.ZIGZAG_DASH
		or p2_after_slam == KisumeScript.ActionKind.SPIRAL_WISP
		or p2_after_slam == KisumeScript.ActionKind.SWOOP_COMBO,
		"Phase 2 interleaves non-slam actions after consecutive Action 1")

	# 固定种子模拟二阶段 600 次选招：五招均出现，弹力球仍高于下砸且连发率较低
	boss._rng.seed = 20260412
	boss.boss_phase = 2
	boss._last_action = KisumeScript.ActionKind.NONE
	boss._consecutive_same_action = 0
	var sim_steps := 600
	var slam_count := 0
	var ricochet_count := 0
	var zigzag_count := 0
	var spiral_count := 0
	var swoop_count := 0
	var ricochet_repeats := 0
	for _i in range(sim_steps):
		var picked := boss._pick_next_action()
		if picked == KisumeScript.ActionKind.SLAM:
			slam_count += 1
		elif picked == KisumeScript.ActionKind.RICOCHET:
			ricochet_count += 1
			if boss._last_action == KisumeScript.ActionKind.RICOCHET:
				ricochet_repeats += 1
		elif picked == KisumeScript.ActionKind.ZIGZAG_DASH:
			zigzag_count += 1
		elif picked == KisumeScript.ActionKind.SPIRAL_WISP:
			spiral_count += 1
		elif picked == KisumeScript.ActionKind.SWOOP_COMBO:
			swoop_count += 1
		if picked == boss._last_action:
			boss._consecutive_same_action += 1
		else:
			boss._consecutive_same_action = 1
		boss._last_action = picked
	var ricochet_repeat_rate := float(ricochet_repeats) / float(maxi(1, ricochet_count))
	check(slam_count > 70 and zigzag_count > 70 and spiral_count > 70 and swoop_count > 70
		and ricochet_count > slam_count and ricochet_repeat_rate < 0.35,
		"Phase 2 600-step mix (slam=%d, ricochet=%d, zigzag=%d, spiral=%d, swoop=%d, repeat=%.3f)" % [slam_count, ricochet_count, zigzag_count, spiral_count, swoop_count, ricochet_repeat_rate])
	_cleanup_kisume(boss)


func _check_minion_heart_drops() -> void:
	for old_h in get_nodes_in_group(&"heart_pickups"):
		if is_instance_valid(old_h):
			old_h.queue_free()
	await process_frame

	var boss := _spawn_kisume(Vector2(0.0, 0.0))
	check(boss.minion_drop_heart_on_death == true,
		"Kisume enables minion_drop_heart_on_death by default")

	# 1. 持剑骷髅小怪被击杀时掉落 res://common/heart_pickup.tscn，玩家未满血触碰可回复生命
	boss.max_active_minions = 6
	var skel := boss.spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SKELETON, -1.0) as EnemyBase
	check(skel != null, "spawns RUIN_SKELETON minion for heart drop check")
	if skel != null:
		skel.global_position = Vector2(-100.0, 0.0)
		skel.collision_mask |= 1
		var expected_pos := skel.hurtbox.global_position
		skel.die()
		await _frames(2)
		var hearts := get_nodes_in_group(&"heart_pickups")
		check(hearts.size() == 1, "killing Kisume-spawned skeleton drops 1 heart pickup (count=%d)" % hearts.size())
		if hearts.size() == 1:
			var heart := hearts[0] as CharacterBody2D
			check(heart is HeartPickup
				and heart.scene_file_path == "res://common/heart_pickup.tscn"
				and heart.velocity.y < 0.0
				and heart.global_position.distance_to(expected_pos) < 24.0,
				"dropped heart uses common/heart_pickup.tscn, pops upward, and spawns near minion hurtbox")
			await _wait_until(func(): return is_instance_valid(heart) and heart.is_on_floor() and heart._age >= heart.pickup_delay, 2.0)
			player.life_count = 50
			player.lives_left = 49
			player.hurtbox.clear_invincibility()
			player.global_position = heart.global_position
			await _frames(4)
			check(not is_instance_valid(heart) and player.lives_left == 50,
				"player heals when collecting minion-dropped heart pickup")
		if is_instance_valid(skel):
			skel.queue_free()
	for old_h in get_nodes_in_group(&"heart_pickups"):
		if is_instance_valid(old_h):
			old_h.queue_free()
	await process_frame

	# 2. 古剑嵌入墙体死亡时，红心沿冲刺反方向回退以免卡进地形
	var sw := boss.spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SWORD, 1.0) as EnemyBase
	check(sw != null, "spawns RUIN_SWORD minion for embedded heart drop check")
	if sw != null:
		sw.global_position = Vector2(240.0, -80.0)
		sw.set("_dash_dir", Vector2.RIGHT)
		var sw_hurt_pos := sw.hurtbox.global_position
		sw.die()
		await _frames(2)
		var sw_hearts := get_nodes_in_group(&"heart_pickups")
		check(sw_hearts.size() == 1, "killing Kisume-spawned ancient sword drops 1 heart pickup (count=%d)" % sw_hearts.size())
		if sw_hearts.size() == 1:
			var sw_heart := sw_hearts[0] as Node2D
			check(sw_heart.scene_file_path == "res://common/heart_pickup.tscn"
				and sw_heart.global_position.x < sw_hurt_pos.x - 10.0,
				"embedded ancient sword heart drop pulls back clear of wall surface")
	for old_h in get_nodes_in_group(&"heart_pickups"):
		if is_instance_valid(old_h):
			old_h.queue_free()
	await process_frame

	# 3. 关闭 minion_drop_heart_on_death 时不再掉落红心
	boss.minion_drop_heart_on_death = false
	var shield := boss.spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SHIELD, -1.0) as EnemyBase
	if shield != null:
		shield.global_position = Vector2(-80.0, 0.0)
		shield.die()
		await _frames(2)
		check(get_nodes_in_group(&"heart_pickups").is_empty(),
			"minion_drop_heart_on_death = false suppresses minion heart drops")
		if is_instance_valid(shield):
			shield.queue_free()
	boss.minion_drop_heart_on_death = true
	await process_frame

	# 4. Boss 死亡连带清理（despawn_minions_on_death = true）时，被清理的小怪不掉落红心
	var despawn_skel := boss.spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SKELETON, 1.0) as EnemyBase
	check(despawn_skel != null, "spawns minion before boss death despawn check")
	boss.die()
	await _frames(2)
	check(get_nodes_in_group(&"heart_pickups").is_empty(),
		"despawning minions on boss death does NOT drop heart pickups")
	_cleanup_kisume(boss if is_instance_valid(boss) else null)
	await process_frame

	# 5. 非 Kisume 召唤的独立敌人死亡时不掉落红心
	var standalone := preload("res://enemies/ruin_fighter.tscn").instantiate() as EnemyBase
	standalone.kind = 0
	standalone.prepare_variant()
	standalone.position = Vector2(80.0, 0.0)
	arena.add_child(standalone)
	await process_frame
	standalone.die()
	await _frames(2)
	check(get_nodes_in_group(&"heart_pickups").is_empty(),
		"standalone non-Kisume enemy death does NOT drop heart pickups")
	if is_instance_valid(standalone):
		standalone.queue_free()
	await process_frame

	# 6. despawn_minions_on_death = false 时，Boss 先死且释放后，击杀残留小怪仍会掉落红心
	var boss2 := _spawn_kisume(Vector2(0.0, 0.0))
	boss2.despawn_minions_on_death = false
	boss2.max_active_minions = 6
	var survivor := boss2.spawn_minion_kind(KisumeSpawnEntry.MinionKind.RUIN_SKELETON, -1.0) as EnemyBase
	check(survivor != null, "spawns survivor minion with despawn_minions_on_death = false")
	boss2.die()
	await _frames(2)
	if survivor != null:
		survivor.global_position = Vector2(-60.0, 0.0)
		survivor.collision_mask |= 1
		survivor.die()
		await _frames(2)
		var post_boss_hearts := get_nodes_in_group(&"heart_pickups")
		check(post_boss_hearts.size() == 1
			and post_boss_hearts[0].scene_file_path == "res://common/heart_pickup.tscn",
			"surviving minion killed after boss frees still drops heart_pickup.tscn (count=%d)" % post_boss_hearts.size())
		if is_instance_valid(survivor):
			survivor.queue_free()

	for old_h in get_nodes_in_group(&"heart_pickups"):
		if is_instance_valid(old_h):
			old_h.queue_free()
	for fx in get_nodes_in_group(&"heart_heal_particles"):
		if is_instance_valid(fx):
			fx.queue_free()
	_cleanup_kisume(boss2 if is_instance_valid(boss2) else null)


func _check_debris_parry_short_immunity() -> void:
	var boss := _spawn_kisume(Vector2(100.0, 0.0))
	player.global_position = Vector2(-100.0, 0.0)
	player.hurtbox.clear_invincibility()
	player.hurtbox.is_parrying = true
	player.lives_left = 50
	await _frames(2)

	# 1. 弹反第 1 块碎石后立刻获得短期碎石专属免疫
	var rock1 := Node2D.new()
	rock1.set_script(DebrisRockScript)
	rock1.source_boss = boss
	rock1.direction = 1.0
	rock1.global_position = player.global_position
	arena.add_child(rock1)
	await _frames(3)
	check(rock1.rock_state == DebrisRockScript.RockState.REFLECTED
		and DebrisRockScript.is_target_debris_immune(player),
		"parrying a debris rock grants short-term debris immunity to the player")

	# 2. 关闭弹反与全局无敌后，免疫期内的第 2 块碎石不能伤到玩家
	player.hurtbox.is_parrying = false
	player.hurtbox.clear_invincibility()
	var lives_before: int = player.lives_left
	var rock2 := Node2D.new()
	rock2.set_script(DebrisRockScript)
	rock2.source_boss = boss
	rock2.direction = -1.0
	rock2.global_position = player.global_position
	arena.add_child(rock2)
	await _frames(4)
	check(player.lives_left == lives_before,
		"second debris rock does not damage player during short-term debris immunity")

	# 3. 免疫只针对碎石，不影响其他非碎石伤害
	var other_hit := AttackData.new()
	other_hit.damage = 5
	other_hit.is_parryable = false
	var non_debris_landed: bool = player.hurtbox.receive_hit(other_hit, boss, player.global_position)
	check(non_debris_landed,
		"short-term debris immunity does NOT block non-debris attacks")
	player.hurtbox.clear_invincibility()

	# 4. 超过免疫时间后，第 3 块碎石重新可以命中玩家
	await _frames(35)
	check(not DebrisRockScript.is_target_debris_immune(player),
		"short-term debris immunity expires after duration")
	var lives_before_expire: int = player.lives_left
	var rock3 := Node2D.new()
	rock3.set_script(DebrisRockScript)
	rock3.source_boss = boss
	rock3.direction = 1.0
	rock3.global_position = player.global_position
	arena.add_child(rock3)
	await _frames(4)
	check(player.lives_left < lives_before_expire or player.hurtbox.has_invincibility(Invincibility.SOURCE_DAMAGE_PROTECTION),
		"debris rock damages player again after short-term debris immunity expires")

	player.hurtbox.clear_invincibility()
	_cleanup_kisume(boss)


func _check_barrel_sfx() -> void:
	var sfx := root.get_node_or_null("Sfx")
	check(sfx != null, "Sfx autoload available for Kisume barrel SFX test")
	if sfx == null:
		return
	var recorded: Array[StringName] = []
	var listener := func(id: StringName, _pitch: float, _vol: float) -> void:
		recorded.append(id)
	sfx.sfx_played.connect(listener)

	# 1. SLAM 落地触发 barrel_hit_wall
	sfx.reset_cooldowns()
	recorded.clear()
	var boss := _spawn_kisume(Vector2(0.0, 0.0))
	await _frames(3)
	boss.force_action(KisumeScript.ActionKind.SLAM)
	boss._on_slam_landed()
	check(recorded.has(&"barrel_hit_wall"), "SLAM landing plays barrel_hit_wall")

	# 2. ROLL 贴地滚动启动 barrel_rolling 循环，撞墙停止循环并播放 barrel_hit_wall
	sfx.reset_cooldowns()
	recorded.clear()
	boss.force_action(KisumeScript.ActionKind.ROLL)
	boss.global_position = Vector2(0.0, 0.0)
	boss._begin_roll_active()
	await _frames(3)
	var roll_key: StringName = boss._roll_sfx_key()
	check(sfx.is_loop_playing(roll_key) and recorded.has(&"barrel_rolling"),
		"ROLL active on floor starts barrel_rolling loop")
	sfx.reset_cooldowns()
	recorded.clear()
	boss._on_roll_wall_bounce(-1.0)
	check(not sfx.is_loop_playing(roll_key) and recorded.has(&"barrel_hit_wall"),
		"ROLL wall bounce stops barrel_rolling loop and plays barrel_hit_wall")

	# 3. 弹反晕眩播放 barrel_break 且停止滚动循环
	sfx.reset_cooldowns()
	recorded.clear()
	boss.force_action(KisumeScript.ActionKind.ROLL)
	boss.global_position = Vector2(0.0, 0.0)
	boss._begin_roll_active()
	await _frames(2)
	boss.on_parried(player)
	check(not sfx.is_loop_playing(roll_key) and recorded.has(&"barrel_break"),
		"Parry stun stops barrel_rolling loop and plays barrel_break")

	# 4. RICOCHET 弹墙播放 barrel_hit_wall
	sfx.reset_cooldowns()
	recorded.clear()
	boss.force_action(KisumeScript.ActionKind.RICOCHET)
	boss.global_position = Vector2(0.0, -290.0)
	boss._ricochet_dir = Vector2(0.7, -0.7).normalized()
	boss._begin_ricochet_active()
	boss._ricochet_dir = Vector2(0.7, -0.7).normalized()
	boss._step_ricochet_motion(0.05)
	check(recorded.has(&"barrel_hit_wall"), "RICOCHET bounce plays barrel_hit_wall")

	# 5. ZIGZAG_DASH 锐角拐点播放 barrel_hit_wall
	sfx.reset_cooldowns()
	recorded.clear()
	boss.force_action(KisumeScript.ActionKind.ZIGZAG_DASH)
	boss._zigzag_waypoints = PackedVector2Array([
		Vector2(-100.0, -200.0),
		Vector2(-80.0, 0.0),
		Vector2(-60.0, -200.0),
	])
	boss._zigzag_seg_index = 0
	boss._zigzag_seg_dist = 0.0
	boss._begin_zigzag_dash_move()
	boss._step_zigzag_dash(0.12)
	check(recorded.has(&"barrel_hit_wall"), "ZIGZAG_DASH corner impact plays barrel_hit_wall")

	# 5b. 螺旋鬼火每次生成播放小音量 generate_fire 音效
	sfx.reset_cooldowns()
	recorded.clear()
	var fire_vols: Array[float] = []
	var vol_listener := func(id: StringName, _pitch: float, vol: float) -> void:
		if id == &"generate_fire":
			fire_vols.append(vol)
	sfx.sfx_played.connect(vol_listener)
	boss._spawn_spiral_wisp(Vector2(0.0, -120.0), Vector2.UP)
	sfx.sfx_played.disconnect(vol_listener)
	check(recorded.has(&"generate_fire") and not fire_vols.is_empty() and fire_vols[0] <= -10.0,
		"spawning spiral wisp plays quiet generate_fire SFX (vol=%.1f dB)" % (fire_vols[0] if not fire_vols.is_empty() else 0.0))

	# 5c. 鬼火弹幕、怪物鬼火与鬼火泡中心挂载常驻微弱 fire_burning 2D 音效，蜘蛛不挂载
	var wisp_bullet := boss._spiral_wisps[boss._spiral_wisps.size() - 1]
	var bullet_audio := wisp_bullet.get_node_or_null(^"AmbientSfx_fire_burning") as AudioStreamPlayer2D
	var bullet_wav := bullet_audio.stream as AudioStreamWAV if bullet_audio != null else null
	check(bullet_audio != null and bullet_audio.playing and bullet_audio.volume_db <= -24.0
		and bullet_audio.position.is_equal_approx(wisp_bullet._hitbox_offset)
		and bullet_wav != null and bullet_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and bullet_wav.loop_end > 0,
		"KisumeWispBullet plays very quiet looping fire_burning centered at flame core (vol=%.1f dB)" % (bullet_audio.volume_db if bullet_audio != null else 0.0))
	var hazard_scene := load("res://enemies/ruin_hazard.tscn") as PackedScene
	var wisp_mob := hazard_scene.instantiate()
	wisp_mob.kind = 1
	arena.add_child(wisp_mob)
	var bubble_mob := hazard_scene.instantiate()
	bubble_mob.kind = 2
	arena.add_child(bubble_mob)
	var spider_mob := hazard_scene.instantiate()
	spider_mob.kind = 0
	arena.add_child(spider_mob)
	var wisp_audio := wisp_mob.get_node_or_null(^"AmbientSfx_fire_burning") as AudioStreamPlayer2D
	var bubble_audio := bubble_mob.get_node_or_null(^"AmbientSfx_fire_burning") as AudioStreamPlayer2D
	var spider_audio := spider_mob.get_node_or_null(^"AmbientSfx_fire_burning")
	check(wisp_audio != null and wisp_audio.playing and wisp_audio.volume_db <= -16.0
		and wisp_audio.position.is_equal_approx(wisp_mob.get_node("Body").position),
		"RuinHazard WISP plays subtle looping fire_burning centered at flame core")
	check(bubble_audio != null and bubble_audio.playing and bubble_audio.volume_db <= -16.0
		and bubble_audio.position.is_equal_approx(bubble_mob.get_node("Body").position),
		"RuinHazard BUBBLE plays subtle looping fire_burning centered at bubble core")
	check(spider_audio == null, "RuinHazard SPIDER does not attach fire_burning audio")
	wisp_mob.queue_free()
	bubble_mob.queue_free()
	spider_mob.queue_free()

	# 6. 二阶段转阶段播放 barrel_break
	sfx.reset_cooldowns()
	recorded.clear()
	boss._enter_phase_two()
	check(recorded.has(&"barrel_break"), "Phase 2 transition plays barrel_break")

	# 7. Boss 死亡停止滚动循环并播放 barrel_break
	sfx.reset_cooldowns()
	recorded.clear()
	boss.die()
	check(not sfx.is_loop_playing(roll_key) and recorded.has(&"barrel_break"),
		"Kisume die() stops rolling loop and plays barrel_break")

	sfx.sfx_played.disconnect(listener)
	for child in arena.get_children():
		if child != player and not (child is StaticBody2D):
			child.queue_free()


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
	var max_frames := ceili(timeout * Engine.physics_ticks_per_second)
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
