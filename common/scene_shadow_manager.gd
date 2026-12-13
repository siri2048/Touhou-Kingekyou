extends Node2D

## 只在节点进出场景时维护角色和光源，每帧读取当前光照与动画。
const ActorShadowScript := preload("res://common/actor_shadow.gd")
const RuinHazardScript := preload("res://enemies/ruin_hazard.gd")

@export var shadow_enabled: bool = true
@export var light_roots: Array[NodePath] = [NodePath("../FixedTorches")]
@export var include_wisp_lights: bool = true

var _shadows: Dictionary[CharacterBody2D, ActorShadowScript] = {}
var _lights: Array[PointLight2D] = []
var _wisp_lights: Array[PointLight2D] = []
var _visible_lights: Array[PointLight2D] = []


func _ready() -> void:
	var scene := get_parent()
	for actor in scene.find_children("*", "CharacterBody2D", true, false):
		_try_register(actor.get_instance_id())
	for light in scene.find_children("*", "PointLight2D", true, false):
		_track_light(light)
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if not is_inside_tree():
		return
	if node is PointLight2D and get_parent().is_ancestor_of(node):
		_track_light(node)
	elif node is CharacterBody2D and get_parent().is_ancestor_of(node):
		# 等待变体完成初始化，期间可能已卸载或切换关卡。
		_try_register.call_deferred(node.get_instance_id())


func _try_register(id: int) -> void:
	var actor := instance_from_id(id) as CharacterBody2D
	if actor == null or not is_inside_tree() or not get_parent().is_ancestor_of(actor) \
			or actor.is_queued_for_deletion() or _shadows.has(actor):
		return
	if not (actor is EnemyBase or actor.is_in_group(&"player")):
		return
	var alpha_scale := 1.0
	if actor is RuinHazardScript:
		if actor.kind == RuinHazardScript.Kind.WISP:
			return
		if actor.kind == RuinHazardScript.Kind.BUBBLE:
			alpha_scale = 0.4
	var shadow := ActorShadowScript.new()
	shadow.name = "Shadow_%s" % actor.name
	add_child(shadow)
	shadow.bind_actor(actor, alpha_scale)
	_shadows[actor] = shadow
	actor.tree_exiting.connect(_remove_shadow.bind(actor), CONNECT_ONE_SHOT)


func _remove_shadow(actor: CharacterBody2D) -> void:
	_shadows[actor].queue_free()
	_shadows.erase(actor)


func _track_light(light: PointLight2D) -> void:
	var parent := light.get_parent()
	if parent is RuinHazardScript and parent.kind == RuinHazardScript.Kind.WISP:
		_wisp_lights.append(light)
		light.tree_exiting.connect(_wisp_lights.erase.bind(light), CONNECT_ONE_SHOT)
		return
	for path in light_roots:
		var source := get_node_or_null(path)
		if source != null and (source == light or source.is_ancestor_of(light)):
			_lights.append(light)
			light.tree_exiting.connect(_lights.erase.bind(light), CONNECT_ONE_SHOT)
			return


func _process(delta: float) -> void:
	refresh_shadows(delta)


func refresh_shadows(delta: float = 0.0) -> void:
	_visible_lights.clear()
	if shadow_enabled:
		_collect_visible(_lights)
		if include_wisp_lights:
			_collect_visible(_wisp_lights)
	for actor in _shadows:
		var shadow := _shadows[actor]
		shadow.shadow_enabled = shadow_enabled
		shadow.update_with_lights(_visible_lights, delta)


func _collect_visible(lights: Array[PointLight2D]) -> void:
	for light in lights:
		if light.is_visible_in_tree() and light.enabled and light.energy > 0.05:
			_visible_lights.append(light)


func has_shadow_for(actor: Node) -> bool:
	return _shadows.has(actor)
