extends Node
## 装备页换装备预览测试 (field 收到 --equip-preview-test 时挂上): 原版 0x48202d —
## 候选和现有装备编号相同不画; 否则 新值 = 现值 − 现有装备 + 候选 (攻 / 防 / 速 / 仙攻 / 仙防), 武器 / 防具 / 饰品 / 鞋 一样处理
## 结果打印 EP PASS / EP FAIL

var field: Node
var fails: Array = []
var menu: MainMenu


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("EP %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


## 按物品记录算的期望值: {键: [现值, 新值]}, 只列有变化的项
func _expect(m: int, slot: int, id: int) -> Dictionary:
	var eq := menu._equip_of(m)
	var old := int(eq[slot])
	if old == id:
		return {}
	var cur := State.member_stats(m)
	var out := {}
	for k in MainMenu.PREVIEW_STATS:
		var n := int(cur[k]) - int(Battle.obj(old).get(k, 0) if old else 0) + int(Battle.obj(id).get(k, 0) if id else 0)
		if n != int(cur[k]):
			out[k] = [int(cur[k]), n]
	return out


func _case(m: int, slot: int, id: int, what: String, want_keys: Array) -> void:
	var got := menu._equip_preview(m, slot, id)
	var exp := _expect(m, slot, id)
	_check(got == exp and got.keys() == want_keys, "%s: %s (期望 %s)" % [what, got, exp])


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	menu = MainMenu.new()
	menu.field = field
	add_child(menu)
	menu._members = [1, 2, 3]
	# 车芸: 武器 水云 4001 / 防具 铁木胴 4301 / 饰品 无 / 鞋 麻布鞋 4601
	State.equip[1] = [4001, 4301, 0, 4601, 0, 0, 0, 0]
	for id in [4002, 4302, 4902, 4602, 4601]:
		State.give_item(id, 1)
	var before := State.member_stats(1)
	_case(1, 0, 4002, "武器 水云→冷烟", ["atk", "matk"])
	_case(1, 1, 4302, "防具 铁木胴→青铜护体 (有升有降)", ["def", "spd", "mdef"])
	_case(1, 2, 4902, "饰品 无→辟邪戒指", ["spd", "matk"])
	_case(1, 3, 4602, "鞋 麻布鞋→兵行靴", ["spd"])
	_case(1, 3, 0, "鞋 麻布鞋→无 (卸下)", ["spd"])
	_case(1, 3, 4601, "鞋 同一件 (编号相同不画)", [])
	_case(1, 2, 0, "饰品 无→无 (编号相同不画)", [])
	var pv := menu._equip_preview(1, 1, 4302)
	_check(int(pv.spd[1]) < int(pv.spd[0]) and int(pv.def[1]) > int(pv.def[0]), "青铜护体: 速度降、防御升")
	_check(State.member_stats(1) == before and menu._equip_of(1) == [4001, 4301, 0, 4601, 0, 0, 0, 0], "预览不改装备栏和属性")
	# 读档后的装备栏是浮点数 (JSON), 编号比较照样相等
	State.equip[1] = [4001.0, 4301.0, 0.0, 4601.0, 0.0, 0.0, 0.0, 0.0]
	_check(menu._equip_preview(1, 3, 4601).is_empty(), "浮点装备栏: 同一双鞋不画")
	_check(menu._equip_preview(1, 3, 4602).keys() == ["spd"], "浮点装备栏: 换鞋显示速度")
	# 清单里的候选: 鞋和饰品对每个队员都在 (users = 7)
	for m in [1, 2, 3]:
		_check(4902 in menu._candidates(m, 2) and 4602 in menu._candidates(m, 3), "队员 %d 的饰品 / 鞋清单有辟邪戒指、兵行靴" % m)
	print("EP %s" % ("PASS" if fails.is_empty() else "FAIL %d" % fails.size()))
	get_tree().quit()
