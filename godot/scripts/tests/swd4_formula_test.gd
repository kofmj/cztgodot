extends SceneTree
## 测试: 黑龙战斗公式 FormulaSwd4 (scripts/swd4/formula_swd4.gd)。
## godot --headless --path godot -s res://scripts/tests/swd4_formula_test.gd  → 每条 SWF ok/FAIL, 最后 SWF PASS / SWF FAIL
## PY_CASES 的期望值由 scratchpad/swf/gen_cases.py 用同样的输入 + 固定随机序列跑 swd4_formula.py 生成;
## resolve / 状态 / 增减益 / 祭符等 Python 没覆盖的部分, 期望值按 asm (0x458d60 / 0x45e400 / 0x45c9e0 / 0x477950 / 0x4783d0) 逐步手算, 见各用例注释。

var _fail := 0
var _q: Array = []
var _over := false


## 假单位: 提供 FormulaSwd4 读的全部成员
class FU:
	extends RefCounted
	var level := 10
	var hp := 500
	var hp_max := 800
	var mp := 100
	var mp_max := 200
	var sp := 50
	var sp_max := 90
	var party := false
	var defending := false
	var missed_last := false
	var dead := false
	var stats := {}
	var sw_flags := 0
	var sw_sub := 0
	var sw_x4b0: Array = [100, 100]
	var sw_res = null
	var sw_atk_bonus := 0
	var sw_x55c := 0
	var sw_eq70 := false
	var st := {}       # 状态位 → 回合
	var bf := {}       # 增减益标志 → 节点

	func stat(k: String) -> int:
		return int(stats.get(k, 0))

	func sw_has(b: int) -> bool:
		return st.has(b)

	func sw_add(b: int, turns: int) -> void:
		st[b] = turns

	func sw_clear(b: int) -> void:
		st.erase(b)

	func sw_buff_has(f: int) -> bool:
		return bf.has(f)

	func sw_buff_clear(f: int) -> void:
		bf.erase(f)

	func sw_buff_add(n: Dictionary) -> void:
		bf[int(n.flag)] = n


static func mk(d: Dictionary) -> FU:
	var u := FU.new()
	u.level = int(d.lv)
	for k in ["hp", "hp_max", "mp", "mp_max", "sp", "sp_max"]:
		u.set(k, int(d[k]))
	u.party = d.party
	u.defending = d.defending
	u.missed_last = d.forced
	u.sw_eq70 = d.eq70
	u.sw_res = d.res
	u.sw_atk_bonus = int(d.atk_bonus)
	u.sw_x55c = int(d.x55c)
	for k in ["atk", "def", "hit", "matk", "mdef", "mhit", "spd"]:
		u.stats[k] = int(d[k])
	for f in d.flags:
		u.sw_flags |= int(f)
	for s in d.status:
		u.st[int(s)] = 1
	return u


