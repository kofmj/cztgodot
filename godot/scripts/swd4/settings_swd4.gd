class_name SettingsSwd4
extends Control
## 黑龙 (SWD4.exe) 系統設定 (逆向规格 scratchpad/settings4/swd4_settings_spec.json)。标题状态 21 和游戏内系统页「設定」页签共用:
##   初始化 0x4bef80 / 输入 0x4bf1b0 / 绘制 0x4bffb0; 标题退出 0x499740 存 User.cfg; 游戏内离开系统页 0x4bf100 应用旗标。
## 用法 (见 swd4/title.gd 和 swd4 系统页):
##   var s := SettingsSwd4.new(); s.ingame = true/false; parent.add_child(s); s.exited.connect(...)
##   标题: active 恒 true, 退出键 (刚按下) → save_cfg() → exited, 不播音效, 不认手柄取消
##   游戏内: 页签栏状态 active = false (不画高亮块、不收输入); 页签栏里点中设定项用 try_enter(鼠标) (返回 true = 进入设定,
##     调用方把焦点切到设定、active = true); 退出键 (自动连发) → 音效 0x130 → exited (调用方回页签栏, 不存);
##     关主菜单时调用方调 SettingsSwd4.save_cfg() (0x4b2403); 离开系统页时调 SettingsSwd4.apply_flags() (0x4bf100)
## 设定值存在 Game.settings: 音乐 / 音效音量与苍之涛共用 audio/music、audio/sfx (0..1 ↔ 原版 0..128),
##   其余 5 项在 [swd4_cfg] 节 (原版 User.cfg 块 B 0xc0f984..0xc0f994); 键位表 (块 A) 不做
## 同人新增设定 (全屏 / 宽屏 / 高清 / 配音 / 画面增强) 放在另一页: 原版页面只多一个「同人設定」字钮 (140, 420), 原版七项和布局不动

signal exited
signal hd_requested   # 同人设定页「生成高清素材…」(只在标题、本机提取版; swd4/title.gd 打开 ExtractFlowSwd4)
signal workshop_requested   # 同人设定页「创意工坊…」(只在标题; swd4/title.gd 打开 swd4/workshop_swd4.gd)

var hd_gen := false   # 标题设定: 本机提取版能生成高清素材时由 swd4/title.gd 设为 true

const TICK := 1.0 / 35.0
const SEC := "swd4_cfg"
const PAL := BattleHudSwd4.PAL
const SL_X := 230
const SL_W := 283
const SL_H := 14
const FAN_BTN := Rect2(140, 420, 80, 20)

var ingame := false
var active := true
var sel := 0                     # [0xcb20a8]
var _drag := [false, false, false]   # 滑块 +0x268
var _drag_x := [0.0, 0.0, 0.0]
var _sv := [0, 0, 0]             # 滑块值 (+val)
var _ev: Array = []              # 本帧按键 [名字, 是否连发]
var _lclick := false
var _wheel := 0
var _acc := 0.0
var _fan := false                # 在同人设定页
var _fan_sel := 0


static func value(key: String) -> int:
	match key:
		"music":
			return int(roundf(float(Game.get_setting("audio", "music", 0.8)) * 64.0)) * 2   # 0..128, 步 2
		"sfx":
			return int(roundf(float(Game.get_setting("audio", "sfx", 0.8)) * 64.0)) * 2
	return int(Game.get_setting(SEC, key, 0))   # 訊息速度 / 地圖特效 / 任務提示 / 鏡頭旋轉 / 影子顯示 默认 0 (BSS)


## 0x499740: 写设定文件 (原版 User.cfg; 这里写 Game 的 settings.cfg)
static func save_cfg() -> void:
	Game.settings.set_value(SEC, "saved", 1)   # 块 B +0 标记 [0xc0f980] = 1
	Game.settings.save(Game.SETTINGS_PATH)


