extends SceneTree
## 黑龙剧情队友换图后隐身 (PR #16 #4): 姬良 0x0002 原始记录标志 0x7028 带 0x8 (不画模型)。照事件 237 → 240 的指令顺序跑:
## A 在场清 0x8 (0x26 改实例) → 换图写回常驻表 (0x495360) → 再搬回当前图生成 (0x4071c0 取常驻表标志) 仍可见;
## B 不在场时 0x26 只改常驻表 (0x40ce7b) → 进古墓 13004 姬良可见。结果 JILIANG PASS / FAIL
## godot --path godot -s res://scripts/tests/swd4_jiliang_test.gd -- --bg --park-mouse --game=swd4 --no-music --no-encounter --map=13003 --pos=11779,3704,19800
var _started := false
var fails: Array = []
var f


func _process(_d: float) -> bool:
	if _started:
		return false
	_started = true
	_run.call_deferred()
	return false


func _check(ok: bool, what: String) -> void:
	print("JILIANG %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _exec(code: Array) -> void:
	var vm = load("res://scripts/field/event_vm.gd").new(f, 1, 0xff02)
	vm.code = []
	vm.at = {}
	for i in code.size():
		vm.code.append([i] + code[i])
		vm.at[i] = i
	await vm.run()


func _desc(a) -> String:
	return "无" if a == null else "flags=0x%x hidden=%s visible=%s" % [a.flags, a.hidden, a.visible]


func _seen(a) -> bool:
	return a != null and not a.hidden and not (a.flags & 0x8) and a.visible


func _goto(mid: int, pos: Vector3) -> void:
	f.change_map(mid, pos, 0)
	await _wait(6.0)
	f = current_scene


func _run() -> void:
	change_scene_to_file("res://scenes/field.tscn")
	await _wait(6.0)
	f = current_scene
	# A: 事件 237 开头 —— 搬到当前图 13003、在场清 0x8、显示
	await _exec([["place_actor_map", 2, 13003, 11779, 3704, 19691], ["clear_actor_flag3", 2], ["show_actor", 2]])
	_check(_seen(f.actor(2)), "237: 13003 上姬良可见 (%s)" % _desc(f.actor(2)))
	await _goto(13004, Vector3(4031, 1095, 2105))
	await _exec([["place_actor_map", 2, 13004, 3396, 1095, 2514], ["show_actor", 2]])
	_check(_seen(f.actor(2)), "A: 在场清过 0x8 换图后再搬回当前图仍可见 (%s)" % _desc(f.actor(2)))
	# B: 回 13003, 姬良搬回来 (在场), 再照事件 240 结尾: 隐藏 → 搬去 13004 (移出) → 不在场清 0x8 → 显示 / 转向 / 动作
	await _goto(13003, Vector3(11779, 3704, 19800))
	await _exec([["place_actor_map", 2, 13003, 11779, 3704, 19691], ["set_actor_flag3", 2]])
	await _goto(13001, Vector3(15030, 3300, 14300))
	await _goto(13003, Vector3(11779, 3704, 19800))
	_check(f.actor(2) != null and f.actor(2).flags & 0x8, "在场置 0x8 换图回来仍带 0x8 (%s)" % _desc(f.actor(2)))
	await _exec([["hide_actor", 2], ["place_actor_map", 2, 13004, 3396, 1095, 2514], ["clear_actor_flag3", 2],
		["show_actor", 2], ["set_facing", 2, 180, 0], ["set_pose", 2, 127]])
	await _goto(13004, Vector3(4031, 1095, 2105))
	_check(_seen(f.actor(2)), "B: 事件 240 后进古墓 13004 姬良可见 (%s)" % _desc(f.actor(2)))
	print("JILIANG %s (%d fail)" % ["PASS" if fails.is_empty() else "FAIL", fails.size()])
	quit()
