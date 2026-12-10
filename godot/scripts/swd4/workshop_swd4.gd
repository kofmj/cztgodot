extends CanvasLayer
## 黑龙创意工坊 (非原版功能; 标题 → 系統設定 → 同人設定 → 「创意工坊…」进入, 见 swd4/title.gd / settings_swd4.gd)。
## 功能同苍之涛工坊 (WorkshopScreen): 只有本地工坊 —— Mods.installed 列表 (启用 / 停用、加载顺序、删除、刷新、打开 mod 文件夹),
## mod 由玩家自己把 .pod 放进 mod 文件夹 (黑龙 = user://swd4/mods, Mods.ROOT); 新放进来的默认不启用; 改动存设置节 [mods_swd4],
## 关闭时 Mods.reload(), 之后开始 / 读取的游戏用新结果。别的游戏的 mod (mod.json "target" 不是 swd4) 列出来但标「无法加载」。
## 画面 640×480, 素材 / 排版借黑龙存档画面 (SaveLoadSwd4, 0x4a4080): 整屏 0xff1a1a1a → ACT 9012/0 底图 → ACT 9069 叉 (610,0) →
##   标题字 (120,8) → 每行 ACT 9012/1 (65, 40+130k), 一屏 3 行 → 封面 (82, 60+130k) 110×80 (同存档缩略图位置) →
##   光标框 ACT 9012/2 → 非光标行压暗 → 滚动条 ACT 9012/3 (20,80); 提示框 = ACT 9002 九宫格 + 光棒 (同存档覆盖确认框)
## 按键: ↑↓ 选择, Enter / 空格 启用 / 停用, Shift+↑↓ 调整加载顺序, Delete 删除 (要确认, 默认停在「取消」), R / F5 刷新,
##   O 打开 mod 文件夹, Esc / Ctrl / 右键 / 点叉 返回; 鼠标: 点行选中、再点 / 双击启用停用, 滚轮滚动, 点顶栏「打开目录」「刷新」

signal closed

const TICK := 1.0 / 35.0
const ROW_H := 130
const PAL := BattleHudSwd4.PAL
const SND_MOVE := 0x12e
const SND_OK := 0x12f
const SND_CANCEL := 0x130
const FOLDER_BTN := Rect2(400, 6, 92, 26)
const REFRESH_BTN := Rect2(500, 6, 60, 26)
const EMPTY_BOX := Rect2(120, 150, 400, 150)
const EMPTY_BTN := Rect2(240, 250, 160, 30)

var sel := 0
var top := 0
var _c: Control
var _dirty := false
var _confirm := {}           # 删除确认框 {sel}: 0 删除 / 1 取消
var _toast := ""
var _toast_t := 0.0
var _previews := {}          # mod id → Texture2D (没有封面 = null)
var _dim := [0, 0, 0]        # 非光标行压暗 (同存档画面 [0x52ab50+k])
var _acc := 0.0
var _last_click := -100.0
var _busy := false


func _ready() -> void:
	layer = 20
	_c = Control.new()
	_c.size = Game.ui_size()
	_c.mouse_filter = Control.MOUSE_FILTER_STOP
	_c.gui_input.connect(_on_gui_input)
	_c.draw.connect(_draw)
	add_child(_c)


func _list() -> Array:
	return Mods.installed


func _cur() -> Dictionary:
	var l := _list()
	return l[sel] if sel >= 0 and sel < l.size() else {}


func _cursor() -> int:
	return sel - top


func _process(delta: float) -> void:
	if Game.cursor:
		Game.cursor.set_state(9001, 9)
	_acc += delta
	while _acc >= TICK:
		_acc -= TICK
		for k in 3:
			if k == _cursor():
				_dim[k] = maxi(_dim[k] - 10, 0)
			elif _dim[k] < 150:
				_dim[k] += 10
	if _toast_t > 0:
		_toast_t -= delta
	_c.queue_redraw()


func _say(s: String) -> void:
	_toast = s
	_toast_t = 2.5


# ---------------- 操作 (同 WorkshopScreen) ----------------

func toggle() -> void:
	var m := _cur()
	if m.is_empty():
		return
	if m.status == "error":
		Game.play_sound(SND_CANCEL)
		_say("这个 mod 无法加载：%s" % m.error)
		return
	if m.dev:
		Game.play_sound(SND_CANCEL)
		_say("开发模式加载的 mod 总是启用")
		return
	var off: Array = Mods.set_enabled(m.id, not m.enabled)
	m.status = "pending" if m.enabled else "disabled"
	_dirty = true
	Game.play_sound(SND_OK)
	if off.size():
		_say("已启用「%s」，配音包一次只能用一个，已停用「%s」" % [m.name, "」「".join(off)])
	else:
		_say(("已启用「%s」" if m.enabled else "已停用「%s」") % m.name)


