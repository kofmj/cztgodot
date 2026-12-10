class_name FormulaSwd4
extends RefCounted
## 轩辕剑肆·黑龙 (SWD4.exe V1.04c) 战斗公式 —— 结算函数 0x458d60 及其子函数逆向。
## 权威来源: scratchpad/bformula/swd4_formula.py (已确认部分) + f458d60.asm / c45c9e0.txt / c45e400.txt 原文,
## 以及本文件注释里标了地址、对 SWD4.exe 直接核对过的控制流 (状态 0x45e400 的跳转表 0x45f341/0x45f359、
## 增减益 0x45c9e0 各属性块、祭符 0x477950 / 0x4783d0)。
## 「未确认」的地方照 Python 的做法实现并在注释里标出; 没展开的子函数 (0x457960 / 0x461880 …)
## 不猜语义, 只把原版传给它的参数放进返回值, 由调用方处理。
##
## 和苍之涛 (scripts/battle/formula.gd) 的总体差异:
##   - 命中: 苍之涛是 rand(500)%100 ≥ 100−命中+回避; 黑龙是 rnd(100) > clamp((攻/守 + 加数)×100, 下限, 上限) 落空, 浮点按 f32。
##   - 伤害: 黑龙是「攻 + 随机(等级) + 等级 − (防 + 等级差)」型的加减公式, 没有苍之涛的属性 E / 等级系数 L / 公共修正 / 暴击。
##   - 属性: 两种 (x7db[0] / x7db[1]), 修正 = 攻方属性值 − 守方对应抗性, 伤害 × 修正 / 100; 苍之涛是五行相生相克。
##   - 数值编码: 只有 >10000 一档百分比 (且 fx_hp/fx_mp/fx_sp 会就地把动作记录减 10000), 苍之涛有 >20000 倍数档。
##   - 状态: 一次可挂多种 (低位逐位处理), 高位四种情绪互斥; 苍之涛同一时间只有一种状态 (0x4cdb7c 互斥表)。
## 整数运算都按 C 语义截断 (cdiv / s16)。
##
## 单位 (att / tgt) 鸭子类型:
##   必需: stat("atk"|"def"|"hit"|"matk"|"mdef"|"mhit"|"spd"), level, hp, hp_max, mp, mp_max, sp, sp_max, party, defending,
##         missed_last (= unit+0x1894 上次落空本次必中), sw_has(bit) / sw_add(bit, turns) / sw_clear(bit) (状态节点 0x45f380 / 0x462120 / 0x45f980)
##   可选 (没有就当 0 / false / null): sw_flags (unit+0x17a4: 0x20 必中姿态, 0x40 替身, 0x200 六合, 0x1000000 免伤 …; 会被写 0x40)
##         sw_sub (敌 rec+0xac 子类), sw_x4b0 ([0]=状态易中度 unit+0x18ae, [1]=增减益易中度 unit+0x18af), sw_res (属性抗性 [r0, r1], 0x45f580; null = 无节点)
##         sw_atk_bonus (unit+0x181c), sw_x55c (我方 char+0x55c), sw_eq70 (unit+0x17ac & 0x10000000), dead (unit+0x1878 == 1)
##         sw_x460ea0 (0x460ea0 的返回值; &1 → 结果 4) , sw_x461820 (0x461820 返回 1 → 落空)
##         增减益节点 (可选): sw_buff_has(flag) / sw_buff_clear(flag) / sw_buff_add(node: Dictionary); 没有这三个方法时只记在返回值 buffs 里
## 动作记录 rec = battle.json objs 里的 ObjData 字段 (tools/objdata_swd4.py FIELDS); 结算会就地改 fx_hp / fx_mp / fx_sp (见 fx_block)。

# ---------------- 随机数 ----------------
## 可注入的随机源: rng.call(n) → [0, n) 的整数。默认 randi_range (原版 0x44ded0 是拒绝采样的均匀分布)。
static var rng: Callable = Callable()


## 0x44ded0: [0, n) 均匀; n ≤ 0 → 0
static func rnd(n: int) -> int:
	if n <= 0:
		return 0
	if rng.is_valid():
		return int(rng.call(n))
	return randi_range(0, n - 1)


static func cdiv(a: int, b: int) -> int:
	var q := absi(a) / absi(b)
	return q if (a >= 0) == (b >= 0) else -q


static func s16(x: int) -> int:
	x &= 0xFFFF
	return x - 0x10000 if x & 0x8000 else x


static func f32(x: float) -> float:
	var a := PackedFloat32Array([x])
	return a[0]


# ---------------- 鸭子类型读取 ----------------
static func _i(u, k: String, d: int = 0) -> int:
	if u == null:
		return d
	var v = u.get(k)
	return d if v == null else int(v)


static func _b(u, k: String) -> bool:
	if u == null:
		return false
	var v = u.get(k)
	return v != null and bool(v)


static func _flags(u) -> int:
	return _i(u, "sw_flags")


static func _x4b0(u, i: int) -> int:
	var v = u.get("sw_x4b0") if u != null else null
	if v == null or v.size() <= i:
		return 0
	return int(v[i])


static func _res(u):
	return u.get("sw_res") if u != null else null


static func _st(u, k: String) -> int:
	return int(u.stat(k))


static func _ri(rec: Dictionary, k: String, i: int = -1) -> int:
	var v = rec.get(k, 0)
	if i >= 0:
		return int(v[i]) if v is Array and v.size() > i else 0
	return int(v)


static func _pow(rec: Dictionary) -> int:          # x7d6 (rec+0x64), 读取处都是 movsx word
	return s16(_ri(rec, "x7d6"))


static func _status_mask(rec: Dictionary) -> int:   # rec+0xf8 = x7d7 | x7d8 << 4 (objdata_swd4 '|B')
	if rec.has("f8"):
		return int(rec.f8) & 0xFF
	return (_ri(rec, "x7d7") | (_ri(rec, "x7d8") << 4)) & 0xFF


# ---------------- 命中 ----------------
## (攻方字段, 守方字段, 加数, 下限, 上限, 状态 0x20 可强制)  —— 地址见右侧; 常数 0x514a44=0.2 0x514a54=0.3 0x512440=100
const HIT_TABLE := {
	"party_normal": ["hit", "hit", 0.2, 85.0, 95.0, true],    # 0x45b198
	"party_magic": ["mhit", "mhit", 0.3, 90.0, 95.0, true],   # 0x45a078 (cmd 2/4)
	"party_skill": ["hit", "hit", 0.2, 95.0, 98.0, true],     # 0x45a3a1 (cmd 3/9)
	"party_cmd_d": ["mhit", "mhit", 0.3, 50.0, 98.0, false],  # 0x45954b (cmd 0xd)
	"enemy_normal": ["hit", "hit", 0.2, 50.0, 95.0, false],   # 0x45b64f
	"enemy_303": ["mhit", "mhit", 0.3, 80.0, 98.0, false],    # 0x45a8c0
	"enemy_300": ["mhit", "mhit", 0.3, 80.0, 95.0, false],    # 0x45abb3
}


## 命中率 p (0x45b198 等): f32((攻/守 + 加数) × 100), NaN 或 < 下限 → 下限, > 上限 → 上限; 上次落空 (或我方 0x20 必中姿态) → 100
## 苍之涛 0x4376eb 是整数阈值 100−命中+回避, 没有上下限。
static func hit_chance(kind: String, att, tgt) -> float:
	var t: Array = HIT_TABLE[kind]
	var x := float(_st(att, t[0]))
	var y := float(_st(tgt, t[1]))
	var r: float
	if y == 0.0:
		r = NAN if x == 0.0 else INF
	else:
		r = f32(x / y)
	var p := f32(f32(r + f32(t[2])) * 100.0)
	if is_nan(p) or p < t[3]:          # fcomp / test ah,1 (NaN 也走这里)
		p = t[3]
	elif p > t[4]:
		p = t[4]
	if att.missed_last or (t[5] and _flags(att) & 0x20):
		p = 100.0
	return p


## 掷命中 (swd4_formula.roll_hit): rnd(100) > p → 落空。进入强制分支就清掉 unit+0x1894。
## set_forced: 落空时是否置 unit+0x1894 = 1 (我方普攻 / 仙术 / 技能、敌方各路径都置; cmd 0xd 0x459619 不置)。
## Python 版没写回 forced (只在 docstring 里说), 这里按 asm 0x45a1bc / 0x45b2cf / 0x45a9df 写回。
static func roll_hit(kind: String, att, tgt, set_forced: bool = true) -> bool:
	var p := hit_chance(kind, att, tgt)
	if att.missed_last or (HIT_TABLE[kind][5] and _flags(att) & 0x20):
		att.missed_last = false
	var hit := not (float(rnd(100)) > p)
	if not hit and set_forced:
		att.missed_last = true
	return hit


