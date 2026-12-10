class_name TianshuProd
extends RefCounted
## 天书工房生产画面 (機關工房 = 状态 6: 输入 0x4b8a1a, 绘制 0x4b9ed2; 其他工房 2–5 同一套版式; 逆向笔记 re/menu_tianshu_prod.md)
##   清单 = MAPS.DAT 段 9..13 {页签, 旗标, 物品…}, 旗标置位才出现 (extracted/game/tianshu.json → workshops)
##   版式: 清单 0142/0 (560,67), 左面板 0142/1 (7,67), 说明栏 0142/2 (7,464), 滚动条 0142/3 (750,62);
##     工房名 (39,82) / 「可生产武器清单」(592,82) 18px 色 19; 页签 0148 第 20/18 帧 (450+30k, 77), 选中 21/19 帧弹跳;
##     行 (593, 115+25k) 16px, 持有数「%2d」(708, y); 高亮 (580, 112+25k, 160, 25); 能做 = 色 15, 做不了 = 色 20
##     详情: 物品图 (87,145); 「生产需求」(327,112) 两侧括号 0144/6,7 (317,113)/(392,113); 资源图标 x=327, 数值 (363, 139/162/181/203) 12px;
##     技能「冶金/整备/制药/神技」(322, 225+23k) 14px, 需求值 (363, 226+23k); 不足 = 色 16; 特殊需求 (327,332), 名称 (322, 354+22j)
##     「确定生产」按钮 0245 第 9 帧 (悬停 8) (382,419), 文字 (322,424) 12px; 说明 (102,467) 3 行宽 470 (INFO, F1 切换 HELP)
##   生产: 点「确定生产」先检查 (技能 → 资源 → 特殊, 失败的类别拼在一条提示里) 并立即扣 1 份 → 数量框 (0144/0 在 (405,200)):
##     「+」再检查再扣 1 份, 「−」退还 1 份, 上限 99−持有; 确定 →「完成 X × n」, 物品进背包 (音效 0x214); 取消退还全部
##   木甲兽页签: 每样只能有 1 个, 单件确认框 0144/1「生产木甲兽?」

const BUILD := "ui/all_sys/0142_天书_建筑介面/%03d.png"
const COMMON := "ui/all_sys/0144_天书_共用介面/%03d.png"
const ICON := "ui/all_sys/0146_天书_Icon_共用/%03d.png"
const HOUSE_ICON := "ui/all_sys/0148_天书_Icon_屋舍/%03d.png"
const BTN := "ui/all_sys/0245_000_买卖介面/%03d.png"
const ARROW := "ui/all_sys/0081_000_主介面物品/%03d.png"
const PAL14 := Color8(89, 63, 32)
const PAL15 := Color8(117, 76, 36)
const PAL16 := Color8(229, 69, 16)
const PAL19 := Color8(166, 124, 82)
const PAL20 := Color8(192, 80, 88)
const PAL24 := Color8(237, 192, 95)
const ROWS := 17
const TAB_NAMES := ["器具", "木甲兽"]
const TAB_FRAME := [[20, 21], [18, 19]]
const RES_KEYS := ["金錢", "金屬", "木材", "煤炭"]
const RES_NAMES := ["金钱", "金属", "木材", "煤炭"]
const RES_FRAME := [4, 0, 1, 2]
const RES_Y := [137, 159, 182, 202]
const RES_TY := [139, 162, 181, 203]
const SKILL_KEYS := ["冶金", "整備", "製藥", "神技"]
const SKILL_NAMES := ["冶金", "整备", "制药", "神技"]
## 转生台 (房舍类型 11; 原版 DOMO 支线「小狐狸」开启后可用): 用封印之蛋召唤妖魔, 召唤出来的妖魔进天书当居民干活
## 名单按原版转生台表 (游侠网攻略「转生台篇」: 1/2/3/4/9/10/11/12 颗封印之蛋, 共 61 只); 名字按 ObjDATA 单位名匹配,
## 玩家数据里匹配不到的那只跳过 (不会报错)。这份表原来由 export_tianshu.py 段 9..13 导出时漏掉, 房舍类型 11 没有工房数据,
## 所以转生台点「生产」是空白清单、按确定没反应 —— 见 menu_tianshu.gd 顶部「转生台没做」的注释
const REBIRTH_TIERS := {
	1: "贪食鬼 人面鸟 木甲方阵 木甲龟 鼓虫机 蝙蝠 鹰 猿猴 迷眩妖瞳 熊 泥童",
	2: "令狐守卫甲 令狐守卫乙 晋兵甲 晋兵乙 晋兵队长 流民 怨魂 蓝狼 机关高拐 方阵机关人 机关方阵 嗜人毒花 长颈鬼 僵尸 小青磷鬼 蜘蛛 强盗 机关刀车 机关蜘蛛 树精 机关陀螺 镰首鸟",
	3: "狄人女 狄人男 山魈 蛇女 妖火天神 无头鬼 水菩萨 飞头蛮 大刀小妖 蛊使 人虎 泥翁 凶暴的母熊 鹗",
	4: "青猿 大青磷鬼",
	9: "混沌 梼杌",
	10: "雷神 机关龙神 白虎 白熊 饕餮 白猿",
	11: "幻影踏弩 幻影秦皇",
	12: "幻影巨雷 晋国将领",
}
const EGG_NAME := "封印之蛋"

