class_name Sw4MenuJizai
extends RefCounted
## 黑龙主菜单「記載」页 (页号 [0xcaf8ac] = 6)。规格 scratchpad/mmenu/jizai/spec.md
##   init 0x4b9020 / 输入 0x4b9450 / 绘制 0x4ba580; 背景 ACT 9011 动作 5 由框架画 (0x4b3330)
##   大分类 [0xcb16a4] 0 事 / 1 人 / 2 物 / 3 地 / 4 ？; 层级 [0x52ac88] −1 分类层, 0 事件列表, 1 妖怪列表, 2 物品列表
## 数据来源 (我们这边):
##   事 = 旗标 7001+i / 7257+i / 7513+i, 文字 Mission.gll 第 id 条 (提取 text/gll/Mission.json 下标 id−1)
##   人 = 链表 [0xa31d24] 类 0 节点 = State.sw4_seen (妖怪号 → 计数; 跨存档存在 fame.dat, 见 Sw4Fame), 数值 0x405ef0 (本文件 _calc)
##   物 = 类 2 节点 (0x487570 新建背包节点、编号 3001..4999 时 0x4876dd 登记) = Sw4Fame.items
##   地 = 第 25 段地图号 × 类 3 节点 (换地图 0x4912f0 → 0x491389 登记) = Sw4Fame.maps
##   ？ = 旗标 200..209, ACT 9250 动作 k, 说明 Name.gll 5000+k
##   3D 模型 (妖怪 ACT 动作 0x37 / 物品 ACT 动作 0): 镜头焦距等未逆完, 不画 (占位)

const ICON_ACT := 9064        # 0117「记载分类ICON」
const ICON_SEL_ACT := 9065
const RACE_ACT := 9098
const RACE_SEL_ACT := 9099
const CLS_ACT := 9060
const CLS_SEL_ACT := 9061
const QMARK_ACT := 9001       # 动作 13「地方问号」
const PIC_ACT := 9250         # 0279「怪图」
## 0x52ac5c
const SUB_NAMES := ["未完成任務", "已完成任務", "歷史相關"]
## 0x52ac68 种族子类 (提示 33..42)
const RACE_SUB := [110, 111, 112, 113, 114, 115, 116, 117, 118, 130]
## 0x52ac7c 物品子类 (提示 11..16)
const CLS_SUB := [201, 202, 203, 204, 206, 205]
## 0x516c7c..0x516c34
const PIC_TITLES := ["怪圖一", "怪圖二", "怪圖三", "怪圖四", "怪圖五", "怪圖六", "怪圖七", "怪圖八", "怪圖九", "怪圖十"]
## MAPS.DAT 第 25 段 (0x4090b0 / 0x409100), 顺序即显示顺序
const MAPS25 := [13001, 12101, 13010, 13002, 13004, 12199, 13008, 12103, 13011, 12104, 13019, 13020, 13024, 13027, 13026,
	13029, 12105, 13034, 12106, 12110, 12108, 13035, 12116, 13043, 13041, 13042, 12114, 12112, 13050, 13059, 13060, 13076,
	14982, 13070]
## 地名 0x408f00 (MAPS.DAT 第 23 段, Big5 原文; 提取的 maps.json title 是简体, 这里用原文)
const MAP_NAMES := {13001: "無名山丘", 12101: "墨家大寨", 13010: "潛元洞", 13002: "博浪沙  前段", 13004: "韓國古墓",
	12199: "天書世界", 13008: "大禹水道", 12103: "洛陽城", 13011: "魯班遺跡入口", 12104: "臨淄城", 13019: "之罘山",
	13020: "東海濱", 13024: "封神台", 13027: "地裂迷宮", 13026: "幻影迷宮", 13029: "海底隧道前段", 12105: "多毛國",
	13034: "鳳凰洞", 12106: "水魚國", 12110: "邳澤", 12108: "下邳城", 13035: "機關山入口", 12116: "咸陽城", 13043: "鎬京遺跡",
	13041: "秦朝太廟", 13042: "神農峽", 12114: "秦軍營寨", 12112: "駱園", 13050: "巴蜀祭廟遺跡入口", 13059: "雲之淵",
	13060: "雲彩之塔", 13076: "壺中世界", 14982: "DOMO幻境", 13070: "泗水地底洞穴"}
