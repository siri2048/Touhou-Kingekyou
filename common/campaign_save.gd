extends RefCounted

const VERSION := 2
const SLOT_COUNT := 3
const MAIN_SCENE := "res://level/main.tscn"
# Version 1 saves previously used these paths as their stage identifiers.
const LEGACY_LEVEL_SCENES := [
	"res://level/level1/main.tscn",
	"res://level/level2/main.tscn",
	"res://level/level3/main.tscn",
]
const LEVEL_NAMES := ["间歇泉竖井", "地底风穴", "灼热地狱"]
# Version 1 only required pickups authored in the stage being saved.
const LEGACY_PICKUP_SKILLS := [0b001, 0b110, 0b000]
# 上到下。第二、三个地图节点都回到风穴，一个在入口，一个在出口附近。
const MAP_CHECKPOINTS := [[0, "Point1"], [1, "Point1"], [1, "Point7"]]

static var save_path := "user://campaign.cfg"
static var active_slot := 0
static var _entry_stage := 0
static var _entry_skills := 0
static var _pending: Dictionary = {}
static var _seen_monsters := PackedStringArray()
static var _checkpoints: Dictionary = {}
static var _collected_items: Dictionary = {}


static func begin_new_game() -> void:
	_pending.clear()
	_seen_monsters.clear()
	_checkpoints.clear()
	_collected_items.clear()
	active_slot = 0
	_entry_stage = 0
	_entry_skills = 0


static func open_stage(tree: SceneTree, index: int, starting_skills := 0) -> Error:
	if index < 0 or index >= LEVEL_NAMES.size():
		return ERR_INVALID_PARAMETER
	var result := tree.change_scene_to_file(MAIN_SCENE)
	if result == OK:
		_entry_stage = index
		_entry_skills = starting_skills
		_pending = {}
		tree.paused = false
	return result


static func take_entry_stage() -> int:
	var index := _entry_stage
	_entry_stage = 0
	return index


static func take_entry_skills() -> int:
	var skills := _entry_skills
	_entry_skills = 0
	return skills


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
	if file.load(path) != OK:
		return {}
	var version: Variant = file.get_value("save", "version", 0)
	if version not in [1, VERSION]:
		return {}
	var data: Variant = file.get_value("save", "progress", {})
	if not data is Dictionary or not _valid_progress(data):
		return {}
	data["stage"] = _progress_stage(data)
	data["scene"] = MAIN_SCENE
	if version == 1:
		_migrate_legacy_skills(data)
	if version == 1 or not data.get("collectibles") is Dictionary:
		_migrate_legacy_collectibles(data)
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
	var checkpoints := _checkpoints.duplicate()
	var index := _checkpoint_index(data)
	if index != -1:
		checkpoints[index] = _checkpoint_snapshot(data)
	data["checkpoints"] = checkpoints
	var collectibles := _merge_collected_items(_collected_items, data.get("collectibles", data))
	data["collectibles"] = collectibles
	data["saved_at"] = Time.get_datetime_string_from_system(false, true)
	data["save_order"] = _save_order(read_slot(latest_slot())) + 1
	data["seen_monsters"] = _seen_monsters.duplicate()
	var result := _write_slot(path, data)
	if result == OK:
		active_slot = slot
		_checkpoints = checkpoints
		_collected_items = collectibles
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


static func load_into(tree: SceneTree, slot: int, fade_in := false) -> Error:
	var path := slot_path(slot)
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var data := read_slot(slot)
	if data.is_empty():
		return ERR_FILE_CORRUPT if FileAccess.file_exists(path) else ERR_FILE_NOT_FOUND
	var result := open_stage(tree, data["stage"], data.get("unlocked_skills", 0))
	if result == OK:
		_pending = data
		_pending["fade_in_on_load"] = fade_in
		_seen_monsters = data["seen_monsters"].duplicate()
		_checkpoints = _read_checkpoints(data)
		var saved_collectibles: Dictionary = data["collectibles"]
		_collected_items = _merge_collected_items(saved_collectibles, _collected_items) \
			if slot == active_slot else saved_collectibles
		active_slot = slot
	return result


static func has_checkpoint(index: int) -> bool:
	return _checkpoints.has(index)