var ts: MenuTianshu
var m: MainMenu
var house: Dictionary
var workshop: Dictionary
var tab := 0
var cur := 0        # 选中行 (屏幕行, 0 起)
var top := 0
var state := 0      # 0 清单 / 1 数量框 / 2 单件确认
var qty := 0
var making := 0     # 正在生产的物品
var dlg := 0        # 对话框焦点 0 确定 / 1 取消
var help := false   # F1: 说明栏显示 HELP
var rebirth := false   # 转生台: 清单 / 消耗 / 产物都换成封印之蛋换妖魔, 产物进天书居民表
var _t := 0.0
static var _data: Dictionary = {}
static var _reborn: Array = []   # 转生台清单 [{id, name, eggs, level, hp, atk, def, desc, note}] (按蛋数、编号排好)
static var _egg := -2            # 封印之蛋物品号: -2 没查过 / 0 没找到 / >0 物品号


func _init(owner: MenuTianshu, h: Dictionary) -> void:
	ts = owner
	m = owner.m
	house = h
	rebirth = int(h.type) == 11
	if rebirth:
		_rebirth_list()   # 转生台: 没有工房数据, 清单来自内置的原版转生台表
		return
	if _data.is_empty():
		var p := Game.extracted_dir.path_join("game/tianshu.json")
		if FileAccess.file_exists(p):
			_data = JSON.parse_string(FileAccess.get_file_as_string(p))
	for w in _data.get("workshops", []):
		if int(w.house_type) == int(h.type):
			workshop = w


## 繁转简 (和游戏文本一致): 名单里的名字是简体, 玩家数据若用了繁体也能对上
static func _t2s(s: String) -> String:
	if not FileAccess.file_exists("res://data/text/TSCharacters.txt"):
		return s
	return preload("res://scripts/extract/text.gd").t2s(s)


## 封印之蛋的物品号 (ObjDATA 道具 大类 2; 名字优先「封印之蛋」, 否则含「封印」+「蛋」)
static func egg_item() -> int:
	if _egg != -2:
		return _egg
	_egg = 0
	Battle.load_db()
	for k in Battle.db.get("objs", {}):
		var r: Dictionary = Battle.db.objs[k]
		if int(r.get("kind", 0)) != 2:
			continue
		var nm := str(r.get("name", "")).strip_edges()
		if nm == EGG_NAME:
			_egg = int(k)
			return _egg
		if _egg == 0 and nm.find("封印") >= 0 and nm.find("蛋") >= 0:
			_egg = int(k)
	return _egg


