extends SceneTree

const HeartBarScript := preload("res://ui/heart_bar.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred(&"_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)


func _run() -> void:
	var bar := HeartBarScript.new()
	bar.size = Vector2(220.0, 26.0)
	root.add_child(bar)
	await process_frame

	# 1. 验证使用 heart.png 左右两个 14x13 区域作为满心与空心贴图。
	check(bar._full_texture != null and bar._empty_texture != null,
		"HeartBar initializes full and empty AtlasTextures")
	check(bar._full_texture.atlas.resource_path == "res://assets/ui/heart.png"
		and bar._full_texture.region == Rect2(0.0, 0.0, 14.0, 13.0),
		"full heart uses left 14x13 region of assets/ui/heart.png")
	check(bar._empty_texture.atlas.resource_path == "res://assets/ui/heart.png"
		and bar._empty_texture.region == Rect2(14.0, 0.0, 14.0, 13.0),
		"empty heart uses right 14x13 region of assets/ui/heart.png")

	# 2. 验证常规上限（3、5）使用等间隔单行排布。
	bar.set_lives(2, 3)
	check(bar.get_child_count() == 3 and not bar.is_overlapping,
		"3 lives fit without overlapping")
	check(is_equal_approx(bar.current_step_x, bar.heart_size.x + bar.heart_spacing),
		"non-overlapping mode uses heart_size.x + heart_spacing")
	check(bar.is_heart_filled(0) and bar.is_heart_filled(1) and not bar.is_heart_filled(2),
		"2/3 lives displays 2 full hearts and 1 empty heart")
	var all_single_row := true
	for child in bar.get_children():
		if (child as Control).position.y != 0.0:
			all_single_row = false
	check(all_single_row, "all 3 hearts stay on a single row (y == 0)")

	bar.set_lives(5, 5)
	check(bar.get_child_count() == 5 and not bar.is_overlapping,
		"5 lives fit evenly in 220px width")

	# 3. 验证大上限（12、25）自动切换为单行叠放且不超出宽度。
	bar.set_lives(9, 12)
	check(bar.get_child_count() == 12 and bar.is_overlapping and bar.current_step_x < bar.heart_size.x,
		"12 lives switch to overlapping mode in 220px width")
	var last_12 := bar.get_child(11) as Control
	var single_row_12 := true
	for child in bar.get_children():
		if (child as Control).position.y != 0.0:
			single_row_12 = false
	check(single_row_12 and last_12.position.x + last_12.size.x <= bar.size.x + 1.0,
		"overlapping 12 hearts remain on a single row inside bounds")
	check(bar.is_heart_filled(8) and not bar.is_heart_filled(9),
		"9/12 lives fills indices 0..8 and empties 9..11")
	check(bar.get_child(0).z_index > bar.get_child(1).z_index and bar.get_child(11).z_index == 0,
		"overlapping hearts draw left hearts on top of right hearts")

	bar.set_lives(25, 25)
	var last_25 := bar.get_child(24) as Control
	check(bar.get_child_count() == 25 and bar.is_overlapping
		and last_25.position.x + last_25.size.x <= bar.size.x + 1.0,
		"25 hearts compress into a single row inside bounds")

	# 4. 验证血量上限动态变动：3 -> 15 -> 4。
	bar.set_lives(3, 3)
	check(bar.get_child_count() == 3 and not bar.is_overlapping, "reset to 3 lives uses equal spacing")
	bar.set_lives(10, 15)
	check(bar.get_child_count() == 15 and bar.is_overlapping
		and bar.is_heart_filled(9) and not bar.is_heart_filled(10),
		"expanding max lives 3 -> 15 switches to overlapping")
	bar.set_lives(3, 4)
	await process_frame
	check(bar.get_child_count() == 4 and not bar.is_overlapping
		and bar.is_heart_filled(2) and not bar.is_heart_filled(3),
		"shrinking max lives 15 -> 4 restores equal spacing and trims extra nodes")

	# 5. 验证槽位坐标预测（常规与叠放模式）与实际排版一致。
	var pred_5 := bar.predict_heart_slot_local_position(4, 5)
	bar.set_lives(5, 5)
	check(pred_5.is_equal_approx((bar.get_child(4) as Control).position),
		"predict_heart_slot_local_position matches non-overlapping layout (index=4, cap=5)")
	var pred_12 := bar.predict_heart_slot_local_position(11, 12)
	bar.set_lives(12, 12)
	check(pred_12.is_equal_approx((bar.get_child(11) as Control).position),
		"predict_heart_slot_local_position matches overlapping layout (index=11, cap=12)")

	print("HEART BAR: %d checks, %d failures" % [checks, failures])
	bar.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
