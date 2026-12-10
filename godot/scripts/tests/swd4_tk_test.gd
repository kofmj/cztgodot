extends Node
## 任务 K 自查: 黑龙 天书 ↔ 战斗衔接的非战斗部分 (战斗部分用 --b4-script 实测)。
## Godot --path godot res://scripts/tests/swd4_tk_test.tscn -- --bg --park-mouse --game=swd4 --no-music --no-encounter --map=12001 --pos=1000,0,1000 [--out=截图目录]
##   1) Sw4Facility.guard_died (0x4f3720): 删主护驾、住屋格、补主护驾、重建护驾表; +0x13a == 0 / 序号对不上 → false
##   2) Sw4Artifact.map_time_check ([0xb3e980] ≥ 1800 → 0x471a50(3, 1800, 0))
##   3) 商店买东西 0x471a50(5, 总价) / 丢弃 0x471a50(8, 售价)
##   4) 奇术页: 已装备仙术并进槽 1 (姬良) 的技能表 (0x4b70e0)
## 输出 TK4 ok / FAIL, 最后 TK4 PASS / FAIL

var fails: Array = []
var _started := false
var out := ""
var f: Node


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (load("res://scripts/tests/swd4_tk_test.gd") as GDScript).new()
		r.name = "Sw4TkTest"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func create_timer(t: float) -> SceneTreeTimer:
	return get_tree().create_timer(t)


func _check(ok: bool, what: String) -> void:
	print("TK4 %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _shot(name: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name))


func _key(k: int) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await create_timer(0.07).timeout
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await create_timer(0.07).timeout


## 住屋 (编号 1, 3 格) 住 a / b / 0x86, 鬼神阵 (序号 seq) 主护驾 a、阵位 2 = b
func _setup_array(a: int, b: int, seq: int) -> Dictionary:
	var S = State
	S.sw4_fac = []
	Sw4Facility.tianshu_init()
	var house: Dictionary = S.sw4_fac[0]
	Sw4Facility.add_monster(a)
	Sw4Facility.add_monster(b)
	var arr := Sw4Facility.new_node(16)
	arr.built = 1
	arr.placed = 1
	arr.cap = 5
	arr.seq = seq
	arr.slots = [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]]
	Sw4TsArray.add_to(arr, 1, house, 1)
	Sw4TsArray.add_to(arr, 2, house, 2)
	Sw4TsArray.recompute()
	return arr