func move(d: int) -> void:
	var l := _list()
	var j := sel + d
	if sel < 0 or j < 0 or j >= l.size():
		Game.play_sound(SND_CANCEL)
		return
	var m: Dictionary = l[sel]
	l[sel] = l[j]
	l[j] = m
	sel = j
	Mods.set_order(l.map(func(x): return x.id))
	_dirty = true
	Game.play_sound(SND_MOVE)
	_keep_visible()


func ask_delete() -> void:
	var m := _cur()
	if m.is_empty():
		return
	if m.dev:
		Game.play_sound(SND_CANCEL)
		_say("开发模式加载的 mod 不能在这里删除")
		return
	_confirm = {"sel": 1}
	Game.play_sound(SND_OK)


func _do_delete() -> void:
	var m := _cur()
	_confirm = {}
	if Mods.uninstall(m.id):
		_dirty = true
		sel = clampi(sel, 0, maxi(_list().size() - 1, 0))
		_keep_visible()
		Game.play_sound(SND_OK)
		_say("已删除「%s」" % m.name)
	else:
		Game.play_sound(SND_CANCEL)
		_say("删除失败，请检查文件是否被占用")


## 重新扫描 mod 文件夹 (玩家刚放进 / 拿走 .pod 后), 同时套用之前改过的启用 / 顺序
func refresh() -> void:
	var cur_id := str(_cur().get("id", ""))
	Mods.reload()
	_dirty = false
	_previews.clear()
	var l := _list()
	sel = 0
	for i in l.size():
		if str(l[i].id) == cur_id:
			sel = i
	sel = clampi(sel, 0, maxi(l.size() - 1, 0))
	_keep_visible()
	Game.play_sound(SND_OK)
	_say("已刷新：共 %d 个 mod" % l.size())


func open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(Mods.ROOT)
	if not OS.get_cmdline_user_args().has("--bg"):   # 后台测试不弹访达 / 资源管理器
		OS.shell_open(ProjectSettings.globalize_path(Mods.ROOT))
	Game.play_sound(SND_OK)


func close() -> void:
	if _busy:
		return
	_busy = true
	Game.play_sound(SND_CANCEL)
	if _dirty:
		Mods.reload()
	closed.emit()
	queue_free()


func _keep_visible() -> void:
	top = clampi(top, sel - 2, sel)
	top = clampi(top, 0, maxi(_list().size() - 3, 0))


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


func _handle(e: InputEvent) -> void:
	if _busy:
		return
	if e is InputEventMouseButton and e.pressed:
		_mouse(e as InputEventMouseButton)
		return
	if not (e is InputEventKey) or not e.pressed:
		return
	var k := (e as InputEventKey).keycode
	if not _confirm.is_empty():
		if k in [KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN]:
			_confirm.sel = 0 if k in [KEY_LEFT, KEY_UP] else 1
			Game.play_sound(SND_MOVE)
		elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			if int(_confirm.sel) == 0:
				_do_delete()
			else:
				_confirm = {}
				Game.play_sound(SND_CANCEL)
		elif k in [KEY_ESCAPE, KEY_CTRL]:
			_confirm = {}
			Game.play_sound(SND_CANCEL)
		return
	var shift := (e as InputEventKey).shift_pressed
	match k:
		KEY_ESCAPE, KEY_CTRL:
			close()
		KEY_UP:
			if shift:
				move(-1)
			elif sel > 0:
				sel -= 1
				Game.play_sound(SND_MOVE)
				_keep_visible()
		KEY_DOWN:
			if shift:
				move(1)
			elif sel < _list().size() - 1:
				sel += 1
				Game.play_sound(SND_MOVE)
				_keep_visible()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			toggle()
		KEY_DELETE, KEY_BACKSPACE:
			ask_delete()
		KEY_R, KEY_F5:
			refresh()
		KEY_O:
			open_folder()


func _mouse(e: InputEventMouseButton) -> void:
	var m := e.position
	match e.button_index:
		MOUSE_BUTTON_RIGHT:
			if not _confirm.is_empty():
				_confirm = {}
				Game.play_sound(SND_CANCEL)
			else:
				close()
		MOUSE_BUTTON_WHEEL_UP:
			if sel > 0:
				sel -= 1
				_keep_visible()
		MOUSE_BUTTON_WHEEL_DOWN:
			if sel < _list().size() - 1:
				sel += 1
				_keep_visible()
		MOUSE_BUTTON_LEFT:
			_click(m)


