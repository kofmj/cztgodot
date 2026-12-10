extends Sw4TsTestBase
## 天书分页 2 居民 (Sw4TsResid): 列表 / 子菜单 / 詳細資料 / 交換 (住屋↔流放、住屋↔住屋、同屋拒绝) / 驅逐 (+ 流放补位、剧情角色拒绝) / 回城镇




func _slots(n: Dictionary) -> Array:
	return (n.slots as Array).map(func(s): return int(s[0]))


func _body() -> void:
	tag = "TS4R"
	var h1: Dictionary = State.sw4_fac[0]
	var h2 := Sw4Facility.new_node(2)   # id 2 木造屋
	h2.placed = 1
	var wk := Sw4Facility.new_node(4)   # id 3 農兵工房
	wk.placed = 1
	h2.slots[0] = [141, int(wk.id), 0]
	h2.slots[1] = [153, 0, 0]
	h2.cnt = 2
	wk.slots[0] = [141, int(h2.id), 0]
	wk.cnt = 1
	t.exiles = [147]
	await click(TianshuSwd4.BTN_X[1] + 15, 15, TianshuSwd4.K_LMB, 45)
	var p: Sw4TsResid = TianshuSwd4.page("resid")
	ok(p != null and t.st == 1 and t.tab == 2 and t.panel_ok, "点居民 → 分页 2")
	await ticks(4)
	ok(p.total == 4, "清单 = 1 流放 + 3 住屋: %d" % p.total)
	await hover(600, 470, 3)
	await key(TianshuSwd4.K_DOWN)
	await key(TianshuSwd4.K_DOWN)
	ok(p.cur == 3, "下 ×2 → 光标 3 (鬼王)")
	await shot("resid_list")
	await key(TianshuSwd4.K_ENTER)
	ok(t.resid_sub == 1 and p.mcur == 1, "Enter → 子菜单")
	await shot("resid_menu")
	await key(TianshuSwd4.K_ENTER)
	ok(t.resid_sub == 2, "詳細資料")
	await ticks(6)
	await shot("resid_detail")
	await key(TianshuSwd4.K_ESC)
	ok(t.resid_sub == 1, "Esc → 子菜单")
	# 交換: 鬼王 (h2 槽 0, 在農兵工房工作) ↔ 流放 九尾天狐
	await key(TianshuSwd4.K_DOWN)
	await key(TianshuSwd4.K_ENTER)
	ok(t.resid_sub == 4 and p.cur2 == 1, "交換居民 → 选第二位")
	await ticks(2)
	await shot("resid_swap")
	await key(TianshuSwd4.K_ENTER)
	ok(t.resid_sub == 0, "交换完成回列表")
	ok(int(h2.slots[0][0]) == 147 and int(h2.slots[0][1]) == 0 and t.exiles == [141], "住屋↔流放: h2 槽0=%s 流放=%s" % [str(h2.slots[0]), str(t.exiles)])
	ok(int(wk.cnt) == 0 and int(wk.slots[0][0]) == 0, "原工作设施的格清掉 cnt=%d" % int(wk.cnt))
	# 住屋↔住屋: 光标 2 (h1 槽0 无头鬼) ↔ 3 (h2 槽0 九尾天狐)
	p.cur = 2
	h2.slots[0][1] = int(wk.id)
	wk.slots[0] = [147, int(h2.id), 0]
	wk.cnt = 1
	await key(TianshuSwd4.K_ENTER)
	await key(TianshuSwd4.K_DOWN)
	await key(TianshuSwd4.K_ENTER)
	await key(TianshuSwd4.K_DOWN)
	await key(TianshuSwd4.K_DOWN)
	ok(t.resid_sub == 4 and p.cur2 == 3, "第二位 = 3")
	await key(TianshuSwd4.K_ENTER)
	ok(int(h1.slots[0][0]) == 147 and int(h2.slots[0][0]) == 0x86, "住屋↔住屋: h1=%s h2=%s" % [str(_slots(h1)), str(_slots(h2))])
	ok(int(h1.slots[0][1]) == int(wk.id) and int(wk.slots[0][1]) == int(h1.id), "工作随人走, 反向引用改成 h1")
	# 同屋拒绝: 3 (h2 槽0) ↔ 4 (h2 槽1)
	p.cur = 3
	await key(TianshuSwd4.K_ENTER)
	await key(TianshuSwd4.K_DOWN)
	await key(TianshuSwd4.K_ENTER)
	for i in 3:
		await key(TianshuSwd4.K_DOWN)
	await key(TianshuSwd4.K_ENTER)
	ok(t.resid_sub == 4 and int(h2.slots[0][0]) == 0x86, "同一屋舍無法交換 → 留在子状态 4")
	await ticks(3)
	await shot("resid_same_house")
	await key(TianshuSwd4.K_ESC)
	await key(TianshuSwd4.K_ESC)
	ok(t.resid_sub == 0, "Esc Esc 回列表")
	# 驅逐: 4 = h2 槽1 白猿 → 流放 鬼王 补位进 h1
	p.cur = 4
	await key(TianshuSwd4.K_ENTER)
	await key(TianshuSwd4.K_DOWN)
	await key(TianshuSwd4.K_DOWN)
	await key(TianshuSwd4.K_ENTER)
	ok(t.resid_sub == 3 and p.yn == 1, "驅逐居民 → 确认, 默认否")
	await key(TianshuSwd4.K_RIGHT)
	ok(p.yn == 0, "→ 是")
	await shot("resid_confirm")
	await key(TianshuSwd4.K_ENTER)
	ok(t.resid_sub == 0 and not _slots(h2).has(153) and int(h2.cnt) == 1, "白猿被驱逐 h2=%s cnt=%d" % [str(_slots(h2)), int(h2.cnt)])
	ok(t.exiles.is_empty() and _slots(h1).has(141), "流放鬼王补位进 h1=%s" % str(_slots(h1)))
	await ticks(3)
	await shot("resid_after_expel")
	# 剧情角色拒绝驱逐
	h2.slots[1] = [6, 0, 0]
	h2.cnt = 2
	await ticks(2)
	p.cur = 4
	p.top = 0
	await key(TianshuSwd4.K_ENTER)
	await key(TianshuSwd4.K_DOWN)
	await key(TianshuSwd4.K_DOWN)
	await key(TianshuSwd4.K_ENTER)
	await key(TianshuSwd4.K_RIGHT)
	await key(TianshuSwd4.K_ENTER)
	ok(t.resid_sub == 1 and _slots(h2).has(6), "劇情角色無法刪除 → 回子菜单")
	await ticks(3)
	await shot("resid_locked")
	await key(TianshuSwd4.K_ESC)
	await key(TianshuSwd4.K_ESC, 4)
	ok(t.st == 0 and t.tab == 0, "Esc → 回城镇")
