class_name BattleSwd4
extends Battle
## 黑龙 (SWD4.exe V1.04c) 战斗: 只覆盖和苍之涛不一样的部分, 地址都是 SWD4.exe 的。
## 规格: scratchpad/bflow (流程 / 指令表 / 站位, swd4_battle_tables.json)、bfield + tools/level_swd4.py (队员数值)、
##       tools/decompile_ai.py ASM_SWD4 (战斗 AI 0x4026e0)、tools/battle_vm_swd4.json (FIGTALK / ATK 差异)
##   逻辑 35 帧/秒; 行动值每拍直接 += 速度 (不 /10), 亢奋 ×1.2, 麻痹 / 昏睡不涨, 先抵消击退值;
##   行动值 ≥1000 的下一拍才就绪 (置 1000、回合数 +1、清防御、隐身 / 六合回合 −1); 我方先敌方后, 第一个就绪者行动, 其余暂停
##   我方初始行动值 50 + rand(150); 敌方开场对每个敌人走 rand(10) 拍; 没有先手
## 苍之涛专属的系统 (云狐本体、护驾、木甲、谜题、吟咒、法宝、蓄劲、情绪…) 这里都不触发。
## 由 field.gd 创建: Game.profile.id == "swd4" 时 BattleSwd4.new() 代替 Battle.new()

const TICK4 := 1.0 / 35.0
const HUD_PATH := "res://scripts/swd4/battle_hud_swd4.gd"       # BattleHudSwd4 (并行开发中; 没有时临时用 BattleHud)

## 我方 = 队员槽 0/1/2, 条件 test_flag(1/2/4) (0x529944; 槽 k 的记录 = ObjData 1/2/4)
const SLOT_FLAGS := [1, 2, 4]
const GUEST_FLAG := 3            # 旗标 3 置位: 加客串友军 (物件号 [0xb3e940] = State.guest_obj, 为 0 用 3; AI 控制)
const GUEST_DEFAULT := 3
## 站位: y = 80, z = −400, 朝向 180; x 按人数 (含客串友军)
const POS_X := {1: [0], 2: [-150, 150], 3: [-200, 0, 200], 4: [-250, -100, 50, 200]}
const POS_Y := 80.0
const POS_Z := -400.0

## 状态位 (0x45f380 节点状态)
const ST_POISON := 0x1
const ST_PARALYZE := 0x2
const ST_SLEEP := 0x4
const ST_DEAD := 0x10
const ST_SEAL := 0x20
const ST_EXCITE := 0x10000

## 指令名 (0x52998c) 与指令环 (主环 0x529a08 / 子环 A 0x529a38 / 子环 B 0x529a68), 按队员槽
const CMD_NAMES := {1: "攻击", 2: "奇术", 3: "武术", 4: "物品", 5: "防御", 6: "绝技", 7: "收伏", 8: "护驾", 9: "机关",
	10: "用器", 11: "技能", 12: "天书", 13: "攻击", 14: "无", 15: "视破", 16: "聚劲", 17: "龙爪", 18: "完璧", 19: "六合",
	20: "绝手", 21: "乾坤", 22: "隐身", 23: "双重", 24: "遁逃", 25: "群攻", 26: "炮击", 27: "特殊", 28: "修复"}
const RING_MAIN := [[1, 5, 11, 10], [13, 5, 12, 10], [1, 5, 11, 10]]
const RING_A := [[3, 6, 0, 0], [2, 0, 7, 8], [9, 6, 0, 0]]
const RING_B := [4, 0, -1, -2]   # 物品 / 空 / 法宝 1 (rec +0x512) / 法宝 2 (rec +0x514)
const CMD_ATTACK := 1
const CMD_ATTACK13 := 13         # 槽 1 的攻击: 招式取物件 5300 (0x451c27)
const OBJ_ATTACK13 := 5300
const CMD_DEFEND := 5
const CMD_ESCAPE := 50           # 逃跑按钮 (0x472462)
const BOSS_SUB := 0x82           # 首领 (sub 130) 不逃
## ---- 站姿 (0x454070, 每帧在执行器 0x4656b0 之前; 逆向 2026-11-30) ----
## 底动作 +0x1838: 回待机 0x451db0 / ATB 满 0x4527d9 / 开战 0x450240 · 0x4505f0 · 0x450d70 都写 0x18 → 平时站姿 0x18。
## 黑龙没有「开指令环备战」动作 (全 EXE 没有写 0x32 的地方)。受击 0x457740 → 状态 0x37 播 0x1b (0x454780), 防御中 (+0x1836 = 5) 不播;
## 防御 0x1e 保持到下一次 ATB 满。胜利 0x466f60 播 0x22 ([0x969274] & 0x10000000 时 0x16, 未接)
const SW_IDLE := 0x18
const SW_HURT := 0x1b
const SW_REVIVE := 0x26        # 复活起身 (0x45e5bd / 0x461130 → +0x17a4 位 8, 0x4544c6 播完回 0x18)
const SW_DEF_END := 0x2b       # 防御结束时正在濒死 (0x4527d9)
const SW_DYING := [0x2d, 0x2e, 0x2f]   # 濒死 进入 / 循环 / 恢复 (+0x17a4 位 4, +0x18ac = 1 / 2 / 3)
const SW_VICTORY := 0x22
const SW_ENEMY_ALT := [0x16, 0x17]     # 敌方随机站姿 (0x4545a2..0x454642)
const DOWN_POSE := 0x1f          # 倒下动作 (0x456905 / 0x450375 / 0x45452d; 苍之涛是 26, 黑龙的 26 = 0x1a 是施法动作)


## 祭坛 (祭符) 状态 [0x969898] 层数 / [0x969899] 属性 …, FormulaSwd4.new_altar 的格式; 每场战斗从空开始 (战斗开始时的清零点未找到, 未确认)
var altar := FormulaSwd4.new_altar()
## 本场累计的三种资源 [0x9692a0] / [0x9692a4] / [0x9692a8] (0x466f0d: 击倒时 += 记录 res0 / res1 / res2), 结算 110 一次加进
## [0xc0f210] / [0xc0f20c] / [0xc0f214] = State.metal / wood / coal (事件指令 0xff / 0xfe / 0x100 的名字)
var res_gain := [0, 0, 0]

## 我方单位计数 (0x466d20 / 0x46788c / 0x4659ec / 0x46aea0 共用): [0x9693a0] 我方单位数 a0 (含客串 / 护驾)、[0x9693a4] AI 友军数 a4
## (剧情客串 0x463656 + 护驾 0x465c98)、[0x9693a6] 倒下的我方数 a6 (开战 0x4634c0 数已倒下的; 队员 / 剧情客串倒下 +1, 复活 0x467ba0 −1)、
## [0x9693aa] 阵亡护驾数 aa; [0x9693b6] 剧情客串的单位序号 (0 = 没有)
var _a0 := 0
var _a4 := 0
var _a6 := 0
var _aa := 0
var _guest_idx := 0
## 主环 (0x529a08); FIGTALK 0x35 机关屋模式把第 0 行换成 0x529a98 (战后 0x463f3d 换回 —— 我们每场新建, 不用换回)
var _ring_main: Array = RING_MAIN.duplicate(true)
var _house := false   # [0x969274] & 0x8000000: FIGTALK 0x35 机关屋 / 紫云塔模式
## 当前执行指令的单位 (0x451ab0 置 unit+0x1834 = 指令, 0x451db0 清 0); 隐身半透明只在 +0x1834 == 0 时画 (0x452c79)
var _cmd_unit: BattleUnit = null


func _ready() -> void:
	reset_tab_mem()   # 0x462f40 (开战)
	set_anim_rate(false)   # 黑龙战斗逻辑 35 帧/秒 (苍之涛 27): 动作 / 特效 / 招式计时都用 1/35
	_build_view()
	_build_units()
	_magic_apply()
	_build_ui()
	_default_cam()
	cam.snap()
	Game.quality_view(_w)
	_script_init()
	_run_figtalk()
	_debug_keys()


# ---------------- 单位 ----------------

func _build_units() -> void:
	units.resize(16)
	var ms: Array = []
	for m in SLOT_FLAGS:
		if State.test_flag(m):
			ms.append(m)
	var guest := State.test_flag(GUEST_FLAG)
	var n := ms.size() + (1 if guest else 0)
	var xs: Array = POS_X.get(clampi(n, 1, 4), [0])
	var k := 0
	for m in ms:
		units[k] = _party_unit(m, k)
		units[k].home = sw_ground(Vector3(float(xs[k]), POS_Y, POS_Z))   # 0x4632ed → 0x4515d0 贴地
		units[k].actor.set_game_pos(units[k].home, false)
		k += 1
	_a6 = 0   # 0x4634c0: 开战时已倒下的我方 (客串之前数)
	for j in k:
		if units[j].dead:
			_a6 += 1
	_a0 = k
	_a4 = 0
	if guest:
		var gid := State.guest_obj if State.guest_obj else GUEST_DEFAULT
		var g := _enemy_unit(gid, k, Vector3(float(xs[mini(k, xs.size() - 1)]), POS_Y, POS_Z), 180.0)
		g.party = true
		g.guest = true
		g.gauge = 50 + randi() % 150
		units[k] = g
		_guest_idx = k   # 0x463640: [0x9693b6] = 序号, a0 / a4 各 +1
		_a0 = k + 1
		_a4 = 1
	# 敌方从单位 6 起取战场记录
	var i := 6
	for e in bf.get("enemies", []):
		var p: Array = e.pos
		units[i] = _enemy_unit(int(e.id), i, Vector3(p[0], p[1], p[2]), float(e.get("facing", 0)))
		# 开场: 对每个敌人走 rand(10) 拍行动值
		var ticks := randi() % 10
		for _t in ticks:
			units[i].gauge = mini(units[i].gauge + _gain(units[i]), 1000)
		i += 1


## FIGTALK 0x9a 换波 (0x46b020): 新敌人放好后各走 rand(20) 拍行动值 (0x46b2b1 → 0x4526f0; 开战是 rand(10))。
## 0x461dc0 对所有单位写 +0x1790 = 30.0 的含义没查, 没做; 黑龙换波没有登记图鉴、开头也不拆天气 (黑龙没有雨雪系统)
func _wave_enemy_init(u: BattleUnit) -> void:
	for _t in randi() % 20:
		u.gauge = mini(u.gauge + _gain(u), 1000)


func _party_unit(m: int, k: int) -> BattleUnit:
	var mem := State.member(m)
	var u := BattleUnit.new()
	u.index = k
	u.party = true
	u.member = m
	u.slot = SLOT_FLAGS.find(m)
	u.id = m
	u.rec = obj(m)
	u.name = str(mem.get("name", u.rec.get("name", "")))
	u.level = int(mem.lv)
	u.hp = int(mem.hp)
	u.hp_max = int(mem.hp_max)
	u.mp = int(mem.mp)
	u.mp_max = int(mem.mp_max)
	u.sp = int(mem.sp)
	u.sp_max = int(mem.sp_max)
	u.base = State.member_stats(m)   # atk def hit spd(+0x552) matk mdef mhit (+ 装备), x55c
	u.sw_x55c = int(u.base.get("x55c", 0))
	u.sw_x4b0 = u.rec.get("x4b0", [0, 0])
	var eq: Array = State.equip.get(m, [])
	for it in eq:   # +0x17ac & 0x10000000: 装备里有 x41a == 70 的
		if int(it) and int(obj(int(it)).get("x41a", 0)) == 70:
			u.sw_eq70 = true
	u.weapon = obj(int(eq[0])).duplicate() if eq.size() and int(eq[0]) else {}
	# 被动法宝 0x460820 (单位建立 0x450446 / 0x450495, 第 4 / 5 格): x41a 50 → +0x17ac |= 1, 52 → |= 4 (菩萨发咒), 53 → |= 8, 54 → |= 0x10;
	# 61 带火风轮 → 0x461310(0x3d), +0x1820 = 2·lv, 命中 (char+0x550) += 2·lv (战后 0x461f60 恢复 —— 我们 base 是战斗内拷贝)
	for ek in [4, 5]:
		var fid := int(eq[ek]) if eq.size() > ek else 0
		match int(obj(fid).get("x41a", 0)) if fid else 0:
			50: u.sw_x17ac |= 1
			52: u.sw_x17ac |= 4
			53: u.sw_x17ac |= 8
			54: u.sw_x17ac |= 0x10
			61:
				var n61 := Sw4Artifact.find(fid)
				if not n61.is_empty():
					u.sw_fabao_lv = int(n61.lv)
				u.base["hit"] = int(u.base.get("hit", 0)) + 2 * u.sw_fabao_lv
	u.facing = 180.0
	u.home = Vector3(0, POS_Y, POS_Z)
	u.actor = _make_actor(m, u.home, u.facing)
	# 手持武器: 单位 +0x183c (setter 0x451510) = 队员记录 +0x50a 装备第 0 格 (开战 0x463321 → 0x46333b);
	# 队员槽旗标为 4 (疾鹏) 的再清 0 (0x463348 → 0x46336a)。画法见 _set_weapon
	_set_weapon(u, (int(eq[0]) if eq.size() else 0) if m != 4 else 0)
	u.gauge = 50 + randi() % 150   # 我方初始行动值
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("PARTY4 %s lv=%d hp=%d mp=%d sp=%d exp=%d base=%s" % [u.name, u.level, u.hp_max, u.mp_max, u.sp_max, int(mem.exp), str(u.base)])
	if u.hp <= 0:
		u.dead = true
		if u.actor.has_pose(DOWN_POSE):   # 0x450375: 开战时已倒下 → 倒下动作 0x1f
			u.actor.play(DOWN_POSE)
			u.actor.pose_tick = u.actor.pose_len - 1
	return u


## 战场贴地 (逆向确认, 黑龙): 放置单位 0x4515d0 / 0x4516c0 / 0x4517b0 和跑动每帧 (0x4548a0 → 0x4549f3、0x455070 → 0x4551df)
## 都调 0x4686d0(位置, 0, dy, 0, ...): 场景 WLD (0x44cf70 读进 0x94e160, 与地图碰撞同一份数据) 的段 0x10000 三角形里,
## 取竖直线段 (x, y+dy, z) → (x, 包围盒最小 y, z) 上**最高**的交点 (0x468994 只在更高时替换) 作为新的 y;
## 一个都没打到 (或在格子外, 0x4687ac / 0x468864) 就不动。放置 dy = 200 (0x451671), 跑动 dy = 100 (0x4549e3)。
## 以前黑龙单位直接按数据高度放 (我方 80、敌方约 83–85), 场景地面多在 82–107, 脚陷进地里 (用户反馈「脚都在地下」)。
## 苍之涛不走这里 (苍之涛的 Battle 不贴地, 行为不变)
var _sw_gnd_min := Vector3.ZERO
var _sw_gnd: PackedVector3Array = PackedVector3Array()
var _sw_gnd_scene := ""


func sw_ground(p: Vector3, dy := 200.0) -> Vector3:
	var sc := str(bf.get("scene", ""))
	if sc != _sw_gnd_scene:
		_sw_gnd_scene = sc
		_sw_gnd = PackedVector3Array()
		var f := FileAccess.open(Game.asset_path("game/collision/bf_%s.bin" % sc), FileAccess.READ)
		if f:
			var nt := f.get_32()
			_sw_gnd_min = Vector3(f.get_float(), f.get_float(), f.get_float())
			var tri := f.get_buffer(nt * 36).to_float32_array()
			_sw_gnd.resize(nt * 3)
			for k in nt * 3:
				_sw_gnd[k] = Vector3(tri[k * 3], tri[k * 3 + 1], tri[k * 3 + 2]) + _sw_gnd_min
	if _sw_gnd.is_empty():
		return p
	var a := Vector3(p.x, p.y + dy, p.z)
	var b := Vector3(p.x, _sw_gnd_min.y, p.z)
	var best: Variant = null
	for k in range(0, _sw_gnd.size(), 3):
		var h: Variant = Geometry3D.segment_intersects_triangle(a, b, _sw_gnd[k], _sw_gnd[k + 1], _sw_gnd[k + 2])
		if h != null and (best == null or (h as Vector3).y > float(best)):
			best = (h as Vector3).y
	if best == null:
		return p
	return Vector3(p.x, float(best), p.z)


## 敌方 / 客串友军: 数值取 battle.json objs 的 derived (单位建立 0x4505f0), 速度 = 物件 +0xde (objs 的 spd)
func _enemy_unit(id: int, i: int, p: Vector3, facing: float) -> BattleUnit:
	var r := obj(id)
	var dv: Dictionary = r.get("derived", {})
	var u := BattleUnit.new()
	u.index = i
	u.id = id
	u.rec = r
	u.name = str(r.get("name", ""))
	u.level = int(r.get("level", 1))
	u.hp_max = maxi(int(dv.get("hp", 1)), 1)
	u.hp = u.hp_max
	u.mp_max = int(dv.get("mp", 0))
	u.mp = u.mp_max
	u.sp_max = int(dv.get("sp", 0))
	u.sp = u.sp_max
	u.base = {"atk": int(dv.get("atk", 0)), "def": int(dv.get("def", 0)), "hit": int(dv.get("x9c", 0)),
		"matk": int(dv.get("matk", 0)), "mdef": int(dv.get("mdef", 0)), "mhit": int(dv.get("mhit", 0)),
		"spd": int(r.get("spd", 0))}
	u.weapon = r.duplicate()
	p = sw_ground(p)   # 放置 0x4515d0 / 0x4516c0 都先贴地 (客串 0x4635df、敌方 0x463846、换波 0x46b276、护驾 0x46a893、机关屋 0x47f399)
	u.sw_sub = int(r.get("sub", 0))
	u.sw_x4b0 = r.get("x4b0", [0, 0])
	u.sw_res = r.get("x7db", null)
	u.home = p
	u.facing = facing
	u.actor = _make_actor(int(r.get("act", id)), p, facing)
	# 手持武器 +0x183c = ObjData 记录 +0x64 (键 0x7D6): 敌方 0x4505f0 → 0x450705、客串 0x451120 → 0x4511b4、
	# 护驾 / 机关屋 0x450d70 → 0x450e32 都是这一项 (机关屋 501 / 502 没有这个键 → 0)
	_set_weapon(u, int(r.get("x7d6", 0)))
	return u


## 战斗单位的手持武器 (SWD4 单位绘制 0x4529a0, 武器段 0x453591–0x453711):
##   +0x183c > 0 (有符号, 0x45359f) 且 +0x17b0 & 8 == 0 (0x4535b6, FIGTALK 0x3c / 0x3d 的状态字) 时,
##   取本体模型 (+0x1938, 当前帧 +0xb2) 挂点 0 号 (0x4535bc [ebp-0x444] = 0 → 0x430fc0 比较段标志高字节 == 0 + 1, 即挂点 1) 的矩阵,
##   旋转取负 (0x430fc0, 同苍之涛 0x419eee), 套本体缩放 (0x4cc8c0), 画道具 ACT +0x183c 第 1 号动作 (+0x2d0 / +0x2d2 = 1, 0x45362a);
##   ACT 读不到 (0x436d60 失败) 就不画。武器 ACT 自己逐帧播 (+0x2da), 颜色 / 透明跟本体 (0x4536cd: 本体半透明时用本体色)。
##   没有苍之涛 0x43dbd7 那种「5490–5500 假武器」跳过; 黑龙敌人的 +0x64 只有 5001–5104 (都是道具 ACT)。
##   开战后 +0x183c 不再变 (全 EXE 只有 0x451510 写, 调用点都在单位建立)。
##   武器拖尾 (+0x1864, ATK 0x3b → 0x45c970) 和刃上粒子 (+0x1854 / +0x1984) 是黑龙另一套系统, 没做, 见 AtkRunner._trail_set
func _set_weapon(u: BattleUnit, wid: int) -> void:
	u.sw_weapon = wid
	if u.actor and wid > 0 and wid < 0x8000:
		u.actor.set_held(wid, 1, 1)
		u.actor.show_held(u.sw_x460ea0 & 8 == 0)


## 黑龙没有苍之涛的表情 (FACES 是苍之涛 ACT 10001–10003 的 QQ); 0x461c10 的表情表还没逆向到 QQ 含义, 不换脸
func face(_u: BattleUnit, _n: int) -> void:
	pass


# ---------------- 每拍 ----------------

func idle_pose() -> int:
	return SW_IDLE


func hurt_pose(t: BattleUnit) -> int:
	return -1 if t.defending else SW_HURT   # 0x457740: 上一状态 5 (防御) 不进受击, 保持 0x1e


func victory_pose() -> int:
	return SW_VICTORY


## 濒死 (0x4504d3 / 0x45137b / 0x45bc8c): 我方、非客串、+0x1880 == 0、HP ≤ 上限 / 3 (整数除)
func _sw_low(u: BattleUnit) -> bool:
	return u.party and not u.guest and not u.sw_x1880 and u.hp <= u.hp_max / 3


## [0x52992c] 最近一个开始行动的单位序号 (我方 0x4650df / 0x46511a、敌方 0x46562e 在行动条就绪时写; 开战 0x463015 置 −1;
## 最后一个敌人逃跑使敌方倒下数满 0x465f2b 置 0)。胜利镜头 (0x467367) 对准它
var _sw_turn_idx := -1
## 胜利镜头 [0x969c84] (−1 = 还没开始); 每帧推进用的偏航 [0x94dcb0]、注视点 [0x94dca0..a8]、俯仰 / 摆动 [0x94dcac] / [0x94dcb4]
var _vcam := -1
var _vcam_f := Vector3.ZERO
var _vcam_ang := Vector3.ZERO
var _vcam_acc := 0.0
var _sw_dy := {}        # 单位 → +0x18ac 濒死阶段 (0 无 / 1 进入 0x2d / 2 循环 0x2e / 3 恢复 0x2f)
var _sw_alt_cd := {}    # 敌方 → +0x18ad 换站姿倒计数
var _sw_last_tick := {} # 单位 → 上一帧 pose_tick (判断循环动作播完一轮)


## 0x454070 的黑龙版: 只处理状态 0 (不在行动) 的单位; 受击 / 复活 / 防御等非循环动作播完才接手
func _idle_tick() -> void:
	_status_tints()
	if result != "":
		return
	for u in units:
		if u == null or u.actor == null or u.dead or u.absent or u == _cmd_unit:
			continue
		var a: FieldActor = u.actor
		var done := a.pose_tick >= a.pose_len - 1 and (not a.pose_loop or a.pose == SW_REVIVE)
		var last := float(_sw_last_tick.get(u, 0.0))
		_sw_last_tick[u] = a.pose_tick
		var wrapped := a.pose_loop and a.pose_tick < last
		var idle_fam: bool = a.pose in [0, 12, SW_IDLE, SW_DYING[1]] or (a.pose in SW_ENEMY_ALT and a.pose_loop)
		var free := done or idle_fam
		if u.defending:
			continue   # 防御 0x1e 保持 (+0x1870 = 1 时不播濒死)
		var st := int(_sw_dy.get(u, 0))
		var low := _sw_low(u)
		if st == 0 and low:
			st = 1
		match st:
			1:
				if a.pose == SW_DYING[0]:
					if done:
						st = 2
						_sw_play(a, SW_DYING[1])
				elif free:
					if a.has_pose(SW_DYING[0]):
						_sw_play(a, SW_DYING[0])
					else:
						st = 2
			2:
				if not low:
					st = 3
					if a.has_pose(SW_DYING[2]):
						_sw_play(a, SW_DYING[2])
				elif a.pose != SW_DYING[1] and free:
					_sw_play(a, SW_DYING[1])
			3:
				if a.pose != SW_DYING[2] or done:
					if a.pose == SW_DYING[2] or free:
						st = 0
						_sw_play(a, SW_IDLE)
			_:
				if not u.party and (wrapped or (a.pose in SW_ENEMY_ALT and done)):
					_sw_enemy_cycle(u, a)
				elif free and not (a.pose in SW_ENEMY_ALT) and a.pose != SW_IDLE:
					_sw_play(a, SW_IDLE)
		_sw_dy[u] = st


func _sw_play(a: FieldActor, q: int) -> void:
	if a.has_pose(q):
		a.play(q)
	elif a.has_pose(0) and a.pose != 0:
		a.play(0)


