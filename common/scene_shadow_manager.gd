extends Node2D

## 为所在场景中的玩家与怪物（排除鬼火）自动挂载并刷新平滑多光源影子。

const ActorShadowScript := preload("res://common/actor_shadow.gd")
const RuinHazardScript := preload("res://enemies/ruin_hazard.gd")

@export var shadow_enabled: bool = true
@export var light_roots: Array[NodePath] = [NodePath("../FixedTorches")]
@export var include_wisp_lights: bool = true

var _shadows: Dictionary = {}


func _ready() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	parent_node.child_entered_tree.connect(_on_parent_child_entered)
	for child in parent_node.get_children():
		_try_register(child)


func _process(delta: float) -> void:
	refresh_shadows(delta)


func refresh_shadows(delta: float = 0.0) -> void:
	var parent_node := get_parent()
	if parent_node != null:
		for child in parent_node.get_children():
			if not _shadows.has(child):
				_try_register(child)
			if child.name == "Enemies":
				for sub_child in child.get_children():
					if not _shadows.has(sub_child):
						_try_register(sub_child)

	var lights := _gather_scene_lights(parent_node)
	var stale: Array = []
	for actor in _shadows.keys():
		if not is_instance_valid(actor) or not (actor as Node).is_inside_tree():
			stale.append(actor)
	for actor in stale:
		var dead_shadow := _shadows[actor] as Node
		_shadows.erase(actor)
		if is_instance_valid(dead_shadow):
			dead_shadow.queue_free()

	for actor in _shadows.keys():
		var shadow := _shadows[actor] as ActorShadowScript
		if is_instance_valid(shadow):
			shadow.shadow_enabled = shadow_enabled
			shadow.update_with_lights(lights, delta)


func has_shadow_for(actor: Node) -> bool:
	return _shadows.has(actor) and is_instance_valid(_shadows[actor])


func _on_parent_child_entered(node: Node) -> void:
	_register_entered_child.call_deferred(node.get_instance_id())


func _register_entered_child(instance_id: int) -> void:
	var node := instance_from_id(instance_id) as Node
	if node != null and node.get_parent() == get_parent() and not node.is_queued_for_deletion():
		_try_register(node)


func _try_register(node: Node) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree() or _shadows.has(node):
		return
	if not _should_cast_shadow(node):
		return
	var shadow := ActorShadowScript.new()
	shadow.name = "Shadow_%s" % node.name
	var alpha_scale := 1.0
	if is_instance_of(node, RuinHazardScript) and int(node.get("kind")) == RuinHazardScript.Kind.BUBBLE:
		alpha_scale = 0.4
	add_child(shadow)
	shadow.bind_actor(node as CharacterBody2D, alpha_scale)
	_shadows[node] = shadow


func _should_cast_shadow(node: Node) -> bool:
	if not (node is CharacterBody2D):
		return false
	if is_instance_of(node, RuinHazardScript) and int(node.get("kind")) == RuinHazardScript.Kind.WISP:
		return false
	return node.is_in_group(&"player") or node is EnemyBase


func _gather_scene_lights(parent_node: Node) -> Array[PointLight2D]:
	var lights: Array[PointLight2D] = []
	for path in light_roots:
		var root_node := get_node_or_null(path)
		if root_node != null and _is_node_visible_in_tree(root_node):
			_collect_lights_recursive(root_node, lights)
	if include_wisp_lights and parent_node != null:
		for child in parent_node.get_children():
			if is_instance_of(child, RuinHazardScript) and int(child.get("kind")) == RuinHazardScript.Kind.WISP:
				var wisp_light := child.get("_flame_light") as PointLight2D
				if is_instance_valid(wisp_light) and wisp_light.visible and wisp_light.enabled and wisp_light.energy > 0.05:
					lights.append(wisp_light)
	return lights


func _collect_lights_recursive(node: Node, out: Array[PointLight2D]) -> void:
	if node is PointLight2D:
		var l := node as PointLight2D
		if l.visible and l.enabled and l.energy > 0.05:
			out.append(l)
	for child in node.get_children():
		if child is CanvasItem and not (child as CanvasItem).visible:
			continue
		_collect_lights_recursive(child, out)


func _is_node_visible_in_tree(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur is CanvasItem and not (cur as CanvasItem).visible:
			return false
		cur = cur.get_parent()
	return true
