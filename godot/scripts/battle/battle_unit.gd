class_name BattleUnit
extends RefCounted
## 战斗单位 (原版 0x908488 + i×0x1c7c; 0..5 我方, 6.. 敌方)
## 模型用 FieldActor (ACT 模型 + 动作), 坐标为战斗场景坐标 (游戏单位)

var index := 0                  # 单位下标 (FIGTALK 的 unitN)
var id := 0                     # 游戏编号 (ObjDATA 下标 + 1)
var rec: Dictionary = {}        # ObjDATA 记录
var party := false
var member := 0                 # 我方: 角色号 1 车芸 / 2 嬴诗 / 3 桓远之
var name := ""
var level := 1
var hp := 0
var hp_max := 1
var mp := 0
var mp_max := 0
var sp := 0
var sp_max := 0
var base := {}                  # atk def spd matk mdef hit eva mhit meva (战斗开始时拷贝, 换装不更新)
var crit := 0
var elem: Array = [0, 0, 0, 0, 0, 0, 0]
var weapon: Dictionary = {}     # 普攻用的记录 (我方 = 武器, 怪物 = 自身)
var accessory: Dictionary = {}  # 饰品 (我方的防御属性来源)
var status := 0
var status_turns := {}          # 状态位 → 剩余轮数 (状态节点 +0x158; 255 = 永久)
var status_prog := {}           # 状态位 → 计时 (+0x150, 每逻辑帧 + 速度/10, 满 1000 算一轮)
var status_born := {}           # 状态位 / 增减益属性 → 挂上的时刻 (毫秒; 节点新建时图标动画从头播)
var buffs := {}                 # 属性 → [值, 剩余轮数, 计时] (增减益也是状态节点, +0x148 = 0)
var poison_dmg := 0             # +0x1980 待结算的毒伤害
var turn_count := 0             # +0x1b74 自己的回合数
var doom := -1                  # +0x1b78 宣告死亡倒数 (−1 = 没有)
var fled := false               # +0x1a08 (与收化共用): 逃离了战场
var nuoyi_turns := 0            # +0x1bf8 挪移剩余回合
var nuoyi_uses := 0             # +0x1bfc 挪移剩余次数
var emo_joy := 0                # +0x1b68 / +0x1b70 / +0x1b6c 自动情绪计数
var emo_mania := 0
var emo_sorrow := 0
var gauge := 0                  # 行动条 0..1000
var knock := 0                  # 击退值 (被打时增加, 先抵消行动条增长)
var defending := false
var defending_cmd := false      # 正在执行「防御」指令本身 (回复 5% HP)
var missed_last := false        # 上一下闪空 → 下一下必中
var juji := 0                   # 蓄劲值 0..100
var dead := false
var absent := false             # 不在场 (FIGTALK set_unit_status 0x10、逃走)
var down := false               # FIGTALK set_unit_status 0x10「倒下」: 不行动 / 不能选为目标 (absent), 但模型照画、照常待机
								# (原版绘制只看 +0x1960 & 8, 0x43e084; 例 睚眦战 92: 桓远之站在一边、太史安躺在地上, 偷袭演出里桓远之出手)