## 同名单位里挑一只: 优先「妖魔/机关/首领」那段子类 (110..130), 其次子类较大者, 再次编号最小
static func _pick(ids: Array) -> int:
	var best := 0
	var best_score := -1
	for v in ids:
		var id := int(v)
		var o := Battle.obj(id)
		var sub := int(o.get("sub", 0))
		var score := 0
		if sub >= 110 and sub <= 130:
			score = 2
		elif sub >= 100:
			score = 1
		if score > best_score or (score == best_score and (best == 0 or id < best)):
			best = id
			best_score = score
	return best


## 转生台清单: 按名字在 ObjDATA 单位表 (大类 1) 里找, 同名多只时优先妖魔/机关/首领那段子类; 一只都没匹配到时返回空表
static func _rebirth_list() -> Array:
	if not _reborn.is_empty():
		return _reborn
	Battle.load_db()
	var by_name := {}   # 名字 → [单位号…] (同名可能有几只: 数据里既有敌兵版也有剧情版)
	var by_s := {}
	for k in Battle.db.get("objs", {}):
		var r: Dictionary = Battle.db.objs[k]
		if int(r.get("kind", 0)) != 1:
			continue
		var nm := str(r.get("name", "")).strip_edges()
		if nm == "":
			continue
		if not by_name.has(nm):
			by_name[nm] = []
		by_name[nm].append(int(k))
		var s := _t2s(nm)
		if not by_s.has(s):
			by_s[s] = []
		by_s[s].append(int(k))
	for eggs in REBIRTH_TIERS:
		for nm in str(REBIRTH_TIERS[eggs]).split(" ", false):
			var ids: Array = by_name.get(nm, by_s.get(_t2s(nm), []))
			var id := _pick(ids)
			if id == 0:
				continue
			var o := Battle.obj(id)
			_reborn.append({"id": id, "name": nm, "eggs": int(eggs), "level": int(o.get("level", 0)),
				"hp": int(o.get("hp", 0)), "atk": int(o.get("atk", 0)), "def": int(o.get("def", 0)),
				"desc": str(o.get("desc", "")), "note": str(o.get("note", ""))})
	_reborn.sort_custom(func(a, b):
		if int(a.eggs) != int(b.eggs):
			return int(a.eggs) < int(b.eggs)
		return int(a.id) < int(b.id))
	if OS.get_cmdline_user_args().has("--trace-ui"):
		print("TS_REBIRTH n=%d egg=%d" % [_reborn.size(), egg_item()])
	return _reborn


# ---------------- 数据 ----------------

func entries() -> Array:
	if rebirth:
		return _reborn
	var out: Array = []
	for g in workshop.get("groups", []):
		if int(g.tab) != tab + 1 or not State.test_flag(int(g.flag)):
			continue
		for it in g.items:
			var id := int(it.id)
			# 等级字段 ≠0 或木甲兽页签: 只在条件全满足时出现 (正在生产的那件例外) (0x4ba3cb)
			if id != making:
				if int(it.get("level_9a", 0)) != 0 and not check(it, 1, false):
					continue
				if tab == 1 and (not check(it, 1, false) or State.item_count(id) > 0):
					continue
			out.append(it)
	return out


## 房舍生产技能 = 房舍自己的居民表 (+0x130 个数, +0x138 ID = slots) 里各居民 ObjDATA 0xBBF 之和,
## 每帧画房舍时 (0x4b6cd8) 写进 +0x18c..+0x198, 生产检查 (0x4bd7f9) 直接比这 4 个值; 和配置画面顶上显示的是同一个数
func house_skill(j: int) -> int:
	var n := 0
	for id in house.get("slots", []):
		var c: Dictionary = ts.craft_of(int(id))
		n += int(c.get(SKILL_NAMES[j], 0))
	return n


## 特殊材料: 同一 ID 出现几次就要几个 → [[id, 名称, 需要数]]
func specials(it: Dictionary) -> Array:
	var out: Array = []
	for s in it.get("special", []):
		var id := int(s.get("id", 0)) if s is Dictionary else int(s)
		var nm := str(s.get("name", "")) if s is Dictionary else str(Battle.obj(id).get("name", id))
		var found := false
		for e in out:
			if int(e[0]) == id:
				e[2] = int(e[2]) + 1
				found = true
		if not found and id > 0:
			out.append([id, nm, 1])
	return out


