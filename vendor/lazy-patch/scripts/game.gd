extends Node
## 全局: 素材路径、字体、音乐、设置。
## 项目本身不包含任何原版素材: 运行时从玩家本机的游戏目录 / 提取目录读取。

const DISCLAIMER := "本作为非官方、非商业同人作品，与大宇资讯、软星科技无关。\n《轩辕剑外传·苍之涛》全部角色、美术、音乐、剧情等素材之版权，均归大宇资讯股份有限公司所有。\n运行本作需自备正版游戏。"

## 原版全局标志 [0x9f2e90] (0x4658cb 设置, 只被选项按钮输入 0x465656 读): 0 = 取消键等于选第一项。
## 程序启动时为 0, 不存档; 只有 11 个界面会改它 (商店、存档覆盖、物品提示、离开游戏、封印之蛋、地图入口), 战斗 / 换图 / 读档都不重置
var cancel_lock := 0
## 「已取消」标记 [0xa84cf4]: 取消键在标志为 0 时置位; 下一个用 0x46559d 读回答的提示 (商店主提示、存档覆盖、离开游戏…) 会把回答当成 −1 并清掉它
var cancel_residual := false

## 键盘模式 [0xafdc4c] (黑龙 [0xb3dd34], 逻辑相同): 选项按钮输入 0x465656 (黑龙 0x48d380) 只在它为 0 时才看鼠标
##   (悬停选中、左键在按钮里确认、右键取消都跳过)。程序启动时为 0, 不存档。
##   置 1: 选项里按方向键 (0x465725 等)、键盘确认 / 取消选项 (0x465846 / 0x465896, 不是鼠标确认 / 右键时);
##         有对话框时按确认键 (0x464ace) / 取消键 (0x464b47) 翻页 (Dialog._input)。别的画面 (战斗指令环、菜单) 也会置, 还没接
##   清 0: 鼠标位置和上一帧快照不同 (对话框 0x464a05、战斗 0x44d1f2、地图 0x47a547 都每帧比) → 这里收到鼠标移动就清;
##         战斗里另外: 按住左 / 右键就清 (0x44d227, 战斗每帧 0x44cc2b → 0x44d1d1, 在选项输入之后跑) → Battle._process
var kb_mode := false
var _park_mouse := OS.get_cmdline_user_args().has("--park-mouse")   # 自动测试: 鼠标只认脚本注入的事件 (见 _input)

## 0x46559d 的读法: 有「已取消」标记时回答当成 −1 (取消), 并清掉标记
func take_answer(k: int) -> int:
	if cancel_residual:
		cancel_residual = false
		return -1
	return k

var boot_event := 0         # 标题画面指定: 进地图场景后先跑这个事件 (黑龙「動畫欣賞」事件 10)
var profile := {}         # 当前这部游戏 (GameProfiles.LIST 里的一项); 启动选择画面还没选时为空
var game_dir := ""        # 原版安装目录 (Music/ 等)
var extracted_dir := ""   # tools/ 提取结果 (scenes/ models/ textures/ ...)
var hd_dir := ""          # 高清素材 (tools/hd_assets.py, Real-ESRGAN ×2 / 4K ×4), 只含图片; GLB 的贴图在 tex/ (hd_textures.gd 换图); 默认为 <extracted_dir>_hd
var hd := false           # 是否使用高清素材: 命令行 --hd / --sd 优先, 否则取设置 video/hd
var hd_scale := 2        # 高清素材的放大倍数: 2K 为 2, 4K (tools/hd_assets.py --base) 为 4
var hd_dirs := {}         # 能用的高清素材 {2: 2K 目录, 4: 4K 目录}; 两个都有时设定里二选一 (video/hd_res)
var settings := ConfigFile.new()
## 已看过的战斗 CG 影片 (文件名): 设定「跳过已看过的战斗CG」用。存在 settings.cfg 的 battle/seen_cg (逗号分隔)
var _seen_cg := {}
var skill_viewer := false   # 技能观看器 (skill_preview 场景进入): field 按 VIEWER_ARGS 直接开战
var demo := OS.get_cmdline_user_args().has("--demo")   # 自动演示 (录视频): 标题自动开始, 对白读完自动翻页

const SETTINGS_PATH := "user://settings.cfg"   # 便携模式 (orig/ + userdata/) 见 Portable 类; 存档/认识度的便携路径不依赖本脚本, 第三方补丁替换 game.gdc 也不受影响

var font_title: SystemFont
var font_menu: SystemFont
var font_body: SystemFont
var cursor: GameCursor       # 原版鼠标光标 (scripts/game_cursor.gd), 各画面每帧 cursor.set_state(ACT, QQ)

var _music: AudioStreamPlayer
var _music_tween: Tween


var _hd_tex_ext: GLTFDocumentExtension


func _ready() -> void:
	var cli := OS.get_cmdline_user_args()
	if (cli.has("--bg") or cli.has("--mute")) and not cli.has("--sound"):   # 后台测试默认静音 (主总线静音, 播放逻辑照常); 要听声音加 --sound
		AudioServer.set_bus_mute(0, true)
	_load_patchver()   # [懒人补丁] 补丁器把实际版本写进 res://_cztver.txt, 覆盖下面烘进 pck 的版本号
	for a in OS.get_cmdline_user_args():   # 调试: --seed=N 固定随机种子 (录开发视频时重现同一场战斗)
		if a.begins_with("--seed="):
			seed(int(a.substr(7)))
	_amd_to_d3d12()   # 要重启时这一帧末尾退出; 下面照常初始化, 免得同一帧里标题画面取不到字体等报错
	var pid := _startup_profile()
	if pid != "":
		_set_profile(pid)
		_load_paths()
	# 否则等启动选择画面 (scenes/launcher.tscn) 选好再 use_profile: 两部游戏的素材包都挂在 res://extracted, 只能加载一部
	_hd_tex_ext = preload("res://scripts/hd_textures.gd").new()
	GLTFDocument.register_gltf_document_extension(_hd_tex_ext)
	settings.load(SETTINGS_PATH)
	_load_seen_cg()
	for a in OS.get_cmdline_user_args():
		if a == "--no-auto-quality":
			_q_off = true
		elif a.begins_with("--fake-slow="):
			_q_slow_ms = int(a.substr(12))
	font_title = _sys_font(["Xingkai SC", "STXingkai", "Kaiti SC", "STKaiti", "Songti SC"])
	font_menu = _sys_font(["Kaiti SC", "STKaiti", "KaiTi", "BiauKai", "Songti SC"])
	# 注意: Godot 在 macOS 上会把「PingFang SC」解析成 PingFang HK (缺「远」等简体字, 回退也不生效), 所以冬青黑体排在前面
	font_body = _sys_font(["Hiragino Sans GB", "PingFang SC", "Source Han Sans SC", "Noto Sans CJK SC", "Microsoft YaHei", "Songti SC"])
	_music = AudioStreamPlayer.new()
	AudioServer.add_bus()   # 音乐单独一条总线: 播对白配音时压低 (duck), 不影响音乐自己的淡入淡出
	AudioServer.set_bus_name(AudioServer.bus_count - 1, "Music")
	AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	_music.bus = "Music"
	add_child(_music)
	apply_settings()
	cursor = GameCursor.new()
	add_child.call_deferred(cursor)
	_ui_fit_timer = Timer.new()   # 宽屏: 新开的界面层要居中 (各界面自己建 CanvasLayer, 统一在这里扫)
	_ui_fit_timer.wait_time = 0.15
	_ui_fit_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_ui_fit_timer.timeout.connect(_refit_ui)
	add_child(_ui_fit_timer)
	get_tree().root.size_changed.connect(_refit_ui)
	get_tree().node_added.connect(_on_node_added)
	_apply_wide()


