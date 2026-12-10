class_name SaveLoadSwd4
extends CanvasLayer
## 黑龙 (SWD4.exe) 存档 / 读档画面, 640×480。SaveLoadScreen._ready 在黑龙时实例化本类代替自己 (接口相同: mode / from_title /
## thumb / field / saved, 关闭时发 closed(loaded))。逆向规格 scratchpad/title/swd4_title_save_spec.json 的 save_load 一节。
##   打开: 存 0x4a5770(0x10000000) 模式 2 / 读 0x4a6bc0(0x10000000) 模式 3。槽数 [0xc10c64] = 99 (00–98), 旗标 8005 置位时 500;
##     一屏 3 行 (列表控件 0xc10c40 / 0xc10a48, 行高 130)。存、读各记各的 top / 光标 ([0xc10c28]/[0xc10c2c] 存, [0xc10c30]/[0xc10c34] 读);
##     关存档画面时把存档的位置抄给读档 (0x4a58cc)。本次运行第一次打开 (存或读, [0x52ab54] 初值 1, 0x4a5854 / 0x4a6c9a) 时
##     位置清零并找最新存档 0x4a7070 (槽 0..98, 年 → 月 → (日×24+时)×60+分, ≥ 取后者; 结果 > 0 才生效: top = 该槽, 光标 0)
##   绘制 0x4a4080: 整屏 0xff1a1a1a → ACT 9012/0 底图 (0,0) → ACT 9069 动作 2 / 3 (悬停) 叉 (610,0) →
##     「存檔」/「讀檔」字体 20 色 [0xac4d6e] (调色板 15) 画在 (120,8) 和 (119,8) (flags 1) →
##     每行 k: ACT 9012/1 (65, 40+130k); 编号「%02d」(90, 44+130k) 字体 16 色 [0xac4d84] (调色板 26);
##       有档: 队员 m<3 若 party[m]≠0: ACT 9018 动作 party[m]+2 (250+80m, 155+130k),「%2d级」(230+80m, 50+130k) 色 [0xac4d78] (调色板 20);
##       资源 ACT 9926 动作 33/30/31/32 (530, 48+130k+20j), 数值「%d」(560, 55+130k+20j) 色 20: 钱 [0xc0f208] / 金属 [0xc0f210] /
##       木 [0xc0f20c] / 煤 [0xc0f214]; 日期「%4d/%02d/%02d」(465, 140+130k), 时间「%3d:%02d」(550, 140+130k) 色 26;
##       光标那一行的地图名 (50, 450) 色 26 → 缩略图 0x498650 (82, 60+130k) 110×80 → 光标框 ACT 9012/2 (65, 40+130×光标) →
##     暗化 (65, 40+130k, 563, 126) 黑 alpha [0x52ab50+k]: 光标行每帧 −10 到 0 (0 不画), 其余 +10 到 150 → 滚动条 0x48ef60
##   滚动条 0x48ef60 (控件 0xc10c40: ACT 9012/3, 基点 (20,80), 轨长 +0x34 = 257, 滑块宽 +0x30 = 13): 总数 > 3 才画;
##     底图 (20,80); 滑块白色实心 (25, 115 + ftol(top/总数×257), 13, ftol(3/总数×257)) (0x48e6b6 / 0x48efbf);
##     刚滚动时 (+0x60 或计数 +6 ≠ 0) 画按下的箭头 ACT 9069 动作 0 (18, 90) / 动作 1 (18, 80+257+30), 计数 5 帧 (0x48f07c)
##   0x4b3d40(34, 478) 未逆向, 不画
##   所有文字都是 flags 4 (加粗 + 影子), 只有标题是 flags 1 画两遍
## 输入: 列表控件 0x48e630 (↑↓ 0x12e、PgUp/PgDn 0x139、Home/End 0x12e、滚轮 = ↑↓、上下箭头 / 轨道点按) + 画面 0x4a5a46:
##   点行 x∈[68,628) y∈[40,420) → 光标 = (y−32)/130 (变了播 0x12e), 双击 = 确认; 确认键 Enter / 空格 / 手柄 0;
##   取消 Ctrl / 手柄 1 / Esc / 右键 / 点叉 (610–640, 0–30) → 0x130; 有覆盖确认框时只关框 (0x4a5d6d)
##   存档确认 0x12f: 有档 → 确认框 0x48d080(180, 70+130c, 320, 64)「确定要覆盖吗? %B確定./%B放棄.」;
##     空档 → 0x4bee50 (神秘道具 0xbff 扣 1 个, 由调用方按 saved 处理) → 写档 → 重读 → 0x48d080(224, 70+130c, 192, 64, 100, 100)
##     「存檔完畢!!」(第 5、6 参数 100 → 1000 毫秒后自动关, 同苍之涛 1 秒), 关掉后整个画面关
##   读档确认 0xa: 当帧读 (0x4a5db0), 成功 → 模式 0; 空档什么都不做

