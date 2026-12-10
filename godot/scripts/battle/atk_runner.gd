class_name AtkRunner
extends Node
## 执行一段 ATK 招式演出 (ATK VM 0x446feb; 步骤由 tools/skill_catalog.steps_of 导出, 语义同技能预览)
## 伤害结算 (0x443cd8): 特效或施术者动作的 'd' 记号 → 对该目标完整结算一次; 'e' 记号 → 只播受击反应;
## ATK 0x16 hit → 对全部目标结算; 整段结束时还没结算过的目标补结算一次 (特效没有 d 记号时原版在特效结束时结算)
## 命中: roll (0x74) 为每个目标判定, if_hit (0x75) 按第一个目标的结果跳转 (闪避时跳过火花等命中特效)

signal finished

static var TICK := 1.0 / 35.0   # 招式脚本 / 动作计时的逻辑帧长, 战斗中 1/27 (见 FieldActor.TICK)

var bt: Node                     # Battle
var caster: BattleUnit
var atk_owner: BattleUnit   # 真正的施术者 (caster 在 0x8e 换执行者期间会临时换成别的单位)
var targets: Array = []          # [BattleUnit]
## false = 只演出不结算 (法宝、起咒、开场演出): 目标照常给镜头 0x2a / 特效「对目标」/ 移动用, 只是 d / e 记号和 hit 不结算、不播受击
## (以前不结算的做法是把目标清空, 0x2a 对准目标失效 —— 火眼金睛的镜头停在开场位置, 车芸本体离镜头不到 2 米, 脸被近裁剪面切掉, 露出后脑勺的头发内侧)
var settle := true
var act: Dictionary = {}         # 动作记录 (武器 / 法术 / 道具)
var crit := false
var steps: Array = []
var results := {}                # 目标 → 命中结果 (1 / 0 / 5)
var settled := {}                # 目标 → 已结算次数
var fx := {}                     # "id_sub" → Fx
## 命中记号按执行者分开记 (ATK 0x70 set_actor_mode: 云狐招式里有一段由车芸本体做动作, 两边的动作和记号各自独立):
##   slot 0 = 施术者本体 (云狐的道具动作等改由车芸本体做时, 记号也取车芸的), slot 1 = 模式 1 下的车芸本体
var _slots := [{"marks": [], "actor": null, "done": {}}, {"marks": [], "actor": null, "done": {}}]
var _offset := [0, 0, 0]
var _fx_hit := {}                # 黑龙 0x4d: "id_sub" → 特效播到 d / e 记号 (节点 +0x1e8)
## 黑龙 +0x186c「本招跑出去过」: 只有 set_state(0x38) 置 1 (0x451b00, ATK 0x0E / 0x32 / 0x51 跑向目标);
## 0x39 落地 (0x454dfa) / 0x3a 冲回原位结束 (0x4552ce) / 回待机 0x451db0 (0x451e9a) 清 0。ATK 0x0F 回原位按它分两支 (0x454d50)
var _sw_moved := false
## 黑龙 0x50 [0x96a624]: 下一条粒子的 y 用位置 y (不换成身体中点); 0x06 / 0x07 用后清 0
var _sw_keep_y := false
## 黑龙 0x06 被 [0x969c14] 跳过时偏移没清 (0x46d4e3 直接 +8): 下一条粒子之前没有新的 0x34 就接着用 (导出时已按「用后清 0」处理, 见 skill_catalog fresh)
var _sw_carry_off: Variant = null
## 黑龙执行器 0x4656b0 按指令号 (+0x1834) 每帧给施术者的底动作, 和 ATK 并行跑 (ATK 0x15 set_pose 写的 +0x1838 非 0 时用它代替):
## 2 奇术 / 3 武术 / 9 机关 / 0xd 攻击(5300) / 0x17 双重 → 0x4554e0 动作 0x1a, 4 物品 → 0x20; 1 普攻 → 0x455330 动作 0x19;
## 6 绝技 (0x4556f0) 只用 +0x1838, 没有底动作。动作选择只看指令号, 不看招式记录、不分角色。
## ATK 0x10 wait_mark any 等的 [0x969290] 就是这个动作的记号位 (0x4554e0 的返回值); 动作缺失返回 −1, 等待立即通过
const SW_BASE_POSE := {1: 0x19, 2: 0x1a, 3: 0x1a, 4: 0x20, 9: 0x1a, 0xd: 0x1a, 0x17: 0x1a}

var _sw_base := -1


## 黑龙跑向目标 (状态 0x38: ATK 0x0E / 0x32 / 0x51) 到位时 0x4548a0 收尾 (0x454d04–0x454d2c): 清 +0x1838 (ATK set_pose 设的动作),
## 状态 +0x1834 恢复成进跑步前存的 +0x1836 (= 指令号, set_state 0x451ac9 保存)。下一帧执行器 0x4656b0 又按指令号走 0x455330 / 0x4554e0,
## 重新播底动作 0x19 / 0x1a / 0x20 (动作号和当前不同就从头播)。以前只在 ATK 开头播一次, 跑完停在跑步动作上, wait_mark any 拿跑步动作的
## 帧号比底动作的记号立刻通过 —— 敌人普攻 (脚本里没有 set_pose) 看不到出手动作 (用户反馈)。
## 跳回 (0x454e2e) / 冲回原位 (0x455317) 结束是回待机状态 0, 不走这里
func _sw_after_run(st: Dictionary) -> void:
	if not State.is_swd4() or str(st.get("to", "")) != "target" or st.get("fig", false) or caster != atk_owner:
		return
	if _sw_base >= 0 and caster.actor and caster.actor.has_pose(_sw_base):
		_play(_sw_base)
		_slots[0].done.clear()


## 调试: --atk-shot=<目录> 时, ATK set_pose 的动作开始 / 一半 / 播完前各存一张截图 (<目录>/<序号>_<施术者>_p<动作>_<start|mid|end>.png)
static var _dbg_shot_n := 0


func _dbg_pose_shots(p: int) -> void:
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--atk-shot="):
			dir = a.get_slice("=", 1)
	if dir == "" or not caster or not is_instance_valid(caster.actor):
		return
	var ca: FieldActor = caster.actor
	var who := caster.name
	DirAccess.make_dir_recursive_absolute(dir)
	_dbg_shot_n += 1
	var n := _dbg_shot_n
	for k in [["start", 0.0], ["mid", 0.5], ["end", 1.0]]:
		var want: float = (ca.pose_len - 1) * float(k[1])
		while is_instance_valid(ca) and ca.pose == p and ca.pose_tick < want:
			await get_tree().process_frame
		if not is_instance_valid(ca) or ca.pose != p:
			return
		await RenderingServer.frame_post_draw
		var path := "%s/%d_%s_p%d_%s.png" % [dir, n, who, p, k[0]]
		get_viewport().get_texture().get_image().save_png(path)
		print("ATKSHOT %s tick=%.1f/%d f=%d t=%.3f" % [path, ca.pose_tick, ca.pose_len, Engine.get_process_frames(), Time.get_ticks_msec() / 1000.0])


