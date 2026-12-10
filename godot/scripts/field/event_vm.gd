class_name EventVM
extends RefCounted
## 原版事件脚本解释器 (talks*.gll; exe 主循环 0x405fcd)。指令语义见 tools/disasm_script.py 的 OPS 表 (每条有处理函数地址)
## 代码来自 extracted/game/events/*.json (tools/export_game.py): [位置, 指令名, 操作数...], 跳转已换算成脚本内位置
## 坐标为地图 MAP 坐标 (游戏单位); 时间: wait 与 text 的显示时间单位 10 毫秒; 动作 / 移动 / 镜头按 35 帧/秒

const SYSTEM_ACTOR := 0xff02
## 对复刻没有可见效果的指令 (字距 / 行距、碰撞占位格、内部标志位等)
const IGNORED := ["nop", "set_anim_speed", "reset_anim_speed", "text_color",
	"script_begin", "script_end", "set_actor_flag_1a8", "set_actor_flag_1000",
	"set_self_flag_66d", "crossfade_speed", "window_skin", "reset_frame_rate"]

var field: Node
var eid := 0
var owner := SYSTEM_ACTOR
var code: Array = []
var at := {}                     # 位置 → 下标
var pc := 0
var caption := ""
var win_color := Color(10 / 255.0, 10 / 255.0, 10 / 255.0, 150 / 255.0)
var move_speed := 8.0
var cam_nowait := false
var cam_batch := false
var restore_snap := false        # 0x8c: 下一条 0x73 瞬间恢复
var music_fade := 0
var next_event := -1             # call_event 转入的事件
var stopped := false
var trace := false
## 黑龙 0x74 add_text_list 的文字表 (全局 [0xa35588], 计数 [0xa35cbc]; 事件结束清计数)
static var text_list: Array = []
static var text_list_n := 0
var path_cam_h := 0.0            # 黑龙 0xab → 下一条 0x89 的镜头跟随高度 [0x55ecf0]
var _steps := 0


func _init(f: Node, event_id: int, owner_actor := SYSTEM_ACTOR) -> void:
	field = f
	eid = event_id
	owner = owner_actor
	code = field.event_code(event_id)
	for i in code.size():
		at[int(code[i][0])] = i
	trace = OS.get_cmdline_user_args().has("--trace-events")


func _jump(pos: int) -> void:
	if at.has(pos):
		pc = at[pos]
	else:
		push_warning("事件 %d 跳转目标 %d 不在指令边界" % [eid, pos])
		stopped = true


func _wait_until(cond: Callable, timeout := 60.0) -> void:
	var t0 := Time.get_ticks_msec()
	while not stopped and is_instance_valid(field) and not field.aborted and not cond.call():
		if field.fast_forward():
			return
		await field.get_tree().process_frame
		if Time.get_ticks_msec() - t0 > timeout * 1000.0:
			push_warning("事件 %d @%d 等待超时" % [eid, int(code[pc - 1][0])])
			return


var wait_info := ""   # 自动通关看门狗诊断: 当前在等什么


func _sleep(sec: float) -> void:
	var t := 0.0
	while t < sec and not stopped and not field.fast_forward():
		await field.get_tree().process_frame
		t += field.get_process_delta_time()
		wait_info = "sleep t=%.2f/%.2f dt=%.4f in_tree=%s" % [t, sec, field.get_process_delta_time(), field.is_inside_tree()]
	wait_info = ""


func _actor(id: int) -> FieldActor:
	return field.actor(id)


func _cam_wait(channel := -1) -> void:
	if cam_nowait:
		if not cam_batch:
			await field.get_tree().process_frame
		return
	if channel >= 0 and State.is_swd4():
		await _wait_until(func(): return field.cam.channel_arrived(channel), 15.0)
		return
	await _wait_until(func(): return field.cam.arrived(), 15.0)


func run() -> void:
	while not stopped and pc < code.size():
		var ins: Array = code[pc]
		pc += 1
		_steps += 1
		if _steps % 400 == 0:
			await field.get_tree().process_frame
		if trace:
			print("EV %d @%d t=%.1f %s" % [eid, int(ins[0]), Time.get_ticks_msec() / 1000.0, str(ins.slice(1))])
		await _exec(ins)
		if not is_instance_valid(field) or field.aborted or not field.is_inside_tree():
			stopped = true


