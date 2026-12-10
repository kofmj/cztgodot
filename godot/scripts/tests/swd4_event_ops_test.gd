extends SceneTree
## 黑龙事件指令 (任务 E 新接的那批) 逐条验收: 进 12115 (接物小游戏所在地图), 用自造的指令序列跑 EventVM, 检查角色 / 地图状态 → EVOPS PASS / FAIL
## godot --path godot -s res://scripts/tests/swd4_event_ops_test.gd -- --bg --park-mouse --game=swd4 --no-music --no-encounter --map=12115 --pos=7050,1001,5150 [--out=截图目录]

var out := ""
var _started := false
var fails: Array = []
var f
var S


func _process(_d: float) -> bool:
	if _started:
		return false
	_started = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	_run.call_deferred()
	return false


func _check(ok: bool, what: String) -> void:
	print("EVOPS %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _shot(name: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name))
	print("EVOPS shot ", out.path_join(name))


## 自造指令序列: 每条 [指令名, 操作数...], 位置按下标编号; 跳转目标写成下标
func _vm(code: Array, owner := 0xff02):
	var vm = load("res://scripts/field/event_vm.gd").new(f, 1, owner)
	vm.code = []
	vm.at = {}
	for i in code.size():
		vm.code.append([i] + code[i])
		vm.at[i] = i
	return vm


func _exec(code: Array, owner := 0xff02):
	var vm = _vm(code, owner)
	await vm.run()
	return vm


func _run() -> void:
	S = root.get_node("State")
	change_scene_to_file("res://scenes/field.tscn")
	await _wait(6.0)
	f = current_scene
	_check(f != null and f.player != null, "进图 12115")
	if f == null or f.player == null:
		_finish()
		return
	var npc = f.actor(2501)
	_check(npc != null, "角色 2501 在场")
	if npc == null:
		_finish()
		return
	# ---- 0xa8 play_actor_action: 非循环动作播完换成第 3 个操作数 ----
	var q := -1
	for k in npc.meta.get("poses", {}):
		var pm: Dictionary = npc.meta.poses[k]
		if not pm.get("loop", false) and int(k) > 0 and int(pm.ticks) > 3 and int(pm.ticks) < 120:
			q = int(k)
			break
	_check(q > 0, "2501 有非循环动作 %d" % q)
	await _exec([["play_actor_action", 2501, q, 0]])
	_check(npc.pose == q and npc.next_pose == 0 and npc.flags & 0x20, "0xa8 播 %d, 下一个 0, +0x1a4 |= 0x20" % q)
	await _wait(float(npc.pose_len) / 35.0 + 0.4)
	_check(npc.pose == 0 and npc.next_pose == -1 and int(S.actor_rec(2501).get("pose", -1)) == 0, "0xa8 播完换回动作 0 并写记录")
	# ---- 0x16 set_anim_speed ----
	await _exec([["set_anim_speed", 2501, 2]])
	var t0 = npc.pose_tick
	await _wait(0.5)
	_check(npc.frame_hold == 2, "0x16 frame_hold = 2")
	npc.play(q)
	_check(npc.frame_hold == 2, "0x16 换动作后保留")
	# ---- 0xa5 set_actor_scale ----
	await _exec([["set_actor_scale", 2501, 30]])
	_check(is_equal_approx(npc.scale.x, 1.3) and is_equal_approx(float(S.actor_rec(2501).scale_k), 0.3), "0xa5 缩放 1.3 (k 0.3 记进记录)")
	await _exec([["set_actor_scale", 2501, 0]])
	# ---- 0x6e actor_move_to / 0x70 if_actor_stopped_goto ----
	var thing = f.actor(2502)
	_check(thing != null, "角色 2502 在场")
	if thing:
		f.set_actor_hidden(2502, false)
		f.place_actor(2502, Vector3(7050, 1060, 5800))
		await _exec([["actor_move_to", 2502, 6800, 1001, 5300, 8, 0]])
		_check(thing.flags & 0x1000000 != 0, "0x6e 置 0x1000000")
		var peak := [thing.gpos.y]
		var vm = _vm([["if_actor_stopped_goto", 2502, 3], ["wait", 2], ["goto", 0], ["end"]])
		var tw := Time.get_ticks_msec()
		var watch := func():
			while not vm.stopped:
				peak[0] = maxf(peak[0], thing.gpos.y)
				await process_frame
		watch.call()
		await vm.run()
		var dt := (Time.get_ticks_msec() - tw) / 1000.0
		_check(absf(thing.gpos.y - 1001) < 0.01 and thing.gpos.distance_to(Vector3(6800, 1001, 5300)) < 12.0 and not (thing.flags & 0x1000000), "0x6e 落地 y = 终点 y, xz 停在 n/T 处 %s, 0x70 停下后跳转 (%.2f 秒)" % [str(thing.gpos.round()), dt])
		_check(peak[0] > 1060 + 20, "0x6e 抛物线最高点 %.0f > 起点" % peak[0])
		# ---- 0x71 碰撞: 放到主角身上 ----
		f.place_actor(2502, f.player.gpos)
		await _exec([["actor_move_to", 2502, 6800, 1001, 5300, 8, 0]])
		var vm2 = await _exec([["if_actors_collide_goto", 2502, 1, 2], ["set_flag", 3999], ["end"]])
		_check(not S.test_flag(3999) and not (thing.flags & 0x1000000) and thing.arc.is_empty(), "0x71 重叠 → 两者清移动并跳转")
		f.place_actor(2502, Vector3(7050, 1060, 5800))
		await _exec([["if_actors_collide_goto", 2502, 1, 2], ["set_flag", 3999], ["end"]])
		_check(S.test_flag(3999), "0x71 不重叠 → 不跳")
		S.set_flag(3999, false)
	# ---- 0x72 set_move_params ----
	var p0: Vector3 = f.player.gpos
	await _exec([["set_move_params", int(p0.x) - 10, int(p0.z) - 10, int(p0.x) + 10, int(p0.z) + 10, 1]])
	var moved_out: bool = f._map_move(f.player, Vector3(50, 0, 0))
	_check(not moved_out and f.player.gpos.distance_to(p0) < 0.1, "0x72 主控出不了矩形")
	await _exec([["set_move_params", 0, 0, 0, 0, 0]])
	_check(f.move_box.is_empty(), "0x72 w=0 解除")
	# ---- 0x130 if_actor_var_le_goto ----
	S.set_actor_var(2501, 2, 5)
	await _exec([["if_actor_var_le_goto", 2501, 2, 5, 2], ["set_flag", 3998], ["end"]])
	_check(not S.test_flag(3998), "0x130 5 ≤ 5 跳")
	await _exec([["if_actor_var_le_goto", 2501, 2, 4, 2], ["set_flag", 3998], ["end"]])
	_check(S.test_flag(3998), "0x130 5 ≤ 4 不跳")
	S.set_flag(3998, false)
	# ---- 0x74 add_text_list + %F ----
	var vm3 = _vm([["add_text_list", "0"], ["add_text_list", "不雠"], ["add_text_list", "投我"]])
	await vm3.run()
	_check(vm3._expand_text_list("A%F0%F1%F2B") == "A不雠投我B", "0x74 / %%F 展开: %s" % vm3._expand_text_list("A%F0%F1%F2B"))
	# ---- 0x86 / 0x4c / 0x4d / 0x88 / 0xa6 / 0x3b ----
	await _exec([["set_camera_fov", 6000], ["camera_angle_mode", 2], ["camera_distance_mode", 2], ["set_move_speed", 3], ["reset_frame_rate"], ["sync_player_angle"], ["player_free", 1]])
	_check(is_equal_approx(f.cam.view_dist, 6000.0), "0x86 视距 6000")
	_check(is_equal_approx(f.heading_lock, f.player.facing) and f.player_free, "0xa6 锁朝向 / 0x3b 事件中可走")
	await _exec([["player_free", 0], ["set_camera_fov", 10000]])
	f.heading_lock = -1.0
	# ---- 0x87 / 0x8d / 0x9f + 事件结束复位 ----
	npc.flags |= 0x2000
	npc.flags &= ~0x1000
	npc.play(q)
	npc.next_pose = -1
	npc._hold_lock = false
	npc.set_meta("talk_saved", true)
	npc.saved_facing = 90.0
	npc.set_facing(200.0)
	await _exec([["set_self_flag_66d", 0], ["end"]], 2501)
	_check(is_equal_approx(npc.facing, 90.0) and npc.pose == 0, "0x9f = 0 → 结束时直接转回 90°, 动作复位 0 (朝向 %.0f 动作 %d)" % [npc.facing, npc.pose])
	npc.play(q)
	npc.set_facing(200.0)
	npc.flag_66d = 1
	await _exec([["set_actor_flag_1a8", 2501], ["end"]], 2501)
	_check(npc.pose == q and is_equal_approx(npc.facing, 200.0) and npc.st1a8 & 1, "0x87 → 结束时不复位动作 / 朝向")
	npc.flag_66d = 2   # 不转回 (转身中会播动作 8)
	await _exec([["clear_actor_flag_1a8", 2501], ["set_actor_flag_1000", 2501, 1]])
	_check(npc.st1a8 & 1 == 0 and npc.flags & 0x1000 and int(S.actor_rec(2501).get("flags", 0)) & 0x1000, "0xaa 清 bit0, 0x8d 置 0x1000 (记录同步)")
	await _exec([["end"]], 2501)
	_check(npc.pose == q, "0x1000 → 结束时动作不复位")
	await _exec([["set_actor_flag_1000", 2501, 0]])
	# ---- 0xa0 ----
	await _exec([["set_actor_flag_200000", 2501]])
	_check(npc.flags & 0x200000, "0xa0 置 0x200000")
	npc.walk_to(npc.gpos + Vector3(30, 0, 0), 8.0)
	await _wait(0.4)
	_check(not (npc.flags & 0x200000), "路径走完清 0x200000")
	# ---- 画面: 0x34 场景色 / 0x9a 粒子 / 0x8f 遮罩 ----
	f.cam.set_target(f.player.gpos + Vector3(0, 100, 0))
	await _wait(1.0)
	await _shot("evops_before.png")
	await _exec([["set_screen_color", 84, 98, 130]])
	_check(f.world_tint == Color8(84, 98, 130), "0x34 场景色")
	await _wait(0.3)
	await _shot("evops_tint.png")
	await _exec([["set_screen_color", 255, 255, 255]])
	var before: int = f._world.find_children("*", "", true, false).filter(func(n): return n.get_script() != null and str(n.get_script().resource_path).ends_with("fx_emitter.gd")).size()
	await _exec([["play_effect_at_actor", 1, 3022]])
	var after: int = f._world.find_children("*", "", true, false).filter(func(n): return n.get_script() != null and str(n.get_script().resource_path).ends_with("fx_emitter.gd")).size()
	_check(after > before, "0x9a 粒子 3022 出现 (%d → %d)" % [before, after])
	f.cam.set_distance(450.0)
	await _wait(0.2)
	await _wait(0.25)
	await _shot("evops_fx.png")
	for i in 4:
		await _exec([["play_effect_at_actor", 1, 3022]])
		await _wait(0.25)
	await _shot("evops_fx2.png")
	var vm4 = _vm([["wait_signal_8f", 0, 255, 40], ["end"]])
	var tt := Time.get_ticks_msec()
	await vm4.run()
	_check(f._ov8f != null and is_equal_approx(f._ov8f.color.a, 1.0) and Time.get_ticks_msec() - tt > 100, "0x8f 0 → 255 每帧 40 (%d ms)" % (Time.get_ticks_msec() - tt))
	await _shot("evops_8f.png")
	await _exec([["wait_signal_8f", 255, 0, 255]])
	_check(not f._ov8f.visible, "0x8f → 0 后不画")
	_finish()


func _finish() -> void:
	print("EVOPS %s (%d 项失败)" % ["PASS" if fails.is_empty() else "FAIL", fails.size()])
	quit()
