class_name SummonSwd4
extends CanvasLayer
## 黑龙 (SWD4.exe) 怪物召唤界面: 事件 0xa4 (0x40f750) 打开。规格 scratchpad/taskH/B/spec.md。
## 事件指令 0xa4 第一次执行把操作码改成 0x20a4 并 0x49ec10 打开 (本帧让出); 之后每帧检查 [0xac3ddc] bit 0, 清了才前进 2 字节
##   → 事件等界面关闭 (await closed)。
## 打开 0x49ec10: 置旗标 0x1f4f (8015, 地图帧 0x4aca70 见它就跳过主角操作)、[0xac3ddc] |= 1; 列表控件 0xaa2e78 清零:
##   ACT 0x2352 (9042) 动作 0、滑块宽 13、轨道 235、光标 0、总数 = MAPS.DAT 第 24 段条数 (0x408fd0)、一屏 8;
##   状态 [0xaa2ef0] = 0; 键盘模式 [0xb3dd3c] = 0; 封印之蛋 (物品 0x1036 = 4150) 数量 → [0xaa2eee] (0x487b60)。
## 关闭 0x49ecc0: 清旗标 0x1f4f、[0xac3ddc] &= ~1、0x48cf50 关提示框。
## 第 24 段 (0x409020(i)): 每条 6 字节 {u16 旗标, u16 妖怪号, u16 需要的蛋数}, 0xffff 结尾; 旗标没置位时旗标字段返回 0xffff (未开放)。
## 每帧输入 0x49ecf0 (地图模式输入 0x4aca6b), 绘制 0x49f080(210, 100) (地图画面 0x4a9ae6, 画在地图之上、对白之下)。

signal closed

const X := 210
const Y := 100
const EGG := 4150               # 0x1036 封印之蛋
const FLAG_OPEN := 0x1f4f       # 8015
## MAPS.DAT 第 24 段 (scratchpad/taskD/reB/summon_table_seg24.json): [旗标, 妖怪, 蛋数]
const TABLE := [[3400, 203, 1], [3401, 205, 1], [3403, 141, 3], [3402, 147, 4], [3404, 157, 5], [3405, 228, 6],
	[3406, 166, 7], [3407, 168, 8], [3408, 107, 3]]


var field: Node
var ctl := Sw4Ui.ListCtl.new()   # 0xaa2e78
var state := 0                   # [0xaa2ef0]: 0 选择 / 1 等确认框
var have := 0                    # [0xaa2eee]
var kb: bool:   # [0xb3dd34] (列表控件 / 鼠标悬停共用): 全局键盘模式 (Game.kb_mode, 各画面共用一个标志; 以前是本画面自己的副本)
	get:
		return Game.kb_mode
	set(v):
		Game.kb_mode = v
var wheel := 0
var sel := [0, 0, 0]             # [0xaa2ee8] 旗标 / [0xaa2eea] 妖怪 / [0xaa2eec] 蛋数 (绘制时写光标行)

var _c: Control
var _dlg: Dialog
var _acc := 0.0
var _edge := {}
var _rep := {}
var _last_mouse := Vector2(-1, -1)
var _asking := false


func _ready() -> void:
	layer = 11
	_c = Control.new()
	_c.size = Game.ui_size()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	add_child(_c)
	_dlg = Dialog.new()   # 提示框 0x48fa70 / 确认框 0x48d080 (talk_render 在本界面之后画)
	_dlg.field = field
	add_child(_dlg)
	_dlg.layer = 12
	_open()


## 0x49ec10
func _open() -> void:
	State.set_flag(FLAG_OPEN)
	Battle.load_db()
	ctl.act = 9042
	ctl.q = 0
	ctl.thumb_w = 13
	ctl.track = 235
	ctl.cur = 0
	ctl.top = 0
	ctl.total = TABLE.size()
	ctl.vis = 8
	state = 0   # (不清键盘模式: 原版 0x49ecf0 只在鼠标动了时清 0x49ed3f)
	have = Sw4Bag.total(EGG)
	_update_sel()


## 0x49ecc0
func close() -> void:
	State.set_flag(FLAG_OPEN, false)
	_dlg.close_all()
	closed.emit()
	queue_free()


## 0x409020(i): 越界 = 全 0; 旗标没置位 → 旗标字段 0xffff
static func entry(i: int) -> Array:
	if i < 0 or i >= TABLE.size():
		return [0, 0, 0]
	var e: Array = TABLE[i]
	return [int(e[0]) if State.test_flag(int(e[0])) else 0xffff, int(e[1]), int(e[2])]