func _res_have(k: int) -> int:
	return [State.money, State.metal, State.wood, State.coal][k]


## 0x4bd7f9: 三类都检查, 失败的类别按 技能 → 资源 → 特殊 拼进一条提示
func check(it: Dictionary, n: int, say: bool) -> bool:
	if rebirth:   # 转生台: 不要技能 / 资源, 只看封印之蛋够不够
		var e := egg_item()
		if e <= 0:
			if say:
				m._say("找不到封印之蛋的物品数据")
			return false
		if State.item_count(e) < int(it.get("eggs", 1)) * n:
			if say:
				m._say("封印之蛋不足")
			return false
		return true
	var msg := ""
	var ok := true
	var req: Dictionary = it.get("skill_req", {})
	for j in 4:
		if house_skill(j) < int(req.get(SKILL_KEYS[j], 0)):
			ok = false
	if not ok:
		msg += " 生产技能不足  "
	var cost: Dictionary = it.get("cost", {})
	var res_ok := true
	for k in 4:
		if _res_have(k) - int(cost.get(RES_KEYS[k], 0)) * n < 0:
			res_ok = false
	if not res_ok:
		msg += " 生产资源不足  "
	var sp_ok := true
	for s in specials(it):
		if State.item_count(int(s[0])) < int(s[2]) * n:
			sp_ok = false
	if not sp_ok:
		msg += " 特殊资源不足  "
	if say and msg != "":
		m._say(msg.strip_edges())
	return ok and res_ok and sp_ok


func _take(it: Dictionary, n: int) -> void:
	if rebirth:
		var e := egg_item()
		if e > 0:
			State.give_item(e, -int(it.get("eggs", 1)) * n)
		return
	var c: Dictionary = it.get("cost", {})
	State.money -= int(c.get("金錢", 0)) * n
	State.metal -= int(c.get("金屬", 0)) * n
	State.wood -= int(c.get("木材", 0)) * n
	State.coal -= int(c.get("煤炭", 0)) * n
	for s in specials(it):
		State.give_item(int(s[0]), -int(s[2]) * n)


func _refund(it: Dictionary, n: int) -> void:
	_take(it, -n)


func _sel_item() -> Dictionary:
	var es := entries()
	if es.is_empty():
		return {}
	if making:
		for e in es:
			if int(e.id) == making:
				return e
	return es[clampi(top + cur, 0, es.size() - 1)]


# ---------------- 绘制 ----------------

func _bold(s: String, p: Vector2, size: int, col: Color) -> void:
	m._text(s, p, size, col)
	m._text(s, p + Vector2(1, 0), size, col)


## 原版数量: 字体 0xdd53c8 (20 号) 样式 0x10 (0x40d3d3 + 0x40c884), 颜色 调色板 24 [0xa84c90], 描边色 [+0x1290] = 0 (0x40c1f9 默认黑)。
## 0x40c884 每个字形点写 2 像素 (x、x+1, 横向加粗); 0x40d3d3 先在四周写实心黑: 上 (x)、左 (x-1)、右 (x+2)、下 (x-1..x+2)。
## 以前用 2 像素抗锯齿描边、不加粗, 描边发灰, 金字压在同色底条上看不清
func _outlined(s: String, p: Vector2, size: int, col: Color) -> void:
	for o in [Vector2(0, -1), Vector2(-1, 0), Vector2(2, 0), Vector2(-1, 1), Vector2(0, 1), Vector2(1, 1), Vector2(2, 1)]:
		m._text(s, p + o, size, Color(0, 0, 0), Color(0, 0, 0, 0))
	m._text(s, p, size, col, Color(0, 0, 0, 0))
	m._text(s, p + Vector2(1, 0), size, col, Color(0, 0, 0, 0))