## 地图 ACT m 动作 2 (all_map1.act, PT 2 = 屏幕 2D, PC (0,0)) 的图片; ui/acts.json 只导出了 all_sys 的 ACT, 这里按原版 ACT 解出的帧列出
const MAP_PIC := {13001: "0058", 12101: "0068", 13010: "0069", 13002: "0070", 13004: "0071", 12199: "0096", 13008: "0097",
	12103: "0089", 13011: "0098", 12104: "0090", 13019: "0099", 13020: "0100", 13024: "0101", 13027: "0103", 13026: "0102",
	13029: "0104", 12105: "0091", 13034: "0111", 12106: "0092", 12110: "0117", 12108: "0093", 13035: "0105", 12116: "0095",
	13043: "0108", 13041: "0106", 13042: "0107", 12114: "0110", 12112: "0094", 13050: "0109", 13059: "0113", 13060: "0114",
	13076: "0115", 14982: "0116", 13070: "0119"}

static var _gll := {}   # 文件名 → entries
static var _pic := {}   # 地图图片缓存

var menu: MainMenuSwd4
var cat := 0          # [0xcb16a4]
var level := -1       # [0x52ac88]
var sub := 0          # [0xcb16ac]
var race := 0         # [0xcb16b0]
var cls := 0          # [0xcb16b4]
static var hint_cat := false   # [0xcb16bc] 全局: init 不设, 跨开页保留 (BSS 初值 0)
var ev_ids: Array = [[], [], []]   # 0xcb0370 + 子页·0x400
var ev_tpl: Array = []             # 0xcb1480 + k·0x6c
var ev_ctl: Sw4Ui.ListCtl          # 0xcb1410 (当前子页的拷贝)
var ctl: Sw4Ui.ListCtl             # 0xcb15c8 (人 / 物 / 地 / ？ 共用)
var mon_tab: Array = []            # 0xcb0f70 妖怪图鉴 (编号升序)
var item_tab: Array = []           # 0xcb11c0 物品图鉴 (没有数据源, 空)
var bounce := Bounce.new(4.0)      # 0xcaf8e0
var bounce2 := Bounce.new(35.0)    # 0xcb1638
var _clicked := false


## 跳动动画器 0x4cd450: 起跳 y = 底、v = 初速; 每步 y −= v, v −= 0.5; y > 底 时贴回底并结束 (返回 true)
class Bounce:
	var base := 4.0
	var y := 4.0
	var v := 0.0
	var started := false

	func _init(b: float) -> void:
		base = b
		y = b

	func step() -> bool:
		if not started:
			started = true
			y = base
			v = 3.0
			return false
		y -= v
		v -= 0.5
		if y > base:
			y = base
			started = false   # 调用方把 [0xcaf93c] 清 0 → 下帧重新起跳
			return true
		return false


# ---------------- init 0x4b9020 ----------------

