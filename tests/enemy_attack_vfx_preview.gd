extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_CANVAS
	environment.environment.glow_enabled = true
	environment.environment.glow_hdr_threshold = 1.2
	world.add_child(environment)
	var cuts: Array[Node] = []
	for i in range(3):
		var enemy: Node2D = load("res://enemies/enemy_melee.tscn").instantiate()
		enemy.position = Vector2(180 + 300 * i, 320)
		world.add_child(enemy)
		enemy.set_physics_process(false)
		enemy._facing = -1.0 if i == 2 else 1.0
		if i == 0:
			enemy.phase = 1
			enemy._attack_vfx.advance(1, 0.04, 1.0)
		else:
			enemy.weapon.attack_direction = Vector2(enemy._facing, 0)
			enemy.weapon.activate()
			enemy.phase = 2
			enemy._attack_vfx.advance(2, 0.16, enemy._facing)
			var cut: Node = get_nodes_in_group("enemy_attack_trails").back()
			cut.set_process(false)
			cuts.append(cut)
		var label := Label.new()
		label.text = ["蓄力", "向右挥砍", "向左挥砍"][i]
		label.position = Vector2(130 + i * 300, 180)
		world.add_child(label)
	await create_timer(0.15).timeout
	for i in range(7):
		for cut in cuts:
			cut.advance(1.0 / 90.0)
		await create_timer(1.0 / 60.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/enemy_attack_vfx.png")
	quit()
