extends Node
## 游戏进度 (autoload: State)。对应原版内存里的: 旗标位图 0xafdc58 / 触发区禁用位图 0xafe058 / 角色私有变量 gmRoleVar
## [0xafe95c] / 背包 0xbceca0 / 金钱 [0xbcec84] / 木材·金属·煤炭·技术点 [0xbcec88..94] / 常驻角色表 [0xafe958]
## 任务没有专门的数据: 任务 i (Mission.gll ID 7001+i) 接取 = 旗标 7001+i, 完成 = 旗标 7257+i (0x483e14)

signal flags_changed
signal inventory_changed
signal message(text: String)   # 「任务更新」「得到 X」等 (由事件脚本自己显示, 这里只做通知)

## 存档目录: 苍之涛 user://saves (沿用), 别的游戏 user://<id>/saves;
## 便携模式 (程序旁有 orig/) 落 <程序目录>/userdata/saves; 本类不依赖 game.gd, 第三方补丁替换 game.gdc 后便携存档照样生效
static func save_dir() -> String:
	# 不用 Portable 类 —— 本文件会打进补丁包, 官方 pck 里没有这个全局类注册
	var base := OS.get_executable_path().get_base_dir()
	if DirAccess.dir_exists_absolute(base.path_join("orig")):
		return base.path_join("userdata").path_join("saves")
	return Game.user_path("saves")

var flags := {}              # 旗标号 → true
var triggers_off := {}       # 事件号 → true (set_trigger 禁用)
var actor_vars := {}         # "角色号:槽" → 值
var items := {}              # 物品号 → 数量 (节点 +6 + +8; 苍之涛见 Bag)
var item_new := {}           # 苍之涛: 背包「新得到的数量」(节点 +8, 0x461f55 类型 1; 整理 0x489b97 才并进普通数量)
var item_order: Array = []   # 苍之涛: 背包链表顺序 (0xbceca0, 表头在前: 新放进来 / 刚用过的在前)
var money := 0
var wood := 0
var metal := 0
var coal := 0
var tech := 0                # 木甲技术点数: 可用 ([0xbcec94])
var tech_total := 0          # 木甲技术点数: 累计获得 ([0xbcec98], 只增不减)
var jg_nodes: Array = [10]   # 机关页: 已学的技术节点 (10 = 根节点, 初始就已学)
var jg_granted: Array = []   # 机关页: 已授予的机关板 (板号 0..26)
var mech_lv := {}            # 木甲术等级: 法术号 6024–6027 → 1..3
var regs: Array = [0, 0, 0, 0, 0, 0, 0, 0, 0]   # 全局变量 0xafe858+4n (1 = 连续战斗剩余场数)
var countdown_maps: Array = []   # 连续战斗计数有效的地图 (0xafe860.., 事件 0xa1)
var ts_houses: Array = []    # 天书房舍 [{type, pos:[x,y,z], seq}] (链表 0xea2aa4)
var guard_hp := {}           # 护驾退驾后的剩余生命 (怪物 id → HP; 战斗结束回满时清掉)
var ts_grid: Array = []      # 天书建造格 20×17 (0 不可建 / 1 可建 / 2 已占, 0xdd6720)
var ts_residents: Array = [] # 天书居民 [{id, house}] (链表 0xea5168; house 0 = 闲置)
## 天书仙术道场 (逆向见 tianshu_dojo.gd): 当前修练 0xa763f0、修练记录链表 0xa763c0 (表头在前)、仙术装备表 0xa807f0 (20 格)
var dojo_cur := {"spell": 0, "prog": 0, "need": 0, "done": 0}
var dojo_list: Array = []    # [{spell, prog, need, done}], [0] = 表头 (最近新建的)
var xian_equip: Array = []   # 20 格仙术编号 (道场画面只用前 8 格)
var party: Array = [1]       # 队伍角色号 (1 车芸 …)
var guest_obj := 0           # 黑龙: 客串友军的物件号 [0xb3e940] (事件 op 0x95 写; 0 时战斗里用 3)。事件 0x95 未接, 暂恒 0
var sw4_fac: Array = []      # 黑龙: 天书设施链表 [0xedf884] (妖怪住在住屋设施的槽位里, 见 Sw4Facility)
var sw4_seen := {}            # 黑龙: 0x470600 类 0 登记计数 (妖怪号 → 次数; 不随存档, 跨存档存在 fame.dat 0x471220 / 0x471450, 见 Sw4Fame)
var sw4_new := {}             # 黑龙: 背包新品数量 (节点 +8; items = +6 + +8, 见 Sw4Bag)
var sw4_order: Array = []     # 黑龙: 背包链表顺序 (0xc0f220)
var sw4_grid: Array = []      # 黑龙: 天书建造格 0xe136d0 (13×14 int, 0 不可建 / 1 空 / 2 占用; 随存档 0x4a51f7 / 0x4a6370)
var sw4_train := {}           # 黑龙: 仙术道场当前修练 0xab8f70 {id +4, prog +6, need +8, done +0xc} (随存档)
var sw4_learned: Array = []   # 黑龙: 已修练仙术链表 [0xab8f40] (节点 {id, prog, need, done}, 表头在前; 随存档)
var sw4_magic: Array = []     # 黑龙: 已装备仙术 0xac0de0 + k·0x250 (8 格 u16, 0 止; 随存档)
var sw4_gs: Array = []        # 黑龙: 鬼神阵合成能力 0xac0610 + 0x240k (k = 0, 1; 0x4e2910 算, 战斗读; 随存档)
var sw4_art: Array = []       # 黑龙: 法宝成长记录 (链表 [0xa31d24] 类别 1 节点, 表头在前, 见 Sw4Artifact)
var sw4_wm_node := 3818       # 黑龙: [0x529b38] 大地图当前节点 (存档 +0x0fe, 读档 0x4a5edd; .data 初值 3818, 新游戏不重置 → reset() 不清)
var sw4_tint: Array = []      # 黑龙: 场景绘制色 [0xac5284] (0x34) 的 [R, G, B], 空 = 没设过; 存档 +0xa24 (0x4a4c8f), 读档非 0 才恢复 (0x4a68cf)
var sw4_tmark := 0            # 黑龙: [0xb3e980] 法宝「游戏时间」计数的起点 (= 上次清零时的 int(play_seconds); [0xb3e980] = 游戏秒数 − 它; 存档块 0xb3e940 +0x40)
var members := {}            # 角色号 → {"hp","mp","sp","lv","exp", ...} (战斗用, 由 Battle 初始化)
var equip := {}              # 角色号 (1 车芸 / 2 嬴诗 / 3 桓远之) → 装备栏 [武器, 身体, 饰品, 鞋, 法宝…] (物品编号)
var skills := {}             # 角色号 → 已学技能编号
var artifact_exp := {}       # 法宝编号 → 修练值 (战斗经验的 1/10 分给装备着的可修练法宝)
var artifact_lv := {}        # 法宝编号 → 修练等级 (原版记录 +0x12 单独存, 每场战斗最多升一级 0x403419; 旧存档没有时按修练值推算)
## 常驻角色表: 角色号 → {"map": 地图号, "pos": [x,y,z], "facing": 度, "act": ACT, "pose": 动作, "hidden": bool,
##   "event": 调查事件, "ai": AI 号}。place_actor_map 等指令改写, 进入地图时据此放置 (覆盖 MAPS.DAT 的初始摆放)
var actors := {}
var map_music := {}          # 地图号 → [曲目A, 次数, 曲目B, 次数] (set_map_music)
var map_id := 0
var player_pos := Vector3.ZERO
var player_facing := 0.0
var play_seconds := 0.0
var just_loaded := false   # 刚读档 (field 重进场景时不套用启动调试参数)