var actions_taken := 0          # 自身行动次数 (AI 用)
var combo := 0                  # 大山现形连招进度 (+0x1b7c, 0x439c59 推进; 单位建立时清 0, 0x4311f4 → 0x439ccb)
var uses := {}                  # 技能槽 → 本场已用次数
var actor: FieldActor           # 模型
var figure: FieldActor          # 车芸本体 (云狐单位的附属, 不参战)
var home := Vector3.ZERO        # 站位 (游戏单位)
var wanbi_turns := 0            # 法宝「完璧」(5202): 剩余回合 (unit+0x1bec)
var wanbi_rate := 1             # 每枚金钱抵多少伤害 (unit+0x1bf0)
var redirect: BattleUnit        # 法宝「挪移」(5214): 打向自己的招式转给这个单位 (unit+0x1bf4..)
var survive_used := false       # 法宝「菩萨发咒」(5209): 本场已免死过
var facing := 0.0
## 吟咒 (unit+0x1960 bit 0x4000; 0x439e52 进入, 0x439f4f 释放, 0x436cba 被击退到 0 时打断)
var chanting := false
var chant_speed := 0            # +0x1b94: 吟咒期间代替速度 (ObjDATA 0x3EB)
var chant_rec: Dictionary = {}  # +0x1b98 吟咒的技能
var chant_atk := 1000           # +0x1b9c 释放 ATK (起咒脚本 ATK 指令 0x82 写入)
var chant_targets: Array = []   # +0x1ba0 (最多 16)
var chant_fx := 0               # 行动条上的光圈: 0 无 / 2 吟咒中 (循环) / 1 被打断 (播一次)
var chant_fx_t := 0.0
## 收伏 / 护驾
var captured := false           # +0x1a08 被收化
var summon := false             # +0x19ec 护驾 (AI 控制的盟友)
var guard_k := -1               # +0x19ca 第几座鬼神阵的护驾
## 机关侦查术
var scan_count := 0             # +0x1be0 被侦查次数
var tech_pool := 0
var reflect := false            # +0x1960 & 0x100000 皓月宝镜: 偷钱反弹 (ATK 0x96)
var variant := 0                # +0x1928 附加层选择 (ATK 0x87, 四首变化); 目前只记录
var money := 0                  # +0x1be8 敌人身上的钱 (0x431269: 等级 × 10, 首领 sub 120 × 50, sub 118 / 119 为 0); 偷钱 0x90 拿一半
var decoy: FieldActor
var moving := false             # FIGTALK move_unit_to 移动中           # 替身状态显示的复制体 (0x432d7e)              # +0x1be4 可挖取的木甲技术存量 (怪物掉落表第 2 组的 u16)
## ---- 黑龙 (SWD4, BattleSwd4 用; 苍之涛不读写这些) ----
var slot := -1                  # 我方队员槽 0/1/2 (指令环按槽取, 0x529a08); 客串友军 / 敌方为 −1
var guest := false              # +0x187c (0x4578d0): 客串友军, AI 控制
var sw_nodes: Array = []        # 状态节点 [{bit, turns, prog}], 同一状态可以多个节点并存 (0x45f380 一族)
var stealth_turns := 0          # 隐身 (unit+0x17a4 & 0x80) 剩余回合, 就绪时 −1
var liuhe_turns := 0            # 六合 (unit+0x17a4 & 0x200) 剩余回合, 就绪时 −1
var no_flee := false            # +0x17b0 & 2: 不会自己逃跑 (来源未逆向, 默认 0)
var gauge_full := false         # 行动值已 ≥1000, 下一拍才就绪
var atb_ready := false          # +0x1860 (界面画就绪光标用; 同 gauge_full)
var sw_sub := 0                 # FormulaSwd4 可选字段: 敌 rec+0xac 子类
var sw_x4b0: Array = [0, 0]     # ObjData 键 0x4b0 ([0] 状态易中度 unit+0x18ae, [1] 增减益易中度 unit+0x18af)
var sw_res: Variant = null      # 属性抗性 [r0, r1] (敌 rec x7db; 我方取节点 0x45f580, 未接 = null)
var sw_x55c := 0                # 我方 char+0x55c (武器攻击加值, 0x486ed5)
var sw_flags := 0               # unit+0x17a4 (0x20 必中姿态, 0x40 替身, 0x80 隐身, 0x200 六合, 0x1000000 免伤…; 结算会写 0x40)
var sw_atk_bonus := 0           # unit+0x181c 攻击加值: 聚劲 = 法宝等级 × 攻 / 2 (0x4613a0), 伤害算完 0x461580 清
var sw_def_down := 0            # unit+0x181e 聚劲压低的防御 (等级 × 防 / 10, 0x4613a0; 0x461580 加回)
var sw_fabao_lv := 0            # unit+0x17bc 最近一次 0x461310 查到的法宝修练等级 (单位共用一个字段)
var liuhe_pct := 0              # unit+0x18b3 六合减伤百分比 (0x461910)
var sw_x17ac := 0               # unit+0x17ac 被动法宝位 (0x460820: 1 寄鬼虫 / 4 菩萨发咒 / 8 / 0x10)
var sw_guard_k := -1            # unit+0x1852 护驾: 来自护驾表第几格 (0/1); −1 = 不是护驾
var sw_steal := -1              # unit+0xe34 可偷物品 (−1 = 还没从记录取; 偷到后 0)
var sw_eq70 := false            # unit+0x17ac & 0x10000000: 装着 x41a == 70 的装备 (受伤 /3)
var sw_x1880 := false           # unit+0x1880 (0x4515a0): 机关屋单位 (FIGTALK 0x35 0x47f32d 置 1): 跳过法宝 / 被动法宝 / 愤怒一击, 普攻读自己的记录
var sw_weapon := 0              # 黑龙 unit+0x183c 手持武器 (道具 ACT 编号, 0 = 不拿), BattleSwd4._set_weapon
var sw_x460ea0 := 0             # 黑龙 unit+0x17b0 (u16) FIGTALK 状态字: 0x3c 或进 (0x460e30)、0x3d 清掉 (0x460e60)、读 0x460ea0。见 BattleSwd4._figtalk_status
var sw_frozen := false          # unit+0x1898 (0x461e70): 不画 (0x452a56)、不涨行动值 (0x4526ff)、状态不计时 (0x45f746); FIGTALK 0x35 给单位 1.. 置 1
var sw_mm: Array = [0, 0, 0]    # unit+0x180c / +0x1810 / +0x1812: 毛毛肉 0x460af0 写入的回复量 (结算 0x458f8f 读出后清 0)
## 黑龙增减益节点 (0x45c9e0 挂到 unit+0x1610 节点表): [{flag, turns, prog, <属性>: 量 | elem_type / elem_val / pow}]
## 挂上时量加到属性上 (我方 char+0x54c 等, 0x45e0d5), 清除时减回 (0x45f980 → 0x45fa3e) —— 所以 stat() = 基础 + 各节点量
var sw_buffs: Array = []


