extends Node
## 黑龙: 系统页按 Enter 打开存档画面 → Esc 关掉 → 存档画面不应再自己打开 (Enter 的放开事件被存档画面吃掉, 菜单以为一直按着)
## Godot --path . res://scripts/tests/swd4_save_exit_test.tscn -- --game=swd4 --map=12103 --no-music --no-encounter --bg --park-mouse
var fail := 0


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "Sw4SaveExit"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func _tap(k: Key) -> void:
	_key(k, true)
	await get_tree().create_timer(0.15).timeout
	_key(k, false)
	await get_tree().create_timer(0.3).timeout


func _save_open(field: Node) -> bool:
	return not field.find_children("*", "SaveLoadSwd4", true, false).is_empty()


func _ok(c: bool, s: String) -> void:
	print(("SAVEEXIT ok   " if c else "SAVEEXIT FAIL ") + s)
	if not c:
		fail += 1


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	var field := get_tree().current_scene
	field.open_menu()
	await get_tree().create_timer(0.8).timeout
	var mm: MainMenuSwd4 = field.get_node("MainMenu")
	mm._open_cmd(7)   # 系统页, 页签 0 = 存档
	await get_tree().create_timer(0.5).timeout
	# Enter 按下 → 菜单开存档画面; 放开发生在存档画面里
	_key(KEY_ENTER, true)
	await get_tree().create_timer(0.3).timeout
	_ok(_save_open(field), "Enter 打开存档画面")
	_key(KEY_ENTER, false)
	await get_tree().create_timer(0.3).timeout
	await _tap(KEY_ESCAPE)
	await get_tree().create_timer(1.0).timeout
	_ok(not _save_open(field), "Esc 关掉存档画面后不再自己打开")
	await _tap(KEY_ESCAPE)   # 系统页 → 页 0
	await _tap(KEY_ESCAPE)   # 关菜单
	await get_tree().create_timer(1.0).timeout
	_ok(not field.has_node("MainMenu"), "再按 Esc 能退出主菜单")
	print("SAVEEXIT %s (%d fail)" % ["PASS" if fail == 0 else "FAIL", fail])
	get_tree().quit()
