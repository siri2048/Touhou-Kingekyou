extends RefCounted

const VERSION := 1
const SLOT_COUNT := 3
const MAIN_SCENE := "res://level/main.tscn"
# Version 1 saves previously used these paths as their stage identifiers.
const LEGACY_LEVEL_SCENES := [
	"res://level/level1/main.tscn",
	"res://level/level2/main.tscn",
	"res://level/level3/main.tscn",
]
const LEVEL_NAMES := ["间歇泉竖井", "地底风穴", "灼热地狱"]

static var save_path := "user://campaign.cfg"
static var active_slot := 0
static var _entry_stage := 0
static var _pending: Dictionary = {}
static var _seen_monsters := PackedStringArray()


static func begin_new_game() -> void:
	_pending.clear()
	_seen_monsters.clear()
	active_slot = 0
	_entry_stage = 0


static func open_stage(tree: SceneTree, index: int) -> Error:
	if index < 0 or index >= LEVEL_NAMES.size():
		return ERR_INVALID_PARAMETER
	var result := tree.change_scene_to_file(MAIN_SCENE)
	if result == OK:
		_entry_stage = index
	return result


static func take_entry_stage() -> int:
	var index := _entry_stage
	_entry_stage = 0
	return index


static func slot_path(slot: int) -> String:
	if slot < 1 or slot > SLOT_COUNT:
		return ""
	# 槽位 1 沿用原来的文件，不需要移动或复制已有存档。
	return save_path if slot == 1 else "%s_%d.cfg" % [save_path.get_basename(), slot]


static func read_slot(slot: int) -> Dictionary:
	var path := slot_path(slot)
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var file := ConfigFile.new()
	if file.load(path) != OK or file.get_value("save", "version", 0) != VERSION:
		return {}
	var data: Variant = file.get_value("save", "progress", {})
	if not data is Dictionary or not _valid_progress(data):
		return {}
	data["stage"] = _progress_stage(data)
	data["scene"] = MAIN_SCENE
	var seen: Variant = file.get_value("save", "seen_monsters", PackedStringArray())
	data["seen_monsters"] = seen if seen is PackedStringArray else PackedStringArray()
	return data


static func save(slot: int, progress: Dictionary) -> Error:
	var path := slot_path(slot)
	if path.is_empty() or not _valid_progress(progress):
		return ERR_INVALID_DATA
	var data := progress.duplicate()
	data["stage"] = _progress_stage(data)
	data["scene"] = MAIN_SCENE
	data["saved_at"] = Time.get_datetime_string_from_system(false, true)
	data["save_order"] = _save_order(read_slot(latest_slot())) + 1
	data["seen_monsters"] = _seen_monsters.duplicate()
	var result := _write_slot(path, data)
	if result == OK:
		active_slot = slot
	return result


static func autosave_slot() -> int:
	if active_slot != 0:
		return active_slot
	var oldest_slot := 1
	var oldest_order := -1
	for slot in range(1, SLOT_COUNT + 1):
		var data := read_slot(slot)
		if data.is_empty():
			return slot
		var order := _save_order(data)
		if oldest_order < 0 or order < oldest_order:
			oldest_slot = slot
			oldest_order = order
	return oldest_slot


static func latest_slot() -> int:
	var newest_slot := 0
	var newest_order := -1
	for slot in range(1, SLOT_COUNT + 1):
		var data := read_slot(slot)
		if data.is_empty():
			continue
		var order := _save_order(data)
		if order > newest_order:
			newest_slot = slot
			newest_order = order
	return newest_slot


static func _save_order(data: Dictionary) -> int:
	var order: Variant = data.get("save_order", 0)
	return maxi(0, order) if order is int else 0


static func load_into(tree: SceneTree, slot: int) -> Error:
	var path := slot_path(slot)
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var data := read_slot(slot)
	if data.is_empty():
		return ERR_FILE_CORRUPT if FileAccess.file_exists(path) else ERR_FILE_NOT_FOUND
	var result := open_stage(tree, data["stage"])
	if result == OK:
		_pending = data
		_seen_monsters = data["seen_monsters"].duplicate()
		active_slot = slot
		tree.paused = false
	return result


static func take_pending(stage: int) -> Dictionary:
	if _pending.get("stage", -1) != stage:
		return {}
	var data := _pending
	_pending = {}
	return data


## Returns true only on the first encounter with this stable monster/variant ID.
static func mark_monster_seen(monster_id: String) -> bool:
	if monster_id.is_empty() or monster_id in _seen_monsters:
		return false
	_seen_monsters.append(monster_id)
	if active_slot != 0:
		var data := read_slot(active_slot)
		if not data.is_empty():
			data["seen_monsters"] = _seen_monsters.duplicate()
			var result := _write_slot(slot_path(active_slot), data)
			if result != OK:
				push_warning("Could not update monster encounters: %s" % error_string(result))
	return true


static func _valid_progress(data: Dictionary) -> bool:
	var position: Variant = data.get("position")
	var velocity: Variant = data.get("velocity")
	return _progress_stage(data) >= 0 \
		and position is Vector2 and position.is_finite() \
		and velocity is Vector2 and velocity.is_finite() \
		and data.get("lives", 0) is int and data["lives"] > 0 \
		and data.get("score", -1) is int and data["score"] >= 0 \
		and data.get("face_right") is bool \
		and data.get("defeated") is PackedStringArray \
		and _valid_meter(data.get("energy")) and _valid_meter(data.get("dash"))


static func _progress_stage(data: Dictionary) -> int:
	var scene: Variant = data.get("scene")
	if not scene is String:
		return -1
	if scene == MAIN_SCENE:
		var stage: Variant = data.get("stage")
		return stage if stage is int and stage >= 0 and stage < LEVEL_NAMES.size() else -1
	return LEGACY_LEVEL_SCENES.find(scene.to_lower())


static func _valid_meter(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= 0.0


static func _write_slot(path: String, data: Dictionary) -> Error:
	var progress := data.duplicate()
	var seen: PackedStringArray = progress["seen_monsters"]
	progress.erase("seen_monsters")
	var file := ConfigFile.new()
	file.set_value("save", "version", VERSION)
	file.set_value("save", "progress", progress)
	file.set_value("save", "seen_monsters", seen)
	var temp_path := path + ".tmp"
	var result := file.save(temp_path)
	if result != OK:
		return result
	result = DirAccess.rename_absolute(temp_path, path)
	if result != OK:
		DirAccess.remove_absolute(temp_path)
	return result
