class_name Sw4TsArray
extends RefCounted
## 黑龙 (SWD4.exe) 天书状态 6「鬼神陣」配置 (设施类型 16)。规格: scratchpad/ts4/s6/spec.md
##   进入 0x4e0fb0 (enter) / 输入 0x4e0fe0 (tick) / 逻辑 0x4e2910 (logic = recompute, 0x4cfd70 在状态 6 每帧调) / 绘制 0x4e3120 (draw)
##   → 预览 0x4e34b0、阵面板 0x4e4570、闲置居民列表 + 资料卡 0x4e5400。
## 玩法: 从「閒置居民清單」挑妖怪放进阵里 5 个位置 (位置 1 = 主護駕 = 节点槽 0); 合成能力 = 主護駕全值 + 槽 1..4 各 /4,
##   写 State.sw4_gs (= 0xac0610 + 0x240k, k = 链表里第几个鬼神陣, 0/1), 战斗读 (战斗侧未接)。
## 不随时间产出、无计时、不碰金钱 / 背包 / 旗标; 只改阵节点槽位 [妖怪, 来自住屋编号, 位置号] 和住屋槽的工作设施字节。

const LX := 27    # [0x52b154] 列表面板原点
const LY := 42    # [0x52b158]
const OX := 260   # [0x52b15c] 阵面板原点
const OY := 42    # [0x52b160]
const BX := 260   # [0x52b164] 悬停资料卡原点
const BY := 42    # [0x52b168]
const UI := 9925
const ICONS := 9926

## 位置热区 (相对 OX, OY; 开区间) 0x4e1b96..0x4e1dc9
const POS_HIT := {1: [0x91, 0x5b, 0xe8, 0xb5], 5: [0x37, 8, 0x8e, 0x62], 2: [0xeb, 8, 0x142, 0x62],
	4: [0x37, 0xa8, 0x8e, 0x102], 3: [0xeb, 0xa8, 0x142, 0x102]}
## 选框中心 (相对 OX, OY; 跳表 0x4e3497) → 0x48e2a0(x, y, 87, 90)
const POS_BOX := {1: Vector2(0xb8, 0x81), 2: Vector2(0x123, 0x30), 3: Vector2(0x123, 0xce), 4: Vector2(0x4f, 0xce), 5: Vector2(0x4f, 0x32)}
## 位置号 → 3D (x, y), z = 2500, 附加偏航 −5° (跳表 0x4e53de; 0x4cc780)
const POS_3D := {1: Vector2(6200, 1150), 2: Vector2(6650, 1550), 3: Vector2(6700, 800), 4: Vector2(5700, 800), 5: Vector2(5700, 1550)}
## 标签表 0x52b208
const LABELS := ["命  :", "靈  :", "體  :", "攻擊:", "防禦:", "速度:", "仙攻:", "仙防:", "仙速:", "冶金:", "整備:", "製藥:", "神技:"]
const MSG_FULL := "超過目前容納值!!"        # 0x5173dc (原串以 %Q 结尾)
const MSG_SWAP := "交換怪物發生錯誤!!"      # 0x5173c4
const MSG_SWAP_HINT := "交換怪物發生錯誤"   # 0x5173b0 (鼠标路径只 sprintf 到 0xee12f0)
const NO_LIST := 0x34                       # 0x4e7082 / 0x4e5546: 记录 0x34 (何舅) 不进闲置清单

var t: TianshuSwd4

# ---- 原版全局 (页对象整个进程保留) ----
var sub := 0       # [0xedffa4] 0 列表 / 1 撤下 (退出配置) / 2 放入
var row := 0       # [0xedffac] 0 =「退出配置」行, 1..12 = 可见行
var top := 0       # [0xee00b8] 列表滚动起点 (进入时不清)
var count := 0     # [0xee00bc] 闲置居民数 (每帧由绘制重算; 输入用上一帧的值)
var hov := 0       # [0xee00c0] 子状态 0 光标行的妖怪号
var sel := 1       # [0x52b150] 阵位置光标 1..5 (静态初值 1)
var dbg := false   # [0xee0854] 调试资料卡开关 (键 0x76 + 旗标 0x1f45)

## [0xedfe50 + 0xa0k] 阵 k 的逐槽缓存 (0x4e2910 写)
static var cache: Array = []
static var _races := {}

var _pulse := 0.0      # 0x48e2a0 自己的呼吸量 [0xa35cc0] / 方向 [0x529b54] (初值 1 = 增)
var _pulse_up := true
var _ov: Node3D        # 叠加 3D 容器 (t.ov 下)
var _actors := {}      # 键 → [FieldActor, 妖怪号]


func _init(tt: TianshuSwd4) -> void:
	t = tt


# ================= 记录 0x405ef0 =================