## 敌方每播完一轮站姿 (帧计数 +0xc4 ≥ +0xc2): 先回 0x18; 倒计数 0 → 重取 rand(6) + 2, r = rand(100): 21–59 → 0x16, 61–99 → 0x17;
## 否则倒计数 −1 ([0x969424] 条件未确认, 按 0 处理)
func _sw_enemy_cycle(u: BattleUnit, a: FieldActor) -> void:
	var q := SW_IDLE
	var cd := int(_sw_alt_cd.get(u, 0))
	if cd == 0:
		_sw_alt_cd[u] = randi() % 6 + 2
		var r := randi() % 100
		if r >= 21 and r <= 59:
			q = SW_ENEMY_ALT[0]
		elif r >= 61:
			q = SW_ENEMY_ALT[1]
	else:
		_sw_alt_cd[u] = cd - 1
	if not a.has_pose(q):
		q = SW_IDLE
	if a.pose != q or not a.pose_loop:
		_sw_play(a, q)


func _process(delta: float) -> void:
	_hb += delta
	_bf_anim_tick(delta)
	_scol_tick(delta)
	_talkmsg_tick(delta)
	if _dim:
		_dim.visible = not State.test_flag(8051)
	_turn_acc += delta
	while _turn_acc >= TICK4:
		_turn_acc -= TICK4
		_turn_tick()
	_ov_acc += delta
	while _ov_acc >= Fx.TICK:
		_ov_acc -= Fx.TICK
		_ov_t += Fx.TICK
		_ov_tick()
	if _cam3d:
		Enhance.update_dof(_cam3d, _cam3d.global_position.distance_to(Vector3(0, 1.0, 0)))
	if _hb > 2.0 and OS.get_cmdline_user_args().has("--trace-events"):
		_hb = 0.0
		print("HB acting=%s locked=%s result=%s intro=%d gauges=%s" % [acting, locked, result, _intro_runners,
			str(units.filter(func(x): return x != null).map(func(x): return [x.name, x.gauge, x.hp]))])
	if _vcam >= 0:
		_vcam_acc += delta
		while _vcam_acc >= TICK4:
			_vcam_acc -= TICK4
			_vcam_tick()
	cam.tick(delta)
	_idle_tick()
	_stealth_draw()
	if result != "":
		return
	_acc += delta
	while _acc >= TICK4:
		_acc -= TICK4
		if result == "":
			_knock_tick4()
		if result == "" and not acting and not locked and _intro_runners == 0:
			_atb_tick()


## 击退衰减 0x454070: 我方循环 0x464fc0 / 敌方循环 0x465510 对每个单位每拍最先调用 (在「有人在行动」等暂停判断之前, 所以出招演出时也照样执行);
## +0x1898 (机关屋模式藏起来的队员) 跳过。击退值 ≠ 0 且行动条 > 0: d = 击退/10 (0 → 1), 行动条 −= d (最低 0)、击退 −= d; 击退 ≤ 0 → 0
## (行动条已是 0 时这里不动, 留给 0x4526f0 用速度抵消)
func _knock_tick4() -> void:
	for u in units:
		if u == null or u.sw_frozen or u.knock == 0:
			continue
		if u.gauge > 0:
			var d: int = u.knock / 10
			if d == 0:
				d = 1
			u.gauge = maxi(u.gauge - d, 0)
			u.knock -= d
		if u.knock <= 0:
			u.knock = 0


## 隐身半透明 (单位绘制 0x452c79): +0x17a4 & 0x80 且 +0x1834 == 0 (没在执行指令) → 颜色 0x64RRGGBB、模式 2 (alpha 混合) —— 不透明度 100/255,
## 盖掉淡入淡出算出的颜色; 执行指令时照常画。我们用 FieldActor.fade_alpha 定住 alpha, 状态变化时才改
func _stealth_draw() -> void:
	for u in units:
		if u == null or u.actor == null or not is_instance_valid(u.actor):
			continue
		var want: bool = (u.sw_flags & 0x80) != 0 and u != _cmd_unit and not u.dead
		var cur: bool = u.get_meta("sw_stealth_a", false)
		if want == cur:
			continue
		u.set_meta("sw_stealth_a", want)
		if want:
			u.actor.fade_alpha(100, 100, 1)
		else:
			u.actor.fade_alpha(255, 255, 1)


## 0x451ab0(指令): unit+0x1834 = 指令 (开始执行)
func _act_on(u: BattleUnit) -> void:
	_cmd_unit = u


## 行动值增量: 速度 (我方 +0x552 + 装备 / 敌方 +0xde), 亢奋 0x10000 ×1.2; 麻痹 2 / 昏睡 4 不涨
func _gain(u: BattleUnit) -> int:
	if u.sw_has(ST_PARALYZE) or u.sw_has(ST_SLEEP):
		return 0
	var g := u.stat("spd")
	if u.sw_has(ST_EXCITE):
		g = FormulaSwd4.cdiv(g * 120, 100)   # 0x45275c: imul 0x78 / idiv 100 (整数, 以前用浮点 ×1.2 可能差 1)
	return maxi(g, 0)


func _atb_tick() -> void:
	_dbg_status()
	for u in units:
		if u == null or u.dead or u.absent or u.actor == null or u.sw_frozen:   # +0x1898 == 1: 0x4526ff 不涨行动值、0x45f746 状态不计时
			continue
		# 我方循环 (0x46505d) 旗标 8201 / 敌方循环 (0x4655b7) 旗标 8200 置位时整个单位跳过 (不计时、不涨行动值)
		if State.test_flag(8201 if u.party else 8200):
			continue
		# 上一拍已满: 这一拍就绪 (0x4527c6: ≥ 1000 → 置 1000、+0x1860 = 1、返回 1)。+0x1860 (atb_ready, 行动条上闪动的就绪图)
		# 从这里一直保持到这个单位行动完 (0x451db0 回待机清 0, 0x452981 涨行动值时也清); 以前反过来在开始行动时清掉, 只亮一拍
		if u.gauge_full:
			u.gauge_full = false
			u.atb_ready = true
			u.gauge = 1000
			u.turn_count += 1
			if u.defending and u.actor:
				# 0x4527d9: 防御结束回 0x18; 正在濒死 (+0x18ac > 0) 先播 0x2b, 之后按 1/3 重新判濒死
				if int(_sw_dy.get(u, 0)) > 0 and u.actor.has_pose(SW_DEF_END):
					u.actor.play(SW_DEF_END)
					_sw_dy[u] = 0
				else:
					_sw_play(u.actor, SW_IDLE)
			u.defending = false
			# 0x452838: 隐身 +0x18b0 −1, 到 0 「解除隐身功能!!」清 0x80; 0x4528ff: 六合 +0x18b1 同理「解除六合功能!!」清 0x200
			if u.stealth_turns > 0:
				u.stealth_turns -= 1
				if u.stealth_turns == 0:
					u.sw_flags &= ~0x80
					_message("解除隐身功能!!", 40.0)
			if u.liuhe_turns > 0:
				u.liuhe_turns -= 1
				if u.liuhe_turns == 0:
					u.sw_flags &= ~0x200
					_message("解除六合功能!!", 40.0)
			if u.party:
				_limit_excite(u)
			_take_turn(u)
			return
		# 状态计时 0x45f720 (+0x1898 == 1 时跳过, 来源未逆向): 每个节点 += 速度 (+0x17f0, 亢奋 ×1.2), 满 1000 轮数 −1, ≤0 移除;
		# 毒 (节点状态 == 1) 满一轮 → +0x17cc = 生命上限 × 5 / 100, 同一拍 0x460410 立刻结算 (0x232c 飘字 + 受击)
		var tk: Array = u.sw_tick(FormulaSwd4.status_tick(u.stat("spd"), u.sw_has(ST_EXCITE)))
		if u.party and (tk[1] as Array).has(ST_EXCITE):
			u.remove_meta("x563")   # 0x45fc67 / 0x460209: 亢奋节点移除时 (我方) char+0x563 = 0
		var poison := 0
		for b in tk[0]:
			if int(b) == ST_POISON:
				poison = u.hp_max * 5 / 100
		if poison > 0 and not u.dead:
			_add_pending(u, "hp", poison)
			_flush_pending(u)
		if u.dead:
			_check_end()
			if result != "":
				return
			continue
		var g := _gain(u)
		if u.knock != 0:   # 0x45276d..0x4527a1: 击退 −= 速度, 还 > 0 → 这拍不涨; 否则清 0, 这拍照涨整份速度
			u.knock -= g
			if u.knock > 0:
				continue
			u.knock = 0
		# 0x452969: 行动值 += 增量 (这一拍不封顶, 可能略超 1000, 下一拍就绪时才置 1000), +0x1860 = 0
		u.gauge += g
		u.atb_ready = false
		if u.gauge >= 1000:
			u.gauge_full = true


## 必杀值满 → 亢奋 (我方循环 0x464fc0 在 0x4526f0 返回就绪之后, 0x465148..0x4652ee): 机关屋单位 (0x461f40 = +0x1880)、客串 (0x4578d0)
## 不判; 已有疯狂 0x80000 或亢奋 0x10000 不判; char+0x4cc == 100 时 char+0x563 (字节计数, 开战 0x463256 清 0、绝技 / 亢奋结束清 0) +1,
## 0x408aa0(单位序号 [0x529928], 计数): 查 MAPS.DAT 第 17 段 (表 [0x52e6f8]) 第「单位序号」行, 8 项 (u8 累加数, u8, u16 机率),
## 累加到 ≥ 计数的那一项: rnd(10)+1 ≤ 机率 → 成立; 计数超过 8 项总和 → 不成立。
## 成立后用一份清零的动作记录 (+0xe4 状态号 = 1 即 0x10000 亢奋、+0xf0 回合 = 0xff、+0xe6 = 10000) 调 0x45e400 施加 (要过状态易中度),
## 返回值非 0 (含 −1 免疫, 照原版) 就提示「%s變成亢奮狀態了!!」(0x514ea4, 名字色 %C5 这里不做) 于 (320, 40)
const EXCITE_TAB := [   # MAPS.DAT 第 17 段 (6 行 × 8 项, 只列 [累加数, 机率]; 原版用 SWD4.exe 0x406aa2 读入)
	[[3, 0], [1, 1], [1, 2], [1, 4], [1, 5], [1, 7], [1, 8], [1, 10]],
	[[1, 0], [1, 0], [1, 0], [1, 0], [1, 0], [1, 0], [1, 0], [1, 0]],
	[[5, 0], [1, 0], [1, 0], [1, 1], [1, 2], [1, 3], [1, 4], [1, 5]],
	[[1, 0], [1, 0], [1, 1], [1, 2], [1, 3], [1, 4], [1, 5], [1, 6]],
	[[1, 0], [1, 0], [1, 1], [1, 2], [1, 3], [1, 4], [1, 5], [1, 6]],
	[[1, 0], [1, 0], [1, 1], [1, 2], [1, 3], [1, 4], [1, 5], [1, 6]],
]


func _limit_excite(u: BattleUnit) -> void:
	if u.sw_x1880 or u.guest:
		return
	if u.sw_has(0x80000) or u.sw_has(ST_EXCITE):
		return
	if _x4cc(u) != 100:
		return
	var n := (int(u.get_meta("x563", 0)) + 1) & 0xFF
	u.set_meta("x563", n)
	if u.index < 0 or u.index >= EXCITE_TAB.size():
		return
	var acc := 0
	var ok := false
	for e in EXCITE_TAB[u.index]:   # 0x408ad7 循环
		acc = (acc + int(e[0])) & 0xFF
		if n <= acc:
			ok = int(e[1]) >= FormulaSwd4.rnd(10) + 1
			break
	if not ok:
		return
	var rec := {"status_id": 1, "x7d5": [0, 0, 0xff]}
	var r := {"status_added": [], "buffs": []}
	if FormulaSwd4.apply_status(u, u, rec, r) != 0:   # 0x4652a5
		_message("%s变成亢奋状态了!!" % u.name, 40.0)


func _take_turn(u: BattleUnit) -> void:
	acting = true
	active = u
	_sw_turn_idx = units.find(u)   # [0x52992c] (0x4650df / 0x46511a / 0x46562e)
	u.actions_taken += 1
	if viewer:
		pass
	elif u.party and not u.guest:
		_sw_turn_snapshot()
		await _player_turn4(u)
		_sw_turn_restore = false
	elif u.guest:
		if u.sw_guard_k >= 0 and u.actor:   # 护驾: 0x45bec0 选招时淡入 (步 20), 0x451db0 回待机淡出 (步 10)
			u.actor.fade_alpha(0, 255, 20)
		await _ai_turn(u)       # 客串友军: 用它自己的 AI 脚本, 阵营由 0x190 相对自己算
		if u.sw_guard_k >= 0 and u.actor and not u.dead:
			u.actor.fade_alpha(255, 0, 10)
	else:
		await _enemy_turn4(u)
	_cmd_unit = null   # 0x451db0: +0x1834 = 0
	u.gauge = 0          # 0x451db0: 行动值 +0x17ec = 0、就绪 +0x1860 = 0
	u.atb_ready = false
	_check_down(u)
	actions_done += 1
	if _cur_target and not _cur_target.dead and is_instance_valid(_cur_target.actor):
		turn_unit(_cur_target, 180.0 if _cur_target.party else 0.0)
	_cur_target = null
	_sw_cam_restore()   # 行动结束 0x464c30 → 0x464d9d: 恢复镜头
	_check_end()
	active = null
	acting = false


## ---- 镜头恢复 0x468d20 (逆向确认) ----
## 旗标 8000 时什么都不做。否则: 状态块 0x94dc78 (32 dword, 含镜头指令目标 0x94dca0.. 和「不等到位」[0x94dc7c]) 从快照 0x94d828 抄回,
## 镜头对象 0x94dfb8 从快照 0x94de10 抄回; 三个通道模式都置 1 (瞬切, 0x483620 / 0x483680 / 0x4836e0);
## 角度步长 5000 × 0.001 = 5、除数 5 (0x483780 / 0x4838f0), 距离步长 200、除数 20 (0x4837d0 / 0x483930);
## 再按块里的注视点 / 角度 / 距离重新设目标 (0x483970 / 0x4839b0 / 0x4839f0 + 0x4c9ea0) → 下一拍直接到位。
## 快照: 招式开始 0x46c8b0 (0x46c8f9 / 0x46c90a) 存一次, 我方回合开始 0x4654dd–0x4654fd 存一次 (随后 0x468ea0 摆回合镜头)。
## 调用: ATK 0x3e (0x46fa84)、行动结束 0x464d9d、我方下指令后开招式前 (0x474250 里 0x474b0e 等 8 处)。
## 以前没做: 开场演出把三个通道留在模式 2 (距离步长 7), 墨家拳 (ATK 101 只改角度通道) 的 zoom 1500→800 每次要等约 1.3 秒,
## 出拳动作 61 播完才放拳影 (用户反馈)。招式末尾的 restore 以前按苍之涛做成缓动 (模式 3、除数 6), 原版黑龙是瞬切
var _sw_turn_restore := false


func _sw_turn_snapshot() -> void:
	_saved_cam = {"ft": cam.ft, "angt": cam.angt, "dt": cam.dt, "follow": cam.follow, "off": cam.follow_off, "instant": AtkRunner.sw_cam_instant}
	_sw_turn_restore = true


func _before_atk(u: BattleUnit) -> void:
	if _sw_turn_restore and u == active:
		_sw_turn_restore = false
		_sw_cam_restore()


func _restore_cam() -> void:
	_sw_cam_restore()


func _sw_cam_restore() -> void:
	if State.test_flag(8000) or _saved_cam.is_empty():
		return
	cam.follow = _saved_cam.get("follow")
	cam.follow_off = _saved_cam.get("off", Vector3.ZERO)
	for ch in 3:
		cam.set_mode(ch, 1)
	cam.sp[1] = 5.0
	cam.div[1] = 5.0
	cam.sp[2] = 200.0
	cam.div[2] = 20.0
	cam.set_target(_saved_cam.get("ft", cam.ft))
	var ag: Vector3 = _saved_cam.get("angt", cam.angt)
	cam.set_angles(ag.x, ag.y, ag.z)
	cam.set_distance(float(_saved_cam.get("dt", cam.dt)))
	AtkRunner.sw_cam_instant = bool(_saved_cam.get("instant", AtkRunner.sw_cam_instant))


# ---------------- 我方 ----------------

static func cmd_label(c: int) -> String:
	return str(CMD_NAMES.get(c, "")) if c > 0 else ""


## ---- 清单 (0x477040 / 0x474621 / 0x474842 建页签计数, 0x47b900.. 画; 取第 n 项 0x4883a0 / 0x488140 / 0x487fd0) ----
## 页签掩码 [0x529a00] = 0x80 / 0x40 / 0x20 (记录 +0xf3 flags: 0x80 攻击类 / 0x40 回复类 / 0x20 辅助类); 页签图 ACT 0x23b1 / 0x23b2
const TAB_MASK := [0x80, 0x40, 0x20]
const SUB_ITEM := 0xc9      # 201 战斗里能用的道具 (0x474621 / 0x47b9dc)
const SUB_WUSHU := 0x12c    # 300 武术
const SUB_QISHU := 0x12f    # 303 奇术
const SUB_JIGUAN := 0x130   # 304 机关 (另耗三种资源 + 金钱, 0x45c21b)
const SUB_JUEJI := 0x131    # 305 绝技
## 法宝能力 (指令 15..49, ObjData 键 0x41a = rec+0x42) 选中时覆盖记录 +0x58 (x7d4_3, 耗 char+0x4cc) (0x4744c4..0x474539)
const FABAO_COST := {20: 30, 22: 50, 17: 20, 18: 10, 24: 5, 16: 30, 25: 30}

## 测试钩子: --b4-script=attack,skill,item,defend,escape (每个我方回合取一项; 清单 / 目标取第一个能用的)
var _script: Array = []
var _scripted := false
var _script_want := 0    # 测试脚本 "skill:5301": 清单里只选这一个


func _script_init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--b4-script="):
			_script = Array(a.substr(12).split(",", false))
			_scripted = true
		elif a.begins_with("--b4-learn="):   # 测试: --b4-learn=4:5204,1:5110 (角色号:技能号) 战前学会
			for p in a.substr(11).split(",", false):
				var mm := int(p.get_slice(":", 0))
				var sk: Array = State.skills.get(mm, [])
				if not sk.has(int(p.get_slice(":", 1))):
					sk.append(int(p.get_slice(":", 1)))
				State.skills[mm] = sk
		elif a.begins_with("--b4-juji="):   # 测试: --b4-juji=100 战前三人 char+0x4cc
			for mm in SLOT_FLAGS:
				State.member(mm).juji = int(a.substr(10))
		elif a == "--b4-fac":   # 测试: 建第一间住屋 (天书初始化 0x4d1a60), 收伏有空位
			if State.sw4_fac.is_empty():
				Sw4Facility.tianshu_init()
		elif a.begins_with("--b4-guard="):   # 测试: --b4-guard=115 护驾表第 0 格 = 该妖怪 (数值直接取记录 derived)
			var gid := int(a.substr(11))
			var dv: Dictionary = obj(gid).get("derived", {})
			State.sw4_gs = [{"id": gid, "name": str(obj(gid).get("name", "")), "hp": int(dv.get("hp", 100)), "mp": int(dv.get("mp", 0)),
				"sp": int(dv.get("sp", 0)), "atk": int(dv.get("atk", 0)), "def": int(dv.get("def", 0)), "spd": int(dv.get("x9c", 0)),
				"matk": int(dv.get("matk", 0)), "mdef": int(dv.get("mdef", 0)), "mhit": int(dv.get("mhit", 0))}, {"id": 0}]
		elif a.begins_with("--b4-art="):   # 测试: --b4-art=3209:1:999,3221:3:0 战前预设法宝记录 (编号:等级:修练值)
			for p in a.substr(9).split(",", false):
				var f := p.split(":")
				Sw4Artifact.add(int(f[0]), 0, 0)
				var n := Sw4Artifact.find(int(f[0]))
				if not n.is_empty():
					n.lv = int(f[1]) if f.size() > 1 else 1
					n.exp = int(f[2]) if f.size() > 2 else 0
		elif a.begins_with("--b4-magic="):   # 测试: --b4-magic=5801,5802 已装备仙术 8 格 (State.sw4_magic)
			State.sw4_magic = Array(a.substr(11).split(",", false)).map(func(x): return int(x))
			while State.sw4_magic.size() < 8:
				State.sw4_magic.append(0)
			_magic_added.clear()
			_magic_apply()
		elif a.begins_with("--b4-train="):   # 测试: --b4-train=5801:80 当前修练 (仙术:进度; 所需 = 仙术 x7e4)
			var tid := int(a.substr(11).get_slice(":", 0))
			State.sw4_train = {"id": tid, "prog": int(a.substr(11).get_slice(":", 1)), "need": int(obj(tid).get("x7e4", 0)) & 0xffff, "done": 0}
		elif a.begins_with("--b4-array="):   # 测试: --b4-array=115,116 第一间住屋收这些妖怪, 建一个鬼神阵 (序号 0) 把第一只放主护驾、其余放阵位 2..
			if State.sw4_fac.is_empty():
				Sw4Facility.tianshu_init()
			var ids: Array = Array(a.substr(11).split(",", false)).map(func(x): return int(x))
			var house: Dictionary = State.sw4_fac[0]
			house.cap = maxi(int(house.cap), ids.size() + 1)
			while (house.slots as Array).size() < int(house.cap):
				house.slots.append([0, 0, 0])
			for id in ids:
				Sw4Facility.add_monster(int(id))
			var arr := Sw4Facility.new_node(16)
			arr.built = 1
			arr.placed = 1
			arr.cap = 5
			arr.slots = [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]]
			for i in ids.size():
				for j in int(house.cap):
					var hs: Array = house.slots[j]
					if int(hs[0]) == int(ids[i]) and int(hs[1]) == 0:
						Sw4TsArray.add_to(arr, i + 1, house, j)
						break
			Sw4TsArray.recompute()
			print("B4ARRAY fac=%s gs=%s" % [str(State.sw4_fac.map(func(n): return [n.id, n.type, n.seq, n.cnt, n.slots])), str(State.sw4_gs.map(func(x): return [x.id, x.hp, x.atk]))])
		elif a.begins_with("--b4-give="):   # 测试: --b4-give=3001:2,3011:1 战前给物品
			for p in a.substr(10).split(",", false):
				State.give_item(int(p.get_slice(":", 0)), int(p.get_slice(":", 1)) if p.contains(":") else 1)


## 队员 m 的技能清单 (char+0x24c 链表): 0x487570 新节点插表头, 但每处加完都 0x487c20 按编号冒泡升序 (开战 0x463a7e 对槽 1、
## 战斗升级 0x47af1f、菜单升级 0x4b31c5 / 0x4b3244、读档 0x4a634b、Level 载入 0x407977 …) → 清单顺序 = 编号升序
func _skill_nodes(u: BattleUnit) -> Array:
	var ids: Array = (State.skills.get(u.member, []) as Array).duplicate()
	ids.sort()
	var out: Array = []
	for sid in ids:
		var r := obj(int(sid))
		if not r.is_empty():
			out.append(r.merged({"id": int(sid)}))
	return out


## 已装备仙术进技能表: 开战 0x462f40 (0x463a12..0x463a7e) 对 8 格 [0xac0de0 + k·0x250] 每个非 0 编号 0x487570(0xc0e11c, 编号, 1, 1),
## 再 0x487c20 排序; 0xc0e11c = 队员记录 0xc0db78 + 1·0x5a4 = 槽 1 (ObjData 2 姬良)。战斗结束 0x463da0 (0x463eed..0x463f33)
## 各 0x487d60(0xc0e11c, 编号, 1) 扣掉。节点带计数 (+8): 本来就会的不会被扣掉 —— 这里只记下「原来没有、是我们加进去的」, 结束时删这些
const MAGIC_MEMBER := 2
var _magic_added: Array = []


func _magic_apply() -> void:
	var sk: Array = State.skills.get(MAGIC_MEMBER, [])
	for id in Sw4TsDojo.magic():
		if int(id) != 0 and not sk.has(int(id)):
			sk.append(int(id))
			_magic_added.append(int(id))
	State.skills[MAGIC_MEMBER] = sk


