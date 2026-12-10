extends SceneTree
## 粒子批量绘制对比 (FxModelBatch): 空场景里按网格放程序粒子 / 特效, 固定随机种子, 按帧号截图。
## 同一命令加 / 不加 --fx-no-batch 各跑一次, 逐像素比较。要配合 Godot 的 --fixed-fps 60 (delta 恒定)
## godot --path godot --fixed-fps 60 -s res://scripts/tests/fx_batch_cmp.gd -- --bg --fx-seed=1 --pids=79,2023 --fx=8009_0 --frames=10,30,60 --out=/路径/前缀
var _cam: Camera3D
var _world: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pids: Array = []
	var fxs: Array = []
	var frames: Array = [10, 30, 60]
	var out := "/tmp/fxcmp"
	var all_model := false
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--pids="):
			pids = Array(x.substr(7).split(",")).map(func(v): return int(v))
		elif x.begins_with("--fx="):
			fxs = Array(x.substr(5).split(","))
		elif x.begins_with("--frames="):
			frames = Array(x.substr(9).split(",")).map(func(v): return int(v))
		elif x.begins_with("--out="):
			out = x.substr(6)
		elif x == "--all-model":
			all_model = true
	var FX = load("res://scripts/fx.gd")
	FX.load_db()
	var db: Dictionary = FX.get("_db")
	if all_model:   # 所有 3D 外观的粒子 (只看批量 / 回退的判定, 配合 --trace-fx-batch)
		for k in db.get("_particles", {}):
			var pp: Dictionary = db._particles[k]
			if db.get(str(pp.get("visual", "")), {}).get("kind", "") == "model":
				pids.append(int(k))
	_world = Node3D.new()
	root.add_child(_world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.05, 0.08)
	_world.add_child(env)
	_cam = Camera3D.new()
	_world.add_child(_cam)
	_cam.look_at_from_position(Vector3(0, 3.5, 9), Vector3(0, 1.0, 0))
	_cam.current = true
	await process_frame
	var items: Array = pids.map(func(v): return ["p", v]) + fxs.map(func(v): return ["f", v])
	var cols := ceili(sqrt(float(items.size())))
	for i in items.size():
		var it: Array = items[i]
		var pos := Vector3((i % cols - (cols - 1) / 2.0) * 3.0, 0.5, -(i / cols) * 3.0)
		if it[0] == "p":
			FX.spawn_particles(_world, it[1], pos, _cam)
		else:
			FX.spawn(_world, it[1], pos, Basis(), _cam)
	var f0 := Engine.get_process_frames()
	frames.sort()
	for fr in frames:
		while Engine.get_process_frames() - f0 < fr:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s_%03d.png" % [out, fr])
	var n := 0
	for e in _world.find_children("*", "FxEmitter", true, false):
		n += (e._parts as Array).size()
	print("FXCMP done particles=%d" % n)
	quit()
