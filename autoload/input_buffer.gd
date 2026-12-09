extends Node
## 攻击与冲刺互相预输入的统一窗口，按游戏时间计算。
@export_range(0.0, 0.3, 0.005) var preinput_window: float = 0.1

var _queues: Dictionary = {}
var _actors: Dictionary = {}
var _frozen_attack_directions: Dictionary = {}

func _ready() -> void:
	get_node("/root/Juice").actions_flushed.connect(_on_actions_flushed)
	get_node("/root/Juice").action_buffered.connect(_on_action_buffered)

func _on_action_buffered(action: StringName) -> void:
	if action != &"attack":
		return
	for id in _actors.keys():
		var actor: Node = _actors[id].get_ref()
		if actor != null:
			_frozen_attack_directions[id] = actor.get_node("BasicAttack").capture_attack_direction()

func register_actor(actor: Node) -> void:
	_actors[actor.get_instance_id()] = weakref(actor)

func _on_actions_flushed(actions: Array) -> void:
	# 保留顿帧期间捕获的攻击与冲刺指令的实际先后顺序。
	for id in _actors.keys():
		var actor: Node = _actors[id].get_ref()
		if actor == null:
			_actors.erase(id)
			continue
		for action in actions:
			if action == &"attack":
				actor.get_node("BasicAttack").request_attack(_frozen_attack_directions.get(id, Vector2.ZERO))
			elif action == &"dash":
				actor.dash_buffer_timer = actor.dash_buffer
				actor._try_start_dash()
	_frozen_attack_directions.clear()

func enqueue(actor: Node, action: StringName, lifetime: float, payload: Dictionary = {}) -> void:
	var id := actor.get_instance_id()
	if not _queues.has(id):
		_queues[id] = {"owner": weakref(actor), "entries": []}
	var entries: Array = _queues[id].entries
	for entry in entries:
		if entry.action == action:
			return # 重复按键不会刷新已经接受的指令。
	if entries.size() < 2:
		entries.append({"action": action, "left": lifetime, "payload": payload.duplicate()})

func peek(actor: Node) -> Dictionary:
	var record: Dictionary = _queues.get(actor.get_instance_id(), {})
	if record.is_empty() or record.entries.is_empty():
		return {}
	return record.entries[0]

func has_action(actor: Node, action: StringName) -> bool:
	var record: Dictionary = _queues.get(actor.get_instance_id(), {})
	for entry in record.get("entries", []):
		if entry.action == action:
			return true
	return false

func consume(actor: Node) -> Dictionary:
	var entry := peek(actor)
	if not entry.is_empty():
		_queues[actor.get_instance_id()].entries.pop_front()
	return entry

func clear(actor: Node) -> void:
	_queues.erase(actor.get_instance_id())

func tick(actor: Node, delta: float) -> void:
	for id in _queues.keys():
		if _queues[id].owner.get_ref() == null:
			_queues.erase(id)
	var record: Dictionary = _queues.get(actor.get_instance_id(), {})
	if record.is_empty():
		return
	for entry in record.entries:
		if actor.is_dashing and entry.action == &"attack":
			continue
		entry.left -= delta
	# 队首指令过期时，同时丢弃依赖它的后续指令。
	if not record.entries.is_empty() and record.entries[0].left < -0.000001:
		clear(actor)