func _exec(ins: Array) -> void:
	var op: String = ins[1]
	var a := ins.slice(2)
	if op not in ["end", "goto", "if_flag_goto", "if_not_flag_goto", "if_all_flags_goto", "if_any_flag_goto", "set_flag",
			"clear_flag", "if_actor_var_ge_goto", "if_actor_var_eq_goto", "if_item_goto", "if_money_ge_goto", "call_event"]:
		field.event_took_control = true   # 真正的演出 / 操作 (只做判断跳转的事件不打断主角动作)
	if op == "script_end" and eid == 7294 and int(ins[0]) == 178:
		# 原版 script_end (0x407974) 不结束脚本, 取指继续往下 (2126 等 9 个支线靠这个从前情接到选项)
		# 唯一例外: 7294 进曲沃城的分支后面紧跟「不能离开」分支, 落下去会把主角往离宫入口的坐标走
		# 原版字节里没找到停在这里的机制, 这一处是有意偏离, 未与原版对照
		stopped = true
		return
	if op in Sw4Facility.OPS and State.is_swd4():   # 黑龙 0x122–0x125: 天书设施链表 [0xedf884] 的槽位 (见 Sw4Facility)
		var sj := Sw4Facility.event_op(op, a)
		if sj >= 0:
			_jump(sj)
		return
	if State.is_swd4() and await _exec_swd4(op, a):   # 黑龙先查 (IGNORED 里有几条黑龙要做的, 见 _exec_swd4)
		return
	if op in IGNORED:
		return
	match op:
		"data":
			_jump(int(a[0]))
		"end":
			stopped = true
		"goto":
			_jump(int(a[0]))
		"if_flag_goto":
			if State.test_flag(int(a[0])):
				_jump(int(a[1]))
		"if_not_flag_goto":
			if not State.test_flag(int(a[0])):
				_jump(int(a[1]))
		"if_all_flags_goto":
			if (a[0] as Array).all(func(f): return State.test_flag(int(f))):
				_jump(int(a[1]))
		"if_any_flag_goto":
			if (a[0] as Array).any(func(f): return State.test_flag(int(f))):
				_jump(int(a[1]))
		"set_flag":
			State.set_flag(int(a[0]), true)
		"clear_flag":
			State.set_flag(int(a[0]), false)
		"wait":
			await _sleep(int(a[0]) * 0.01)
		"window_color":
			win_color = Color(a[1] / 255.0, a[2] / 255.0, a[3] / 255.0, a[0] / 255.0)
		"set_caption":
			caption = field.person_name(int(a[0]))
		"text_char_spacing":
			Dialog.char_spacing = int(a[0])
		"text_line_spacing":
			Dialog.line_spacing = int(a[0])
		"text":
			field.dialog.show_text(int(a[0]) if int(a[0]) != 0 else 0xff01, a.slice(1, 10), str(a[10]), win_color, caption,
				Dialog.char_spacing, Dialog.line_spacing)
			caption = ""
		"wait_text":
			var who := int(a[0]) if int(a[0]) != 0 else 0xff01
			await _wait_until(func(): return not field.dialog.is_open(who), 3600.0)
		"close_text":
			field.dialog.close(int(a[0]))
		"menu_switch":
			var tg: Array = a[0]
			await _wait_until(func(): return field.dialog.windows.is_empty(), 3600.0)
			_jump(int(tg[clampi(field.dialog.last_choice, 0, tg.size() - 1)]))
		"random_goto":
			var tg2: Array = a[0]
			_jump(int(tg2[randi() % tg2.size()]))
		"set_act":
			var ac := _actor(int(a[0]))
			if ac:
				if State.is_swd4():
					ac.flags |= 0x20   # 黑龙 0x14 (0x40b521): 在场时 +0x1a4 |= 0x20, ACT 交给逻辑循环推进 (FieldActor._act_frozen)
				ac.set_act(int(a[1]))
			State.actor_rec(int(a[0])).act = int(a[1])
		"set_pose":
			var ac2 := _actor(int(a[0]))
			if ac2:
				ac2.clear_er()   # set_pose 先停掉挂点粒子 (0x4083cf → 0x46e16a)
				ac2.play(int(a[1]))
			State.actor_rec(int(a[0])).pose = int(a[1])
		"wait_anim":
			var ac3 := _actor(int(a[0]))
			if ac3:
				var fr := int(a[1])
				await _wait_until(func(): return ac3.anim_reached(fr), 30.0)
		"set_facing":
			var ac4 := _actor(int(a[0]))
			if ac4:
				ac4.set_facing(float(a[1]))
			State.actor_rec(int(a[0])).facing = float(a[1])
		"look_at":
			var ac5 := _actor(int(a[0]))
			var ac6 := _actor(int(a[1]))
			if ac5 and ac6:
				ac5.face_point(ac6.gpos)
		"set_move_speed":
			move_speed = float(a[0])
		"reset_move_speed":
			move_speed = 8.0
		"place_actor":
			field.place_actor(int(a[0]), Vector3(a[1], a[2], a[3]))
		"place_actor_map":
			field.place_actor_map(int(a[0]), int(a[1]), Vector3(a[2], a[3], a[4]))
		"walk_to":
			var ac7 := _actor(int(a[0]))
			if ac7:
				ac7.walk_to(Vector3(a[1], a[2], a[3]), move_speed)
		"move_to_follow_cam":
			var ac8 := _actor(int(a[0]))
			if ac8:
				ac8.walk_to(Vector3(a[1], a[2], a[3]), move_speed)
				field.cam.set_follow(ac8, Vector3(0, a[4], 0))
		"wait_move":
			var ac9 := _actor(int(a[0]))
			if ac9:
				await _wait_until(func(): return not ac9.is_moving(), 60.0)
				if field.cam.follow == ac9 and field.cutscene:
					field.cam.follow = null
		"hide_actor":
			field.set_actor_hidden(int(a[0]), true)
		"show_actor":
			field.set_actor_hidden(int(a[0]), false)
		"fade_actor_alpha":
			var ac10 := _actor(int(a[0]))
			if ac10:
				ac10.fade_alpha(int(a[1]), int(a[2]), int(a[3]))
		"wait_actor_fade":
			var ac11 := _actor(int(a[0]))
			if ac11:
				await _wait_until(func(): return not ac11.fading(), 20.0)
		"set_actor_event":
			var ac12 := _actor(int(a[0]))
			if ac12:
				ac12.event_id = int(a[1])
			State.actor_rec(int(a[0])).event = int(a[1])
		"set_actor_ai":
			var ac13 := _actor(int(a[0]))
			if ac13:
				ac13.ai = int(a[1])
			State.actor_rec(int(a[0])).ai = int(a[1])
		"change_map":
			if int(a[5]) > 0:
				field.cam.view_dist = float(a[5])   # 第 6 个参数 = 视距 [0x4e4900]
			await field.change_map(int(a[0]), Vector3(a[1], a[2], a[3]), float(a[4]))
			field.minimap.set_floor(1)   # 0x406e41: 换图后回到第 1 层
		"set_floor":
			field.minimap.set_floor(int(a[0]))
		"fade":
			# 黑龙 (0x410988 / 0x410b33): 初始化那一帧和到达目标那一帧都让出, 比苍之涛 (0x407080 同帧继续) 前后各多 1 帧
			var extra: bool = Game.profile.get("fade_yield", false)
			if extra:
				await field.get_tree().create_timer(FieldActor.TICK).timeout
			await field.fade(int(a[0]), Color(a[1] / 255.0, a[2] / 255.0, a[3] / 255.0), int(a[4]), int(a[5]))
			if extra:
				await field.get_tree().create_timer(FieldActor.TICK).timeout
		"camera_control":
			field.cutscene = int(a[0]) == 1
			State.set_flag(8051, field.cutscene)
			field.update_freeze()
		"cutscene_begin":
			field.cutscene = true
			State.set_flag(8051, true)
			field.update_freeze()
		"cutscene_end":
			field.cutscene = false
			State.set_flag(8051, false)
			field.update_freeze()
		"camera_batch_begin":
			cam_batch = true
		"camera_batch_end":
			cam_batch = false
		"camera_mode":
			for ch in 3:
				field.cam.set_mode(ch, int(a[0]))
		"camera_target_speed":
			field.cam.set_speed(0, float(a[0]))
		"camera_angle_speed":
			field.cam.set_speed(1, float(a[0]))
		"camera_distance_speed":
			field.cam.set_speed(2, float(a[0]))
		"camera_nowait":
			cam_nowait = true
		"camera_wait":
			cam_nowait = false
		"camera_target":
			field.cam.set_target(Vector3(a[0], a[1], a[2]))
			await _cam_wait(0)
		"camera_angle":
			field.cam.set_angles(float(a[0]), float(a[1]), float(a[2]), int(a[3]))
			await _cam_wait(1)
		"camera_distance":
			field.cam.set_distance(float(a[0]))
			await _cam_wait(2)
		"camera_target_actor":
			var ac14 := _actor(int(a[1]))
			if ac14:
				field.cam.set_mode(0, int(a[0]))
				field.cam.set_target(ac14.gpos + Vector3(0, a[2], 0))
		"camera_zoom":
			field.cam.zoom_kt = maxf(float(a[2]), 1.0)
			if int(a[0]) == 1:
				field.cam.zoom_k = field.cam.zoom_kt
		"wait_camera":
			await _wait_until(func(): return field.cam.arrived(), 15.0)
		"camera_restore":
			await field.camera_restore(restore_snap)
			restore_snap = false
		"set_0073_mode":
			restore_snap = true
		"play_video", "video_nowait":
			if op == "play_video":
				await field.play_video(str(a[0]))
		"play_music":
			field.play_music_track(int(a[0]), music_fade)
		"set_map_music":
			State.map_music[int(a[0])] = [int(a[1]), int(a[2]), int(a[3]), int(a[4])]
		"music_control":
			if int(a[0]) == 1:
				field.play_map_music(music_fade)
			else:
				Game.stop_music(maxf(music_fade * 0.01, 0.3))
			music_fade = 0
		"set_music_fade":
			music_fade = int(a[0])
		"play_sound":
			Game.play_sound(int(a[0]))
		"set_expression":
			var ae := _actor(int(a[0]))
			if ae:
				ae.set_expression(int(a[1]), int(a[2]))
		"set_weapon_model":
			field.set_weapon(int(a[0]), int(a[1]), int(a[2]), int(a[3]))
		"add_ani":
			field.add_ani(int(a[0]), int(a[1]), Vector3(a[2], a[3], a[4]))
		"add_ani_on_actor", "add_actor_effect":
			var aa: FieldActor = _actor(int(a[0])) if int(a[0]) != 0xff01 else field.player
			if aa:
				field.add_ani(int(a[1]), int(a[2]), aa.gpos, null, 0.0, aa if op == "add_actor_effect" else null)
		"add_ani_move":
			field.add_ani(int(a[7]), int(a[8]), Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), float(a[6]))
		"add_ani_to_actor":
			var at := _actor(int(a[3]))
			field.add_ani(int(a[5]), int(a[6]), Vector3(a[0], a[1], a[2]), at, float(a[4]))
		"del_ani":
			field.del_ani(int(a[0]), int(a[1]))
		"del_ani_wait":
			await field.del_ani(int(a[0]), int(a[1]), true)
		"wait_ani":
			await _wait_until(func(): return field.ani_done(int(a[0]), int(a[1])))
		"narration_mode":
			field.narration_mode(int(a[0]) == 1)
		"screen_shake":
			field.shake = int(a[0]) != 0
		"call_event":
			next_event = int(a[0])
			stopped = true
		"start_battle":
			await field.start_battle(int(a[0]), true)
		"if_near_actor_goto":
			var ac15 := _actor(int(a[0]))
			if ac15 and field.player and Vector2(ac15.gpos.x - field.player.gpos.x, ac15.gpos.z - field.player.gpos.z).length() <= float(a[1]):
				_jump(int(a[2]))
		"set_trigger":
			State.set_trigger(int(a[0]), int(a[1]) != 0)  # 0 = 禁用 (事件常用 set_trigger(自己, 0) 只触发一次)
		"heal_member":
			field.heal_member(int(a[0]), int(a[1]), int(a[2]), int(a[3]))
		"add_money":
			State.add_res("money", int(a[0]))
		"if_money_ge_goto":
			if State.money >= int(a[0]):
				_jump(int(a[1]))
		"give_item":
			State.give_item(int(a[0]), int(a[1]))
		"take_item":
			State.give_item(int(a[0]), -int(a[1]))
		"if_item_goto":
			if State.item_count(int(a[0])) >= int(a[1]):
				_jump(int(a[2]))
		"add_wood":
			State.add_res("wood", int(a[0]))
		"add_metal":
			State.add_res("metal", int(a[0]))
		"add_coal":
			State.add_res("coal", int(a[0]))
		"add_tech_points":
			State.add_res("tech", int(a[0]))
		"set_actor_var":
			State.set_actor_var(int(a[0]), int(a[1]), int(a[2]))
		"add_actor_var":
			State.set_actor_var(int(a[0]), int(a[1]), State.actor_var(int(a[0]), int(a[1])) + int(a[2]))
		"if_actor_var_ge_goto":
			if State.actor_var(int(a[0]), int(a[1])) >= int(a[2]):
				_jump(int(a[3]))
		"if_actor_var_eq_goto":   # 0x131: 角色变量 == 比较值则跳转
			if State.actor_var(int(a[0]), int(a[1])) == int(a[2]):
				_jump(int(a[3]))
		"clear_actor_flag3":   # 0x26: 清标志 0x8 → 重新画出模型
			var ac3 := _actor(int(a[0]))
			if ac3:
				ac3.flags &= ~0x8
			elif State.is_swd4():
				field.rec_flag(int(a[0]), 0x8, false)   # 黑龙 0x40ce7b: 不在场只改常驻表 +0x16 (0x4955e0(id, 8, 0)); 例 事件 240 把姬良搬到古墓 13004 后清 0x8
		"set_actor_flag3":   # 0x25: 置角色标志 0x8 (不画模型, 0x477fda), 同时释放角色身上的特效
			var af := _actor(int(a[0]))
			if af:
				af.flags |= 0x8
				af.clear_er()   # 0x40667b → 0x46e16a
			elif State.is_swd4():
				field.rec_flag(int(a[0]), 0x8, true)   # 黑龙 0x40cd7c: 不在场只改常驻表 (0x4955e0(id, 8, 1))
			field.clear_actor_anis(int(a[0]))
		"set_collision":   # 0x2d (0x406a11, 逆向确认): w = 0 → 置 0x40 (移动不贴地面、不查阻挡, 0x468a89), 否则清 0x40
			# (另把网格格子中心记进实例, 只在事件框触发时用到; 格子占用表从没写入过, 是死代码)
			var ac := _actor(int(a[0]))
			if ac:
				ac.flags = (ac.flags | 0x40) if int(a[1]) == 0 else (ac.flags & ~0x40)
			# 黑龙 (SWD4.exe 0x40dc80): 同 0x2e, 在场时改实例 +0x1a4 位 0x40, 并且总写常驻表 0x4955e0(id, 0x40, w == 0);
			# 不在场只写常驻表。例 机关山 2 楼升降梯 708: 关碰撞 → change_map 到 13036 → 关着碰撞下降到 y 2013 再走出去;
			# 以前只改实例, 换图后主角重建丢了 0x40, 下降那步贴不到地面停在 y 2269, 走出电梯后悬空 (脚下没有碰撞地面)。苍之涛照旧只改实例
			if State.is_swd4():
				field.rec_flag(int(a[0]), 0x40, int(a[1]) == 0)
		"set_actor_flag_80":   # 0x97 (0x408ca2): 置 / 清标志 0x80 (和 0x40 一起时不打地面下射线, 见 field._map_move)
			var a80 := _actor(int(a[0]))
			if a80:
				a80.flags = (a80.flags | 0x80) if int(a[1]) else (a80.flags & ~0x80)
		"set_ghost_move":   # 0x2e: 沿路径移动时不做碰撞 (我们的路径移动本来就不碰撞), 记下标志
			var ag := _actor(int(a[0]))
			if ag:
				ag.flags = (ag.flags | 0x4) if int(a[1]) else (ag.flags & ~0x4)
			# 黑龙 (SWD4.exe 0x40e02a): 在场时实例 +0x1a4 位 0x4 置 / 清, 且两种情况都写常驻表 +0x16 (0x4955e0(id, 4, w≠0)),
			# 不在场只写常驻表 —— 位 0x4 = 不挡路 (地图角色碰撞跳过)。例 地裂迷宫 13028 机关 5525 / 5526 给石块 5529 / 5530 置位后
			# 才通; 以前只改实例, 出图再进石块又挡路, 而机关旗标 3141 / 3142 已置、再按什么都不做 → 永远过不去。苍之涛照旧只改实例
			if State.is_swd4():
				field.rec_flag(int(a[0]), 0x4, int(a[1]) != 0)
		"actor_path_to":   # 0x89: 给角色加一段走到 (x,y,z) 的路径
			var ap := _actor(int(a[0]))
			if ap:
				ap.walk_to(Vector3(a[1], a[2], a[3]), move_speed)
		"wait_crossfade":   # 0x55: 原版等待的标志从不置位, 立即通过
			pass
		"camera_type":   # 0x49 (0x45faf9): 1 普通跟随 / 4 固定机位 (见 OrigCamera.set_type)
			field.cam.set_type(int(a[0]))
		"free_models":   # 0x6c: 释放模型缓存
			Game.clear_glb_cache()
			Game._glb_order.clear()
		"set_event_active":   # 0x36: 旗标 8052「事件进行中」
			if int(a[0]):
				State.set_flag(8052)
			else:
				State.set_flag(8052, false)
		"remove_actor_effect":   # 0x31: 移除角色身上 (ACT,QQ) 的特效
			field.clear_actor_anis(int(a[0]), "%d_%d" % [int(a[1]), int(a[2])])
		"sub_money":   # 0x101
			State.money = maxi(State.money - int(a[0]), 0)
		"add_member_magic_def":   # 0x103: 第 n 个队员的仙防增减
			var mi := int(a[0])
			var mm: int = int(State.party[mi]) if mi < State.party.size() else mi + 1
			State.member(mm).mdef = maxi(int(State.member(mm).mdef) + int(a[1]), 0)
		"if_monster_room_goto":   # 0x122 (0x407c05 → 0x4b1017): 天书住房容量 > 居民数 才跳 (没开过天书 = 没有住房 = 没空位)
			if MenuTianshu.capacity_of(State.ts_houses) > State.ts_residents.size():
				_jump(int(a[0]))
		"add_monster":   # 0x123 (0x40b54d): add_resident — 插到天书居民链表头 (闲置) + 图鉴认识度 +10
			State.ts_residents.push_front({"id": int(a[0]), "house": 0})
			Fame.add_monster(int(a[0]), 10)
		"if_has_monster_goto":   # 0x125 (0x4b11c8): 居民链表里有这个 ID (不含流放名单)
			if State.ts_residents.any(func(r): return int(r.id) == int(a[0])):
				_jump(int(a[1]))
		"set_registry_swdonline":   # 0xcd: 原版写注册表, 不需要
			pass
		"wait_turn":   # 0x77: 等平滑转身结束 (我们的转身是立即的)
			pass
		"learn_skill":   # 0xac: 队员习得技能
			var sk: Array = State.skills.get(int(a[0]), [])
			if not sk.has(int(a[1])):
				sk.append(int(a[1]))
			State.skills[int(a[0])] = sk
		"replace_item":   # 0xf9: 背包有旧物品就换成新的; 否则嬴诗的武器是旧物品就换装; 都没有就直接给新物品
			var old := int(a[0])
			var nw := int(a[1])
			var eq2: Array = State.equip.get(2, [])
			if int(State.items.get(old, 0)) > 0:
				State.give_item(old, -1)
				State.give_item(nw, 1)
			elif eq2.size() and int(eq2[0]) == old:
				eq2[0] = nw
			else:
				State.give_item(nw, 1)
		"weather_effect":   # 0x6b: 全屏粒子 (雪 / 雾, 资源 8001)
			field.set_weather(int(a[0]) != 0)
		"game_clear_save", "return_to_title":
			field.abort_to_title()
			stopped = true
		"open_shop":
			await field.open_shop(a[0])
		"open_save_menu":
			await field.open_save_menu()
		"set_battle_countdown":   # 0xa1 (0x4091c7): 连续战斗剩余场数 → 全局变量 1, 7 个有效地图, 旗标 18
			State.regs[1] = int(a[0])
			State.countdown_maps = a.slice(1, 8).map(func(x): return int(x))
			State.set_flag(18)
		_:
			if not field.warned_ops.has(op):
				field.warned_ops[op] = true
				push_warning("事件指令未实现: %s (事件 %d)" % [op, eid])


