class_name Loading
extends CanvasLayer
## 换地图时的读取画面 (原版 0x46e1ba(p), 逆向确认; 由各读取阶段调用, p = 0..10, 每调用一次画一帧 —— 按阶段推进, 不按时间):
##   背景 draw_act(9005, bg, 0, 0), bg = rand(4) (每次 load_map 随机, 0258 第 0–3 张, 静态)
##   黑底 (250, 485, 377, 14) → 进度框 9005 qq5 画在 (250, 485) (锚点 31,33) → 进度条 9005 qq6 拉伸成 宽 w = p·10·377/100 × 高 14, 在 (250, 485)
##   金乌 draw_act(9005, 7 + bg % 2, 232 + w, 477): 只看背景编号的奇偶, 整次读取都不变 —— **不扑翅、不上下晃**
##   (以前金乌按 8 帧/秒扑翅加正弦晃动、进度条平滑追赶、读完还多停 0.15 秒, 都是自己加的)
## 黑龙 (SWD4.exe 0x49af20(p), 逆向确认; 640×480 坐标):
##   模式 0x64 / 0x14 / 0xa、[0x529b68] = 0 (不在读图中) 或旗标 15 时不画 (0x49af29–0x49af61)
##   背景 = ACT 9027 (0x2343) 动作 [0xa3a1d6], 换图开始时 0x4912f0 → 0x44ded0(5) 随机 0..4 (0258 / 0272–0275「读取 1–5」, 640×480);
##     播放器 0xa3a0b0 每次读图清零 (0x49152b), 每画一次推进一个逻辑帧 (0x436d60): 3 帧、不循环 → 暗 → 亮 → 发光后停住, 画在 (0, 0)
##   黑底 0x428200 (200, 430, 283, 14) 0xff000000 → 进度条 0x496230 ACT 9070 (0x236e) 动作 3 拉伸成 宽 p·10·283/100 × 高 14, 在 (200, 430)
##   → 框 0x4960d0 ACT 9070 动作 4 画在 (200, 430); 没有金乌

var progress := 0.0                      # 0..1 (= 阶段 p / 10)
var _bg := 0
var _fill: TextureRect
var _bird: TextureRect
var _t := 0.0
var _swd4 := false
var _bg_rect: TextureRect
var _bg_frame := 0     # 黑龙背景 ACT 已画了几次 (每画一次推进一帧)
var _last_p := -1


func _ready() -> void:
	layer = 11
	if Game.profile.get("id", "") == "swd4":
		_ready_swd4()
		return
	_bg = randi() % 4
	var side := ColorRect.new()   # 宽屏: 背景图两侧补黑 (锚点全屏, Game._fit_layer 往两侧铺满; 4:3 时被背景图完全盖住)
	side.color = Color.BLACK
	side.set_anchors_preset(Control.PRESET_FULL_RECT)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(side)
	var bg := TextureRect.new()
	bg.texture = UiAct.frame(9005, _bg, 0).get("tex")
	bg.position = Vector2.ZERO
	bg.size = Vector2(800, 600)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(bg)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.position = Vector2(250, 485)
	black.size = Vector2(377, 14)
	add_child(black)
	var f5 := UiAct.frame(9005, 5, 0)
	var fr := TextureRect.new()
	fr.texture = f5.get("tex")
	fr.position = Vector2(250, 485) - (f5.get("pivot", Vector2.ZERO) as Vector2)
	add_child(fr)
	_fill = TextureRect.new()
	_fill.texture = UiAct.frame(9005, 6, 0).get("tex")
	_fill.position = Vector2(250, 485)
	_fill.size = Vector2(0, 14)
	_fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fill.stretch_mode = TextureRect.STRETCH_SCALE   # 0x46ac17 拉伸
	add_child(_fill)
	_bird = TextureRect.new()
	_bird.texture = UiAct.frame(9005, 7 + _bg % 2, 0).get("tex")
	add_child(_bird)
	_place()


var _max_dt := 0.0


func _process(delta: float) -> void:
	_t += delta
	_max_dt = maxf(_max_dt, delta)
	_place()


func _ready_swd4() -> void:
	_swd4 = true
	visible = not State.test_flag(15)   # 0x49af52: 旗标 15 时不画读取画面
	_bg = randi() % 5   # 0x4912f0: 0x44ded0(5)
	var side := ColorRect.new()   # 宽屏两侧补黑 (同苍之涛)
	side.color = Color.BLACK
	side.set_anchors_preset(Control.PRESET_FULL_RECT)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(side)
	_bg_rect = TextureRect.new()
	_bg_rect.position = Vector2.ZERO
	_bg_rect.size = Vector2(640, 480)
	_bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_bg_rect)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.position = Vector2(200, 430)
	black.size = Vector2(283, 14)
	add_child(black)
	_fill = TextureRect.new()
	_fill.texture = UiAct.frame(9070, 3, 0).get("tex")
	_fill.position = Vector2(200, 430)
	_fill.size = Vector2(0, 14)
	_fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fill.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_fill)
	var f4 := UiAct.frame(9070, 4, 0)
	var fr := TextureRect.new()
	fr.texture = f4.get("tex")
	fr.position = Vector2(200, 430) - (f4.get("pivot", Vector2.ZERO) as Vector2)
	add_child(fr)
	_place()


func _place() -> void:
	var p := clampi(int(progress * 10.0), 0, 10)
	if _swd4:
		# 原版按读取阶段调用 0x49af20, 每调用一次画一帧、背景 ACT 推进一帧; 这里每到一个新阶段算一次调用
		if p != _last_p:
			if _last_p >= 0:
				_bg_frame += 1
			_last_p = p
			_bg_rect.texture = UiAct.frame(9027, _bg, _bg_frame).get("tex")
		var sw := p * 10 * 283 / 100
		_fill.size = Vector2(sw, 14)
		_fill.visible = sw > 0
		return
	var w := p * 10 * 377 / 100
	_fill.size = Vector2(w, 14)
	_fill.visible = w > 0
	_bird.position = Vector2(232 + w, 477)


## 测试用: 当前状态 (scripts/tests/loading_test.gd)
func debug_info() -> Dictionary:
	if not _swd4:
		return {"p": _last_p}
	var bi: int = UiAct.frame(9027, _bg, _bg_frame).get("index", -1)
	var bf := UiAct.frames(9027, _bg)
	var ff := UiAct.frames(9070, 3)
	return {"p": clampi(int(progress * 10.0), 0, 10), "bg_qq": _bg, "bg_frame": bi,
		"bg_path": str(bf[bi][0]) if bi >= 0 and _bg_rect.texture else "", "bg_size": _bg_rect.size,
		"bar_path": str(ff[0][0]) if ff.size() and _fill.texture else "", "bar_pos": _fill.position, "bar_w": int(_fill.size.x)}


## 读完: 最后一个阶段 (p = 10) 画一帧
func finish() -> void:
	progress = 1.0
	_place()
	await get_tree().process_frame
	if OS.get_cmdline_user_args().has("--trace-events"):
		print("LOADING total=%.2fs longest_frame=%.0fms" % [_t, _max_dt * 1000.0])