# ---------------- 输入 (与 MainMenuSwd4 相同的采集方式; ListCtl 要 rep / in_rect / warp / kb) ----------------

func edge(k: int) -> bool:
	return _edge.has(k)


func rep(k: int) -> bool:
	return _rep.has(k)


func mouse() -> Vector2:
	if field and field.get("_dbg_mouse_on"):
		return field._dbg_mouse_ui
	return _c.get_local_mouse_position()


func in_rect(x0: float, y0: float, x1: float, y1: float) -> bool:
	var m := mouse()
	return m.x >= x0 and m.y >= y0 and m.x < x1 and m.y < y1


## 0x41b530
func warp(p: Vector2) -> void:
	if field and field.get("_dbg_mouse_on"):
		field._dbg_mouse_ui = p
		_last_mouse = p
		return
	if DisplayServer.window_is_focused():
		_c.warp_mouse(p)
	_last_mouse = p


func _unhandled_input(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	# 询问框 (选项按钮输入 0x48d380, 苍之涛 0x465656 同): 回车 / 空格确认当前项, 左键见下 —— 本界面自己的 Dialog, field 收不到 (同 WorldMapSwd4)
	if _dlg and _dlg.has_input_window():
		if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_dlg.advance()
			return
		# 左键: 0x48d380 只在非键盘模式 [0xb3dd34] 时看鼠标, 且只有点在按钮矩形 (+4..+0x10) 里才确认那一项 (0x48d42c);
		# 以前点哪里都确认当前项。没有选项的普通对白页照旧点一下翻页 (Dialog.click)
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_dlg.click()
			return
	if e is InputEventKey:
		var k := MainMenuSwd4.key_code(e)
		if k >= 0 and e.pressed:
			if not e.echo:
				_edge[k] = true
			_rep[k] = true
	elif e is InputEventMouseButton:
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			wheel = 1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			return
		var b := MainMenuSwd4.K_LMB if e.button_index == MOUSE_BUTTON_LEFT else (MainMenuSwd4.K_RMB if e.button_index == MOUSE_BUTTON_RIGHT else -1)
		if b >= 0 and e.pressed:
			_edge[b] = true
			_rep[b] = true


func _process(delta: float) -> void:
	_acc += delta
	while _acc >= Sw4Ui.TICK:
		_acc -= Sw4Ui.TICK
		tick()
		_edge.clear()
		_rep.clear()
		wheel = 0
		if not is_inside_tree() or is_queued_for_deletion():
			return
	_c.queue_redraw()


## 0x49ecf0 (一个逻辑帧; 末尾更新光标行 = 原版下一次绘制写的 [0xaa2ee8..])
func tick() -> void:
	var m := mouse()
	if m != _last_mouse:   # 0x49ed19: 鼠标动了 → [0xb3dd3c] = 0, [0xb3dd34] = 0, 存坐标快照
		kb = false
		_last_mouse = m
	if state == 0:
		_tick_list()
	elif state == 1:
		_tick_ask()
	if is_inside_tree() and not is_queued_for_deletion():
		_update_sel()


func _tick_list() -> void:
	var click := false
	ctl.update(self, wheel)   # 0x48e630
	if not kb:   # 0x49ed84: 行 i < 8: x∈[210, 460), y∈[100, 160 + 30i) (第一个满足的 i)
		for i in ctl.vis:
			if in_rect(0xd2, 0x64, 0x1cc, 0xa0 + 0x1e * i):
				if i >= ctl.total:
					break
				if ctl.cur != i:
					Game.play_sound(0x12e)
				ctl.cur = i
				if edge(MainMenuSwd4.K_LMB):
					click = true
				break
	if rep(MainMenuSwd4.K_ENTER) or rep(MainMenuSwd4.K_SPACE) or click:   # 0x476f30(0x0d / 0x20) 或点击
		_dlg.close_all()   # 0x48cf50
		if int(sel[0]) == 0xffff:   # 未开放: 只响 0x135
			Game.play_sound(0x135)
			return
		if int(sel[2]) > have:
			Game.play_sound(0x135)
			_say("封印之蛋數量不夠!!")
			return
		_dlg.show_text(0xff01, [0, 0xc8, 0xc8, 0xc8, 0xc8, 0, 0x154, 0x40, 8], "確定要召喚嗎? %B確定./%B放棄.", Color(0, 0, 0, 0.6), "", 2, 6)
		_asking = true
		warp(Vector2(0x19c, 0xea))
		state = 1
	# 0x49ef32: 取消 (0x466c20 右键 / 左右 Ctrl / Esc)
	if edge(MainMenuSwd4.K_RMB) or edge(MainMenuSwd4.K_CTRL) or edge(MainMenuSwd4.K_ESC):
		close()


## 0x49ef85: 0x48d230 回答后回状态 0; 答 0 (確定) 才召唤
func _tick_ask() -> void:
	if not (_asking and _dlg.windows.is_empty()):
		return
	_asking = false
	var a: int = _dlg.last_choice
	state = 0
	if a != 0:
		return
	if not Sw4Facility.has_room():   # 0x4f2ea0
		Game.play_sound(0x135)
		_dlg.close_all()
		_say("怪物居住空間不夠，無法召喚!!")
		return
	_dlg.close_all()
	_say("怪物召喚成功!!")
	var mon := int(sel[1])
	Sw4Facility.add_monster(mon)        # 0x4f2f20
	Sw4Facility.seen_add(mon)           # 0x470600(妖怪, 1, 0, 0)
	Sw4Bag.take(EGG, int(sel[2]))       # 0x487d60(背包, 0x1036, 蛋数)
	State.inventory_changed.emit()
	have = Sw4Bag.total(EGG)
	State.set_flag(int(sel[0]), false)  # 0x490550(旗标): 召唤过的条目变回未开放


## 0x48fa70(350, 200, 0, 100, 串, 2)
func _say(text: String) -> void:
	_dlg.show_text(0xff01, [0x64, 0x15e, 0xc8, 0x15e, 0xc8, 0, 0, 1, 0x4008], text, Color(0, 0, 0, 0.6), "")


func _update_sel() -> void:
	if ctl.total > 0:
		sel = entry(ctl.top + ctl.cur)


# ---------------- 绘制 0x49f080(210, 100) ----------------

func _draw() -> void:
	var ci := _c
	Sw4Ui.nine(ci, Rect2(X, Y - 0x28, 0x10e, 0x28))   # 0x48d990(0x232a, x, y−40, 270, 40)
	Sw4Ui.tx(ci, "封印之蛋數量:%2d" % have, Vector2(X + 0x14, Y - 0x1e), Sw4Ui.F20, Sw4Ui.pal(20), 4)
	Sw4Ui.act(ci, 9023, 0, Vector2(X, Y))   # 0x4960d0(0x233f, 0, x, y, 0)
	# 12px, 0x418a10 影子色 = 色 15, flags 1
	Sw4Ui.tx(ci, "怪物名稱", Vector2(X + 0x14, Y + 0xa), Sw4Ui.F12, Sw4Ui.pal(15), 1, Sw4Ui.pal(15))
	Sw4Ui.tx(ci, "封印之蛋數量", Vector2(X + 0xb4, Y + 0xa), Sw4Ui.F12, Sw4Ui.pal(15), 1, Sw4Ui.pal(15))
	if ctl.total <= 0:
		return
	ctl.sx = X + 0x118   # +0x28 / +0x2c 滚动条
	ctl.sy = Y
	ctl.home = Vector2(X + 0x8c, Y + 0x32)   # +0x50 / +0x54
	ctl.row_h = 0x1e
	ctl.draw(ci)   # 0x48ef60
	for i in ctl.vis:
		var e := entry(ctl.top + i)
		if int(e[1]) == 0:
			break
		var locked := int(e[0]) == 0xffff
		var nm := "??????" if locked else str(Battle.obj(int(e[1])).get("name", ""))
		var col := Sw4Ui.pal(21) if int(e[2]) > have else Sw4Ui.pal(20)
		Sw4Ui.tx(ci, nm, Vector2(X + 0x14, Y + 0x28 + 0x1e * i), Sw4Ui.F20, col, 4)
		Sw4Ui.tx(ci, "??" if locked else "%2d" % int(e[2]), Vector2(X + 0xc8, Y + 0x28 + 0x1e * i), Sw4Ui.F20, col, 4)
	Sw4Ui.glow(ci, Rect2(X, Y + 0x1e + 0x1e * ctl.cur, 0x118, 0x20))   # 0x49a9e0(x, y+30+30·光标, 280, 32)