func run() -> void:
	atk_owner = caster
	if State.is_swd4():
		var bp := int(SW_BASE_POSE.get(int(act.get("_cmd", 0)), -1))
		_sw_base = bp
		if bp >= 0 and caster.actor and caster.actor.has_pose(bp):
			_play(bp)   # 脚本里的 pose 步骤随后立刻覆盖 (= +0x1838 优先)
			if OS.get_cmdline_user_args().has("--trace-events"):
				print("ATK_BASE %s cmd=%d pose=%d len=%d marks=%s" % [caster.name, int(act.get("_cmd", 0)), bp, caster.actor.pose_len, str(_slots[0].marks)])
	var pending := 0.0
	var pending_fig := 0.0   # 模式 1 下车芸本体动作的剩余时长: 和施术者本体的动作各自计时, 互不等待
	var i := 0
	while i < steps.size():
		var st: Dictionary = steps[i]
		i += 1
		# 0x8e 换执行者: 动作 / 移动 / 特效由那个单位做 (例 墨衡的机关臂), 结算仍算施术者的
		var eu: BattleUnit = atk_owner
		if st.has("actor") and int(st.actor) < bt.units.size():
			var cand: BattleUnit = bt.units[int(st.actor)]
			if cand and cand.actor and not cand.dead:
				eu = cand
		if eu != caster:
			caster = eu
			_slots[0].actor = caster.actor
		if OS.get_cmdline_user_args().has("--trace-events"):
			var ca0: FieldActor = caster.actor if caster and is_instance_valid(caster.actor) else null
			print("ATK f=%d t=%.3f %s #%d pose=%s tick=%s/%s %s" % [Engine.get_process_frames(), Time.get_ticks_msec() / 1000.0, caster.name, i - 1,
				str(ca0.pose) if ca0 else "-", str(snappedf(ca0.pose_tick, 0.1)) if ca0 else "-", str(ca0.pose_len) if ca0 else "-", str(st)])
		match str(st.t):
			"pose":
				# set_pose (0x15 → 0x431787): 只写动作号, 立刻切, 不等上一个动作 (以前等上一个播完才切, 三刀之间拖很长; 用户反馈)
				if st.get("fig", false) and caster.figure:
					_play_fig(int(st.pose))
				else:
					_play(int(st.pose))
					_dbg_pose_shots(int(st.pose))
			"wait_anim":
				# wait_anim (0x13 → 0x44a060): 参数 0 = 等执行者当前动作播完 (播放器 = 单位 +0x14, +0xc0 bit0: 帧流读到 2O 时
				# 0x41ddfe 置位); 参数 N = 等播到第 N 帧 (+0xb0 ≥ N), 然后写 区间循环起点 +0xa4 = 终点 +0xa6 = N, 不定格。
				# 起终点只在 PL 标签开了循环 (+0xa8 ≠ 0) 时由每帧末的 DE (0x41de18) 使用, 而 all_char.act 没有一个动作带 PL
				# → 3D 单位上这一写没有效果, 动作照常播到结尾。以前在这里 hold_at(N) 定格, 下一条 wait_anim 0 永远等不到播完:
				# 睚眦战第 6 次出手 (ATK/0711 桓远之偷袭, #31 wait_anim 10 → #42 wait_anim 0) 卡死 (2026-11-09 逆向确认)
				var wa: FieldActor = caster.figure if (st.get("fig", false) and caster.figure) else (_slots[0].actor if is_instance_valid(_slots[0].actor) else caster.actor)
				var fr := int(st.get("frame", 0))
				if wa:
					if fr <= 0:
						while is_instance_valid(wa) and not wa.pose_loop and wa.pose_tick < wa.pose_len - 1:
							await get_tree().process_frame
					else:
						while is_instance_valid(wa) and wa.pose_tick < fr and not (wa.pose_loop and wa.pose_tick >= wa.pose_len - 1):
							await get_tree().process_frame
			"move":
				# 原版移动指令 (0x0e run_to_target 等) 不等前一个动作播完, 直接切动作开始移动 (要等用 wait_anim)
				pending = 0.0
				await _move(st)
				_sw_after_run(st)
			"effect":
				_spawn_fx(st)
				await _wait(TICK)
				pending = maxf(pending - TICK, 0.0)
			"wait_mark":
				var t0 := _now()
				await _wait_mark(str(st.mark), 1 if (st.get("fig", false) and caster.figure) else 0)
				pending = maxf(pending - (_now() - t0), 0.0)
			"wait_fx":
				var t1 := _now()
				var lst: Array = fx.get("%d_%d" % [int(st.id), int(st.sub)], [])
				var f: Variant = lst[0] if lst.size() else null   # 多份副本同一时刻放出, 等第一份就够
				var fr := int(st.frame)
				while is_instance_valid(f) and not (f as Fx).reached(fr):
					await get_tree().process_frame
				pending = maxf(pending - (_now() - t1), 0.0)
			"wait_fx_all":
				var t2 := _now()
				while fx.values().any(func(l): return (l as Array).any(func(x): return is_instance_valid(x) and not (x as Fx).reached(0))):
					await get_tree().process_frame
				pending = maxf(pending - (_now() - t2), 0.0)
			"stop_fx":
				# 0x35: 停掉这个编号的全部副本 (多目标的 to_targets 每个目标一份; 以前只记最后一份, 其余一直放到自己播完 —— 铄雷咒的电光气场)
				var k := "%d_%d" % [int(st.id), int(st.sub)]
				for n in fx.get(k, []):
					if is_instance_valid(n):
						(n as Node).queue_free()
				fx.erase(k)
			"wait":
				var tw := float(st.ms) / 1000.0
				await _wait(tw)
				pending = maxf(pending - tw, 0.0)
			"roll":
				for t in targets:
					results[t] = Formula.roll_hit(caster, t, act, _physical(), 6 if bt._force_hit else int(st.mode))
			"end":
				break
			"branch":
				if _branch_true(st):
					i = int(st.to)
				elif st.get("yield", false):
					await _wait(TICK)   # 黑龙 0x52 不跳时 +6 并让出本帧 (0x4701fa)
			"goto":
				i = int(st.to)   # 黑龙 0x01 (0x46cc50)
			"tick":
				await _wait(TICK)   # 黑龙 0x4b: 让出本帧
			"wait_fx_hit":
				# 黑龙 0x4d (0x4c1b40): 等特效节点 +0x1e8 (d / e 记号置位, 0x4c0da2 / 0x4c0e08) 后清 0。
				# 原版找不到这个特效节点时一直停在本条; 这里特效不存在 (或已删) 就不等, 免得卡死
				var kh := "%d_%d" % [int(st.id), int(st.sub)]
				while not _fx_hit.get(kh, false) and (fx.get(kh, []) as Array).any(func(x): return is_instance_valid(x)):
					await get_tree().process_frame
				_fx_hit.erase(kh)
			"afterimage4":
				# 黑龙 0x36 (0x45c920): 开 → unit+0x18a5 = 间隔 N、+0x18a6 = 衰减 D; 关 → 两个都清 0。
				# 绘制 0x4529a0 (0x453aa1): N ≠ 0 且帧号 (+0xc4 = 播放器 +0xb0) % N == 0 → 0x4c2bb0 生成分身, 颜色固定 (A 150, R/G/B 255),
				# 衰减 = D; 0x4c2bb0 若和上一个分身的动作 / 帧相同就不生成。绘制 / 衰减 0x4c2d60 每个单位绘制时调一次 (同苍之涛 0x48fde0)
				var v4: Array = st.get("v", [0, 0])
				_afterimage_set({"on": bool(st.on), "args": v4, "argb": [150, 255, 255, 255], "dedupe": true})
			"if_hit":
				if targets.size() and _result(targets[0]) == int(st.value):
					i = int(st.to)
			"hit":
				for t in targets:
					_settle(t, "d")
			"warp":
				var o: Array = st.offset
				if targets.size():
					caster.actor.set_game_pos(targets[0].pos() + Vector3(float(o[0]), 0, float(o[2]) * _side_sign()), false)
					caster.actor.face_point(targets[0].pos())
			"cam":
				match str(st.op):
					"instant":
						cam_instant = true    # camera_instant_on (0x24): 之后的镜头指令不等到位
						sw_cam_instant = true
					"instant_off":
						cam_instant = false   # camera_instant_off (0x25): 之后的镜头指令等镜头到位再往下
						sw_cam_instant = false
					_:
						if str(st.op) == "reset_follow":
							sw_cam_instant = true   # 黑龙 0x1e (0x46e5ff) 也把 [0x94dc7c] 置 1
						bt.cam_op(st, caster, targets)
				if OS.get_cmdline_user_args().has("--trace-cam"):
					print("CAM f=%d %s mode=%s ang=%s angt=%s d=%.0f dt=%.0f" % [Engine.get_process_frames(), str(st.op), str(bt.cam.mode), str(bt.cam.ang.round()), str(bt.cam.angt.round()), bt.cam.d, bt.cam.dt])
				# 等镜头到位: pos / look / zoom 和 0x29 对准施术者 (第二次进入 0x44a80e 才检查到位); 0x2a 不等
				var sw := State.is_swd4()
				if str(st.op) in ["look", "zoom", "pos", "follow_caster"] and not (sw_cam_instant if sw else cam_instant):
					var t0 := _now()
					var ch := -1
					if sw:
						ch = {"look": 1, "zoom": 2}.get(str(st.op), 0)   # pos / follow_caster → 注视点
					await bt.cam_wait(ch)
					pending = maxf(pending - (_now() - t0), 0.0)
				elif sw and str(st.op) in ["look", "zoom", "pos", "follow_caster"]:
					# 黑龙 0x26–0x29 不等到位时也占两拍: 第一次进来设目标并结束本拍 (+0x10 = 1), 下一拍见 [0x94dc7c] ≠ 0 前进并结束本拍
					var t0 := _now()
					await _wait(2.0 / 35.0)
					pending = maxf(pending - (_now() - t0), 0.0)
			"message":
				bt._message(str(st.text))
			"recall_guards":   # 黑龙 ATK 0x4e (0x46ffdd → 0x46aea0): 收回全部护驾, 同帧继续 (苍之涛数据里没有这一步)
				if bt.has_method("recall_guards"):
					bt.recall_guards()
			"video":
				if bt.field and bt.field.has_method("play_video"):
					# 招式 CG: 已看过的自动跳过, 人物出招动作照常继续
					await bt.field.play_video(str(st.file), true)
			"caster_fade":
				var fa: FieldActor = caster.figure if st.get("fig", false) and caster.figure else caster.actor
				if fa:
					var spd2 := float(st.speed)
					var d2 := 0.0 if spd2 >= 255.0 or spd2 <= 0.0 else 255.0 / spd2 * TICK
					if int(st.on):
						_fade_actor(fa, 1.0, 0.0)
						_fade_actor(fa, 0.0, d2)
						_faded.erase(caster)
					else:
						_fade_actor(fa, 1.0, d2)
						_faded[caster] = true
			"transform":
				var tu: BattleUnit = bt.transform_unit(atk_owner, int(st.id))
				if tu:
					atk_owner = tu
					caster = tu
					_slots[0].actor = tu.actor
			"bubble":
				# 0x447c87: 说话者名字 = 单位名; 锚点 = 位置 + 动作包围盒顶 × 缩放 (0x43193a); w1 = 100 (1 秒), w6 = 6, w7 × w8 = 参数 (字 × 行),
				# 标志 0x6078 (按字行计 / 锚在头上 / 用世界坐标 / 显示完才计时 / 不能点 / 无箭头), 内边距 15
				var ca := caster.actor
				var top := 150.0
				var pm: Dictionary = ca.meta.get("poses", {}).get(str(ca.pose), {}) if ca else {}
				if pm.get("bbox", []).size() >= 6:
					top = float(pm.bbox[4])
				if ca and ca._groups.has(ca._cur_g):
					top *= (ca._groups[ca._cur_g] as Node3D).transform.basis.get_scale().y   # × 动作缩放 CS.y
				var head := ca.gpos + Vector3(0, top, 0) if ca else caster.pos()
				bt.dialog.show_text(0x7000 + bt.units.find(caster), [100, 0, 0, 0, 0, 6, int(st.w), int(st.h), 0x6078], str(st.text),
					Color(0, 0, 0, 0), caster.name, 2, 5, bt.to_world(head))
			"wait_bubbles":
				while bt.dialog.windows.keys().any(func(k): return int(k) >= 0x7000 and int(k) < 0x7010):
					await get_tree().process_frame
			"summon":
				var sp: Variant = null
				if st.has("pos"):
					sp = Vector3(float(st.pos[0]), float(st.pos[1]), float(st.pos[2]))
				var nu: BattleUnit = bt.atk_summon(int(st.id), caster, sp)
				if nu:
					# 新单位成为目标 (0x44b7f8): 原目标是施术者自己时换成它, 否则加进目标表
					if targets.is_empty() or targets[0] == caster:
						targets = [nu]
					else:
						targets.append(nu)
				else:
					bt._message("呼唤同伴失败!!")   # [0x4e2810]
			"steal_money":
				for t in targets:
					if t:
						bt.steal_money(t, int(st.amount), atk_owner)
			"flag8051":
				State.set_flag(8051, int(st.on) != 0)
				if int(st.on) == 0:
					await _tick_wait()   # 0x447854: 清除时结束本帧
			"overlay":
				bt.overlay_fx(int(st.sub))
			"target_ghosts":
				for t in targets:
					if t and t.actor:
						bt.target_ghosts(t)
			"variant":
				caster.variant = int(st.v)   # 四首木甲: 头部转盘转到第 v 个头 (0x43dba7)
				if caster.actor:
					caster.actor.set_variant(int(st.v))
			"end_action":
				bt.end_action(atk_owner)
				break
			"reset_facing":
				# 0x448783: 0x431a65(0, 我方 180 / 敌方 0, 0, 0) —— 逐帧转回 (不是立即)
				bt.turn_unit(caster, 180.0 if caster.party else 0.0)
			"play_motion":
				var grp: Array = []
				match int(st.who):
					0:
						grp = targets.duplicate()
					1:
						grp = [caster]
					_:
						grp = bt.alive(false)
				for g in grp:
					if g and g.actor and g.actor.has_pose(int(st.pose)):
						g.actor.play(int(st.pose))
			"reflect":
				caster.reflect = true
			"music":
				if bt.field and bt.field.has_method("play_music_track"):
					bt.field.play_music_track(int(st.track), 0)
			"overlay_a":
				# 0x3ee (呼风唤雨) → 0x445c4b: 建 400 粒子的雨线系统 (0x9259fc), 战斗结束才拆; 旗标 21 未置位时循环播音效 491
				var oa: Array = st.args
				bt.rain_start(int(oa[0]), int(oa[1]))
			"sound_ctl":
				# 0x3f3 (百佌剑气) → 0x4be9fc(4, 1, 0): 音乐播放列表模式清 0, 正在播的曲子淡出步长 = 整个音量 (立刻停)
				Game.stop_music(0.0)
			"shake":
				bt.cam.shake(int(st.on) != 0)
			"anim_pause":
				var pa: FieldActor = caster.figure if (st.get("fig", false) and caster.figure) else caster.actor
				if pa:
					if int(st.on):
						pa.hold_at(int(pa.pose_tick))
					else:
						pa.resume_anim()
			"units_alpha":
				_units_alpha(st)
			"face_target":
				if targets.size() and targets[0].actor and caster.actor:
					caster.actor.face_point(targets[0].actor.gpos)
			"afterimage":
				_afterimage_set(st)
			"trail":
				_trail_set(st)
			"sound":
				Game.play_sound(int(st.id))
			"tint":
				bt.tint_to(st)
			"chant_release":
				caster.chant_atk = int(st.atk)
			"particle":
				_sw_particle(st)
				await _wait(TICK)   # 0x06 / 0x07 (含被 [0x969c14] 跳过的那一支) 都是本帧结束
				pending = maxf(pending - TICK, 0.0)
			"particle_attach":
				_sw_particle_attach(int(st.id), int(st.slot))   # 黑龙 0x0c (0x46e074): 同帧继续
			"particle_detach":
				_sw_particle_detach(caster, int(st.slot))       # 黑龙 0x0d (0x45c640): 本帧结束
				await _wait(TICK)
				pending = maxf(pending - TICK, 0.0)
			"particle_keep_y":
				_sw_keep_y = true   # 黑龙 0x50 (0x470062): [0x96a624] = 1, 本帧结束
				await _wait(TICK)
				pending = maxf(pending - TICK, 0.0)
			"wait_pose_end":
				# 黑龙 0x12 (0x46e2d7 → 0x45c6b0): 等施术者 +0xd4 位 0 = 当前动作播到结束标记 (同 0x0F 回原位那支的判断, _sw_home_in_place)
				var t3 := _now()
				var wp: FieldActor = _slots[0].actor if is_instance_valid(_slots[0].actor) else caster.actor
				while is_instance_valid(wp) and not wp.pose_loop and wp.pose_tick < wp.pose_len - 1:
					await get_tree().process_frame
				await _wait(TICK)
				pending = maxf(pending - (_now() - t3), 0.0)
	caster = atk_owner
	if "sw_c14" in bt:
		bt.sw_c14 = false   # 0x46e5ce: ATK 结束清 [0x969c14]
	if pending > 0.0:
		await _wait(pending)
	# 补结算
	for t in targets:
		if not settled.has(t):
			_settle(t, "d")
	# 跳回原位
	if caster.actor and caster.actor.gpos.distance_to(caster.home) > 5.0:
		# 默认跳回动作 0x39; 若它不在本体模型组里 (云狐 ACT 11 的 0x39 是法术模型组, 会变成另一种形态) 改用 0x3c
		var back := 0x39
		var ps: Dictionary = caster.actor.meta.get("poses", {})
		var g0 := int(ps.get("0", {}).get("g", 0))
		if not ps.has(str(back)) or int(ps[str(back)].get("g", 0)) != g0:
			back = 0x3c if ps.has("60") and int(ps["60"].get("g", 0)) == g0 else 0
		await _move({"to": "home", "pose": back})
	if caster.actor:
		caster.actor.set_facing(caster.facing)
	finished.emit()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _wait(t: float) -> void:
	var acc := 0.0
	while acc < t:
		await get_tree().process_frame
		acc += get_process_delta_time()


