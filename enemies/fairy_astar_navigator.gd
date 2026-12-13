extends RefCounted

const Frontier := preload("res://enemies/navigation_frontier.gd")
const Budget := preload("res://enemies/navigation_budget.gd")

const COARSE_CELL_SIZE := 16.0
const FINE_CELL_SIZE := 8.0
const CELL_OFFSET := Vector2(0.0, -0.5)
const NEIGHBORS := [
	Vector2i.LEFT,
	Vector2i.RIGHT,
	Vector2i.UP,
	Vector2i.DOWN,
	Vector2i(-1, -1),
	Vector2i(1, -1),
	Vector2i(-1, 1),
	Vector2i(1, 1),
]
const SHAPE_MARGIN := Vector2(1.0, 1.0)
const SEARCH_MARGIN := 768.0
const MIN_COARSE_EXPANSION_LIMIT := 4096
const MIN_FINE_EXPANSION_LIMIT := 9000
const MAX_EXPANSIONS_PER_FRAME := 160
const WAYPOINT_REACH_RADIUS := 10.0
const REPLAN_MOVE_DIST := 48.0
const ABORT_SEARCH_MOVE_DIST := 320.0
const REPATH_COOLDOWN := 0.25
const RETRY_COOLDOWN := 0.45
const CONTACT_RADIUS := 28.0
const STUCK_REPLAN_DISTANCE := 64.0
const OCTILE_DIAGONAL_COST := 1.4142135623730951

var _actor: CharacterBody2D
var _shape_offset: Transform2D
var _hurtbox_offset := Vector2.ZERO
var _query := PhysicsShapeQueryParameters2D.new()
var _space: PhysicsDirectSpaceState2D

# Double-buffered active path followed continuously while any background replan runs.
var _active_path: Array[Vector2] = []
var _active_index := 0
var _active_goal := Vector2.ZERO
var _repath_left := 0.0
var _retry_left := 0.0
var _blocked_frames := 0
var _force_replan := false

# Pending incremental A* search state.
var _searching := false
var _cell_size := COARSE_CELL_SIZE
var _used_fine_fallback := false
var _search_start := Vector2.ZERO
var _search_goal := Vector2.ZERO
var _search_goal_contact := Vector2.ZERO
var _search_attack_reach := 116.0
var _bounds := Rect2()
var _cells: Dictionary = {}
var _parents: Dictionary = {}
var _costs: Dictionary = {}
var _nodes: Array[Vector2i] = []
var _open := Frontier.new()
var _expanded := 0
var _expansion_limit := MIN_COARSE_EXPANSION_LIMIT
var _has_best_cell := false
var _best_cell := Vector2i.ZERO
var _best_h := INF


## 绑定需要寻路的妖精角色与碰撞体尺寸。
func configure(actor: CharacterBody2D, body: CollisionShape2D) -> void:
	_actor = actor
	_shape_offset = body.transform
	var hurtbox := actor.get_node_or_null(^"Hurtbox") as Hurtbox
	_hurtbox_offset = hurtbox.position if hurtbox != null else Vector2.ZERO
	var rectangle := RectangleShape2D.new()
	rectangle.size = (body.shape as RectangleShape2D).size + SHAPE_MARGIN
	_query.shape = rectangle
	_query.collision_mask = actor.collision_mask
	_query.exclude = [actor.get_rid()]


## 推进一步 A* 寻路并返回下一航点；直飞无阻返回 null，暂无可用路径时返回当前位置。
func step(goal: Vector2, goal_contact: Vector2, attack_reach: float, delta: float) -> Variant:
	_space = _actor.get_world_2d().direct_space_state
	var start := _actor.global_position
	_repath_left = maxf(0.0, _repath_left - delta)
	_retry_left = maxf(0.0, _retry_left - delta)

	if _segment_clear(start, goal):
		clear()
		return null

	if _searching and _active_index < _active_path.size() and _search_goal.distance_to(goal) >= ABORT_SEARCH_MOVE_DIST:
		_finish_search()

	var path_empty := _active_index >= _active_path.size()
	var need_search := not _searching and (
		_force_replan
		or (path_empty and (_retry_left <= 0.0 or _search_goal.distance_to(goal) >= REPLAN_MOVE_DIST))
		or (not path_empty and _repath_left <= 0.0 and _active_goal.distance_to(goal) >= REPLAN_MOVE_DIST)
	)
	if need_search or _searching:
		Budget.run(_advance_search.bind(start, goal, goal_contact, attack_reach))

	if _active_index < _active_path.size():
		while _active_index < _active_path.size() and start.distance_to(_active_path[_active_index]) <= WAYPOINT_REACH_RADIUS:
			_active_index += 1
		if _active_index >= _active_path.size():
			if _segment_clear(start, goal):
				clear()
				return null
			_active_path.clear()
			_active_index = 0
			_retry_left = 0.0
			_force_replan = true
			return start

		for index in range(mini(_active_index + 4, _active_path.size() - 1), _active_index - 1, -1):
			if _segment_clear(start, _active_path[index]):
				_active_index = index
				_blocked_frames = 0
				return _active_path[index]

		_blocked_frames += 1
		if _blocked_frames <= 6 and start.distance_to(_active_path[_active_index]) <= STUCK_REPLAN_DISTANCE:
			return _active_path[_active_index]
		_active_path.clear()
		_active_index = 0
		_blocked_frames = 0
		_retry_left = 0.0
		_force_replan = true

	return start


