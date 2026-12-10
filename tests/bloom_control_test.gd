extends SceneTree

const CONTROL := preload("res://common/bloom_control.gd")
var checks := 0
var failures := 0

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var sprite := Sprite2D.new()
	sprite.name = "Sprite"
	sprite.position = Vector2(120, 160)
	sprite.z_index = 3
	var original_material := ShaderMaterial.new()
	original_material.shader = load("res://player/pixel_outline.gdshader")
	sprite.material = original_material
	world.add_child(sprite)
	var control := CONTROL.new()
	sprite.add_child(control)
	await process_frame
	check(control.bloom_enabled and control._group == null, "默认开启时不改变渲染路径")
	check(is_equal_approx(control.bloom_strength, 1.0), "默认强度保持原效果")
	control.bloom_strength = 0.2
	check(control._group != null and is_equal_approx(control._group.material.get_shader_parameter("bloom_strength"), 0.2),
		"减弱强度时启用独立材质")
	control.bloom_strength = 0.5
	check(is_equal_approx(control._group.material.get_shader_parameter("bloom_strength"), 0.5), "运行中调整强度立即生效")
	control.bloom_enabled = false
	check(control._group.material.get_shader_parameter("bloom_strength") == 0.0, "开关关闭优先于滑块")
	control.bloom_enabled = true
	check(is_equal_approx(control._group.material.get_shader_parameter("bloom_strength"), 0.5), "重新开启保留滑块值")
	control.bloom_strength = 1.0
	check(control._group == null, "强度恢复为一时恢复原始渲染路径")
	control.bloom_strength = 1.5
	check(is_equal_approx(control._group.material.get_shader_parameter("bloom_strength"), 1.5), "支持增强单个节点泛光")
	var environment := Environment.new()
	environment.glow_hdr_threshold = 1.4
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	world.add_child(world_environment)
	control._process(0)
	check(is_equal_approx(control._group.material.get_shader_parameter("bloom_threshold"), 1.4),
		"材质自动跟随当前视口的泛光阈值")
	control.bloom_strength = 1.0
	control.bloom_enabled = false
	check(control._group != null and control._group.get_parent() == world, "关闭时创建独立合成组")
	check(world.get_node("Sprite") == sprite and sprite.get_parent() == world,
		"原节点路径与场景父子关系保持不变")
	check(sprite.material == original_material, "原始描边材质保持不变")
	check(sprite.position == Vector2(120, 160) and control._group.position == Vector2.ZERO,
		"原节点局部变换保持不变")
	check(control._group.z_index == 3 and sprite.z_index == 3, "绘制顺序与原属性保持一致")
	sprite.z_index = 7
	control._process(0)
	check(control._group.z_index == 7, "运行中调整绘制顺序仍同步")
	control.bloom_enabled = true
	check(control._group == null and sprite.material == original_material, "开启后恢复原渲染路径")
	control.bloom_enabled = false
	var new_parent := Node2D.new()
	world.add_child(new_parent)
	sprite.reparent(new_parent)
	control._process(0)
	await process_frame
	await process_frame
	check(control._group != null and control._group.get_parent() == new_parent, "运行中重挂节点后重新绑定")
	control.bloom_enabled = true
	var container := Node2D.new()
	container.position = Vector2(20, 40)
	world.add_child(container)
	var child := Sprite2D.new()
	container.add_child(child)
	var container_control := CONTROL.new()
	container_control.bloom_enabled = false
	container.add_child(container_control)
	await process_frame
	await process_frame
	check(container_control._bound_target == container and child.get_parent() == container,
		"普通容器节点可统一控制其绘制子节点")
	var top_sprite := Sprite2D.new()
	top_sprite.top_level = true
	container.add_child(top_sprite)
	var top_control := CONTROL.new()
	top_control.bloom_enabled = false
	top_sprite.add_child(top_control)
	await process_frame
	await process_frame
	check(top_control._group.top_level, "独立变换节点保持原有顶层变换语义")
	top_control.bloom_enabled = true
	check(not container_control.bloom_enabled, "不同节点的开关独立，不会相互覆盖")
	container_control.target = child
	await process_frame
	await process_frame
	check(container_control._bound_target == child, "运行中可切换目标节点")
	var source: Node = load("res://player/player.tscn").instantiate()
	var player_control: Node = source.get_node("Sprite/BloomControl")
	check(not player_control.bloom_enabled, "角色场景默认关闭身体泛光")
	check(source.has_node("AnimationPlayer") and source.has_node("Sprite"), "角色动画路径未更改")
	source.free()
	var room: Node = load("res://tests/normal-map-test.tscn").instantiate()
	for path in ["TallVase", "RoundPot", "TwinPots"]:
		var pot_control: Node = room.get_node("Props/" + path + "/BloomControl")
		check(pot_control.bloom_enabled and is_equal_approx(pot_control.bloom_strength, 0.2), "罐子保留弱泛光")
	room.free()
	print("逐节点泛光控制检查：%d 项，%d 项失败" % [checks, failures])
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