signal closed(loaded: bool)

const TICK := 1.0 / 35.0
const ROW_H := 130
const PAL := BattleHudSwd4.PAL

static var _pos := {"save": [0, 0], "load": [0, 0]}   # [top, 光标]
static var _first := true   # [0x52ab54]

var mode := "save"
var from_title := false
var thumb: Image
var field: Node
var saved := false

var _c: Control
var total := 99
var top := 0
var cursor := 0
var _info: Array = [{}, {}, {}]
var _thumbs: Array = [null, null, null]
var _dim := [0, 0, 0]        # [0x52ab50+k]
var _arrow := -1             # 刚滚动: 0 上 / 1 下 (+4)
var _arrow_n := 0            # 计数 +6
var _confirm := {}           # 覆盖确认框 {sel}
var _done_t := -1.0
var _close_t := -1.0
var _busy := false
var _acc := 0.0
var _last_click := -100.0
var _hold := ""              # 鼠标按住的滚动条部件 (连发)
var _hold_t := 0.0


func _ready() -> void:
	layer = 20
	total = 500 if State.test_flag(8005) else 99   # 0x4a57c6 / 0x4a57da
	_c = Control.new()
	_c.size = Game.ui_size()
	_c.mouse_filter = Control.MOUSE_FILTER_STOP
	_c.gui_input.connect(_on_gui_input)
	_c.draw.connect(_draw)
	add_child(_c)
	if _first:
		_first = false
		_pos = {"save": [0, 0], "load": [0, 0]}
		var best := _latest()
		if best > 0:
			_pos[mode] = [best, 0]
	top = int(_pos[mode][0])
	cursor = int(_pos[mode][1])
	_reload()


## 0x4a7070: 槽 0..98, 年 → 月 → (日×24+时)×60+分 比较, ≥ 取后者 (秒不比)
func _latest() -> int:
	var best := -1
	var bk := [-1, -1, -1]
	for n in 99:
		var h := State.slot_header(n)
		var at := str(h.get("saved_at", ""))
		if at.length() < 12:
			continue
		var k := [int(at.substr(0, 4)), int(at.substr(4, 2)), (int(at.substr(6, 2)) * 24 + int(at.substr(8, 2))) * 60 + int(at.substr(10, 2))]
		if k[0] > bk[0] or (k[0] == bk[0] and (k[1] > bk[1] or (k[1] == bk[1] and k[2] >= bk[2]))):
			bk = k
			best = n
	return best


func _reload() -> void:
	for k in 3:
		var n := top + k
		_info[k] = State.slot_header(n) if n < total else {}
		_thumbs[k] = null
		if not (_info[k] as Dictionary).is_empty():
			var img := State.slot_thumb(n)
			if img:
				_thumbs[k] = ImageTexture.create_from_image(img)


func _mouse() -> Vector2:
	if field and field.get("_dbg_mouse_on"):
		return field._dbg_mouse_ui
	return _c.get_local_mouse_position()


func _close(loaded := false) -> void:
	if _busy:
		return
	_busy = true
	_pos[mode] = [top, cursor]
	if mode == "save":
		_pos["load"] = [top, cursor]   # 0x4a58cc
	closed.emit(loaded)
	queue_free()


func _process(delta: float) -> void:
	if Game.cursor:
		Game.cursor.set_state(9001, 9)
	_acc += delta
	while _acc >= TICK:
		_acc -= TICK
		_tick()
	if _done_t > 0:
		_done_t -= delta
		if _done_t <= 0:
			_close()
	if _close_t > 0:
		_close_t -= delta
		if _close_t <= 0:
			_close()
	_c.queue_redraw()


func _tick() -> void:
	for k in 3:
		if k == cursor:
			_dim[k] = maxi(_dim[k] - 10, 0)
		elif _dim[k] < 150:
			_dim[k] += 10
	if _arrow_n > 0:
		_arrow_n = (_arrow_n + 1) % 5
	if _hold != "":
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_hold = ""
		else:
			_hold_t += TICK
			if _hold_t >= 0.3:   # 按住连发 (0x476f30 的连发节奏未逐条确认: 0.3 秒后每 3 帧)
				_hold_t -= 3 * TICK
				_bar_click(_hold)


