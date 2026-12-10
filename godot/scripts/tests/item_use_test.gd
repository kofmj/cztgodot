extends Node
## 地图菜单使用道具测试 (field 收到 --item-use-test 时挂上): 原版 0x488af9 可用判断 + 0x48982f / 0x488ffa 效果
## 结果打印 IU PASS / IU FAIL

var field: Node
var fails: Array = []
var menu: MainMenu


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("IU %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	menu = MainMenu.new()
	menu.field = field
	add_child(menu)
	menu._members = [1, 2, 3]
	# 可用判断: 子类 202 / 203 且 field_use 1 / 2
	for id in [3001, 3701, 3705, 3708, 3709, 3803]:
		_check(menu._usable(id), "%d %s 可以使用" % [id, Battle.obj(id).name])
	for id in [3601, 3401, 3903]:
		_check(not menu._usable(id), "%d %s 不能在地图上用" % [id, Battle.obj(id).name])
	# 舍利子 3701: 仙防 +10
	var d2 := State.member(2)
	var mdef := int(d2.mdef)
	_use(3701, 2)
	_check(int(d2.mdef) == mdef + 10 and State.item_count(3701) == 0, "舍利子: 嬴诗仙防 %d → %d, 扣掉" % [mdef, d2.mdef])
	# 活骨灵药 3705: 体力上限 +50, 当前体力不变
	var d1 := State.member(1)
	var spm := int(d1.sp_max)
	var sp := int(d1.sp)
	_use(3705, 1)
	_check(int(d1.sp_max) == spm + 50 and int(d1.sp) == sp, "活骨灵药: 车芸体力上限 %d → %d, 当前 %d" % [spm, d1.sp_max, d1.sp])
	# 七合龙爪花 3708: 攻防仙攻仙防各 +5
	var d3 := State.member(3)
	var b := [int(d3.atk), int(d3.def), int(d3.matk), int(d3.mdef)]
	_use(3708, 3)
	_check([int(d3.atk), int(d3.def), int(d3.matk), int(d3.mdef)] == [b[0] + 5, b[1] + 5, b[2] + 5, b[3] + 5], "七合龙爪花: 桓远之 %s → %s" % [b, [d3.atk, d3.def, d3.matk, d3.mdef]])
	# 草药 3001 对象类别 4: 车芸不能用, 不扣
	d1.hp = 1
	_use(3001, 1)
	_check(int(d1.hp) == 1 and State.item_count(3001) == 1, "草药不能给车芸用 (生命 %d, 剩 %d)" % [d1.hp, State.item_count(3001)])
	# 草药给满血的嬴诗: 目前不需要恢复, 不扣
	d2.hp = d2.hp_max
	State.items.erase(3001)
	_use(3001, 2)
	_check(State.item_count(3001) == 1, "满血用草药不扣 (剩 %d)" % State.item_count(3001))
	# 鹿茸膏 3004 全体 +600, 类别 4 跳过车芸
	d1.hp = 1
	d2.hp = 1
	d3.hp = 1
	_use(3004, 2)
	_check(int(d1.hp) == 1 and int(d2.hp) == mini(601, int(d2.hp_max)) and int(d3.hp) == mini(601, int(d3.hp_max)) and State.item_count(3004) == 0,
		"鹿茸膏全体: 车芸 %d 嬴诗 %d 桓远之 %d" % [d1.hp, d2.hp, d3.hp])
	# 倒下的人: 草药无效; 九命猫脑浆 3802 全体复活全满
	d2.hp = 0
	State.items.erase(3001)
	_use(3001, 2)
	_check(int(d2.hp) == 0 and State.item_count(3001) == 1, "草药救不了倒下的嬴诗")
	State.items.erase(3001)
	_use(3802, 2)
	_check(int(d2.hp) == int(d2.hp_max) and int(d1.hp) == int(d1.hp_max), "九命猫脑浆: 嬴诗 %d/%d 车芸 %d/%d" % [d2.hp, d2.hp_max, d1.hp, d1.hp_max])
	# 雪肌冰鲍 3803: 倒下的嬴诗升一级 (经验 = 升到新等级的累计值), 加成长表一行, 回满, 扣掉
	d2.hp = 0
	var lv := int(d2.lv)
	var hpm := int(d2.hp_max)
	var row: Array = []
	for r in Battle.db.growth.get("2", []):
		if int(r[0]) == lv + 1:
			row = r
	_use(3803, 2)
	_check(int(d2.lv) == lv + 1 and int(d2.exp) == State.exp_threshold(lv) and int(d2.hp_max) == hpm + int(row[1]) and int(d2.hp) == int(d2.hp_max) and State.item_count(3803) == 0,
		"雪肌冰鲍: 嬴诗 %d → %d 级, 经验 %d, 生命 %d/%d" % [lv, d2.lv, d2.exp, d2.hp, d2.hp_max])
	# 车芸: 不看旗标 7 也加木甲点数
	State.set_flag(7, false)
	var t := State.tech
	_use(3803, 1)
	_check(State.tech == t + State.tech_gain(int(d1.lv)), "雪肌冰鲍: 车芸 %d 级, 木甲点数 %d → %d" % [d1.lv, t, State.tech])
	# 99 级: 等级已到上限, 不扣
	d3.lv = 99
	_use(3803, 3)
	_check(int(d3.lv) == 99 and State.item_count(3803) == 1, "雪肌冰鲍: 99 级不扣 (剩 %d)" % State.item_count(3803))
	_equip_scroll()
	_bag()
	print("IU %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
	get_tree().quit()


func _use(id: int, m: int) -> void:
	State.items.erase(id)
	State.give_item(id, 1)
	menu._use_item(id, m)


## 换装备列表一屏 6 行 (原版 0x4807aa), 「无」在最后一行: 往下选 / 滚轮要跟着滚, 点第 i 行是 _ctop + i
func _equip_scroll() -> void:
	var weps: Array = []
	for k in range(2000, 9000):
		var r := Battle.obj(k)
		if int(r.get("sub", 0)) == 204 and int(r.get("users", 7)) & 1:
			weps.append(k)
			State.items[k] = 1
		if weps.size() >= 9:
			break
	menu._open_page(1)
	menu._who = 0
	menu._members = [1, 2, 3]
	menu._key_equip(KEY_ENTER)
	var c: Array = menu._candidates(1, 0)
	_check(c.size() >= 10 and int(c[-1]) == 0 and int(c[0]) != 0, "车芸可换武器 %d 件, 卸下在最后一行" % c.size())
	for i in 7:
		menu._key_equip(KEY_DOWN)
	_check(menu._csel == 7 and menu._ctop == 2, "下移 7 次: 选 %d, 列表从 %d 开始" % [menu._csel, menu._ctop])
	var ev := InputEventMouseButton.new()
	ev.pressed = true
	ev.button_index = MOUSE_BUTTON_WHEEL_DOWN
	menu._unhandled_input(ev)
	menu._unhandled_input(ev)
	_check(menu._csel == 9 and menu._ctop == 4, "滚轮下 2 格: 选 %d, 列表从 %d 开始" % [menu._csel, menu._ctop])
	for i in 9:
		ev.button_index = MOUSE_BUTTON_WHEEL_UP
		menu._unhandled_input(ev)
	_check(menu._csel == 0 and menu._ctop == 0, "滚轮上到顶: 选 %d, 列表从 %d 开始" % [menu._csel, menu._ctop])
	menu._ctop = 4
	menu._click_equip(Vector2(400, 272 + 40 + 25 * 2 + 5))
	_check(menu._csel == 6, "滚到第 4 行后点第 3 行 = 选第 %d 件" % menu._csel)
	menu._choose = false
	for k in weps:
		State.items.erase(k)


## 背包两个数量 + 链表顺序 (Bag; 0x461f55 加 / 0x46245a 扣 / 0x4623ca 排序 / 0x489b97 整理 / 读档 0x475632 + 0x47565c)
func _bag() -> void:
	var keep_items := State.items.duplicate()
	var keep_new := State.item_new.duplicate()
	var keep_order := State.item_order.duplicate()
	State.items = {}
	State.item_new = {}
	State.item_order = []
	State.give_item(3002, 2)
	State.give_item(3001, 1)
	State.give_item(4002, 1)
	_check(Bag.order() == [4002, 3001, 3002], "放进来的插到表头 (%s)" % str(Bag.order()))
	_check(Bag.new_n(3001) == 1 and Bag.normal(3001) == 0, "放进背包都是「新得到」(类型 1)")
	State.give_item(3002, 3)
	_check(Bag.order() == [4002, 3001, 3002] and Bag.new_n(3002) == 5, "已有的加到 +8, 不移位置")
	Bag.tidy()
	_check(Bag.order() == [3001, 3002, 4002] and State.item_new.is_empty() and Bag.normal(3002) == 5, "整理: 并进普通数量 + 按编号排")
	State.give_item(3002, 2)
	State.give_item(3002, -3)
	_check(Bag.normal(3002) == 2 and Bag.new_n(3002) == 2 and Bag.order()[0] == 3002, "扣先扣普通数量 (5 → 2, 新得到 2 不动), 扣完移到表头")
	State.give_item(3002, -3)
	_check(Bag.normal(3002) == 0 and Bag.new_n(3002) == 1, "普通不够再扣新得到的 (剩新得到 1)")
	State.give_item(3002, 1)
	Bag.tidy()   # 3002 普通 2
	State.give_item(3002, 1)
	menu._open_page(0)
	menu._tab = 0
	menu._consume(3002)
	_check(Bag.new_n(3002) == 0 and Bag.normal(3002) == 2, "新品页使用 / 丢弃先扣新得到的 ([0x9f253c] = 1)")
	menu._tab = 1
	State.give_item(3002, 1)
	menu._consume(3002)
	_check(Bag.new_n(3002) == 1 and Bag.normal(3002) == 1, "别的页先扣普通数量")
	Bag.tidy()
	Bag.take(4002, 0, false, false)
	State.give_item(3001, 1)
	Bag.tidy()
	var before: Array = Bag.order().duplicate()
	Bag.take(3002, 1, false, false)
	_check(Bag.order() == before, "商店卖出 ([0x4e4150] = 0) 不移到表头")
	Bag.add(3005, 90)
	Bag.add(3005, 20, 2)
	_check(Bag.normal(3005) == 20 and Bag.new_n(3005) == 90, "类型 2 加到普通数量")
	Bag.add(3005, 20, 1)
	_check(Bag.new_n(3005) == 99 and Bag.normal(3005) == 0, "新得到的 > 99 → 99, 普通数量清 0 (0x461ff4)")
	State.items.erase(3005)
	# 存读档: 两个数量都存; 读档后按编号排; 旧存档没有新得到的数量 → 当 0
	State.give_item(3003, 2)
	var d: Dictionary = JSON.parse_string(JSON.stringify(State.to_dict()))   # 和真存档一样过一遍 JSON (to_dict 直接引用 State 的字典)
	State.from_dict(d.duplicate(true))
	_check(Bag.new_n(3003) == 2 and Bag.order() == [3001, 3002, 3003, 4002], "读档: 新得到的数量还在, 顺序按编号 (%s)" % str(Bag.order()))
	d.erase("item_new")
	State.from_dict(d.duplicate(true))
	_check(Bag.new_n(3003) == 0 and Bag.normal(3003) == 2, "旧存档没有 item_new → 全算普通数量")
	# 装备页: 开页 / 进可换装备清单时接回工作表并排序 (0x4825b5)
	State.give_item(3004, 1)
	_check(Bag.order()[0] == 3004, "新放进来的在表头")
	menu._open_page(1)
	_check(Bag.order() == [3001, 3002, 3003, 3004, 4002], "开装备页按编号排 (0x47e985 → 0x4802d4)")
	menu._back()
	menu._back()
	# 剧情物品记录 +0x64 > 0 (0x48846d): 清单里按确认 → 关菜单、启动那个事件, 不扣、不开小窗 (原版数据没有这种物品, 用糖 5501 临时改记录测)
	var rec: Dictionary = Battle.db.objs[str(5501)]
	var keep_atk = rec.get("atk_id", 0)
	rec["atk_id"] = 2473
	State.give_item(5501, 1)
	var mm2 := MainMenu.new()
	mm2.field = field
	add_child(mm2)
	mm2._open_page(0)
	mm2._isel = mm2._item_list().find(5501)
	mm2._key_items(KEY_ENTER)
	_check(mm2.pending_event == 2473 and mm2._ipop < 0 and State.item_count(5501) == 1, "剧情物品带事件号 → 启动事件 %d, 不扣、不开小窗" % mm2.pending_event)
	rec["atk_id"] = keep_atk
	State.items = keep_items
	State.item_new = keep_new
	State.item_order = keep_order
