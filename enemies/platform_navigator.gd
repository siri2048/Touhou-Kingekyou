extends RefCounted
## 带速度、飞行余量的运动状态 A*。每条边用角色碰撞体模拟，而不是只查视线。
## 先用 2D 碰撞体反向距离场穿过墙体与楼板障碍（默认 16px 粗网格，窄缝自动降级 8px），
## 再用动力学 A* 规划跳跃/飞行/落脚充能路径。
## 搜索分帧进行，平台/墙体一律来自 World 碰撞层，不依赖 TileMap 的绘制方式。

const STEP := 1.0 / 30.0
const Frontier := preload("res://enemies/navigation_frontier.gd")
const Budget := preload("res://enemies/navigation_budget.gd")
const ACTION_STEPS := 4
const DIRECTIONS := [-1.0, 1.0, 0.0]
const COARSE_GUIDE_CELL := 16.0
const FINE_GUIDE_CELL := 8.0
const GUIDE_OFFSET := Vector2(0.0, -0.5)
const GUIDE_DIRS := [
	Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
]
const GUIDE_MAX_EXPANSIONS := 4500

var path: Array[Dictionary] = []
var path_complete := false
var searching := false
var expanded := 0
var target := Vector2.ZERO
var origin := Vector2.ZERO
var bounds := Rect2(-320, -312, 640, 632)
var max_expansions := 2400

var _actor: CharacterBody2D
var _query := PhysicsShapeQueryParameters2D.new()
var _guide_query := PhysicsShapeQueryParameters2D.new()
var _space: PhysicsDirectSpaceState2D
var _shape_offset := Transform2D.IDENTITY
var _actor_center_y := -28.0
var _target_center_y := -28.0
var _speed := 135.0
var _jump := 360.0
var _flight_speed := 190.0
var _capacity := 1.6
var _recovery := 0.8
var _gravity := 980.0
var _fuel_bucket := 0.25

var _states: Array[Dictionary] = []
var _open := Frontier.new()
var _costs: Dictionary = {}
var _closest_ground_index := -1
var _closest_ground_score := INF

# Phase 1: 反向 2D 障碍感知距离场（单位：估算抵达目标所需秒数）。
var _guide_cell := COARSE_GUIDE_CELL
var _guide_phase := false
var _guide_ready := false
var _guide_open := Frontier.new()
var _guide_nodes: Array[Vector2i] = []
var _guide_dist: Dictionary = {}
var _guide_free: Dictionary = {}
var _guide_expanded := 0
var _guide_origin_cost := INF
var _guide_stop_cost := INF


func begin(actor: CharacterBody2D, goal: Vector2, area: Rect2, limit: int) -> void:
	_actor = actor
	target = goal
	origin = actor.global_position
	bounds = area
	max_expansions = limit
	_speed = actor.move_speed
	_jump = actor.jump_speed
	_flight_speed = actor.flight_speed
	_capacity = actor.flight_duration
	_recovery = actor.flight_recovery_rate
	_gravity = actor.get_gravity().y
	_fuel_bucket = clampf(_capacity * 0.25, 0.08, 0.35)
	_actor_center_y = actor.hurtbox.position.y if is_instance_valid(actor.hurtbox) else -28.0
	_target_center_y = -28.0
	if is_instance_valid(actor.target_player) and is_instance_valid(actor.target_player.hurtbox):
		_target_center_y = actor.target_player.hurtbox.position.y
	var collider := actor.get_node("CollisionShape2D") as CollisionShape2D
	_shape_offset = collider.global_transform
	_shape_offset.origin -= origin
	_query.shape = collider.shape
	_query.collision_mask = actor.collision_mask
	_query.collide_with_areas = false
	_query.exclude = [actor.get_rid()]
	_query.margin = 0.001

	# 距离场查询使用稍收缩 0.2px 的碰撞体，避免贴着地面的可行格误判为重叠。
	var rect := collider.shape as RectangleShape2D
	if rect != null:
		var guide_shape := RectangleShape2D.new()
		guide_shape.size = Vector2(maxf(2.0, rect.size.x - 0.2), maxf(2.0, rect.size.y - 0.2))
		_guide_query.shape = guide_shape
	else:
		_guide_query.shape = collider.shape
	_guide_query.collision_mask = actor.collision_mask
	_guide_query.collide_with_areas = false
	_guide_query.exclude = [actor.get_rid()]

	path.clear()
	path_complete = false
	_states.clear()
	_open.clear()
	_costs.clear()
	expanded = 0
	_closest_ground_index = -1
	_closest_ground_score = INF

	_reset_guide(COARSE_GUIDE_CELL)
	_guide_ready = false
	_guide_phase = true
	searching = true