# ---------------- 绘制 (0x4a4080) ----------------

func _tx(s: String, at: Vector2, fsz: int, col: Color, flags := 4) -> void:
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
			if flags & 4:
				_c.draw_string(f, p + Vector2(1, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)
				_c.draw_string(f, p + Vector2(2, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)
				_c.draw_string(f, p + Vector2(1, 0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			_c.draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += adv


func _act(act: int, q: int, at: Vector2) -> void:
	UiAct.draw(_c, act, q, 0, at)


func _draw() -> void:
	_c.draw_rect(Game.ui_full(), Color8(0x1a, 0x1a, 0x1a))
	_act(9012, 0, Vector2.ZERO)
	_act(9069, 3 if _x_hit(_mouse()) else 2, Vector2(610, 0))
	var title := "存档" if mode == "save" else "读档"
	_tx(title, Vector2(120, 8), 20, PAL[15], 1)
	_tx(title, Vector2(119, 8), 20, PAL[15], 1)
	for k in 3:
		var y0 := ROW_H * k
		_act(9012, 1, Vector2(65, 40 + y0))
		_tx("%02d" % (top + k), Vector2(90, 44 + y0), 16, PAL[26])
		var h: Dictionary = _info[k]
		if h.is_empty():
			continue
		var party: Array = h.get("party", [])
		var lv: Array = h.get("levels", [1, 1, 1])
		for m in 3:
			if m < party.size() and int(party[m]) != 0:
				_act(9018, int(party[m]) + 2, Vector2(250 + 80 * m, 155 + y0))
				_tx("%2d级" % int(lv[m] if m < lv.size() else 1), Vector2(230 + 80 * m, 50 + y0), 16, PAL[20])
		var res := [[33, h.get("money", 0)], [30, h.get("metal", 0)], [31, h.get("wood", 0)], [32, h.get("coal", 0)]]
		for j in 4:
			_act(9926, res[j][0], Vector2(530, 48 + y0 + 20 * j))
			_tx("%d" % int(res[j][1]), Vector2(560, 55 + y0 + 20 * j), 16, PAL[20])
		var d: Array = h.get("date", [0, 0, 0])
		_tx("%4d/%02d/%02d" % [int(d[0]), int(d[1]), int(d[2])], Vector2(465, 140 + y0), 16, PAL[26])
		var s := int(h.get("play_seconds", 0))
		_tx("%3d:%02d" % [s / 3600, s / 60 % 60], Vector2(550, 140 + y0), 16, PAL[26])
		if k == cursor:
			_tx(str(h.get("map_name", "")), Vector2(50, 450), 16, PAL[26])
	for k in 3:
		if _thumbs[k]:
			_c.draw_texture_rect(_thumbs[k], Rect2(82, 60 + ROW_H * k, 110, 80), false)
	_act(9012, 2, Vector2(65, 40 + ROW_H * cursor))
	for k in 3:
		if _dim[k] > 0:
			_c.draw_rect(Rect2(65, 40 + ROW_H * k, 563, 126), Color8(0, 0, 0, _dim[k]))
	_draw_bar()
	if _done_t > 0:
		_box(Rect2(224, 70 + ROW_H * cursor, 192, 64), "存档完毕!!", [])
	if not _confirm.is_empty():
		_box(Rect2(180, 70 + ROW_H * cursor, 320, 64), "确定要覆盖吗? ", ["确定.", "放弃."])


## 0x48ef60
func _draw_bar() -> void:
	if total <= 3:
		return
	_act(9012, 3, Vector2(20, 80))
	_c.draw_rect(Rect2(25, 115 + _knob_off(), 13, int(3.0 / total * 257.0)), Color.WHITE)
	if _arrow >= 0 and _arrow_n > 0:
		_act(9069, _arrow, Vector2(18, 90) if _arrow == 0 else Vector2(18, 80 + 257 + 30))


func _knob_off() -> int:
	return int(float(top) / total * 257.0)


## 提示框 (0x48d080 → add_talkmsg: 皮肤 ACT 9002, 文字内缩 (24,24), 字距 2; %B 按钮接在同一行)
func _box(r: Rect2, t: String, opts: Array) -> void:
	var f := UiAct.frame(9002, 0, 0)
	Dialog.draw_nine(_c, f.tex if not f.is_empty() else null, r, true)
	var x := r.position.x + 24
	var y := r.position.y + 24
	_tx(t, Vector2(x, y), 20, Color.WHITE, 2)
	x += _w(t)
	for i in opts.size():
		if i == int(_confirm.get("sel", 0)):
			var bar := Game.load_texture(Dialog.BAR)
			if bar:
				_c.draw_texture_rect(bar, _opt_rect(r, t, opts, i), false, Color(1, 1, 1, 120 / 255.0))
		_tx(str(opts[i]), Vector2(_opt_rect(r, t, opts, i).position.x + 4, y), 20, Color.WHITE, 2)
		if i < opts.size() - 1:
			_tx("/", Vector2(_opt_rect(r, t, opts, i).end.x, y), 20, Color.WHITE, 2)


func _w(s: String) -> float:
	var w := 0.0
	for ch in s:
		w += 10.0 if ch.unicode_at(0) < 0x80 else 20.0
	return w


func _opt_rect(r: Rect2, t: String, opts: Array, i: int) -> Rect2:
	var x := r.position.x + 24 + _w(t)
	for j in i:
		x += _w(str(opts[j])) + 8 + 10
	return Rect2(x - 4, r.position.y + 20, _w(str(opts[i])) + 8, 28)


func _x_hit(m: Vector2) -> bool:
	return m.x >= 610 and m.x < 640 and m.y >= 0 and m.y < 30


# ---------------- 输入 ----------------

func _on_gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		_c.accept_event()
		_handle(e)


func _unhandled_input(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if e is InputEventMouseButton:
		return
	_handle(e)


func _is(e: InputEvent, act: String) -> bool:
	return InputMap.has_action(act) and e.is_action_pressed(act, true)


func _handle(e: InputEvent) -> void:
	if _busy or _close_t > 0:
		return
	if _done_t > 0:
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed):
			_done_t = 0.001
		return
	if not _confirm.is_empty():
		_confirm_input(e)
		return
	if e is InputEventMouseButton and e.pressed:
		_mouse_input(e as InputEventMouseButton)
		return
	if not (e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion) or not e.is_pressed():
		return
	var k := (e as InputEventKey).keycode if e is InputEventKey else KEY_NONE
	if k in [KEY_ESCAPE, KEY_CTRL] or _is(e, "ui_cancel"):
		_cancel()
	elif k == KEY_PAGEUP:
		_page(-1)
	elif k == KEY_PAGEDOWN:
		_page(1)
	elif k == KEY_HOME:
		Game.play_sound(0x12e)
		top = 0
		cursor = 0
		_after_key()
	elif k == KEY_END:
		Game.play_sound(0x12e)
		top = maxi(total - 3, 0)
		cursor = 2
		_after_key()
	elif k == KEY_UP or _is(e, "ui_up"):
		_move(-1)
		_after_key()
	elif k == KEY_DOWN or _is(e, "ui_down"):
		_move(1)
		_after_key()
	elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] or _is(e, "ui_accept"):
		_confirm_slot()


## 键盘移动后把鼠标移到 (320, 80+130×光标) (控件 +0x50 / +0x54 / +0x18)
func _after_key() -> void:
	_reload()
	Game.warp_mouse(Vector2(320, 80 + ROW_H * cursor))


func _cancel() -> void:
	Game.play_sound(0x130)
	_close()


func _mouse_input(e: InputEventMouseButton) -> void:
	var m := _mouse()
	match e.button_index:
		MOUSE_BUTTON_RIGHT:
			_cancel()
		MOUSE_BUTTON_WHEEL_UP:
			_move(-1)
			_reload()
		MOUSE_BUTTON_WHEEL_DOWN:
			_move(1)
			_reload()
		MOUSE_BUTTON_LEFT:
			if _x_hit(m):
				_cancel()
				return
			var part := _bar_part(m)
			if part != "":
				_hold = part
				_hold_t = 0.0
				_bar_click(part)
				return
			if m.x >= 68 and m.x < 628 and m.y >= 40 and m.y < 420:
				var k := clampi(int((m.y - 32) / ROW_H), 0, 2)
				if k != cursor:
					Game.play_sound(0x12e)
				cursor = k
				var now := Time.get_ticks_msec() / 1000.0
				var dbl := e.double_click or now - _last_click < 0.4
				_last_click = now
				if dbl:
					_last_click = -100.0
					_confirm_slot()


## 滚动条命中 (0x48e630): 上箭头 x∈[25,40) y∈[85,105); 下箭头 y∈[377,402); 轨道 y 从 115 起, 滑块上方 = PgUp, 下方 = PgDn
func _bar_part(m: Vector2) -> String:
	if total <= 3 or m.x < 25 or m.x >= 40:
		return ""
	if m.y >= 85 and m.y < 105:
		return "up"
	if m.y >= 377 and m.y < 402:
		return "down"
	var k0 := 115 + _knob_off()
	var k1 := k0 + int(3.0 / total * 257.0)
	if m.y >= 115 and m.y < k0:
		return "pgup"
	if m.y >= k1 and m.y < 115 + 257:
		return "pgdn"
	return ""


func _bar_click(part: String) -> void:
	match part:
		"up":
			_move(-1)
		"down":
			_move(1)
		"pgup":
			_page(-1)
		"pgdn":
			_page(1)
	_reload()


## ↑: 光标 −1, < 0 则光标 0 且 top −1 (夹 0); ↓: 光标 +1, ≥ 3 则光标 2 且 top +1 (top+光标 ≥ 总数则 top −1) (0x48e630)
func _move(d: int) -> void:
	Game.play_sound(0x12e)
	_arrow = 0 if d < 0 else 1
	_arrow_n = 1
	cursor += d
	if cursor < 0:
		cursor = 0
		top = maxi(top - 1, 0)
	elif cursor >= 3:
		cursor = 2
		top += 1
		if top + cursor >= total:
			top -= 1


## PgUp: 光标 ≠ 0 → 光标 0, 否则 top −= 3 (夹 0); PgDn: 光标 ≠ 2 → 光标 2, 否则 top += 3 (夹 总数 −3); 音效 0x139
func _page(d: int) -> void:
	Game.play_sound(0x139)
	if d < 0:
		if cursor != 0:
			cursor = 0
		else:
			top = maxi(top - 3, 0)
	else:
		if cursor != 2:
			cursor = 2
		else:
			top = mini(top + 3, total - 3)
	_reload()


func _confirm_slot() -> void:
	var n := top + cursor
	if n >= total:
		return   # 槽号超出总数 (最新存档在 98 号时 top = 98 会露出 99、100): 原版行为未确认, 不做事
	var exists: bool = not (_info[cursor] as Dictionary).is_empty()
	if mode == "load":
		Game.play_sound(0xa)   # 0x4a6d..: 读档确认音效; 空档失败时音效已播, 停在画面
		if exists and State.load_slot(n):
			_close(true)
		return
	Game.play_sound(0x12f)
	if exists:
		Game.cancel_lock = 1   # 0x4a5c76 → 0x48d700(1)
		_confirm = {"sel": 0}
		return
	_write(n)
	_done_t = 1.0


func _confirm_input(e: InputEvent) -> void:
	var pick := -1
	var r := Rect2(180, 70 + ROW_H * cursor, 320, 64)
	var opts := ["确定.", "放弃."]
	if e is InputEventKey and e.pressed:
		match (e as InputEventKey).keycode:
			KEY_LEFT, KEY_UP:
				if _confirm.sel > 0:
					_confirm.sel = 0
				Game.play_sound(0x12e)
			KEY_RIGHT, KEY_DOWN:
				if _confirm.sel < 1:
					_confirm.sel = 1
				Game.play_sound(0x12e)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				pick = _confirm.sel
			KEY_ESCAPE, KEY_CTRL:
				# 0x4a5d6d: 取消键关掉确认框 (0x48cf50), 画面不关
				Game.play_sound(0x130)
				_confirm = {}
				return
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_RIGHT:
			Game.play_sound(0x130)
			_confirm = {}
			return
		if e.button_index == MOUSE_BUTTON_LEFT:
			for i in 2:
				if _opt_rect(r, "确定要覆盖吗? ", opts, i).has_point(_mouse()):
					pick = i
	if pick < 0:
		return
	Game.play_sound(0x1e)   # 答完音效 0x1e
	_confirm = {}
	if pick == 0:
		_write(top + cursor)
		_close_t = 30.0 * TICK   # 第 1 帧重读, 第 30 帧关画面


func _write(n: int) -> void:
	saved = true
	if field and field.has_method("save_game"):
		field.save_game(n, thumb)
	else:
		State.save_slot(n, thumb)
	_reload()
