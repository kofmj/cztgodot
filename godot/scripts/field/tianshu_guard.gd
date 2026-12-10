class_name TianshuGuard
extends RefCounted
## 鬼神阵「配置」画面 = 天书状态 7 (屋舍详情类型 9 的第 1 个按钮 0x49e403: [0xdde524]=7, [0xddde44]=房舍号, 0x4a3f70 清选中行)
##   输入 0x4a3f78, 绘制 0x4a5811 → 0x4a6638 (下方主护驾面板 + 位置上的 3D 模型) / 0x4a7092 (闲置清单 + 候选资料卡) /
##   0x4a5b2a (模式 1、2 的属性预览); 和工房的配置画面 (0x4b2cf4, TianshuRes.draw_config) 是两套代码。
##
## 数据 (房舍记录): +0x130 位置数 (= 等级), +0x134 已配数, +0x138 起每格 4 字节 = 居民 ID (字) + 位置号 (字节 +2, 1–5)。
##   格子可以有空洞 (迁出 0x4b10f7 只清那一格, 不前移); 放入 0x4a80a4 填第一个空格并记下位置号;
##   第 0 格永远是位置 1 = 主护驾 (第一只只能放位置 1; 主护驾迁出后 0x4a8033 把后面一只提上来)。
##   我们存成 house.gent = [[ID, 位置], …] (长度 = 位置数, 空格 [0, 0]), house.slots 同步成不含空洞的 ID 列表 (战斗用 slots[0] 当主护驾)。
## 位置 1–5: 1 中间 (主护驾), 2 右上, 3 右下, 4 左下, 5 左上; 焦点框中心 / 鼠标判定 90×90 (左面板原点 (7,26), 0x4a5a9a / 0x4a4030)。
## 模式 [0xea31c4]: 0 右边闲置清单 / 1 迁出 (选位置) / 2 放入 (选位置)。焦点位置 [0x4e6f7c], 清单行 [0xea31cc], 顶行 [0xea32d8] (都是全局, 不随开关重置)。

const BUILD := "ui/all_sys/0142_天书_建筑介面/%03d.png"
const HOUSEP := "ui/all_sys/0145_天书_屋舍介面/%03d.png"
const RESP := "ui/all_sys/0143_天书_居民介面/%03d.png"
const COMMON := "ui/all_sys/0144_天书_共用介面/%03d.png"
const ICON := "ui/all_sys/0146_天书_Icon_共用/%03d.png"
const ICON3 := "ui/all_sys/0266_000_命灵体/%03d.png"
const RACE := "ui/all_sys/0134_000_种族分类icon/%03d.png"
const LIST := "ui/all_sys/0081_000_主介面物品/%03d.png"
const FRAME := "ui/all_sys/0153_000_人物介面选择框/000.png"
const ROWS := 16
## 位置 1–5 的焦点框中心 (0x4a5a9a: 原点 (7,26) + (0x104,0xb3) / (0x17a,0x68) / (0x17a,0xfe) / (0x8f,0xfe) / (0x8f,0x68))
const CENTER := [Vector2.ZERO, Vector2(267, 205), Vector2(385, 130), Vector2(385, 280), Vector2(150, 280), Vector2(150, 130)]
## 位置上的模型 (0x4a6d97): 世界 (5300,2450,2200) / (5750,2850,…) / (5750,2150,…) / (4800,2150,…) / (4800,2850,…), ×3 (0x4cdccc), 角度 5,
##   动作 0x32 (取不到帧不画)。按天书相机 (注视 (5800,1230,6000) 俯仰 16° 距离 8250 焦距 1000) 投影成 [脚底 x, 脚底 y, 参考像素高]
##   (参考高按道场 ×4 在深度 4344 时 152 换算)
const SLOT_MODEL := [[], [283, 271, 116], [388, 177, 119], [388, 338, 114], [170, 338, 114], [159, 177, 119]]
## 候选 (清单选中行) 模型 0x4a72cd: 世界 (5700,2200,1600) ×4 (0x4cde50) 角度 −2, 动作 0x32
const CAND_MODEL := [373, 375, 176, -2, [0x32]]
const P14 := Color8(89, 63, 32)
const P15 := Color8(117, 76, 36)
const P16 := Color8(229, 69, 16)
const P17 := Color8(44, 141, 245)
const P19 := Color8(166, 124, 82)
const P23 := Color8(89, 86, 143)
const P24 := Color8(237, 192, 95)
const P25 := Color8(110, 102, 0)

