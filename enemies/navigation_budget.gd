extends RefCounted
## 同一物理步内，所有寻路器共享搜索时间。只记录实例 ID，不持有离场敌人。

const FRAME_USEC := 2500

static var _frame := -1
static var _remaining := 0
static var _requests := 0
static var _share := 0
static var _waiting: Dictionary[int, bool] = {}
static var _priority: Dictionary[int, bool] = {}


static func run(step: Callable, limit_usec: int = FRAME_USEC) -> void:
	var frame := Engine.get_physics_frames()
	if frame != _frame:
		if frame != _frame + 1:
			_requests = 0
			_waiting.clear()
		_frame = frame
		_remaining = FRAME_USEC
		_share = maxi(1, FRAME_USEC / maxi(1, _requests))
		_requests = 0
		_priority = _waiting
		_waiting = {}

	_requests += 1
	var id := step.get_object_id()
	# 给上一帧没轮到的搜索留出份额，避免处理顺序靠后的敌人一直等待。
	var available := _remaining
	if not _priority.erase(id):
		available -= _priority.size() * _share
	if available <= 0:
		_waiting[id] = true
		return
	var start := Time.get_ticks_usec()
	step.call(start + mini(available, mini(_share, limit_usec)))
	_remaining -= Time.get_ticks_usec() - start