func _reset_guide(cell_size: float) -> void:
	_guide_cell = cell_size
	_guide_open.clear()
	_guide_nodes.clear()
	_guide_dist.clear()
	_guide_free.clear()
	_guide_expanded = 0
	_guide_origin_cost = INF
	_guide_stop_cost = INF


func advance(node_budget: int = 24) -> void:
	if searching:
		Budget.run(_advance.bind(node_budget), 2000)


func _advance(deadline: int, node_budget: int) -> void:
	_space = _actor.get_world_2d().direct_space_state
	if _guide_phase:
		# 起点与终点之间身体直达无阻挡时（例如开阔空域追击），直接进入动力学 A*，避免空中等待多帧产生速度漂移。
		if _guide_nodes.is_empty() and _guide_open.is_empty() and _fraction(_actor.global_position + Vector2(0, -0.02), target - _actor.global_position) >= 0.999:
			_guide_phase = false
			_guide_ready = false
			_init_kinodynamic()
		else:
			_advance_guide(deadline)
			if _guide_phase or not searching:
				return
			_init_kinodynamic()

	for _iteration in range(node_budget):
		if Time.get_ticks_usec() >= deadline:
			return
		if _open.is_empty() or expanded >= max_expansions:
			# 玩家被遮挡或完整路线超出本次预算时，也继续接近。
			# 只使用可落脚的终点，避免停在半空后等待规划而坠落。
			if _closest_ground_index >= 0:
				_reconstruct(_closest_ground_index)
			searching = false
			return
		var index := int(_open.pop().y)
		var current := _states[index]
		if float(current.g) > float(_costs.get(_key(current), INF)) + 0.001:
			continue
		expanded += 1
		if current.ground and int(current.parent) >= 0:
			var score := _distance_score(current.p)
			if score < _closest_ground_score - 0.01:
				_closest_ground_score = score
				_closest_ground_index = index
		if _at_goal(current.p):
			_reconstruct(index)
			path_complete = true
			searching = false
			return
		var near_ascent := _needs_fine_alignment(current)
		for direction in DIRECTIONS:
			for boost in [false, true]:
				var next := _simulate(current, direction, boost, ACTION_STEPS)
				if not next.is_empty():
					_enqueue(next, index)
				if near_ascent and current.ground and not boost and direction != 0.0:
					var fine := _simulate(current, direction * 0.5, false, 2)
					if not fine.is_empty():
						_enqueue(fine, index)


func _enqueue(next: Dictionary, parent_index: int) -> void:
	var key := _key(next)
	if float(next.g) >= float(_costs.get(key, INF)) - 0.001:
		return
	_costs[key] = next.g
	next.parent = parent_index
	_states.append(next)
	# 加权 A* 配合障碍感知距离场，快速沿绕行通道收敛。
	_open.push(float(next.g) + 1.5 * _heuristic(next.p), _states.size() - 1)


func _advance_guide(deadline: int) -> void:
	if _guide_nodes.is_empty() and _guide_open.is_empty():
		_seed_guide_from_goal()
		if _guide_open.is_empty():
			if _guide_cell > FINE_GUIDE_CELL:
				_reset_guide(FINE_GUIDE_CELL)
				_seed_guide_from_goal()
			if _guide_open.is_empty():
				_guide_phase = false
				searching = false
				return
	var guide_budget := maxi(240, mini(GUIDE_MAX_EXPANSIONS, max_expansions * 2))
	var origin_radius := _guide_cell * 1.5 + 4.0
	var origin_radius_sq := origin_radius * origin_radius
	for _iteration in range(180):
		if Time.get_ticks_usec() >= deadline:
			return
		if _guide_open.is_empty() or _guide_expanded >= guide_budget:
			if _guide_origin_cost == INF:
				# 粗网格未连通起点时可能是窄竖井（如 24px），降级 8px 细网格重试一次。
				if _guide_cell > FINE_GUIDE_CELL:
					_reset_guide(FINE_GUIDE_CELL)
					return
				if _guide_open.is_empty():
					# 细网格也完全穷尽且未连通起点，目标被地形彻底封闭。
					_guide_phase = false
					searching = false
					return
			_guide_phase = false
			_guide_ready = not _guide_dist.is_empty()
			return
		var item := _guide_open.pop()
		var cell := _guide_nodes[int(item.y)]
		var cost := item.x
		if cost > float(_guide_dist.get(cell, INF)) + 0.0001:
			continue
		_guide_expanded += 1
		var cell_pos := _cell_pos(cell)
		if _guide_origin_cost == INF and cell_pos.distance_squared_to(origin) <= origin_radius_sq:
			_guide_origin_cost = cost
			# 继续向外扩展少量余量，让低燃料平台中转点也能获得准确距离场。
			_guide_stop_cost = cost * 1.15 + 0.4
		if _guide_origin_cost < INF and cost > _guide_stop_cost:
			_guide_phase = false
			_guide_ready = true
			return
		for dir: Vector2i in GUIDE_DIRS:
			var next := cell + dir
			if not _is_guide_free(next):
				continue
			if dir.x != 0 and dir.y != 0 and (
					not _is_guide_free(cell + Vector2i(dir.x, 0))
					or not _is_guide_free(cell + Vector2i(0, dir.y))):
				continue
			# 反向搜索：cell -> next 对应角色从 next 移动到 cell。
			# 若 next.y > cell.y，则角色需要向上飞/跳（dy = cell.y - next.y < 0）。
			var dx := absf(float(dir.x)) * _guide_cell
			var dy := float(cell.y - next.y) * _guide_cell
			var step_time := dx / maxf(_speed, 1.0)
			if dy < 0.0:
				step_time = maxf(step_time, absf(dy) / maxf(_flight_speed, 1.0))
			elif dy > 0.0:
				step_time = maxf(step_time, dy / maxf(_jump, _flight_speed))
			if dir.x != 0 and dir.y != 0:
				step_time *= 1.08
			var next_cost := cost + step_time
			if next_cost < float(_guide_dist.get(next, INF)) - 0.0001:
				_guide_dist[next] = next_cost
				_guide_open.push(next_cost, _guide_nodes.size())
				_guide_nodes.append(next)