## 0x405ef0(号, 记录): ObjData 记录 + 按等级算能力 (同记载页 Sw4MenuJizai._calc); 号 0 → 全 0
## 返回: name (+0), hp +0x2c, mp +0x36 灵, sp +0x3a 体, atk +0x98, def +0x9a, de +0xde 速度 (u8), matk +0xa0, mdef +0xa2,
##       mhit +0xa4 (未确认: 记载页 _calc 没算, 这里按 tools/objdata_swd4.py unit_stats 的式子, 八项属性用 0x405ef0 的四舍五入),
##       sub +0xac, level +0xae, sk +0xdf..+0xe2 (冶金 / 整備 / 製藥 / 神技), x64 +0x64
static func rec(id: int) -> Dictionary:
	var z := {"id": 0, "name": "", "hp": 0, "mp": 0, "sp": 0, "atk": 0, "def": 0, "de": 0, "matk": 0, "mdef": 0, "mhit": 0,
		"sub": 0, "level": 0, "sk": [0, 0, 0, 0], "x64": 0}
	if id == 0:
		return z
	Battle.load_db()
	var o: Dictionary = Battle.obj(id)
	if o.is_empty():
		z.id = id
		return z
	var c := Sw4MenuJizai._calc(o)
	var sk: Array = o.get("x5dc", [0, 0, 0, 0])
	return {"id": id, "name": str(o.get("name", "")), "hp": int(c.hp), "mp": int(c.mp), "sp": int(c.sp), "atk": int(c.atk),
		"def": int(c.def), "de": int(o.get("spd", 0)) & 0xff, "matk": int(c.matk), "mdef": int(c.mdef), "mhit": _mhit(o),
		"sub": int(o.get("sub", 0)), "level": int(o.get("level", 0)), "sk": [int(sk[0]), int(sk[1]), int(sk[2]), int(sk[3])],
		"x64": int(o.get("x7d6", 0))}


static func _mhit(o: Dictionary) -> int:
	var lv := int(o.get("level", 0))
	var coef: Array = o.get("attr_coef", [0, 0, 0, 0, 0, 0, 0, 0])
	var m := 1.0
	var k := 6
	while k < 100 and k <= lv:
		m = Sw4MenuJizai._f32(m * (Sw4MenuJizai._f32(1.2) if k <= 60 else Sw4MenuJizai._f32(1.1)))
		k += 5
	var a: Array = []
	for i in 8:
		var cf := Sw4MenuJizai._f32(float(coef[i]) / 10.0)
		var x := Sw4MenuJizai._f32((cf * 15.0 * m + float(lv * 15)) / 10.0)
		var r := int(x)
		if fmod(x, 1.0) >= 0.5:
			r += 1
		a.append(r & 0xffff)
	return int((int(a[2]) + int(a[3]) + int(a[4]) + int(a[6])) / 4)


## 0x4089d0(种类): MAPS.DAT 种族名 (game/ts4_races.json, tools/export_swd4_ts_races.py 导出)
static func race_name(s: int) -> String:
	if _races.is_empty():
		var p := Game.extracted_dir.path_join("game/ts4_races.json")
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null
		_races = d if d is Dictionary else {"-": ""}
	return str(_races.get(str(s), ""))


# ================= 合成 0x4e2910 =================

static func _blank_cache() -> Dictionary:
	var c := {"fac": 0, "m": [], "hp": [], "mp": [], "sp": [], "atk": [], "def": [], "de": [], "matk": [], "mdef": [], "mhit": []}
	for k in c:
		if k != "fac":
			c[k] = [0, 0, 0, 0, 0, 0]
	return c


static func _blank_gs() -> Dictionary:
	return {"fac": 0, "id": 0, "name": "", "hp": 0, "mp": 0, "sp": 0, "atk": 0, "def": 0, "spd": 0, "de": 0, "matk": 0, "mdef": 0, "mhit": 0}


## 0x4e2910: 清 0xedfe50 / 0xac0610; 按链表顺序每个类型 16 节点一个 k: 逐槽记能力, 槽 0 整条复制; 再合成 (槽 0 + 槽 1..4 各 /4)。
## State.sw4_gs[k] 字段: id 主護駕妖怪号 (原版整条记录拷贝, 其余字段由战斗按号再取), name, hp +0x2c, mp +0x36, sp +0x3a, atk +0x98,
##   def +0x9a, spd +0x9c (= 主護駕 +0xde), de +0xde (主護駕记录原值), matk +0xa0, mdef +0xa2, mhit +0xa4; fac = 0xedfe50 的设施编号
static func recompute() -> void:
	cache = [_blank_cache(), _blank_cache()]
	var gs: Array = [_blank_gs(), _blank_gs()]
	var k := 0
	for n in State.sw4_fac:
		if int(n.type) != 16:
			continue
		for j in int(n.cap):
			var m := int(Sw4Facility.slot(n, j)[0])
			if m == 0:
				continue
			if k >= 2 or j >= 6:   # 原版: 第 3 个阵 / 槽 ≥ 6 写出数组边界 (缺陷), 这里不写
				continue
			var r := rec(m)
			var c: Dictionary = cache[k]
			if j == 0:
				for f in r:
					if gs[k].has(f):
						gs[k][f] = r[f]
				gs[k].id = m
			c.fac = int(n.id)
			c.m[j] = m
			for f in ["hp", "mp", "sp", "atk", "def", "de", "matk", "mdef", "mhit"]:
				c[f][j] = int(r[f])
		k += 1
	for i in 2:
		var c: Dictionary = cache[i]
		for f in ["hp", "mp", "sp", "atk", "def", "matk", "mdef", "mhit"]:
			var v := int(c[f][0])
			for j in range(1, 5):
				v += int(int(c[f][j]) / 4)   # cdq / and 3 / sar 2 = 截断除法
			gs[i][f] = v
		gs[i].spd = int(c.de[0])
		gs[i].fac = int(c.fac)
	State.sw4_gs = gs


