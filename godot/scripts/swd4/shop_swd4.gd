class_name ShopSwd4
extends CanvasLayer
## 黑龙 (SWD4.exe) 商店画面 (模式 5 买 / 6 卖), 640×480。逆向规格 scratchpad/shop4/swd4_shop_spec.json。
## field.open_shop 在黑龙时用本类代替 Shop (接口相同: goods / selling / left / closed); 主提示 (0x4807d0 → 0x48d080(144,300,352,96),
## 鼠标 (230,360)) 和苍之涛一样由 open_shop 负责, 选「买」→ 0x480510, 「卖」→ 0x480670, 页签状态按取消 → 回主提示 (0x481015, 音效 0x130),
## 右上角叉 → 直接关店 (0x480a3b, 无音效, left = true)。
## 和苍之涛的差别 (都按 SWD4.exe): 4 个页签 201/202/203/204 (表 0x529b28) ←→ 循环; 一页 9 行、行高 30 (清单 0x4820a0(140,74));
##   成交前不问「确定要购买吗」(状态 4 是死代码); 卖出不看 locked / 价格 (exe 里没有「不可贩卖」); 买恢复类成交后停在按钮状态,
##   买别的三类问「要马上装备吗?」; 队员卡比较攻 / 防 / 速 / 仙攻 / 仙防 5 项; F1 详细说明面板
## 状态 [0xa343fc]: 1 选页签 0x480cae / 2 改数量 0x481084 / 3 按钮 0x4816b6 / 5 问装备 0x481ae8
## 按键: 0x466c20 刚按下; 0x466cb0 = 第 1 帧, 之后计数 > 3 且 %3 == 0; 0x476f30 = 第 1 帧, 之后计数 > 10 且 % [+0x18e0] == 0
##   ([+0x18e0] 黑龙的值未确认, 按苍之涛 5)

signal closed

const TICK := 1.0 / 35.0
const PAL := BattleHudSwd4.PAL
const TABS := [201, 202, 203, 204]   # 0x529b28
const ROWS := 9
const ROW_H := 30
const BAR_LEN := 235
const SLOT_MASK := [1, 2, 8]          # 0x52ac34: 队员槽 → 可装备位 (rec+0xF9)
const SLOT_FLAGS := [1, 2, 4]         # 0x529944
const EQ_SLOT := {202: 0, 203: 1, 204: 2}

var goods: Array = []
var selling := false
var left := false
var field: Node

var _c: Control
var _state := 1
var _tab := 0
var _cursor := 0
var _top := 0
var _cart := {}          # 清单下标 → 数量 (0xa34410)
var _btn := 0            # 0xa34408
var _btn_hover := false  # 0xa34680
var _qty_act := 0        # 0xa34400: 1 减 / 2 加 (按下图闪 5 帧)
var _qty_n := 0
var _arrow := -1
var _arrow_n := 0
var _kb: bool:   # [0xb3dd34]: 全局键盘模式 (Game.kb_mode, 各画面共用一个标志; 以前是本画面自己的副本)
	get:
		return Game.kb_mode
	set(v):
		Game.kb_mode = v
var _f1 := false
var _ask := {}           # 「要马上装备吗?」
var _msg := ""
var _msg_t := 0.0
var _acc := 0.0
var _mpos := Vector2(-1, -1)
var _cnt := {}           # 按键按住计数
var _wheel := 0
var _members: Array = [] # 在队队员槽 (0x52abb8)
var _tex := {}


func _ready() -> void:
	layer = 12
	if field == null:
		field = get_parent()
	for s in 3:
		if State.test_flag(SLOT_FLAGS[s]):
			_members.append(s)
	_c = Control.new()
	_c.size = Game.ui_size()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	add_child(_c)
	_tab_change(0, false)


# ---------------- 数据 ----------------

func _sub() -> int:
	return int(TABS[_tab])