## fx_hp < 0 且我方施放时的独立命中 0x459a4d: 基数 70 (动作 x7d5[1] & 1 → 50) − 等级差修正, 下限 10
## 等级差 d = 守 − 攻: d ≥ 5 → (d/4)×5, 否则 (d/3)×5 (0x512604 = 5.0, 0x5124b4 = 10.0)。苍之涛没有这条。
static func pct_hp_hit_chance(att_lv: int, tgt_lv: int, x7d5_1: int) -> float:
	var base := 50.0 if x7d5_1 & 1 else 70.0
	var d := tgt_lv - att_lv
	var f := f32(float(cdiv(d, 4)) * 5.0) if d >= 5 else f32(float(cdiv(d, 3)) * 5.0)
	var p := f32(base - f)
	return 10.0 if p < 10.0 else p


# ---------------- 属性 (两种, 0x45f6e0) ----------------
## 0x45f6e0: m = 攻方节点 +0x32 (值, 低字节) − 守方节点 +0x2c[类型] (s16); 伤害 × m / 100。苍之涛 0x438aa6 是五行相生相克。
static func elem_mod(atk_type: int, atk_val: int, res: Array) -> int:
	return s16((atk_val & 0xFF) - int(res[atk_type]))


## 动作 x7db → [类型, 值]: 两项都非 0 时取第二项 (0x45a2bb); 都为 0 → [null, null]
static func act_elem(elem: Array) -> Array:
	var t = null
	var v = null
	if int(elem[0]):
		t = 0
		v = int(elem[0]) & 0xFF
	if int(elem[1]):
		t = 1
		v = int(elem[1]) & 0xFF
	return [t, v]


## 0x452650: 中毒 (1) ×70%, 昏睡 (4) 再 ×60% (u16 截断)。苍之涛没有防御折减状态。
static func def_eff(u) -> int:
	var d := _st(u, "def") & 0xFFFF
	if u.sw_has(1):
		d = (d * 70 / 100) & 0xFFFF
	if u.sw_has(4):
		d = (d * 60 / 100) & 0xFFFF
	return d


# ---------------- 伤害 ----------------
## 我方普通攻击 0x45b318。weapon_elem = [类型, 值, 威力 node+0x28] 来自附魔节点 (0x45f4d0); charge = unit+0x17bc (cmd 0x19 蓄力);
## rage_strike = 全局 [0x94d760] 憤怒一擊 (0x20 必中姿态下不生效); def_override = 先算好的 0x452650 (resolve 在命中前取)。
## 苍之涛 0x438301: max(1, 攻−防) × (1 + (E×L + 随机)/100) + 暴击; 黑龙: 攻 + rnd(L)+5 + L − (防 + |L−守L|)。
static func party_normal(att, tgt, rage_strike: bool = false, charge = null, weapon_elem = null, def_override = null) -> int:
	var L: int = att.level
	var bonus := _i(att, "sw_atk_bonus")
	var A := s16(_st(att, "atk") + bonus)
	if charge != null:                                    # cmd 0x19
		A = s16(cdiv((int(charge) * 5 + 50) * (_st(att, "atk") + bonus), 100))
	var r := rnd(L) + 5
	var ld := absi(L - int(tgt.level)) & 0xFFFF
	var de: int = (int(def_override) if def_override != null else def_eff(tgt)) & 0xFFFF
	var dmg := A + r + L - (de + ld)
	if rage_strike and not (_flags(att) & 0x20):          # [0x94d760] 憤怒一擊
		dmg *= 2
	if dmg <= 1:
		dmg = rnd(L) + 5
	var res = _res(tgt)
	if weapon_elem != null and res != null:
		var m := elem_mod(int(weapon_elem[0]), int(weapon_elem[1]), res)
		var ex := s16(int(weapon_elem[2]) + L + _st(att, "matk") - (int(tgt.level) + _st(tgt, "mdef")))
		dmg += s16(cdiv(ex * m, 100))
		if dmg > 0:
			dmg = (dmg * (rnd(20) + 70)) / 100
	return mini(dmg, 9999)


## 我方 cmd 3/9 物理技能 0x45a4f6: s16(攻 − char+0x55c + 加值 + rnd(L)+5 + 威力) − (防 + 2|L−守L|)
## f6 == 2 (动作 x7d2_f6) 时叠加附魔属性, 再 × (70 + rnd(20))% —— 原版这里是 32 位 imul 后无符号 div (0x45a6cf..0x45a6df)。
## Python 版对负数先取无符号再乘 (不截 32 位), 这里按 asm 先乘后截 32 位; 伤害 ≥ 0 时两者一致。
## 原版 0x45a610 不检查守方有没有属性节点 (直接 0x45f580 + 0x45f6e0); 无节点时 0x45f580 的行为未展开 —— 未确认, 按 Python 做法 (无 res 不加)。
## 这里不封顶, 封顶在结算尾部 0x45ae91。
static func party_skill(att, tgt, act: Dictionary, weapon_elem = null) -> int:
	var L: int = att.level
	var r := rnd(L) + 5
	var ld := (absi(L - int(tgt.level)) * 2) & 0xFFFF
	var dmg := s16(_st(att, "atk") - _i(att, "sw_x55c") + _i(att, "sw_atk_bonus") + r + _pow(act)) - (_st(tgt, "def") + ld)
	dmg = s16(dmg)
	if dmg <= 1:
		dmg = rnd(L) + 5
	var res = _res(tgt)
	if _ri(act, "x7d2_f6") == 2 and weapon_elem != null and res != null:
		var m := elem_mod(int(weapon_elem[0]), int(weapon_elem[1]), res)
		var ex := s16(int(weapon_elem[2]) + L + _st(att, "matk") - (int(tgt.level) + _st(tgt, "mdef")))
		dmg += s16(cdiv(ex * m, 100))
		var prod := (dmg * (rnd(20) + 70)) & 0xFFFFFFFF   # imul r32 截断
		dmg = prod / 100                                     # 无符号 div
	return dmg


## 我方 cmd 6 (0x45a70b): s16(rnd(L) + 攻 + 加值 + 威力 − 防), ≤ 1 → rnd(L)+5。没有命中判定。苍之涛无对应指令。
static func party_cmd6(att, tgt, act: Dictionary) -> int:
	var L: int = att.level
	var dmg := s16(rnd(L) + _st(att, "atk") + _i(att, "sw_atk_bonus") + _pow(act) - _st(tgt, "def"))
	return rnd(L) + 5 if dmg <= 1 else dmg


## 我方 cmd 2/4 仙术 0x45a1cd: s16(rnd(L)+5 + 威力 + L + 仙攻 − (守L + 仙防)), < 0 → rnd(L)+5; 有属性 → × m / 100; ≤ 1 → rnd(L)+5
## 苍之涛 0x437c36 是 (仙攻×威力 − 仙防×1000)/1000 再乘 E/L 修正。
static func party_magic(att, tgt, act: Dictionary) -> int:
	var L: int = att.level
	var dmg := s16(rnd(L) + 5 + _pow(act) + L + _st(att, "matk") - (int(tgt.level) + _st(tgt, "mdef")))
	if dmg < 0:
		dmg = rnd(L) + 5
	var te := act_elem(act.get("x7db", [0, 0]))
	var res = _res(tgt)
	if res != null and te[0] != null and te[1]:
		dmg = s16(cdiv(dmg * elem_mod(te[0], te[1], res), 100))
	if dmg <= 1:
		dmg = rnd(L) + 5
	return dmg


## 我方 cmd 0xd (0x4596a7): 同仙术基式, 无属性, 9999 封顶 (0x45972b)。
static func party_cmd_d(att, tgt, act: Dictionary) -> int:
	var L: int = att.level
	var dmg := s16(rnd(L) + 5 + _pow(act) + L + _st(att, "matk") - (int(tgt.level) + _st(tgt, "mdef")))
	if dmg < 0:
		dmg = rnd(L) + 5
	return mini(dmg, 9999)


## 敌普通攻击 0x45b79a: 攻 + rnd(EL)+5 + EL − (0x452650 防 + |EL−守L|); > 0 时 防御 /2 (0x45be50)、装备 x41a==70 /3 (0x461f20); ≤ 1 → rnd(EL)+5
## 苍之涛敌方普攻是 base×(1+(E+随机)/100) ± 等级。
static func enemy_normal(att, tgt, def_override = null) -> int:
	var EL: int = att.level
	var de: int = (int(def_override) if def_override != null else def_eff(tgt)) & 0xFFFF
	var dmg := _st(att, "atk") + rnd(EL) + 5 + EL - (de + (absi(EL - int(tgt.level)) & 0xFFFF))
	if dmg > 0:
		if tgt.defending:
			dmg = cdiv(dmg, 2)
		if _b(tgt, "sw_eq70"):
			dmg = cdiv(dmg, 3)
	if dmg <= 1:
		dmg = rnd(EL) + 5
	return mini(dmg, 9999)


