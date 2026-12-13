extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(value: bool, text: String) -> void:
	if not value:
		failures += 1
		push_error(text)
func run() -> void:
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	for path in ["res://enemies/enemy_melee.tscn", "res://enemies/ruin_fighter.tscn"]:
		var enemy: Node2D = load(path).instantiate()
		world.add_child(enemy)
		enemy.set_physics_process(false)
		if enemy.has_method("_begin_swing"):
			enemy._begin_windup(enemy.Strike.RUSH)
			enemy._phase_time = 0.1
			enemy._update_pose()
			check(enemy._tip_glow.visible and enemy._attack_vfx == null, "骷髅只创建专属刀尖高光")
			enemy._begin_swing()
			var slash: SlashVisual = enemy._active_slash
			var strike_size: Vector2 = enemy._weapon_shape.size
			slash.advance_active(0.08)
			check(slash.mesh != null and get_nodes_in_group("enemy_attack_trails").is_empty(), "骷髅只生成专属刀光")
			check(enemy._weapon_shape.size == strike_size, "刀光不改变命中范围")
			enemy.on_parried(null)
			check(slash.released and not enemy.weapon.active, "弹反立即停止挥砍")
			slash.advance_tail(0.1)
			check(slash.trail_opacity < 1.0, "弹反后原刀光独立淡出")
			slash.advance_tail(0.5)
			check(slash.is_queued_for_deletion(), "专属刀光结束后释放")
			enemy.queue_free()
			await process_frame
			continue
		var size: Vector2 = enemy._weapon_shape.size
		enemy.phase = 1
		enemy._phase_time = 0.1
		enemy._attack_vfx.advance(1, 0.1, 1.0)
		check(enemy._attack_vfx._charge.visible, "前摇有明确蓄力提示")
		enemy.weapon.attack_direction = Vector2.RIGHT
		enemy.weapon.activate()
		enemy.phase = 2
		enemy._attack_vfx.advance(2, 0.16, 1.0)
		var trails := get_nodes_in_group("enemy_attack_trails")
		var cut: Node2D = trails.back()
		cut.set_process(false)
		cut.advance(0.08)
		check(cut.mesh != null and cut._history.size() > 2, "挥砍生成历史顶点条带")
		check(enemy._weapon_shape.size == size, "视觉不修改原攻击判定")
		enemy.weapon.deactivate()
		var last_tip: Vector2 = cut._history[0]
		cut.advance(0.01)
		check(cut._history[0] == last_tip, "攻击被取消后不继续补完未挥出的路径")
		cut.advance(0.1)
		check(cut.material.get_shader_parameter("trail_opacity") < 1.0, "停手后独立淡出")
		cut.advance(0.5)
		check(cut.is_queued_for_deletion(), "特效结束自动回收")
		enemy.queue_free()
		await process_frame
	print("敌方攻击特效：12 项，%d 项失败" % failures)
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