func logic() -> void:
	recompute()


## 阵 k (缓存 0xedfe50 的设施编号 == 节点编号) 的合成记录; 没有 → {}
static func gs_of(n: Dictionary) -> Dictionary:
	if cache.size() < 2 or State.sw4_gs.size() < 2:
		return {}
	for k in 2:
		if int(cache[k].fac) == int(n.get("id", -1)):
			return State.sw4_gs[k]
	return {}


# ================= 辅助 =================

## 0x4e6ff0(n): 链表顺序第 n 只 (1 起) 闲置居民 (类型 < 4 的槽 j < cap, 妖怪 ≠ 0、工作字节 0、≠ 0x34) → [住屋, j]; 没有 → []
static func nth_idle(n: int) -> Array:
	var c := 0
	for h in State.sw4_fac:
		if int(h.type) >= 4:
			continue
		for j in int(h.cap):
			var s := Sw4Facility.slot(h, j)
			if int(s[0]) == 0 or int(s[1]) != 0 or int(s[0]) == NO_LIST:
				continue
			c += 1
			if c == n:
				return [h, j]
	return []


## 0x4e70c0(节点): 类型 16 且编号 == 当前设施时: 前 cnt 格位置号有重复 → cnt; 否则第一个未用位置号 p (1..cap); 都用了 → cnt
static func pos_free(n: Dictionary, cur: int) -> int:
	if int(n.type) != 16 or int(n.id) != cur:
		return int(n.cnt)
	var used := [0, 0, 0, 0, 0]
	for i in int(n.cnt):
		var p := int(Sw4Facility.slot(n, i)[2])
		if p < 1 or p > 5:   # 原版 [ebp + p·4 − 0x18]: p = 0 写到循环变量上 (缺陷), 越界不处理
			continue
		if used[p - 1] != 0:
			return int(n.cnt)
		used[p - 1] = 1
	for i in mini(int(n.cap), 5):
		if used[i] == 0:
			return i + 1
	return int(n.cnt)


## 0x4e75a0(节点, 位置, 住屋, 住屋槽 j): 住屋槽 +2 = 节点编号; 节点第一个空槽 = [妖怪, 住屋编号, 位置]; cnt + 1
static func add_to(n: Dictionary, p: int, h: Dictionary, j: int) -> void:
	var hs := Sw4Facility.slot(h, j)
	hs[1] = int(n.id)
	for i in int(n.cap):
		if int(Sw4Facility.slot(n, i)[0]) == 0:
			n.slots[i] = [int(hs[0]), int(h.id), p]
			n.cnt = int(n.cnt) + 1
			return


## 0x4f30c0(节点, k) (k 从 1): 清槽 k−1 (类型 16 连位置字节), cnt − 1; 住屋编号 0 → 音效 0x0a 返回 0;
## 否则把住屋里「同妖怪 + 工作字节 == 本节点编号」第一格的工作字节清 0, 返回 1 (找不到返回 0)
static func take(n: Dictionary, k: int) -> int:
	var m := 0
	var h := 0
	var i := k - 1
	if i >= 0 and i < int(n.cap) and int(Sw4Facility.slot(n, i)[0]) != 0:
		var s := Sw4Facility.slot(n, i)
		m = int(s[0])
		h = int(s[1])
		n.slots[i] = [0, 0, 0]
		n.cnt = int(n.cnt) - 1
	if h == 0:
		Game.play_sound(0x0a)
		return 0
	for w in State.sw4_fac:
		if int(w.id) != h:
			continue
		for j in int(w.cap):
			var s := Sw4Facility.slot(w, j)
			if int(s[0]) == m and int(s[1]) == int(n.id):
				s[1] = 0
				return 1
	return 0


## 位置号 == p 的槽 (1 起; 0 = 空)
static func occ_of(n: Dictionary, p: int) -> int:
	for j in int(n.cap):
		if int(Sw4Facility.slot(n, j)[2]) == p:
			return j + 1
	return 0


## 「连续段最后一只」(0x4e74b0 / 0x4e3601 的找法): 第一个 j ≥ 1 且槽 j 有、槽 j+1 空 (j+1 ≥ cap 当空); 没有 → cap
static func successor(n: Dictionary) -> int:
	var cap := int(n.cap)
	for j in range(1, cap):
		if int(Sw4Facility.slot(n, j)[0]) != 0 and (j + 1 >= cap or int(Sw4Facility.slot(n, j + 1)[0]) == 0):
			return j
	return cap