## 0x4bf100 / 0x4912f0: 任務提示 ==1 → 置旗标 0x26 (读取处未找到, 效果未确认); 影子顯示 ==2 → 置旗标 0x29 (不画影子 0x4aa1e9)。
## 影子 ACT 9010 动作 (==1 时 2, 否则 1) 由地图那边按 value("shadow") 取
static func apply_flags() -> void:
	State.set_flag(0x26, value("quest_hint") == 1)
	State.set_flag(0x29, value("shadow") == 2)


func _ready() -> void:
	size = Game.ui_size()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sv = [value("msg_speed"), value("music"), value("sfx")]


func _put(key: String, v: int) -> void:
	Game.settings.set_value(SEC, key, v)


# ---------------- 滑块 (0x4cba90 类) ----------------

## scale = w / (max − min) (float32, 0x4cbd1f)
static func _scale(i: int) -> float:
	return PackedFloat32Array([float(SL_W) / (100.0 if i == 0 else 128.0)])[0]


func _max(i: int) -> int:
	return 100 if i == 0 else 128


## knobX = ftol(val × scale) (0x504a70 截断)
func _knob_x(i: int) -> int:
	return int(_sv[i] * _scale(i))


func _sl_y(i: int) -> int:
	return 80 + 60 * i


func _add(i: int, n: int) -> void:
	_sv[i] = clampi(_sv[i] + n, 0, _max(i))


## 0x4cc020
func _sl_mouse(i: int, m: Vector2) -> bool:
	var cx := SL_X + _knob_x(i)
	var cy := _sl_y(i) + 7
	var on_track := m.x >= SL_X and m.x < SL_X + SL_W and m.y >= _sl_y(i) and m.y < _sl_y(i) + SL_H
	if not _drag[i]:
		if m.x >= cx - 21 and m.x < cx + 21 and m.y >= cy - 21 and m.y < cy + 21:
			_drag[i] = true
			_drag_x[i] = m.x
			return true
		if on_track:
			_add(i, 2 if m.x > cx + 21 else -2)
			return true
		return false
	if on_track:
		_add(i, int((m.x - _drag_x[i]) / 2.0))
		_drag_x[i] = m.x
		return true
	return false


func _apply_slider(i: int) -> void:
	match i:
		0:
			_put("msg_speed", _sv[0])   # 0x4bf73d: 只写变量
		1:
			Game.settings.set_value("audio", "music", _sv[1] / 128.0)   # 0x500dd0 立即设音乐音量 (0..128 → 实际音量换算 0x502020 未确认, 按线性)
			Game.apply_settings()
		2:
			Game.settings.set_value("audio", "sfx", _sv[2] / 128.0)
			Game.play_sound(0x20)   # 试听


# ---------------- 输入 (0x4bf1b0) ----------------

var _mpos := Vector2(-1, -1)


func _m() -> Vector2:
	return _mpos


## 游戏内页签栏状态 ([0xcb20a0]==0, 页签 = 設定) 左键刚按下: 点中滑块 i → sel = i; 点中行 → sel = k+3; 返回是否进入设定 (0x4bf8c0)
func try_enter(m: Vector2) -> bool:
	for i in 3:
		if _sl_mouse(i, m):
			sel = i
			return true
	for k in 4:
		if m.x >= 140 and m.x < 540 and m.y >= 260 and m.y < 300 + 40 * k:
			sel = k + 3
			return true
	return false


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouse:
		_mpos = (make_input_local(e) as InputEventMouse).position   # 鼠标位置取自事件 (后台测试注入的事件也能用)
	if not active or not is_visible_in_tree():
		return
	if e is InputEventMouseButton and e.pressed:
		match (e as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				_lclick = true
			MOUSE_BUTTON_WHEEL_UP:
				_wheel = 1
			MOUSE_BUTTON_WHEEL_DOWN:
				_wheel = -1
			MOUSE_BUTTON_RIGHT:
				_ev.append(["cancel", false])
		get_viewport().set_input_as_handled()
		return
	if not e.is_pressed():
		return
	var echo := e.is_echo()
	var k := (e as InputEventKey).keycode if e is InputEventKey else KEY_NONE
	var name := ""
	if k in [KEY_ESCAPE, KEY_CTRL]:
		name = "cancel"
	elif e.is_action("ui_cancel") and k == KEY_NONE:
		name = "pad_cancel"   # 手柄取消 0x109: 标题不认, 游戏内只认 0x101/0x82/0x83/0x1b (同样不认)
	elif k == KEY_UP or (k == KEY_NONE and e.is_action("ui_up")):
		name = "up"
	elif k == KEY_DOWN or (k == KEY_NONE and e.is_action("ui_down")):
		name = "down"
	elif k == KEY_LEFT or (k == KEY_NONE and e.is_action("ui_left")):
		name = "left"
	elif k == KEY_RIGHT or (k == KEY_NONE and e.is_action("ui_right")):
		name = "right"
	elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] or (k == KEY_NONE and e.is_action("ui_accept")):
		name = "ok"
	if name != "":
		_ev.append([name, echo])
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_acc += delta
	while _acc >= TICK:
		_acc -= TICK
		if active and is_visible_in_tree():
			if _fan:
				_fan_tick()
			else:
				_tick()
			_ev.clear()   # 本帧事件在下一个逻辑帧里处理完才清
			_lclick = false
			_wheel = 0
	queue_redraw()


