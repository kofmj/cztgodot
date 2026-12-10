class_name Sw4Facility
extends RefCounted
## 黑龙 (SWD4.exe) 天书设施链表 [0xedf884] (哨兵节点 0xedf5e0, 下一节点 +0x2a4, 上一节点 +0x2a0; 每节点 0x2a8 字节; 按编号升序)。
## 妖怪 (天书居民) 不单独成表, 而是住在「住屋类」设施 (+0x12c 类型 < 4) 的槽位里; 工作设施的槽位里记着来自哪间住屋。
## 节点 (State.sw4_fac 的元素, 字典; 逆向见 scratchpad/ts4/core/spec.md §2.2):
##   id +0x000 编号; pos +0x004 [x, y, z] (天书坐标 = WLD − 场景包围盒 min; 创建时 z −= 50, 建造节点 0x4d4f30 不减)
##   model +0x0a8 ACT 号 (= ObjData 记录号; 9901.. / 9916 / 9922); action +0x0aa 动作; yaw +0x128 朝向 (度, 只用 0/90/180/270)
##   type +0x12c 类型 1..17; cap +0x130 槽位数; cnt +0x134 已住 / 在岗数
##   slots +0x138 + 4j: [妖怪号 (u16), 关联设施编号 (i8 +2: 住屋里 = 工作设施编号 0 闲置; 工作设施里 = 来自的住屋编号),
##                       鬼神阵位置号 (类型 16 才用: +0x14e + 4j 的字节, 1..5, 0 = 空)]
##   fp +0x160 3×3 占地掩码 (行优先 9 个 0/1); fpn +0x184 占地格数; row / col +0x188 / +0x18c 占地左上角在建造格的行 / 列
##   built +0x190 有效 (0 → 下一帧删除; 存档只存 1 的, 0x4d4a50); placed +0x194 已确认放置; lv +0x198 等级 (u8)
##   seq +0x19c 同类型序号 (名字后缀 甲乙丙…, 0x4e01f0); rise +0x1b0 升起倒计时 (u16); refund +0x1c8 拆除退一半造价 (u16)
##   rot +0x1ca 旋转 0..3 (选占地形状); sk +0x1a0..+0x1ac 工作妖怪 冶金 / 整備 / 製藥 / 神技 合计 (派工页 0x4fa710 每帧重算)
##   float +0x1c4 (类型 17 浮动计数, 初值 −1; 不存档时也照原版整块存)
## 苍之涛的居民是单独链表 0xea5168 + 住房 (见 event_vm 苍之涛分支), 两作结构不同。
##
## 何时有节点: 新游戏 (0x48fc10 → 0x4d5430 清空) 和读档 (0x4a35a0 清空后按存档逐个接到表尾 0x4d5370, 再 0x4dea00 重算占地、
## 0x4de5a0 标格子) 之后, 只有进入天书 (0x4ce660 → 0x4d1a60) 时表为空才建第一间住屋 (0x4d4ab0) 并收入妖怪 0x86;
## 其余设施在天书建造页建 (0x4d4f30)。

const FIRST_HOUSE_MODEL := 0x26ad   # 0x4d1b1c
const FIRST_MONSTER := 0x86         # 0x4d1b29

