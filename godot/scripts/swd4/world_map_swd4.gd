class_name WorldMapSwd4
extends CanvasLayer
## 黑龙 (SWD4.exe) 模式 11「大地图选点」: 符紙鶴 (物品 0xc03)、乘龍念法 (奇术 0x14c2)、事件 0xc7 共用 (规格 scratchpad/taskH/A/spec.md)。
## 原版: 进入 0x488e90(w); 每帧 0x49c4c8 → 输入 0x4890c0 / 更新 0x489490 / 绘制 0x489710; 退出 0x489040 (模式回 0)。
## 用法: var ev := await WorldMapSwd4.run(field, w)  → 选「是」到达后返回节点事件号 (7360…), Esc 取消返回 −1。
## 没有另外的「乘龙飞行」: [0xa35538] 只是允许 Esc 取消 (0x48943c 唯一读取点)。

signal closed(ev: int)

## MAPS.DAT 偏移表第 14 项 ([0x52e6ec], 0x406a66 → 0x488cc0): ACT, 动作, x, y, 编号 (= 显示旗标), 事件, 名字。
## 0x488cc0 头插链表 [0xa353b0], 所以遍历顺序是文件倒序 —— 这里已按遍历顺序 (3824 在前) 排好。
## w / h = ACT 17501 该动作首帧图大小 (0x43a850 +0xc / +0xe)。
const NODES := [
	{"act": 17501, "q": 6, "x": 320, "y": 100, "id": 3824, "ev": 7367, "name": "雲中界", "w": 95, "h": 79},
	{"act": 17501, "q": 5, "x": 217, "y": 393, "id": 3823, "ev": 7365, "name": "蜀地", "w": 93, "h": 93},
	{"act": 17501, "q": 4, "x": 413, "y": 248, "id": 3822, "ev": 7364, "name": "秦地", "w": 93, "h": 93},
	{"act": 17501, "q": 3, "x": 873, "y": 267, "id": 3821, "ev": 7363, "name": "楚地", "w": 93, "h": 93},
	{"act": 17501, "q": 2, "x": 895, "y": 166, "id": 3820, "ev": 7362, "name": "齊地", "w": 93, "h": 93},
	{"act": 17501, "q": 1, "x": 606, "y": 242, "id": 3819, "ev": 7361, "name": "韓魏", "w": 93, "h": 93},
	{"act": 17501, "q": 0, "x": 672, "y": 344, "id": 3818, "ev": 7360, "name": "韓楚邊境", "w": 93, "h": 93},
]
## 当前世界地图 → 0x488e90 参数 (奇术 0x4b8f2a.. / 物品 0x4be92c.. 同一张表); 不在表里的地图不进界面
const MAP_NODE := {12001: 3818, 12002: 3819, 12003: 3820, 12005: 3821, 12006: 3822, 12007: 3823, 12004: 3824}
const CRANE := 0xc03
const CLOUD_NODE := 3824

## 这几个 ACT 不在 ui/acts.json (all_map2.act 槽 2500–2503、all_magic.act 槽 2500), 全是单帧、锚点 0 (见 scratchpad/taskH/A/wm_acts.json)
const IMG_MAP := "ui/all_map2/0001_大地图/000.png"            # ACT 17500 动作 0, 1293×640
const IMG_NODE := ["ui/all_map2/0008_韩楚边境/000.png", "ui/all_map2/0007_韩魏/000.png", "ui/all_map2/0006_齐/000.png",
	"ui/all_map2/0004_楚/000.png", "ui/all_map2/0003_秦/000.png", "ui/all_map2/0005_蜀/000.png", "ui/all_map2/0009_云中界/000.png"]   # ACT 17501 动作 0..6
const IMG_LABEL := "ui/all_map2/0002_大地图用名称版/000.png"   # ACT 17502 图集
const LABEL_RECT := [[0, 156, 97, 26], [0, 0, 68, 26], [0, 52, 68, 26], [0, 26, 68, 26], [0, 78, 68, 26], [0, 104, 68, 26], [136, 0, 68, 26],
	[0, 130, 97, 26], [68, 0, 68, 26], [68, 52, 68, 26], [68, 26, 68, 26], [68, 78, 68, 26], [68, 104, 68, 26], [136, 26, 68, 26]]   # 动作 0..13
