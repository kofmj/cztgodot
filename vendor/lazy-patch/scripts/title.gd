extends Node
## 标题画面, 按原版还原 (SWDMD_GB.EXE 0x4701e8 状态机 / 0x470660 绘制):
##   背景 = ACT 9003 第 0 帧「000_標題介面800x600」(800×600)
##   菜单 = 開始 / 讀取 / 設定 / 離開 / 動畫, 纵坐标表 299/344/389/434/479 (间距 45 = 按钮高)
##          按钮图 210×45: 帧 1-5 常态, 6-10 选中, 11-15 按下
##   选定后先播「000_桓遠之眨眼」(5 帧, 贴在 137,275) 睁眼, 播完才执行该项 (原版 [0xa60264]/[0xa60268])
##   音乐 = MAPS.DAT 地图音乐表 1 号记录 → Fate100.mp3
## 调试截图: godot --path godot res://scenes/title.tscn -- --shot=/path/out.png [--shot-delay=3] [--shot-select=2] [--shot-press]

const UI_DIR := "ui/all_sys/0100_000_标题介面800x600/"
const EYE_DIR := "ui/all_sys/0012_000_桓远之眨眼/"
const TITLE_MUSIC := "Fate100.mp3"
const MENU_X := 460              # 按钮居中于标题字下方 (原版文字版画在 x=530)
const MENU_Y := [299, 344, 389, 434, 479, 524]   # 第 3 项「工坊」是新增 (原版只有 5 项, 用户要求放在「设定」上面), 同样间隔 45
const MENU_Y_OFFSET := -10        # 文字基准 → 按钮图顶部
const EYE_POS := Vector2(137, 275)
static var _eye_done := false   # 0xa60150 / [0xa60268]: 整个进程只眨一次
const ITEMS := ["start", "load", "workshop", "settings", "quit", "movie"]
const CUSTOM_DIR := "ui/custom/"   # 新增按钮图 (tools/make_title_buttons.py 按原版样式生成)
const BROWN := Color(0.36, 0.22, 0.10)
const PAPER := Color(0.97, 0.94, 0.86, 0.96)

var _root: Control
var _buttons: Array[TextureRect] = []
var _tex_normal: Array[Texture2D] = []
var _tex_hover: Array[Texture2D] = []
var _tex_press: Array[Texture2D] = []
var _eye: TextureRect
var _eye_frames: Array[Texture2D] = []
var _fade: ColorRect
var _panel: Control
var _sel := 0
var _busy := false
var _card: Control
var _bg_tex: Texture2D
var _bg_c: Control
var _locked := false   # 没验证到原版游戏目录: 面板关不掉, 不能开始
var _fs_check: CheckBox   # [懒人补丁] 全屏复选框同步: 外部改全屏(快捷键等)时刷新勾选态


func _on_fullscreen_changed(on: bool) -> void:
	if is_instance_valid(_fs_check):
		_fs_check.set_pressed_no_signal(on)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test-setflag="):
			State.set_flag(int(a.substr(15)), true)
	if OS.get_cmdline_user_args().has("--open-workshop"):   # 调试: 启动后直接打开创意工坊
		_open_workshop_debug.call_deferred()
	print("TITLE screen entered")
	if Game.cursor:
		Game.cursor.set_state(9001, 9)   # 标题 (0x470660): 普通指针
		Game.cursor.fps = GameCursor.FPS_FIELD
		Game.cursor.idle_hidden = false


		State.set_flag(8050, false)
		State.set_flag(8080, false)
	_build()
	var ex_test := _arg_value("--extract-test=")
	if ex_test != "":   # 调试: 用指定的正版目录直接跑提取 (--extract-dir=输出, --extractor=提取程序), 不改设置, 做完退出
		_run_extract(ex_test, _arg_value("--extract-dir="), true)
	elif OS.get_cmdline_user_args().has("--extract-ask"):   # 调试: 只显示提取说明面板 (截图用; 配 --extract-dir)
		_ask_extract()
	elif OS.get_cmdline_user_args().has("--hd-ask"):   # 调试: 只显示生成高清素材面板 (截图用)
		_ask_hd()
	else:
		_upd = Updater.new()
		add_child(_upd)
		_upd.cleanup()   # 上次更新留下的旧文件
		_route()
		_start_update()
	_fade_to(0.0, 1.2)
	_debug_args()
	if Game.demo:
		await get_tree().create_timer(4.0).timeout
		_sel = 0
		_refresh(_sel)
		await get_tree().create_timer(1.0).timeout
		_choose()


## 启动时该显示什么: 提取 / 选正版目录 / 缺素材提示 / 标题 (更新面板「以后再说」后也回到这里)
func _route() -> void:
	_locked = false
	if not Game.data_ready() and Game.extractor_path() == "" and _upd and _upd.enabled() and not _upd_checked:
		# 发行版第一次运行还没有提取程序: 等更新检查的结果, 清单里有提取程序就自动下载 (_on_update_checked)
		_locked = true
		_open_panel("提取素材", _body_label("正在连接更新服务器，准备下载素材提取程序…"))
	elif not Game.data_ready() and Game.extractor_path() != "" and _upd and _upd.enabled() and not _upd_checked:
		# 有提取程序但素材没提取完: 先等更新检查 (最多 2×10 秒超时), 提取程序旧了先换新的再提取
		# (2026-11-09 玩家反馈: 启动就弹「提取素材」, 更新检查还没回来就点了开始 → 用旧提取程序反复报同一个已修好的错;
		#  提取开始后更新检查又「不打断」, 永远换不到新的)
		_locked = true
		_open_panel("提取素材", _body_label("正在检查更新…"))
	elif not Game.data_ready() and Game.extractor_path() != "":
		# 发行版 (本机提取): 先验证正版目录, 再从它提取素材 (_ask_extract)
		if Game.check_game_dir(Game.game_dir) != "":
			_ask_game_dir(Game.check_game_dir(Game.game_dir))
		else:
			_ask_extract()
	elif not Game.data_ready() and _upd and _upd.enabled():
		# 发行版 (本机提取) 没能下载到提取程序
		_message("找不到素材提取程序\n\n游戏需要从正版游戏提取素材，但没能从更新服务器下载提取程序。\n请检查网络后重新启动游戏，或把提取程序放到：\n%s" % _upd.extractor_dir())
	elif not Game.data_ready():
		# 发行版: 素材包放在程序旁边的 packs/ (Game._load_packs); 开发环境: local_paths.cfg 指向提取目录
		_message("找不到游戏素材\n\n请确认程序旁边的 packs 文件夹完整（至少要有 common.pck 和各章节的 .pck）。\n\n素材包目录：%s\n提取目录：%s" % [OS.get_executable_path().get_base_dir().path_join("packs"), Game.extracted_dir])
	elif Game.check_game_dir(Game.game_dir) != "":
		_ask_game_dir(Game.check_game_dir(Game.game_dir))
	else:
		Game.play_music(TITLE_MUSIC, 2.0)
		if not _notice_shown and (not OS.get_cmdline_user_args().has("--bg") or OS.get_cmdline_user_args().has("--show-notice")):
			_notice_shown = true
			_free_notice()


## 免费声明 (同人新增, 用户要求): 每次启动游戏进标题画面弹一次 (游戏里回到标题不再弹; --bg 后台测试 / 录制不弹)
static var _notice_shown := false


var _notice: Dialog   # 免费声明用的游戏对话框 (原版九宫格框, 同地图上的对白窗口)
const NOTICE_ID := 0xff01