## 敌物理技 sub 300 (0x45ace3): s16(s16(攻 + 威力 + rnd(EL)+5) − (防 + 2|EL−守L|)); 吸取 (flags & 8) 时不低于吸取量 (0x45ad75);
## 防御 /2 → ≤1 → rnd → 装备 x41a==70 /3; flags & 0x40 不封顶 9999。原版吸取量读 word (s16), Python 未截, 这里按 asm 截。
static func enemy_300(att, tgt, act: Dictionary, drain = null) -> int:
	var EL: int = att.level
	var r := rnd(EL) + 5
	var ld := (absi(EL - int(tgt.level)) * 2) & 0xFFFF
	var dmg := s16(s16(_st(att, "atk") + _pow(act) + r) - (_st(tgt, "def") + ld))
	if drain != null and dmg < int(drain):
		dmg = s16(int(drain))
	if tgt.defending:
		dmg = cdiv(dmg, 2)
	if dmg <= 1:
		dmg = rnd(EL) + 5
	if _b(tgt, "sw_eq70"):
		dmg = cdiv(dmg, 3)
	return dmg if _ri(act, "flags") & 0x40 else mini(dmg, 9999)


## 敌仙术 sub 303 (0x45a9f0): s16(威力 + EL + 仙攻 − (守L + 仙防)), < 0 → 0; 吸取下限; 属性 × m/100; ≤ 1 → rnd(EL)+5;
## 六合 (守方 flags 0x200, 0x461a80) 减 liuhe_pct%。防御减半 (0x45ab45) 写进出参后被覆盖, 原版无效 —— 照原版不减。
## 0x461a80 内部未展开: 未确认, 按 Python (dmg −= liuhe_pct × dmg / 100, liuhe_pct 由调用方给)。
static func enemy_303(att, tgt, act: Dictionary, drain = null, liuhe_pct: int = 0) -> int:
	var EL: int = att.level
	var dmg := s16(_pow(act) + EL + _st(att, "matk") - (int(tgt.level) + _st(tgt, "mdef")))
	if dmg < 0:
		dmg = 0
	if drain != null and dmg < int(drain):
		dmg = s16(int(drain))
	var te := act_elem(act.get("x7db", [0, 0]))
	var res = _res(tgt)
	if res != null and te[0] != null and te[1]:
		dmg = s16(cdiv(dmg * elem_mod(te[0], te[1], res), 100))
	if dmg <= 1:
		dmg = rnd(EL) + 5
	if _flags(tgt) & 0x200:                                # 六合 0x461a80
		dmg -= cdiv(liuhe_pct * dmg, 100)
	return dmg if _ri(act, "flags") & 0x40 else mini(dmg, 9999)


# ---------------- 数值效果 fx (0x4598bb) ----------------
## swd4_formula.fx_value: 返回 [hp 值, 是否 % 现值攻击]。v > 10000 → (v−10000)% × 上限; v < 0 且我方施放 → (v+10000)% × 现值, 取负, ≤ 0 → 1
## (子类 130 目标现值当 0)。苍之涛 amount() 还有 > 20000 倍数档且以上限为底。纯函数, 不改记录; 就地改记录的版本见 fx_block。
static func fx_value(v: int, mx: int, cur: int, att_party: bool, tgt_sub: int = 0) -> Array:
	if v > 10000:
		return [cdiv((v - 10000) * mx, 100), false]
	if v < 0 and att_party:
		var h := 0 if tgt_sub == 130 else cdiv((v + 10000) * cur, 100)
		h = -h
		return [1 if h <= 0 else h, true]
	return [v, false]


static func fx_mpsp(v: int, mx: int) -> int:
	return cdiv((v - 10000) * mx, 100) if v > 10000 else v


## 0x4598bb..0x459e61 (指令 2/3/4/6/9 且动作 flags 无 8): 数值效果, 就地改动作记录。
## fx_hp > 10000: 先把记录 fx_hp 减 10000 (word, 0x4598fc 写回 unit+0xffc 的动作副本), 再 × 目标 hp 上限 / 100 ——
## 同一个动作记录连打多个目标时, 第二个目标读到的是已经减过的值 (例: 10050 → 第一个目标 50% 上限, 第二个目标平值 50)。
## fx_mp / fx_sp 同样 (0x459c9b / 0x459d60), 上限分别是 mp_max / sp_max; 它们没有负数分支。
## fx_hp < 0 且攻方是我方: (v+10000)% × 目标现 hp (子类 130 → 0), 取负, ≤ 0 → 1, 然后走独立命中 pct_hp_hit_chance 直接返回 (0 / 1)。
## 动作 flags & 0x40 → hp 取负 (回复) 且状态结果记 2; mp / sp 非 0 → 状态结果记 2。x7dc 非 0 且目标我方 → char+0x4cc += x7dc (上限 100, 含义未展开)。
## 返回 {"ret": -1 继续 / 0 / 1 立即返回, "S": 新的状态结果}; 数值写进 r。
static func fx_block(att, tgt, rec: Dictionary, r: Dictionary, S: int) -> Dictionary:
	var v := s16(_ri(rec, "fx_hp"))
	if v != 0:
		r.hp = v
		if v > 10000:
			rec["fx_hp"] = s16(v - 10000)
			r.hp = cdiv(int(rec.fx_hp) * int(tgt.hp_max), 100)
		elif v < 0 and att.party:
			var h := v + 10000
			if tgt.party:
				h = cdiv(h * int(tgt.hp), 100)
			elif _i(tgt, "sw_sub") == 130:
				h = 0
			else:
				h = cdiv(h * int(tgt.hp), 100)
			h = -h
			if h <= 0:
				h = 1
			r.hp = h
			var p := pct_hp_hit_chance(att.level, tgt.level, _ri(rec, "x7d5", 1))
			if float(rnd(100)) > p:
				r.x18b6 = "+1"
				att.missed_last = true
				return {"ret": 0, "S": S}
			return {"ret": 1, "S": S}
		if _ri(rec, "flags") & 0x40:
			S = 2
			r.hp = -int(r.hp)
	v = s16(_ri(rec, "fx_mp"))
	if v != 0:
		S = 2
		r.mp = v
		if v > 10000:
			rec["fx_mp"] = s16(v - 10000)
			r.mp = s16(cdiv(int(rec.fx_mp) * int(tgt.mp_max), 100))
	v = s16(_ri(rec, "fx_sp"))
	if v != 0:
		S = 2
		r.sp = v
		if v > 10000:
			rec["fx_sp"] = s16(v - 10000)
			r.sp = s16(cdiv(int(rec.fx_sp) * int(tgt.sp_max), 100))
	if _ri(rec, "x7dc") != 0 and tgt.party:
		r.x4cc_add = _ri(rec, "x7dc")
		S = 2
	if S == 2:
		return {"ret": 1, "S": S}
	return {"ret": -1, "S": S}


