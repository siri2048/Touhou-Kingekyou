extends SceneTree

const Importer := preload("res://tools/pixel_animation_importer.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var dir_path := "res://assets/characters/sakuya"
	var json_path := ""
	var library_path := "res://assets/characters/sakuya/sakuya_animations.tres"
	var sprite_node := "Sprite"

	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var arg := args[i]
		if arg == "--dir" and i + 1 < args.size():
			dir_path = args[i + 1]
			i += 2
		elif arg == "--json" and i + 1 < args.size():
			json_path = args[i + 1]
			i += 2
		elif arg == "--library" and i + 1 < args.size():
			library_path = args[i + 1]
			i += 2
		elif arg == "--sprite-node" and i + 1 < args.size():
			sprite_node = args[i + 1]
			i += 2
		else:
			i += 1

	if not json_path.is_empty():
		var res := Importer.import_from_json(json_path, library_path, sprite_node)
		if not bool(res.get("ok", false)):
			push_error("IMPORT FAILED: " + String(res.get("error", "unknown")))
			quit(1)
			return
		print(
			"IMPORTED ANIMATION: %s (%d frames, %.2f fps) -> %s | %s"
			% [
				String(res.animation),
				int(res.frames),
				float(res.fps),
				String(res.canvas_path),
				String(res.library_path),
			]
		)
		quit(0)
		return

	var batch_res := Importer.import_directory(dir_path, library_path, sprite_node)
	if not bool(batch_res.get("ok", false)):
		push_error("BATCH IMPORT FAILED: " + String(batch_res.get("error", "unknown")))
		quit(1)
		return

	for item in batch_res.get("imported", []):
		var res := item as Dictionary
		print(
			"IMPORTED ANIMATION: %s (%d frames, %.2f fps) -> %s | %s"
			% [
				String(res.animation),
				int(res.frames),
				float(res.fps),
				String(res.canvas_path),
				String(res.library_path),
			]
		)
	quit(0)