func _free_notice() -> void:
	_busy = true   # 对话框开着时标题菜单不响应 (悬停也不换项)
	_notice = load("res://scripts/field/dialog.gd").new()
	add_child(_notice)
	# 手动断行 (每行 ≤ 21 字), 免得自动换行把标点甩到行首
	var text := "%S0%C5【免费声明】%C0%N%N" \
		+ "本作是《轩辕剑外传·苍之涛》的同人复刻，%N" \
		+ "非商业、完全免费，没有任何收费项目，%N" \
		+ "也没有授权任何个人或渠道售卖。%N%N" \
		+ "如果你是花钱买到的，说明你被骗了。%N" \
		+ "请不要相信任何售卖、收费下载、充值、%N" \
		+ "激活码之类的提示。%N%N" \
		+ "游玩本作需要正版《轩辕剑外传·苍之涛》，%N" \
		+ "请支持正版。"
	_notice.show_text(NOTICE_ID, [0, 140, 150, 140, 150, 0, 520, 0, 0], text, Color.BLACK, "", 2, 6)
	var w = _notice.windows.get(NOTICE_ID)
	if w:   # 居中
		var p: Vector2 = ((Vector2(800, 600) - w.size) * 0.5).floor()
		w.pos = p
		w.target = p
		w.position = p
	_notice.closed.connect(func(_a): _notice.queue_free(); _notice = null; _busy = false)


# ---------------- 构建 ----------------

func _build() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE   # 全屏底层默认 STOP 会吞掉鼠标, 盖在上面的读取画面就收不到点击 (按钮自己是 STOP)
	layer.add_child(_root)


	_bg_tex = Game.load_texture(UI_DIR + "000.png")
	_bg_c = Control.new()
	_bg_c.size = Vector2(800, 600)
	_bg_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_c.draw.connect(_draw_bg)
	_root.add_child(_bg_c)

	for k in 5:
		_eye_frames.append(Game.load_texture(EYE_DIR + "%03d.png" % k))
	_eye = TextureRect.new()
	_eye.position = EYE_POS
	_eye.visible = _eye_done   # 眨过一次之后 [0xa60268] 一直为 1: 每帧画 9003 qq16 (睁眼帧 004)
	if _eye_done and _eye_frames.size() >= 5:
		_eye.texture = _eye_frames[4]
	_root.add_child(_eye)

	for k in ITEMS.size():
		# 六项都用 tools/make_title_buttons.py 按原版样式生成的简体字按钮 (用户要求统一, 不和原版繁体手写字混用);
		# 没生成时前五项退回原版图
		if FileAccess.file_exists(Game.asset_path(CUSTOM_DIR + "title_%s_n.png" % ITEMS[k])):
			_tex_normal.append(Game.load_texture(CUSTOM_DIR + "title_%s_n.png" % ITEMS[k]))
			_tex_hover.append(Game.load_texture(CUSTOM_DIR + "title_%s_h.png" % ITEMS[k]))
			_tex_press.append(Game.load_texture(CUSTOM_DIR + "title_%s_p.png" % ITEMS[k]))
		else:
			var o: int = ["start", "load", "settings", "quit", "movie"].find(ITEMS[k])   # 原版图的序号
			_tex_normal.append(Game.load_texture(UI_DIR + "%03d.png" % (1 + o)) if o >= 0 else null)
			_tex_hover.append(Game.load_texture(UI_DIR + "%03d.png" % (6 + o)) if o >= 0 else null)
			_tex_press.append(Game.load_texture(UI_DIR + "%03d.png" % (11 + o)) if o >= 0 else null)
		var b := TextureRect.new()
		b.position = Vector2(MENU_X, MENU_Y[k] + MENU_Y_OFFSET)
		b.size = Vector2(210, 45)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_entered.connect(_on_hover.bind(k))
		b.gui_input.connect(_on_button_input.bind(k))
		_root.add_child(b)
		_buttons.append(b)
	_refresh()
	# 飘落的竹叶 (原版 3D 粒子, 画在界面之上)
	_root.add_child(TitleLeaves.new())

	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_panel)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fade)


## 界面 800×600 居中; 黑幕 (淡入淡出 / 开场动画的底) 铺满整个可视区。原版 4:3 时就是 (0, 0) 800×600
func _draw_bg() -> void :
	if _bg_tex == null or _bg_c == null:
		return
	_bg_c.draw_texture(_bg_tex, Vector2.ZERO)


func _refresh(pressed := -1) -> void:
	for k in _buttons.size():
		var t := _tex_normal[k]
		if k == pressed:
			t = _tex_press[k]
		elif k == _sel:
			t = _tex_hover[k]
		_buttons[k].texture = t


# ---------------- 输入 ----------------

func _on_hover(k: int) -> void:
	if _busy or _panel_open():
		return
	if _sel != k:
		Game.play_sound(0x21a)   # 原版 0x470034: 鼠标移到另一项时播 0x21a
	_sel = k
	_refresh()


func _on_button_input(e: InputEvent, k: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not _panel_open():
		_sel = k
		_choose()


func _unhandled_input(e: InputEvent) -> void:
	if _card or _busy:
		return
	if _panel_open():
		if not _locked and (e.is_action_pressed("ui_cancel") or e.is_action_pressed("ui_accept")):
			_close_panel()
		return
	# ↑↓ (0x47009c / 0x4700df): 每按一下播 0x21a, 到头停住不循环
	if e.is_action_pressed("ui_down"):
		Game.play_sound(0x21a)
		_sel = mini(_sel + 1, ITEMS.size() - 1)
		_refresh()
	elif e.is_action_pressed("ui_up"):
		Game.play_sound(0x21a)
		_sel = maxi(_sel - 1, 0)
		_refresh()
	elif e.is_action_pressed("ui_accept"):
		_choose()


func _input(e: InputEvent) -> void:
	# 免费声明对话框: 回车 / 空格 / Esc / 左键 交给对话框 (第一下显示完, 再按关闭), 不传给底下的菜单
	if _notice and _notice.is_open(NOTICE_ID):
		var go: bool = (e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]) \
			or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT)
		if go or e is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		if go:
			_notice.advance()
		return
	# 序章字幕页 / 动画播放中: 任意键返回
	if _card and e.is_pressed() and (e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton):
		get_viewport().set_input_as_handled()
		var card := _card
		_card = null
		var tw := create_tween()
		tw.tween_property(card, "modulate:a", 0.0, 0.6)
		tw.tween_callback(card.queue_free)
		tw.tween_callback(_reset_title)


# ---------------- 选项 ----------------

func _choose() -> void:
	if _busy:
		return
	_busy = true
	_refresh(_sel)
	# 确认音效 (0x470491): 读取 / 设定 / 离开 / 动画 播 0x1fe; 开始新游戏在进入时播 0x21c (0x470270)
	Game.play_sound(0x21c if ITEMS[_sel] == "start" else 0x1fe)
	# 原版 (0x4701e8 / 0x470660): 開始 / 讀取 / 設定 / 動畫 确认时置 [0xa60264] = 1, 播 ACT 9003 qq17 (5 帧各 16 逻辑帧, 画在 137,275);
	# 进入第 5 帧时结束、才执行该项; 之后 [0xa60268] = 1 一直画 qq16 (第 5 帧静态)。播放器 0xa60150 从不清零 →
	# 只有第一次确认有动画, 以后一帧内就结束。離開 不眨眼, 直接执行
	if ITEMS[_sel] == "quit":
		_do_action("quit")
		return
	_eye.visible = true
	var tw := create_tween()
	if not _eye_done:
		for i in 4:
			var f: Texture2D = _eye_frames[i]
			tw.tween_callback(func(): _eye.texture = f)
			tw.tween_interval(16.0 / 35.0)
	_eye_done = true
	tw.tween_callback(func(): _eye.texture = _eye_frames[4])
	tw.tween_interval(1.0 / 35.0)
	tw.tween_callback(_do_action.bind(ITEMS[_sel]))


