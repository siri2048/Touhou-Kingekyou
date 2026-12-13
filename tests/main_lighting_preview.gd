extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		push_error("MAIN LIGHTING FAIL: " + msg)


func _run() -> void:
	var main_scene := load("res://ui/main.tscn") as PackedScene
	check(main_scene != null, "ui/main.tscn loads cleanly")
	var duel_scene := load("res://tests/duel_room.tscn") as PackedScene
	check(duel_scene != null, "tests/duel_room.tscn loads cleanly")
	var practice_scene := load("res://tests/practice_room.tscn") as PackedScene
	check(practice_scene != null, "tests/practice_room.tscn loads cleanly")

	var world := main_scene.instantiate() as Node2D
	root.add_child(world)
	current_scene = world

	var bg := world.get_node_or_null("BackgroundWall") as TileMapLayer
	var solid := world.get_node_or_null("SolidBlocks") as TileMapLayer
	var ambient := world.get_node_or_null("AmbientModulate") as CanvasModulate
	var props := world.get_node_or_null("Props") as Node2D
	var torches := world.get_node_or_null("FixedTorches") as Node2D
	var cam := world.get_node_or_null("Camera2D") as Camera2D
	var shadows := world.get_node_or_null("ActorShadows") as Node2D
	var player := world.get_node_or_null("Player") as CharacterBody2D

	check(bg != null and bg.visible and bg.get_used_cells().size() == 4712,
		"BackgroundWall is visible and covers 4712 cells")
	check(solid != null and solid.light_mask == 2,
		"SolidBlocks has light_mask=2 for non-self-occluding shadows")
	check(ambient != null, "AmbientModulate exists in main.tscn")
	check(props != null and props.get_child_count() == 20, "Props has 20 environment Sprite2D nodes")
	check(torches != null and torches.get_child_count() == 16, "FixedTorches has 16 torch instances")
	check(shadows != null, "ActorShadows exists in main.tscn")

	# 额外生成全种类怪物（含蜘蛛、鬼火、泡泡、骷髅、盾兵、村正、妖精）验证影子覆盖与鬼火排除。
	world.set_ruin_counts(PackedInt32Array([1, 1, 1, 1, 1, 1, 1]), 8.0)
	await physics_frame
	await process_frame
	await process_frame
	if shadows != null:
		shadows.refresh_shadows(0.0)
		check(shadows.has_shadow_for(player), "Player has shadow in main.tscn")
		var hazard_script := load("res://enemies/ruin_hazard.gd")
		var kedama_checked := 0
		var wisp_checked := 0
		var other_monsters_checked := 0
		for child in world.get_children():
			if child is Kedama:
				kedama_checked += 1
				check(shadows.has_shadow_for(child), "Kedama has shadow")
			elif is_instance_of(child, hazard_script):
				if int(child.get("kind")) == hazard_script.Kind.WISP:
					wisp_checked += 1
					check(not shadows.has_shadow_for(child), "Wisp (鬼火) is excluded from casting shadow")
				else:
					other_monsters_checked += 1
					check(shadows.has_shadow_for(child), "RuinHazard non-wisp monster has shadow")
			elif child is EnemyBase:
				other_monsters_checked += 1
				check(shadows.has_shadow_for(child), "EnemyBase monster (%s) has shadow" % child.name)
		check(kedama_checked > 0 and wisp_checked == 1 and other_monsters_checked >= 6,
			"Verified Player, %d Kedama, %d Wisp, and %d other monsters" % [kedama_checked, wisp_checked, other_monsters_checked])
		check(shadows._visible_lights.size() == torches.get_child_count() + 1, "wisp adds one light")
		torches.hide()
		shadows.refresh_shadows()
		check(shadows._visible_lights.size() == 1, "hidden torch container stops contributing")
		torches.show()
		var torch_light := PointLight2D.new()
		torches.add_child(torch_light)
		shadows.refresh_shadows()
		check(torch_light in shadows._visible_lights, "new torch light registered")
		torch_light.queue_free()

		# 清空遗迹怪物后确认对应影子已释放（无泄漏）。
		var before_count := shadows.get_child_count()
		world.set_ruin_counts(PackedInt32Array([0, 0, 0, 0, 0, 0, 0]), 8.0)
		await physics_frame
		await process_frame
		shadows.refresh_shadows(0.0)
		await process_frame
		check(shadows.get_child_count() < before_count,
			"Cleared monsters free their shadow nodes (%d -> %d)" % [before_count, shadows.get_child_count()])
		check(shadows._wisp_lights.is_empty() and shadows._lights.size() == torches.get_child_count(),
			"removed torches and wisps release their registrations")
		var count := shadows.get_child_count()
		var transient := CharacterBody2D.new()
		transient.add_to_group(&"player")
		world.add_child(transient)
		transient.free()
		await process_frame
		check(shadows.get_child_count() == count, "discard actors freed before deferred registration")
		world.set_ruin_counts(PackedInt32Array([1, 1, 1, 1, 1, 1, 1]), 8.0)
		await physics_frame
		await process_frame
		shadows.refresh_shadows(0.0)

	if DisplayServer.get_name() != "headless":
		await _capture(torches, cam)
	print("MAIN LIGHTING PREVIEW: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _capture(torches: Node2D, cam: Camera2D) -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/vfx_previews")
	# 禁用抖动并拍一张上层主场景预览图。
	for t in torches.get_children():
		t.flicker_enabled = false
	cam.set_process(false)
	cam.position = Vector2(0, -40)
	cam.zoom = Vector2(1.5, 1.5)
	cam.force_update_scroll()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/vfx_previews/main_lighting_upper.png")

	cam.position = Vector2(0, 3130)
	cam.force_update_scroll()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/vfx_previews/main_lighting_bottom.png")