func _seed_guide_from_goal() -> void:
	var reach_x := maxf(_guide_cell, _actor.attack_distance - 7.0)
	var center := _to_cell(target)
	var span_x := ceili(reach_x / _guide_cell)
	var span_y := ceili(22.0 / _guide_cell)
	for dy in range(-span_y, span_y + 1):
		for dx in range(-span_x, span_x + 1):
			var cell := center + Vector2i(dx, dy)
			var pos := _cell_pos(cell)
			if not _at_goal(pos) or not _is_guide_free(cell):
				continue
			if not _guide_dist.has(cell):
				_guide_dist[cell] = 0.0
				_guide_open.push(0.0, _guide_nodes.size())
				_guide_nodes.append(cell)


func _init_kinodynamic() -> void:
	# 同步 Phase 2 启动瞬间的真实位置与速度，避免 Phase 1 分帧期间自由下落导致起点与速度错位。
	origin = _actor.global_position
	# 出生点可能恰好贴着地面。留极小间隙，避免 cast_motion 将接触视为
	# “初始重叠”而忽略该地面，错误模拟出一条穿地路线。
	var initial := {"p": origin + Vector2(0, -0.02), "v": _actor.velocity.y, "fuel": _actor.flight_time_left,
		"ground": _actor.is_on_floor(), "g": 0.0, "parent": -1}
	_states.append(initial)
	_costs[_key(initial)] = 0.0
	_closest_ground_score = _distance_score(origin)
	_open.push(_heuristic(origin), 0)


func _simulate(current: Dictionary, direction: float, boost: bool, action_steps: int) -> Dictionary:
	var pos: Vector2 = current.p
	var vertical: float = current.v
	var fuel: float = current.fuel
	var grounded: bool = current.ground
	# 停下等待也是合法边，飞行耗尽后可在落脚点恢复，再继续上升。
	var steps := 15 if grounded and direction == 0.0 and not boost else action_steps
	var executed := 0
	var step := 0
	while step < steps:
		vertical += _gravity * STEP
		if grounded:
			fuel = minf(_capacity, fuel + _recovery * STEP)
		if boost:
			if grounded:
				vertical = -_jump
			elif fuel > 0.0 and vertical > -_flight_speed:
				vertical = -_flight_speed
				fuel = maxf(0.0, fuel - STEP)
		var horizontal := Vector2(direction * _speed * STEP, 0.0)
		var horizontal_fraction := _fraction(pos, horizontal)
		pos += horizontal * horizontal_fraction
		if horizontal_fraction < 0.999:
			pos.x -= signf(direction) * 0.01
		var motion := Vector2(0.0, vertical * STEP)
		var fraction := _fraction(pos, motion)
		pos += motion * fraction
		grounded = fraction < 0.999 and vertical >= 0.0
		if fraction < 0.999:
			pos.y -= signf(vertical) * 0.01
			vertical = 0.0
		if not bounds.has_point(pos):
			return {}
		executed += 1
		step += 1
		# 刚走离平台边缘仅下落数像素时，延续同向走 2 步确保真实 60Hz move_and_slide 完全落入井口、不会在下一拍折返挂回台面。
		if step == steps and steps == action_steps and current.ground and not grounded \
				and not boost and direction != 0.0 and pos.y - float(current.p.y) < 6.0:
			steps += 2
	if pos.distance_to(current.p) < 1.5 and absf(fuel - float(current.fuel)) < 0.06:
		return {}
	return {"p": pos, "v": vertical, "fuel": fuel, "ground": grounded,
		"g": float(current.g) + executed * STEP, "direction": direction,
		"boost": boost, "duration": executed * STEP}