func has(bit: int) -> bool:
	return status & bit != 0


## 直接挂上一个状态 (不检查互斥; 一般走 Formula.try_status = 0x4397e5)
func add_status(bit: int, turns: int) -> void:
	status |= bit
	status_turns[bit] = turns if turns >= 0 else 255
	status_prog[bit] = 0
	status_born[bit] = Time.get_ticks_msec()


func clear_status(bit: int) -> void:
	status &= ~bit
	status_turns.erase(bit)
	status_prog.erase(bit)


## 我方濒死位 (+0x1964 第 0 位, 行动结束 0x436d72 按 HP ≤ 上限/4 更新; 敌方记录上不设)
func low_hp() -> bool:
	return party and not summon and hp * 4 <= hp_max


## 状态计时速度 (0x435d1e): (吟咒中取吟咒速度, 否则基础速度) + 增益; 悲哀 −1, 否则狂乐 ×2; 濒死再 ×2; 最后 /10
func status_rate() -> int:
	var t := (chant_speed if chanting else base_stat("spd")) + (stat("spd") - base_stat("spd"))
	if has(Formula.ST_SORROW):
		t -= 1
	elif has(Formula.ST_MANIA):
		t *= 2
	if low_hp():
		t *= 2
	return t / 10


## 每个逻辑帧 (0x435d1e): 所有状态 / 增减益节点计时 + 速度, 满 1000 清零并把剩余轮数 −1 (255 永久不减);
## 毒满一轮时记下待结算伤害 = 当前 HP × 5 / 100。之后移除轮数 ≤ 0 的节点: 状态 → 返回解除提示, 增减益静默删除
func status_tick() -> Array:
	var msgs: Array = []
	var t := status_rate()
	for b in status_turns.keys():
		status_prog[b] = int(status_prog.get(b, 0)) + t
		if int(status_prog[b]) >= 1000:
			status_prog[b] = 0
			var n := int(status_turns[b])
			if n > 0 and n < 255:
				status_turns[b] = n - 1
			if b == Formula.ST_POISON:
				poison_dmg = hp * 5 / 100
	for k in buffs.keys():
		var e: Array = buffs[k]
		if e.size() < 3:
			e.append(0)
		e[2] = int(e[2]) + t
		if int(e[2]) >= 1000:
			e[2] = 0
			if int(e[1]) > 0 and int(e[1]) < 255:
				e[1] = int(e[1]) - 1
	for b in status_turns.keys():
		if int(status_turns[b]) <= 0:
			clear_status(b)
			msgs.append("解除%s状态" % Formula.STATUS_NAMES.get(b, ""))
	for k in buffs.keys():
		if int(buffs[k][1]) <= 0:
			buffs.erase(k)
	return msgs


## ---- 黑龙状态节点 (FormulaSwd4 调用) ----
func sw_has(bit: int) -> bool:
	for n in sw_nodes:
		if int(n.bit) & bit:
			return true
	return false


## 挂一个节点 (不合并: 同一状态的多个节点并存, 各自计时)
func sw_add(bit: int, turns: int) -> void:
	sw_nodes.append({"bit": bit, "turns": turns, "prog": 0})
	status_born[bit] = Time.get_ticks_msec()