func _magic_remove() -> void:
	var sk: Array = State.skills.get(MAGIC_MEMBER, [])
	for id in _magic_added:
		sk.erase(int(id))
	_magic_added.clear()


## 背包 (0xc0f220 链表, 表头在前): 顺序取 State.sw4_order (Sw4Bag 维护, 新放进来 / 刚用过的在前); 没有顺序表时按放进顺序倒过来。
## 数量 = 节点 +6 + +8 = State.items
func _item_nodes() -> Array:
	var ids: Array = []
	var so: Variant = State.get("sw4_order")
	if so is Array:
		for id in so:
			if State.items.has(id):
				ids.append(int(id))
	for id in State.items:
		if not ids.has(int(id)):
			ids.push_front(int(id))
	var out: Array = []
	for id in ids:
		var r := obj(id)
		if not r.is_empty() and int(State.items.get(id, 0)) > 0:
			out.append(r.merged({"id": id, "_n": int(State.items[id])}))
	return out


## 0x4883a0 / 0x488140 / 0x487fd0 共同的过滤 (mode = 2 战斗中): flags & 2 跳过; rec+0xf1 (x7d5[3]) 须为 0 或 2
static func _battle_usable(r: Dictionary) -> bool:
	var fl := int(r.get("flags", 0))
	if fl & 2:
		return false
	var m: Array = r.get("x7d5", [0, 0, 0, 0])
	var x := int(m[3]) if m.size() > 3 else 0
	return x == 0 or x == 2


## 第 tab 页的行: kind "item" / "qishu" / "wushu" / "jiguan" / "juji"
func _list_rows(u: BattleUnit, kind: String, tab: int) -> Array:
	var mask: int = TAB_MASK[tab] if tab >= 0 else 0
	var src: Array = _item_nodes() if kind == "item" else _skill_nodes(u)
	var rows: Array = []
	for r in src:
		if not _battle_usable(r):
			continue
		var fl := int(r.get("flags", 0))
		var ok := false
		match kind:
			"item", "wushu", "jiguan":
				# 0x4883a0: 子类相同, 且 flags & 掩码 (掩码 0x80 时 flags & 8 也算)
				var sb: int = {"item": SUB_ITEM, "wushu": SUB_WUSHU, "jiguan": SUB_JIGUAN}[kind]
				ok = int(r.get("sub", 0)) == sb and (fl & mask != 0 or (mask & 0x80 and fl & 8 != 0))
			"qishu":
				ok = fl & mask != 0   # 0x488140: 不看子类, 只看 flags & 掩码
			"juji":
				ok = int(r.get("sub", 0)) == SUB_JUEJI   # 0x487fd0: 子类 0x131
		if ok:
			rows.append(r)
	return rows


## 消耗够不够 0x45c190: x7d4[0] ≤ 生命, x7d4[2] ≤ 灵力, x7d4[1] ≤ 体力, x7d4_3 ≤ char+0x4cc;
## 机关 (子类 0x130) 另要 x834 = [金属 [0xc0f210], 木材 [0xc0f20c], 煤炭 [0xc0f214], 金钱 [0xc0f208]] (资源名按事件指令 0xfe–0x100 的名字, 黑龙里的叫法未确认)
func _can_pay4(u: BattleUnit, r: Dictionary) -> bool:
	var c: Array = r.get("x7d4", [0, 0, 0])
	if u.hp < int(c[0]) or u.mp < int(c[2]) or u.sp < int(c[1]) or _x4cc(u) < int(r.get("x7d4_3", 0)):
		return false
	if int(r.get("sub", 0)) == SUB_JIGUAN:
		var x: Array = r.get("x834", [0, 0, 0, 0])
		if State.metal < int(x[0]) or State.wood < int(x[1]) or State.coal < int(x[2]) or State.money < int(x[3]):
			return false
	return true


## 扣消耗 0x45c2a0 (各项 ≥ 0 封底)
func _pay4(u: BattleUnit, r: Dictionary) -> void:
	var c: Array = r.get("x7d4", [0, 0, 0])
	u.hp = maxi(u.hp - int(c[0]), 0)
	u.mp = maxi(u.mp - int(c[2]), 0)
	u.sp = maxi(u.sp - int(c[1]), 0)
	if int(r.get("x7d4_3", 0)):
		_set_x4cc(u, maxi(_x4cc(u) - int(r.get("x7d4_3", 0)), 0))
	if int(r.get("sub", 0)) == SUB_JIGUAN:
		var x: Array = r.get("x834", [0, 0, 0, 0])
		State.add_res("metal", -int(x[0]))
		State.add_res("wood", -int(x[1]))
		State.add_res("coal", -int(x[2]))
		State.add_res("money", -int(x[3]))


## char+0x4cc 必杀值 (绝技 / 法宝能力的消耗点数, 0..100) —— 存在队员资料 juji 里。全 EXE 写它的地方:
##   0x452330 出手 / 被打 / 寄鬼虫 (见 _x452330、FormulaSwd4.juji_gain)、0x459df3 动作 x7dc (目标我方时 +x7dc, 封顶 100)、
##   0x45c3e6 扣消耗 (_pay4, 封底 0)、0x45e5ec 复活清 0、0x461206 菩萨发咒清 0、0x46473c 调试热键 (不做)。
##   开战 / 回合 / 战斗结束都不清 (存在队员记录里跨战斗保留)
## 机关屋单位 (+0x1880) 的队员记录是 0x450d70 新分配的那份 (不是队员槽的), 点数存在单位自己身上
func _x4cc(u: BattleUnit) -> int:
	if u.sw_x1880:
		return int(u.get_meta("x4cc", 0))
	return int(State.member(u.member).get("juji", 0)) if u.party and not u.guest else 0


func _set_x4cc(u: BattleUnit, v: int) -> void:
	if u.sw_x1880:
		u.set_meta("x4cc", v)
	elif u.party and not u.guest:
		State.member(u.member).juji = v


## 0x452330(this, 模式, 等级, 量): 敌方 (0x457870, +0x183a & 2)、客串 (0x4578d0)、机关屋单位 (+0x1880) 直接返回;
## 现值 ≥ 100 → 置 100 返回; 否则 += FormulaSwd4.juji_gain, 封顶 100 (同时清记录 +0x564, 全 EXE 没人读, 不做)
func _x452330(u: BattleUnit, mode: int, lv: int, amt: int) -> void:
	if u == null or not u.party or u.guest or u.sw_x1880:
		return
	var cur := _x4cc(u)
	if cur >= 100:
		_set_x4cc(u, 100)
		return
	_set_x4cc(u, mini(cur + FormulaSwd4.juji_gain(mode, lv, amt, u.level, u.hp_max), 100))


## 各清单的上次页签: 物品 [0xa3270c] / 奇术 [0xa32710] / 武术 [0xa32714] / 机关 [0xa32718]。开清单时取 (物品 0x4746da, 技能 0x4771ec / 0x477378 / 0x477503),
## 换页签时写回 (0x472580 等)。开战 0x462f40 (事件指令开战时调用) 物品 = 1、奇术 = 武术 = 0; 机关的不重置 (程序启动时 0, 跨战斗保留)
static var tab_mem := {"item": 1, "qishu": 0, "wushu": 0, "jiguan": 0}


static func reset_tab_mem() -> void:
	tab_mem.item = 1
	tab_mem.qishu = 0
	tab_mem.wushu = 0


## 清单界面: 返回所选记录 (null = 取消)
func _pick_from_list(u: BattleUnit, kind: String) -> Variant:
	var tabs := -1 if kind == "juji" else 3
	var page0 := int(tab_mem.get(kind, 0))
	var pages: Array = []
	for tab in ([-1] if tabs < 0 else [0, 1, 2]):
		var es: Array = []
		for r in _list_rows(u, kind, tab):
			var c: Array = r.get("x7d4", [0, 0, 0])
			var e := {"id": r, "name": str(r.get("name", "")), "desc": str(r.get("note", r.get("desc", ""))), "ok": true,
				"affordable": _can_pay4(u, r)}
			if kind == "item":
				e.right = str(int(r._n))
			elif kind == "juji":
				e.right = str(int(r.get("x7d4_3", 0)))
			else:
				# 消耗图标 ACT 9081: 2 = 體 (x7d4[1]), 1 = 靈 (x7d4[2])
				e.cost_icon = 2 if int(c[1]) != 0 else 1
				e.right = str(int(c[1]) if int(c[1]) != 0 else int(c[2]))
			es.append(e)
		pages.append(es)
	if _scripted:
		if OS.get_cmdline_user_args().has("--b4-listshot"):
			_showing = true
			hud.list("", pages, tabs, page0, kind == "juji")
			await get_tree().create_timer(1.5).timeout
			hud._list = {}
			_showing = false
		for es in pages:
			for e in es:
				if e.affordable and (_script_want == 0 or int(e.id.get("id", 0)) == _script_want):
					return e.id
		return null
	while true:
		var got: Variant = await hud.list("", pages, tabs, page0, kind == "juji")   # 消耗不够的行 HUD 只放音效 0x135 不返回 (0x4768d9)
		if tab_mem.has(kind) and "list_page" in hud:
			tab_mem[kind] = int(hud.list_page)
		if got == null:
			return null
		return got
	return null


## 0x4768b0: 祭符检查 + 目标规则 (rec+0xee x7d5[0]: 1 我方, 光标先在自己 / 0·2 敌方; x7d5[1]: 1 全体, 2 只能自己; x7d2_f6 == 1 敌我都可选)
## 返回目标数组 (空 = 取消)
func _targets_for(u: BattleUnit, r: Dictionary) -> Array:
	var tc: Dictionary = FormulaSwd4.talisman_check(r, altar)
	if not tc.ok:
		Game.play_sound(0x135)
		_message(str(tc.text), 40.0)
		return []
	var m: Array = r.get("x7d5", [0, 0, 0, 0])
	var side := int(m[0])
	var all := int(m[1]) == 1
	var self_only := int(m[1]) == 2
	var party_side := side == 1
	var pool_party: Array = units.filter(func(x): return x and x.party and x.actor and not x.absent and not x.sw_frozen)   # 我方: 倒下的也能选 (+0x183a & 2 才跳过); +0x1898 的不选 (0x477c34)
	var pool_foe: Array = alive(false)
	if all:
		return pool_party if party_side else pool_foe
	if self_only:
		if party_side:
			return [u]
		return pool_foe.slice(0, 1)
	var pool: Array
	if int(r.get("x7d2_f6", 0)) == 1:
		# [0x969420]: 16 个单位都能选, 除了自己; 攻击类 (flags & 0x80) 不能选我方非客串
		var atk := int(r.get("flags", 0)) & 0x80 != 0
		pool = units.filter(func(x): return x and x.actor and not x.absent and not x.sw_frozen and x != u and not (x.dead and not x.party) and not (atk and x.party and not x.guest))
		if not party_side:
			# 初始光标 (0x476a5a–0x476aec): x7d5[0] ≠ 1 时停在敌方 —— 从记住的序号 [0x969c44] 起第一个活着的敌人 (记忆未实现, 按 0)。
			# 以前候选按单位顺序我方在前, 光标先停在客串队友身上, 自动 / 脚本战斗直接取第一个 → 初阳温火 / 寒冰蚀骨打到师姐 (玩家反馈)
			var foes := pool.filter(func(x): return not x.party)
			pool = foes + pool.filter(func(x): return x.party)
	else:
		pool = pool_party if party_side else pool_foe
	if pool.is_empty():
		return []
	if party_side and pool.has(u):
		pool.erase(u)
		pool.push_front(u)
	return await _pick_target(u, pool)


func _pick_target(u: BattleUnit, pool: Array) -> Array:
	if pool.size() == 0:
		return []
	if _scripted or auto_pick():
		return [pool[0]]
	_end_turn_cam()
	var t: Variant = await hud.pick(pool)
	if t == null:
		_turn_cam_start(u)
		return []
	return [t]


## 缺省分支 0x4752d0: 选敌方 (活着的); 判断全体用的是 0x461ec0 取的武器记录 (char+0x50a, 不是招式 / 法宝记录): x7d5[1] == 1 → 全体;
## 群攻 (0x19, 0x474e8f) 进来前先置全体; 龙爪 (0x11) 强制单体
func _default_targets(u: BattleUnit, cmd: int) -> Array:
	var foes := alive(false)
	if foes.is_empty():
		return []
	var wr: Dictionary = u.weapon if u.party and not u.guest else u.rec
	var m: Array = wr.get("x7d5", [0, 0, 0, 0])
	if (int(m[1]) == 1 or cmd == 25) and cmd != 17:
		return foes
	return await _pick_target(u, foes)


## 测试脚本 (--b4-script) 时界面上的确认 (结算页等) 也自动过
func auto_pick() -> bool:
	return (_scripted and not _showing) or super()


var _showing := false   # --b4-listshot: 测试脚本里把清单在界面上摆 1.5 秒 (截图用)


## 环选择 (测试脚本时直接给)
func _ring_sel(labels: Array, enabled: Array, sub := false, center := "") -> int:
	if _scripted:
		return -2
	return await hud.ring(labels, enabled, sub, center)


func _player_turn4(u: BattleUnit) -> void:
	if hud.want_escape:
		hud.want_escape = false
		await _try_escape(u)
		return
	var slot := clampi(u.slot, 0, 2)
	var main: Array = _ring_main[slot]
	if _scripted:
		await _script_turn(u, slot)
		return
	if auto_pick():
		if _house and test_auto() and await _house_auto(u):
			return
		if not _house and test_auto() and await _test_auto4(u):
			return
		# 自动 (调试 --auto-battle / 自动按钮): 主环第一项的攻击打随机敌人 (黑龙「自动」按钮本身未逆向, 先同苍之涛只普攻)
		var foes := alive(false)
		if foes.size():
			if _auto_tgt == null or not foes.has(_auto_tgt):
				_auto_tgt = foes[randi() % foes.size()]
			if OS.get_cmdline_user_args().has("--trace-events"):
				print("PLAYER_AUTO %s → %s" % [u.name, _auto_tgt.name])
			await _attack4(u, [_auto_tgt], int(main[0]))
		return
	# 黑龙开指令环没有备战动作 (ATB 满 0x4527d9 写的是 0x18), 保持站姿
	while true:
		if hud.auto and not u.dead:
			await _player_turn4(u)
			return
		var labels: Array = main.map(func(c): return cmd_label(int(c)))
		var k := await hud.ring(labels, [not u.dead, not u.dead, true, true])
		if k < 0 and hud.want_escape:   # 指令环里按了逃跑 (R): ring 返回 −1
			hud.want_escape = false
			await _try_escape(u)
			return
		var c := int(main[k]) if k >= 0 and k < main.size() else 0
		if c == 11 or c == 12:
			var sub: Array = RING_A[slot]
			var c2 := await hud.ring(sub.map(func(x): return cmd_label(int(x))), sub.map(func(x): return int(x) != 0), true, labels[k])
			if c2 < 0 or int(sub[c2]) == 0:
				continue
			c = int(sub[c2])
		elif c == 10:
			var rb := _ring_b(u)
			var lb: Array = rb.map(func(x): return cmd_label(int(x)) if int(x) > 0 else "")
			var c3 := await hud.ring(lb, rb.map(func(x): return int(x) != 0), true, labels[k])
			if c3 < 0 or int(rb[c3]) == 0:
				continue
			c = int(rb[c3])
			if c >= 15 and c < 50:
				if await _fabao(u, c, c3):
					return
				continue
		if c == 0:
			continue
		if await _do_cmd(u, c):
			return


## 子环 B (0x47d890(1)): [物品, 空, 法宝 1, 法宝 2]; 法宝槽 = 装备第 4 / 5 格 (char+0x512 / +0x514) 的 x41a (rec+0x42), 只认 15..49
func _ring_b(u: BattleUnit) -> Array:
	var rb: Array = [4, 0, 0, 0]
	var eq: Array = State.equip.get(u.member, [])
	for k in [2, 3]:
		var it := int(eq[k + 2]) if eq.size() > k + 2 else 0
		if it:
			var x := int(obj(it).get("x41a", 0))
			if x >= 15 and x < 50:
				rb[k] = x
	return rb


## 执行一个指令; 返回 true = 行动已完成, false = 取消 (回到指令环)
func _do_cmd(u: BattleUnit, c: int) -> bool:
	match c:
		CMD_ATTACK, CMD_ATTACK13:
			var ts: Array = await _default_targets(u, c)
			if ts.is_empty():
				return false
			await _attack4(u, ts, c)
			return true
		CMD_DEFEND:
			_do_defend4(u)
			return true
		2, 3, 9, 6, 4:
			# 2 奇术 / 3 武术 / 9 机关: 封印 (状态 0x20) 时「现在无法使用!!」; 6 绝技: 状态 8 时同 (0x474722 / 0x474842)
			if (c != 4 and c != 6 and u.sw_has(ST_SEAL)) or (c == 6 and u.sw_has(8)):
				Game.play_sound(0x135)
				_message("现在无法使用!!", 40.0)
				return false
			var kind: String = {2: "qishu", 3: "wushu", 9: "jiguan", 6: "juji", 4: "item"}[c]
			while true:
				var r: Variant = await _pick_from_list(u, kind)
				if r == null:
					return false
				var ts: Array = await _targets_for(u, r)
				if ts.is_empty():
					if _scripted:
						return false
					continue
				await _exec4(u, c, (r as Dictionary).duplicate(), ts)
				return true
		7:
			return await _capture4(u)
		8:
			return await _guard4(u)
		0x1a, 0x1b, 0x1c:
			return await _house_cmd(u, c)
	return false


## ---------------- 机关屋模式 (FIGTALK 0x35, 0x47f2a4) ----------------
## [0x969274] |= 0x8000000; a6 = a0 − 1 − a4 (单位 1.. 都当倒下, 机关屋一倒就输); 单位 0: +0x183a = 1、+0x1880 = 1 (0x4515a0),
## 记录 = 0x405ef0(旗标 7 ? 502 紫云塔 : 501 机关屋) 经 0x450d70 建成 (同护驾 / 敌方: 数值取记录, 队员记录另分配), 位置 (0, 80, −400)、朝向 180,
## +0x1850 = 1 (0x461e40); 单位 1..a0−1: +0x1898 = 1 (0x461e70: 不画 / 不涨行动值 / 状态不计时 / AI 和选目标不选 0x403d36 / 0x477c34)、
## 0x461c50 清状态图标; 主环第 0 行备份后换成 0x529a98 = [1 攻击, 0x1c 修复, 0x1a 炮击, 0x1b 特殊] (0x47f43d); 0x8000000 时位置 2 / 3 不开子环 (0x4742f8)。
## FIGTALK 0x36 (0x47f48f: [0x969274] |= 0x100000 + 重新站位) 未实现
## FIGTALK 0x3c / 0x3d (SWD4 0x47f5b8 / 0x47f5ff): 单位 (0x94e218 + i×0x1aac) 的 +0x17b0 字 |= v (0x460e30) / &= ~v (0x460e60), 别的什么都不做
## (没有苍之涛 0x45ca08 的倒下计数)。全 EXE 读这个字的地方 (+0x17b0 直接读 + 0x460ea0 读出) 只有:
##   1: 0x458f6b 结算 0x458d60 → 结果 4、伤害 0 (FormulaSwd4.resolve 读 sw_x460ea0)
##   2: 0x45719c 0x457070 返回 0;  4: 0x452a40 倒下也画、0x4568d0 0x456890、0x469560 0x4694c0 跳过;
##   8: 0x4535aa 只跳过 +0x183c 手持武器的绘制 (单位本体照画、照常行动)
## 数据里只用到 1 (战场 45 韩国古墓墓主: 开场给 6 号 长寿君, 换成 204 后清掉) 和 8 (我方 0–2 号, 演出时加、演完清)。
## 以前走苍之涛分支: 0x8 当「隐藏 + 不在场」, 0x3d 又只清苍之涛的异常状态位 —— 战场 45 我方三人演出后一直隐身不在场, 自动战斗永远打不完。
## 2 / 4 的效果没接, 只记下状态字; 8 = 藏手持武器 (show_held)
func _figtalk_status(on: bool, u: BattleUnit, bits: int) -> bool:
	if u == null:
		return true
	if on:
		u.sw_x460ea0 = (u.sw_x460ea0 | bits) & 0xffff
	else:
		u.sw_x460ea0 = u.sw_x460ea0 & ~bits & 0xffff
	if u.actor:
		u.actor.show_held(u.sw_x460ea0 & 8 == 0)   # 0x4535aa: 位 8 只跳过手持武器 (+0x183c) 的绘制
	return true


func _figtalk_op4(op: String) -> void:
	if op != "op_0035" or _house:
		return
	_house = true
	_a6 = _a0 - 1 - _a4   # 0x47f2b3..0x47f318
	var old: BattleUnit = units[0]
	if old == null:
		return
	var rid := 502 if State.test_flag(7) else 501
	var hu := _enemy_unit(rid, 0, Vector3(0, 80, -400), 180.0)
	_house_stats(hu)
	hu.party = true
	hu.sw_x1880 = true
	hu.member = old.member   # 结算 0x479990 按 [0x529934 + 4i] 的队员槽分经验, 单位 0 仍是这个队员
	hu.slot = old.slot
	hu.gauge = old.gauge
	hu.weapon = {}           # 新分配的队员记录 +0x50a = 0 → 0x461ec0 读不到武器记录 (选目标按单体)
	if old.actor and is_instance_valid(old.actor):
		old.actor.queue_free()
	units[0] = hu
	for i in range(1, _a0):
		var x: BattleUnit = units[i]
		if x:
			x.sw_frozen = true
			if x.actor:
				x.actor.visible = false
	_ring_main[0] = [1, 0x1c, 0x1a, 0x1b]
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("HOUSE %s hp=%d a0=%d a4=%d a6=%d" % [hu.name, hu.hp_max, _a0, _a4, _a6])


## 机关屋单位的数值: 0x47f341 用 0x405ef0 (不是敌人的 0x4505f0) 从记录推导。和 0x4505f0 只差一处: 8 项基础属性
## f = (系数/10 · 15 · m + 等级 · 15) / 10 存 f32 后, fmod(f, 1.0) ≥ 0.5 [0x512608] 时取 ftol(f) + 1 (0x405fe3..0x40602c), 否则截断 ——
## battle.json 的 derived 按 0x4505f0 截断算 (紫云塔 攻 438 → 440、甲 28192 → 28211、体 1644 → 1650、灵 1380 → 1392、命中 133 → 134)。
## 其余公式相同 (生命 ×1.02^(等级+1), 子类 130 再 ×5 (0x4060f6); 体 / 灵 / 攻 /2.5 / 防 /10 / 命中 / 仙攻 / 仙防 / 仙命, 0x406162..0x4063e1)
func _house_stats(u: BattleUnit) -> void:
	var r := u.rec
	var lv := int(r.get("level", 0))
	var coef: Array = r.get("attr_coef", [0, 0, 0, 0, 0, 0, 0, 0])
	var m := FormulaSwd4.f32(1.0)
	var k := 6
	while k < 100 and k <= lv:
		m = FormulaSwd4.f32(m * FormulaSwd4.f32(1.2 if k <= 60 else 1.1))
		k += 5
	var a: Array = []
	for i in 8:
		var c := FormulaSwd4.f32(float(int(coef[i]) if i < coef.size() else 0) / 10.0)
		var f := FormulaSwd4.f32((c * 15.0 * m + float(lv * 15)) / 10.0)
		var t := int(f)
		a.append((t + 1) & 0xFFFF if fmod(f, 1.0) >= 0.5 else t & 0xFFFF)
	var hm := FormulaSwd4.f32(1.02)
	for _i in lv:
		hm = FormulaSwd4.f32(hm * FormulaSwd4.f32(1.02))
	var hb := int(a[0]) * 5 + int(a[3]) / 2 + int(a[6]) / 2
	var hp := int(float(hb) * hm * (5.0 if int(r.get("sub", 0)) == 130 else 1.0))
	var sb := int(a[1]) * 5 + int(a[4]) / 2 + int(a[6]) / 2
	u.hp_max = maxi(hp, 1)
	u.hp = u.hp_max
	u.sp_max = sb / 4 * 6
	u.sp = u.sp_max
	u.mp_max = (int(a[7]) * 5 + (int(a[2]) + int(a[5])) / 4 + int(a[6]) / 2) / 4 * 6
	u.mp = u.mp_max
	u.base["atk"] = int(float(sb) / 2.5)
	u.base["def"] = hb / 10
	u.base["hit"] = (int(a[3]) * 2 + int(a[4]) + int(a[6])) / 4
	u.base["matk"] = (int(a[2]) * 3 + int(a[7]) / 2 + int(a[6]) / 2) / 3
	u.base["mdef"] = (int(a[5]) * 3 + int(a[7]) / 2 + int(a[6]) / 2) / 10
	u.base["mhit"] = (int(a[2]) + int(a[3]) + int(a[4]) + int(a[6])) / 4