func _physical() -> bool:
	return int(act.get("kind", 0)) == 1 or act.get("_normal", false)


func _result(t: BattleUnit) -> int:
	if not results.has(t):
		results[t] = Formula.roll_hit(caster, t, act, _physical(), 1)
	return int(results[t])


## 敌方施术时, 按我方视角编写的偏移 z 取反 (施术者面朝 −Z)
func _side_sign() -> float:
	return 1.0 if caster.party else -1.0


## 招式脚本里的回原位动作在部分角色上不存在 (云狐 ACT 11 没有 0x39 / 58): 改用后空翻 0x3c, 再没有就站立
const POSE_FALLBACK := {0x39: 0x3c, 58: 0x3c}


## 云狐 (带车芸本体 figure 的单位): ACT 11 里有些动作指向别的模型组 —— 23/24/57 狐人 (MGC00275/276/278)、58/61/62 机关鸟 (MGC00270…)。
## 车芸用道具 (动作 23) 等是车芸本人做的, 云狐不能跟着变形: 这类动作只给车芸本体播, 云狐回待机 (移动类退回后空翻 0x3c)
func _off_body(a: FieldActor, pose: int) -> bool:
	if caster.figure == null or a == null or not a.has_pose(pose):
		return false
	var ps: Dictionary = a.meta.get("poses", {})
	return int(ps.get(str(pose), {}).get("g", 0)) != int(ps.get("0", {}).get("g", 0))