func _do_action(item: String) -> void:
	match item:
		"start":
			Game.stop_music(1.5)
			var tw := create_tween()
			tw.tween_property(_fade, "color:a", 1.0, 1.5)
			tw.tween_callback(func():
				State.reset()
				get_tree().change_scene_to_file("res://scenes/field.tscn"))
		"load":
			# 和游戏内同一个读档画面 (0x475e78), 盖在标题上, 标题音乐继续; 第一次打开滚到最新的存档
			var sc := SaveLoadScreen.new()
			sc.mode = "load"
			sc.from_title = true
			add_child(sc)
			if await sc.closed:
				get_tree().change_scene_to_file("res://scenes/field.tscn")   # 地图音乐由进图流程播放
			else:
				_reset_title()
		"settings":
			_show_settings()
		"quit":
			print("AP QUIT via title menu")
			Game.stop_music(1.0)
			var tw := create_tween()
			tw.tween_property(_fade, "color:a", 1.0, 1.0)
			tw.tween_callback(get_tree().quit)
		"movie":
			_play_movie()
		"workshop":
			var ws := WorkshopScreen.new()
			add_child(ws)
			await ws.closed
			_reset_title()


func _reset_title() -> void:
	# 回到标题: 闭眼、恢复菜单; 若画面已黑则重新淡入并播放音乐 (原版 0x4709a9)
	_eye.visible = false
	_busy = false
	_refresh()
	if _fade.color.a > 0.01:
		Game.play_music(TITLE_MUSIC, 2.0)
		_fade_to(0.0, 1.2)


func _show_prologue_card() -> void:
	# 字幕取自原版开场事件 10 的旁白
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	var lines := [["纪元前六二九年", Game.font_menu, 30, Color(0.95, 0.92, 0.84)],
		["（淝水之战的约一千年前……）", Game.font_body, 16, Color(0.95, 0.92, 0.84, 0.7)],
		["春秋时代．令狐国", Game.font_menu, 40, Color(0.86, 0.74, 0.50)],
		["", Game.font_body, 20, Color.WHITE],
		["—— 原型阶段：后续流程尚未实现，按任意键返回 ——", Game.font_body, 13, Color(1, 1, 1, 0.45)]]
	var tw := create_tween()
	for d in lines:
		var l := _label(d[0], d[1], d[2], d[3])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.modulate.a = 0.0
		v.add_child(l)
		tw.tween_property(l, "modulate:a", 1.0, 1.0)
	_fade.add_child(v)
	tw.tween_callback(func(): _card = v)


func _play_movie() -> void:
	# 原版「動畫」播放开场 OP_simple.bik; Godot 只能播 Theora, 需先转成 extracted/video/OP_simple.ogv
	var path := Game.video_path("OP_simple.ogv")
	if not FileAccess.file_exists(path):
		_message("播放开场动画\n\n需要先把 VIDEO/OP_simple.bik 转成 Theora 格式：\n%s" % path)
		return
	Game.stop_music(0.5)
	var vp := VideoStreamPlayer.new()
	var st := VideoStreamTheora.new()
	st.file = path
	vp.stream = st
	vp.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.expand = true
	_fade.color.a = 1.0
	_fade.add_child(vp)
	vp.finished.connect(_on_movie_finished.bind(vp))
	vp.play()
	Game.fit_video(vp, path)
	_card = vp


func _on_movie_finished(vp: Node) -> void:
	_card = null
	vp.queue_free()
	_reset_title()


# ---------------- 面板 (宣纸风格) ----------------

func _panel_open() -> bool:
	return _panel.get_child_count() > 0


func _open_panel(title: String, content: Control) -> void:
	for c in _panel.get_children():
		c.queue_free()
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	center.size = Vector2(800, 600)
	_panel.add_child(center)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = Color(BROWN, 0.8)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(28)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = Vector2(460, 0)
	center.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pc.add_child(v)
	var t := _label(title, Game.font_menu, 28, BROWN)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(content)
	var hint := _label("" if _locked else "（按 Esc / Enter 或点击此处返回）", Game.font_body, 12, Color(BROWN, 0.6))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_STOP
	hint.gui_input.connect(_on_hint_input)
	v.add_child(hint)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_busy = false


func _on_hint_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and not _locked:
		_close_panel()


func _close_panel() -> void:
	for c in _panel.get_children():
		_panel.remove_child(c)
		c.queue_free()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reset_title()


func _message(text: String) -> void:
	var parts := text.split("\n\n", true, 1)
	var body := _label(parts[1] if parts.size() > 1 else "", Game.font_body, 15, BROWN)
	body.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	body.custom_minimum_size = Vector2(400, 0)
	body.add_theme_constant_override("line_spacing", 5)
	_open_panel(parts[0], body)


## 第一次启动 (或原版目录失效): 让玩家选原版安装目录, 验证通过 (Game.check_game_dir) 才能进游戏
func _ask_game_dir(reason: String) -> void:
	_locked = true
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var body := _label("本作需要正版《轩辕剑外传·苍之涛》才能游玩。\n请选择原版游戏的安装目录。", Game.font_body, 15, BROWN)
	body.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	body.custom_minimum_size = Vector2(400, 0)
	body.add_theme_constant_override("line_spacing", 5)
	v.add_child(body)
	if Game.game_dir != "":
		var err := _label(reason + "\n" + Game.game_dir, Game.font_body, 13, Color(0.62, 0.16, 0.12))
		err.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		err.custom_minimum_size = Vector2(400, 0)
		v.add_child(err)
	v.add_child(_button_row([["选择游戏目录…", _pick_game_dir], ["离开", func(): _do_action("quit")]]))
	_open_panel("驗證正版", v)