func draw(delta: float) -> void:
	_t += delta
	var es := entries()
	m._img(BUILD % 0, Vector2(560, 67))
	m._img(BUILD % 1, Vector2(7, 67))
	m._img(BUILD % 2, Vector2(7, 464))
	m._img(BUILD % 3, Vector2(750, 62))
	if es.size():
		var y0 := 110.0 if es.size() <= ROWS else 110.0 + top * 385.0 / es.size()
		var h := 385.0 if es.size() <= ROWS else 385.0 * ROWS / es.size()
		m._c.draw_rect(Rect2(759, y0, 11, h), Color8(255, 253, 227, 200))
		m._img(ARROW % 3, Vector2(755, 87))
		m._img(ARROW % 4, Vector2(755, 500))
	_bold(ts.house_name(house), Vector2(39, 82), 18, PAL19)
	_bold("可召唤妖魔清单" if rebirth else "可生产武器清单", Vector2(592, 82), 18, PAL19)   # 原版機關工房也用这串
	m._img(COMMON % 6, Vector2(317, 113))
	m._img(COMMON % 7, Vector2(392, 113))
	_bold("召唤需求" if rebirth else "生产需求", Vector2(327, 112), 16, PAL14)
	var mp := m.mouse()
	var hov := state == 0 and Rect2(382, 416, 44, 28).has_point(mp)
	m._img(BTN % (8 if hov else 9), Vector2(382, 419))
	_bold("确定召唤" if rebirth else "确定生产", Vector2(322, 424), 12, PAL14)
	_bold("F1详细说明" if help else "F1功能说明", Vector2(19, 469), 12, PAL14)
	var yb: int = UiAct.bounce(67, int(_t * 35.0)) - 67   # 0x4ba2e2: y0 = 67, 画在 trunc(y + 10)
	if not rebirth:   # 转生台没有器具 / 木甲兽页签
		for k in 2:
			if k == tab:
				m._img(HOUSE_ICON % TAB_FRAME[k][1], Vector2(450 + 30 * k, 77 + yb))
			else:
				m._img(HOUSE_ICON % TAB_FRAME[k][0], Vector2(450 + 30 * k, 77))
	if es.size():
		m._c.draw_rect(Rect2(580, 112 + 25 * cur, 160, 25), Color(1, 1, 1, 0x78 / 255.0))
	for k in ROWS:
		if top + k >= es.size():
			break
		var it: Dictionary = es[top + k]
		var can := check(it, 1, false)
		var have := int(it.eggs) if rebirth else State.item_count(int(it.id))
		if not rebirth:
			can = can and (have < 99 if tab == 0 else have == 0)
		_bold(str(it.name), Vector2(593, 115 + 25 * k), 16, PAL15 if can else PAL20)
		_bold("%2d" % have, Vector2(708, 115 + 25 * k), 16, PAL15)   # 转生台这一列 = 需要几颗封印之蛋
	var sel := _sel_item()
	if not sel.is_empty():
		_draw_detail(sel)
	match state:
		1:
			_draw_qty(mp)
		2:
			_draw_single(mp)