## 设施类型 1..17 (0x52acf0 + 32t 名字; ACT / 记录号、槽数、等级字节: 0x4d4f30 跳表 0x4d533b / 字节表 0x4d535f;
## 解锁旗标: 进天书 0x4ce660 置类型 1/2/4/7/10 可建, 其余由建造页 init 0x4d1890 按旗标 0x32..0x3d; 上限 0x4dfc60)
## [名字, ACT (= ObjData 记录), 槽数, 等级字节, 解锁旗标 (0 = 总是), 数量上限]
const TYPES := {
	1: ["茅草屋", 9901, 3, 1, 0, 22], 2: ["木造屋", 9902, 6, 2, 0, 22], 3: ["磚瓦屋", 9903, 10, 3, 0x32, 22],
	4: ["農兵工房", 9904, 5, 1, 0, 1], 5: ["武器工房", 9905, 5, 2, 0x33, 1], 6: ["神兵工房", 9906, 5, 3, 0x34, 1],
	7: ["織縷工房", 9907, 5, 1, 0, 1], 8: ["鎧裝工房", 9908, 5, 2, 0x35, 1], 9: ["天衣工房", 9909, 5, 3, 0x36, 1],
	10: ["雜貨鋪", 9910, 5, 1, 0, 1], 11: ["藥材鋪", 9911, 5, 2, 0x37, 1], 12: ["煉丹房", 9912, 5, 3, 0x38, 1],
	13: ["魯班園", 9913, 5, 1, 0x39, 1], 14: ["奇物館", 9914, 5, 2, 0x3a, 1], 15: ["天工寶塔", 9915, 5, 3, 0x3b, 1],
	16: ["鬼神陣", 9916, 1, 1, 0x3c, 2], 17: ["仙術道場", 9922, 1, 1, 0x3d, 1],
}
## 天干地支后缀 (0x52aff0 + 3i)
const STEMS := ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸", "子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
## 占地形状 (0x4dea00, 由原版代码跑出: scratchpad/ts4/core/footprints.txt) 类型 → 4 个旋转, 每个 "行/行/行"
const FOOTPRINTS := {
	1: ["##./.../...", "#../#../...", "##./.../...", "#../#../..."],
	2: ["##./#../...", "#../##./...", ".#./##./...", "##./.#./..."],
	3: ["##./##./...", "##./##./...", "##./##./...", "##./##./..."],
	4: ["##./##./...", "##./##./...", "##./##./...", "##./##./..."],
	5: [".##/##./...", "#../##./.#.", ".##/##./...", "#../##./.#."],
	6: ["..#/###/#..", "##./.#./.##", "..#/###/#..", "##./.#./.##"],
	7: ["##./##./...", "##./##./...", "##./##./...", "##./##./..."],
	8: ["##./.##/...", ".#./##./#..", "##./.##/...", ".#./##./#.."],
	9: ["#../###/..#", ".##/.#./##.", "#../###/..#", ".##/.#./##."],
	10: ["##./#../...", "#../##./...", ".#./##./...", "##./.#./..."],
	11: ["##./##./...", "##./##./...", "##./##./...", "##./##./..."],
	12: ["###/.#./...", "#../##./#..", ".#./###/...", ".#./##./.#."],
	13: ["#.#/.#./...", "#../.#./#..", ".#./#.#/...", ".#./#../.#."],
	14: [".#./#.#/.#.", ".#./#.#/.#.", ".#./#.#/.#.", ".#./#.#/.#."],
	15: [".#./###/.#.", ".#./###/.#.", ".#./###/.#.", ".#./###/.#."],
	16: ["#.#/.#./#.#", "#.#/.#./#.#", "#.#/.#./#.#", "#.#/.#./#.#"],
	17: ["#.#/###/#.#", "###/.#./###", "#.#/###/#.#", "###/.#./###"],
}
## 建造格 0xe136d0: int[13 行][14 列] (行距 0x38); 0 不可建 / 1 空地 / 2 已占用; 格 (r, c) 中心 (3600 + 300c, 7000 − 300r)
const GRID_R := 13
const GRID_C := 14
## 资源 (天书货币): 金錢 [0xc0f208] / 木材 [0xc0f20c] / 金屬 [0xc0f210] / 煤炭 [0xc0f214] = State.money / wood / metal / coal
const RES_KEYS := ["money", "wood", "metal", "coal"]


static func nodes() -> Array:
	return State.sw4_fac


static func type_name(t: int) -> String:
	return str(TYPES[t][0]) if TYPES.has(t) else ""


## 名字 + 后缀 (标签 0x4d04f0: 类型 < 4 或 16 才加天干)
static func node_name(n: Dictionary) -> String:
	var t := int(n.type)
	if t < 4 or t == 16:
		return type_name(t) + STEMS[clampi(int(n.get("seq", 0)), 0, STEMS.size() - 1)]
	return type_name(t)


static func by_id(id: int) -> Dictionary:
	for n in State.sw4_fac:
		if int(n.id) == id:
			return n
	return {}


static func slot(n: Dictionary, j: int) -> Array:
	var s: Array = n.slots[j]
	while s.size() < 3:
		s.append(0)
	return s


static func _blank_slots(cap: int) -> Array:
	var a := []
	for j in cap:
		a.append([0, 0, 0])
	return a


