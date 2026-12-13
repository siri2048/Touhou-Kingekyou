extends RefCounted

var _tween: Tween


static func hit_direction(victim: Node2D, attacker: Node2D, incoming: Vector2) -> Vector2:
	if not incoming.is_zero_approx():
		return incoming.normalized()
	if is_instance_valid(attacker) and not victim.global_position.is_equal_approx(attacker.global_position):
		return attacker.global_position.direction_to(victim.global_position)
	return Vector2.UP


func play(sprite: Sprite2D, direction: Vector2, color: Color, duration: float, distance: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = _flash(sprite, direction, color, duration, distance)


static func _flash(sprite: Sprite2D, direction: Vector2, color: Color, duration: float, distance: float) -> Tween:
	if not is_instance_valid(sprite):
		return null
	var material := sprite.material as ShaderMaterial
	if material == null:
		return null
	if duration <= 0.0:
		material.set_shader_parameter(&"flash_amount", 0.0)
		material.set_shader_parameter(&"hit_recoil", Vector2.ZERO)
		return null
	var offset := sprite.to_local(sprite.global_position + direction * distance)
	material.set_shader_parameter(&"flash_color", color)
	material.set_shader_parameter(&"flash_amount", 1.0)
	material.set_shader_parameter(&"hit_recoil", offset)
	# 死亡后玩家节点停止处理，最后一击的闪光仍会自然结束。
	var tween := sprite.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tween.set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, ^"shader_parameter/flash_amount", 0.0, duration)
	tween.tween_property(material, ^"shader_parameter/hit_recoil", Vector2.ZERO, duration)
	return tween


static func defeat_pose(sprite: Sprite2D, direction: Vector2, color: Color, flash_duration: float) -> void:
	if not is_instance_valid(sprite) or sprite.texture == null or not sprite.material is ShaderMaterial:
		return
	var scene := sprite.get_tree().current_scene
	if scene == null:
		return
	# 只留下当前绘制帧，原角色的碰撞、攻击和死亡事件照常结束。
	var pose := sprite.duplicate(0) as Sprite2D
	# A copy created during time stop must inherit the scene freeze, not copy
	# the source sprite's temporary PROCESS_MODE_DISABLED permanently.
	pose.process_mode = Node.PROCESS_MODE_INHERIT
	pose.material = sprite.material.duplicate()
	pose.add_to_group(&"enemy_defeat_poses")
	scene.add_child(pose)
	pose.global_transform = sprite.global_transform
	var material := pose.material as ShaderMaterial
	material.set_shader_parameter(&"hit_recoil", Vector2.ZERO)
	_flash(pose, direction, color, flash_duration, 0.0)
	var duration := 0.20
	var target := pose.global_position + direction * 14.0 + Vector2(0.0, -6.0)
	# 个人空间会禁用被复制的精灵。淡出与闪光一样只随场景树暂停，确保回收残影。
	var fade := pose.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	fade.set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade.tween_property(pose, ^"global_position", target, duration)
	fade.tween_property(pose, ^"scale", pose.scale * 0.86, duration)
	fade.tween_property(pose, ^"modulate:a", 0.0, duration).set_delay(0.03)
	fade.chain().tween_callback(pose.queue_free)