const IMG_CLOUD_ISLE := "ui/all_map2/0010_云中界_平常/000.png"  # ACT 17503 动作 0
const IMG_CLOUD := "ui/all_magic/0041_大地图云/000.png"        # ACT 8500 动作 0
const MARK_ACT := 9135   # 0x23af 当前位置标记

# ---- 跨次保留的全局 (原版 .data / bss; 只有 [0x529b38] 存档) ----
static var cancel_ok := false     # [0xa35538]
static var kind := 0              # [0xa3553c] 1 = 符纸鹤 (选「是」时扣一张); 0x489040 不清
static var _sel := 3818           # [0x529b3a]
static var _sel_pos := Vector2i.ZERO   # [0xa35268] / [0xa3526c]
static var _view := Vector2i.ZERO      # [0xa354fc] / [0xa35500] 视点中心
static var _mark := Vector2i.ZERO      # [0xa35504] / [0xa35508] 当前位置标记
static var _scroll := Vector2i.ZERO    # [0xa3550c] / [0xa35510]
static var _bob_tick := 0         # [0xa35520]
static var _copy := {}            # 0xa353b8 选中节点拷贝 (0x489d90; 没找到时保留上次的)
static var _cur_fallback := 3818  # State 没有 sw4_wm_node 字段时用


## [0x529b38] 当前节点 (.data 初值 3818; 存档 +0x0fe, 读档 0x4a5edd; 新游戏不重置)
static func cur_node() -> int:
	if "sw4_wm_node" in State:
		return int(State.get("sw4_wm_node"))
	return _cur_fallback


static func set_cur_node(v: int) -> void:
	if "sw4_wm_node" in State:
		State.set("sw4_wm_node", v)
	else:
		_cur_fallback = v


## 0x489070(k): 当前节点旗标没置 → false; 否则 [0xa35538] = 1、[0xa3553c] = k (之后条件失败也不撤销)
static func arm(k: int) -> bool:
	if not State.test_flag(cur_node()):
		return false
	cancel_ok = true
	kind = k
	return true


## 菜单用: 当前地图对应的 0x488e90 参数; 不在表里 → 0 (原版此时什么都不做)
static func node_for_map(map_id: int) -> int:
	return int(MAP_NODE.get(map_id, 0))


## 打开界面并等它结束。返回到达事件号 (−1 = 取消)。field.busy 期间保持 true。
static func run(field: Node, w: int) -> int:
	var ui := WorldMapSwd4.new()
	ui.field = field
	ui.arg = w
	var was_busy: bool = field.get("busy") if field else false
	if field:
		field.busy = true
	(field if field else Engine.get_main_loop().root).add_child(ui)
	var ev: int = await ui.closed
	if field and is_instance_valid(field):
		field.busy = was_busy
		if field.has_method("fade"):
			# 原版全局淡入淡出: 到达 → 保持全黑等事件淡入; 取消 → 进入时已淡入到 0
			field.fade(1, Color.BLACK, 255 if ev > 0 else 0, 255 if ev > 0 else 0)
	return ev


var field: Node
var arg := 0
var state := 0           # [0xa35514]
var kb := false          # [0xa3552c] 键盘模式
var dragging := false    # [0xa35530]
var _drag_from := Vector2i.ZERO   # [0xac3e00] / [0xac3e04]
var _snap := Vector2i(-99999, -99999)   # 鼠标快照 0xac3f20
var _cloud_on := false   # [0xa35534]
var _bob := 0            # [0xa35518]
var _bob_down := false   # [0xa3551c]
var _target := Vector2i.ZERO   # 拷贝 +0x114 / +0x118 (选「是」后加半宽高)
var _clouds: Array = []  # {p: Vector2, v: Vector2}
var _cloud_draw: Array = []   # 本帧画的位置 (画后才移动)
var _fade_a := 0.0       # 0xac3deb
var _fade_to := 0.0      # 0xac3dad
var _fade_step := 0.0    # [0xac3d90]
var _fade_done := false  # [0xc11b20]
var _ev_out := -1

var _c: Control
var _dlg: Dialog
var _asking := false
var _acc := 0.0
var _edge := {}
var _rep := {}
var _held := {}
var _tex := {}