## 节点默认字段 (0x4d4f30 先清 0x2a8 字节, +0x1b4..+0x1c4 = −1)
static func _blank(type: int) -> Dictionary:
	return {"id": 0, "type": type, "cap": 0, "cnt": 0, "built": 1, "placed": 0, "model": 0, "action": 0,
		"pos": [0.0, 0.0, 0.0], "yaw": 0.0, "lv": 1, "seq": 0, "rise": 0, "refund": 0, "rot": 0, "row": 5, "col": 5,
		"fp": [0, 0, 0, 0, 0, 0, 0, 0, 0], "fpn": 0, "sk": [0, 0, 0, 0], "float": -1, "slots": []}


## 0x4dea00: 按类型 + 旋转生成占地掩码
static func make_fp(n: Dictionary) -> void:
	var t := int(n.type)
	var fp := [0, 0, 0, 0, 0, 0, 0, 0, 0]
	var cnt := 0
	if FOOTPRINTS.has(t):
		var rows: PackedStringArray = str(FOOTPRINTS[t][int(n.get("rot", 0)) & 3]).split("/")
		for i in 3:
			for j in 3:
				if rows[i][j] == "#":
					fp[i * 3 + j] = 1
					cnt += 1
	n.fp = fp
	n.fpn = cnt


## 0x4d4ab0: 第一间住屋 (pos (5700, 200, 5700), z 存成 5650), 插到表头
static func _new_house(model: int) -> Dictionary:
	var n := _blank(1)
	n.merge({"id": 1, "cap": 3, "built": 1, "placed": 1, "model": model, "pos": [5700.0, 200.0, 5650.0],
		"lv": 1, "refund": 1, "row": 5, "col": 5, "rot": 0}, true)
	n.slots = _blank_slots(3)
	make_fp(n)
	State.sw4_fac.push_front(n)
	return n


## 0x4e01f0: 同类型已有序号中最小空缺 (0 起)
static func next_seq(type: int) -> int:
	var used := {}
	var mx := -1
	var cnt := 0
	for n in State.sw4_fac:
		if int(n.type) == type:
			used[int(n.seq)] = true
			mx = maxi(mx, int(n.seq))
			cnt += 1
	if mx + 1 == cnt:
		return cnt
	if mx + 1 > cnt:
		for i in 22:
			if not used.has(i):
				return i
	return cnt


## 0x4d4f30(type, 5700, 500, 5700, 0): 建造中的新节点 (未放下 placed 0), 按编号插入 (最小空缺编号, 表按编号升序)
static func new_node(type: int) -> Dictionary:
	var n := _blank(type)
	var t: Array = TYPES[type]
	n.model = int(t[1])
	n.cap = int(t[2])
	n.lv = int(t[3])
	n.pos = [5700.0, 500.0, 5700.0]
	n.slots = _blank_slots(int(n.cap))
	n.seq = next_seq(type)
	make_fp(n)
	var want := 1
	var at := State.sw4_fac.size()
	for i in State.sw4_fac.size():
		if int(State.sw4_fac[i].id) > want:
			at = i
			break
		want = int(State.sw4_fac[i].id) + 1
	n.id = want
	State.sw4_fac.insert(at, n)
	return n


## 进入天书时 (0x4d1a60 的链表部分): 表为空 → 第一间住屋 + 妖怪 0x86 (建造格由 TianshuSwd4 按地形算, 需要场景碰撞)
static func tianshu_init() -> bool:
	if State.sw4_fac.is_empty():
		_new_house(FIRST_HOUSE_MODEL)
		add_monster(FIRST_MONSTER)
		return true
	return false


## 0x4d1a60 建造格: 对每格从 (x, 700, z) 竖直向下与地形碰撞三角求交 (0x4d12e0), 命中 = 1; 然后第一间屋占 (5,5)/(5,6) → 2。
## tris = 碰撞三角顶点 (天书坐标, 每 3 个一组)
static func compute_grid(tris: PackedVector3Array) -> void:
	var g := []
	for r in GRID_R:
		for c in GRID_C:
			var x := 3600.0 + 300.0 * c
			var z := 7000.0 - 300.0 * r
			g.append(1 if _hit_down(tris, x, z) else 0)
	State.sw4_grid = g
	State.sw4_grid[5 * GRID_C + 5] = 2
	State.sw4_grid[5 * GRID_C + 6] = 2


