extends Node
## 苍之涛 战斗逃跑当场执行 (0x44d0c3 / 0x4512f2 → 0x44ee8f): 指令环打开时按 Q / R → 同一回合立刻掷逃跑。结果 ESCNOW PASS / FAIL
var fail := 0


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "EscNow"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _ok(c: bool, s: String) -> void:
	print(("ESCNOW ok   " if c else "ESCNOW FAIL ") + s)
	if not c:
		fail += 1


func _wait_ring(b: Battle) -> bool:
	for i in 5400:
		await get_tree().process_frame
		if b.result != "":
			return false
		if not b.hud._ring.is_empty() and b.active:
			return true
	return false


func _press(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)


func _run() -> void:
	var b: Battle = null
	for i in 900:
		await get_tree().process_frame
		var fs := get_tree().root.find_children("*", "Battle", true, false)
		if fs.size():
			b = fs[0]
			break
	_ok(b != null, "进入战斗")
	if b == null:
		return _end()
	var tries := 0
	# 先两次必失败 (敌方速度拉满), 再一次必成功 (敌方速度 0、我方拉满): Q / R 都试到, 成功 / 失败两条路都走到
	for step in [[KEY_Q, false], [KEY_R, false], [KEY_R, true]]:
		var key: Key = step[0]
		if not await _wait_ring(b):
			break
		tries += 1
		var who: BattleUnit = b.active
		var n0: int = b.actions_done
		var spd0 := {}
		for x in b.units:
			if x:
				spd0[x] = x.base.get("spd", 0)
				x.base["spd"] = (100000 if x.party else 0) if step[1] else (0 if x.party else 100000)
		await _press(key)
		var outcome := ""
		for i in 120:   # 原版当场执行: 2 秒内必须有结果, 而且还是同一个单位的回合
			await get_tree().process_frame
			if b.result == "escape":
				outcome = "逃跑成功"
				break
			if b._msg_text.contains("逃跑失败") and b.actions_done == n0 + 1:
				outcome = "逃跑失败"
				break
		_ok(outcome == ("逃跑成功" if step[1] else "逃跑失败"), "%s 按 %s → %s (同一回合, 行动者 %s)" % [tries, OS.get_keycode_string(key), outcome if outcome else "没反应", who.name])
		b._msg_text = ""
		for x in spd0:
			x.base["spd"] = spd0[x]
		if b.result != "":
			break
	_ok(tries > 0, "至少试了一次")
	_end()


func _end() -> void:
	print("ESCNOW %s (%d fail)" % ["PASS" if fail == 0 else "FAIL", fail])
	get_tree().quit()
