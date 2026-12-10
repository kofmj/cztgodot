extends Node
## 天书转生台 (房舍类型 11, 状态 9) 定向测试 → REBIRTH PASS / FAIL
## make test-rebirth   (要 godot/data/ts_rebirth.json: make rebirth-data); 由 rebirth_test_run.gd 进地图后挂上
##   (-s 脚本编译时还没有 autoload, 所以测试本体单独成一个 Node 脚本, 运行时再 load)
## 覆盖: 解锁旗标 0x81 → 可建造并真的建一座 (走放置 / 确认流程, 扣 1 级费用); 屋舍详情按钮 → 状态 9; 清单条数 / 跳过没解锁的 / 行颜色;
##   召唤一次 (确定框 → 居民链表头、蛋扣掉、认识度 +100); 蛋不够 / 已召唤 (子类 0x78) / 住不下 三种拒绝; 存档 → 读档后还在; 取消键回屋舍分页
## 存档用第 78 格、会写 user://fame.json: 开始时备份, 结束时还原 (不动玩家的存档和认识度)

var field: Node
var fails: Array = []
var _bak := {}


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("REBIRTH %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _backup(paths: Array) -> void:
	for p in paths:
		_bak[p] = FileAccess.get_file_as_bytes(p) if FileAccess.file_exists(p) else null


func _restore() -> void:
	for p in _bak:
		if _bak[p] == null:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		else:
			var f := FileAccess.open(p, FileAccess.WRITE)
			f.store_buffer(_bak[p])
			f.close()


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	var dir := State.save_dir()
	_backup([dir.path_join("78.json"), dir.path_join("78.meta.json"), dir.path_join("78.png"), Fame.path()])
	if TianshuRebirth.table().is_empty():
		_check(false, "没有 res://data/ts_rebirth.json (先 make rebirth-data)")
		_finish()
		return
	_check(TianshuRebirth.table().size() == 64, "清单 64 条 (MAPS.DAT 第 14 段)")
	# ---- 准备: 天书从头开始, 资源够建一座转生台 ----
	State.ts_houses = []
	State.ts_residents = []
	State.ts_grid = []
	State.set_flag(9)
	State.money = 10000
	State.metal = 500
	State.wood = 500
	State.coal = 500
	State.items.erase(TianshuRebirth.EGG)
	var mm := MainMenu.new()
	mm.field = field
	field.add_child(mm)
	await get_tree().process_frame
	mm._open_page(4)
	var ts: MenuTianshu = mm._sub
	_check(ts != null and State.ts_houses.size() == 2, "打开天书: 初始茅草屋 + 機關工房")
	# ---- 建造 ----
	State.set_flag(0x81, false)
	_check(not ts.buildable().has(11), "旗标 0x81 没置位: 建造清单里没有转生台")
	State.set_flag(0x81)
	_check(ts.buildable().has(11), "旗标 0x81 (事件 2473「开启转生台」) 置位: 可以建")
	ts._start_place(11)
	_check(ts.mode == "place", "进入放置")
	var placed := false
	for r in 20:
		for c in 17:
			ts.ghost.row = r
			ts.ghost.col = c
			if ts._can_place(ts.ghost):
				placed = true
				break
		if placed:
			break
	ts._place_ok()
	_check(ts.mode == "confirm", "找到可放的格 (%d,%d), 弹「屋舍建造确定?」" % [ts.ghost.row, ts.ghost.col])
	ts._confirm_ok()
	var house := {}
	for h in State.ts_houses:
		if int(h.type) == 11:
			house = h
	_check(not house.is_empty(), "建好一座转生台")
	_check(State.money == 10000 - 3250 and State.metal == 470 and State.wood == 350 and State.coal == 370,
		"扣 1 级费用 (金钱 3250 / 金属 30 / 木材 150 / 煤炭 130): 剩 %d/%d/%d/%d" % [State.money, State.metal, State.wood, State.coal])
	ts._start_place(11)
	_check(ts.mode != "place", "转生台限 1 幢")
	# ---- 打开 ----
	ts._open(3)
	ts.sel = State.ts_houses.find(house)
	var bs := ts.house_buttons(house)
	_check(bs.size() == 2 and int(bs[0][2]) == 7 and int(bs[1][2]) == 4, "屋舍详情两个按钮: 转生台 / 拆除")
	ts._house_action(0)
	var rb := ts.rebirth
	_check(ts.mode == "rebirth", "第 1 个按钮进转生台画面 (状态 9)")
	var n_on := TianshuRebirth.table().filter(func(e): return State.test_flag(int(e[0]))).size()
	_check(rb.count == n_on and n_on == 50, "清单条数 = 旗标置位的条数 (%d; 旗标 120 的 50 条)" % rb.count)
	_check(rb.eggs == 0, "封印之蛋 0 颗")
	await get_tree().process_frame
	await get_tree().process_frame
	var rows := rb.rows()
	_check(rows.size() == 13 and int(rows[0][1][1]) == 1011, "一屏 13 行, 第一行贪食鬼 1011")
	_check(not rb.selected.is_empty() and int(rb.selected[1]) == 1011, "光标行写进选中结构")
	# 第 4 屏起有没解锁的 (47..49 麒麟 / 花仙 / 蝶仙 旗标 5862): 跳过, 不占行
	rb.top = 39
	var rs := rb.rows()
	var ids: Array = rs.map(func(x): return int(x[1][1]))
	_check(not ids.has(1088) and ids.has(2016), "没解锁的麒麟 1088 跳过, 后面的梼杌 2016 照样列出 %s" % str(ids))
	rb.top = 0
	# ---- 蛋不够 ----
	rb._confirm()
	_check(rb.ask.is_empty() and rb.tip == "封印之蛋数量不够!!", "0 颗蛋: 「封印之蛋数量不够!!」")
	# ---- 召唤一次 ----
	State.give_item(TianshuRebirth.EGG, 12)
	ts._open(3)
	ts.sel = State.ts_houses.find(house)
	ts._house_action(0)
	_check(rb.eggs == 12, "重新进来蛋数刷新 12")
	var nres := State.ts_residents.size()
	Fame.monster(1011)
	Fame._data.monsters["1011"] = [0, 0]   # 认识度从 0 起 (fame.json 结束时还原)
	var fame0 := 0
	await get_tree().process_frame
	rb.key(KEY_ENTER)
	_check(not rb.ask.is_empty() and Game.cancel_lock == 1, "确认 → 「确定要召唤吗?」(取消键锁定)")
	rb.key(KEY_ESCAPE)
	_check(not rb.ask.is_empty(), "框里取消键只出声, 框还在")
	rb.key(KEY_ENTER)
	_check(rb.tip == "怪物召唤成功!!" and State.ts_residents.size() == nres + 1 and int(State.ts_residents[0].id) == 1011
		and int(State.ts_residents[0].house) == 0, "召唤成功: 贪食鬼插到居民链表头 (闲置)")
	_check(State.item_count(TianshuRebirth.EGG) == 11 and rb.eggs == 11, "扣 1 颗蛋, 剩 %d" % rb.eggs)
	var fame1 := int(Fame.monster(1011)[0]) if Fame.monster(1011).size() else 0
	_check(fame1 == fame0 + 100 and Fame.known(1011, 100), "认识度 +100 (%d → %d, 完全认识)" % [fame0, fame1])
	# 普通怪 (子类 113) 可以重复召唤
	await get_tree().process_frame
	_check(int(rb.selected[3]) == 0, "贪食鬼 (子类 113) 不算已召唤, 可以再召")
	# ---- 魔王类 (子类 0x78) 只能一只: 梼杌 2016, 9 颗 ----
	rb.top = 39
	await get_tree().process_frame
	var k := -1
	var rs2 := rb.rows()
	for i in rs2.size():
		if int(rs2[i][1][1]) == 2016:
			k = i
	rb.cur = k
	await get_tree().process_frame
	_check(k >= 0 and int(rb.selected[1]) == 2016, "光标移到梼杌")
	rb._confirm()
	rb._answer(0)
	_check(State.ts_residents.any(func(r): return int(r.id) == 2016) and rb.eggs == 2, "召唤梼杌, 蛋剩 %d" % rb.eggs)
	await get_tree().process_frame
	_check(int(rb.selected[3]) == 1, "梼杌已是居民 → 已召唤 (行色 21)")
	rb._confirm()
	_check(rb.ask.is_empty() and rb.tip == "怪物已召唤!!", "再召梼杌: 「怪物已召唤!!」")
	# ---- 住不下 ----
	rb.top = 0
	rb.cur = 0
	await get_tree().process_frame
	var keep: Array = State.ts_residents.duplicate(true)
	while State.ts_residents.size() < MenuTianshu.capacity_of(State.ts_houses):
		State.ts_residents.append({"id": 1003, "house": 0})
	var full := State.ts_residents.size()
	rb._confirm()
	rb._answer(0)
	_check(State.ts_residents.size() == full and rb.tip == "怪物居住空间不够，无法召唤!!" and rb.eggs == 2,
		"住房满了: 「怪物居住空间不够，无法召唤!!」, 不扣蛋")
	State.ts_residents = keep
	# ---- 放弃 ----
	rb._confirm()
	rb._answer(1)
	_check(State.ts_residents.size() == keep.size() and rb.eggs == 2, "选「放弃」什么都不变")
	# ---- 存档 / 读档 ----
	var want_res: Array = State.ts_residents.map(func(r): return int(r.id))
	field.save_game(78)
	State.ts_residents = []
	State.ts_houses = []
	State.items.erase(TianshuRebirth.EGG)
	State.load_slot(78)
	_check(State.ts_residents.map(func(r): return int(r.id)) == want_res, "读档后居民一致 %s" % str(want_res))
	_check(State.ts_houses.any(func(h): return int(h.type) == 11) and State.item_count(TianshuRebirth.EGG) == 2, "读档后转生台还在, 蛋 2 颗")
	# ---- 取消键回屋舍分页 ----
	var hi := -1
	for i in State.ts_houses.size():
		if int(State.ts_houses[i].type) == 11:
			hi = i
	ts.mode = "rebirth"
	rb.house = State.ts_houses[hi]
	rb.key(KEY_ESCAPE)
	_check(ts.mode == "" and ts.tab == 3 and ts.sel == hi, "取消键回屋舍分页并选中转生台")
	mm.queue_free()
	_finish()


func _finish() -> void:
	_restore()
	print("REBIRTH %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
	get_tree().quit(0 if fails.is_empty() else 1)
