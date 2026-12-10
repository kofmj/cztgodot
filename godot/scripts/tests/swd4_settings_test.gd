extends SceneTree
## 黑龙系統設定 (SettingsSwd4) 操作测试: 键盘调滑块 / 选项循环 / 鼠标点选项 / 退出存档 / 同人设定页 → SET4 PASS / FAIL
## godot --path godot -s res://scripts/tests/swd4_settings_test.gd -- --bg --game=swd4 --no-music [--out=截图目录]
## 测完把设置还原

var fails: Array = []
var _started := false
var out := ""


func _process(_d: float) -> bool:
	if not _started:
		_started = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--out="):
				out = a.substr(6)
		_run.call_deferred()
	return false


func _check(ok: bool, what: String) -> void:
	print("SET4 %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _key(k: int, hold := 0.0) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await create_timer(maxf(hold, 0.08)).timeout
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await create_timer(0.08).timeout


func _click(st: Control, p: Vector2) -> void:
	var wp: Vector2 = st.get_viewport().get_final_transform() * p
	Input.warp_mouse(wp)
	var mm := InputEventMouseMotion.new()
	mm.position = wp
	mm.set_meta("syn", true)   # 测试注入 (--park-mouse 时 Game 只认带这个标记的移动)
	Input.parse_input_event(mm)
	await process_frame
	for pr in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pr
		e.position = wp
		Input.parse_input_event(e)
		await create_timer(0.08).timeout


func _run() -> void:
	var G = root.get_node("Game")
	var backup := {}
	for sk in [["audio", "music"], ["audio", "sfx"], ["video", "wide"], ["swd4_cfg", "msg_speed"], ["swd4_cfg", "map_fx"], ["swd4_cfg", "quest_hint"], ["swd4_cfg", "cam_rot"], ["swd4_cfg", "shadow"], ["swd4_cfg", "saved"]]:
		backup[sk] = G.settings.get_value(sk[0], sk[1]) if G.settings.has_section_key(sk[0], sk[1]) else null
	G.settings.set_value("audio", "music", 0.5)
	G.settings.set_value("swd4_cfg", "map_fx", 0)
	G.settings.set_value("swd4_cfg", "shadow", 0)
	var Cls = load("res://scripts/swd4/settings_swd4.gd")
	var st = Cls.new()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(st)
	await create_timer(0.3).timeout
	_check(st._sv[1] == 64, "音乐 0.5 → 滑块 %d" % st._sv[1])
	# ↓ 到音乐, 按住 → 约 0.5 秒
	await _key(KEY_DOWN)
	_check(st.sel == 1, "↓ sel=%d" % st.sel)
	await _key(KEY_RIGHT, 0.5)
	var mv: int = st._sv[1]
	_check(mv > 64 and mv % 2 == 0 and absf(float(G.settings.get_value("audio", "music")) - mv / 128.0) < 0.001, "按住 → 音乐 %d (每帧 +2), 设置 %s" % [mv, str(G.settings.get_value("audio", "music"))])
	# ↑ 从 1 → 0 → 6 (循环)
	await _key(KEY_UP)
	await _key(KEY_UP)
	_check(st.sel == 6, "↑ 循环到 6: sel=%d" % st.sel)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	_check(int(Cls.value("shadow")) == 0, "影子 → 三次循环回 0: %d" % Cls.value("shadow"))
	await _key(KEY_LEFT)
	_check(int(Cls.value("shadow")) == 2, "影子 ← 从 0 循环到 2 (關閉): %d" % Cls.value("shadow"))
	# 鼠标点 地圖特效 的 ✕ (255..285, 255..285)
	await _click(st, Vector2(265, 265))
	print("SET4 dbg mouse ", st._m(), " vp ", st.get_viewport().get_mouse_position())
	_check(st.sel == 3 and int(Cls.value("map_fx")) == 1, "点 ✕: sel=%d 地圖特效=%d" % [st.sel, Cls.value("map_fx")])
	if out != "":
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(out.path_join("settings_changed.png"))
	# 同人设定页
	await _click(st, Vector2(150, 425))
	_check(st._fan, "点「同人設定」进入同人页")
	var wide0 := bool(G.settings.get_value("video", "wide", false))
	await _key(KEY_DOWN)   # 第 2 项 宽屏
	await _key(KEY_RIGHT)
	_check(bool(G.settings.get_value("video", "wide", false)) != wide0, "同人页切换宽屏")
	if out != "":
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(out.path_join("settings_fan.png"))
	await _key(KEY_RIGHT)   # 还原
	await _key(KEY_ESCAPE)
	_check(not st._fan, "Esc 回原版页")
	# 退出 (标题: 刚按下, 存设定)
	var got := [false]
	st.exited.connect(func(): got[0] = true)
	G.settings.set_value("swd4_cfg", "saved", 0)
	await _key(KEY_ESCAPE)
	_check(got[0] and int(G.settings.get_value("swd4_cfg", "saved", 0)) == 1, "Esc 退出并存设定")
	Cls.apply_flags()
	var S = root.get_node("State")
	_check(S.test_flag(0x29) and not S.test_flag(0x26), "apply_flags: 影子關閉 → 旗标 0x29")
	for sk in backup:
		if backup[sk] == null:
			if G.settings.has_section_key(sk[0], sk[1]):
				G.settings.erase_section_key(sk[0], sk[1])
		else:
			G.settings.set_value(sk[0], sk[1], backup[sk])
	G.settings.save(G.SETTINGS_PATH)
	G.apply_settings()
	print("SET4 PASS" if fails.is_empty() else "SET4 FAIL %s" % str(fails))
	quit(0 if fails.is_empty() else 1)
