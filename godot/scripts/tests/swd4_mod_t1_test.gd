extends Swd4ModTest
## 黑龙创意工坊 T1 验收 (Makefile test-swd4-mod-t1; 要模拟按键 / 滚轮, 用 --bg --park-mouse 窗口跑, 不用 headless):
## --game=swd4 --mod=../mods/swd4-t1-tweaks --map=12103 [--shots=目录]
## 1. 解析结果  2. 洛阳城按 Esc 打开黑龙主菜单并直接到「系統」页 (page 7); Shift+Esc 不开; 菜单里退出后不会马上又打开
## 3. 滚轮: 往上滚俯仰 −2、距离 −100, 一直滚停在下限; 地图标志 0x20 (禁止转镜头, 黑龙 0x4addb8 / 0x4ae4e1 / 0x4ae5b9 / 0x4ae774) 时不动
## 4. Tab 回到滚动前  5. 黑龙战斗飘字: 伤害 (ACT 9004) / 回复 (9005) 换成 mod 样式、寿命 = anim.duration;
##    灵力 (9031) 没列在 kinds 里照原版弹跳; 失误图照原版  6. 没有 damage_numbers 时飘字节点和原版完全一样。结果 SWT1 PASS / FAIL

var shots := ""


func _ready() -> void:
	tag = "SWT1"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
	_run.call_deferred()