func has_route() -> bool:
	return _searching or _active_index < _active_path.size()


func has_active_path() -> bool:
	return _active_index < _active_path.size()


func is_searching() -> bool:
	return _searching


func request_replan() -> void:
	_force_replan = true
	_retry_left = 0.0


func get_path_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(_active_index, _active_path.size()):
		points.append(_active_path[index])
	return points


func clear() -> void:
	_finish_search()
	_active_path.clear()
	_active_index = 0
	_active_goal = Vector2.ZERO
	_repath_left = 0.0
	_retry_left = 0.0
	_blocked_frames = 0
	_force_replan = false
	_used_fine_fallback = false


func _begin_search(start: Vector2, goal: Vector2, goal_contact: Vector2, attack_reach: float, cell_size: float) -> void:
	_finish_search()
	_cell_size = cell_size
	_search_start = start
	_search_goal = goal
	_search_goal_contact = goal_contact
	_search_attack_reach = attack_reach
	_bounds = Rect2(start, Vector2.ZERO).expand(goal).grow(SEARCH_MARGIN)
	var travel_cells := ceili(start.distance_to(goal) / _cell_size)
	var detour_cells := ceili(SEARCH_MARGIN * 2.0 / _cell_size)
	var min_limit := MIN_COARSE_EXPANSION_LIMIT if _cell_size >= COARSE_CELL_SIZE else MIN_FINE_EXPANSION_LIMIT
	_expansion_limit = maxi(min_limit, travel_cells * detour_cells)
	_expanded = 0
	_has_best_cell = false
	_best_cell = Vector2i.ZERO
	_best_h = INF
	_searching = true

	var nearest := _world_to_cell(start)
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell := nearest + Vector2i(x, y)
			var pos := _cell_to_world(cell)
			if _free_cell(cell) and _segment_clear(start, pos):
				_offer(cell, start.distance_to(pos))

	if _open.is_empty():
		var lifted := start + Vector2(0.0, -2.0)
		for y in range(-1, 2):
			for x in range(-1, 2):
				var cell := nearest + Vector2i(x, y)
				var pos := _cell_to_world(cell)
				if _free_cell(cell) and _segment_clear(lifted, pos):
					_offer(cell, start.distance_to(pos))

	if _open.is_empty():
		for y in range(-2, 3):
			for x in range(-2, 3):
				var cell := nearest + Vector2i(x, y)
				var pos := _cell_to_world(cell)
				if _free_cell(cell) and _has_center_ray(start, pos):
					_offer(cell, start.distance_to(pos))


func _advance_search(deadline: int, start: Vector2, goal: Vector2, goal_contact: Vector2, attack_reach: float) -> void:
	if not _searching:
		_force_replan = false
		_used_fine_fallback = false
		_begin_search(start, goal, goal_contact, attack_reach, COARSE_CELL_SIZE)
	for _iteration in range(MAX_EXPANSIONS_PER_FRAME):
		if Time.get_ticks_usec() >= deadline:
			return
		if _open.is_empty() or _expanded >= _expansion_limit:
			if not _used_fine_fallback and _cell_size > FINE_CELL_SIZE:
				_used_fine_fallback = true
				_begin_search(_search_start, _search_goal, _search_goal_contact, _search_attack_reach, FINE_CELL_SIZE)
				return
			if _has_best_cell and _best_h + 24.0 < _search_start.distance_to(_search_goal):
				_commit_path(_best_cell, false)
			_finish_search()
			_retry_left = RETRY_COOLDOWN
			return

		var item := _open.pop()
		var cell := _nodes[int(item.y)]
		var cost: float = _costs[cell]
		var position := _cell_to_world(cell)
		if item.x > cost + _heuristic(position, _search_goal) + 0.01:
			continue
		_expanded += 1

		var dist_to_goal := position.distance_to(_search_goal)
		if dist_to_goal < _best_h:
			_best_h = dist_to_goal
			_best_cell = cell
			_has_best_cell = true

		var direct_goal := dist_to_goal <= _cell_size * 1.5 and _segment_clear(position, _search_goal)
		if direct_goal or _is_goal_reached(position):
			_commit_path(cell, direct_goal)
			_finish_search()
			return

		for direction: Vector2i in NEIGHBORS:
			var next := cell + direction
			var step_mult: float = OCTILE_DIAGONAL_COST if (direction.x != 0 and direction.y != 0) else 1.0
			var next_cost := cost + step_mult * _cell_size
			if next_cost >= float(_costs.get(next, INF)) or not _free_cell(next):
				continue
			if direction.x != 0 and direction.y != 0 and (
					not _free_cell(cell + Vector2i(direction.x, 0))
					or not _free_cell(cell + Vector2i(0, direction.y))):
				continue
			_parents[next] = cell
			_offer(next, next_cost)


