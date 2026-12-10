extends Node
## 苍之涛 桓远之连招 (0x439c59 / 0x439cd3): 魑魅拳 → 飞奔腿 → 魍魉足 → 阎罗指 → 凝神定心 → 免费放大山现形, 第一次学会。结果 COMBO PASS / FAIL
## Godot --path . res://scripts/tests/combo_dashan_test.tscn -- --map=12609 --pos=20997,1448,17745 --flags=1,2,3 --member-lv=40 --battle=41 --no-music --no-encounter --bg --park-mouse
var fail := 0


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "ComboDashan"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _ok(c: bool, s: String) -> void:
	print(("COMBO ok   " if c else "COMBO FAIL ") + s)
	if not c:
		fail += 1


func _run() -> void:
	var b: Battle = null
	for i in 900:
		await get_tree().process_frame
		var fs := get_tree().root.find_children("*", "Battle", true, false)
		if fs.size():
			b = fs[0]
			break
	_ok(b != null, "进入战斗")
	if b == null:
		return _end()
	await get_tree().create_timer(4.0).timeout
	var hy: BattleUnit = null
	for x in b.units:
		if x and x.party and x.member == 3:
			hy = x
	_ok(hy != null, "桓远之在场")
	if hy == null:
		return _end()
	var sk: Array = State.skills.get(3, [])
	sk.erase(6721)
	State.skills[3] = sk
	# 1. 中途插一次别的行动 → 归零
	for id in [6701, 6717, -1]:
		b._combo_step(hy, id)
	_ok(hy.combo == 0, "中途插别的行动归零 (%d)" % hy.combo)
	# 顺序错 → 归零
	for id in [6701, 6705]:
		b._combo_step(hy, id)
	_ok(hy.combo == 0, "顺序错归零 (%d)" % hy.combo)
	# 2. 正确顺序
	for id in b.COMBO_SEQ:
		b._combo_step(hy, id)
	_ok(hy.combo == 5, "五招按顺序到 5 (%d)" % hy.combo)
	for e in b.alive(false):
		e.hp_max = 999999
		e.hp = 999999
	var foes: Array = b.alive(false)
	var hp0: Array = foes.map(func(e): return e.hp)
	var juji0 := hy.juji
	b.acting = true
	var st := {"done": false}
	(func(): await b._combo_fire(hy); st.done = true).call()
	await get_tree().create_timer(0.3).timeout
	var msg1: String = b._msg_text
	var g := 0
	while not st.done and g < 1200:
		g += 1
		await get_tree().process_frame
	b.acting = false
	var hp1: Array = foes.map(func(e): return e.hp)
	var hurt := true
	for i in foes.size():
		if int(hp1[i]) >= int(hp0[i]):
			hurt = false
	print("COMBO msg=%s hp %s → %s" % [msg1, hp0, hp1])
	_ok(msg1 == "%s学到法术【%s】" % [Battle.obj(3).get("name", ""), Battle.obj(6721).get("name", "")], "第一次提示学到法术 (%s)" % msg1)
	_ok(hy.combo == 0, "触发后归零")
	_ok((State.skills.get(3, []) as Array).has(6721), "桓远之学会大山现形")
	_ok(hurt, "大山现形打到全部敌人")
	_ok(hy.juji >= juji0, "不扣蓄劲 (%d → %d)" % [juji0, hy.juji])
	# 3. 已学会: 再连一次只放招, 提示是招式名
	for id in b.COMBO_SEQ:
		b._combo_step(hy, id)
	_ok(b.alive(false).size() > 0, "敌人还活着")
	b.acting = true
	b._combo_fire(hy)
	await get_tree().create_timer(0.3).timeout
	_ok(b._msg_text == str(Battle.obj(6721).get("name", "")), "已学会时提示招式名 (%s)" % b._msg_text)
	await get_tree().create_timer(6.0).timeout
	b.acting = false
	_end()


func _end() -> void:
	print("COMBO %s (%d fail)" % ["PASS" if fail == 0 else "FAIL", fail])
	get_tree().quit()