func _has(n: String, rep := true) -> bool:
	for x in _ev:
		if x[0] == n and (rep or not x[1]):
			return true
	return false


func _tick() -> void:
	var m := _m()
	var changed := -1
	var clicked := false
	# 2. 左键刚按下: 滑块 → 行 → 同一次按下测选项
	if _lclick:
		if FAN_BTN.has_point(m):   # 同人设定页入口 (原版没有)
			_fan = true
			_fan_sel = 0
			Game.play_sound(0x12f)
			return
		for i in 3:
			if _sl_mouse(i, m):
				sel = i
				clicked = true
				changed = i   # 点轨道空白处当场 ±2: 同步变量 (原版这一帧不写变量, 下一帧按住时才写; 未确认, 这里当帧写)
				break
		if not clicked:
			for k in 4:
				if m.x >= 140 and m.x < 540 and m.y >= 260 and m.y < 300 + 40 * k:
					sel = k + 3
					break
		_click_option(m)
	# 3. 按住 / 松开
	if not clicked and sel <= 2:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			if _sl_mouse(sel, m):
				changed = sel
		else:
			_drag[sel] = false
	# 4. ←→: 滑块按住每帧 ±2; 选项行自动连发循环
	if sel <= 2:
		if Input.is_key_pressed(KEY_LEFT) or Input.is_action_pressed("ui_left"):
			_add(sel, -2)
			changed = sel
		elif Input.is_key_pressed(KEY_RIGHT) or Input.is_action_pressed("ui_right"):
			_add(sel, 2)
			changed = sel
	else:
		var n: int = [2, 2, 2, 3][sel - 3]
		var key: String = ["map_fx", "quest_hint", "cam_rot", "shadow"][sel - 3]
		if _has("left"):
			_put(key, (value(key) - 1 + n) % n)
		elif _has("right"):
			_put(key, (value(key) + 1) % n)
	# 5
	if changed >= 0:
		_apply_slider(changed)
	# 6. ↑↓ / 滚轮: 0..6 循环, 不播音效; 只有滚轮移鼠标
	if _has("up") or _wheel > 0:
		sel = 6 if sel == 0 else sel - 1
		if _wheel > 0:
			_warp()
	elif _has("down") or _wheel < 0:
		sel = 0 if sel == 6 else sel + 1
		if _wheel < 0:
			_warp()
	# 退出
	if ingame:
		if _has("cancel"):
			Game.play_sound(0x130)
			_end_drag()
			exited.emit()
	elif _has("cancel", false):
		_end_drag()
		save_cfg()
		exited.emit()


func _end_drag() -> void:
	_drag = [false, false, false]


func _warp() -> void:
	Game.warp_mouse(Vector2(300, 265 + 40 * (sel - 3)) if sel >= 3 else Vector2(300, 85 + 60 * sel))