## 对白 %F<一位数字> (0x48b1e4): 计数为 0 时什么都不插; 序号 < 计数时插入该项 (到 '.' 为止, 原版 %Q 存成 '.'); 显示时一次展开 (原版每帧重画时取)
func _expand_text_list(t: String) -> String:
	var out := ""
	var i := 0
	while i < t.length():
		if t[i] == "%" and i + 2 < t.length() and t[i + 1] == "F" and t[i + 2].is_valid_int():
			var k := int(t[i + 2])
			if text_list_n > 0 and k < text_list_n and k < text_list.size():
				out += str(text_list[k])
			i += 3
			continue
		out += t[i]
		i += 1
	return out


## 黑龙 (SWD4.exe) 和苍之涛语义不同、或苍之涛没用到的指令; 处理了返回 true。地址见各条 (对照 scratchpad 逆向报告 taskD/reA、reB)
func _exec_swd4(op: String, a: Array) -> bool:
	match op:
		"end":   # 0xffff (0x4171c4): 收尾时复位发起者朝向 / 各角色动作 (field.swd4_script_end), 清文字表计数 [0xa35cbc] (0x417265)
			field.swd4_script_end(owner)
			text_list_n = 0
			stopped = true
		"play_actor_action":   # 0xa8 (0x40f9f9, a w w): 在场: 清挂点粒子 (0x49aec0), 动画块清零 (保留 ACT +0x294), +0x296 = 动作, +0x1a4 |= 0x20,
			# +0x178 = 下一个动作 | 0x8000 (播完 2O 后 0x4970b4 换过去); 不在场: 常驻表记录 +8 = 动作 (0x495840)
			var pa := _actor(int(a[0]))
			if pa:
				pa.clear_er()
				pa.flags |= 0x20
				pa.play(int(a[1]))
				pa.next_pose = int(a[2])
			else:
				State.actor_rec(int(a[0])).pose = int(a[1])
		"set_pose":   # 0x15 (0x40b631): 黑龙另清 +0x178 (0x40b7ac, 0xa8 记的下一个动作作废), 其余同苍之涛
			var sp := _actor(int(a[0]))
			if sp:
				sp.next_pose = -1
				sp.flags |= 0x20   # 0x40b780: 在场时 +0x1a4 |= 0x20 (FieldActor._act_frozen)
			return false
		"set_anim_speed":   # 0x16 (0x40b8d2): 在场时动画块 +0x7c |= 1, +0xaa = +0xac = w (每帧 w+1 tick, 换动作保留); 不在场报错
			var sa := _actor(int(a[0]))
			if sa:
				sa.set_frame_hold(int(a[1]))
		"play_effect_at_actor":   # 0x9a (0x40ec5b): 角色位置 (+0x1bc..) + 偏移 [0x55ece0..e8] 开粒子系统 w, 然后偏移清零。偏移由 0x99 设, 黑龙剧本没用 0x99
			var ea := _actor(int(a[0]))
			if ea:
				field.spawn_particles_at(int(a[1]), ea.gpos)
		"set_camera_fov":   # 0x86 (0x414e88): [0x529c7c] = w = 远裁剪面 (0x49a2b0 等每帧重建投影 0x4265b0 的 far 参数); 当帧按 far 50000 重建, 下一帧又用 w
			field.cam.view_dist = float(a[0])
		"set_screen_color":   # 0x34 (0x410832): 场景绘制色 = (R, G, B), alpha FF
			field.set_world_tint(Color8(int(a[0]) & 0xff, int(a[1]) & 0xff, int(a[2]) & 0xff))
		"set_actor_scale":   # 0xa5 (0x40f7e7, a d): +0x1dc = d / 100 (d ≠ 0), 写缩放表; 显示倍数 1 + k
			field.set_actor_scale(int(a[0]), float(a[1]) / 100.0)
		"actor_move_to":   # 0x6e (0x413215, a x y z v0 w): 抛物线移到 (x, y, z), 见 FieldActor.start_arc; w > 0 时 [0x55ecb8] = 该角色, 镜头注视它
			# (w = 0 时 [0x55ecb8] = 0 = 角色槽 0 跟镜头, 剧本里槽 0 从不被这条移动, 这里不做)
			var ma := _actor(int(a[0]))
			if ma:
				ma.start_arc(Vector3(a[1], a[2], a[3]), float(a[4]))
				ma.arc.cam = int(a[5]) > 0
		"if_actor_stopped_goto":   # 0x70 (0x4134b6): +0x1a4 没有 0x1000000 (不在 0x6e 移动中) 就跳。原版不检查角色是否在场
			var sa2 := _actor(int(a[0]))
			if sa2 == null or not (sa2.flags & 0x1000000):
				_jump(int(a[1]))
		"if_actors_collide_goto":   # 0x71 (0x413550): 0x492f70(A, 0,0,0, B) = 两者 XB 盒 (乘 1+缩放、转到朝向) 外包盒严格重叠 (0x41efc0);
			# 碰到: 两者清 0x1000000、清 +0xb4 起 0x6c 字节 (抛物线块), 跳转
			var c1 := _actor(int(a[0]))
			var c2 := _actor(int(a[1]))
			if c1 and c2 and field.box_overlap(field.actor_box(c1), field.actor_box(c2)):
				for c in [c1, c2]:
					c.flags &= ~0x1000000
					c.arc = {}
				_jump(int(a[2]))
		"set_move_params":   # 0x72 (0x4136d7): [0x55ecc0/c8/d0/d8] = x0, z0, x1, z1, [0x55ed00] = 第 5 个; = 1 时主控 (0x8000) 限制在矩形内 (0x4926eb)
			field.move_box = [float(a[0]), float(a[1]), float(a[2]), float(a[3])] if int(a[4]) == 1 else []
		"if_actor_var_le_goto":   # 0x130 (0x416e33): 在场角色的变量 (+0x16e + 2·n, 无符号) ≤ 值 就跳; 不在场报错不跳
			if _actor(int(a[0])) and State.actor_var(int(a[0]), int(a[1])) <= int(a[2]):
				_jump(int(a[3]))
		"add_text_list":   # 0x74 (0x413bca): 文字表 10 项 × 20 字节 [0xa35588], 计数 [0xa35cbc] 到 10 回 0; 内容 "0" 清空整表。对白 %F<n> 取第 n 项 (0x48b1e4)
			if str(a[0]) == "0":
				text_list.clear()
				text_list_n = 0
			else:
				while text_list.size() <= text_list_n:
					text_list.append("")
				text_list[text_list_n] = str(a[0])
				text_list_n = (text_list_n + 1) % 10
		"text":   # 0x0a: 带 %F<n> 时先展开 (文字表第 n 项, n < 计数时; 0x48b22b), 再交给通用的 text
			if not str(a[10]).contains("%F"):
				return false
			var a2 := a.duplicate()
			a2[10] = _expand_text_list(str(a[10]))
			await _exec([0, "text"] + a2)
		"set_actor_flag_200000":   # 0xa0 (0x40f178): +0x1a4 |= 0x200000 (路径走动不转向, FieldActor.NO_TURN_WALK); 路径走完清 (0x494ae3)
			var fa := _actor(int(a[0]))
			if fa:
				fa.flags |= 0x200000
		"set_actor_flag5", "set_actor_flag_1000":   # 0x2b (0x40d9b2) +0x1a4 位 0x20 / 0x8d (0x40e1c4) 位 0x1000 (交谈不转身、事件结束不复位动作);
			# w ≠ 0 置位, 0 清位; 实例和常驻表 +0x16 (0x4955e0) 都改, 不在场只改常驻表
			var mask := 0x20 if op == "set_actor_flag5" else 0x1000
			var on := int(a[1]) != 0
			var fb := _actor(int(a[0]))
			if fb:
				fb.flags = (fb.flags | mask) if on else (fb.flags & ~mask)
			field.rec_flag(int(a[0]), mask, on)
		"set_actor_flag_1a8", "clear_actor_flag_1a8":   # 0x87 (0x414f11) 置 / 0xaa (0x40fc71) 清 +0x1a8 bit0 (事件结束不复位);
			# 不在场时两条都是常驻表记录 +4 |= 1 (0x495920(id, 1), 原版如此)
			var fc := _actor(int(a[0]))
			if fc:
				fc.st1a8 = (fc.st1a8 | 1) if op == "set_actor_flag_1a8" else (fc.st1a8 & ~1)
				State.actor_rec(int(a[0])).st1a8 = fc.st1a8
			else:
				field.rec_state_set(int(a[0]))
		"set_self_flag_66d":   # 0x9f (0x40f0b0): 发起者 (VM +0x17c) 的 +0x66d = 低字节 (1 平滑转回 / 0 直接转回 / 其它不转, 见 swd4_script_end)
			var oa := _actor(owner)
			if oa:
				oa.flag_66d = int(a[0]) & 0xff
		"reset_frame_rate":   # 0x88 (0x415049): 清旗标 8012, [0x529c24..2c] = 5.0 (主控每帧移动量, 每帧移动时重算), [0x529c30] = 8.0 (路径速度), 35 帧/秒
			State.set_flag(8012, false)
			move_speed = 8.0
		"sync_player_angle":   # 0xa6 (0x40f936): [0xcae150] = 1, 主控 +0x1ac = +0x1b0; 之后走动朝向固定, 停下解除
			if field.player:
				field.heading_lock = field.player.facing
		"player_free":   # 0x3b (0x410c1c): w ≠ 0 → [0xac5278] |= 4 并清主控 +0x1a4 bit31 (事件中可走); 0 → 清 bit2
			field.player_free = int(a[0]) != 0
		"camera_angle_mode":   # 0x4c (0x411a56 → 0x483680): 角度通道插值方式 (+0x2c), 记 [0xac52b4]
			field.cam.set_mode(1, int(a[0]))
		"camera_distance_mode":   # 0x4d (0x411ab8 → 0x4836e0): 距离通道插值方式 (+0x38), 记 [0xac52b8]
			field.cam.set_mode(2, int(a[0]))
		"wait_signal_8f":   # 0x8f (0x40e74a, b b w): 第二层黑色遮罩 alpha a → b, 每帧 c; 等到达
			await field.overlay_fade(int(a[0]) & 0xff, int(a[1]) & 0xff, float(a[2]))
		"nop_stub":   # 0x68 (0x413135 → 0x41d810 空函数)
			pass
		"actor_path_to":   # 0x89 (0x4150cd, a x y z w w w): 路径速度 [0x529c30]; 走完动作 = 第 5 个、朝向 = 第 6 个 (第 7 个 = 1 平滑转);
			# 0xab 设过 [0x55ecf0] 时路径标志 |= 2: 走动中镜头注视点 = 角色位置 + (0, 值, 0) (0x49515e), 用后清 0
			var pp := _actor(int(a[0]))
			if pp:
				pp.walk_to(Vector3(a[1], a[2], a[3]), move_speed)
				pp.path_end_pose = int(a[4])
				pp.path_end_facing = float(a[5])
				pp.path_end_smooth = int(a[6]) == 1
				if path_cam_h != 0.0:
					field.cam.set_follow(pp, Vector3(0, path_cam_h, 0))
					pp.set_meta("path_cam", true)
			path_cam_h = 0.0
		"set_path_speed":   # 0xab (0x40fdae): [0x55ecf0] = w (下一条 0x89 的镜头跟随高度, 见上; 第 2 个操作数不读)
			path_cam_h = float(a[0])
		"set_facing":   # 0x18 (0x40bb02): w = 1 平滑转身 (带 0x2000 的角色转动中播动作 8), 0 直接写当前 / 目标角度
			var ac := _actor(int(a[0]))
			if ac:
				if int(a[2]) == 1:
					ac.turn_smooth(float(a[1]), 0x2000)
				else:
					ac.turn_t = -1.0
					ac.set_facing(float(a[1]))
			State.actor_rec(int(a[0])).facing = float(a[1])
		"look_at":   # 0x76 (0x413dda): 角度同苍之涛; w = 1 平滑 (0x2000 或 0x8000 播动作 8); 黑龙没有 0x46a–0x473 机关分支
			var a1 := _actor(int(a[0]))
			var a2 := _actor(int(a[1]))
			if a1 and a2:
				var d := a2.gpos - a1.gpos
				if absf(d.x) + absf(d.z) >= 0.01:
					if int(a[2]) == 1:
						a1.turn_smooth(FieldActor.facing_of(d), 0x2000 | 0x8000)
					else:
						a1.turn_t = -1.0
						a1.set_facing(FieldActor.facing_of(d))
		"turn_actor_by":   # 0x83 (0x4147f3, a d w): 重启当前动作; 目标角度 = fmod(目标角度 +0x1b4 + d, 360); w = 1 平滑
			var at := _actor(int(a[0]))
			if at:
				var base := at.turn_t if at.turning() else at.facing
				var tgt := fposmod(base + float(a[1]), 360.0)
				at.play(at.pose)
				if int(a[2]) == 1:
					at.turn_smooth(tgt, 0x2000)
				else:
					at.turn_t = -1.0
					at.set_facing(tgt)
		"wait_turn":   # 0x77: 等 +0x1a4 的转动位 (0x40000) 清掉
			var aw := _actor(int(a[0]))
			if aw:
				await _wait_until(func(): return not aw.turning(), 20.0)
		"set_actor_flag31", "clear_actor_flag31":   # 0x21 / 0x22 (0x40c813 / 0x40c8e2): +0x1a4 bit31, 同苍之涛
			var af := _actor(int(a[0]))
			if af:
				af.flags = (af.flags | 0x80000000) if op == "set_actor_flag31" else (af.flags & ~0x80000000)
		"set_reg0":   # 0x95 (0x40eb14): 全局寄存器 0 [0xb3e940] (随存档); 战斗开始 0x463564 非 0 就用它当客串友军
			State.regs[0] = int(a[0])
			State.guest_obj = int(a[0])
		"if_item_goto":   # 0x118 (0x416609 → 0x495d30): 背包 ≥ n 跳; n == 1 时 3 名队员 × 8 格装备里有也算 (苍之涛 2 人)
			var it := int(a[0])
			var hit := State.item_count(it) >= int(a[1])
			if not hit and int(a[1]) == 1:
				for mid in State.SWD4_SLOTS:
					if (State.equip.get(mid, []) as Array).has(it):
						hit = true
			if hit:
				_jump(int(a[2]))
		"artifact_exp_all":   # 0xad (0x40feba → 0x49b170): 3 名队员装备第 4、5 格的法宝记录修练等级 +0x12 += w (见 Sw4Artifact.event_add_level)
			Sw4Artifact.event_add_level(int(a[0]))
		"play_video":   # 0x5a (0x4124b4): 开播前记下当前音乐、立刻停掉 (0x500e20(4,1,0)); 播完从头重放原来那首 (续播位置未确认)
			var mf: String = Game._music_file
			Game.stop_music(0.0)
			await field.play_video(str(a[0]))
			if mf != "":
				Game._music_file = ""
				Game.play_music(mf, 0.0)
		"game_clear_save":   # 0xa9 (0x40fc1e): 只置 [0xc0f67a] = 1 并写 fame.dat (0x471220), 不回标题 (苍之涛还清两块记录)
			Sw4Fame.clear = 1
			Sw4Fame.write_file()
		"camera_eye_pos":   # 0x48 (0x411858): 地图标志 0x100 时眼睛 = (x, 主角 y + 1400, z) 并记成固定机位; 否则直接设
			var e := Vector3(a[0], a[1], a[2])
			if field.map_flags() & 0x100 and field.player:
				e.y = field.player.gpos.y + float(Game.profile.get("eye_rise", 1400.0))
				field.fixed_eye = e
			field.cam.set_eye(e)
		"camera_eye_mode":   # 0x4e: 机位插值方式 (+0x44); 插值速率 (0x41f120) 未确认, 现在一律瞬切
			field.cam.eye_mode = int(a[0])
		"save_view_state":   # 0xa2 (0x40f32d)
			field.save_view_state()
		"restore_view_state":   # 0xa3 (0x40f436)
			await field.restore_view_state()
		"wait_flag_a83cec":   # 0xa4 (0x40f750 → 0x49ec10): 怪物召唤界面 (MAPS.DAT 第 24 段, 旗标 8015 期间主角不动), 关了才前进
			var sm := SummonSwd4.new()
			sm.field = field
			field.add_child(sm)
			await sm.closed
		"nop_a7":   # 0xa7 (0x40f9a6): 0x471a50(1, 1, 0) — 装着 x41a 0x37 法宝的队员成长计数 +1 并结算 (Sw4Artifact)
			Sw4Artifact.count(1, 1, 0)
		"op_00c7":   # 0xc7 (0x41592d → 0x488e90(w)): 模式 11 大地图选点 (WorldMapSwd4); 剧本里 0xc7 之后都只有 return
			var wm_ev: int = await WorldMapSwd4.run(field, int(a[0]))
			if wm_ev > 0:
				next_event = wm_ev   # 0x489685: 角色 0xff01 执行节点事件 (7360…)
				stopped = true
		_:
			return false
	return true