func _init(m: MainMenuSwd4) -> void:
	menu = m
	ev_ids = [[], [], []]
	for i in 256:
		if State.test_flag(7001 + i) and not State.test_flag(7257 + i):
			ev_ids[0].append(7001 + i)
		if State.test_flag(7257 + i):
			ev_ids[1].append(7001 + i)   # 显示的仍是 7001+i 的文字
	for q in Mods.quests:   # 创意工坊 mod 任务 (ModSwd4._quests): 接在原版后面, 规则同原版 (没有 mod 任务时不变)
		if State.test_flag(int(q.flag_done)):
			ev_ids[1].append(int(q.flag_accept))
		elif State.test_flag(int(q.flag_accept)):
			ev_ids[0].append(int(q.flag_accept))
	var hist_lines := 0
	for i in 486:
		if State.test_flag(7513 + i):
			ev_ids[2].append(7513 + i)
			hist_lines += _para_lines(mission(7513 + i), 10, 410)   # 0x4baa50 → 0x488850 测行
	ev_tpl = []
	for k in 3:
		var c := _blank_ctl()
		c.act = 9044
		c.q = 1
		c.thumb_w = 13
		c.track = 235
		c.total = hist_lines if k == 2 else ev_ids[k].size()
		c.vis = mini(c.total, 12)
		ev_tpl.append(c)
	ev_ctl = _copy_ctl(ev_tpl[0])
	ctl = _blank_ctl()
	# 0x4baab0: 类 0 节点 → 妖怪图鉴表, 0x487c20 按编号升序
	Battle.load_db()
	mon_tab = []
	for id in State.sw4_seen:
		if not Battle.obj(int(id)).is_empty():
			mon_tab.append(int(id))
	mon_tab.sort()
	# 0x4baab0(0xcb11c0, 2): 类 2 节点 → 道具图鉴表 (0x487570 要 ObjData 有记录), 同样 0x487c20 升序
	item_tab = []
	for id in Sw4Fame.items:
		if not Battle.obj(int(id)).is_empty():
			item_tab.append(int(id))
	item_tab.sort()


static func _blank_ctl() -> Sw4Ui.ListCtl:   # memset 0
	var c := Sw4Ui.ListCtl.new()
	c.act = 0
	c.vis = 0
	c.thumb_w = 0
	c.track = 0
	c.row_h = 0
	return c


static func _copy_ctl(s: Sw4Ui.ListCtl) -> Sw4Ui.ListCtl:
	var c := Sw4Ui.ListCtl.new()
	for p in ["act", "q", "cur", "top", "vis", "total", "sx", "sy", "thumb_w", "track", "home", "row_h", "dir", "blink"]:
		c.set(p, s.get(p))
	return c


# ---------------- 文字 ----------------

static func _gll_entries(file: String) -> Array:
	if not _gll.has(file):
		var p := Game.extracted_dir.path_join("text/gll/%s.json" % file)
		var arr: Array = []
		if FileAccess.file_exists(p):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if d is Dictionary:
				arr = d.get("entries", [])
		_gll[file] = arr
	return _gll[file]


## GLL 第 id 条 (0x4093c0 / 0x409590; 原版下标从 1 起, 提取 json 从 0 起)
static func gll_text(file: String, id: int) -> String:
	var e := _gll_entries(file)
	var i := id - 1
	if i < 0 or i >= e.size():
		return ""
	var x: Dictionary = e[i]
	var guard := 0
	while x.has("same_as") and guard < 8:
		x = e[int(x.same_as)]
		guard += 1
	return str(x.get("text_big5_decoded", ""))


static func mission(id: int) -> String:
	if id >= Mods.FLAG_BASE:   # mod 任务: 编号 = 它的接受旗标
		for q in Mods.quests:
			if int(q.flag_accept) == id:
				return str(q.text)
		return ""
	return gll_text("Mission", id)


## 0x488850 测行: 与 0x4885a0 同一套排版, 返回最后一行的行号 (= 换行次数)。两函数是否完全同规则未逐条核对
static func _para_lines(text: String, max_lines: int, width: int) -> int:
	return _para(null, text, Vector2.ZERO, max_lines, width, 26)


## 0x4885a0 (同 Sw4Ui.para, 另外返回行号; clip_y = 0x418960 裁剪区下沿, 字顶 ≥ 它的不画)
static func _para(ci: CanvasItem, text: String, pos: Vector2, max_lines: int, width: int, col_i: int, clip_y := 480.0) -> int:
	var col := Sw4Ui.pal(col_i)
	var line := 0
	var bytes := 0
	var i := 0
	var n := text.length()
	while i < n:
		var ch := text[i]
		if ch == "%" and i + 1 < n:
			var c2 := text[i + 1]
			if c2 == "Q":
				break
			if c2 == "N":
				if line < max_lines - 1:
					line += 1
					bytes = 0
				i += 2
				continue
			if c2 == "C":
				var j := i + 2
				var num := ""
				while j < n and text[j].is_valid_int():
					num += text[j]
					j += 1
				if num != "":
					col = Sw4Ui.pal(int(num))
				i = j
				continue
		var b := 1 if ch.unicode_at(0) < 0x80 else 2
		if (bytes + b) * 10 > width and line < max_lines - 1:
			line += 1
			bytes = 0
		var p := pos + Vector2(11 * bytes, 25 * line)
		if ci and p.y < clip_y:
			Sw4Ui.tx(ci, ch, p, Sw4Ui.F20, col, 4)
		bytes += b
		i += 1
	return line


