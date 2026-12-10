extends SceneTree
## 黑龙创意工坊界面验收 (Makefile test-swd4-workshop): 在 user://swd4/mods 放三个临时 mod (两个黑龙的、一个苍之涛的),
## 打开 swd4/workshop_swd4.gd 用按键操作: 默认不启用 → Enter 启用 → Shift+↓ 调顺序 → 刷新后状态保留 → 苍之涛 mod 标「无法加载」且不能启用 →
## Delete 默认停在取消 → 确认删除。设置节 [mods_swd4] 测试前备份、测试后还原; 临时 mod 全部删掉。
## godot --path godot -s res://scripts/tests/swd4_workshop_test.gd -- --bg --park-mouse --game=swd4 --no-music [--out=截图目录]
## → SWWS ok / FAIL ..., 最后 SWWS PASS / FAIL

const TMP := ["zz_ws_a", "zz_ws_b", "zz_ws_czt"]
const SRC := ["swd4-npc-gold", "swd4-e2-override", "cheyun-gold"]
var fails: Array = []
var out := ""
var _started := false
var _bak := {}
var ws: CanvasLayer
var M: Node
var G: Node


func _process(_d: float) -> bool:
	if not _started:
		_started = true
		_run.call_deferred()
	return false


func _check(ok: bool, what: String) -> void:
	print("SWWS %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _copy_dir(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for f in DirAccess.get_files_at(src):
		DirAccess.copy_absolute(src.path_join(f), dst.path_join(f))
	for d in DirAccess.get_directories_at(src):
		_copy_dir(src.path_join(d), dst.path_join(d))


func _rm_dir(p: String) -> void:
	if not DirAccess.dir_exists_absolute(p):
		return
	for f in DirAccess.get_files_at(p):
		DirAccess.remove_absolute(p.path_join(f))
	for d in DirAccess.get_directories_at(p):
		_rm_dir(p.path_join(d))
	DirAccess.remove_absolute(p)


func _key(k: Key, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	e.shift_pressed = shift
	ws._handle(e)
	await process_frame


func _shot(name: String) -> void:
	if out == "":
		return
	await create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name))


func _find(id_suffix: String) -> Dictionary:
	for m in M.installed:
		if str(m.path).ends_with(id_suffix):
			return m
	return {}


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	M = root.get_node("Mods")
	G = root.get_node("Game")
	await create_timer(1.0).timeout
	var sect: String = M._sect()
	_check(sect == "mods_swd4" and str(M.ROOT).ends_with("swd4/mods"), "黑龙用自己的 mod 目录 %s 和设置节 [%s]" % [M.ROOT, sect])
	for k in ["enabled", "order", "disabled"]:
		if G.has_setting(sect, k):
			_bak[k] = G.get_setting(sect, k, null)
	var proj := ProjectSettings.globalize_path("res://").path_join("..")
	for i in TMP.size():
		_copy_dir(proj.path_join("mods").path_join(SRC[i]), str(M.ROOT).path_join(TMP[i]))
	M.reload()
	ws = load("res://scripts/swd4/workshop_swd4.gd").new()
	root.add_child(ws)
	await process_frame
	var a := _find(TMP[0])
	var b := _find(TMP[1])
	var c := _find(TMP[2])
	_check(not a.is_empty() and not b.is_empty() and not c.is_empty(), "三个临时 mod 都列出来了 (共 %d 个)" % M.installed.size())
	_check(a.get("status") == "disabled" and b.get("status") == "disabled", "新放进来的默认不启用")
	_check(c.get("status") == "error" and str(c.get("error", "")).contains("苍之涛"), "苍之涛 mod 标「无法加载」: %s" % c.get("error", ""))
	await _shot("ws_1_list.png")
	# 选中 a → Enter 启用
	ws.sel = M.installed.find(a)
	await _key(KEY_ENTER)
	_check((G.get_setting(sect, "enabled", []) as Array).has("kp.swd4-npc-gold") and a.enabled, "Enter 启用 → 设置 [%s] enabled 有它" % sect)
	# 苍之涛 mod 不能启用
	ws.sel = M.installed.find(c)
	await _key(KEY_ENTER)
	_check(not (G.get_setting(sect, "enabled", []) as Array).has(str(c.id)), "苍之涛 mod 按 Enter 不会启用")
	# Shift+↓ 调顺序
	ws.sel = M.installed.find(a)
	var i0: int = ws.sel
	if i0 < M.installed.size() - 1:
		await _key(KEY_DOWN, true)
		var order: Array = G.get_setting(sect, "order", [])
		_check(ws.sel == i0 + 1 and order.find("kp.swd4-npc-gold") == i0 + 1, "Shift+↓ 调整加载顺序 → 第 %d 位" % (i0 + 2))
	# 刷新: 启用状态保留、开始加载
	await _key(KEY_R)
	a = _find(TMP[0])
	_check(a.get("status") == "loaded" and M.mods.any(func(x): return x.id == "kp.swd4-npc-gold"), "刷新后启用的 mod 已加载")
	await _shot("ws_2_enabled.png")
	# Delete: 默认停在取消, Enter = 取消
	ws.sel = M.installed.find(_find(TMP[1]))
	ws._keep_visible()
	await _key(KEY_DELETE)
	_check(not ws._confirm.is_empty() and int(ws._confirm.sel) == 1, "删除确认框默认停在「取消」")
	await _shot("ws_3_confirm.png")
	await _key(KEY_ENTER)
	_check(not _find(TMP[1]).is_empty(), "选「取消」不删")
	await _key(KEY_DELETE)
	await _key(KEY_LEFT)
	await _key(KEY_ENTER)
	_check(_find(TMP[1]).is_empty() and not DirAccess.dir_exists_absolute(str(M.ROOT).path_join(TMP[1])), "选「删除」→ 文件夹移到废纸篓、列表里没了")
	await _key(KEY_ESCAPE)
	_cleanup()
	_check(not M.mods.any(func(x): return str(x.path).contains("zz_ws_")), "清理后不再加载临时 mod")
	print("SWWS %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
	quit()


func _cleanup() -> void:
	for t in TMP:
		_rm_dir(str(M.ROOT).path_join(t))
	var sect: String = M._sect()
	for k in ["enabled", "order", "disabled"]:
		if _bak.has(k):
			G.settings.set_value(sect, k, _bak[k])
		elif G.settings.has_section_key(sect, k):
			G.settings.erase_section_key(sect, k)
	G.settings.save(G.SETTINGS_PATH)
	M.reload()