## 测试 / 自动通关专用 (--auto-battle, 原版没有, 玩家的「自动」按钮不走这里): 机关屋模式只普攻打不过 (例 秦军营寨 909 / 911 的战场 209
## 巨雷 ×2: 机器人升到 60 级重打 6 次都输 —— 机关屋数值取记录 501, 不随队员等级涨)。按真人的打法用主环的机关屋指令:
## 『甲』(体力) 低于一半且够消耗 → 0x1c 修复; 敌人还没降防且够消耗 → 0x1b 特殊 (降防); 否则够消耗 → 0x1a 炮击; 都不够 → 返回 false 走普攻
## (紫云塔 502 对合体金人 战场 206: 甲 28192 对 51072, 只炮击 + 普攻打不过)
func _house_auto(u: BattleUnit) -> bool:
	var hr := obj(502 if State.test_flag(7) else 501)
	var sk: Array = hr.get("skills", [0, 0, 0])
	var rep := obj(int(sk[2]) if sk.size() > 2 else 0)
	var gun := obj(int(sk[0]) if sk.size() > 0 else 0)
	var spc := obj(int(sk[1]) if sk.size() > 1 else 0)
	# 特殊 (机关屋 5392「防-40%」/ 紫云塔 5395「防-60%，速-30%」, 都带 fx_def): 敌人身上还没有降防标志 (0x200000, FormulaSwd4.BUFF_BLOCKS) 时先放
	# 降速 (0x800000) 一起看: 紫云塔的 5395 同时降防降速, 降速期间敌人出手少 (战场 206 实测敌方 118 次 / 我方 150 次)
	var slows := int(spc.get("fx_spd", 0)) < 0
	var need_def := alive(false).any(func(e): return not (e.has_method("sw_buff_has") and bool(e.sw_buff_has(0x200000))
		and (not slows or bool(e.sw_buff_has(0x800000)))))
	var c := 0
	if u.hp * 2 < u.hp_max and not rep.is_empty() and _can_pay4(u, rep):
		c = 0x1c
	elif need_def and int(spc.get("fx_def", 0)) < 0 and _can_pay4(u, spc):
		c = 0x1b
	elif slows and not spc.is_empty():
		pass   # 带降速的特殊: 体力全留给它续上, 不炮击 (炮击比普攻只多约 300, 降速 6 回合省下的挨打更多)
	elif not gun.is_empty() and _can_pay4(u, gun):
		c = 0x1a
	if c == 0:
		return false
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("HOUSE_AUTO %s cmd=0x%x hp=%d/%d sp=%d mp=%d 敌 %s" % [u.name, c, u.hp, u.hp_max, u.sp, u.mp,
			str(alive(false).map(func(e): return "%d/%d" % [e.hp, e.hp_max]))])
	return await _house_cmd(u, c)


## ---------------- 测试 / 自动通关专用自动战斗 (--auto-battle 或自动通关, 原版没有; 玩家的「自动」按钮不走这里, 仍只普攻) ----------------
## 参考苍之涛 Battle._player_turn_body 的测试打法 (低血吃药、高防改仙术), 黑龙按已导出的记录挑招, 不硬编码招式号:
##  选项 = 本队员子环 A (RING_A: 槽 0 武术 / 绝技, 槽 1 奇术, 槽 2 机关 / 绝技) 的清单行 + 物品清单行 (_list_rows, 和真人看到的清单一样),
##  再过一遍 _can_pay4 (消耗 0x45c190)、祭符检查 (0x477950)、封印 (0x474722)。效果 / 目标全从记录读:
##   复活 = flags & 0x40 (解除) 且状态掩码含 0x10 (0x45e400 解除分支); 回复 = flags & 0x40 且 fx_hp > 0 (0x4598bb, > 10000 按上限百分比);
##   回灵 / 回体 = flags & 0x40 且 fx_mp / fx_sp > 0; 攻击 = 敌方目标且 威力 x7d6 ≠ 0 或 fx_hp < 0 (现值百分比);
##   目标 = x7d5[0] (1 我方) / x7d5[1] (1 全体, 2 只能自己) (0x4768b0); x7d2_f7 过滤 (FormulaSwd4.f7_invalid) 的目标不选。
##  伤害估计直接调 FormulaSwd4 的公式 (随机数取区间中点) × 命中率, 封顶 9999、不超过目标现有生命。
##  顺序: 复活倒下的队员 → 有人生命 < 45% 回复 (两人以上 < 60% 优先全体) → 解中毒 / 麻痹 / 昏睡 → 自己灵 / 体低于 15% 吃回复道具 → 攻击 (期望伤害最大,
##  差不多的挑消耗少的; 攻击招留够自己回复 / 复活招的消耗) → 需要祭符的法术先放对应祭符 (按 talisman_place + _talisman_settle 模拟放完能不能施展)
const TA_HEAL_PCT := 45
const TA_GROUP_PCT := 60
const TA_RES_PCT := 15


## 本队员能用的指令 (子环 A 的 2 / 3 / 6 / 9 + 物品 4), 封印 / 状态 8 时去掉对应的
func _ta_cmds(u: BattleUnit) -> Array:
	var out: Array = []
	for c in RING_A[clampi(u.slot, 0, 2)]:
		var ci := int(c)
		if ci in [2, 3, 9, 6]:
			if (ci != 6 and u.sw_has(ST_SEAL)) or (ci == 6 and u.sw_has(8)):
				continue
			out.append(ci)
	out.append(4)
	return out


func _ta_options(u: BattleUnit) -> Array:
	var opts: Array = []
	for c in _ta_cmds(u):
		var kind: String = {2: "qishu", 3: "wushu", 9: "jiguan", 6: "juji", 4: "item"}[c]
		var seen := {}
		for tab in ([-1] if kind == "juji" else [0, 1, 2]):
			for r in _list_rows(u, kind, tab):
				var id := int(r.get("id", 0))
				if seen.has(id) or not _can_pay4(u, r):
					continue
				seen[id] = true
				opts.append({"cmd": c, "rec": r})
	return opts


static func _ta_side(r: Dictionary) -> int:
	var m: Array = r.get("x7d5", [0, 0, 0, 0])
	return int(m[0]) if m.size() > 0 else 0


static func _ta_scope(r: Dictionary) -> int:
	var m: Array = r.get("x7d5", [0, 0, 0, 0])
	return int(m[1]) if m.size() > 1 else 0


static func _ta_cure(r: Dictionary) -> bool:
	return int(r.get("flags", 0)) & 0x40 != 0 and _ta_side(r) == 1


static func _ta_revive(r: Dictionary) -> bool:
	return _ta_cure(r) and FormulaSwd4._status_mask(r) & 0x10 != 0


## 消耗折算成一个数 (挑「差不多」里最省的): 灵 + 体 + 绝技点 ×10 + 道具 (按价钱 /10)
static func _ta_cost(o: Dictionary) -> int:
	var r: Dictionary = o.rec
	if int(o.cmd) == 4:
		return 50 + int(r.get("price", 0)) / 10
	var c: Array = r.get("x7d4", [0, 0, 0])
	var v := int(c[1]) + int(c[2]) + int(r.get("x7d4_3", 0)) * 10
	if int(r.get("sub", 0)) == SUB_JIGUAN:   # 机关另耗金属 / 木材 / 煤炭 / 金钱 (x834)
		for x in r.get("x834", []):
			v += int(x)
	return v


## 我方目标池 (同 _targets_for: 倒下的也算, +0x1898 的不算)
func _ta_party() -> Array:
	return units.filter(func(x): return x and x.party and x.actor and not x.absent and not x.sw_frozen)


## 记录 r 由 u 施放时的我方目标: 全体 → 全部; 只能自己 → [u]; 单体 → cand 里的
func _ta_party_targets(u: BattleUnit, r: Dictionary, cand: Array) -> Array:
	var sc := _ta_scope(r)
	if sc == 1:
		return _ta_party()
	if sc == 2:
		return [u] if cand.has(u) else []
	return cand


func _ta_heal_amt(r: Dictionary, k: String, mx: int, first: bool) -> int:
	var v := FormulaSwd4.s16(int(r.get(k, 0)))
	if v > 10000:   # 0x4598fc: 第一个目标按上限百分比, 记录被就地减 10000, 之后的目标当平值
		return (v - 10000) * mx / 100 if first else v - 10000
	return maxi(v, 0)


## 回复类选项对 ts 的有效回复量 (不超过缺口; f7 无效的目标不算)
func _ta_heal_eff(r: Dictionary, ts: Array) -> int:
	var tot := 0
	var first := true
	for t in ts:
		if t.dead or FormulaSwd4.f7_invalid(r, t, _tgt_ctx(t)):
			first = false
			continue
		tot += mini(_ta_heal_amt(r, "fx_hp", t.hp_max, first), t.hp_max - t.hp)
		first = false
	return tot


## 期望伤害 (公式取随机数中点 × 命中率 / 100, 封顶 9999, 不超过目标现有生命)
func _ta_dmg(u: BattleUnit, t: BattleUnit, r: Dictionary, cmd: int) -> float:
	if t.dead or FormulaSwd4.f7_invalid(r, t, {}) or t.sw_x460ea0 & 1 or t.sw_flags & 0x1000000:
		return 0.0
	var old: Callable = FormulaSwd4.rng
	FormulaSwd4.rng = func(n: int) -> int: return n / 2
	var d := 0
	var p := 100.0
	var v := FormulaSwd4.s16(int(r.get("fx_hp", 0)))
	if cmd == CMD_ATTACK:
		d = FormulaSwd4.party_normal(u, t)
		p = FormulaSwd4.hit_chance("party_normal", u, t)
	elif cmd == CMD_ATTACK13:
		d = FormulaSwd4.party_cmd_d(u, t, r)
		p = FormulaSwd4.hit_chance("party_cmd_d", u, t)
	elif v < 0 and not (int(r.get("flags", 0)) & 0x40):   # 0x459a4d: 现值百分比, 独立命中
		d = 0 if int(t.rec.get("sub", 0)) == 130 else (v + 10000) * t.hp / 100
		p = FormulaSwd4.pct_hp_hit_chance(u.level, t.level, _ta_scope(r))
	elif FormulaSwd4._pow(r) == 0:
		d = 0
	elif cmd == 2 or cmd == 4:
		d = FormulaSwd4.party_magic(u, t, r)
		p = FormulaSwd4.hit_chance("party_magic", u, t)
	elif cmd == 3 or cmd == 9:
		d = FormulaSwd4.party_skill(u, t, r)
		p = FormulaSwd4.hit_chance("party_skill", u, t)
	elif cmd == 6:
		d = FormulaSwd4.party_cmd6(u, t, r)
	FormulaSwd4.rng = old
	return float(mini(mini(d, 9999), t.hp)) * p / 100.0


## 攻击选项的 [期望伤害, 目标]: 全体 → 所有活着的敌人; 单体 → 打得死的里生命最多的, 都打不死就打生命最少的
func _ta_attack_eval(u: BattleUnit, r: Dictionary, cmd: int, all: bool) -> Array:
	var foes := alive(false)
	if foes.is_empty():
		return [0.0, []]
	if all:
		var s := 0.0
		for t in foes:
			s += _ta_dmg(u, t, r, cmd)
		return [s, foes]
	var best: BattleUnit = null
	var bd := -1.0
	var bkill := false
	for t in foes:
		var d := _ta_dmg(u, t, r, cmd)
		if d <= 0.0:
			continue
		var kill := d >= float(t.hp)
		var better := false
		if best == null:
			better = true
		elif kill != bkill:
			better = kill
		elif kill:
			better = t.hp > best.hp
		else:
			better = d > bd * 1.2 or (d >= bd * 0.8 and t.hp < best.hp)
		if better:
			best = t
			bd = d
			bkill = kill
	return [maxf(bd, 0.0), [best] if best else []]


## 自己的回复 / 复活招 (不是道具) 要留的灵 / 体: 各取最贵那招, 不超过上限的 30%
func _ta_reserve(u: BattleUnit, opts_all: Array) -> Array:
	var mp := 0
	var sp := 0
	for o in opts_all:
		var r: Dictionary = o.rec
		if int(o.cmd) == 4 or not _ta_cure(r) or (int(r.get("fx_hp", 0)) <= 0 and not _ta_revive(r)):
			continue
		var c: Array = r.get("x7d4", [0, 0, 0])
		mp = maxi(mp, int(c[2]))
		sp = maxi(sp, int(c[1]))
	return [mini(mp, u.mp_max * 30 / 100), mini(sp, u.sp_max * 30 / 100)]


func _ta_keeps_reserve(u: BattleUnit, r: Dictionary, res: Array) -> bool:
	var c: Array = r.get("x7d4", [0, 0, 0])
	if int(c[2]) > 0 and u.mp - int(c[2]) < int(res[0]):
		return false
	if int(c[1]) > 0 and u.sp - int(c[1]) < int(res[1]):
		return false
	return true


func _ta_log(u: BattleUnit, what: String, o: Variant, ts: Array, v: float) -> void:
	if OS.get_cmdline_user_args().has("--trace-events"):
		var nm: String = str((o as Dictionary).rec.get("name", "")) if o is Dictionary else "普攻"
		print("TEST_AUTO %s %s %s → %s 值=%d 生命=%d/%d 灵=%d 体=%d 敌=%s" % [u.name, what, nm, str(ts.map(func(x): return x.name)), int(v),
			u.hp, u.hp_max, u.mp, u.sp, str(alive(false).map(func(e): return "%d/%d" % [e.hp, e.hp_max]))])


func _ta_run(u: BattleUnit, o: Dictionary, ts: Array) -> bool:
	if ts.is_empty():
		return false
	await _exec4(u, int(o.cmd), (o.rec as Dictionary).duplicate(), ts)
	return true


## 返回 true = 已行动; false = 没挑出来 (调用方照旧普攻)
func _test_auto4(u: BattleUnit) -> bool:
	if u.dead or alive(false).is_empty():
		return false
	var opts := _ta_options(u)
	var ok_opts: Array = opts.filter(func(o): return bool(FormulaSwd4.talisman_check(o.rec, altar).ok))
	var party := _ta_party()
	var members: Array = party.filter(func(x): return not x.guest)
	# 1. 复活
	var downs: Array = members.filter(func(x): return x.dead)
	if downs.size():
		var bo: Variant = null
		var bts: Array = []
		var bs := -1.0
		for o in ok_opts:
			var r: Dictionary = o.rec
			if not _ta_revive(r):
				continue
			var cand: Array = downs.filter(func(x): return not FormulaSwd4.f7_invalid(r, x, _tgt_ctx(x)))
			var ts := _ta_party_targets(u, r, cand)
			var n: int = ts.filter(func(x): return x.dead and cand.has(x)).size()
			if n == 0:
				continue
			if _ta_scope(r) != 1:
				ts = [cand[0]]
			var s := n * 100000.0 + float(mini(_ta_heal_amt(r, "fx_hp", ts[0].hp_max, true), ts[0].hp_max)) - _ta_cost(o) * 0.5
			if s > bs:
				bs = s
				bo = o
				bts = ts
		if bo != null:
			_ta_log(u, "复活", bo, bts, bs)
			return await _ta_run(u, bo, bts)
	# 2. 回复
	var living: Array = members.filter(func(x): return not x.dead)
	var low: Array = living.filter(func(x): return x.hp * 100 < x.hp_max * TA_HEAL_PCT)
	if low.size():
		var many := living.filter(func(x): return x.hp * 100 < x.hp_max * TA_GROUP_PCT).size() >= 2
		var bo: Variant = null
		var bts: Array = []
		var bs := 0.0
		for o in ok_opts:
			var r: Dictionary = o.rec
			if not _ta_cure(r) or int(r.get("fx_hp", 0)) <= 0:
				continue
			var cand: Array = low.filter(func(x): return not FormulaSwd4.f7_invalid(r, x, _tgt_ctx(x)))
			cand.sort_custom(func(a, b): return a.hp * 1000 / maxi(a.hp_max, 1) < b.hp * 1000 / maxi(b.hp_max, 1))
			var ts := _ta_party_targets(u, r, cand)
			if ts.is_empty():
				continue
			if _ta_scope(r) == 0:
				ts = [ts[0]]
			var s := float(_ta_heal_eff(r, ts))
			if _ta_scope(r) == 1 and many:
				s *= 1.5
			if _ta_revive(r):
				s *= 0.2   # 复活招 / 道具留着复活用 (九命猫脑浆这类全体复活 + 全满的只在没别的可用时当回复)
			if int(o.cmd) == 4:
				s *= 0.9
			s -= _ta_cost(o) * 0.2
			if s > bs:
				bs = s
				bo = o
				bts = ts
		if bo != null:
			_ta_log(u, "回复", bo, bts, bs)
			return await _ta_run(u, bo, bts)
	# 2b. 解除中毒 / 麻痹 / 昏睡 (状态 1 / 2 / 4; 记录 flags & 0x40 且状态掩码含这些位, 0x45e400 解除分支)
	var sick: Array = living.filter(func(x): return x.sw_has(ST_POISON) or x.sw_has(ST_PARALYZE) or x.sw_has(ST_SLEEP))
	if sick.size():
		var bo: Variant = null
		var bts: Array = []
		var bs := 0.0
		for o in ok_opts:
			var r: Dictionary = o.rec
			var mk := FormulaSwd4._status_mask(r) & 7
			if not _ta_cure(r) or mk == 0 or _ta_revive(r):
				continue
			var cand: Array = sick.filter(func(x): return not FormulaSwd4.f7_invalid(r, x, _tgt_ctx(x)) and (x.sw_has(mk & 1) or x.sw_has(mk & 2) or x.sw_has(mk & 4)))
			var ts := _ta_party_targets(u, r, cand)
			if ts.is_empty():
				continue
			if _ta_scope(r) == 0:
				ts = [ts[0]]
			var n := 0
			for t in ts:
				for b in [1, 2, 4]:
					if mk & b and t.sw_has(b):
						n += 2 if b != 1 else 1   # 麻痹 / 昏睡 停行动值, 比中毒急
			var sc := float(n) * 100.0 - _ta_cost(o) * 0.2 - (10.0 if int(o.cmd) == 4 else 0.0)
			if sc > bs:
				bs = sc
				bo = o
				bts = ts
		if bo != null:
			_ta_log(u, "解状态", bo, bts, bs)
			return await _ta_run(u, bo, bts)
	# 3. 自己的灵 / 体太低: 吃回复道具 (只对自己)
	for k in ["fx_mp", "fx_sp"]:
		var cur: int = u.mp if k == "fx_mp" else u.sp
		var mx: int = u.mp_max if k == "fx_mp" else u.sp_max
		if mx <= 0 or cur * 100 >= mx * TA_RES_PCT:
			continue
		var needs := opts.any(func(o): return int(o.cmd) != 4 and int((o.rec.get("x7d4", [0, 0, 0]) as Array)[2 if k == "fx_mp" else 1]) > 0) \
			or _skill_nodes(u).any(func(r): return int((r.get("x7d4", [0, 0, 0]) as Array)[2 if k == "fx_mp" else 1]) > 0)
		if not needs:
			continue
		var bo: Variant = null
		var bs := 0
		for o in ok_opts:
			var r: Dictionary = o.rec
			if int(o.cmd) != 4 or not _ta_cure(r) or int(r.get(k, 0)) <= 0 or _ta_revive(r):
				continue
			if FormulaSwd4.f7_invalid(r, u, _tgt_ctx(u)):
				continue
			var s := mini(_ta_heal_amt(r, k, mx, true), mx - cur)
			if s > bs:
				bs = s
				bo = o
		if bo != null:
			var ts: Array = _ta_party() if _ta_scope(bo.rec) == 1 else [u]
			_ta_log(u, "回灵体", bo, ts, bs)
			return await _ta_run(u, bo, ts)
	# 4. 攻击
	var res := _ta_reserve(u, opts)
	var main_cmd := int((_ring_main[clampi(u.slot, 0, 2)] as Array)[0])
	var arec := _attack_rec(u, main_cmd)
	var wr: Dictionary = u.weapon if u.party and not u.guest else u.rec
	var na := _ta_attack_eval(u, arec, main_cmd, int((wr.get("x7d5", [0, 0, 0, 0]) as Array)[1]) == 1)
	var cands: Array = [{"o": null, "v": float(na[0]), "ts": na[1], "cost": 0}]
	var gated: Array = []
	for o in opts:
		var r: Dictionary = o.rec
		if _ta_side(r) == 1 or int(r.get("flags", 0)) & 1:
			continue
		if FormulaSwd4._pow(r) == 0 and FormulaSwd4.s16(int(r.get("fx_hp", 0))) >= 0:
			continue
		if int(o.cmd) != 4 and not _ta_keeps_reserve(u, r, res):
			continue
		var ev := _ta_attack_eval(u, r, int(o.cmd), _ta_scope(r) == 1)
		if float(ev[0]) <= 0.0 or (ev[1] as Array).is_empty():
			continue
		if int(o.cmd) == 4 and float(ev[0]) < float(na[0]) * 2.0:
			continue   # 攻击道具只在明显强过普攻时用
		if FormulaSwd4.talisman_check(r, altar).ok:
			cands.append({"o": o, "v": float(ev[0]), "ts": ev[1], "cost": _ta_cost(o)})
		else:
			gated.append({"o": o, "v": float(ev[0])})
	# 4b. 祭符: 放完 (模拟 talisman_place, 我方 side 1) 能施展某个法术 → 价值按那招期望伤害的 0.6
	for g in gated:
		for o in ok_opts:
			var p: Dictionary = o.rec
			if not (int(p.get("flags", 0)) & 1):
				continue
			var sim: Dictionary = altar.duplicate(true)
			FormulaSwd4.talisman_place(sim, 1, int((p.get("talisman", [0, 0]) as Array)[0]), int((p.get("talisman", [0, 0]) as Array)[1]))
			altar_settle(sim)   # 同 apply_settle → _talisman_settle
			if not FormulaSwd4.talisman_check(g.o.rec, sim).ok:
				continue
			var cp := _ta_cost(o) + _ta_cost(g.o)
			cands.append({"o": o, "v": float(g.v) * 0.6, "ts": _ta_party_targets(u, p, [u]), "cost": cp, "place": true})
	if OS.get_cmdline_user_args().has("--trace-ta"):
		print("TA_CANDS %s %s gated=%s opts=%s" % [u.name, str(cands.map(func(c): return [str(c.o.rec.name) if c.o else "普攻", int(c.v), int(c.cost)])),
			str(gated.map(func(g): return [str(g.o.rec.name), int(g.v)])), str(opts.map(func(o): return str(o.rec.name)))])
	var top := 0.0
	for c in cands:
		top = maxf(top, float(c.v))
	var pick: Dictionary = cands[0]
	for c in cands:
		if float(c.v) >= top * 0.9 and (float(pick.v) < top * 0.9 or int(c.cost) < int(pick.cost)):
			pick = c
	if pick.o == null:
		var ts0: Array = pick.ts
		if ts0.is_empty():
			return false
		_ta_log(u, "攻击", null, ts0, float(pick.v))
		await _attack4(u, ts0, main_cmd)
		return true
	_ta_log(u, "放祭符" if pick.get("place", false) else "攻击", pick.o, pick.ts, float(pick.v))
	return await _ta_run(u, pick.o, pick.ts)