func _run() -> void:
	var S = State
	await create_timer(5.0).timeout
	f = get_tree().current_scene
	Battle.load_db()
	# ---- 1) 0x4f3720 ----
	var arr := _setup_array(115, 116, 0)
	var house: Dictionary = S.sw4_fac[0]
	_check(int(S.sw4_gs[0].id) == 115 and int(house.slots[1][1]) == int(arr.id), "建阵: 主护驾 115, 住屋格工作字节 = 阵编号 (%s)" % str(house.slots))
	var ok := Sw4Facility.guard_died(0)
	_check(ok, "0x4f3720(0) 返回 1")
	_check(int(house.slots[1][0]) == 0 and int(house.cnt) == 2, "住屋里 115 的格清掉, +0x134 3 → 2 (%s cnt %d)" % [str(house.slots), int(house.cnt)])
	_check(int(arr.slots[0][0]) == 116 and int(arr.slots[0][2]) == 1 and int(arr.cnt) == 1, "0x4e74b0: 116 补进主护驾, 位置 1, cnt 1 (%s)" % str(arr.slots))
	_check(int(S.sw4_gs[0].id) == 116, "0x4e2910 重建: 护驾表第 0 格 = 116")
	_check(not Sw4Facility.has_monster(115), "115 永久失去")
	# +0x13a == 0 (主护驾没有来源住屋) → 0, 不改
	arr.slots[0][1] = 0
	_check(not Sw4Facility.guard_died(0) and int(arr.slots[0][0]) == 116, "主护驾 +0x13a == 0 → 返回 0, 不删")
	# 序号对不上 (原版按 +0x19c 比 k)
	arr = _setup_array(115, 116, 1)
	_check(not Sw4Facility.guard_died(0) and int(S.sw4_gs[0].id) == 115, "阵序号 1, k = 0 → 找不到, 不删 (按 +0x19c 比, 不按链表第几个)")
	_check(Sw4Facility.guard_died(1) and int(S.sw4_gs[0].id) == 116, "k = 1 → 删")
	# ---- 2) 游戏时间 0x4afaa9 ----
	S.set_flag(1, true)
	S.set_flag(2, true)
	S.set_flag(4, true)
	var eq: Array = S.equip.get(1, [0, 0, 0, 0, 0, 0, 0, 0])
	while eq.size() < 8:
		eq.append(0)
	eq[4] = 3216   # 计时红包 x41a 0x39 (门槛 1800)
	eq[5] = 3220   # 消费符 x41a 0x3a (门槛 10000)
	S.equip[1] = eq
	S.sw4_art = []
	Sw4Artifact.add(3216, 0, 0)
	Sw4Artifact.add(3220, 0, 0)
	S.play_seconds = 100.0
	S.sw4_tmark = 100
	var sp0: int = int(S.member(1).sp_max)
	S.play_seconds = 1899.0
	_check(Sw4Artifact.map_time_check().is_empty() and int(S.sw4_tmark) == 100 and int(Sw4Artifact.find(3216).cnt) == 0, "1799 秒: 不计")
	S.play_seconds = 1900.5
	var tips: Array = Sw4Artifact.map_time_check()
	var n := Sw4Artifact.find(3216)
	_check(int(S.sw4_tmark) == 1900 and int(n.sp) == 2 and int(S.member(1).sp_max) == sp0 + 2 and tips.size() == 1,
		"1800 秒: [0xb3e980] 清 0, 0x471a50(3, 1800) → 体力上限 +2·等级 (%d → %d), 提示 %s" % [sp0, int(S.member(1).sp_max), str(tips)])
	_check(Sw4Artifact.map_time_check().is_empty(), "同一秒再查: 不计")
	# ---- 3) 商店 0x481857 ----
	S.money = 1000
	for id in [3001]:
		S.give_item(id, -S.item_count(id))
	var sh = load("res://scripts/swd4/shop_swd4.gd").new()
	sh.goods = [3001, 3002, 3003]
	sh.selling = false
	f.add_child(sh)
	await create_timer(0.3).timeout
	await _key(KEY_ENTER)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	_check(S.money == 900 and int(Sw4Artifact.find(3220).cnt) == 100, "买 2 个草药 (100): 消费符成长计数 +100 (%d)" % int(Sw4Artifact.find(3220).cnt))
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await create_timer(0.5).timeout
	if is_instance_valid(sh):
		sh.queue_free()
	await create_timer(0.3).timeout
	# ---- 4) 丢弃 0x4bedb5 + 奇术页 0x4b70e0 ----
	eq[5] = 3223   # 多魔回收桶 x41a 0x3b
	S.equip[1] = eq
	Sw4Artifact.add(3223, 0, 0)
	S.give_item(3001, 1)
	f.open_menu()
	await create_timer(0.3).timeout
	var mm: MainMenuSwd4 = f.get_node("MainMenu")
	mm._open_page(0)
	await create_timer(0.5).timeout
	var it = mm.sub
	it.cur_id = 3001
	var c0: int = S.item_count(3001)
	it._discard()
	_check(S.item_count(3001) == c0 - 1 and int(Sw4Artifact.find(3223).cnt) == int(Battle.obj(3001).get("price", 0)),
		"丢弃草药: 数量 −1, 多魔回收桶计数 += 售价 %d (%d)" % [int(Battle.obj(3001).get("price", 0)), int(Sw4Artifact.find(3223).cnt)])
	if mm.has_method("close"):
		mm.close()
	await create_timer(0.3).timeout
	# 奇术页
	S.sw4_magic = [5802, 0, 0, 0, 0, 0, 0, 0]
	var had: bool = (S.skills.get(2, []) as Array).has(5802)
	if not is_instance_valid(mm) or not mm.is_inside_tree():
		f.open_menu()
		await create_timer(0.3).timeout
		mm = f.get_node("MainMenu")
	mm._open_page(2)
	await create_timer(0.6).timeout
	var q = mm.sub
	var k2 := -1
	for k in 3:
		if mm.member_of(k) == 2:
			k2 = k
	_check(q is Sw4MenuQishu and k2 >= 0 and q._list(k2).has(5802) and not had and not (S.skills.get(2, []) as Array).has(5802),
		"奇术页: 姬良技能表并进已装备仙术 5802 (State.skills 不改)")
	var ids: Array = q._list(k2)
	var sorted: Array = ids.duplicate()
	sorted.sort()
	_check(ids == sorted, "奇术页技能表按编号升序 (0x487c20)")
	# 光标移到 5802 那一行截图 (落叶覆天 flags 0x80 → 攻擊分类 2)
	q.cat = 2
	q._layout()
	for cur in q.ctl.total:
		q.ctl.cur = cur
		q._layout()
		if q.sel_id == 5802:
			break
	await create_timer(0.3).timeout
	_check(q._rows.any(func(r): return int(r.get("id", 0)) == 5802), "攻擊分类里列出 5802 (地图上不能用: x7d5[3] = 2, 只显示)")
	await _shot("tk_qishu_magic.png")
	print("TK4 %s" % ("PASS" if fails.is_empty() else "FAIL (%d) %s" % [fails.size(), str(fails)]))
	get_tree().quit()