func reset() -> void:
	map_floor = 1
	minimap_mode = 0
	flags.clear()
	triggers_off.clear()
	actor_vars.clear()
	items.clear()
	item_new = {}
	item_order = []
	money = 0
	wood = 0
	metal = 0
	coal = 0
	tech = 0
	tech_total = 0
	jg_nodes = [10]
	jg_granted = []
	mech_lv = {}
	regs = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	countdown_maps = []
	ts_houses = []
	ts_grid = []
	guard_hp = {}
	ts_residents = []
	dojo_cur = {"spell": 0, "prog": 0, "need": 0, "done": 0}
	dojo_list = []
	xian_equip = []
	xian_equip.resize(20)
	xian_equip.fill(0)
	party = [1]
	guest_obj = 0
	view_snap = {}
	sw4_fac = []
	sw4_seen = {}
	sw4_new = {}
	sw4_order = []
	sw4_art = []
	sw4_tint = []
	sw4_grid = []
	sw4_train = {}
	sw4_learned = []
	sw4_magic = []
	sw4_gs = []
	sw4_tmark = 0
	members.clear()
	equip.clear()
	artifact_exp.clear()
	artifact_lv.clear()
	skills.clear()
	actors.clear()
	map_music.clear()
	map_id = 0
	play_seconds = 0.0


func _process(delta: float) -> void:
	play_seconds += delta


func test_flag(n: int) -> bool:
	return flags.has(n)


func set_flag(n: int, on := true) -> void:
	if on:
		flags[n] = true
	else:
		flags.erase(n)
	flags_changed.emit()


func trigger_enabled(event_id: int) -> bool:
	return not triggers_off.has(event_id)


func set_trigger(event_id: int, enabled: bool) -> void:
	if enabled:
		triggers_off.erase(event_id)
	else:
		triggers_off[event_id] = true


func actor_var(actor: int, slot: int) -> int:
	return int(actor_vars.get("%d:%d" % [actor, slot], 0))


func set_actor_var(actor: int, slot: int, v: int) -> void:
	actor_vars["%d:%d" % [actor, slot]] = clampi(v, 0, 0xffff)


func give_item(id: int, n: int) -> void:
	if n > 0 and not is_swd4() and ((id >= 3001 and id <= 4999) or (id >= 5500 and id <= 5999)):
		Fame.add_item(id)   # 道具图鉴: 放进背包时登记 (0x461f55)
	if is_swd4():   # 黑龙: 新品 / 普通两个数量 + 链表顺序 (0x487570 类型 1 / 0x487d60, 见 Sw4Bag)
		if n > 0:
			Sw4Bag.add(id, n, 1)
		elif n < 0:
			Sw4Bag.take(id, -n)
		inventory_changed.emit()
		return
	# 苍之涛: 放进背包一律是类型 1「新得到」(0x461f55 的 38 处调用逐个查过, 见 Bag); 扣先扣普通数量 (0x46245a)
	if n > 0:
		Bag.add(id, n, 1)
	elif n < 0:
		Bag.take(id, -n)
	inventory_changed.emit()


func item_count(id: int) -> int:
	return int(items.get(id, 0))


func add_res(kind: String, d: int) -> void:
	set(kind, maxi(int(get(kind)) + d, 0))
	inventory_changed.emit()


## 任务状态: 0 未接, 1 进行中, 2 完成 (Mission.gll ID 7001+i)
func mission_state(mission_id: int) -> int:
	if test_flag(mission_id + 256):
		return 2
	return 1 if test_flag(mission_id) else 0


