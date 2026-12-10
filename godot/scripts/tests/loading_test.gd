extends Node
## 换地图读取画面测试 (field 收到 --loading-test 时挂上; 可加 --loading-shot=<目录> 存截图)
## 触发一次 change_map, 读取画面在的每一帧检查 / 截图:
##   苍之涛 (0x46e1ba): 背景 ACT 9005 qq 0..3, 进度条 9005 qq 6
##   黑龙 (0x49af20): 背景 ACT 9027 (0x2343) qq 0..4 = 0258 / 0272–0275「读取」640×480, 每画一次推进一帧 (3 帧、不循环);
##     黑底 (200,430,283,14), 进度条 9070 (0x236e) qq 3 拉伸宽 p·10·283/100, 框 9070 qq 4 画在 (200,430)
## 结果打印 LD PASS / LD FAIL

var field: Node
var fails: Array = []


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("LD %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _run() -> void:
	var dir := ""
	var dest := 12103
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--loading-shot="):
			dir = a.substr(15)
		elif a.begins_with("--loading-dest="):
			dest = int(a.substr(15))
	await get_tree().create_timer(1.0).timeout
	while field.busy:
		await get_tree().process_frame
	var swd4: bool = Game.profile.get("id", "") == "swd4"
	var done := [false]
	var go := func():
		await field.change_map(dest, Vector3.ZERO, 0.0)
		done[0] = true
	go.call()
	var frames := 0
	var shots := 0
	var seen := false
	var info := {}
	var maxp := -1
	var bgf := {}
	while not done[0] and frames < 2000:
		await RenderingServer.frame_post_draw
		frames += 1
		var ld: Node = null
		for c in field.get_children():
			if c is Loading:
				ld = c
		if ld == null:
			continue
		seen = true
		if ld.has_method("debug_info"):
			info = ld.debug_info()
			maxp = maxi(maxp, int(info.get("p", -1)))
			bgf[int(info.get("bg_frame", -1))] = true
		if dir != "" and shots < 12 and frames % 2 == 0:
			get_viewport().get_texture().get_image().save_png("%s/ld_%02d.png" % [dir, shots])
			shots += 1
	_check(seen, "换图时出现读取画面")
	if swd4:
		_check(str(info.get("bg_path", "")).contains("读取"), "黑龙背景是 0258 / 0272–0275「读取」: %s" % info.get("bg_path", ""))
		_check(int(info.get("bg_qq", -1)) in [0, 1, 2, 3, 4], "背景 qq 0..4: %s" % info.get("bg_qq", -1))
		_check(Vector2(info.get("bg_size", Vector2.ZERO)) == Vector2(640, 480), "背景 640×480")
		_check(str(info.get("bar_path", "")).contains("0253"), "进度条 9070 qq 3: %s" % info.get("bar_path", ""))
		_check(Vector2(info.get("bar_pos", Vector2.ZERO)) == Vector2(200, 430), "进度条在 (200,430)")
		_check(maxp == 10 and int(info.get("bar_w", -1)) == 283, "读完进度条满 (p=%d w=%s)" % [maxp, info.get("bar_w", -1)])
		_check(bgf.has(2), "背景播到第 3 帧: %s" % str(bgf.keys()))
	print("LD frames=%d shots=%d" % [frames, shots])
	print("LD PASS" if fails.is_empty() else "LD FAIL %s" % str(fails))
	get_tree().quit()