## AMD 显卡在 Windows 的 Vulkan 下, 画面增强的影子层会把地面画成大片黑 (用户反馈令狐国东城, 软影子颗粒边);
## 同一台机器 --rendering-driver d3d12 正常 → 驱动问题。只对 AMD 自动改用 D3D12:
## 在 exe 旁写 override.cfg (rendering_device/driver.windows = d3d12, 以后启动直接用), 并立刻带 --rendering-driver d3d12 重启一次。
## 只试一次 (设定 render/amd_d3d12_tried): D3D12 起不来时 Godot 会退回 Vulkan, 不能每次都重启。
## 命令行自己给了 --rendering-driver 时不管 (想强制 Vulkan: czt.exe --rendering-driver vulkan)
func _amd_to_d3d12() -> bool:
	if OS.get_name() != "Windows" or OS.has_feature("editor"):
		return false
	if RenderingServer.get_current_rendering_driver_name() != "vulkan" or OS.get_cmdline_args().has("--rendering-driver"):
		return false
	var v := RenderingServer.get_video_adapter_vendor().to_lower()
	if not (v.contains("amd") or v.contains("advanced micro") or v.begins_with("ati")):
		return false
	var st := ConfigFile.new()
	st.load(SETTINGS_PATH)
	if st.get_value("render", "amd_d3d12_tried", false):
		return false
	var oc := OS.get_executable_path().get_base_dir().path_join("override.cfg")
	var cf := ConfigFile.new()
	cf.load(oc)
	cf.set_value("rendering", "rendering_device/driver.windows", "d3d12")
	var err := cf.save(oc)
	if err == OK:   # 写不进 (exe 目录只读) 就不记「试过」: 以后每次启动都带参数重启一次 (重启的那个带了 --rendering-driver, 不会循环)
		st.set_value("render", "amd_d3d12_tried", true)
		st.save(SETTINGS_PATH)
	print("AMD 显卡 (%s): 改用 D3D12, override.cfg 写入%s" % [RenderingServer.get_video_adapter_vendor(), "成功" if err == OK else "失败 %d" % err])
	var args := PackedStringArray(["--rendering-driver", "d3d12"])
	args.append_array(OS.get_cmdline_args())
	if OS.create_process(OS.get_executable_path(), args) <= 0:
		return false   # 重启失败: 这次照常用 Vulkan, 下次启动读 override.cfg
	get_tree().quit.call_deferred()
	return true


## 原版按格子排字: 半角字 (数字、字母) 占字号一半宽。原版字体的数字本来就窄, 我们的系统字体数字更宽, 加上描边相邻数字会贴在一起
## (用户反馈「数字都快叠一起了」)。半角字的字号最多缩到 90% (再小就看不清), 另外每个半角格加宽 HALF_GAP 像素
const HALF_GAP := 1.0
var _half_fs := {}


func half_size(size: int, outline := 2) -> int:
	var key := size * 16 + outline
	if not _half_fs.has(key):
		var cell := size * 0.5 + HALF_GAP - 1.0
		var fs := size
		while fs > roundi(size * 0.9):
			var w := 0.0
			for d in "0123456789":
				w = maxf(w, font_body.get_string_size(d, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
			if w + outline <= cell:
				break
			fs -= 1
		_half_fs[key] = fs
	return _half_fs[key]


## 3D 画面 (SubViewport) 的渲染尺寸 = 界面区域在窗口里实际占的像素。
## 不能直接用窗口尺寸: 全屏时窗口是 16:9 / 16:10, 界面按 4:3 留黑边, 用窗口比例渲染再塞进 4:3 会把画面横向压扁
func view_px() -> Vector2i:
	var win := Vector2(get_tree().root.size)
	var vr := get_tree().root.get_visible_rect().size
	var s := minf(win.x / vr.x, win.y / vr.y)
	return Vector2i(maxi(int(vr.x * s), 1), maxi(int(vr.y * s), 1))


## ---------------- 宽屏 (同人新增, 设定里的开关; 默认关 = 原版 4:3) ----------------
## 改编自 PR #1 (yhmjh333): 3D 画面扩展视野铺满窗口, 2D 界面保持 800×600 居中, 界面层里铺满的色块 / 遮罩补满两侧;
## 关掉时视口固定 800×600, 下面这些换算都是恒等, 画面和以前完全一样
var _ui_fit_timer: Timer = null
var _wide_on := false


func wide() -> bool:
	return _wide_on


func ui_vp() -> Vector2:
	return get_tree().root.get_visible_rect().size


## 这部游戏的界面坐标系 (原版分辨率): 苍之涛 800×600, 黑龙 640×480 (SWD4.exe 全部界面坐标按 640×480)
func ui_w() -> float:
	return float(profile.get("screen", [800, 600])[0])


func ui_h() -> float:
	return float(profile.get("screen", [800, 600])[1])


func ui_size() -> Vector2:
	return Vector2(ui_w(), ui_h())


func ui_dx() -> float:
	return maxf(0.0, (ui_vp().x - ui_w()) * 0.5)


func ui_dy() -> float:
	return maxf(0.0, (ui_vp().y - ui_h()) * 0.5)


## 整个可视区 (界面坐标): 宽屏时比 800×600 往两侧多出 dx; 全屏遮罩 / 黑底用
func ui_full() -> Rect2:
	return Rect2(-ui_dx(), -ui_dy(), ui_vp().x, ui_vp().y)


## 宽屏: 800×600 的底图两侧用原图边缘镜像补满 (接缝处像素一致); 4:3 时什么都不画
func draw_wide_sides(ci: CanvasItem, t: Texture2D) -> void:
	var r := ui_dx()
	if t == null or r < 0.5:
		return
	var W := ui_w()
	var H := ui_h()
	var w := minf(r, W)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1, 1))
	ci.draw_texture_rect_region(t, Rect2(0, 0, w, H), Rect2(0, 0, w, H))
	ci.draw_set_transform(Vector2(W + w, 0), 0.0, Vector2(-1, 1))
	ci.draw_texture_rect_region(t, Rect2(0, 0, w, H), Rect2(W - w, 0, w, H))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 宽屏: 横条 (顶 / 底木纹条) 横向拉伸到整屏宽; 4:3 原样画在 (0, y)
func draw_wide_bar(ci: CanvasItem, t: Texture2D, y: float) -> void:
	if t == null:
		return
	if ui_dx() > 0.5:
		ci.draw_texture_rect(t, Rect2(-ui_dx(), y, ui_vp().x, t.get_size().y), false)
	else:
		ci.draw_texture(t, Vector2(0, y))


## 视口坐标 → 界面坐标 (800×600)
func ui_point(vp_pos: Vector2) -> Vector2:
	return vp_pos - Vector2(ui_dx(), ui_dy())


## 界面坐标 → 视口坐标
func ui_warp(p: Vector2) -> Vector2:
	return p + Vector2(ui_dx(), ui_dy())


func _apply_wide() -> void:
	var on: bool = bool(settings.get_value("video", "wide", false)) or OS.get_cmdline_user_args().has("--wide")   # --wide: 测试用, 不写设置
	var was := _wide_on
	_wide_on = on
	var root := get_tree().root
	var asp := Window.CONTENT_SCALE_ASPECT_EXPAND if on else Window.CONTENT_SCALE_ASPECT_KEEP
	if root.content_scale_aspect != asp:
		root.content_scale_aspect = asp
	if _ui_fit_timer:
		if on and _ui_fit_timer.is_stopped():
			_ui_fit_timer.start()
		elif not on:
			_ui_fit_timer.stop()
	if on or was:
		_refit_ui.call_deferred()   # 关掉时也扫一遍, 把居中偏移复原成 0


## 新开的界面层 / 色块马上居中 (不等定时器, 免得第一帧落在左边)
var _refit_queued := false


func _on_node_added(n: Node) -> void:
	if _wide_on and not _refit_queued and (n is CanvasLayer or n is ColorRect):
		_refit_queued = true
		_refit_ui.call_deferred()


func _refit_ui() -> void:
	_refit_queued = false
	_fit_walk(get_tree().root, ui_dx(), ui_dy())


func _fit_walk(n: Node, dx: float, dy: float) -> void:
	for c in n.get_children():
		if c is CanvasLayer:
			_fit_layer(c as CanvasLayer, dx, dy)
		_fit_walk(c, dx, dy)