## 队员 (角色号 1 车芸 / 2 嬴诗 / 3 桓远之): 首次用到时取 ObjDATA 的主角记录 (含初始等级的数值)
## 黑龙: 角色号 = ObjData 1 / 2 / 4 (队员槽 0 / 1 / 2), 数值按 level_swd4 的公式现算 (见 _swd4_*)
func member(m: int) -> Dictionary:
	if not members.has(m):
		Battle.load_db()
		if is_swd4():
			members[m] = _swd4_new_member(m)
			return members[m]
		var r := Battle.obj(m)
		var lv := int(r.get("level", 1))
		var d := {"lv": lv, "exp": exp_threshold(lv - 1), "juji": 0, "status": 0,
			"hp_max": int(r.get("hp", 1)), "mp_max": int(r.get("mp", 0)), "sp_max": int(r.get("sp", 0))}
		for k in ["atk", "def", "spd", "matk", "mdef", "hit", "eva", "mhit", "meva", "crit"]:
			d[k] = int(r.get(k, 0))
		d.hp = d.hp_max
		d.mp = d.mp_max
		d.sp = d.sp_max
		members[m] = d
	return members[m]


## 升到 lv+1 级所需的累计经验 (LEVEL.GLL 经验表); 黑龙每个队员槽一段 (m = 角色号, 0 = 槽 0)
func exp_threshold(lv: int, m := 0) -> int:
	if is_swd4():
		if lv <= 0:
			return 0
		var row := _swd4_row(SWD4_SLOTS.find(m) if m else 0, lv)
		return int(row.exp_next) if row.size() else 1 << 30
	for row in Battle.db.get("exp", []):
		if int(row[0]) == lv:
			return int(row[1])
	return 0 if lv <= 0 else 1 << 30


## 战斗用属性 = 队员数值 + 装备加成。装备的 hp/mp/sp 是上限加成；命中/回避/仙命中/仙回避也计入，
## 否则带这些属性的武器、防具、饰品、鞋装上后完全看不出来。
func member_stats(m: int) -> Dictionary:
	var d := member(m)
	var out := {}
	if is_swd4():
		# 0x486d60(rec, −1): 装备栏 +0x50a 的 8 格逐个读记录, 加 攻 +0x3c → +0x54c / 防 +0x3e → +0x54e / 速 +0x44 → +0x552 /
		# 仙攻 +0x46 → +0x554 / 仙防 +0x48 → +0x556; 第 0 格 (武器) 的攻击另存 +0x55c。命中 +0x550 / 仙命 +0x558 不加。
		# (+0x575 / +0x576 两个字节加值未逆向, 不做)
		for k in SWD4_STATS:
			out[k] = int(d.get(k, 0))
		# 第 4 格起的法宝成长记录加值 (0x486edc → 0x487380(队员, 物品, 1)): 攻 +0x20 / 防 +0x22 / 速 +0x24 / 仙攻 +0x26 / 仙防 +0x28
		var ab := Sw4Artifact.bonus(m)
		for k in ["atk", "def", "spd", "matk", "mdef"]:
			if out.has(k):
				out[k] += int(ab[k])
		out["x55c"] = 0
		var eq: Array = equip.get(m, [])
		for i in mini(eq.size(), 8):
			if int(eq[i]) == 0:
				continue
			var r := Battle.obj(int(eq[i]))
			for k in ["atk", "def", "spd", "matk", "mdef"]:
				out[k] += int(r.get(k, 0))
			if i == 0:
				out["x55c"] = int(r.get("atk", 0))
		return out
	for k in ["atk", "def", "spd", "matk", "mdef", "hit", "eva", "mhit", "meva", "crit"]:
		out[k] = int(d.get(k, 0))
	for k in ["hp_max", "mp_max", "sp_max"]:
		out[k] = int(d.get(k, 0))
	for it in equip.get(m, []):
		if int(it) == 0:
			continue
		var r := Battle.obj(int(it))
		for k in ["atk", "def", "spd", "matk", "mdef", "crit", "hit", "eva", "mhit", "meva"]:
			out[k] += int(r.get(k, 0))
		out.hp_max += int(r.get("hp", 0))
		out.mp_max += int(r.get("mp", 0))
		out.sp_max += int(r.get("sp", 0))
	return out


## 地图上的异常状态位 (与 BattleUnit.status / Formula.ST_* 同一套位)。战斗结束写回这里，
## 地图菜单的解毒草 / 溶石魔羽 / 返思铃 / 破元仙露 / 绝情断欲膏 才有东西可解。
func status_mask(m: int) -> int:
	return int(member(m).get("status", 0)) & 0x0BFC


func set_status_mask(m: int, mask: int) -> void:
	member(m).status = mask & 0x0BFC


## 清掉 mask 里实际存在的状态位，返回清掉的位；一位都没有时返回 0（菜单据此判「目前不需要恢复」）。
func clear_status(m: int, mask: int) -> int:
	var d := member(m)
	var old := int(d.get("status", 0))
	var hit := old & mask & 0x0BFC
	if hit:
		d.status = old & ~hit
	return hit


