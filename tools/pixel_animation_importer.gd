class_name PixelAnimationImporter
extends RefCounted

## 从 blender/render_pixel_spritesheet.py 导出的 JSON + 图集一键生成 CanvasTexture 与 AnimationLibrary。

const TRACK_PROP_TEXTURE := ":texture"
const TRACK_PROP_REGION_ENABLED := ":region_enabled"
const TRACK_PROP_REGION_RECT := ":region_rect"
const TRACK_PROP_OFFSET := ":offset"


static func import_directory(
	dir_res_path: String,
	library_res_path: String,
	sprite_node_name: String = "Sprite"
) -> Dictionary:
	var dir := DirAccess.open(dir_res_path)
	if dir == null:
		return {"ok": false, "error": "Directory not found: " + dir_res_path}

	var json_files: Array[String] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.ends_with("_atlas.json"):
			json_files.append(dir_res_path.path_join(fname))
		fname = dir.get_next()
	dir.list_dir_end()
	json_files.sort()

	if json_files.is_empty():
		return {"ok": false, "error": "No *_atlas.json files found in: " + dir_res_path}

	var results: Array[Dictionary] = []
	for json_path in json_files:
		var res := import_from_json(json_path, library_res_path, sprite_node_name, false)
		if not bool(res.get("ok", false)):
			return res
		results.append(res)

	return {
		"ok": true,
		"imported": results,
		"library_path": library_res_path,
	}


static func import_from_json(
	json_res_path: String,
	library_res_path: String,
	sprite_node_name: String = "Sprite",
	refresh_single_frame_idle: bool = true
) -> Dictionary:
	if not FileAccess.file_exists(json_res_path):
		return {"ok": false, "error": "JSON file not found: " + json_res_path}

	var raw_text := FileAccess.get_file_as_string(json_res_path)
	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Invalid JSON object in: " + json_res_path}

	var data: Dictionary = parsed as Dictionary
	var frames: Array = data.get("frames", [])
	if frames.is_empty():
		return {"ok": false, "error": "JSON contains no frames: " + json_res_path}

	var base_dir := json_res_path.get_base_dir()
	var diffuse_rel := String(data.get("diffuse", ""))
	if diffuse_rel.is_empty():
		return {"ok": false, "error": "JSON missing diffuse path: " + json_res_path}
	var diffuse_path := base_dir.path_join(diffuse_rel)
	var diffuse_tex := ResourceLoader.load(diffuse_path, "", ResourceLoader.CACHE_MODE_REPLACE) as Texture2D
	if diffuse_tex == null:
		return {"ok": false, "error": "Failed to load diffuse texture: " + diffuse_path}

	var normal_tex: Texture2D = null
	var normal_rel := String(data.get("normal", ""))
	if not normal_rel.is_empty():
		var normal_path := base_dir.path_join(normal_rel)
		normal_tex = ResourceLoader.load(normal_path, "", ResourceLoader.CACHE_MODE_REPLACE) as Texture2D

	var anim_name := String(data.get("animation", "run"))
	var canvas_stem := json_res_path.get_file().get_basename().trim_suffix("_atlas")
	var canvas_path := base_dir.path_join(canvas_stem + "_canvas.tres")
	var canvas_tex := CanvasTexture.new()
	canvas_tex.diffuse_texture = diffuse_tex
	if normal_tex != null:
		canvas_tex.normal_texture = normal_tex
	canvas_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var canvas_err := ResourceSaver.save(canvas_tex, canvas_path)
	if canvas_err != OK:
		return {"ok": false, "error": "Failed saving CanvasTexture (%d): %s" % [canvas_err, canvas_path]}
	canvas_tex = ResourceLoader.load(canvas_path, "", ResourceLoader.CACHE_MODE_REPLACE) as CanvasTexture

	var lib: AnimationLibrary = null
	if ResourceLoader.exists(library_res_path):
		lib = ResourceLoader.load(library_res_path, "", ResourceLoader.CACHE_MODE_REPLACE) as AnimationLibrary
	if lib == null:
		lib = AnimationLibrary.new()

	var fps := maxf(1.0, float(data.get("fps", 25.0)))
	var loop := bool(data.get("loop", true))
	var anim := _build_animation(frames, fps, loop, canvas_tex, sprite_node_name)
	var anim_key := StringName(anim_name)
	if lib.has_animation(anim_key):
		lib.remove_animation(anim_key)
	lib.add_animation(anim_key, anim)

	if refresh_single_frame_idle and anim_name != "idle":
		var should_write_idle := true
		if lib.has_animation(&"idle"):
			var existing_idle := lib.get_animation(&"idle")
			if existing_idle != null and existing_idle.get_track_count() >= 3:
				# The importer creates fallback idle poses at 1 FPS.
				should_write_idle = (
					existing_idle.track_get_key_count(2) <= 1
					and is_equal_approx(existing_idle.step, 1.0)
				)
		if should_write_idle:
			var idle_anim := _build_animation([frames[0]], 1.0, true, canvas_tex, sprite_node_name)
			if lib.has_animation(&"idle"):
				lib.remove_animation(&"idle")
			lib.add_animation(&"idle", idle_anim)

	var lib_err := ResourceSaver.save(lib, library_res_path)
	if lib_err != OK:
		return {"ok": false, "error": "Failed saving AnimationLibrary (%d): %s" % [lib_err, library_res_path]}

	return {
		"ok": true,
		"animation": anim_name,
		"frames": frames.size(),
		"fps": fps,
		"canvas_path": canvas_path,
		"library_path": library_res_path,
		"first_rect": _parse_rect(frames[0].get("rect", [0, 0, 1, 1])),
		"first_offset": _parse_vec2(frames[0].get("offset", [0.0, 0.0])),
	}