var ts: MenuTianshu
var m: MainMenu
var res: TianshuRes
var house: Dictionary
var cmode := 0               # [0xea31c4]
var csel := 0                # [0xea31cc] 0 = 「退出配置」行
static var ctop := 0         # [0xea32d8]
static var focus := 1        # [0x4e6f7c]
var cand := 0                # [0xea32e0] 清单选中行的居民 ID (绘制时记下, 模式 2 放入的就是它)
var kb := false              # [0xea1c90] 键盘操作过: 鼠标动了才恢复悬停
var _last := Vector2.INF     # [0xea1a40/44]
var _view: UiModelView


func _init(owner: MenuTianshu) -> void:
	ts = owner
	m = owner.m
	res = owner.res


func free_fx() -> void:
	if _view:
		_view.free_all()
	_view = null


func hide_models() -> void:
	if _view:
		_view.set_visible(false)


## 0x49e403 → 0x4a3f70: 只清选中行 (模式 / 顶行 / 焦点位置是全局, 保留上次的)
func open(h: Dictionary) -> void:
	house = h
	entries(h)
	cmode = 0
	csel = 0
	Game.play_sound(0x200)


# ---------------- 数据 ----------------

## 格子表 (长度 = 位置数)。旧存档没有 gent, 或别处 (战斗里护驾阵亡、驱逐居民) 只改了 slots 时按 slots 重建:
##   第 0 格放位置 1, 其余尽量保留原来的位置号, 没有的取 2–5 里第一个空位置
static func entries(h: Dictionary) -> Array:
	var cap := MenuTianshu.house_cap(h)
	var s: Array = h.get("slots", []).map(func(v): return int(v))
	var g: Array = h.get("gent", [])
	var ids: Array = g.filter(func(e): return int(e[0]) != 0).map(func(e): return int(e[0]))
	if ids != s:
		var old := g.duplicate(true)
		g = []
		var taken := {}
		for i in s.size():
			var pos := 1 if i == 0 else 0
			if i > 0:
				for e in old:
					if int(e[0]) == int(s[i]) and int(e[1]) > 1 and not taken.has(int(e[1])):
						pos = int(e[1])
						e[0] = 0
						break
				for p in range(2, 6):
					if pos == 0 and not taken.has(p):
						pos = p
			taken[pos] = true
			g.append([int(s[i]), pos])
	while g.size() < cap:
		g.append([0, 0])
	h.gent = g
	return g


static func _sync(h: Dictionary) -> void:
	h.slots = (h.gent as Array).filter(func(e): return int(e[0]) != 0).map(func(e): return int(e[0]))


static func count_of(h: Dictionary) -> int:   # +0x134
	return entries(h).filter(func(e): return int(e[0]) != 0).size()


## 位置 pos 上的格子下标 +1 (没有 = 0); 原版循环 +0x130 个格子比 +0x13a
static func slot_at(h: Dictionary, pos: int) -> int:
	var g := entries(h)
	for i in g.size():
		if int(g[i][1]) == pos:
			return i + 1
	return 0


## 0x4b10f7(房舍, k): 清第 k 格 (1 起; 不前移), 已配数 −1; 再把那个居民的所属房舍清 0 —— 找到居民才返回 true
static func remove(h: Dictionary, k: int) -> bool:
	var g := entries(h)
	var id := 0
	if k >= 1 and k <= g.size() and int(g[k - 1][0]) != 0:
		id = int(g[k - 1][0])
		g[k - 1] = [0, 0]
		_sync(h)
	if id == 0:
		return false
	for r in State.ts_residents:
		if int(r.id) == id and int(r.house) == int(h.seq):
			r.house = 0
			return true
	return false


## 0x4a80a4(房舍, 位置, 居民): 放进第一个空格 (都满就什么都不做), 居民的所属房舍 = 这一座, 记下位置号, 已配数 +1
static func place(h: Dictionary, pos: int, r: Dictionary) -> void:
	var g := entries(h)
	for i in g.size():
		if int(g[i][0]) == 0:
			g[i] = [int(r.id), pos]
			r.house = int(h.seq)
			_sync(h)
			return


