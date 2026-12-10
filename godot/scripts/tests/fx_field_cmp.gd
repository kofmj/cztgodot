extends SceneTree
## 地图粒子批量绘制对比: 进地图后按帧号截图 + 统计粒子数。配合 --fixed-fps 60 和 --fx-seed (同 fx_batch_cmp.gd), 加 / 不加 --fx-no-batch 各跑一次比较
## godot --path godot --fixed-fps 60 -s res://scripts/tests/fx_field_cmp.gd -- --bg --game=swd4 --map=12115 --no-music --fx-seed=1 --frames=300,900 --out=/路径/前缀
func _initialize() -> void:
	change_scene_to_file("res://scenes/field.tscn")
	_run.call_deferred()


func _run() -> void:
	var frames: Array = [300, 900]
	var out := "/tmp/fxfield"
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--frames="):
			frames = Array(x.substr(9).split(",")).map(func(v): return int(v))
		elif x.begins_with("--out="):
			out = x.substr(6)
	var f0 := Engine.get_process_frames()
	frames.sort()
	for fr in frames:
		while Engine.get_process_frames() - f0 < fr:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s_%04d.png" % [out, fr])
		var parts := 0
		for e in root.find_children("*", "FxEmitter", true, false):
			parts += (e._parts as Array).size()
		print("FXFIELD frame=%d particles=%d" % [fr, parts])
		var f: Node = current_scene
		var pts := {}
		for e in root.find_children("*", "FxEmitter", true, false):
			pts[str(Vector3i(f.to_game(e._emit_point())))] = true
		print("FXFIELD player=%s emit_points=%s" % [(Vector3i(f.player.gpos) if f.player else null), pts.keys()])
	quit()
