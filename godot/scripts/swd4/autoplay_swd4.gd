class_name AutoplaySwd4
extends Autoplay
## 黑龙 (SWD4.exe) 自动通关测试: 流程同 Autoplay (挑候选 / 依赖 / 寻路全部共用), 只换按游戏不同的数据:
##   终点: 默认 = 结局事件 1901 执行过 (talks1-4: 1901 换到 14984 → 播 Staff.bik → call_event 1902 → game_clear_save / return_to_title)
##   道具启动事件: 黑龙的道具菜单 (menu_item_swd4) 没有启动地图事件的道具 (符紙鶴走大地图选点 0xc7 的界面, 不是事件), 空表
##   天书居民数: 黑龙存在设施链表槽位里 (Sw4Facility.population)
##   主线事件: talks1-1 … talks1-4 (200–1999); talks2 / talks3 是 NPC 和支线
## 进度估计 (按主线剧情的过场动画顺序, 事件 10 的动画欣赏列表): 200 cg01 → 220 1-2 → 232 1-3 → 343 1-7 → 512 2-2 → 906 2-10-2
##   → 1030 3-1 → 1205 3-3-1 → 1570 4-2 → 1901 Staff

const MILESTONES := [[200, "cg01"], [220, "1-2"], [232, "1-3"], [343, "1-7"], [512, "2-2"], [906, "2-10-2"],
	[1030, "3-1"], [1205, "3-3-1"], [1570, "4-2"], [1901, "Staff"]]


func _init() -> void:
	# 黑龙场景粒子多、帧率低时开场过场很长 (13001 开场事件 200 共 5441 字节), 看门狗放宽
	watchdog = 600.0
	avoid_maps = []
	# 旗标 42 = 主角换成交通工具外观 (field._apply_vehicle 每次换图按地图重设: 大地图上乘机关战屋等 → 置, 进城 → 清):
	# 不是剧情状态, 以前每次进出大地图都算「新旗标」, 热门寻路被依赖它的路人事件 (4901–4909) 吸走, 在齐地 / 临淄来回跑
	# 旗标 18 = 连续战斗计数开着 (set_battle_countdown 0xa1 = 0x40f2de 0x490510(0x12) 置; 换到不在列表里的地图清, field._load_map):
	# 机关山入口 / 白舆谷 / 周鼎密室进迷宫的门 7322 / 7327 / 7343 置、出来清。全部剧本没有判断它的, 不是剧情状态;
	# 以前算进剧情状态 (_gstate), 迷宫 2 ↔ 白舆谷每进出一次「状态」就变一次, 两边的候选轮流算新鲜, 831 之后在机关山里来回跑判卡住
	temp_flags = TEMP_FLAGS + [42, 18]
	# 泛洪上限: 云彩之塔迷宫前段 13061 (MAP00148, 318 个地面三角形 / 193 个阻挡盒) 按导出碰撞 + 阻挡盒泛洪一整块就有 84960 格,
	# 基类 60000 格截断后东边 (居所地权 11014 的 1014 等, 主线 430 要的道具 4156) 永远算「走不到」, 判卡住
	flood_cap = 200000


func _item_uses() -> Array:
	return []


func _monster_count() -> int:
	return Sw4Facility.population().size()


func _default_goal() -> bool:
	return field.events_run.has(1901)


func _default_goal_text() -> String:
	return "结局事件 1901 (%s)" % str(field.maps.get(str(field.map_id), {}).get("name", ""))


func _is_main_event(e: int) -> bool:
	return e >= 200 and e < 2000


## 空格调查够不到时也认鼠标点击 (真人可以点): SWD4.exe 0x4ad48b 循环拾取 (id 非 0 且 < 0xff00、不带 0x1、标志含 0x6c00;
## 0x4ad708 带 0x4000000 的不记成指到; 0x4ad81f 要有事件),
## 0x4ad734–0x4ad7ec 主角与对方 XZ 距离 (坐标先截成整数 0x504a70) ≤ 350 就对话, 之后同空格调查 (0x400 / 0x800 直接开始,
## 否则不带 0x40000 → 对方转向主角)。例 洛阳城 12103 的 2172 站在碰撞地面外 (格子 (56, 68) 没有三角形, z 6819–7323 是阻挡盒),
## 能站的点离它最近 180, 空格调查 (前推 50 / 3D ≤ 100) 碰不到, 只能点
func _talk_hit(ac: FieldActor, g: Vector3) -> bool:
	if super._talk_hit(ac, g):
		return true
	# 接触触发 (标志 0x10, 0x494039: 主角盒子按这一步 (dx, 0, dz) 挪过去和对方盒子重叠就启动事件, field._actor_collide):
	# 站在 g 朝它迈一步 (载具 16 / 跑步 14 取大) 碰得到就算。例 秦地 12006 的 11208–11217 (ACT 70 / 76, 标志 0x20b0, 盒子很大,
	# 没有 0x6c00 不能调查也不能点), 以前只认调查 / 点击, 永远「走不到」
	if ac.flags & 0x10 and not ac.hidden and ac.event_id > 0 and field.player:
		var dv := Vector3(ac.gpos.x - g.x, 0, ac.gpos.z - g.z)
		if dv.length() > 0.001:
			var off: Vector3 = g - field.player.gpos + dv.normalized() * 16.0
			if field.box_overlap(field.actor_box(field.player, off), field.actor_box(ac)):
				return true
	if ac.id == 0 or ac.id >= 0xff00 or ac.event_id <= 0 or ac.hidden or ac.flags & 0x4000001 or not (ac.flags & 0x6c00):
		return false
	return Vector2(float(int(g.x) - int(ac.gpos.x)), float(int(g.z) - int(ac.gpos.z))).length() <= field.CLICK_DIST


func _say(s: String) -> void:
	if s.begins_with("PROGRESS") or s.begins_with("try") or s.begins_with("TRAVEL"):
		s += "  [fps %d proc %.0fms phys %.0fms nodes %d]" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))]
		var em := field.find_children("*", "MultiMeshInstance3D", true, false).filter(func(n): return n is FxEmitter)
		s += "[粒子发射器 %d mult %d 粒子 %d]" % [em.size(), em.reduce(func(t, e): return t + int(e.mult), 0), em.reduce(func(t, e): return t + (e._parts as Array).size(), 0)]   # 场景粒子累积时帧率很低 (见汇报), 便于分辨慢在哪
	super._say(s)
	if s.begins_with("PROGRESS") or s.begins_with("进入地图"):
		var last := ""
		for m in MILESTONES:
			if field.events_run.has(int(m[0])):
				last = "%d(%s)" % [int(m[0]), str(m[1])]
		if last != "" and last != _ms_last:
			_ms_last = last
			super._say("MILESTONE %s" % last)


var _ms_last := ""
var _abort_seen := false