## 0x4a8033 / 0x4a5bf4 的取法: 从第 1 格起找第一只「后面一格是空的或已是最后一格」的 (位置数 ≤ 1 时取第 1 格; 找不到 = 位置数)
static func promote_index(h: Dictionary) -> int:
	var g := entries(h)
	var cap := g.size()
	if cap <= 1:
		return 1
	for i in range(1, cap):
		if int(g[i][0]) == 0:
			continue
		var nxt := int(g[i + 1][0]) if i + 1 < cap else 0
		if nxt == 0 or i + 1 == cap:
			return i
	return cap


## 0x4a8033: 第 0 格空了 (主护驾迁出) 就把 promote_index 那只搬到第 0 格、位置 1
static func fixup(h: Dictionary) -> bool:
	var g := entries(h)
	if g.is_empty() or int(g[0][0]) != 0 or g.size() <= 1:
		return false
	var k := promote_index(h)
	if k >= g.size():
		return false
	g[0] = [int(g[k][0]), 1]
	g[k] = [0, 0]
	_sync(h)
	return true


## 0x4a7fe0: 从第 0 格起往后走一遍, 遇到空格就把下一格 (居民 ID + 位置号) 挪进来; 下一格也空、或已到最后一格就停
static func compact(h: Dictionary) -> void:
	var g := entries(h)
	for i in g.size():
		if int(g[i][0]) != 0:
			continue
		if i + 1 >= g.size() or int(g[i + 1][0]) == 0:
			break
		g[i] = g[i + 1].duplicate()
		g[i + 1] = [0, 0]
	_sync(h)


## 0x4b132f(鬼神阵序号): 护驾阵亡。在居民链表里从头找「ID = 第 0 格、所属房舍 = 这一座」的居民, 找不到就什么都不改 (返回 false);
##   找到: 已配数 −1, 清第 0 格 → 0x4a8033 递补 (fixup) → 0x4a7fe0 往前挪 (compact) → 0x4a54c7 重算护驾记录 → 从链表删除这个居民
static func guard_down(h: Dictionary) -> bool:
	var g := entries(h)
	if g.is_empty():
		return false
	var id := int(g[0][0])
	var victim: Variant = null
	for r in State.ts_residents:
		if int(r.id) == id and int(r.house) == int(h.seq):
			victim = r
			break
	if victim == null:
		return false
	g[0] = [0, 0]
	_sync(h)
	fixup(h)
	compact(h)
	State.ts_residents.erase(victim)
	return true


## 0x4a54c7 的护驾记录 (战斗用): 第 0 格的资料为底 (第 0 格空 = 整条记录为 0 → 清单显示没有护驾);
##   第 1–4 格 (按格子下标, 空格算 0) 每只各自整除后再加: 生命 /4 (+0x2c, 双字)、灵力 /4、体力 /4、攻 /10、防 /12、仙攻 /24、仙防 /15 (都是字);
##   速度 /13 写到 +0x70 (战斗读的是 +0x72, 不生效), 记录 +0x78 恒为 0 (读档 0x4037b2 不写它)
static func guard_record(h: Dictionary, obj_fn: Callable) -> Dictionary:
	var g := entries(h)
	if g.is_empty() or int(g[0][0]) == 0:
		return {}
	var r: Dictionary = (obj_fn.call(int(g[0][0])) as Dictionary).duplicate(true)
	r["_id"] = int(g[0][0])
	var div := {"hp": 4, "mp": 4, "sp": 4, "atk": 10, "def": 12, "matk": 24, "mdef": 15}
	for key in div:
		var v := int(r.get(key, 0))
		for i in range(1, mini(5, g.size())):
			if int(g[i][0]) != 0:
				v += int((obj_fn.call(int(g[i][0])) as Dictionary).get(key, 0)) / int(div[key])
		r[key] = v if key == "hp" else _w(v)
	return r


## 0x4a7f5e: 前「已配数」个格子的位置号记为占用, 返回 1..位置数 里第一个没占用的; 都占了返回已配数
##   (原版只看前 +0x134 格, 空洞后面的格子不算; 照搬)
static func free_pos(h: Dictionary) -> int:
	var g := entries(h)
	var n := count_of(h)
	var used := {}
	for i in mini(n, g.size()):
		used[int(g[i][1])] = true
	for p in range(1, g.size() + 1):
		if not used.has(p):
			return p
	return n


