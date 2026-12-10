extends SceneTree
## 键盘模式 [0xafdc4c] (黑龙 [0xb3dd34]) = Game.kb_mode 在战斗 / 主菜单 / 各画面之间共用 (不进场景, 只测规则)
## make test-kb-mode → KB PASS / FAIL

var _done := false
var _fails := []


func _ok(name: String, c: bool) -> void:
	print("KB %s %s" % ["ok  " if c else "FAIL", name])
	if not c:
		_fails.append(name)


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	var G = root.get_node("Game")
	# 战斗鼠标处理 0x44d1d1 / 0x472580: 键盘模式时跳过; 有左 / 右键按下才清掉并照常处理
	var H = load("res://scripts/battle/battle_hud.gd")
	var h = H.new()
	G.kb_mode = true
	_ok("战斗: 键盘模式、没按鼠标键 → 不看鼠标", not h._mouse_ok() and G.kb_mode)
	h._lclick = true
	_ok("战斗: 键盘模式、按了左键 → 清掉并照常处理 (0x44d227)", h._mouse_ok() and not G.kb_mode)
	h._lclick = false
	G.kb_mode = true
	h._rclick = true
	_ok("战斗: 右键也清 (0x44d233)", h._mouse_ok() and not G.kb_mode)
	h.free()
	# 主菜单各页置键盘模式的键
	var M = load("res://scripts/field/main_menu.gd")
	var m = M.new()
	var cases := [["status", KEY_LEFT, true], ["status", KEY_UP, false], ["item", KEY_DOWN, true], ["equip", KEY_RIGHT, true],
		["qishu", KEY_UP, true], ["jizai", KEY_DOWN, true], ["jizai", KEY_ESCAPE, true], ["jizai", KEY_LEFT, false],
		["jiguan", KEY_ENTER, true], ["jiguan", KEY_CTRL, true], ["system", KEY_LEFT, false], ["system", KEY_ENTER, false]]
	for c in cases:
		G.kb_mode = false
		m.page = c[0]
		m._kb_key(int(c[1]))
		_ok("主菜单 %s 页 %s → %s" % [c[0], OS.get_keycode_string(int(c[1])), "置" if c[2] else "不置"], G.kb_mode == c[2])
	m.free()
	# 各画面的本地副本已改成全局: 一处置位, 另一处读到
	var RB = load("res://scripts/field/tianshu_rebirth.gd")
	var src: String = RB.source_code
	_ok("转生台 kb 是 Game.kb_mode 的别名", src.contains("return Game.kb_mode"))
	for p in ["res://scripts/swd4/summon_swd4.gd", "res://scripts/swd4/main_menu_swd4.gd", "res://scripts/swd4/shop_swd4.gd"]:
		_ok("%s 的键盘模式是全局的" % p.get_file(), (load(p) as GDScript).source_code.contains("return Game.kb_mode"))
	G.kb_mode = false
	print("KB PASS" if _fails.is_empty() else "KB FAIL %s" % str(_fails))
	quit(0 if _fails.is_empty() else 1)
	return false
