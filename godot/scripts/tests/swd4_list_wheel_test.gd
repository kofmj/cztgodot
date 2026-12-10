extends Node
## PR #16 #8: 黑龙战斗清单 (通用列表控件 0xa32688 / 0x48e630) 滚轮 = ↑↓, 键盘模式下也认。结果 LWHEEL PASS / FAIL
## Godot --path . res://scripts/tests/swd4_list_wheel_test.tscn -- --game=swd4 --map=12199 --pos=10796,484,10040 --flags=1,2,4,9 --battle=3 --no-music --bg --park-mouse
var fail := 0


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "ListWheel"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _wheel(h: Node, up: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	e.pressed = true
	h._input(e)


func _run() -> void:
	var b: Battle = null
	for i in 3600:
		await get_tree().process_frame
		for n in get_tree().root.find_children("*", "Battle", true, false):
			b = n
		if b and b.hud:
			break
	await get_tree().create_timer(2.0).timeout
	var h = b.hud
	var es: Array = []
	for i in 10:
		es.append({"id": 3001 + i, "name": "测试%d" % i, "right": "", "ok": true, "desc": ""})
	Game.kb_mode = true   # 键盘模式下也要认滚轮
	var res: Array = [null]
	var done := [false]
	(func(): res[0] = await h.list("测试", [es], -1); done[0] = true).call()
	await get_tree().process_frame
	for i in 8:
		_wheel(h, false)
		await get_tree().process_frame
	var sel_dn := int(h._list.sel)
	var top_dn := int(h._list.top)
	for i in 3:
		_wheel(h, true)
		await get_tree().process_frame
	var sel_up := int(h._list.sel)
	print("LWHEEL 下滚 8 次 sel=%d top=%d, 再上滚 3 次 sel=%d" % [sel_dn, top_dn, sel_up])
	var ok := sel_dn == 8 and top_dn == 3 and sel_up == 5
	h._list = {}
	print("LWHEEL %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit()
