class_name MainMenuSwd4
extends CanvasLayer
## 黑龙 (SWD4.exe) 地图主菜单 (640×480)。field.open_menu 在黑龙时实例化本类代替 MainMenu; 节点名同样叫 "MainMenu",
## 对外接口与 MainMenu 相同 (closed / field / pending_event / pending_battle / _open_page(苍之涛页号))。
##
## 原版: 模式 [0xac3dd0] = 1。开关 0x4b2210 (Enter 开: 音效 0x12d; 关: 恢复原模式 [0xcaf8d8]); 每帧输入 0x4b25d0 + 绘制 0x4b3330。
##   当前页 [0xcaf8ac]: 0 指令选择 (状态), 1 物品, 2 装备, 3 奇术, 4 机关, 6 记载, 7 系统; 5 天书 → 模式 10 (0x4ce660, 本菜单之外)
##   指令光标 [0xcaf8b0] (1..7, 0 = 无), 上一个 [0xcaf8b4]; 底图页 [0x52abb4]; 提示串号 [0xcaf8c4]; 键盘模式 [0xb3dd34]
## 画面 (0x4b3330): 底图 ACT 9011 动作 ([0x52abb4] − 1) (选人模式 [0xcaf95c] = 1 时动作 7); 非选人模式再画
##   指令 0x4b3be0(5, 143): ACT 9019 动作 7+k 于移动器 k, 光标项叠画动作 k; 页 0 时提示 0x49ac30([0xcaf8c4], 60, 448)
##     = MAPS.DAT 第 20 段文字 (物品 / 裝備 / 奇術 / 機關 / 天書 / 記載 / 系統), 20px 色 26 描边 (0x10)
##   资源 0x4b3da0(32, 48): 金钱 [0xc0f208]、金属 [0xc0f210]、木材 [0xc0f20c]、煤炭 [0xc0f214], "%6d" 16px 色 15, y 步 20,
##     画两次 (x, x−1) flags 1, 影子色 = 色 15 (0x418a10)
##   小鸟 ACT 9041 动作 0 于 (34, 478) (0x4b3d40); 关闭钮 ACT 9069 动作 [0x52abd0] (2 平常 / 3 悬停) 于 (610, 0) (0x4b3d70)
##   页 0: 每个入队队员 0x4b3670 面板于各自移动器位置; 其他页交给各页的绘制函数
## 移动器 (0x4b2210 开菜单时): 面板 0xcae7d8+i·0x44 模式 3 速 4: (−175,35)→(90,35) / (640,35)→(355,35) / (−175,175)→(90,175);
##   指令 0xcae938+k·0x44 模式 3 速 3, (−95, 143+39k)→(5, 143+39k), 延迟 3k; 光标项右移 10 (0x4cc390(±10, 0))

signal closed

const BG_ACT := 9011
const CMD_ACT := 9019
const PANEL_ACT := 9017
const FACE_ACT := 9018
const BAR_ACT := 9080
const ICON_ACT := 9081
const BIRD_ACT := 9041
const CLOSE_ACT := 9069
## MAPS.DAT 第 20 段 1..7 (0x408d30 读 [0x52e704])
const CMD_NAMES := ["物品", "裝備", "奇術", "機關", "天書", "記載", "系統"]
## MAPS.DAT 第 20 段 (段指针 [0x52e704] = 池 + 偏移表 +0x50, 0x406adb) 全部条目: 提示串 0x49ac30(号, 60, 448) 用
const TEXT20 := {1: "物品", 2: "裝備", 3: "奇術", 4: "機關", 5: "天書", 6: "記載", 7: "系統", 10: "新品", 11: "一般物品",
	12: "武器", 13: "護具", 14: "飾品", 15: "法寶", 16: "劇情物品", 17: "整理", 20: "恢復", 21: "其他", 22: "攻擊", 23: "輔助",
	24: "事", 25: "人", 26: "物", 27: "地", 28: "？", 29: "存檔", 30: "讀檔", 31: "設定", 32: "離開", 33: "人類", 34: "動物",
	35: "神獸", 36: "鬼", 37: "精怪", 38: "妖靈", 39: "魔獸", 40: "神祉", 41: "機關", 42: "魔王"}