func sw_clear(bit: int) -> void:
	sw_nodes = sw_nodes.filter(func(n): return not (int(n.bit) & bit))


## FormulaSwd4 的增减益节点接口 (0x45f430 查 / 0x45f980(0, 标志) 清 / 0x45c9e0 挂)
func sw_buff_has(flag: int) -> bool:
	for n in sw_buffs:
		if int(n.get("flag", 0)) & flag:
			return true
	return false


func sw_buff_clear(flag: int) -> void:
	sw_buffs = sw_buffs.filter(func(n): return not (int(n.get("flag", 0)) & flag))


func sw_buff_add(node: Dictionary) -> void:
	var n := node.duplicate()
	n["prog"] = 0
	sw_buffs.append(n)


## 每拍: 每个节点 prog += 速度, 满 1000 轮数 −1 (prog 回 0); 轮数 ≤ 0 的移除。返回 [满了一轮的节点状态位], [移除的状态位]
func sw_tick(rate: int) -> Array:
	# 0x45f720: 每个节点 +0x15e += 速度, ≥ 1000 → 清 0、剩余轮数 +0x162 > 0 时 −1, 然后 (只在这一轮满了时) 轮数 ≤ 0 就移除 ——
	# 轮数 0 的节点 (x7d5[2] = 0) 活到第一次满 1000 为止
	var rounds: Array = []
	var removed: Array = []
	var keep: Array = []
	for n in sw_nodes:
		n.prog = int(n.prog) + rate
		if int(n.prog) >= 1000:
			n.prog = 0
			if int(n.turns) > 0:
				n.turns = int(n.turns) - 1
			rounds.append(int(n.bit))
			if int(n.turns) <= 0:
				removed.append(int(n.bit))
				continue
		keep.append(n)
	sw_nodes = keep
	# 增减益节点同一张表同样计时, 清除走 0x45f980(0, 标志) (量减回属性)
	var kb: Array = []
	for n in sw_buffs:
		n.prog = int(n.get("prog", 0)) + rate
		if int(n.prog) >= 1000:
			n.prog = 0
			if int(n.get("turns", 0)) > 0:
				n.turns = int(n.turns) - 1
			if int(n.get("turns", 0)) <= 0:
				continue
		kb.append(n)
	sw_buffs = kb
	return [rounds, removed]


func revive() -> void:
	dead = false
	status &= ~Formula.ST_DEAD
	hp = maxi(hp, 1)


func base_stat(k: String) -> int:
	return int(base.get(k, 0))


## 属性 = 基础值 + 增益, 再加状态修正 (0x436f6f 等)
func stat(k: String) -> int:
	var v := base_stat(k)
	if buffs.has(k):
		v += int(buffs[k][0])
	for n in sw_buffs:   # 黑龙增减益节点 (苍之涛为空)
		v += int(n.get(k, 0))
	if k == "mdef" and has(Formula.ST_JOY):
		v += base_stat(k) / 5
	if k == "eva":
		if has(Formula.ST_JOY):
			v += 20
		if has(Formula.ST_RAGE):
			v -= 30
	return v


## 有效速度 (0x437186): 基础 + 增益, 狂乐 +¼, 悲哀 −¼, 濒死 ×1.5, 昏睡 / 石化 / 死亡 = 0
func eff_speed() -> int:
	if dead or absent or has(Formula.ST_SLEEP) or has(Formula.ST_STONE):
		return 0
	var b := chant_speed if chanting else base_stat("spd")   # 吟咒期间基础速度换成吟咒速度 (0x437186)
	var v := b + stat("spd") - base_stat("spd")
	if has(Formula.ST_MANIA):
		v += b / 4
	if has(Formula.ST_SORROW):
		v -= b / 4
	if hp * 4 <= hp_max:
		v = v * 3 / 2
	return maxi(v, 0)


func add_buff(k: String, v: int, turns: int) -> void:
	buffs[k] = [v, turns, 0]
	status_born[k] = Time.get_ticks_msec()


## 攻击属性: 普攻取武器 (怪物取自身 0x3F1 武器) 的属性
func attack_elem() -> Array:
	return weapon.get("elem", elem)


## 防御属性: 我方取饰品, 怪物取自身
func defense_elem() -> Array:
	if party:
		return accessory.get("elem", [0, 0, 0, 0, 0, 0, 0])
	return elem


func pos() -> Vector3:
	return actor.gpos if actor else home
