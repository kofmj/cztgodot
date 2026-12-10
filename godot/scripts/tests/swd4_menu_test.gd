extends Node
## 黑龙主菜单 / 设施链表自查。用法 (godot 目录):
##   Godot --path . res://scripts/tests/swd4_menu_test.tscn -- --game=swd4 --map=12001 --pos=1000,0,1000 --flags=1,2,4 --no-music [--shots=目录] [--bg --park-mouse]
## 1) Sw4Facility 纯逻辑 (0x4f2ea0 / 0x4f2f20 / 0x4f33c0 / 0x4f3480)  2) 事件 722 (0x122) / 723 (0x123) / 475 (0x124 / 0x125) 实跑
## 3) 有 --shots= 时打开主菜单逐页截图。输出 SW4M ok / FAIL / PASS

var _fail := 0
var _shots := ""


func _ok(c: bool, s: String) -> void:
	print(("SW4M ok   " if c else "SW4M FAIL ") + s)
	if not c:
		_fail += 1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		# 先挂到 root 下 (换场景时不会被释放), 再进地图
		var r: Node = (load("res://scripts/tests/swd4_menu_test.gd") as GDScript).new()
		r.name = "Sw4MenuTest"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run() -> void:
	await _wait(3.0)
	var field: Node = get_tree().current_scene
	_logic()
	await _items(field)
	await _events(field)
	if _shots != "":
		await _menu_shots(field)
	print("SW4M %s (%d fail)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit()


func _logic() -> void:
	State.sw4_fac = []
	_ok(not Sw4Facility.has_room(), "空表没有空位")
	_ok(not Sw4Facility.add_monster(5), "空表收不进")
	Sw4Facility.tianshu_init()
	var n: Dictionary = State.sw4_fac[0]
	_ok(State.sw4_fac.size() == 1 and int(n.id) == 1 and int(n.type) == 1 and int(n.cap) == 3, "进天书建第一间住屋 (编号 1 类型 1 三格)")
	_ok(int(n.cnt) == 1 and int(n.slots[0][0]) == 0x86, "第一间住屋收入妖怪 0x86")
	_ok(Sw4Facility.has_room(), "还有空位")
	_ok(Sw4Facility.add_monster(52) and Sw4Facility.add_monster(53), "再收两只")
	_ok(not Sw4Facility.has_room() and not Sw4Facility.add_monster(54), "三格满了")
	_ok(Sw4Facility.has_monster(52) and not Sw4Facility.has_monster(54), "has 按已住数前几格找")
	_ok(Sw4Facility.remove_monster(52) and int(n.cnt) == 2 and int(n.slots[1][0]) == 0, "删除第 2 格 → 空洞, 已住数 2")
	# 原版只看前 +0x134 格: 第 3 格 (53) 现在落在已住数之外, has 找不到 (0x4f33c0 的循环上限是 +0x134)
	_ok(not Sw4Facility.has_monster(53), "空洞后第 3 格超出已住数, has 找不到 (照原版)")
	_ok(Sw4Facility.has_room() and Sw4Facility.add_monster(60) and int(n.slots[1][0]) == 60, "新的填进第一个空格")
	# 工作设施联动: 造一个编号 7 的设施, 第 1 格是妖怪 0x86 (住屋编号 1)
	State.sw4_fac.append({"id": 7, "type": 5, "cap": 2, "cnt": 1, "built": 1, "model": 0, "slots": [[0x86, 1], [0, 0]]})
	n.slots[0][1] = 7
	_ok(Sw4Facility.remove_monster(0x86) and int(State.sw4_fac[1].cnt) == 0 and int(State.sw4_fac[1].slots[0][0]) == 0, "删除时连同工作设施的槽位")
	var sv := Sw4Facility.to_save()
	State.sw4_fac[0].built = 0
	_ok(Sw4Facility.to_save().size() == 1, "存档只存已建成的节点")
	Sw4Facility.from_save(sv)
	_ok(State.sw4_fac.size() == 2 and int(State.sw4_fac[0].slots[2][0]) == 53, "读档还原顺序与槽位")


func _items(field: Node) -> void:
	# 背包两种数量 / 顺序 (0x487570 / 0x487d60) 与地图用药效果 (0x4bdd80)
	State.items.clear()
	State.sw4_new.clear()
	State.sw4_order.clear()
	State.give_item(3001, 2)
	State.give_item(3002, 1)
	_ok(Sw4Bag.order() == [3002, 3001] and Sw4Bag.new_n(3001) == 2 and Sw4Bag.normal(3001) == 0, "得物进新品、插表头")
	_ok(Sw4Bag.count(Sw4Bag.NEW_CAT) == 2 and Sw4Bag.count(201) == 0, "未整理时一般物品页为空")
	Sw4Bag.tidy()
	_ok(Sw4Bag.order() == [3001, 3002] and Sw4Bag.count(201) == 2 and Sw4Bag.count(Sw4Bag.NEW_CAT) == 0, "整理: 并入普通并按编号排序")
	State.give_item(3002, 1)
	Sw4Bag.take(3001, 1)
	_ok(Sw4Bag.order()[0] == 3001 and Sw4Bag.total(3001) == 1, "用掉后没用完 → 移到表头")
	var m: int = State.SWD4_SLOTS[0]
	var d := State.member(m)
	d.hp = int(d.hp_max)
	_ok(not Sw4MenuItem.effect(m, Battle.obj(3001), 3001), "满血用草药失败 (此角色並不需要恢復)")
	d.hp = 10
	_ok(Sw4MenuItem.effect(m, Battle.obj(3001), 3001) and int(d.hp) == mini(110, int(d.hp_max)), "草药 +100 (固定值)")
	d.hp = 0
	_ok(not Sw4MenuItem.effect(m, Battle.obj(3001), 3001), "倒下的用普通药失败")
	_ok(Sw4MenuItem.effect(m, Battle.obj(3034), 3034) and int(d.hp) == mini(200, int(d.hp_max)), "建木千结叶复活 +200")
	_ok(not Sw4MenuItem.can_use(Battle.obj(3031)) and Sw4MenuItem.can_use(Battle.obj(3001)), "战斗用物品 (x7d5[3]=2) 地图不能用")
	var lv := int(d.lv)
	_ok(Sw4MenuItem.effect(m, Battle.obj(3074), 3074) and int(d.lv) == lv + 1, "雪肌冰鲍升一级")


func _events(field: Node) -> void:
	# 722: 0x122 if_monster_room_goto → 有空位走 L_00cc「没问题！」
	State.sw4_fac = []
	field.dialog.auto_advance = 0.05
	await field.run_event(722, 0xff01)
	_ok(true, "事件 722 (空表) 跑完")
	Sw4Facility.tianshu_init()
	await field.run_event(722, 0xff01)
	_ok(true, "事件 722 (有空位) 跑完")
	# 723: 0x123 add_monster 52 (何舅加入天书居民)
	await field.run_event(723, 0xff01)
	_ok(Sw4Facility.has_monster(52), "事件 723 收入妖怪 52")
	_ok(int(State.sw4_seen.get(52, 0)) >= 1 or Battle.obj(52).is_empty(), "0x470600 类 0 登记")
	# 475: 0x125 两只都有才跳 → 0x124 删两只、0x123 收新的 (选项 0: 175 + 173 → 272)
	State.sw4_fac = []
	State.sw4_fac.append({"id": 1, "type": 1, "cap": 3, "cnt": 2, "built": 1, "model": 0, "slots": [[175, 0], [173, 0], [0, 0]]})
	field.dialog.auto_seq = [0]
	await field.run_event(475, 0xff01)
	_ok(not Sw4Facility.has_monster(175) and Sw4Facility.has_monster(272), "事件 475: 有 175+173 → 删除并收入 272")


func _menu_shots(field: Node) -> void:
	State.money = 1234
	State.metal = 56
	State.wood = 78
	State.coal = 9
	field.open_menu()
	await _wait(2.0)
	await _shot("status")
	var mm: Node = field.get_node_or_null("MainMenu")
	for p in [[0, "item"], [1, "equip"], [2, "qishu"], [3, "jiguan"], [5, "jizai"], [6, "system"]]:
		if not is_instance_valid(mm):
			break
		mm.page = 0
		mm.sub = null
		mm._open_page(p[0])
		await _wait(1.0)
		await _shot(p[1])


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name])
	print("SW4M shot %s" % name)
