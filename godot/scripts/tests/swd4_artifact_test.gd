extends SceneTree
## 测试: 黑龙法宝成长记录 Sw4Artifact (0x470600 / 0x479990 / 0x471680 / 0x471a50 / 0x49b170) 与愤怒一击触发 (0x408750)。
## godot --headless --path godot -s res://scripts/tests/swd4_artifact_test.gd -- --game=swd4  → 每条 ART4 ok/FAIL, 最后 ART4 PASS / FAIL
## 期望值按 asm 手算 (见各用例注释)

var _fail := 0
var _started := false


func _process(_d: float) -> bool:
	if _started:
		return false
	_started = true
	_run.call_deferred()
	return false


func _ok(c: bool, what: String) -> void:
	print("ART4 %s %s" % ["ok  " if c else "FAIL", what])
	if not c:
		_fail += 1


var Sw4Artifact
var BattleSwd4
var FormulaSwd4


func _run() -> void:
	# 自动加载 (State / Game) 在主脚本编译时还没有, 被测脚本运行时再 load
	Sw4Artifact = load("res://scripts/swd4/sw4_artifact.gd")
	BattleSwd4 = load("res://scripts/swd4/battle_swd4.gd")
	FormulaSwd4 = load("res://scripts/swd4/formula_swd4.gd")
	var S = root.get_node("State")
	S.reset()
	load("res://scripts/battle/battle.gd").load_db()
	for m in [1, 2, 4]:
		S.set_flag(m, true)
		S.member(m)
	# 3209 火眼金睛镜: x3e9 10000 → need 1000; x41a 15 (不在 53..60, cap/thr 0)
	_ok(Sw4Artifact.add(3209, 999, 0), "新建 3209")
	var n: Dictionary = Sw4Artifact.find(3209)
	_ok(int(n.lv) == 1 and int(n.exp) == 999 and int(n.need) == 1000 and int(n.up) == 0, "新建不判升级: lv1 exp999 need1000")
	Sw4Artifact.add(3209, 2002, 0)   # 999+2002 = 3001 → −1000 两次 + 一次 = 3 级, 剩 1
	_ok(int(n.lv) == 4 and int(n.exp) == 1 and int(n.up) == 1, "连升 3 级: lv4 exp1 up1 (实得 lv=%d exp=%d)" % [n.lv, n.exp])
	Sw4Artifact.add(3209, 6000, 0)   # 6001 → 6 次 → lv 10 → 满级, exp 0
	_ok(int(n.lv) == 10 and int(n.maxed) == 1 and int(n.exp) == 0, "到 10 级满级清经验")
	Sw4Artifact.add(3209, 5000, 0)
	_ok(int(n.exp) == 0, "满级后不再加经验")
	_ok(not Sw4Artifact.add(99999, 1, 0), "物品记录不存在 → 不建")
	# 3212 某水: x3e9 无 → +0x28 = 0 → 新建即满级 10 级
	Sw4Artifact.add(3212, 0, 0)
	_ok(int(Sw4Artifact.find(3212).lv) == 10 and int(Sw4Artifact.find(3212).maxed) == 1, "某水 +0x28=0 → 新建满级")
	# 战后分配 0x479990: 两件 (都不满) → a = T/10/2, 扣 T/10
	S.sw4_art = []
	S.equip[1] = [0, 0, 0, 0, 3209, 3221, 0, 0]
	var sh: Array = Sw4Artifact.battle_share(1, 1234)
	_ok(sh == [61, 123], "两件不满: a=61 扣123 (实得 %s)" % str(sh))
	_ok(int(Sw4Artifact.find(3221).exp) == 61, "两件各加 61")
	# 一件满: a 不变 (123), 两件都调 (满的不加)
	Sw4Artifact.find(3221).maxed = 1
	sh = Sw4Artifact.battle_share(1, 1234)
	_ok(sh == [123, 123] and int(Sw4Artifact.find(3209).exp) == 61 + 123, "一件满: a=123 不减半")
	Sw4Artifact.find(3209).maxed = 1
	sh = Sw4Artifact.battle_share(1, 1234)
	_ok(sh == [0, 0], "两件都满: 0 / 不扣")
	S.equip[1] = [0, 0, 0, 0, 0, 0, 0, 0]
	_ok(Sw4Artifact.battle_share(1, 1234) == [0, 0], "没有法宝: 0 / 不扣")
	S.equip[1] = [0, 0, 0, 0, 0, 3201, 0, 0]
	S.sw4_art = []
	_ok(Sw4Artifact.battle_share(1, 100) == [10, 10] and int(Sw4Artifact.find(3201).exp) == 10, "只第 5 格一件: a=10, 新建")
	# 成长计数: 3217 连锁客栈卡 x41a 0x37 (cap 1000, thr 3): 住店 3 次 → pend += 2·lv, 加值 hp += 2, 结算加到生命上限
	S.sw4_art = []
	S.equip[2] = [0, 0, 0, 0, 3217, 0, 0, 0]
	var hp0 := int(S.member(2).hp_max)
	Sw4Artifact.count(1, 1)
	Sw4Artifact.count(1, 1)
	var c3: Dictionary = Sw4Artifact.find(3217)
	_ok(int(c3.cnt) == 2 and int(S.member(2).hp_max) == hp0, "新建计数 = b (1), 第二次 2 < 3 不换算 (实得 %d)" % int(c3.cnt))
	Sw4Artifact.count(1, 1)
	# 计数: 新建 cnt=1; 第二次 1<3 → 2, 2<3 不换算; 第三次 → 3 → 换算 −3 → 0, pend 2, hp 2 → 0x471680 生命上限 +2
	_ok(int(c3.cnt) == 0 and int(c3.hp) == 2 and int(S.member(2).hp_max) == hp0 + 2 and int(c3.tot) == 2, "住店 3 次: 生命上限 +2 (实得 cnt=%d hp=%d 上限 %d→%d)" % [c3.cnt, c3.hp, hp0, S.member(2).hp_max])
	# 卸下 / 装上: 生命上限 ∓ 加值
	Sw4Artifact.apply_max(2, 3217, -1)
	_ok(int(S.member(2).hp_max) == hp0, "卸下减回")
	Sw4Artifact.apply_max(2, 3217, 1)
	# 3221 纸蟑螂 0x36 (thr 20): 击倒等级高于队员的敌人才计
	S.sw4_art = []
	S.equip[4] = [0, 0, 0, 0, 3221, 3222, 0, 0]
	var lv4 := int(S.member(4).lv)
	Sw4Artifact.count(6, 1, lv4 + 1)
	Sw4Artifact.count(6, 1, lv4)
	_ok(Sw4Artifact.find(3221).cnt == 1 and Sw4Artifact.find(3222).cnt == 1, "击倒: 高等级记 0x36, 同等级记 0x3c")
	var mat0 := int(S.member_stats(4).matk)
	var nn: Dictionary = Sw4Artifact.find(3221)
	nn.cnt = 19
	Sw4Artifact.count(6, 1, lv4 + 5)   # 20 → 换算: pend += lv(1)
	_ok(int(nn.pend) == 1, "0x36 换算 pend += 等级")
	Sw4Artifact.apply_pending()
	_ok(int(nn.matk) == 1 and int(S.member_stats(4).matk) == mat0 + 1, "结算: 仙攻 +1 (member_stats 含加值)")
	# 0xad: 第 4 格空 → 跳过这名队员 (不看第 5 格)
	S.sw4_art = []
	S.equip[1] = [0, 0, 0, 0, 0, 3201, 0, 0]
	S.equip[2] = [0, 0, 0, 0, 3202, 3203, 0, 0]
	Sw4Artifact.event_add_level(3)
	_ok(Sw4Artifact.find(3201).is_empty(), "0xad: 第 4 格空 → 跳过第 5 格")
	_ok(int(Sw4Artifact.find(3202).lv) == 4 and int(Sw4Artifact.find(3203).lv) == 4, "0xad: 等级 +3")
	Sw4Artifact.event_add_level(20)
	_ok(int(Sw4Artifact.find(3202).lv) == 10 and int(Sw4Artifact.find(3202).maxed) == 1, "0xad: ≥10 → 满级")
	# 存读档: 顺序反转
	var sv: Array = Sw4Artifact.to_save()
	var first := int(S.sw4_art[0].id)
	Sw4Artifact.from_save(JSON.parse_string(JSON.stringify(sv)))
	_ok(int(S.sw4_art[-1].id) == first and S.sw4_art.size() == sv.size(), "读档顺序反转")
	# 愤怒一击 0x408750: 单位 0 行 [[4,0],[2,1],...]: 计数 5 → 第 2 项 (累计 6) 值 1; 加值 8 → 9 ≥ 任意 rand(10)+1 → 触发
	FormulaSwd4.rng = func(_n): return 9
	_ok(not BattleSwd4.rage_roll(0, 5, 0, 8), "rage: 值 1 + 加值 8 = 9 < rand+1 = 10 → 不触发")
	FormulaSwd4.rng = func(_n): return 8   # rand(10)+1 = 9
	_ok(BattleSwd4.rage_roll(0, 5, 0, 8), "rage: 9 ≥ 9 触发")
	_ok(not BattleSwd4.rage_roll(0, 1, 0, 0), "rage: 计数 1, 值 0 → 不触发")
	FormulaSwd4.rng = func(_n): return 0   # rand+1 = 1
	_ok(BattleSwd4.rage_roll(0, 5, 0, 0), "rage: 计数 5 → 值 1 ≥ 1 触发")
	_ok(not BattleSwd4.rage_roll(1, 30, 50, 0), "rage: 单位 1 计数 30 → 第 5 项 (累计 38) 值 0, 加成 50% 仍 0 → 不触发")
	FormulaSwd4.rng = Callable()
	print("ART4 %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	quit()
