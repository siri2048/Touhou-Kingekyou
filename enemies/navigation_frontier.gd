extends RefCounted

# A* 开放列表使用二叉最小堆。向量依次保存总代价和搜索节点下标。
var _heap: Array[Vector2] = []


func clear() -> void:
	_heap.clear()


func is_empty() -> bool:
	return _heap.is_empty()


func push(priority: float, index: int) -> void:
	_heap.append(Vector2(priority, index))
	var child := _heap.size() - 1
	while child > 0:
		var parent := (child - 1) / 2
		if _heap[parent].x <= _heap[child].x:
			break
		var item := _heap[parent]
		_heap[parent] = _heap[child]
		_heap[child] = item
		child = parent


func pop() -> Vector2:
	var item := _heap[0]
	var last: Vector2 = _heap.pop_back()
	if _heap.is_empty():
		return item
	_heap[0] = last
	var parent := 0
	while parent * 2 + 1 < _heap.size():
		var child := parent * 2 + 1
		if child + 1 < _heap.size() and _heap[child + 1].x < _heap[child].x:
			child += 1
		if _heap[parent].x <= _heap[child].x:
			break
		var next := _heap[child]
		_heap[child] = _heap[parent]
		_heap[parent] = next
		parent = child
	return item