const PANEL_FROM := [Vector2(-175, 35), Vector2(640, 35), Vector2(-175, 175)]
const PANEL_TO := [Vector2(90, 35), Vector2(355, 35), Vector2(90, 175)]
## 苍之涛页号 (field --menu= / tweaks field_menu) → 黑龙指令号
const CZT_PAGE_TO_CMD := {0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6, 6: 7}

## 内部键码 (DIK → 0x10a8 + 4·DIK 表): 0x88 ↑ 0x89 ↓ 0x86 ← 0x87 →, 0x0d Enter, 0x20 空格, 0x1b Esc, 0x82 / 0x83 左右 Ctrl,
## 0x8a F1, 0x100 鼠标左键, 0x101 鼠标右键
const K_UP := 0x88
const K_DOWN := 0x89
const K_LEFT := 0x86
const K_RIGHT := 0x87
const K_ENTER := 0x0d
const K_SPACE := 0x20
const K_ESC := 0x1b
const K_CTRL := 0x82
const K_F1 := 0x8a
const K_LMB := 0x100
const K_RMB := 0x101

var field: Node
var pending_event := -1
var pending_battle := 0
var pending_worldmap := 0   # 关菜单后进模式 11 (0x488e90 参数; 符纸鹤 / 乘龙念法, 见 WorldMapSwd4)

var page := 0            # [0xcaf8ac]
var sel := 0             # [0xcaf8b0]
var prev := 0            # [0xcaf8b4]
var hint := 0            # [0xcaf8c4]
var bg_cmd := 1          # [0x52abb4]
var kb: bool:   # [0xb3dd34]: 全局键盘模式 (Game.kb_mode, 各画面共用一个标志; 以前是本画面自己的副本)
	get:
		return Game.kb_mode
	set(v):
		Game.kb_mode = v
var select_mode := false # [0xcaf95c] 选人模式 (底图 9011 动作 7, 不画指令 / 资源)
var close_q := 2         # [0x52abd0]
var members: Array = []  # 0x52abb8: 入队的队员槽 (旗标 0x529944 = 1 / 2 / 4)
var mechs: Array = []    # 0x52abc4: 机关 (旗标 30 / 31 / 32 → 0 / 1 / 2)
var panels: Array = []
var cmds: Array = []
var sub: RefCounted      # 当前页对象
var f1 := Sw4Ui.Mover.new()   # 0xcae8f0 F1 详细说明面板 (开菜单 0x4b2210: (90,480) 模式 1)
var f1_open := false     # [0xcaf960]
var f1_closing := false  # [0xcaf964]
var f1_hover := false    # [0xcaf968]
var wheel := 0           # 本逻辑帧滚轮 (0x41c8f0: >0 上 / <0 下)

var _c: Control
var _dlg: Dialog
var _acc := 0.0
var ticks := 0
var _edge := {}          # 本逻辑帧按下 (0x466c20)
var _rep := {}           # 本逻辑帧按下含连发 (0x476f30)
var _held := {}          # 按住 (0x466c80)
var _last_mouse := Vector2(-1, -1)
var _mouse_moved := false


func _ready() -> void:
	layer = 12
	_c = Control.new()
	_c.size = Game.ui_size()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	add_child(_c)
	_dlg = Dialog.new()   # 菜单里的提示框 (0x48fa70 → add_talkmsg 0x48bfd0), 画在菜单之上 (0x4b3330 最后画 talk_render 0x48a070)
	_dlg.field = field
	add_child(_dlg)
	_dlg.layer = 13
	_open()