func _beast(id: int) -> Dictionary:
	return res.beast(id) if id != 0 else {}


## 0x4a54c7: 护驾记录 = 第 0 格的资料, 生命 / 灵力 / 体力 / 攻 / 防 / 速 / 仙攻 / 仙防 加上第 1–4 格各自整除后的值
##   (除数 4 4 4 10 12 13 24 15, 每只分别取整再加); 速度加到记录 +0x70 (原版画面显示的「速度」), 原本的速度 +0x72 不变
func record(h: Dictionary) -> Dictionary:
	var g := entries(h)
	var e: Array = []
	for i in 5:
		e.append(_beast(int(g[i][0])) if i < g.size() else {})
	var div := {"hp": 4, "mp": 4, "sp": 4, "atk": 10, "def": 12, "spd": 13, "matk": 24, "mdef": 15}
	var r := {}
	for key in div:
		var v := int(e[0].get(key, 0))
		for i in range(1, 5):
			v += int(e[i].get(key, 0)) / int(div[key])
		r[key] = v
	r["spd70"] = r.spd
	r["spd72"] = int(e[0].get("spd", 0))
	return r


static func _w(v: int) -> int:   # 字 (16 位有符号) 运算
	return ((v + 32768) % 65536 + 65536) % 65536 - 32768


func _stat(id: int) -> Dictionary:
	var b := _beast(id)
	return {"hp": int(b.get("hp", 0)), "mp": int(b.get("mp", 0)), "sp": int(b.get("sp", 0)), "atk": int(b.get("atk", 0)),
		"def": int(b.get("def", 0)), "spd": int(b.get("spd", 0)), "matk": int(b.get("matk", 0)), "mdef": int(b.get("mdef", 0)),
		"name": str(b.get("name", ""))}


## 0x4a5b2a 的预览: 返回 {} = 不画; 否则 {cur, res, name (主护驾那格时画, 否则 null)}
func preview() -> Dictionary:
	var h := house
	var g := entries(h)
	var cb := _stat(0)
	if cmode == 2:
		if cand == 0:
			return {}
		cb = _stat(cand)
	var kf := slot_at(h, focus)
	if cmode == 1 and focus == 1:
		var k := promote_index(h)
		cb = _stat(int(g[k][0]) if k < g.size() else 0)
	var old := _stat(int(g[kf - 1][0]) if kf else 0)
	var cur := record(h)
	if kf != 1:
		cb.atk = _w(cb.atk / 10)
		old.atk = _w(old.atk / 10)
		cb.spd = _w(cb.spd / 13)
		old.spd = _w(old.spd / 13)
		cb.mdef = _w(cb.mdef / 15)
		old.mdef = _w(old.mdef / 15)
	var r := {}
	r.hp = cur.hp - old.hp / 4 + cb.hp / 4
	r.mp = _w(cb.mp / 4 - old.mp / 4 + cur.mp)
	r.sp = _w(cb.sp / 4 - old.sp / 4 + cur.sp)
	r.atk = _w(cur.atk - old.atk + cb.atk)
	r.def = _w(cb.def / 12 - old.def / 12 + cur.def)
	r.spd = _w(cur.spd70 - old.spd + cb.spd)
	r.matk = _w(cb.matk / 24 - old.matk / 24 + cur.matk)
	r.mdef = _w(cur.mdef - old.mdef + cb.mdef)
	var name: Variant = null
	if kf == 1:
		var k := promote_index(h)
		var pid := int(g[k][0]) if k < g.size() else 0
		if cmode == 1 and pid != 0:
			cb = _stat(pid)
			r.hp += cb.hp / -4
			r.mp = _w(r.mp + cb.mp / -4)
			r.sp = _w(r.sp + cb.sp / -4)
			r.atk = _w(r.atk + cb.atk / -4)
			r.def = _w(r.def + cb.def / -4)
			r.spd = _w(r.spd + cb.spd * -3 / 100)
			r.matk = _w(r.matk + cb.matk / -4)
			r.mdef = _w(r.mdef + cb.mdef / -4)
		name = cb.name
	return {"cur": cur, "res": r, "name": name}