static func revive_at_checkpoint(tree: SceneTree, index: int) -> Error:
	if not has_checkpoint(index):
		return ERR_DOES_NOT_EXIST
	var data: Dictionary = _checkpoints[index]
	var result := open_stage(tree, data["stage"], data.get("unlocked_skills", 0))
	if result == OK:
		_pending = data.duplicate(true)
		_pending["fade_in_on_load"] = true
	return result


static func _checkpoint_index(data: Dictionary) -> int:
	return MAP_CHECKPOINTS.find([data.get("stage"), data.get("checkpoint")])


static func _checkpoint_snapshot(data: Dictionary) -> Dictionary:
	var snapshot := data.duplicate()
	# 快照只包含单个复活点的进度，避免保存时把整份地图历史重复嵌入。
	for key in ["checkpoints", "collectibles", "seen_monsters", "saved_at", "save_order"]:
		snapshot.erase(key)
	return snapshot


static func _read_checkpoints(data: Dictionary) -> Dictionary:
	var checkpoints := {}
	var stored: Variant = data.get("checkpoints")
	if stored is Dictionary:
		for index in MAP_CHECKPOINTS.size():
			var snapshot: Variant = stored.get(index)
			if snapshot is Dictionary and _valid_progress(snapshot) and _checkpoint_index(snapshot) == index:
				checkpoints[index] = _checkpoint_snapshot(snapshot)
	var index := _checkpoint_index(data)
	if index != -1 and not checkpoints.has(index):
		checkpoints[index] = _checkpoint_snapshot(data)
	return checkpoints


static func _migrate_legacy_skills(data: Dictionary) -> void:
	var checkpoints := _read_checkpoints(data)
	var records := checkpoints.values()
	records.append(data)
	var earned_by_stage := PackedInt32Array([0, 0, 0])
	for record: Dictionary in records:
		var stage := _progress_stage(record)
		var old_skills: Variant = record.get("unlocked_skills", 0)
		var earned: int = (old_skills & LEGACY_PICKUP_SKILLS[stage]) if old_skills is int else 0
		record["unlocked_skills"] = earned
		earned_by_stage[stage] |= earned
	for record: Dictionary in records:
		for earlier_stage in _progress_stage(record):
			record["unlocked_skills"] |= earned_by_stage[earlier_stage]
	data["checkpoints"] = checkpoints


static func _migrate_legacy_collectibles(data: Dictionary) -> void:
	var checkpoints := _read_checkpoints(data)
	var records := checkpoints.values()
	records.append(data)
	var collectibles := {}
	for record: Dictionary in records:
		var paths := PackedStringArray()
		var saved: Variant = record.get("strawberries")
		if saved is PackedStringArray:
			for path: String in saved:
				if path.begins_with("../"):
					paths.append(path.trim_prefix("../"))
				else:
					paths.append("Level%d/%s" % [_progress_stage(record) + 1, path])
		record["strawberries"] = paths
		collectibles = _merge_collected_items(collectibles, record)
	data["checkpoints"] = checkpoints
	data["collectibles"] = collectibles


static func collected_items(progress: Dictionary) -> Dictionary:
	return _merge_collected_items(progress, _collected_items)


static func record_collected_items(progress: Dictionary) -> void:
	_collected_items = collected_items(progress)
	if active_slot == 0:
		return
	var data := read_slot(active_slot)
	if data.is_empty():
		return
	# Keep the checkpoint's position, remaining life, and save order intact.
	data["collectibles"] = _collected_items
	var result := _write_slot(slot_path(active_slot), data)
	if result != OK:
		push_warning("Could not save collected items: %s" % error_string(result))


static func _merge_collected_items(first: Dictionary, second: Dictionary) -> Dictionary:
	var result := {}
	for key in ["strawberries", "max_health_pickups"]:
		var paths := PackedStringArray()
		for record: Dictionary in [first, second]:
			var saved: Variant = record.get(key)
			if saved is PackedStringArray:
				for path: String in saved:
					if not paths.has(path):
						paths.append(path)
		result[key] = paths
	var max_lives := maxi(int(first.get("max_lives", 0)), int(second.get("max_lives", 0)))
	if max_lives > 0:
		result["max_lives"] = max_lives
	result["unlocked_skills"] = int(first.get("unlocked_skills", 0)) | int(second.get("unlocked_skills", 0))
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