# ---------------- 图鉴表 ----------------

func _tab() -> Array:
	return mon_tab if cat == 1 else item_tab


func _tab_sub() -> int:
	return RACE_SUB[race] if cat == 1 else CLS_SUB[cls]


## 0x487910(表, 子类): 子类相符的节点数
func _count(tab: Array, s: int) -> int:
	var n := 0
	for id in tab:
		if int(Battle.obj(int(id)).get("sub", 0)) == s:
			n += 1
	return n


## 0x488240(表, 子类, 0, n): 第 n 个「子类相符 或 记录 flags(+0xf3) & 2」且数量 ≠ 0 的节点 (数量恒 1)
func _nth(tab: Array, s: int, n: int) -> int:
	var k := 0
	for id in tab:
		var r := Battle.obj(int(id))
		if int(r.get("sub", 0)) == s or int(r.get("flags", 0)) & 2:
			if k == n:
				return int(id)
			k += 1
	return 0


## 「重建」(0x4b958d 一带): 计数、光标 / 顶行清 0、音效 0x131、0x48e630、跳动重开
func _rebuild() -> void:
	ctl.total = _count(_tab(), _tab_sub())
	ctl.top = 0
	ctl.cur = 0
	Game.play_sound(0x131)
	ctl.update(menu)
	bounce2.started = false
	# 分类 1 另调 0x44d4f0(−1) 释放资源缓存: 我们没有对应物


func _enter_list() -> void:
	bounce2.started = false
	ctl = _blank_ctl()
	ctl.act = 9045
	ctl.q = 1
	ctl.thumb_w = 13
	ctl.track = 202
	ctl.cur = 0
	ctl.total = _count(_tab(), _tab_sub())
	ctl.vis = 8


# ---------------- 输入 0x4b9450 ----------------

func tick() -> void:
	_clicked = false
	if not menu.kb:
		_mouse()
	match level:
		-1:
			_tick_top()
		0:
			_tick_events()
		1, 2:
			_tick_list()


## 3.1 鼠标 (任何层级都查)
func _mouse() -> void:
	for i in 5:
		if not menu.in_rect(120, 4, 146 + 26 * i, 36):
			continue
		menu.hint = i
		hint_cat = true
		if menu.edge(MainMenuSwd4.K_LMB):
			Game.play_sound(0x131)
			level = -1
			cat = i
			_clicked = true
			bounce.started = false
			ctl = _blank_ctl()
		break
	match cat:
		0:
			for i in 3:
				if not menu.in_rect(110, 44, 240 + 130 * i, 68):
					continue
				if menu.edge(MainMenuSwd4.K_LMB):
					level = 0
					Game.play_sound(0x131)
					sub = i
					ev_ctl = _copy_ctl(ev_tpl[i])
				break
		1:
			for i in 10:
				if not menu.in_rect(90, 35, 116 + 26 * i, 59):
					continue
				menu.hint = i
				hint_cat = false
				if menu.edge(MainMenuSwd4.K_LMB):
					Game.play_sound(0x131)
					race = i
					_clicked = true
					_rebuild()
				break
		2:
			for i in 6:
				if not menu.in_rect(100, 35, 140 + 40 * i, 59):
					continue
				menu.hint = i
				hint_cat = false
				if menu.edge(MainMenuSwd4.K_LMB):
					Game.play_sound(0x131)
					cls = i
					_clicked = true
					_rebuild()
				break