func _fit_layer(l: CanvasLayer, dx: float, dy: float) -> void:
	if l.has_meta("no_ui_fit"):
		return
	for g in l.get_children():
		if g is VideoStreamPlayer:
			return   # 过场视频层: 视频自己按屏幕铺 (fit_video)
		var t0 := g as TextureRect
		if t0 and t0.texture is ViewportTexture and not t0.has_meta("ui_fit_inner"):
			if l.offset != Vector2.ZERO:
				l.offset = Vector2.ZERO   # 3D 画面层: 扩展视野铺满, 不偏移
			return
	if absf(l.offset.x - dx) > 0.01 or absf(l.offset.y - dy) > 0.01:
		l.offset = Vector2(dx, dy)
	for g in l.get_children():
		var r := g as ColorRect
		if r == null:
			continue
		# 铺满的色块 / 遮罩 (锚点全屏, 或 800×600 的固定块): 往两侧补满
		if r.anchor_left <= 0.001 and r.anchor_right >= 0.999:
			if absf(r.offset_left + dx) > 0.01 or absf(r.offset_top + dy) > 0.01:
				r.offset_left = -dx
				r.offset_right = dx
				r.offset_top = -dy
				r.offset_bottom = dy
		elif r.anchor_right - r.anchor_left < 0.001 and r.has_meta("ui_w") or (absf(r.size.x - ui_w()) < 0.5 and absf(r.size.y - ui_h()) < 0.5 and absf(r.position.x) < 0.5):
			if not r.has_meta("ui_w"):
				r.set_meta("ui_w", true)
			var nx := -dx
			var nw := ui_w() + dx * 2.0
			if absf(r.position.x - nx) > 0.01 or absf(r.size.x - nw) > 0.01:
				r.position.x = nx
				r.size.x = nw


func _sys_font(names: Array) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.allow_system_fallback = true   # 缺字 (如繁体字) 时回退到系统字体, 不显示方框
	return f


## ---------------- 几部游戏 (启动时选择) ----------------

## 启动时直接定下来的游戏; 返回 "" = 要显示选择画面 (从正常入口启动、能选的游戏不止一部、命令行没指定)
func _startup_profile() -> String:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--game="):   # 调试 / 测试: 指定游戏, 不显示选择画面
			return a.substr(7) if not GameProfiles.find(a.substr(7)).is_empty() else GameProfiles.DEFAULT
	var direct := false   # 命令行直接开某个场景 (测试 / 工具): 不经过选择画面
	for a in OS.get_cmdline_args():
		if a.ends_with(".tscn") and not a.ends_with("splash.tscn"):
			direct = true
		elif a in ["-s", "--script"]:   # -s 跑测试 / 工具脚本 (SceneTree 脚本, 也不经过选择画面)
			direct = true
	if direct:   # 测试 / 工具直接开场景: 没写 --game 就是苍之涛, 不跟着「上次选的游戏」(黑龙开放后, 上次选黑龙会让苍之涛的测试跑进黑龙)
		return GameProfiles.DEFAULT
	if GameProfiles.selectable().size() > 1:
		return ""
	var last := str(_user_cfg().get_value("launcher", "last_game", GameProfiles.DEFAULT))
	var p := GameProfiles.find(last)
	return last if not p.is_empty() and (bool(p.ready) or args.has("--wip-games")) else GameProfiles.DEFAULT


func _user_cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(SETTINGS_PATH)
	return c


func _set_profile(id: String) -> void:
	profile = GameProfiles.find(id)
	if profile.is_empty():
		profile = GameProfiles.find(GameProfiles.DEFAULT)
	var sz := Vector2i(int(ui_w()), int(ui_h()))
	if get_tree().root.content_scale_size != sz:
		get_tree().root.content_scale_size = sz   # 界面坐标系 = 原版分辨率 (黑龙 640×480); 3D 画面按窗口像素渲染, 不受影响


## 选择画面选好游戏: 定下当前游戏、读路径和素材包、重载工坊 mod, 记住这次的选择; 返回该游戏的标题场景
func use_profile(id: String) -> String:
	if profile.is_empty():
		_set_profile(id)
		_load_paths()
		Mods.reload()
		if cursor:   # 原版光标的动作表在素材里, 选好游戏才读得到: 重建
			cursor.queue_free()
			cursor = GameCursor.new()
			add_child(cursor)
	set_setting("launcher", "last_game", str(profile.id))
	return str(profile.title_scene)


## 启动声明之后去哪: 已经定了游戏 → 它的标题; 还没定 → 选择画面
func after_splash() -> String:
	return str(profile.title_scene) if not profile.is_empty() else "res://scenes/launcher.tscn"


## 这部游戏自己的用户文件 (存档 / 工坊 / 认识度 ...): 苍之涛在 user:// 根下 (沿用老路径), 别的游戏在 user://<id>/
func user_path(rel: String) -> String:
	var sub := str(profile.get("user_sub", ""))
	return "user://" + (sub + "/" if sub != "" else "") + rel


## 当前游戏有没有打开某个系统 (GameProfiles features)
func has_feature(f: String) -> bool:
	return f in profile.get("features", [])


## 设置里记原版目录 / 提取目录的节 (苍之涛 [paths])
func paths_section() -> String:
	return str(profile.get("paths_section", "paths"))


func _load_paths() -> void:
	# 优先级: user://settings.cfg > 项目目录下的 local_paths.cfg (本机开发用, 不分发)
	var cfg := ConfigFile.new()
	var sec := paths_section()
	if cfg.load("res://local_paths.cfg") == OK:
		game_dir = cfg.get_value(sec, "game_dir", "")
		extracted_dir = cfg.get_value(sec, "extracted_dir", "")
	var user := ConfigFile.new()
	if user.load(SETTINGS_PATH) == OK:
		game_dir = user.get_value(sec, "game_dir", game_dir)
		extracted_dir = user.get_value(sec, "extracted_dir", extracted_dir)
	hd = user.get_value("video", "hd", false) if user.has_section("video") else false
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--extracted="):   # 调试: 用另一份提取结果 (例 本机提取程序的输出), 不改设置
			extracted_dir = a.substr(12)
	_load_packs(args)
	if not packs_loaded and extracted_dir == "":   # 发行版 (本机提取): 设置文件丢了也认已提取好的 (只检查, 不建目录)
		for d in [OS.get_executable_path().get_base_dir().path_join(extract_name()), OS.get_user_data_dir().path_join(extract_name())]:
			if extract_complete(d):
				extracted_dir = d
				break
	if not packs_loaded and not hd_from_pack:
		_local_hd_cfg = cfg.get_value(sec, "hd_dir", "")
		scan_local_hd()
	if (packs_loaded or hd_from_pack) and not hd_dirs.is_empty() and not user.has_section_key("video", "hd"):
		hd = true   # 发行版默认带 2K 包 (用户要求): 玩家没在设定里改过就用高清
	_pick_hd_dir(4 if args.has("--4k") else 2 if args.has("--2k") else int(user.get_value("video", "hd_res", 4)))   # 默认 4K: 玩家放了 4K 包就是想用它
	if args.has("--hd"):
		hd = true
	elif args.has("--sd"):
		hd = false
	if hd and hd_dirs.is_empty():
		push_warning("没有高清素材 (先运行 make hd)")
		hd = false


var _local_hd_cfg := ""   # local_paths.cfg 的 hd_dir (开发机)
const HD_VERSION := 3      # 同 tools/extractor.py 的 HD_VERSION: 本机生成的高清目录版本不同就不用


## 磁盘上的高清目录: 开发机 make hd / make hd4, 发行版玩家本机生成 (提取程序 --hd, 见 title.gd 生成高清素材)
##   <extracted_dir>_hd = 2K, <extracted_dir>_4k = 4K; 提取程序生成的目录 (有 .steps) 要做完 (.steps/complete) 且版本对才算
func scan_local_hd() -> void:
	var base := extracted_dir.rstrip("/\\")
	var dirs := {2: _local_hd_cfg if _local_hd_cfg != "" else base + "_hd", 4: base + "_4k"}
	for k in dirs:
		var d: String = dirs[k]
		if not DirAccess.dir_exists_absolute(d):
			continue
		if DirAccess.dir_exists_absolute(d.path_join(".steps")) and (not FileAccess.file_exists(d.path_join(".steps/complete"))
				or FileAccess.get_file_as_string(d.path_join(".steps/hdversion")).strip_edges() != str(HD_VERSION)):
			continue   # 没做完, 或旧规则生成的 (可能有全黑贴图, 要重新生成)
		hd_dirs[k] = d


## 选 2K / 4K; 要的那种没有就用另一种
func _pick_hd_dir(scale: int) -> void:
	if hd_dirs.is_empty():
		hd_dir = ""
		return
	hd_scale = scale if hd_dirs.has(scale) else int(hd_dirs.keys()[0])
	hd_dir = hd_dirs[hd_scale]


## 设定里切换 标清 / 2K / 4K, 不用重启: 已缓存的模型和特效贴图是旧清晰度, 清掉重读
func set_hd(on: bool, scale: int) -> void:
	hd = on and not hd_dirs.is_empty()
	_pick_hd_dir(scale)
	clear_glb_cache()
	Fx.clear_cache()


