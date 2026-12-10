extends Node
## 天书鬼神阵升级 (屋舍详情第 2 个按钮 → 子状态 4 升级预览) 定向测试 → GSUP PASS / FAIL
## make test-guishen-upgrade; 由 guishen_upgrade_test_run.gd 进地图后挂上 (同 rebirth_test 的做法)
## 覆盖: 建一座鬼神阵 (旗标 0x7f, 1 级, 1 个位置, 扣 ObjDATA 9519 费用); 按钮 配置 / 升级 / 拆除 (0x49ff24);
##   升级预览的焦点 / 取消键 (0x49d97b); 资源不足 (0x4a2907 全不扣); 升级扣下一级费用 (9520…9523), 特效期间分页不收输入,
##   特效结束才 +1 级 (0x4a35a7: 等级、位置数、模型 ACT 换成 9518+级); 位置数够了才能多配一只; 5 级封顶提示; 存读档保留等级
##   鬼神阵配置 = 状态 7 (0x4a3f78 / 0x4a5811): 位置 1–5、放入 / 交换 / 超过容纳值 / 迁出递补 (0x4a8033)、焦点规则、护驾记录 (0x4a54c7)、
##   预览 (0x4a5b2a)、鼠标、工具栏只在模式 0 有效; 升级预览的小键盘 Enter (0xa0) / 手柄 A (0x108); 特效期间工具栏也不收
## 存档用第 77 格: 开始时备份, 结束时还原

var field: Node
var fails: Array = []
var _bak := {}


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("GSUP %s %s" % ["ok  " if ok else "FAIL", what])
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


func _res() -> Array:
	return [State.money, State.metal, State.wood, State.coal]


func _set_res(v: int) -> void:
	State.money = v
	State.metal = v
	State.wood = v
	State.coal = v