# ---------------- 大地图选点 (事件 0xc7 → WorldMapSwd4, 模式 11) ----------------
## 框事件 (例 墨丘 7366) 只开选点界面, 选中节点后由角色 0xff01 执行节点事件 (7360…, 里面才有 change_map)。
## 机器人把「框 + 节点」拆成每个可选节点一个候选 (键 W节点@地图:框号, eid = 节点事件, run_eid = 框事件);
## 界面打开后直接按真人选「是」的结果处理: set_cur_node(节点) + 以节点事件退出 (0x4893xx 选「是」→ 0x489685)
var _wm_pick := -1   # 本次触发要选的节点号


func _wm_event(eid: int) -> bool:
	return field.event_code(eid).any(func(ins): return str(ins[1]) == "op_00c7")


## 现在能选的节点 (显示旗标 = 节点号置位; 当前节点不算)
func _wm_nodes() -> Array:
	return WorldMapSwd4.NODES.filter(func(n): return State.test_flag(int(n.id)) and int(n.id) != WorldMapSwd4.cur_node())


func _dests(eid: int, seen := {}) -> Array:
	var out: Array = super._dests(eid, seen)
	if _wm_event(eid):
		for n in _wm_nodes():
			if not seen.has(int(n.ev)):
				out += super._dests(int(n.ev), seen)
	return out


func _landings(eid: int, seen := {}) -> Array:
	var out: Array = super._landings(eid, seen)
	if _wm_event(eid):
		for n in _wm_nodes():
			if not seen.has(int(n.ev)):
				out += super._landings(int(n.ev), seen)
	return out


## 接触触发的角色 (标志 0x10, 主角撞上就开始事件, field.try_move → 0x47c345): 黑龙大地图上的地点图标都是这种
## (例 墨丘 12001 的 7003 / 7004 / 7018, ACT 16000, 标志 0x1290, 没有 0x6c00 所以基类不当候选)
func _contact_cands() -> Array:
	var out: Array = []
	for a in field.actors.values():
		if a == field.player or a.hidden or not (a.flags & 0x10) or a.event_id <= 0 or field._can_talk(a):
			continue
		if field.event_code(a.event_id).is_empty():
			continue
		out.append({"key": "A%d:%d" % [a.id, a.event_id], "eid": a.event_id, "kind": "A", "actor": a, "dests": _dests(a.event_id)})
	return out


## 主角脚下没有碰撞地面 (见 _trigger 的说明; 读进来的存档也可能停在这种点上): 就近 (每 25 一圈, 最远 500) 找有地面、不被挡的点挪过去
func _unstick() -> void:
	var p: Vector3 = field.player.gpos
	if field.floor_at(p, p.y) != null:
		return
	for r in range(1, 21):
		for k in 16:
			var q := p + Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0)) * 25.0 * r
			var fy: Variant = field.floor_at(q, p.y)
			if fy == null or absf(float(fy) - p.y) > 100.0:
				continue
			q.y = fy
			if field._blocked_by_box(q):
				continue
			_say("  主角脚下没有碰撞地面 %s, 挪到 %s" % [str(p.round()), str(q.round())])
			field.player.set_game_pos(q)
			return


func _candidates() -> Array:
	if field.player:
		_unstick()
	return super._candidates()


func _candidates_all() -> Array:
	var out: Array = []
	var all: Array = (super._candidates_all() + _contact_cands()).filter(func(c): return not _dead_door(int(c.eid), field.map_id))
	var box_wm := {}
	for c in all:
		if c.kind == "B" and _wm_event(int(c.eid)):
			box_wm[int(c.eid)] = true
	for c in all:
		if not _wm_event(int(c.eid)):
			out.append(c)
			continue
		if c.kind != "B":
			# 角色开的选点和本图某个框是同一个事件 (例 墨丘角色 7368 的事件就是框 7366): 同一个界面, 框那边已经拆过, 不重复。
			# 别的 (剧情事件最后才开选点, 例 鲁班遗迹 B 13013 姬良的 353: 置 1081 等之后 op 0xc7) 同框一样按节点拆开
			# (角色照常对话, 界面打开后选这个节点)。以前一律丢掉, 353 永远不试, 鲁班遗迹里来回跑到判卡住
			if box_wm.has(int(c.eid)) or c.kind != "A":
				continue
			for n in _wm_nodes():
				out.append({"key": "W%d@%d:A%d" % [int(n.id), field.map_id, (c.actor as FieldActor).id], "eid": int(n.ev),
					"run_eid": int(c.eid), "kind": "A", "actor": c.actor, "dests": super._dests(int(n.ev)), "wm": int(n.id)})
			continue
		var bi := str(c.key).get_slice(":", 1)
		for n in _wm_nodes():
			out.append({"key": "W%d@%d:%s" % [int(n.id), field.map_id, bi], "eid": int(n.ev), "run_eid": int(c.eid),
				"kind": "B", "box": c.box, "dests": super._dests(int(n.ev)), "wm": int(n.id)})
	return out


## 选点出口只当通道 (同基类对大地图的处理: 剧情先走地面出口, 例 墨丘先进 210 → 12101, 不先飞去别的地区)
## 出口评分只看「按现在的旗标会走到的那一支」的目的地 (_live_dests): 例 纹锦 1F 的门 7012 有一支 (旗标) 去 12102,
## 按全部分支算成「通往没去过的图」3 分, 和楼梯门 7013 (→ 12505 夫人, 剧情要去) 同分, 同分时事件框先于角色, 一直从 7012 出去
func _exit_score(c: Dictionary) -> int:
	if _story_unrun(int(c.get("run_eid", c.eid))) and not c.has("wm"):
		return 3   # 没执行过的主线事件带换图 (例 封神台 343 刺杀秦皇 → 战斗 + 换到东海滨): 当最高分出口, 见 _story_unrun
	var live: Variant = _live_dests(int(c.get("run_eid", c.eid)))
	var sc: int
	if live is Array and not c.has("wm"):
		var c2 := c.duplicate()
		c2.dests = live
		sc = super._exit_score(c2)
	else:
		sc = super._exit_score(c)
	return mini(sc, 1) if c.has("wm") else sc


## 主线剧情事件 (talks1-1..1-4, 事件号 < 2000; talks2 起是路人 / 资源 / 宝箱, Talks3 7000+ 是门) 还没执行过。
## 带换图的主线事件框 (例 封神台 13024 的 343 刺杀秦皇: 演出 + 战斗 189 + 换到东海滨 13020) 在基类里只算「出口」:
## 远处地图的 _map_fresh 不看带换图的框, 出口评分又按目的地图新不新排 (13020 去过) → 342 之后机器人从 7207 离开封神台,
## 再也不回来, 在临淄客栈二楼判卡住。没执行过的主线事件当最高分出口, 远处地图里也算「还有可试的」
## 门 / 传送框 (≥ 2000) 按现在的旗标会 call_event 一个没执行过的主线事件, 也算 (例 神农峡 13042 的传送框 7335「神农峡-->墨家三」:
## 0x4bd (831 置) 之前只是换到墨家据点 3, 之后 call_event(901) 主线; 以前它只当普通出口, 831 之后机器人在机关山里来回跑判卡住)
func _story_unrun(eid: int) -> bool:
	if eid >= 2000:
		var ce := _live_call(eid)
		return ce > 0 and ce < 2000 and not field.events_run.has(ce)
	return eid > 0 and not field.events_run.has(eid)