## 面板底部一排按钮: [[文字, Callable], ...]
func _button_row(items: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	for b in items:
		var btn := Button.new()
		btn.text = b[0]
		btn.add_theme_font_override("font", Game.font_menu)
		btn.add_theme_font_size_override("font_size", 18)
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(BROWN, 0.12 if st == "normal" else 0.22)
			sb.border_color = Color(BROWN, 0.7)
			sb.set_border_width_all(1)
			sb.set_content_margin_all(8)
			btn.add_theme_stylebox_override(st, sb)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			btn.add_theme_color_override(c, BROWN)
		btn.pressed.connect(b[1])
		row.add_child(btn)
	return row


func _body_label(text: String, size := 15, color := BROWN) -> Label:
	var l := _label(text, Game.font_body, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	l.custom_minimum_size = Vector2(400, 0)
	l.add_theme_constant_override("line_spacing", 5)
	return l


func _arg_value(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


# ---------------- 本机提取 (发行版第一次运行; Game.extractor_path / ExtractRunner) ----------------

const EXTRACT_NEED_BYTES := 5 * 1024 * 1024 * 1024   # 提取结果实测 3.2GB (2026-11-07), 留出转视频的临时文件和余量
var _ex_runner: ExtractRunner
var _ex_bar: ProgressBar
var _ex_step: Label
var _ex_time: Label
var _ex_t0 := 0
var _ex_test := false
var _ex_cur := []   # 当前步骤 [序号, 总数, 名字, 说明]
var _ex_mode := ""  # "" = 提取素材, "hd" = 生成高清素材 (共用进度面板)


## 提取到哪: 上次没做完 / 版本旧了的目录接着用, 否则 Game.default_extract_dir()
func _extract_dir() -> String:
	if _arg_value("--extract-dir=") != "":   # 调试
		return _arg_value("--extract-dir=")
	var d := Game.extracted_dir
	if d != "" and not d.begins_with("res://") and Game.extract_state(d) != "new":
		return d
	return Game.default_extract_dir()


func _ask_extract() -> void:
	_locked = true
	var dir := _extract_dir()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var why: String = {
		"partial": "上次提取没有完成，会从中断的地方继续。",
		"old": "游戏更新了素材提取规则，需要重新提取一次。",
	}.get(Game.extract_state(dir), "第一次运行需要从正版游戏提取素材，只需一次。")
	v.add_child(_body_label(why + "\n大约需要半小时到一小时（看电脑速度），占用约 3.2GB 空间。"))
	v.add_child(_body_label("正版目录：%s\n提取位置：%s" % [Game.game_dir, dir], 13, Color(BROWN, 0.75)))
	var da := DirAccess.open(dir)
	var left := da.get_space_left() if da else 0
	var buttons := [["开始提取", func(): _run_extract(Game.game_dir, dir, false)], ["更换游戏目录…", _pick_game_dir], ["离开", func(): _do_action("quit")]]
	if left > 0 and left < EXTRACT_NEED_BYTES and Game.extract_state(dir) == "new":
		v.add_child(_body_label("磁盘剩余空间只有 %.1fGB，不够提取（需要约 5GB）。请清理后再试。" % (left / 1073741824.0), 13, Color(0.62, 0.16, 0.12)))
		buttons.remove_at(0)
	v.add_child(_button_row(buttons))
	_open_panel("提取素材", v)


func _run_extract(game: String, dir: String, test: bool) -> void:
	_locked = true
	_ex_test = test
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_ex_step = _body_label("正在启动提取程序…")
	v.add_child(_ex_step)
	_ex_bar = _progress_bar()
	v.add_child(_ex_bar)
	_ex_time = _body_label("", 13, Color(BROWN, 0.75))
	v.add_child(_ex_time)
	v.add_child(_button_row([["取消", _cancel_extract]]))
	_open_panel("提取素材", v)
	if not test:
		Game.set_setting(Game.paths_section(), "extracted_dir", dir)   # 先记下位置: 中断后下次启动接着用这个目录
	_ex_runner = ExtractRunner.new()
	add_child(_ex_runner)
	_ex_runner.step.connect(_on_extract_step)
	_ex_runner.sub.connect(_on_extract_sub)
	_ex_runner.finished.connect(_on_extract_finished.bind(dir))
	_ex_t0 = Time.get_ticks_msec()
	var err := _ex_runner.start(Game.extractor_path(), game, dir)
	if err != "":
		_on_extract_finished(false, err, dir)


## 面板里的进度条 (提取 / 下载更新共用)
func _progress_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(400, 18)
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(BROWN, 0.12)
	bg.border_color = Color(BROWN, 0.6)
	bg.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(BROWN, 0.7)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


# ---------------- 自动更新 (Updater; 清单由 tools/release.py 发布) ----------------

var _upd: Updater
var _upd_checked := false   # 检查过了 (有没有结果都算)
var _upd_bar: ProgressBar
var _upd_text: Label
var _upd_kind := ""         # 正在下载的: "app" 主程序更新包 / "extractor" 提取程序包
var _upd_then := Callable()  # 提取程序装好后接着做的事


func _upd_test(msg: String) -> void:
	if OS.get_cmdline_user_args().has("--update-test"):
		print("UPD ", msg)


func _start_update() -> void:
	var r := _arg_value("--update-result=")   # 替换程序重新启动游戏时带的结果
	if r.begins_with("fail:"):
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 14)
		v.add_child(_body_label("更新没有成功，游戏仍是原来的版本：\n" + r.substr(5), 15, Color(0.62, 0.16, 0.12)))
		v.add_child(_body_label("详细日志：" + _upd.update_dir().path_join("apply.log"), 13, Color(BROWN, 0.75)))
		v.add_child(_button_row([["继续", func(): _close_panel(); _route()]]))
		_locked = true
		_open_panel("游戏更新", v)
	elif r == "ok" and not _panel_open():
		_message("更新完成\n\n已更新到 %s。" % Game.VERSION)
	if _upd.enabled():
		_upd.checked.connect(_on_update_checked)
		_upd.progress.connect(_on_update_progress)
		_upd.downloaded.connect(_on_update_downloaded)
		_upd.check()


func _on_update_checked(info: Dictionary) -> void:
	_upd_checked = true
	if _hd_waiting:   # 生成高清素材时为了拿放大程序的下载地址查的: 不弹更新 / 公告
		return
	_upd_test("checked " + ("none" if info.is_empty() else "build=%d newer=%s required=%s manual=%s extractor_needed=%s" % [int(info.build), info.newer, info.required, info.manual, info.extractor_needed]))
	if _ex_runner:   # 正在提取: 不打断 (提取完会重启, 那时再查)
		return
	if info.is_empty():
		if not Game.data_ready():
			_route()   # 在等更新检查: 没有提取程序 → 显示「没能下载」; 有 → 用现有的提取
		return
	if info.newer:
		_ask_update()
	elif info.extractor_needed and _upd.writable():
		_download_extractor(_after_extractor)   # 没有 / 旧了: 自动下载 (提取规则在提取程序里)
	elif info.has("notice") and not _panel_open() and str(Game.get_setting("update", "notice_seen", "")) != str(info.notice.get("id", "")):
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 14)
		v.add_child(_body_label(str(info.notice.text)))
		v.add_child(_button_row([["知道了", func(): _close_panel(); if not Game.data_ready(): _route()]]))
		Game.set_setting("update", "notice_seen", str(info.notice.get("id", "")))
		_open_panel(str(info.notice.get("title", "公告")), v)
	elif not Game.data_ready():
		_route()


## 提取程序装好后: 回到启动流程 (没有素材的话接着就是提取)
func _after_extractor() -> void:
	_close_panel()
	_route()


func _ask_update() -> void:
	var info := _upd.info
	_locked = true   # 只能按按钮: 「以后再说」要回到原来该显示的面板 (_route)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.add_child(_body_label("发现新版本 %s（当前 %s）%s" % [info.version, Game.VERSION, "，需要更新后才能继续游玩。" if info.required else "。"]))
	if info.has("notice"):
		v.add_child(_body_label(str(info.notice.text), 14, Color(BROWN, 0.85)))
		Game.set_setting("update", "notice_seen", str(info.notice.get("id", "")))
	var mb := float(info.zip.size) + (float(info.extractor.size) if info.extractor_needed else 0.0)
	v.add_child(_body_label("下载大小：%.1f MB" % (mb / 1048576.0), 13, Color(BROWN, 0.75)))
	var buttons := []
	if info.manual:
		v.add_child(_body_label(_upd.manual_reason() + "\n请手动下载新版本，解压覆盖到游戏目录。", 13, Color(0.62, 0.16, 0.12)))
		if info.has("page"):
			buttons.append(["打开下载页", func(): OS.shell_open(str(info.page))])
	else:
		buttons.append(["立即更新", _run_update])
	if info.required:
		buttons.append(["离开", func(): _do_action("quit")])
	else:
		# 以后再说: 主程序先不更新, 但素材没提取完时提取程序旧了仍要换新的 (提取规则 / 修复在提取程序里)
		buttons.append(["以后再说", func():
			_close_panel()
			if not Game.data_ready() and info.extractor_needed and _upd.writable():
				_download_extractor(_after_extractor)
			else:
				_route()])
	v.add_child(_button_row(buttons))
	_open_panel("游戏更新", v)
	if OS.get_cmdline_user_args().has("--update-auto") and not info.manual:   # 调试: 自动按「立即更新」
		_run_update.call_deferred()


func _download_panel(text: String, total: int) -> void:
	_locked = true
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_upd_text = _body_label(text)
	v.add_child(_upd_text)
	_upd_bar = _progress_bar()
	_upd_bar.max_value = float(total)
	v.add_child(_upd_bar)
	v.add_child(_button_row([["取消", func(): _upd.cancel()]]))
	_open_panel({"app": "游戏更新", "extractor": "下载提取程序", "esrgan": "高清素材"}.get(_upd_kind, "下载"), v)


## 主程序更新: 提取程序要先有 (替换靠它), 没有 / 旧了先下载提取程序
func _run_update() -> void:
	if _upd.info.extractor_needed:
		_download_extractor(_run_update)
		return
	_upd_kind = "app"
	_download_panel("正在下载更新…", int(_upd.info.zip.size))
	_upd.download("app")


const DL_TEXT := {"app": "正在下载更新…", "extractor": "正在下载素材提取程序…", "esrgan": "正在下载高清放大程序…"}


func _download_extractor(then: Callable) -> void:
	_download_pkg("extractor", then)


func _download_pkg(kind: String, then: Callable) -> void:
	_upd_kind = kind
	_upd_then = then
	_download_panel(DL_TEXT[kind], int(_upd.info[kind].size))
	_upd.download(kind)


func _on_update_progress(done: int, total: int) -> void:
	if is_instance_valid(_upd_bar):
		_upd_bar.value = done
		_upd_text.text = "%s　%.1f / %.1f MB" % [DL_TEXT.get(_upd_kind, "正在下载…"), done / 1048576.0, total / 1048576.0]


func _on_update_downloaded(ok: bool, msg: String) -> void:
	_upd_test("downloaded %s ok=%s %s" % [_upd_kind, ok, msg])
	var kind := _upd_kind
	_upd_kind = ""
	if not ok:
		if msg == "已取消":
			if kind == "app":
				_ask_update()
			elif kind == "esrgan" or kind == "extractor" and _dl_back.is_valid():
				var back := _dl_back if _dl_back.is_valid() else _ask_hd
				_dl_back = Callable()
				back.call()
			else:
				_close_panel()
				_upd_checked = true
				_route()
			return
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 14)
		v.add_child(_body_label({"app": "更新没有成功：", "extractor": "提取程序没有下载成功：", "esrgan": "高清放大程序没有下载成功："}[kind] + msg, 15, Color(0.62, 0.16, 0.12)))
		var retry := _run_update if kind == "app" else (func(): _download_extractor(_upd_then)) if kind == "extractor" else (func(): _download_pkg("esrgan", _upd_then))
		var later = ["离开", func(): _do_action("quit")] if (kind == "app" and _upd.info.required) or not Game.data_ready() and Game.extractor_path() == "" \
			else ["以后再说", func(): _close_panel(); _route()]
		v.add_child(_button_row([["重试", retry], later]))
		_open_panel("游戏更新", v)
		return
	if kind == "extractor":
		_upd.info.extractor_needed = false
	if kind != "app":
		_upd_then.call()
		return
	_open_panel("游戏更新", _body_label("下载完成，游戏将关闭并自动更新，完成后会重新启动。"))
	await get_tree().create_timer(1.0).timeout
	var err := _upd.apply()   # 成功时游戏在这里退出
	if err != "":
		_message("游戏更新\n\n" + err)


