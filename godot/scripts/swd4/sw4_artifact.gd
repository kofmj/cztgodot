class_name Sw4Artifact
extends RefCounted
## 黑龙 (SWD4.exe) 法宝成长记录: 链表 [0xa31d24] 里类别 1 的节点 (0x60 字节)。地址都是 SWD4.exe 的。
## 链表是四类共用的 (0x470600(编号, a, b, 类)): 类 0 妖怪登记 (State.sw4_seen, Sw4Facility)、类 2 道具登记 (0x4876e8, 3001–4999)、
## 类 3 到过的地图 (0x491394); 类 0 / 2 / 3 写进 fame.dat (0x471220, 每个存档共用), 只有类 1 随存档 (0x471160 / 0x4711c0)。
## 这里只管类 1 —— 0x470600 对类 1 的查找只认 (编号, 类 1) 都相同的节点, 和别的类互不影响, 所以单独一张表和原版等价。
##
## 节点字段 (我们用的键 ← 原版偏移):
##   maxed ← +0x4 (满级)、up ← +0x8 (本场升过级, 结算 0x47dd60 显示「法寶%s升級」后清)、id ← +0xc、
##   cnt ← +0x10 (成长计数)、lv ← +0x12 (修练等级 1..10)、exp ← +0x16 (修练值)、
##   加值 hp ← +0x1a (生命上限 +0x4e4)、mp ← +0x1c (灵力上限 +0x4ee)、sp ← +0x1e (体力上限 +0x4f2)、atk ← +0x20 (+0x54c)、
##   def ← +0x22 (+0x54e)、spd ← +0x24 (+0x552)、matk ← +0x26 (+0x554)、mdef ← +0x28 (+0x556)、
##   pend ← +0x2a (待加到队员身上的量)、cap ← +0x2c (加值上限)、thr ← +0x2e (计数门槛)、kind ← +0x30 (= 物品 x41a)、
##   need ← +0x34 (升级门槛 = 物品记录 +0x28 (x3e9) / 10)、tot ← +0x38 (累计加过的量)
## 存档: 0x471160 按链表顺序 (表头在前) 整块存; 读档 0x4711c0 逐个 0x471040 插到表头 → 每读一次档顺序反转 (照原版)。
## 读档时 0x470ec0 按物品记录重算 need / cap / thr, 物品 +0x28 == 0 → 满级 10 级。

## kind (x41a) 53..60 的 [cap, thr] (新建 0x470cf1 表 0x470e98 / 读档 0x470f4a 表 0x471015)
const KIND_CAP := {0x35: [20, 100], 0x36: [200, 20], 0x37: [1000, 3], 0x38: [1000, 3], 0x39: [1000, 1800],
	0x3a: [200, 10000], 0x3b: [200, 20000], 0x3c: [200, 60]}
const LV_MAX := 10
const BONUS_KEYS := ["hp", "mp", "sp", "atk", "def", "spd", "matk", "mdef"]


static func _rec(id: int) -> Dictionary:
	Battle.load_db()
	return Battle.obj(id)


## 0x471090(编号, 1): 找节点, 没有返回 {}
static func find(id: int) -> Dictionary:
	for n in State.sw4_art:
		if int(n.id) == id:
			return n
	return {}


## 新建节点的 need / cap / thr / 满级 (0x470c55.. 与 0x470ec0 相同)
static func _fill(n: Dictionary, r: Dictionary, set_kind := true) -> void:
	var x28 := int(r.get("x3e9", 0)) if r.get("x3e9") != null else 0
	n.need = x28 / 10
	if set_kind:
		n.kind = int(r.get("x41a", 0))   # 新建时 +0x30 = 物品 +0x42; 读档 0x470ec0 不改 +0x30
	if KIND_CAP.has(int(n.kind)):
		n.cap = int(KIND_CAP[int(n.kind)][0])
		n.thr = int(KIND_CAP[int(n.kind)][1])
	if x28 == 0:
		n.maxed = 1
		n.lv = LV_MAX


static func _new_node(id: int) -> Dictionary:
	var n := {"id": id, "maxed": 0, "up": 0, "cnt": 0, "lv": 1, "exp": 0, "pend": 0, "cap": 0, "thr": 0, "kind": 0, "need": 0, "tot": 0}
	for k in BONUS_KEYS:
		n[k] = 0
	return n