func _click_option(m: Vector2) -> void:
	match sel:
		3, 4:
			var y0 := 255 if sel == 3 else 295
			var y1 := 285 if sel == 3 else 320
			for v in 2:
				if m.x >= 225 and m.x < 255 + 30 * v and m.y >= y0 and m.y < y1:
					_put("map_fx" if sel == 3 else "quest_hint", v)
					break
		5, 6:
			var y0 := 340 if sel == 5 else 380
			for v in (2 if sel == 5 else 3):
				if m.x >= 230 and m.x < 310 + 80 * v and m.y >= y0 and m.y < y0 + 30:
					_put("cam_rot" if sel == 5 else "shadow", v)
					break


# ---------------- 绘制 (0x4bffb0) ----------------

func _tx(s: String, at: Vector2, col: Color, fsz := 16) -> void:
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
			# 0x41a7b0 flags 4: 加粗 + 影子
			draw_string(f, p + Vector2(1, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)
			draw_string(f, p + Vector2(2, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)
			draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			draw_string(f, p + Vector2(1, 0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += adv


func _act(a: int, q: int, at: Vector2) -> void:
	UiAct.draw(self, a, q, 0, at)


## 0x496230: 只画源图左边 w 像素
func _act_w(a: int, q: int, at: Vector2, w: float) -> void:
	var f := UiAct.frame(a, q, 0)
	if f.is_empty() or f.tex == null:
		return
	var r: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	var ww := minf(maxf(w, 1.0), r.size.x)
	draw_texture_rect_region(f.tex, Rect2(at - (f.pivot as Vector2), Vector2(ww, r.size.y)), Rect2(r.position, Vector2(ww, r.size.y)))


func _draw() -> void:
	if not ingame:
		_act(9011, 7, Vector2.ZERO)   # 0x49e2d6
	if _fan:
		_draw_fan()
		return
	var c26: Color = PAL[26]
	var labels := ["讯息速度", "音乐音量", "音效音量"]
	var ticks := [["慢", "适中", "快"], ["小", "适中", "大"], ["小", "适中", "大"]]
	for i in 3:
		var y := _sl_y(i)
		_act_w(9070, 3, Vector2(SL_X, y), _knob_x(i))
		_act(9070, 4, Vector2(SL_X, y))
		_act(9070, i, Vector2(SL_X + _knob_x(i), y + 7))
		_tx(labels[i], Vector2(140, 78 + 60 * i), c26)
		for j in 3:
			_tx(ticks[i][j], Vector2(230 + 130 * j, 100 + 60 * i), c26)
	for r in 2:
		var y := 255 + 40 * r
		_tx(["地图特效:", "任务提示:"][r], Vector2(140, 260 + 40 * r), c26)
		_act(9026, 7, Vector2(225, y))
		_act(9026, 8, Vector2(255, y))
		var v := value(["map_fx", "quest_hint"][r])
		_act(9026, 9 + v, Vector2(225 + 30 * v, y))
	for r in 2:
		var y := 340 + 40 * r
		_tx(["镜头旋转:", "影子显示:"][r], Vector2(140, y), c26)
		var opts: Array = [["模式一", "模式二"], ["模式一", "模式二", "关闭"]][r]
		var v := value(["cam_rot", "shadow"][r])
		for k in opts.size():
			_tx(opts[k], Vector2(230 + 80 * k, y), PAL[21] if k == v else PAL[20])
	_tx("轩辕剑肆 V1.04c", Vector2(500, 400 if ingame else 450), c26)
	_tx("同人设定", FAN_BTN.position, PAL[8] if FAN_BTN.has_point(_m()) else PAL[20])   # 同人新增入口 (原版没有)
	if active:
		var hy := 72 + 60 * sel if sel <= 2 else 255 + 40 * (sel - 3)
		draw_rect(Rect2(130, hy, 400, 24), Color8(255, 255, 255, 100))   # 0x49a9e0(…, 0x64ffffff) 最后画


# ---------------- 同人新增设定页 (原版没有; 同一套 ○✕ 图标, 不动原版页) ----------------

func _fan_items() -> Array:
	var a := [["全屏显示", "video", "fullscreen", false], ["宽屏", "video", "wide", false]]
	if not Game.hd_dirs.is_empty():
		a.append(["高清画质", "video", "hd", Game.hd])
	if Game.hd_dirs.has(2) and Game.hd_dirs.has(4):
		a.append(["4K 画质", "video", "hd_res", true])   # 2K / 4K 都生成了: 开 = 4K, 关 = 2K
	if hd_gen and not ingame:
		a.append(["生成高清素材…", "", "hd_gen", false])   # 动作行 (不是开关)
	if Game.voice_count() > 0:
		a.append(["对白配音", "audio", "voice_on", true])
	a.append(["画面增强", "video", "enhance", false])
	if Game.has_feature("mods") and not ingame:
		a.append(["创意工坊…", "", "workshop", false])   # 动作行: 打开工坊 (启用 / 停用 / 排序在标题改, 开新游戏 / 读档时生效)
	return a


## 动作行 (不是开关): 选中 / 点击就执行
func _fan_action(it: Array) -> bool:
	return it[2] in ["hd_gen", "workshop"]


func _fan_on(it: Array) -> bool:
	if it[2] == "hd":
		return Game.hd
	if it[2] == "hd_res":
		return Game.hd_scale == 4
	if _fan_action(it):
		return false
	return bool(Game.get_setting(it[1], it[2], it[3]))


func _fan_set(it: Array, on: bool) -> void:
	if it[2] == "hd_gen":
		Game.play_sound(0x12f)
		hd_requested.emit()
		return
	if it[2] == "workshop":
		Game.play_sound(0x12f)
		workshop_requested.emit()
		return
	if it[2] == "hd_res":
		Game.set_hd(Game.hd, 4 if on else 2)
		Game.set_setting("video", "hd_res", 4 if on else 2)
		return
	if it[2] == "hd":
		Game.set_hd(on, Game.hd_scale)
	Game.set_setting(it[1], it[2], on)


func _fan_tick() -> void:
	var items := _fan_items()
	var m := _m()
	if _lclick:
		if FAN_BTN.has_point(m):
			_fan = false
			Game.play_sound(0x130)
			return
		for i in items.size():
			var y := 80 + 40 * i
			if _fan_action(items[i]):
				if m.x >= 140 and m.x < 540 and m.y >= y - 5 and m.y < y + 25:
					_fan_sel = i
					_fan_set(items[i], true)
					return
				continue
			for v in 2:
				if m.x >= 225 + 30 * v and m.x < 255 + 30 * v and m.y >= y - 5 and m.y < y + 25:
					_fan_sel = i
					_fan_set(items[i], v == 0)
	if _has("up") or _wheel > 0:
		_fan_sel = (_fan_sel - 1 + items.size()) % items.size()
	elif _has("down") or _wheel < 0:
		_fan_sel = (_fan_sel + 1) % items.size()
	elif _has("left") or _has("right") or _has("ok", false):
		_fan_set(items[_fan_sel], not _fan_on(items[_fan_sel]))
	elif _has("cancel", false) or _has("pad_cancel", false):
		_fan = false
		Game.play_sound(0x130)


func _draw_fan() -> void:
	var items := _fan_items()
	_tx("同人新增设定 (非原版)", Vector2(140, 40), PAL[26], 20)
	for i in items.size():
		var y := 80 + 40 * i
		if _fan_action(items[i]):
			_tx(str(items[i][0]), Vector2(140, y + 5), PAL[8] if _fan_sel == i else PAL[26])
			continue
		_tx(str(items[i][0]) + ":", Vector2(140, y + 5), PAL[26])
		_act(9026, 7, Vector2(225, y))
		_act(9026, 8, Vector2(255, y))
		var v := 0 if _fan_on(items[i]) else 1
		_act(9026, 9 + v, Vector2(225 + 30 * v, y))
	_tx("返回", FAN_BTN.position, PAL[8] if FAN_BTN.has_point(_m()) else PAL[20])
	draw_rect(Rect2(130, 75 + 40 * _fan_sel, 400, 24), Color8(255, 255, 255, 100))
