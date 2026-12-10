extends Node
## 黑龙主菜单 奇术 / 机关页自查。用法 (godot 目录):
##   Godot --path . res://scripts/tests/swd4_qishu_test.tscn -- --game=swd4 --map=12001 --pos=1000,0,1000 --flags=1,2,4,30,31,32 --no-music --shots=目录 --bg --park-mouse
## 输出 SW4Q ok / FAIL / PASS

var _fail := 0
var _shots := ""


func _ok(c: bool, s: String) -> void:
	print(("SW4Q ok   " if c else "SW4Q FAIL ") + s)
	if not c:
		_fail += 1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (load("res://scripts/tests/swd4_qishu_test.gd") as GDScript).new()
		r.name = "Sw4QishuTest"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(n: String) -> void:
	await _wait(0.8)
	if _shots != "":
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, n])


func _run() -> void:
	await _wait(3.0)
	var field: Node = get_tree().current_scene
	_ok(Sw4MenuQishu.tudi_event(13001) == 7001 and Sw4MenuQishu.tudi_event(13074) == 7495, "土地神表: 13001 → 7001, 13074 → 7495")
	_ok(Sw4MenuQishu.tudi_event(12001) == -1, "土地神表: 12001 不在表里")
	# 姬良学 浸沐春風 5319 (单体 命 +500, 灵 25)、機關修復術 5201 已在疾鵬表里
	(State.skills[2] as Array).append(5319)
	var m1 := State.member(1)
	m1.hp = 10
	field.open_menu()
	await get_tree().process_frame
	var mm: MainMenuSwd4 = field.get_node("MainMenu")
	mm._open_page(2)
	await _wait(0.5)
	var q: Sw4MenuQishu = mm.sub
	_ok(q != null and mm.page == 3 and q.state == 1, "打开奇术页, 子状态 1")
	_ok(q.ctl.total == 5, "恢復分类总行数 = 3 抬头 + 浸沐春風 + 機關修復術 (%d)" % q.ctl.total)
	q.ctl.cur = 2   # 第 0 抬头, 1 姬良抬头, 2 浸沐春風
	q._layout()
	_ok(q.sel_id == 5319 and q.caster == 1, "光标在浸沐春風: 可施放, 施法者 = 第 2 位 (%d, %d)" % [q.sel_id, q.caster])
	await _shot("q_list")
	var mp0 := int(State.member(2).mp)
	q.target = 0
	q.state = 2
	await _shot("q_target")
	var ok: bool = q._cast(Battle.obj(5319))
	_ok(ok and int(m1.hp) == mini(510, int(m1.hp_max)) and int(State.member(2).mp) == mp0 - 25, "对水镜施放: 命 +500, 姬良灵 −25")
	_ok(not q._cast(Battle.obj(5319)) and int(State.member(2).mp) == mp0 - 25, "满血再施放: 失败不扣")
	await _shot("q_fail")
	q.state = 1
	q.ctl.cur = 4   # 機關修復術
	q._layout()
	_ok(q.sel_id == 5201 and q.caster == 2, "光标在機關修復術 (%d)" % q.sel_id)
	q.state = 2
	q.target = 0
	_ok(not q._cast(Battle.obj(5201)), "機關修復術对槽 0 无法使用")
	# 土地神念法: 12001 不在表里 → 現在無法使用
	(State.skills[1] as Array).append(5315)
	print("SW4Q mp 水镜 %d" % int(m1.mp))
	m1.mp_max = maxi(int(m1.mp_max), 40)
	m1.mp = int(m1.mp_max)
	q.state = 1
	q.cat = 1
	q._recount()
	q.ctl.cur = 1
	q._layout()
	_ok(q.sel_id == 5315, "其他分类: 土地神念法可选 (%d)" % q.sel_id)
	q.state = 2
	q._special()
	_ok(q.state == 1 and mm.is_inside_tree(), "12001 用土地神念法: 失败回列表")
	await _shot("q_tudi_fail")
	mm.msg_close()
	q._exit()
	_ok(mm.page == 0 and mm.sub == null, "退出回指令页")
	# 机关页
	for c in [0, 1, 2]:
		Sw4MenuJiguan.cur = c
		mm._open_page(3)
		await _wait(1.5)
		_ok(mm.sub is Sw4MenuJiguan, "机关页 页签 %d" % c)
		await _shot("j_%d" % c)
		mm.sub._free_3d()
		mm.page = 0
		mm.sub = null
	print("SW4Q %s (%d fail)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit()