## 0x470600(编号, a, b, 1): 加修练值 a、成长计数 b。返回 false = 物品记录读不到 (不建节点)。
## 已有节点:
##   计数 < 门槛 thr 时 计数 += b (0x4706b2); 门槛 t = thr (kind 0x35 时 t = thr / 等级); 计数 ≥ t 时循环: 计数 −= t,
##   按 kind 把 等级 (或 2×等级) 记进 pend, 0x37 / 0x39 / 0x3a / 0x3b 同时直接加进对应加值 (到 cap 封顶并清 pend), 计数为 0 才停 (0x470a2c);
##   没满级: 修练值 += a; ≥ need 时一直减 need、等级 +1、记 up; 等级 ≥ 10 → 满级, 等级 10, 修练值 0 (0x470a37..0x470b31)
## 新建 (插表头): 修练值 = a, 计数 = b, 等级 1, 这一次不判升级 (0x470c7a..)
static func add(id: int, a: int, b: int) -> bool:
	var n := find(id)
	if n.is_empty():
		var r := _rec(id)
		if r.is_empty():
			return false
		n = _new_node(id)
		_fill(n, r)
		n.exp = (int(n.exp) + a) & 0xffff
		n.cnt = b & 0xffff
		State.sw4_art.push_front(n)
		return true
	if int(n.cnt) < int(n.thr):
		n.cnt = (int(n.cnt) + b) & 0xffff
	var t := int(n.thr)
	if int(n.kind) == 0x35 and int(n.lv) != 0:
		t = int(n.thr) / int(n.lv)
	while int(n.cnt) >= t:
		n.cnt = maxi(int(n.cnt) - t, 0)
		var lv := int(n.lv)
		match int(n.kind):
			0x35, 0x36, 0x3c:
				n.pend = int(n.pend) + lv
			0x38:
				n.pend = int(n.pend) + 2 * lv
			0x37:
				_grow(n, "hp", 2 * lv)
			0x39:
				_grow(n, "sp", 2 * lv)
			0x3a:
				_grow(n, "atk", lv)
			0x3b:
				_grow(n, "def", lv)
		if int(n.cnt) == 0:
			break
	if int(n.maxed) == 0:
		n.exp = (int(n.exp) + a) & 0xffff
		if int(n.need) > 0 and int(n.exp) >= int(n.need):
			while int(n.exp) >= int(n.need):
				n.exp = int(n.exp) - int(n.need)
				n.lv = int(n.lv) + 1
				n.up = 1
			if int(n.lv) >= LV_MAX:
				n.maxed = 1
				n.lv = LV_MAX
				n.exp = 0
	else:
		n.maxed = 1
	return true


## 0x37 / 0x39 / 0x3a / 0x3b: pend += v, 加值 += v; 加值 ≥ cap → 加值 = cap, pend = 0
static func _grow(n: Dictionary, key: String, v: int) -> void:
	n.pend = int(n.pend) + v
	n[key] = int(n[key]) + v
	if int(n[key]) >= int(n.cap):
		n[key] = int(n.cap)
		n.pend = 0


## 0x471680: 三个队员槽 (入队旗标 1 / 2 / 4) 的装备第 4、5 格, 有节点的把 pend 加到队员身上, 清 pend。
## kind 0x35 / 0x36 / 0x38 / 0x3c 先加进节点加值 (到 cap 封顶, 封顶时 pend 清 0 —— 先清再加到队员, 所以封顶那次队员不加);
## 0x37 生命上限 / 0x39 体力上限 (另提示「%s的體力增加了%d點」音效 0x17) / 0x3a 攻 / 0x3b 防 只加队员 (节点加值已在 add 里加过)。
## tot += pend。返回提示文字列表 (0x39 的)
## 队员身上的攻 / 防 / 速 / 仙攻 / 仙防: 我们在 State.member_stats 里按装备着的节点加值现算 (原版装备 0x486d60 / 卸下 0x487080 时加减,
## 升级 0x4045a0 重算后再 0x486d60 全部加回), 所以这里只改 生命 / 灵力 / 体力上限 (队员资料里存的值)。
static func apply_pending() -> Array:
	var tips: Array = []
	for m in State.SWD4_SLOTS:
		if not State.test_flag(int(m)):
			continue
		var eq: Array = State.equip.get(m, [])
		for k in [4, 5]:
			var id := int(eq[k]) if eq.size() > k else 0
			var n := find(id) if id else {}
			if n.is_empty():
				continue
			var d := State.member(int(m))
			match int(n.kind):
				0x35:
					_cap_add(n, "spd")
				0x36:
					_cap_add(n, "matk")
				0x37:
					d.hp_max = int(d.hp_max) + int(n.pend)
				0x38:
					_cap_add(n, "mp")
					d.mp_max = int(d.mp_max) + int(n.pend)
				0x39:
					if int(n.pend) != 0:
						Game.play_sound(0x17)
						tips.append("%s的体力增加了%d点" % [str(d.get("name", "")), int(n.pend)])
						d.sp_max = int(d.sp_max) + int(n.pend)
				0x3c:
					_cap_add(n, "mdef")
			n.tot = int(n.tot) + int(n.pend)
			n.pend = 0
	return tips