## 0x1a 炮击 / 0x1b 特殊 (缺省分支 0x4752d0 选敌人, 全体与否看武器记录 → 单体; 确认 0x475a11 / 0x475aec): R = 机关屋记录 skills[0] / [1]
## (501: 5391 / 5392, 502: 5394 / 5395); 0x45c190 不够 → 音效 0x135「体力值不足，无法使用!!」(0x515244); 够 → 指令改 9 (显示招式名、扣消耗、跑 ATK)。
## 0x1c 修复 (0x4749a6): R = skills[2] (5393 / 5396), 不够 → 0x135「消耗点数不足，无法使用!!」; 够 → 指令 9, 目标 = 自己, 不经过选目标。
## 法宝能力公共入口 (§0) 先读 w[0xa340c0] (子环 B 残留) 的记录做消耗检查 —— 那份记录的内容未确认, 按「检查通过」处理
func _house_cmd(u: BattleUnit, c: int) -> bool:
	var hr := obj(502 if State.test_flag(7) else 501)
	var sk: Array = hr.get("skills", [0, 0, 0])
	if c == 0x1c:
		var r := obj(int(sk[2]) if sk.size() > 2 else 0).duplicate()
		if r.is_empty() or not _can_pay4(u, r):
			Game.play_sound(0x135)
			_message("消耗点数不足，无法使用!!", 40.0)
			return false
		await _exec4(u, 9, r, [u])
		return true
	var ts: Array = await _default_targets(u, c)
	if ts.is_empty():
		return false
	var k := 0 if c == 0x1a else 1
	var r2 := obj(int(sk[k]) if sk.size() > k else 0).duplicate()
	if r2.is_empty() or not _can_pay4(u, r2):
		Game.play_sound(0x135)
		_message("体力值不足，无法使用!!", 40.0)
		return false
	await _exec4(u, 9, r2, ts)
	return true


## 法宝能力 (指令 15..49, 0x4743ff..0x4745bb, 规格 scratchpad/tG/specA.md / specB.md): 读子环 B 所选法宝的物品记录, 覆盖 +0x58 消耗
## (FABAO_COST), 0x45c190 不够 → 0x135 +「消耗点数不足，无法使用!!」留在指令环; 双重 (0x17) 先另判 char+0x4cc ≥ 100 / 法宝等级。
## 视破 / 聚劲 / 龙爪 / 完璧 / 六合 / 绝手 / 乾坤 / 隐身 / 群攻 都不跑 ATK 招式、不进 0x458d60 (群攻除外: 普攻公式), 由执行器 0x4656b0 演出。
## 炮击 / 特殊 / 修复 (0x1a–0x1c) 只在 FIGTALK 0x35 机关屋模式的主环里出现, 由 _do_cmd → _house_cmd 处理 (不走这里)。
func _fabao(u: BattleUnit, c: int, ring_k: int) -> bool:
	var eq: Array = State.equip.get(u.member, [])
	var it := int(eq[ring_k + 2]) if eq.size() > ring_k + 2 else 0
	var r := obj(it).duplicate()
	if r.is_empty():
		return false
	if c == 0x17:   # 0x474419: char+0x4cc ≥ 100 / 0x461310(0x17) (等级 0 原版除零, 这里当不够)
		var lv17 := _fabao_lv(u, 0x17)
		if lv17 <= 0 or _x4cc(u) < 100 / lv17:
			Game.play_sound(0x135)
			_message("消耗点数不足，无法使用!!", 40.0)
			return false
	if FABAO_COST.has(c):
		r["x7d4_3"] = int(FABAO_COST[c])
	if not _can_pay4(u, r):
		Game.play_sound(0x135)
		_message("消耗点数不足，无法使用!!", 40.0)
		return false
	r["_cmd"] = c
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("FABAO %s cmd=%d %s lv=%d" % [u.name, c, str(r.get("name", "")), _fabao_lv(u, c, false)])
	match c:
		0x0f, 0x11, 0x14:   # 缺省分支 0x4752d0 选敌人 (0x11 强制单体)
			var ts: Array = await _default_targets(u, c)
			if ts.is_empty():
				return false
			_set_action(u, c)
			_pay4(u, r)
			match c:
				0x0f:
					await _fb_spy(u, ts[0], it)
				0x11:
					await _fb_steal(u, ts[0])
				0x14:
					await _fb_dispel(u, ts)
			return true
		0x10:   # 0x474cc1: 自身; 0x451ab0(0x10) → 0x4613a0 先算加值, 再置 0x20, 扣消耗
			_set_action(u, c)
			u.sw_flags |= 0x20
			_pay4(u, r)
			await _fb_cast(u, true)
			if hud.has_method("pop_img"):
				hud.pop_img(u, 9142, 0, 0)   # 0x457dc0(0x23b6, 0, 0) 攻↑
			await _fb_cast_end(u)
			return true
		0x12:   # 0x474f47: 自身, 开关 0x100
			_set_action(u, c)
			_pay4(u, r)
			await _fb_cast(u, true)
			if u.sw_flags & 0x100:
				_message("解除完璧功能!!", 40.0)
				u.sw_flags &= ~0x100
			else:
				_message("启动完璧功能!!", 40.0)
				u.sw_flags |= 0x100
			await _fb_cast_end(u)
			return true
		0x13, 0x15:
			return await _fb_menu(u, c, it, r)
		0x16:   # 0x474ea8: 自身; 0x4613a0(0x16) 先置 0x80 并取等级; 扣 50; 事件帧再 0x45c810(0x80): +0x18b0 = 3
			_set_action(u, c)
			_pay4(u, r)
			await _fb_cast(u, true)
			_message("启动隐身功能!!", 40.0)
			u.sw_flags |= 0x80
			u.stealth_turns = 3
			await _fb_cast_end(u)
			return true
		0x17:
			return await _fb_double(u)
		0x18:   # 0x474d7b: FIGTALK 0x33 的 [0x969434] (no_escape) → 「无法脱离战斗!!」
			if no_escape:
				Game.play_sound(0x135)
				_message("无法脱离战斗!!", 40.0)
				return false
			_pay4(u, r)
			var lv18 := _fabao_lv(u, 0x18)
			# [0x969430] = 1 必定成功; [0x969298] (本场待加金钱) = 5 × (1 − 等级) —— 覆盖, 不是加
			rewards.money = 5 * (1 - lv18)
			Sw4Artifact.count(4, 1)   # 逃跑成功 0x465ec2
			await get_tree().create_timer(0.8).timeout
			_finish("escape")
			return true
		0x19:   # 0x474e8f: 强制全体 → 全部活着的敌人; 0x451ab0(0x19) 取等级 (charge); 普攻动作 0x19 + 每个目标 y+80 放特效 6056, 普攻公式结算
			var foes := alive(false)
			if foes.is_empty():
				return false
			_set_action(u, c)
			_pay4(u, r)
			r["x3e9"] = 0   # 0x45b340: 群攻时击退值 (记录 +0x28) 清 0
			await _fb_group(u, foes, r)
			return true
	Game.play_sound(0x135)   # 子环 B 里不会出现 0x1a–0x1c (只在机关屋主环, 见 _house_cmd)
	return false


## 0x461310(指令): 两件法宝 (装备第 4 / 5 格) 里 x41a == 指令的那件, 有成长节点 → unit+0x17bc = 节点等级; 没有就不改 (保留旧值)。返回 +0x17bc
func _fabao_lv(u: BattleUnit, c: int, write := true) -> int:
	var eq: Array = State.equip.get(u.member, []) if u.party and not u.guest and not u.sw_x1880 else []
	for k in [4, 5]:
		var id := int(eq[k]) if eq.size() > k else 0
		if id and int(obj(id).get("x41a", 0)) == c:
			var n := Sw4Artifact.find(id)
			if not n.is_empty():
				if write:
					u.sw_fabao_lv = int(n.lv)
				return int(n.lv)
			break
	return u.sw_fabao_lv


## 0x451ab0(指令) 里法宝相关部分: 0x4613a0(指令) —— 0x10 聚劲 (0x20 未置时) +0x181c = 等级 × 攻 / 2, +0x181e = 等级 × 防 / 10, 防 −= +0x181e;
## 0x11 / 0x12 / 0x14 / 0x16 / 0x19 只取等级; 其它不动 (+0x1880 == 1 时整个跳过: 机关屋单位, FIGTALK 0x35 0x47f32d 置)
func _set_action(u: BattleUnit, c: int) -> void:
	_act_on(u)
	if u.sw_x1880:   # 0x4613a0: +0x1880 == 1 整个跳过
		return
	match c:
		0x10:
			if u.sw_flags & 0x20:
				return
			var lv := _fabao_lv(u, 0x10)
			u.sw_atk_bonus = lv * u.stat("atk") / 2   # cdq / sar: 向零取整
			u.sw_def_down = lv * u.stat("def") / 10
			u.base["def"] = int(u.base.get("def", 0)) - u.sw_def_down
		0x11, 0x12, 0x14, 0x16, 0x19:
			_fabao_lv(u, c)


## 0x461580: 聚劲还原 —— 0x20 在就清掉, 防 += +0x181e, +0x181c = +0x181e = 0 (我方物理技能 / cmd 6 / 普攻伤害之后、我方队员倒下 0x4569dd)
func _juji_restore(u: BattleUnit) -> void:
	if not (u.sw_flags & 0x20):
		return
	u.sw_flags &= ~0x20
	u.base["def"] = int(u.base.get("def", 0)) + u.sw_def_down
	u.sw_atk_bonus = 0
	u.sw_def_down = 0


## 施法动作 0x1a (0x4558c0 放特效 0x1971 在施放者位置 / 0x4554e0 不放); 关键帧 = 动作事件位 (unit+0x94) —— 我们没有导出动作事件,
## 用「动作播完」代替 (未确认)。特效 0x1971 = ACT 6513 (未核对动作号, 用 6513_0, 没导出就不画)
const CAST_POSE := 0x1a
const FX_CAST := "6513_0"


func _fb_cast(u: BattleUnit, fx: bool) -> void:
	if u.actor == null:
		return
	if u.actor.has_pose(CAST_POSE):
		u.actor.play(CAST_POSE)
	if fx:
		_fx_at(FX_CAST, u.pos(), u.actor.facing)
	var guard := 0
	while u.actor.has_pose(CAST_POSE) and not u.actor.anim_reached(0) and guard < 300:
		guard += 1
		await get_tree().process_frame


## 0x451db0: 回待机
func _fb_cast_end(u: BattleUnit) -> void:
	await get_tree().create_timer(0.3).timeout
	if u.actor and u.actor.has_pose(SW_IDLE):
		u.actor.play(SW_IDLE)


## 0x0f 视破: 确认时 0x460d10 判成败 (法宝等级 lv, 无节点 1; L = 施放者等级, T = 目标等级):
## lv 1: L − T > 5; lv 2: 0 ≤ L − T ≤ 5; lv ≥ 3: T − L ≤ (lv − 3) × 5 + 5。关键帧打开情报面板 (失败时值全「??????」), 按键关闭后结束
func _fb_spy(u: BattleUnit, t: BattleUnit, item: int) -> void:
	var n := Sw4Artifact.find(item)
	var lv := int(n.lv) if not n.is_empty() else 1
	var d := u.level - t.level
	var ok := false
	if lv == 1:
		ok = d > 5
	elif lv == 2:
		ok = d >= 0 and d <= 5
	else:
		ok = -d <= (lv - 3) * 5 + 5
	await _fb_cast(u, true)
	if "spy" in hud:
		hud.spy_values = ok
		hud.spy = t
		# 0x471e30: Enter / 空格 / 左右键 / 0x82 / 0x83 / Esc 关面板 ([0x969c0c] = 0)
		if auto_pick():
			await get_tree().create_timer(1.5).timeout
		else:
			await _wait_any_key()
		hud.spy = null
		hud.spy_values = true
	await _fb_cast_end(u)


func _wait_any_key() -> void:
	await get_tree().process_frame
	while true:
		await get_tree().process_frame
		if Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("ui_cancel") \
				or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			return


## 0x11 龙爪 0x461610: 目标 steal_id (unit+0xe34) 为 0 → 0xd1「这只怪物身上已无物品!!」; rand(100) > 等级 × 5 + 50 → 0xd1「偷窃失败!!」;
## 成功 → 目标可偷清 0、音效 0xd2「成功偷取到<物品>!!」, 0x47dc40 进背包并记进本场战利品
func _fb_steal(u: BattleUnit, t: BattleUnit) -> void:
	await _fb_cast(u, false)
	if t.sw_steal < 0:
		t.sw_steal = int(t.rec.get("steal_id", 0))
	var item := t.sw_steal
	if item == 0:
		Game.play_sound(0xd1)
		_message("这只怪物身上已无物品!!", 40.0)
	elif FormulaSwd4.rnd(100) > u.sw_fabao_lv * 5 + 50:
		Game.play_sound(0xd1)
		_message("偷窃失败!!", 40.0)
	else:
		t.sw_steal = 0
		Game.play_sound(0xd2)
		_message("成功偷取到%s!!" % str(obj(item).get("name", "")), 40.0)
		State.give_item(item, 1)
		_stolen.append(item)
	await _fb_cast_end(u)


var _stolen: Array = []   # 本场偷到的物品 (0x47dc40 记进战利品表 0xa32a04)


## 0x14 绝手 0x461760: 每个目标头上放 0x177e; 只对 [0x9692b8] (第一个目标) 判: rand(100) > (等级 / 2) × 20 → 0xd1「消除法术失败!!」;
## 否则 0x45f980(0, 0) 清掉全部节点 (状态 + 增减益, 量减回), 0xd2「成功消除目标身上的法术效果!!」。不清 unit+0x17a4 位
func _fb_dispel(u: BattleUnit, ts: Array) -> void:
	await _fb_cast(u, false)
	for t in ts:
		if t.actor:
			_fx_at("6014_0", t.pos(), t.actor.facing)   # 0x177e = ACT 6014 (动作号未核对)
	var t0: BattleUnit = ts[0]
	if FormulaSwd4.rnd(100) > (u.sw_fabao_lv / 2) * 20:
		Game.play_sound(0xd1)
		_message("消除法术失败!!", 40.0)
	else:
		t0.sw_nodes.clear()
		t0.sw_buffs.clear()
		Game.play_sound(0xd2)
		_message("成功消除目标身上的法术效果!!", 40.0)
	await _fb_cast_end(u)


## 0x13 六合 / 0x15 乾坤: 选项数按法宝等级 (1–2 → 1 … 9–10 → 5; 没节点沿用上次); 行 (功能, 消耗):
## 0 单人 30% 30 / 1 全体 30% 50 / 2 单人 70% 30 / 3 全体 70% 50 / 4 单人 100% 30; 乾坤另有 水 / 火 页签 [0xa32704] (不重置)。
## 选我方单体 (光标从自己) / 全体 (奇数行); 确认: 扣所选行消耗, 对每个没倒下的目标:
##   六合 0x45c810(0x200): +0x17a4 |= 0x200, +0x18b1 = 2 回合, +0x18b3 = 30 / 70 / 100;
##   乾坤 0x45c810(0x400) (+0x18b2 = 4, 纯记录) + 临时记录走增减益 0x45c9e0 挂抗性节点 (属性 = 页签, 值 = 百分比, 4 回合)。
## 菜单画法 (0x47cf40 / 0x47d1d0) 用通用清单代替 (坐标未照原版)
const FB_OPT := [["单人防御30%", 30, 30], ["全体防御30%", 50, 30], ["单人防御70%", 30, 70], ["全体防御70%", 50, 70], ["单人防御100%", 30, 100]]
const FB_OPT_QK := ["单人抗性改变30%", "全体抗性改变30%", "单人抗性改变70%", "全体抗性改变70%", "单人抗性改变100%"]
static var fb_opts := 1      # [0xa32700]
static var qk_elem := 0      # [0xa32704] 水 0 / 火 1


func _fb_menu(u: BattleUnit, c: int, item: int, r: Dictionary) -> bool:
	var n := Sw4Artifact.find(item)
	if not n.is_empty():
		fb_opts = clampi((int(n.lv) + 1) / 2, 1, 5)
	var pages: Array = []
	for pg in (2 if c == 0x15 else 1):
		var es: Array = []
		for i in fb_opts:
			var rr := r.duplicate()
			rr["x7d4_3"] = int(FB_OPT[i][1])
			es.append({"id": i, "name": str(FB_OPT_QK[i] if c == 0x15 else FB_OPT[i][0]), "right": str(int(FB_OPT[i][1])),
				"ok": true, "affordable": _can_pay4(u, rr), "desc": ""})
		pages.append(es)
	var opt: Variant
	if _scripted or auto_pick():
		opt = 0 if _x4cc(u) >= 30 else null
	else:
		opt = await hud.list("水 / 火" if c == 0x15 else "功能  消费", pages, 2 if c == 0x15 else -1, qk_elem if c == 0x15 else 0)
		if c == 0x15 and "list_page" in hud:
			qk_elem = int(hud.list_page)
	if opt == null:
		return false
	var k := int(opt)
	var rr2 := r.duplicate()
	rr2["x7d4_3"] = int(FB_OPT[k][1])
	var all := k % 2 == 1
	var ts: Array
	var pool: Array = units.filter(func(x): return x and x.party and x.actor and not x.absent)
	if all:
		ts = pool
	else:
		pool.erase(u)
		pool.push_front(u)
		ts = await _pick_target(u, pool)
	if ts.is_empty():
		return false
	_act_on(u)
	_pay4(u, rr2)
	var pct := int(FB_OPT[k][2])
	for t in ts:
		if t.dead:
			continue
		if c == 0x13:
			t.sw_flags |= 0x200
			t.liuhe_turns = 2
			t.liuhe_pct = pct
		else:
			t.sw_flags |= 0x400
			var tmp := {"name": "乾坤", "sub": 0x12f, "x7db": [pct if qk_elem == 0 else 0, pct if qk_elem == 1 else 0],
				"x7d5": [0, 0, 4, 0], "x4b0": [0, 100], "flags": 0}
			FormulaSwd4.apply_buffs(u, t, tmp, {"buffs": [], "text": ""})
	await _fb_cast(u, false)
	for t in ts:
		if t.actor:
			_fx_at(FX_CAST, t.pos(), t.actor.facing)
	_message("启动六合功能!!" if c == 0x13 else "启动改变抗性功能!!", 40.0)
	await _fb_cast_end(u)
	return true


## 0x19 群攻: 普攻动作 (0x455330, 动作 0x19); 事件帧 0x46b330(0x17a8, 0, 0x50, 0) 每个目标 y+80 放特效 6056, 再 0x4691a0 对全部目标按普攻结算
## (cmd 0x19: 攻 = (等级 × 5 + 50) × (攻 + 聚劲加值) / 100, formula 已有); 关键帧同上用动作播完代替
func _fb_group(u: BattleUnit, ts: Array, r: Dictionary) -> void:
	if u.actor and u.actor.has_pose(0x19):
		u.actor.play(0x19)
		var guard := 0
		while not u.actor.anim_reached(0) and guard < 300:
			guard += 1
			await get_tree().process_frame
	for t in ts:
		if t.actor:
			_fx_at("6056_0", t.pos() + Vector3(0, 80, 0), t.actor.facing)
	r["_normal"] = true
	for t in ts:
		apply_settle(u, t, r, 1, false)
	await _fb_cast_end(u)


## 0x17 双重 (0x4751e1): 封印 (状态 0x20) → 「现在无法使用!!」; 打开子环 A 第 0 项的清单 (槽 0 武术 3 / 槽 1 奇术 2 / 槽 2 机关 9), 连选两招
## (各自选目标); 第二次确认后 char+0x4cc −= 100 / 等级 (不封底), 先执行第一招, 收尾后立刻执行第二招 (不等行动值);
## 第二招: 敌人全倒了放弃; 单体目标已倒 → 改打第一个活着的敌人; 消耗不够 → 0x135 放弃; 祭符条件不过放弃
func _fb_double(u: BattleUnit) -> bool:
	if u.sw_has(ST_SEAL):
		Game.play_sound(0x135)
		_message("现在无法使用!!", 40.0)
		return false
	var c0 := int(RING_A[clampi(u.slot, 0, 2)][0])
	var kind: String = {2: "qishu", 3: "wushu", 9: "jiguan"}.get(c0, "wushu")
	var picks: Array = []
	while picks.size() < 2:
		var rr: Variant = await _pick_from_list(u, kind)
		if rr == null:
			return false
		var ts: Array = await _targets_for(u, rr)
		if ts.is_empty():
			if _scripted:
				return false
			continue
		picks.append([(rr as Dictionary).duplicate(), ts])
	var lv := maxi(_fabao_lv(u, 0x17), 1)
	_set_x4cc(u, _x4cc(u) - 100 / lv)
	await _exec4(u, c0, picks[0][0], picks[0][1])
	if alive(false).is_empty():
		return true
	var r2: Dictionary = picks[1][0]
	var ts2: Array = (picks[1][1] as Array).filter(func(x): return x.party or not x.dead)
	var single := int((r2.get("x7d5", [0, 0, 0, 0]) as Array)[1]) != 1
	if ts2.is_empty() and single and int((r2.get("x7d5", [0, 0, 0, 0]) as Array)[0]) != 1:
		ts2 = alive(false).slice(0, 1)
	if ts2.is_empty() or not _can_pay4(u, r2):
		Game.play_sound(0x135)
		return true
	if not FormulaSwd4.talisman_check(r2, altar).ok:
		return true
	await _exec4(u, c0, r2.duplicate(), ts2)
	return true


## ---------------- 收伏 (指令 7, 规格 scratchpad/tG/specC.md) ----------------

## 成功率 0x4562f0(施术者, 目标): r = rand(100); 子类 0xcd / 0x82 或物件号 0x474..0x48a → 失败; d = 施术者等级 − 目标等级:
## d > 10 成功; 6..10: 生命 ≤ 上限/2 成功, 否则 r ≤ 70; 1..5: ≤ /3 或 ≤ /2 成功, 否则 r ≤ 60;
## e = −d: 0..5 → /4 r≤70, /3 r≤60, /2 r≤50, 其它 r≤30; 6..10 → 40/30/20/15; 11..20 → ≤/3 时 r≤5; 21..30 → ≤/4 时 r≤5; 31..40 → ≤/4 时 r≤2; 其它 0
static func capture_ok(L: int, E: int, hp: int, mx: int, sub: int, oid: int) -> bool:
	var r := FormulaSwd4.rnd(100)
	if sub == 0xcd or sub == 0x82 or (oid >= 0x474 and oid <= 0x48a):
		return false
	var d := L - E
	if d > 10:
		return true
	if d >= 6:
		return hp <= mx / 2 or r <= 70
	if d >= 1:
		return hp <= mx / 3 or hp <= mx / 2 or r <= 60
	var e := E - L
	if e <= 5:
		return r <= (70 if hp <= mx / 4 else (60 if hp <= mx / 3 else (50 if hp <= mx / 2 else 30)))
	if e <= 10:
		return r <= (40 if hp <= mx / 4 else (30 if hp <= mx / 3 else (20 if hp <= mx / 2 else 15)))
	if e <= 20:
		return hp <= mx / 3 and r <= 5
	if e <= 30:
		return hp <= mx / 4 and r <= 5
	if e <= 40:
		return hp <= mx / 4 and r <= 2
	return false


## 收伏: 选敌人 (同普攻) → 确认时 0x4f2ea0 住屋空位, 没有 → 0x135「怪物居住空间不够，无法收化!!」留在选目标;
## 状态 7 首帧判定 (事件开的战 [0x969438] 强制失败); 成功当帧 0x466d20 给奖励 (不算击倒法宝计数);
## 演出: 施术者动作 0x21, 动作标记时施术者处放 ACT 6039 动作 1、粒子停; 成功 → 目标受 9999 (倒下), alpha 每帧 −2 淡出,
## 淡完后计数 > 20 帧: 音效 0x1fe (计数 1 时), 收进住屋 0x4f2f20, 0x471a50(2, 1, 0), 0x470600(物件, 1, 0, 0), 「收化成功!!」;
## 失败 → 30 帧后音效 0x1ff + 按等级差的提示, 目标不受伤。粒子 1000 见 _capture_fx
func _capture4(u: BattleUnit) -> bool:
	while true:
		var ts: Array = await _default_targets(u, 7)
		if ts.is_empty():
			return false
		if not Sw4Facility.has_room():
			Game.play_sound(0x135)
			_message("怪物居住空间不够，无法收化!!", 40.0)
			if _scripted or auto_pick():
				return false
			continue
		await _capture_run(u, ts[0])
		return true
	return false


