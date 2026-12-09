extends RefCounted
## 带速度、飞行余量的运动状态 A*。每条边用角色碰撞体模拟，而不是只查视线。
## 搜索分帧进行，平台/墙体一律来自 World 碰撞层，不依赖 TileMap 的绘制方式。

const STEP := 1.0 / 30.0
const ACTION_STEPS := 6
const DIRECTIONS := [-1.0, 1.0, 0.0]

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
var _space: PhysicsDirectSpaceState2D
var _shape_offset := Transform2D.IDENTITY
var _speed := 135.0
var _jump := 360.0
var _flight_speed := 190.0
var _capacity := 1.6
var _recovery := 0.8
var _gravity := 980.0
var _states: Array[Dictionary] = []
var _open: Array[Vector2] = [] # (priority, state index), binary min heap
var _costs: Dictionary = {}
var _closest_ground_index := -1
var _closest_ground_score := INF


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
	var collider := actor.get_node("CollisionShape2D") as CollisionShape2D
	_shape_offset = collider.global_transform
	_shape_offset.origin -= origin
	_query.shape = collider.shape
	_query.collision_mask = actor.collision_mask
	_query.collide_with_areas = false
	_query.exclude = [actor.get_rid()]
	_query.margin = 0.001
	path.clear()
	path_complete = false
	_states.clear()
	_open.clear()
	_costs.clear()
	expanded = 0
	_closest_ground_index = -1
	_closest_ground_score = _distance_score(origin)
	searching = true
	# 出生点可能恰好贴着地面。留极小间隙，避免 cast_motion 将接触视为
	# “初始重叠”而忽略该地面，错误模拟出一条穿地路线。
	var initial := {"p": origin + Vector2(0, -0.02), "v": actor.velocity.y, "fuel": actor.flight_time_left,
		"ground": actor.is_on_floor(), "g": 0.0, "parent": -1}
	_states.append(initial)
	_costs[_key(initial)] = 0.0
	_push(_heuristic(origin), 0)


func advance(node_budget: int = 24) -> void:
	if not searching:
		return
	_space = _actor.get_world_2d().direct_space_state
	var started := Time.get_ticks_usec()
	for _iteration in range(node_budget):
		if _open.is_empty() or expanded >= max_expansions:
			# 玩家被遮挡或完整路线超出本次预算时，也继续接近。
			# 只使用可落脚的终点，避免停在半空后等待规划而坠落。
			if _closest_ground_index >= 0:
				_reconstruct(_closest_ground_index)
			searching = false
			return
		var index := _pop()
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
		for direction in DIRECTIONS:
			for boost in [false, true]:
				var next := _simulate(current, direction, boost)
				if next.is_empty():
					continue
				var key := _key(next)
				if float(next.g) >= float(_costs.get(key, INF)) - 0.001:
					continue
				_costs[key] = next.g
				next.parent = index
				_states.append(next)
				# 加权 A* 优先较快找到可行路线，不承诺最短路线。
				_push(float(next.g) + 1.5 * _heuristic(next.p), _states.size() - 1)
		# 一个敌人的规划最多占用约 2 ms；至少完成一次展开。
		if Time.get_ticks_usec() - started >= 2000:
			break


func _simulate(current: Dictionary, direction: float, boost: bool) -> Dictionary:
	var pos: Vector2 = current.p
	var vertical: float = current.v
	var fuel: float = current.fuel
	var grounded: bool = current.ground
	# 停下等待也是合法边，飞行耗尽后可在落脚点恢复，再继续上升。
	var steps := 15 if grounded and direction == 0.0 and not boost else ACTION_STEPS
	for _step in range(steps):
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
			pos.x -= direction * 0.01
		var motion := Vector2(0.0, vertical * STEP)
		var fraction := _fraction(pos, motion)
		pos += motion * fraction
		grounded = fraction < 0.999 and vertical >= 0.0
		if fraction < 0.999:
			pos.y -= signf(vertical) * 0.01
			vertical = 0.0
		if not bounds.has_point(pos):
			return {}
	if pos.distance_to(current.p) < 2.0 and absf(fuel - float(current.fuel)) < 0.06:
		return {}
	return {"p": pos, "v": vertical, "fuel": fuel, "ground": grounded,
		"g": float(current.g) + steps * STEP, "direction": direction,
		"boost": boost, "duration": steps * STEP}


func _fraction(pos: Vector2, motion: Vector2) -> float:
	var transform := _shape_offset
	transform.origin += pos
	_query.transform = transform
	_query.motion = motion
	return _space.cast_motion(_query)[0]


func _at_goal(pos: Vector2) -> bool:
	if absf(pos.x - target.x) > _actor.attack_distance - 7.0 or absf(pos.y - target.y) > 22.0:
		return false
	var ray := PhysicsRayQueryParameters2D.create(pos + Vector2(0, -28), target + Vector2(0, -28), 1)
	ray.hit_from_inside = true
	return _space.intersect_ray(ray).is_empty()


func _heuristic(pos: Vector2) -> float:
	return maxf(maxf(0.0, absf(pos.x - target.x) - _actor.attack_distance + 7.0) / maxf(_speed, 1.0),
		maxf(0.0, absf(pos.y - target.y) - 22.0) / maxf(_jump, _flight_speed))


func _distance_score(pos: Vector2) -> float:
	# 使用两个轴的距离选接近点；只用 max 估价会忽略高处目标下方的横向进展。
	return Vector2((pos.x - target.x) / maxf(_speed, 1.0),
		(pos.y - target.y) / maxf(_flight_speed, 1.0)).length()


func _key(s: Dictionary) -> String:
	var p: Vector2 = s.p
	return "%d,%d,%d,%d,%d" % [roundi(p.x / 12.0), roundi(p.y / 12.0),
		roundi(float(s.v) / 90.0), roundi(float(s.fuel) / 0.1), int(s.ground)]


func _reconstruct(index: int) -> void:
	while int(_states[index].parent) >= 0:
		var state := _states[index]
		path.push_front(state)
		index = state.parent


func _push(priority: float, index: int) -> void:
	_open.append(Vector2(priority, index))
	var child := _open.size() - 1
	while child > 0:
		var parent := (child - 1) / 2
		if _open[parent].x <= _open[child].x:
			break
		var item := _open[parent]
		_open[parent] = _open[child]
		_open[child] = item
		child = parent


func _pop() -> int:
	var index := int(_open[0].y)
	var last: Vector2 = _open.pop_back()
	if _open.is_empty():
		return index
	_open[0] = last
	var parent := 0
	while parent * 2 + 1 < _open.size():
		var child := parent * 2 + 1
		if child + 1 < _open.size() and _open[child + 1].x < _open[child].x:
			child += 1
		if _open[parent].x <= _open[child].x:
			break
		var item := _open[parent]
		_open[parent] = _open[child]
		_open[child] = item
		parent = child
	return index