## 窗口模式 (--bg) 下加 --gsup-shot=目录 时截图, 用来看画面
func _shot(name: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gsup-shot="):
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(12).path_join(name + ".png"))


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	var dir := State.save_dir()
	_backup([dir.path_join("77.json"), dir.path_join("77.meta.json"), dir.path_join("77.png")])
	State.ts_houses = []
	State.ts_residents = []
	State.ts_grid = []
	State.set_flag(9)
	_set_res(10000)
	var mm := MainMenu.new()
	mm.field = field
	field.add_child(mm)
	await get_tree().process_frame
	mm._open_page(4)
	var ts: MenuTianshu = mm._sub
	_check(ts != null and State.ts_houses.size() == 2, "打开天书: 初始茅草屋 + 機關工房")
	# ---- 建一座鬼神阵 ----
	State.set_flag(0x7f)
	_check(ts.buildable().has(9), "旗标 0x7f: 可建鬼神阵")
	ts._start_place(9)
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
	ts._confirm_ok()
	var h := {}
	for o in State.ts_houses:
		if int(o.type) == 9:
			h = o
	_check(not h.is_empty(), "建好一座鬼神阵")
	_check(_res() == [10000 - 400, 10000 - 20, 10000 - 50, 10000 - 40], "扣 1 级费用 9519 (400/20/50/40): %s" % str(_res()))
	_check(MenuTianshu.house_level(h) == 1 and MenuTianshu.house_cap(h) == 1 and MenuTianshu.house_obj(h) == 9519,
		"1 级、1 个位置、ObjDATA / 模型 9519")
	# ---- 按钮 ----
	ts._open(3)
	ts.sel = State.ts_houses.find(h)
	var bs := ts.house_buttons(h)
	_check(bs.map(func(b): return int(b[2])) == [2, 3, 4], "屋舍详情三个按钮 配置 / 升级 / 拆除 (动作 2/3/4): %s" % str(bs.map(func(b): return int(b[2]))))
	_check(int(bs[1][0]) == 9 and int(bs[1][1]) == 10, "升级图标 0148/009、高亮 010 (9023 qq17/18)")
	# ---- 进升级预览 / 焦点 / 取消 ----
	ts._house_action(1)
	_check(ts.mode == "upgrade" and ts.up_focus == 0, "第 2 个按钮 → 升级预览 (子状态 4), 焦点 0")
	await get_tree().process_frame
	ts.key(KEY_ENTER)
	_check(ts.mode == "upgrade" and ts.up_focus == 1, "确认键第一次: 焦点移到「确定升级」")
	ts.key(KEY_ESCAPE)
	_check(ts.mode == "upgrade" and ts.up_focus == 0, "取消键: 焦点在按钮上时只移回焦点")
	ts.key(KEY_ESCAPE)
	_check(ts.mode == "" and ts.tab == 3, "再按取消键回屋舍详情")
	# 确认键组 0x49db52: 0x0d / 0x20 / 0xa0 (小键盘 Enter, 扫描码表 0x40e9f1 DIK 0x9C) / 0x108 (手柄按钮 0)
	ts._house_action(1)
	ts.key(KEY_KP_ENTER)
	_check(ts.mode == "upgrade" and ts.up_focus == 1, "小键盘 Enter (0xa0) = 确认键")
	ts.key(KEY_ESCAPE)
	ts.key(KEY_ESCAPE)
	_check(Pad.BUTTONS[JOY_BUTTON_A] == [KEY_SPACE, Pad.CONFIRM_ONLY], "手柄 A (0x108) 发 空格 + CONFIRM_ONLY")
	ts._house_action(1)
	for c in Pad.BUTTONS[JOY_BUTTON_A]:
		ts.key(c)
	_check(ts.mode == "upgrade" and ts.up_focus == 1, "手柄 A = 确认键 (只算一次, 焦点移到「确定升级」)")
	ts.key(KEY_ESCAPE)
	ts.key(KEY_ESCAPE)
	_check(ts.mode == "" and ts.tab == 3, "回屋舍详情")
	# ---- 资源不足 ----
	_set_res(100)
	mm._msg = ""
	ts._house_action(1)
	ts.key(KEY_ENTER)
	ts.key(KEY_ENTER)
	_check(ts.mode == "" and mm._msg == "资源不足，无法升级!" and _res() == [100, 100, 100, 100] and not ts.upgrading()
		and MenuTianshu.house_level(h) == 1, "资源不足: 「资源不足，无法升级!」, 一项都不扣, 还是 1 级")
	# 只有一项不够也不扣 (0x4a2907 四项都够才一起扣)
	State.money = 10000
	State.metal = 10000
	State.wood = 10000
	State.coal = 59
	ts._house_action(1)
	ts._upgrade_do()
	_check(_res() == [10000, 10000, 10000, 59] and not ts.upgrading(), "只缺煤炭 (要 60 有 59): 全不扣")
	# ---- 升到 2 级 (鼠标点「确定升级」) ----
	_set_res(10000)
	ts._house_action(1)
	await get_tree().process_frame
	await _shot("preview_lv1")
	ts.mouse(Vector2(420, 385), false)
	_check(ts.up_hover, "鼠标移到「确定升级」(399..444, 375..395) → 高亮")
	ts.mouse(Vector2(420, 385), true)
	_check(ts.mode == "" and ts.upgrading() and _res() == [10000 - 600, 10000 - 40, 10000 - 80, 10000 - 60],
		"点「确定升级」: 扣 2 级费用 9520 (600/40/80/60) %s, 特效开始" % str(_res()))
	_check(MenuTianshu.house_level(h) == 1, "特效没放完前还是 1 级")
	var sel0 := ts.sel
	ts.key(KEY_UP)
	ts.key(KEY_DOWN)
	ts.key(KEY_ESCAPE)
	_check(ts.sel == sel0 and ts.tab == 3, "特效期间屋舍分页不收输入 (0x49df88)")
	ts.mouse(Vector2(ts.BTN_X[0] + 10, 20), true)
	ts.mouse(Vector2(ts.BTN_X[3] + 10, 20), true)
	_check(ts.tab == 3 and ts.mode == "" and is_instance_valid(mm) and mm._sub == ts,
		"特效期间点工具栏 (建造 / 离开) 也不收: 不能离开屋舍分页、不能离开天书 (0x49df88 跳过整个子状态 1 输入)")
	await get_tree().create_timer(2.2).timeout   # 61 帧 ≈ 1.74 秒
	ts._upgrade_apply()
	_check(not ts.upgrading() and MenuTianshu.house_level(h) == 2 and MenuTianshu.house_cap(h) == 2 and MenuTianshu.house_obj(h) == 9520,
		"特效结束: 2 级、2 个位置、ObjDATA 9520 (level=%d)" % MenuTianshu.house_level(h))
	# ---- 鬼神阵配置 = 状态 7 (2 级, 2 个位置) ----
	for id in [1011, 1012, 1013]:
		State.ts_residents.push_front({"id": id, "house": 0})   # 闲置清单顺序 1013, 1012, 1011
	await _guard_cfg(mm, ts, h)
	ts.mode = ""
	ts.sel = State.ts_houses.find(h)
	await _shot("detail_lv2")
	# ---- 一路升到 5 级 ----
	_set_res(100000)
	var spent := [0, 0, 0, 0]
	for lv in [3, 4, 5]:
		ts.sel = State.ts_houses.find(h)
		ts._house_action(1)
		ts._upgrade_do()
		ts._upgrade_tick(10.0)
		ts._upgrade_apply()
		_check(MenuTianshu.house_level(h) == lv and MenuTianshu.house_cap(h) == lv, "升到 %d 级, %d 个位置" % [lv, lv])
	_check(_res() == [100000 - 1000 - 2400 - 4800, 100000 - 60 - 70 - 85, 100000 - 120 - 150 - 180, 100000 - 100 - 140 - 180],
		"3–5 级费用 9521–9523 都扣了: %s" % str(_res()))
	var model_act := -1
	for e in ts._models:
		if e[1] == h and is_instance_valid(e[0]):
			model_act = int((e[0] as FieldActor).act)
	_check(MenuTianshu.house_obj(h) == 9523 and model_act == 9523, "5 级: ObjDATA 9523, 3D 模型换成 ACT %d" % model_act)
	var r0 := _res()
	mm._msg = ""
	ts._house_action(1)
	_check(ts.mode == "" and mm._msg == "等级最高，无法再升级!" and _res() == r0, "5 级再按升级: 「等级最高，无法再升级!」, 不进预览")
	# ---- 存读档 ----
	field.save_game(77)
	State.ts_houses = []
	State.load_slot(77)
	var h2 := {}
	for o in State.ts_houses:
		if int(o.type) == 9:
			h2 = o
	_check(not h2.is_empty() and MenuTianshu.house_level(h2) == 5 and MenuTianshu.house_cap(h2) == 5, "读档后鬼神阵还是 5 级 5 个位置")
	_check(_gent(h2).slice(0, 2).map(func(e): return int(e[1])) == [1, 5] and _gent(h2).size() == 5, "读档后位置号还在 (主护驾 1、后备 5), 格子补到 5 个")
	# 旧存档没有 level 字段: 鬼神阵按 1 级, 木造屋 2 级
	_check(MenuTianshu.house_level({"type": 9}) == 1 and MenuTianshu.house_level({"type": 2}) == 2 and MenuTianshu.house_obj({"type": 9}) == 9519,
		"旧存档缺 level: 按建造等级 (鬼神阵 1、木造屋 2)")
	mm.queue_free()
	_finish()