## 0x455a70(目标): 粒子 1000「抓妖特效」, 系统建在目标 (x, y + 目标 +0x28 / [0x5124d4], z), 发射点改成施术者骨点 (U+0xb0 模型的点 U+0xb2, 0x430e90),
## 再置 +0xf3 = 1、+0xcc = 600、+0xd0 = 100 (粒子飞向系统中心的参数, FxEmitter 没有这一项, 未做) —— 这里放在施术者位置 (骨点未导出)
func _capture_fx(u: BattleUnit) -> FxEmitter:
	if u.actor == null:
		return null
	Fx.load_db()
	return Fx.spawn_particles(world_node(), 1000, to_world(u.pos()), cam3d())


## 创意工坊 (非原版): mod 怪物不能收化 —— 天书住屋 / 护驾 / 认识度都按原版怪物号查数据 (同苍之涛 Battle.capture_odds)
static func capture_mod_blocked(id: int) -> bool:
	return id >= Mods.MONSTER_BASE


func _capture_run(u: BattleUnit, t: BattleUnit) -> void:
	_act_on(u)
	var pfx: Array = [_capture_fx(u)]   # 确认时 A.0x455a70(目标) (句柄 A+0x17c4)
	var ok := capture_ok(u.level, t.level, t.hp, t.hp_max, int(t.rec.get("sub", 0)), t.id)
	if story:
		ok = false
	if capture_mod_blocked(t.id):
		ok = false
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("CAPTURE %s → %s ok=%s" % [u.name, t.name, ok])
	if ok:
		pfx.append(_capture_fx(u))   # 状态 7 首帧成功时再 0x455a70 一次
	if ok:   # 0x466d20 奖励 (同击倒, 不走 0x4695ce)
		var x5 := int(t.rec.get("kind", 0)) == 5
		rewards.exp += int(t.rec.get("exp", 0)) * (3 if x5 else 1)
		rewards.money += int(t.rec.get("money", 0)) * (2 if x5 else 1)
		for k in 3:
			res_gain[k] += int(t.rec.get("res%d" % k, 0))
	if u.actor and u.actor.has_pose(0x21):
		u.actor.play(0x21)
		var g := 0
		while not u.actor.anim_reached(0) and g < 300:   # 动作标记帧未导出: 用动作播完代替 (未确认)
			g += 1
			await get_tree().process_frame
	var fx: Node = null
	if u.actor:
		fx = _fx_at("6039_1", u.pos() + Vector3(0, -50, 0), u.actor.facing)
	for e in pfx:   # 标记帧: 粒子停发 (+0xfc = 0)
		if e and is_instance_valid(e):
			(e as FxEmitter).emitting = false
	if ok:
		t.hp = 0
		t.dead = true
		t.captured = true
		t.sw_nodes.clear()
		t.sw_buffs.clear()
		# U+0x189d = 2: alpha 每帧 −2 (255 → 1 约 127 帧)
		if t.actor:
			t.actor.fade_alpha(255, 0, 2)
			var g2 := 0
			while t.actor.fading() and g2 < 600:
				g2 += 1
				await get_tree().process_frame
			t.actor.visible = false
		Game.play_sound(0x1fe)
		await get_tree().create_timer(21.0 * TICK4).timeout
		var g3 := 0   # 计数 > 20 且粒子已结束 (0x4c9b90 == 0)
		while g3 < 300 and pfx.any(func(e): return e != null and is_instance_valid(e) and (e as FxEmitter).alive()):
			g3 += 1
			await get_tree().process_frame
		if is_instance_valid(fx):
			fx.queue_free()
		Sw4Facility.add_monster(t.id)
		Sw4Artifact.count(2, 1)
		Sw4Facility.seen_add(t.id)
		_message("收化成功!!", 40.0)
	else:
		await get_tree().create_timer(30.0 * TICK4).timeout
		if is_instance_valid(fx):
			fx.queue_free()
		Game.play_sound(0x1ff)
		var sub := int(t.rec.get("sub", 0))
		var txt := "收化失败!!"
		if sub == 0x82 or sub == 0xcd or (t.id >= 0x474 and t.id <= 0x48a):
			txt = "无法收化!!"
		else:
			var e := (t.level - u.level) & 0xffff
			if e >= 11 and e <= 20:
				txt = "捉妖失败，机率偏低!!"
			elif e >= 21 and e <= 30:
				txt = "捉妖失败，难以捕捉!!"
			elif e >= 31 and e <= 40:
				txt = "捉妖失败，极低机率!!"
		_message(txt, 40.0)
	if u.actor and u.actor.has_pose(SW_IDLE):
		u.actor.play(SW_IDLE)


## ---------------- 护驾 (指令 8, 规格 scratchpad/tG/specC.md §2) ----------------
## 护驾表 0xac0610 + 0x240k = State.sw4_gs[k] (鬼神阵合成记录, Sw4TsArray.recompute = 0x4e2910); 表项 +0x5c (= id) 是妖怪号, 0 = 没有 / 已召出。
## 本场已召出 [0x94db10 + 2k] = _gs_out[k]。
## 选择界面 (状态 8, 两项, 0x47c820 / BattleHudSwd4.guard_list): 表项 id == 0 → 0x135 留在界面 (id == 0 且本场召出过 → 画「召唤中」);
## 消耗 = 表项 (妖怪自己的 ObjData) x7d4 / x7d4_3 (0x45c190), 不够 → 0x135「体力不足,无法呼唤!!」留在界面;
## 够 (0x475efc) → 扣施术者消耗、表项拷到 [0x969024]、[0x94db10 + 2k] = 妖怪号、表项 +0x5c = 0 (State.sw4_gs[k].id = 0)。
## 召出 (状态 8 执行器 0x4659ec): 施法动作 0x1a (0x4554e0, 不放特效), 动作标记时建单位 (_summon_guard), 然后等 U(a0 − 1) 淡入完 →
## 对 U(a0 − 1) 0x45c740(1, 10) 淡出 (复用旧单位槽时 U(a0 − 1) 不是新护驾, 原版缺陷, 照做) → 回待机。
## 平时全透明, 行动时淡入 (步 20, 0x45bec0) / 回待机淡出 (步 10, 0x451db0)。阵亡 / ATK 0x4e 收回 / 战后写回见 _guard_died / recall_guards / _finish
const GUARD_POS := [Vector3(100, 80, -250), Vector3(-100, 80, -250)]   # 0x529958 (16 字节一项)
var _gs_out := [0, 0]


func _gs() -> Array:
	var gs: Array = State.get("sw4_gs") if State.get("sw4_gs") is Array else []
	while gs.size() < 2:
		gs.append({"id": 0})
	State.sw4_gs = gs
	return gs


## 选择界面一行 (0x47c820 画的字段): 名字、种族图标 (+0xac)、体力消耗 +0x54、HP +0x2c、等级 +0xae、攻防 +0x98 / +0x9a、仙攻仙防 +0xa0 / +0xa2、
## 速度 +0xde、前 3 个技能 +0xb2
func _guard_row(g: Dictionary) -> Dictionary:
	var id := int(g.get("id", 0))
	var o := obj(id)
	var c: Array = o.get("x7d4", [0, 0, 0])
	return {"name": str(o.get("name", g.get("name", ""))), "sub": int(o.get("sub", 0)), "level": int(g.get("level", o.get("level", 1))),
		"hp": int(g.get("hp", 0)), "atk": int(g.get("atk", 0)), "def": int(g.get("def", 0)), "matk": int(g.get("matk", 0)),
		"mdef": int(g.get("mdef", 0)), "spd": int(g.get("de", int(o.get("spd", 0)) & 0xff)), "skills": o.get("skills", []),
		"cost": {"sp": int(c[1]) if c.size() > 1 else 0}}


func _guard4(u: BattleUnit) -> bool:
	var gs := _gs()
	var k := -1
	var mr: Dictionary = {}
	while true:
		var rows: Array = []
		for i in 2:
			var g: Dictionary = gs[i]
			if int(g.get("id", 0)) != 0:
				rows.append({"rec": _guard_row(g)})
			elif int(_gs_out[i]) != 0:
				rows.append({"out": true})
			else:
				rows.append({})
		var got: Variant
		if _scripted or auto_pick():
			got = null
			for i in 2:
				if int(gs[i].get("id", 0)) != 0:
					got = i
					break
		elif hud.has_method("guard_list"):
			got = await hud.guard_list(rows)
		else:
			got = await hud.list("护驾", [rows.map(func(r): return {"id": rows.find(r), "name": str(r.get("rec", {}).get("name", "召唤中" if r.get("out", false) else "没有护驾")), "ok": true, "affordable": true, "desc": ""})], -1, 0)
		if got == null:
			return false
		k = int(got)
		var mid := int(gs[k].get("id", 0))
		if mid == 0:
			Game.play_sound(0x135)
			if _scripted or auto_pick():
				return false
			continue
		mr = obj(mid)
		if not _can_pay4(u, mr):
			Game.play_sound(0x135)
			_message("体力不足,无法呼唤!!", 40.0)
			if _scripted or auto_pick():
				return false
			continue
		break
	_act_on(u)
	_pay4(u, mr)
	var entry: Dictionary = (gs[k] as Dictionary).duplicate(true)   # → [0x969024]
	_gs_out[k] = int(entry.id)
	gs[k].id = 0
	await _fb_cast(u, false)   # 0x4554e0: 动作 0x1a, 任一动作标记 (未导出, 用动作播完代替) 时建单位
	_summon_guard(k, int(entry.id), entry)
	# c34 = 1: 等 U(a0 − 1) 淡入完 (0x45c7a0), 对它 0x45c740(1, 10)
	var last: BattleUnit = units[_a0 - 1] if _a0 >= 1 and _a0 <= 6 else null
	var g2 := 0
	while last and last.actor and is_instance_valid(last.actor) and last.actor.fading() and g2 < 600:
		g2 += 1
		await get_tree().process_frame
	if last and last.actor and is_instance_valid(last.actor):
		last.actor.fade_alpha(int(last.actor.alpha * 255.0), 0, 10)
	await _fb_cast_end(u)
	return true


## 建护驾单位 (0x4659ec 标记帧): 单位序号 = a0; 站位 = 0x529958 第 n 项, n = a4 (有剧情客串 [0x9693b6] ≠ 0 时 n − 1; 越界原版读到表外, 这里夹到 0..1);
## 复用: 序号 < a0 里第一个「+0x187c、非剧情客串、已倒下 (+0x1878)」的单位 → 用它的序号和当前位置, aa − 1 (≥ 0), 不加计数。
## 0x458860 复位 → +0x183a = 1、+0x187c = 1 → 0x450d70(表项): 等级 rec+0xae, 生命 = 上限 = +0x2c, 灵 +0x36, 体 +0x3a, 攻 / 防 / 命中 (+0x9c) /
## 仙攻 / 仙防 / 仙命中, 行动速度 = rec+0xde; 位置 0x4515d0; 粒子 1005 (替身特效) 于 (x, y + 80, z) (0x49b030); 朝向 180; 0x45c740(0, 5) 淡入;
## +0x1852 = k; 新单位: ATB 表加一项, a0 + 1、a4 + 1。(0x450d70 也给单位挂粒子 1001 跑步白烟 —— 所有单位都有, 我们的黑龙战斗一律没做)
func _summon_guard(k: int, mid: int, g: Dictionary) -> BattleUnit:
	var n := _a4 - (1 if _guest_idx != 0 else 0)
	var p: Vector3 = GUARD_POS[clampi(n, 0, 1)]
	var idx := _a0
	var reuse := false
	for i in mini(_a0, 6):
		var x: BattleUnit = units[i]
		if x and x.guest and x.sw_guard_k >= 0 and x.dead:
			idx = i
			p = x.pos()
			reuse = true
			_aa = maxi(_aa - 1, 0)
			break
	if idx < 0 or idx >= 6:
		return null
	var old: BattleUnit = units[idx]
	if old and old.actor and is_instance_valid(old.actor):
		old.actor.queue_free()
	var gu := _enemy_unit(mid, idx, p, 180.0)
	gu.party = true
	gu.guest = true
	gu.sw_guard_k = k
	gu.level = int(g.get("level", gu.level))
	gu.hp_max = maxi(int(g.get("hp", gu.hp_max)), 1)
	gu.hp = gu.hp_max
	gu.mp_max = int(g.get("mp", gu.mp_max))
	gu.mp = gu.mp_max
	gu.sp_max = int(g.get("sp", gu.sp_max))
	gu.sp = gu.sp_max
	gu.base = {"atk": int(g.get("atk", 0)), "def": int(g.get("def", 0)), "hit": int(g.get("spd", 0)), "matk": int(g.get("matk", 0)),
		"mdef": int(g.get("mdef", 0)), "mhit": int(g.get("mhit", 0)), "spd": int(g.get("de", int(obj(mid).get("spd", 0)) & 0xff))}
	gu.home = gu.actor.gpos   # 贴地后的位置 (0x46a893 → 0x4515d0 把贴地结果抄进原位 +0x1688)
	units[idx] = gu
	for a2 in OS.get_cmdline_user_args():
		if a2.begins_with("--b4-guardhp="):   # 测试: 召出的护驾生命改成这个值 (方便测阵亡)
			gu.hp = int(a2.substr(13))
	Fx.load_db()
	var em := Fx.spawn_particles(world_node(), 1005, to_world(p + Vector3(0, 80, 0)), cam3d())
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("FX1005 %s" % [em != null])
	if gu.actor:
		gu.actor.fade_alpha(0, 255, 5)
	if not reuse:
		_a0 += 1
		_a4 += 1
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("GUARD k=%d %s hp=%d base=%s idx=%d reuse=%s a0=%d a4=%d aa=%d" % [k, gu.name, gu.hp_max, str(gu.base), idx, reuse, _a0, _a4, _aa])
	return gu


## 护驾阵亡 (0x466d20 → 0x466d74): 0x4f3720(k) 删鬼神阵主护驾 (妖怪永久失去, 补上的可再召; 重建护驾表), [0x94db10 + 2k] = 0,
## 仍在场的另一格表项 +0x5c 再清 0 (0x466d93..: 重建时被写回了), aa + 1, a4 > 0 且 aa ≥ a4 → a0 −= a4, aa = a4 = 0
func _guard_died(t: BattleUnit) -> void:
	var k := t.sw_guard_k
	var gs: Array
	var ok := Sw4Facility.guard_died(k)
	_gs_out[k] = 0
	for j in 2:
		if int(_gs_out[j]) != 0:
			gs = _gs()
			gs[j].id = 0
	_aa += 1
	if _a4 > 0 and _aa >= _a4:
		_a0 -= _a4
		_aa = 0
		_a4 = 0
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("GUARD_DIED k=%d %s 0x4f3720=%s gs=%s a0=%d a4=%d fac=%s" % [k, t.name, ok, str(State.sw4_gs.map(func(x): return int(x.get("id", 0)))), _a0, _a4,
			str(State.sw4_fac.map(func(n): return [n.id, n.type, n.cnt, n.slots]))])


## ATK 0x4e (0x46ffdd → 0x46aea0): 收回全部护驾 —— 活着的 +0x187c 单位: [0x94db10 + 2k] 写回表项 +0x5c 并清 0;
## 序号 < a0 的 +0x187c 非剧情客串单位 (活的死的都算) 0x461cc0 + 0x458860 出列; a0 −= a4, aa = a4 = 0 (a4 含剧情客串, 原版照减)
func recall_guards() -> void:
	var gs := _gs()
	for u in units:
		if u and u.guest and u.sw_guard_k >= 0 and not u.dead and int(_gs_out[u.sw_guard_k]) != 0:
			gs[u.sw_guard_k].id = int(_gs_out[u.sw_guard_k])
			_gs_out[u.sw_guard_k] = 0
	for i in mini(_a0, 6):
		var x: BattleUnit = units[i]
		if x and x.guest and x.sw_guard_k >= 0:
			if x.actor and is_instance_valid(x.actor):
				x.actor.queue_free()
			units[i] = null
	_a0 -= _a4
	_aa = 0
	_a4 = 0
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("RECALL gs=%s a0=%d" % [str(gs.map(func(x): return int(x.get("id", 0)))), _a0])


## 战斗结束 0x463da0: 活着 (+0x1878 == 0) 的 +0x187c 单位, k = +0x1852, [0x94db10 + 2k] ≠ 0 → 写回表项 +0x5c (再读 ObjData、生命回满、
## 技能 / 次数恢复 —— 我们的表项本来就没改这些), 清 [0x94db10 + 2k]
func _guards_writeback() -> void:
	var gs := _gs()
	for u in units:
		if u and u.guest and u.sw_guard_k >= 0 and not u.dead and int(_gs_out[u.sw_guard_k]) != 0:
			gs[u.sw_guard_k].id = int(_gs_out[u.sw_guard_k])
			_gs_out[u.sw_guard_k] = 0
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("GUARD_WB gs=%s" % str(gs.map(func(x): return int(x.get("id", 0)))))


## 确认执行 (状态 3, 0x475511): 物品先扣 1 个 (0x487d60); 0x451ab0(指令) 2/3/4/6/9 显示名字 (250 帧);
## 绝技清 char+0x563 / +0x564 和亢奋 (0x10000); 然后扣消耗 0x45c2a0, 跑记录的招式 (rec+0x60)
func _exec4(u: BattleUnit, c: int, r: Dictionary, ts: Array) -> void:
	_act_on(u)
	if c == 4:
		State.give_item(int(r.id), -1)
	if c in [2, 3, 4, 6, 9]:
		_message(str(r.get("name", "")), 40.0)
	if c == 6:
		u.sw_clear(ST_EXCITE)
		u.remove_meta("x563")   # 0x451cfa: char+0x563 = 0
	_pay4(u, r)
	r["_cmd"] = c
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("PLAYER_CMD %s cmd=%d %s → %s" % [u.name, c, str(r.get("name", "")), str(ts.map(func(x): return x.name))])
	await _run_atk(u, ts, r, int(r.get("atk_id", 0)), false)


## 测试脚本的一回合
func _script_turn(u: BattleUnit, slot: int) -> void:
	var act: String = str(_script.pop_front()) if _script.size() else "attack"
	print("B4SCRIPT %s %s" % [u.name, act])
	_script_want = int(act.get_slice(":", 1)) if act.contains(":") else 0
	act = act.get_slice(":", 0)
	match act:
		"defend":
			_do_defend4(u)
		"escape":
			await _try_escape(u)
		"item":
			if not await _do_cmd(u, 4):
				print("B4SCRIPT item: 没有能用的物品, 改普攻")
				await _do_cmd(u, int(_ring_main[slot][0]))
		"fabao", "fabao2":   # 法宝能力: 子环 B 第 3 / 4 格 (装备第 4 / 5 格); 用不了改普攻
			var k := 2 if act == "fabao" else 3
			var rb := _ring_b(u)
			if int(rb[k]) >= 15 and int(rb[k]) < 50 and await _fabao(u, int(rb[k]), k):
				return
			print("B4SCRIPT %s: 用不了, 改普攻" % act)
			await _do_cmd(u, int(_ring_main[slot][0]))
		"cmd":   # cmd:N 直接执行指令 N (机关屋 26 / 27 / 28 等); 用不了改普攻
			if await _do_cmd(u, _script_want):
				return
			print("B4SCRIPT cmd:%d: 用不了, 改普攻" % _script_want)
			await _do_cmd(u, int(_ring_main[slot][0]))
		"capture", "guard":   # 收伏 7 / 护驾 8 (子环 A); 用不了改普攻
			if await _do_cmd(u, 7 if act == "capture" else 8):
				return
			print("B4SCRIPT %s: 用不了, 改普攻" % act)
			await _do_cmd(u, int(_ring_main[slot][0]))
		"skill":
			for c in RING_A[slot]:
				if int(c) in [2, 3, 6, 9] and await _do_cmd(u, int(c)):
					return
			print("B4SCRIPT skill: 没有能用的技能, 改普攻")
			await _do_cmd(u, int(_ring_main[slot][0]))
		_:
			await _do_cmd(u, int(_ring_main[slot][0]))


## 防御 (指令 5): 确认 0x474ac0 目标 = 自己 ([0x9693c0] = [0x9693c4] = 行动单位); 执行器状态 5 (0x465837):
## 0x455830: +0x1836 = 5、+0x1834 = 0、+0x1870 = 1 (下次就绪时清)、0x451db0 回待机、动作 0x1e, 0x460af0 (被动法宝);
## 然后 0x4694a0(1) + 0x4691a0(自己, [自己], 1, 0x80000000) → 结算 0x458d60 走 0x458f8f (攻方 +0x1836 == 5):
## 有毛毛肉位 (+0x17ac & 2) → 生命 −= +0x180c、灵 += +0x1810、体 += +0x1812, 三者清 0; 否则 生命 +5 (−(−5))、灵 +3、体 +3
func _do_defend4(u: BattleUnit) -> void:
	_end_turn_cam()
	u.defending = true
	if u.actor and u.actor.has_pose(0x1e):
		u.actor.play(0x1e)
	# 0x460af0 (+0x1880 == 1 整个跳过; 装备第 4 / 5 格 = char+0x512 + 2k, 等级 = 0x471090 节点 +0x12, 没节点 1):
	#   x41a 0x32 寄鬼虫 且 +0x1870 == 1 → 0x452330(1, 3·lv, −1): char+0x4cc += 3·lv (上限 100);
	#   x41a 0x33 毛毛肉 且 +0x1870 == 1 → +0x180c = −20·lv、+0x1810 = +0x1812 = 5·lv、+0x17ac |= 2
	if u.party and not u.guest and not u.sw_x1880:
		var eq: Array = State.equip.get(u.member, [])
		for k in [4, 5]:
			var id := int(eq[k]) if eq.size() > k else 0
			var x := int(obj(id).get("x41a", 0)) if id else 0
			if x != 0x32 and x != 0x33:
				continue
			var n := Sw4Artifact.find(id)
			var lv := int(n.lv) if not n.is_empty() else 1
			if x == 0x32:
				_set_x4cc(u, mini(_x4cc(u) + 3 * lv, 100))
			else:
				u.sw_mm = [-20 * lv, 5 * lv, 5 * lv]
				u.sw_x17ac |= 2
	# 动作记录 U+0xfb0 在上次 0x451db0 已清 (0x45be70 防御不调) → 结算用空记录
	apply_settle(u, u, {"_cmd": CMD_DEFEND}, 1, false)


## 普通攻击的记录 (0x451ab0): 指令 1 —— 我方 (+0x183a & 1)、非客串 (0x4578d0 = 0) 且 +0x1880 = 0 时读装备栏第 0 格 (char+0x50a) 的记录;
## 否则读自己的物件 (+0x17b2) 记录。指令 13 (槽 1): 物件 5300 (0x451c27)
## (+0x1880 = 机关屋单位 (FIGTALK 0x35); 没装武器时读不到记录, 这里退回自己的记录 —— 原版读 0 号记录失败后的行为未核对)
func _attack_rec(u: BattleUnit, cmd: int) -> Dictionary:
	if cmd == CMD_ATTACK13:
		return obj(OBJ_ATTACK13).duplicate()
	if u.party and not u.guest and not u.sw_x1880 and not u.weapon.is_empty():
		return u.weapon.duplicate()
	return u.rec.duplicate()


## 愤怒一击触发表: MAPS.DAT 第 9 段 (0x406a02 → [0x52e6e8]), 按行动单位序号 [0x529928] 一行 8 项 [累加门槛, 值] (项 = 4 字节: 字节门槛, 0, 字值)
const RAGE_TBL := [
	[[4, 0], [2, 1], [2, 2], [3, 3], [3, 4], [4, 5], [4, 6], [4, 7]],
	[[3, 0], [5, 0], [7, 0], [10, 0], [13, 0], [17, 0], [20, 0], [25, 0]],
	[[5, 0], [3, 1], [3, 2], [4, 3], [4, 4], [5, 5], [5, 6], [6, 7]]]