# ---------------- 绘制 (0x4a5811) ----------------

func _bold(s: String, p: Vector2, size: int, col: Color) -> void:
	m._text(s, p, size, col)
	m._text(s, p + Vector2(1, 0), size, col)


func draw() -> void:
	var h := house
	var ids := res.idle()
	var n := ids.size()
	var cnt := count_of(h)
	m._img(BUILD % 0, Vector2(560, 67))
	m._img(HOUSEP % 2, Vector2(7, 51))
	m._img(BUILD % 2, Vector2(7, 482))
	m._img(BUILD % 3, Vector2(750, 62))
	if n > 0:
		res._scroll(n, ROWS, 759, 110, 385, ctop)
		m._img(LIST % 3, Vector2(755, 87))
		m._img(LIST % 4, Vector2(755, 500))
	_bold("闲置居民清单", Vector2(592, 82), 18, P19)
	if cnt != 0 and csel == 0:
		res._outline("退出配置", Vector2(593, 120), 12, P24, P25)
	else:
		res._outline("退出配置", Vector2(593, 120), 12, Color.WHITE, P23)
	if (n != 0 or cnt != 0) and csel != 0:
		m._c.draw_rect(Rect2(580, 107 + 25 * csel, 160, 25), Color(1, 1, 1, 0x78 / 255.0))
	_draw_panel(h)
	var card := _draw_list(ids)
	# 3D: 位置上的模型画在资料卡之前 (被卡盖住), 候选模型画在卡上
	if _view == null:
		_view = UiModelView.new(m._c, m.field)
	_view.set_visible(true)
	var mods: Array = []
	if card:
		mods.append([cand] + CAND_MODEL)
	else:
		for e in entries(h):
			if int(e[0]) != 0 and int(e[1]) >= 1 and int(e[1]) <= 5:
				mods.append([int(e[0])] + SLOT_MODEL[int(e[1])] + [5, [0x32]])
	_view.set_models(mods)
	if cmode > 0:
		_draw_preview()
		var fr: Texture2D = m.tex(FRAME)
		if fr and focus >= 1 and focus <= 5:
			var kx := fr.get_width() / 256.0
			var c: Vector2 = CENTER[focus]
			m._c.draw_texture_rect_region(fr, Rect2(c.x - 45, c.y - 45, 90, 90), Rect2(0, 0, 256 * kx, 136 * kx))


## 0x4a6638: 下方「主护驾」面板 (护驾记录的八项)
func _draw_panel(h: Dictionary) -> void:
	m._img(COMMON % 6, Vector2(42, 369))
	m._img(COMMON % 7, Vector2(97, 369))
	_bold("主护驾", Vector2(51, 369), 16, P15)
	var g := entries(h)
	if not g.is_empty() and int(g[0][0]) != 0:
		_bold(str(_beast(int(g[0][0])).get("name", "")), Vector2(125, 369), 16, P15)
	for k in 3:
		m._img(ICON3 % (k + 1), Vector2(51 + 156 * k, 390))
	for k in 3:
		_bold(["攻击:", "防御:", "速度:"][k], Vector2(51 + 156 * k, 425), 14, P14)
	for k in 2:
		_bold(["仙攻:", "仙防:"][k], Vector2(51 + 156 * k, 447), 14, P14)
	var r := record(h)
	var vals := [[r.hp, 91, 397], [r.mp, 247, 397], [r.sp, 403, 397], [r.atk, 91, 426], [r.def, 247, 426], [r.spd70, 403, 426],
		[r.matk, 91, 449], [r.mdef, 247, 449]]
	for v in vals:
		_bold("%d" % int(v[0]), Vector2(v[1], v[2]), 12, P15)


## 0x4a7092: 闲置清单 (行 y = 140+25r, 色 15) + 模式 0 选中行的资料卡; 返回是否画了资料卡
func _draw_list(ids: Array) -> bool:
	var card := false
	for i in range(ctop, mini(ctop + ROWS, ids.size())):
		_bold("%-8s" % str(_beast(int(ids[i].id)).get("name", "")), Vector2(593, 140 + 25 * (i - ctop)), 16, P15)
		if cmode == 0 and i + 1 == ctop + csel:
			cand = int(ids[i].id)
			_draw_card(cand)
			card = true
	return card


