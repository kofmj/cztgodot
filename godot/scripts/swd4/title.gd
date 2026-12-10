extends Node
## 黑龙 (SWD4.exe) 标题画面, 按原版还原: 模式 100 (输入 0x49d530 / 逻辑 0x49db60 / 绘制 0x49e100)
##   进入 0x49e4e0(0x10000000): 清旗标 8051 8050 8080, 置 8060; 淡入步长 20
##   状态 [0xaa2e58]: 0 初始化 (音乐 = 地图 1 的曲目 32 Four02.mp3; 镜头 注视点 (0,−10,0) 0x483970、角度 (−2,0,0) 0x4839b0、距离 910)
##     → 1 播 ACT 9014 动作 9 (3D 竹简展开 SYS00019, 71 帧, 停末帧), 播完音效 0x136 → 20 菜单
##     → 选定 → 2 播动作 10 (竹简卷起 SYS00020, 61 帧), 第 20 帧音效 0x138, 第 36 帧开始淡出到黑 (步长 10) → 100 执行
##   背景 ACT 9014 动作 0 (0100_100_标题介面640x480) 画在 (0,0); 竹简在状态 ≠ 100 时每帧画
##   菜单 ACT 9036: 常态动作 i、高亮 i+5 (0262_000_标题选项, 128×29), x = 256, y = 195/227/260/293/325
##     鼠标在 x∈[256,384) y∈[196,361) 时选项 = (y−196)/33, 每帧按鼠标改, 换项音效 0x137; 左键确认
##     ↑↓ 每次音效 0x137, 到头停住; 确认 Enter / 空格 / 手柄 0; 标题上没有取消键; 选项回标题不清零 [0xaa2e54]
##   各项 (跳表 0x49e0e9): 開始遊戲 0x49ddf3 → 开局 0x49df75 (事件 1); 繼續遊戲 0x49de7a → 读档 (模式 3);
##     系統設定 0x49deb4 → 状态 21 (SettingsSwd4); 動畫欣賞 0x49dee2 → 事件 10; 離開遊戲 0x49df66
##   原版「输入名字」那套 ([0xaa2e64]) 没有任何地方会进去, 不做

const BG := "ui/all_sys/0100_100_标题介面640x480/000.png"
const MUSIC := "Four02.mp3"
const MENU_ACT := 9036
const MENU_X := 256
const MENU_Y := [195, 227, 260, 293, 325]
const ITEMS := ["start", "load", "settings", "movie", "quit"]
const OPEN_GLB := "models/SYS/SYS00019.glb"    # ACT 9014 动作 9: FR 9019, 71 帧
const CLOSE_GLB := "models/SYS/SYS00020.glb"   # ACT 9014 动作 10: FR 9020, 61 帧
const TICK := 1.0 / 35.0

static var _sel := 0   # [0xaa2e54]: 回标题不清零

var _state := 0
var _c: Control
var _fade: ColorRect
var _vp: SubViewport
var _cam: OrigCamera
var _model: Node3D
var _anim: AnimationPlayer
var _frame := 0.0
var _frames := 0
var _acc := 0.0
var _closing_sound := false
var _bg: Texture2D


func _ready() -> void:
	for f in [8051, 8050, 8080]:
		State.set_flag(f, false)
	State.set_flag(8060, true)
	if Game.cursor:
		Game.cursor.set_state(9001, 9)
	# 背景图单独一层: 和 3D 画面同层时, 宽屏居中 (Game._fit_layer) 把整层当 3D 层不偏移, 背景就贴在左边、右侧一块黑 (玩家反馈)
	var bgl := CanvasLayer.new()
	bgl.layer = -1
	add_child(bgl)
	var bgc := Control.new()
	bgc.size = Game.ui_size()
	bgc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bgc.draw.connect(func(): if _bg: bgc.draw_texture(_bg, Vector2.ZERO))
	bgl.add_child(bgc)
	var back := CanvasLayer.new()
	back.layer = 0
	add_child(back)
	_build_3d(back)
	var top := CanvasLayer.new()
	top.layer = 2
	add_child(top)
	_c = Control.new()
	_c.size = Game.ui_size()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_menu)
	top.add_child(_c)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_fade)
	_upd = Updater.new()
	add_child(_upd)
	if OS.get_cmdline_user_args().has("--hd-ask"):   # 调试: 只显示生成高清素材面板 (截图用)
		_open_hd()
		_shot()
	elif OS.get_cmdline_user_args().has("--workshop-ask"):   # 调试: 只显示创意工坊 (截图 / 测试用)
		_state = 21
		_fade.color.a = 0.0
		_open_workshop()
		_shot()
	elif not Game.data_ready() or Game.check_game_dir(Game.game_dir) != "" or _flow_debug():
		# 本机提取版第一次运行 / 原版目录失效: 验证正版 → 提取素材 → 进度 → 重启 (ExtractFlowSwd4); 齐了再进标题
		_state = 200
		var fl := CanvasLayer.new()
		fl.layer = 5
		add_child(fl)
		var flow := ExtractFlowSwd4.new()
		fl.add_child(flow)
		flow.ready_to_play.connect(func(): fl.queue_free(); _begin())
		flow.start(_upd)
		_shot()
	else:
		_begin()