# ---------------- 生成高清素材 (本机提取版; 提取程序 --hd, 放大程序 Real-ESRGAN ncnn Vulkan 从更新服务器下载) ----------------

const HD_NEED_GB := {2: 5, 4: 20}   # 开发机实测: 2K 结果 1.2GB、放大缓存 2.7GB; 4K 结果 3.1GB、缓存 9.2GB (+ 2K), 用完删缓存
const HD_SIZE_GB := {2: 1.2, 4: 3.1}
var _hd_waiting := false
var _dl_back := Callable()   # 生成高清时下载放大程序 / 提取程序, 取消后回到的面板


func _hd_can_generate() -> bool:
	return not Game.packs_loaded and Game.extractor_path() != "" and Game.data_ready() and _upd != null and _upd.enabled()


func _ask_hd() -> void:
	_locked = true
	_ex_mode = ""
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	# Windows 提取程序用 DirectML 放大 (hd_assets._upscale_onnx; 2026-11-08 起, Vulkan 版在部分笔记本上花屏), 其他系统仍是 realesrgan (Vulkan)
	var gpu := "用显卡的 DirectML 计算（显卡不支持时自动改用 CPU，会慢一些）" if OS.get_name() == "Windows" else "需要支持 Vulkan 的显卡（近几年的 NVIDIA / AMD / Intel 显卡都可以）"
	v.add_child(_body_label("用 Real-ESRGAN 在你的电脑上把界面图和模型贴图放大：2K = 2 倍，4K = 4 倍（先做 2K，再放大一次）。\n%s，可能要几十分钟；可以随时取消，下次接着做。过场动画在设定里另外生成。" % gpu))
	var have := []
	for k in [2, 4]:
		if Game.hd_dirs.has(k):
			have.append("%dK" % k)
	var da := DirAccess.open(Game.extracted_dir.get_base_dir())
	var left := da.get_space_left() if da else 0
	v.add_child(_body_label("已生成：%s\n2K 约占 %.1fGB（过程中需要约 %dGB 空闲）；4K 再占 %.1fGB（过程中需要约 %dGB）\n生成位置：%s_hd / _4k\n磁盘剩余：%.1fGB" % [
		"、".join(have) if not have.is_empty() else "无", HD_SIZE_GB[2], HD_NEED_GB[2], HD_SIZE_GB[4], HD_NEED_GB[4],
		Game.extracted_dir.rstrip("/\\"), left / 1073741824.0], 13, Color(BROWN, 0.75)))
	var buttons := []
	for k in [2, 4]:
		if left <= 0 or left >= HD_NEED_GB[k] * 1073741824:
			buttons.append(["生成 %dK" % k, _start_hd.bind(k)])
	buttons.append(["返回", func(): _close_panel(); _show_settings()])
	v.add_child(_button_row(buttons))
	_open_panel("高清素材", v)


## 先确保有放大程序 (没有 / 旧了就下载), 再开始生成
func _start_hd(scale: int) -> void:
	_with_esrgan(_run_hd.bind(scale), "高清素材")


## 高清贴图 / 高清过场动画共用: 先确保有放大程序 (没有 / 旧了就下载), 再执行 then
func _with_esrgan(then: Callable, title: String) -> void:
	_dl_back = _ask_hd_video if title == "高清过场动画" else _ask_hd   # 下载时点取消回到哪个面板
	if _upd.info.is_empty():
		_open_panel(title, _body_label("正在连接更新服务器…"))
		_hd_waiting = true
		_upd.check()
		await _upd.checked
		_hd_waiting = false
	if title == "高清过场动画" and _upd.pkg_needed("extractor"):   # 旧提取程序没有 --hd-video: 先换新的
		_download_extractor(_with_esrgan.bind(then, title))
	elif _upd.pkg_needed("esrgan"):
		_download_pkg("esrgan", then)
	elif _upd.pkg_exe("esrgan") != "":
		then.call()
	else:
		_message("%s\n\n没能从更新服务器获取高清放大程序，请检查网络后再试。" % title)