## 选中行的资料卡: 0143/003 (114,52) 起 (原点 [0x4e6f90/94])
func _draw_card(id: int) -> void:
	var b := _beast(id)
	m._img(RESP % 3, Vector2(114, 52))
	_bold(str(b.get("name", "")), Vector2(147, 65), 16, P15)
	var rt := int(b.get("race_tab", 0))
	m._img(RACE % rt, Vector2(212, 90))
	_bold(str(TianshuRes._races[rt]) if rt < TianshuRes._races.size() else "", Vector2(242, 97), 16, P15)
	_bold("%2d" % int(b.get("level", 0)), Vector2(144, 97), 16, P15)
	_bold("级", Vector2(164, 97), 16, P14)
	_bold("属性:", Vector2(144, 122), 14, P14)
	_bold(str(b.get("elem", "无")), Vector2(184, 122), 14, P15)
	var hp := int(b.get("hp", 0))
	if int(b.get("sub", 0)) == 0x78:   # 0x4a7131: 魔王 (类 0x78) 生命显示 /10
		hp /= 10
	var bars := [[hp, 137, 146], [int(b.get("mp", 0)), 157, 168], [int(b.get("sp", 0)), 180, 190]]
	for k in 3:
		m._img(ICON3 % (k + 1), Vector2(144, bars[k][1]))
		_bold("%d" % int(bars[k][0]), Vector2(184, bars[k][2]), 12, P15)
	var st := [["攻击:", "atk"], ["防御:", "def"], ["速度:", "spd"], ["仙攻:", "matk"], ["仙防:", "mdef"]]
	for k in 5:
		_bold(st[k][0], Vector2(144, 212 + 22 * k), 14, P25)
		_bold("%d" % int(b.get(st[k][1], 0)), Vector2(184, 214 + 22 * k), 12, P15)
	for j in 4:
		_bold(TianshuRes.CRAFT[j] + ":", Vector2(144, 322 + 22 * j), 14, P25)
		_bold("%d" % res.craft(id, j), Vector2(184, 324 + 22 * j), 12, P15)


## 0x4a5b2a: 有变化的项画箭头 0146/007 (增, 色 17) / 008 (减, 色 16) + 新值; 主护驾那格画候选 / 递补者名字 (225,369)
func _draw_preview() -> void:
	var pv := preview()
	if pv.is_empty():
		return
	if pv.name != null:
		_bold(str(pv.name), Vector2(225, 369), 16, P23)
	var cur: Dictionary = pv.cur
	var r: Dictionary = pv.res
	var rows := [[r.hp, cur.hp, 125, 388, 150, 397], [r.mp, cur.mp, 282, 388, 307, 397], [r.sp, cur.sp, 438, 388, 463, 397],
		[r.atk, cur.atk, 125, 417, 150, 426], [r.def, cur.def, 282, 417, 307, 426], [r.spd, cur.spd70, 438, 417, 463, 426],
		[r.matk, cur.matk, 125, 440, 150, 449], [r.mdef, cur.mdef, 282, 440, 307, 449]]
	for e in rows:
		if int(e[0]) == int(e[1]):
			continue
		var up := int(e[0]) > int(e[1])
		m._img(ICON % (7 if up else 8), Vector2(e[2], e[3]))
		_bold("%d" % int(e[0]), Vector2(e[4], e[5]), 12, P17 if up else P16)


# ---------------- 输入 (0x4a3f78) ----------------

func _vis(n: int) -> int:   # [esp+0x10] = min(16, 清单数 − 顶行)
	return mini(ROWS, n - ctop)


## 鼠标在左面板的哪个位置框里 (0 = 不在); 位置 2–5 要 ok_others
func _slot_hit(p: Vector2, ok_others: bool) -> int:
	if p.x > 222 and p.x < 312 and p.y > 160 and p.y < 250:
		return 1
	if not ok_others:
		return 0
	for k in [5, 2, 4, 3]:
		var c: Vector2 = CENTER[k]
		if p.x > c.x - 45 and p.x < c.x + 45 and p.y > c.y - 45 and p.y < c.y + 45:
			return k
	return 0