func _ready() -> void:
	layer = 12
	_c = Control.new()
	_c.size = Game.ui_size()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	add_child(_c)
	_dlg = Dialog.new()
	_dlg.field = field
	add_child(_dlg)
	_dlg.layer = 13
	_enter(arg)


func _node(id: int) -> Dictionary:
	for n in NODES:
		if int(n.id) == id:
			return n
	return {}


func _mouse() -> Vector2:
	if field and field.get("_dbg_mouse_on"):
		return field._dbg_mouse_ui
	return _c.get_local_mouse_position()


func _mouse_i() -> Vector2i:
	var m := _mouse()
	return Vector2i(int(m.x), int(m.y))


## 0x488e90(w)
func _enter(w: int) -> void:
	if w != 0:
		set_cur_node(w)
	var n := _node(cur_node())
	if not n.is_empty():
		kb = true
		_snap = _mouse_i()
		_sel = int(n.id)
		_sel_pos = Vector2i(int(n.x), int(n.y))
		_center(int(n.x), int(n.y))
		_mark = Vector2i(int(n.x) + int(n.w) / 2, int(n.y) + int(n.h) / 2)
		_view = _mark
	_cloud_on = State.test_flag(CLOUD_NODE)   # [0xa35534] = test_flag(0xef0)
	state = 0
	_bob = 0
	_bob_down = false
	_spawn_clouds()   # 0x4867b0(8500, 0)
	_fade(255.0, 0.0, 20.0)   # 0x4aa290(255, 0, 黑, 20)


## 0x489040
func _exit(ev: int) -> void:
	cancel_ok = false
	_clouds.clear()   # 0x486d00
	_ev_out = ev
	closed.emit(ev)
	queue_free()


## 0x489e40
func _clamp() -> void:
	_scroll.x = clampi(_scroll.x, -653, 0)
	_scroll.y = clampi(_scroll.y, -160, 0)


## 0x489ed0
func _center(x: int, y: int) -> void:
	_scroll = Vector2i(320 - x, 240 - y)
	_clamp()


func _fade(from: float, to: float, step: float) -> void:
	_fade_a = from
	_fade_to = to
	_fade_step = step
	_fade_done = false


# ---------------- 输入采集 (同 MainMenuSwd4) ----------------

