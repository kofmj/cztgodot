extends SceneTree
## 挂点粒子数量自查: 进地图后按时刻统计 FxEmitter 个数 / 发射中个数 / 存活粒子数
## godot --path godot -s res://scripts/tests/fx_er_count.gd -- --bg --game=swd4 --map=12115 --no-music --times=5,10,20,25
func _initialize() -> void:
	change_scene_to_file("res://scenes/field.tscn")
	_run.call_deferred()


func _run() -> void:
	var times: Array = [5.0, 10.0, 20.0, 25.0]
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--times="):
			times = Array(x.substr(8).split(",")).map(func(v): return float(v))
	var t0 := Time.get_ticks_msec()
	for t in times:
		while (Time.get_ticks_msec() - t0) / 1000.0 < t:
			await process_frame
		var ems := root.find_children("*", "FxEmitter", true, false)
		var on := 0
		var parts := 0
		for e in ems:
			if e.emitting:
				on += 1
			parts += (e._parts as Array).size()
		print("ERCOUNT t=%.0f emitters=%d emitting=%d particles=%d fps=%d" % [t, ems.size(), on, parts, Engine.get_frames_per_second()])
	quit()
