extends Sw4TsTestBase
## 天书状态 7 仙術道場 (Sw4TsDojo): 修练清单 / 派师范 / 替换 / 撤回 / 装备 / 卸下 / 满格替换 / 退出


func _body() -> void:
	tag = "TS4D"
	Battle.load_db()
	var K := TianshuSwd4
	var h1: Dictionary = State.sw4_fac[0]
	h1.slots[1] = [133, 0, 0]   # 怨魂 → 阴风散魂 5801 (1 级, 90 点)
	h1.slots[2] = [142, 0, 0]   # 树精 → 落叶覆天 5802 (1 级, 210 点)
	h1.cnt = 3
	var h2 := Sw4Facility.new_node(1)
	h2.placed = 1
	h2.slots[0] = [130, 0, 0]   # 青龙 → 百川汇流 (2 级): 道场 1 级时不列
	h2.cnt = 1
	var dj := Sw4Facility.new_node(17)
	dj.placed = 1
	State.sw4_train = {}
	State.sw4_learned = []
	State.sw4_magic = []
	t.cur_fac = int(dj.id)
	t.st = 7
	t.dojo_sub = 0
	await ticks(3)
	var p: Sw4TsDojo = t.cur_page()
	ok(p != null, "状态 7 → Sw4TsDojo")
	ok(p.items.size() == 2 and int(p.items[0].mon) == 133 and int(p.items[1].mon) == 142, "清单 = 怨魂 / 树精 (无头鬼无仙术、青龙等级不够): %s" % str(p.items))
	await shot("s7_list")
	# 派师范
	await key(K.K_ENTER, 3)
	ok(int(dj.slots[0][0]) == 133 and int(dj.cnt) == 1 and int(h1.slots[1][1]) == int(dj.id), "Enter → 怨魂进道场, 住屋槽关联 = 道场")
	ok(int(State.sw4_train.id) == 5801 and int(State.sw4_train.need) == 90, "当前修练 5801 / 90: %s" % str(State.sw4_train))
	ok(Sw4TsDojo.learned_has(5801), "已修练表登记 5801")
	ok(p.items.size() == 2 and int(p.items[0].type) == 17, "清单: 道场师范在前")
	await shot("s7_training")
	# 替换
	await key(K.K_DOWN)
	await key(K.K_ENTER)
	ok(t.dojo_sub == 1 and p.btn == 1, "道场满员 → 是否替換? (默认否)")
	await shot("s7_confirm_replace")
	await key(K.K_LEFT)
	ok(p.btn == 0, "← 选「是」")
	await key(K.K_ENTER, 3)
	ok(t.dojo_sub == 0 and int(dj.slots[0][0]) == 142 and int(h1.slots[1][1]) == 0 and int(h1.slots[2][1]) == int(dj.id), "替换: 树精进道场, 怨魂回住屋")
	ok(int(State.sw4_train.id) == 5802 and int(State.sw4_train.prog) == 0 and int(State.sw4_train.need) == 210, "当前修练 → 5802: %s" % str(State.sw4_train))
	# 撤回
	ok(p.cur == 1 and int(p.items[0].type) == 17, "光标回 1 = 道场师范")
	await key(K.K_ENTER)
	ok(t.dojo_sub == 2 and p.btn == 1, "点道场师范 → 是否撤回?")
	await shot("s7_confirm_withdraw")
	await key(K.K_LEFT)
	await key(K.K_ENTER, 3)
	ok(t.dojo_sub == 0 and int(dj.cnt) == 0 and int(dj.slots[0][0]) == 0 and int(h1.slots[2][1]) == 0, "撤回: 道场空, 树精回住屋")
	ok(int(State.sw4_train.get("id", 0)) == 0 and Sw4TsDojo.learned_has(5802), "当前修练清空, 5802 进度存表")
	# 鼠标点第 1 行派师范
	await click(100, 130, K.K_LMB, 3)
	ok(int(dj.slots[0][0]) == 133, "鼠标点第 1 行 → 怨魂进道场")
	await hover(600, 400)
	# 装备仙术 (模拟已学会)
	for id in [5801, 5802]:
		var nd := Sw4TsDojo.learned_find(id)
		nd.prog = int(nd.need)
		nd.done = 1
	t.dojo_sub = 3
	await ticks(3)
	ok(p.l_cnt == 2 and p.r_cnt == 0, "装备子画面: 左表 2 / 右表 0")
	await shot("s7_equip")
	var first := p.sel_id
	await key(K.K_ENTER, 3)
	ok(int(Sw4TsDojo.magic()[0]) == first and first != 0 and p.r_cnt == 1, "Enter 装备 %d" % first)
	await shot("s7_equip_done")
	await key(K.K_ENTER, 3)
	ok(int(Sw4TsDojo.magic()[1]) == 0, "重复装备 → 已裝配此法術!! (不写入)")
	await key(K.K_RIGHT, 3)
	ok(p.mode == 1, "→ 右表")
	await shot("s7_equip_right")
	await key(K.K_ENTER, 3)
	ok(int(Sw4TsDojo.magic()[0]) == 0 and p.r_cnt == 0, "Enter 卸下")
	# 右表已满 → 选格替换
	State.sw4_magic = [5803, 5804, 5805, 5806, 5807, 5808, 5809, 5810]
	p.mode = 0
	p.l_cur = 1
	await ticks(3)
	ok(p.r_cnt == 8, "右表 8 格满")
	await key(K.K_ENTER, 3)
	ok(p.mode == 2, "满了 → 模式 2 选被替换格")
	await shot("s7_equip_swap")
	await key(K.K_DOWN, 2)
	await key(K.K_ENTER, 3)
	ok(p.mode == 0 and int(Sw4TsDojo.magic()[1]) == p.sel_id and int(Sw4TsDojo.magic()[0]) == 5803, "替换第 2 格 → %d" % p.sel_id)
	# 退出
	await key(K.K_ESC, 3)
	ok(t.st == 1 and t.tab == 3 and t.dojo_sub == 0, "Esc → 回设施详情 (状态 1 分页 3)")
