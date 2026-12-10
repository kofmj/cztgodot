extends Node
## 黑龙地图角色 ACT 冻结测试 (field 收到 --act-frozen-test 时挂上): 需同时给 --game=swd4 --map=12101 --auto-advance=0.05 --no-encounter
## 原版逻辑循环 0x4afae0 只对带 0x20 的角色每 tick 调 ACT 播放器 0x436d60 (0x4b003d / 0x4b00e3 / 0x4b0189), 模型帧只由 AP 写 (0x4373cc)
## 墨家大寨 2042 (ACT 1002 动作 0, 51 帧循环, 标志 0x2040 没有 0x20):
## 1. 载入后停在第一帧不动; 主角照常
## 2. set_pose 0x15 (0x40b780 置 0x20) → 开始播
## 3. set_actor_flag5 0 (0x40dade 清 0x20) → 停在当前帧
## 4. walk_to 0x1d: 开始时清 0x20 (0x4944dc), 走动中移动函数推进 ACT (0x4943bb), 走完置 0x20 (0x494aff) 继续播
## 结果打印 AF PASS / AF FAIL

var field: Node
var fails: Array = []


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("AF %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _pos(a: FieldActor) -> float:
	return a._ap.current_animation_position if a._ap else -1.0


func _run() -> void:
	while field.busy or field.player == null:
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	var a: FieldActor = field.actor(2042)
	_check(a != null and a._ap != null, "2042 在场且有动画")
	if a == null or a._ap == null:
		_done()
		return
	_check(not (a.flags & 0x20), "2042 标志没有 0x20 (0x%x)" % a.flags)
	var p0 := _pos(a)
	var t0 := a.pose_tick
	await get_tree().create_timer(1.5).timeout
	_check(is_equal_approx(_pos(a), p0) and a.pose_tick == t0 and t0 == 0.0, "载入后停在第一帧 (动画位置 %.3f → %.3f, 帧 %.1f)" % [p0, _pos(a), a.pose_tick])
	var pp := field.player as FieldActor
	_check(not pp._act_frozen(), "主角不冻结")
	var vm := EventVM.new(field, 0)
	await vm._exec([0, "set_pose", 2042, 0])
	_check(bool(a.flags & 0x20), "set_pose 后置 0x20")
	await get_tree().create_timer(1.0).timeout
	var p1 := _pos(a)
	_check(p1 > 0.2 and a.pose_tick > 10.0, "set_pose 后开始播 (动画位置 %.3f, 帧 %.1f)" % [p1, a.pose_tick])
	await vm._exec([0, "set_actor_flag5", 2042, 0])
	await get_tree().create_timer(0.1).timeout
	var p2 := _pos(a)
	var t2 := a.pose_tick
	await get_tree().create_timer(1.0).timeout
	_check(is_equal_approx(_pos(a), p2) and a.pose_tick == t2, "清 0x20 后停在当前帧 (%.3f → %.3f)" % [p2, _pos(a)])
	var dst: Vector3 = a.gpos + Vector3(300, 0, 0)
	await vm._exec([0, "walk_to", 2042, dst.x, dst.y, dst.z])
	_check(not (a.flags & 0x20), "walk_to 开始清 0x20")
	var t3 := a.pose_tick
	await get_tree().create_timer(0.3).timeout
	_check(a.is_moving() and a.pose_tick != t3, "走动中照常推进 (帧 %.1f → %.1f)" % [t3, a.pose_tick])
	var w := 0.0
	while a.is_moving() and w < 10.0:
		await get_tree().create_timer(0.1).timeout
		w += 0.1
	await get_tree().create_timer(0.1).timeout
	_check(not a.is_moving() and bool(a.flags & 0x20), "走完置 0x20")
	var p4 := _pos(a)
	await get_tree().create_timer(0.5).timeout
	_check(not is_equal_approx(_pos(a), p4), "走完后继续播 (%.3f → %.3f)" % [p4, _pos(a)])
	_done()


func _done() -> void:
	print("AF PASS" if fails.is_empty() else "AF FAIL %s" % str(fails))
	get_tree().quit()
