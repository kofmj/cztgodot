class_name TianshuRebirth
extends RefCounted
## 天书「转生台」(房舍类型 11, 解锁旗标 0x81 = 事件 2473 小狐狸「开启转生台」)。屋舍详情两个按钮: 第 1 个 (0148 第 3 帧, 同工房) 进来、拆除。
## 原版是「用封印之蛋把怪物召唤成天书居民」(字符串都在 SWDMD_GB.EXE: 「封印之蛋数量」「怪物召唤成功!!」…), 不是给队员转生。
## 天书状态 9 (屋舍详情 0x49e76e: 按钮 1 → 状态 9 + 初始化 0x4bdae5 + 音效 0x200; 按钮 2 → 拆除确认): 输入 0x4bdb6f, 绘制 0x4bdfd0
##
## 数据: 清单 = MAPS.DAT 第 14 段 (0x40410c → [0x4e885c]) 每条 {旗标, 怪物 id, 封印之蛋数量}, res://data/ts_rebirth.json (make rebirth-data)
##   0x405422: 清单条数 [0xea63f4] = 旗标置位的条数 (只在打开时算一次)
##   0x40544f(下标 k): 旗标没置位 → 旗标当成 0xffff; 怪物记录 +0x98 (子类 sub) 是 0x77 / 0x78 且已是天书居民 (0x4b11c8) → 已召唤
##   封印之蛋 = 物品 5500 (0x157c), 数量 [0xea644c] = 0x462379(背包, 5500) (打开时 / 召唤后刷新)
## 版式 (0x4bdfd0; 全屏底图 0141/0 + 工具栏照常):
##   0145/000 (210,67) 「封印之蛋数量:%2d」(310,79)+(311,79) 16 号 色 15; 0145/007 (85,140) 模型底板
##   清单 0081/000 (360,140); 表头「怪物名称」(388,145)+(389,145)、「所需封印之蛋数量」(540,145)+(541,145) 12 号 色 19
##   选中条 (375, 162+25·光标, 260, 25) 白 alpha 100 (0x46de7a)
##   行 (一屏 13 行, 从清单下标 = 顶行 开始, 旗标没置位的跳过不占行): 名字「%-10s」(395/396, 167+25k) 16 号,
##     已召唤 色 21 / 蛋不够 (数量 > 持有) 色 20 / 否则 色 23; 数量「%2d」(580/581, 167+25k) 16 号 色 15
##   选中行 (旗标置位) 画怪物 3D 模型 0x4be464: 动作 80, 世界 (5100,1900,2000)、角度 2、模型 ×4 (0x4cde50) → 0x495177 天书相机
##   滚动条 (列表控件 0x466a29, 结构 0xea63d0: 槽 (675,135) 0081/002, 滑块 (684, 182+偏移, 11, 长) 色 0xC8FFFDE3,
##     箭头 0081/003 (680,159) / 0081/004 (680,452), 长 266; 按箭头 5 帧内画按下帧 0081/005 / 006)
## 输入 (0x4bdb6f): 列表控件 0x46659d (↑↓ / PgUp PgDn / Home End / 滚轮 / 箭头 / 轨道); 鼠标在行上 (375..635, 163+25k..188+25k)
##   → 光标 (换了播 0x201; 键盘操作后要动过鼠标才跟随, [0xafdc4c]); 左键 / 确认键:
##   旗标 0xffff → 0x20e; 已召唤 → 0x20e +「怪物已召唤!!」; 数量 > 持有 → 0x20e +「封印之蛋数量不够!!」;
##   否则 0x4658cb(1) (取消键只出声) + 固定框 0x465467(200,200,340,64)「确定要召唤吗? 确定 / 放弃」, 鼠标移到 (412,234)
##   回答「确定」(0x4bdbcd): 住房容量 ≤ 居民数 (0x4b1017) → 0x135 +「怪物居住空间不够，无法召唤!!」;
##     否则「怪物召唤成功!!」, 插到居民链表头 (0x4b1049, 闲置), 认识度 +100 (0x44c5d7), 扣蛋 (0x46245a), 刷新蛋数
##   提示都是单行提示框 0x466f7d(350, 200, 时长 100 = 1 秒)
##   取消键 (Esc / Ctrl / 右键 0x101) → 0x4bdb54: 回屋舍分页选中这幢 (0x49b838) + 0x202
##   F11 (0x7a, 旗标 0x1f45 / 0x1f4a 置位时) 加一颗蛋、旗标 0x1f4a 时行尾多画记录 +0x60: 原版调试功能, 不做