var rage_strike := false   # [0x94d760] 憤怒一擊: 0x451ab0(0x34) 置 1, 结算 0x45b318 用掉 (FormulaSwd4.resolve 的 rage_used) 清 0


## 0x408750(单位序号, 计数, 加成%, 加值, 强制 0): 门槛逐项累加, 计数 ≤ 累加值的第一项决定: v = 值 + 加值, v += v × 加成% / 100, 最多 9,
## v ≥ rand(10) + 1 → 触发; 否则不触发 (不看后面的项)
static func rage_roll(idx: int, cnt: int, pct: int, add: int) -> bool:
	if idx < 0 or idx >= RAGE_TBL.size():
		return false
	var cum := 0
	for e in RAGE_TBL[idx]:
		cum = (cum + int(e[0])) & 0xff
		if (cnt & 0xff) > cum:
			continue
		var r := FormulaSwd4.rnd(10) + 1
		var v := (int(e[1]) + add) & 0xffff
		if pct:
			v = (v + v * pct / 100) & 0xffff
		if v > 9:
			v = 9
		return v >= r
	return false


## 0x460950: 生命 ≤ 上限/3 → 2, ≤ /4 → 3, ≤ /5 → 4, ≤ /6 → 5 (后面的覆盖前面), 否则 0 (只我方)
static func rage_hp_add(u: BattleUnit) -> int:
	if not u.party:
		return 0
	var a := 0
	if u.hp <= u.hp_max / 3:
		a = 2
	if u.hp <= u.hp_max / 4:
		a = 3
	if u.hp <= u.hp_max / 5:
		a = 4
	if u.hp <= u.hp_max / 6:
		a = 5
	return a


## 确认普攻 (0x475572, 只指令 1): +0x1880 (0x461f40) 为 0 时: 亢奋 (0x10000) → 加成 50%; 加值 0x460950; 队员 char+0x562 计数 +1 (字节);
## 0x408750 触发 → 0x451ab0(0x34) (置 [0x94d760], 之后按指令 1 走), 计数清 0
func _rage_check(u: BattleUnit) -> void:
	if not u.party or u.guest or u.sw_x1880:
		return
	var pct := 50 if u.sw_has(ST_EXCITE) else 0
	var add := rage_hp_add(u)
	var m := State.member(u.member)
	m.rage = (int(m.get("rage", 0)) + 1) & 0xff
	if rage_roll(u.index, int(m.rage), pct, add):
		rage_strike = true
		m.rage = 0
		if OS.get_cmdline_user_args().has("--trace-events"):
			print("RAGE %s" % u.name)


## 招式 = 记录 +0x60 (atk_id) (0x451b89 / 0x451c34)
func _attack4(u: BattleUnit, ts: Array, cmd: int) -> void:
	_act_on(u)
	if cmd == CMD_ATTACK:
		_rage_check(u)
	var rec := _attack_rec(u, cmd)
	rec["_normal"] = cmd != CMD_ATTACK13
	rec["_cmd"] = cmd
	var atk := int(rec.get("atk_id", 0))
	if atk == 0:
		atk = int(u.rec.get("atk_id", 0))
	await _run_atk(u, ts, rec, atk, false)


## 逃跑按钮 (指令 50, 0x474b63): 活着的敌人记录等级 (rec+0xae) 取最大, 0x457070 按「当前行动的队员」等级 (char+0x55a) 比:
## 我方低 20% / 差 0–5 50% / 6–10 80% / >10 必成; 然后活着的队员都跑指令 50 的动作 (0x451ab0(50), 逃跑演出未接)
func _try_escape(u: BattleUnit) -> void:
	if no_escape:
		_message("无法脱离战斗!!")
		return
	var top := 0
	for e in alive(false):
		top = maxi(top, int(e.rec.get("level", e.level)))
	var d := u.level - top
	var p := 20 if d < 0 else (50 if d <= 5 else (80 if d <= 10 else 100))
	var ok := randi() % 100 < p
	print("ESCAPE %s lv=%d top=%d p=%d ok=%s" % [u.name, u.level, top, p, ok])
	if ok:
		Sw4Artifact.count(4, 1)   # 0x465ec2: 逃跑成功 → 法宝成长计数 0x471a50(4, 1, 0)
		await get_tree().create_timer(0.8).timeout
		_finish("escape")
	else:
		await get_tree().create_timer(0.6).timeout   # 失败的提示 / 演出 ([0x969430] 的消费方) 未逆向


## 队员槽 0 的等级 (敌人逃跑判定用)
func _lead_level() -> int:
	for x in units:
		if x and x.party and not x.guest and x.slot == 0:
			return x.level
	return int(State.member(SLOT_FLAGS[0]).lv)


# ---------------- 结算 ----------------

## [0x969c14]: 结算 0x4691a0 时目标落空置 1、命中清 0; ATK 0x06 (0x46d4da) 读到 1 就清 0 并跳过这一条粒子; ATK 结束 (0x46e5ce) 清 0
var sw_c14 := false


## 命中结算 0x4691a0: FormulaSwd4.resolve (0x458d60) 的出参 hp / mp / sp 进各单位的待结算量 (0x457960: 0x232c/0x232d → +0x180c,
## 0x2347 → +0x1810, 0x2348 → +0x1812), 再由 0x45baaf 落到单位: 生命 −= hp (正 = 伤害), 灵力 += mp, 体力 += sp, 都封顶上限 (不封底)。
## 结果: 0 落空 (0x2346) / 1 命中 / 2 只播受击 (0x457740) / 3 不显示 / 4 显示 hp (0x232c) / 5 无效 (0x233e)
func apply_settle(att: BattleUnit, t: BattleUnit, rec: Dictionary, hit_result: int, crit: bool) -> void:
	if t == null or t.absent:
		return
	var cmd := int(rec.get("_cmd", CMD_ATTACK))
	var ctx := {"altar": altar, "rage_strike": rage_strike, "money": State.money, "liuhe_pct": t.liuhe_pct}
	ctx.merge(_tgt_ctx(t))
	if cmd == 0x19:
		ctx["charge"] = att.sw_fabao_lv   # 群攻: unit+0x17bc
	if cmd == CMD_DEFEND:   # 0x458f8f: 攻方 +0x1836 == 5 (0x455830 写)
		ctx["x1836"] = 5
		ctx["x17ac"] = att.sw_x17ac
		ctx["x180c"] = int(att.sw_mm[0])
		ctx["x1810"] = int(att.sw_mm[1])
		ctx["x1812"] = int(att.sw_mm[2])
	var r: Dictionary = FormulaSwd4.resolve(att, t, rec, cmd, ctx)
	if cmd == CMD_DEFEND and att.sw_x17ac & 2:
		att.sw_mm = [0, 0, 0]   # 0x458fe2..0x458ffe
	if r.has("knock"):   # 0x460790: 目标 +0x1816 = 击退值 (覆盖)
		t.knock = int(r.knock)
	if r.has("money_spent"):   # 完璧 0x461880
		State.money = maxi(State.money - int(r.money_spent), 0)
	if r.get("juji_clear", false) and att.party:
		_juji_restore(att)   # 0x461580
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("SETTLE %s→%s cmd=%d result=%s" % [att.name, t.name, cmd, str(r)])
	# 吸取 (0x459042..): 对目标 0x457960(0x232c, mp) / (0x232c, sp) —— 原版两项都记进目标的「生命」待结算量 (照原版);
	# 对攻方 (0x232d, −hp) / (0x2347, mp) / (0x2348, sp)
	var dt: Dictionary = r.get("drain_tgt", {})
	var da: Dictionary = r.get("drain_att", {})
	for k in dt:
		_add_pending(t, "hp", int(dt[k]))
	for k in da:
		_add_pending(att, str(k), int(da[k]))
	for e in r.get("x452330", []):   # 必杀值 0x452330 (调用点见 FormulaSwd4._x452330)
		_x452330(att if str(e.who) == "att" else t, int(e.mode), int(e.lv), int(e.amt))
	if r.has("x4cc_add") and t.party:
		_set_x4cc(t, mini(_x4cc(t) + int(r.x4cc_add), 100))
	if r.get("revive", false) and t.dead:
		if t.party and not t.guest:
			_a6 = maxi(_a6 - 1, 0)   # 0x45e693 → 0x467ba0
		# 0x45e5e3..: 复活时 char+0x4cc = 0、行动值 +0x17ec = 0 (另清 +0x17a4 / +0x17cc / +0x1870 等, 未接)
		_set_x4cc(t, 0)
		t.gauge = 0
		t.gauge_full = false
		t.revive()
		_sw_revive_pose(t)
	if r.has("death_hp"):
		_add_pending(t, "hp", int(r.death_hp))
	var res := int(r.get("result", 1))
	match res:
		0:
			hud.pop(t, "miss")
			sw_c14 = true    # 0x469368: 落空 → [0x969c14] = 1, 下一条 ATK 0x06 粒子跳过 (AtkRunner._sw_particle)
		1:
			sw_c14 = false   # 0x469210: 命中清 0
			var dmg := int(r.get("hp", 0))
			if dmg != 0 and not (dmg > 0 and t.dead):
				_add_pending(t, "hp", dmg)
			if int(r.get("mp", 0)) != 0:
				_add_pending(t, "mp", int(r.mp))
			if int(r.get("sp", 0)) != 0:
				_add_pending(t, "sp", int(r.sp))
		2:
			hurt(t)
		4:
			_add_pending(t, "hp", int(r.get("hp", 0)))
		5:
			hud.pop(t, "invalid")
	if r.get("rage_used", false):
		rage_strike = false
		_message(str(r.text), 40.0)   # 「愤怒一击!!」(增减益的文字原版显示与否未核对, 不显示)
	var bp: Array = r.get("buff_pops", [])
	for i in bp.size():
		if hud.has_method("pop_img"):
			hud.pop_img(t, 9142, int(bp[i]), 20 * i)
	if r.has("talisman_place"):
		_talisman_settle()
	_flush_pending(att)
	_flush_pending(t)


## 目标为我方时 x7d2_f7 过滤用的原始值 (FormulaSwd4.f7_invalid): 0x4578d0 客串、0x458d10 ObjData 子类、队员记录 +0x4dc。
## +0x4dc 只有三个队员槽的记录有 (0x49e86a 填 [1, 2, 4]); 客串 / 护驾 / 机关屋单位的记录是 0x450d70 另分配的, 那里不写 +0x4dc → 0
func _tgt_ctx(t: BattleUnit) -> Dictionary:
	if t == null or not t.party:
		return {}
	var own := not t.guest and not t.sw_x1880
	return {"tgt_x4578d0": t.guest, "tgt_x458d10_sub": int(t.rec.get("sub", 0)), "tgt_x4dc": t.member if own else 0}


## 待结算量 (unit+0x180c / +0x1810 / +0x1812) 与飘字
func _add_pending(u: BattleUnit, k: String, v: int) -> void:
	if v == 0:
		return
	var p: Dictionary = u.get_meta("sw_pending", {"hp": 0, "mp": 0, "sp": 0})
	p[k] = int(p.get(k, 0)) + v
	u.set_meta("sw_pending", p)
	match k:
		"hp":
			if v > 0:
				hud.pop(u, "hp", v)
				hurt(u)
			else:
				hud.pop(u, "heal", -v)
		"mp":
			hud.pop(u, "mp", v)
		"sp":
			hud.pop(u, "sp", v)


## 0x45baaf: 生命 −= 待结算 hp, 灵力 += mp, 体力 += sp, 各自封顶上限; 我方生命 ≤ 0 → 倒下 (指令 0x35)
func _flush_pending(u: BattleUnit) -> void:
	if u == null or not u.has_meta("sw_pending"):
		return
	var p: Dictionary = u.get_meta("sw_pending")
	u.remove_meta("sw_pending")
	if int(p.hp) != 0:
		u.hp = mini(u.hp - int(p.hp), u.hp_max)   # 倒下的单位被回复也不会起来 (复活只走状态 0x10 解除, r.revive)
		if u.hp < 0:
			u.hp = 0
	if int(p.mp) != 0:
		u.mp = mini(u.mp + int(p.mp), u.mp_max)
	if int(p.sp) != 0:
		u.sp = mini(u.sp + int(p.sp), u.sp_max)
	_check_down(u)


## 倒下: 敌人累计 经验 += exp、金钱 += money (记录 kind == 5 时经验 ×3、金钱 ×2)
## 我方 (0x466d20 的 +0x183a & 1 分支): 护驾 (+0x187c 且非剧情客串) → 0x4f3720 删鬼神阵主护驾、清本场占用、其它已召出的表项再清 0、
## aa + 1, a4 > 0 且 aa ≥ a4 → a0 −= a4、aa = a4 = 0 (友军单位一起出列); 剧情客串 → a6 + 1、a4 = 0; 队员 → a6 + 1。都不给经验
func _check_down(t: BattleUnit) -> void:
	if t.hp > 0 or t.dead:
		return
	t.dead = true
	if t.party and not t.guest:
		_juji_restore(t)   # 0x4569dd
	t.sw_nodes.clear()   # 0x45bd1c: 0x45f980(0, 0) 倒下时清节点 (清不清增减益节点未核对, 一并清, 量随之不再计入)
	t.sw_buffs.clear()
	if t.actor and t.actor.has_pose(DOWN_POSE):
		t.actor.play(DOWN_POSE)   # 0x456905: 倒下动作 0x1f
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("DOWN %s pose=%d has=%s" % [t.name, t.actor.pose if t.actor else -1, t.actor.has_pose(DOWN_POSE) if t.actor else false])
	if t.party and t.sw_x17ac & 4:
		_bodhi(t)
	if t.party:
		if t.guest and t.sw_guard_k >= 0:
			_guard_died(t)
			_enemy_death(t)   # 0x456890: +0x187c 非客串走敌方的淡出分支 (0x4569cd → 0x456ae4)
		elif t.guest:
			_a6 += 1          # 0x466e3d
			_a4 = 0
		else:
			_a6 += 1          # 0x466e5b
	if not t.party:
		var kv: Array = t.rec.get("kill_var", [])
		if kv.size() == 2:   # 创意工坊 (非原版): mod 怪物被打倒时 mod 变量 +1 (角色变量, 同事件 add_actor_var; 苍之涛 battle.gd 同)
			State.set_actor_var(int(kv[0]), int(kv[1]), State.actor_var(int(kv[0]), int(kv[1])) + 1)
		var x5 := int(t.rec.get("kind", 0)) == 5
		rewards.exp += int(t.rec.get("exp", 0)) * (3 if x5 else 1)
		rewards.money += int(t.rec.get("money", 0)) * (2 if x5 else 1)
		for k in 3:   # 0x466f0d: 资源 res0 → [0x9692a0], res1 → [0x9692a4], res2 → [0x9692a8] (不乘倍数)
			res_gain[k] += int(t.rec.get("res%d" % k, 0))
		# 0x4695ce: 击倒敌人 (+0x183a & 2) → 法宝成长计数 0x471a50(6, 1, 敌人等级 rec+0xae)
		Sw4Artifact.count(6, 1, int(t.rec.get("level", t.level)))
		_enemy_death(t)


## 判负 0x46788c: a6 (倒下的我方) ≥ a0 − a4 (我方单位数 − AI 友军数) —— 只剩护驾 / 剧情客串活着也算输;
## 非机关屋模式时 (0x8000000 未置) 单位 0..a0−1 里有 +0x1880 ≠ 1 且 +0x17ac & 4 (菩萨发咒还在) 的 → 不判负 (0x467903)
func _check_end() -> void:
	if result != "" or viewer or end_mode != 0 or locked:
		return
	if alive(false).is_empty() or _fv:
		_finish("win")
	elif _a6 >= _a0 - _a4:
		if not _house:
			for i in mini(_a0, 6):
				var x: BattleUnit = units[i]
				if x and not x.sw_x1880 and x.sw_x17ac & 4:
					return
		_finish("lose")


## 爆炸死亡的物件号 (0x456ae4: +0x17b2 = 0xb2 / 0xb8 / 0xe1 / 0xfa / 0xfd / 0xf4 / 0xff / 0x105..0x10f; 踏弩、巨雷、机关屋、金人等)
const DEATH_BOOM_IDS := [0xb2, 0xb8, 0xe1, 0xfa, 0xfd, 0xf4, 0xff, 0x105, 0x106, 0x107, 0x108, 0x109, 0x10a, 0x10b, 0x10c, 0x10d, 0x10e, 0x10f]


## 敌人死亡 (0x456890 → 0x456ae4)。倒下时 (0x45bd24: +0x1834 = 0x35、+0x1874 = 1, 之前 0x45bcfa 清 +0xd4) 起每帧跑一次:
##  每帧请求倒下动作 0x1f (+0xaa) 并跑动作脚本 0x436d60 (返回 0 只在没有 ACT 数据时, 不是「等播完」)。
##  1. 单位 +0xb2 (= 播放器 +0x9e, 动作脚本 AP 指令写的「当前显示的模型帧」, 0x4373cc) == 0 时:
##     物件号 (+0x17b2) 在 DEATH_BOOM_IDS → 粒子 3008「機關爆炸」(0x49b030, (x, y + 80, z + 50)) + 音效 0x2e4;
##     子类 (+0xe1c = 记录 +0xac) == 0x76 → 粒子 3007「爆炸」同位置 + 音效 0x2e4; 两条各自把 alpha (+0x18a0) 设成 0xfe; 淡出模式 +0x189d = 4。
##     这些怪物 (以及其它怪物) 的倒下动作 0x1f 都是 AP0, AP1, …, AP(n−1), 2O (逐个核对过 ACT 数据), 帧 0 只在动作第一帧 → 爆炸在倒下一开始放一次。
##  2. 单位 +0xd4 & 1 (= 播放器 +0xc0 bit0, 动作脚本读到 2O「动作结束」时置位, 0x4371e9) 为 0 → 本帧结束 (等倒下动作播完)。
##  3. 播完后 alpha 仍是 0xff (没爆炸) → ACT 6038 动作 0 (0x4c0550, 位置 = 单位位置 +0x1698, 朝向 +0x16a4), 然后按 +0x189d 淡出。
## 特效 / 粒子放进各自链表播完自删, 不随单位淡出删掉
func _death_boom(t: BattleUnit) -> bool:
	var at := to_world(t.pos() + Vector3(0, 80, 50))
	var boom := false
	if t.id in DEATH_BOOM_IDS:
		Game.play_sound(0x2e4)
		Fx.spawn_particles(world_node(), 3008, at, cam3d())
		boom = true
	if int(t.rec.get("sub", 0)) == 0x76:
		Game.play_sound(0x2e4)
		Fx.spawn_particles(world_node(), 3007, at, cam3d())
		boom = true
	return boom


## 倒下动作 0x1f (黑龙; 苍之涛 26): 开始那帧判爆炸 → 播完 (读到 2O) → 没爆炸放 6038 → 淡出
## (淡出沿用 Battle._enemy_death 的每帧 −5; +0x189d 各模式的步长 / 混合方式未逐项接)
func _enemy_death(t: BattleUnit) -> void:
	var a := t.actor
	if not is_instance_valid(a):
		return
	var boom := _death_boom(t)
	while is_instance_valid(a) and a.pose == DOWN_POSE and a.pose_tick < a.pose_len - 1:
		await get_tree().process_frame
	if not is_instance_valid(a):
		return
	if not boom:
		_fx_at("6038_0", t.pos(), a.facing)
	var fx: Node = null
	var alpha := 255
	var acc := 0.0
	while alpha > 5:
		await get_tree().process_frame
		acc += get_process_delta_time()
		while acc >= TICK4 and alpha > 5:   # 黑龙逻辑帧 1/35
			acc -= TICK4
			alpha -= 5
		if not is_instance_valid(a):
			break
		for g in a.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).transparency = 1.0 - alpha / 255.0
	if fx and is_instance_valid(fx):
		fx.queue_free()
	if is_instance_valid(a):
		a.visible = false


## 菩萨发咒 0x461130: 倒下动作 (0x35) 播完时 (这里等 1 秒代替, 未核对) 清 +0x17ac 位 4 (一次性), 原地特效 0x17a0 (ACT 6048),
## char+0x4cc = 0、行动值 0、+0x17a4 = 0, 生命回满 (0x457960(0x232d) 飘回复), 解除倒下
func _bodhi(t: BattleUnit) -> void:
	await get_tree().create_timer(1.0).timeout
	if result != "" or not t.dead or not (t.sw_x17ac & 4):
		return
	t.sw_x17ac &= ~4
	if t.actor:
		_fx_at("6048_0", t.pos(), t.actor.facing)
	_set_x4cc(t, 0)
	t.gauge = 0
	t.sw_flags = 0
	_a6 = maxi(_a6 - 1, 0)   # 0x4612fe → 0x467ba0
	t.revive()
	t.hp = t.hp_max
	hud.pop(t, "heal", t.hp_max)
	_sw_revive_pose(t)


## 复活 (0x45e5bd / 0x461130): +0x18ac = 1 → 状态 0 时播 0x26 起身 (只我方), 播完回 0x18 (0x4544c6); 起身后按 1/3 重新判濒死
func _sw_revive_pose(t: BattleUnit) -> void:
	_sw_dy[t] = 0
	if t.actor == null:
		return
	if t.party and t.actor.has_pose(SW_REVIVE):
		t.actor.play(SW_REVIVE)
	else:
		_sw_play(t.actor, SW_IDLE)


# ---------------- 敌方 ----------------

## 敌人就绪: 先判逃跑 (首领 sub 0x82 / +0x17b0&2 不逃; d = 队员 0 等级 − 敌人等级, d ≥ 0 时 rand(100) < min(2d, 50) 逃), 否则走 AI
func _enemy_turn4(u: BattleUnit) -> void:
	if int(u.rec.get("sub", 0)) != BOSS_SUB and not u.no_flee:
		var d := _lead_level() - u.level
		if d >= 0 and randi() % 100 < mini(2 * d, 50):
			_flee(u)
			return
	await _ai_turn(u)


func _flee(u: BattleUnit) -> void:
	u.fled = true
	u.absent = true
	u.dead = true   # 不再行动、不再被选中、不算活着 (不给经验)
	if u.actor:
		u.actor.visible = false
	_message("%s逃跑了" % u.name)
	if not u.party and alive(false).is_empty():
		_sw_turn_idx = 0   # 0x465f2b: 逃跑使敌方倒下数满 → [0x52992c] = 0


