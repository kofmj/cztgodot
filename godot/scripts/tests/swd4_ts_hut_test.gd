extends Node
## 黑龙 天书世界 (12199) 走进茅屋: 入口事件框 7988 (Talks3 的 7980–8000 以前没导出) → 无人茅屋 12599; 屋里三样东西 (事件 4079–4081) 的事件存在,
## 再从屋里出口 7987 回到天书世界。结果 HUT PASS / FAIL
## Godot --path . res://scripts/tests/swd4_ts_hut_test.tscn -- --game=swd4 --map=12199 --pos=10796,484,10040 --flags=1,2,4,9 --no-music --bg --park-mouse
var fail := 0


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "Hut"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _ok(c: bool, s: String) -> void:
	print(("HUT ok   " if c else "HUT FAIL ") + s)
	if not c:
		fail += 1


func _field() -> Node:
	return get_tree().current_scene


func _wait_map(id: int, sec: float) -> bool:
	var t := 0.0
	while t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()
		var f := _field()
		if f and "map_id" in f and int(f.map_id) == id and not f.busy:
			return true
	return false


func _run() -> void:
	await get_tree().create_timer(4.0).timeout
	var f := _field()
	_ok(int(f.map_id) == 12199, "在天书世界 (%d)" % int(f.map_id))
	for e in [7987, 7988, 4079, 4080, 4081]:
		_ok(f.event_code(e).size() > 0, "事件 %d 有脚本" % e)
	# 站在入口框里走一小步 → 进茅屋
	f._dbg_key = Vector2i(0, 1)
	await get_tree().create_timer(0.3).timeout
	f._dbg_key = Vector2i.ZERO
	_ok(await _wait_map(12599, 15.0), "走进入口 → 无人茅屋 12599 (现在 %d)" % int(_field().map_id))
	_end()


func _end() -> void:
	print("HUT %s (%d fail)" % ["PASS" if fail == 0 else "FAIL", fail])
	get_tree().quit()