## 发行版: 素材预先打成 .pck 随游戏分发 (tools/pack_plan.py + make packs), 放在程序旁边的 packs/ 目录:
##   common.pck + ch01…ch10.pck (标清, res://extracted/…); 可选 hd2.pck (2K, res://extracted_hd/…) / hd4.pck (4K, res://extracted_4k/…), 都在时设定里二选一
##   高清包只有图片 / 视频和模型贴图 (tex/ + *.tex.json), 不含网格, 必须和标清包一起用
## 有 common.pck 就全部加载 (高清包也加载, 用不用由设置「高清」决定, 切换不用重启), 素材路径改指向包里
## 调试: --packs=目录 指定包目录 (开发机上测发行版)
var packs_loaded := false
var hd_from_pack := false   # 高清来自发行包 (标清包版或本机提取版): 玩家没改过设置时默认开高清


func _load_packs(args: PackedStringArray) -> void:
	var dir := OS.get_executable_path().get_base_dir().path_join(str(profile.get("packs_sub", "packs")))
	for a in args:
		if a.begins_with("--packs="):
			dir = a.substr(8)
	if not FileAccess.file_exists(dir.path_join("common.pck")):
		# 本机提取版: 没有标清包, 但可以单独放高清包 (只有图片 / 贴图, 按相对路径对上磁盘上的提取目录)
		for k in [2, 4]:
			var f := dir.path_join("hd%d.pck" % k)
			if FileAccess.file_exists(f) and ProjectSettings.load_resource_pack(f, true):
				hd_dirs[k] = "res://extracted_hd" if k == 2 else "res://extracted_4k"
				hd_from_pack = true
		return
	var names := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.get_extension() == "pck")
	names.sort()
	names.erase("common.pck")
	names.push_front("common.pck")   # 公共包先加载
	var has := {"hd2": false, "hd4": false}
	for f in names:
		if not ProjectSettings.load_resource_pack(dir.path_join(f), true):
			push_warning("素材包加载失败: " + f)
			continue
		for k in has:
			if f.get_basename() == k:
				has[k] = true
	packs_loaded = true
	hd_from_pack = has.hd2 or has.hd4
	extracted_dir = "res://extracted"
	if has.hd2:
		hd_dirs[2] = "res://extracted_hd"
	if has.hd4:
		hd_dirs[4] = "res://extracted_4k"


## 验证正版: 只看原版安装目录里的资源文件夹在不在 (用户要求不比对文件内容, 各版本都能过)
const ORIGINAL_DIRS := ["ACT", "MAP", "Model", "Music", "sound", "Tex", "VIDEO"]


## 检查原版游戏目录; 通过返回 "", 否则返回给玩家看的原因
func check_game_dir(dir: String) -> String:
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		return "还没有选择游戏目录。"
	if profile.has("original_exe"):   # 别的游戏 (黑龙): 程序文件 + 资源文件夹都要在 (不分大小写, 黑龙原版是 Act / Map / Video); 苍之涛走下面原来的检查
		return _check_dir_by_profile(dir)
	var miss := ORIGINAL_DIRS.filter(func(d): return not DirAccess.dir_exists_absolute(dir.path_join(d)))
	if not miss.is_empty():
		return "这个目录里缺少 %s 文件夹，请选择《轩辕剑外传·苍之涛》的安装目录。" % "、".join(miss)
	return ""


## GameProfiles 的 original_exe / original_dirs 检查原版目录 (名字不分大小写); 通过返回 ""
func _check_dir_by_profile(dir: String) -> String:
	var names := {}
	for n in DirAccess.get_files_at(dir) + DirAccess.get_directories_at(dir):
		names[n.to_lower()] = true
	var miss := []
	if not names.has(str(profile.original_exe).to_lower()):
		miss.append(str(profile.original_exe))
	for d in profile.get("original_dirs", []):
		if not names.has(str(d).to_lower()):
			miss.append(str(d))
	if not miss.is_empty():
		return "这个目录里缺少 %s，请选择《%s》的安装目录。" % ["、".join(miss), str(profile.name)]
	return ""


func data_ready() -> bool:
	if extracted_dir != "" and DirAccess.dir_exists_absolute(extracted_dir.path_join(".steps")):
		return extract_complete(extracted_dir)   # 提取程序建的目录: 要全部完成且版本对
	return DirAccess.dir_exists_absolute(extracted_dir.path_join("ui/all_sys")) \
		and (DirAccess.dir_exists_absolute(extracted_dir.path_join("audio/Music")) or DirAccess.dir_exists_absolute(game_dir.path_join("Music")))


## 游戏版本 (自动更新比较 BUILD; tools/release.py 从这里读): 每次发布 BUILD 加 1, VERSION 是给人看的
const BUILD_BAKED: = 40
const VERSION_BAKED: = "0.1.38"
var BUILD: = BUILD_BAKED
var VERSION: = VERSION_BAKED


## [懒人补丁] 补丁器写入的 res://_cztver.txt ("版本|构建号") 覆盖烘进 pck 的版本, 自动更新靠它比较 BUILD
func _load_patchver() -> void :
	if not FileAccess.file_exists("res://_cztver.txt"):
		return
	var t: = FileAccess.get_file_as_string("res://_cztver.txt").strip_edges().replace("|", " ").replace("\n", " ")
	var a: = t.split(" ", false)
	if a.size() >= 1 and a[0] != "":
		VERSION = a[0]
	if a.size() >= 2:
		BUILD = int(a[1])


## 发行版本机提取 (方案 A): 程序旁边 extractor/czt_extract(.exe) (tools/extractor.py 打包), 第一次启动时从正版目录提取 (title.gd 引导)
## 提取规则版本, 和 tools/extractor.py 的 VERSION 一起改: 不同时 (更新过提取工具) 要重新提取
const EXTRACT_VERSION := 2   # 2: 模型去重修复, 提取程序只重做模型相关步骤 (tools/extractor.py PARTIAL)


## 当前游戏的提取规则版本 (写在 <提取目录>/.steps/complete / version 里): 苍之涛 = EXTRACT_VERSION;
## 别的游戏用 GameProfiles 的 extract_version (黑龙 "swd4-<n>", 同 tools/extractor.py 的 VERSION_SWD4), 两部游戏各改各的
func extract_version() -> String:
	return str(profile.get("extract_version", EXTRACT_VERSION))


## 提取程序路径; 没有 (开发机、素材包版) 返回 ""。调试: --extractor=路径
func extractor_path() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--extractor="):
			return a.substr(12)
	var base := OS.get_executable_path().get_base_dir().path_join("extractor")
	for n in ["czt_extract.exe", "czt_extract"]:
		if FileAccess.file_exists(base.path_join(n)):
			return base.path_join(n)
	return ""


## 提取到哪: 程序旁边的 extracted/ 能写就用它, 否则 (装在 Program Files 之类) 用户数据目录。会建目录, 只在要开始提取时调用
func default_extract_dir() -> String:
	var d := OS.get_executable_path().get_base_dir().path_join(extract_name())
	if DirAccess.make_dir_recursive_absolute(d) == OK:
		var t := d.path_join(".write_test")
		var f := FileAccess.open(t, FileAccess.WRITE)
		if f:
			f.close()
			DirAccess.remove_absolute(t)
			return d
	return OS.get_user_data_dir().path_join(extract_name())


## 本机提取的目录名: 苍之涛 extracted (沿用), 别的游戏 extracted_<id>
func extract_name() -> String:
	var sub := str(profile.get("user_sub", ""))
	return "extracted" if sub == "" else "extracted_" + sub


## 提取程序写的完成标记: <dir>/.steps/complete 内容 = 版本
func extract_complete(dir: String) -> bool:
	var f := FileAccess.open(dir.path_join(".steps/complete"), FileAccess.READ)
	return f != null and f.get_as_text().strip_edges() == extract_version()


## 提取目录的状态: "new" 没提取过 / "partial" 上次没做完 / "old" 版本旧了要重来 / "done"
func extract_state(dir: String) -> String:
	if extract_complete(dir):
		return "done"
	var v := FileAccess.open(dir.path_join(".steps/version"), FileAccess.READ)
	if v == null:
		return "new"
	return "partial" if v.get_as_text().strip_edges() == extract_version() else "old"


# ---------------- 素材 ----------------

