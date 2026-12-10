extends SceneTree
## 黑龙记载页登记 (fame.dat, Sw4Fame) + 场景色存档 (0x34 → 存档 +0xa24) 自查。
## godot --path godot -s res://scripts/tests/swd4_fame_test.gd -- --bg --park-mouse --game=swd4 --no-music --no-encounter --map=12103 [--out=截图目录]
## 1) 得物 3001 (0x487570 新节点 → 0x4876dd 类 2) / 3301 剧情外编号 5001 (不登记) / 换图 (0x491389 类 3)
## 2) 场景色 + 存 97 号 → 打乱 → 读档: fame 先读回 (0x4a5f5a), 背包重建再登记 (0x4a6090), 场景色恢复 (0x4a68cf)
## 3) 有 --out= 时打开记载页「物」「地」截图。输出 FAME4 ok / FAIL / PASS; 测试完删 97 号存档, fame4.json 还原

const SLOT := 97

var out := ""
var _started := false
var fails: Array = []
var _fame_bak := ""
var Sw4Fame: GDScript


func _process(_d: float) -> bool:
	if _started:
		return false
	_started = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	_run.call_deferred()
	return false


func _check(ok: bool, what: String) -> void:
	print("FAME4 %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _shot(name: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name))
	print("FAME4 shot ", out.path_join(name))


func _run() -> void:
	Sw4Fame = load("res://scripts/swd4/sw4_fame.gd")
	if FileAccess.file_exists(Sw4Fame.path()):
		_fame_bak = FileAccess.get_file_as_string(Sw4Fame.path())
		DirAccess.remove_absolute(Sw4Fame.path())
	var S = root.get_node("State")
	S.reset()
	change_scene_to_file("res://scenes/field.tscn")
	await _wait(5.0)
	var f = current_scene
	_check(f != null and f.player != null, "进图")
	if f == null or f.player == null:
		_finish()
		return
	_check(Sw4Fame.maps.has(12103), "进图登记类 3: 12103")
	S.give_item(3001, 2)
	S.give_item(3301, 1)
	S.give_item(5001, 1)
	_check(Sw4Fame.items.has(3001) and Sw4Fame.items.has(3301), "得物登记类 2: 3001 / 3301")
	_check(not Sw4Fame.items.has(5001), "5001 不在 [3001, 5000): 不登记")
	S.give_item(3001, -2)
	_check(Sw4Fame.items.has(3001), "用完 / 丢掉后图鉴仍在")
	f.set_world_tint(Color8(200, 120, 80))
	f.save_game(SLOT, f.snapshot())
	_check(FileAccess.file_exists(Sw4Fame.path()), "存档后写 fame4.json (0x4a574f → 0x471220)")
	# 打乱
	Sw4Fame.items.clear()
	Sw4Fame.maps.clear()
	S.sw4_tint = []
	_check(S.load_slot(SLOT), "读档")
	_check(Sw4Fame.items.has(3001) and Sw4Fame.items.has(3301), "读档后 fame 读回类 2 (3001 已不在背包也在)")
	_check(Sw4Fame.maps.has(12103), "读档后 fame 读回类 3")
	_check(S.sw4_tint == [200, 120, 80], "存档里的场景色 %s" % str(S.sw4_tint))
	change_scene_to_file("res://scenes/field.tscn")
	await _wait(5.0)
	f = current_scene
	_check(f != null and f.world_tint.is_equal_approx(Color8(200, 120, 80)), "读档进图后场景色 %s" % (str(f.world_tint) if f else "-"))
	# 新游戏: 链表沿用 fame (新游戏 0x49db60 不清), 场景色回白
	S.reset()
	f.new_game()
	_check(Sw4Fame.items.has(3301) and Sw4Fame.maps.has(12103), "新游戏仍有图鉴 (fame 跨存档)")
	f.set_world_tint(Color.WHITE)
	if out != "" and f:
		S.give_item(3301, 1)
		f.open_menu()
		await _wait(2.0)
		var mm: Node = f.get_node_or_null("MainMenu")
		if mm:
			mm.page = 0
			mm.sub = null
			mm._open_page(5)
			await _wait(1.0)
			var j = mm.sub
			j.cat = 2
			j.level = 2
			j.cls = 1   # 武器 (子类 202): 3301
			j._enter_list()
			await _wait(1.0)
			await _shot("jizai_item.png")
			j.cat = 3
			j.level = -1
			j.ctl = j._blank_ctl()
			await _wait(0.2)
			j.ctl.top = 7   # 段 25 第 8 项 = 12103
			await _wait(1.0)
			await _shot("jizai_map_visited.png")
			j.ctl.top = 8   # 12104 没去过 → 问号
			await _wait(0.6)
			await _shot("jizai_map_unvisited.png")
	_finish()


func _finish() -> void:
	var S = root.get_node("State")
	for ext in ["json", "meta.json", "png"]:
		var p: String = S._save_path(SLOT, ext)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	if _fame_bak != "":
		var fw := FileAccess.open(Sw4Fame.path(), FileAccess.WRITE)
		fw.store_string(_fame_bak)
	elif FileAccess.file_exists(Sw4Fame.path()):
		DirAccess.remove_absolute(Sw4Fame.path())
	print("FAME4 PASS" if fails.is_empty() else "FAME4 FAIL %s" % str(fails))
	quit(0 if fails.is_empty() else 1)
