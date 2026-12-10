extends Sw4TsTestBase
## 天书分页 3 屋舍: 清单排序 / 四种详情面板 / 派工 (派入、撤下) / 升级 (鬼神陣) / 拆除 (住屋) / 进状态 2 的全局

var hp: Sw4TsHouse


func _mk(type: int, lv := 1) -> Dictionary:
	var n := Sw4Facility.new_node(type)
	n.built = 1
	n.placed = 1
	n.lv = lv
	return n


## 光标移到清单第 k 项 (0 起) 并进入详情
func _open_row(k: int) -> void:
	t.house_sub = 0
	hp.off = 0
	hp.row = k + 1
	await key(TianshuSwd4.K_ENTER, 3)


func _body() -> void:
	tag = "TS4H"
	# 预置: 第一间屋 (茅草屋, 妖怪 0x86) + 木造屋 (妖怪 0x87) + 農兵工房 + 鬼神陣 + 仙術道場
	var h2 := _mk(2)
	Sw4Facility.slot(h2, 0)
	h2.slots[0] = [0x87, 0, 0]
	h2.cnt = 1
	var ws := _mk(4)
	var gs := _mk(16)
	var dj := _mk(17)
	State.money = 99999
	State.metal = 999
	State.wood = 999
	State.coal = 999
	# 点工具栏「屋舍」
	await click(TianshuSwd4.BTN_X[2] + 15, 15, TianshuSwd4.K_LMB, 45)
	hp = TianshuSwd4.page("house") as Sw4TsHouse
	ok(hp != null and t.st == 1 and t.tab == 3 and t.panel_ok, "点屋舍 → 分页 3")
	var types := hp.list.map(func(e): return int(e.type))
	ok(types == [17, 16, 4, 2, 1], "清单类型降序: %s" % str(types))
	await ticks(3)
	await shot("house_list")
	# 详情: 仙術道場 / 鬼神陣 / 工房 / 住屋
	var names := ["dojo", "array", "work", "house2", "house1"]
	var nb := [4, 3, 3, 1, 1]
	for k in 5:
		await _open_row(k)
		await ticks(3)
		ok(t.house_sub == 1 and hp.sel_type == types[k] and hp.nbtn == nb[k], "详情 %s: 类型 %d 按钮 %d" % [names[k], hp.sel_type, hp.nbtn])
		await shot("house_detail_" + names[k])
		await key(TianshuSwd4.K_ESC)
		ok(t.house_sub == 0, "Esc 回清单")
	# 派工: 工房按钮 2
	await _open_row(2)
	await key(TianshuSwd4.K_RIGHT)
	ok(t.from_click == 2, "→ 按钮 2")
	await key(TianshuSwd4.K_ENTER, 3)
	ok(t.house_sub == 2 and hp.a_cur == 0, "进派工页")
	await ticks(3)
	ok(hp.a_cnt == 2, "闲置居民 2 只: %d" % hp.a_cnt)
	await key(TianshuSwd4.K_DOWN)
	ok(hp.a_cur == 1, "光标到第 1 只")
	await ticks(2)
	await shot("house_assign_pick")
	await key(TianshuSwd4.K_ENTER, 3)
	var h1: Dictionary = State.sw4_fac[0]
	ok(int(ws.cnt) == 1 and int(ws.slots[0][0]) == 0x86 and int(ws.slots[0][1]) == int(h1.id) and int(h1.slots[0][1]) == int(ws.id),
		"派入: 工房槽 %s, 住屋槽 %s" % [str(ws.slots[0]), str(h1.slots[0])])
	await ticks(3)
	ok(hp.a_cnt == 1, "闲置剩 1")
	var sk: Array = ws.sk
	ok(int(sk[0]) > 0 or int(sk[1]) > 0, "工房能力合计 %s" % str(sk))
	await shot("house_assign_done")
	# 撤下: 光标 0 (退出配置) → Enter 进子状态 1 → Enter 撤下
	hp.a_cur = 0
	await key(TianshuSwd4.K_ENTER)
	ok(hp.a_sub == 1, "子状态 1 (撤下)")
	await ticks(2)
	await shot("house_assign_remove")
	await key(TianshuSwd4.K_ENTER)
	ok(int(ws.cnt) == 0 and int(h1.slots[0][1]) == 0 and hp.a_sub == 0, "撤下: 工房 0 人, 住屋关联清 0")
	await key(TianshuSwd4.K_ESC, 3)
	ok(t.house_sub == 1, "Esc → 回详情 (0x4d5a00)")
	# 拆除有住户工作中的住屋会失败: 先派入再拆
	# 升级鬼神陣
	await key(TianshuSwd4.K_ESC)
	await _open_row(1)
	await key(TianshuSwd4.K_RIGHT)
	await key(TianshuSwd4.K_ENTER, 3)
	ok(t.house_sub == 4 and hp.opt == 0, "鬼神陣按钮 2 → 升级确认")
	await ticks(3)
	await shot("house_upgrade")
	var m0 := State.money
	await key(TianshuSwd4.K_ENTER)
	ok(hp.opt == 1 and t.house_sub == 4, "第一次 Enter 只选中")
	await ticks(2)
	await shot("house_upgrade_sel")
	await key(TianshuSwd4.K_ENTER, 4)
	var c := Sw4TsHouse.up_cost(16, 2)
	ok(int(gs.lv) == 2 and int(gs.cap) == 2 and int(gs.model) == 0x26bd and State.money == m0 - c[3],
		"升级: 等级 %d 槽 %d 模型 %d, 扣钱 %d" % [int(gs.lv), int(gs.cap), int(gs.model), m0 - State.money])
	# 资源不足
	State.money = 0
	ok(t.from_click == 2, "仍在按钮 2")
	await key(TianshuSwd4.K_ENTER, 3)
	await key(TianshuSwd4.K_ENTER)
	await key(TianshuSwd4.K_ENTER, 4)
	ok(int(gs.lv) == 2 and t.house_sub == 1, "钱不够不能升级")
	t.msg_close()
	State.money = 99999
	# 拆除木造屋 (第 3 项; 住户进流放后由 0x4fca70 再安置进茅草屋)
	await key(TianshuSwd4.K_ESC)
	await _open_row(3)
	await key(TianshuSwd4.K_ENTER, 3)
	ok(t.house_sub == 3 and hp.opt == 1, "住屋按钮 → 拆除确认 (默认 ×)")
	await ticks(2)
	await shot("house_demolish")
	await key(TianshuSwd4.K_LEFT)
	await key(TianshuSwd4.K_ENTER, 4)
	ok(Sw4Facility.by_id(int(h2.id)).is_empty() and t.house_sub == 0 and hp.list.size() == 4, "拆除: 节点删除, 清单 %d 项" % hp.list.size())
	ok(Sw4Facility.has_monster(0x87) and t.exiles.is_empty(), "流放的 0x87 安置回茅草屋")
	t.msg_close()
	# 最后一间住屋不能拆
	await _open_row(3)
	await key(TianshuSwd4.K_ENTER, 3)
	await key(TianshuSwd4.K_LEFT)
	await key(TianshuSwd4.K_ENTER, 3)
	ok(t.house_sub == 3 and not Sw4Facility.by_id(int(h1.id)).is_empty(), "只剩一间住屋: 拆除失败")
	t.msg_close()
	await key(TianshuSwd4.K_ESC)
	# 工房按钮 1 → 状态 2
	await key(TianshuSwd4.K_ESC)
	await _open_row(2)
	await key(TianshuSwd4.K_ENTER, 3)
	var sp := TianshuSwd4.page("shop")
	ok(t.st == 2 and t.cur_fac == int(ws.id) and (sp == null or int(sp.get("level")) == 1), "工房按钮 1 → 状态 2, 设施 %d" % t.cur_fac)
	await ticks(3)
	await shot("house_to_shop")