## 过场动画按原版完整显示: 原版视频都是 16:9 画面 (800×450, 或 800×600 上下各 75 像素黑边做在视频里; 4K 版已去掉黑边),
## 按宽度放进 800 宽的画面、上下居中, 16:9 画面上下各留 75 黑边 (用户要求: 左右不裁)
func fit_video(vp: VideoStreamPlayer, _file := "") -> void:
	for k in 10:   # 第一帧解码出来才有尺寸
		await get_tree().process_frame
		if not is_instance_valid(vp):
			return
		var tex := vp.get_video_texture()
		if tex and tex.get_width() > 0:
			var vsz := Vector2(tex.get_width(), tex.get_height())
			var box := ui_vp()
			# 宽屏: 等比放大到铺满可视区 (16:9 视频正好满屏, 视频里自带的黑边被裁掉); 原版 4:3: 按宽度放进 800 宽, 上下居中
			var size := vsz * maxf(box.x / vsz.x, box.y / vsz.y) if _wide_on else Vector2(ui_w(), ui_w() * vsz.y / vsz.x)
			vp.set_anchors_preset(Control.PRESET_TOP_LEFT)
			vp.size = size
			if _wide_on:
				vp.expand = true
				var par := vp.get_parent() as Control
				if par:
					par.clip_contents = true
				# 父节点都从屏幕左上角起 (地图: 不偏移的视频层; 标题: 往两侧补满的黑幕)
				vp.position = (box - size) * 0.5
			else:
				vp.position = ui_size() * 0.5 - size * 0.5
			return


## 素材路径: 高清模式下优先用 hd_dir 里的同名文件, 没有就用原版
## GLB 一律读标清 (网格 / 动画只存一份), 高清贴图由 hd_textures.gd 在解析时换上
func asset_path(rel: String) -> String:
	if hd and not rel.ends_with(".glb"):
		var p := hd_dir.path_join(rel)
		if FileAccess.file_exists(p):
			return p
	return extracted_dir.path_join(rel)


## 过场动画: 高清模式下优先用 4K 版 (hd_dir/video_4k, convert_video.py --uhd, 16:9 不带黑边), 再是 2 倍高清版;
## 本机提取版再看设定里生成的高清过场动画 (设定 video/hd_video, 不跟高清贴图开关), 最后原版
func video_path(file: String) -> String:
	var name := file.get_file().get_basename() + ".ogv"
	if hd and not OS.get_cmdline_user_args().has("--no-4k"):
		var p := hd_dir.path_join("video_4k").path_join(name)
		if FileAccess.file_exists(p):
			return p
	var hp := asset_path("video/" + name)
	if hp.begins_with(extracted_dir) and bool(get_setting("video", "hd_video", true)):
		var v := hd_video_dir().path_join(name)   # 本机提取版在设定里生成的高清过场动画 (做完一个能用一个)
		if FileAccess.file_exists(v):
			return v
	return hp


## 本机提取版的高清过场动画目录 (提取程序 --hd-video): <提取目录>_hdvideo/video
func hd_video_dir() -> String:
	return extracted_dir.rstrip("/\\") + "_hdvideo/video"


## 已生成的高清过场动画个数
func hd_video_count() -> int:
	var n := 0
	for f in DirAccess.get_files_at(hd_video_dir()):
		if f.ends_with(".ogv") and not f.ends_with(".part.ogv"):
			n += 1
	return n


## 绝对路径版 (例如特效系统自己拼出的 extracted/effects/... 路径)
func asset_abs(path: String) -> String:
	if hd and path.begins_with(extracted_dir):
		return asset_path(path.substr(extracted_dir.length()).trim_prefix("/"))
	return path


## 图片 → 纹理; 高清图用 set_size_override 报告原尺寸, 界面排版、精灵大小、九宫格坐标都不变

func image_texture(path: String) -> ImageTexture:
	var real := asset_abs(path)
	var sk: = skin_bytes_abs(path)
	var img: Image = null
	if sk.size():
		img = Image.new()
		var e: = img.load_png_from_buffer(sk) if path.to_lower().ends_with(".png") else img.load_jpg_from_buffer(sk)
		if e != OK:
			img = null
	if img == null:
		img = Image.load_from_file(real)
	if img == null:
		return null
	var t := ImageTexture.create_from_image(img)
	if real != path:
		t.set_size_override(Vector2i(maxi(img.get_width() / hd_scale, 1), maxi(img.get_height() / hd_scale, 1)))
	return t


## 运行时载入一个 GLB (例如 "scenes/MAP00145.glb"), 失败返回 null
func load_glb(rel: String) -> Node3D:
	var path := asset_path(rel)
	if _glb_cache.has(path):
		return (_glb_cache[path] as Node3D).duplicate()
	return _build_glb(path)


func _build_glb(path: String) -> Node3D:
	var skin: = _skin_bytes(path)
	if skin.is_empty() and not FileAccess.file_exists(path):
		push_warning("找不到素材: " + path)
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: = ERR_FILE_CANT_READ
	if skin.size():
		err = doc.append_from_buffer(skin, path.get_base_dir(), state)
		print("[SKIN] ", path.get_file(), " ← mod 皮肤")
	else:
		err = doc.append_from_file(path, state)
	if err != OK:
		push_warning("GLB 读取失败: " + path)
		return null
	return doc.generate_scene(state) as Node3D



func skin_bytes_abs(p: String) -> PackedByteArray:
	if not Mods.skins.size():
		return PackedByteArray()
	var root: = extracted_dir.rstrip("/") + "/"
	return Mods.skin_bytes(p.substr(root.length()) if p.begins_with(root) else p)


func _skin_bytes(path: String) -> PackedByteArray:
	return skin_bytes_abs(path)


## 后台线程读 GLB (换地图时用: 主线程继续画读取画面, 不卡、鼠标不转圈)
var _glb_cache := {}         # 绝对路径 → 已建好的节点模板 (load_glb 取它的副本)


## 后台线程只读文件 + 解析 glTF (append_from_file, 最耗时); 建节点 (generate_scene, 要创建网格 / 贴图) 回主线程做 ——
## 在线程里建网格会和渲染线程反复同步, 反而更慢
static func _parse_glb(path: String, skin: = PackedByteArray()) -> Array:
	if skin.is_empty() and not FileAccess.file_exists(path):
		return []
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: = ERR_FILE_CANT_READ
	if skin.size():
		err = doc.append_from_buffer(skin, path.get_base_dir(), state)
		print("[SKIN] ", path.get_file(), " ← mod 皮肤 (后台)")
	else:
		err = doc.append_from_file(path, state)
	if err != OK:
		return []
	return [doc, state]


func load_glb_async(rel: String) -> Node3D:
	var path := asset_path(rel)
	if _glb_cache.has(path):
		return (_glb_cache[path] as Node3D).duplicate()
	var res: Array = [[]]
	var sk: = _skin_bytes(path)
	var id: = WorkerThreadPool.add_task( func(): res[0] = _parse_glb(path, sk))
	while not WorkerThreadPool.is_task_completed(id):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(id)
	var parsed: Array = res[0]
	if parsed.is_empty():
		push_warning("GLB 读取失败: " + path)
		return null
	return (parsed[0] as GLTFDocument).generate_scene(parsed[1]) as Node3D


## 预读一批 GLB 进缓存 (全部任务同时交给线程池), on_progress(已完成数, 总数)
## 缓存跨地图保留 (最近用过的最多 GLB_CACHE_MAX 个), 回到去过的地图或遇到同样的角色时不用再读
const GLB_CACHE_MAX := 160
var _glb_order: Array = []