func _run_hd(scale: int) -> void:
	_locked = true
	_ex_mode = "hd"
	_ex_test = false
	_ex_cur = []
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_ex_step = _body_label("正在启动…")
	v.add_child(_ex_step)
	_ex_bar = _progress_bar()
	v.add_child(_ex_bar)
	_ex_time = _body_label("", 13, Color(BROWN, 0.75))
	v.add_child(_ex_time)
	v.add_child(_button_row([["取消", _cancel_extract]]))
	_open_panel("生成 %dK 高清素材" % scale, v)
	_ex_runner = ExtractRunner.new()
	add_child(_ex_runner)
	_ex_runner.step.connect(_on_extract_step)
	_ex_runner.sub.connect(_on_extract_sub)
	_ex_runner.finished.connect(_on_hd_finished.bind(scale))
	_ex_t0 = Time.get_ticks_msec()
	var err := _ex_runner.start_args(Game.extractor_path(),
		PackedStringArray(["--hd", str(scale), "--esrgan", _upd.pkg_exe("esrgan"), "--out", Game.extracted_dir]),
		Game.extracted_dir.path_join("hd_%dk.log" % scale))   # 不放在高清目录里: 提取程序要能整个删掉重做 (Windows 删不掉开着的文件)
	if err != "":
		_on_hd_finished(false, err, scale)


func _on_hd_finished(ok: bool, msg: String, scale: int) -> void:
	var log_path := _ex_runner.log_path if _ex_runner else ""
	if _ex_runner:
		_ex_runner.queue_free()
		_ex_runner = null
	_ex_mode = ""
	if ok:
		Game.scan_local_hd()
		Game.set_hd(true, scale)
		Game.set_setting("video", "hd", true)
		Game.set_setting("video", "hd_res", scale)
		_locked = false
		_message("高清素材\n\n%dK 高清素材已生成，已切换到 %dK 画质。\n可以在「设定」里切换标清 / 2K / 4K。" % [scale, scale])
		return
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.add_child(_body_label("没有生成成功：\n" + msg, 15, Color(0.62, 0.16, 0.12)))
	if log_path != "":
		v.add_child(_body_label("详细日志：" + log_path, 13, Color(BROWN, 0.75)))
	v.add_child(_button_row([["重试", _run_hd.bind(scale)], ["返回", _ask_hd]]))
	_open_panel("高清素材", v)


# ---------------- 高清过场动画 (本机提取版; 提取程序 --hd-video, 结果 <提取目录>_hdvideo/video, 见 Game.video_path) ----------------

const HDV_SIZE_GB := 1.2    # 开发机 2K 版 26 段共 1.1GB
const HDV_NEED_GB := 4      # 结果 + 正在做的那个视频的分段 (最长的 OP 约 0.4GB) + 余量


func _hd_video_can_generate() -> bool:
	return _hd_can_generate() and _hd_video_total() > 0


## 正版目录里的过场动画个数 (VIDEO/*.bik)
func _hd_video_total() -> int:
	var n := 0
	for f in DirAccess.get_files_at(Game.game_dir.path_join("VIDEO")):
		if f.to_lower().ends_with(".bik"):
			n += 1
	return n


func _ask_hd_video() -> void:
	_locked = true
	_ex_mode = ""
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var gpu := "用显卡的 DirectML 计算（显卡不支持时自动改用 CPU，会非常慢）" if OS.get_name() == "Windows" else "需要支持 Vulkan 的显卡"
	v.add_child(_body_label("用 Real-ESRGAN 把过场动画逐帧放大 2 倍（800×600 → 1600×1200）。\n全部约 28 分钟、5 万帧，%s，可能要几个小时。\n可以随时取消，下次接着做；每做完一段动画，播放时就用高清版。" % gpu))
	var da := DirAccess.open(Game.extracted_dir.get_base_dir())
	var left := da.get_space_left() if da else 0
	v.add_child(_body_label("已生成：%d / %d\n全部约占 %.1fGB（过程中需要约 %dGB 空闲）\n生成位置：%s\n磁盘剩余：%.1fGB" % [
		Game.hd_video_count(), _hd_video_total(), HDV_SIZE_GB, HDV_NEED_GB, Game.hd_video_dir(), left / 1073741824.0], 13, Color(BROWN, 0.75)))
	var buttons := []
	if Game.hd_video_count() < _hd_video_total() and (left <= 0 or left >= HDV_NEED_GB * 1073741824):
		buttons.append(["开始生成" if Game.hd_video_count() == 0 else "继续生成", func(): _with_esrgan(_run_hd_video, "高清过场动画")])
	buttons.append(["返回", func(): _close_panel(); _show_settings()])
	v.add_child(_button_row(buttons))
	_open_panel("高清过场动画", v)


func _run_hd_video() -> void:
	_locked = true
	_ex_mode = "hdv"
	_ex_test = false
	_ex_cur = []
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_ex_step = _body_label("正在启动…")
	v.add_child(_ex_step)
	_ex_bar = _progress_bar()
	v.add_child(_ex_bar)
	_ex_time = _body_label("", 13, Color(BROWN, 0.75))
	v.add_child(_ex_time)
	v.add_child(_button_row([["取消", _cancel_extract]]))
	_open_panel("生成高清过场动画", v)
	_ex_runner = ExtractRunner.new()
	add_child(_ex_runner)
	_ex_runner.step.connect(_on_extract_step)
	_ex_runner.sub.connect(_on_extract_sub)
	_ex_runner.finished.connect(_on_hd_video_finished)
	_ex_t0 = Time.get_ticks_msec()
	var err := _ex_runner.start_args(Game.extractor_path(),
		PackedStringArray(["--hd-video", "--game", Game.game_dir, "--esrgan", _upd.pkg_exe("esrgan"), "--out", Game.extracted_dir]),
		Game.extracted_dir.path_join("hd_video.log"))
	if err != "":
		_on_hd_video_finished(false, err)


func _on_hd_video_finished(ok: bool, msg: String) -> void:
	var log_path := _ex_runner.log_path if _ex_runner else ""
	if _ex_runner:
		_ex_runner.queue_free()
		_ex_runner = null
	_ex_mode = ""
	if ok:
		Game.set_setting("video", "hd_video", true)
		_locked = false
		_message("高清过场动画\n\n%d 段过场动画已全部生成，播放时会用高清版。\n可以在「设定」里关掉。" % Game.hd_video_count())
		return
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.add_child(_body_label("没有生成成功：\n" + msg, 15, Color(0.62, 0.16, 0.12)))
	if log_path != "":
		v.add_child(_body_label("详细日志：" + log_path, 13, Color(BROWN, 0.75)))
	v.add_child(_button_row([["重试", _run_hd_video], ["返回", _ask_hd_video]]))
	_open_panel("高清过场动画", v)


## 各步大致耗时 (秒, 2026-11-07 开发机 Apple M 系列从网络盘上的正版目录实测, 共约 44 分钟; 只用来画进度条)
## 顺序同 tools/extractor.py 的 STEPS (按这个顺序累加), 新加步骤要补上; 缺的步骤进度条按步数平分
const EXTRACT_COST := {"ui": 33, "title": 1, "text": 5, "stats": 1, "music": 1, "scene_map": 29, "levels": 1, "scripts": 2, "scenes": 30,
	"models": 1, "preview": 12, "game": 29, "actors": 1420, "effects": 70, "audio": 1, "video": 1040}