func _needs_fine_alignment(current: Dictionary) -> bool:
	if not _guide_ready or not current.ground:
		return false
	var cell := _to_cell(current.p)
	var cur_d := _guide_cost_at(current.p)
	if cur_d >= INF:
		return false
	# 若正上方数格内存在更靠近目标的通道（例如窄竖井入口），启用精细半步对齐。
	for dy in [-1, -2]:
		for dx in [-1, 0, 1]:
			var above := cell + Vector2i(dx, dy)
			if _guide_dist.has(above) and float(_guide_dist[above]) < cur_d - 0.01:
				return true
	return false


func _fraction(pos: Vector2, motion: Vector2) -> float:
	var transform := _shape_offset
	transform.origin += pos
	_query.transform = transform
	_query.motion = motion
	return _space.cast_motion(_query)[0]


func _is_guide_free(cell: Vector2i) -> bool:
	if not _guide_free.has(cell):
		var point := _cell_pos(cell)
		if not bounds.has_point(point):
			_guide_free[cell] = false
		else:
			var transform := _shape_offset
			transform.origin += point
			_guide_query.transform = transform
			_guide_query.motion = Vector2.ZERO
			_guide_free[cell] = _space.intersect_shape(_guide_query, 1).is_empty()
	return _guide_free[cell]


func _to_cell(point: Vector2) -> Vector2i:
	return Vector2i(((point - GUIDE_OFFSET) / _guide_cell).round())


func _cell_pos(cell: Vector2i) -> Vector2:
	return Vector2(cell) * _guide_cell + GUIDE_OFFSET


func _guide_cost_at(pos: Vector2) -> float:
	var base := _to_cell(pos)
	if _guide_dist.has(base):
		return float(_guide_dist[base])
	var best := INF
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var c := base + Vector2i(dx, dy)
			if _guide_dist.has(c):
				var candidate := float(_guide_dist[c]) + pos.distance_to(_cell_pos(c)) / maxf(_speed, 1.0)
				if candidate < best:
					best = candidate
	return best


func _at_goal(pos: Vector2) -> bool:
	if absf(pos.x - target.x) > _actor.attack_distance - 7.0 or absf(pos.y - target.y) > 22.0:
		return false
	var ray := PhysicsRayQueryParameters2D.create(
		pos + Vector2(0, _actor_center_y),
		target + Vector2(0, _target_center_y), 1)
	ray.hit_from_inside = true
	return _space.intersect_ray(ray).is_empty()


func _straight_heuristic(pos: Vector2) -> float:
	return maxf(maxf(0.0, absf(pos.x - target.x) - _actor.attack_distance + 7.0) / maxf(_speed, 1.0),
		maxf(0.0, absf(pos.y - target.y) - 22.0) / maxf(_jump, _flight_speed))


func _heuristic(pos: Vector2) -> float:
	if _guide_ready:
		var guided := _guide_cost_at(pos)
		if guided < INF:
			return guided
		var base_cost := _guide_stop_cost if _guide_stop_cost < INF else _straight_heuristic(pos)
		return maxf(base_cost + pos.distance_to(origin) / maxf(_speed, 1.0), _straight_heuristic(pos))
	return _straight_heuristic(pos)


func _distance_score(pos: Vector2) -> float:
	if _guide_ready:
		var guided := _guide_cost_at(pos)
		if guided < INF:
			return guided
	# 使用两个轴的距离选接近点；只用 max 估价会忽略高处目标下方的横向进展。
	return Vector2((pos.x - target.x) / maxf(_speed, 1.0),
		(pos.y - target.y) / maxf(_flight_speed, 1.0)).length()


func _key(s: Dictionary) -> String:
	var p: Vector2 = s.p
	return "%d,%d,%d,%d,%d" % [roundi(p.x / 10.0), roundi(p.y / 10.0),
		roundi(float(s.v) / 140.0), roundi(float(s.fuel) / _fuel_bucket), int(s.ground)]


func _reconstruct(index: int) -> void:
	while int(_states[index].parent) >= 0:
		var state := _states[index]
		path.push_front(state)
		index = state.parent