# ---------------- 吸取 (动作 flags & 8, 0x459042..0x459531) ----------------
## 出参先取动作的 fx_hp / fx_mp / fx_sp; 任一 > 10000 → 「百分比吸取」(只改出参, 不改记录)。随后照常调状态 0x45e400 / 增减益 0x45c9e0。
## 非百分比: hp 不超过攻方现 hp (0x4591b0); 对目标 0x457960(0x232c, mp/sp, 0xf/0x1e), 对攻方 0x457960(0x232d, −hp) / (0x2347, mp) / (0x2348, sp)
##   —— 0x457960 语义未展开, 原样放进 r.drain_tgt / r.drain_att; 出参 mp/sp 清 0, hp 留作后面伤害的「吸取下限」(敌 300/303), 继续往下结算。
## 百分比: hp/mp/sp = 目标现值 × 值 / 100 (值 ≤ 10000 的那项也当百分比用, 照原版), 攻方同上 0x457960; 出参 mp/sp 取负, 直接返回 1。
## 苍之涛没有吸取指令。返回 {"ret": -1 继续 / 0 / 1, "S", "B", "drain": 吸取下限}
static func drain_block(att, tgt, rec: Dictionary, r: Dictionary) -> Dictionary:
	if _flags(tgt) & 0x40:                                   # 0x460ce0(0x40)
		return {"ret": 0}
	var hp := s16(_ri(rec, "fx_hp"))
	var mp := s16(_ri(rec, "fx_mp"))
	var sp := s16(_ri(rec, "fx_sp"))
	var pct := false
	if hp > 10000:
		pct = true
		hp -= 10000
	if mp > 10000:
		pct = true
		mp = s16(mp - 10000)
	if sp > 10000:
		pct = true
		sp = s16(sp - 10000)
	var S := apply_status(att, tgt, rec, r)
	var B := apply_buffs(att, tgt, rec, r)
	if not pct:
		if hp > int(att.hp):
			hp = int(att.hp)
		r.drain_tgt = {}
		if mp != 0:
			r.drain_tgt["mp"] = mp
		if sp != 0:
			r.drain_tgt["sp"] = sp
		r.drain_att = {}
		if hp != 0:
			r.drain_att["hp"] = -hp
		if mp != 0:
			r.drain_att["mp"] = mp
		if sp != 0:
			r.drain_att["sp"] = sp
		r.hp = hp
		r.mp = 0
		r.sp = 0
		return {"ret": -1, "S": S, "B": B, "drain": hp}
	hp = cdiv(int(tgt.hp) * hp, 100)
	mp = s16(cdiv(int(tgt.mp) * mp, 100))
	sp = s16(cdiv(int(tgt.sp) * sp, 100))
	r.drain_att = {}
	if hp != 0:
		r.drain_att["hp"] = -hp
	if mp != 0:
		r.drain_att["mp"] = mp
	if sp != 0:
		r.drain_att["sp"] = sp
	r.hp = hp
	r.mp = -mp
	r.sp = -sp
	return {"ret": 1, "S": S, "B": B}


# ---------------- 状态 (0x45e400) ----------------
## 高位状态 (status_id << 16) 直接改目标属性 (0x45ecf3..): 位 → [同时清除的其它位, {属性: 百分比}]; 属性改动由调用方按此表做 (x552 = char+0x552, 含义未确认)
const EMOTION := {
	0x10000: [0xE0000, {"hit": 20}],                                       # 亢奋 (ATB 速度另 ×1.2, 见 status_tick)
	0x20000: [0xD0000, {"atk": 160, "hit": 160, "x552": 160, "def": 20}],  # 暴怒
	0x40000: [0xB0000, {"hit": 50, "matk": 50, "mdef": 50}],               # 悲伤 (存在时本次结算不再挂任何状态, 0x45ec0e)
	0x80000: [0x70000, {"atk": 200, "hit": 80, "x552": 200, "def": 200}],  # 疯狂
}


## 0x45e6a5: 易中度 0 → 免疫 (null); rnd(100) > 值 → 抵抗 (false)
static func status_lands(susceptibility: int):
	if susceptibility == 0:
		return null
	return not (rnd(100) > susceptibility)


## 0x45f720: 节点计时每帧 += 速度 (亢奋 ×1.2), 满 1000 → 剩余回合 −1。苍之涛是 速度/10。
static func status_tick(speed: int, emotion_kangfen: bool = false) -> int:
	return cdiv(speed * 120, 100) if emotion_kangfen else speed


static func _clear_bits(u, mask: int) -> void:
	for i in 32:
		if mask & (1 << i):
			u.sw_clear(1 << i)


## 状态施加 0x45e400 (this = 目标 T, 参数 = 动作记录)。返回 −1 无效 / 0 抵抗 / 1 施加 / 2 特殊 (替身 / 解除)。
## 低位掩码 = rec+0xf8 (x7d7 | x7d8<<4), 高位 = status_id (rec+0xe4) 逐位 << 16。
##  1. 掩码和 status_id 都为 0 → 0; 目标子类 130 且动作 x7d2_f7 ∈ {2,3} → −1
##  2. 掩码 & 0x40 且目标未死 (unit+0x1878): 目标 flags 已有 0x20 → 2; 否则 flags |= 0x40 (替身) → 2  (死了就往下走)
##  3. 动作 flags & 0x40 = 解除: 清掉掩码各位和 status_id<<16 各位; 掩码含 0x10 且目标已死 → 复活 (r.revive, 原版另清一串字段) → 2
##  4. 目标 x4b0[0] (unit+0x18ae) 为 0 → −1; rnd(100) > 它 → 0
##  5. 掩码含 0x10 (死亡): r.death_hp = 目标现 hp (unit+0x17cc, 0x457960(0x232c)) → 1, 其它位不再处理
##  6. 循环: 每轮取掩码最低一位 (取出即清) 和 status_id 最低一位; 都没有 → 1。
##     ※ 原版低位扫描的探针 [ebp−0x1c4] 只在函数开头置 1, 每轮高位扫描后留下的是高位找到的位 (没找到则移出成 0),
##       下一轮低位从那里接着扫 —— 所以第二轮起可能漏掉更低的位, 甚至扫不到任何低位。照原版实现。
##     低位: 已有同位且不是 8 → 先清掉再挂 (刷新); 跳转表 0x45f359: 1/2/4/0x20 普通节点, 8 → 清增减益 0x100 并挂「全属性 −80%」增减益节点
##       (atk def hit spd matk mdef mhit 各 −80%, 不建状态节点), 其它位 (0x80 等) 普通节点。
##     然后目标有 0x40000 (悲伤) → 立即返回 1 (本轮高位和之后各轮都不处理)。
##     高位: 已有同位 → 先清; 0x10000/0x20000/0x40000/0x80000 清掉另外三位并按 EMOTION 改属性 (r.emotion), 然后挂节点。
##  节点的回合数: 节点 +0x160 / +0x162 两个 word 都填 x7d5[2] (rec+0xf0), 像「剩余 / 总回合」—— 未确认, 按此传给 sw_add。
## 苍之涛 0x4397e5 是互斥表 + 同一时间一种状态; 黑龙低位之间没有互斥, 只有高位四种情绪互斥。
static func apply_status(att, tgt, rec: Dictionary, r: Dictionary) -> int:
	var mask := _status_mask(rec)
	var sid := _ri(rec, "status_id") & 0xFF
	if mask == 0 and sid == 0:
		return 0
	var f7 := _ri(rec, "x7d2_f7")
	if _i(tgt, "sw_sub") == 130 and (f7 == 2 or f7 == 3):
		return -1
	var dead := _b(tgt, "dead")
	if mask & 0x40 and not dead:
		if not (_flags(tgt) & 0x20):
			tgt.set("sw_flags", _flags(tgt) | 0x40)
			r.decoy = true
		return 2
	if _ri(rec, "flags") & 0x40:
		_clear_bits(tgt, mask)
		_clear_bits(tgt, sid << 16)
		if mask & 0x10 and dead:
			r.revive = true
		return 2
	var susc := _x4b0(tgt, 0)
	if susc == 0:
		return -1
	if rnd(100) > susc:
		return 0
	if mask & 0x10:
		r.death_hp = int(tgt.hp)
		return 1
	var turns := _ri(rec, "x7d5", 2)
	var probe := 1                                        # [ebp−0x1c4], 0x45e433
	while true:
		var lo := 0
		var hi := 0
		for _k in 32:                                     # 0x45e7c8
			if mask & probe:
				mask &= ~probe
				lo = probe
				break
			probe = (probe << 1) & 0xFFFFFFFF
		probe = 1                                         # 0x45e816
		for _k in 32:
			if sid & probe:
				sid &= ~probe
				hi = probe
				break
			probe = (probe << 1) & 0xFFFFFFFF
		if lo == 0 and hi == 0:
			return 1
		var node := lo                                    # [ebp−0x64]
		if lo != 0 and tgt.sw_has(lo) and lo != 8:
			tgt.sw_clear(lo)
		if lo == 8:                                       # 跳转表 case 3 (0x45e9e5)
			_buff_clear(tgt, 0x100, r)
			var n := {"flag": 0x100, "turns": turns}
			for k in ["atk", "def", "hit", "spd", "matk", "mdef", "mhit"]:
				n[k] = cdiv(-(_st(tgt, k) * 80), 100)
			_buff_add(tgt, n, r)
			node = 0
		if node != 0:
			tgt.sw_add(node, turns)
			r.status_added.append(node)
		if tgt.sw_has(0x40000):
			return 1
		var hb := hi << 16
		if hb != 0 and tgt.sw_has(hb):
			tgt.sw_clear(hb)
		if EMOTION.has(hb):
			_clear_bits(tgt, int(EMOTION[hb][0]))
			r.emotion = {"bit": hb, "mul": EMOTION[hb][1]}
		if hb != 0:
			tgt.sw_add(hb, turns)
			r.status_added.append(hb)
	return 1