func _click(m: Vector2) -> void:
	if not _confirm.is_empty():
		for i in 2:
			if _opt_rect(_confirm_box(), _confirm_text(), ["删除.", "取消."], i).has_point(m):
				if i == 0:
					_do_delete()
				else:
					_confirm = {}
					Game.play_sound(SND_CANCEL)
		return
	if m.x >= 610 and m.y < 30:
		close()
		return
	if REFRESH_BTN.has_point(m):
		refresh()
		return
	if FOLDER_BTN.has_point(m):
		open_folder()
		return
	var l := _list()
	if l.is_empty():
		if EMPTY_BTN.has_point(m):
			open_folder()
		return
	if m.x >= 68 and m.x < 628 and m.y >= 40 and m.y < 420:   # 同存档画面: 光标 = (y − 32) / 130
		var k := top + int((m.y - 32) / ROW_H)
		if k < l.size():
			var now := Time.get_ticks_msec() / 1000.0
			if k == sel and now - _last_click < 0.4:
				toggle()
			elif k != sel:
				sel = k
				Game.play_sound(SND_MOVE)
			_last_click = now


# ---------------- 绘制 ----------------

func _tx(s: String, at: Vector2, fsz: int, col: Color, flags := 4) -> void:
	Sw4Ui.tx(_c, s, at, fsz, col, flags)


func _act(a: int, q: int, at: Vector2) -> void:
	UiAct.draw(_c, a, q, 0, at)


## 半角 10 / 全角 20 (字号 20); 字号 16 时按比例
func _w(s: String, fsz := 20) -> float:
	return Sw4Ui.nb(s) * fsz * 0.5


## 按宽度截断成若干行 (按字节宽, 同黑龙说明文字的排法)
func _lines(s: String, width: float, fsz: int, max_lines: int) -> Array:
	var out: Array = []
	var cur := ""
	for ch in s.replace("\n", " "):
		if _w(cur + ch, fsz) > width:
			out.append(cur)
			cur = ""
			if out.size() >= max_lines:
				break
		cur += ch
	if cur != "" and out.size() < max_lines:
		out.append(cur)
	elif out.size() >= max_lines and cur != "":
		out[max_lines - 1] = str(out[max_lines - 1]).left(-1) + "…"
	return out


func _preview(m: Dictionary) -> Texture2D:
	var id := str(m.id) + "|" + str(m.path)
	if not _previews.has(id):
		var tex: Texture2D = null
		var b: PackedByteArray = m.get("preview", PackedByteArray())
		if b.size() > 0:
			var img := Image.new()
			if img.load_png_from_buffer(b) == OK:
				tex = ImageTexture.create_from_image(img)
		_previews[id] = tex
	return _previews[id]


func _status(m: Dictionary) -> Array:
	if m.status == "error":
		return ["无法加载", PAL[9]]
	if m.dev:
		return ["开发模式", PAL[10]]
	if m.enabled:
		return ["已启用", PAL[24]]
	return ["未启用", PAL[26]]


func _size_text(n: int) -> String:
	if n >= 1024 * 1024:
		return "%.1f MB" % (n / 1048576.0)
	return "%d KB" % maxi(1, n / 1024)


func _btn(r: Rect2, s: String) -> void:
	var hover := r.has_point(_c.get_local_mouse_position()) and _confirm.is_empty()
	Sw4Ui.nine(_c, r)
	if hover:
		Sw4Ui.glow(_c, r.grow(-3))
	_tx(s, Vector2(r.position.x + (r.size.x - _w(s, 16)) * 0.5, r.position.y + 5), 16, PAL[8] if hover else PAL[14])