## 获得经验; 返回升到的各个等级。升级: 加上成长表该级一行 (HP MP SP 攻 防 仙攻 仙防 命中 回避 仙命中 仙回避 速度 习得法术),
## HP/MP/SP 全满, 上限 99 级 (0x403311)
func add_exp(m: int, e: int) -> Array:
	var d := member(m)
	var ups: Array = []
	if is_swd4():
		# 升级条件 +0x4c4 (累计经验) ≥ +0x4c8 (下一级) 且 等级 < 60 (0x47adbe)
		d.exp = int(d.exp) + e
		while int(d.lv) < SWD4_LV_CAP and int(d.exp) >= exp_threshold(int(d.lv), m):
			_level_up(m)
			ups.append(int(d.lv))
		return ups
	if int(d.lv) >= 99:
		return ups
	d.exp = int(d.exp) + e
	while int(d.lv) < 99 and int(d.exp) >= exp_threshold(int(d.lv)):
		_level_up(m)
		ups.append(int(d.lv))
		# 车芸升级 (旗标 7 = 机关已开放): 木甲技术点数 += 点数表该级的获得点数 (0x456f68「獲得木甲技術 %d 點」)
		if m == 1 and test_flag(7):
			var g := tech_gain(int(d.lv))
			tech += g
			tech_total += g
	return ups


## 升一级 (0x403311): 加成长表该级一行, 学会该级法术, HP/MP/SP 全满
func _level_up(m: int) -> void:
	var d := member(m)
	if is_swd4():
		_swd4_level_up(m, d)
		return
	d.lv = int(d.lv) + 1
	for row in Battle.db.growth.get(str(m), []):
		if int(row[0]) == int(d.lv):
			var keys := ["hp_max", "mp_max", "sp_max", "atk", "def", "matk", "mdef", "hit", "eva", "mhit", "meva", "spd"]
			for i in keys.size():
				d[keys[i]] = int(d.get(keys[i], 0)) + int(row[i + 1])
			if int(row[13]):
				var sk: Array = skills.get(m, [])
				if not sk.has(int(row[13])):
					sk.append(int(row[13]))
					skills[m] = sk
	d.hp = d.hp_max
	d.mp = d.mp_max
	d.sp = d.sp_max


# ---------------- 黑龙队员数值 (tools/level_swd4.py, 依据 0x49e680 开局 / 0x4045a0 升级 / 0x404800 推导) ----------------

const SWD4_SLOTS := [1, 2, 4]   # 队员槽 0/1/2 ← ObjData 1/2/4 (0x49e69a)
const SWD4_LV_CAP := 60
const SWD4_STATS := ["atk", "def", "hit", "spd", "matk", "mdef", "mhit"]   # +0x54c +0x54e +0x550 +0x552 +0x554 +0x556 +0x558
const SWD4_NAMES := {0: "水镜", 1: "姬良"}   # 槽 0/1 默认名 (水鏡 / 姬良); 槽 2 (0x49e7a7) 拷 ObjData 名字


static func is_swd4() -> bool:
	return str(Game.profile.get("id", "")) == "swd4"


## x87 结果存成 float32 的截断
static func f32(x: float) -> float:
	return PackedFloat32Array([x])[0]


## LEVEL.GLL 段 slot 里等级 lv 那一行 {lv, inc[8], skill, exp_next}
func _swd4_row(slot: int, lv: int) -> Dictionary:
	var segs: Array = Battle.db.get("level_segments", [])
	if slot < 0 or slot >= segs.size():
		return {}
	for row in segs[slot]:
		if int(row.lv) == lv:
			return row
	return {}


## 开局版倍率 (0x49e8a4): >60 分支把循环变量乘 1.1, 系数只乘 1.2
static func swd4_init_mult(lv: int) -> float:
	var m := 1.0
	var i := 6
	while i < 100 and i <= lv:
		if i <= 60:
			m = f32(m * f32(1.2))
		else:
			i = int(i * f32(1.1))
		i += 5
	return m


## 升级版倍率 (0x4046cd): ≤60 乘 1.2, >60 乘 1.1
static func swd4_levelup_mult(lv: int) -> float:
	var m := 1.0
	var i := 6
	while i < 100 and i <= lv:
		m = f32(m * f32(1.2 if i <= 60 else 1.1))
		i += 5
	return m


## A[i] = ftol((F[i]·15·mult + lv·15) / 10) (0x49e95d / 0x40474a)
static func swd4_base_attrs(F: Array, lv: int, mult: float) -> Array:
	var a: Array = []
	for f in F:
		a.append(int(f32(f32(f32(f32(float(f)) * 15.0) * mult) + float(lv * 15)) / 10.0))
	return a


## 0x404800: 由 8 项属性推导上限与战斗数值 (开局、升级都覆盖重算; 道具永久加成 +0x4f4.. 未接, 为 0)
static func swd4_derived(A: Array, lv: int) -> Dictionary:
	var m := f32(1.02)
	for _i in lv:
		m = f32(m * f32(1.02))
	var hp := int(f32((A[0] * 5 + f32(A[3] / 2.0) + f32(A[6] / 2.0)) * m) + 80.0)
	return {
		"hp_max": hp,                                                                       # +0x4e4
		"mp_max": (A[7] * 5 + (A[2] + A[5]) / 4 + A[6] / 2) / 4 * 6,                        # +0x4ee
		"sp_max": (A[1] * 5 + A[4] / 2 + A[6] / 2) / 4 * 6,                                 # +0x4f2
		"atk": int((A[1] * 5 + A[4] / 2 + A[6] / 2) / 2.5),                                 # +0x54c
		"def": (A[0] * 5 + A[3] / 2 + A[6] / 2) / 4,                                        # +0x54e
		"hit": (A[3] * 2 + A[4] + A[6]) / 4,                                                # +0x550
		"spd": int(f32(f32((100 - lv) / 7.0) + f32((A[3] + A[4]) / 15.0))),                 # +0x552
		"matk": (A[2] * 3 + A[7] / 2 + A[6] / 2) / 3,                                       # +0x554
		"mdef": (A[5] * 3 + A[7] / 2 + A[6] / 2) / 4,                                       # +0x556
		"mhit": (A[2] + A[3] + A[4] + A[6]) / 4,                                            # +0x558
	}


