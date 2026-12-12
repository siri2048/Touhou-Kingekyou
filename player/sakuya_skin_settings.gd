extends RefCounted

const CONFIG_PATH := "user://sakuya_skin.cfg"


static func load_classic() -> bool:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return false
	var classic: Variant = config.get_value("sakuya", "classic_skin", false)
	return classic is bool and classic


static func save_classic(classic: bool) -> Error:
	var config := ConfigFile.new()
	config.set_value("sakuya", "classic_skin", classic)
	return config.save(CONFIG_PATH)
