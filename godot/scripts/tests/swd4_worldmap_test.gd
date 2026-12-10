extends Node
## 黑龙 模式 11 大地图选点 (WorldMapSwd4) 自查。用法 (godot 目录):
##   Godot --path . res://scripts/tests/swd4_worldmap_test.tscn -- --game=swd4 --map=12001 --pos=9920,1140,13445 --no-music [--shots=目录] [--bg --park-mouse]
## 输出 SW4W ok / FAIL / PASS

var _fail := 0
var _shots := ""


func _ok(c: bool, s: String) -> void:
	print(("SW4W ok   " if c else "SW4W FAIL ") + s)
	if not c:
		_fail += 1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (load("res://scripts/tests/swd4_worldmap_test.gd") as GDScript).new()
		r.name = "Sw4WorldMapTest"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _key(k: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func _tap(k: Key) -> void:
	_key(k, true)
	await _wait(0.05)
	_key(k, false)
	await _wait(0.1)


func _shot(name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shots)
	get_viewport().get_texture().get_image().save_png(_shots.path_join(name + ".png"))
	print("SW4W shot " + name)


func _ui() -> WorldMapSwd4:
	for c in get_tree().current_scene.get_children():
		if c is WorldMapSwd4:
			return c
	return null


func _run() -> void:
	await _wait(3.0)
	var field: Node = get_tree().current_scene
	for f in [3818, 3819, 3820, 3821, 3822, 3823]:
		State.set_flag(f)
	State.set_flag(3824, false)
	_ok(WorldMapSwd4.node_for_map(12001) == 3818 and WorldMapSwd4.node_for_map(12004) == 3824 and WorldMapSwd4.node_for_map(13001) == 0, "地图 → 节点对照表")

	# 1) 事件 0xc7(3818): 不能取消, → 选到楚地 (x 672 → 873 最近), 确认 → 到达事件 7363
	WorldMapSwd4.cancel_ok = false
	WorldMapSwd4.kind = 0
	var res := [null]
	var go := func(): res[0] = await WorldMapSwd4.run(field, 3818)
	go.call()
	await _wait(0.8)
	var ui := _ui()
	_ok(ui != null, "界面打开")
	_ok(field.busy, "期间 field.busy")
	_ok(WorldMapSwd4.cur_node() == 3818 and ui._sel == 3818, "当前 / 选中 = 3818")
	_ok(ui._scroll == Vector2i(-352, -104), "居中 3818 左上角: 卷动 (320−672, 240−344)")
	await _shot("wm_open")
	await _tap(KEY_ESCAPE)
	_ok(_ui() != null, "事件进入时 Esc 不能取消")
	await _tap(KEY_RIGHT)
	_ok(ui._sel == 3821, "→ 选到楚地 3821 (x 873)")
	await _tap(KEY_RIGHT)
	_ok(ui._sel == 3820, "再 → 齐地 3820 (x 895)")
	await _tap(KEY_LEFT)
	await _tap(KEY_LEFT)
	_ok(ui._sel == 3818, "← ← 回韩楚边境 (873 → 672)")
	await _tap(KEY_LEFT)
	_ok(ui._sel == 3819, "← 韩魏 3819 (x 606)")
	await _shot("wm_sel")
	await _tap(KEY_ENTER)
	_ok(ui.state == 1, "Enter → 询问框")
	await _wait(1.2)
	await _shot("wm_ask")
	await _tap(KEY_ENTER)
	await _wait(0.3)
	_ok(ui.state == 2 or ui.state == 3, "选「是」→ 移动标记")
	await _shot("wm_move")
	var t := 0.0
	while res[0] == null and t < 10.0:
		await _wait(0.1)
		t += 0.1
	_ok(res[0] == 7361, "到达事件 7361 (韩魏), 实际 %s" % str(res[0]))
	_ok(WorldMapSwd4.cur_node() == 3819, "当前节点 → 3819")
	_ok(_ui() == null and not field.busy, "界面关闭, busy 恢复")

	# 2) 符纸鹤: arm(1) 后 Esc 取消 → −1, 不扣
	State.give_item(WorldMapSwd4.CRANE, 2)
	_ok(WorldMapSwd4.arm(1) and WorldMapSwd4.cancel_ok, "0x489070(1): 当前节点旗标已置 → 可取消")
	res[0] = null
	go = func(): res[0] = await WorldMapSwd4.run(field, 3819)
	go.call()
	await _wait(0.8)
	await _tap(KEY_ESCAPE)
	await _wait(0.2)
	_ok(res[0] == -1 and not WorldMapSwd4.cancel_ok, "Esc 取消返回 −1, 清 [0xa35538]")
	_ok(Sw4Bag.total(WorldMapSwd4.CRANE) == 2, "取消不扣符纸鹤")

	# 3) 符纸鹤确认: 扣一张; 云中界解锁后画浮岛
	State.set_flag(3824)
	WorldMapSwd4.arm(1)
	res[0] = null
	go = func(): res[0] = await WorldMapSwd4.run(field, 3819)
	go.call()
	await _wait(0.8)
	ui = _ui()
	_ok(ui._cloud_on, "旗标 3824 → 画云中界浮岛")
	await _tap(KEY_UP)   # ↑ = 向右找: 3819 x 606 → 3818 x 672
	_ok(ui._sel == 3818, "↑ 同 →: 选到 3818")
	await _shot("wm_cloud")
	await _tap(KEY_ENTER)
	await _wait(1.2)
	await _tap(KEY_ENTER)
	t = 0.0
	while res[0] == null and t < 10.0:
		await _wait(0.1)
		t += 0.1
	_ok(res[0] == 7360, "到达事件 7360")
	_ok(Sw4Bag.total(WorldMapSwd4.CRANE) == 1, "选「是」扣一张符纸鹤")

	# 4) 当前节点旗标没置 → 0x489070 失败
	State.set_flag(3818, false)
	WorldMapSwd4.cancel_ok = false
	_ok(not WorldMapSwd4.arm(0) and not WorldMapSwd4.cancel_ok, "当前节点旗标未置 → 0x489070 返回 0")
	print("SW4W %s (%d fail)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit()
