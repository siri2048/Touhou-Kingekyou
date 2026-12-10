@tool
extends EditorScript

const Importer := preload("res://tools/pixel_animation_importer.gd")

const DEFAULT_DIR := "res://assets/characters/sakuya"
const DEFAULT_LIBRARY := "res://assets/characters/sakuya/sakuya_animations.tres"
const DEFAULT_SPRITE_NODE := "Sprite"


func _run() -> void:
	var res := Importer.import_directory(DEFAULT_DIR, DEFAULT_LIBRARY, DEFAULT_SPRITE_NODE)
	if not bool(res.get("ok", false)):
		push_error("One-click import failed: " + String(res.get("error", "unknown")))
		return
	var fs := EditorInterface.get_resource_filesystem()
	if fs != null:
		fs.scan()
	for item in res.get("imported", []):
		var entry := item as Dictionary
		print(
			"IMPORTED ANIMATION: %s (%d frames, %.2f fps) -> %s"
			% [String(entry.animation), int(entry.frames), float(entry.fps), String(entry.library_path)]
		)