func _node() -> Dictionary:
	return Sw4Facility.by_id(t.cur_fac)


# ================= 进入 0x4e0fb0 =================

## 0x4e0fb0: [0xee0854] = 0, [0xedffac] = 0 (子状态 / 位置光标 / 滚动都不清)
func enter() -> void:
	dbg = false
	row = 0


# ================= 输入 0x4e0fe0 =================

func tick() -> void:
	var n := mini(12, count - top)   # 0x4e0ff3
	t.mouse_moved()                  # 0x4e101b
	match sub:
		0:
			_tick_list(n)
		1:
			_tick_take()
		2:
			_tick_put()


func _row_hit(i: int) -> bool:
	return t.in_open(LX + 0x14, LY + 0x4b + 25 * i, LX + 0xb4, LY + 0x64 + 25 * i)


## Enter / 点行 (0x4e13f3 / 0x4e1513 / 0x4e18ef)
func _pick_row(nd: Dictionary) -> bool:
	if row == 0:
		if int(nd.cnt) == 0:
			Game.play_sound(0x27)
			return false
		sub = 1
		sel = pos_free(nd, t.cur_fac) - 1
	else:
		sub = 2
		sel = pos_free(nd, t.cur_fac)
	Game.play_sound(0x1e)
	return true


func _tick_list(n: int) -> void:
	var m := t.mouse()
	var nd := _node()
	if nd.is_empty():
		return
	if m.x > LX + 0x14 and m.x < LX + 0xb4:   # 0x4e108a 悬停
		for i in range(-1, n):
			if _row_hit(i) and not t.kb_used:
				if row != i + 1:
					row = i + 1
					Game.play_sound(0x20)
				break
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		t.goto_house(t.cur_fac)   # 0x4d5a00 (原版之后照样往下跑)
		row = 0
		Game.play_sound(0x22)
	if t.rep(TianshuSwd4.K_LMB):
		if m.y > 0 and m.y < 30:   # 工具栏 y ∈ ([0xee13f4] = 0, +30)
			for i in 4:
				if m.x > TianshuSwd4.BTN_X[i] and m.x < TianshuSwd4.BTN_X[i] + 30:
					if i + 1 == t.tab:
						break
					_toolbar(i)
					return
		if t.in_open(LX + 0x14, LY + 0x32, LX + 0xb4, LY + 0x4b) and row == 0:   # 0x4e1374「退出配置」行
			_pick_row(nd)
	if count == 0:   # 0x4e1440
		return
	if t.rep(TianshuSwd4.K_LMB):
		if m.x > LX + 0x14 and m.x < LX + 0xb4:   # 0x4e1465 点行 (含 i = −1)
			for i in range(-1, n):
				if _row_hit(i):
					_pick_row(nd)
					break
		var sx: bool = m.x >= LX + 0xbc and m.x < LX + 0xd0
		if sx and m.y >= LY + 0x3a and m.y < LY + 0x4e:   # 上箭头
			row -= 1
			if row < 0:
				top = maxi(top - 1, 0)
				row = 0
			Game.play_sound(0x20)
			return
		if sx and m.y >= LY + 0x162 and m.y < LY + 0x176:   # 下箭头
			_down()
			Game.play_sound(0x20)
			return
		if sx and m.y >= LY + 0x58 + int((top + 12) * 0x104 / count) and m.y < LY + 0x15c:   # 滑块下方
			if count - top > 12:
				top += 12
				if count - top < 12:
					top = count - 12
			Game.play_sound(0x20)
			return
		if sx and m.y >= LY + 0x58 and m.y < LY + 0x58 + int(top * 0x104 / count):   # 滑块上方
			if top > 0:
				top = maxi(top - 12, 0)
			Game.play_sound(0x20)
			return
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):   # 0x4e189d
		if row == 0:
			_pick_row(nd)
			return
		_pick_row(nd)
	if t.rep(TianshuSwd4.K_UP):
		row -= 1
		if row < 1:
			top -= 1
			row = 1
			if top < 0:
				top = 0
				row = 0
		t.kb_used = true
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_DOWN):
		_down()
		t.kb_used = true
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_PGUP):   # 0x9a (物理键未确认)
		if top == 0:
			row = 1
			t.kb_used = true
		if top > 0:
			top = maxi(top - 12, 0)
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_PGDN):   # 0x9b
		if count - top <= 12:
			row = count - top
			t.kb_used = true
		else:
			top += 12
			if count - top < 12:
				top = count - 12
		Game.play_sound(0x20)


func _down() -> void:
	row += 1
	if row > 12:
		top += 1
		if top > count - 12:
			top = count - 12
		row = 12
	if top + row > count:
		row = count - top