func _cancel() -> bool:
	return menu.rep(MainMenuSwd4.K_RMB) or menu.rep(MainMenuSwd4.K_CTRL) or menu.rep(MainMenuSwd4.K_ESC)


## 3.2 层级 −1 (0x4b9923)
func _tick_top() -> void:
	if menu.kb:
		menu.hint = cat
		hint_cat = true
	if menu.rep(MainMenuSwd4.K_LEFT) or menu.rep(MainMenuSwd4.K_RIGHT):
		Game.play_sound(0x12e)
		cat = posmod(cat + (-1 if menu.rep(MainMenuSwd4.K_LEFT) else 1), 5)
		bounce.started = false
		ctl = _blank_ctl()
		hint_cat = true
	if cat == 3 or cat == 4:   # 每帧重设控件, 一页一项
		ctl.act = 9044
		ctl.q = 1
		ctl.thumb_w = 13
		ctl.cur = 0
		ctl.total = MAPS25.size() if cat == 3 else 10
		ctl.vis = 1
		ctl.update(menu, menu.wheel)
	if menu.rep(MainMenuSwd4.K_ENTER) or menu.rep(MainMenuSwd4.K_SPACE) or menu.rep(MainMenuSwd4.K_DOWN) or _clicked:
		hint_cat = false
		match cat:
			0:
				level = 0
				sub = 0   # 不拷贝控件 (0xcb1410 保持旧的), 原版如此
			1:
				level = 1
				if not _clicked:
					race = 0
				menu.hint = race
				_enter_list()
				# 镜头 注视 (−190,−30,0) 角度 (5,0,0) 距离 1100: 3D 未接
			2:
				level = 2
				if not _clicked:
					cls = 0
				menu.hint = cls
				_enter_list()
				# 镜头 注视 (−100,20,0) 角度 (0,0,0) 距离 600: 3D 未接
	if _cancel():
		Game.play_sound(0x130)
		cat = 0   # 0x4b93f0
		level = -1
		menu.page = 0
		menu.sub = null


## 3.3 层级 0 (0x4b9db1)
func _tick_events() -> void:
	bounce.y = 4.0
	ev_ctl.update(menu, menu.wheel)
	if menu.rep(MainMenuSwd4.K_LEFT) or menu.rep(MainMenuSwd4.K_RIGHT):
		Game.play_sound(0x131)
		sub = posmod(sub + (1 if menu.rep(MainMenuSwd4.K_RIGHT) else -1), 3)
		menu.kb = true
		ev_ctl = _copy_ctl(ev_tpl[sub])
	if not menu.kb:
		for i in ev_ctl.vis:
			if not menu.in_rect(96, 86, 596, 112 + 26 * i):
				continue
			if i < ev_ctl.total:
				if ev_ctl.cur != i:
					Game.play_sound(0x12e)
				ev_ctl.cur = i
			break
	if _cancel():
		Game.play_sound(0x130)
		level = -1


## 3.4 层级 1 / 2 (0x4ba08a / 0x4ba2fd)
func _tick_list() -> void:
	bounce.y = 4.0
	ctl.update(menu, menu.wheel)
	if menu.rep(MainMenuSwd4.K_LEFT) or menu.rep(MainMenuSwd4.K_RIGHT):
		Game.play_sound(0x131)
		var dd := 1 if menu.rep(MainMenuSwd4.K_RIGHT) else -1
		if level == 1:
			race = posmod(race + dd, 10)
			menu.hint = race
		else:
			cls = posmod(cls + dd, 6)
			menu.hint = cls
		menu.kb = true
		_rebuild()
	if not menu.kb:
		for i in 8:
			if not menu.in_rect(96, 100, 356, 130 + 28 * i):   # 判定行高 28 (绘制行距 30), 原版如此
				continue
			if i < ctl.total:
				if ctl.cur != i:
					Game.play_sound(0x12e)
				ctl.cur = i
			break
	if _cancel():
		Game.play_sound(0x130)
		ctl = _blank_ctl()
		level = -1