## 当前页签清单: 买 = 商品表里 sub == 页签的 (原顺序); 卖 = 背包里 sub == 页签的 (链表顺序 Sw4Bag.order, 新物品在表头)
func _list() -> Array:
	if not selling:
		return goods.filter(func(id): return int(Battle.obj(int(id)).get("sub", 0)) == _sub())
	var out: Array = []
	for it in Sw4Bag.order():   # 背包链表顺序 (0x487910 / 0x487fd0 模式 0: 持有 = +6 + +8)
		if State.item_count(int(it)) > 0 and int(Battle.obj(int(it)).get("sub", 0)) == _sub():
			out.append(int(it))
	return out


## 单价: 买 price (键 0x7d1 → rec+0x24), 卖 price >> 1 (0x48157f)
func price(id: int) -> int:
	var p := int(Battle.obj(id).get("price", 0))
	return p >> 1 if selling else p


func _total() -> int:
	var t := 0
	var l := _list()
	for i in _cart:
		if i < l.size():
			t += price(int(l[i])) * int(_cart[i])
	return t


## 现有 (0x487b60): 背包持有; 买且页签 ≠ 201 时加在队队员 6 个装备格里同编号件数 (0x483160)
func _have(id: int) -> int:
	var n := State.item_count(id)
	if not selling and _sub() != 201:
		for s in _members:
			var eq: Array = State.equip.get(State.SWD4_SLOTS[s], [])
			for k in mini(eq.size(), 6):
				if int(eq[k]) == id:
					n += 1
	return n


# ---------------- 逐帧 ----------------

func _input(e: InputEvent) -> void:
	if e is InputEventMouse:
		var p := (_c.make_input_local(e) as InputEventMouse).position
		if e is InputEventMouseMotion and p != _mpos:
			_kb = false   # 鼠标动了 → [0xb3dd34] = 0
		_mpos = p
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_wheel = 1
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_wheel = -1
	get_viewport().set_input_as_handled()


func _down(k: String) -> bool:
	match k:
		"left":
			return Input.is_key_pressed(KEY_LEFT) or Input.is_action_pressed("ui_left")
		"right":
			return Input.is_key_pressed(KEY_RIGHT) or Input.is_action_pressed("ui_right")
		"up":
			return Input.is_key_pressed(KEY_UP) or Input.is_action_pressed("ui_up")
		"down":
			return Input.is_key_pressed(KEY_DOWN) or Input.is_action_pressed("ui_down")
		"ok":
			return Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER) or Input.is_key_pressed(KEY_SPACE) or Input.is_action_pressed("ui_accept")
		"cancel":
			return Input.is_key_pressed(KEY_ESCAPE) or Input.is_key_pressed(KEY_CTRL) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		"lmb":
			return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		"f1":
			return Input.is_key_pressed(KEY_F1)
		"home":
			return Input.is_key_pressed(KEY_HOME)
		"end":
			return Input.is_key_pressed(KEY_END)
		"pgup":
			return Input.is_key_pressed(KEY_PAGEUP)
		"pgdn":
			return Input.is_key_pressed(KEY_PAGEDOWN)
	return false


func _edge(k: String) -> bool:
	return int(_cnt.get(k, 0)) == 1


func _rep3(k: String) -> bool:   # 0x466cb0
	var n := int(_cnt.get(k, 0))
	return n == 1 or (n > 3 and n % 3 == 0)


func _rep(k: String) -> bool:    # 0x476f30
	var n := int(_cnt.get(k, 0))
	return n == 1 or (n > 10 and n % 5 == 0)


func _process(delta: float) -> void:
	if Game.cursor:
		Game.cursor.set_state(9001, 9)
	_acc += delta
	while _acc >= TICK:
		_acc -= TICK
		for k in ["left", "right", "up", "down", "ok", "cancel", "lmb", "f1", "home", "end", "pgup", "pgdn"]:
			_cnt[k] = int(_cnt.get(k, 0)) + 1 if _down(k) else 0
		_tick()
		_wheel = 0
		if left or not is_inside_tree():
			return
	if _msg_t > 0:
		_msg_t -= delta
	_c.queue_redraw()