## 工具栏按钮 i (0x4e1235): 0x4ef800 → 分页 i+1 → 0x4f08c0; [0xedf4b0] = 0, [0xedffac] = 1; 离开 → 面板滑出 + 0x4d17d0(备份镜头)
func _toolbar(i: int) -> void:
	t.to_toolbar()
	t.tab = i + 1
	t.open_tab(i + 1)
	t.house_sub = 0
	row = 1
	if i == 3:
		t.slide_out()   # 两个移动器 模式 3 速度 5, (0,0)→(−320,0) / (326,0)→(640,0), [0x52b034] = 0, 音效 0x23
		t.cam_restore()
	else:
		Game.play_sound(0x21)


func _hover_pos(nd: Dictionary, need_ne: int) -> void:
	for p in [1, 5, 2, 4, 3]:
		var r: Array = POS_HIT[p]
		if not t.in_open(OX + r[0], OY + r[1], OX + r[2], OY + r[3]) or t.kb_used or sel == p:
			continue
		if p != 1 and int(nd.cnt) == need_ne:
			continue
		sel = p
		Game.play_sound(0x20)


func _cycle(nd: Dictionary, force_cnt: int) -> void:
	if t.rep(TianshuSwd4.K_LEFT) or t.rep(TianshuSwd4.K_DOWN):
		sel -= 1
		if sel < 1:
			sel = 5
		if int(nd.cnt) == force_cnt:
			sel = 1
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_RIGHT) or t.rep(TianshuSwd4.K_UP):
		sel += 1
		if sel > 5:
			sel = 1
		if int(nd.cnt) == force_cnt:
			sel = 1
		Game.play_sound(0x20)
		t.kb_used = true


## 子状态 1: 撤下 (0x4e1b68)
func _tick_take() -> void:
	var nd := _node()
	if nd.is_empty():
		return
	_hover_pos(nd, 1)
	if t.edge(0x76) and State.test_flag(0x1f45):   # 键 0x76 (core 键码 = 'v'; VK 码是 F7, 物理键未确认), 旗标 8005 调试
		dbg = not dbg
		Game.play_sound(0x21)
	if t.edge(TianshuSwd4.K_RMB):
		sub = 0
		Game.play_sound(0x1f)
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC):
		sub = 0
		Game.play_sound(0x1f)
	_cycle(nd, 1)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_do_take(nd)
	if t.rep(TianshuSwd4.K_LMB) and t.in_open(OX + 0x37, OY + 8, OX + 0x142, OY + 0x102):
		_do_take(nd)


## 0x4e1f95: 撤下光标位置的妖怪 (回到闲置); 成功后 cnt == 1 或槽 0 空 → 0x4e74b0 + 光标 1, 否则 0x4e73a0
func _do_take(nd: Dictionary) -> void:
	var k := occ_of(nd, sel)
	if k != 0 and take(nd, k) == 1:
		if int(nd.cnt) == 1 or int(Sw4Facility.slot(nd, 0)[0]) == 0:
			Sw4Facility.promote(nd)
			sel = 1
		else:
			Sw4Facility.compact(nd)
	sub = 0
	Game.play_sound(0x1e)


## 子状态 2: 放入 (0x4e217e)
func _tick_put() -> void:
	var nd := _node()
	if nd.is_empty():
		return
	_hover_pos(nd, 0)
	if t.edge(TianshuSwd4.K_RMB):
		sub = 0
		Game.play_sound(0x1f)
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC):
		sub = 0
		Game.play_sound(0x1f)
	_cycle(nd, 0)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		if _do_put(nd, true):
			return
	if t.rep(TianshuSwd4.K_LMB) and t.in_open(OX + 0x37, OY + 8, OX + 0x142, OY + 0x102):
		_do_put(nd, false)


## 0x4e255a / 0x4e276b: 光标位置空 → 未满就放入, 满了「超過目前容納值!!」; 有妖怪 → 0x4f30c0 换下再放入。返回 true = 本帧结束
func _do_put(nd: Dictionary, kb: bool) -> bool:
	var src := nth_idle(row + top)
	if src.is_empty():   # 原版不检查 (会崩); 这里什么都不做
		return true
	var k := occ_of(nd, sel)
	if k == 0:
		if int(nd.cnt) < int(nd.cap):
			add_to(nd, sel, src[0], int(src[1]))
			Game.play_sound(0x1e)
		else:
			t.popup(MSG_FULL, 0xe0, 0xb0, 0x108, 0x40, 0, 0)
			Game.play_sound(0x27)
		row = 0
		sub = 0
		return true
	if take(nd, k) != 0:
		add_to(nd, sel, src[0], int(src[1]))
		sub = 0
		row = 0
		Game.play_sound(0x1e)
		return true
	if kb:
		t.popup(MSG_SWAP, 0xe0, 0xb0, 0x108, 0x40, 0, 0)
	else:
		t.hint = MSG_SWAP_HINT
	row = 0
	sub = 0
	Game.play_sound(0x27)
	return not kb   # 键盘失败路径原版落到下面的鼠标判断


# ================= 绘制 0x4e3120 =================

