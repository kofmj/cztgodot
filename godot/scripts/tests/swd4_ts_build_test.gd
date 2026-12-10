extends Sw4TsTestBase
## 天书分页 1「建造」: 清单 (解锁 / 光标 / 资源不足 / 上限)、放置 (键盘移动 / 旋转 / 鼠标拾取 / 能否放)、确认框、放置完成 (扣资源 / 占格 / 升起 / 流放入住)、取消


func _body() -> void:
	tag = "TS4B"
	State.money = 99999
	State.metal = 9999
	State.wood = 9999
	State.coal = 9999
	for f in range(0x32, 0x3e):
		State.set_flag(f, false)
	State.set_flag(0x3c, true)   # 鬼神陣
	State.set_flag(0x47, false)
	var nfac := State.sw4_fac.size()
	# 点工具栏「建造」
	await click(TianshuSwd4.BTN_X[0] + 15, 15, TianshuSwd4.K_LMB, 45)
	var b: Sw4TsBuild = TianshuSwd4.page("build")
	ok(b != null and t.st == 1 and t.tab == 1 and t.build_sub == 0 and t.panel_ok, "进分页 1 清单")
	await ticks(4)
	ok(b.cnt == 6, "可建 6 项 (1/2/4/7/10 + 旗标 0x3c 鬼神陣): %d" % b.cnt)
	ok(b.sel == 1, "光标 1 = 茅草屋: %d" % b.sel)
	await shot("build_list")
	await key(TianshuSwd4.K_DOWN, 3)
	ok(b.cur == 2 and b.sel == 2, "↓ → 木造屋 (cur %d sel %d)" % [b.cur, b.sel])
	# 鼠标悬停第 6 行 → 鬼神陣
	await hover(120, 102 + 35 * 5 + 10, 3)
	ok(b.sel == 16, "悬停第 6 行 → 鬼神陣: %d" % b.sel)
	await shot("build_list_gs")
	# 资源不足
	State.money = 0
	await key(TianshuSwd4.K_ENTER, 3)
	ok(t.build_sub == 0 and State.sw4_fac.size() == nfac, "资源不足不建")
	await ticks(10)
	await shot("build_nores")
	t.msg_close()
	State.money = 99999
	# 上限: 農兵工房 1 幢
	State.sw4_fac.append({"id": 99, "type": 4, "cap": 5, "cnt": 0, "built": 1, "placed": 1, "slots": [], "pos": [0.0, 0.0, 0.0], "fp": [0, 0, 0, 0, 0, 0, 0, 0, 0], "fpn": 0, "row": 0, "col": 0})
	ok(not b.can_build_type(4, false) and b.can_build_type(1, false), "農兵工房已有 1 幢 → 不能再建; 茅草屋可建")
	State.sw4_fac.pop_back()
	# 建茅草屋: 光标回第 1 行, Enter
	await hover(120, 102 + 10, 3)
	ok(b.sel == 1, "悬停第 1 行 → 茅草屋")
	await click(120, 112, TianshuSwd4.K_LMB, 3)
	ok(t.build_sub == 1 and State.sw4_fac.size() == nfac + 1, "点行 → 放置")
	await ticks(45)
	ok(t.panel_ok, "面板滑出到位")
	var n: Dictionary = b._placing()
	ok(int(n.type) == 1 and int(n.row) == 5 and int(n.col) == 5 and is_equal_approx(float(n.pos[1]), 500.0), "新节点 类型 1 行列 5/5 y 500")
	await shot("build_place")
	ok(not b.can_put, "(5,5) 被第一间屋占 → 不能放")
	# 找一个能放的格 (朝向 0)
	var tgt := Vector2i(-1, -1)
	for r in 13:
		for c in 14:
			n.row = r
			n.col = c
			if Sw4Facility.can_place(n):
				tgt = Vector2i(r, c)
				break
		if tgt.x >= 0:
			break
	n.row = 5
	n.col = 5
	ok(tgt.x >= 0, "有可放的格 %s" % str(tgt))
	t.kb_used = true
	for i in absi(tgt.x - 5):
		await key(TianshuSwd4.K_DOWN if tgt.x > 5 else TianshuSwd4.K_UP, 2)
	for i in absi(tgt.y - 5):
		await key(TianshuSwd4.K_RIGHT if tgt.y > 5 else TianshuSwd4.K_LEFT, 2)
	ok(int(n.row) == tgt.x and int(n.col) == tgt.y, "键盘移到 %s: (%d,%d)" % [str(tgt), int(n.row), int(n.col)])
	ok(is_equal_approx(float(n.pos[0]), 5700.0 + 300.0 * (tgt.y - 5)) and is_equal_approx(float(n.pos[2]), 5700.0 - 300.0 * (tgt.x - 5)), "坐标按 ±300")
	await ticks(3)
	ok(b.can_put, "该格可放")
	await shot("build_place_ok")
	# 旋转
	await key(TianshuSwd4.K_LSHIFT, 3)
	ok(int(n.rot) == 1 and is_equal_approx(float(n.yaw), 90.0) and str(n.fp) == str([1, 0, 0, 1, 0, 0, 0, 0, 0]), "Shift → 朝向 1, 90°, 竖两格")
	await key(TianshuSwd4.K_RSHIFT, 3)
	await key(TianshuSwd4.K_RSHIFT, 3)
	await key(TianshuSwd4.K_LSHIFT, 3)
	ok(int(n.rot) == 0 and is_equal_approx(float(n.yaw), 0.0), "转满 4 次回朝向 0")
	# M 小地图
	await key(0x6d, 3)
	ok(b.minimap, "M 开小地图")
	await shot("build_place_minimap")
	await key(0x6d, 2)
	# 确认框
	await ticks(2)
	await key(TianshuSwd4.K_ENTER, 3)
	ok(t.build_sub == 2 and is_equal_approx(float(n.pos[1]), 200.0), "Enter → 确认框, y 200")
	await shot("build_confirm")
	await key(TianshuSwd4.K_ESC, 3)
	ok(t.build_sub == 1 and is_equal_approx(float(n.pos[1]), 500.0), "Esc → 回放置, y 500")
	await key(TianshuSwd4.K_ENTER, 3)
	await key(TianshuSwd4.K_RIGHT, 2)
	ok(b.yes_no == 1, "→ 选「否」")
	await key(TianshuSwd4.K_LEFT, 2)
	ok(b.yes_no == 0, "← 选「是」")
	var c := Sw4Facility.fac_cost(1, 1)
	ok(int(c.money) == 350 and int(c.wood) == 30, "茅草屋造价 %s" % str(c))
	var m0 := State.money
	var w0 := State.wood
	t.exiles = [0x90]
	var pop0: Array = Sw4Facility.population()
	await key(TianshuSwd4.K_ENTER, 2)
	ok(State.money == m0 - 350 and State.wood == w0 - 30, "扣资源 钱 %d→%d 木 %d→%d" % [m0, State.money, w0, State.wood])
	ok(int(n.placed) == 1 and int(n.refund) == 1 and int(n.rise) > 0 and t.st == 0 and t.build_sub == 0, "放下: placed 1, 升起中, 回主画面")
	var occ := 0
	for i in 9:
		if int(n.fp[i]) == 1 and Sw4Facility.grid_at(tgt.x + i / 3, tgt.y + i % 3) == 2:
			occ += 1
	ok(occ == int(n.fpn), "占地格写成 2 (%d/%d)" % [occ, int(n.fpn)])
	ok(t.exiles.is_empty() and int(Sw4Facility.population()[0]) == int(pop0[0]) + 1, "流放居民入住")
	await shot("build_done_msg")
	await ticks(35)
	ok(is_equal_approx(float(n.pos[1]), 200.0) and int(n.rise) == 0, "升起完毕 y = %.0f" % float(n.pos[1]))
	t.msg_close()
	await shot("build_done")
	# 鼠标拾取 + 取消: 再开建造, 建木造屋, 鼠标指向某格, Esc 取消 → 节点删除
	nfac = State.sw4_fac.size()
	await click(TianshuSwd4.BTN_X[0] + 15, 15, TianshuSwd4.K_LMB, 45)
	await ticks(4)
	await key(TianshuSwd4.K_DOWN, 3)
	ok(b.sel == 2, "光标木造屋")
	await key(TianshuSwd4.K_ENTER, 45)
	n = b._placing()
	ok(int(n.type) == 2 and t.build_sub == 1, "木造屋放置中")
	var tr := 3
	var tc := 8
	var sp := t.project(Vector3(5700 - 2250 + 300 * tc + 150, 352, 5700 + 1450 - 300 * tr - 150))
	t.kb_used = false
	await hover(sp.x, sp.y, 4)
	ok(int(n.row) == tr and int(n.col) == tc, "鼠标拾取格 (%d,%d): (%d,%d) 屏幕 %s" % [tr, tc, int(n.row), int(n.col), str(sp)])
	ok(is_equal_approx(float(n.pos[0]), 5700 - 1500 + 300 * tc) and is_equal_approx(float(n.pos[2]), 5700 + 1500 - 300 * tr - 50), "拾取坐标公式")
	await shot("build_pick")
	await key(TianshuSwd4.K_ESC, 4)
	ok(t.st == 1 and t.tab == 1 and t.build_sub == 0, "Esc 取消放置 → 回清单")
	await ticks(45)
	ok(State.sw4_fac.size() == nfac, "取消的节点已删 (%d)" % State.sw4_fac.size())
	await shot("build_list_back")
	await key(TianshuSwd4.K_ESC, 40)
	ok(t.st == 0 and t.tab == 0, "清单 Esc 回主画面")