func _tick() -> void:
	if _qty_n > 0:
		_qty_n -= 1
	if _arrow_n > 0:
		_arrow_n = (_arrow_n + 1) % 6
	if not _ask.is_empty():
		_ask_tick()
		return
	var m := _mpos
	var clicked_btn := false
	if _msg_t <= 0:   # 没有对话框时 (0x48d1d0) 才做前置
		# F1 面板 0x4b4010
		if _edge("f1") or (_edge("lmb") and Rect2(440, 420, 70, 20).has_point(m)):
			_f1 = not _f1
		# 关闭叉
		if _edge("lmb") and m.x >= 610 and m.x < 640 and m.y >= 0 and m.y < 30:
			left = true
			_close()
			return
		if not _kb:
			for k in 4:
				if m.x >= 150 and m.x < 180 + 30 * k and m.y >= 4 and m.y < 36:
					if _edge("lmb"):
						_state = 1
						if k == _tab:
							_enter_rows()
						else:
							_tab_change(k)
						return
					break
			_btn_hover = false
			for k in 2:
				if m.x >= 570 and m.x < 600 and m.y >= 355 and m.y < 385 + 30 * k:
					_btn_hover = true
					_btn = k
					if _edge("lmb"):
						_state = 3
						clicked_btn = true
					break
	match _state:
		1:
			_browse()
		2:
			_rows()
		3:
			_buttons(clicked_btn)


func _browse() -> void:
	var l := _list()
	if _list_widget(l.size()):
		_cursor = 0
		_enter_rows()
		return
	if _rep("left"):
		_kb = true
		_tab_change((_tab + 3) % 4)
	elif _rep("right"):
		_kb = true
		_tab_change((_tab + 1) % 4)
	elif _edge("ok") or _edge("down"):
		_enter_rows()
	elif _edge("cancel"):
		_close()   # 回主提示 (0x481015): 音效 0x130, 由 open_shop 重新问
		return
	if not _kb and l.size() and _edge("lmb"):
		for k in ROWS:
			if _mpos.x >= 140 and _mpos.x < 480 and _mpos.y >= 74 and _mpos.y < 104 + 30 * k:
				Game.play_sound(0x12e)
				_cursor = k
				_enter_rows()
				break


func _enter_rows() -> void:
	if _list().is_empty():
		return
	_cart.clear()
	_state = 2


func _rows() -> void:
	var l := _list()
	_list_widget(l.size())
	if _rep3("left"):
		_kb = true
		_change(1)
	elif _rep3("right"):
		_kb = true
		_change(2)
	elif _edge("ok"):
		Game.warp_mouse(Vector2(586, 368))
		_btn = 0
		_state = 3
		return
	elif _edge("cancel"):
		_cursor = 0
		_top = 0
		Game.warp_mouse(Vector2(160, 14))
		Game.play_sound(0x130)
		_cart.clear()
		_state = 1
		return
	if _kb:
		return
	var m := _mpos
	for k in ROWS:
		if m.x >= 360 and m.x < 400 and m.y >= 74 and m.y < 104 + 30 * k:
			if k == _cursor and _rep3("lmb"):
				_change(1 if m.x < 380 else 2)
			break
	if _edge("lmb"):
		for k in mini(ROWS, l.size()):
			if m.x >= 140 and m.x < 480 and m.y >= 74 and m.y < 104 + 30 * k:
				Game.play_sound(0x12e)
				_cursor = k
				break