const HOUSEP := "ui/all_sys/0145_天书_屋舍介面/%03d.png"
const LIST := "ui/all_sys/0081_000_主介面物品/%03d.png"
const P15 := Color8(117, 76, 36)
const P19 := Color8(166, 124, 82)
const P20 := Color8(192, 80, 88)
const P21 := Color8(91, 110, 70)
const P23 := Color8(89, 86, 143)
const EGG := 5500
const ROWS := 13          # [0xea63f0]
const SB := Vector2(675, 135)   # 滚动条 [0xea63f8] / [0xea63fc]
const SB_LEN := 266       # [0xea6404]
## 模型落点: 世界 (5100,1900,2000) 用道场同一相机 (注视 (5800,1230,6000) 俯仰 16° 偏航 0 距离 8250 焦距 1000) 投影:
##   深度 = 1604·sin16 + 3930·cos16 = 4219.9 → 脚底 (400 − 700000/4219.9, 300 + 458.6·1000/4219.9) = (234, 409);
##   参考高按深度换算道场的 152 (深度 4344.0): 152 × 4344.0 / 4219.9 = 156
const MODEL := [234, 409, 156, 2, [80]]

var ts: MenuTianshu
var m: MainMenu
var house: Dictionary
var count := 0        # [0xea63f4]
var cur := 0          # [0xea63e8] 光标 (屏幕行)
var top := 0          # [0xea63ec] 顶行 (清单下标)
var eggs := 0         # [0xea644c]
var selected: Array = []   # [0xea6440..]: [旗标, 怪物, 数量, 已召唤]; 绘制时按光标行写
var ask := {}         # 「确定要召唤吗?」框 ([0xea6450] = 1): tip_layout + sel
var tip := ""
var tip_t := 0.0
var kb: bool:   # [0xafdc4c] 键盘操作过, 鼠标动了才清: 全局键盘模式 (Game.kb_mode, 各画面共用一个标志; 以前是本画面自己的副本)
	get:
		return Game.kb_mode
	set(v):
		Game.kb_mode = v
var _last_mp := Vector2(-1, -1)
var _press := 0       # 列表控件 +4: 按下的箭头帧 (5 上 / 6 下)
var _press_n := 0     # 列表控件 +6: 已画的帧数 (到 5 停)
var _view: UiModelView
static var _table: Array = []


func _init(owner: MenuTianshu) -> void:
	ts = owner
	m = owner.m


static func table() -> Array:
	if _table.is_empty() and FileAccess.file_exists("res://data/ts_rebirth.json"):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/ts_rebirth.json"))
		if d is Dictionary:
			_table = d.get("entries", [])
	return _table


## 0x40544f: 第 k 条 → [旗标 (没置位 0xffff), 怪物, 数量, 已召唤]; 越界 → []
static func entry(k: int) -> Array:
	var t := table()
	if k < 0 or k >= t.size():
		return []
	var e: Array = t[k]
	var id := int(e[1])
	var uniq := 0
	if int(Battle.obj(id).get("sub", 0)) in [0x77, 0x78] and State.ts_residents.any(func(r): return int(r.id) == id):
		uniq = 1
	return [int(e[0]) if State.test_flag(int(e[0])) else 0xffff, id, int(e[2]), uniq]


static func unlocked_count() -> int:
	return table().filter(func(e): return State.test_flag(int(e[0]))).size()


## 屋舍详情按第 1 个按钮进来: 0x4bdae5
func open(h: Dictionary) -> void:
	house = h
	cur = 0
	top = 0
	ask = {}
	selected = []
	tip = ""
	tip_t = 0.0
	_press_n = 5
	count = unlocked_count()
	eggs = State.item_count(EGG)
	Game.play_sound(0x200)


func free_fx() -> void:
	if _view:
		_view.free_all()
	_view = null


func hide_models() -> void:
	if _view:
		_view.set_visible(false)


## 0x4bdb54 → 0x49b838: 回到屋舍分页并选中这幢, 0x202
func _exit() -> void:
	ts.mode = ""
	ts.tab = 3
	ts.focus = 3
	ts.sel = maxi(State.ts_houses.find(house), 0)
	ts.hbtn = -1
	hide_models()
	Game.play_sound(0x202)


func _bold(s: String, p: Vector2, size: int, col: Color) -> void:
	m._text(s, p, size, col)
	m._text(s, p + Vector2(1, 0), size, col)


func _say(s: String) -> void:
	tip = s
	tip_t = 1.0


# ---------------- 绘制 (0x4bdfd0) ----------------

## 一屏的行: [[清单下标, 条目], …] (旗标没置位且没召唤过的跳过、不占行; 怪物 id 为 0 = 清单结束)
func rows() -> Array:
	var out: Array = []
	var k := top
	while out.size() < ROWS:
		var e := entry(k)
		if e.is_empty() or int(e[1]) == 0:
			break
		if int(e[3]) != 0 or int(e[0]) != 0xffff:
			out.append([k, e])
		k += 1
	return out


