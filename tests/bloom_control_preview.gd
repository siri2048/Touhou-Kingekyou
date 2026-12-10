extends SceneTree

const CONTROL := preload("res://common/bloom_control.gd")
const LIGHT := preload("res://common/attack_light.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CANVAS
	environment.glow_enabled = true
	environment.glow_bloom = 0.0
	environment.glow_normalized = true
	environment.glow_intensity = 0.9
	environment.glow_strength = 1.15
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	environment.glow_hdr_threshold = 1.2
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	world.add_child(world_environment)
	var source: Node = load("res://player/player.tscn").instantiate()
	var body := source.get_node("Sprite") as Sprite2D
	var controls: Array[Node] = []
	for i in range(3):
		var x := 160.0 + i * 320.0
		var square := Sprite2D.new()
		var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		square.texture = ImageTexture.create_from_image(image)
		square.position = Vector2(x, 150)
		world.add_child(square)
		var control := CONTROL.new()
		control.bloom_strength = [0.0, 0.2, 1.0][i]
		square.add_child(control)
		controls.append(control)
		LIGHT.create(world, Color.WHITE, 5.0, 0.6, 0.0, square.position)
		var sprite := Sprite2D.new()
		sprite.texture = body.texture
		sprite.region_enabled = body.region_enabled
		sprite.region_rect = body.region_rect
		sprite.offset = body.offset
		sprite.scale = Vector2.ONE * 3.0
		sprite.position = Vector2(x, 420)
		sprite.material = body.material.duplicate()
		world.add_child(sprite)
		var body_control := CONTROL.new()
		body_control.bloom_strength = [0.0, 0.2, 1.0][i]
		sprite.add_child(body_control)
		controls.append(body_control)
		LIGHT.create(world, Color.WHITE, 5.0, 1.2, 0.0, Vector2(x, 420))
		var label := Label.new()
		label.text = ["强度 0", "强度 0.2", "强度 1"][i]
		label.position = Vector2(x - 68, 30)
		world.add_child(label)
	source.free()
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	var glow_on := root.get_texture().get_image()
	glow_on.save_png("res://.godot/bloom_control_preview.png")
	environment.glow_enabled = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var glow_off := root.get_texture().get_image()
	var excluded_halo := 0.0
	var enabled_halo := 0.0
	var weak_halo := 0.0
	for y in range(110, 190):
		for x in range(95, 115):
			excluded_halo += absf(glow_on.get_pixel(x, y).r - glow_off.get_pixel(x, y).r)
			weak_halo += absf(glow_on.get_pixel(x + 320, y).r - glow_off.get_pixel(x + 320, y).r)
			enabled_halo += absf(glow_on.get_pixel(x + 640, y).r - glow_off.get_pixel(x + 640, y).r)
	print("自身泛光差异：强度零 %.4f，弱泛光 %.4f，原强度 %.4f" % [excluded_halo, weak_halo, enabled_halo])
	var normal_white := glow_on.get_pixel(160, 150).r
	print("关闭节点白色亮度：%.4f" % normal_white)
	var valid := excluded_halo < enabled_halo * 0.03 and enabled_halo > weak_halo \
		and weak_halo > 0.1 and normal_white > 0.9
	# 重新开启全局泛光，并切换单个节点，验证运行时开关。
	environment.glow_enabled = true
	controls[0].bloom_strength = 1.0
	controls[1].bloom_strength = 1.0
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var enabled_again := root.get_texture().get_image()
	valid = valid and enabled_again.get_pixel(108, 150).r > glow_on.get_pixel(108, 150).r + 0.01
	print("逐节点实际渲染检查：%s" % ("通过" if valid else "失败"))
	quit(0 if valid else 1)
