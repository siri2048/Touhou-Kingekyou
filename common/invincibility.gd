class_name Invincibility
extends RefCounted

## 多来源无敌帧注册表。
## 每个生效中的无敌状态都绑定一个唯一来源标识（StringName），支持限时与持久来源同时存在。
## 只有当所有来源均过期或被显式撤销后，整体无敌状态才会解除。

## 玩家冲刺起手附带的闪避无敌帧。
const SOURCE_DASH_DODGE: StringName = &"dash_dodge"
## 受击后触发的短暂受击保护无敌帧。
const SOURCE_DAMAGE_PROTECTION: StringName = &"damage_protection"
## 角色死亡后的持久无敌状态。
const SOURCE_DEATH: StringName = &"death"
## 外部通过旧接口 `hurtbox.is_invincible = true` 或脚本直接授予的通用无敌来源。
const SOURCE_MANUAL: StringName = &"manual"

enum RefreshMode {
	## 同来源重复授予时，保留更长的剩余时间（持久来源 INF 优先）。
	EXTEND,
	## 同来源重复授予时，直接用新时长覆盖旧值。
	REPLACE,
}

## 来源标识 -> 剩余时长（秒）；INF 表示持久生效，不会随时间自动过期。
var _sources: Dictionary = {}


## 授予或刷新一个指定来源的无敌状态。
## `duration` 小于 0 或为 `INF` 时表示持久无敌；`duration == 0.0` 时在 REPLACE 模式下会撤销该来源。
## 返回值表示来源集合是否发生了新增或移除。
func grant(source: StringName, duration: float = INF, refresh_mode: int = RefreshMode.EXTEND) -> Dictionary:
	assert(source != &"", "Invincibility source identifier cannot be empty.")
	var normalized: float = INF if (is_inf(duration) or duration < 0.0) else duration
	var had_source: bool = _sources.has(source)
	if normalized == 0.0:
		if refresh_mode == RefreshMode.REPLACE and had_source:
			_sources.erase(source)
			return {"added": false, "removed": true}
		return {"added": false, "removed": false}
	if not had_source:
		_sources[source] = normalized
		return {"added": true, "removed": false}
	if refresh_mode == RefreshMode.REPLACE:
		_sources[source] = normalized
	else:
		var current: float = float(_sources[source])
		_sources[source] = INF if (is_inf(current) or is_inf(normalized)) else maxf(current, normalized)
	return {"added": false, "removed": false}


## 仅撤销指定来源的无敌状态，不影响其他同时生效的来源。
func revoke(source: StringName) -> bool:
	if not _sources.has(source):
		return false
	_sources.erase(source)
	return true


## 清空所有来源的无敌状态，返回被移除的来源列表。
func clear() -> Array[StringName]:
	var removed: Array[StringName] = []
	for source in _sources.keys():
		removed.append(source as StringName)
	_sources.clear()
	return removed


## 推进所有限时无敌来源的倒计时，返回本帧自然过期的来源列表。
func tick(delta: float) -> Array[StringName]:
	var expired: Array[StringName] = []
	if delta <= 0.0 or _sources.is_empty():
		return expired
	for source in _sources.keys():
		var remaining: float = float(_sources[source])
		if is_inf(remaining):
			continue
		remaining = maxf(0.0, remaining - delta)
		if remaining <= 0.0:
			_sources.erase(source)
			expired.append(source as StringName)
		else:
			_sources[source] = remaining
	return expired


## 当前是否存在任意生效中的无敌来源。
func is_active() -> bool:
	return not _sources.is_empty()


## 当前是否存在除指定排除列表外的生效中无敌来源。
func is_active_excluding(excluded_sources: Array[StringName]) -> bool:
	for source in _sources.keys():
		if (source as StringName) not in excluded_sources:
			return true
	return false


## 查询指定来源当前是否生效。
func has_source(source: StringName) -> bool:
	return _sources.has(source)


## 查询指定来源的剩余时长（秒）；未生效返回 0.0，持久来源返回 INF。
func get_remaining(source: StringName) -> float:
	if not _sources.has(source):
		return 0.0
	return float(_sources[source])


## 返回当前所有生效中的来源标识列表。
func get_active_sources() -> Array[StringName]:
	var result: Array[StringName] = []
	for source in _sources.keys():
		result.append(source as StringName)
	return result


## 返回当前来源与剩余时长的浅拷贝，供调试与测试检查。
func get_snapshot() -> Dictionary:
	return _sources.duplicate()


## 返回来源标识对应的中文展示名；未知自定义来源回退为标识本身。
static func source_display_name(source: StringName) -> String:
	match source:
		SOURCE_DASH_DODGE:
			return "闪避"
		SOURCE_DAMAGE_PROTECTION:
			return "受击保护"
		SOURCE_DEATH:
			return "死亡"
		SOURCE_MANUAL:
			return "手动"
		_:
			return String(source)