func _draw_detail(it: Dictionary) -> void:
	var icon := str(it.get("icon_png", ""))
	if icon != "":
		m._img("ui/" + icon, Vector2(87, 145))
	if rebirth:
		var e := egg_item()
		var need := int(it.get("eggs", 1))
		var have := State.item_count(e) if e > 0 else 0
		_bold("封印之蛋", Vector2(327, 140), 14, PAL15)
		_bold("%d / %d" % [need, have], Vector2(363, 140), 14, PAL15 if have >= need else PAL16)
		_bold("等级 %d   体力 %d" % [int(it.get("level", 0)), int(it.get("hp", 0))], Vector2(322, 175), 14, PAL15)
		_bold("攻击 %d   防御 %d" % [int(it.get("atk", 0)), int(it.get("def", 0))], Vector2(322, 200), 14, PAL15)
		var txt2 := str(it.get("note" if help else "desc", ""))
		if txt2 == "":
			txt2 = str(it.get("desc", ""))
		ts.wrap_text(txt2, Vector2(102, 467), 470, 3)
		return
	var cost: Dictionary = it.get("cost", {})
	for k in 4:
		var need := int(cost.get(RES_KEYS[k], 0))
		m._img(ICON % RES_FRAME[k], Vector2(327, RES_Y[k]))
		_bold("%2d" % need, Vector2(363, RES_TY[k]), 12, PAL15 if _res_have(k) >= need else PAL16)
	var req: Dictionary = it.get("skill_req", {})
	for j in 4:
		var need := int(req.get(SKILL_KEYS[j], 0))
		_bold(SKILL_NAMES[j], Vector2(322, 225 + 23 * j), 14, PAL14)
		_bold("%2d" % need, Vector2(363, 226 + 23 * j), 12, PAL15 if house_skill(j) >= need else PAL16)
	var sp := specials(it)
	if sp.size():
		m._img(COMMON % 6, Vector2(317, 333))
		m._img(COMMON % 7, Vector2(392, 333))
		_bold("特殊需求", Vector2(327, 332), 16, PAL14)
		for j in mini(sp.size(), 3):
			var ok := State.item_count(int(sp[j][0])) >= int(sp[j][2])
			_bold(str(sp[j][1]), Vector2(322, 354 + 22 * j), 16, PAL15 if ok else PAL16)
			_bold("%d" % int(sp[j][2]), Vector2(397, 354 + 22 * j), 16, PAL15 if ok else PAL16)
	var txt := str(it.get("help_0x142" if help else "info_0x102", ""))
	ts.wrap_text(txt, Vector2(102, 467), 470, 3)


func _draw_qty(mp: Vector2) -> void:
	m._c.draw_rect(Game.ui_full(), Color(0, 0, 0, 0x50 / 255.0))
	m._img(COMMON % 0, Vector2(405, 200))
	_bold("生产数量", Vector2(459, 225), 16, PAL15)
	m._img(ICON % (12 if Rect2(453, 247, 20, 25).has_point(mp) else 11), Vector2(453, 247))
	m._img(ICON % (10 if Rect2(523, 247, 20, 25).has_point(mp) else 9), Vector2(523, 247))
	m._img(BTN % (8 if dlg == 0 else 9), Vector2(433, 280))
	m._img(BTN % (10 if dlg == 1 else 11), Vector2(515, 280))
	_outlined("%2d" % qty, Vector2(483, 247), 20, PAL24)


func _draw_single(_mp: Vector2) -> void:
	m._c.draw_rect(Game.ui_full(), Color(0, 0, 0, 0x50 / 255.0))
	m._img(COMMON % 1, Vector2(405, 200))
	if rebirth:
		_bold("召唤 %s?" % str(Battle.obj(making).get("name", "")), Vector2(430, 218), 16, PAL15)
	else:
		_bold("生产木甲兽?", Vector2(440, 218), 16, PAL15)
	m._img(BTN % (8 if dlg == 0 else 9), Vector2(435, 253))
	m._img(BTN % (10 if dlg == 1 else 11), Vector2(495, 253))


# ---------------- 输入 ----------------

func _start() -> void:
	var it := _sel_item()
	if it.is_empty():
		return
	if rebirth:   # 转生台: 单件确认, 召唤的是天书居民, 不检查背包上限
		if State.ts_residents.size() >= MenuTianshu.capacity_of(State.ts_houses):
			m._say("天书住不下更多居民了，先盖住房")
			Game.play_sound(0x20e)
			return
		if not check(it, 1, true):
			Game.play_sound(0x20e)
			return
		making = int(it.id)
		qty = 0
		dlg = 0
		state = 2
		Game.play_sound(0x200)
		return
	var have := State.item_count(int(it.id))
	if have >= 99 or (tab == 1 and have >= 1):
		m._say("个数已达上限")
		Game.play_sound(0x20e)
		return
	if not check(it, 1, true):
		Game.play_sound(0x20e)
		return
	_take(it, 1)
	qty = 1
	making = int(it.id)
	dlg = 0
	state = 2 if tab == 1 else 1
	Game.play_sound(0x200)


func _plus() -> void:
	var it := _sel_item()
	if not check(it, 1, false):
		return
	_take(it, 1)
	qty += 1
	var cap := 99 - State.item_count(making)
	if qty > cap:
		qty = cap
		_refund(it, 1)
	Game.play_sound(0x208)


