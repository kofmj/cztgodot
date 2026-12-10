extends Node
## 黑龙 怪物召唤界面 (事件 0xa4) / 指向傀儡 / 0xa7 自查。用法 (godot 目录):
##   Godot --path . res://scripts/tests/swd4_summon_test.tscn -- --game=swd4 --map=12001 --pos=1000,0,1000 --flags=1,2,4 --no-music [--shots=目录] [--bg --park-mouse]
## 输出 SUMM ok / FAIL / PASS


var _fail := 0
var _shots := ""


func _ok(c: bool, s: String) -> void:
	print(("SUMM ok   " if c else "SUMM FAIL ") + s)
	if not c:
		_fail += 1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (load("res://scripts/tests/swd4_summon_test.gd") as GDScript).new()
		r.name = "Sw4SummonTest"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name])
	print("SUMM shot %s" % name)


func _run() -> void:
	await _wait(3.0)
	var field: Node = get_tree().current_scene
	await _summon(field)
	await _puppet(field)
	_a7()
	print("SUMM %s (%d fail)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit()


## 往界面里塞一帧按键再跑一个逻辑帧
func _press(s: SummonSwd4, k: int) -> void:
	s._edge[k] = true
	s._rep[k] = true
	s.kb = true
	s._last_mouse = s.mouse()
	s.tick()
	s._edge.clear()
	s._rep.clear()


func _summon(field: Node) -> void:
	Battle.load_db()
	State.sw4_fac = []
	Sw4Facility.tianshu_init()   # 一间住屋 3 格, 已住 0x86 → 还有 2 格
	State.sw4_seen.clear()
	for f in [3400, 3401, 3402, 3403, 3404, 3405, 3406, 3407, 3408]:
		State.set_flag(f, false)
	State.set_flag(3400)
	State.set_flag(3403)
	State.items.erase(SummonSwd4.EGG)
	State.give_item(SummonSwd4.EGG, 3)
	var s := SummonSwd4.new()
	s.field = field
	field.add_child(s)
	_ok(State.test_flag(SummonSwd4.FLAG_OPEN) and s.have == 3 and s.ctl.total == 9, "打开: 置旗标 8015, 蛋 3 个, 9 条")
	_ok(SummonSwd4.entry(0) == [3400, 203, 1] and SummonSwd4.entry(1)[0] == 0xffff and SummonSwd4.entry(9) == [0, 0, 0], "第 24 段: 旗标没置位 → 0xffff, 越界全 0")
	await _wait(0.5)
	await _shot("summon_list")
	# 未开放的条目: 只响 0x135
	s.ctl.cur = 1
	s.tick()
	_press(s, MainMenuSwd4.K_ENTER)
	_ok(s.state == 0 and not s._asking, "未开放 (??????) 确定无反应")
	# 3 号 (旗标 3402 没开) 同上; 2 号 (3403 → 妖怪 141, 3 个蛋) 可以召唤
	s.ctl.cur = 2
	s.tick()
	_press(s, MainMenuSwd4.K_ENTER)
	_ok(s.state == 1 and s._asking, "可召唤 → 确认框")
	await _wait(0.6)
	await _shot("summon_ask")
	s._dlg.close_all()
	s._dlg.last_choice = 0   # 答「確定」
	s.tick()
	_ok(s.state == 0 and Sw4Facility.has_monster(141) and int(State.sw4_seen.get(141, 0)) == 1, "召唤成功: 收进住屋 + 登记")
	_ok(Sw4Bag.total(SummonSwd4.EGG) == 0 and s.have == 0 and not State.test_flag(3403), "扣 3 个蛋, 清条目旗标")
	await _wait(0.3)
	await _shot("summon_ok")
	# 蛋不够: 0 号需要 1 个
	s.ctl.cur = 0
	s.tick()
	_press(s, MainMenuSwd4.K_ENTER)
	_ok(s.state == 0 and not s._asking, "蛋不够 → 提示, 不弹确认框")
	await _wait(0.3)
	await _shot("summon_noegg")
	# 住处满: 给蛋, 先把剩下一格占掉
	State.give_item(SummonSwd4.EGG, 1)
	s.have = Sw4Bag.total(SummonSwd4.EGG)
	Sw4Facility.add_monster(52)
	s.tick()
	_press(s, MainMenuSwd4.K_ENTER)
	s._dlg.close_all()
	s._dlg.last_choice = 0
	s.tick()
	_ok(not Sw4Facility.has_monster(203) and Sw4Bag.total(SummonSwd4.EGG) == 1 and State.test_flag(3400), "住处满: 不召唤、不扣蛋、旗标保留")
	await _wait(0.3)
	await _shot("summon_full")
	var closed := [false]
	s.closed.connect(func(): closed[0] = true)
	s._dlg.close_all()
	_press(s, MainMenuSwd4.K_ESC)
	_ok(closed[0] and not State.test_flag(SummonSwd4.FLAG_OPEN), "Esc 关闭, 清旗标 8015")
	await _wait(0.3)


func _puppet(field: Node) -> void:
	State.items.erase(Sw4Puppet.ITEM)
	State.give_item(Sw4Puppet.ITEM, 3)
	for i in 3:
		State.actors.erase(Sw4Puppet.actor_id(i))
		_ok(Sw4Puppet.hidden(field, i) and Sw4Puppet.label(field, i) == "%d  閒置中" % i, "傀儡 %d 开局闲置" % i)
	field.open_menu()
	await _wait(1.5)
	var mm: Node = field.get_node_or_null("MainMenu")
	_ok(mm != null, "主菜单打开")
	if mm == null:
		return
	mm._open_page(0)
	await _wait(0.5)
	var it: Sw4MenuItem = mm.sub
	it.cur_id = Sw4Puppet.ITEM
	it.state = 0
	it._confirm()
	_ok(it.state == 0xa and it.pup_n == 3, "选指向傀儡 → 状态 0xa, 3 个")
	await _wait(0.4)
	await _shot("puppet_list")
	it.pup_cur = 1
	it._pup_open_ask()
	await _wait(0.6)
	await _shot("puppet_ask")
	mm._dlg.close_all()
	mm._dlg.last_choice = 0
	var p0: Vector3 = field.player.gpos
	var f0: float = field.player.facing
	it.tick()
	var a: Node = field.actor(Sw4Puppet.actor_id(1))
	_ok(a != null and not a.hidden and a.gpos.distance_to(p0 + Vector3(0, 5, 0)) < 0.01 and is_equal_approx(a.facing, fmod(f0, 360.0)), "放置: 队长位置 y+5、同朝向")
	_ok(int(State.actor_rec(1131).map) == int(field.map_id) and Sw4Puppet.label(field, 1) == "1  " + Sw4MapNames.name_of(int(field.map_id)), "记录地图 → 列表显示地名")
	_ok(Sw4Puppet.markers(field).size() == 1 and int(Sw4Puppet.markers(field)[0].label) == 2, "小地图标记 1 个, 标号 2")
	_ok(not is_instance_valid(mm) or mm.is_queued_for_deletion(), "放置后关菜单")
	field.player.set_game_pos(p0 + Vector3(300, 0, 0))
	await _wait(1.0)
	await _shot("puppet_placed")
	Sw4Puppet.recycle(field, 1)
	_ok(a.hidden and Sw4Puppet.hidden(field, 1) and Sw4Puppet.markers(field).is_empty(), "回收: 隐藏, 标记去掉")
	field.player.set_game_pos(p0)


func _a7() -> void:
	# 0xa7 → Sw4Artifact.count(1, 1, 0): 装着 x41a == 0x37 法宝的队员, 成长计数 +1
	var art := 0
	for id in range(3001, 5000):
		if int(Battle.obj(id).get("x41a", 0)) == 0x37:
			art = id
			break
	_ok(art > 0, "找到 x41a 0x37 的法宝 (%d)" % art)
	if art == 0:
		return
	var m: int = State.SWD4_SLOTS[0]
	var eq: Array = State.equip.get(m, [0, 0, 0, 0, 0, 0, 0, 0])
	while eq.size() < 6:
		eq.append(0)
	eq[4] = art
	State.equip[m] = eq
	State.set_flag(m)
	var n0 := int(Sw4Artifact.find(art).get("cnt", 0))
	var had := not Sw4Artifact.find(art).is_empty()
	Sw4Artifact.count(1, 1, 0)
	var n := Sw4Artifact.find(art)
	var want := 1 if not had else (n0 + 1 if n0 + 1 < 3 else 0)   # 新建: 计数 = 1; 已有: +1, 到门槛 3 (0x37) 结算归 0
	_ok(not n.is_empty() and int(n.cnt) == want, "0xa7 成长计数 +1 (%d → %d)" % [n0, int(n.get("cnt", -1))])