## 跳动推进 (原版在绘制里每帧一次; 这里放逻辑帧)
func tick_anim() -> void:
	if level == -1:
		bounce.step()
	if (cat == 1 or cat == 2) and level != -1:
		bounce2.step()


# ---------------- 绘制 0x4ba580 ----------------

func draw(ci: CanvasItem) -> void:
	# 0x4ba630(120, 4): 分类图标
	for i in 5:
		if i != cat:
			Sw4Ui.act(ci, ICON_ACT, i, Vector2(120 + 26 * i, 4))
	Sw4Ui.act(ci, ICON_SEL_ACT, cat, Vector2(120 + 26 * cat, int(bounce.y)))
	if hint_cat:
		MainMenuSwd4.draw_hint(ci, 24 + menu.hint)
	match cat:
		0:
			_draw_events(ci)
		1:
			_draw_icons(ci, RACE_ACT, RACE_SEL_ACT, 10, 90, 26, 0, 33)
			_draw_list(ci, true)
		2:
			_draw_icons(ci, CLS_ACT, CLS_SEL_ACT, 6, 100, 40, 1, 11)
			_draw_list(ci, false)
		3:
			_draw_maps(ci)
		4:
			_draw_pics(ci)


## 4.1 事: 0x4ba700(110,44) + 0x4ba7d0(96,86)
func _draw_events(ci: CanvasItem) -> void:
	for i in 3:
		var sh := Sw4Ui.pal(21) if level == 0 and i == sub else Color(0, 0, 0)
		Sw4Ui.tx(ci, SUB_NAMES[i], Vector2(115 + 130 * i, 46), Sw4Ui.F16, Sw4Ui.pal(14), 0x10, sh)
	Sw4Ui.act(ci, 9044, 0, Vector2(96, 86))
	var c := ev_ctl
	c.sx = 591
	c.sy = 86
	c.track = 257
	c.home = Vector2(346, 106)
	c.row_h = 25
	c.draw(ci)
	var ids: Array = ev_ids[sub]
	var col := 21 if sub == 1 else 26
	var yoff := 0
	var used := 0
	var j := 0
	while used < c.vis:
		var k := c.top + j
		if k >= ids.size():
			break
		var s := mission(int(ids[k]))
		if s == "":
			break
		var r := _para(ci, s, Vector2(106, 96 + yoff), 10, 410, col, 395.0)
		yoff += (r + 1) * 25
		used += r if sub == 2 else 1
		j += 1
	if c.vis > 0:
		Sw4Ui.glow(ci, Rect2(86, 86 + 25 * c.cur, 510, 32))


## 种族 (0x4bab20) / 物品类 (0x4bb5d0) 图标
func _draw_icons(ci: CanvasItem, a: int, a_sel: int, n: int, x0: int, step: int, q_off: int, hint0: int) -> void:
	var cur := race if cat == 1 else cls
	for i in n:
		if level == -1 or i != cur:
			Sw4Ui.act(ci, a, i + q_off, Vector2(x0 + step * i, 35))
	if level != -1:
		Sw4Ui.act(ci, a_sel, cur + q_off, Vector2(x0 + step * cur, int(bounce2.y)))
	if not hint_cat:
		MainMenuSwd4.draw_hint(ci, hint0 + menu.hint)