## 改数量 0x4812c3
func _change(act: int) -> void:
	_qty_act = act
	_qty_n = 5
	Game.play_sound(0x131)
	var l := _list()
	var i := _top + _cursor
	if i >= l.size():
		return
	var id := int(l[i])
	if not selling and act == 2 and _total() + price(id) > State.money:
		_msg = "金钱不够!!"
		_msg_t = 1.0
		Game.play_sound(0x135)
		_qty_act = 0
		return
	var n := int(_cart.get(i, 0))
	if act == 1:
		n = maxi(n - 1, 0)
	elif not selling:
		if n + 1 + State.item_count(id) <= 99:   # 0x481425: 持有 (不含已装备) + 购物车 ≤ 99
			n += 1
	else:
		n = mini(n + 1, State.item_count(id))
	_cart[i] = n


func _buttons(clicked: bool) -> void:
	if _rep3("up"):
		_kb = true
		_btn = 1 - _btn
	elif _rep3("down"):
		_kb = true
		_btn = 1 - _btn
	if _edge("ok") or clicked:
		_confirm()
	elif _edge("cancel"):
		Game.play_sound(0x130)
		_state = 2


func _confirm() -> void:
	if _btn == 1:   # 取消 0x481a32
		Game.play_sound(0x135)
		_cart.clear()
		_cursor = 0
		_state = 2
		return
	var total := _total()
	var l := _list()
	if selling:   # 0x4818ec
		for i in _cart:
			if int(_cart[i]) > 0 and i < l.size():
				Sw4Bag.take(int(l[i]), mini(int(_cart[i]), State.item_count(int(l[i]))), false, false)   # 0x488ca0(0): 卖时不移到表头; 先扣 +6 再扣 +8
				State.inventory_changed.emit()
		State.money += total
		_top = 0
		_cursor = 0
		_state = 2
		if total != 0:
			Game.play_sound(0x144)
		_cart.clear()
		if _list().is_empty():
			_state = 1
		return
	if total == 0:   # 0x4817a4
		Game.play_sound(0x135)
		_state = 2
		return
	Game.play_sound(0x144)
	for i in _cart:
		if int(_cart[i]) > 0 and i < l.size():
			var id := int(l[i])
			State.give_item(id, int(_cart[i]))   # 0x487570(背包, 号, n, 1): 加到 +8, 超 99 截 99 且 +6 清 0 (Sw4Bag.add)
	# 0x48184b: 加完物品后 0x471a50(5, 总价 [0xa3440c] 按 u16, 0) —— 装着 x41a 0x3a (消費符) 的法宝成长计数 (种类 5 当场 0x471680 结算), 再扣钱
	Sw4Artifact.count(5, total & 0xffff, 0)
	State.money -= total
	_cart.clear()
	if _sub() != 201:
		_state = 5
		Game.cancel_lock = 1
		var L := Dialog.tip_layout("要马上装备吗? %B确定./%B取消.", Vector2(320, 200))
		L.sel = 0
		_ask = L
		Game.warp_mouse(Vector2(370, 200))


## 「要马上装备吗?」回答 (0x481ae8): 确定 → 开主菜单 (0x4b2210 + 0x4b4640, 页 2 是否装备页未确认), 都回状态 2
func _ask_tick() -> void:
	var pick := -99
	if _rep("left") or _rep("up"):
		_ask.sel = maxi(int(_ask.sel) - 1, 0)
		Game.play_sound(0x12e)
	elif _rep("right") or _rep("down"):
		_ask.sel = mini(int(_ask.sel) + 1, 1)
		Game.play_sound(0x12e)
	elif _edge("ok"):
		pick = int(_ask.sel)
	elif _edge("cancel"):
		pick = -1
	elif _edge("lmb"):
		for k in (_ask.hits as Array).size():
			if (_ask.hits[k] as Rect2).has_point(_mpos):
				pick = k
	for k in (_ask.hits as Array).size():
		if (_ask.hits[k] as Rect2).has_point(_mpos) and int(_ask.sel) != k and not _kb:
			_ask.sel = k
	if pick == -99:
		return
	_ask = {}
	Game.cancel_lock = 0
	_state = 2
	if pick == 0 and field and field.has_method("open_equip_menu"):
		field.open_equip_menu()   # 黑龙主菜单装备页 (任务 B) 提供时才接