func _play(pose: int) -> float:
	var a := caster.actor
	var fig_pose := pose
	if _off_body(a, pose):
		pose = 0x3c if pose in [0x39, 58] else 14
	if a and not a.has_pose(pose):
		var fb: int = POSE_FALLBACK.get(pose, 0)
		pose = fb if a.has_pose(fb) else 0
	if a == null or not a.has_pose(pose):
		return 0.0
	a.play(pose)
	# 车芸本体是独立的单位 (ObjDATA #11), 原版 set_pose (0x431787) 只写执行者自己的 +0x19be, 移动状态的默认动作也只给移动的单位:
	# 云狐的动作本体不跟 —— 以前每个动作都给本体也播一份, 云狐冲刺 / 跑回 (28 / 29, 循环) 后只有云狐回待机,
	# 本体一直原地跑 (用户反馈)。只有云狐做不了、改由本体做的动作 (道具 23 等, 见 _off_body) 才给本体播
	if fig_pose != pose and caster.figure and caster.figure.has_pose(fig_pose):
		caster.figure.play(fig_pose)
	var length := 0.0 if a.pose_loop else float(a.pose_len) * TICK
	var sl: Dictionary = _slots[0]
	sl.marks = a.meta.poses[str(pose)].get("marks", [])
	sl.actor = a
	if fig_pose != pose and caster.figure and caster.figure.has_pose(fig_pose):
		# 动作由车芸本体做: 命中时刻 / 时长按本体的动作
		sl.marks = caster.figure.meta.poses[str(fig_pose)].get("marks", [])
		sl.actor = caster.figure
		length = float(caster.figure.pose_len) * TICK
	sl.done = {}
	return length


## 模式 1 (set_actor_mode 1) 的动作: 只给车芸本体播, 不打断云狐正在做的动作和它的命中记号
## (例: 云狐普攻 1101 — 云狐播 17 咬两口, 同时车芸本体播 14 备战)
func _play_fig(pose: int) -> float:
	var f := caster.figure
	if not f.has_pose(pose):
		return 0.0
	f.play(pose)
	var sl: Dictionary = _slots[1]
	sl.marks = f.meta.poses[str(pose)].get("marks", [])
	sl.actor = f
	sl.done = {}
	return float(f.pose_len) * TICK


## ATK 0x37 / 0x7d / 0x84 / 0x85: 大招时把旁观的单位淡出 (结束时脚本自己淡入; 漏了的在招式结束时补回)
var _faded := {}


func _units_alpha(st: Dictionary) -> void:
	# set_units_alpha (0x37, exe 0x44ab88) 各组 (逆向确认; 已倒的单位都跳过):
	#   1 = 除目标外全部        2 = 除施术者外全部 (目标也淡)    3 = 除施术者和目标外全部
	#   4 = 目标对面那一方 (除施术者)    5 = 施术者对面那一方    6 = 第一个目标对面那一方    7 = 施术者对面那一方 (除目标)
	#   我方的护驾 (AI 召唤物): 4–7 组不动; 1 / 3 组淡入时不动 (护驾平时只在行动时现身, +0x19f0 = 0)
	#   车芸本体: 云狐是施术者或目标时跟着云狐 (不单独淡)
	var on := int(st.on) != 0
	var g := str(st.group)
	var t0: BattleUnit = targets[0] if targets.size() else null
	var yunhu_in := caster.figure != null or targets.any(func(t): return t and t.figure != null)
	var sel: Array = []
	for u in bt.units:
		# 0x84 / 0x85 (0x448508) 只看槽位有没有单位 (0x43a305: +0x1968 ≠ 0), 倒下的也算; 其他分组按 0x44ab88 的条件跳过
		if u == null or u.actor == null or (u.dead and g != "type"):
			continue
		var is_fig: bool = u.absent   # 车芸本体 (不参战的附属单位, 在我方槽位)
		if is_fig and yunhu_in:
			continue
		var party: bool = u.party or is_fig
		var ok := false
		match g:
			"targets":   # 0x7d: 每个目标
				ok = targets.has(u)
			"type":      # 0x84 / 0x85: 该类型的全部单位
				ok = u.id == int(st.type) or (int(st.type) == 11 and party and u.member == 1 and not u.summon)
			"1":
				ok = not targets.has(u) and not (party and u.summon and not on)
			"2":
				ok = u != caster
			"3":
				ok = u != caster and not targets.has(u) and not (party and u.summon and not on)
			"4":
				ok = t0 != null and party != t0.party and u != caster and not (party and u.summon)
			"5":
				ok = party != caster.party and not (party and u.summon)
			"6":
				ok = t0 != null and party != t0.party and not (party and u.summon)
			"7":
				ok = party != caster.party and not targets.has(u) and not (party and u.summon)
		if ok:
			sel.append(u)
	# 0x434947: 淡出 = 透明度每 tick 减「速度」到 0 后保持隐藏; 淡入 = 从全透明开始每 tick 加「速度」到 255; 255 = 瞬间
	var spd := float(st.speed)
	var dur := 0.0 if spd >= 255.0 or spd <= 0.0 else ceilf(255.0 / spd) * TICK
	for u in sel:
		if on:
			_fade_actor(u.actor, 1.0, dur)
			_faded[u] = true
		else:
			_fade_actor(u.actor, 1.0, 0.0)
			_fade_actor(u.actor, 0.0, dur)
			_faded.erase(u)


func _fade_actor(a: Node3D, tr: float, dur: float) -> void:
	for mi in a.find_children("*", "GeometryInstance3D", true, false):
		var g := mi as GeometryInstance3D
		if dur <= 0.0:
			g.transparency = tr
		else:
			bt.create_tween().tween_property(g, "transparency", tr, dur)