# ---------------- 增减益 (0x45c9e0) ----------------
## swd4_formula.buff_amount: > 10000 → (v−10000)% × 目标自身当前值; < −10000 → (v+10000)%; 其余平值。苍之涛以基础值为底, 还有 > 20000 档。
static func buff_amount(v: int, base: int) -> int:
	if v > 10000:
		return cdiv((v - 10000) * base, 100)
	if v < -10000:
		return cdiv((v + 10000) * base, 100)
	return v


## 各属性块: [记录字段, 目标属性, 提高标志, 降低标志, 标志写在哪 ("pct" 只在百分比分支写 / "sign" 按正负写), 百分比时是否清掉旧标志, 降低文字, 提高文字]
## 地址: atk 0x45cbac def 0x45ce72 hit 0x45d155 spd 0x45d340 (速度 = unit+0x17f0, 字段 i32 但按 word 读) matk 0x45d601 mdef 0x45d8da mhit 0x45dbbc
const BUFF_BLOCKS := [
	["fx_atk", "atk", 0x10000000, 0x100000, "pct", true, "降低攻击力", "提高攻击力"],
	["fx_def", "def", 0x20000000, 0x200000, "sign", true, "降低防御力", "提高防御力"],
	["x7d9_4", "hit", 0x40000000, 0x400000, "sign", false, "降低命中率", "提高命中率"],
	["fx_spd", "spd", 0x80000000, 0x800000, "sign", true, "降低速度", "提高速度"],
	["fx_matk", "matk", 0x1000000, 0x10000, "sign", true, "降低仙术攻击力", "提高仙术攻击力"],
	["fx_mdef", "mdef", 0x2000000, 0x20000, "sign", true, "降低仙术防御力", "提高仙术防御力"],
	["x7da_3", "mhit", 0x4000000, 0x40000, "sign", false, "降低仙术命中率", "提高仙术命中率"],
]


const BUFF_POP := {"atk": 0, "def": 2, "spd": 4, "matk": 6, "mdef": 8}


static func _buff_pop(r: Dictionary, action: int) -> void:
	if not r.has("buff_pops"):
		r.buff_pops = []
	r.buff_pops.append(action)


static func _buff_has(u, flag: int) -> bool:
	return u.has_method("sw_buff_has") and bool(u.sw_buff_has(flag))


static func _buff_clear(u, flag: int, r: Dictionary) -> void:
	r.buffs.append({"op": "clear", "flag": flag})
	if u.has_method("sw_buff_clear"):
		u.sw_buff_clear(flag)


static func _buff_add(u, node: Dictionary, r: Dictionary) -> void:
	var n := node.duplicate()
	n["op"] = "add"
	r.buffs.append(n)
	if u.has_method("sw_buff_add"):
		u.sw_buff_add(node)


## 增减益 0x45c9e0 (this = 目标 T)。返回 −1 无效 / 0 无 / −2 被抵抗 / 1 最后一块是增益 / 2 最后一块是减益 / 5 属性块被 flags&0x80 拒绝。
##  1. 目标子类 130 且 x7d2_f7 ∈ {2,3} → −1; 动作 sub 不在 300..305 且不是 201 → 0
##  2. 抵抗 (resist): x7d2_f6 == 1 → 目标非我方时 rnd(100) > 目标 x4b0[1] 即抵抗; 否则 目标 x4b0[1] == 0 → −1, 动作 x4b0[1] != 100 时 rnd(100) > 目标 x4b0[1] 即抵抗
##  3. 逐块 (BUFF_BLOCKS): v = 记录值 (s16); 量 = buff_amount(v, 目标当前属性);
##     v > 10000: 取消抵抗; 清掉同向旧标志 + 有反向则清反向 (clear 列为 true 的块)。v < −10000: 清同向; 有反向且未被抵抗则清反向。
##     v < 0: 目标 flags 有 0x40 (0x460ce0) → 立即返回 2; 结果记 2 (减益)。节点: 减益只在未被抵抗时挂, 增益总是挂 (0x45ce28)。
##     标志: atk 块只在百分比分支写 (平值攻击增减益的节点标志为 0), 其它块按正负写 —— 照原版。
##  4. 属性块 x7db[0] / x7db[1]: f6 == 1 → 目标非我方立即返回 0, 否则挂附魔节点 (标志 1/2, 威力 = x7d6), 结果记 1;
##     f6 != 1 → 动作 flags & 0x80 立即返回 5, 否则挂抗性节点 (标志 4/8, 不改结果)。都只在未被抵抗时挂。
##     同时目标 unit+0x181a = 1 (第一项再 |0x8000)、unit+0x1818 = 0xff —— 含义未展开, 放进 r.x181a / r.x1818。
##  节点回合数同状态: x7d5[2] (未确认)。苍之涛 0x434b2b: 一次判定 rand(100) ≤ buff_rate, 以基础值为底。
static func apply_buffs(att, tgt, rec: Dictionary, r: Dictionary) -> int:
	var f7 := _ri(rec, "x7d2_f7")
	if _i(tgt, "sw_sub") == 130 and (f7 == 2 or f7 == 3):
		return -1
	var sub := _ri(rec, "sub")
	if not ((sub >= 300 and sub <= 305) or sub == 201):
		return 0
	var turns := _ri(rec, "x7d5", 2)
	var f6 := _ri(rec, "x7d2_f6")
	var resist := false
	if f6 == 1:
		if not tgt.party:
			if rnd(100) > _x4b0(tgt, 1):
				resist = true
	else:
		if _x4b0(tgt, 1) == 0:
			return -1
		if _ri(rec, "x4b0", 1) != 100:
			if rnd(100) > _x4b0(tgt, 1):
				resist = true
	var code := 0
	for blk in BUFF_BLOCKS:
		var v := s16(_ri(rec, blk[0]))
		if v == 0:
			continue
		code = 1
		var flag := 0
		var amt := v
		if v > 10000:
			resist = false
			if blk[4] == "pct":
				flag |= int(blk[2])
			if blk[5]:
				_buff_clear(tgt, blk[2], r)
				if _buff_has(tgt, blk[3]):
					_buff_clear(tgt, blk[3], r)
			amt = cdiv((v - 10000) * _st(tgt, blk[1]), 100)
		if v < -10000:
			if blk[4] == "pct":
				flag |= int(blk[3])
			if blk[5]:
				_buff_clear(tgt, blk[3], r)
				if _buff_has(tgt, blk[2]) and not resist:
					_buff_clear(tgt, blk[2], r)
			amt = cdiv((v + 10000) * _st(tgt, blk[1]), 100)
		# 未被抵抗 ([ebp−0x1f8] == 0) 时 0x457dc0(0x23b6, 动作, 推迟) 在目标头上飘图标 ACT 9142 (攻 0/1, 防 2/3, 速 4/5, 仙攻 6/7, 仙防 8/9;
		# 偶数 = 提高, 奇数 = 降低), 推迟帧数从 0 起每个 +20 (0x45cdb8); 命中 / 仙命中两块不飘 —— 结果放 r.buff_pops。
		# 文字 (「提高攻擊力」等) 只拷进节点 (0x45ce22 → 节点 +0x169), 不当提示显示
		var pk: int = BUFF_POP.get(blk[1], -1)
		if v < 0:
			if _flags(tgt) & 0x40:
				return 2
			if blk[4] == "sign":
				flag |= int(blk[3])
			code = 2
			if not resist and pk >= 0:
				_buff_pop(r, pk + 1)
			r.text = blk[6]
		else:
			if blk[4] == "sign":
				flag |= int(blk[2])
			if not resist and pk >= 0:
				_buff_pop(r, pk)
			r.text = blk[7]
		var node := {"flag": flag, "turns": turns}
		node[blk[1]] = amt
		if code != 2 or not resist:
			_buff_add(tgt, node, r)
	for i in 2:
		var ev := s16(_ri(rec, "x7db", i))
		if ev == 0:
			continue
		var node := {"elem_type": i, "elem_val": ev & 0xFF, "turns": turns}
		if f6 == 1:
			if not tgt.party:
				return 0
			code = 1
			node["flag"] = 1 << i
			node["pow"] = _pow(rec)
		else:
			if _ri(rec, "flags") & 0x80:
				return 5
			node["flag"] = 4 << i
		r.x181a = 0x8001 if i == 0 else 1
		r.x1818 = 0xff
		if not resist:
			_buff_add(tgt, node, r)
	if code == 0:
		return 0
	if resist:
		return -2
	return code


# ---------------- 祭符 ----------------
## 祭坛状态 (全局): lv = [0x969898] 层数, attr = [0x969899] 属性, side = [0x96989a] 最后放的一方,
## x89b / x89c = [0x96989b] / [0x96989c], x8a0 / x8a4 / x8a8 = [0x9698a0] / [0x9698a4] / [0x9698a8], slots = [0x969890] word×3
static func new_altar() -> Dictionary:
	return {"lv": 0, "attr": 0, "side": 0, "x89b": 0, "x89c": 0, "x8a0": 0, "x8a4": 0, "x8a8": 0, "slots": [0, 0, 0]}


