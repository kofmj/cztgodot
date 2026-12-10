extends Node
## PR #16 #14–#17: 黑龙选择题 (问句和选项同一行、句尾空格; 多行选项) 的分页、选项、鼠标点选。结果 CHOICE PASS / FAIL, 截图到 --shots=目录
## Godot --path . res://scripts/tests/swd4_choice_test.tscn -- --game=swd4 --map=12199 --pos=10796,484,10040 --flags=1,2,4,9 --no-music --bg --park-mouse --shots=...
var fail := 0
var shots := ""


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "Choice"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
	_run.call_deferred()


func _ok(c: bool, s: String) -> void:
	print(("CHOICE ok   " if c else "CHOICE FAIL ") + s)
	if not c:
		fail += 1


func _case(f: Node, tag: String, p: Array, text: String, want_opts: int) -> void:
	var d = f.dialog
	Game.kb_mode = false
	d.show_text(0xff01, p, text, Color8(10, 10, 10, 150), "")
	var w = d.windows.get(0xff01)
	for i in 240:
		await get_tree().process_frame
		if w.page_done() and w.page == w.pages.size() - 1:
			break
		if w.page_done():
			w.on_confirm()   # 有多页时翻到最后一页 (同玩家按确认)
	await get_tree().create_timer(0.3).timeout
	if shots != "":
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, tag])
	var last: Array = w.pages[w.pages.size() - 1]
	for pi in w.pages.size():
		var ls: Array = []
		for ln in w.pages[pi]:
			ls.append("「" + "".join((ln as Array).map(func(c): return str(c[0]))) + "」")
		print("CHOICE %s 第%d页 %s wsize=%s" % [tag, pi, " / ".join(ls), str(w.wsize)])
	print("CHOICE %s pages=%d options=%s choosing=%s 末页行数=%d" % [tag, w.pages.size(), str(w.options.map(func(o): return [o.text, o.line, o.col])), w.choosing(), last.size()])
	_ok(w.options.size() == want_opts, "%s 选项数 %d" % [tag, w.options.size()])
	_ok(w.choosing(), "%s 选项可选" % tag)
	# 选项所在行必须在最后一页上 (显示出来)
	var n := 0
	for pg in w.pages.size() - 1:
		n += w.pages[pg].size()
	var on_last: bool = w.options.all(func(o): return int(o.line) >= n)
	_ok(on_last, "%s 选项都在显示的那页" % tag)
	# 鼠标点最后一项的矩形中心 (dbg_mouse = 界面坐标)
	var k: int = w.options.size() - 1
	var r: Rect2 = w._option_rect(k)
	Dialog.dbg_mouse = w.position + r.get_center()
	d.last_choice = -1
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	d.click()
	await get_tree().process_frame
	Dialog.dbg_mouse = null
	_ok(d.last_choice == k and not d.is_open(0xff01), "%s 点最后一项 → 选中 %d (last_choice=%d)" % [tag, k, d.last_choice])
	d.close_all()
	await get_tree().create_timer(0.3).timeout


func _run() -> void:
	for i in 150:
		await get_tree().process_frame
	var f := get_tree().current_scene
	await _case(f, "same_line", [0, 0, 0, 0, 0, 6, 0, 1, 24576], "%S0选哪个？%B甲.  %B乙.  %B走开.  ", 3)
	await _case(f, "two_line", [0, 0, 0, 0, 0, 6, 10, 2, 24576], "%S0要不要打开这个箱子？%N%B是.    %B否.", 2)
	await _case(f, "three_line", [0, 0, 0, 0, 0, 6, 10, 3, 24576], "%S0要动手吗？%N%B动手！.%N%B走开.", 2)
	await _case(f, "auto", [0, 0, 0, 0, 0, 6, 0, 0, 8192], "%S0要休息吗？%N%B要. %B不要.", 2)
	print("CHOICE %s (%d fail)" % ["PASS" if fail == 0 else "FAIL", fail])
	get_tree().quit()