## 页签切换 0x480e1d
func _tab_change(k: int, snd := true) -> void:
	if snd:
		Game.play_sound(0x131)
	_tab = k
	_cart.clear()
	_state = 1
	_cursor = 0
	_top = 0


## 列表控件 0x48e630 (9 行); 返回本帧是否移动了光标
func _list_widget(count: int) -> bool:
	if count <= 0:
		return false
	var moved := false
	var by_mouse := false
	var m := _mpos
	var knob := int(float(_top) / count * BAR_LEN)
	var klen := int(float(ROWS) / count * BAR_LEN)
	var lm := _rep("lmb") and m.x >= 490 and m.x < 505
	if _rep("up") or _wheel > 0 or (lm and m.y >= 48 and m.y < 68):
		by_mouse = lm or _wheel > 0
		Game.play_sound(0x12e)
		_arrow = 0
		_arrow_n = 1
		_cursor -= 1
		if _cursor < 0:
			_cursor = 0
			_top = maxi(_top - 1, 0)
		moved = true
	elif _rep("down") or _wheel < 0 or (lm and m.y >= 318 and m.y < 343):
		by_mouse = lm or _wheel < 0
		Game.play_sound(0x12e)
		_arrow = 1
		_arrow_n = 1
		_cursor += 1
		if _cursor >= ROWS:
			_cursor = ROWS - 1
			_top += 1
			if _cursor + _top >= count:
				_top -= 1
		elif _cursor >= count:
			_cursor = count - 1
		moved = true
	elif _edge("pgup") or (lm and count > ROWS and m.y >= 78 and m.y < 78 + knob):
		by_mouse = lm
		Game.play_sound(0x139)
		if _cursor != 0:
			_cursor = 0
		else:
			_top = maxi(_top - ROWS, 0)
		moved = true
	elif _edge("pgdn") or (lm and count > ROWS and m.y >= 78 + knob + klen and m.y < 313):
		by_mouse = lm
		Game.play_sound(0x139)
		if count < ROWS:
			_cursor = count - 1
		elif _cursor != ROWS - 1:
			_cursor = ROWS - 1
		else:
			_top = mini(_top + ROWS, count - ROWS)
		moved = true
	elif _edge("home"):
		Game.play_sound(0x12e)
		_cursor = 0
		_top = 0
		moved = true
	elif _edge("end"):
		if count < ROWS:
			_cursor = count - 1
		else:
			_cursor = ROWS - 1
			_top = count - ROWS
		moved = true
	if moved and not by_mouse:
		_kb = true
		Game.warp_mouse(Vector2(380, 84 + ROW_H * _cursor))
	return moved


func _close() -> void:
	if not left:
		Game.play_sound(0x130)
	closed.emit()
	queue_free()


# ---------------- 绘制 0x481df0 ----------------