## 能否施展 / 放置 0x477950 (rec = 所选技能 / 道具): 返回 {"ok": bool, "text": 提示}
##  flags & 0x80 (需要祭符) 且 talisman (属性 rec+0xea, 等级 rec+0xeb) 任一非 0:
##    祭坛层数和属性都为 0 → 「没有祭符无法施展!!」; 属性不同 → 「祭符属性不对无法施展!!」; 层数 < 需要等级 → 「祭符等级不够无法施展!!」
##  flags & 1 (放祭符) 且属性 == 祭坛属性 且层数 ≥ 3 → 「祭符等级已到上限了!!」
## (失败时原版另播音效 0x135 并 0x48cf50。) 苍之涛没有祭符。
static func talisman_check(rec: Dictionary, altar: Dictionary) -> Dictionary:
	var fl := _ri(rec, "flags")
	var ta := _ri(rec, "talisman", 0)
	var tl := _ri(rec, "talisman", 1)
	if fl & 0x80 and (ta != 0 or tl != 0):
		if int(altar.attr) == 0 and int(altar.lv) == 0:
			return {"ok": false, "text": "没有祭符无法施展!!"}
		if ta != int(altar.attr):
			return {"ok": false, "text": "祭符属性不对无法施展!!"}
		if int(altar.lv) < tl:
			return {"ok": false, "text": "祭符等级不够无法施展!!"}
	if fl & 1 and ta == int(altar.attr) and int(altar.lv) >= 3:
		return {"ok": false, "text": "祭符等级已到上限了!!"}
	return {"ok": true, "text": ""}


## 放置祭符 0x4783d0(side = unit+0x183a, attr = rec+0xea, amt = rec+0xeb), 由结算 0x459771 (动作 flags & 1) 调用, 结算结果 3。
## 逐条照 asm 改祭坛状态 (所有加法都是 byte):
##  x8a0 = 0, x8a4 = 1, x89b = x89c = 0; 祭坛属性 != attr 且层数 != 0 → x8a0 = 1; x8a8 = 0
##  attr == 0: 层数 +1, x8a8 = 1, side = side
##  side != 祭坛 side: 属性相同 → 层数 += amt, side = side;
##     属性不同且 amt > 层数 → x89b = amt − 层数, x89c = attr, x8a0 = 1, side = side, 「整排重写」; 然后 (x89b == 0 → x89c = 0) 层数 += amt
##     属性不同且 amt ≤ 层数 → x8a0 = 1, x89b = 层数 − amt, x89c = 祭坛属性; 然后同上 层数 += amt
##     (这两支不改祭坛属性 [0x969899] —— 照原版)
##  side == 祭坛 side: 层数 ≥ 3 且 x8a0 == 0 → x8a4 = 0, 不改 (直接返回); 否则 side = side,
##     属性相同 → 层数 += amt; 不同 → 层数 += amt, x89b = amt, x89c = attr; 然后祭坛属性 = attr
##  最后 层数、x89b 各封顶 3; 整排重写 → slots[0..层数) = attr, 否则 slots[层数−1] = attr。
## x89b / x89c / x8a0 / x8a4 / x8a8 的消费方 (祭符动画 / 抵消) 未逆向, 最终祭坛状态可能还会被它们改 —— 未确认。
static func talisman_place(altar: Dictionary, side: int, attr: int, amt: int) -> void:
	attr &= 0xFF
	amt &= 0xFF
	altar.x8a0 = 0
	altar.x8a4 = 1
	altar.x89b = 0
	altar.x89c = 0
	if int(altar.attr) != attr and int(altar.lv) != 0:
		altar.x8a0 = 1
	altar.x8a8 = 0
	var rewrite := false
	if attr == 0:
		altar.lv = (int(altar.lv) + 1) & 0xFF
		altar.x8a8 = 1
		altar.side = side & 0xFF
	elif (side & 0xFFFF) != int(altar.side):
		if int(altar.attr) == attr:
			altar.lv = (int(altar.lv) + amt) & 0xFF
			altar.attr = attr
			altar.side = side & 0xFF
		else:
			if amt > int(altar.lv):
				altar.x89b = (amt - int(altar.lv)) & 0xFF
				altar.x89c = attr
				altar.x8a0 = 1
				altar.side = side & 0xFF
				rewrite = true
			else:
				altar.x8a0 = 1
				altar.x89b = (int(altar.lv) - amt) & 0xFF
				altar.x89c = int(altar.attr)
			if int(altar.x89b) == 0:
				altar.x89c = 0
			altar.lv = (int(altar.lv) + amt) & 0xFF
	else:
		if int(altar.lv) >= 3 and int(altar.x8a0) == 0:
			altar.x8a4 = 0
			return
		altar.side = side & 0xFF
		if int(altar.attr) == attr:
			altar.lv = (int(altar.lv) + amt) & 0xFF
		else:
			altar.lv = (int(altar.lv) + amt) & 0xFF
			altar.x89b = amt
			altar.x89c = attr
		altar.attr = attr
	if int(altar.lv) > 3:
		altar.lv = 3
	if int(altar.x89b) > 3:
		altar.x89b = 3
	if rewrite:
		for i in int(altar.lv):
			altar.slots[i] = attr
	elif int(altar.lv) >= 1:
		altar.slots[int(altar.lv) - 1] = attr
	# lv == 0 时原版写 [0x96988e] (数组前一格), 这里忽略


## 隐身 0x461820(this = 守方): unit+0x17a4 & 0x80 → r = rand(100); r ≤ 守方 +0x17bc × 8 → 落空。只在敌人打我方的技能 (0x45a898) / 普攻 (0x45b62f) 处调用
static func stealth_dodge(tgt) -> bool:
	if _b(tgt, "sw_x461820"):   # 旧测试钩子
		return true
	if not (_flags(tgt) & 0x80):
		return false
	return rnd(100) <= _i(tgt, "sw_fabao_lv") * 8


## 完璧 0x461880(this = 守方, &伤害): 守方 unit+0x17a4 & 0x100 且金钱 [0xc0f208] (ctx.money) ≠ 0 时: cost = trunc(伤害 / 守方 +0x17bc) × 2;
## 金钱 > cost → 扣 cost, 返回 true (不受伤); 否则金钱清 0, 返回 false (照常受伤)。扣的钱放 r.money_spent (调用方从 State.money 扣)。
## 只在敌人武术 sub 300 (0x45ae15) 和敌人普攻 (0x45b895) 调用。+0x17bc == 0 时原版除零 —— 这里当不生效 (未确认)
static func wanbi(tgt, r: Dictionary, ctx: Dictionary) -> bool:
	if not (_flags(tgt) & 0x100):
		return false
	var money := int(ctx.get("money", 0))
	if money == 0:
		return false
	var lv := _i(tgt, "sw_fabao_lv")
	if lv == 0:
		return false
	var cost := cdiv(int(r.hp), lv) * 2
	if money > cost:
		r.money_spent = cost
		return true
	r.money_spent = money
	return false


# ---------------- 结算主入口 (0x458d60) ----------------
static func _done(r: Dictionary, code: int) -> Dictionary:
	r.result = code
	r.miss = code == 0
	return r


# ---------------- 必杀值 char+0x4cc (0x452330) ----------------
## 结算 0x458d60 里调用 0x452330(this, 模式, 等级, 量) 的地方 (全 EXE 共 9 处, 结算里 7 处), 按原版顺序记进 r.x452330,
## 由调用方 (BattleSwd4.apply_settle) 对 this 单位执行 juji_gain:
##   0x459313 吸取 (非百分比)  this = 目标, 模式 0, 等级 = 攻方 unit+0xe1e, 量 = 吸取的生命 (已按攻方现生命封顶)
##   0x459762 指令 0xd          this = 攻方, 模式 1, 等级 = 目标 unit+0xe1e (0x458d10 拷贝的 +0xae)
##   0x45a376 我方仙术 2/4      this = 攻方, 模式 1, 等级 = 目标
##   0x45a6f9 我方技能 3/9      this = 攻方, 模式 1, 等级 = 目标
##   0x45ae3c 敌物理技 sub 300  this = 目标, 模式 0, 等级 = 攻方, 量 = 伤害 (完璧 0x461880 成立时不调)
##   0x45b5b5 我方普攻          this = 攻方, 模式 1, 等级 = 目标
##   0x45b8bf 敌普攻            this = 目标, 模式 0, 等级 = 攻方, 量 = 伤害 (完璧成立时不调)
## 没有调用的: 敌仙术 sub 303、我方指令 6、落空 / 无效 / 替身 / 百分比吸取 / 数值效果 (x7dc 另在 0x459df3 加)。
## 其余两处: 0x460bef 寄鬼虫 (量 −1, 见 BattleSwd4._do_defend4)、0x46473c 调试热键 (全员 +100, 不做)。
static func _x452330(r: Dictionary, who: String, mode: int, lv: int, amt: int) -> void:
	if not r.has("x452330"):
		r["x452330"] = []
	r.x452330.append({"who": who, "mode": mode, "lv": lv, "amt": amt})