## 开局 (0x49e680): F = 键 0x26b4 值 / 10 (+0x51c f32), 等级 = 键 0x26b3 (+0x55a), 经验 = 上一级的累计值, 回满
func _swd4_new_member(m: int) -> Dictionary:
	var r := Battle.obj(m)
	var slot := SWD4_SLOTS.find(m)
	var lv := int(r.get("level", 1))
	var F: Array = (r.get("attr_coef", [0, 0, 0, 0, 0, 0, 0, 0]) as Array).map(func(c): return f32(int(c) / 10.0))
	var mult := swd4_init_mult(lv)
	var A := swd4_base_attrs(F, lv, mult)
	var d := {"lv": lv, "exp": exp_threshold(lv - 1, m) if lv > 1 else 0, "juji": 0, "F": F, "mult": mult, "A": A,
		"name": str(SWD4_NAMES.get(slot, r.get("name", "")))}
	if Mods.chars.has(m) and Mods.chars[m].has("name"):   # 创意工坊改队员名字 (ModSwd4._chars; 原版槽 0/1 用默认名)
		d.name = str(Mods.chars[m].name)
	d.merge(swd4_derived(A, lv), true)
	d.hp = d.hp_max
	d.mp = d.mp_max
	d.sp = d.sp_max
	return d


## 升级 (0x4045a0): A = 公式 (新等级, 升级版倍率) + 该级行 inc (覆盖, 不累加以前各级), 推导重算, 回满; 该级行的法术 (+0x12) 学会
func _swd4_level_up(m: int, d: Dictionary) -> void:
	d.lv = int(d.lv) + 1
	var lv := int(d.lv)
	var A := swd4_base_attrs(d.get("F", []), lv, swd4_levelup_mult(lv))
	var row := _swd4_row(SWD4_SLOTS.find(m), lv)
	if row.size():
		var inc: Array = row.inc
		for i in mini(A.size(), inc.size()):
			A[i] = (int(A[i]) + int(inc[i])) & 0xffff
		if int(row.get("skill", 0)):
			var sk: Array = skills.get(m, [])
			if not sk.has(int(row.skill)):
				sk.append(int(row.skill))
				skills[m] = sk
	d.A = A
	d.merge(swd4_derived(A, lv), true)
	d.hp = d.hp_max   # 0x404800 回满用的是重算出的上限 (+0x4e0 = +0x4e4, 0x4048e7)
	d.mp = d.mp_max
	d.sp = d.sp_max
	# 0x404657: 然后 0x486d60(队员, −1) 把装备全部加回, 第 4 格起含法宝记录的 生命 / 灵力 / 体力上限加值 (0x487380) —— 只加上限, 不加现值
	var ab := Sw4Artifact.bonus(m)
	d.hp_max = int(d.hp_max) + int(ab.hp)
	d.mp_max = int(d.mp_max) + int(ab.mp)
	d.sp_max = int(d.sp_max) + int(ab.sp)


## 雪肌冰鲍 3803 (0x488ffa 道具号 0xEDB 分支): 99 级 → 无效; 否则经验 = 升到下一级的累计值 (+0x544 ← +0x548),
## 升一级 (0x403311, 回满 = 倒下的也救起, 清倒下标志 +0x568 bit1); 车芸另加该级木甲点数 — 这里不查旗标 7 (与战斗升级 0x456f4f 不同)
func item_level_up(m: int) -> bool:
	var d := member(m)
	if int(d.lv) >= 99:
		d.lv = 99
		return false
	d.exp = exp_threshold(int(d.lv))
	_level_up(m)
	if m == 1:
		var g := tech_gain(int(d.lv))
		tech += g
		tech_total += g
	return true


## 木甲技术点数表 (LEVEL.GLL 条目 20): 该级获得点数 (0x40360c) / 1..lv 累计 (0x403631)
func tech_gain(lv: int) -> int:
	for row in Battle.db.get("techpts", []):
		if int(row[0]) == lv:
			return int(row[1])
	return 0


func tech_sum(lv: int) -> int:
	var t := 0
	for k in range(1, lv + 1):
		t += tech_gain(k)
	return t


## 法宝修练等级 (LEVEL.GLL 修练表: 修练值达到第 k 级所需值即为 k 级) 与该级参数
func artifact_level(id: int) -> int:
	if artifact_lv.has(id):
		return int(artifact_lv[id])
	var rows: Array = Battle.db.get("refine", {}).get(str(id), [])
	var lv := 1
	for k in rows.size():
		if rows[k].size() and int(artifact_exp.get(id, 0)) >= int(rows[k][0]):
			lv = k + 1
	return lv


func artifact_params(id: int) -> Array:
	var rows: Array = Battle.db.get("refine", {}).get(str(id), [])
	if rows.is_empty():
		return []
	return (rows[artifact_level(id) - 1] as Array).slice(1)


## 战斗结算加修练值 (0x44c5d7 类型 1: 记录 +0x14 += n, 再调 0x403419): 等级 < 5、没满级、修练值 ≥ 下一级门槛 → 只升一级;
## 升到 5 级时记满级并把修练值设成这一级的门槛。返回是否升级 (写进记录 +8, 结算第一次确认时弹「法宝【%s】升级」)
func artifact_gain(id: int, n: int) -> bool:
	var rows: Array = Battle.db.get("refine", {}).get(str(id), [])
	var lv := artifact_level(id)
	artifact_exp[id] = int(artifact_exp.get(id, 0)) + n
	artifact_lv[id] = lv
	if lv >= 5 or lv >= rows.size() or rows[lv].is_empty() or int(artifact_exp[id]) < int(rows[lv][0]):
		return false
	artifact_lv[id] = lv + 1
	if lv + 1 >= 5:
		artifact_exp[id] = int(rows[lv][0])
	return true