func _commit_path(end_cell: Vector2i, append_goal: bool) -> void:
	var raw: Array[Vector2] = []
	if append_goal:
		raw.append(_search_goal)
	var cursor := end_cell
	while _parents.has(cursor):
		raw.push_back(_cell_to_world(cursor))
		cursor = _parents[cursor]
	raw.push_back(_cell_to_world(cursor))
	raw.reverse()
	var current_pos := _actor.global_position
	var visible_from := -1
	for k in range(raw.size() - 1, -1, -1):
		if _segment_clear(current_pos, raw[k]):
			visible_from = k
			break
	if visible_from >= 0:
		var trimmed: Array[Vector2] = []
		for idx in range(visible_from, raw.size()):
			trimmed.append(raw[idx])
		_active_path = _smooth_path(trimmed, current_pos)
	elif _active_index < _active_path.size():
		_force_replan = true
		return
	else:
		_active_path = _smooth_path(raw, _search_start)
	_active_index = 0
	_active_goal = _search_goal
	_blocked_frames = 0
	_repath_left = REPATH_COOLDOWN


func _smooth_path(raw: Array[Vector2], start_anchor: Vector2 = _search_start) -> Array[Vector2]:
	if raw.size() <= 1:
		return raw
	var smoothed: Array[Vector2] = []
	var anchor := start_anchor
	var index := 0
	while index < raw.size():
		var farthest := index
		for j in range(raw.size() - 1, index, -1):
			if _segment_clear(anchor, raw[j]):
				farthest = j
				break
		var waypoint := raw[farthest]
		smoothed.append(waypoint)
		anchor = waypoint
		index = farthest + 1
	return smoothed


func _finish_search() -> void:
	_searching = false
	_cells.clear()
	_parents.clear()
	_costs.clear()
	_nodes.clear()
	_open.clear()


func _heuristic(pos: Vector2, target: Vector2) -> float:
	var dx := absf(target.x - pos.x)
	var dy := absf(target.y - pos.y)
	return ((dx + dy) + (OCTILE_DIAGONAL_COST - 2.0) * minf(dx, dy)) * 1.001


func _world_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(((pos - CELL_OFFSET) / _cell_size).round())


func _cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(cell) * _cell_size + CELL_OFFSET


func _free_cell(cell: Vector2i) -> bool:
	if not _cells.has(cell):
		var point := _cell_to_world(cell)
		_cells[cell] = _bounds.has_point(point) and _free(point)
	return _cells[cell]


func _free(point: Vector2) -> bool:
	_query.transform = _shape_offset.translated(point)
	_query.motion = Vector2.ZERO
	return _space.intersect_shape(_query, 1).is_empty()


func _segment_clear(from: Vector2, to: Vector2) -> bool:
	if not _free(to):
		return false
	var xform := _actor.global_transform
	xform.origin = from
	return not _actor.test_move(xform, to - from)


func _has_center_ray(from: Vector2, to: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(from + _hurtbox_offset, to + _hurtbox_offset, _actor.collision_mask)
	ray.hit_from_inside = true
	ray.exclude = [_actor.get_rid()]
	return _space.intersect_ray(ray).is_empty()


func _has_los(from_origin: Vector2, target_contact: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(from_origin + _hurtbox_offset, target_contact, _actor.collision_mask)
	ray.hit_from_inside = true
	ray.exclude = [_actor.get_rid()]
	return _space.intersect_ray(ray).is_empty()


func _is_goal_reached(pos: Vector2) -> bool:
	if pos.distance_to(_search_goal) <= CONTACT_RADIUS and _has_los(pos, _search_goal_contact):
		return true
	return _can_attack_from(pos, _search_goal, _search_goal_contact, _search_attack_reach)


func _can_attack_from(pos: Vector2, goal: Vector2, goal_contact: Vector2, attack_reach: float) -> bool:
	var offset := goal_contact - (pos + _hurtbox_offset)
	var side_ready := absf(offset.y) < 24.0 and absf(pos.y - goal.y) <= 22.0 and absf(offset.x) <= maxf(48.0, attack_reach - 24.0)
	var uppercut_ready := offset.y < -26.0 and offset.y > -96.0 and absf(offset.x) <= 30.0
	return (side_ready or uppercut_ready) and _has_los(pos, goal_contact)


func _offer(cell: Vector2i, cost: float) -> void:
	_costs[cell] = cost
	var priority := cost + _heuristic(_cell_to_world(cell), _search_goal)
	_open.push(priority, _nodes.size())
	_nodes.append(cell)