func _draw() -> void:
	_c.draw_rect(Game.ui_full(), Color8(0x1a, 0x1a, 0x1a))
	_act(9012, 0, Vector2.ZERO)
	_act(9069, 3 if Rect2(610, 0, 30, 30).has_point(_c.get_local_mouse_position()) else 2, Vector2(610, 0))
	_tx("创意工坊", Vector2(120, 8), 20, PAL[15], 1)
	_tx("创意工坊", Vector2(119, 8), 20, PAL[15], 1)
	_tx("已安装 %d 个" % _list().size(), Vector2(220, 11), 16, PAL[26])
	_btn(FOLDER_BTN, "打开目录")
	_btn(REFRESH_BTN, "刷新")
	var l := _list()
	if l.is_empty():
		Sw4Ui.nine(_c, EMPTY_BOX)
		_tx("mod 文件夹里还没有 mod", Vector2(EMPTY_BOX.position.x + 24, EMPTY_BOX.position.y + 24), 20, Color.WHITE, 2)
		_tx("把 .pod 放进 mod 文件夹后点「刷新」", Vector2(EMPTY_BOX.position.x + 24, EMPTY_BOX.position.y + 56), 16, PAL[26])
		_btn(EMPTY_BTN, "打开 mod 文件夹")
		_footer()
		return
	for k in 3:
		var i := top + k
		var y0 := ROW_H * k
		_act(9012, 1, Vector2(65, 40 + y0))
		if i >= l.size():
			continue
		var m: Dictionary = l[i]
		_tx("%02d" % (i + 1), Vector2(90, 44 + y0), 16, PAL[26])   # 加载顺序
		var pv := _preview(m)
		if pv:
			_c.draw_texture_rect(pv, Rect2(82, 60 + y0, 110, 80), false)
		else:
			_c.draw_rect(Rect2(82, 60 + y0, 110, 80), Color8(0, 0, 0, 120))
			_tx("没有封面", Vector2(105, 92 + y0), 16, PAL[26])
		_tx(str(m.name), Vector2(210, 50 + y0), 20, PAL[14])
		var st := _status(m)
		_tx(str(st[0]), Vector2(540, 50 + y0), 16, st[1])
		var sub := "%s  %s" % [("作者 " + str(m.author)) if str(m.author) != "" else "", ("v" + str(m.version)) if str(m.version) != "" else ""]
		_tx(sub.strip_edges(), Vector2(210, 78 + y0), 16, PAL[20])
		var desc := str(m.error) if m.status == "error" else str(m.description)
		var ls := _lines(desc, 400, 16, 2)
		for j in ls.size():
			_tx(str(ls[j]), Vector2(210, 102 + y0 + 20 * j), 16, PAL[9] if m.status == "error" else PAL[26])
		_tx(_size_text(int(m.size)) + ("  .pod" if m.kind == "pod" else "  文件夹"), Vector2(470, 140 + y0), 16, PAL[26])
	if _cursor() >= 0 and _cursor() < 3:
		_act(9012, 2, Vector2(65, 40 + ROW_H * _cursor()))
	for k in 3:
		if _dim[k] > 0 and top + k < l.size():
			_c.draw_rect(Rect2(65, 40 + ROW_H * k, 563, 126), Color8(0, 0, 0, _dim[k]))
	if l.size() > 3:   # 滚动条 (同存档 0x48ef60)
		_act(9012, 3, Vector2(20, 80))
		_c.draw_rect(Rect2(25, 115 + int(float(top) / l.size() * 257.0), 13, int(3.0 / l.size() * 257.0)), Color.WHITE)
	_footer()
	if not _confirm.is_empty():
		_box(_confirm_box(), _confirm_text(), ["删除.", "取消."])


func _footer() -> void:
	var s := ""
	var col: Color = PAL[26]
	if _toast_t > 0:
		s = _toast
		col = PAL[8]
	elif _list().is_empty():
		s = "R 刷新   O 打开 mod 文件夹   Esc 返回"
	else:
		s = "Enter 启用/停用  Shift+↑↓ 顺序  Del 删除  R 刷新  Esc 返回"
	_tx(s, Vector2(50, 450), 16, col)


func _confirm_text() -> String:
	return "删除「%s」? " % str(_cur().get("name", "")).left(8)


func _confirm_box() -> Rect2:
	var w := maxf(320.0, _w(_confirm_text()) + _w("删除.") + _w("取消.") + 90)
	return Rect2(320 - w * 0.5, 70 + ROW_H * clampi(_cursor(), 0, 2), w, 64)


## 提示框 (同存档画面覆盖确认框: ACT 9002 九宫格, 文字内缩 (24,24), 选项光棒)
func _box(r: Rect2, t: String, opts: Array) -> void:
	Sw4Ui.nine(_c, r)
	var y := r.position.y + 24
	_tx(t, Vector2(r.position.x + 24, y), 20, Color.WHITE, 2)
	for i in opts.size():
		var orr := _opt_rect(r, t, opts, i)
		if i == int(_confirm.get("sel", 0)):
			var bar := Game.load_texture(Dialog.BAR)
			if bar:
				_c.draw_texture_rect(bar, orr, false, Color(1, 1, 1, 120 / 255.0))
		_tx(str(opts[i]), Vector2(orr.position.x + 4, y), 20, Color.WHITE, 2)
		if i < opts.size() - 1:
			_tx("/", Vector2(orr.end.x, y), 20, Color.WHITE, 2)


func _opt_rect(r: Rect2, t: String, opts: Array, i: int) -> Rect2:
	var x := r.position.x + 24 + _w(t)
	for j in i:
		x += _w(str(opts[j])) + 8 + 10
	return Rect2(x - 4, r.position.y + 20, _w(str(opts[i])) + 8, 28)