func _box_fresh_ok(eid: int) -> bool:
	return super._box_fresh_ok(eid) or _story_unrun(eid)


## 从事件开头按当前状态走条件跳转, 返回会执行到的 change_map 目的地; 遇到没法静态判断的指令 (选项、随机、call_event 等) → null
const STATIC_OPS := ["if_flag_goto", "if_not_flag_goto", "if_all_flags_goto", "if_any_flag_goto", "goto", "if_money_ge_goto",
	"if_actor_var_ge_goto", "if_actor_var_eq_goto"]


func _live_dests(eid: int) -> Variant:
	return _live_walk(eid, false)


## 按当前状态从开头走到的第一个 call_event 目标 (没有 / 没法静态判断 → -1)
func _live_call(eid: int) -> int:
	var r: Variant = _live_walk(eid, true)
	return int(r) if r is int else -1


func _live_walk(eid: int, want_call: bool) -> Variant:
	var code: Array = field.event_code(eid)
	if code.is_empty():
		return null
	var at := {}
	for i in code.size():
		at[int(code[i][0])] = i
	var pc := 0
	var out: Array = []
	for _n in 2000:
		if pc >= code.size():
			return out
		var ins: Array = code[pc]
		pc += 1
		var op := str(ins[1])
		var a := ins.slice(2)
		var to := -1
		match op:
			"end":
				return out
			"change_map":
				out.append(int(a[0]))
				if not want_call:
					return out
				# 找 call_event 时接着走: 门事件常常先换图再判断旗标调主线 (例 巴蜀黑茧迷宫1 13055 的 7843: 换到 13058 后 if not 0x459 → call_event(955))
			"goto":
				to = int(a[0])
			"if_flag_goto":
				to = int(a[1]) if State.test_flag(int(a[0])) else -1
			"if_not_flag_goto":
				to = int(a[1]) if not State.test_flag(int(a[0])) else -1
			"if_all_flags_goto":
				to = int(a[1]) if (a[0] as Array).all(func(f): return State.test_flag(int(f))) else -1
			"if_any_flag_goto":
				to = int(a[1]) if (a[0] as Array).any(func(f): return State.test_flag(int(f))) else -1
			"if_money_ge_goto":
				to = int(a[1]) if State.money >= int(a[0]) else -1
			"if_actor_var_ge_goto":
				to = int(a[3]) if State.actor_var(int(a[0]), int(a[1])) >= int(a[2]) else -1
			"if_actor_var_eq_goto":
				to = int(a[3]) if State.actor_var(int(a[0]), int(a[1])) == int(a[2]) else -1
			"call_event":
				return int(a[0]) if want_call else null
			"menu_switch", "random_goto", "op_00c7", "if_item_goto", "if_near_actor_goto", "if_actor_var_le_goto", \
					"if_actors_collide_goto", "if_actor_stopped_goto", "if_has_monster_goto", "if_monster_room_goto":
				return null
		if to >= 0:
			if not at.has(to):
				return null
			pc = at[to]
	return null


## 选项死循环保护: 一次触发里事件绕回同一条等待指令超过 LOOP_VISITS 次 (例 墨家据点小孩 2016 的排字谜: 8 选 1 连选 8 次,
## 错了问「再猜一次?」默认选第一项「好」→ 永远重猜) → 之后的选项一律选最后一项 (一般是「不 / 离开」)。只是机器人的选法, 不改游戏
## (每帧看各事件 VM 当前指令, 进入一条新指令记一次; 选项框活不过一帧, 直接数窗口会漏)
const LOOP_VISITS := 8
var _vm_last := {}    # VM 实例 → 上一帧的 pc
var _pc_visits := {}  # "VM:pc" → 进入次数
var _in_trigger := false
var _loop_said := false


func _menu_tick() -> void:
	if not _in_trigger:
		return
	for v in field.vms:
		var id: int = v.get_instance_id()
		var pc := int(v.pc)
		if _vm_last.get(id, -1) == pc:
			continue
		_vm_last[id] = pc
		var k := "%d:%d" % [id, pc]
		_pc_visits[k] = int(_pc_visits.get(k, 0)) + 1
		if int(_pc_visits[k]) >= LOOP_VISITS:
			if not _loop_said:
				_loop_said = true
				_say("选项循环: 事件 %d 第 %d 次回到 @%d, 之后的选项都选最后一项" % [int(v.eid), int(_pc_visits[k]), int(v.code[pc - 1][0]) if pc > 0 else 0])
			field.dialog.auto_seq = []
			field.dialog.auto_choice = 99


