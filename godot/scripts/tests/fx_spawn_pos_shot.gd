extends SceneTree
## 程序粒子位置自查 (Fx.spawn_particles 发射点): 进地图后在主角头顶生成粒子, 截图。
## --ref 时改用挂点发射 (field.spawn_particles_at, 发射器在原点, 作对照)
## godot --path godot -s res://scripts/tests/fx_spawn_pos_shot.gd -- --bg --map=12201 --sd --no-music --pid=2023 --out=截图.png [--ref]
func _initialize() -> void:
	change_scene_to_file("res://scenes/field.tscn")
	_run.call_deferred()


func _run() -> void:
	var pid := 2023
	var out := ""
	var ref := false
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--pid="):
			pid = int(x.substr(6))
		elif x.begins_with("--out="):
			out = x.substr(6)
		elif x == "--ref":
			ref = true
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 8000:
		await process_frame
	var f: Node = current_scene
	var g: Vector3 = f.player.gpos + Vector3(0, 150, 0)
	if ref:
		f.spawn_particles_at(pid, g)
	else:
		load("res://scripts/fx.gd").spawn_particles(f._world, pid, f.to_world(g), f._cam3d)
	print("FXPOS pid=%d g=%s world=%s ref=%s" % [pid, g, f.to_world(g), ref])
	for t in [0.3, 0.8]:
		var t1 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t1 < int(t * 1000.0) - (300 if t > 0.5 else 0):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s_%.1f.png" % [out.get_basename(), t])
	quit()