func _exit() -> void:   # 0x49b838: 回屋舍详情
	ts.mode = ""
	ts._hint = ""
	csel = 0
	hide_models()
	Game.play_sound(0x202)


func _to_remove() -> void:   # 选「退出配置」: 没配任何妖魔 → 0x20e; 否则模式 1, 焦点 = 第一个空位置 −1 (0 → 1)
	if count_of(house) == 0:
		Game.play_sound(0x20e)
		return
	cmode = 1
	focus = free_pos(house) - 1
	if focus == 0:
		focus = 1
	Game.play_sound(0x200)


func _confirm0() -> void:
	if csel == 0:
		_to_remove()
	else:
		cmode = 2
		focus = free_pos(house)
		Game.play_sound(0x200)


## 模式 2 确认 (键盘 0x4a43dc / 点清单行 0x4a453b / 点左面板 0x4a465f): 位置上有妖魔 → 换下再放; 没有 → 还有空格才放
##   box: 换不下时弹框 (键盘 / 清单行) 还是只写提示行 (点左面板)
func _confirm2(box: bool) -> void:
	var ids := res.idle()
	var i := ctop + csel - 1
	var r: Dictionary = ids[i] if i >= 0 and i < ids.size() else {}
	var k := slot_at(house, focus)
	csel = 0
	cmode = 0
	if k != 0:
		if remove(house, k) and not r.is_empty():
			place(house, focus, r)
			Game.play_sound(0x200)
		else:
			if box:
				m._say("交换怪物发生错误!!")
			else:
				ts._hint = "交换怪物发生错误"
			Game.play_sound(0x20e)
		return
	if count_of(house) < entries(house).size():
		if not r.is_empty():
			place(house, focus, r)
		Game.play_sound(0x200)
	else:
		m._say("超过目前容纳值!!")
		Game.play_sound(0x20e)


## 模式 1 确认 (0x4a4b3b / 点左面板 0x4a4c01): 迁出焦点位置上的妖魔; 只剩 1 只或第 0 格空了 → 0x4a8033 递补, 焦点回 1
func _confirm1() -> void:
	var k := slot_at(house, focus)
	if k != 0 and remove(house, k):
		var g := entries(house)
		if count_of(house) == 1 or int(g[0][0]) == 0:
			fixup(house)
			focus = 1
	cmode = 0
	Game.play_sound(0x200)


func _step(d: int, lock: int) -> void:   # 方向: 焦点 1–5 循环; 已配数 == lock 时固定在 1
	focus += d
	if focus < 1:
		focus = 5
	elif focus > 5:
		focus = 1
	if count_of(house) == lock:
		focus = 1
	Game.play_sound(0x201)
	kb = true


func key(code: int) -> bool:
	var n := res.idle().size()
	match cmode:
		0:
			match code:
				KEY_ESCAPE, KEY_CTRL:
					_exit()
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
					_confirm0()
				KEY_UP:
					csel -= 1
					if csel < 1:
						ctop -= 1
						csel = 1
						if ctop < 0:
							ctop = 0
							csel = 0
					kb = true
					Game.play_sound(0x201)
				KEY_DOWN:
					_down(n)
					kb = true
					Game.play_sound(0x201)
				KEY_PAGEUP:
					_pgup()
				KEY_PAGEDOWN:
					_pgdn(n)
				KEY_END:
					kb = true
					if n > ROWS:
						csel = ROWS
						ctop = n - ROWS
					else:
						csel = n
					Game.play_sound(0x212)
				KEY_HOME:
					ctop = 0
					kb = true
					csel = 1
					Game.play_sound(0x212)
		_:
			match code:
				KEY_ESCAPE, KEY_CTRL:
					cmode = 0
					Game.play_sound(0x202)
				KEY_LEFT, KEY_DOWN:   # 0x86 / 0x89 (/ 摇杆 0x104 / 0x107): 焦点 −1
					_step(-1, 1 if cmode == 1 else 0)
				KEY_RIGHT, KEY_UP:    # 0x87 / 0x88 (/ 0x105 / 0x106): 焦点 +1
					_step(1, 1 if cmode == 1 else 0)
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
					if cmode == 1:
						_confirm1()
					else:
						_confirm2(true)
	return true