func _trigger(c: Dictionary, choice: int, travel: bool) -> void:
	_vm_last.clear()
	_pc_visits.clear()
	_loop_said = false
	_in_trigger = true
	_wm_pick = int(c.get("wm", -1))
	if _wm_pick >= 0:
		_say("大地图选点 → %s" % str(c.key))
	var fl0: Array = State.flags.keys().filter(func(f): return int(f) not in temp_flags)
	var party0: Array = State.party.duplicate()
	var lite0 := _lite_hash()
	var lite0_nm := _lite_hash_nomoney()
	var money0: int = State.money
	var pos0: Vector3 = field.player.gpos
	var map0: int = field.map_id
	var dk := "%d#%d" % [int(c.eid), _dep_snap(int(c.eid)).hash()]
	var ev0 := _actor_events()
	await super._trigger(c, choice, travel)
	# 剧情给角色换了事件 (set_actor_event, 例 306 把仓海君 / 项伯换成 308): 新事件算「热」(见 _is_hot)
	var ev1 := _actor_events()
	for aid in ev1:
		if int(ev1[aid]) > 0 and ev0.get(aid, -1) != ev1[aid]:
			_recent_events[int(ev1[aid])] = progress
	for e in _recent_events.keys():
		if progress - int(_recent_events[e]) >= HOT_SPAN:
			_recent_events.erase(e)
	# 基类把主角瞬移到事件框里面一步 (框中心方向 ±75); 框中心下面可能没有碰撞地面 (例 韩国古墓 2 的提示点 273, (10025–10500, 8250–8500)
	# 碰撞网格是空的, 画面上有地板): 事件没挪主角时就留在悬空的点上, 泛洪只剩 1 格 → 卡住。真人只会踩到框边, 这里挪回触发前的位置
	if field.player and field.map_id == map0 and field.floor_at(field.player.gpos, field.player.gpos.y) == null:
		_say("  触发后主角脚下没有碰撞地面 %s, 挪回 %s" % [str(field.player.gpos.round()), str(pos0.round())])
		field.player.set_game_pos(pos0)
	# 换图 + 只花了钱 (住店: 洛阳酒楼 2173 → 12533、临淄客栈 2261 → 12534, 每次扣钱): 基类在「换图无剧情变化」那支就返回了,
	# 走不到「只花钱」拉黑; 依赖里有金钱 (M), 钱一变快照就变, 永远算没试过 → 店里 / 楼上来回住到判卡住。这里补记 _spend_only
	if field.map_id != map0 and State.money < money0 and _lite_hash_nomoney() == lite0_nm:
		_spend_only[int(c.eid)] = _spend_key(int(c.eid))
		_say("  只花了钱的换图 %s ev%d: 依赖 (不含金钱) 不变就不再触发" % [c.key, int(c.eid)])
	if not travel:
		if _lite_hash() == lite0:
			_nochange[dk] = int(_nochange.get(dk, 0)) + 1
		else:
			_nochange.erase(dk)
	_wm_pick = -1
	_in_trigger = false
	# 寻路时顺路触发的候选 (travel) 让剧情旗标变了 (例 纹锦 2F 的纹锦 5 → 224 第一段置 1005, 要再找她说第二段才置 1006):
	# 基类只当「跑图」, 还把它记成走不通的出口 (224 里有 change_map, 算出口) → 再也不找她。这里算成推进, 并放开这个出口
	# 走过 / 试过之后出现过的剧情状态 (旗标 / 变量 / 道具 / 金钱 / 触发框 / 队伍)。寻路途中的旗标变化只有「到了没出现过的状态」才算推进:
	# 机关山迷宫 2 ↔ 白舆谷的门 7327 / 7326 每次进出置 / 清旗标 18, 以前每走一次都算推进 (还把 18 当新旗标去热门寻路),
	# 两张图之间来回走永远不判卡住 (存档 104 起跑, 1300 秒都在 13037 / 13038 之间)
	var lh := _lite_hash()
	var lite_new := not _lite_seen.has(lh)
	_lite_seen[lh] = true
	_lite_seen[lite0] = true
	if travel and lite_new:
		var fl1: Array = State.flags.keys().filter(func(f): return int(f) not in temp_flags)
		var new_fl := fl1.filter(func(f): return f not in fl0)
		if new_fl.size() or fl1.size() != fl0.size() or State.party != party0:
			blocked_exits.erase(c.key)
			_exit_uses.erase(c.key)
			_travels_since_progress = 0
			progress += 1
			for f in new_fl:
				_recent_flags[int(f)] = progress
			_say("PROGRESS (寻路途中) %s ev%d 旗标 %s" % [c.key, int(c.eid), str(new_fl)])
	if _loop_said:   # 绕圈的事件: 依赖不变就不再试别的选项组合 (2016 的组合数有 81 种, 每种都要绕一圈)
		_looped[int(c.eid)] = _dep_snap(int(c.eid)).hash()


var _looped := {}   # 事件号 → 当时的依赖快照哈希
var _lite_seen := {}   # _lite_hash → true


## 刚被剧情换到某个角色身上的事件 → 第几次推进时换的 (只留最近 HOT_SPAN 次推进)。
## 基类的「热」只看事件依赖的旗标是否刚得到; 308 这类事件开头不判断旗标 (依赖为空), 永远不热 —— 306 之后寻路被依赖旗标 60 等的
## 别处支线 (12002 / 13003) 吸走, 没回馆舍 1F 找仓海君。黑龙剧情推进大量靠 set_actor_event, 这里把新换上的事件也当热
var _recent_events := {}


func _actor_events() -> Dictionary:
	var out := {}
	for aid in State.actors:
		var s: Dictionary = State.actors[aid]
		if s.has("event"):
			out[int(aid)] = int(s.event)
	return out


## 热 = 剧情刚换到角色身上的事件、依赖新旗标的事件 (基类), 以及按现在的旗标会执行到没执行过的主线事件的 (_story_unrun)。
## 后者例 神农峡 13042 的传送框 7335: 831 置 0x4bd 后它 call_event(901) (墨家据点 3 毁坏, 主线); 0x4bd 是很久以前置的,
## 不算新旗标, 寻路只按远近找「还有没试的」, 被旧迷宫里的传送角色 (例 13026 的 525–537) 吸走, 一直到不了 13042
func _is_hot(eid: int) -> bool:
	return _recent_events.has(eid) or _story_unrun(eid) or super._is_hot(eid)


func _route(cands: Array) -> Variant:
	if _recent_flags.is_empty():   # 基类只在有新旗标时先找热的; 这里总是先找 (热的含没执行过的主线事件, 见 _is_hot)
		var h: Variant = _route_bfs(cands, true, true)
		if h != null:
			return h
	return super._route(cands)


## 同一事件在同样的依赖下连续 NOCHANGE_MAX 个选项组合都毫无变化 → 剩下的组合不再试 (例 2016 排字谜换到郝龙 2033 身上后,
## 81 种组合每种都要演一遍)
const NOCHANGE_MAX := 6
var _nochange := {}


func _lite_hash_nomoney() -> int:
	return [State.flags.keys().filter(func(f): return int(f) not in temp_flags), State.actor_vars, State.items,
		State.triggers_off.keys(), State.party].hash()


func _lite_hash() -> int:
	return [State.flags.keys().filter(func(f): return int(f) not in temp_flags), State.actor_vars, State.items, State.money,
		State.triggers_off.keys(), State.party].hash()


func _fresh_choice(c: Dictionary, zone_aware := true) -> int:
	if _looped.get(int(c.eid)) == _dep_snap(int(c.eid)).hash():
		return -1
	if int(_nochange.get("%d#%d" % [int(c.eid), _dep_snap(int(c.eid)).hash()], 0)) >= NOCHANGE_MAX:
		return -1
	return super._fresh_choice(c, zone_aware)


func _wm_tick() -> void:
	for ch in field.get_children():
		if ch is WorldMapSwd4 and not ch.is_queued_for_deletion() and ch._ev_out == -1:
			var pick: Dictionary = {}
			for n in WorldMapSwd4.NODES:
				if int(n.id) == _wm_pick:
					pick = n
			if pick.is_empty() and WorldMapSwd4.cancel_ok:   # 没指定 (例 别的事件里开的选点), 界面允许 Esc ([0xa35538], 0x48943c): 取消
				_say("大地图选点: 没有指定节点, 取消")
				ch._exit(-1)
			elif pick.is_empty():
				# 事件 op 0xc7 开的界面不许取消 (cancel_ok 只由道具 / 菜单 0x489070 置), 真人必须选一个: 取第一个能选的节点
				var ns := _wm_nodes()
				if ns.is_empty():
					_say("大地图选点: 没有指定节点也没有可选节点, 取消")
					ch._exit(-1)
				else:
					_say("大地图选点: 没有指定节点 (不能取消), 选第一个 %d" % int(ns[0].id))
					WorldMapSwd4.set_cur_node(int(ns[0].id))
					ch._exit(int(ns[0].ev))
			else:
				WorldMapSwd4.set_cur_node(int(pick.id))
				ch._exit(int(pick.ev))