## 0x452330 的增量 (调用方先查: 敌方 0x457870 / 客串 0x4578d0 / 机关屋 +0x1880 直接返回; 量 == −1 → 直接 += 等级参数, 封顶 100;
## 现值 ≥ 100 → 置 100 返回)。own_lv = 记录 +0x55a, hp_max = 记录 +0x4e4。
## 模式 0 (被打): d = hp_max / 100 (≤ 0 → 1); 量 < d → 加 d (原版如此, 小伤害反而按 1% 上限算);
##   否则 p = 量 / d, 差 = s16(lv − own_lv): 差 < 0 → 加 p; 0..5 → p / (hp_max·4/100); 6..10 → p / (hp_max·5/100);
##   ≥ 11 → p / (hp_max·6/100) (除数为 0 时原版除零崩溃, 这里当 1)。
## 模式 1 (出手): lv < own_lv → 2; 差 0..5 → 3、6..10 → 4、11..15 → 5、16..20 → 6、> 20 → 10。
## 结果 ≤ 0 → 1。
static func juji_gain(mode: int, lv: int, amt: int, own_lv: int, hp_max: int) -> int:
	var g := 0
	if mode == 0:
		var d := hp_max / 100
		if d <= 0:
			d = 1
		g = d
		if amt >= d:
			var p := cdiv(amt, d)
			var diff := s16((lv - own_lv) & 0xFFFF)
			if diff < 0:
				g = p
			else:
				var k := 4 if diff <= 5 else (5 if diff <= 10 else 6)
				g = cdiv(p, maxi(cdiv(hp_max * k, 100), 1))
	else:
		if lv < own_lv:
			g = 2
		else:
			var diff2 := s16((lv - own_lv) & 0xFFFF)
			if diff2 <= 5:
				g = 3
			elif diff2 <= 10:
				g = 4
			elif diff2 <= 15:
				g = 5
			elif diff2 <= 20:
				g = 6
			else:
				g = 10
	return g if g > 0 else 1


## 击退 (0x460790: 目标 +0x1816 = 值, word): 动作记录 +0x28 (x3e9, 0x451ab0 / 0x45bec0 用 0x404f60 从 ObjData 重新读的原值, 不是 0x405ef0 改过的) 非 0
## 且攻方不是客串 (0x4578d0) 时 r.knock = x3e9。消耗: 每拍 0x454070 (行动条 > 0 时两者各减 max(1, 击退/10)) + 0x4526f0 (先用速度抵消, 抵完才涨)
static func _knock(att, rec: Dictionary, r: Dictionary, cmd_ok: bool) -> void:
	var k := s16(_ri(rec, "x3e9") & 0xFFFF)
	if cmd_ok and k != 0 and not _b(att, "guest"):
		r.knock = k


## 失手计数 unit+0x18b6 (0x45a7bf / 0x45b5c2): 伤害 ≤ 目标 hp 上限/100 → +1, 否则清 0
static func _streak(tgt, r: Dictionary) -> void:
	r.x18b6 = "+1" if int(r.hp) <= s16(cdiv(int(tgt.hp_max), 100)) else "0"


## 结算一次 0x458d60 (this = 攻方, 参数 = 目标, 出参 hp / mp / sp)。返回 (格式对齐苍之涛 settle):
##   result: 0 落空 / 1 命中 / 3 不显示 / 4 / 5 无效; hp: 正 = 伤害, 负 = 回复 (动作 flags & 0x40); mp / sp: 原版出参原值 (正负含义由 0x452330 之后决定, 未确认)
##   miss, text, 以及: status (0x45e400 结果), buff (0x45c9e0 结果), buffs (增减益节点操作), status_added, emotion, decoy, revive, death_hp,
##   drain_att / drain_tgt (0x457960 参数), x4cc_add, x18b6 ("+1" / "0" / ""), x181a / x1818, rage_used, talisman_place, knock (击退值, _knock)
## cmd = 攻方 unit+0x1834 指令号。ctx (都可选):
##   rage_strike (全局 [0x94d760]), charge (unit+0x17bc, cmd 0x19), weapon_elem [类型, 值, 威力] (攻方 0x45f4d0 附魔节点), liuhe_pct (0x461a80)
##   att_rec (敌普攻时状态用攻方自己的 ObjData, 0x45b779 传 unit+0xd70; 默认 = rec), altar (祭坛状态, 给了就就地放置)
##   att_x183a (默认 我方 1 / 敌方 0), x1836 / x17ac / x180c / x1810 / x1812 (攻方 0x458f8f 分支用的原始字段)
##   tgt_x4578d0 / tgt_x458d10_sub / tgt_x4dc (目标为我方时 0x458e35.. 过滤用的原始值), x461880 (0x461880 返回 1)
## 苍之涛 settle 是 (命中结果, 暴击) 先由外面算好再结算; 黑龙命中 / 状态 / 增减益都在这个函数里, 顺序照原版 (随机数消耗顺序一致)。
## 0x458e1f..0x458f21: 动作 x7d2_f7 (rec+0x10a7) 的目标类型过滤, true → 结算结果 5 (无效)。
## 目标我方 (0x4578a0): 客串 (0x4578d0) 且 ObjData 子类 (0x458d10 → +0xac) == 118 时 f7 ∈ {1, 2} 无效; 然后 (客串与否都走) 队员记录
## (unit+0xd6c, 0x458d40) +0x4dc == 4 时 f7 ∈ {1, 3} 无效 —— +0x4dc 只在 0x49e86a 写: 三个队员槽依次填 [1, 2, 4] (0x49e69a..0x49e6ac,
## 即 ObjData 队员号), 所以 4 = 疾鹏 (例: 浸沐春风 / 九龙化伤术 / 风砂甘霖术 f7 = 1 对疾鹏无效, 道具 f7 = 0 都有效)。
## 目标敌方: 子类 130 时 f7 ∈ {2, 3}、子类 118 时 f7 ∈ {1, 3} 无效。ctx 的 tgt_* 由调用方按目标单位填 (BattleSwd4._tgt_ctx)
static func f7_invalid(rec: Dictionary, tgt, ctx: Dictionary = {}) -> bool:
	var f7 := _ri(rec, "x7d2_f7")
	if f7 == 0:
		return false
	if tgt.party:
		if ctx.get("tgt_x4578d0", false) and int(ctx.get("tgt_x458d10_sub", -1)) == 118 and (f7 == 2 or f7 == 1):
			return true
		if int(ctx.get("tgt_x4dc", 0)) == 4 and (f7 == 3 or f7 == 1):
			return true
		return false
	var sb := _i(tgt, "sw_sub")
	if sb == 130 and (f7 == 2 or f7 == 3):
		return true
	if sb == 118 and (f7 == 3 or f7 == 1):
		return true
	return false