## 0x4b2210 打开分支
func _open() -> void:
	Game.play_sound(0x12d)
	page = 0
	sel = 0
	prev = 0
	hint = 0
	select_mode = false
	bg_cmd = 1
	mechs = []
	for k in 3:   # 0x4b2338: 旗标 0x1e + k
		if State.test_flag(0x1e + k):
			mechs.append(k)
	members = []
	for k in 3:   # 0x4b2412: 旗标 [0x529944 + 4k] = 1 / 2 / 4
		if State.test_flag(State.SWD4_SLOTS[k]):
			members.append(k)
	panels = []
	for i in 3:
		var m := Sw4Ui.Mover.new()
		m.setup(PANEL_FROM[i].x, PANEL_FROM[i].y, PANEL_TO[i].x, PANEL_TO[i].y)
		if i < members.size():
			m.mode = 3
			m.speed = 4
		panels.append(m)
	f1.mode = 1
	f1.setup(0x5a, 0x1e0, 0x5a, 0x1e0)
	f1_open = false
	f1_closing = false
	cmds = []
	for k in 7:
		var m := Sw4Ui.Mover.new()
		m.mode = 3
		m.speed = 3
		m.setup(-95, 143 + 39 * k, 5, 143 + 39 * k)
		m.delay = 3 * k
		cmds.append(m)


func close_menu(snd := 0x130) -> void:
	if snd:
		Game.play_sound(snd)
	if sub and sub.has_method("on_close"):
		sub.on_close()
	closed.emit()
	queue_free()


func mouse() -> Vector2:
	if field and field.get("_dbg_mouse_on"):
		return field._dbg_mouse_ui
	return _c.get_local_mouse_position()


func edge(k: int) -> bool:
	return _edge.has(k)


func rep(k: int) -> bool:
	return _rep.has(k)


func held(k: int) -> bool:
	return _held.has(k)


func in_rect(x0: float, y0: float, x1: float, y1: float) -> bool:
	var m := mouse()
	return m.x >= x0 and m.y >= y0 and m.x < x1 and m.y < y1


## 菜单里的提示框 0x48fa70(x, y, _, 时长×10ms, 串, _): 对白窗口标志 0x4008 (以 (x,y) 为中心、不画翻页箭头), 皮肤 9002
func say(text: String, x := 320, y := 240, dur := 0x64) -> void:
	_dlg.show_text(0xff01, [dur, x, y, x, y, 0, 0, 1, 0x4008], text, Color(0, 0, 0, 0.6), "")


func msg_open() -> bool:   # 0x48d1d0 == 0: 0xff01 的角色记录 +0x1a4 bit 0x8000000 (有提示框)
	return not _dlg.windows.is_empty()


func msg_close() -> void:   # 0x48cf50
	_dlg.close_all()


# ---------------- 输入采集 (逻辑帧里用) ----------------

static func key_code(e: InputEventKey) -> int:
	match e.keycode:
		KEY_UP:
			return K_UP
		KEY_DOWN:
			return K_DOWN
		KEY_LEFT:
			return K_LEFT
		KEY_RIGHT:
			return K_RIGHT
		KEY_ENTER, KEY_KP_ENTER:
			return K_ENTER
		KEY_SPACE:
			return K_SPACE
		KEY_ESCAPE:
			return K_ESC
		KEY_CTRL:
			return K_CTRL
		KEY_F1:
			return K_F1
		KEY_HOME:   # 0x98..0x9b 的物理键未确认 (列表控件 0x48e630 用), 按 Home / End / PgUp / PgDn
			return 0x98
		KEY_END:
			return 0x99
		KEY_PAGEUP:
			return 0x9a
		KEY_PAGEDOWN:
			return 0x9b
	return -1