## 4.2 人 (0x4bac20(96,70)) / 4.3 物 (0x4bb6e0(96,70))
func _draw_list(ci: CanvasItem, mon: bool) -> void:
	Sw4Ui.act(ci, 9045, 0, Vector2(96, 70))
	if mon:
		Sw4Ui.act(ci, 9045, 2, Vector2(395, 215))
	Sw4Ui.act(ci, 9040, 0, Vector2(94, 345))
	ctl.sx = 361
	ctl.sy = 70
	ctl.home = Vector2(226, 105)
	ctl.row_h = 30
	ctl.draw(ci)
	var tab := _tab()
	var s := _tab_sub()
	for j in ctl.vis:   # 可见行 (分类层时控件已清 0 → 不画)
		var id := _nth(tab, s, ctl.top + j)
		if id == 0:
			continue
		var rec := Battle.obj(id)
		Sw4Ui.tx(ci, str(rec.get("name", "")), Vector2(116, 100 + 30 * j), Sw4Ui.F20, Sw4Ui.pal(20), 4)
		if j == ctl.cur:
			if mon:
				_draw_mon(ci, rec)
			else:
				_para(ci, str(rec.get("desc", "")), Vector2(109, 350), 3, 440, 26)
				# 物品模型 ACT = 物品号 动作 0: 2D 帧 0x4963a0(450, 80) / 3D 帧 0x4964c0 (未接)。
				# 同物品页 (menu_item_swd4.gd): 物品 ACT 锚点没导出, 按左上角画 ObjData 导出的图标
				var icon := str(rec.get("icon", ""))
				if icon != "":
					var t := UiAct._texture(icon)
					if t:
						ci.draw_texture(t, Vector2(450, 80))
	if ctl.total != 0:
		Sw4Ui.glow(ci, Rect2(96, 90 + 30 * ctl.cur, 260, 32))


func _draw_mon(ci: CanvasItem, rec: Dictionary) -> void:
	var st := _calc(rec)
	Sw4Ui.tx(ci, "%2d級" % int(rec.get("level", 0)), Vector2(425, 245), Sw4Ui.F16, Sw4Ui.pal(20), 4)
	var rows := [[230, st.hp], [252, st.mp], [274, st.sp]]   # +0x30/+0x2c, +0x34/+0x36, +0x38/+0x3a (两数相同)
	for k in 3:
		var y: int = rows[k][0]
		var v: int = rows[k][1]
		Sw4Ui.bar(ci, 9080, k + 1, Vector2(505, y), 84)   # 0x49abb0 宽参数 84 (含义未确认)
		Sw4Ui.act(ci, 9081, k, Vector2(495, y + 3))
		Sw4Ui.tx(ci, "%4d/%4d" % [v, v], Vector2(505, y - 11), Sw4Ui.F16, Sw4Ui.pal(20), 4)
	var stats := [["攻擊:", 415, 285, st.atk], ["防禦:", 525, 285, st.def], ["仙攻:", 415, 301, st.matk],
		["仙防:", 525, 301, st.mdef], ["速度:", 415, 317, int(rec.get("spd", 0))]]   # 速度 = rec+0xde (u8)
	for e in stats:
		var p := Vector2(e[1], e[2])
		Sw4Ui.tx(ci, e[0], p, Sw4Ui.F12, Sw4Ui.pal(26), 4)
		Sw4Ui.tx(ci, "     %4d" % int(e[3]), p, Sw4Ui.F12, Sw4Ui.pal(20), 4)
	_para(ci, str(rec.get("desc", "")), Vector2(109, 350), 3, 440, 26)
	# 3D: ACT = 妖怪号 动作 0x37 + 换贴图 + rec+0x64 挂载模型: 未接


static func _f32(x: float) -> float:
	return PackedFloat32Array([x])[0]