func _minus() -> void:
	if qty > 1:
		qty -= 1
		_refund(_sel_item(), 1)
	Game.play_sound(0x208)


func _confirm() -> void:
	var it := _sel_item()
	if rebirth:
		# 原版转生台: 扣封印之蛋, 召唤出来的妖魔直接进天书居民表 (闲置, 再分配到各工房干活)
		_take(it, 1)
		State.ts_residents.push_front({"id": int(it.id), "house": 0})
		ts._place_models()
		m._say("召唤 %s" % str(it.name))
		Game.play_sound(0x214)
		qty = 0
		making = 0
		state = 0
		return
	m._say("完成 %s X %d" % [it.name, qty] if state == 1 else "完成 %s" % it.name)
	State.give_item(making, qty)
	Game.play_sound(0x214)
	qty = 0
	making = 0
	state = 0


func _cancel(snd := 0x1ff) -> void:
	if not rebirth:   # 转生台在确定前不扣蛋, 取消不用退
		_refund(_sel_item(), qty)
	qty = 0
	making = 0
	state = 0
	Game.play_sound(snd)


func _move(d: int) -> void:
	var n := entries().size()
	if n == 0:
		return
	if d > 0 and top + cur + 1 < n:
		if cur + 1 >= ROWS:
			top += 1
		else:
			cur += 1
		Game.play_sound(0x201)
	elif d < 0 and top + cur > 0:
		if cur > 0:
			cur -= 1
		else:
			top -= 1
		Game.play_sound(0x201)


## 返回 false = 退出生产画面
func key(code: int) -> bool:
	if state != 0:
		match code:
			KEY_ESCAPE, KEY_CTRL:
				_cancel(0x202 if state == 1 else 0x1ff)
			KEY_LEFT, KEY_RIGHT:
				dlg = 1 - dlg
				Game.play_sound(0x201)
			KEY_UP:
				if state == 1:
					_plus()
			KEY_DOWN:
				if state == 1:
					_minus()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if dlg == 0:
					_confirm()
				else:
					_cancel()
		return true
	match code:
		KEY_ESCAPE, KEY_CTRL:
			Game.play_sound(0x202)
			return false
		KEY_UP:
			_move(-1)
		KEY_DOWN:
			_move(1)
		KEY_LEFT, KEY_RIGHT:
			if not rebirth:
				var t := clampi(tab + (-1 if code == KEY_LEFT else 1), 0, 1)
				if t != tab:
					tab = t
					cur = 0
					Game.play_sound(0x201)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_start()
		KEY_F1, Pad.X:
			help = not help
			Game.play_sound(0x1fe)
	return true


func mouse(p: Vector2, clicked: bool) -> void:
	if state == 1:
		if Rect2(433, 278, 44, 24).has_point(p):
			dlg = 0
		elif Rect2(515, 278, 44, 24).has_point(p):
			dlg = 1
		if clicked:
			if Rect2(523, 247, 20, 25).has_point(p):
				_plus()
			elif Rect2(453, 247, 20, 25).has_point(p):
				_minus()
			elif Rect2(433, 278, 44, 24).has_point(p):
				_confirm()
			elif Rect2(515, 278, 44, 24).has_point(p):
				_cancel()
		return
	if state == 2:
		if clicked and Rect2(435, 250, 44, 26).has_point(p):
			_confirm()
		elif clicked and Rect2(495, 250, 44, 26).has_point(p):
			_cancel()
		return
	# 悬停页签就切换 (原版不用点; 转生台没有页签)
	if not rebirth:
		for k in 2:
			if Rect2(450 + 30 * k, 77, 25, 35).has_point(p) and k != tab:
				tab = k
				cur = 0
				Game.play_sound(0x201)
	var n := entries().size()
	for k in mini(ROWS, n - top):
		if Rect2(580, 115 + 25 * k, 160, 25).has_point(p):
			if k != cur:
				cur = k
				Game.play_sound(0x201)
			if clicked:
				_start()
			return
	if clicked and Rect2(382, 416, 44, 28).has_point(p):
		_start()
