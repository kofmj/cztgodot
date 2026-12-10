extends Sw4TsTestBase
## 天书状态 6 鬼神陣配置 (Sw4TsArray): 清单 / 资料卡 / 放入 / 预览 / 交换 / 撤下 (主護駕递补) / 超容量 / 合成能力 / 退出

const LX := Sw4TsArray.LX
const LY := Sw4TsArray.LY
const OX := Sw4TsArray.OX
const OY := Sw4TsArray.OY

var p: Sw4TsArray
var arr: Dictionary


func _body() -> void:
	tag = "TS4A"
	ok(t != null, "进天书")
	# 预置: 第一间屋 (0x86 无头鬼) + 木造屋 6 只 (含 0x34 何舅, 不进清单) + 鬼神陣 (容量改成 5 以测全部位置)
	var h1: Dictionary = State.sw4_fac[0]
	var h2 := Sw4Facility.new_node(2)
	h2.built = 1
	h2.placed = 1
	for m in [141, 147, 153, 0x34, 166, 167]:
		Sw4Facility.add_monster(m)
	arr = Sw4Facility.new_node(16)
	arr.built = 1
	arr.placed = 1
	arr.cap = 5
	arr.slots = [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]]
	t.slide_in()
	await ticks(30)
	t.st = 6
	t.cur_fac = int(arr.id)
	p = t._page("array") as Sw4TsArray
	ok(p != null, "页对象 Sw4TsArray")
	p.enter()
	await ticks(4)
	ok(p.count == 6, "闲置居民 6 只 (何舅 0x34 不列): %d" % p.count)
	await shot("s6_list")
	# 悬停第 1 行 → 资料卡
	await hover(LX + 100, LY + 0x4b + 12, 4)
	ok(p.row == 1 and p.hov == 0x86, "悬停第 1 行: row %d 妖怪 %d" % [p.row, p.hov])
	await shot("s6_card")
	# Enter → 子状态 2, 光标 = 第一个空位置 1 → Enter 放入
	await key(TianshuSwd4.K_ENTER)
	ok(p.sub == 2 and p.sel == 1, "Enter → 放入, 光标位置 %d" % p.sel)
	await shot("s6_put_preview")
	await key(TianshuSwd4.K_ENTER, 3)
	var s0 := Sw4Facility.slot(arr, 0)
	ok(p.sub == 0 and int(s0[0]) == 0x86 and int(s0[1]) == int(h1.id) and int(s0[2]) == 1 and int(arr.cnt) == 1, "放入主護駕: %s cnt %d" % [str(s0), int(arr.cnt)])
	ok(int(Sw4Facility.slot(h1, 0)[1]) == int(arr.id), "住屋槽工作字节 = 阵编号")
	var r134 := Sw4TsArray.rec(0x86)
	ok(State.sw4_gs.size() == 2 and int(State.sw4_gs[0].hp) == int(r134.hp) and int(State.sw4_gs[0].spd) == int(r134.de), "合成 = 主護駕全值 hp %d" % int(State.sw4_gs[0].hp))
	ok(p.count == 5, "闲置剩 5")
	# 第 2 只: 悬停第 1 行 (141) → Enter → 光标 2 → Enter
	await hover(LX + 100, LY + 0x4b + 13, 4)
	await key(TianshuSwd4.K_ENTER)
	ok(p.sub == 2 and p.sel == 2, "第二只 → 光标位置 2")
	await shot("s6_put2")
	await key(TianshuSwd4.K_ENTER, 3)
	var r141 := Sw4TsArray.rec(141)
	ok(int(Sw4Facility.slot(arr, 1)[0]) == 141 and int(Sw4Facility.slot(arr, 1)[2]) == 2, "位置 2 = 141")
	ok(int(State.sw4_gs[0].hp) == int(r134.hp) + int(int(r141.hp) / 4), "合成 hp = %d + %d/4 = %d" % [int(r134.hp), int(r141.hp), int(State.sw4_gs[0].hp)])
	await shot("s6_two")
	# 交换: 147 换下位置 2 的 141
	await hover(LX + 100, LY + 0x4b + 12, 4)
	var want := p.hov
	await key(TianshuSwd4.K_ENTER)
	p.sel = 2
	await key(TianshuSwd4.K_ENTER, 3)
	ok(int(Sw4Facility.slot(arr, 1)[0]) == want and int(arr.cnt) == 2, "交换: 位置 2 = %d" % int(Sw4Facility.slot(arr, 1)[0]))
	ok(Sw4TsArray.nth_idle(1).size() == 2, "141 回到闲置")
	var back := false
	for h in [h1, h2]:
		for j in int(h.cap):
			if int(Sw4Facility.slot(h, j)[0]) == 141 and int(Sw4Facility.slot(h, j)[1]) == 0:
				back = true
	ok(back, "141 工作字节清 0")
	# 第三只放位置 5 (鼠标点)
	await hover(LX + 100, LY + 0x4b + 12, 4)
	await key(TianshuSwd4.K_ENTER)
	await hover(OX + 0x60, OY + 0x30, 3)
	ok(p.sel == 5, "悬停位置 5")
	await click(OX + 0x60, OY + 0x30, TianshuSwd4.K_LMB, 3)
	ok(int(arr.cnt) == 3 and int(Sw4Facility.slot(arr, 2)[2]) == 5, "鼠标放入位置 5")
	await ticks(2)
	await shot("s6_three")
	# 撤下: 「退出配置」行 → 子状态 1; 撤主護駕 (位置 1) → 连续段最后一只 (位置 5 那只) 递补
	await hover(LX + 100, LY + 0x3a + 6, 4)
	ok(p.row == 0, "悬停「退出配置」")
	var last := int(Sw4Facility.slot(arr, 2)[0])
	await key(TianshuSwd4.K_ENTER)
	ok(p.sub == 1, "进撤下, 光标 %d" % p.sel)
	await hover(OX + 0xbc, OY + 0x88, 3)
	ok(p.sel == 1, "悬停位置 1")
	await shot("s6_take_preview")
	await click(OX + 0xbc, OY + 0x88, TianshuSwd4.K_LMB, 3)
	var n0 := Sw4Facility.slot(arr, 0)
	ok(p.sub == 0 and int(n0[0]) == last and int(n0[2]) == 1 and int(arr.cnt) == 2, "主護駕撤下 → %d 递补位置 1: %s" % [last, str(n0)])
	ok(Sw4TsArray.nth_idle(6).is_empty() and p.count >= 0, "闲置数")
	# 超容量: 容量改 2, 已 2 只, 放进空位置 3
	arr.cap = 2
	await hover(LX + 100, LY + 0x4b + 12, 4)
	await key(TianshuSwd4.K_ENTER)
	p.sel = 3
	await key(TianshuSwd4.K_ENTER, 3)
	ok(int(arr.cnt) == 2 and t.msg_open(), "超過目前容納值 提示")
	await shot("s6_full")
	t.msg_close()
	arr.cap = 5
	# 撤下非主護駕 (位置 2) → 压实
	await hover(LX + 100, LY + 0x3a + 6, 4)
	await key(TianshuSwd4.K_ENTER)
	p.sel = 2
	await key(TianshuSwd4.K_ENTER, 3)
	ok(int(arr.cnt) == 1 and int(Sw4Facility.slot(arr, 0)[0]) == last, "撤下位置 2, 剩主護駕")
	# Esc → 回屋舍分页 3
	await key(TianshuSwd4.K_ESC, 3)
	ok(t.st == 1 and t.tab == 3, "Esc → 状态 1 分页 3")