static func _cap_add(n: Dictionary, key: String) -> void:
	n[key] = int(n[key]) + int(n.pend)
	if int(n[key]) >= int(n.cap):
		n[key] = int(n.cap)
		n.pend = 0


## 0x471a50(种类, 量, 等级): 三个队员槽的装备第 4、5 格, 物品 x41a 对上时 0x470600(物品, 0, 量, 1) 加成长计数;
## 种类 1 / 3 / 5 / 8 之后马上 0x471680 结算。调用点:
##   1 住客栈 (事件 0xa7 → 0x471a50(1, 1, 0)) → x41a 0x37
##   2 收伏成功 (0x455f8d (2, 1, 0)) → 0x38
##   3 地图上每 1800 帧 (0x4afac8 (3, 1800, 0)) → 0x39
##   4 逃跑成功 (0x465ec2 (4, 1, 0)) → 0x35
##   5 商店花钱 (0x481857 (5, 金额 [0xa3440c], 0)) → 0x3a
##   6 击倒敌人 (0x4695ce (6, 1, 敌人等级 rec+0xae)) → 敌人等级 > 队员等级 (+0x55a) 时 0x36, ≤ 时 0x3c
##   7 无
##   8 丢弃道具 (0x4bedb5 (8, 物品 +0x30, 0)) → 0x3b
## 返回 apply_pending 的提示 (没结算时空)
static func count(kind: int, amount: int, lv := 0) -> Array:
	var settle := false
	for m in State.SWD4_SLOTS:
		if not State.test_flag(int(m)):
			continue
		var eq: Array = State.equip.get(m, [])
		var mlv := int(State.member(int(m)).get("lv", 1))
		for k in [4, 5]:
			var id := int(eq[k]) if eq.size() > k else 0
			var x := int(_rec(id).get("x41a", 0)) if id else 0
			var hit := false
			match kind:
				1: hit = x == 0x37
				2: hit = x == 0x38
				3: hit = x == 0x39
				4: hit = x == 0x35
				5: hit = x == 0x3a
				6: hit = (x == 0x36 and lv > mlv) or (x == 0x3c and lv <= mlv)
				8: hit = x == 0x3b
			if hit:
				add(id, 0, amount)
				if kind in [1, 3, 5, 8]:
					settle = true
	return apply_pending() if settle else []


## 战后分修练值 (0x479990, 结算 101 第一次画卡片时做一次, [0x96942c] 防重入)。每个活着、非客串的队员 (总经验 T):
##   a = T / 10 (卡片「每个法宝经验值」), 队员实得 T − 扣; 扣 = a, 下面「扣 0」的情况队员拿全部;
##   装备第 4、5 格都有东西 (编号 > 0): 两件都有节点且满级 → a = 0、扣 0; 两件都不满 (或没节点) → a = a / 2; 只一件满 → a 不变;
##     然后两件都 0x470600(物品, a, 0, 1) (满级的那件不会再加);
##   只有一件: 有节点满级 → a = 0、扣 0; 否则 0x470600(物品, a, 0, 1) (没节点就新建);
##   一件都没有 → a = 0、扣 0。
## 返回 [a, 扣]
static func battle_share(m: int, total: int) -> Array:
	var a := total / 10
	var take := a
	var eq: Array = State.equip.get(m, [])
	var ids: Array = []
	for k in [4, 5]:
		ids.append(int(eq[k]) if eq.size() > k else 0)
	var have := ids.filter(func(x): return x > 0)
	if have.size() >= 2:
		var full := 0
		for id in ids:
			var n := find(id)
			if not n.is_empty() and int(n.maxed) == 1:
				full += 1
		if full == 2:
			return [0, 0]
		if full == 0:
			a = int(a / 2.0) if a < 0 else a / 2
		for id in ids:
			add(id, a, 0)
		return [a, take]
	if have.size() == 1:
		for id in ids:
			if id <= 0:
				continue
			var n := find(id)
			if not n.is_empty() and int(n.maxed) == 1:
				return [0, 0]
			add(id, a, 0)
		return [a, take]
	return [0, 0]