static func _build_animation(
	frames: Array,
	fps: float,
	loop: bool,
	canvas_tex: Texture2D,
	sprite_node_name: String
) -> Animation:
	var anim := Animation.new()
	anim.length = float(frames.size()) / fps
	anim.step = 1.0 / fps
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE

	var t_tex := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t_tex, sprite_node_name + TRACK_PROP_TEXTURE)
	anim.value_track_set_update_mode(t_tex, Animation.UPDATE_DISCRETE)
	anim.track_set_interpolation_type(t_tex, Animation.INTERPOLATION_NEAREST)
	anim.track_insert_key(t_tex, 0.0, canvas_tex)

	var t_reg_en := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t_reg_en, sprite_node_name + TRACK_PROP_REGION_ENABLED)
	anim.value_track_set_update_mode(t_reg_en, Animation.UPDATE_DISCRETE)
	anim.track_set_interpolation_type(t_reg_en, Animation.INTERPOLATION_NEAREST)
	anim.track_insert_key(t_reg_en, 0.0, true)

	var t_rect := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t_rect, sprite_node_name + TRACK_PROP_REGION_RECT)
	anim.value_track_set_update_mode(t_rect, Animation.UPDATE_DISCRETE)
	anim.track_set_interpolation_type(t_rect, Animation.INTERPOLATION_NEAREST)

	var t_off := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t_off, sprite_node_name + TRACK_PROP_OFFSET)
	anim.value_track_set_update_mode(t_off, Animation.UPDATE_DISCRETE)
	anim.track_set_interpolation_type(t_off, Animation.INTERPOLATION_NEAREST)

	for i in range(frames.size()):
		var fr: Dictionary = frames[i] as Dictionary
		var t := float(i) / fps
		anim.track_insert_key(t_rect, t, _parse_rect(fr.get("rect", [0, 0, 1, 1])))
		anim.track_insert_key(t_off, t, _parse_vec2(fr.get("offset", [0.0, 0.0])))

	return anim


static func _parse_rect(arr: Array) -> Rect2:
	return Rect2(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))


static func _parse_vec2(arr: Array) -> Vector2:
	return Vector2(float(arr[0]), float(arr[1]))
