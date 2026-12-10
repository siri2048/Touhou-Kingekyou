extends SceneTree

var world: Node2D
var output_dir := "res://.godot/vfx_previews"
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("NORMAL MAP FAIL: " + label)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(output_dir)
	var packed := load("res://tests/normal-map-test.tscn") as PackedScene
	check(packed != null, "normal-map-test.tscn loads cleanly")
	if packed == null:
		quit(1)
		return

	world = packed.instantiate() as Node2D
	root.add_child(world)
	current_scene = world

	var bg_wall := world.get_node_or_null("BackgroundWall") as TileMapLayer
	var solid_blocks := world.get_node_or_null("SolidBlocks") as TileMapLayer
	var fixed_torches := world.get_node_or_null("FixedTorches") as Node2D
	var cursor_torch := world.get_node_or_null("CursorTorch") as Node2D
	var camera := world.get_node_or_null("Camera2D") as Camera2D
	var overlay := world.get_node_or_null("Overlay") as CanvasLayer

	check(bg_wall != null and bg_wall.get_used_cells().size() == 812,
		"BackgroundWall matches main.tscn cell count (812)")
	check(solid_blocks != null and solid_blocks.get_used_cells().size() == 314,
		"SolidBlocks matches main.tscn cell count (314)")

	var source := solid_blocks.tile_set.get_source(2) as TileSetAtlasSource
	var canvas_tex := source.texture as CanvasTexture if source != null else null
	check(canvas_tex != null, "TileSet source 2 uses CanvasTexture")
	check(canvas_tex != null and canvas_tex.diffuse_texture != null and canvas_tex.diffuse_texture.get_size() == Vector2(672, 608),
		"CanvasTexture diffuse_texture is 672x608")
	check(canvas_tex != null and canvas_tex.normal_texture != null and canvas_tex.normal_texture.get_size() == Vector2(672, 608),
		"CanvasTexture normal_texture is 672x608")

	var flame_light := cursor_torch.get_node_or_null("FlameLight") as PointLight2D if cursor_torch != null else null
	check(flame_light != null and flame_light.position.is_equal_approx(Vector2(-0.5, -2.0)),
		"PointLight2D sits at torch flame core (-0.5, -2.0)")
	check(flame_light != null and flame_light.shadow_enabled,
		"PointLight2D has 2D cast shadows enabled")
	check(solid_blocks.tile_set.get_occlusion_layers_count() >= 1,
		"TileSet has occlusion layer for tile cast shadows")

	var torch_sprite := cursor_torch.get_node_or_null("TorchSprite") as AnimatedSprite2D if cursor_torch != null else null
	var torch_frame := torch_sprite.sprite_frames.get_frame_texture("burn", 0) as AtlasTexture if torch_sprite != null and torch_sprite.sprite_frames != null else null
	var torch_canvas := torch_frame.atlas as CanvasTexture if torch_frame != null else null
	check(torch_canvas != null and torch_canvas.normal_texture != null and torch_canvas.normal_texture.get_size() == Vector2(128, 128),
		"TorchSprite uses CanvasTexture with 128x128 torch_normal.png")

	var props_node := world.get_node_or_null("Props") as Node2D
	check(props_node != null and props_node.get_child_count() >= 10,
		"Props node contains 10+ independent Sprite2D environment props")

	# 禁用摇曳并隐藏 UI，保证对比图与像素采样稳定。
	world.set_flicker_enabled(false)
	if overlay != null:
		overlay.visible = false
	world.cursor_torch_follows_mouse = false

	# 1. 拍摄上半区全场景对比图（法线开启 vs 关闭）。
	camera.position = Vector2(0, -40)
	camera.zoom = Vector2(1.5, 1.5)
	camera.force_update_scroll()
	cursor_torch.position = Vector2(0, -64)
	fixed_torches.visible = true

	world.set_normal_map_enabled(true)
	await _settle_frames()
	var upper_on := await _capture("normal_map_upper_on")

	world.set_normal_map_enabled(false)
	await _settle_frames()
	var upper_off := await _capture("normal_map_upper_off")

	var mean_diff := _mean_abs_diff(upper_on, upper_off)
	print("Normal ON vs OFF mean pixel diff: %.4f" % mean_diff)
	check(mean_diff > 0.008, "Normal map visibly changes lit dungeon pixels (diff=%.4f)" % mean_diff)

	# 2. 拍摄中下层暗墙与台阶场景。
	world.set_normal_map_enabled(true)
	camera.position = Vector2(-24, 210)
	camera.zoom = Vector2(1.5, 1.5)
	camera.force_update_scroll()
	cursor_torch.position = Vector2(-24, 180)
	await _settle_frames()
	await _capture("normal_map_dark_chamber_on")

	# 3. 拼合 ON / OFF 并排对比图。
	var w := upper_on.get_width()
	var h := upper_on.get_height()
	var sheet := Image.create(w * 2, h, false, Image.FORMAT_RGBA8)
	upper_on.convert(Image.FORMAT_RGBA8)
	upper_off.convert(Image.FORMAT_RGBA8)
	sheet.blit_rect(upper_on, Rect2i(0, 0, w, h), Vector2i(0, 0))
	sheet.blit_rect(upper_off, Rect2i(0, 0, w, h), Vector2i(w, 0))
	sheet.save_png(output_dir.path_join("normal_map_comparison.png"))

	# 4. 验证 Godot 4 2D 法线极性（+Y 朝上，+X 朝右）。
	fixed_torches.visible = false
	cursor_torch.get_node("TorchSprite").visible = false
	world.set_normal_map_enabled(true)

	# 4a. 顶部地面石缘 (y=6..15, x=[-56..-24] 与 [24..56])：上方光源应明显亮于下方等距光源。
	camera.position = Vector2(0, 12)
	camera.zoom = Vector2(2.0, 2.0)
	camera.force_update_scroll()

	cursor_torch.position = Vector2(0, -24)
	await _settle_frames()
	var frame_above := await _capture("polarity_above")
	var lum_above := 0.5 * (
		_sample_world_lum(frame_above, Rect2(-56, 6, 32, 10))
		+ _sample_world_lum(frame_above, Rect2(24, 6, 32, 10))
	)

	cursor_torch.position = Vector2(0, 48)
	await _settle_frames()
	var frame_below := await _capture("polarity_below")
	var lum_below := 0.5 * (
		_sample_world_lum(frame_below, Rect2(-56, 6, 32, 10))
		+ _sample_world_lum(frame_below, Rect2(24, 6, 32, 10))
	)

	print("Y polarity top capstone lum: above=%.4f vs below=%.4f" % [lum_above, lum_below])
	check(lum_above > lum_below + 0.04,
		"Overhead torch lights top stone lip brighter than below torch (%.4f vs %.4f)" % [lum_above, lum_below])

	# 4b. 竖井右侧左朝向石缘 (x=169..172, y=24..72)：左侧光源应明显亮于右侧等距光源。
	camera.position = Vector2(172, 48)
	camera.zoom = Vector2(2.0, 2.0)
	camera.force_update_scroll()

	cursor_torch.position = Vector2(134, 48)
	await _settle_frames()
	var frame_left := await _capture("polarity_left")
	var lum_left := _sample_world_lum(frame_left, Rect2(169, 24, 3, 48))

	cursor_torch.position = Vector2(210, 48)
	await _settle_frames()
	var frame_right := await _capture("polarity_right")
	var lum_right := _sample_world_lum(frame_right, Rect2(169, 24, 3, 48))

	print("X polarity left-facing wall lum: left=%.4f vs right=%.4f" % [lum_left, lum_right])
	check(lum_left > lum_right + 0.04,
		"Left torch lights left-facing wall edge brighter than right torch (%.4f vs %.4f)" % [lum_left, lum_right])

	var world_env := world.get_node_or_null("WorldEnvironment") as WorldEnvironment
	check(world_env != null and world_env.environment != null, "WorldEnvironment exists with Environment")
	if world_env != null and world_env.environment != null:
		world.set_bloom_enabled(false)
		check(not world_env.environment.glow_enabled, "set_bloom_enabled(false) disables glow")
		world.set_bloom_enabled(true)
		check(world_env.environment.glow_enabled, "set_bloom_enabled(true) re-enables glow")

	await _verify_attack_lights(world, camera, fixed_torches, cursor_torch)

	print("NORMAL MAP PREVIEW: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _settle_frames() -> void:
	await process_frame
	await process_frame


func _capture(label: String) -> Image:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.save_png(output_dir.path_join(label + ".png"))
	return frame


func _mean_abs_diff(a: Image, b: Image) -> float:
	var w := mini(a.get_width(), b.get_width())
	var h := mini(a.get_height(), b.get_height())
	var total := 0.0
	var count := 0
	for y in range(0, h, 2):
		for x in range(0, w, 2):
			var pa := a.get_pixel(x, y)
			var pb := b.get_pixel(x, y)
			total += absf(pa.r - pb.r) + absf(pa.g - pb.g) + absf(pa.b - pb.b)
			count += 3
	return total / maxf(1.0, float(count))


func _sample_world_lum(frame: Image, world_rect: Rect2) -> float:
	var xform := world.get_viewport().get_canvas_transform()
	var tl := xform * world_rect.position
	var br := xform * (world_rect.position + world_rect.size)
	var x0 := clampi(roundi(tl.x), 0, frame.get_width() - 1)
	var y0 := clampi(roundi(tl.y), 0, frame.get_height() - 1)
	var x1 := clampi(roundi(br.x), x0 + 1, frame.get_width())
	var y1 := clampi(roundi(br.y), y0 + 1, frame.get_height())
	var total := 0.0
	var count := 0
	for y in range(y0, y1):
		for x in range(x0, x1):
			var p := frame.get_pixel(x, y)
			total += 0.299 * p.r + 0.587 * p.g + 0.114 * p.b
			count += 1
	return total / maxf(1.0, float(count))


func _verify_attack_lights(test_world: Node2D, camera: Camera2D, fixed_torches: Node2D, cursor_torch: Node2D) -> void:
	var player := test_world.get_node_or_null("Player") as CharacterBody2D
	if player == null:
		return
	var combat := player.get_node_or_null("BasicAttack") as BasicAttack
	var thrust := player.get_node_or_null("DashThrust") as DashThrust
	if combat == null:
		return

	# 关闭环境火把，单独观察蓝白普攻刀光在法线地砖上的照亮效果。
	fixed_torches.visible = false
	cursor_torch.visible = false
	camera.position = Vector2(0, -32)
	camera.zoom = Vector2(1.5, 1.5)
	camera.force_update_scroll()
	player.position = Vector2(0, 10)
	player.get_node("Sprite").flip_h = true
	combat._start_attack(1, Vector2.RIGHT, false)
	var slash := combat.visuals[0]
	var slash_light := slash.get_node_or_null("AttackPointLight") as PointLight2D if slash != null else null
	check(slash_light != null and slash_light.color.b > slash_light.color.r,
		"Normal SlashVisual attaches ice-blue PointLight2D")
	combat.advance_combat(0.06)
	await _settle_frames()
	await _capture("attack_slash_light")
	slash.queue_free()

	# 弹反反击（金色）
	combat._start_attack(1, Vector2.RIGHT, true)
	var riposte := combat.visuals[0]
	var riposte_light := riposte.get_node_or_null("AttackPointLight") as PointLight2D if riposte != null else null
	check(riposte_light != null and riposte_light.color.r > riposte_light.color.b,
		"Riposte SlashVisual attaches golden PointLight2D")
	riposte.queue_free()

	# 突刺（蓝白）
	if thrust != null:
		player.is_dashing = true
		player.dash_dir = Vector2.RIGHT
		player.dash_timer = player.dash_duration
		player.dash_sequence += 1
		thrust.request_attack()
		var thrust_light := thrust.visual.get_node_or_null("AttackPointLight") as PointLight2D if thrust.visual != null else null
		check(thrust_light != null and thrust_light.color.b > thrust_light.color.r,
			"ThrustVisual attaches ice-blue PointLight2D")
		thrust.finish()
		player.is_dashing = false
		if is_instance_valid(thrust.visual):
			thrust.visual.queue_free()

	# 受击爆发 & 完美弹反爆发
	var impact := load("res://common/attack_impact.tscn").instantiate() as Node2D
	test_world.add_child(impact)
	var impact_light := impact.get_node_or_null("AttackPointLight") as PointLight2D
	check(impact_light != null and impact_light.color.b > impact_light.color.r and impact_light.energy > 0.0,
		"AttackImpact attaches ice-blue PointLight2D")
	impact.queue_free()

	var parry_fx := load("res://common/parry_success.gd").new() as Node2D
	test_world.add_child(parry_fx)
	var parry_light := parry_fx.get_node_or_null("AttackPointLight") as PointLight2D
	check(parry_light != null and parry_light.color.r > parry_light.color.b and parry_light.energy > 0.0,
		"ParrySuccess attaches golden PointLight2D")
	parry_fx.queue_free()