## 调试参数要求先走提取面板 (--extract-test / --extract-ask)
func _flow_debug() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--extract-test=") or a == "--extract-ask":
			return true
	return false


var _upd: Updater


## 状态 0 起 (素材齐了才到这里)
func _begin() -> void:
	_bg = Game.load_texture(BG)
	# 状态 0: 音乐、镜头, 淡入 (步长 20 / 帧)
	Game.play_music(MUSIC, 0.0)
	create_tween().tween_property(_fade, "color:a", 0.0, 255.0 / 20.0 * TICK)
	_play(OPEN_GLB, 71)
	_state = 1
	_shot()


## 设定「同人设定」→ 生成高清素材 (本机提取版; ExtractFlowSwd4.open_hd), 返回后回到设定
func _open_hd() -> void:
	var prev := _state
	_state = 200
	var fl := CanvasLayer.new()
	fl.layer = 5
	add_child(fl)
	var flow := ExtractFlowSwd4.new()
	fl.add_child(flow)
	flow.open_hd(_upd)
	await flow.closed
	fl.queue_free()
	_state = prev


func _build_3d(layer: CanvasLayer) -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.size = Game.view_px()
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var c3 := Camera3D.new()
	_vp.add_child(c3)
	_cam = OrigCamera.new(c3)
	_cam.f = Vector3(0, -10, 0)
	_cam.ft = _cam.f
	_cam.ang = Vector3(-2, 0, 0)
	_cam.angt = _cam.ang
	_cam.d = 910.0
	_cam.dt = _cam.d
	_cam.apply()
	var view := TextureRect.new()
	view.texture = _vp.get_texture()
	view.flip_h = true   # 原版左手系: 水平翻转显示 (同地图 / 天书)
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(view)


## 换竹简模型并从第 0 帧播 (ACT AP 每拍一帧, 1/35 秒; 2O = 停在末帧)
func _play(glb: String, frames: int) -> void:
	if _model:
		_model.queue_free()
	_model = Game.load_glb(glb)
	_anim = null
	_frame = 0.0
	_frames = frames
	if _model == null:
		return
	_vp.add_child(_model)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for si in m3.mesh.get_surface_count():
			var mat := m3.get_active_material(si)
			if mat is StandardMaterial3D:
				var m2 := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # 界面 ACT 模型不打光 (贴图 × 顶点色)
				m2.vertex_color_use_as_albedo = true
				m3.set_surface_override_material(si, m2)
	var aps := _model.find_children("*", "AnimationPlayer", true, false)
	if aps.size():
		_anim = aps[0] as AnimationPlayer
		var names := _anim.get_animation_list()
		if OS.get_cmdline_user_args().has("--trace-title"):
			print("TITLE anim ", names, " len=", _anim.get_animation(names[0]).length if names.size() else -1, " tracks=", _anim.get_animation(names[0]).get_track_count() if names.size() else 0)
		if names.size():
			_anim.play(names[0])
			_anim.pause()
			_seek(0)


func _seek(fr: int) -> void:
	# 暂停中 current_animation 是空串 (只在播放时有值), 用 assigned_animation; 以前因此每次都提前返回, 竹简一直停在第 0 帧
	if _anim == null or _anim.assigned_animation == "":
		return
	var length := _anim.get_animation(_anim.assigned_animation).length
	_anim.seek(length * fr / maxf(_frames - 1, 1.0), true)


func _process(delta: float) -> void:
	_cam.tick(delta)
	_acc += delta
	while _acc >= TICK:
		_acc -= TICK
		_tick()
	_c.queue_redraw()