static func _hit_down(tris: PackedVector3Array, x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for i in range(0, tris.size() - 2, 3):
		var a := Vector2(tris[i].x, tris[i].z)
		var b := Vector2(tris[i + 1].x, tris[i + 1].z)
		var c := Vector2(tris[i + 2].x, tris[i + 2].z)
		var d1 := (b - a).cross(p - a)
		var d2 := (c - b).cross(p - b)
		var d3 := (a - c).cross(p - c)
		if (d1 >= 0 and d2 >= 0 and d3 >= 0) or (d1 <= 0 and d2 <= 0 and d3 <= 0):
			if absf((b - a).cross(c - a)) < 1e-6:
				continue
			# 交点 y (重心插值); 射线从 y = 700 向下
			var w := (b - a).cross(c - a)
			var u := (c - b).cross(p - b) / w
			var v := (a - c).cross(p - c) / w
			var y := u * tris[i].y + v * tris[i + 1].y + (1.0 - u - v) * tris[i + 2].y
			if y <= 700.0:
				return true
	return false


static func grid_at(r: int, c: int) -> int:
	if State.sw4_grid.size() != GRID_R * GRID_C or r < 0 or c < 0 or r >= GRID_R or c >= GRID_C:
		return 0
	return int(State.sw4_grid[r * GRID_C + c])


## 0x4ddde0: 掩码覆盖的每一格都在界内且是空地 (1)
static func can_place(n: Dictionary) -> bool:
	var k := 0
	for i in 3:
		for j in 3:
			if int(n.fp[i * 3 + j]) == 1 and int(n.row) + i < GRID_R and int(n.col) + j < GRID_C \
					and grid_at(int(n.row) + i, int(n.col) + j) == 1:
				k += 1
				if k == int(n.fpn):
					return true
	return k == int(n.fpn)


## 0x4de5a0 占用 (1 → 2) / 0x4de900 释放 (2 → 1); 各数到 +0x184 格停
static func occupy(n: Dictionary, on: bool) -> void:
	if State.sw4_grid.size() != GRID_R * GRID_C:
		return
	var k := 0
	for i in 3:
		for j in 3:
			if k >= int(n.fpn):
				return
			var r := int(n.row) + i
			var c := int(n.col) + j
			if int(n.fp[i * 3 + j]) != 1 or r >= GRID_R or c >= GRID_C:
				continue
			var v := int(State.sw4_grid[r * GRID_C + c])
			if on and v == 1:
				State.sw4_grid[r * GRID_C + c] = 2
				k += 1
			elif not on and v == 2:
				State.sw4_grid[r * GRID_C + c] = 1
				k += 1


## ObjData 造价 (x834 = rec +0xcc 金屬 / +0xce 木材 / +0xd0 煤炭 / +0xd2 金錢): 记录 1..15 = 9900 + 类型;
## 16 → 9915 + 等级, 17 → 9921 + 等级 (0x4de6a0)
static func cost_record(type: int, lv := 1) -> int:
	if type == 16:
		return 9915 + lv
	if type == 17:
		return 9921 + lv
	return 9900 + type


## (battle.json 的 objs 不收设施记录 9901–9929: 走 fac_rec 读 game/tianshu_objs.json)
static func cost(type: int, lv := 1) -> Dictionary:
	return fac_cost(type, lv)


static func res(k: String) -> int:
	return int(State.get(k))


static func res_add(k: String, v: int) -> void:
	State.set(k, int(State.get(k)) + v)


## 0x4de6a0(type, 等级): 四项都够才依次扣 金屬、木材、煤炭、金錢, 返回 true
static func pay(type: int, lv := 1) -> bool:
	var c := cost(type, lv)
	for k in c:
		if res(k) < int(c[k]):
			return false
	for k in ["metal", "wood", "coal", "money"]:
		res_add(k, -int(c[k]))
	return true


## 0x4d56d0: 拆除退一半 (记录同建造 / 基础等级; 各 ⌊值/2⌋)
static func refund_half(type: int) -> void:
	var c := cost(type, 1)
	for k in c:
		res_add(k, int(c[k]) / 2)


## 0x4fc9b0: 类型 < 4 的设施 (不看 +0x190 / +0x194): [住户数, Σ槽位数, 闲置数 (工作字节 0)]
static func population() -> Array:
	var used := 0
	var cap := 0
	var idle := 0
	for n in State.sw4_fac:
		if int(n.type) >= 4:
			continue
		cap += int(n.cap)
		for j in int(n.cap):
			var s := slot(n, j)
			if int(s[0]) != 0:
				used += 1
				if int(s[1]) == 0:
					idle += 1
	return [used, cap, idle]


## 0x4f2ea0 (事件 0x122): 有类型 < 4 的设施在前 +0x130 格里有空格 (不看 +0x190)
static func has_room() -> bool:
	for n in State.sw4_fac:
		if int(n.type) >= 4:
			continue
		for j in int(n.cap):
			if int(n.slots[j][0]) == 0:
				return true
	return false


## 0x4f2f20 (事件 0x123): 第一个「类型 < 4 且已建成」且有空格的设施, 放进第一个空格, +0x134 加 1; 没有空格返回 false
static func add_monster(id: int) -> bool:
	for n in State.sw4_fac:
		if int(n.type) >= 4 or int(n.built) != 1:
			continue
		for j in int(n.cap):
			if int(n.slots[j][0]) == 0:
				n.slots[j][0] = id & 0xffff
				n.slots[j][1] = 0
				n.cnt = int(n.cnt) + 1
				return true
	return false


## 0x4f33c0 (事件 0x125 用): 类型 < 4 的设施, 只看前 +0x134 (已住数) 格
static func has_monster(id: int) -> bool:
	for n in State.sw4_fac:
		if int(n.type) >= 4:
			continue
		for j in int(n.cnt):
			if j < (n.slots as Array).size() and int(n.slots[j][0]) == (id & 0xffff):
				return true
	return false


## 0x4e73a0 (压实): 槽 i 空时, 槽 i+1 也空或 i+1 == 容量就停; 否则把槽 i+1 (妖怪号、+2; 类型 16 连位置字节) 移到 i
static func compact(n: Dictionary) -> void:
	var cap := int(n.cap)
	for i in cap:
		if int(slot(n, i)[0]) != 0:
			continue
		if i + 1 >= cap or int(slot(n, i + 1)[0]) == 0:
			return
		var s := slot(n, i + 1)
		n.slots[i] = [int(s[0]), int(s[1]), int(s[2]) if int(n.type) == 16 else 0]
		n.slots[i + 1] = [0, 0, 0]


## 0x4e74b0 (补主护驾): 槽 0 空时, 第一个「槽 j 有妖怪且槽 j+1 空」的 j ≥ 1 移进槽 0, 位置 1; 槽 0 不空返回 false。
## j = cap−1 时原版读 +0x138+4cap (= 位置字节数组开头, 非 0 时视为不空; 这里按空处理: 未确认是否会出现)
static func promote(n: Dictionary) -> bool:
	if int(slot(n, 0)[0]) != 0:
		return false
	var cap := int(n.cap)
	for j in range(1, cap):
		if int(slot(n, j)[0]) != 0 and (j + 1 >= cap or int(slot(n, j + 1)[0]) == 0):
			var s := slot(n, j)
			n.slots[0] = [int(s[0]), int(s[1]), 1]
			n.slots[j] = [0, 0, 0]
			return true
	return false


## 从工作设施 w 里删掉「妖怪 m、来自住屋 h」那一格 (0x4f3480 / 0x4f38c0 / 0x4f30c0 的反向清除);
## 类型 16: 清位置字节, cnt == 1 或槽 0 空 → 0x4e74b0; 之后不论类型都 0x4e73a0 压实 (s6 spec §4.2 更正版)
static func _unlink_worker(w: Dictionary, m: int, h: int) -> void:
	for k in int(w.cap):
		var s := slot(w, k)
		if int(s[0]) == m and int(s[1]) == h:
			w.slots[k] = [0, 0, 0]
			w.cnt = int(w.cnt) - 1
			if int(w.type) == 16 and (int(w.cnt) == 1 or int(slot(w, 0)[0]) == 0):
				promote(w)
			compact(w)   # 0x4f3666 / 0x4f3a94: 不论类型都压实
			break


## 0x4f3480 (事件 0x124): 在类型 < 4 设施的前 +0x134 格里找第一只; 若在某设施工作 (槽位 +2 = 设施编号),
## 先从那个设施的槽位里清掉「同一妖怪 + 住屋编号」那格 (见 _unlink_worker)。最后清本格、本设施 +0x134 减 1。
## 鬼神阵合成能力 0x4e2910 这里不重算 (原版等下次进状态 6)。只删第一只, 删到返回 true
static func remove_monster(id: int) -> bool:
	for n in State.sw4_fac:
		if int(n.type) >= 4:
			continue
		for j in int(n.cnt):
			if j >= (n.slots as Array).size() or int(n.slots[j][0]) != (id & 0xffff):
				continue
			var link := int(n.slots[j][1])
			if link != 0:
				for w in State.sw4_fac:
					if int(w.id) == link:
						_unlink_worker(w, int(n.slots[j][0]), int(n.id))
						break
			n.slots[j] = [0, 0, 0]
			n.cnt = int(n.cnt) - 1
			return true
	return false


# ---------------- 流放居民 [0xee19c0] (u16 [0] 个数, [1..255] 妖怪号; 进 / 离开天书清零, 不存档) ----------------

## 0x4fcc50: 加到队尾
static func exile_add(ex: Array, id: int) -> void:
	if ex.size() < 255:
		ex.append(id & 0xffff)


## 0x4fca70: 队首依次 0x4f2f20 收进住屋 (失败就停); 返回 [递补的名字 (原位递补提示用, 第一只), 进住数]。
## 提示由调用方弹 (原版: [0xee1d70]==1 时「原位由 %C9名%C0 遞補」, 之后 n > 0 时「%C9n%C0 名流放居民進住」)
static func exile_settle(ex: Array) -> int:
	var n0 := ex.size()
	while not ex.is_empty():
		if int(ex[0]) == 0 or not add_monster(int(ex[0])):
			break
		ex.pop_front()
	return n0 - ex.size()


## 事件指令 (SWD4.exe VM 0x40a0e0 的 0x118–0x12f 分表 0x417c08 → 0x417bdc)。返回跳转目标, 不跳返回 -1
const OPS := ["if_monster_room_goto", "add_monster", "remove_monster", "if_has_monster_goto"]


static func event_op(op: String, a: Array) -> int:
	match op:
		"if_monster_room_goto":   # 0x122 (0x4166fe): r
			if has_room():
				return int(a[0])
		"add_monster":   # 0x123 (0x41676b): w — 收入 (结果不看) 后 0x470600(妖怪, 1, 0, 0) 登记
			add_monster(int(a[0]))
			seen_add(int(a[0]))
		"remove_monster":   # 0x124 (0x4167da): w
			remove_monster(int(a[0]))
		"if_has_monster_goto":   # 0x125 (0x416830): wwr — 两只都有才跳
			if has_monster(int(a[0])) and has_monster(int(a[1])):
				return int(a[2])
	return -1


## 0x470600(号, a, b, 类 0) 的 类 0 分支: 链表 [0xa31d24] (节点 0x60 字节, +0xc 号, +0xe 类, +0x10 计数) 里有 (号, 类 0)
## 就计数 +1; 没有就在 ObjData 有这条记录时新建 (计数 1, 全局 [0xa31cd4] +1) 插表头。
## 类 0 / 2 / 3 不随存档 (存档 0x471160 只存类 1), 而是写进游戏目录的 fame.dat (0x471220, 存档写完 0x4a574f / 事件 0xa9 后),
## 启动 / 新游戏 / 读档时 0x471450 读回 —— 跨存档共用, 由 Sw4Fame 读写 State.sw4_seen (user://<游戏>/fame4.json)。
## 读这些计数的是记载页「人」(Sw4MenuJizai)。

## 战斗里护驾阵亡 0x4f3720(k) (0x466d20 → 0x466d74; k = 单位 +0x1852 = 护驾表格号): 找类型 16 且序号 +0x19c == k 的鬼神阵
## (原版按 +0x19c 比, 而护驾表 k 是链表里第 k 个鬼神阵 (0x4e2910) —— 两者不一定是同一个阵, 照原版);
## 主护驾 (槽 0) 来源住屋 +0x13a == 0 → 返回 false (什么都不改)。否则: 所有编号 == +0x13a 的节点里, 第一个「妖怪 == 主护驾且工作字节 ==
## 本阵编号」的格清掉 (妖怪号、工作字节)、该节点 +0x134 − 1 —— 妖怪永久失去; 阵槽 0 清空 (妖怪、住屋编号、位置字节)、+0x134 − 1;
## +0x134 ≠ 0 → 0x4e74b0 补主护驾; 最后 0x4e2910 重建护驾表 (Sw4TsArray.recompute)。返回 true。不压实 (0x4e73a0 不调)
static func guard_died(k: int) -> bool:
	for n in State.sw4_fac:
		if int(n.type) != 16 or int(n.get("seq", 0)) != (k & 0xffff):
			continue
		var s0 := slot(n, 0)
		var h := int(s0[1])   # movsx byte +0x13a
		if h == 0:
			return false
		var m := int(s0[0])
		for w in State.sw4_fac:   # 0x4f3783..0x4f3848: 外层遍历全部节点, 编号相同的才找格
			if int(w.id) != h:
				continue
			for j in int(w.cap):
				var s := slot(w, j)
				if int(s[0]) == m and int(s[1]) == int(n.id):
					w.slots[j] = [0, 0, int(s[2])]
					w.cnt = int(w.cnt) - 1
					break
		n.slots[0] = [0, 0, 0]
		n.cnt = int(n.cnt) - 1
		if int(n.cnt) != 0:
			promote(n)
		Sw4TsArray.recompute()
		return true
	return false
static func seen_add(id: int) -> void:
	if State.sw4_seen.has(id):
		State.sw4_seen[id] = int(State.sw4_seen[id]) + 1
		return
	Battle.load_db()
	if Battle.obj(id).is_empty():
		return
	State.sw4_seen[id] = 1


## 存档 (只存已建成 +0x190 == 1 的节点, 0x4d4a50; 原版整块 0x2a8 字节, 这里存全部字段); 读档按原顺序接到表尾
static func to_save() -> Array:
	var out := []
	for n in State.sw4_fac:
		if int(n.get("built", 0)) != 1:
			continue
		var d := {}
		for k in n:
			if not str(k).begins_with("_"):
				d[k] = n[k]
		out.append(d.duplicate(true))
	return out


static func from_save(arr: Array) -> void:
	State.sw4_fac = []
	for e in arr:
		var src: Dictionary = e
		var d := _blank(int(src.get("type", 1)))
		for k in src:
			d[k] = src[k]
		for k in ["id", "type", "cap", "cnt", "built", "placed", "model", "action", "lv", "seq", "rise", "refund", "rot", "row", "col", "fpn"]:
			d[k] = int(d.get(k, 0))
		if not src.has("placed"):   # 任务 B 的旧存档没有这些字段: 已建成即已放下
			d.placed = 1
		d.yaw = float(d.get("yaw", 0.0))
		d.float = int(d.get("float", -1))
		d.pos = (d.pos as Array).map(func(v): return float(v))
		d.sk = (d.sk as Array).map(func(v): return int(v))
		d.slots = (d.get("slots", []) as Array).map(func(s): return [int(s[0]), int(s[1]), int(s[2]) if (s as Array).size() > 2 else 0])
		make_fp(d)   # 0x4d5370 → 0x4dea00 重算占地
		State.sw4_fac.append(d)
	for n in State.sw4_fac:   # 0x4de5a0 标格子
		occupy(n, true)


# ---------------- 设施 ObjData 记录 (建造页追加) ----------------
## battle.json 的 objs 只有 kind 1/2/3, 设施记录 (kind 4, 9901..9929) 由 tools/export_swd4_tianshu_objs.py 导出到
## game/tianshu_objs.json: {记录号: {name, desc, note, level, sub, x834}} (名字 / 说明 = Big5 原文)
static var _fac_objs := {}


static func fac_rec(rec: int) -> Dictionary:
	if _fac_objs.is_empty():
		var f := FileAccess.open(Game.extracted_dir.path_join("game/tianshu_objs.json"), FileAccess.READ)
		if f:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_fac_objs = d
	var r: Dictionary = _fac_objs.get(str(rec), {})
	if r.is_empty():
		Battle.load_db()
		r = Battle.obj(rec)
	return r


## 同 cost(), 但记录从 fac_rec 取 (x834 = [金屬, 木材, 煤炭, 金錢])
static func fac_cost(type: int, lv := 1) -> Dictionary:
	var c: Array = fac_rec(cost_record(type, lv)).get("x834", [0, 0, 0, 0])
	return {"metal": int(c[0]), "wood": int(c[1]), "coal": int(c[2]), "money": int(c[3])}


## 0x4de6a0(type, 等级) 用 fac_cost: 四项都够才依次扣 金屬、木材、煤炭、金錢
static func fac_pay(type: int, lv := 1) -> bool:
	var c := fac_cost(type, lv)
	for k in c:
		if res(k) < int(c[k]):
			return false
	for k in ["metal", "wood", "coal", "money"]:
		res_add(k, -int(c[k]))
	return true