func draw(delta: float) -> void:
	if tip_t > 0:
		tip_t -= delta
	m._img(HOUSEP % 0, Vector2(210, 67))
	m._img(HOUSEP % 7, Vector2(85, 140))
	m._img(LIST % 0, Vector2(360, 140))
	m._img(LIST % 2, SB)
	m._c.draw_rect(Rect2(375, 162 + 25 * cur, 260, 25), Color8(255, 255, 255, 100))
	_bold("封印之蛋数量:%2d" % eggs, Vector2(310, 79), 16, P15)
	_bold("怪物名称", Vector2(388, 145), 12, P19)
	_bold("所需封印之蛋数量", Vector2(540, 145), 12, P19)
	if count <= 0:
		hide_models()
		_draw_overlays()
		return
	_draw_scroll()
	var shown := false
	var rs := rows()
	for i in rs.size():
		var e: Array = rs[i][1]
		var col := P23
		if int(e[3]) != 0:
			col = P21
		elif int(e[2]) > eggs:
			col = P20
		var y := 167 + 25 * i
		_bold("%-10s" % str(Battle.obj(int(e[1])).get("name", e[1])), Vector2(395, y), 16, col)
		_bold("%2d" % int(e[2]), Vector2(580, y), 16, P15)
		if i == cur:
			selected = e
			if int(e[0]) != 0xffff:
				if _view == null:
					_view = UiModelView.new(m._c, m.field)
				_view.set_visible(true)
				_view.set_models([[int(e[1])] + MODEL])
				shown = true
	if not shown:
		hide_models()
	_draw_overlays()


## 列表控件 0x466a29 (清单条数 > 0 时)
func _draw_scroll() -> void:
	var off := roundi(float(top) / count * SB_LEN)
	var h := SB_LEN if count <= ROWS else roundi(float(ROWS) / count * SB_LEN)
	m._c.draw_rect(Rect2(SB.x + 9, SB.y + 0x2f + off, 11, h), Color8(255, 253, 227, 200))
	m._img(LIST % 3, SB + Vector2(5, 0x18))
	m._img(LIST % 4, SB + Vector2(5, SB_LEN + 0x33))
	if count > ROWS and _press_n < 5:
		m._img(LIST % _press, SB + Vector2(5, 0x18) if _press == 5 else SB + Vector2(5, SB_LEN + 0x33))
		_press_n += 1


func _draw_overlays() -> void:
	if not ask.is_empty():
		Dialog.draw_tip_layout(m._c, ask, int(ask.sel))
	elif tip_t > 0:
		Dialog.draw_tip_layout(m._c, Dialog.tip_layout(tip, Vector2(350, 200)))


# ---------------- 输入 (0x4bdb6f) ----------------

func _pressed(frame: int) -> void:
	_press = frame
	_press_n = 0
	kb = true


## 列表控件 0x46659d 的键 / 滚轮 / 箭头 / 轨道 (音效: 换行 0x201, 翻页 / 跳到头尾 0x212)
func _nav(code: int) -> void:
	if count <= 0:
		return
	match code:
		KEY_UP:
			Game.play_sound(0x201)
			cur -= 1
			if cur < 0:
				cur = 0
				top = maxi(top - 1, 0)
			_pressed(5)
		KEY_DOWN:
			Game.play_sound(0x201)
			cur += 1
			if cur >= ROWS:
				cur = ROWS - 1
				top += 1
				if cur + top >= count:
					top -= 1
			elif cur >= count:
				cur = count - 1
			_pressed(6)
		KEY_PAGEUP:
			Game.play_sound(0x212)
			if cur != 0:
				cur = 0
			else:
				top = maxi(top - ROWS, 0)
			_pressed(5)
		KEY_PAGEDOWN:
			Game.play_sound(0x212)
			_pressed(6)
			if count < ROWS:
				cur = count - 1
			elif cur != ROWS - 1:
				cur = ROWS - 1
			else:
				top += ROWS
				if top + ROWS > count:
					top = count - ROWS
		KEY_HOME:
			Game.play_sound(0x212)
			cur = 0
			top = 0
			_pressed(5)
		KEY_END:
			Game.play_sound(0x212)
			if count < ROWS:
				cur = count - 1   # 原版此时还把鼠标移到这一行 (0x40e160), 不做
			else:
				cur = ROWS - 1
				top = count - ROWS
				_pressed(6)


## 返回 false = 交回屋舍分页 (这里自己处理 _exit, 恒返回 true)
func key(code: int) -> bool:
	if not ask.is_empty():
		_ask_key(code)
		return true
	match code:
		KEY_ESCAPE, KEY_CTRL:
			_exit()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_confirm()
		KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN, KEY_HOME, KEY_END:
			_nav(code)
	return true


func right_click() -> void:
	if not ask.is_empty():
		Game.play_sound(0x202)   # 取消键只出声 (0x4658cb(1))
		return
	_exit()


