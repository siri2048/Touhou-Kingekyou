extends RefCounted

const Frontier := preload("res://enemies/navigation_frontier.gd")
const Budget := preload("res://enemies/navigation_budget.gd")
const CELL_SIZE := 8.0
const CELL_OFFSET := Vector2(0.0, -0.5)
const NEIGHBORS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
const MIN_EXPANSION_LIMIT := 9000
const SEARCH_MARGIN := 560.0
const RETRY_TIME := 0.8
const REPATH_TIME := 0.6
const TARGET_MOVED := 32.0
const WAYPOINT_TOLERANCE := 0.15
const CONTACT_DISTANCE := 12.0

var _actor: CharacterBody2D
var _shape_offset: Transform2D
var _contact_origin_offset := Vector2.ZERO
var _query := PhysicsShapeQueryParameters2D.new()
var _space: PhysicsDirectSpaceState2D
var _goal := Vector2.ZERO
var _goal_contact := Vector2.ZERO
var _bounds: Rect2
var _cells: Dictionary = {}
var _parents: Dictionary = {}
var _costs: Dictionary = {}
var _nodes: Array[Vector2i] = []
var _open := Frontier.new()
var _path: Array[Vector2] = []
var _path_index := 0
var _expanded := 0
var _expansion_limit := MIN_EXPANSION_LIMIT
var _retry_left := 0.0
var _searching := false


func configure(actor: CharacterBody2D, body: CollisionShape2D) -> void:
	_actor = actor
	_shape_offset = body.global_transform
	_shape_offset.origin -= actor.global_position
	var hurtbox := actor.get_node(^"Hurtbox") as Hurtbox
	_contact_origin_offset = hurtbox.global_position - actor.global_position
	# 网格节点给移动的碰撞恢复留出余量，实际出发点仍可以贴着地面。
	var rectangle := RectangleShape2D.new()
	rectangle.size = (body.shape as RectangleShape2D).size + Vector2(0.4, 0.4)
	_query.shape = rectangle
	_query.collision_mask = actor.collision_mask
	_query.exclude = [actor.get_rid()]


## 返回绕路点。直线可走时返回 null，等待规划时返回当前位置。
func detour_to(goal: Vector2, goal_contact: Vector2, delta: float) -> Variant:
	_space = _actor.get_world_2d().direct_space_state
	var start := _actor.global_position
	_retry_left = maxf(0.0, _retry_left - delta)
	if _segment_clear(start, goal):
		clear()
		return null
	if _can_touch(start, goal, goal_contact):
		clear()
		return start
	if _path_index < _path.size():
		var point = _next_waypoint(start)
		if point != null and (_retry_left > 0.0 or _goal.distance_to(goal) < TARGET_MOVED):
			return point
		clear()
	if _searching and _goal.distance_to(goal) >= TARGET_MOVED:
		_finish_search()
	if _searching or _retry_left <= 0.0 or _goal.distance_to(goal) >= TARGET_MOVED:
		Budget.run(_advance.bind(start, goal, goal_contact), 1400)
		if _path_index < _path.size():
			var point = _next_waypoint(start)
			if point != null:
				return point
	return start


func has_route() -> bool:
	return _searching or _path_index < _path.size()


func clear() -> void:
	if _searching:
		_finish_search()
	_path.clear()
	_path_index = 0
	_retry_left = 0.0


func _begin(start: Vector2, goal: Vector2, goal_contact: Vector2) -> void:
	_goal = goal
	_goal_contact = goal_contact
	_bounds = Rect2(start, Vector2.ZERO).expand(goal).grow(SEARCH_MARGIN)
	# 按起终点距离扩大总搜索预算，跨层绕路仍沿用每帧上限。
	var travel_cells := ceili(start.distance_to(goal) / CELL_SIZE)
	var detour_cells := ceili(SEARCH_MARGIN * 2.0 / CELL_SIZE)
	_expansion_limit = maxi(MIN_EXPANSION_LIMIT, travel_cells * detour_cells)
	_expanded = 0
	_searching = true
	var nearest := Vector2i(((start - CELL_OFFSET) / CELL_SIZE).round())
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell := nearest + Vector2i(x, y)
			if _segment_clear(start, _position(cell)):
				_offer(cell, start.distance_to(_position(cell)))
	if _open.is_empty():
		# 紧贴斜坡或墙角时，3×3 网格内可能被安全边距挡住；扩大一圈找可达起点格。
		for y in range(-2, 3):
			for x in range(-2, 3):
				var cell := nearest + Vector2i(x, y)
				if _free_cell(cell):
					_offer(cell, start.distance_to(_position(cell)))


