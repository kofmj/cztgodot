extends SceneTree
## 战斗里的鬼神阵护驾: 护驾记录 0x4a54c7 (后备每只各自整除再加) + 护驾阵亡 0x4b132f (递补 0x4a8033 → 往前挪 0x4a7fe0)
## make test-guard-battle → GUARD PASS / FAIL   (只改内存里的 State, 不读写存档)

var _done := false
var _fails := []


func _ok(name: String, cond: bool, info := "") -> void:
	print("GUARD %s %s %s" % ["ok  " if cond else "FAIL", name, info])
	if not cond:
		_fails.append(name)


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	var B = load("res://scripts/battle/battle.gd")
	B.load_db()
	var b = B.new()
	var S = root.get_node("State")
	var TG = load("res://scripts/field/tianshu_guard.gd")
	# 找 5 只能力各不相同的怪, 让「先加总再除」和「各自整除再加」结果不同
	var ids := []
	for id in [1001, 1002, 1003, 1004, 1005, 1006, 1007, 1008, 1009, 1010, 1011, 1012]:
		if not B.obj(id).is_empty():
			ids.append(id)
		if ids.size() == 5:
			break
	_ok("找到 5 只怪", ids.size() == 5, str(ids))
	var h := {"type": 9, "seq": 77, "level": 5, "slots": ids.duplicate()}
	S.ts_houses = [h]
	S.ts_residents = []
	for id in ids:
		S.ts_residents.append({"id": id, "house": 77})
	S.ts_residents.push_front({"id": ids[0], "house": 0})   # 同种但住在别处的, 不能删到它
	TG.entries(h)
	h.gent = [[ids[0], 1], [ids[1], 2], [ids[2], 3], [ids[3], 4], [ids[4], 5]]
	var r: Dictionary = b.guard_rec(0)
	var div := {"hp": 4, "mp": 4, "sp": 4, "atk": 10, "def": 12, "matk": 24, "mdef": 15}
	var all_ok := true
	var differs := false
	for key in div:
		var want := int(B.obj(ids[0]).get(key, 0))
		var old := 0
		for i in range(1, 5):
			want += int(B.obj(ids[i]).get(key, 0)) / int(div[key])
			old += int(B.obj(ids[i]).get(key, 0))
		old = int(B.obj(ids[0]).get(key, 0)) + old / int(div[key])
		if old != want:
			differs = true
		if int(r.get(key, -1)) != want:
			all_ok = false
			print("  %s got %d want %d" % [key, int(r.get(key, -1)), want])
	_ok("护驾记录 各自整除再加", all_ok and int(r.get("_id", 0)) == ids[0])
	print("GUARD info 和以前的算法%s" % ("不同" if differs else "碰巧相同"))
	var spd0 := int(B.obj(ids[0]).get("spd", 0))
	_ok("速度不加 (加成写在 +0x70, 战斗读 +0x72)", int(r.get("spd", -1)) == spd0)
	# 第 0 格空 → 整条记录为 0 (清单显示没有护驾)
	h.gent = [[0, 0], [ids[1], 2], [0, 0], [0, 0], [0, 0]]
	TG._sync(h)
	_ok("第 0 格空 = 没有护驾", b.guard_rec(0).is_empty())
	# 空格算 0: 位置 1、3 (格子 0、2), 格子 1 空
	h.gent = [[ids[0], 1], [0, 0], [ids[2], 3], [0, 0], [0, 0]]
	TG._sync(h)
	var want_atk := int(B.obj(ids[0]).atk) + int(B.obj(ids[2]).atk) / 10
	_ok("空格不影响加成", int(b.guard_rec(0).atk) == want_atk)

	# 阵亡: [A1, B2, C3, 0, 0] → A 死 → 递补挑「下一格空」的 C → [C1, B2, 0, 0, 0]
	h.gent = [[ids[0], 1], [ids[1], 2], [ids[2], 3], [0, 0], [0, 0]]
	TG._sync(h)
	S.ts_residents = [{"id": ids[0], "house": 0}, {"id": ids[0], "house": 77}, {"id": ids[1], "house": 77}, {"id": ids[2], "house": 77}]
	TG.guard_down(h)
	_ok("阵亡递补 [A1,B2,C3] → [C1,B2]", h.gent == [[ids[2], 1], [ids[1], 2], [0, 0], [0, 0], [0, 0]], str(h.gent))
	_ok("slots 同步", h.slots == [ids[2], ids[1]], str(h.slots))
	var left: Array = S.ts_residents.filter(func(x): return int(x.id) == ids[0])
	_ok("只删住在这座的 A", left.size() == 1 and int(left[0].house) == 0)
	# 有空洞: [A1, 0, B3, C4, 0] → A 死 → 递补挑 C (格子 3, 下一格空) → [C1, 0, B3, 0, 0] → 往前挪 → [C1, B3, 0, 0, 0]
	h.gent = [[ids[0], 1], [0, 0], [ids[1], 3], [ids[2], 4], [0, 0]]
	TG._sync(h)
	S.ts_residents = [{"id": ids[0], "house": 77}, {"id": ids[1], "house": 77}, {"id": ids[2], "house": 77}]
	TG.guard_down(h)
	_ok("阵亡递补 + 往前挪", h.gent == [[ids[2], 1], [ids[1], 3], [0, 0], [0, 0], [0, 0]], str(h.gent))
	# 只剩主护驾: 死后空
	h.gent = [[ids[0], 1], [0, 0], [0, 0], [0, 0], [0, 0]]
	TG._sync(h)
	S.ts_residents = [{"id": ids[0], "house": 77}]
	TG.guard_down(h)
	_ok("只剩主护驾 → 空", h.slots.is_empty() and S.ts_residents.is_empty())
	# 链表里找不到 (所属房舍不对) → 什么都不改
	h.gent = [[ids[0], 1], [ids[1], 2], [0, 0], [0, 0], [0, 0]]
	TG._sync(h)
	S.ts_residents = [{"id": ids[0], "house": 5}, {"id": ids[1], "house": 77}]
	_ok("找不到居民 → 不改", not TG.guard_down(h) and h.slots == [ids[0], ids[1]] and S.ts_residents.size() == 2)
	print("GUARD PASS" if _fails.is_empty() else "GUARD FAIL %s" % str(_fails))
	quit(0 if _fails.is_empty() else 1)
	return false