func _restore_faded() -> void:
	for u in _faded:
		if is_instance_valid(u.actor) and not u.dead:
			_fade_actor(u.actor, 0.0, 0.2)
	_faded.clear()


## ATK 0x71 / 0x94 条件跳转
func _branch_true(st: Dictionary) -> bool:
	var who: Array
	match str(st.who):
		"caster":
			who = [caster]
		"target":
			who = targets.slice(0, 1)
		_:
			who = targets.filter(func(t): return not t.dead)
	for u in who:
		if u == null:
			continue
		match str(st.cond):
			"f9":   # 黑龙 0x43: 记录 +0xf9 (键 0x514 / 0x803) == 1
				if int(u.rec.get("x803", u.rec.get("x514", 0))) == 1:
					return true
			"res31_1", "res31_0":
				# 黑龙 0x47 / 0x48: 施术者 0x45f580 属性节点 buf+0x31 —— 我方的属性节点 (unit+0x1610) 未接, 当「取不到节点」都不跳
				pass
			"guest":   # 黑龙 0x52: +0x187c
				if u.guest:
					return true
			"party":
				if u.party:
					return true
			"summon":
				if u.summon:
					return true
			"yunhu":
				if u.party and u.member == 1 and not u.summon:
					return true
	return false


var cam_instant := false   # [0x907df4]: 0 = 镜头指令等到位 (默认)
## 黑龙的「镜头指令不等到位」[0x94dc7c] 是全局变量, 不随招式重置: 只有 ATK 0x24 / 0x1e 置 1 (0x46e82f / 0x46e5ff)、0x25 清 0 (0x46e84d),
## 没有别的写入 (开战也不清)。几乎所有招式开头都是 0x24 且不清 (9000 个里 8791 个结束时还是 1), 只有开场演出等少数脚本末尾 0x25。
## 以前按苍之涛做成每个招式从 0 开始 → 墨家拳 (ATK 101, 脚本里没有 0x24) 的 zoom 每次都等距离通道到位 (1500→800 约 1.3 秒),
## 出拳动作 61 (51 帧) 播完才放拳影 (用户反馈)。原版只在开场演出 0x25 之后的第一次出手会等
static var sw_cam_instant := false


# ---------------- 残影 (ATK 0x36) / 武器拖尾 (ATK 0x3b) ----------------


## 残影 (0x36 set_afterimage → 0x434a32, 生成 0x43e757, 绘制 / 淡出 0x48fde0, 逆向确认):
##   参数 (开, 间隔 N, 衰减 D, A, R, G, B) 存在单位上 (招式结束不清; 关 = 全部清 0, 不再生成, 已有的照常淡完)。
##   当前动作帧号 % N == 0 的帧复制一个定格分身 (动作状态、位置、朝向); 分身用原贴图 × (R,G,B), 半透明 (混合 2), alpha 从 A 起每帧 −D, ≤ 0 删除
func _afterimage_set(st: Dictionary) -> void:
	var ai: Afterimage = bt.afterimages.get(caster)
	if ai == null:
		ai = Afterimage.new()
		ai.unit = caster
		ai.bt = bt
		bt.afterimages[caster] = ai
		bt.world_node().add_child(ai)
	var g: Array = st.args
	var c: Array = st.argb
	ai.dedupe = bool(st.get("dedupe", false))
	if st.on:
		ai.every = int(g[0])
		ai.fade = int(g[1])
		ai.col = Color8(int(c[1]), int(c[2]), int(c[3]), int(c[0]))
	else:
		ai.every = 0
		ai.fade = 0


class Afterimage extends Node:
	var unit: BattleUnit
	var bt: Battle
	var every := 0
	var fade := 0
	var col := Color.WHITE
	var dedupe := false        # 黑龙 0x4c2bb0: 和上一个分身同动作同帧不再生成
	var _last := [-1, -1]
	var _acc := 0.0
	var _ghosts: Array = []   # [节点, 材质表, alpha (0..255), 每帧衰减]

	func _process(delta: float) -> void:
		_acc += delta
		while _acc >= AtkRunner.TICK:
			_acc -= AtkRunner.TICK
			var a: FieldActor = unit.actor if unit else null
			# 帧号 = 播放器 +0xb0 (每读一个帧记录 +1, 到最后一帧就不再加, 0x41d85d / 0x41d872); 不循环的动作播完后停在最后一帧
			var fr := int(a.pose_tick) if a else 0
			if a and not a.pose_loop and a.pose_len > 0:
				fr = mini(fr, a.pose_len - 1)
			if every > 0 and a and fr % every == 0:
				if not dedupe or _last != [a.pose, fr]:
					_last = [a.pose, fr]
					_spawn(a)
			# 绘制 / 衰减 0x48fde0 不是每帧一次: 它在单位绘制 0x43258e → 0x43e757 末尾调用, 每帧按单位列表 (0x908468, 共 [0x925250] 个)
			# 每个单位调一次 (空槽、ACT 类型 ≠ 0 的跳过)。每次调用把全部残影用当前 alpha 画一遍 (混合 2), 再减衰减值, ≤ 0 删除。
			# 所以一帧里每个分身叠画 K 次、衰减 K 次 (K = 单位数); 叠画后的透明度 = 1 − Π(1 − aᵢ)
			var k_units := bt.afterimage_units()
			var keep: Array = []
			for gh in _ghosts:
				if int(gh[2]) <= 0:   # 上一帧最后一次调用减到 ≤ 0: 那一帧已经画过, 现在删
					(gh[0] as Node).queue_free()
					continue
				var aa := int(gh[2])
				var t := 1.0
				for _k in k_units:
					if aa <= 0:
						break
					t *= 1.0 - float(aa) / 255.0
					aa -= int(gh[3])   # 衰减值在生成时复制进分身 (0x43e757 → 分身 +0x134), 之后「关」掉残影不影响已有分身
				gh[2] = aa
				for m in gh[1]:
					(m as StandardMaterial3D).albedo_color.a = 1.0 - t
				keep.append(gh)
			_ghosts = keep

	func _spawn(a: FieldActor) -> void:
		var r: Array = AtkRunner.bake_ghost(a, bt.world_node(), col)
		var ghost: Node3D = r[0]
		var mats: Array = r[1]
		_ghosts.append([ghost, mats, int(col.a8), fade])


## 武器拖尾 (0x3b weapon_trail → 0x434aed, 绘制 0x43e27c → 0x49019c / 0x490223 / 0x49028e, 逆向确认):
##   参数 (强度 A, R, G, B, 衰减 L) 存在单位上 (+0x19d8 = 1 后一直生效, 招式结束也不清); 每帧从武器挂点 21 / 22 (和 23 / 24) 取两点加一节,
##   这一节 alpha = A; 每帧画的时候每一节 alpha −= L, 超出 1..255 就删 —— L 是每帧减的透明度, 不是长度。相邻两节之间画四边形,
##   整节同一个 alpha, 无贴图, 加法混合。「关」= A 为 0: 新节一出现就被删, 旧节照常淡完
func _trail_set(st: Dictionary) -> void:
	# 黑龙 0x3b (SWD4 0x46f944 → 0x45c970) 是另一套: 无条件开 +0x1864, 绘制 0x453716 用特效池 0x94db18 (0x4c3de0 / 0x4c31f0 / 0x4c32e0)
	# 按武器挂点 21 / 22 (0x430e90 传 0x14 / 0x15) 一对点加节, 还没逆向完。以前黑龙单位没有手持物, 这里取不到点、什么都不画;
	# 接上手持武器后不能拿苍之涛的规则去画, 先保持不画
	if State.is_swd4():
		return
	var tr: WeaponTrail = bt.trails.get(caster)
	if tr == null:
		tr = WeaponTrail.new()
		tr.unit = caster
		bt.trails[caster] = tr
		bt.world_node().add_child(tr)
	var c: Array = st.rgb
	tr.col = Color(c[0] / 255.0, c[1] / 255.0, c[2] / 255.0)
	tr.a = int(st.alpha)
	tr.fade = int(st.len)
	tr.on = true