## 事件 return_to_title (0xa9 以外的 288 / 480 / 1625 / 1902 的回标题分支) 把场景换成标题: 机器人跟着被删, 进程会挂着 → 先报告退出
## abort_to_title 是 call_deferred 换场景: 事件在协程 (信号 / 计时器恢复) 里回标题时, 换场景发生在机器人下一次 _process 之前,
## 机器人直接被删 (结局 1902 实测: 停在标题, 没有 DONE)。所以离开场景树时也查一次
func _exit_tree() -> void:
	if field and is_instance_valid(field) and field.aborted and not _abort_seen:
		_abort_seen = true
		var ev: Array = field.vms.map(func(v): return v.eid)
		_finish("DONE (回标题, 事件 %s)" % str(ev) if field.events_run.has(1901) else "STUCK (回标题, 事件 %s)" % str(ev))


func _process(dt: float) -> void:
	if field and field.aborted and not _abort_seen:
		_abort_seen = true
		var ev: Array = field.vms.map(func(v): return v.eid)
		_finish("DONE (回标题, 事件 %s)" % str(ev) if field.events_run.has(1901) else "STUCK (回标题, 事件 %s)" % str(ev))
		return
	if field:
		_wm_tick()
		_menu_tick()
		_fx_cap_tick()
		_gameover_tick()
		_summon_tick()
		_tianshu_tick()
	super._process(dt)


## 天书开放后 (旗标 9, 主菜单「天書」0x4b2986 的条件) 进一次天书再出来, 同真人: 第一次进天书 (0x4ce660 → 0x4d1a60) 设施表为空时才建
## 第一间住屋 (茅草屋 3 格) 并收入妖怪 0x86, 之后妖怪才有地方住。剧情的 0x122 (0x4f2ea0, 住屋有空格才跳) 靠它:
## 例 机关屋 14989 何舅 722「我可以进去了吗？」没空格只说「等等，等我们先准备一下」—— 机器人从没开过天书, 设施表一直是空的,
## 722 永远不往下走, 判卡住 (存档 104)。只在设施表为空时做一次 (主菜单 → 天書 → 离开 → 关菜单), 不建别的设施
var _ts_state := 0   # 0 没做 / 1 等菜单 / 2 等天书 / 3 完成


func _tianshu_tick() -> void:
	match _ts_state:
		0:
			if State.test_flag(9) and State.sw4_fac.is_empty() and not _in_trigger and _idle() and field.vms.is_empty():
				_say("天书开放了但还没进过 (设施表为空): 打开主菜单进天书一次")
				_ts_state = 1
				field.open_menu()
		1:
			var m: Node = field.get_node_or_null("MainMenu")
			if m and m is MainMenuSwd4:
				m._enter_tianshu()
				_ts_state = 2
		2:
			var t: Node = field.get_node_or_null("Tianshu")
			if t == null or not (t is TianshuSwd4) or not field.vms.is_empty() or not field.dialog.windows.is_empty():
				return
			if State.sw4_fac.is_empty():
				return
			_say("  进过天书: 设施 %d 个, 居民 %d; 离开天书、关菜单" % [State.sw4_fac.size(), Sw4Facility.population().size()])
			var m2: Node = (t as TianshuSwd4).menu
			(t as TianshuSwd4).leave()
			if is_instance_valid(m2):
				m2.close_menu(0)
			_ts_state = 3


## 怪物召唤界面 (事件 0xa4 → SummonSwd4, 例 凤凰洞复活鸟 413「要使用封印之蛋吗？」选「使用」) 事件要等它关掉才往下走;
## 机器人不召唤, 替真人按 Esc 关掉 (0x49ef32: 右键 / Ctrl / Esc → 0x49ecc0 关闭)。以前没人按, 413 停在 0xa4, 看门狗 600 秒判卡住
func _summon_tick() -> void:
	for ch in field.get_children():
		if ch is SummonSwd4 and not ch.is_queued_for_deletion() and int(ch.state) == 0:
			_say("怪物召唤界面: 不召唤, 按 Esc 关闭")
			ch.close()



# ---------------- 泛洪缓存 ----------------
## 黑龙城镇大 (墨家据点 12101 约 1 万格、55 个角色), 一次泛洪约 5 秒; 基类一步里会泛洪 4–5 次 (_zone、_candidates、
## 触发前快照的 _zone……), 大多在同一帧、同一块可走区域、同样的状态下 → 结果相同。同一帧内起点落在上次结果里、
## 状态 (旗标 / 触发框开关 / 可穿过记录) 没变就直接复用 (只影响机器人自己的计算, 不改游戏行为)
var _fl_frame := -100000000   # 上次泛洪的时刻 (毫秒)
const FL_KEEP_MS := 20000
var _fl_key := 0
var _fl_reach := {}
var _fl_walls: Array = []


func _flood(start_at: Variant = null) -> void:
	# 角色的显示 / 标志 / 动作 (站着不动的) 也算进去: 门是角色, 开门只换动作 (例 韩国古墓 1 的石门 10254, 事件 252 播 5 → 7 开门, 旗标不变)
	var acts := []
	for a in field.actors.values():
		acts.append([a.id, a.hidden, a.flags, a.pose if (a.path as Array).is_empty() else -1])
	var key := [field.map_id, State.flags.size(), State.flags.keys().hash(), State.triggers_off.keys().hash(), passable.hash(), _flood_nowalls, acts].hash()
	# 跨帧也复用 (FL_KEEP 秒内): 会走动的 NPC 位置变了只影响机器人估算的可走格, 触发时本来就是瞬移过去
	if start_at == null and field.player and Time.get_ticks_msec() - _fl_frame < FL_KEEP_MS and _fl_key == key:
		var p: Vector3 = field.player.gpos
		var ys: Array = []
		for k in _fl_reach:
			if k.x == roundi(p.x / GRID) and k.y == roundi(p.z / GRID):
				ys.append(_fl_reach[k])
		if ys.any(func(y): return absf(float(y) - p.y) < LAYER_DY * 5.0):
			_reach = _fl_reach.duplicate()
			_walls_dbg = _fl_walls.duplicate()
			return
	super._flood(start_at)
	if start_at == null:
		_fl_frame = Time.get_ticks_msec()
		_fl_key = key
		_fl_reach = _reach.duplicate()
		_fl_walls = _walls_dbg.duplicate()


## 同 field.blocked_by_actor_at, 但别的角色的盒子、主角相对盒子每次泛洪只算一次 (角色在泛洪期间不动)
var _ab_frame := -1
var _ab_rel: Array = []
var _ab_boxes: Array = []   # [[盒子, 角色], ...]