func _advance(deadline: int, start: Vector2, goal: Vector2, goal_contact: Vector2) -> void:
	if not _searching:
		_begin(start, goal, goal_contact)
	for _iteration in range(96):
		if Time.get_ticks_usec() >= deadline:
			return
		if _open.is_empty() or _expanded >= _expansion_limit:
			_finish_search()
			_retry_left = RETRY_TIME
			return
		var item := _open.pop()
		var cell := _nodes[int(item.y)]
		var cost: float = _costs[cell]
		var position := _position(cell)
		if item.x > cost + position.distance_to(_goal) + 0.01:
			continue
		_expanded += 1
		var direct_goal := position.distance_to(_goal) <= CELL_SIZE * 2.0 and _segment_clear(position, _goal)
		if direct_goal or _can_touch(position, _goal, _goal_contact):
			_path.clear()
			if direct_goal:
				_path.append(_goal)
			while _parents.has(cell):
				_path.push_back(_position(cell))
				cell = _parents[cell]
			_path.push_back(_position(cell))
			_path.reverse()
			_path_index = 0
			_finish_search()
			_retry_left = REPATH_TIME
			return
		for direction: Vector2i in NEIGHBORS:
			var next := cell + direction
			var next_cost := cost + Vector2(direction).length() * CELL_SIZE
			if next_cost >= float(_costs.get(next, INF)) or not _free_cell(next):
				continue
			# 矩形沿轴平移时，两端覆盖整个扫掠。斜向额外检查另外两个角。
			if direction.x != 0 and direction.y != 0 and (
					not _free_cell(cell + Vector2i(direction.x, 0))
					or not _free_cell(cell + Vector2i(0, direction.y))):
				continue
			_parents[next] = cell
			_offer(next, next_cost)


func _finish_search() -> void:
	_searching = false
	_cells.clear()
	_parents.clear()
	_costs.clear()
	_nodes.clear()
	_open.clear()


func _next_waypoint(start: Vector2) -> Variant:
	while _path_index < _path.size() and start.distance_to(_path[_path_index]) <= WAYPOINT_TOLERANCE:
		_path_index += 1
	# 合并能安全直飞的相邻格，减少沿格点的频繁折线。
	for index in range(mini(_path_index + 5, _path.size() - 1), _path_index - 1, -1):
		if _segment_clear(start, _path[index]):
			_path_index = index
			return _path[index]
	return null


func _free_cell(cell: Vector2i) -> bool:
	if not _cells.has(cell):
		var point := _position(cell)
		_cells[cell] = _bounds.has_point(point) and _free(point)
	return _cells[cell]


func _position(cell: Vector2i) -> Vector2:
	return Vector2(cell) * CELL_SIZE + CELL_OFFSET


func _free(point: Vector2) -> bool:
	_query.transform = _shape_offset.translated(point)
	_query.motion = Vector2.ZERO
	return _space.intersect_shape(_query, 1).is_empty()


func _segment_clear(from: Vector2, to: Vector2) -> bool:
	if not _free(to):
		return false
	var transform := _actor.global_transform
	transform.origin = from
	return not _actor.test_move(transform, to - from)


func _can_touch(from: Vector2, goal: Vector2, goal_contact: Vector2) -> bool:
	if from.distance_squared_to(goal) > CONTACT_DISTANCE * CONTACT_DISTANCE:
		return false
	# 玩家贴墙时，他的脚底坐标可能容不下较宽的毛玉，但可在外侧接触。
	var ray := PhysicsRayQueryParameters2D.create(from + _contact_origin_offset, goal_contact,
		_actor.collision_mask)
	ray.hit_from_inside = true
	return _space.intersect_ray(ray).is_empty()


func _offer(cell: Vector2i, cost: float) -> void:
	_costs[cell] = cost
	var priority := cost + _position(cell).distance_to(_goal)
	_open.push(priority, _nodes.size())
	_nodes.append(cell)