## 道场修练记录 (0x462d93): 按仙术编号在链表里找, 有就覆写 进度 / 需要 / 完成, 没有就新建插到表头。编号 0 不做事
func dojo_store(n: Dictionary) -> void:
	var id := int(n.get("spell", 0))
	if id == 0:
		return
	for x in dojo_list:
		if int(x.spell) == id:
			x.prog = int(n.prog)
			x.need = int(n.need)
			x.done = int(n.done)
			return
	dojo_list.push_front({"spell": id, "prog": int(n.prog), "need": int(n.need), "done": int(n.done)})


## 战斗中 (开战 0x440324 加、结束 0x4406cc 删) 和主菜单奇术页 (0x48260f / 0x48280e) 里桓远之的技能 = 原有 + 装备着的仙术
## (0x461f55 模式 1 临时加, 再 0x4623ca 按编号排序; 仙术 7401–7433 比他所有技能编号大, 所以排在后面、按编号升序)
func skills_with_xian(m: int) -> Array:
	var out: Array = (skills.get(m, []) as Array).duplicate()
	if m != 3:
		return out
	var extra: Array = []
	for id in xian_equip:
		if int(id) != 0 and not out.has(int(id)) and not extra.has(int(id)):
			extra.append(int(id))
	extra.sort()
	return out + extra


## 仙术修练需要值 (仙术记录 +0xb8, kv 0x3F9): 以发行包里的 res://data/dojo_need.json (make dojo-data, 我们提取的) 为准,
## 没有这个文件 (开发机) 再看提取数据的 learn_need。玩家本机提取的旧数据表没有 learn_need, 不用重新提取
var _dojo_need := {}


func dojo_need(spell: int) -> int:
	if _dojo_need.is_empty() and FileAccess.file_exists("res://data/dojo_need.json"):
		_dojo_need = JSON.parse_string(FileAccess.get_file_as_string("res://data/dojo_need.json"))
	if _dojo_need.has(str(spell)):
		return int(_dojo_need[str(spell)])
	return int(Battle.obj(spell).get("learn_need", 0))


## 0x462e89: 当前修练就是 id → 当前; 否则链表节点; 都没有 → {}
func dojo_find(id: int) -> Dictionary:
	if int(dojo_cur.spell) == id:
		return dojo_cur
	for x in dojo_list:
		if int(x.spell) == id:
			return x
	return {}


## 可修练 = 修练表里有升级门槛
func artifact_refinable(id: int) -> bool:
	var rows: Array = Battle.db.get("refine", {}).get(str(id), [])
	return rows.size() > 1 and rows[1].size() > 0 and int(rows[1][0]) > 0


## heal_member (0x8b, 0x40b0ee): 队员 id 只接受 1–4 (数据里只用 1/2/3; 以前「0 = 全队」是推测, 删掉);
## 档案 +0x48 清第 2 位 (倒下: 结算经验 0x455dc1 跳过、复活道具 0x488ffa 也清它);
## HP += 并夹在 [0, 上限]; MP += 并夹在 [0, 上限]; 体力 += 只夹上限 (原版没有夹 0)
func heal_member(id: int, hp: int, mp: int, sp: int) -> void:
	var m: Dictionary = members.get(id, members.get(str(id), {}))
	if id < 1 or id > 4 or m.is_empty():
		return
	m.hp = clampi(int(m.get("hp", 0)) + hp, 0, int(m.get("hp_max", 1)))
	m.mp = clampi(int(m.get("mp", 0)) + mp, 0, int(m.get("mp_max", 0)))
	m.sp = mini(int(m.get("sp", 0)) + sp, int(m.get("sp_max", 0)))
	m.down = false


func actor_rec(id: int) -> Dictionary:
	if not actors.has(id):
		actors[id] = {}
	return actors[id]


# ---------------- 存档 ----------------

var cam := {}   # 存档 / 读档时的地图镜头 (OrigCamera.to_save), 进图恢复后清空
var map_floor := 1      # 小地图楼层 [0x4e48c8], 存档保存
var minimap_mode := 0   # 小地图三态 [0xafe894] (存档块 0xafe858): 0 不透明, 1 半透明, 2 隐藏
var view_snap := {}     # 黑龙事件 0xa2 / 0xa3 的地图 + 镜头快照 (原版缓冲随存档, 0x4a55de / 0x4a66b0), 见 field.save_view_state

func to_dict() -> Dictionary:
	var d := _to_dict()
	if not is_swd4():
		d["item_new"] = item_new   # 苍之涛背包「新得到的数量」(存档两个数量都存; 顺序不用存: 读档后按编号排序)
	if is_swd4():
		d["guest_obj"] = guest_obj   # 黑龙才有的字段 (苍之涛存档格式不变)
		d["view_snap"] = view_snap
		d["sw4_grid"] = sw4_grid
		d["sw4_train"] = sw4_train
		d["sw4_learned"] = sw4_learned
		d["sw4_magic"] = sw4_magic
		d["sw4_gs"] = sw4_gs
		d["sw4_fac"] = Sw4Facility.to_save()
		d["sw4_new"] = sw4_new
		d["sw4_order"] = sw4_order
		d["sw4_art"] = Sw4Artifact.to_save()
		d["sw4_tint"] = sw4_tint
		d["sw4_tmark"] = sw4_tmark
		d["sw4_wm_node"] = sw4_wm_node
	return d