## 把角色当前姿势烘成一份静态分身 (残影 0x43e757 / 目标虚影 0x436911 共用): 贴图 × col, 半透明, 不写深度
static func bake_ghost(a: FieldActor, parent: Node, col: Color) -> Array:
	var ghost := Node3D.new()
	parent.add_child(ghost)
	var mats: Array = []
	for mi in a.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		var baked: Mesh = null
		if m.skin and m.get_node_or_null(m.skeleton) is Skeleton3D:
			baked = m.bake_mesh_from_current_skeleton_pose()
		if baked == null:
			baked = m.mesh
		var g := MeshInstance3D.new()
		g.mesh = baked
		ghost.add_child(g)
		g.global_transform = m.global_transform
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for si in baked.get_surface_count():
			var src := m.get_active_material(si) as StandardMaterial3D
			var gm := StandardMaterial3D.new()
			gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			gm.cull_mode = BaseMaterial3D.CULL_DISABLED
			if src:
				gm.albedo_texture = src.albedo_texture
			gm.albedo_color = col
			g.set_surface_override_material(si, gm)
			mats.append(gm)
	return [ghost, mats]


class WeaponTrail extends MeshInstance3D:
	var unit: BattleUnit
	var on := false
	var col := Color.WHITE
	var a := 0
	var fade := 0
	var nodes: Array = []   # [点 1, 点 2, alpha]
	var _acc := 0.0
	var _im := ImmediateMesh.new()

	func _ready() -> void:
		mesh = _im
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		material_override = m

	func _process(delta: float) -> void:
		_acc += delta
		while _acc >= AtkRunner.TICK:
			_acc -= AtkRunner.TICK
			if on and unit and unit.actor:
				for pair in AtkRunner.weapon_ends(unit.actor):
					nodes.append([pair[0], pair[1], a])
					if OS.get_cmdline_user_args().has("--trace-trail"):
						print("TRAIL unit=%s gpos=%s p1=%s p2=%s held=%s" % [unit.name, str(unit.actor.gpos.round()), str((pair[0] * 100.0).round()), str((pair[1] * 100.0).round()), str(unit.actor._held_node.get_path()) if is_instance_valid(unit.actor._held_node) else "-"])
			_im.clear_surfaces()
			if nodes.size() >= 2:
				_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				for k in range(1, nodes.size()):
					var n0: Array = nodes[k - 1]
					var n1: Array = nodes[k]
					var c := Color(col.r, col.g, col.b, clampf(float(n1[2]) / 255.0, 0.0, 1.0))
					for v in [n0[0], n0[1], n1[0], n0[1], n1[1], n1[0]]:
						_im.surface_set_color(c)
						_im.surface_add_vertex(v)
				_im.surface_end()
			var keep: Array = []
			for n in nodes:
				n[2] = int(n[2]) - fade
				if int(n[2]) > 0 and int(n[2]) <= 255:
					keep.append(n)
			nodes = keep


## 手持武器模型上的挂点对 (21, 22) 和 (23, 24) 的世界坐标 (0x419e3d: 段标志高字节 == 编号 + 1; 拖尾传 20/21、22/23)
static func weapon_ends(a: FieldActor) -> Array:
	if a == null or not is_instance_valid(a._held_node):
		return []
	var out: Array = []
	for pr in [["marker21_", "marker22_"], ["marker23_", "marker24_"]]:
		var pts: Array = []
		for nm in pr:
			var found: Vector3 = Vector3.INF
			for sk in a._held_node.find_children("*", "Skeleton3D", true, false):
				var s2 := sk as Skeleton3D
				for bi in s2.get_bone_count():
					if s2.get_bone_name(bi).begins_with(nm):
						found = s2.global_transform * s2.get_bone_global_pose(bi).origin
			if found == Vector3.INF:
				for nd in a._held_node.find_children(nm + "*", "Node3D", true, false):
					found = (nd as Node3D).global_position
			if found != Vector3.INF:
				pts.append(found)
		if pts.size() == 2:
			out.append(pts)
	return out


func _exit_tree() -> void:
	# 原版招式结束时不会把淡出的单位补回 (以前这里 0.2 秒补回, 是推测, 已删); 淡出状态只由 0x434947 / 单位重置 0x433ff0 改变
	_faded.clear()


## 施术者动作的 'd' / 'e' 记号 = 命中结算时刻
func _process(_delta: float) -> void:
	if caster == null or caster.actor == null:
		return
	for sl in _slots:
		var who: FieldActor = sl.actor if is_instance_valid(sl.actor) else null
		if who == null:
			continue
		for k in sl.marks.size():
			var m: Array = sl.marks[k]
			if str(m[1]) == "g" or sl.done.has(k):
				continue
			if who.pose_tick >= float(m[0]):
				sl.done[k] = true
				for t in targets:
					_settle(t, str(m[1]))


## ATK 0x76: 等施术者动作播到下一个 g 记号 (之后放特效); 没有记号就不等
func _wait_mark(mark: String, slot := 0) -> void:
	var sl: Dictionary = _slots[slot]
	var who: FieldActor = sl.actor if is_instance_valid(sl.actor) else caster.actor
	if mark == "any":
		await _wait_mark_any(sl, who)
		return
	var target := -1.0
	for k in sl.marks.size():
		var m: Array = sl.marks[k]
		if str(m[1]) == mark and not sl.done.has("w%d" % k):
			sl.done["w%d" % k] = true
			target = float(m[0])
			break
	while target >= 0.0 and is_instance_valid(who) and who.pose_tick < target:
		await get_tree().process_frame


## 黑龙 0x10 (0x46dfeb): [0x969290] 是锁存位 —— 动作播过 g / d / e 任一记号就置位, 本条等到有位再整个清 0。
## 所以已经播过、还没被等过的记号直接算数 (一次清掉全部); 都没有就等下一个记号。没有记号的动作不等
func _wait_mark_any(sl: Dictionary, who: FieldActor) -> void:
	while true:
		var passed := false
		var pending := false
		for k in sl.marks.size():
			if sl.done.has("w%d" % k):
				continue
			if is_instance_valid(who) and who.pose_tick >= float(sl.marks[k][0]):
				sl.done["w%d" % k] = true
				passed = true
			else:
				pending = true
		if passed or not pending or not is_instance_valid(who):
			return
		await get_tree().process_frame


func _settle(t: BattleUnit, kind: String) -> void:
	if not settle:
		return
	if kind == "e":
		bt.hurt(t)
		return
	settled[t] = int(settled.get(t, 0)) + 1
	bt.apply_settle(atk_owner, t, act, _result(t), crit)
	# 多目标结算: 第一个目标沿用脚本的判定, 后面的目标重新判定 (0x437858 的怪癖)
	results.erase(t)


