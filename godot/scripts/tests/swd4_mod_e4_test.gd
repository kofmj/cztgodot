extends Swd4ModTest
## 黑龙创意工坊 E4 / E5 验收 (Makefile test-swd4-mod-e4): --game=swd4 --mod=../mods/swd4-e4-chars --map=12103 (新游戏)
## 1. 水镜 (队员槽 1 = ObjData 1) 改名「小镜」(人名表 / 队员 / 记录)、5 级开局、属性系数改了 → 数值 = 黑龙开局公式 (0x49e680 / 0x404800) 算出的
## 2. 成长: 升到 6 级 = 升级公式 (0x4045a0) + mod 改的那一行 inc, 习得 5102  3. 开局金钱 5000、物品、在队 = 旗标 1 / 2 (姬良), 疾鹏 (旗标 4) 不在
## 4. 新技能 = 墨家拳复制 (威力 400 / 体力 25, 招式 / 子类照抄), 开局就会  5. 改原版初阳温火威力 200 → 350  6. 姬良 / 疾鹏没改的照原版

const MOD_ID := "kp.swd4-e4-chars"


func _ready() -> void:
	tag = "SWE4"
	_run.call_deferred()


## 按 State 的黑龙公式算开局数值 (同 State._swd4_new_member)
func _expect(coef: Array, lv: int) -> Dictionary:
	var F: Array = coef.map(func(c): return State.f32(int(c) / 10.0))
	var A := State.swd4_base_attrs(F, lv, State.swd4_init_mult(lv))
	var d := State.swd4_derived(A, lv)
	d.F = F
	return d


func _ints(a: Variant) -> Array:
	return (a as Array).map(func(x): return int(x)) if a is Array else []


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	var m1: Dictionary = State.member(1)
	check(field.person_name(1) == "小镜" and str(m1.get("name")) == "小镜" and str(Battle.obj(1).name) == "小镜",
		"水镜改名: 人名表「%s」、队员「%s」、记录「%s」" % [field.person_name(1), str(m1.get("name")), str(Battle.obj(1).name)])
	var ex := _expect([60, 50, 10, 90, 80, 20, 20, 20], 5)
	var keys := ["hp_max", "mp_max", "sp_max", "atk", "def", "hit", "spd", "matk", "mdef", "mhit"]
	check(int(m1.lv) == 5 and keys.all(func(k): return int(m1[k]) == int(ex[k])) and int(m1.hp) == int(m1.hp_max),
		"开局 %d 级, 数值按公式: HP %d/%d 攻 %d/%d 速 %d/%d" % [int(m1.lv), int(m1.hp_max), int(ex.hp_max), int(m1.atk), int(ex.atk), int(m1.spd), int(ex.spd)])
	var orig := _expect([40, 50, 10, 90, 80, 20, 20, 20], 1)
	check(int(m1.hp_max) != int(orig.hp_max), "和原版 1 级水镜不同 (原版 HP %d)" % int(orig.hp_max))
	check(State.money == 5000 and Sw4Bag.total(3001) == 2 and Sw4Bag.total(3201) == 1 and Sw4Bag.total(4155) == 0,
		"开局金钱 %d、草药 %d、奇魄古玉 %d" % [State.money, Sw4Bag.total(3001), Sw4Bag.total(3201)])
	check(State.test_flag(1) and State.test_flag(2) and not State.test_flag(4), "开局在队: 水镜、姬良 (旗标 1 / 2), 疾鹏不在 (旗标 4)")
	var sid: int = Mods.skill_id(MOD_ID, 1)
	var s1: Dictionary = Battle.obj(sid)
	check(str(s1.get("name")) == "墨家拳·改" and int(s1.x7d6) == 400 and _ints(s1.x7d4) == [0, 25, 0] and int(s1.atk_id) == 101 and int(s1.sub) == 300 and int(s1.flags) == 128,
		"新技能 = 墨家拳复制: 威力 400、体力 25、招式 / 子类 / 标志照抄 (%s)" % str([s1.get("name"), s1.get("x7d6"), s1.get("x7d4"), s1.get("atk_id")]))
	check((State.skills.get(1, []) as Array).has(sid) and (State.skills.get(1, []) as Array).has(5101), "水镜开局就会新技能: %s" % str(State.skills.get(1, [])))
	var hx: Dictionary = Mods._orig.get("obj:5304", {})
	check(int(Battle.obj(5304).x7d6) == 350 and int(hx.get("x7d6", 0)) == 200 and str(Battle.obj(5304).name) == "初阳温火" and _ints(Battle.obj(5304).x7d4) == [0, 0, 10],
		"改原版初阳温火: 威力 200 → 350, 其余不变")
	check(int(Battle.obj(5101).x7d6) == 150, "原版墨家拳没被改 (威力 %d)" % int(Battle.obj(5101).x7d6))
	# 升到 6 级: 升级公式 + mod 那一行 inc [10, 20, 0…], 学会 5102
	State.add_exp(1, State.exp_threshold(5, 1) - int(m1.exp))
	var A := State.swd4_base_attrs(ex.F, 6, State.swd4_levelup_mult(6))
	A[0] = int(A[0]) + 10
	A[1] = int(A[1]) + 20
	var e6 := State.swd4_derived(A, 6)
	var ab := Sw4Artifact.bonus(1)
	check(int(m1.lv) == 6 and int(m1.hp_max) == int(e6.hp_max) + int(ab.hp) and int(m1.atk) == int(e6.atk) and (State.skills.get(1, []) as Array).has(5102),
		"升到 6 级: HP %d (期望 %d)、攻 %d (期望 %d)、习得 5102" % [int(m1.hp_max), int(e6.hp_max) + int(ab.hp), int(m1.atk), int(e6.atk)])
	var m2: Dictionary = State.member(2)
	var m4: Dictionary = State.member(4)
	check(int(m2.lv) == 7 and str(m2.name) == "姬良" and str(Battle.obj(2).name) == "姬良" and field.person_name(2) == "姬良", "姬良没改: %d 级「%s」" % [int(m2.lv), str(m2.name)])
	check(int(m4.lv) == 20 and str(m4.name) == "疾鹏" and (State.skills.get(4, []) as Array) == [5003, 5201], "疾鹏没改: %d 级「%s」技能 %s" % [int(m4.lv), str(m4.name), str(State.skills.get(4, []))])
	check(Mods._orig.has("sw4:growth:0") and not Mods._orig.has("sw4:growth:1") and not Mods._orig.has("sw4:growth:2"), "只改了水镜的成长表 (姬良 / 疾鹏的没动)")
	done()