func _gent(h: Dictionary) -> Array:
	return TianshuGuard.entries(h).map(func(e): return [int(e[0]), int(e[1])])


func _house_of(id: int) -> int:
	for r in State.ts_residents:
		if int(r.id) == id:
			return int(r.house)
	return -1


func _guard_cfg(mm: MainMenu, ts: MenuTianshu, h: Dictionary) -> void:
	var gd := ts.guard
	TianshuGuard.ctop = 0
	TianshuGuard.focus = 1
	ts.sel = State.ts_houses.find(h)
	ts._house_action(0)
	_check(ts.mode == "gconfig" and gd.cmode == 0 and gd.csel == 0, "鬼神阵第 1 个按钮 → 状态 7 专用配置画面 (0x49e403), 不是工房的")
	ts.key(KEY_ENTER)
	_check(gd.cmode == 0, "一只都没配时选「退出配置」→ 0x20e, 不进迁出模式")
	ts.key(KEY_DOWN)
	ts.key(KEY_ENTER)
	_check(gd.cmode == 2 and TianshuGuard.focus == 1, "选第 1 行 → 模式 2, 焦点 = 第一个空位置 1 (0x4a7f5e)")
	ts.key(KEY_RIGHT)
	_check(TianshuGuard.focus == 1, "一只都没配时方向键固定在位置 1 (主护驾)")
	ts.key(KEY_ENTER)
	_check(gd.cmode == 0 and gd.csel == 0 and _gent(h) == [[1013, 1], [0, 0]] and h.slots == [1013] and _house_of(1013) == int(h.seq),
		"放入: 金甲兵 → 第 0 格、位置 1 (主护驾) %s" % str(_gent(h)))
	ts.key(KEY_DOWN)
	ts.key(KEY_ENTER)
	_check(gd.cmode == 2 and TianshuGuard.focus == 2, "第 2 只: 焦点 = 第一个空位置 2")
	ts.key(KEY_RIGHT)
	ts.key(KEY_RIGHT)
	_check(TianshuGuard.focus == 4, "→ 两下: 位置 2 → 3 → 4 (0x87 焦点 +1)")
	ts.key(KEY_ENTER)
	_check(_gent(h) == [[1013, 1], [1012, 4]] and h.slots == [1013, 1012], "放到位置 4 (左下): %s" % str(_gent(h)))
	var rec := gd.record(h)
	_check([rec.hp, rec.mp, rec.sp, rec.atk, rec.def, rec.spd70, rec.matk, rec.mdef] == [1072, 282, 315, 345, 219, 139, 224, 334],
		"护驾记录 0x4a54c7: 主护驾 + 后备分别整除 (4 4 4 10 12 13 24 15) %s" % str([rec.hp, rec.mp, rec.sp, rec.atk, rec.def, rec.spd70, rec.matk, rec.mdef]))
	await _shot("gconfig_slots")
	mm._msg = ""
	ts.key(KEY_DOWN)
	await _shot("gconfig_card")
	ts.key(KEY_ENTER)
	_check(TianshuGuard.focus == 2, "位置满了: 焦点 = 第一个空位置 2")
	ts.key(KEY_ENTER)
	_check(gd.cmode == 0 and mm._msg == "超过目前容纳值!!" and h.slots.size() == 2, "空位置但已配数 = 位置数 →「超过目前容纳值!!」")
	# 预览 (模式 2, 焦点在后备 1012 的位置 4, 候选 1011)
	ts.key(KEY_DOWN)
	ts.key(KEY_ENTER)
	gd.cand = 1011
	ts.key(KEY_RIGHT)
	ts.key(KEY_RIGHT)
	await _shot("gconfig_preview")
	var pv := gd.preview()
	var r: Dictionary = pv.res
	_check([r.hp, r.mp, r.sp, r.atk, r.def, r.spd, r.matk, r.mdef] == [1085, 290, 332, 357, 220, 137, 226, 329] and pv.name == null,
		"预览 0x4a5b2a (换后备): %s" % str([r.hp, r.mp, r.sp, r.atk, r.def, r.spd, r.matk, r.mdef]))
	ts.key(KEY_ENTER)
	_check(_gent(h) == [[1013, 1], [1011, 4]] and _house_of(1012) == 0 and _house_of(1011) == int(h.seq),
		"交换: 位置 4 换成贪食鬼, 火光兽回闲置 %s" % str(_gent(h)))
	# 迁出主护驾 → 后备递补
	ts.key(KEY_ENTER)
	_check(gd.cmode == 1 and TianshuGuard.focus == 1, "「退出配置」→ 模式 1, 焦点 = 第一个空位置 −1 → 0 → 1")
	pv = gd.preview()
	_check(pv.name == "贪食鬼", "迁出主护驾时预览画递补者名字 (225,369): %s" % str(pv.name))
	ts.key(KEY_ENTER)
	_check(gd.cmode == 0 and _gent(h) == [[1011, 1], [0, 0]] and h.slots == [1011] and _house_of(1013) == 0 and TianshuGuard.focus == 1,
		"迁出主护驾: 0x4a8033 把后备提到第 0 格位置 1 %s" % str(_gent(h)))
	ts.key(KEY_ENTER)
	ts.key(KEY_LEFT)
	_check(gd.cmode == 1 and TianshuGuard.focus == 1, "只剩 1 只时迁出模式焦点固定在位置 1")
	ts.key(KEY_ESCAPE)
	_check(gd.cmode == 0 and ts.mode == "gconfig", "模式 1 取消 → 模式 0")
	# 鼠标
	gd.mouse(Vector2(600, 146), false)
	gd.mouse(Vector2(600, 146), false)
	_check(gd.csel == 1, "键盘操作后鼠标动一下才恢复悬停; 悬停第 1 行")
	gd.mouse(Vector2(300, 200), true)
	_check(gd.cmode == 1, "模式 0 点左面板 → 模式 1 (迁出)")
	gd.mouse(Vector2(600, 300), true)
	_check(gd.cmode == 0, "模式 1 点右边清单 → 模式 0")
	gd.mouse(Vector2(600, 146), false)
	gd.mouse(Vector2(600, 146), true)
	_check(gd.cmode == 2, "点清单行 → 模式 2")
	ts.mouse(Vector2(ts.BTN_X[0] + 10, 20), true)
	_check(ts.mode == "gconfig" and gd.cmode == 2, "模式 2 点工具栏无效 (只有模式 0 认工具栏)")
	gd.mouse(Vector2(150, 130), false)
	_check(TianshuGuard.focus == 5, "鼠标移到左上框 → 位置 5")
	var first: int = int(ts.res.idle()[0].id)
	gd.mouse(Vector2(150, 130), true)
	_check(_gent(h) == [[1011, 1], [first, 5]], "点左面板放到位置 5: %s" % str(_gent(h)))
	ts.key(KEY_ESCAPE)
	_check(ts.mode == "" and ts.tab == 3, "模式 0 取消 → 回屋舍详情 (0x49b838)")
	ts._house_action(0)
	ts.right_click()
	_check(ts.mode == "", "模式 0 右键 = 取消")
	ts._house_action(0)
	ts.mouse(Vector2(ts.BTN_X[1] + 10, 20), true)
	_check(ts.mode == "" and ts.tab == 2, "模式 0 点工具栏 → 离开状态 7 (0x4ae3c4)")
	ts._open(3)
	# 旧存档 / 别处改了 slots
	var old := {"type": 9, "level": 3, "slots": [1011, 1012], "seq": 99}
	_check(_gent(old) == [[1011, 1], [1012, 2], [0, 0]], "旧存档没有位置号: 第 0 格位置 1, 其余依次取空位置")
	var bd := {"type": 9, "level": 3, "slots": [1011, 1012], "gent": [[1011, 1], [0, 0], [1012, 5]], "seq": 98}
	bd.slots.remove_at(0)
	_check(_gent(bd) == [[1012, 1], [0, 0], [0, 0]], "战斗里主护驾阵亡 (只改 slots) → 重建: 递补者到位置 1")


func _finish() -> void:
	_restore()
	print("GSUP %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
	get_tree().quit(0 if fails.is_empty() else 1)