## 移动 (同技能预览): 跑 = 水平匀速 speed 单位/帧, 其余在动作时长内到达
func _move(st: Dictionary) -> void:
	# 原版移动 (逆向见 re/move_re.md, 每 tick 1/35 秒):
	#   run  (0x0E): 播 28, 目的地 = 目标 + 0x34 偏移 (世界轴, y = 施术者 y) 再沿移动方向退 100; 每 tick 前进「速度」(逐轴夹到目的地),
	#                移动前水平距离 ≤ 速度 + 5 就结束, 停在原地 (0x43b930)
	#   arc  (0x32 / 0x0F): 抛物线, 向上初速 v (0x32 = 参数, 0x0F = 10), 重力 1; T = 2v + (起点y − 终点y)/v;
	#                水平按 t/T 线性插值, y += v, v −= 1 (0x49597a)。0x32 起点 = 原位、终点同 run; 0x0F 起点 = 当前位置、终点 = 原位,
	#                落地后朝向 180 (我方) / 0 (敌方) (0x43bc91)
	#   dash (0x41 / 0x7F / 0x91 / 0x92): 回原位, 目的地 = 原位退 100, 每 tick 前进速度; 移动前距离 < 30 → 吸附到原位 (0x43be2b)
	#   播的动作是各移动状态的默认动作 (st.pose: 28 / 38 / 39 / 29 / 57 / 58), 不是 ATK set_pose 设的 (进入移动状态时被清掉)
	var fig: bool = st.get("fig", false) and caster.figure != null
	var a := caster.figure if fig else caster.actor
	if a == null:
		return
	var home: Vector3 = Battle.FIGURE_POS if fig else caster.home
	var mode := str(st.get("mode", "run"))
	var spd := float(st.get("speed", 40.0))
	var q := int(st.pose)
	if State.is_swd4() and not fig:
		if str(st.to) == "target":
			_sw_moved = true
		elif mode == "arc":
			# ATK 0x0F (0x46e383 → 每帧 0x454d50): 本招没跑出去过就不跳
			if not _sw_moved:
				await _sw_home_in_place(a)
				return
			# 跑出去过: 抛物线跳回, 动作 0x1d (set_state 清了 +0x1838, ATK 改不了), 初速 12.0 (0x454f23), 重力 1.0
			# (导出里的 39 / 10 是苍之涛 0x0F 的数值)
			q = 0x1d
			spd = 12.0
			_sw_moved = false
		elif mode == "dash":
			_sw_moved = false
	var from := a.gpos
	var dest := home
	if str(st.to) == "target" and targets.size():
		var tp: Vector3 = targets[0].pos()
		var o: Array = st.get("offset", [0, 0, 0])
		var p := Vector3(tp.x + float(o[0]), from.y, tp.z + float(o[2]))
		var dir := Vector3(p.x - from.x, 0, p.z - from.z)
		if dir.length() > 0.001:
			a.face_point(p)
			dest = p - dir.normalized() * 100.0
		else:
			dest = p
	elif mode == "dash":
		var dir2 := Vector3(home.x - from.x, 0, home.z - from.z)
		if dir2.length() > 0.001:
			a.face_point(home)
			dest = home - dir2.normalized() * 100.0
		if str(st.get("kind", "")) == "dash_to_target_3c" and targets.size():
			# 0x7F (状态 0x3c, 0x44becd → 0x433c09 传入目标位置存 +0x1874): 移动速度按「朝原位」算 (0x4331f8 → 0x433cde),
			# 随后朝向被 0x4958b7(原位 → 目标) 覆盖并立即生效 (0x433e5d / 0x433e8a) —— 朝向指着敌人。
			# 播的 29 自带 TR.y 180 (云狐 ACT 11), 所以画面上是头朝原位跑回来 (动作 18 已经把身子转过来, 接得上);
			# 以前朝向也设成朝原位, 叠上 180 就成了脸朝敌人倒退 (用户反馈「屁股朝车芸」)
			var tp2: Vector3 = targets[0].pos()
			var d3 := Vector3(tp2.x - home.x, 0, tp2.z - home.z)
			if d3.length() > 0.001:
				a.set_facing(FieldActor.facing_of(d3))
	if mode == "run" and not fig:
		bt.aura_fade(caster, false, 20)   # 0x44709c: 跑动时首领光环以每帧 20 淡出
	if fig:
		_play_fig(q)
	elif a.has_pose(q):
		_play(q)
	elif a.has_pose(12):
		a.play(12)   # 没有这个默认动作的角色 (原版这种单位不会移动, 脚本会卡住): 用地图跑步动作代替, 不卡
	if mode == "arc":
		var start := home if str(st.to) == "target" else from
		var end := dest if str(st.to) == "target" else home
		var v := spd
		var tt := 2.0 * v + (start.y - end.y) / v
		var t := 0.0
		var y := start.y
		while true:
			await _tick_wait()
			var h := start.lerp(end, minf(t / tt, 1.0))
			y += v
			v -= 1.0
			t += 1.0
			if t >= tt and y <= end.y:
				a.set_game_pos(end, false)
				break
			if t > tt:
				t = tt
			a.set_game_pos(Vector3(h.x, y, h.z), false)
		if str(st.to) == "home":
			a.set_game_pos(home, false)
			a.set_facing(180.0 if (fig or caster.party) else 0.0)
		_move_done(a)
		return
	while true:
		var d := Vector2(dest.x - a.gpos.x, dest.z - a.gpos.z).length()
		if mode == "dash" and d < 30.0:
			a.set_game_pos(home, false)
			_move_done(a)
			return
		if mode != "dash" and d <= spd + 5.0:
			_move_done(a)
			return
		await _tick_wait()
		var step := Vector3(dest.x - a.gpos.x, 0, dest.z - a.gpos.z).normalized() * spd
		var np := a.gpos
		np.x = minf(np.x + step.x, dest.x) if step.x >= 0.0 else maxf(np.x + step.x, dest.x)
		np.z = minf(np.z + step.z, dest.z) if step.z >= 0.0 else maxf(np.z + step.z, dest.z)
		if State.is_swd4() and not fig and bt.has_method("sw_ground"):
			np = bt.sw_ground(np, 100.0)   # 黑龙跑动每帧贴地 (0x4548a0 → 0x4549f3 / 0x455070 → 0x4551df, dy 100)
		a.set_game_pos(np, false)


## 黑龙 ATK 0x0F 回原位、本招没离开过原位 (0x454d50, +0x186c == 0): 我方 (+0x183a 位 0, 0x4578a0)、非客串 (+0x187c == 0, 0x4578d0)、
## 进 0x39 前的状态 +0x1836 == 2 (奇术 / 技能槽) → 播动作 0x28 到结束标记 (+0xd4 位 0, 0x454da3..0x454df0); 否则当帧结束。
## 两支最后都是位置 = 原位、状态 0, 不切待机 (待机 0x18 等 ATK 结束 0x451db0)
func _sw_home_in_place(a: FieldActor) -> void:
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("ATK_HOME_IN_PLACE %s cmd=%d has40=%s" % [caster.name, int(act.get("_cmd", 0)), a.has_pose(0x28)])
	if caster.party and not caster.guest and int(act.get("_cmd", 0)) == 2 and a.has_pose(0x28):
		a.play(0x28)
		while is_instance_valid(a) and a.pose == 0x28 and not a.pose_loop and a.pose_tick < a.pose_len - 1:
			await get_tree().process_frame
	if is_instance_valid(a):
		a.set_game_pos(caster.home, false)


## 移动结束 (0x43bc1d / 0x43c01e / 0x43bc91): 状态归 0、+0x19be 清 0 → 显示待机动作 14 (跑步 28 是循环动作, 不切回会一直原地跑;
## 跑向目标后脚本紧接着的 set_pose 会在同一帧换掉它)
func _move_done(a: FieldActor) -> void:
	if a.has_pose(bt.idle_pose()):
		a.play(bt.idle_pose())
	elif a.has_pose(0):
		a.play(0)
	if caster.figure and a == caster.figure:
		# 车芸本体移动结束 (0x43c01e / 0x43be04: +0x196a == 1 → 0x43203e): 朝向复位 (我方 180, 敌方 0), 动作 14
		a.set_facing(180.0 if caster.party else 0.0)


## 等一个原版 tick (1/35 秒)
var _tick_acc := 0.0


func _tick_wait() -> void:
	while _tick_acc < TICK:
		await get_tree().process_frame
		_tick_acc += get_process_delta_time()
	_tick_acc -= TICK