func preload_glbs(rels: Array, on_progress := Callable(), background := false) -> void:
	var paths: Array = []
	for rel in rels:
		var p := asset_path(str(rel))
		_glb_order.erase(p)
		_glb_order.append(p)
		if not _glb_cache.has(p) and not paths.has(p):
			paths.append(p)
	while _glb_order.size() > GLB_CACHE_MAX:
		var old: String = _glb_order.pop_front()
		if _glb_cache.has(old):
			(_glb_cache[old] as Node).free()
			_glb_cache.erase(old)
	# 前台 (读取画面): 全部同时交给线程池, 每帧在主线程建 30ms;
	# 后台 (玩的时候预读下一张图): 同时只解析 2 个, 每帧只建 4ms, 不跟游戏抢 CPU、不卡帧
	var max_tasks := 2 if background else paths.size()
	var budget_ms := 4 if background else 30
	var res: Array = []
	res.resize(paths.size())
	var ids: Array = []
	var sk: = {}
	for p in paths:
		sk[p] = _skin_bytes(p)
	var built := {}
	var next := 0
	while built.size() < paths.size():
		while next < paths.size() and ids.size() - built.size() < max_tasks:
			var p: String = paths[next]
			var k := next
			if background:
				# 后台: 连建节点也放在线程里 (节点还没进场景树, 可以在线程里建), 主线程只收结果, 不卡帧
				ids.append(WorkerThreadPool.add_task(func():
					var pr: Array = _parse_glb(p, sk[p])
					res[k] = [(pr[0] as GLTFDocument).generate_scene(pr[1])] if pr.size() else []))
			else:
				ids.append(WorkerThreadPool.add_task( func(): res[k] = _parse_glb(p, sk[p])))
			next += 1
		var t0 := Time.get_ticks_msec()
		for i in ids.size():
			if built.has(i) or not WorkerThreadPool.is_task_completed(ids[i]):
				continue
			WorkerThreadPool.wait_for_task_completion(ids[i])
			built[i] = true
			var parsed: Array = res[i]
			res[i] = null
			if parsed.size() and not _glb_cache.has(paths[i]):
				_glb_cache[paths[i]] = parsed[0] if background else (parsed[0] as GLTFDocument).generate_scene(parsed[1])
			elif parsed.size() and background:
				(parsed[0] as Node).free()
			if Time.get_ticks_msec() - t0 > budget_ms:
				break
		if on_progress.is_valid():
			on_progress.call(built.size(), paths.size())
		if built.size() < paths.size():
			await get_tree().process_frame


# ---------------- 自动降画质 ----------------
## 用户反馈战斗掉到 10 帧以下; 机器性能未知, 所以运行时看帧时间: 连续 3 秒的中位数低于 Q_MIN_FPS 就降一档 (中位数不受单帧卡顿影响)。
## 只降不升 (升降反复本身就是帧数波动), 下次启动重新判断。开销依据: 1600×1200 下 4×MSAA 的渲染目标约占 170MB
const Q_MIN_FPS := 28.0
const Q_WINDOW := 3.0
const Q_MSAA := [Viewport.MSAA_4X, Viewport.MSAA_2X, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED]
const Q_SCALE := [1.0, 1.0, 1.0, 0.75, 0.6]
var quality := 0
var _q_views: Array = []
var _q_dts := PackedFloat32Array()
var _q_acc := 0.0
var _q_hold := 0.0
var _q_off := false
var _q_slow_ms := 0        # 调试 --fake-slow=毫秒: 每帧多等这么久, 模拟慢机器


## 3D 视口 (地图 / 战斗) 建好后登记, 马上按当前档位设置
func quality_view(vp: SubViewport) -> void:
	if not _q_views.has(vp):
		_q_views.append(vp)
	_q_apply(vp)
	quality_hold()


## 读取 / 换场景时暂停统计, 不把加载算成慢
func quality_hold() -> void:
	_q_hold = 1.5
	_q_acc = 0.0
	_q_dts.clear()


func _q_apply(vp: SubViewport) -> void:
	vp.msaa_3d = Q_MSAA[quality]
	vp.scaling_3d_scale = Q_SCALE[quality]
	var cam3 := vp.get_camera_3d()
	if cam3 and quality >= 1:
		cam3.attributes = null              # 画面增强的景深
	var sun := vp.find_child("EnhanceSun", true, false) as DirectionalLight3D
	if sun and quality >= 2:
		sun.shadow_enabled = false          # 画面增强的影子


func _process(delta: float) -> void:
	if _q_off:
		return
	if _q_slow_ms > 0:
		OS.delay_msec(_q_slow_ms)
	_q_views = _q_views.filter(func(v): return is_instance_valid(v))
	if _q_views.is_empty() or quality >= Q_MSAA.size() - 1:
		return
	if not get_window().has_focus() and _q_slow_ms == 0:
		quality_hold()                      # 切到后台时系统可能限帧, 不算
		return
	if _q_hold > 0.0:
		_q_hold -= delta
		return
	_q_dts.append(delta)
	_q_acc += delta
	if _q_acc < Q_WINDOW:
		return
	_q_dts.sort()
	var med := _q_dts[_q_dts.size() / 2]
	_q_acc = 0.0
	_q_dts.clear()
	if med > 1.0 / Q_MIN_FPS:
		quality += 1
		_q_hold = 0.5
		print("QUALITY %d (median %.0fms) views=%d" % [quality, med * 1000.0, _q_views.size()])
		for v in _q_views:
			_q_apply(v)


func clear_glb_cache() -> void:
	for n in _glb_cache.values():
		(n as Node).free()
	_glb_cache.clear()


## 运行时载入提取出的图片 (例如 "ui/all_sys/0100_000_标题介面800x600/000.png")
func load_texture(rel: String) -> Texture2D:
	var t := image_texture(extracted_dir.path_join(rel))
	if t == null:
		push_warning("找不到图片: " + extracted_dir.path_join(rel))
	return t


## 原版音频: 发行版的提取程序把 Music/ 和 ACT/all.snd 复制到提取目录的 audio/ 下 (运行时不再读原版目录);
## 开发环境没复制过时退回原版目录
func audio_path(rel: String) -> String:
	var p := extracted_dir.path_join("audio").path_join(rel)
	return p if FileAccess.file_exists(p) else game_dir.path_join(rel)


func load_music(file_name: String) -> AudioStream:
	var path := audio_path("Music".path_join(file_name))
	if not FileAccess.file_exists(path):
		push_warning("找不到音乐: " + path)
		return null
	if file_name.get_extension().to_lower() == "mp3":
		return AudioStreamMP3.load_from_file(path)
	return AudioStreamWAV.load_from_file(path)


var _music_file := ""


## loop = false: 只放一遍 (原版播放列表条目模式 2 次数 1); 默认循环 (模式 1)。wav 也要能循环 (胜利曲 General02.wav)
func play_music(file_name: String, fade := 2.0, loop := true) -> void:
	if OS.get_cmdline_user_args().has("--no-music"):
		return   # 录像: 只留音效, 配乐后期统一加
	if _music.playing and _music_file == file_name:
		return  # 同一首曲子 (例如换地图) 不从头重播
	_music_seq += 1   # 换曲就作废还在等的「放完接下一首」
	_music_file = file_name
	if OS.get_cmdline_user_args().has("--trace-music"):
		print("MUSIC %s loop=%s t=%.1f" % [file_name, loop, Time.get_ticks_msec() / 1000.0])
	var s := load_music(file_name)
	if s == null:
		return
	if s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = loop
	elif s is AudioStreamWAV and loop:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	_music.stream = s
	_music.volume_db = -60.0
	_music.play()
	_fade_music(_target_db(), fade)


var _music_seq := 0


## 原版音乐播放列表 (0xea6570, 加条目 0x4be8c3 / 换下一首 0x4beac0): first 放一遍, 放完接 then 一直循环。
## 用在战斗胜利 (0x442c69: 先立刻停掉战斗曲, 曲 8 General01 一遍 → 曲 9 General02 循环)
func play_music_then(first: String, then: String, fade := 0.0) -> void:
	_music_file = ""
	play_music(first, fade, false)
	var seq := _music_seq
	await _music.finished
	if seq == _music_seq:   # 中途没换别的曲 (例 结算完回地图放地图音乐)
		_music_file = ""
		play_music(then, 0.0, true)


# ---------------- 音效 (ACT/all.snd) ----------------
## all.snd: +0x18 u32 条数, +0x1c 起每条 44 字节 = 名字[20] (如「527_獲得寶物1」), u32 大小, u32 偏移, u32 编号;
## 数据 = WAVEFORMATEX 16 字节 (全部是 PCM: 8/16 位, 单 / 双声道, 11025–44100 Hz) + 样本。事件 0x69 play_sound N 的 N 即编号
## 发行版提取时复制到 audio/ACT/all.snd (audio_path)
const SFX_UI_SELECT := 513
const SFX_UI_OK := 512
const SFX_UI_CANCEL := 511
const SFX_UI_PAGE := 530
const SFX_UI_ERROR := 526

var _sfx_dir := {}            # 编号 → [偏移, 大小]
var _sfx_cache := {}          # 编号 → AudioStreamWAV
var _sfx_players: Array = []


func _sfx_index() -> bool:
	if not _sfx_dir.is_empty():
		return true
	var f := FileAccess.open(audio_path("ACT/all.snd"), FileAccess.READ)
	if f == null:
		return false
	f.seek(0x18)
	var n := f.get_32()
	for i in n:
		f.seek(0x1c + 44 * i + 20)
		var size := f.get_32()
		var off := f.get_32()
		_sfx_dir[int(f.get_32())] = [off, size]
	return true


