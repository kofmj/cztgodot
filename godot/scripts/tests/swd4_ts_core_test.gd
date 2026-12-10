extends Sw4TsTestBase
## 天书 core 自查: 进入 (第一间屋 / 建造格 / 特殊物件)、转镜头、工具栏、悬停标签、离开确认 (状态 8)、离开回主菜单


func _body() -> void:
	tag = "TS4C"
	ok(t != null, "主菜单点天書 → 天书画面")
	ok(State.sw4_fac.size() >= 1 and int(State.sw4_fac[0].type) == 1, "第一间住屋")
	ok(State.sw4_grid.size() == 182 and int(State.sw4_grid[5 * 14 + 5]) == 2 and int(State.sw4_grid[5 * 14 + 6]) == 2, "建造格 13×14, 第一间屋占 (5,5)(5,6)")
	var free := State.sw4_grid.count(1)
	ok(free > 20, "建造格可建 %d 格" % free)
	await shot("core_main")
	# 悬停第一间屋 → 标签
	var r := t.node_rect(State.sw4_fac[0])
	ok(r.size() == 5, "第一间屋有 3D 模型 %s" % str(r))
	await hover((r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5, 3)
	ok(t.hint.begins_with("茅草屋甲"), "悬停标签: " + t.hint)
	await shot("core_hover")
	# 右键拖动转镜头 (x 正向 → 偏航 −4)
	var y0 := float(t.cam_cur.ang.y)
	field._dbg_mouse_ui = Vector2(300, 300)
	t.press(TianshuSwd4.K_RMB, true)
	await ticks(1)
	field._dbg_mouse_ui = Vector2(320, 300)
	await ticks(2)
	t.release(TianshuSwd4.K_RMB)
	ok(is_equal_approx(float(t.cam_cur.ang.y), y0 - 4.0), "右拖偏航 −4: %.1f → %.1f" % [y0, float(t.cam_cur.ang.y)])
	# 工具栏 (Enter → 分页 0 焦点 1 → → 3 次 → 焦点 4)
	await key(TianshuSwd4.K_ENTER)
	ok(t.st == 1 and t.tab == 0 and t.focus == 1, "Enter → 状态 1 分页 0")
	await key(TianshuSwd4.K_RIGHT)
	ok(t.focus == 2, "→ 焦点 2")
	await key(TianshuSwd4.K_ESC)
	ok(t.st == 0, "Esc 回主画面")
	# 点工具栏「建造」→ 面板滑入
	await click(BTN(0), 15, TianshuSwd4.K_LMB, 40)
	ok(t.st == 1 and t.tab == 1 and t.panel_ok, "点建造 → 分页 1, 面板到位")
	await shot("core_tab1")
	# 有流放居民时 Esc → 状态 8
	t.st = 0
	t.tab = 0
	t.exiles = [0x86]
	await key(TianshuSwd4.K_ESC)
	ok(t.st == 8 and t.s8_sel == 1, "有流放居民 → 离开确认, 默认「否」")
	await shot("core_s8")
	await key(TianshuSwd4.K_ENTER)
	ok(t.st == 0, "「否」回主画面")
	t.exiles = []
	await key(TianshuSwd4.K_ESC, 4)
	ok(not is_instance_valid(t) and field.get_node_or_null("MainMenu").visible, "离开 → 回主菜单")


func BTN(i: int) -> float:
	return TianshuSwd4.BTN_X[i] + 15