func _tick() -> void:
	match _state:
		1:
			if _frame < _frames - 1:
				_frame += 1
				_seek(int(_frame))
				if _frame >= _frames - 1:
					Game.play_sound(0x136)
					_state = 20
					_debug_pick()
		2:
			if _frame < _frames - 1:
				_frame += 1
				_seek(int(_frame))
				if int(_frame) == 20:
					Game.play_sound(0x138)
				if int(_frame) == 36:
					create_tween().tween_property(_fade, "color:a", 1.0, 255.0 / 10.0 * TICK)
			else:
				_state = 100
				_do(ITEMS[_sel])


func _draw_menu() -> void:
	if _state != 20:
		return
	for i in ITEMS.size():
		UiAct.draw(_c, MENU_ACT, i + 5 if i == _sel else i, 0, Vector2(MENU_X, MENU_Y[i]))


func _input(e: InputEvent) -> void:
	if _state != 20:
		return
	if e is InputEventMouseMotion:
		var m := _c.get_local_mouse_position()
		if m.x >= 256 and m.x < 384 and m.y >= 196 and m.y < 361:
			var k := clampi(int((m.y - 196) / 33), 0, ITEMS.size() - 1)
			if k != _sel:
				_sel = k
				Game.play_sound(0x137)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var m2 := _c.get_local_mouse_position()
		if m2.x >= 256 and m2.x < 384 and m2.y >= 196 and m2.y < 361:
			_confirm()
	elif e.is_action_pressed("ui_up", true):
		_sel = maxi(_sel - 1, 0)
		Game.play_sound(0x137)
	elif e.is_action_pressed("ui_down", true):
		_sel = mini(_sel + 1, ITEMS.size() - 1)
		Game.play_sound(0x137)
	elif e.is_action_pressed("ui_accept"):
		_confirm()


func _confirm() -> void:
	_state = 2
	_play(CLOSE_GLB, 61)


func _do(item: String) -> void:
	match item:
		"start":
			Game.play_sound(0xb)
			State.reset()
			get_tree().change_scene_to_file("res://scenes/field.tscn")
		"movie":
			State.reset()
			Game.boot_event = 10
			get_tree().change_scene_to_file("res://scenes/field.tscn")
		"load":
			var sc := SaveLoadScreen.new()
			sc.mode = "load"
			sc.from_title = true
			add_child(sc)
			if await sc.closed:
				get_tree().change_scene_to_file("res://scenes/field.tscn")
			else:
				get_tree().reload_current_scene()   # 取消: 回到状态 1, 竹简重新展开 (0x49de7a)
		"settings":
			_open_settings()
		"quit":
			SettingsSwd4.save_cfg()   # 0x49c56a: 退出前存设定
			get_tree().quit()


## 状态 21 系統設定 (0x49deb4: 0x4bef80 初始化, 淡入步长 10; 底图 ACT 9011 动作 7 盖住竹简; 退出 0x49d6f8 → 0x499740 存设定 → 状态 1 竹简重新展开)
func _open_settings() -> void:
	_state = 21
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var st := SettingsSwd4.new()
	st.ingame = false
	st.hd_gen = ExtractFlowSwd4.hd_can_generate(_upd)   # 同人设定页多一项「生成高清素材」(本机提取版)
	st.hd_requested.connect(func():
		st.active = false
		await _open_hd()
		_state = 21
		st.active = true)
	st.workshop_requested.connect(func():   # 同人设定页「创意工坊…」
		st.active = false
		await _open_workshop()
		st.active = true)
	layer.add_child(st)
	create_tween().tween_property(_fade, "color:a", 0.0, 255.0 / 10.0 * TICK)
	await st.exited
	layer.queue_free()
	_play(OPEN_GLB, 71)
	_state = 1


## 创意工坊 (非原版, swd4/workshop_swd4.gd): 盖在设定画面上, 关掉回设定
func _open_workshop() -> void:
	var ws: CanvasLayer = load("res://scripts/swd4/workshop_swd4.gd").new()
	add_child(ws)
	await ws.closed


## 调试: --title-pick=项 (0 開始 / 1 繼續 / 2 系統設定 / 3 動畫 / 4 離開) 菜单出来后自动选
func _debug_pick() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--title-pick="):
			_sel = int(a.substr(13))
			_confirm()


## 调试: --shot=路径 [--shot-delay=秒] 截图后退出
func _shot() -> void:
	var shot := ""
	var delay := 4.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--shot-delay="):
			delay = float(a.substr(13))
	if shot == "":
		return
	await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot)
	get_tree().quit()