func _unhandled_input(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	# 询问框 (选项按钮输入 0x48d380, 苍之涛 0x465656 同): 回车 / 空格确认当前项, 左键见下 —— 本界面自己的 Dialog, field 收不到
	if not _dlg.windows.is_empty():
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
		if e.keycode == KEY_CTRL and e.location == KEY_LOCATION_RIGHT:
			k = 0x83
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
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
		if e.pressed:
			_edge[0x100] = true
			_held[0x100] = true
		else:
			_held.erase(0x100)


func _process(delta: float) -> void:
	if Game.cursor:
		Game.cursor.set_state(9001, 8 if dragging else 9)
		Game.cursor.fps = GameCursor.FPS_FIELD
	_acc += delta
	while _acc >= Sw4Ui.TICK:
		_acc -= Sw4Ui.TICK
		tick()
		_edge.clear()
		_rep.clear()
		if not is_inside_tree() or _ev_out != -1 or is_queued_for_deletion():
			return
	_c.queue_redraw()


## 一帧: 0x4890c0 → 0x489490 → 0x489710 里会改状态的部分 (浮动 / 云 / 淡入淡出)
func tick() -> void:
	_do_input()
	if is_queued_for_deletion():
		return
	_update()
	if is_queued_for_deletion():
		return
	_draw_step()


## 0x4890c0 (输入)
func _do_input() -> void:
	if State.test_flag(0x1f4f):
		return
	var m := _mouse_i()
	if m != _snap:
		kb = false
		_snap = m
	if state != 0:
		return
	var click := false
	if not kb:
		if _edge.has(0x100):
			dragging = true
			_drag_from = m
			if _hover(m):
				click = true
		if dragging:
			if _held.has(0x100):
				_scroll += m - _drag_from
				_clamp()
				_drag_from = m
			else:
				dragging = false
		else:
			if m.x < 10 or m.x > 630 or m.y < 10 or m.y > 470:
				if m.x < 10:
					_scroll.x += 10
				if m.x > 630:
					_scroll.x -= 10
				if m.y < 10:
					_scroll.y += 10
				if m.y > 470:
					_scroll.y -= 10
				_clamp()
			_hover(m)
	if _rep.has(MainMenuSwd4.K_RIGHT) or _rep.has(MainMenuSwd4.K_UP):
		kb = true
		_key_pick(0)
	if _rep.has(MainMenuSwd4.K_LEFT) or _rep.has(MainMenuSwd4.K_DOWN):
		kb = true
		_key_pick(1)
	if _edge.has(MainMenuSwd4.K_ENTER) or _edge.has(MainMenuSwd4.K_SPACE) or click:
		kb = true
		if _sel != 0:
			dragging = false
			var n := _node(_sel)   # 0x489d90: 只拷旗标置位、编号相符的; 没有就保留上次的拷贝 (原版照样问)
			if not n.is_empty() and State.test_flag(int(n.id)):
				_copy = n
			Game.cancel_lock = 1   # 0x48d700(1)
			_dlg.show_text(0xff01, [0, 180, 150, 180, 150, 0, 280, 90, 8],
				"%%C9%s  %%C0是否進入？%%N          %%B是. / %%B否." % str(_copy.get("name", "")), Color(0, 0, 0, 0.6), "", 2, 6)
			_asking = true
			_warp(Vector2(364, 210))   # 0x41b530
			state = 1
	if cancel_ok and (_edge.has(0x83) or _edge.has(MainMenuSwd4.K_CTRL) or _edge.has(MainMenuSwd4.K_ESC)):
		_exit(-1)


func _warp(p: Vector2) -> void:
	if field and field.get("_dbg_mouse_on"):
		field._dbg_mouse_ui = p
	elif DisplayServer.window_is_focused():
		_c.warp_mouse(p)
	_snap = Vector2i(int(p.x), int(p.y))   # 未确认: 0x41b530 是否同步快照 (按菜单 warp 的做法)


## 0x489b00(x, y): 鼠标模式先清选中; 第一个命中 (闭区间) 的旗标节点
func _hover(m: Vector2i) -> bool:
	if not kb:
		_sel = 0
	for n in NODES:
		if not State.test_flag(int(n.id)):
			continue
		var x0 := int(n.x) + _scroll.x
		var y0 := int(n.y) + _scroll.y
		if m.x >= x0 and m.x <= x0 + int(n.w) and m.y >= y0 and m.y <= y0 + int(n.h):
			_sel_pos = Vector2i(int(n.x), int(n.y))
			_sel = int(n.id)
			return true
	return false


## 0x489c00(dir): dir 0 找 x 严格更大、dir 1 找 x 严格更小的最近节点 (初值 10000, 严格 <)
func _key_pick(dir: int) -> void:
	var best := 10000
	var bx := 0
	var by := 0
	for n in NODES:
		if not State.test_flag(int(n.id)):
			continue
		var x := int(n.x)
		if dir == 0 and x > _sel_pos.x and x - _sel_pos.x < best:
			bx = x
			by = int(n.y)
			best = x - _sel_pos.x
			_sel = int(n.id)
		elif dir == 1 and x < _sel_pos.x and _sel_pos.x - x < best:
			bx = x
			by = int(n.y)
			best = _sel_pos.x - x
			_sel = int(n.id)
	if bx != 0:
		_sel_pos = Vector2i(bx, by)
		var sx := bx + _scroll.x
		if sx < 0 or sx > 640:
			_center(bx, by)


## 0x489490
func _update() -> void:
	match state:
		1:
			if _asking and _dlg.windows.is_empty():
				_asking = false
				if _dlg.last_choice == 0:
					set_cur_node(_sel)
					state = 2
					_target = Vector2i(int(_copy.get("x", 0)) + int(_copy.get("w", 0)) / 2, int(_copy.get("y", 0)) + int(_copy.get("h", 0)) / 2)
					if kind == 1:
						Sw4Bag.take(CRANE, 1)   # 0x487d60(0xc0f220, 0xc03, 1)
						State.inventory_changed.emit()
				else:
					state = 0
		2:
			var d := Vector2(_target - _view)
			var l := d.length()
			var u := d / l if l > 0.0 else Vector2.ZERO
			if l <= 5.0:
				state = 3
				_fade(0.0, 255.0, 20.0)   # 0x4aa290(0, 255, 黑, 20)
			else:
				_mark += Vector2i(int(u.x * 5.0), int(u.y * 5.0))   # ftol 向零
				_view = _mark
				_center(_mark.x, _mark.y)
		3:
			if _fade_done:
				state = 0
				_exit(int(_copy.get("ev", 0)))   # 事件 (角色 0xff01, 节点 +0x126) 由调用方执行


## 0x4897e0 浮动 / 0x486b60 云 / 0x4aa340 淡入淡出 —— 原版在绘制函数里推进
func _draw_step() -> void:
	if _cloud_on:
		if _bob_tick % 5 == 0:
			if not _bob_down:
				_bob += 1
				if _bob >= 4:
					_bob_down = true
			else:
				_bob -= 1
				if _bob <= 0:
					_bob_down = false
		_bob_tick += 1
	_cloud_draw.clear()
	var dead := 0
	var keep: Array = []
	for c in _clouds:
		_cloud_draw.append(Vector2(int(_scroll.x + c.p.x), int(_scroll.y + c.p.y)))
		c.p += c.v
		if c.p.x < -20.0 or c.p.y < -20.0:
			dead += 1
		else:
			keep.append(c)
	_clouds = keep
	for i in dead:
		_clouds.push_front(_cloud(randi() % 100 + 1290, randi() % 100 + 640))   # 0x4869b0
	if _fade_step != 0.0:
		var diff := _fade_to - _fade_a
		_fade_done = false
		if absf(diff) <= _fade_step:
			if _fade_to == 0.0:
				_fade_step = 0.0
			_fade_a = _fade_to
			_fade_done = true
		else:
			_fade_a = clampf(_fade_a + signf(diff) * _fade_step, 0.0, 255.0)


func _cloud(x: int, y: int) -> Dictionary:
	var ang := float(randi() % 30 + 220)
	var s := (float(randi() % 5) + 2.0) / 10.0
	var r := deg_to_rad(fmod(ang + 270.0, 360.0))
	return {"p": Vector2(x, y), "v": Vector2(cos(r) * s, -sin(r) * s)}


## 0x4867b0: rand(4)+4 朵, 头插
func _spawn_clouds() -> void:
	var n := randi() % 4 + 4
	for i in n:
		_clouds.push_front(_cloud(randi() % 640 + 400, randi() % 480 + 200))


func _t(p: String) -> Texture2D:
	if not _tex.has(p):
		_tex[p] = Game.load_texture(p)
	return _tex[p]


func _img(p: String, pos: Vector2i) -> void:
	var t := _t(p)
	if t:
		_c.draw_texture(t, Vector2(pos))


## 0x489710
func _draw() -> void:
	_c.draw_rect(Rect2(Vector2.ZERO, Game.ui_size()), Color.BLACK)
	_img(IMG_MAP, _scroll)
	if _cloud_on:
		_img(IMG_CLOUD_ISLE, _scroll + Vector2i(320, 100 - _bob))
	var cur := cur_node()
	var lt := _t(IMG_LABEL)
	for n in NODES:
		var id := int(n.id)
		if not State.test_flag(id):
			continue
		var q := int(n.q)
		var base := Vector2i(int(n.x), int(n.y)) + _scroll
		if id == cur or id == _sel:
			_img(IMG_NODE[q], base - Vector2i(0, _bob if id == CLOUD_NODE else 0))
		var lq := q + 7 if id == _sel else q
		if lt:
			var r: Array = LABEL_RECT[lq]
			var lp := base - Vector2i(0, 30 if id == CLOUD_NODE else 8)
			_c.draw_texture_rect_region(lt, Rect2(Vector2(lp), Vector2(r[2], r[3])), Rect2(r[0], r[1], r[2], r[3]))
		if id == cur:
			Sw4Ui.act(_c, MARK_ACT, 0, Vector2(_mark + _scroll))
	var ct := _t(IMG_CLOUD)
	if ct:
		for p in _cloud_draw:
			_c.draw_texture(ct, p)
	if _fade_a > 0.0:
		_c.draw_rect(Rect2(Vector2.ZERO, Game.ui_size()), Color(0, 0, 0, _fade_a / 255.0))