## 0x405ef0(号, 记录): 按等级算图鉴数值。同单位建立 0x4505f0 (tools/objdata_swd4.py unit_stats) 的结构,
## 区别: 八项属性 attr[i] 四舍五入 (0x405fe3: fmod(x, 1.0) ≥ 0.5 → ftol + 1)
static func _calc(rec: Dictionary) -> Dictionary:
	var lv := int(rec.get("level", 0))
	var coef: Array = rec.get("attr_coef", [0, 0, 0, 0, 0, 0, 0, 0])
	var m := 1.0   # rec+0x20
	var k := 6
	while k < 100 and k <= lv:
		m = _f32(m * (_f32(1.2) if k <= 60 else _f32(1.1)))
		k += 5
	var a: Array = []
	for i in 8:
		var c := _f32(float(coef[i]) / 10.0)
		var x := _f32((c * 15.0 * m + float(lv * 15)) / 10.0)
		var r := int(x)
		if fmod(x, 1.0) >= 0.5:
			r += 1
		a.append(r & 0xffff)
	var hm := _f32(1.02)
	for _i in lv:
		hm = _f32(hm * _f32(1.02))
	var t := func(x: int, y: int) -> int: return int(x / y)   # C 截断除法 (值非负)
	var base: int = a[0] * 5 + t.call(a[3], 2) + t.call(a[6], 2)
	var hp := int(_f32(float(base)) * hm * (5.0 if int(rec.get("sub", 0)) == 130 else 1.0))
	return {
		"hp": hp,
		"sp": t.call(a[1] * 5 + t.call(a[4], 2) + t.call(a[6], 2), 4) * 6,
		"mp": t.call(a[7] * 5 + t.call(a[2] + a[5], 4) + t.call(a[6], 2), 4) * 6,
		"atk": int((a[1] * 5 + t.call(a[4], 2) + t.call(a[6], 2)) / 2.5),
		"def": t.call(a[0] * 5 + t.call(a[3], 2) + t.call(a[6], 2), 10),
		"matk": t.call(a[2] * 3 + t.call(a[7], 2) + t.call(a[6], 2), 3),
		"mdef": t.call(a[5] * 3 + t.call(a[7], 2) + t.call(a[6], 2), 10),
	}


## 4.4 地: 0x4bb8e0(96,86)
func _draw_maps(ci: CanvasItem) -> void:
	Sw4Ui.act(ci, 9044, 0, Vector2(96, 86))
	var k := ctl.cur + ctl.top
	Sw4Ui.tx(ci, "%d/%d" % [k + 1, MAPS25.size()], Vector2(526, 106), Sw4Ui.F20, Sw4Ui.pal(20), 4)
	ctl.sx = 591
	ctl.sy = 86
	ctl.track = 257
	ctl.home.x = 446
	ctl.draw(ci)
	if k >= MAPS25.size():
		return
	var mid: int = MAPS25[k]
	if not _visited(mid):   # 0x471090(m, 3) 无节点
		Sw4Ui.act(ci, QMARK_ACT, 13, Vector2(196, 186))
		return
	var rel := "ui/all_map1/%s_note-%d/000.png" % [MAP_PIC.get(mid, ""), mid]
	if not _pic.has(rel):
		_pic[rel] = Game.load_texture(rel)
	var tex: Texture2D = _pic[rel]
	if tex:
		ci.draw_texture_rect(tex, Rect2(Vector2(106, 96), tex.get_size()), false)
	Sw4Ui.tx(ci, str(MAP_NAMES.get(mid, "")), Vector2(106, 56), Sw4Ui.F20, Sw4Ui.pal(26), 4)
	_para(ci, gll_text("Name", mid), Vector2(109, 326), 4, 400, 26)


## 0x471090(m, 3): 类 3 节点 (换地图 0x4912f0 登记, 存 fame.dat)
func _visited(mid: int) -> bool:
	return Sw4Fame.maps.has(mid)


## 4.5 ？: 0x4bbb30(96,86)
func _draw_pics(ci: CanvasItem) -> void:
	Sw4Ui.act(ci, 9044, 0, Vector2(96, 86))
	var k := ctl.cur + ctl.top
	Sw4Ui.tx(ci, "%d/10" % (k + 1), Vector2(536, 106), Sw4Ui.F20, Sw4Ui.pal(20), 4)
	ctl.sx = 591
	ctl.sy = 86
	ctl.track = 257
	ctl.draw(ci)
	if k >= 10:
		return
	if State.test_flag(200 + k):
		Sw4Ui.act(ci, PIC_ACT, k, Vector2(106, 96))
		Sw4Ui.tx(ci, PIC_TITLES[k], Vector2(106, 56), Sw4Ui.F20, Sw4Ui.pal(26), 4)
		_para(ci, gll_text("Name", 5000 + k), Vector2(109, 326), 4, 400, 26)
	else:
		Sw4Ui.act(ci, QMARK_ACT, 13, Vector2(196, 186))