static func _t(ci: CanvasItem, s: String, x: float, y: float, fsz: int, pal: int, flags := 1, shadow := Color(0, 0, 0)) -> void:
	TianshuSwd4.text(ci, s, Vector2(x, y), fsz, Sw4Ui.pal(pal), flags, 0, shadow)


## 画两次 (x, x+1)
static func _t2(ci: CanvasItem, s: String, x: float, y: float, fsz: int, pal: int) -> void:
	_t(ci, s, x, y, fsz, pal)
	_t(ci, s, x + 1, y, fsz, pal)


func draw(ci: CanvasItem) -> void:
	var nd := _node()
	if nd.is_empty():
		return
	_ensure_ov()
	Sw4Ui.act(ci, UI, 11, Vector2(LX, LY))
	Sw4Ui.act(ci, UI, 24, Vector2(OX, OY))
	Sw4Ui.act(ci, UI, 5, Vector2(LX + 0xbc, LY + 0x3a))
	if count != 0:   # 0x428200(x, y, 11, h, 0x969b5f23, 2) 滑块 (模式 2 含义未确认, 按半透明填充)
		var col := Color8(0x9b, 0x5f, 0x23, 0x96)
		if count > 12:
			ci.draw_rect(Rect2(LX + 0xc2, LY + 0x58 + int(top * 0x104 / count), 11, int(0xc30 / count)), col)
		else:
			ci.draw_rect(Rect2(LX + 0xc2, LY + 0x58, 11, 0x104), col)
	_t(ci, "閒置居民清單", LX + 0x32, LY + 0x15, 16, 20, 0x10)
	if int(nd.cnt) != 0 and row == 0:
		_t(ci, "退出配置", LX + 0x21, LY + 0x3a, 12, 24, 0x10, Sw4Ui.pal(25))
	else:
		_t(ci, "退出配置", LX + 0x21, LY + 0x3a, 12, 0, 0x10, Sw4Ui.pal(23))
	if not (count == 0 and int(nd.cnt) == 0) and row != 0:   # 0x49a9e0(x, y, 160, 25, 0x78ffffff)
		_glow(ci, Rect2(LX + 0x14, LY + 0x4b + 25 * (row - 1), 0xa0, 0x19))
	var live := {}
	_draw_array(ci, nd, live)
	_draw_list(ci, nd, live)
	for key in _actors.keys():
		if not live.has(key):
			(_actors[key][0] as Node).queue_free()
			_actors.erase(key)
	if sub > 0:
		_draw_preview(ci, nd)
		_step_pulse()
		if POS_BOX.has(sel):
			_box(ci, Vector2(OX, OY) + POS_BOX[sel], 0x57, 0x5a)


## 0x49a9e0 光棒 (ACT 9043 动作 1 拉伸, 色 0x78ffffff)
static func _glow(ci: CanvasItem, r: Rect2) -> void:
	var f := UiAct.frame(9043, 1, 0)
	var c := Color(1, 1, 1, 0x78 / 255.0)
	if f.is_empty() or f.tex == null:
		ci.draw_rect(r, c)
		return
	var src: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	ci.draw_texture_rect_region(f.tex, r, src, c)


## 0x48e2a0 的呼吸: 增方向 += 0.005 到 ≥ 0.05 → 置 0.05 改减; 减方向 −= 0.005 到 < 0 → 置 0 改增
func _step_pulse() -> void:
	if _pulse_up:
		_pulse += 0.005
		if _pulse >= 0.05:
			_pulse = 0.05
			_pulse_up = false
	else:
		_pulse -= 0.005
		if _pulse < 0.0:
			_pulse = 0.0
			_pulse_up = true


