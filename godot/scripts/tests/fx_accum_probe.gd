extends SceneTree
## 挂点粒子累积自查: 进地图停留, 按时刻打印 帧率 / 每帧处理耗时 / 发射器个数 / 合并倍数 / 模拟与存活粒子数 / 带 ER 的角色
## godot --path godot -s res://scripts/tests/fx_accum_probe.gd -- --bg --park-mouse --game=swd4 --map=13053 --no-music --no-video --times=30,60,120,180
## 加 --fx-exact 关掉合并发射器的封顶 (FxEmitter.eff_mult / 平均场), 即逐个照原版模拟, 对比用
func _initialize() -> void:
	change_scene_to_file("res://scenes/field.tscn")
	_run.call_deferred()


func _run() -> void:
	var times: Array = [30.0, 60.0, 120.0, 180.0]
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--times="):
			times = Array(x.substr(8).split(",")).map(func(v): return float(v))
	var t0 := Time.get_ticks_msec()
	var listed := false
	for t in times:
		var worst := 0.0
		var acc := 0.0
		var nfr := 0
		var proc := 0.0
		while (Time.get_ticks_msec() - t0) / 1000.0 < t:
			var a := Time.get_ticks_usec()
			await process_frame
			var dt := (Time.get_ticks_usec() - a) / 1000.0
			if (Time.get_ticks_msec() - t0) / 1000.0 > t - 5.0:   # 最后 5 秒的帧间隔
				acc += dt
				nfr += 1
				proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
				worst = maxf(worst, dt)
		if not listed:
			listed = true
			for ac in root.find_children("*", "FieldActor", true, false):
				var pm: Dictionary = ac.meta.get("poses", {}).get(str(ac.pose), {})
				if not pm.get("er", []).is_empty():
					print("FXPROBE actor id=%d act=%d pose=%d flags=0x%x er=%s pos=%s" % [ac.id, ac.act, ac.pose, ac.flags, str(pm.er), str(ac.global_position / 0.01)])
		var ems := root.find_children("*", "FxEmitter", true, false)
		var on := 0
		var parts := 0
		var mult_max := 0
		var mult_sum := 0
		var eff_max := 0
		for e in ems:
			if e.emitting:
				on += 1
			parts += (e._parts as Array).size()
			mult_max = maxi(mult_max, e.mult)
			mult_sum += e.mult if e.emitting else 0
			eff_max = maxi(eff_max, e.eff_mult() if e.has_method("eff_mult") else e.mult)
		print("FXPROBE t=%.0f fps=%d frame_ms_avg=%.1f frame_ms_max=%.1f process_ms_avg=%.2f emitters=%d emitting=%d mult_sum=%d mult_max=%d eff_max=%d particles=%d" % [
			t, Engine.get_frames_per_second(), acc / maxf(nfr, 1), worst, proc / maxf(nfr, 1), ems.size(), on, mult_sum, mult_max, eff_max, parts])
	quit()