## 默认单位 (同 gen_cases.U)
static func unit(over: Dictionary = {}) -> FU:
	var d := {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60,
		"hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false,
		"eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}
	d.merge(over, true)
	return mk(d)


func _rng(n: int) -> int:
	if _q.is_empty():
		_over = true
		return 0
	var v := int(_q.pop_front())
	if v < 0 or v >= n:
		_over = true
	return v


func _ok(c: bool, what: String) -> void:
	print("SWF %s %s" % ["ok" if c else "FAIL", what])
	if not c:
		_fail += 1


func _seq(q: Array) -> void:
	_q = q.duplicate()
	_over = false


func _used_all() -> bool:
	return _q.is_empty() and not _over


static func _eq(a, b) -> bool:
	if (a is float or b is float) and a != null and b != null:
		return absf(float(a) - float(b)) < 1e-6
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _eq(a[i], b[i]):
				return false
		return true
	if a is bool or b is bool:
		return typeof(a) == typeof(b) and a == b
	return a == b


static func _rec(a) -> Dictionary:
	if a == null:
		return {}
	return {"x7d6": int(a.pow) & 0xFFFF, "x7db": a.elem, "flags": int(a.flags), "x7d2_f6": int(a.f6)}


func _run_py(c: Dictionary) -> void:
	_seq(c.q)
	var F = FormulaSwd4
	var att: FU = mk(c.att) if c.att != null else null
	var tgt: FU = mk(c.tgt) if c.tgt != null else null
	var act := _rec(c.act)
	var kw: Dictionary = c.kw
	var a: Array = c.args if c.args != null else []
	var got
	var exp = c.expect
	match String(c.fn):
		"hit_chance":
			got = F.hit_chance(kw.kind, att, tgt)
		"roll_hit":
			var h: bool = F.roll_hit(kw.kind, att, tgt)
			got = [h, att.missed_last]
			exp = [c.expect[0], not c.expect[0]]   # Python 不写回 forced; asm 落空置 unit+0x1894 = 1
		"pct_hp_hit_chance":
			got = F.pct_hp_hit_chance(a[0], a[1], a[2])
		"party_normal":
			got = F.party_normal(att, tgt, kw.get("rage_strike", false), kw.get("charge"), kw.get("weapon_elem"))
		"party_skill":
			got = F.party_skill(att, tgt, act, kw.get("weapon_elem"))
		"party_cmd6":
			got = F.party_cmd6(att, tgt, act)
		"party_magic":
			got = F.party_magic(att, tgt, act)
		"party_cmd_d":
			got = F.party_cmd_d(att, tgt, act)
		"enemy_normal":
			got = F.enemy_normal(att, tgt)
		"enemy_300":
			got = F.enemy_300(att, tgt, act, kw.get("drain"))
		"enemy_303":
			got = F.enemy_303(att, tgt, act, kw.get("drain"), int(kw.get("liuhe_pct", 0)))
		"fx_value":
			got = F.fx_value(a[0], a[1], a[2], a[3], a[4] if a.size() > 4 else 0)
		"fx_mpsp":
			got = F.fx_mpsp(a[0], a[1])
		"buff_amount":
			got = F.buff_amount(a[0], a[1])
		"elem_mod":
			got = F.elem_mod(a[0], a[1], a[2])
		"act_elem":
			got = F.act_elem(a[0])
		"status_lands":
			got = F.status_lands(a[0])
		"status_tick":
			got = F.status_tick(a[0], a[1])
		_:
			got = "未知函数"
	_ok(_eq(got, exp) and _used_all(), "[py] %s: %s (期望 %s)%s" % [c.name, str(got), str(exp), "" if _used_all() else " 随机数用量不符"])


func _initialize() -> void:
	FormulaSwd4.rng = _rng
	for c in PY_CASES:
		_run_py(c)
	_asm_cases()
	FormulaSwd4.rng = Callable()
	print("SWF PASS" if _fail == 0 else "SWF FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)


func _asm_cases() -> void:
	var F = FormulaSwd4
	var r: Dictionary
	var P := {"party": true}

	# ---- fx 就地减 10000 (0x4598fc / 0x459c9b): 同一动作记录打两个目标 ----
	# ---- 必杀值增量 0x452330 (juji_gain(模式, 等级参数, 量, 自己等级, 生命上限)), 按 asm 手算 ----
	# 模式 0: 上限 800 → d = 8; 量 5 < d → 加 d = 8 (0x452437 跳过除法, [ebp−8] 仍是 d)
	_ok(F.juji_gain(0, 20, 5, 10, 800) == 8, "必杀 被打 小伤害 → d")
	# 量 400 → p = 50; 攻方低 (差 −5) → 50
	_ok(F.juji_gain(0, 5, 400, 10, 800) == 50, "必杀 被打 攻方等级低 → 百分比")
	# 差 3 → 50 / (800·4/100 = 32) = 1; 差 8 → 50 / 40 = 1; 差 15 → 50 / 48 = 1; 量 100 差 3 → 12 / 32 = 0 → 1
	_ok(F.juji_gain(0, 13, 400, 10, 800) == 1 and F.juji_gain(0, 18, 400, 10, 800) == 1 and F.juji_gain(0, 25, 400, 10, 800) == 1
		and F.juji_gain(0, 13, 100, 10, 800) == 1, "必杀 被打 攻方等级高 → 除以上限 ×4/5/6%")
	# 上限 50 → d = 0 → 1; 量 30 ≥ 1 → p = 30, 差 0 → 30 / (50·4/100 = 2) = 15
	_ok(F.juji_gain(0, 10, 30, 10, 50) == 15, "必杀 被打 上限 < 100")
	# 模式 1: 目标低 → 2; 差 0/5 → 3; 6/10 → 4; 11/15 → 5; 16/20 → 6; 21 → 10
	_ok(F.juji_gain(1, 9, 0, 10, 800) == 2 and F.juji_gain(1, 10, 0, 10, 800) == 3 and F.juji_gain(1, 15, 0, 10, 800) == 3
		and F.juji_gain(1, 16, 0, 10, 800) == 4 and F.juji_gain(1, 20, 0, 10, 800) == 4 and F.juji_gain(1, 21, 0, 10, 800) == 5
		and F.juji_gain(1, 26, 0, 10, 800) == 6 and F.juji_gain(1, 30, 0, 10, 800) == 6 and F.juji_gain(1, 31, 0, 10, 800) == 10, "必杀 出手 按等级差")

	var rec := {"flags": 0x40, "fx_hp": 10050, "fx_mp": 10025, "x7d6": 0}
	var a1 := unit(P)
	var t1 := unit({"hp_max": 800, "mp_max": 200})
	var t2 := unit({"hp_max": 1000, "mp_max": 300})
	_seq([])
	r = F.resolve(a1, t1, rec, 2, {})
	# 第一目标: 50% × 800 = 400, flags 0x40 取负; mp 25% × 200 = 50; 记录被改成 50 / 25; 状态结果 2 → 返回 1
	_ok(r.result == 1 and r.hp == -400 and r.mp == 50 and rec.fx_hp == 50 and rec.fx_mp == 25 and _used_all(), "fx 就地: 第一目标 hp=%d mp=%d 记录=%d/%d" % [r.hp, r.mp, rec.fx_hp, rec.fx_mp])
	r = F.resolve(a1, t2, rec, 2, {})
	# 第二目标读到 50 / 25 → 平值
	_ok(r.result == 1 and r.hp == -50 and r.mp == 25 and rec.fx_hp == 50 and _used_all(), "fx 就地: 第二目标变平值 hp=%d mp=%d" % [r.hp, r.mp])

	# ---- fx_hp < −10000 我方: %现 hp + 独立命中 (0x459972..0x459c21) ----
	rec = {"fx_hp": -10030, "x7d6": 0, "x7d5": [0, 0, 0, 0]}
	var a2 := unit({"party": true, "lv": 10})
	var t3 := unit({"lv": 23, "hp": 300})
	_seq([55])   # p = 70 − (13/4)×5 = 55; rnd 55 不大于 55 → 命中
	r = F.resolve(a2, t3, rec, 2, {})
	_ok(r.result == 1 and r.hp == 90 and _used_all(), "fx %%现值: 命中 hp=%d" % r.hp)
	_seq([56])
	r = F.resolve(a2, t3, rec, 2, {})
	_ok(r.result == 0 and r.miss and a2.missed_last and r.x18b6 == "+1" and _used_all(), "fx %现值: rnd 56 > 55 落空并置必中")

	# ---- 吸取 (flags 8) 非百分比 + 敌 sub 300 吸取下限 ----
	rec = {"flags": 8, "fx_hp": 200, "fx_mp": 30, "sub": 300, "x7d6": 60}
	var e1 := unit({"lv": 14, "atk": 110, "mhit": 99, "hp": 150})
	var p1 := unit({"party": true, "lv": 10, "def": 40, "mhit": 50})
	# 随机: 0x459158 增减益抵抗 rnd(100)=0 (动作 x4b0[1]=0 ≠ 100), 0x459877 再调一次增减益 rnd=0, 命中 rnd=10 (p=95), 伤害 rnd(14)=8
	_seq([0, 0, 10, 8])
	r = F.resolve(e1, p1, rec, 3, {})
	# 吸取量 = min(200, 攻方现 hp 150); 伤害 s16(110+60+13) − (40+8) = 135 < 150 → 150
	_ok(r.result == 1 and r.hp == 150 and r.drain_att.get("hp") == -150 and r.drain_att.get("mp") == 30 and r.drain_tgt.get("mp") == 30 and r.mp == 0 and _used_all(),
		"吸取: hp=%d drain_att=%s drain_tgt=%s" % [r.hp, str(r.drain_att), str(r.drain_tgt)])

	# ---- 吸取百分比 (任一 > 10000) → 直接返回 1 ----
	rec = {"flags": 8, "fx_hp": 10020, "fx_mp": 10}
	var t4 := unit({"hp": 500, "mp": 100})
	_seq([])
	r = F.resolve(unit(P), t4, rec, 3, {})
	# hp = 500×20/100 = 100; mp 那项 10 ≤ 10000 也当百分比: 100×10/100 = 10, 出参取负
	_ok(r.result == 1 and r.hp == 100 and r.mp == -10 and r.drain_att.get("hp") == -100 and r.drain_att.get("mp") == 10 and rec.fx_hp == 10020 and _used_all(),
		"吸取百分比: hp=%d mp=%d 记录不变" % [r.hp, r.mp])

	# ---- 仙术 cmd 2 命中边界 / 落空后必中 ----
	rec = {"x7d6": 120}
	var a3 := unit({"party": true, "lv": 20, "matk": 150, "mhit": 70})
	var t5 := unit({"lv": 18, "mdef": 60, "mhit": 70})
	_seq([95, 6])     # p = 70/70+0.3 → 130 → 上限 95; rnd 95 命中; 伤害 6+5+120+20+150−78 = 223
	r = F.resolve(a3, t5, rec, 2, {})
	_ok(r.result == 1 and r.hp == 223 and r.x18b6 == "0" and _used_all(), "仙术 rnd=95 命中 hp=%d" % r.hp)
	_seq([96])
	r = F.resolve(a3, t5, rec, 2, {})
	_ok(r.result == 0 and a3.missed_last and r.x18b6 == "+1" and _used_all(), "仙术 rnd=96 落空")
	_seq([99, 6])
	r = F.resolve(a3, t5, rec, 2, {})
	_ok(r.result == 1 and r.hp == 223 and not a3.missed_last and _used_all(), "仙术 上次落空 → 本次必中")

	# ---- 普攻: 先清目标昏睡 (0x45903d), 所以防御不再 ×60% ----
	var a4 := unit({"party": true, "lv": 12, "atk": 150, "hit": 80})
	var t6 := unit({"lv": 9, "def": 70, "hit": 100, "status": [4]})
	_seq([3, 7])
	r = F.resolve(a4, t6, {}, 1, {})
	_ok(r.result == 1 and r.hp == 101 and not t6.sw_has(4) and _used_all(), "普攻 清昏睡 hp=%d" % r.hp)
	_seq([99, 7])   # cmd 0x34 rnd 99 > 95 也不落空
	r = F.resolve(a4, unit({"lv": 9, "def": 70, "hit": 100}), {}, 0x34, {})
	_ok(r.result == 1 and r.hp == 101 and _used_all(), "普攻 cmd 0x34 不落空")
	_seq([99])
	r = F.resolve(a4, unit({"lv": 9, "def": 70, "hit": 100}), {}, 1, {})
	_ok(r.result == 0 and a4.missed_last and _used_all(), "普攻 rnd 99 > 95 落空")
	a4.missed_last = false
	# 免伤 0x1000000 → 3, 替身 0x40 → 0
	_seq([])
	r = F.resolve(a4, unit({"flags": [0x1000000]}), {}, 1, {})
	_ok(r.result == 3 and r.hp == 0 and _used_all(), "普攻 免伤 → 3")
	r = F.resolve(a4, unit({"flags": [0x40]}), {}, 1, {})
	_ok(r.result == 0 and _used_all(), "普攻 替身 → 0")

	# ---- 状态 0x45e400 ----
	var st: Dictionary
	# 高位互斥: 已有亢奋 0x10000; 施加 低位 1|4 + 暴怒 (status_id 2 → 0x20000) → 亢奋被清, 回合 = x7d5[2]
	var t7 := unit({"status": [0x10000]})
	t7.sw_x4b0 = [60, 100]
	rec = {"x7d7": 5, "status_id": 2, "x7d5": [0, 0, 3, 0]}
	_seq([60])
	st = {"buffs": [], "status_added": []}
	var code: int = F.apply_status(null, t7, rec, st)
	_ok(code == 1 and t7.st == {1: 3, 0x20000: 3, 4: 3} and st.emotion.bit == 0x20000 and _used_all(), "状态: 低位 1/4 + 暴怒, 亢奋互斥清掉 → %s" % str(t7.st))
	# 探针怪行为: 低位 1|2 + 疯狂 (status_id 8): 第二轮低位从 8 开始扫 → 麻痹 2 漏掉
	var t8 := unit({})
	rec = {"x7d7": 3, "status_id": 8, "x7d5": [0, 0, 2, 0]}
	_seq([0])
	st = {"buffs": [], "status_added": []}
	code = F.apply_status(null, t8, rec, st)
	_ok(code == 1 and t8.st == {1: 2, 0x80000: 2} and _used_all(), "状态: 探针接着高位扫, 低位 2 漏掉 → %s" % str(t8.st))
	# 悲伤在身: 挂完第一个低位就返回
	var t9 := unit({"status": [0x40000]})
	rec = {"x7d7": 5, "status_id": 1, "x7d5": [0, 0, 4, 0]}
	_seq([0])
	st = {"buffs": [], "status_added": []}
	code = F.apply_status(null, t9, rec, st)
	_ok(code == 1 and t9.st == {0x40000: 1, 1: 4} and _used_all(), "状态: 悲伤在身只挂第一个低位 → %s" % str(t9.st))
	# 没有 status_id 时: 高位扫描把探针移出成 0, 第二轮扫不到任何低位 → 掩码 1|4 只挂 1
	var t10 := unit({})
	_seq([0])
	_ok(F.apply_status(null, t10, {"x7d7": 5, "x7d5": [0, 0, 3, 0]}, {"buffs": [], "status_added": []}) == 1 and t10.st == {1: 3} and _used_all(), "状态: 无 status_id 只挂最低一位 → %s" % str(t10.st))
	# 刷新: 已有 1 (9 回合) → 清掉重挂 3 回合
	t10 = unit({})
	t10.st[1] = 9
	_seq([0])
	_ok(F.apply_status(null, t10, {"x7d7": 1, "x7d5": [0, 0, 3, 0]}, {"buffs": [], "status_added": []}) == 1 and t10.st == {1: 3} and _used_all(), "状态: 已有同位 → 刷新回合")
	# 位 8: 已有不清、不建状态节点; 清增减益 0x100 并挂全属性 −80% 节点 (跳转表 case 3, 0x45e9e5)
	t10 = unit({"atk": 100, "def": 51})
	t10.st[8] = 7
	_seq([0])
	st = {"buffs": [], "status_added": []}
	code = F.apply_status(null, t10, {"x7d7": 8, "x7d5": [0, 0, 3, 0]}, st)
	var n8: Dictionary = t10.bf.get(0x100, {})
	_ok(code == 1 and t10.st == {8: 7} and n8.get("atk") == -80 and n8.get("def") == -40 and st.buffs[0] == {"op": "clear", "flag": 0x100} and _used_all(),
		"状态: 位 8 → 全属性 −80%% (atk %s def %s)" % [str(n8.get("atk")), str(n8.get("def"))])
	# 抵抗 / 免疫 / 死亡 / 替身 / 解除
	var t11 := unit({})
	t11.sw_x4b0 = [60, 100]
	_seq([61])
	_ok(F.apply_status(null, t11, {"x7d7": 1}, {"buffs": [], "status_added": []}) == 0 and t11.st.is_empty() and _used_all(), "状态: rnd 61 > 60 抵抗")
	t11.sw_x4b0 = [0, 100]
	_seq([])
	_ok(F.apply_status(null, t11, {"x7d7": 1}, {"buffs": [], "status_added": []}) == -1 and _used_all(), "状态: 易中度 0 → −1")
	var t12 := unit({"hp": 321})
	_seq([0])
	st = {"buffs": [], "status_added": []}
	_ok(F.apply_status(null, t12, {"x7d7": 0x11}, st) == 1 and st.get("death_hp") == 321 and t12.st.is_empty() and _used_all(), "状态: 死亡 = 现 hp 伤害, 其它位不挂")
	var t13 := unit({})
	_seq([])
	_ok(F.apply_status(null, t13, {"x7d8": 4}, {"buffs": [], "status_added": []}) == 2 and t13.sw_flags & 0x40 and _used_all(), "状态: 掩码 0x40 → 替身标志")
	var t14 := unit({"flags": [0x20]})
	_ok(F.apply_status(null, t14, {"x7d8": 4}, {"buffs": [], "status_added": []}) == 2 and not (t14.sw_flags & 0x40), "状态: 0x20 姿态下替身不挂")
	var t15 := unit({"status": [1, 4, 0x10000, 2]})
	_ok(F.apply_status(null, t15, {"flags": 0x40, "x7d7": 5, "status_id": 1}, {"buffs": [], "status_added": []}) == 2 and t15.st == {2: 1}, "状态: 解除 1/4/亢奋, 留 2")
	var t16 := unit({})
	t16.sw_sub = 130
	_ok(F.apply_status(null, t16, {"x7d7": 1, "x7d2_f7": 3}, {"buffs": [], "status_added": []}) == -1, "状态: 子类 130 且 f7=3 → −1")

	# ---- 增减益 0x45c9e0 ----
	var t17 := unit({"atk": 150, "def": 80})
	t17.bf[0x100000] = {"flag": 0x100000}
	rec = {"sub": 300, "fx_atk": 10030, "fx_def": -20, "x7d5": [0, 0, 5, 0], "x4b0": [0, 100]}
	_seq([])   # 动作 x4b0[1] == 100 → 不掷抵抗
	st = {"buffs": [], "status_added": [], "text": ""}
	code = F.apply_buffs(null, t17, rec, st)
	# atk: 30% × 150 = 45, 百分比分支写标志 0x10000000 并清掉旧的降低 0x100000; def: 平值 −20, 按正负写 0x200000, 最后一块是减益 → 2
	_ok(code == 2 and t17.bf.get(0x10000000, {}).get("atk") == 45 and not t17.bf.has(0x100000) and t17.bf.get(0x200000, {}).get("def") == -20 and st.text == "降低防御力" and _used_all(),
		"增减益: atk +45 (清旧降低), def −20 → %s" % str(t17.bf.keys()))
	var t18 := unit({"atk": 150})
	rec = {"sub": 300, "fx_atk": 25, "x7d5": [0, 0, 5, 0], "x4b0": [0, 100]}
	_seq([])
	st = {"buffs": [], "status_added": [], "text": ""}
	code = F.apply_buffs(null, t18, rec, st)
	_ok(code == 1 and t18.bf.get(0, {}).get("atk") == 25 and _used_all(), "增减益: 平值攻击节点标志为 0 (只有百分比分支写标志)")
	var t19 := unit({"def": 80})
	t19.sw_x4b0 = [100, 40]
	rec = {"sub": 201, "fx_def": -30, "fx_matk": 10, "x7d5": [0, 0, 5, 0]}
	_seq([41])   # 动作 x4b0[1]=0 ≠ 100 → rnd 41 > 40 抵抗
	st = {"buffs": [], "status_added": [], "text": ""}
	code = F.apply_buffs(null, t19, rec, st)
	_ok(code == -2 and not t19.bf.has(0x200000) and t19.bf.has(0x1000000) and _used_all(), "增减益: 被抵抗 → 减益不挂, 增益照挂, 返回 −2")
	_seq([])
	_ok(F.apply_buffs(null, unit({}), {"sub": 0, "fx_atk": 5}, {"buffs": [], "status_added": []}) == 0 and _used_all(), "增减益: sub 不在 300..305/201 → 0")
	var t20 := unit({"flags": [0x40]})
	_ok(F.apply_buffs(null, t20, {"sub": 300, "fx_def": -5, "x4b0": [0, 100]}, {"buffs": [], "status_added": [], "text": ""}) == 2 and t20.bf.is_empty(), "增减益: 目标替身 0x40 遇减益 → 立即 2")

	# ---- 祭符 0x477950 / 0x4783d0 ----
	var alt: Dictionary = F.new_altar()
	var sk := {"flags": 0x80, "talisman": [3, 2]}
	_ok(F.talisman_check(sk, alt).text == "没有祭符无法施展!!", "祭符: 空祭坛")
	alt.attr = 1
	alt.lv = 2
	_ok(F.talisman_check(sk, alt).text == "祭符属性不对无法施展!!", "祭符: 属性不对")
	alt.attr = 3
	alt.lv = 1
	_ok(F.talisman_check(sk, alt).text == "祭符等级不够无法施展!!", "祭符: 等级不够")
	alt.lv = 2
	_ok(F.talisman_check(sk, alt).ok, "祭符: 属性等级都够 → 可施展")
	var it := {"flags": 1, "talisman": [3, 1]}
	alt.lv = 3
	_ok(F.talisman_check(it, alt).text == "祭符等级已到上限了!!", "祭符: 放置 同属性已 3 层 → 上限")
	alt.lv = 2
	_ok(F.talisman_check(it, alt).ok, "祭符: 放置 2 层 → 可以")
	# 放置: 新祭坛, 我方 (side 1) 放属性 3 ×1 → amt > 层数 支路: 层数 1, 祭坛属性不改 (仍 0), x89b=1 x89c=3, 整排写 slots
	alt = F.new_altar()
	_seq([])
	r = F.resolve(unit(P), unit({}), it, 2, {"altar": alt})
	_ok(r.result == 3 and r.talisman_place == [1, 3, 1] and alt.lv == 1 and alt.attr == 0 and alt.side == 1 and alt.x89b == 1 and alt.x89c == 3 and alt.x8a0 == 1 and alt.slots == [3, 0, 0],
		"祭符放置 1: %s" % str(alt))
	F.talisman_place(alt, 1, 3, 1)   # 同一方: 属性不同 (0≠3) → 层数 2, x89b=1 x89c=3, 祭坛属性 = 3, slots[1] = 3
	_ok(alt.lv == 2 and alt.attr == 3 and alt.x89b == 1 and alt.x89c == 3 and alt.x8a0 == 1 and alt.slots == [3, 3, 0], "祭符放置 2: %s" % str(alt))
	F.talisman_place(alt, 1, 3, 2)   # 同一方同属性: 层数 4 → 封顶 3, slots[2] = 3
	_ok(alt.lv == 3 and alt.attr == 3 and alt.x89b == 0 and alt.x8a0 == 0 and alt.slots == [3, 3, 3], "祭符放置 3: 封顶 3")
	F.talisman_place(alt, 1, 3, 1)   # 同一方, 已 3 层且 x8a0 == 0 → x8a4 = 0, 不变
	_ok(alt.lv == 3 and alt.x8a4 == 0, "祭符放置 4: 已满不变")
	F.talisman_place(alt, 0, 5, 2)   # 敌方放异属性 2 ≤ 3 → x89b = 1, x89c = 3 (原属性), 层数 += 2 → 封顶 3, 祭坛属性不改
	_ok(alt.lv == 3 and alt.attr == 3 and alt.side == 1 and alt.x89b == 1 and alt.x89c == 3 and alt.x8a0 == 1 and alt.slots[2] == 5, "祭符放置 5: 敌方异属性 → %s" % str(alt))


## ---- 由 gen_cases.py 生成 (swd4_formula.py 期望值) ----
const PY_CASES := [
	{"name": "hit party_normal 夹下限", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 50, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 200, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_normal"}, "q": [], "args": null, "expect": 85.0},
	{"name": "hit party_normal 中间", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 90, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 100, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_normal"}, "q": [], "args": null, "expect": 95.0},
	{"name": "hit party_normal 夹上限", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 300, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 100, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_normal"}, "q": [], "args": null, "expect": 95.0},
	{"name": "hit party_magic 0/0=NaN→下限", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 0, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 0, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_magic"}, "q": [], "args": null, "expect": 90.0},
	{"name": "hit party_skill x/0=inf→上限", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 5, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 0, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_skill"}, "q": [], "args": null, "expect": 98.0},
	{"name": "hit party_cmd_d", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 33, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 77, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_cmd_d"}, "q": [], "args": null, "expect": 72.85713958740234},
	{"name": "hit enemy_normal", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 61, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 97, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "enemy_normal"}, "q": [], "args": null, "expect": 82.8865966796875},
	{"name": "hit enemy_303", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 90, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "enemy_303"}, "q": [], "args": null, "expect": 98.0},
	{"name": "hit enemy_300", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 99, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 50, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "enemy_300"}, "q": [], "args": null, "expect": 95.0},
	{"name": "hit forced→100", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 1, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": true, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 100, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "enemy_normal"}, "q": [], "args": null, "expect": 100.0},
	{"name": "hit 0x20 我方→100", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 1, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [32], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 100, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_skill"}, "q": [], "args": null, "expect": 100.0},
	{"name": "hit 0x20 cmd_d 不强制", "fn": "hit_chance", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 1, "spd": 30, "party": true, "flags": [32], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 100, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_cmd_d"}, "q": [], "args": null, "expect": 50.0},
	{"name": "roll p=72.857 rnd=72 命中", "fn": "roll_hit", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 33, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 77, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_cmd_d"}, "q": [72], "args": null, "expect": [true, false]},
	{"name": "roll p=72.857 rnd=73 落空", "fn": "roll_hit", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 33, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 77, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_cmd_d"}, "q": [73], "args": null, "expect": [false, false]},
	{"name": "roll 上限95 rnd=96 落空", "fn": "roll_hit", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 90, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 100, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_normal"}, "q": [96], "args": null, "expect": [false, false]},
	{"name": "roll rnd>p 落空", "fn": "roll_hit", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 50, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 200, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_normal"}, "q": [86], "args": null, "expect": [false, false]},
	{"name": "roll rnd=85 命中(下限85)", "fn": "roll_hit", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 50, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 200, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_normal"}, "q": [85], "args": null, "expect": [true, false]},
	{"name": "roll forced 清除", "fn": "roll_hit", "att": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 1, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": true, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 100, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"kind": "party_normal"}, "q": [99], "args": null, "expect": [true, false]},
	{"name": "pct_hp 命中 d>=5", "fn": "pct_hp_hit_chance", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [10, 23, 0], "expect": 55.0},
	{"name": "pct_hp 命中 d<5", "fn": "pct_hp_hit_chance", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [10, 14, 1], "expect": 45.0},
	{"name": "pct_hp 命中 负差", "fn": "pct_hp_hit_chance", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [30, 10, 0], "expect": 100.0},
	{"name": "pct_hp 命中 下限10", "fn": "pct_hp_hit_chance", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [1, 99, 1], "expect": 10.0},
	{"name": "party_normal 基本", "fn": "party_normal", "att": {"lv": 12, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 150, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 9, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 70, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {}, "q": [7], "args": null, "expect": 101},
	{"name": "party_normal 中毒+昏睡防御", "fn": "party_normal", "att": {"lv": 12, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 150, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 9, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 70, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [1, 4], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {}, "q": [3], "args": null, "expect": 138},
	{"name": "party_normal 愤怒一击", "fn": "party_normal", "att": {"lv": 12, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 150, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 11, "x55c": 0}, "tgt": {"lv": 9, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"rage_strike": true}, "q": [0], "args": null, "expect": 230},
	{"name": "party_normal 愤怒一击被0x20挡", "fn": "party_normal", "att": {"lv": 12, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 150, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [32], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 9, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"rage_strike": true}, "q": [0], "args": null, "expect": 104},
	{"name": "party_normal 蓄力 cmd19", "fn": "party_normal", "att": {"lv": 12, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 150, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": -6, "x55c": 0}, "tgt": {"lv": 9, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"charge": 3}, "q": [5], "args": null, "expect": 52},
	{"name": "party_normal <=1 → rnd+5", "fn": "party_normal", "att": {"lv": 8, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 10, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 30, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 300, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {}, "q": [2, 6], "args": null, "expect": 11},
	{"name": "party_normal 附魔属性", "fn": "party_normal", "att": {"lv": 12, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 150, "def": 60, "hit": 80, "matk": 80, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 9, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 30, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": [20, 5], "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {"weapon_elem": [0, 60, 40]}, "q": [4, 13], "args": null, "expect": 120},
	{"name": "party_normal 9999 封顶", "fn": "party_normal", "att": {"lv": 99, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 12000, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 1, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 0, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {}, "q": [50], "args": null, "expect": 9999},
	{"name": "party_skill 基本", "fn": "party_skill", "att": {"lv": 15, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 130, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 5, "x55c": 10}, "tgt": {"lv": 20, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 50, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 80, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [9], "args": null, "expect": 159},
	{"name": "party_skill <=1", "fn": "party_skill", "att": {"lv": 5, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 10, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 40, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 400, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 0, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [1, 3], "args": null, "expect": 8},
	{"name": "party_skill f6=2 附魔", "fn": "party_skill", "att": {"lv": 15, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 130, "def": 60, "hit": 80, "matk": 70, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 20, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 50, "hit": 80, "matk": 90, "mdef": 20, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": [0, 30], "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 80, "elem": [0, 0], "flags": 0, "f6": 2}, "kw": {"weapon_elem": [1, 90, 25]}, "q": [9, 5], "args": null, "expect": 154},
	{"name": "party_cmd6", "fn": "party_cmd6", "att": {"lv": 15, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 130, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 7, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 50, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 40, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [11], "args": null, "expect": 138},
	{"name": "party_cmd6 <=1", "fn": "party_cmd6", "att": {"lv": 15, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 10, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 500, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 0, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [11, 2], "args": null, "expect": 7},
	{"name": "party_magic 无属性", "fn": "party_magic", "att": {"lv": 20, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 150, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 18, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 60, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 120, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [6], "args": null, "expect": 223},
	{"name": "party_magic 属性1(第二项优先)", "fn": "party_magic", "att": {"lv": 20, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 150, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 18, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 60, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": [10, 25], "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 120, "elem": [80, 140], "flags": 0, "f6": 0}, "kw": {}, "q": [6], "args": null, "expect": 256},
	{"name": "party_magic 属性0", "fn": "party_magic", "att": {"lv": 20, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 150, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 18, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 60, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": [10, 25], "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 120, "elem": [80, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [6], "args": null, "expect": 156},
	{"name": "party_magic 负→rnd", "fn": "party_magic", "att": {"lv": 5, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 10, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 50, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 300, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 0, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [1, 2], "args": null, "expect": 7},
	{"name": "party_magic 属性抵消→<=1", "fn": "party_magic", "att": {"lv": 20, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 150, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 18, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 60, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": [90, 0], "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 120, "elem": [80, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [6, 14], "args": null, "expect": 19},
	{"name": "party_cmd_d", "fn": "party_cmd_d", "att": {"lv": 20, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 150, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 18, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 60, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 50, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [3], "args": null, "expect": 150},
	{"name": "party_cmd_d 9999", "fn": "party_cmd_d", "att": {"lv": 99, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 15000, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 1, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 0, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 50, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [3], "args": null, "expect": 9999},
	{"name": "enemy_normal 基本", "fn": "enemy_normal", "att": {"lv": 14, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 110, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 40, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {}, "q": [4], "args": null, "expect": 89},
	{"name": "enemy_normal 防御+eq70", "fn": "enemy_normal", "att": {"lv": 14, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 110, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 40, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": true, "eq70": true, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {}, "q": [4], "args": null, "expect": 14},
	{"name": "enemy_normal <=1", "fn": "enemy_normal", "att": {"lv": 3, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 5, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 400, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": null, "kw": {}, "q": [1, 2], "args": null, "expect": 7},
	{"name": "enemy_300 基本", "fn": "enemy_300", "att": {"lv": 14, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 110, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 40, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 60, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [8], "args": null, "expect": 135},
	{"name": "enemy_300 吸取下限+防御", "fn": "enemy_300", "att": {"lv": 14, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 110, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 40, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": true, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 60, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {"drain": 400}, "q": [8], "args": null, "expect": 200},
	{"name": "enemy_300 flags0x40 不封顶", "fn": "enemy_300", "att": {"lv": 50, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 20000, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 0, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 60, "elem": [0, 0], "flags": 64, "f6": 0}, "kw": {}, "q": [8], "args": null, "expect": 19993},
	{"name": "enemy_300 封顶", "fn": "enemy_300", "att": {"lv": 50, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 20000, "def": 60, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 10, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 0, "hit": 80, "matk": 90, "mdef": 40, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 60, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [8], "args": null, "expect": 9999},
	{"name": "enemy_303 基本", "fn": "enemy_303", "att": {"lv": 20, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 100, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 15, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 30, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 70, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [], "args": null, "expect": 145},
	{"name": "enemy_303 属性+六合", "fn": "enemy_303", "att": {"lv": 20, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 100, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 15, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 30, "mhit": 70, "spd": 30, "party": true, "flags": [512], "status": [], "defending": false, "eq70": false, "res": [5, 40], "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 70, "elem": [0, 90], "flags": 0, "f6": 0}, "kw": {"liuhe_pct": 30}, "q": [], "args": null, "expect": 51},
	{"name": "enemy_303 <0→0→rnd", "fn": "enemy_303", "att": {"lv": 2, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 1, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 50, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 300, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 0, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {}, "q": [1], "args": null, "expect": 6},
	{"name": "enemy_303 吸取", "fn": "enemy_303", "att": {"lv": 2, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 1, "mdef": 40, "mhit": 70, "spd": 30, "party": false, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "tgt": {"lv": 50, "hp": 500, "hp_max": 800, "mp": 100, "mp_max": 200, "sp": 50, "sp_max": 90, "atk": 120, "def": 60, "hit": 80, "matk": 90, "mdef": 300, "mhit": 70, "spd": 30, "party": true, "flags": [], "status": [], "defending": false, "eq70": false, "res": null, "forced": false, "atk_bonus": 0, "x55c": 0}, "act": {"pow": 0, "elem": [0, 0], "flags": 0, "f6": 0}, "kw": {"drain": 77}, "q": [], "args": null, "expect": 77},
	{"name": "fx >10000", "fn": "fx_value", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [10050, 800, 300, true], "expect": [400, false]},
	{"name": "fx 平值", "fn": "fx_value", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [120, 800, 300, true], "expect": [120, false]},
	{"name": "fx 负 我方", "fn": "fx_value", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [-9970, 800, 300, true], "expect": [1, true]},
	{"name": "fx 负 我方 <-10000 → %现值", "fn": "fx_value", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [-10030, 800, 300, true], "expect": [90, true]},
	{"name": "fx 负 我方 sub130", "fn": "fx_value", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [-10030, 800, 300, true, 130], "expect": [1, true]},
	{"name": "fx 负 敌方施放=平值", "fn": "fx_value", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [-50, 800, 300, false], "expect": [-50, false]},
	{"name": "fx 负 结果<=0→1", "fn": "fx_value", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [-10000, 800, 300, true], "expect": [1, true]},
	{"name": "fx_mpsp >10000", "fn": "fx_mpsp", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [10025, 200], "expect": 50},
	{"name": "fx_mpsp 平值", "fn": "fx_mpsp", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [33, 200], "expect": 33},
	{"name": "buff >10000", "fn": "buff_amount", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [10030, 150], "expect": 45},
	{"name": "buff <-10000", "fn": "buff_amount", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [-10025, 150], "expect": -37},
	{"name": "buff 平值", "fn": "buff_amount", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [-40, 150], "expect": -40},
	{"name": "elem_mod", "fn": "elem_mod", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [1, 200, [10, 25]], "expect": 175},
	{"name": "act_elem 两项", "fn": "act_elem", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [[80, 511]], "expect": [1, 255]},
	{"name": "act_elem 第一项", "fn": "act_elem", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [[336, 0]], "expect": [0, 80]},
	{"name": "act_elem 空", "fn": "act_elem", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [[0, 0]], "expect": [null, null]},
	{"name": "status_lands 免疫", "fn": "status_lands", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [0], "expect": null},
	{"name": "status_lands 中", "fn": "status_lands", "att": null, "tgt": null, "act": null, "kw": {}, "q": [60], "args": [60], "expect": true},
	{"name": "status_lands 抗", "fn": "status_lands", "att": null, "tgt": null, "act": null, "kw": {}, "q": [61], "args": [60], "expect": false},
	{"name": "status_tick 亢奋", "fn": "status_tick", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [37, true], "expect": 44},
	{"name": "status_tick", "fn": "status_tick", "att": null, "tgt": null, "act": null, "kw": {}, "q": [], "args": [37, false], "expect": 37},
]
