class_name BloomControl
extends Node

## 可作为任意二维绘制节点的子节点，单独控制其是否产生泛光。
## 不移动原节点，保留动画轨道、碰撞、脚本路径和原有材质。
const COMPOSITE_SHADER := preload("res://assets/shaders/bloom_control.gdshader")

## 默认允许泛光；关闭后，在节点及其绘制子节点完成光照后限制其高动态范围亮度。
@export var bloom_enabled: bool = true:
	set(value):
		bloom_enabled = value
		if is_node_ready():
			_apply_control()
## 独立泛光强度：0 关闭，1 保留原效果，低于 1 时减弱受光高光，超过 1 时增强。
@export_range(0.0, 2.0, 0.05) var bloom_strength: float = 1.0:
	set(value):
		bloom_strength = maxf(0.0, value)
		if is_node_ready():
			_apply_control()
## 留空时控制父节点；也可指向其他绘制节点。
@export var target: CanvasItem:
	set(value):
		target = value
		if is_inside_tree():
			_apply_control.call_deferred()

var _bound_target: CanvasItem
var _group: CanvasGroup
var _last_z: int
var _last_relative: bool
var _last_threshold: float = -1.0


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 每次进入场景树都绑定，兼容运行中换父节点；延迟至建树结束再插入合成组。
	_apply_control.call_deferred()


func _apply_control() -> void:
	if not is_inside_tree():
		return
	var next_target := target if target != null else get_parent() as CanvasItem
	if is_instance_valid(_bound_target) and _bound_target != next_target:
		_restore_target()
	if bloom_enabled and is_equal_approx(bloom_strength, 1.0):
		_restore_target()
		set_process(false)
		return
	if not is_instance_valid(next_target) or not next_target.is_inside_tree():
		return
	if is_instance_valid(_group):
		_sync_material()
		return
	_bound_target = next_target
	_group = CanvasGroup.new()
	_group.name = "BloomComposite"
	_group.fit_margin = 2.0
	_group.clear_margin = 4.0
	_group.top_level = bool(_bound_target.get("top_level"))
	var composite := ShaderMaterial.new()
	composite.shader = COMPOSITE_SHADER
	_group.material = composite
	_bound_target.get_parent().add_child(_group)
	_sync_material()
	_sync_z()
	# 仅重定向渲染层级，场景树中的 Sprite 路径及局部变换保持原样。
	RenderingServer.canvas_item_set_parent(_bound_target.get_canvas_item(), _group.get_canvas_item())
	set_process(true)


func _sync_material() -> void:
	var composite := _group.material as ShaderMaterial
	composite.set_shader_parameter("bloom_strength", bloom_strength if bloom_enabled else 0.0)
	# 与当前视口的发光阈值同步，弱泛光仍保留在阈值上方，避免滑块稍低就完全消失。
	var environment: Environment = get_viewport().find_world_3d().environment
	var threshold: float = environment.glow_hdr_threshold if environment != null else 1.2
	if not is_equal_approx(threshold, _last_threshold):
		_last_threshold = threshold
		composite.set_shader_parameter("bloom_threshold", threshold)


func _sync_z() -> void:
	_last_z = _bound_target.z_index
	_last_relative = _bound_target.z_as_relative
	_group.z_index = _last_z
	_group.z_as_relative = _last_relative
	RenderingServer.canvas_item_set_z_index(_bound_target.get_canvas_item(), 0)
	RenderingServer.canvas_item_set_z_as_relative_to_parent(_bound_target.get_canvas_item(), true)


func _process(_delta: float) -> void:
	if not is_instance_valid(_bound_target) or not _bound_target.is_inside_tree():
		_restore_target()
		return
	_sync_material()
	if _group.get_parent() != _bound_target.get_parent():
		_restore_target()
		_apply_control.call_deferred()
		return
	if _last_z != _bound_target.z_index or _last_relative != _bound_target.z_as_relative \
			or _group.top_level != bool(_bound_target.get("top_level")):
		_group.top_level = bool(_bound_target.get("top_level"))
		_sync_z()


func _restore_target() -> void:
	if is_instance_valid(_bound_target) and _bound_target.is_inside_tree():
		var parent_item: Node = _bound_target.get_parent()
		while parent_item != null and not parent_item is CanvasItem \
				and not parent_item is CanvasLayer and not parent_item is Viewport:
			parent_item = parent_item.get_parent()
		var parent_rid: RID = _bound_target.get_canvas()
		if parent_item is CanvasItem and not bool(_bound_target.get("top_level")):
			parent_rid = parent_item.get_canvas_item()
		RenderingServer.canvas_item_set_parent(_bound_target.get_canvas_item(), parent_rid)
		RenderingServer.canvas_item_set_z_index(_bound_target.get_canvas_item(), _bound_target.z_index)
		RenderingServer.canvas_item_set_z_as_relative_to_parent(_bound_target.get_canvas_item(), _bound_target.z_as_relative)
	if is_instance_valid(_group):
		_group.queue_free()
	_group = null
	_bound_target = null
	_last_threshold = -1.0


func _exit_tree() -> void:
	_restore_target()