func _key(code: int, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	ev.shift_pressed = shift
	Input.parse_input_event(ev)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	for i in 3:
		await get_tree().process_frame


func _wheel(up: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = true
	ev.position = Vector2(320, 240)
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func _shot(name: String) -> void:
	if shots == "":
		return
	DirAccess.make_dir_recursive_absolute(shots)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(name + ".png"))
	print("SWT1 shot ", shots.path_join(name + ".png"))


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	while field.busy:
		await get_tree().process_frame
	var tw: Dictionary = Mods.tweaks
	check(Mods.mods.any(func(m): return m.id == "kp.swd4-t1-tweaks"), "mod 已加载")
	check(tw.has("field_menu") and KEY_ESCAPE in tw.field_menu.keys and tw.field_menu.page == "system", "field_menu 解析: Esc → 系统页")
	check(tw.has("camera") and tw.camera.wheel == "both", "camera 解析")
	var dn: Dictionary = tw.get("damage_numbers", {})
	check(not dn.is_empty() and dn.digits is Texture2D and dn.kinds.size() == 2, "damage_numbers 解析: 数字图, 只换 hp / heal")
	# ---- 1. Esc 开菜单 ----
	await _key(KEY_ESCAPE, true)
	check(not field.has_node("MainMenu"), "Shift+Esc 不开菜单")
	await _key(KEY_ESCAPE)
	await get_tree().create_timer(0.5).timeout
	var mm: Node = field.get_node_or_null("MainMenu")
	check(mm != null and mm is MainMenuSwd4 and int(mm.page) == 7, "Esc 打开黑龙主菜单的系統页 (page=%s)" % str(mm.page if mm else "无"))
	await _shot("01_menu_system")
	for i in 8:   # 系統页 → 指令选择 → 关菜单 (黑龙菜单收 Esc 0x1b / 右键 / Ctrl)
		if not field.has_node("MainMenu"):
			break
		await _key(KEY_ESCAPE)
		await get_tree().create_timer(0.4).timeout
	for i in 10:
		await get_tree().process_frame
	check(not field.has_node("MainMenu") and not field.busy, "菜单里按 Esc 退出后不会马上又打开")
	# ---- 2. 滚轮 ----
	var p0: float = field.cam.angt.x
	var d0: float = field.cam.dt
	await _wheel(true)
	check(is_equal_approx(field.cam.angt.x, clampf(p0 - 2.0, minf(8.0, p0), maxf(60.0, p0))) and is_equal_approx(field.cam.dt, clampf(d0 - 100.0, minf(900.0, d0), maxf(3000.0, d0))),
		"往上滚: 俯仰 %.1f → %.1f, 距离 %.0f → %.0f" % [p0, field.cam.angt.x, d0, field.cam.dt])
	for i in 60:
		await _wheel(true)
	check(field.cam.angt.x >= minf(8.0, p0) - 0.01 and field.cam.dt >= minf(900.0, d0) - 0.01, "一直往上滚停在下限 (俯仰 %.1f, 距离 %.0f)" % [field.cam.angt.x, field.cam.dt])
	await _wheel(false)
	var fl0: int = int(field.map_info.get("flags", 0))
	field.map_info["flags"] = fl0 | 0x20   # 模拟禁止转镜头的地图
	var p1: float = field.cam.angt.x
	var d1: float = field.cam.dt
	await _wheel(true)
	check(is_equal_approx(field.cam.angt.x, p1) and is_equal_approx(field.cam.dt, d1), "地图标志 0x20 时滚轮不动镜头")
	field.map_info["flags"] = fl0
	await _key(KEY_TAB)
	check(is_equal_approx(field.cam.angt.x, p0) and is_equal_approx(field.cam.dt, d0) and is_equal_approx(field.cam.angt.y, 0.0), "Tab 回到滚动前的俯仰 / 距离, 偏航 0")
	# ---- 3. 黑龙战斗飘字 (假战斗, 同 swd4_hud_shot) ----
	await _floats()
	done()


func _unit(party: bool, member: int, nm: String) -> Object:
	var u = load("res://scripts/battle/battle_unit.gd").new()
	u.party = party
	u.member = member
	u.name = nm
	u.hp = 400
	u.hp_max = 600
	u.level = 12
	u.base = {"atk": 120, "def": 80, "spd": 45, "matk": 66, "mdef": 50, "mhit": 30}
	u.rec = {"sub": 113}
	return u


func _floats() -> void:
	var bl := CanvasLayer.new()
	bl.layer = 30
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.3, 0.35)
	bg.size = Vector2(640, 480)
	bl.add_child(bg)
	field.add_child(bl)
	var bt: Node = load("res://scripts/tests/swd4_hud_shot.gd").FakeBattle.new()
	bl.add_child(bt)
	var a = _unit(true, 1, "水镜")
	var e = _unit(false, 0, "蛇")
	bt.units = [a, e]
	bt.active = a
	var hud: BattleHudSwd4 = load("res://scripts/swd4/battle_hud_swd4.gd").new()
	hud.bt = bt
	field.add_child(hud)
	hud.layer = 31   # BattleHud._ready 设成 6, 压在灰底 (30) 上面
	await get_tree().process_frame
	e.set_meta("fake_screen", Vector2(420, 200))
	a.set_meta("fake_screen", Vector2(160, 300))
	hud._fl.clear()
	hud.pop(e, "hp", 1234)
	hud.pop(a, "heal", 56)
	hud.pop(e, "mp", 78)
	hud.pop(a, "miss")
	hud.set_process(false)   # 下面手动按拍推进 (截图等帧时不让 _process 再推)
	var f: Array = hud._fl
	check(f.size() == 4 and f[0].has("mod") and f[0].kind == "hp" and int(f[0].n) == 1234 and f[1].has("mod") and f[1].kind == "heal",
		"伤害 / 回复飘字用 mod 样式")
	check(not f[2].has("mod") and not f[3].has("mod") and bool(f[3].img), "灵力飘字 (没列在 kinds) 和失误图照原版")
	check(int(f[1].delay) == 0 and int(f[0].delay) == 0 and is_equal_approx(float(f[0].x0), 420.0), "起点 / 推迟照原版 0x457960")
	for i in 8:
		hud._tick()
	hud._c.queue_redraw()
	await _shot("02_floats_early")
	for i in 14:
		hud._tick()
	hud._c.queue_redraw()
	await _shot("03_floats_mid")
	var life := ceili(1.3 / BattleSwd4.TICK4)
	for i in life - 22 - 1:
		hud._tick()
	check(f.any(func(x): return x.has("mod")), "mod 飘字在 1.3 秒内还在")
	hud._tick()
	hud._tick()
	check(not hud._fl.any(func(x): return x.has("mod")), "mod 飘字 %d 拍 (anim.duration 1.3 秒) 后消失" % life)
	# 没有 damage_numbers: 节点和原版一样 (不带 mod 字段)
	var keep: Dictionary = Mods.tweaks.get("damage_numbers", {})
	Mods.tweaks.erase("damage_numbers")
	hud._fl.clear()
	hud.pop(e, "hp", 99)
	check(hud._fl.size() == 1 and not hud._fl[0].has("mod") and not hud._fl[0].has("t"), "没有 damage_numbers 时照原版飘字")
	Mods.tweaks["damage_numbers"] = keep
	hud.queue_free()
	bl.queue_free()