static func resolve(att, tgt, rec: Dictionary, cmd: int, ctx: Dictionary = {}) -> Dictionary:
	var r := {"result": 1, "hp": 0, "mp": 0, "sp": 0, "miss": false, "text": "", "status": 0, "buff": 0,
		"buffs": [], "status_added": [], "x18b6": ""}
	var flags := _ri(rec, "flags")
	var pw := _pow(rec)
	# 0x458e1f: 动作 x7d2_f7 的目标类型过滤 → 5
	if f7_invalid(rec, tgt, ctx):
		return _done(r, 5)
	# 0x458f68: 目标 0x460ea0 & 1 → 4
	if _i(tgt, "sw_x460ea0") & 1:
		r.hp = 0
		return _done(r, 4)
	# 0x458f8f: 攻方 unit+0x1836 == 5 (含义未展开)
	if int(ctx.get("x1836", 0)) == 5:
		if int(ctx.get("x17ac", 0)) & 2:
			r.hp = int(ctx.get("x180c", 0))
			r.mp = int(ctx.get("x1810", 0))
			r.sp = int(ctx.get("x1812", 0))
		else:
			r.hp = -5
			r.mp = 3
			r.sp = 3
		return _done(r, 1)
	# 0x45902c: 0x4562c0(1) (未展开) 并清掉目标昏睡 (状态 4)
	tgt.sw_clear(4)
	var S := 0
	var B := 0
	var pct_drain := false          # [ebp−0x264]: 置 1 的路径 (百分比吸取) 已在 drain_block 返回, 这里恒为 false
	if flags & 8:
		var d := drain_block(att, tgt, rec, r)
		if int(d.ret) >= 0:
			return _done(r, int(d.ret))
		S = int(d.S)
		B = int(d.B)                 # 吸取量留在 r.hp, 作为敌 300/303 的吸取下限
		_x452330(r, "tgt", 0, _i(att, "level"), int(d.drain))   # 0x459313
	r.status = S
	r.buff = B
	# 0x459536: cmd 0xd (无状态 / 增减益; 落空不置 1894)
	if cmd == 0xd:
		if not roll_hit("party_cmd_d", att, tgt, false):
			return _done(r, 0)
		r.hp = party_cmd_d(att, tgt, rec)
		_x452330(r, "att", 1, _i(tgt, "level"), int(r.hp))   # 0x459762
		return _done(r, 1)
	# 0x459771: 放置祭符 (0x4783d0) → 3
	if flags & 1:
		var ta := _ri(rec, "talisman", 0)
		var tl := _ri(rec, "talisman", 1)
		var side := int(ctx.get("att_x183a", 1 if att.party else 0))
		r.talisman_place = [side, ta, tl]
		if ctx.has("altar"):
			talisman_place(ctx.altar, side, ta, tl)
		return _done(r, 3)
	if cmd in [4, 2, 3, 9, 6]:
		S = apply_status(att, tgt, rec, r)
		B = apply_buffs(att, tgt, rec, r)
		r.status = S
		r.buff = B
		if not (flags & 8):
			var fx := fx_block(att, tgt, rec, r, S)
			S = int(fx.S)
			r.status = S
			if int(fx.ret) >= 0:
				return _done(r, int(fx.ret))
		# 0x459e66: 按状态 / 增减益结果决定
		var decoy := (_flags(tgt) & 0x40) != 0          # 0x460ce0(0x40)
		if B > 0:
			if B == 2 and decoy:
				return _done(r, 0)
			if B == 1:
				return _done(r, 1)
			if B == 5 and decoy:
				return _done(r, 0)
		else:
			if decoy:
				return _done(r, 0)
			if not (flags & 8) and _status_mask(rec) == 0 and pw == 0:
				if B == -1:
					return _done(r, 5)
				if B == -2:
					return _done(r, 0)
				if not pct_drain:
					return _done(r, 1)
				if B == 0:
					return _done(r, 3)
		# 0x459f4f
		if _status_mask(rec) != 0:
			if S == 0 and (pw == 0 or pw == -10000):
				return _done(r, 0)
			if S == -1 and (pw == 0 or pw == -10000):
				return _done(r, 5)
		if not (flags & 8) and (pw == 0 or pw == -10000):
			return _done(r, 3)
		B = 2 if (S == 1 or B == 2) else 0
		if att.party:
			if cmd == 4 or cmd == 2:
				var p := hit_chance("party_magic", att, tgt)
				if att.missed_last or _flags(att) & 0x20:
					att.missed_last = false
					p = 100.0
				if B != 2 and float(rnd(100)) > p:
					r.x18b6 = "+1"
					att.missed_last = true
					return _done(r, 0)
				r.hp = party_magic(att, tgt, rec)
				_x452330(r, "att", 1, _i(tgt, "level"), int(r.hp))   # 0x45a376
			if cmd == 3 or cmd == 9:
				var p2 := hit_chance("party_skill", att, tgt)
				if att.missed_last or _flags(att) & 0x20:
					att.missed_last = false
					p2 = 100.0
				if B != 2 and float(rnd(100)) > p2:
					r.x18b6 = "+1"
					att.missed_last = true
					return _done(r, 0)
				r.hp = party_skill(att, tgt, rec, ctx.get("weapon_elem"))
				_x452330(r, "att", 1, _i(tgt, "level"), int(r.hp))   # 0x45a6f9
				r.juji_clear = true                       # 0x45a701: 0x461580 聚劲还原 (攻方)
			if cmd == 6:
				r.hp = party_cmd6(att, tgt, rec)
				r.juji_clear = true                       # 0x45a7ba
			_streak(tgt, r)
		else:
			if _flags(tgt) & 0x1000000:                  # 0x45c900 & 0x1000000 免伤
				r.hp = 0
				return _done(r, 3)
			if stealth_dodge(tgt):   # 隐身 0x461820
				return _done(r, 0)
			var sub := _ri(rec, "sub")
			if sub == 303:
				var p3 := hit_chance("enemy_303", att, tgt)
				if att.missed_last:
					att.missed_last = false
				if B != 2 and float(rnd(100)) > p3:
					att.missed_last = true
					return _done(r, 0)
				r.hp = enemy_303(att, tgt, rec, int(r.hp) if flags & 8 else null, int(ctx.get("liuhe_pct", 0)))
			if sub == 300:
				var p4 := hit_chance("enemy_300", att, tgt)
				if att.missed_last:
					att.missed_last = false
				if B != 2 and float(rnd(100)) > p4:
					att.missed_last = true
					return _done(r, 0)
				r.hp = enemy_300(att, tgt, rec, int(r.hp) if flags & 8 else null)
				if ctx.get("x461880", false) or wanbi(tgt, r, ctx):   # 0x45ae15 完璧
					return _done(r, 0)
				_x452330(r, "tgt", 0, _i(att, "level"), int(r.hp))   # 0x45ae3c
		# 0x45ae41..0x45ae89 尾部: 攻方指令 < 15 或 ≥ 50 (法宝 15..49 不算)、动作记录 +0x28 (x3e9) 非 0、攻方不是客串 (0x4578d0 = 攻方 +0x187c)
		# → 0x460790(目标, x3e9): 目标 +0x1816 (击退值) = x3e9 (覆盖, 不累加)。flags & 0x40 以外 9999 封顶
		_knock(att, rec, r, cmd < 15 or cmd >= 50)
		if not (flags & 0x40) and int(r.hp) > 9999:
			r.hp = 9999
		# 0x45aeb3 的百分比吸取分支: [ebp−0x264] 只在 0x459042 置 1 且那里已直接返回, 这里不可达, 不实现
		return _done(r, 1)
	# 0x45b0d9: 普通攻击
	if _flags(tgt) & 0x40:
		return _done(r, 0)
	if _flags(tgt) & 0x1000000:
		r.hp = 0
		return _done(r, 3)
	if att.party:
		var de := def_eff(tgt)                             # 0x45b18c (命中和状态之前取)
		var p5 := hit_chance("party_normal", att, tgt)
		if att.missed_last or _flags(att) & 0x20:
			att.missed_last = false
			p5 = 100.0
		if float(rnd(100)) > p5 and cmd != 0x34:          # cmd 0x34 不会落空
			att.missed_last = true
			r.x18b6 = "+1"
			return _done(r, 0)
		r.status = apply_status(att, tgt, rec, r)
		r.buff = apply_buffs(att, tgt, rec, r)
		var rage: bool = ctx.get("rage_strike", false)
		if rage and not (_flags(att) & 0x20):
			r.rage_used = true                             # 原版清 [0x94d760] 并显示「憤怒一擊!!」
			r.text = "愤怒一击!!"
		r.hp = party_normal(att, tgt, rage, ctx.get("charge") if cmd == 0x19 else null, ctx.get("weapon_elem"), de)
		_x452330(r, "att", 1, _i(tgt, "level"), int(r.hp))   # 0x45b5b5
		r.juji_clear = true                               # 0x45b5bd: 0x461580 聚劲还原
		_streak(tgt, r)
	else:
		if stealth_dodge(tgt):   # 隐身 0x461820
			return _done(r, 0)
		var de2 := def_eff(tgt)                            # 0x45b643
		if not roll_hit("enemy_normal", att, tgt):
			return _done(r, 0)
		r.status = apply_status(att, tgt, ctx.get("att_rec", rec), r)
		r.buff = apply_buffs(att, tgt, rec, r)
		r.hp = enemy_normal(att, tgt, de2)
		if ctx.get("x461880", false) or wanbi(tgt, r, ctx):   # 0x45b895 完璧
			return _done(r, 3)
		_x452330(r, "tgt", 0, _i(att, "level"), int(r.hp))   # 0x45b8bf
	if int(r.hp) > 9999:                                   # 0x45b8c4
		r.hp = 9999
	_knock(att, rec, r, true)                              # 0x45ba46..0x45ba6c (我方 / 敌方普攻都走到这里; 群攻 0x19 在 0x45b34f 把 +0x28 清 0)
	return _done(r, 1)