func _actor_blocked(g: Vector3, overlap: Array) -> bool:
	if _ab_frame != Engine.get_process_frames():
		_ab_frame = Engine.get_process_frames()
		_ab_rel = field.actor_box(field.player, -field.player.gpos)
		_ab_boxes.clear()
		for a in field.actors.values():
			if a == field.player or a.id > 0xff00 or a.hidden or a.flags & 0x5:
				continue
			_ab_boxes.append([field.actor_box(a), a])
	var box := [_ab_rel[0] + g.x, _ab_rel[1] + g.y, _ab_rel[2] + g.z, _ab_rel[3] + g.x, _ab_rel[4] + g.y, _ab_rel[5] + g.z]
	for e in _ab_boxes:
		if e[1] not in overlap and field.box_overlap(box, e[0]):
			return true
	return false



## 测试用 --ap-fx-cap=N: 挂点粒子发射器合并后的倍数 mult 封顶 N (只影响画面, 不影响剧情状态)。
## 原因: 循环动作每圈重新挂粒子, 旧发射器按原版照常发射并合并进新的 (mult 累加, 见 field_actor._tick_er / FxEmitter.merge_from),
## 墨家据点 12101 几分钟就到 mult 2 万, 每帧发射循环 rate × mult × delta 次 → 一帧 1 秒, 自动通关几乎走不动。
## 粒子性能本身归粒子任务处理, 这里只是让剧情测试跑得动; 不给参数时不动
var _fx_cap := -2


func _fx_cap_tick() -> void:
	if _fx_cap == -2:
		_fx_cap = -1
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--ap-fx-cap="):
				_fx_cap = int(a.substr(12))
	if _fx_cap < 1 or Engine.get_process_frames() % 30 != 0:
		return
	for n in field.find_children("*", "MultiMeshInstance3D", true, false):
		if n is FxEmitter and int(n.mult) > _fx_cap:
			n.mult = _fx_cap


# ---------------- 远处地图上的角色 ----------------
## 远处地图的「还有没试的候选」(_map_fresh) 和角色门 (_map_exits) 要算上被脚本搬过去的角色 (place_actor_map, State.actors 记着
## map = 这张图、本图 MAPS.DAT 段 2 没有它的记录), 生成规则同 field 进图 (field.gd 常驻角色表: 用它原始记录的标志 / 事件, 没有记录时标志 0x2000)。
## 以前只看本图初始记录: 洛阳城 311 置 1024 后, 下一步是去馆舍 1F 12512 再找仓海君 (角色 22, 由 306 / 2105 搬过去, 事件 303 第二支置 1025
## → 酒楼 7069 调 306 → 仓海君 / 项伯 换成事件 308), 但 12512 的记录里没有 22, 机器人认为那张图没东西可试, 在旧地图之间来回跑到判卡住
func _map_npcs(mid: int) -> Array:
	var out: Array = super._map_npcs(mid).duplicate()
	var have := {}
	for r in out:
		have[int(r.actor)] = true
	for aid in State.actors:
		var s: Dictionary = State.actors[aid]
		if have.has(int(aid)) or int(s.get("map", -1)) != mid or int(aid) >= 0xff00 or int(aid) == 0:
			continue
		var base: Dictionary = field.base_recs.get(int(aid), {})
		var act := int(s.get("act", base.get("act", aid)))
		if act >= 12000 and act < 15000:
			continue
		out.append({"actor": int(aid), "act": act, "pos": s.get("pos", [0, 0, 0]), "event": int(base.get("event", 0)),
			"flags": int(s.get("flags", base.get("flags", 0x2000)))})
	return out


## 无条件的角色门 (依赖为空、事件里有换图, 例 酒楼二楼的下楼门 7111) 不算远处地图「还有可试的」—— 同基类对事件框只看没有换图的框。
## 门只在寻路时当通道触发, 基类寻路触发不记 tried, 门角色在 _map_fresh 里就永远算没试过, 有门的图全都「新鲜」, 寻路分不出远近
func _npc_fresh_ok(eid: int) -> bool:
	return not (_deps(eid).is_empty() and not _dests(eid).is_empty())


# ---------------- 角色门 ----------------
## 黑龙的进出门大多是 ACT 30 的「门」角色 (标志 0x1af0, 事件里 change_map; 例 墨家据点纹锦 1F 上二楼 7013), 不是事件框。
## 基类寻路只走事件框 → 从别的图回不到「门后面还有新图」的地方 (墨家据点卡住: 12504 的楼梯门 7013 → 12505 夫人 218 没去)
func _route_kinds() -> Array:
	return ["B", "A"]


func _map_exits(m: int) -> Array:
	return _map_exits_raw(m).filter(func(x): return not _dead_door(int(x[1]), m))


## 死路门 (机器人选路): 纯换图的门 (事件里只有换图 / 镜头 / 淡入淡出 / 文字, 不改任何状态), 按现在的旗标会去的那张图
## 一个出口都没有 (事件框、没隐藏的门角色、被搬过去的角色、选点都算) → 进去就再也出不来, 不当候选也不当寻路的边。
## 例 机关山迷宫2 13037 的 7705 (822 show_actor 0x1e19 之后显示) → 机关屋内 壬 14989: 屋里唯一出口 7706 被 718 的
## hide_actor(0x1e1a) 藏起来, 之后没有任何剧本再显示它。逆向核对 (SWD4.exe) 原版也出不来:
##   hide_actor 0x23 = 0x40c9b1: 在场时置实例 +0x1a4 位 1 并 0x4955e0(id, 1, 1) 写常驻表 +0x16; 进图 0x406c00 / 0x4074f0 把 +0x16 抄回 +0x1a4;
##   接触触发 0x493f80 (0x494005) 跳过位 1 的角色; 存档 0x4a4b30 整张常驻表 (每条 0x18 字节) 照存;
##   能离开地图的道具 / 法术 (符纸鹤 3075 0x4be89e、乘龙念法 5314 0x4b8e8d) 都要地图标志 0x80 (大地图), 14989 没有。
## 所以是原版的死路 (真人进去也只能读档), 机器人不进, 游戏不改
const DOOR_OPS := ["script_begin", "script_end", "set_pose", "set_facing", "fade", "change_map", "window_color",
	"text_char_spacing", "text_line_spacing", "text", "end", "nop", "reset_move_speed", "play_sound"]


func _dead_door(eid: int, from_map: int) -> bool:
	var code: Array = field.event_code(eid)
	if code.is_empty():
		return false
	for ins in code:
		var op := str(ins[1])
		if not (op in DOOR_OPS or op.begins_with("camera_") or op.begins_with("cutscene_")):
			return false
	var live: Variant = _live_dests(eid)
	if not (live is Array) or (live as Array).size() != 1:
		return false
	var d: int = int(live[0])
	return d != from_map and _map_exits_raw(d).is_empty()


func _map_exits_raw(m: int) -> Array:
	var out: Array = super._map_exits(m)
	for r in _map_npcs(m):
		var aid := int(r.actor)
		var s: Dictionary = State.actors.get(aid, {})
		if s.has("map") and int(s.map) != m:
			continue
		if bool(s.get("hidden", int(r.get("flags", 0)) & 0x1)) or not (int(r.get("flags", 0)) & 0x6c10):   # 0x10 = 接触触发
			continue
		var eid := int(s.get("event", r.get("event", 0)))
		if eid <= 0 or _dests(eid).is_empty():
			continue
		var rp: Array = s.get("pos", r.get("pos", [0, 0, 0]))
		out.append(["A%d:%d" % [aid, eid], eid, Vector3(rp[0], rp[1], rp[2])])
	return out