func _on_extract_step(k: int, n: int, name: String, desc: String) -> void:
	if _ex_test:
		print("EX STEP %d/%d %s" % [k, n, name])
	_ex_cur = [k, n, name, desc]
	_ex_step.text = "（%d/%d）%s…" % [k, n, desc]
	_ex_bar.max_value = _ex_span(name)[1]
	_ex_bar.value = _ex_span(name)[0]


## 这一步在进度条上的 [起点, 总长, 这一步的长度] (按 EXTRACT_COST 的顺序累加; 没有这一步时按步数平分)
func _ex_span(name: String) -> Array:
	if EXTRACT_COST.has(name):
		var before := 0.0
		var total := 0.0
		for x in EXTRACT_COST:
			if x == name:
				before = total
			total += float(EXTRACT_COST[x])
		return [before, total, float(EXTRACT_COST[name])]
	return [float(_ex_cur[0] - 1), float(_ex_cur[1]), 1.0]


## 步骤内进度 (角色模型按个数、过场动画按字节): 进度条在这一步的范围里走, 文字显示做到第几个 / 百分比和当前文件
func _on_extract_sub(done: int, total: int, label: String) -> void:
	if _ex_cur.is_empty() or total <= 0:
		return
	if _ex_test:
		print("EX PROG %s %d/%d %s" % [_ex_cur[2], done, total, label])
	var sp := _ex_span(_ex_cur[2])
	_ex_bar.max_value = sp[1]
	_ex_bar.value = sp[0] + sp[2] * clampf(float(done) / total, 0.0, 1.0)
	var amount := ("%d / %d" % [done, total]) if total < 100000 else ("%d%%" % int(100.0 * done / total))
	_ex_step.text = "（%d/%d）%s…　%s%s" % [_ex_cur[0], _ex_cur[1], _ex_cur[3], amount, ("　" + label) if label != "" else ""]


func _process(_d: float) -> void:
	if _ex_runner and is_instance_valid(_ex_time):
		var s := (Time.get_ticks_msec() - _ex_t0) / 1000
		_ex_time.text = "已用时 %d:%02d　（可以随时取消，下次接着提取）" % [s / 60, s % 60]


func _cancel_extract() -> void:
	if _ex_runner:
		for c in _ex_runner.finished.get_connections():   # 提取 / 生成高清接的处理函数不同
			_ex_runner.finished.disconnect(c.callable)
		_ex_runner.queue_free()   # _exit_tree 里结束提取程序
		_ex_runner = null
	if _ex_test:
		get_tree().quit(1)
		return
	if _ex_mode == "hd":
		_ex_mode = ""
		_ask_hd()
		return
	if _ex_mode == "hdv":
		_ex_mode = ""
		_ask_hd_video()
		return
	_ask_extract()


func _on_extract_finished(ok: bool, msg: String, dir: String) -> void:
	var log_path := _ex_runner.log_path if _ex_runner else ""
	if _ex_runner:
		_ex_runner.queue_free()
		_ex_runner = null
	if _ex_test:
		print("EX %s %s ready=%s" % ["PASS" if ok and Game.extract_complete(dir) else "FAIL", msg, Game.extract_complete(dir)])
		get_tree().quit(0 if ok else 1)
		return
	if ok:
		_open_panel("提取完成", _body_label("素材已经提取好了，游戏将重新启动。"))
		await get_tree().create_timer(1.5).timeout
		var args := OS.get_cmdline_args()
		if not OS.get_cmdline_user_args().is_empty():
			args += PackedStringArray(["--"]) + OS.get_cmdline_user_args()
		OS.set_restart_on_exit(true, args)   # 重启: 光标、界面动画等启动时读过的素材全部重新加载
		get_tree().quit()
		return
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.add_child(_body_label("提取没有成功：\n" + msg, 15, Color(0.62, 0.16, 0.12)))
	if log_path != "":
		v.add_child(_body_label("详细日志：" + log_path, 13, Color(BROWN, 0.75)))
	v.add_child(_button_row([["重试", func(): _run_extract(Game.game_dir, dir, false)], ["更换游戏目录…", _pick_game_dir], ["离开", func(): _do_action("quit")]]))
	_open_panel("提取素材", v)


func _pick_game_dir() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.title = "选择《轩辕剑外传·苍之涛》安装目录"
	fd.canceled.connect(fd.queue_free)
	fd.dir_selected.connect(func(dir: String):
		fd.queue_free()
		_on_game_dir_selected(dir))
	add_child(fd)
	fd.popup_centered(Vector2i(640, 420))


func _on_game_dir_selected(dir: String) -> void:
	var err := Game.check_game_dir(dir)
	Game.game_dir = dir
	if err != "":
		_ask_game_dir(err)
		return
	Game.set_setting(Game.paths_section(), "game_dir", dir)
	if not Game.data_ready() and Game.extractor_path() != "":
		_ask_extract()
		return
	_locked = false
	_close_panel()
	Game.play_music(TITLE_MUSIC, 2.0)