## 放特效 (同技能预览, 坐标为战斗场景坐标): 0x02 每个目标一个 / 0x04 后战场原点 / 0x03 施术者(挂点)→每个目标
func _spawn_fx(st: Dictionary) -> void:
	var key := "%d_%d" % [int(st.id), int(st.sub)]
	var off: Array = st.get("offset", [0, 0, 0])
	var o := Vector3(off[0], off[1], off[2])
	var sgn := _side_sign()
	var places: Array = []   # [位置 (游戏单位), 结算目标或 null]
	match str(st.at):
		"to_targets":
			var base := caster.pos()
			if st.has("origin_marker"):
				var mp: Variant = bt.marker_pos(caster, int(st.origin_marker))
				if mp != null:
					base = mp
			for t in (targets if targets.size() else [null]):
				var tp: Vector3 = t.pos() if t else base + Vector3(0, 0, 300 * sgn)
				var local := o
				if st.get("rotate", true):
					var f := (tp - caster.pos()) * Vector3(1, 0, 1)
					f = f.normalized() if f.length() > 0.01 else Vector3(0, 0, sgn)
					local = Vector3(f.z, 0, -f.x) * o.x + Vector3.UP * o.y + f * o.z
				else:
					local = Vector3(o.x, o.y, o.z * sgn)
				places.append([base + local, t])
		"field":
			# 0x04 + 0x02 (exe 0x448a54 → 0x448acb): 位置 = 战场原点 + 偏移 (世界轴); 只有施术者是护驾 (+0x19ec) 或 +0x19f0 置位的
			# 召唤物时 z 取反 (我方队员 +0x19f0 = 0, 0x430bd7), 敌人和我方都不翻转 (例 五雷咒 z = −375 劈我方那一侧)。
			# 整个目标表交给这一个特效 (0x9263cc), 特效里的 e / d 记号对每个目标生效, 不是只对第一个
			places.append([Vector3(o.x, o.y, -o.z if caster.summon else o.z), null])
		"caster":
			places.append([caster.pos() + Vector3(o.x, o.y, o.z * sgn), null])
		"caster4":
			# 黑龙 0x4b 之后的 0x02 (0x46cd0f / 0x46ced7): 每个目标一个, 位置都取施术者; 偏移只在施术者是客串友军 (+0x187c) 时 z 取反 (0x46cd4d)
			for t in (targets if targets.size() else [null]):
				places.append([caster.pos() + Vector3(o.x, o.y, -o.z if caster.guest else o.z), t])
		_:
			for t in targets:
				places.append([t.pos() + Vector3(o.x, o.y, o.z * sgn), t])
	for pl in places:
		var t: BattleUnit = pl[1]
		var cb := Callable()
		if t:
			cb = func(kind: String):
				_fx_hit[key] = true
				_settle(t, kind)
		elif targets.size():
			cb = func(kind: String):
				_fx_hit[key] = true
				for x in targets:
					_settle(x, kind)
		var basis := Basis() if caster.party else Basis(Vector3.UP, PI)
		if st.get("face", false) and t:
			# 0x4c: 特效按施术者 → 目标的方向摆 (默认是按阵营固定朝 ±Z; 斜着打时特效会歪, 例 顶击)
			var d := (t.pos() - caster.pos()) * Vector3(1, 0, 1)
			if d.length() > 1.0:
				basis = Basis(Vector3.UP, atan2(d.x, d.z))
		if not Fx.has(key) and bt.skill_testing:
			print("FXMISS %s atk=%d" % [key, int(act.get("atk_id", 0))])
		var node: Variant = Fx.spawn(bt.world_node(), key, bt.to_world(pl[0]), basis, bt.cam3d(), cb) if Fx.has(key) else null
		if node:
			if not fx.has(key):
				fx[key] = []
			fx[key].append(node)


## 黑龙 ATK 0x06 / 0x07 粒子 (0x46d38b / 0x46d756 → 0x4c9ac0(编号, x, y, z), 粒子系统 Effect.dat; 苍之涛数据不用这两条)
## 0x06: [0x969c14] == 1 (上一次结算最后一个目标落空, 0x4691a0) → 清 0、整条跳过 (偏移不清, 留给下一条);
##   ctx+0xc (0x04) → 只放一个, 位置 = (0,0,0) + 偏移; 否则每个目标一个 (跳过已倒下的敌方: +0x183a & 2 且 +0x1878, 0x457870 / 0x404320)。
## 0x07: 放在施术者。x / z = 单位位置 + 偏移 (世界轴, 不按阵营翻转);
## y = 0x50 置过 ? 位置 y : 0x451860 身体中点 (位置 y + 包围盒顶 +0x28 × 缩放 +0x80 / 2), 再 + 偏移 y。用后 [0x96a624] 清 0
func _sw_particle(st: Dictionary) -> void:
	var off: Array = st.get("offset", [0, 0, 0])
	if not bool(st.get("fresh", true)) and _sw_carry_off != null:
		off = _sw_carry_off
	_sw_carry_off = null
	var at := str(st.get("at", "targets"))
	if at != "caster" and "sw_c14" in bt and bt.sw_c14:
		bt.sw_c14 = false
		_sw_carry_off = off
		if OS.get_cmdline_user_args().has("--trace-events"):
			print("ATK_PARTICLE skip(c14) id=%d" % int(st.id))
		return
	var o := Vector3(float(off[0]), float(off[1]), float(off[2]))
	var places: Array = []
	match at:
		"field":
			places.append(o)
		"caster":
			places.append(_sw_particle_base(caster) + o)
		_:
			for t in targets:
				if t == null or (not t.party and t.dead):
					continue
				places.append(_sw_particle_base(t) + o)
	_sw_keep_y = false
	Fx.load_db()
	for pl in places:
		var em: FxEmitter = Fx.spawn_particles(bt.world_node(), int(st.id), bt.to_world(pl), bt.cam3d())
		if OS.get_cmdline_user_args().has("--trace-events"):
			print("ATK_PARTICLE id=%d at=%s pos=%s ok=%s f=%d t=%.3f" % [int(st.id), at, str(pl.round()), em != null, Engine.get_process_frames(), Time.get_ticks_msec() / 1000.0])


func _sw_particle_base(u: BattleUnit) -> Vector3:
	var p := u.pos()
	if not _sw_keep_y:
		p.y += _sw_body_top(u) * 0.5   # 0x451860
	return p


## 单位 +0x28 × +0x80: 当前动作包围盒顶 × 动作缩放 (同 0x43193a / bubble 的锚点)
func _sw_body_top(u: BattleUnit) -> float:
	var ca := u.actor
	if ca == null:
		return 0.0
	var pm: Dictionary = ca.meta.get("poses", {}).get(str(ca.pose), {})
	var top := float(pm.bbox[4]) if pm.get("bbox", []).size() >= 6 else 0.0
	if ca._groups.has(ca._cur_g):
		top *= (ca._groups[ca._cur_g] as Node3D).transform.basis.get_scale().y
	return top


## 黑龙 0x0c (0x46e074): 粒子建在施术者位置, 挂进施术者槽 slot (+0x1948[slot], 0..15; 原有的先停发射 0x4c5720(0));
## 之后单位每帧把发射点移到模型挂点 marker(slot+1) (0x4534ea → 0x430e90 / 0x4c56a0)。挂点找不到就留在建立时的位置
func _sw_particle_attach(pid: int, slot: int) -> void:
	if slot > 0xf or caster.actor == null or not Fx.load_db():
		return
	var p: Dictionary = Fx._db.get("_particles", {}).get(str(pid), {})
	if p.is_empty():
		return
	_sw_particle_detach(caster, slot)
	var at := Node3D.new()
	var sk: Skeleton3D = null
	var bone := -1
	for n in caster.actor.find_children("*", "Skeleton3D", true, false):
		var s3 := n as Skeleton3D
		for bi in s3.get_bone_count():
			if s3.get_bone_name(bi).begins_with("marker%d_" % (slot + 1)):
				sk = s3
				bone = bi
		if bone >= 0:
			break
	if bone >= 0:
		var ba := BoneAttachment3D.new()
		ba.bone_idx = bone
		sk.add_child(ba)
		at = ba
	else:
		at.top_level = true
		bt.world_node().add_child(at)
		at.global_position = bt.to_world(caster.pos())
	var em := FxEmitter.new()
	em.anchor = at
	bt.world_node().add_child(em)
	em.setup(p, Fx._db.get(str(p.get("visual", "")), {}), Fx._dir, bt.cam3d())
	var slots: Dictionary = caster.get_meta("sw_pslots", {})
	slots[slot] = [em, at]
	caster.set_meta("sw_pslots", slots)
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("ATK_PARTICLE_ATTACH id=%d slot=%d marker=%s" % [pid, slot, bone >= 0])


## 黑龙 0x45c640: 槽里的粒子停发射 (0x4c5720(0): 系统 +0x14 = 0, 已生成的粒子照常飞完), 槽清 0
func _sw_particle_detach(u: BattleUnit, slot: int) -> void:
	var slots: Dictionary = u.get_meta("sw_pslots", {})
	if not slots.has(slot):
		return
	var h: Array = slots[slot]
	if is_instance_valid(h[0]):
		(h[0] as FxEmitter).emitting = false
	slots.erase(slot)
	u.set_meta("sw_pslots", slots)