## 战败画面 (BattleHudSwd4.game_over 状态 201, 0x4640ec 前「请按ENTER键离开」) 要按确定才离开: 机器人替真人按一下,
## 之后由 field.start_battle 的自动通关分支升级重打 (不允许输的战斗)
func _gameover_tick() -> void:
	for ch in field.get_children():
		if ch is Battle and ch.get("hud") != null:
			var h = ch.hud
			var go = h.get("_go")
			if go is Dictionary and int(go.get("st", 0)) == 201 and float(go.get("fade", 1.0)) <= 0.0:
				(h.get("_ev") as Array).append(["ok", false])



# ---------------- 图内传送: 按已知的连通关系寻路 ----------------
## 基类 _portal 在「本区域没有可试的」时按候选顺序挑一个本状态下没从这里用过的传送, 相当于不回溯的随机走;
## 全用过就返回 null, 接着 _route 先把本图记成 stale 再寻路 → 同一张图的别的区域永远算「没东西」。
## 地裂迷宫 13028 是 24 个上下踏板 (5501–5524, 接触触发, 脚本 move_to_follow_cam 送到另一层) 串起来的 13 块区域
## (逆向 / 泛洪核对见 development.md 2026-11-28 地裂迷宫): 入口 → 5501 → … → 5521 → 主线 506 那块要连坐 9 段,
## 机器人在前几块之间来回坐, 传送用完就判卡住。
## 这里改成: 记下的图内传送 (links: 触发点 → 落点) 当边, 区域 = 泛洪连通区 (_comp_at), 从主角所在区域 BFS 到
## 「有还没试过的候选」(同基类 others 的条件) 的最近区域, 第一步用现在走得到的那个传送。找不到 (目标区域没探索过等) 才走基类。
## 只改机器人选路, 不改游戏
const PORTAL_BFS_MAX := 3   # 同一状态、同一区域、同一个第一步最多用几次 (落点记录过时时不死循环)
var _portal_bfs_used := {}


func _portal(cands: Array) -> Variant:
	var mid: int = field.map_id
	var lk: Array = links.get(mid, [])
	var here := _comp_at(mid, field.player.gpos)
	if lk.is_empty() or here < 0:
		return super._portal(cands)
	var by_key := {}
	for c in cands:
		by_key[c.key] = c
	var goals := {}   # 连通区 → 候选键
	for c in _candidates_all():
		if by_key.has(c.key):
			continue
		var story: bool = c.kind == "B" and not c.dests.is_empty() and not field.events_run.has(int(c.eid)) and int(c.eid) < 7000
		if not (c.kind == "A" or c.dests.is_empty() or story) or _fresh_choice(c, false) < 0:
			continue
		var p: Vector3
		if c.kind == "A":
			p = (c.actor as FieldActor).gpos
		elif c.kind == "B":
			p = Vector3(c.box.pos[0], c.box.pos[1], c.box.pos[2])
		else:
			continue
		var cc := _comp_at(mid, p)
		if cc >= 0 and cc != here and not goals.has(cc):
			goals[cc] = c.key
	if goals.is_empty():
		return super._portal(cands)
	var queue: Array = []   # [连通区, 第一步候选, 步数]
	for l in lk:
		if by_key.has(str(l[2])):
			var nc := _comp_at(mid, l[1])
			if nc >= 0 and nc != here:
				queue.append([nc, by_key[str(l[2])], 1])
	var seen := {here: true}
	var g := _gstate()
	while queue.size():
		var e: Array = queue.pop_front()
		var nc: int = e[0]
		if seen.has(nc):
			continue
		seen[nc] = true
		if goals.has(nc):
			var c0: Dictionary = e[1]
			var uk := "%d#%s#%s" % [g, _cur_zone, c0.key]
			if int(_portal_bfs_used.get(uk, 0)) >= PORTAL_BFS_MAX:
				break
			_portal_bfs_used[uk] = int(_portal_bfs_used.get(uk, 0)) + 1
			_say("图内寻路: 区域 %d → %d (%d 段, 那里有 %s), 先用 %s" % [here, nc, int(e[2]), str(goals[nc]), str(c0.key)])
			return c0
		for l in lk:
			if _comp_at(mid, l[0]) == nc:
				var n2 := _comp_at(mid, l[1])
				if n2 >= 0 and not seen.has(n2):
					queue.append([n2, e[1], int(e[2]) + 1])
	return super._portal(cands)


# ---------------- 机器人记忆: 执行过的事件 ----------------
## field.events_run (执行过的事件, 只给自动通关判断进度 / 「没执行过的主线事件」用) 不在存档里 (存档格式两作共用, 不动),
## 读档后旧的主线事件又各被当成新鲜试一次。这里随机器人记忆文件 (ap_memory_N.json, 跟 --ap-save 档位走) 一起存 / 读
func _save_mem(slot: int) -> void:
	super._save_mem(slot)
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(_mem_path(slot)))
	if not (j is Dictionary):
		return
	j["events_run"] = field.events_run.keys().map(func(e): return int(e))
	var f := FileAccess.open(_mem_path(slot), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(j))


func _load_mem() -> void:
	super._load_mem()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--load="):
			var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(_mem_path(int(a.substr(7)))))
			if j is Dictionary and j.has("events_run"):
				for e in j.events_run:
					field.events_run[int(e)] = true
				_say("机器人记忆: 执行过的事件 %d 个" % (j.events_run as Array).size())




## 两个位置是否同一块连通区。基类: 有一个不知道 → 当同一块。这里改成: 落点那块知道、目标那块从没泛洪到过 → 不算同一块
## (泛洪会走遍落点所在的整块, 目标要是和它连通早就泛洪到了)。落点不知道的仍当同一块 (没去过的落点照样值得去探索)。
## 例 巴蜀黑茧迷宫-1 13055 (三层叠起来的迷宫, 门两两成对, 层间由阻挡盒隔开): 主线门 7843 在另一块从没去过,
## 机器人以为从 7840 的落点 (6001, 1606, 4319; 入口那块) 走得到 7843, 热门寻路每次都选 7839 → 13056 死胡同 → 7840 回来,
## 来回 16 次; 真正的路是 7837 → 13056 B → 7834 → 13055 西块 → 7835 → 13057 → 7842 → 7843 那块 (按导出碰撞 + 阻挡盒泛洪核对)
func _same_area(mid: int, a: Variant, b: Variant) -> bool:
	if a == null or b == null:
		return true
	var ca := _comp_at(mid, a)
	var cb := _comp_at(mid, b)
	# 大地图 (标志 0x80) 不这样判: 地点 / 军队图标是盒子很大的接触触发角色 (例 秦地 12006 的 11217), 中心点所在格常常泛洪不到,
	# 从别的落点进图才碰得到 (14980 → 7763 回来的落点)
	if ca >= 0 and cb < 0 and not (int(field.maps.get(str(mid), {}).get("flags", 0)) & 0x80):
		return false
	return ca < 0 or cb < 0 or ca == cb