func _show_settings() -> void:
	_locked = false   # 从「高清素材 / 高清过场动画」(会上锁) 点返回回到这里: 解锁, 否则 Esc / Enter 关不掉设定
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(_label("音乐音量", Game.font_menu, 18, BROWN))
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = Game.get_setting("audio", "music", 0.8)
	sl.custom_minimum_size = Vector2(240, 20)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(func(x): Game.set_setting("audio", "music", x))
	row.add_child(sl)
	v.add_child(row)
	# 对白配音 (同人新增): 装了配音 mod (或本机有配音文件) 才显示; 开关 + 音量
	var nv: int = Game.voice_count()
	if nv > 0:
		var vrow := HBoxContainer.new()
		vrow.add_theme_constant_override("separation", 14)
		var vb := CheckBox.new()
		vb.text = "对白配音（%d 句）" % nv
		vb.add_theme_font_override("font", Game.font_menu)
		vb.add_theme_font_size_override("font_size", 18)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			vb.add_theme_color_override(c, BROWN)
		vb.button_pressed = Game.get_setting("audio", "voice_on", true)
		vb.toggled.connect(func(on): Game.set_setting("audio", "voice_on", on))
		vrow.add_child(vb)
		var vs := HSlider.new()
		vs.min_value = 0.0
		vs.max_value = 1.0
		vs.step = 0.05
		vs.value = Game.get_setting("audio", "voice_vol", 1.0)
		vs.custom_minimum_size = Vector2(160, 20)
		vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		vs.value_changed.connect(func(x): Game.set_setting("audio", "voice_vol", x))
		vrow.add_child(vs)
		v.add_child(vrow)
	var fs := CheckBox.new()
	fs.text = "全屏显示"
	fs.add_theme_font_override("font", Game.font_menu)
	fs.add_theme_font_size_override("font_size", 18)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		fs.add_theme_color_override(c, BROWN)
	fs.button_pressed = Game.get_setting("video", "fullscreen", false)
	fs.toggled.connect(func(on): Game.set_setting("video", "fullscreen", on))
	# 宽屏 (同人新增, 改编自 PR #1 yhmjh333): 3D 画面铺满窗口, 界面仍按 800×600 居中; 窗口不是 4:3 (全屏 / 拖窗口) 时才看得出
	_fs_check = fs
	if not Game.fullscreen_changed.is_connected(_on_fullscreen_changed):
		Game.fullscreen_changed.connect(_on_fullscreen_changed)
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 24)
	frow.add_child(fs)
	var wb := CheckBox.new()
	wb.text = "宽屏"
	_brown_check(wb)
	wb.button_pressed = Game.get_setting("video", "wide", false)
	wb.toggled.connect( func(on):
		Game.set_setting("video", "wide", on)
		Game.apply_wide())
	frow.add_child(wb)
	v.add_child(frow)
	# 高清画质: 只有一种高清包时标出是 2K 还是 4K; 2K / 4K 包都在时后面跟二选一
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 14)
	var hdb := CheckBox.new()
	if Game.hd_dirs.is_empty() and not Game.packs_loaded:
		hdb.text = "高清素材（Real-ESRGAN 放大，需先 make hd）"
	else:
		hdb.text = "高清画质" if Game.hd_dirs.size() > 1 else "高清画质（%dK）" % Game.hd_scale
	_brown_check(hdb)
	hdb.button_pressed = Game.hd
	hdb.disabled = Game.hd_dirs.is_empty()
	hrow.add_child(hdb)
	var res := {}   # 倍数 → 2K / 4K 选项
	if Game.hd_dirs.size() > 1:
		var grp := ButtonGroup.new()
		for k in [2, 4]:
			var r := CheckBox.new()
			r.text = "%dK" % k
			r.button_group = grp
			_brown_check(r)
			r.button_pressed = Game.hd_scale == k
			r.disabled = not Game.hd
			r.toggled.connect(func(on):
				if on:
					Game.set_hd(Game.hd, k)
					Game.set_setting("video", "hd_res", k))
			hrow.add_child(r)
			res[k] = r
	hdb.toggled.connect(func(on):
		Game.set_hd(on, Game.hd_scale)
		for r in res.values():
			r.disabled = not on
		Game.set_setting("video", "hd", on))
	v.add_child(hrow)
	if _hd_can_generate():   # 本机提取版: 玩家自己用 Real-ESRGAN 生成 2K / 4K
		if Game.hd_dirs.is_empty():
			hdb.text = "高清画质（还没有生成）"
		var gb := _button_row([["生成高清素材（2K / 4K）…", _ask_hd]])
		gb.alignment = BoxContainer.ALIGNMENT_BEGIN
		v.add_child(gb)
	if _hd_video_can_generate():   # 过场动画单独生成 (很慢), 有了就能单独开关
		var vrow := HBoxContainer.new()
		vrow.add_theme_constant_override("separation", 14)
		var vn := Game.hd_video_count()
		var hvb := CheckBox.new()
		hvb.text = "高清过场动画（已生成 %d / %d）" % [vn, _hd_video_total()]
		_brown_check(hvb)
		hvb.disabled = vn == 0
		hvb.button_pressed = vn > 0 and bool(Game.get_setting("video", "hd_video", true))
		hvb.toggled.connect(func(on): Game.set_setting("video", "hd_video", on))
		vrow.add_child(hvb)
		var vb := _button_row([["生成…", _ask_hd_video]])
		vrow.add_child(vb)
		v.add_child(vrow)
	var enb := CheckBox.new()
	enb.text = "画面增强（技能光效泛光、调色、暗角；关闭 = 原版画面）"
	enb.add_theme_font_override("font", Game.font_menu)
	enb.add_theme_font_size_override("font_size", 18)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		enb.add_theme_color_override(c, BROWN)
	enb.button_pressed = bool(Game.get_setting("video", "enhance", false))
	enb.toggled.connect(func(on): Game.set_setting("video", "enhance", on))
	v.add_child(enb)
	# 跳过已看过的战斗 CG (同人新增): 只跳 AtkRunner 的 video 步骤 (整段 CG 影片), 人物出招动作照常播
	var skb := CheckBox.new()
	skb.text = "跳过已看过的战斗CG（首次仍完整播放）"
	_brown_check(skb)
	skb.button_pressed = bool(Game.get_setting("battle", "skip_seen_cg", false))
	skb.toggled.connect(func(on): Game.set_setting("battle", "skip_seen_cg", on))
	v.add_child(skb)
	v.add_child(HSeparator.new())
	var note := _label(Game.DISCLAIMER, Game.font_body, 12, Color(BROWN, 0.85))
	note.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	note.custom_minimum_size = Vector2(400, 0)
	note.add_theme_constant_override("line_spacing", 4)
	v.add_child(note)
	_open_panel("設　定", v)


# ---------------- 工具 ----------------

func _brown_check(b: CheckBox) -> void:
	b.add_theme_font_override("font", Game.font_menu)
	b.add_theme_font_size_override("font_size", 18)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(c, BROWN if c != "font_disabled_color" else Color(BROWN, 0.45))


func _label(text: String, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _fade_to(a: float, t: float) -> void:
	create_tween().tween_property(_fade, "color:a", a, t)


func _debug_click(kv: PackedStringArray) -> void:
	await get_tree().create_timer(float(kv[0])).timeout
	var p := Vector2(float(kv[1]), float(kv[2]))
	# 界面坐标 → 窗口坐标 (canvas_items 拉伸)
	var wp: Vector2 = get_viewport().get_final_transform() * p
	Input.warp_mouse(wp)
	var mm := InputEventMouseMotion.new()
	mm.position = wp
	mm.set_meta("syn", true)   # 测试注入 (--park-mouse 时 Game 只认带这个标记的移动)
	Input.parse_input_event(mm)
	await get_tree().process_frame
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.double_click = kv.size() > 3 and kv[3] == "dbl" and pressed
		e.position = wp
		Input.parse_input_event(e)
		if not is_inside_tree():
			return   # 点击已经切走了场景 (例: 双击读档)
		await get_tree().process_frame
	print("TITLE_CLICK %s" % str(p))


func _debug_args() -> void:
	var shot := ""
	var delay := 3.0
	var select := -1
	var press := false
	for a in OS.get_cmdline_user_args():
		if a == "--open-settings":
			_show_settings.call_deferred()
		elif a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--shot-delay="):
			delay = float(a.substr(13))
		elif a.begins_with("--shot-select="):
			select = int(a.substr(14))
		elif a == "--shot-press":
			press = true
		elif a.begins_with("--title-click="):   # 调试: --title-click=秒:x:y[:dbl] 在界面坐标 (800×600) 注入一次真实鼠标点击 (经过 GUI)
			_debug_click.call_deferred(a.substr(14).split(":"))
	if shot == "":
		return
	if select >= 0:
		_sel = select
		_refresh()
	if press:
		await get_tree().create_timer(1.5).timeout
		_choose()
	await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot)
	get_tree().quit()


func _open_workshop_debug() -> void:
	var ws := WorkshopScreen.new()
	add_child(ws)
	for a in OS.get_cmdline_user_args():   # --ws-keys=down,enter,shift+up,delete: 依次模拟按键 (每个间隔 0.4 秒)
		if a.begins_with("--ws-keys="):
			await get_tree().create_timer(1.0).timeout
			for k in a.substr(10).split(","):
				if k == "wait":   # 等 1.5 秒 (网络请求 / 下载)
					await get_tree().create_timer(1.5).timeout
					continue
				var ev := InputEventKey.new()
				ev.pressed = true
				ev.shift_pressed = k.begins_with("shift+")
				ev.keycode = OS.find_keycode_from_string(k.trim_prefix("shift+").capitalize())
				Input.parse_input_event(ev)
				await get_tree().create_timer(0.4).timeout
