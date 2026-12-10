extends SceneTree
## 黑龙战斗界面 (BattleHudSwd4) 布局自查: 假战斗 + 假单位, 不进真实战斗, 各界面各存一张截图
## godot --path godot -s res://scripts/tests/swd4_hud_shot.gd -- --bg --game=swd4 --out=目录


class FakeBattle:
	extends Node
	var fake := true
	var units: Array = []
	var active
	var hud_panel := true
	var end_hide_panel := false
	var no_escape := false
	var puzzle := {}
	var swim := {}
	var swd4_talisman_count := 0

	func auto_pick() -> bool:
		return false

	func alive(side_party: bool) -> Array:
		return units.filter(func(x): return x and x.party == side_party and not x.dead)

	func screen_pos(_w: Vector3) -> Vector2:
		return Vector2(320, 240)

	func marker_world(_u, _m) -> Variant:
		return null

	func world_node() -> Node:
		return self

	func _message(t: String, _y := 80.0) -> void:
		print("MSG ", t)


var out := ""
var bt: FakeBattle
var hud


func _initialize() -> void:
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--out="):
			out = x.substr(6)
	_run.call_deferred()


func _unit(party: bool, member: int, name: String, hp: int, hpm: int, mp: int, mpm: int, sp: int, spm: int, gauge: int) -> Object:
	var u = load("res://scripts/battle/battle_unit.gd").new()
	u.party = party
	u.member = member
	u.name = name
	u.hp = hp
	u.hp_max = hpm
	u.mp = mp
	u.mp_max = mpm
	u.sp = sp
	u.sp_max = spm
	u.gauge = gauge
	u.level = 12
	u.base = {"atk": 120, "def": 80, "spd": 45, "matk": 66, "mdef": 50, "mhit": 30}
	u.rec = {"sub": 113}
	return u


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("shot ", name)


func _secs(t: float) -> void:
	await create_timer(t).timeout


func _until(c: Callable) -> void:
	while not bool(c.call()):
		await process_frame


## 每 0.3 秒按一次确认, 直到条件成立
func _press_until(c: Callable) -> void:
	while not bool(c.call()):
		hud._ev.append(["ok", false])
		await _secs(0.3)