## 战斗 AI (0x4026e0, 指令表 tools/decompile_ai.py ASM_SWD4)。和苍之涛的差异: 去掉 0x3e8–0x3f2 / 0x7d0–0x7d9; 新增 0x11 对白、
## 0x19e / 0x1a0 (祭符条件)、0x1a2 (行动次数取模); 规则 1–4 无目标; 休息不回血; 排除单位只看已倒
func _ai_turn(u: BattleUnit) -> void:
	var code: Array = db.ai.get(str(int(u.rec.get("ai", 0))), [])
	var at := {}
	for i in code.size():
		at[int(code[i][0])] = i
	var side := 1
	var rule: Variant = null
	var pc := 0
	var guard := 0
	while pc < code.size() and guard < 300:
		guard += 1
		var ins: Array = code[pc]
		pc += 1
		var op := int(ins[1])
		var a: Array = ins[2]
		var tg: Array = ins[3]
		match op:
			0x0001:   # 无条件跳
				pc = at.get(int(tg[0]) if tg.size() else -1, pc)
			0x000b:   # 旗标 == 1 跳
				if a.size() and State.test_flag(int(a[0])) and tg.size():
					pc = at.get(int(tg[0]), pc)
			0x000c:   # 旗标 == 0 跳
				if a.size() and not State.test_flag(int(a[0])) and tg.size():
					pc = at.get(int(tg[0]), pc)
			0x000d:
				State.set_flag(int(a[0]), true)
			0x000e:
				State.set_flag(int(a[0]), false)
			0x0032:   # 等概率随机跳
				if tg.size():
					pc = at.get(int(tg[randi() % tg.size()]), pc)
			0x0190:   # 目标阵营
				side = int(a[0])
				rule = null
			0x0191:   # 目标规则 = v (规则 1–4 无目标)
				rule = ["rule", int(a[0])]
			0x019a:
				rule = ["hp_below", int(a[0])]
			0x019c:
				rule = ["only"]
			0x019e:   # [0x969899] == a 且 (a == 0 或 [0x969898] ≥ b)
				rule = ["cond", _talisman_cond(int(a[0]), int(a[1]), true)]
			0x01a0:   # [0x969899] == a 且 (a == 0 或 [0x969898] < b)
				rule = ["cond", _talisman_cond(int(a[0]), int(a[1]), false)]
			0x019f:   # word[0x9693a4] ≠ 0: 本场 AI 友军数 a4 (剧情客串 0x463656 / 护驾 0x465c98 加, 阵亡 / 收回清)
				rule = ["cond", _a4 != 0]
			0x01a1:   # 自己 +0x187c == 1 (客串友军)
				rule = ["cond", u.guest]
			0x01a2:   # 自己 +0x17c2 (行动次数) % n == 0
				rule = ["cond", int(a[0]) > 0 and u.actions_taken % int(a[0]) == 0]
			0x0193:
				var cand := _ai_cands(u, side, rule)
				if await _ai_try4(u, int(a[0]), cand):
					return
				rule = null
			0x01f4:   # 按概率分支
				var r := randi() % 100
				for k in a.size():
					r -= int(a[k])
					if r < 0:
						if k < tg.size():
							pc = at.get(int(tg[k]), pc)
						break
			0x01f5:   # (有目标且) r ≤ p 跳
				var cand2 := _ai_cands(u, side, rule) if rule != null else [u]
				if cand2.size() and randi() % 100 <= int(a[0]) and tg.size():
					pc = at.get(int(tg[0]), pc)
				rule = null
			0x0063, 0x8000, 0xffff:
				break
			_:
				pass   # 0x00 / 0x4000 nop, 0x65 开始, 0x66 继续; 0x11 对白 / 0x19d 召唤 / 0x1f6 数据里没用到, 未接


## 放置祭符之后 (0x4787ba..0x4787e1, 祭符动画播完时): x8a4 = 0; 有抵消 (x8a0 == 1) → 层数 = x89b, 属性 = x89c。
## 祭坛的界面 / 动画 (ACT 0x44c 特效、slots 重写 0x4787e7..) 未接
func _talisman_settle() -> void:
	altar_settle(altar)
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("ALTAR %s" % str(altar))


static func altar_settle(a: Dictionary) -> void:
	a.x8a4 = 0
	if int(a.x8a0) == 1:
		a.lv = int(a.x89b)
		a.attr = int(a.x89c)


## 祭符条件 (0x403b13 / 0x403b8b): [0x969899] 属性 / [0x969898] 层数
func _talisman_cond(want: int, lv: int, ge: bool) -> bool:
	var cur_attr := int(altar.attr)
	var cur_lv := int(altar.lv)
	if cur_attr != want:
		return false
	return want == 0 or (cur_lv >= lv if ge else cur_lv < lv)


func _ai_cands(u: BattleUnit, side: int, rule: Variant) -> Array:
	var pool: Array
	match side:
		1:   # +0x1898 的单位不选 (0x403d36 / 0x403ef4 / 0x403ff5)
			pool = units.filter(func(x): return x and x.party != u.party and not x.dead and x.actor and not x.sw_frozen)
		2:
			pool = units.filter(func(x): return x and x.party == u.party and not x.dead and x.actor and not x.sw_frozen)
		_:
			pool = [u]
	if rule == null:
		return pool
	match str(rule[0]):
		"hp_below":
			pool = pool.filter(func(x): return x.hp * 100 < x.hp_max * int(rule[1]))
			pool.sort_custom(func(x, y): return x.hp * y.hp_max < y.hp * x.hp_max)
			return pool.slice(0, 1)
		"only":
			return pool if pool.size() == 1 else []
		"rule":
			return [] if int(rule[1]) >= 1 and int(rule[1]) <= 4 else pool
		"cond":
			return pool if bool(rule[1]) else []
	return pool


## 尝试行动 (0x403db0 / 0x404140): 1 普攻、2 休息 (什么都不做, 不回血)、3–7 技能槽 1–5、8 逃跑 (指令 50)、0x14 召唤 (未接)
func _ai_try4(u: BattleUnit, w: int, cand: Array) -> bool:
	if cand.is_empty():
		return false
	var pick: BattleUnit = cand[randi() % cand.size()]
	match w:
		1:
			await _attack4(u, [pick], CMD_ATTACK)
			return true
		2:
			await get_tree().create_timer(0.3).timeout
			return true
		8:
			if not u.party:
				_flee(u)
			return true
	if w >= 3 and w <= 7:
		if u.sw_has(ST_SEAL):
			return false
		var slot := w - 3
		var sk: Array = u.rec.get("skills", [])
		var lim: Array = u.rec.get("uses", [])
		if slot >= sk.size() or int(sk[slot]) == 0:
			return false
		if slot < lim.size() and int(lim[slot]) > 0 and int(lim[slot]) < 255 and int(u.uses.get(slot, 0)) >= int(lim[slot]):
			return false
		var r := obj(int(sk[slot])).duplicate()
		if r.is_empty() or int(r.get("atk_id", 0)) == 0:
			return false
		u.uses[slot] = int(u.uses.get(slot, 0)) + 1
		r["_cmd"] = 2   # 0x45c13e: 技能槽行动 3..7 都是 0x451ab0(2) → +0x1834 = 2, 结算 0x458d60 读的就是它 (以前传行动号 w: 槽 2 = 5 被当成防御、槽 4 = 7 走普攻)
		_message(str(r.get("name", "")))
		# 目标范围 (单体 / 全体) 在黑龙记录里的字段未确认, 先按单体
		await _run_atk(u, [pick], r, int(r.atk_id), false)
		return true
	return false


# ---------------- FIGTALK 差异 ----------------

## 0x14 默认音乐 2 (苍之涛 81)
func _figtalk_default_music() -> int:
	return 2


## 0x16 只等回合计数 (不另等「没有行动在进行」)
func _turns_wait_idle() -> bool:
	return false


# ---------------- 界面 ----------------

func _build_ui() -> void:
	dialog = Dialog.new()
	dialog.field = self
	add_child(dialog)
	_ui = CanvasLayer.new()
	_ui.layer = 7
	add_child(_ui)
	var hs: Variant = load(HUD_PATH) if ResourceLoader.exists(HUD_PATH) else null
	hud = hs.new() if hs is GDScript and (hs as GDScript).can_instantiate() else BattleHud.new()   # BattleHudSwd4 还没写好 / 编译不过时临时用苍之涛的
	hud.bt = self
	add_child(hud)
	hud.slide_in()
	var sz := Game.ui_size()
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 8.0 / 255.0)
	_dim.size = sz
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_dim)
	_msg = Control.new()
	_msg.size = sz
	_msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_msg.draw.connect(func():
		Dialog.draw_top_tip(_msg, _msg_text, 1.0, Vector2(sz.x / 2, _msg_y))
		if not _tm.is_empty():
			Dialog.draw_top_tip(_msg, _tm.text, 1.0, _tm.center, int(_tm.sel) if int(_tm.nbtn) > 0 else -1))
	_ui.add_child(_msg)


# ---------------- 结束 ----------------

func _finish(r: String) -> void:
	if result != "":
		return
	result = r
	print("BATTLE_END %s t=%.1f" % [r, Time.get_ticks_msec() / 1000.0])
	locked = true
	if hud:
		hud.auto = false
	if r == "lose":
		# 200 战败等待 60 帧 → 淡出 → 201 战败画面 (允许输的剧情战淡出后直接收尾); GameOver 音乐 0x5a 由战斗流程播
		end_hide_panel = true
		if not allow_lose:
			_play_music(0x5a)
		if hud.has_method("game_over"):
			await hud.game_over(allow_lose)
		else:
			await get_tree().create_timer(60.0 * TICK4).timeout
	elif r == "win":
		# 0x4672ce: 敌方倒下数满后每帧 [0x529950] −1, 到 0 才开始胜利 (重置成 60); 初值 60 (数据段), FIGTALK 0x96 / 0x97 置 0 → 当帧开始
		if not _fv:
			await get_tree().create_timer(60.0 * TICK4).timeout
		_victory_cam()      # 0x4673c3..0x4677bd
		_victory_poses()    # 0x4677c2..0x467882 (同一帧), 随后状态 0x64 进胜利面板
	elif not r.begins_with("switch:"):
		await get_tree().create_timer(1.0).timeout
	if r == "win":
		end_hide_panel = true
		await _victory()
	# 0x463da0: 活着的护驾写回护驾表; 已装备仙术从槽 1 技能表扣掉
	_guards_writeback()
	_magic_remove()
	# 写回我方 (客串友军不写; 机关屋单位的队员记录是另分配的, 不写): 战斗里直接改 char+0x4e0 等 (0x45bb08), 赢了倒下的照实为 0
	for u in units:
		if u and u.party and not u.guest and not u.sw_x1880:
			var m := State.member(u.member)
			m.hp = u.hp
			m.mp = u.mp
			m.sp = u.sp
	# 0x4640ec: 输了 ([0x969274] & 2) 且允许输 (& 0x1000000) → 三个队员槽 char+0x4e0 = 1、+0x4e8 &= ~1 (清倒下);
	# 不允许输 → 0x49e4e0(0x10000000) 回标题 (field.gd 的战败流程)
	if r == "lose" and allow_lose:
		for mm in SLOT_FLAGS:
			State.member(mm).hp = 1
	await get_tree().process_frame
	finished.emit(r)


## 胜利结算: 100 胜利面板 → 101 掉落 (_roll_drops) + 经验 → 102 升级 → 110 金钱 / 资源 → 300 离场
## 经验 (0x479990): 活着、非客串的队员各得总经验 T; 法宝份额 / 扣除见 Sw4Artifact.battle_share (卡片「每个法宝经验值」= 份额 a);
## 分完后 0x479d5d → 0x471680 结算法宝成长 (Sw4Artifact.apply_pending)。法宝升级提示 (0x47dd60, 101 第一次确认) 由 HUD 显示 (data.art_up)
## 胜利姿势 (0x4677c2..0x467882, 进入胜利面板 [0x969294] = 0x64 时): 我方单位 0..a0−1 里跳过倒下的 (+0x1878) 和护驾
## (客串 +0x187c 且 +0x1884 == 0), 其余 0x451410 播 0x22; [0x969274] & 0x10000000 (FIGTALK 0x97) 时播 0x16。
## 随后的 0x4610b0 清刃上粒子 (+0x1854 / +0x1984, 那套系统没做)
func _victory_poses() -> void:
	var pose := 0x16 if _fv2 else SW_VICTORY
	for i in mini(_a0, 6):
		var u: BattleUnit = units[i]
		if u == null or u.dead or u.actor == null or not u.party:
			continue
		if u.guest and u.sw_guard_k >= 0:
			continue
		if u.actor.has_pose(pose):
			_sw_play(u.actor, pose)
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("VICTORY_POSE 0x%x" % pose)


## 胜利镜头开始 (0x466f60 → 0x4673c3..0x4677bd, 和胜利姿势同一帧):
## 选单位: [0x52992c] (最近开始行动的单位) 是护驾 (客串 +0x187c 且 +0x1884 == 0) 就作废 (0x4673a7); 作废 / 本来是 −1 时
##   循环 rand(a0) 直到抽到「不是客串 (0x4578d0) 且没倒下 (0x404320)」的我方单位 (0x4673c3); 不作废时即使倒下也用它。
##   ([0x969294] == 0x78 也走随机 —— 全程没有写 0x78 的地方, 等于不会发生)
## 该单位转向 (0, 180, 0) (0x451a60 写 +0x17d0..+0x17dc)。[0x969274] |= 1 | 0x80000000、[0x969294] = 0x64、[0x969414] = 1
## 机位 [0x969c84] = a0 < 2 ? rand(2) : rand(3); 机关屋 (0x8000000) 或 FIGTALK 0x36 (0x100000) 时固定 2 (0x4674ba)
## 旗标 8000 (0x4904d0(0x1f40)) 置位时不动镜头 (每帧推进也不做)。三通道先瞬切 (0x483620 / 0x483680 / 0x4836e0 (1)):
##   0: 注视 = 单位位置 + (0, 85, 0) (0x514a40), 俯仰 6°、偏航 140°, 距离 1000 (0x4839f0 / 0x4c9ea0 两个距离都设)
##   1: 注视 = 单位位置 + (0, 40, 0) (0x514a04), 俯仰 6°、偏航 200°, 距离 550; 0x483a10 / 0x483a70 到位后 0x483440(4) 改固定机位
##      (眼睛冻结), 投影 k [0x529c78] = 20 (平时 10, 0x463064)
##   2: 注视 (−200, 160, −400), 俯仰 15°、偏航 220°, 距离 850
## 摆动角 [0x94dcb4] 不改, 沿用当时的值
func _victory_cam() -> void:
	var idx := _sw_turn_idx
	if idx >= 0 and idx < units.size():
		var cu: BattleUnit = units[idx]
		if cu == null or (cu.guest and cu.sw_guard_k >= 0):
			idx = -1
	else:
		idx = -1
	if idx < 0:
		var tries := 0
		while tries < 1000:   # 原版无上限 (不会全员客串 / 倒下: 那时已判负)
			tries += 1
			var k := randi() % maxi(_a0, 1)
			var cu: BattleUnit = units[k] if k < units.size() else null
			if cu == null or cu.guest or cu.dead:
				continue
			idx = k
			break
	if idx < 0:
		return
	var u: BattleUnit = units[idx]
	if u.actor:
		u.actor.set_facing(180.0)
	_vcam = randi() % (2 if _a0 < 2 else 3)
	if _house or _sw_flag_100000():
		_vcam = 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--victory-cam="):   # 调试 / 录像: 固定机位 0 / 1 / 2
			_vcam = int(a.substr(14))
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("VICTORY_CAM mode=%d unit=%d (%s)" % [_vcam, idx, u.name])
	if State.test_flag(8000):
		return
	cam.follow = null
	for ch in 3:
		cam.set_mode(ch, 1)
	var p := u.pos()
	var dist := 0.0
	match _vcam:
		0:
			_vcam_f = p + Vector3(0, 85, 0)
			_vcam_ang = Vector3(6, 140, cam.angt.z)
			dist = 1000.0
		1:
			_vcam_f = p + Vector3(0, 40, 0)
			_vcam_ang = Vector3(6, 200, cam.angt.z)
			dist = 550.0
		_:
			_vcam_f = Vector3(-200, 160, -400)
			_vcam_ang = Vector3(15, 220, cam.angt.z)
			dist = 850.0
	cam.set_angles(_vcam_ang.x, _vcam_ang.y, _vcam_ang.z)
	cam.set_target(_vcam_f)
	cam.set_distance(dist)
	cam.snap()
	if _vcam == 1:
		cam.set_type(4)
		cam.zoom_kt = 20.0
		cam.zoom_k = 20.0
	_vcam_acc = 0.0


## FIGTALK 0x36 置的 [0x969274] & 0x100000 (0x36 未实现, 没有地方置它)
func _sw_flag_100000() -> bool:
	return false


## 胜利镜头每帧 (0x466f88..0x46728a: [0x969274] & 0x80000000 且 [0x969414] == 1、旗标 8000 未置、& 1 胜利):
##   0: 注视 / 距离通道匀速 (0x483620 / 0x4836e0 (2)), 注视步长 2、距离步长 15; 偏航 += 0.5 (> 360 → 0), 角度通道仍瞬切 → 绕着转;
##      距离目标 350 (从 1000 每拍拉近 15)
##   1: 注视步长 1 (距离步长沿用 [0x94dcc8], 距离不变); 注视点 y 目标改成 200 (固定机位下镜头慢慢抬头)
##   2: 注视步长 3; 偏航 −= 0.6 (< 0 → 359); 注视点 x 目标改成 200 (横移)
## 战败的每帧拉远 (& 2: 两个距离各 +50 / +10, 0x46720f) 没做: 我们的镜头只有一个距离
func _vcam_tick() -> void:
	if _vcam < 0 or result != "win" or State.test_flag(8000):
		return
	cam.set_mode(0, 2)
	cam.set_mode(2, 2)
	match _vcam:
		0:
			cam.set_speed(0, 2.0)
			cam.set_speed(2, 15.0)
			_vcam_ang.y += 0.5
			if _vcam_ang.y > 360.0:
				_vcam_ang.y = 0.0
			cam.set_angles(_vcam_ang.x, _vcam_ang.y, _vcam_ang.z)
			cam.set_distance(350.0)
			cam.set_target(_vcam_f)
		1:
			cam.set_speed(0, 1.0)
			_vcam_f.y = 200.0
			cam.set_target(_vcam_f)
		_:
			cam.set_speed(0, 3.0)
			_vcam_ang.y -= 0.6
			if _vcam_ang.y < 0.0:
				_vcam_ang.y = 359.0
			cam.set_angles(_vcam_ang.x, _vcam_ang.y, _vcam_ang.z)
			_vcam_f.x = 200.0
			cam.set_target(_vcam_f)


## 结算掉落 (0x47dac0, 0x4761a6 进 101 时调一次): [0x969274] & 0x10000000 (FIGTALK 0x97) 或我方已逃跑 ([0x969430] == 1) 时整段跳过;
## 否则对敌方槽 6 .. 6 + [0x9693a2] 逐个 0x4607c0 掷: 掉落物 +0xe32 ≠ 0 且 rand(100) < 几率 +0xe36 → 得到。不看是否倒下 ——
## 被打倒、被收妖、FIGTALK 0x96 强制胜利时还站着的都掷; 只有逃跑的不掷 (逃跑 0x457493 把 +0xe32 清 0, 全程唯一写入点)。
## 以前只对本场被打倒 / 收妖的掷
func _roll_drops() -> void:
	if _fv2:
		return
	for i in range(6, units.size()):
		var t: BattleUnit = units[i]
		if t == null or t.party or t.fled:
			continue
		if int(t.rec.get("drop_id", 0)) and randi() % 100 < int(t.rec.get("drop_rate", 0)):
			rewards.items.append(int(t.rec.drop_id))


func _victory() -> void:
	_roll_drops()
	var cards: Array = []
	var levelups: Array = []
	var art_up: Array = []
	var shares := {}
	for u in units:   # 0x4799eb: 先把每人的份额分完 (卡片画之前一次做完)
		if u == null or not u.party or u.guest or u.absent or u.actor == null or u.dead:
			continue
		shares[u] = Sw4Artifact.battle_share(u.member, int(rewards.exp))
	var tips := Sw4Artifact.apply_pending()
	_magic_remove()   # 0x463da0 才扣; 先扣掉, 升级学到同一个仙术时 (原版计数 2 → 1) 不会被误删
	for u in units:
		if u == null or not u.party or u.guest or u.absent or u.actor == null:
			continue
		var sh: Array = shares.get(u, [0, 0])
		var gain: int = 0 if u.dead else int(rewards.exp) - int(sh[1])
		var art := int(sh[0])
		if not u.dead:
			art_up.append_array(Sw4Artifact.take_level_ups(u.index, u.member))
		var m := State.member(u.member)
		cards.append({"member": u.member, "name": str(m.get("name", u.name)) if u.sw_x1880 else u.name, "lv": int(m.lv), "exp": int(m.exp), "gain": gain, "art": art})
		var rem := gain
		while rem > 0:
			var lv := int(m.lv)
			var need := State.exp_threshold(lv, u.member) - int(m.exp)
			if lv >= State.SWD4_LV_CAP or rem < need:
				State.add_exp(u.member, rem)
				break
			var old := m.duplicate()
			var old_skills: Array = (State.skills.get(u.member, []) as Array).duplicate()
			State.add_exp(u.member, need)
			rem -= need
			var learned: Array = []
			for sk in State.skills.get(u.member, []):
				if not old_skills.has(sk):
					learned.append(str(obj(int(sk)).get("name", sk)))
			levelups.append({"member": u.member, "name": u.name, "lv": int(m.lv), "old": old, "new": m.duplicate(),
				"learned": learned, "tech": 0})
		if int(m.lv) != u.level:
			u.level = int(m.lv)
			u.hp_max = int(m.hp_max)
			u.hp = int(m.hp)
			u.mp_max = int(m.mp_max)
			u.mp = int(m.mp)
			u.sp_max = int(m.sp_max)
			u.sp = int(m.sp)
		else:
			u.hp_max = int(m.hp_max)   # 0x471680 可能加了生命 / 灵力 / 体力上限
			u.mp_max = int(m.mp_max)
			u.sp_max = int(m.sp_max)
	for t in tips:
		_message(str(t), 40.0)
	var dojo := _dojo_settle()
	State.add_res("money", rewards.money)
	State.add_res("metal", int(res_gain[0]))   # 0x47b35c..: 110 第一次确认时一次加入
	State.add_res("wood", int(res_gain[1]))
	State.add_res("coal", int(res_gain[2]))
	for c in cards:
		c["next_exp"] = State.exp_threshold(int(c.lv), int(c.member))
		c["slot"] = SLOT_FLAGS.find(int(c.member))
	var items := {}
	for it in rewards.items:
		State.give_item(it, 1)
		items[int(it)] = int(items.get(int(it), 0)) + 1
	var rows: Array = []
	for it in items:
		rows.append({"id": it, "name": str(obj(it).get("name", it)), "n": items[it], "sub": int(obj(it).get("sub", 0))})
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("VICTORY exp=%d money=%d res=%s items=%s levelups=%d cards=%s art=%s art_up=%s" % [int(rewards.exp), int(rewards.money), str(res_gain), str(items),
			levelups.size(), str(cards.map(func(c): return [c.name, c.gain, c.art])),
			str(State.sw4_art.map(func(n): return [n.id, n.lv, n.exp, n.need, n.maxed])), str(art_up)])
	await hud.results({"dojo_tip": dojo, "cards": cards, "levelups": levelups, "exp_total": int(rewards.exp),
		"money": int(rewards.money), "money_total": State.money, "res": res_gain.duplicate(), "res_total": [State.metal, State.wood, State.coal],
		"tech": 0, "items": rows.slice(0, 10), "art_up": art_up})


## 仙術道場修练进度 (0x47dd60 尾段 0x47df14, 结算 101 第一次确认时 0x47614f 调): 当前修练 [0xab8f74] ≠ 0、旗标 2 (姬良在队)、
## 槽 1 队员 (0xc0e11c) 状态 +0x4e8 bit0 (倒下) 为 0、[0xab8f7c] (done) == 0 → 进度 +6 += 本场经验 [0x96929c] / 10 (有符号截断, 按 u16; 和 ≥ 0xffff 封 0xffff);
## 进度 ≥ 所需 +8 → 进度 = 所需、done = 1、0x488a30 存进已修练表, 提示「学到法术%s」0x48fa70(520, 240, 0, 100000, …, 2) + 音效 0x26 (HUD 显示)。
## 返回仙术名 (没学到 = "")
func _dojo_settle() -> String:
	var tr := Sw4TsDojo.train()
	if int(tr.id) == 0 or not State.test_flag(2) or int(tr.done) != 0:
		return ""
	var dead := int(State.member(MAGIC_MEMBER).get("hp", 0)) <= 0
	for u in units:
		if u and u.party and not u.guest and u.member == MAGIC_MEMBER and not u.sw_x1880:
			dead = u.dead
	if dead:
		return ""
	var add := (int(rewards.exp) / 10) & 0xffff
	tr.prog = 0xffff if int(tr.prog) + add >= 0xffff else int(tr.prog) + add
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("DOJO id=%d prog=%d/%d (+%d)" % [int(tr.id), int(tr.prog), int(tr.need), add])
	if int(tr.prog) < int(tr.need):
		return ""
	tr.prog = int(tr.need)
	tr.done = 1
	Sw4TsDojo.learned_save(tr)
	return str(obj(int(tr.id)).get("name", ""))


## 胜利面板淡出后原版清旗标 8020 (不画 3D 场景); 这里只停画战场, 不动存档旗标 (8020 在地图侧的含义没接) —— BattleHudSwd4.results 调用
func swd4_hide_scene() -> void:
	if _world:
		_world.visible = false