func wheel(up: bool) -> void:
	if ask.is_empty():
		_nav(KEY_PAGEUP if up else KEY_PAGEDOWN)


func mouse(p: Vector2, clicked: bool) -> void:
	if p != _last_mp:
		_last_mp = p
		kb = false
	if not ask.is_empty():
		for k in (0 if kb else (ask.hits as Array).size()):   # 0x465660: 键盘模式时不看鼠标
			if (ask.hits[k] as Rect2).has_point(p):
				if int(ask.sel) != k:
					ask.sel = k
					Game.play_sound(0x201)
				if clicked:
					_answer(k)
				return
		return
	if clicked and count > 0:
		# 箭头 / 轨道 (0x46659d)
		var off := roundi(float(top) / count * SB_LEN)
		var h := roundi(float(ROWS) / count * SB_LEN)
		if p.x >= SB.x + 7 and p.x < SB.x + 0x19:
			if p.y >= SB.y + 0x16 and p.y < SB.y + 0x2a:
				_nav(KEY_UP)
				return
			if p.y >= SB.y + SB_LEN + 0x31 and p.y < SB.y + SB_LEN + 0x46:
				_nav(KEY_DOWN)
				return
		if p.x >= SB.x + 5 and p.x < SB.x + 0x14 and count > ROWS:
			if p.y >= SB.y + 0x23 and p.y < SB.y + 0x23 + off:
				top = maxi(top - ROWS, 0)
				Game.play_sound(0x212)
				_pressed(5)
				return
			if p.y >= SB.y + off + h + 0x23 and p.y < SB.y + SB_LEN + 0x23:
				top += ROWS
				if top + ROWS > count:
					top = count - ROWS
				Game.play_sound(0x212)
				_pressed(6)
				return
	if kb:
		return
	for i in mini(ROWS, count):
		if p.x >= 375 and p.y >= 163 + 25 * i and p.x < 635 and p.y < 188 + 25 * i:
			if cur != i:
				Game.play_sound(0x201)
			cur = mini(i, count - 1)
			if clicked:
				_confirm()
			return


## 确认 (0x4bdd96)
func _confirm() -> void:
	if selected.is_empty() or int(selected[0]) == 0xffff:
		Game.play_sound(0x20e)
		return
	if int(selected[3]) == 1:
		Game.play_sound(0x20e)
		_say("怪物已召唤!!")
		return
	if int(selected[2]) > eggs:
		Game.play_sound(0x20e)
		_say("封印之蛋数量不够!!")
		return
	Game.cancel_lock = 1   # 0x4658cb(1): 框里取消键只出声
	ask = Dialog.tip_layout("确定要召唤吗? %B确定./%B放弃.", Vector2(350, 200))
	var d: Vector2 = Vector2(224, 224) - ask.box.position - Vector2(20, 16)
	ask.box = Rect2(200, 200, 340, 64)
	ask.buttons = ask.buttons.map(func(r): return Rect2(r.position + d, r.size))
	ask.hits = ask.hits.map(func(r): return Rect2(r.position + d, r.size))
	for g in ask.glyphs:
		g[1] += d
	ask.sel = 0
	Game.warp_mouse(Vector2(412, 234))   # 0x40e160 (--bg 时不动)


## 框的键盘输入 (0x465656): 方向键换项 (不循环, 每次 0x201), 确认键回答; 取消键只出声
func _ask_key(code: int) -> void:
	if code in [KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE, KEY_CTRL]:
		kb = true   # 0x465725..0x465896
	match code:
		KEY_LEFT, KEY_UP:
			ask.sel = maxi(int(ask.sel) - 1, 0)
			Game.play_sound(0x201)
		KEY_RIGHT, KEY_DOWN:
			ask.sel = mini(int(ask.sel) + 1, (ask.buttons as Array).size() - 1)
			Game.play_sound(0x201)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_answer(int(ask.sel))
		KEY_ESCAPE, KEY_CTRL:
			Game.play_sound(0x202)


## 0x4bdbcd: 回答 0 =「确定」
func _answer(k: int) -> void:
	ask = {}
	if k != 0:
		return
	if MenuTianshu.capacity_of(State.ts_houses) <= State.ts_residents.size():   # 0x4b1017
		Game.play_sound(0x135)
		_say("怪物居住空间不够，无法召唤!!")
		return
	_say("怪物召唤成功!!")
	var id := int(selected[1])
	State.ts_residents.push_front({"id": id, "house": 0})   # 0x4b1049: 插到链表头, 闲置
	Fame.add_monster(id, 100)                                # 0x44c5d7(id, 100, 0, 0)
	selected[3] = 1                                          # [0xea6448] = 1
	State.give_item(EGG, -int(selected[2]))                  # 0x46245a(背包, 5500, 数量)
	eggs = State.item_count(EGG)                             # 0x462379