func _to_dict() -> Dictionary:
	return {"flags": flags.keys(), "triggers_off": triggers_off.keys(), "actor_vars": actor_vars, "items": items,
		"equip": equip, "skills": skills, "money": money, "wood": wood, "metal": metal, "coal": coal, "tech": tech, "tech_total": tech_total, "jg_nodes": jg_nodes, "jg_granted": jg_granted,
		"mech_lv": mech_lv, "regs": regs, "countdown_maps": countdown_maps, "ts_houses": ts_houses, "ts_grid": ts_grid, "ts_residents": ts_residents, "dojo_cur": dojo_cur, "dojo_list": dojo_list, "xian_equip": xian_equip, "party": party, "members": members,
		"artifact_exp": artifact_exp, "artifact_lv": artifact_lv, "actors": actors, "map_music": map_music, "map_id": map_id,
		"player_pos": [player_pos.x, player_pos.y, player_pos.z], "player_facing": player_facing, "cam": cam, "map_floor": map_floor, "minimap_mode": minimap_mode,
		"play_seconds": play_seconds, "saved_at": Time.get_datetime_string_from_system(), "mods": Mods.active_list()}


func from_dict(d: Dictionary) -> void:
	reset()
	cam = d.get("cam", {})   # 旧存档没有: 进图后用默认镜头
	map_floor = int(d.get("map_floor", 1))
	minimap_mode = int(d.get("minimap_mode", 0))
	for n in d.get("flags", []):
		flags[int(n)] = true
	for n in d.get("triggers_off", []):
		triggers_off[int(n)] = true
	actor_vars = d.get("actor_vars", {})
	for k in d.get("items", {}):
		items[int(k)] = int(d.items[k])
	if not is_swd4():
		# 苍之涛: 旧存档没有新得到的数量 → 当 0 (全算普通数量); 读档 0x475632 逐个插到表头后 0x47565c 按编号排序
		for k in d.get("item_new", {}):
			if items.has(int(k)) and int(d.item_new[k]) > 0:
				item_new[int(k)] = mini(int(d.item_new[k]), int(items[int(k)]))
		item_order = []
		Bag.sort()
	money = int(d.get("money", 0))
	wood = int(d.get("wood", 0))
	metal = int(d.get("metal", 0))
	coal = int(d.get("coal", 0))
	tech = int(d.get("tech", 0))
	tech_total = int(d.get("tech_total", tech))
	jg_nodes = Array(d.get("jg_nodes", [10])).map(func(x): return int(x))
	jg_granted = Array(d.get("jg_granted", [])).map(func(x): return int(x))
	ts_houses = d.get("ts_houses", [])
	regs = Array(d.get("regs", [0, 0, 0, 0, 0, 0, 0, 0, 0])).map(func(x): return int(x))
	countdown_maps = Array(d.get("countdown_maps", [])).map(func(x): return int(x))
	ts_grid = Array(d.get("ts_grid", [])).map(func(x): return int(x))
	ts_residents = d.get("ts_residents", [])
	mech_lv = {}
	for k in d.get("mech_lv", {}):
		mech_lv[int(k)] = int(d.mech_lv[k])
	party = d.get("party", [1]).map(func(x): return int(x))
	# 道场: 读档 0x47589a 先清空链表再逐个 0x462d93 插到表头 → 每次读档链表顺序反转 (照原版)
	var dc: Dictionary = d.get("dojo_cur", {})
	for k in dojo_cur:
		dojo_cur[k] = int(dc.get(k, 0))
	for n in d.get("dojo_list", []):
		dojo_store({"spell": int(n.spell), "prog": int(n.prog), "need": int(n.need), "done": int(n.done)})
	var xe: Array = d.get("xian_equip", [])
	for i in mini(xe.size(), 20):
		xian_equip[i] = int(xe[i])
	for k in d.get("equip", {}):
		equip[int(k)] = d.equip[k]
	for k in d.get("skills", {}):
		skills[int(k)] = d.skills[k]
	for k in d.get("artifact_exp", {}):
		artifact_exp[int(k)] = int(d.artifact_exp[k])
	artifact_lv.clear()
	for k in d.get("artifact_lv", {}):
		artifact_lv[int(k)] = int(d.artifact_lv[k])
	members = {}
	for k in d.get("members", {}):
		members[int(k)] = d.members[k]
	for k in d.get("actors", {}):
		actors[int(k)] = d.actors[k]
	for k in d.get("map_music", {}):
		map_music[int(k)] = d.map_music[k]
	map_id = int(d.get("map_id", 0))
	var p: Array = d.get("player_pos", [0, 0, 0])
	player_pos = Vector3(p[0], p[1], p[2])
	player_facing = float(d.get("player_facing", 0))
	play_seconds = float(d.get("play_seconds", 0))
	guest_obj = int(d.get("guest_obj", 0))
	view_snap = d.get("view_snap", {})
	if is_swd4():
		Sw4Fame.load_file()   # 0x4a5f5a: 读档先读 fame.dat (清链表后登记类 0 / 2 / 3), 再恢复背包 / 法宝记录
		sw4_grid = Array(d.get("sw4_grid", [])).map(func(x): return int(x))   # 先于设施表 (读档 0x4d5370 后标格子)
		sw4_train = (d.get("sw4_train", {}) as Dictionary).duplicate(true)
		sw4_learned = (d.get("sw4_learned", []) as Array).duplicate(true)
		sw4_magic = Array(d.get("sw4_magic", [])).map(func(x): return int(x))
		sw4_gs = (d.get("sw4_gs", []) as Array).duplicate(true)
		sw4_tmark = int(d.get("sw4_tmark", int(play_seconds)))
		Sw4Facility.from_save(d.get("sw4_fac", []))
		for k in d.get("sw4_new", {}):
			sw4_new[int(k)] = int(d.sw4_new[k])
		sw4_order = Array(d.get("sw4_order", [])).map(func(x): return int(x))
		Sw4Artifact.from_save(d.get("sw4_art", []))
		sw4_tint = Array(d.get("sw4_tint", [])).map(func(x): return int(x))
		sw4_wm_node = int(d.get("sw4_wm_node", sw4_wm_node))
		for id in Sw4Bag.order():   # 0x4a6090 / 0x4a60ba: 背包节点逐个 0x487570 重建 → 新节点登记道具 (0x4876dd)
			Sw4Fame.reg_item(int(id))   # (ObjData 读不到时 0x487570 不建节点, reg_item 里同样不登记)
	if is_swd4():
		_swd4_fix_members()


