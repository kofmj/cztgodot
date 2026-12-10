extends SceneTree
## 合并发射器封顶 (FxEmitter.eff_mult / 平均场) 的画面对比: 空场景里放一个冻结的程序粒子发射器, 直接设合并倍数 mult = N,
## 按帧号截图。同一命令加 --fx-exact (逐个模拟, 原版做法) / 不加各跑一次, 换 --fx-seed 再跑一次 exact 作噪声基线, 逐像素统计比较。
## 要配合 --fixed-fps 60 (delta 恒定)
## godot --path godot --fixed-fps 60 -s res://scripts/tests/fx_mult_cmp.gd -- --bg --game=swd4 --pid=108 --mult=10000 --frames=60,66,72 --fx-seed=1 --out=/路径/前缀
var _cam: Camera3D
var _world: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pid := 108
	var mult := 1000
	var frames: Array = [60]
	var out := "/tmp/fxmult"
	var dist := 3.0
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--pid="):
			pid = int(x.substr(6))
		elif x.begins_with("--mult="):
			mult = int(x.substr(7))
		elif x.begins_with("--frames="):
			frames = Array(x.substr(9).split(",")).map(func(v): return int(v))
		elif x.begins_with("--out="):
			out = x.substr(6)
		elif x.begins_with("--dist="):
			dist = float(x.substr(7))
	var FX = load("res://scripts/fx.gd")
	FX.load_db()
	_world = Node3D.new()
	root.add_child(_world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.05, 0.08)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_world.add_child(env)
	_cam = Camera3D.new()
	_cam.fov = 27.0
	_world.add_child(_cam)
	_cam.look_at_from_position(Vector3(0, dist * 0.7, dist), Vector3(0, 0, 0))
	_cam.current = true
	await process_frame
	var em = FX.spawn_particles(_world, pid, Vector3.ZERO, _cam)
	em.freeze()
	em.mult = mult
	if em.multimesh and em._vis_key == "":
		em.multimesh.instance_count = maxi(int(em.p.get("count", 20)), 1) * em.eff_mult()
	var f0 := Engine.get_process_frames()
	frames.sort()
	var t0 := Time.get_ticks_msec()
	for fr in frames:
		while Engine.get_process_frames() - f0 < fr:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s_%04d.png" % [out, fr])
	print("FXMULT pid=%d mult=%d eff=%d live=%d mf_nodes=%d ms=%d" % [pid, em.mult, em.eff_mult(), (em._parts as Array).size(),
		(em._mf_nodes as Array).size(), Time.get_ticks_msec() - t0])
	quit()