## 0x47dd60 (结算 101 第一次确认): 每个活着、非客串的我方单位的两件法宝 (单位 +0x17b4), 节点 up == 1 → 清 up,
## 「法寶%s升級」(0x208, 100 + 140·单位 + 60·格), 音效 0x26。返回 [{unit 序号, k, name, maxed}]
static func take_level_ups(unit_idx: int, m: int) -> Array:
	var out: Array = []
	var eq: Array = State.equip.get(m, [])
	for k in 2:
		var id := int(eq[4 + k]) if eq.size() > 4 + k else 0
		var n := find(id) if id else {}
		if n.is_empty() or int(n.up) != 1:
			continue
		n.up = 0
		out.append({"unit": unit_idx, "k": k, "name": str(_rec(id).get("name", "")), "maxed": int(n.maxed)})
	return out


## 事件 0xad (0x49b170): 三个队员记录 (槽 0..2, 不查入队) 的装备第 4、5 格: 没节点先 0x470600(物品, 0, 0, 1) 建;
## 建不成 (物品记录读不到, 例如那格是空的) 就跳过这个队员剩下的格子 (0x49b20c → 0x49b24f);
## 等级 += w, ≥ 10 → 满级, 10 级, 修练值 0。不检查是不是法宝
static func event_add_level(w: int) -> void:
	for m in State.SWD4_SLOTS:
		var eq: Array = State.equip.get(m, [])
		for k in [4, 5]:
			var id := int(eq[k]) if eq.size() > k else 0
			var n := find(id)
			if n.is_empty():
				add(id, 0, 0)
				n = find(id)
				if n.is_empty():
					break
			n.lv = (int(n.lv) + w) & 0xffff
			if int(n.lv) >= LV_MAX:
				n.maxed = 1
				n.lv = LV_MAX
				n.exp = 0


## 换装备 (0x4b6d40): 卸下旧的 0x487080 → 0x487380(队员, 旧, 0) 减节点加值; 装上 0x486d60 → 0x487380(队员, 新, 1) 加 (只第 4 格起);
## 最后 0x4b6f27 对装上的东西 0x470600(新, 0, 0, 1) 登记 (任何格子都登记)。
## 攻防速等由 State.member_stats 现算, 这里只处理 生命 / 灵力 / 体力上限 (sign = +1 装上 / −1 卸下)
static func apply_max(m: int, id: int, sign: int) -> void:
	var n := find(id) if id else {}
	if n.is_empty():
		return
	var d := State.member(m)
	d.hp_max = int(d.hp_max) + sign * int(n.hp)
	d.mp_max = int(d.mp_max) + sign * int(n.mp)
	d.sp_max = int(d.sp_max) + sign * int(n.sp)


## 装备第 4 格起 (0x486edc: 格号 ≥ 4) 的节点加值合计 (State.member_stats / 升级重算后加回用)
static func bonus(m: int) -> Dictionary:
	var out := {}
	for k in BONUS_KEYS:
		out[k] = 0
	var eq: Array = State.equip.get(m, [])
	for i in range(4, mini(eq.size(), 8)):
		var n := find(int(eq[i])) if int(eq[i]) else {}
		if n.is_empty():
			continue
		for k in BONUS_KEYS:
			out[k] += int(n[k])
	return out


## 存档 (0x471160): 链表顺序
static func to_save() -> Array:
	return State.sw4_art.map(func(n): return (n as Dictionary).duplicate())


## 读档 (0x4711c0): 逐个插表头 (顺序反转), 0x470ec0 按物品记录重算 need / cap / thr / 满级
static func from_save(arr: Array) -> void:
	State.sw4_art = []
	for x in arr:
		var n := _new_node(int(x.get("id", 0)))
		for k in n:
			n[k] = int(x.get(k, n[k]))
		var r := _rec(int(n.id))
		if not r.is_empty():
			_fill(n, r, false)
		State.sw4_art.push_front(n)


## 地图上的「游戏时间」成长计数 (种类 3): 主循环每帧 0x490360 把经过的整秒同时加到游戏秒数 [0xc0f478] 和 [0xb3e980] (所有模式都加);
## 地图模式帧函数 0x4ac960 尾部 0x4afaa9: [0xb3e980] ≥ 0x708 (1800 秒) → 清 0, 0x471a50(3, 1800, 0) (0x4afac8)。
## 我们的 [0xb3e980] = int(State.play_seconds) − State.sw4_tmark (随存档)。由 field 在地图逻辑帧调用 (见调用约定);
## 返回 0x471680 的提示 (x41a 0x39「%s的体力增加了%d点」, 原版 0x48fa70(320, 40, 0, 150 帧, …, 2) + 音效 0x17 —— 音效这里已放, 文字由调用方显示)
static func map_time_check() -> Array:
	var now := int(State.play_seconds)
	if now - int(State.sw4_tmark) < 0x708:
		return []
	State.sw4_tmark = now
	return count(3, 0x708, 0)