# ---------------- 自动门框 ----------------
## 自动门框 (真人直接走过去的): 事件只开关事件框、放音效、淡入淡出门角色、置 / 清旗标、按旗标跳转, 并且它置 / 清的旗标
## 只被别的自动门框判断 (例 云彩之塔迷宫前段 13061 的门 2: 1017「开」= set_trigger(1017, 0) / set_trigger(1018, 1) / 音效 /
## fade_actor_alpha(8062) / 置 0xce8; 1018 = 若 0xce8 则反过来; 门 1 的「关」框 1016 同样)。门角色 8061 / 8062 标志 0x12c4
## 含 0x4 (不挡路), 门本身不挡; 全部剧本里判断 0xce7 / 0xce8 的只有这几个门框 (430 只清不判断)。
## 以前这些框当墙 (同别的事件框): 走过「开」框后「关」框启用, 把走廊切成两半, 机器人在 1017 / 1018 之间判卡住,
## 走不到门那边的小壶中仙 430。当「镜头框」一样的无关框处理 (不当墙、不当候选)。只改机器人, 不改游戏
const AUTODOOR_OPS := ["set_trigger", "play_sound", "fade_actor_alpha", "set_flag", "clear_flag", "if_flag_goto", "if_not_flag_goto",
	"goto", "end", "nop"]
var _autodoor_cache := {}
var _flag_testers := {}   # 旗标 → {事件号: true} (全部剧本里判断它的事件)


func _trivial(eid: int, seen := {}) -> bool:
	return super._trivial(eid, seen) or _autodoor(eid)


func _autodoor(eid: int) -> bool:
	if _autodoor_cache.has(eid):
		return _autodoor_cache[eid]
	_autodoor_cache[eid] = false
	var code: Array = field.event_code(eid)
	if code.is_empty():
		return false
	var touched: Array = []
	for ins in code:
		var op := str(ins[1])
		if op not in AUTODOOR_OPS:
			return false
		if op == "set_flag" or op == "clear_flag":
			touched.append(int(ins[2]))
	if _flag_testers.is_empty():
		_build_flag_testers()
	for f in touched:
		for t in _flag_testers.get(f, {}):
			if int(t) != eid and not _autodoor_ops_only(int(t)):
				return false
	_autodoor_cache[eid] = true
	return true


func _autodoor_ops_only(eid: int) -> bool:
	for ins in field.event_code(eid):
		if str(ins[1]) not in AUTODOOR_OPS:
			return false
	return true


func _build_flag_testers() -> void:
	for fn in ["talks1-1", "talks1-2", "talks1-3", "talks1-4", "talks2", "talks3"]:
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(Game.extracted_dir.path_join("game/events/%s.json" % fn)))
		if not (d is Dictionary):
			continue
		var by_key := {}
		for e in d.events:
			by_key.get_or_add(str(d.events[e]), []).append(int(e))
		for key in d.codes:
			for ins in d.codes[key]:
				var op := str(ins[1])
				var fl: Array = []
				if op == "if_flag_goto" or op == "if_not_flag_goto":
					fl = [int(ins[2])]
				elif op == "if_all_flags_goto" or op == "if_any_flag_goto":
					fl = (ins[2] as Array).map(func(x): return int(x))
				for f in fl:
					for e2 in by_key.get(str(key), []):
						_flag_testers.get_or_add(f, {})[e2] = true
	_flag_testers[-1] = {}   # 标记已建


## 热门寻路 (基类在本图没挑到不换图的候选时, 先于本图的出口跑): 本图就有「热」且还有没试过的选项组合的候选, 或者寻路的第一步本身
## 还有没试过的选项 → 不寻路, 让出口那轮按没试过的选项试它。
## 例 云彩之塔 13061 的小壶中仙 430: 既是去 13065 的「门」(选「二」→ 7631), 又要选「三」交第二份居所地权 (0x1cdc → 7633 上三层)。
## 热门寻路每次把它当第一步、按选项 0 (二) 送去 13065, 再从 13065 按 7632 回来, 来回 20 多趟, 「三」永远没试
func _route_bfs(cands: Array, allow_world: bool, hot := false) -> Variant:
	if hot:
		for c in cands:
			if _is_hot(int(c.get("run_eid", c.eid))) and _fresh_choice(c) >= 0:
				return null
	var r: Variant = super._route_bfs(cands, allow_world, hot)
	# 热门寻路的第一步本身在本图还有没试过的选项 → 不当通道 (通道一律按选项 0、不记「试过」), 交给出口那轮正常试
	if hot and r is Dictionary and _fresh_choice(r) >= 0:
		return null
	return r


## 载具飞越 (field._vehicle_glide, SWD4 0x492b51): 世界地图上 ACT 51 时脚下没有地面, 沿方向每步 16 (载具速度 0x4aef16) 往前探最多 50 步,
## 竖直线段 (y + 100) → (y − 500) 有地面就飞得过去。泛洪同样处理, 否则机器人只认得落点附近的小块 (齐地 12006, 273 格判卡住)
func _gap_jump(e: Vector3, dv: Vector3) -> Variant:
	var r: Variant = super._gap_jump(e, dv)
	if r != null or not (field.map_flags() & 0x80) or field.player == null or field.player.act != 51:
		return r
	for i in range(1, 51):
		var q: Vector3 = e + dv * 16.0 * float(i)
		if q.x < 0 or q.z < 0:
			return null
		var fy: Variant = field.floor_at(q, e.y - 400.0, 400.0)   # floor_at 线段 (y_ref + dy + 100) → (y_ref − 100) = (y + 100) → (y − 500)
		if fy != null:
			q.y = fy
			return q
	return null



## 接触触发角色的触发点: 基类只看离角色中心 600 以内的格 (调查 / 点击的距离); 接触触发看的是盒子, 盒子很大的角色
## (例 秦地 12006 的 11208–11217, ACT 70 / 76: 站在 (9050, 6600) 就已经碰到 1400 外的 11213 的盒子) 从盒子边就能触发。
## 这些角色另找: 全部可走格里 _talk_hit (含上面的接触规则) 成立、离中心最近的那格
func _reach_spot(c: Dictionary) -> Variant:
	var r: Variant = super._reach_spot(c)
	if r != null or c.kind != "A":
		return r
	var ac := c.actor as FieldActor
	if ac == null or not (ac.flags & 0x10):
		return r
	var bd := 1e18
	for k in _reach:
		var g := Vector3(k.x * GRID, _reach[k], k.y * GRID)
		var dd := Vector2(g.x - ac.gpos.x, g.z - ac.gpos.z).length_squared()
		if dd < bd and _talk_hit(ac, g):
			bd = dd
			r = g
	return r