func _sfx_stream(id: int) -> AudioStreamWAV:
	if _sfx_cache.has(id):
		return _sfx_cache[id]
	if not _sfx_index() or not _sfx_dir.has(id):
		return null
	var f := FileAccess.open(audio_path("ACT/all.snd"), FileAccess.READ)
	var e: Array = _sfx_dir[id]
	f.seek(int(e[0]))
	var raw := f.get_buffer(int(e[1]))
	if raw.size() < 16:
		return null
	var ch := raw.decode_u16(2)
	var rate := raw.decode_u32(4)
	var bits := raw.decode_u16(14)
	var data := raw.slice(16)
	var s := AudioStreamWAV.new()
	s.mix_rate = rate
	s.stereo = ch == 2
	if bits == 8:
		for i in data.size():   # WAV 的 8 位样本无符号, Godot 要有符号
			data[i] = (data[i] + 128) & 0xff
		s.format = AudioStreamWAV.FORMAT_8_BITS
	else:
		s.format = AudioStreamWAV.FORMAT_16_BITS
	s.data = data
	if _sfx_cache.size() > 64:
		_sfx_cache.erase(_sfx_cache.keys()[0])
	_sfx_cache[id] = s
	return s


func play_sound(id: int) -> void:
	if id <= 0:
		return
	var s := _sfx_stream(id)
	if s == null:
		return
	var p: AudioStreamPlayer = null
	for q in _sfx_players:
		if not (q as AudioStreamPlayer).playing:
			p = q
			break
	if p == null:
		if _sfx_players.size() >= 12:
			p = _sfx_players[0]
		else:
			p = AudioStreamPlayer.new()
			add_child(p)
			_sfx_players.append(p)
	p.stream = s
	p.volume_db = linear_to_db(clampf(float(settings.get_value("audio", "sfx", 0.8)), 0.0, 1.0) + 0.0001)
	p.play()


## 循环音效 (原版 0x4befee 循环次数 -1; 呼风唤雨的雨声 491): 同一编号只开一个, stop_sound_loop 停
var _loop_players := {}


func play_sound_loop(id: int) -> void:
	if _loop_players.has(id) and is_instance_valid(_loop_players[id]):
		return
	var s := _sfx_stream(id)
	if s == null:
		return
	var ls := s.duplicate() as AudioStreamWAV
	ls.loop_mode = AudioStreamWAV.LOOP_FORWARD
	ls.loop_end = ls.data.size() / (2 if ls.format == AudioStreamWAV.FORMAT_16_BITS else 1) / (2 if ls.stereo else 1)
	var p := AudioStreamPlayer.new()
	add_child(p)
	p.stream = ls
	p.volume_db = linear_to_db(clampf(float(settings.get_value("audio", "sfx", 0.8)), 0.0, 1.0) + 0.0001)
	p.play()
	_loop_players[id] = p


func stop_sound_loop(id: int) -> void:
	if _loop_players.has(id):
		if is_instance_valid(_loop_players[id]):
			_loop_players[id].queue_free()
		_loop_players.erase(id)


# ---- 对白配音 (同人新增, 原版没有对白语音) ----
## 语音文件按对白原文 (剧本里 text 指令的字符串, 含 %C %N 等控制码, UTF-8) 的 md5 前 16 位命名 (<key>.ogg, Ogg Vorbis);
## 同一句台词只录一份, 创意工坊改过的事件只要原文没改也能对上。生成: tools/gen_voice.py
## 来源: 已启用的创意工坊 mod 里的 voice/<key>.ogg (Mods.voices, 发行用 .pod), 其次本机目录 <提取目录>_voice/<版本> (开发)
## 设定 audio/voice_on (默认开), audio/voice_vol 音量
const VOICE_LANGS := {"sichuan": "四川话"}
var _voice: AudioStreamPlayer
var _voice_key := ""


static func voice_key(text: String) -> String:
	return text.md5_text().substr(0, 16)


func voice_dir(lang: String) -> String:
	return extracted_dir.rstrip("/\\") + "_voice/" + lang


## 能用的配音句数 (mod + 本机目录, 设定里显示)
func voice_count() -> int:
	var n: int = Mods.voices.size()
	for lang in VOICE_LANGS:
		for f in DirAccess.get_files_at(voice_dir(lang)):
			if f.ends_with(".ogg"):
				n += 1
	return n


func _voice_stream(key: String) -> AudioStream:
	if Mods.voices.has(key):
		var s := AudioStreamOggVorbis.load_from_buffer(Mods.voices[key])
		if s != null:
			return s
	for lang in VOICE_LANGS:
		var p := voice_dir(lang).path_join(key + ".ogg")
		if FileAccess.file_exists(p):
			return AudioStreamOggVorbis.load_from_file(p)
	return null


## 有这句的配音就播 (打断上一句), 返回它的 key; 没有配音返回 ""
func play_voice(text: String) -> String:
	# --no-voice: 调试 / 自动通关冒烟不播配音。--auto-advance 会等配音说完 (dialog.gd, 录制用), 有配音包时开场事件 10 每句要等 1–7 秒
	if not bool(settings.get_value("audio", "voice_on", true)) or OS.get_cmdline_user_args().has("--no-voice"):
		return ""
	var key := voice_key(text)
	var s := _voice_stream(key)
	if s == null:
		return ""
	if _voice == null:
		_voice = AudioStreamPlayer.new()
		add_child(_voice)
		_voice.finished.connect(_duck_music.bind(false))
	_voice.stream = s
	_voice.volume_db = linear_to_db(clampf(float(settings.get_value("audio", "voice_vol", 1.0)), 0.0, 1.0) + 0.0001)
	_voice.play()
	_voice_key = key
	_duck_music(true)
	return key


## key 不空时只停这一句 (别的对话框已经开始播下一句就不停)
func stop_voice(key := "") -> void:
	if _voice != null and (key == "" or key == _voice_key):
		_voice.stop()
		_voice_key = ""
		_duck_music(false)


const VOICE_DUCK_DB := -10.0   # 说话时背景音乐压低多少 (用户反馈背景音乐盖过人声)
var _duck_tween: Tween


func _duck_music(on: bool) -> void:
	var bus := AudioServer.get_bus_index("Music")
	if bus < 0:
		return
	var to := VOICE_DUCK_DB if on else 0.0
	if _duck_tween:
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_method(func(v: float): AudioServer.set_bus_volume_db(bus, v),
			AudioServer.get_bus_volume_db(bus), to, 0.25 if on else 0.8)


func stop_music(fade := 1.5) -> void:
	_music_seq += 1
	_music_file = ""
	_fade_music(-60.0, fade, true)


func _fade_music(db: float, t: float, stop_after := false) -> void:
	if _music_tween:
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", db, t)
	if stop_after:
		_music_tween.tween_callback(_music.stop)


func _target_db() -> float:
	var v: float = settings.get_value("audio", "music", 0.8)
	return linear_to_db(maxf(v, 0.0001))


# ---------------- 设置 ----------------

func get_setting(section: String, key: String, default: Variant) -> Variant:
	return settings.get_value(section, key, default)


func has_setting(section: String, key: String) -> bool:
	return settings.has_section_key(section, key)


func set_setting(section: String, key: String, value: Variant) -> void:
	settings.set_value(section, key, value)
	settings.save(SETTINGS_PATH)
	apply_settings()


## 已看过的战斗 CG ----------------
## 只跳过 AtkRunner 里 "video" 步骤播放的整段 CG 影片; 人物出招动作照常播放。
func _cg_key(file: String) -> String:
	return file.strip_edges().replace("\\", "/").to_lower()


func _load_seen_cg() -> void:
	_seen_cg.clear()
	for s in str(settings.get_value("battle", "seen_cg", "")).split(",", false):
		_seen_cg[s] = true


func cg_seen(file: String) -> bool:
	var k := _cg_key(file)
	return k != "" and bool(settings.get_value("battle", "skip_seen_cg", false)) and _seen_cg.has(k)


func mark_cg_seen(file: String) -> void:
	var k := _cg_key(file)
	if k == "" or _seen_cg.has(k):
		return
	_seen_cg[k] = true
	var arr := PackedStringArray()
	for key in _seen_cg.keys():
		arr.append(str(key))
	settings.set_value("battle", "seen_cg", ",".join(arr))
	settings.save(SETTINGS_PATH)


