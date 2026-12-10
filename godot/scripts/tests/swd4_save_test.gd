extends SceneTree
## 黑龙存读档往返 + 存档画面截图: 进地图 → 改状态 → 存 98 号 → 再改乱 → 读 98 号 → 重进地图后逐项比对 → SAVE4 PASS / FAIL
## godot --path godot -s res://scripts/tests/swd4_save_test.gd -- --bg --game=swd4 --no-music --no-encounter --map=12103 [--out=截图目录]
## 测试完删掉 98 号存档

const SLOT := 98

var out := ""
var _started := false
var fails: Array = []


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
	print("SAVE4 %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _shot(name: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name))
	print("SAVE4 shot ", out.path_join(name))


func _run() -> void:
	var S = root.get_node("State")
	S.reset()
	change_scene_to_file("res://scenes/field.tscn")
	await _wait(5.0)
	var f = current_scene
	_check(f != null and f.player != null, "进图")
	if f == null or f.player == null:
		_finish()
		return
	# 改状态: 钱 / 资源 / 旗标 / 队员 (升两级、扣血) / 物品 / 主角位置朝向 / 镜头
	S.set_flag(2, true)
	S.money = 4321
	S.metal = 12
	S.wood = 34
	S.coal = 5
	S.give_item(3001, 3)
	var m1: Dictionary = S.member(1)
	S.add_exp(1, S.exp_threshold(int(m1.lv) + 1, 1) - int(m1.exp))
	m1.hp = maxi(int(m1.hp) - 17, 1)
	var m2: Dictionary = S.member(2)
	f.player.set_game_pos(f.player.gpos + Vector3(40, 0, 30))
	f.player.set_facing(135.0)
	await _wait(0.5)
	f.cam.set_distance(f.cam.dt + 120.0)
	await _wait(1.0)
	var want: Dictionary = {
		"money": 4321, "metal": 12, "wood": 34, "coal": 5, "item3001": S.item_count(3001), "flag2": true,
		"lv1": int(m1.lv), "hp1": int(m1.hp), "exp1": int(m1.exp), "atk1": int(m1.atk), "A1": (m1.A as Array).duplicate(),
		"lv2": int(m2.lv), "hp2": int(m2.hp),
		"map": f.map_id, "pos": f.player.gpos, "facing": f.player.facing, "camd": f.cam.dt,
	}
	f.save_game(SLOT, f.snapshot())
	var h: Dictionary = S.slot_header(SLOT)
	_check(Array(h.get("party", [])).map(func(x): return int(x)) == [1, 2, 0], "头信息队伍 %s (旗标 1 / 2 置位, 4 没有)" % str(h.get("party")))
	_check(int(h.get("levels", [0])[0]) == want.lv1 and int(h.get("money", 0)) == 4321, "头信息等级 %s 钱 %s" % [str(h.get("levels")), str(h.get("money"))])
	# 存档画面截图
	var sc = load("res://scripts/field/save_load_screen.gd").new()
	sc.mode = "save"
	sc.field = f
	f.add_child(sc)
	await _wait(1.2)
	var inner = sc.get_child(0) if sc.get_child_count() else null
	_check(inner != null and inner.get_script() == load("res://scripts/swd4/save_load_swd4.gd"), "黑龙用 SaveLoadSwd4")
	if inner:
		inner.top = SLOT - 1
		inner.cursor = 1
		inner._reload()
	await _wait(0.6)
	await _shot("save_screen.png")
	if inner:
		inner._cancel()
	await _wait(0.3)
	# 改乱
	S.money = 1
	S.give_item(3001, -3)
	S.set_flag(2, false)
	m1.hp = 1
	m1.lv = 1
	f.player.set_game_pos(f.player.gpos + Vector3(-300, 0, 0))
	# 读回
	_check(S.load_slot(SLOT), "读档")
	change_scene_to_file("res://scenes/field.tscn")
	await _wait(5.0)
	f = current_scene
	var r1: Dictionary = S.member(1)
	_check(S.money == 4321 and S.metal == 12 and S.wood == 34 and S.coal == 5, "钱 / 资源 %d %d %d %d" % [S.money, S.metal, S.wood, S.coal])
	_check(S.item_count(3001) == want.item3001 and S.test_flag(2), "物品 %d / 旗标 2 %s" % [S.item_count(3001), str(S.test_flag(2))])
	_check(int(r1.lv) == want.lv1 and int(r1.hp) == want.hp1 and int(r1.exp) == want.exp1 and int(r1.atk) == want.atk1, "水镜 lv %s hp %s exp %s atk %s" % [r1.lv, r1.hp, r1.exp, r1.atk])
	_check(r1.lv is int and (r1.A as Array).all(func(x): return x is int) and r1.A == want.A1, "水镜属性 A 读回是整数 %s" % str(r1.A))
	_check(int(S.member(2).lv) == want.lv2 and int(S.member(2).hp) == want.hp2, "姬良 lv / hp")
	# 读档后再升一级, 和没存读过的公式结果一致 (整除不变成小数除法)
	var lv_before := int(r1.lv)
	S.add_exp(1, S.exp_threshold(lv_before + 1, 1) - int(r1.exp))
	var ref: Dictionary = S._swd4_new_member(1)
	while int(ref.lv) < int(r1.lv):
		S._swd4_level_up(1, ref)
	_check(int(r1.hp_max) == int(ref.hp_max) and int(r1.atk) == int(ref.atk) and r1.atk is int, "读档后升级 hp_max %s/%s atk %s/%s" % [r1.hp_max, ref.hp_max, r1.atk, ref.atk])
	_check(f != null and f.map_id == want.map, "地图 %s" % str(f.map_id if f else -1))
	if f and f.player:
		_check((f.player.gpos as Vector3).distance_to(want.pos) < 1.0, "主角位置 %s / %s" % [str(f.player.gpos), str(want.pos)])
		_check(absf(float(f.player.facing) - float(want.facing)) < 0.5, "朝向 %s" % str(f.player.facing))
		_check(absf(float(f.cam.dt) - float(want.camd)) < 1.0, "镜头距离 %s / %s" % [str(f.cam.dt), str(want.camd)])
	await _shot("after_load.png")
	_finish()


func _finish() -> void:
	var S = root.get_node("State")
	for ext in ["json", "meta.json", "png"]:
		if OS.get_cmdline_user_args().has("--keep"):
			break
		var p: String = S._save_path(SLOT, ext)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("SAVE4 PASS" if fails.is_empty() else "SAVE4 FAIL %s" % str(fails))
	quit(0 if fails.is_empty() else 1)