## 0x48e2a0(x, y, w, h, 色): ACT 9003 动作 0 缩放 (w/帧宽 + p, h/帧高 + p), 中心 (x, y), 固定色 0x96ffffff (色参数不用)
func _box(ci: CanvasItem, c: Vector2, w: float, h: float) -> void:
	var f := UiAct.frame(9003, 0, 0)
	if f.is_empty() or f.tex == null:
		return
	var r: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	var s := Vector2(w / r.size.x + _pulse, h / r.size.y + _pulse)
	ci.draw_set_transform(c, 0, s)
	ci.draw_texture_rect_region(f.tex, Rect2(f.pd as Vector2, r.size), r, Color(1, 1, 1, 0x96 / 255.0))
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## 0x4e4570 阵面板
func _draw_array(ci: CanvasItem, nd: Dictionary, live: Dictionary) -> void:
	_t(ci, "主護駕", OX + 0x2c, OY + 0x10c, 16, 20, 0x10)
	var lead := int(Sw4Facility.slot(nd, 0)[0]) if int(nd.cap) > 0 else 0
	if lead != 0:
		var r := rec(lead)
		_t2(ci, str(r.name), OX + 0x6c, OY + 0x10c, 16, 18)
	for i in 2:
		Sw4Ui.act(ci, 9081, i, Vector2(OX + 0x2c, OY + 0x121 + 15 * i))
	Sw4Ui.act(ci, 9081, 2, Vector2(OX + 0xc8, OY + 0x121))
	for k in range(3, 6):
		_t2(ci, LABELS[k], OX + 0x2c, OY + 0x12d + 15 * (k - 1), 14, 23)
	for k in range(6, 8):
		_t2(ci, LABELS[k], OX + 0xc8, OY + 0x12d + 15 * (k - 4), 14, 23)
	var g := gs_of(nd)
	if not g.is_empty():
		var vals := [["hp", 0x54, 0x128], ["mp", 0x54, 0x137], ["atk", 0x54, 0x14b], ["def", 0x54, 0x15a], ["de", 0x54, 0x169],
			["sp", 0xf0, 0x128], ["matk", 0xf0, 0x14b], ["mdef", 0xf0, 0x15a]]
		for e in vals:
			_t2(ci, "%d" % int(g[e[0]]), OX + int(e[1]), OY + int(e[2]), 12, 16)
	# 3D: 每个有妖怪的槽, ACT = 妖怪号 动作 0x32, ×3, 位置号 → (x, y, 2500), 偏航 −5
	for j in int(nd.cap):
		var s := Sw4Facility.slot(nd, j)
		if int(s[0]) == 0:
			continue
		var p2: Vector2 = POS_3D.get(int(s[2]), Vector2.ZERO)
		_model("s%d" % j, int(s[0]), Vector3(p2.x, p2.y, 2500), -5.0, 3.0, live)


## 0x4e5400 闲置居民列表 (每帧重算 count) + 资料卡
func _draw_list(ci: CanvasItem, nd: Dictionary, live: Dictionary) -> void:
	count = 0
	for h in State.sw4_fac:
		if int(h.type) >= 4:
			continue
		for j in int(h.cap):
			var s := Sw4Facility.slot(h, j)
			if int(s[0]) == 0 or int(s[1]) != 0 or int(s[0]) == NO_LIST:
				continue
			if count >= top and count < top + 12:
				var r := rec(int(s[0]))
				var y := LY + 0x53 + 25 * (count - top)
				_t(ci, "%-8s" % str(r.name), LX + 0x21, y, 16, 18)
				_t(ci, "%-8s" % str(r.name), LX + 0x22, y, 16, 18)
				if sub == 0 and count + 1 == row + top:
					hov = int(s[0])
					_card(ci, Vector2(BX, BY), r)
					_model("card", int(s[0]), Vector3(6000, 700, 1800), -15.0, 4.0, live)
			count += 1
	if sub > 0 and dbg:   # [0xee0854] 调试卡: 位置号 == 光标的那只, 画在 (LX − 10, LY), 无 3D
		for j in int(nd.cap):
			var s := Sw4Facility.slot(nd, j)
			if int(s[2]) == sel:
				_card(ci, Vector2(LX - 10, LY), rec(int(s[0])))
				break


## 资料卡 (0x4e56c2.. / 0x4e6579..): 以 b 为原点
func _card(ci: CanvasItem, b: Vector2, r: Dictionary) -> void:
	Sw4Ui.act(ci, UI, 0x11, b)
	var hp := int(r.hp)
	if int(r.sub) == 0x82:
		hp = int(hp / 10)
	_t2(ci, str(r.name), b.x + 0x1e, b.y + 0x12, 16, 18)
	Sw4Ui.act(ci, 9098, 9 if int(r.sub) == 0x82 else int(r.sub) - 0x6e, b + Vector2(0x4b, 0x32))
	_t2(ci, race_name(int(r.sub)), b.x + 0x69, b.y + 0x3a, 16, 15)
	_t2(ci, "%2d級" % int(r.level), b.x + 0x1e, b.y + 0x3a, 16, 15)
	for i in 3:
		Sw4Ui.act(ci, 9081, i, b + Vector2(0x1e, 0x55 + 20 * i))
	var top3 := [hp, int(r.mp), int(r.sp)]
	for i in 3:
		_t2(ci, "%d" % top3[i], b.x + 0x46, b.y + 0x5c + 20 * i, 12, 15)
	var mid := [int(r.atk), int(r.def), int(r.de), int(r.matk), int(r.mdef)]
	for i in 5:
		_t2(ci, LABELS[3 + i], b.x + 0x1e, b.y + 0xa0 + 20 * i, 14, 25)
		_t2(ci, "%d" % mid[i], b.x + 0x46, b.y + 0xa2 + 20 * i, 12, 15)
	for i in 4:
		_t2(ci, LABELS[9 + i], b.x + 0x1e, b.y + 0x10e + 20 * i, 14, 17)
		_t2(ci, "%d" % int(r.sk[i]), b.x + 0x46, b.y + 0x110 + 20 * i, 12, 15)