func _run() -> void:
	await _frames(3)
	DirAccess.make_dir_recursive_absolute(out)
	var bg := ColorRect.new()   # 代替 3D 战斗画面的灰底
	bg.color = Color(0.25, 0.3, 0.35)
	bg.size = Vector2(640, 480)
	var bl := CanvasLayer.new()
	bl.layer = 0
	bl.add_child(bg)
	root.add_child(bl)
	bt = FakeBattle.new()
	root.add_child(bt)
	var a = _unit(true, 1, "鬼谷", 820, 1000, 160, 300, 95, 120, 1000)
	a.juji = 72
	a.status = 0x1 | 0x20
	a.buffs = {"atk": [10, 3, 0], "def": [-10, 3, 0]}
	var b = _unit(true, 2, "宇文拓", 300, 1200, 50, 80, 30, 110, 640)
	b.juji = 20
	var c = _unit(true, 3, "陈辅", 1500, 1500, 200, 200, 120, 120, 300)
	var e1 = _unit(false, 0, "狼妖", 400, 600, 0, 0, 0, 0, 800)
	var e2 = _unit(false, 0, "蛇精", 600, 600, 0, 0, 0, 0, 200)
	e2.rec = {"sub": 130}
	bt.units = [a, b, c, e1, e2]
	bt.active = a
	hud = load("res://scripts/swd4/battle_hud_swd4.gd").new()
	hud.bt = bt
	root.add_child(hud)
	await _frames(5)
	# 1 主状态栏 + 行动条 + 自动
	hud.auto = true
	await _frames(3)
	await _shot("01_status")
	# 2 指令十字 (主选单)
	hud.ring(["攻击", "防御", "技能", "用器"], [true, true, true, true])
	await _frames(30)
	await _shot("02_cross_main")
	hud._ring = {}
	await _frames(1)
	hud.ring(["武术", "", "奇术", "绝技"], [true, true, false, true], true)
	hud._ring.sel = 3
	await _frames(30)
	await _shot("03_cross_sub")
	hud._ring = {}
	# 3 清单 (奇术)
	var pg: Array = []
	for i in 8:
		pg.append({"id": i, "name": "奇术%d" % i, "right": "%3d" % (10 + i), "ricon": 2 if i % 2 else 3, "ok": i != 2, "desc": "对单一敌人造成伤害"})
	hud.list("奇术", [pg, pg, pg], 0, 0)
	hud._list.sel = 1
	await _frames(10)
	await _shot("04_list_magic")
	hud._list = {}
	var it: Array = []
	for i in 4:
		it.append({"id": i, "name": "金创药%d" % i, "right": "%2d" % (3 + i), "ok": true, "desc": "回复生命 100", "icon": ""})
	hud.list("物品", [it, it, it], 1, 1)
	await _frames(10)
	await _shot("05_list_item")
	hud._list = {}
	# 4 护驾
	hud.guard_list([{"rec": {"name": "火蜥", "cost": {"sp": 30}, "hp": 450, "level": 8, "atk": 60, "def": 40, "matk": 30, "mdef": 20,
		"spd": 25, "skills": [], "sub": 113}, "out": false}, {"rec": {}, "out": false}])
	await _frames(5)
	await _shot("06_guard")
	hud._gl = {}
	# 5 选目标名牌 + 飘字
	hud.target = e1
	hud.cursor_unit = e1
	e1.set_meta("fake_screen", Vector2(420, 200))
	a.set_meta("fake_screen", Vector2(150, 300))
	hud.pop(e1, "hp", 1234)
	hud.pop(e1, "mp", 56)
	hud.pop(a, "miss")
	await _frames(8)
	await _shot("07_target_float")
	await _frames(20)
	await _shot("08_float_later")
	hud.target = null
	hud.cursor_unit = null
	# 6 敌人资料
	hud.spy = e1
	await _frames(3)
	await _shot("09_enemy_info")
	hud.spy = null
	# 7 结算: 直接跳到各状态
	var data := {"cards": [{"member": 1, "name": "鬼谷", "lv": 12, "exp": 500, "gain": 340, "art": 34, "next_exp": 1200},
		{"member": 2, "name": "宇文拓", "lv": 11, "exp": 900, "gain": 340, "art": 0, "next_exp": 1000},
		{"member": 3, "name": "陈辅", "lv": 10, "exp": 100, "gain": 340, "art": 17, "next_exp": 700}],
		"levelups": [{"member": 2, "name": "宇文拓", "lv": 12,
			"old": {"hp_max": 1200, "mp_max": 80, "sp_max": 110, "atk": 100, "def": 80, "spd": 40, "matk": 50, "mdef": 45},
			"new": {"hp_max": 1260, "mp_max": 86, "sp_max": 110, "atk": 105, "def": 82, "spd": 40, "matk": 53, "mdef": 45},
			"learned": ["火灵咒"]}],
		"items": [{"name": "金创药", "n": 2}, {"name": "狼牙", "n": 1}], "money": 350, "money_total": 1350,
		"res": [3, 0, 1], "res_total": [10, 4, 6]}
	bt.end_hide_panel = true
	hud.results(data)
	hud._result.wait = 0
	await _until(func(): return int(hud._result.st) == 101)
	await _secs(1.5)   # 卡片飞入
	await _shot("10_result_cards")
	await _press_until(func(): return bool(hud._result.rolling))
	await _until(func(): return int(hud._result.tot) == 0)
	await _shot("11_result_rolled")
	await _press_until(func(): return int(hud._result.st) == 102)
	await _secs(1.5)
	await _shot("12_result_levelup")
	await _press_until(func(): return int(hud._result.st) == 103)
	await _secs(0.3)
	await _shot("13_result_learn")
	await _press_until(func(): return int(hud._result.st) == 110)
	await _secs(0.3)
	await _shot("14_result_items")
	await _press_until(func(): return bool(hud._result.rolling))
	await _secs(1.5)
	await _shot("15_result_items_rolled")
	hud._result = {}
	# 8 GameOver
	hud.game_over()
	await _until(func(): return int(hud._go.get("st", 0)) == 201)
	await _secs(1.5)
	await _shot("16_gameover")
	quit(0)