## 把鼠标移到窗口坐标 p; --bg 后台测试 / 录制时不动玩家真实的鼠标
func warp_mouse(p: Vector2) -> void:
	p = ui_warp(p)   # 界面坐标 → 视口坐标 (宽屏时界面居中)
	if not OS.get_cmdline_user_args().has("--bg"):
		get_viewport().warp_mouse(p)



signal fullscreen_changed(on: bool)
var _win_prev_size: = Vector2i.ZERO




func toggle_fullscreen() -> void :
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--bg"):
		return
	var m: = DisplayServer.window_get_mode()
	var fs: = m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if fs:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var sz: = _win_prev_size
		if sz.x < 640 or sz.y < 480:
			sz = Vector2i(1600, 900)
		var screen: = DisplayServer.screen_get_size()
		sz = Vector2i(mini(sz.x, screen.x - 40), mini(sz.y, screen.y - 80))
		DisplayServer.window_set_size(sz)
		DisplayServer.window_set_position((screen - sz) / 2)
		_sync_fs_setting(false)
	else:
		_win_prev_size = DisplayServer.window_get_size()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_sync_fs_setting(true)



func _sync_fs_setting(on: bool) -> void :
	if bool(settings.get_value("video", "fullscreen", false)) != on:
		settings.set_value("video", "fullscreen", on)
		settings.save(SETTINGS_PATH)
	fullscreen_changed.emit(on)


func apply_settings() -> void:
	if _music and _music.playing and not (_music_tween and _music_tween.is_running()):
		_music.volume_db = _target_db()
	var bg_run := OS.get_cmdline_user_args().has("--bg")   # 测试: 不全屏、不抢焦点, 窗口放到屏幕外后台跑 (不写设置)
	var fs: bool = settings.get_value("video", "fullscreen", false) and not bg_run
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED
	if bg_run and DisplayServer.get_name() != "headless":
		get_window().unfocusable = true
		get_window().position = DisplayServer.screen_get_size() - Vector2i(1, 1)
	if DisplayServer.window_get_mode() != mode and DisplayServer.get_name() != "headless":
		if fs and _win_prev_size == Vector2i.ZERO:
			_win_prev_size = DisplayServer.window_get_size()
		DisplayServer.window_set_mode(mode)
		fullscreen_changed.emit(fs)

	# [懒人补丁] 垂直同步与帧率上限设置 (原代码只应用了窗口模式)
	var vs_on: bool = bool(settings.get_value("video", "vsync", true))
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vs_on else DisplayServer.VSYNC_DISABLED)

	Engine.max_fps = int(settings.get_value("video", "fps_limit", 120))
	if _ui_fit_timer:
		_apply_wide()



func apply_wide() -> void :
	_apply_wide()



func voice_len() -> float:
	if _voice != null and _voice.stream != null:
		return _voice.stream.get_length()
	return 0.0


## 退出时自己注销高清贴图扩展: 不注销的话它要等引擎最后清理 GLTF 模块时才释放, 那时脚本系统已经关闭
## (Windows 上退出卡死时加的, 是否就是原因还要在 Windows 上确认)
func _exit_tree() -> void:
	if _hd_tex_ext:
		GLTFDocument.unregister_gltf_document_extension(_hd_tex_ext)
		_hd_tex_ext = null
	clear_glb_cache()   # 缓存的模型不在场景树里, 不手动释放会被当成泄漏 (退出时一大串报错)
	Fx.clear_cache()


## 鼠标动了 → 退出键盘模式 (见 kb_mode)。原版每帧比鼠标位置快照 (0x464a05 / 0x44d1f2 / 0x47a547 比 [0xa83d08] 和 [0xa83e30]),
## 位置来自 DirectInput 鼠标的相对位移累加 (0x40e2e4: GetDeviceState 的 lX / lY 加到输入对象 +0x44 / +0x48, 0x40e1b7 取出),
## 也就是「实体鼠标真的动了」; 这里用相对位移不为 0 的移动事件 (事件在 _process 之前处理, 同一帧生效, 和原版一样)。
## --park-mouse (自动测试, 鼠标由脚本注入) 时只认测试注入的事件 (带 meta "syn"), 真实鼠标的移动不算:
## 12-02 整套 test-figtalk-choice 偶发 kbmotion 失败 (Enter 推进对白后键盘模式被清掉), 游戏和测试本身都没有别的移动事件来源,
## 只剩真实鼠标 —— 后台窗口在 macOS 上会短暂成为 key 窗口 (启动 / 场景载入完, 实测各 60–170 毫秒, 见 _bg_give_back_focus),
## key 窗口收得到全局的鼠标移动; 窗口在屏幕右下角还露出一条 1 像素。没法在不动真实鼠标的前提下复现, 属推断
## 两个来源合并: [懒人补丁] Alt+Enter 全屏切换 + 上游 0.1.38 的「鼠标动了就退出键盘模式」
func _input(e: InputEvent) -> void:
	# [懒人补丁] Alt+Enter 切换全屏 (原版没有)
	if e is InputEventKey:
		var k: = e as InputEventKey
		if k.pressed and not k.echo and k.alt_pressed and k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			toggle_fullscreen()
			get_viewport().set_input_as_handled()
			return
	if e is InputEventMouseMotion and (e as InputEventMouseMotion).relative != Vector2.ZERO:
		if _park_mouse and not e.has_meta("syn"):
			if kb_mode and OS.get_cmdline_user_args().has("--trace-kb"):
				print("KBDIAG ignore-real t=%.3f rel=%s" % [Time.get_ticks_msec() / 1000.0, (e as InputEventMouseMotion).relative])
			return
		if kb_mode and OS.get_cmdline_user_args().has("--trace-kb"):
			var m := e as InputEventMouseMotion
			print("KBDIAG clear t=%.3f rel=%s pos=%s syn=%s focus=%s" % [Time.get_ticks_msec() / 1000.0, m.relative, m.position, m.has_meta("syn"), str(get_window().has_focus())])
		kb_mode = false


# ---------------- 后台测试 (--bg) 不抢键盘 ----------------
## macOS 上 Godot 启动时、以及主场景载入完第一次进主循环时会把自己设成前台 App, 主窗口成为 key 窗口
## (运行时设 unfocusable / WINDOW_FLAG_NO_FOCUS 挡不住第二次)。玩家这时在别的程序里打字, 按键就进了测试窗口:
## 12-02 test-figtalk-choice kbmotion:1:item 整套跑时选项被「回答」成第 0 项, 就是真实按键漏进来了 (单独跑都过)。
## 所以 --bg 时一变成前台就把前台还给之前那个程序 (lsappinfo 取前后顺序, open -b 激活; 不需要「辅助功能 / 自动化」权限)。
## (按 device 过滤真实输入不行: 脚本 new 出来的 InputEventKey / MouseButton 默认 device 就是 DEVICE_ID_KEYBOARD / MOUSE, 和真实的分不开)
func _bg_give_back_focus() -> void:
	if OS.get_name() != "macOS" or not OS.get_cmdline_user_args().has("--bg") or DisplayServer.get_name() == "headless":
		return
	var me := OS.get_process_id()
	var sh := "for a in $(lsappinfo visibleProcessList | grep -oE 'ASN:0x[0-9a-f]+-0x[0-9a-f]+'); do " \
		+ "p=$(lsappinfo info -only pid \"$a\" | grep -oE '[0-9]+$'); [ \"$p\" = %d ] && continue; " % me \
		+ "b=$(lsappinfo info -only bundleid \"$a\" | sed -E 's/.*=\"?([^\"]*)\"?$/\\1/'); " \
		+ "[ -n \"$b\" ] && [ \"$b\" != NULL ] && open -b \"$b\"; break; done"
	OS.create_process("/bin/sh", ["-c", sh])


func _notification(what: int) -> void:   # 调试: 自动测试时记录非正常退出的来源
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if OS.get_cmdline_user_args().has("--trace-kb"):
			print("KBDIAG focus_in t=%.3f" % (Time.get_ticks_msec() / 1000.0))
		_bg_give_back_focus()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and OS.get_cmdline_user_args().has("--trace-kb"):
		print("KBDIAG focus_out t=%.3f" % (Time.get_ticks_msec() / 1000.0))
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		print("AP QUIT via window close request")
	elif what == NOTIFICATION_CRASH:
		print("AP CRASH")