## JSON 读回来数字都是 float: 黑龙队员的整数字段 (等级、HP、8 项属性 A 等) 换回 int, 否则读档后升级公式里的整除会变成小数除法。
## F (系数, +0x51c f32) 和 mult 本来就是浮点, 不动
func _swd4_fix_members() -> void:
	for m in members:
		var d: Dictionary = members[m]
		for k in d.keys():
			if k in ["F", "mult"]:
				continue
			if d[k] is float and is_equal_approx(d[k], roundf(d[k])):
				d[k] = int(d[k])
			elif d[k] is Array:
				d[k] = (d[k] as Array).map(func(x): return int(x) if x is float and is_equal_approx(x, roundf(x)) else x)
		if d.has("F"):
			d.F = (d.F as Array).map(func(x): return f32(float(x)))
	for tbl in [equip, skills]:   # 装备栏 / 已学技能: 物品 / 法术编号也换回 int (has() / find() 按类型比较)
		for m in tbl:
			tbl[m] = (tbl[m] as Array).map(func(x): return int(x))


## 存档文件 (原版 Save\NN.sav): NN.json = 全部数据, NN.meta.json = 列表用的头信息 (0x473e36), NN.png = 缩略图 160×120
func _save_path(slot: int, ext: String) -> String:
	return save_dir().path_join("%02d.%s" % [slot, ext])


func save_slot(slot: int, thumb: Image = null, map_name := "") -> bool:
	DirAccess.make_dir_recursive_absolute(save_dir())
	var f := FileAccess.open(_save_path(slot, "json"), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	var t := Time.get_datetime_dict_from_system()
	var head := {"saved_at": "%04d%02d%02d%02d%02d%02d" % [t.year, t.month, t.day, t.hour, t.minute, t.second],
		"date": [t.year, t.month, t.day], "play_seconds": int(play_seconds), "map_id": map_id, "map_name": map_name,
		"party": [1 if test_flag(1) else 0, 2 if test_flag(2) else 0, 3 if test_flag(3) else 0],
		"levels": [int(member(1).lv), int(member(2).lv), int(member(3).lv)],
		"money": money, "metal": metal, "wood": wood, "coal": coal, "tech": tech}
	if is_swd4():
		# 黑龙头信息 (0x4a4b30): +0xa28 队伍 = 旗标 1/2/4 置位 → i+1; +0xa34 等级 = 队员槽 0/1/2 (ObjData 1/2/4) 的 +0x55a
		head.party = [1 if test_flag(1) else 0, 2 if test_flag(2) else 0, 3 if test_flag(4) else 0]
		head.levels = SWD4_SLOTS.map(func(m): return int(member(m).lv))
		Sw4Fame.write_file()   # 0x4a574f: 存档写完再写 fame.dat
	var h := FileAccess.open(_save_path(slot, "meta.json"), FileAccess.WRITE)
	if h:
		h.store_string(JSON.stringify(head))
	if thumb:
		var im := thumb.duplicate() as Image
		im.resize(160, 120, Image.INTERPOLATE_BILINEAR)
		im.save_png(_save_path(slot, "png"))
	elif FileAccess.file_exists(_save_path(slot, "png")):
		DirAccess.remove_absolute(_save_path(slot, "png"))
	return true


## 读剧情快照 (--snapshot=路径, 格式见 field._snapshot: state 字段同存档); 编辑器「播放预览」用
func load_snapshot(path: String) -> bool:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary or not (d as Dictionary).has("state"):
		return false
	from_dict(d.state)
	return true


## 读档 (0x47544f): 恢复后清掉临时旗标 8012、8015、8052–8054、8042、8080、8101–8108 (0x476343)
func load_slot(slot: int) -> bool:
	var f := FileAccess.open(_save_path(slot, "json"), FileAccess.READ)
	if f == null:
		return false
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not d is Dictionary:
		return false
	from_dict(d)
	just_loaded = true
	var have: Array = Mods.active_list().map(func(m): return m.id)
	for m in d.get("mods", []):   # 存档时启用、现在没有的 mod: 只提示, 它的 NPC 不会出现
		if not (m.id in have):
			push_warning("存档用到的 mod %s %s 没有启用" % [m.id, m.version])
	for n in [8012, 8015, 8052, 8053, 8054, 8042, 8080, 8101, 8102, 8103, 8104, 8105, 8106, 8107, 8108]:
		flags.erase(n)
	if is_swd4():
		# 黑龙 0x4a6b30 → 0x4a7300 清同一批旗标, 之后清 8005; [0xb3dd38] == 1 才再置 8005, 但这个变量从来没被写成 1 (0x490019 只在已是 1 时写) → 恒清
		flags.erase(8005)
	return true


func slot_header(slot: int) -> Dictionary:
	var f := FileAccess.open(_save_path(slot, "meta.json"), FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func slot_thumb(slot: int) -> Image:
	var p := _save_path(slot, "png")
	return Image.load_from_file(p) if FileAccess.file_exists(p) else null