## 0x4e34b0 能力变化预览 (子状态 > 0)
func _draw_preview(ci: CanvasItem, nd: Dictionary) -> void:
	var nr := rec(0)
	if sub == 2:
		if hov == 0:
			return
		nr = rec(hov)
	var occ := occ_of(nd, sel)
	var succ := -1
	if sub == 1 and sel == 1:
		succ = successor(nd)
		nr = rec(int(Sw4Facility.slot(nd, succ)[0]) if succ < int(nd.cap) else 0)
	var orr := rec(int(Sw4Facility.slot(nd, occ - 1)[0])) if occ != 0 else rec(0)
	var c := gs_of(nd)
	if c.is_empty():
		c = _blank_gs()
	var d := 1 if occ == 1 else 4
	var nde := int(nr.de) if d == 1 else 0
	var ode := int(orr.de) if d == 1 else 0
	var p := {}
	for f in ["hp", "mp", "sp", "atk", "def", "matk", "mdef", "mhit"]:
		p[f] = int(c[f]) + int(int(nr[f]) / d) - int(int(orr[f]) / d)
	p.de = (int(c.spd) + nde - ode) & 0xff
	if occ == 1:
		if sub == 1 and succ < int(nd.cap) and int(Sw4Facility.slot(nd, succ)[0]) != 0:
			for f in ["hp", "mp", "sp", "atk", "def", "matk", "mdef", "mhit"]:
				p[f] = int(p[f]) - int(int(nr[f]) / 4)
		_t(ci, str(nr.name), OX + 0xc6, OY + 0x10c, 16, 22)
		_t(ci, str(nr.name), OX + 0xc7, OY + 0x10c, 16, 22)
	# [字段, 当前值, 箭头 x, 箭头 y, 数字 x, 数字 y]
	var rows := [["hp", int(c.hp), 0x76, 0x11f, 0x8f, 0x128], ["mp", int(c.mp), 0x76, 0x12e, 0x8f, 0x137],
		["atk", int(c.atk), 0x76, 0x142, 0x8f, 0x14b], ["def", int(c.def), 0x76, 0x151, 0x8f, 0x15a],
		["de", int(c.de), 0x76, 0x160, 0x8f, 0x169], ["sp", int(c.sp), 0x113, 0x11f, 0x12c, 0x128],
		["matk", int(c.matk), 0x113, 0x142, 0x12c, 0x14b], ["mdef", int(c.mdef), 0x113, 0x151, 0x12c, 0x15a]]
	for e in rows:
		var v := int(p[e[0]])
		var cur := int(e[1])
		if v == cur:
			continue
		Sw4Ui.act(ci, ICONS, 0x23 if v > cur else 0x24, Vector2(OX + int(e[2]), OY + int(e[3])))
		var s := "%d" % v
		_t(ci, s, OX + int(e[4]), OY + int(e[5]), 12, 15)
		_t(ci, s, OX + int(e[4]) + 1, OY + int(e[5]), 12, 22)
		_t(ci, s, OX + int(e[4]) + 2, OY + int(e[5]), 12, 22)


# ================= 3D (叠加世界 t.ov) =================

## 叠加容器: 离开状态 6 时 (下一帧 st ≠ 6) 自己释放
func _ensure_ov() -> void:
	if is_instance_valid(_ov) or t.ov == null:
		return
	_ov = Node3D.new()
	_ov.name = "Sw4TsArray"
	t.ov.add_child(_ov)
	_actors = {}
	_tree = t.get_tree()
	if not _tree.process_frame.is_connected(_watch):
		_tree.process_frame.connect(_watch)


var _tree: SceneTree


func _watch() -> void:
	if is_instance_valid(t) and t.is_inside_tree() and t.st == 6:
		return
	if _tree and _tree.process_frame.is_connected(_watch):
		_tree.process_frame.disconnect(_watch)
	if is_instance_valid(_ov):
		_ov.queue_free()
	_ov = null
	_actors = {}


## 妖怪模型 (0x4cc780: 缩放 → 枢轴 → 旋转 (rx, ry + 附加, rz) → 平移 (x, y, z)); ACT = 妖怪号 (记录 +0x5c), 动作 0x32。
## 未接: 0x408c20 贴图替换表、记录 0xaa 的挂载模型 (+0x64, 0x430fc0 骨骼矩阵)、0x426710 渲染细节; 投影 = core 叠加镜头 (未确认)
func _model(key: String, m: int, g: Vector3, yaw: float, sc: float, live: Dictionary) -> void:
	if not is_instance_valid(_ov):
		return
	live[key] = true
	if _actors.has(key) and int(_actors[key][1]) == m and is_instance_valid(_actors[key][0]):
		return
	if _actors.has(key) and is_instance_valid(_actors[key][0]):
		(_actors[key][0] as Node).queue_free()
	_actors.erase(key)
	if not FileAccess.file_exists(Game.extracted_dir.path_join("game/actors/act_%d.json" % m)):
		live.erase(key)
		return
	var a := FieldActor.new()
	_ov.add_child(a)
	a.setup(t.field, m, m)
	if a.has_pose(0x32):
		a.play(0x32, true)
	a.set_facing(yaw)
	a.scale = Vector3.ONE * sc
	a.position = t.to_world(g)
	_actors[key] = [a, m]