func _unhandled_input(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	# 询问框 (选项按钮输入 0x48d380, 苍之涛 0x465656 同): 回车 / 空格确认当前项, 左键见下 —— 菜单自己的 Dialog, field 收不到 (同 WorldMapSwd4)
	if _asking and not _dlg.windows.is_empty():
		if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_dlg.advance()
			return
		# 左键: 0x48d380 只在非键盘模式 [0xb3dd34] 时看鼠标, 且只有点在按钮矩形 (+4..+0x10) 里才确认那一项 (0x48d42c);
		# 以前点哪里都确认当前项。没有选项的普通对白页照旧点一下翻页 (Dialog.click)
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_dlg.click()
			return
	if e is InputEventKey:
		var k := key_code(e)
		if k < 0:
			return
		if e.pressed:
			if not e.echo:
				_edge[k] = true
				_held[k] = true
			_rep[k] = true
		else:
			_held.erase(k)
	elif e is InputEventMouseButton:
		var b := K_LMB if e.button_index == MOUSE_BUTTON_LEFT else (K_RMB if e.button_index == MOUSE_BUTTON_RIGHT else -1)
		if b < 0:
			if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				wheel = 1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			return
		if e.pressed:
			_edge[b] = true
			_rep[b] = true
			_held[b] = true
		else:
			_held.erase(b)


func _process(delta: float) -> void:
	if Game.cursor:
		Game.cursor.set_state(9001, 9)
		Game.cursor.fps = GameCursor.FPS_FIELD
	_acc += delta
	while _acc >= Sw4Ui.TICK:
		_acc -= Sw4Ui.TICK
		_tick()
		_edge.clear()
		_rep.clear()
		wheel = 0
		if not is_inside_tree():
			return
	_c.queue_redraw()


## 按键码 → 实际的键 (校正「按住」用)
const _K_KEYS := {K_UP: [KEY_UP], K_DOWN: [KEY_DOWN], K_LEFT: [KEY_LEFT], K_RIGHT: [KEY_RIGHT], K_ENTER: [KEY_ENTER, KEY_KP_ENTER],
	K_SPACE: [KEY_SPACE], K_ESC: [KEY_ESCAPE], K_CTRL: [KEY_CTRL], K_F1: [KEY_F1], 0x98: [KEY_HOME], 0x99: [KEY_END], 0x9a: [KEY_PAGEUP], 0x9b: [KEY_PAGEDOWN]}


## 「按住」按实际按键状态校正: 子画面 (存读档、设定…) 开着时放开事件被它吃掉, 菜单收不到, 会以为一直按着。
## 例: 系统页按 Enter 开存档画面, 放开在存档画面里 → 关掉后 held(Enter) 仍为真, 0x466cb0 的「按住每 3 帧确认」又把存档画面打开, 退不出去
func _sync_held() -> void:
	for k in _held.keys():
		var down := false
		if k == K_LMB:
			down = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		elif k == K_RMB:
			down = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		else:
			for key in _K_KEYS.get(k, []):
				down = down or Input.is_key_pressed(key)
		if not down:
			_held.erase(k)


func _tick() -> void:
	ticks += 1
	_sync_held()
	var m := mouse()
	_mouse_moved = m != _last_mouse
	_last_mouse = m
	_input_tick()
	for p in panels:
		p.tick()
	for c in cmds:
		c.tick()
	if sub and sub.has_method("tick_anim"):
		sub.tick_anim()


## 换光标: 旧项回 −10, 新项 +10 (0x4b284d..0x4b28f6)
func _move_cursor() -> void:
	if prev > 0:
		cmds[prev - 1].mode = 3
		cmds[prev - 1].speed = 3
		cmds[prev - 1].shift(-10, 0)
	if sel > 0:
		cmds[sel - 1].mode = 3
		cmds[sel - 1].speed = 3
		cmds[sel - 1].shift(10, 0)
	prev = sel


## 0x4b25d0
func _input_tick() -> void:
	if _mouse_moved:   # 0x4b25f4: 鼠标动了 → 退出键盘模式
		kb = false
	# 0x4b262a: 按着左 / 右键 (0x466c80) → 退出键盘模式。询问框开着时也跑 (对话框输入 0x48bca0 在前、主菜单输入在后, 0x49c440 → 0x49c482),
	# 但询问框的点击被 _unhandled_input 拿去了, 所以这里直接看鼠标键状态: 键盘模式下点询问框按钮, 第一下不确认 (0x48d397 跳过) 但清掉键盘模式
	if held(K_LMB) or held(K_RMB) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		kb = false
	var picked := false
	_f1_tick()
	if not select_mode:
		# 关闭钮 (610..640, 0..30)
		close_q = 2
		if in_rect(0x262, 0, 0x280, 0x1e):
			close_q = 3
			if edge(K_LMB):
				Game.play_sound(0x12f)
				msg_close()
				close_menu(0)
				return
		if not kb:
			for k in 7:
				if not in_rect(5, 0x8f, 0x55, 0xb7 + 0x28 * k):   # 0x4b2738: 判定行高 40, 图标间距 39 (照原版)
					continue
				if page == 0:
					if sel != k + 1:
						Game.play_sound(0x145 + k)
					sel = k + 1
					hint = sel
				var blocked := false
				if edge(K_LMB):
					msg_close()
					if sub and sub.has_method("on_leave"):   # 0x4b27e2 / 0x4b27e7: 离开装备 / 奇术页的收尾
						sub.on_leave()
					if k + 1 == 5 and not State.test_flag(9):   # 天书要旗标 9
						say("此功能尚未啟動!!")
						Game.play_sound(0x135)
						blocked = true
					else:
						picked = true
						sel = k + 1
				if not blocked:
					_move_cursor()
				if picked:
					Game.play_sound(0x12f)
					_open_cmd(sel)
				break
	match page:
		0:
			_page0_keys()
		_:
			if sub and sub.has_method("tick"):
				sub.tick()


## 页 0 的键盘 (0x4b2ada..0x4b2f81)
func _page0_keys() -> void:
	if sel == 0:
		if edge(K_UP) or edge(K_DOWN):
			hint = 0
			sel = 1
			kb = true
			_move_cursor()
			Game.play_sound(0x145)
	else:
		var moved := false
		if rep(K_UP):
			sel -= 1
			if sel < 1:
				sel = 7
			kb = true
			moved = true
			Game.play_sound(0x144 + sel)
			hint = sel
		if rep(K_DOWN):
			sel += 1
			if sel > 7:
				sel = 1
			kb = true
			moved = true
			Game.play_sound(0x144 + sel)
			hint = sel
		if moved:
			_move_cursor()
	if edge(K_ENTER) or edge(K_SPACE) or edge(K_RIGHT):
		Game.play_sound(0x12f)
		if sel == 5 and not State.test_flag(9):
			msg_close()
			say("此功能尚未啟動!!")
			Game.play_sound(0x135)
			return
		if sel > 0:
			_open_cmd(sel)
	if rep(K_RMB) or rep(K_CTRL) or rep(K_ESC):
		if msg_open():   # 0x48d1d0: 主控 0xff01 有提示框 → 只关提示框 (0x48cf50)
			msg_close()
			return
		close_menu(0x130)


## 打开指令 k (1..7) 的页 (0x4b2915 / 0x4b2d6f 的分支表)
func _open_cmd(k: int) -> void:
	if sub and sub.has_method("on_leave"):
		sub.on_leave()
	sub = null
	match k:
		1:
			page = 1
			sub = Sw4MenuItem.new(self)
		2:
			page = 2
			sub = Sw4MenuEquip.new(self)
		3:
			page = 3
			sub = Sw4MenuQishu.new(self)
		4:
			page = 4
			sub = Sw4MenuJiguan.new(self)
		5:
			_enter_tianshu()
			return
		6:
			page = 6
			sub = Sw4MenuJizai.new(self)
		7:
			page = 7
			sub = Sw4MenuSystem.new(self)
	bg_cmd = maxi(sel, 1)


## 天书 (0x4b2986): 光标项回位, 光标清零, 回页 0, 模式 → 10, 音效 0x29, 0x4ce660 进天书城镇 (TianshuSwd4;
## 天书期间本菜单停用、隐藏, 离开 0x4d02e0 时回到这里的页 0)
func _enter_tianshu() -> void:
	if sel > 0:
		cmds[sel - 1].mode = 3
		cmds[sel - 1].speed = 3
		cmds[sel - 1].shift(-10, 0)
	prev = 0
	sel = 0
	page = 0
	bg_cmd = 1
	Game.play_sound(0x29)
	TianshuSwd4.open(self)


## field --menu= / tweaks field_menu 用苍之涛页号直达
func _open_page(czt_page: int) -> void:
	var k: int = CZT_PAGE_TO_CMD.get(czt_page, 0)
	if k <= 0:
		return
	sel = k
	_move_cursor()
	hint = k
	if k == 5 and not State.test_flag(9):
		say("此功能尚未啟動!!")
		Game.play_sound(0x135)
		return
	Game.play_sound(0x12f)
	_open_cmd(k)


# ---------------- 绘制 (0x4b3330) ----------------

func _draw() -> void:
	_c.draw_rect(Game.ui_full(), Color(0, 0, 0, 1))
	var bgq := 7 if select_mode else bg_cmd - 1
	Sw4Ui.act(_c, BG_ACT, bgq, Vector2.ZERO)
	if not select_mode:
		_draw_cmds()
		_draw_res(Vector2(32, 48))
		Sw4Ui.act(_c, BIRD_ACT, 0, Vector2(34, 478), ticks)
		Sw4Ui.act(_c, CLOSE_ACT, close_q, Vector2(0x262, 0))
	match page:
		0:
			for i in members.size():
				draw_panel(_c, members[i], panels[i].ipos())
		_:
			if sub and sub.has_method("draw"):
				sub.draw(_c)


## 0x4b3be0(5, 143)
func _draw_cmds() -> void:
	for k in 7:
		Sw4Ui.act(_c, CMD_ACT, k + 7, cmds[k].ipos())
	if sel > 0:
		Sw4Ui.act(_c, CMD_ACT, sel - 1, cmds[sel - 1].ipos(), ticks)
		if page == 0:
			draw_hint(_c, hint)


## 0x4b3da0(x, y)
func _draw_res(o: Vector2) -> void:
	var vals := [State.money, State.metal, State.wood, State.coal]
	var col := Sw4Ui.pal(15)
	for i in 4:
		var s := "%6d" % int(vals[i])
		var p := o + Vector2(0, 20 * i)
		Sw4Ui.tx(_c, s, p, Sw4Ui.F16, col, 1, col)
		Sw4Ui.tx(_c, s, p - Vector2(1, 0), Sw4Ui.F16, col, 1, col)


## 队员面板 0x4b3670(槽, x, y)。队员记录 0xc0db78 + 槽·0x5a4 (下列偏移相对记录)
static func draw_panel(ci: CanvasItem, slot: int, o: Vector2) -> void:
	var m: int = State.SWD4_SLOTS[slot]
	var d := State.member(m)
	Sw4Ui.act(ci, PANEL_ACT, 0, o)
	# 人物图像 0x4b35c0(槽, x+55, y+130): ACT 9018 动作 槽; 记录 +0x4e8 bit0 时再叠画一次 (0x4963a0 参数 0x28, 画法未确认, 不画)
	Sw4Ui.act(ci, FACE_ACT, slot, o + Vector2(0x37, 0x82))
	Sw4Ui.tx(ci, str(d.get("name", "")), o + Vector2(0x78, 0xa), Sw4Ui.F16, Sw4Ui.pal(26), 4)       # +0x4a0 "%s"
	Sw4Ui.tx(ci, "%2d級" % int(d.lv), o + Vector2(0xd2, 0xa), Sw4Ui.F16, Sw4Ui.pal(20), 4)          # +0x55a
	var y := o.y + 0x22
	var rows := [[int(d.hp), int(d.hp_max)], [int(d.mp), int(d.mp_max)], [int(d.sp), int(d.sp_max)]]   # +0x4e0/4e4, +0x4ec/4ee, +0x4f0/4f2
	for i in 3:
		var cur: int = rows[i][0]
		var mx: int = rows[i][1]
		var w := int(float(cur) / float(mx) * 84.0) if mx != 0 else 0   # 0x514978 = 84.0, _ftol
		Sw4Ui.bar(ci, BAR_ACT, i + 1, Vector2(o.x + 0x96, y + 0xc), maxf(w, 1))
		Sw4Ui.tx(ci, "    %4d/%4d" % [cur, mx], Vector2(o.x + 0x78, y), Sw4Ui.F16, Sw4Ui.pal(20), 4)
		Sw4Ui.act(ci, ICON_ACT, i, Vector2(o.x + 0x87, y + 0xc))
		y += 0x16
	Sw4Ui.tx(ci, "下一級經驗值:", Vector2(o.x + 0x82, y + 2), Sw4Ui.F12, Sw4Ui.pal(20), 4)
	var nxt := State.exp_threshold(int(d.lv), m) - int(d.exp)   # +0x4c8 − +0x4c4
	Sw4Ui.tx(ci, "%8d" % nxt, Vector2(o.x + 0xbe, y + 0x12), Sw4Ui.F12, Sw4Ui.pal(20), 4)


# ---------------- F1 详细说明 (0x4b4010 每帧 / 0x4b4170 画 / 0x4b42c0 标签 / 0x4b4270 收起) ----------------

## 0x4b4010: F1 (0x8a) 或在热区 (540..610, 420..440) 点左键 → 开 / 关; 面板移动器 0xcae8f0 模式 3 速 4, 目标偏移 (0, ∓135)
func _f1_tick() -> void:
	var hit := edge(K_F1)
	f1_hover = in_rect(0x21c, 0x1a4, 0x21c + 0x46, 0x1a4 + 0x14)
	if f1_hover and edge(K_LMB):
		hit = true
	if not hit:
		return
	f1.mode = 3
	f1.speed = 4
	if not f1_open:
		f1.shift(0, -0x87)
		f1_closing = false
		f1_open = true
	else:
		f1.shift(0, 0x87)
		f1_closing = true
		f1_open = false


## 0x4b4270: 收起 (目标设回 (90,480))
func f1_close() -> void:
	f1.mode = 3
	f1.speed = 4
	f1.to = Vector2(0x5a, 0x1e0)
	f1.done = false
	f1_closing = true
	f1_open = false


## 0x4b4170(desc): 打开或收起途中画 ACT 9040 动作 0 + 长说明 (3 行, 宽 440, 色 26); 收起到位后 [0xcaf964] = 0
func f1_draw(ci: CanvasItem, desc: String) -> void:
	f1.tick()
	if f1_closing and f1.done:
		f1_closing = false
	if not (f1_open or f1_closing):
		return
	var p := f1.ipos()
	Sw4Ui.act(ci, 9040, 0, p)
	Sw4Ui.para(ci, desc, p + Vector2(15, 5), 3, 440, 26)


## 0x4b42c0(540, 420): 「F1詳細說明」12px flags 2 色 7; 悬停时再画一次于 (539,419) 色 21
func f1_label(ci: CanvasItem) -> void:
	Sw4Ui.tx(ci, "F1詳細說明", Vector2(0x21c, 0x1a4), Sw4Ui.F12, Sw4Ui.pal(7), 2)
	if f1_hover:
		Sw4Ui.tx(ci, "F1詳細說明", Vector2(0x21b, 0x1a3), Sw4Ui.F12, Sw4Ui.pal(21), 2)


## 0x41b530: 键盘操作后把鼠标移到所选行 (测试时改调试鼠标位置)
func warp(p: Vector2) -> void:
	if field and field.get("_dbg_mouse_on"):
		field._dbg_mouse_ui = p
		return
	if DisplayServer.window_is_focused():
		_c.warp_mouse(p)
	_last_mouse = p


## 队伍第 k 位的队员槽 (0x52abb8) / 角色号
func slot_of(k: int) -> int:
	return int(members[k]) if k < members.size() else 0


func member_of(k: int) -> int:
	return State.SWD4_SLOTS[slot_of(k)]


## 0x49ac30(号, 60, 448): 第 20 段找到才画, 20px 色 26 描边 (flags 0x10)
static func draw_hint(ci: CanvasItem, id: int) -> void:
	if TEXT20.has(id):
		Sw4Ui.tx(ci, TEXT20[id], Vector2(0x3c, 0x1c0), Sw4Ui.F20, Sw4Ui.pal(26), 0x10)


## 选择对话框 0x48d080(x, y, w, h, 0, 0, 串, 2) + 0x48d700(1): 对白窗口 (像素宽高, 标志 8 不画翻页箭头), 选项 %B…
var _asking := false


func ask(text: String, x: int, y: int, w: int, h: int) -> void:
	_dlg.show_text(0xff01, [0, x, y, x, y, 0, w, h, 8], text, Color(0, 0, 0, 0.6), "", 2, 6)
	_asking = true


## 0x48d230: 已回答 → 选项号; 还没 → −1
func answer() -> int:
	if _asking and _dlg.windows.is_empty():
		_asking = false
		return _dlg.last_choice
	return -1


func emit_inventory() -> void:
	State.inventory_changed.emit()