## 0x41a7b0 近似: style 1 单像素 / 2 下方影子 / 4 加粗 + 影子
func _tx(s: String, at: Vector2, fsz: int, col: Color, style := 4) -> void:
	var f: Font = Game.font_body
	var x := at.x
	var by := at.y + fsz * 0.88
	for ch in s:
		var half := ch.unicode_at(0) < 0x80
		var adv := fsz * 0.5 if half else float(fsz)
		if ch != " ":
			var fs := Game.half_size(fsz, 0) if half else fsz
			var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := Vector2(x + (adv - w) * 0.5, by)
			if style & 4:
				_c.draw_string(f, p + Vector2(1, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)
				_c.draw_string(f, p + Vector2(2, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)
				_c.draw_string(f, p + Vector2(1, 0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			elif style & 2:
				_c.draw_string(f, p + Vector2(0, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)
				_c.draw_string(f, p + Vector2(1, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)
			_c.draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += adv


## 按像素宽折行 (0x4885a0(字号 20, x, y, 3, 宽, 行高); 第 5 参数 3 含义未确认)
func _wrap(s: String, at: Vector2, w: float, lh: float) -> void:
	var line := ""
	var lw := 0.0
	var y := at.y
	for ch in s:
		var cw := 10.0 if ch.unicode_at(0) < 0x80 else 20.0
		if ch == "\n" or lw + cw > w:
			_tx(line, Vector2(at.x, y), 20, PAL[20], 4)
			y += lh
			line = ""
			lw = 0.0
			if ch == "\n":
				continue
		line += ch
		lw += cw
	if line != "":
		_tx(line, Vector2(at.x, y), 20, PAL[20], 4)


func _act(a: int, q: int, at: Vector2) -> void:
	UiAct.draw(_c, a, q, 0, at)


func _draw() -> void:
	var l := _list()
	var total := _total()
	_act(9026, 0, Vector2.ZERO)
	_act(9026, 1, Vector2(136, 43))
	_act(9026, 2, Vector2(136, 346))
	for h in [["物品名", 160], ["单价", 330], ["数量", 400], ["现有", 440]]:
		_tx(h[0], Vector2(h[1], 52), 12, PAL[15], 1)
	var xh := _mpos.x >= 610 and _mpos.x < 640 and _mpos.y >= 0 and _mpos.y < 30
	_act(9069, 3 if xh else 2, Vector2(610, 0))
	for k in 4:
		if k != _tab:
			_act(9060, k + 1, Vector2(150 + 30 * k, 4))
	_act(9061, _tab + 1, Vector2(150 + 30 * _tab, 4))   # 选页签时的跳动 (0x4cd450) 公式未确认, 固定 y = 4
	# 清单 0x4820a0(140, 74)
	for i in ROWS:
		var idx := _top + i
		if idx >= l.size():
			break
		var id := int(l[idx])
		var r := Battle.obj(id)
		var y := 74 + ROW_H * i
		var p := price(id)
		_tx(str(r.get("name", "")), Vector2(150, y), 20, PAL[21] if not selling and p > State.money - total else PAL[20])
		_tx("%6d" % p, Vector2(300, y), 20, PAL[20])
		_tx("%2d" % int(_cart.get(idx, 0)), Vector2(405, y), 20, PAL[20])
		_tx("%2d" % _have(id), Vector2(445, y), 20, PAL[26])
		_act(9026, 3, Vector2(360, y - 5))
		_act(9026, 4, Vector2(370, y - 5))
		if i == _cursor and _state >= 2:
			if _qty_n > 0 and _qty_act > 0:
				_act(9026, 4 + _qty_act, Vector2(360 if _qty_act == 1 else 370, y - 5))
			_c.draw_rect(Rect2(130, y - 10, 350, 32), Color8(255, 255, 255, 0x46))
			var icon := str(r.get("icon", ""))
			if icon != "":
				if not _tex.has(icon):
					_tex[icon] = Game.load_texture(icon)   # 要留住引用, 否则这一帧画完前就释放 (画成白块)
				var t: Texture2D = _tex[icon]
				if t:
					_c.draw_texture(t, Vector2(508, 70))   # 物品 ACT 动作 0 (锚点未核对, 按左上角画)
			_wrap(str(r.get("note", "")), Vector2(151, 354), 290, 26)
	# 滚动条 0x48ef60
	if l.size() > ROWS:
		_act(9042, 0, Vector2(485, 43))
		_c.draw_rect(Rect2(490, 78 + int(float(_top) / l.size() * BAR_LEN), 13, int(float(ROWS) / l.size() * BAR_LEN)), Color.WHITE)
		if _arrow >= 0 and _arrow_n > 0:
			_act(9069, _arrow, Vector2(483, 53) if _arrow == 0 else Vector2(483, 308))
	# F1 标签 / 面板 (滑动轨迹未确认, 直接画在终点 (136, 345))
	var fh := Rect2(440, 420, 70, 20).has_point(_mpos)
	_tx("F1详细说明", Vector2(439, 419) if fh else Vector2(440, 420), 12, PAL[21] if fh else PAL[7])
	_act(9926, 33, Vector2(360, 4))
	_tx("%d" % State.money, Vector2(390, 12), 16, PAL[15], 1)
	_tx("%d" % State.money, Vector2(389, 12), 16, PAL[15], 1)
	_tx("总价:%7d" % total, Vector2(160, 440), 20, PAL[26])
	_tx("余额:%7d" % (State.money + total if selling else State.money - total), Vector2(330, 440), 20, PAL[26])
	if _f1 and _cursor + _top < l.size():
		_act(9026, 2, Vector2(136, 345))
		_wrap(str(Battle.obj(int(l[_top + _cursor])).get("desc", "")), Vector2(151, 350), 290, 26)
	# 按钮区 0x482750
	_act(9026, 16 if selling else 15, Vector2(540, 315))
	_act(9026, 15 if selling else 16, Vector2(580, 315))
	_act(9026, 17, Vector2(562, 312))
	for k in 2:
		_tx(["确定", "取消"][k], Vector2(545, 360 + 30 * k), 12, PAL[26])
		_act(9026, 7 + k, Vector2(570, 355 + 30 * k))
	if _state == 3 or _btn_hover:
		_act(9026, 9 + _btn, Vector2(570, 355 + 30 * _btn))   # 光点 9026/18 (0x495ea0 缩放 0.5) 参数未确认, 不画
	_draw_cards(l)
	if not _ask.is_empty():
		_c.draw_rect(Rect2(0, 0, 640, 480), Color8(0, 0, 0, 0x78))
		Dialog.draw_tip_layout(_c, _ask, int(_ask.sel))
	elif _msg_t > 0:
		Dialog.draw_tip_layout(_c, Dialog.tip_layout(_msg, Vector2(320, 200)))


## 队员卡 0x482960 + 装备比较 0x482ab0
func _draw_cards(l: Array) -> void:
	var cur := _top + _cursor
	var item := int(l[cur]) if cur < l.size() else 0
	for i in _members.size():
		var s: int = _members[i]
		_act(9018, s + 3, Vector2(40, 155 + 106 * i))
		if _state != 2 or _tab == 0 or item == 0:
			continue
		var r := Battle.obj(item)
		if int(r.get("x803", r.get("x514", 0))) & SLOT_MASK[s]:
			_compare(s, Vector2(65, 78 + 100 * i), r, item)
			var sk := UiAct.frame(9008, 6, 0)
			Dialog.draw_nine(_c, sk.tex if not sk.is_empty() else null, Rect2(6, 64 + 100 * i, 120, 100), true)
		else:
			_tx("不能装备", Vector2(56, 109 + 100 * i), 16, PAL[2])


func _compare(s: int, at: Vector2, r: Dictionary, id: int) -> void:
	var eq: Array = State.equip.get(State.SWD4_SLOTS[s], [])
	var k: int = EQ_SLOT.get(_sub(), 0)
	var old := int(eq[k]) if k < eq.size() else 0
	if old == id:
		_tx("装备中", at + Vector2(1, 31), 16, PAL[2])
		return
	var o := Battle.obj(old) if old else {}
	var y := at.y
	for kv in [["攻击", "atk"], ["防御", "def"], ["速度", "spd"], ["仙攻", "matk"], ["仙防", "mdef"]]:
		y += 16
		var d := int(r.get(kv[1], 0)) - int(o.get(kv[1], 0))
		if d > 0:
			_tx("%s+%3d" % [kv[0], d], Vector2(at.x, y), 12, PAL[10], 2)
		elif d < 0:
			_tx("%s-%3d" % [kv[0], -d], Vector2(at.x, y), 12, PAL[2], 2)
		else:
			_tx(kv[0], Vector2(at.x, y), 12, PAL[7], 2)