func _down(n: int) -> void:
	csel += 1
	if csel > ROWS:
		ctop = mini(ctop + 1, n - ROWS)
		csel = ROWS
	if csel + ctop > n:
		csel = n - ctop


func _pgup() -> void:   # 0x9a / 滚轮上
	if ctop == 0:
		csel = 1
		kb = true
	elif ctop > 0:
		ctop = maxi(ctop - ROWS, 0)
	Game.play_sound(0x212)


func _pgdn(n: int) -> void:   # 0x9b / 滚轮下
	if n - ctop <= ROWS:
		csel = n - ctop
		kb = true
	else:
		ctop += ROWS
		if n - ctop < ROWS:
			ctop = n - ROWS
	Game.play_sound(0x212)


func right_click() -> void:   # 0x101: 模式 0 同取消键 (离开), 模式 1 / 2 回模式 0
	if cmode == 0:
		_exit()
	else:
		cmode = 0
		Game.play_sound(0x202)


func wheel(up: bool) -> void:   # 只在模式 0 (0x40ec05 → [esp+0x14] / [esp+0x18] 同 PgUp / PgDn)
	if cmode != 0:
		return
	if up:
		_pgup()
	else:
		_pgdn(res.idle().size())


func mouse(p: Vector2, clicked: bool) -> void:
	# 0x4a3fc2: 鼠标动了 —— 键盘操作过就先只清标志, 否则记下位置; 标志清掉前不做悬停
	if p != _last:
		if kb:
			kb = false
		else:
			_last = p
	var n := res.idle().size()
	var cnt := count_of(house)
	match cmode:
		0:
			if not kb and p.x > 580 and p.x < 740:
				for s in range(0, _vis(n) + 1):
					if p.y > 117 + 25 * s and p.y < 142 + 25 * s:
						if csel != s:
							csel = s
							Game.play_sound(0x201)
						break
			if not clicked:
				return
			if p.x > 580 and p.x < 740 and p.y > 117 and p.y < 142 and csel == 0:
				_to_remove()
				return
			if p.x > 110 and p.x < 440 and p.y > 90 and p.y < 330:
				csel = 0
				_to_remove()
				return
			if n == 0:
				return
			if p.x > 580 and p.x < 740:
				for s in range(0, _vis(n) + 1):
					if p.y > 117 + 25 * s and p.y < 142 + 25 * s:
						_confirm0()
						return
			_scroll_click(p, n)
		1, 2:
			var hit := 0 if kb else _slot_hit(p, cnt != (1 if cmode == 1 else 0))
			if hit != 0 and hit != focus:
				focus = hit
				Game.play_sound(0x201)
			if not clicked:
				return
			if cmode == 1:
				if p.x > 570 and p.x < 740 and p.y > 142 and p.y < 542:
					cmode = 0
					Game.play_sound(0x202)
				elif p.x > 105 and p.x < 430 and p.y > 85 and p.y < 325:
					_confirm1()
				return
			if p.x > 580 and p.x < 740 and p.y > 117 + 25 * csel and p.y < 142 + 25 * csel:
				_confirm2(true)
			elif p.x > 105 and p.x < 430 and p.y > 85 and p.y < 325:
				_confirm2(false)


## 模式 0 滚动条 (0x4a5083–0x4a51fa): 箭头 ±1 行 (0x201), 滑块上下的槽 = 翻一页 (0x212)
func _scroll_click(p: Vector2, n: int) -> void:
	if p.x < 755:
		return
	if p.y >= 87 and p.x < 775 and p.y < 107:
		csel -= 1
		if csel < 0:
			ctop = maxi(ctop - 1, 0)
			csel = 0
		Game.play_sound(0x201)
		return
	if p.y >= 500 and p.x < 775 and p.y < 520:
		_down(n)
		Game.play_sound(0x201)
		return
	if p.x < 759 or p.x >= 770:
		return
	if p.y >= 110 + (ctop + ROWS) * 385 / n and p.y < 487:
		if n - ctop > ROWS:
			ctop += ROWS
			if n - ctop < ROWS:
				ctop = n - ROWS
		Game.play_sound(0x212)
	elif p.y >= 110 and p.y < 110 + ctop * 385 / n:
		if ctop > 0:
			ctop = maxi(ctop - ROWS, 0)
		Game.play_sound(0x212)
