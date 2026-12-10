class_name ExtractFlowSwd4
extends Control
## 黑龙 (本机提取版) 的「验证正版 → 提取素材 → 进度 → 重启」和「生成 2K / 4K 高清素材」面板。流程照苍之涛 title.gd 的同名部分
## (提取程序 tools/extractor.py 用同一个 czt_extract, 认出 SWD4.exe 走黑龙的步骤表; 这里传 --expect swd4, 选成苍之涛目录时提取程序报错)。
## 苍之涛 title.gd 一行没改 (苍之涛的行为不变), 所以这里是单独的一份。
## 样式按黑龙的界面: 640×480 坐标、深色半透明底 + 金色细框 (同对白窗口 0x0a 纯色底, 0x48a902)、调色板文字 (Sw4Ui.tx flags 4)、
## 选中行白色光棒 alpha 100 (0x49a9e0)。提取之前还没有任何黑龙素材 (ACT 图片都在提取结果里), 所以全部自己画, 不用 UiAct。
## 用法 (swd4/title.gd): add_child → start(updater)  — 素材齐了且正版目录有效时发 ready_to_play
##                      add_child → open_hd(updater) — 设定里「生成高清素材」, 返回时发 closed
## 调试 (同苍之涛): --extract-test=正版目录 --extract-dir=输出 --extractor=程序 (打印 EX STEP / EX PROG / EX PASS|FAIL 后退出)、
##                  --extract-ask (只显示提取说明面板)、--hd-ask (只显示高清面板)

signal ready_to_play
signal closed

const PAL := BattleHudSwd4.PAL
const C_TEXT := Color8(232, 215, 190)     # PAL[14]
const C_DIM := Color8(203, 191, 179)      # PAL[26]
const C_TITLE := Color8(251, 215, 111)    # PAL[24]
const C_ERR := Color8(255, 168, 50)       # PAL[9]
const C_SEL := Color8(245, 245, 75)       # PAL[8]
const BG := Color8(10, 10, 10, 200)
const FRAME := Color8(209, 168, 100)      # PAL[6]
const PANEL := Rect2(50, 70, 540, 340)
const LINE_H := 22
const BTN_H := 26

## 提取 (黑龙): 结果约 3GB (开发机 out/swd4_survey/ext: game 1.2G + 场景 375M + 特效 402M + 视频 597M + 音乐音效 260M …), 要 5GB 空闲
const EXTRACT_NEED_BYTES := 5 * 1024 * 1024 * 1024
## 各步大致耗时 (秒, 2026-12-01 开发机 mac 从网络盘单步实测; 只用来画进度条, 顺序同 tools/extractor.py 的 STEPS_SWD4)
const EXTRACT_COST := {"ui": 80, "text": 12, "music": 1, "scenes": 224, "game": 83, "actors": 680, "models": 7, "effects": 90,
	"audio": 10, "video": 1000}
## 高清 (开发机 out/swd4_survey/ext_hd / ext_4k 实测: 2K 结果约 1.0GB、缓存 2.3GB; 4K 约 3.1GB、缓存 8.2GB, 用完删缓存)
const HD_NEED_GB := {2: 5, 4: 20}
const HD_SIZE_GB := {2: 1.0, 4: 3.1}

var _upd: Updater
var _upd_checked := false
var _title := ""
var _lines := []      # [[文字, 颜色, 字号]]
var _buttons := []    # [[文字, Callable]]
var _sel := 0
var _bar := []        # [值, 最大] (空 = 不画进度条)
var _runner: ExtractRunner
var _test := false
var _mode := ""       # "" 提取 / "hd"
var _cur := []        # [序号, 总数, 名字, 说明]
var _t0 := 0
var _step_text := ""
var _hd_waiting := false
var _dl_then := Callable()
var _dl_back := Callable()
var _mpos := Vector2(-1, -1)


func _ready() -> void:
	size = Game.ui_size()
	mouse_filter = Control.MOUSE_FILTER_STOP


# ---------------- 入口 ----------------

## 启动时 (标题画面): 素材 / 正版目录不齐就走提取流程, 齐了发 ready_to_play
func start(upd: Updater) -> void:
	_upd = upd
	var ex_test := _arg("--extract-test=")
	if ex_test != "":
		_run_extract(ex_test, _arg("--extract-dir="), true)
		return
	if OS.get_cmdline_user_args().has("--extract-ask"):
		_ask_extract()
		return
	if _upd and _upd.enabled() and not Game.data_ready():
		# 发行版素材没提取完: 先等更新检查 (提取程序没有 / 旧了先下载新的; 旧提取程序不认黑龙)
		_upd.checked.connect(_on_checked)
		_upd.progress.connect(_on_dl_progress)
		_upd.downloaded.connect(_on_downloaded)
		_upd.check()
	route()


## 设定 → 生成高清素材
func open_hd(upd: Updater) -> void:
	_upd = upd
	if _upd and not _upd.checked.is_connected(_on_checked):
		_upd.checked.connect(_on_checked)
		_upd.progress.connect(_on_dl_progress)
		_upd.downloaded.connect(_on_downloaded)
	_ask_hd()


## 本机提取版能不能生成高清素材 (同苍之涛 title._hd_can_generate)
static func hd_can_generate(upd: Updater) -> bool:
	return not Game.packs_loaded and Game.extractor_path() != "" and Game.data_ready() and upd != null and upd.enabled()


func route() -> void:
	if not Game.data_ready() and Game.extractor_path() == "" and _upd and _upd.enabled() and not _upd_checked:
		_show("提取素材", [["正在连接更新服务器，准备下载素材提取程序…"]], [])
	elif not Game.data_ready() and Game.extractor_path() != "" and _upd and _upd.enabled() and not _upd_checked:
		_show("提取素材", [["正在检查更新…"]], [])
	elif not Game.data_ready() and Game.extractor_path() != "":
		if Game.check_game_dir(Game.game_dir) != "":
			_ask_game_dir(Game.check_game_dir(Game.game_dir))
		else:
			_ask_extract()
	elif not Game.data_ready() and _upd and _upd.enabled():
		_show("找不到素材提取程序", [["游戏需要从正版游戏提取素材，但没能从更新服务器下载提取程序。"],
			["请检查网络后重新启动游戏，或把提取程序放到："], [_upd.extractor_dir(), C_DIM, 14]], [["离开游戏", _quit]])
	elif not Game.data_ready():
		_show("找不到游戏素材", [["请确认素材包或提取目录完整。"],
			["素材包目录：" + OS.get_executable_path().get_base_dir().path_join(str(Game.profile.get("packs_sub", "packs"))), C_DIM, 14],
			["提取目录：" + Game.extracted_dir, C_DIM, 14]], [["离开游戏", _quit]])
	elif Game.check_game_dir(Game.game_dir) != "":
		_ask_game_dir(Game.check_game_dir(Game.game_dir))
	else:
		ready_to_play.emit()
		queue_free()


func _on_checked(_info: Dictionary) -> void:
	_upd_checked = true
	if _hd_waiting:
		return
	if _runner or Game.data_ready():   # 正在提取 / 已经有素材: 不打断 (黑龙这里不处理主程序更新, 苍之涛标题画面会提示)
		return
	if _upd.pkg_needed("extractor") and _upd.writable():
		_download("extractor", route)
	else:
		route()


# ---------------- 验证正版 ----------------

func _ask_game_dir(reason: String) -> void:
	var lines := [["本作需要正版《轩辕剑肆·黑龙舞兮云飞扬》才能游玩。"], ["请选择原版游戏的安装目录（里面有 SWD4.exe）。"]]
	if Game.game_dir != "":
		lines += [[""], [reason, C_ERR, 14], [Game.game_dir, C_ERR, 14]]
	_show("驗證正版", lines, [["选择游戏目录…", _pick_game_dir], ["离开游戏", _quit]])


func _pick_game_dir() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.title = "选择《轩辕剑肆·黑龙舞兮云飞扬》安装目录"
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
	route()


# ---------------- 提取 ----------------

## 提取到哪: 上次没做完 / 版本旧了的目录接着用, 否则 Game.default_extract_dir() (黑龙 = 程序旁边 extracted_swd4/, 不和苍之涛的 extracted/ 撞)
func _extract_dir() -> String:
	if _arg("--extract-dir=") != "":
		return _arg("--extract-dir=")
	var d := Game.extracted_dir
	if d != "" and not d.begins_with("res://") and Game.extract_state(d) != "new":
		return d
	return Game.default_extract_dir()


func _ask_extract() -> void:
	var dir := _extract_dir()
	var why: String = {
		"partial": "上次提取没有完成，会从中断的地方继续。",
		"old": "游戏更新了素材提取规则，需要重新提取一次。",
	}.get(Game.extract_state(dir), "第一次运行需要从正版游戏提取素材，只需一次。")
	var lines := [[why], ["大约需要半小时到一小时（看电脑速度），占用约 3GB 空间。"], [""],
		["正版目录：" + Game.game_dir, C_DIM, 14], ["提取位置：" + dir, C_DIM, 14]]
	var buttons := [["开始提取", func(): _run_extract(Game.game_dir, dir, false)], ["更换游戏目录…", _pick_game_dir], ["离开游戏", _quit]]
	var da := DirAccess.open(dir.get_base_dir())
	var left := da.get_space_left() if da else 0
	if left > 0 and left < EXTRACT_NEED_BYTES and Game.extract_state(dir) == "new":
		lines.append(["磁盘剩余空间只有 %.1fGB，不够提取（需要约 5GB）。请清理后再试。" % (left / 1073741824.0), C_ERR, 14])
		buttons.remove_at(0)
	_show("提取素材", lines, buttons)


func _run_extract(game: String, dir: String, test: bool) -> void:
	_test = test
	_mode = ""
	_cur = []
	_step_text = "正在启动提取程序…"
	_show("提取素材", [], [["取消", _cancel]])
	_bar = [0.0, 1.0]
	if not test:
		Game.set_setting(Game.paths_section(), "extracted_dir", dir)   # 先记下位置: 中断后下次启动接着用这个目录
	_runner = ExtractRunner.new()
	add_child(_runner)
	_runner.step.connect(_on_step)
	_runner.sub.connect(_on_sub)
	_runner.finished.connect(_on_extract_finished.bind(dir))
	_t0 = Time.get_ticks_msec()
	var exe := Game.extractor_path()
	var err := _runner.start_args(exe, PackedStringArray(["--game", game, "--out", dir, "--expect", "swd4"]), dir.path_join("extract.log"))
	if err != "":
		_on_extract_finished(false, err, dir)


func _on_extract_finished(ok: bool, msg: String, dir: String) -> void:
	var log_path := _runner.log_path if _runner else ""
	_free_runner()
	if _test:
		print("EX %s %s ready=%s" % ["PASS" if ok and Game.extract_complete(dir) else "FAIL", msg, Game.extract_complete(dir)])
		get_tree().quit(0 if ok else 1)
		return
	if ok:
		_show("提取完成", [["素材已经提取好了，游戏将重新启动。"]], [])
		await get_tree().create_timer(1.5).timeout
		var args := OS.get_cmdline_args()
		if not OS.get_cmdline_user_args().is_empty():
			args += PackedStringArray(["--"]) + OS.get_cmdline_user_args()
		OS.set_restart_on_exit(true, args)   # 重启: 光标、界面动画等启动时读过的素材全部重新加载 (重启后启动选择画面停在黑龙, launcher/last_game)
		get_tree().quit()
		return
	var lines := [["提取没有成功：", C_ERR], [msg, C_ERR, 14]]
	if log_path != "":
		lines.append(["详细日志：" + log_path, C_DIM, 14])
	_show("提取素材", lines, [["重试", func(): _run_extract(Game.game_dir, dir, false)], ["更换游戏目录…", _pick_game_dir], ["离开游戏", _quit]])


func _on_step(k: int, n: int, name: String, desc: String) -> void:
	if _test:
		print("EX STEP %d/%d %s" % [k, n, name])
	_cur = [k, n, name, desc]
	_step_text = "（%d/%d）%s…" % [k, n, desc]
	var sp := _span(name)
	_bar = [sp[0], sp[1]]


## 这一步在进度条上的 [起点, 总长, 这一步的长度] (提取按 EXTRACT_COST 累加; 高清 / 没登记的步骤按步数平分)
func _span(name: String) -> Array:
	if _mode == "" and EXTRACT_COST.has(name):
		var before := 0.0
		var total := 0.0
		for x in EXTRACT_COST:
			if x == name:
				before = total
			total += float(EXTRACT_COST[x])
		return [before, total, float(EXTRACT_COST[name])]
	return [float(_cur[0] - 1), float(_cur[1]), 1.0]


func _on_sub(done: int, total: int, label: String) -> void:
	if _cur.is_empty() or total <= 0:
		return
	if _test:
		print("EX PROG %s %d/%d %s" % [_cur[2], done, total, label])
	var sp := _span(_cur[2])
	_bar = [sp[0] + sp[2] * clampf(float(done) / total, 0.0, 1.0), sp[1]]
	var amount := ("%d / %d" % [done, total]) if total < 100000 else ("%d%%" % int(100.0 * done / total))
	_step_text = "（%d/%d）%s…　%s%s" % [_cur[0], _cur[1], _cur[3], amount, ("　" + label) if label != "" else ""]


func _cancel() -> void:
	_free_runner()
	if _test:
		get_tree().quit(1)
		return
	if _mode == "hd":
		_mode = ""
		_ask_hd()
		return
	_ask_extract()


func _free_runner() -> void:
	if _runner:
		for c in _runner.finished.get_connections():
			_runner.finished.disconnect(c.callable)
		_runner.queue_free()   # _exit_tree 里结束提取程序 (Windows 连子进程一起)
		_runner = null
	_bar = []


# ---------------- 下载提取程序 / 放大程序 (Updater, 同苍之涛) ----------------

const DL_TEXT := {"extractor": "正在下载素材提取程序…", "esrgan": "正在下载高清放大程序…"}


func _download(kind: String, then: Callable) -> void:
	_dl_then = then
	_step_text = DL_TEXT[kind]
	_show("下载" + ("提取程序" if kind == "extractor" else "高清放大程序"), [], [["取消", func(): _upd.cancel()]])
	_bar = [0.0, float(int(_upd.info[kind].size))]
	set_meta("dl_kind", kind)
	_upd.download(kind)


func _on_dl_progress(done: int, total: int) -> void:
	if _bar.size() == 2 and has_meta("dl_kind"):
		_bar = [float(done), float(maxi(total, 1))]
		_step_text = "%s　%.1f / %.1f MB" % [DL_TEXT.get(str(get_meta("dl_kind")), "正在下载…"), done / 1048576.0, total / 1048576.0]


func _on_downloaded(ok: bool, msg: String) -> void:
	if not has_meta("dl_kind"):
		return   # 不是这里发起的下载
	var kind := str(get_meta("dl_kind"))
	remove_meta("dl_kind")
	_bar = []
	if ok:
		if kind == "extractor":
			_upd.info.extractor_needed = false
		_dl_then.call()
		return
	var back := _dl_back if _dl_back.is_valid() else route
	_dl_back = Callable()
	if msg == "已取消":
		back.call()
		return
	_show("下载", [[("提取程序" if kind == "extractor" else "高清放大程序") + "没有下载成功：", C_ERR], [msg, C_ERR, 14]],
		[["重试", func(): _download(kind, _dl_then)], ["返回", back]])


# ---------------- 生成高清素材 (提取程序 --hd 2|4 → <提取目录>_hd / _4k, 同苍之涛) ----------------

func _ask_hd() -> void:
	_mode = ""
	var gpu := "用显卡的 DirectML 计算（显卡不支持时自动改用 CPU，会慢一些）" if OS.get_name() == "Windows" else "需要支持 Vulkan 的显卡"
	var have := []
	for k in [2, 4]:
		if Game.hd_dirs.has(k):
			have.append("%dK" % k)
	var da := DirAccess.open(Game.extracted_dir.get_base_dir())
	var left := da.get_space_left() if da else 0
	var lines := [["用 Real-ESRGAN 把界面图和模型贴图放大：2K = 2 倍，4K = 4 倍（先做 2K，再放大一次）。"],
		[gpu + "，可能要几十分钟；可以随时取消，下次接着做。"], [""],
		["已生成：" + ("、".join(have) if not have.is_empty() else "无"), C_DIM, 14],
		["2K 约占 %.1fGB（过程中需要约 %dGB 空闲）；4K 再占 %.1fGB（过程中需要约 %dGB）" % [HD_SIZE_GB[2], HD_NEED_GB[2], HD_SIZE_GB[4], HD_NEED_GB[4]], C_DIM, 14],
		["生成位置：%s_hd / _4k" % Game.extracted_dir.rstrip("/\\"), C_DIM, 14],
		["磁盘剩余：%.1fGB" % (left / 1073741824.0), C_DIM, 14]]
	var buttons := []
	for k in [2, 4]:
		if left <= 0 or left >= HD_NEED_GB[k] * 1073741824:
			buttons.append(["生成 %dK" % k, _start_hd.bind(k)])
	buttons.append(["返回", _close_hd])
	_show("高清素材", lines, buttons)


func _close_hd() -> void:
	closed.emit()
	queue_free()


func _start_hd(scale: int) -> void:
	_dl_back = _ask_hd
	if _upd == null:
		_show("高清素材", [["没有更新服务器，拿不到高清放大程序。", C_ERR]], [["返回", _ask_hd]])
		return
	if _upd.info.is_empty():
		_show("高清素材", [["正在连接更新服务器…"]], [])
		_hd_waiting = true
		_upd.check()
		await _upd.checked
		_hd_waiting = false
	if _upd.pkg_needed("esrgan"):
		_download("esrgan", _run_hd.bind(scale))
	elif _upd.pkg_exe("esrgan") != "":
		_run_hd(scale)
	else:
		_show("高清素材", [["没能从更新服务器获取高清放大程序，请检查网络后再试。", C_ERR]], [["返回", _ask_hd]])


func _run_hd(scale: int) -> void:
	_mode = "hd"
	_test = false
	_cur = []
	_step_text = "正在启动…"
	_show("生成 %dK 高清素材" % scale, [], [["取消", _cancel]])
	_bar = [0.0, 1.0]
	_runner = ExtractRunner.new()
	add_child(_runner)
	_runner.step.connect(_on_step)
	_runner.sub.connect(_on_sub)
	_runner.finished.connect(_on_hd_finished.bind(scale))
	_t0 = Time.get_ticks_msec()
	var err := _runner.start_args(Game.extractor_path(),
		PackedStringArray(["--hd", str(scale), "--esrgan", _upd.pkg_exe("esrgan"), "--out", Game.extracted_dir]),
		Game.extracted_dir.path_join("hd_%dk.log" % scale))   # 不放在高清目录里: 提取程序要能整个删掉重做
	if err != "":
		_on_hd_finished(false, err, scale)


func _on_hd_finished(ok: bool, msg: String, scale: int) -> void:
	var log_path := _runner.log_path if _runner else ""
	_free_runner()
	_mode = ""
	if ok:
		Game.scan_local_hd()
		Game.set_hd(true, scale)
		Game.set_setting("video", "hd", true)
		Game.set_setting("video", "hd_res", scale)
		_show("高清素材", [["%dK 高清素材已生成，已切换到 %dK 画质。" % [scale, scale]], ["可以在「同人设定」里开关高清画质。"]], [["返回", _close_hd]])
		return
	var lines := [["没有生成成功：", C_ERR], [msg, C_ERR, 14]]
	if log_path != "":
		lines.append(["详细日志：" + log_path, C_DIM, 14])
	_show("高清素材", lines, [["重试", _run_hd.bind(scale)], ["返回", _ask_hd]])


# ---------------- 面板 (黑龙样式) ----------------

func _show(title: String, lines: Array, buttons: Array) -> void:
	_title = title
	_lines = lines
	_buttons = buttons
	_sel = 0
	_bar = []
	queue_redraw()


func _quit() -> void:
	get_tree().quit()


func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _process(_d: float) -> void:
	if _runner:
		var s := (Time.get_ticks_msec() - _t0) / 1000
		_lines = [[_step_text], [""], ["已用时 %d:%02d　（可以随时取消，下次接着做）" % [s / 60, s % 60], C_DIM, 14]]
	elif has_meta("dl_kind"):
		_lines = [[_step_text]]
	queue_redraw()


## 按钮行的位置: 面板底部一排, 每个按钮宽 = 字数 × 16 + 24
func _button_rects() -> Array:
	var ws := []
	var total := 0.0
	for b in _buttons:
		var w := float(Sw4Ui.nb(str(b[0])) * 8 + 24)
		ws.append(w)
		total += w
	total += 16.0 * maxi(ws.size() - 1, 0)
	var x := PANEL.position.x + (PANEL.size.x - total) * 0.5
	var y := PANEL.end.y - BTN_H - 18
	var out := []
	for w in ws:
		out.append(Rect2(x, y, w, BTN_H))
		x += w + 16.0
	return out


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_mpos = (e as InputEventMouseMotion).position
		var rs := _button_rects()
		for i in rs.size():
			if (rs[i] as Rect2).has_point(_mpos) and i != _sel:
				_sel = i
				Game.play_sound(0x12e)
	elif e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var rs := _button_rects()
		for i in rs.size():
			if (rs[i] as Rect2).has_point((e as InputEventMouseButton).position):
				_sel = i
				_press()
	accept_event()


func _unhandled_input(e: InputEvent) -> void:
	if _buttons.is_empty() or not is_visible_in_tree():
		return
	if e.is_action_pressed("ui_left", true) or e.is_action_pressed("ui_up", true):
		_sel = (_sel - 1 + _buttons.size()) % _buttons.size()
		Game.play_sound(0x12e)
	elif e.is_action_pressed("ui_right", true) or e.is_action_pressed("ui_down", true):
		_sel = (_sel + 1) % _buttons.size()
		Game.play_sound(0x12e)
	elif e.is_action_pressed("ui_accept"):
		_press()
	else:
		return
	get_viewport().set_input_as_handled()


func _press() -> void:
	if _sel >= 0 and _sel < _buttons.size():
		Game.play_sound(0x12f)
		(_buttons[_sel][1] as Callable).call()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1))   # 提取前没有标题背景: 黑底
	draw_rect(PANEL, BG)
	draw_rect(PANEL, FRAME, false, 1.0)
	draw_rect(PANEL.grow(-3), Color(FRAME, 0.45), false, 1.0)
	Sw4Ui.tx(self, _title, Vector2(PANEL.position.x + (PANEL.size.x - Sw4Ui.nb(_title) * 10) * 0.5, PANEL.position.y + 14), 20, C_TITLE)
	draw_line(PANEL.position + Vector2(20, 44), PANEL.position + Vector2(PANEL.size.x - 20, 44), Color(FRAME, 0.6), 1.0)
	var y := PANEL.position.y + 56
	for ln in _lines:
		var fsz: int = ln[2] if ln.size() > 2 else 16
		var col: Color = ln[1] if ln.size() > 1 else C_TEXT
		for part in _wrap(str(ln[0]), fsz, PANEL.size.x - 48):
			Sw4Ui.tx(self, part, Vector2(PANEL.position.x + 24, y), fsz, col)
			y += fsz + 6
	if _bar.size() == 2:
		var r := Rect2(PANEL.position.x + 24, maxf(y + 6, PANEL.end.y - 110), PANEL.size.x - 48, 14)
		draw_rect(r, Color8(54, 47, 45, 220))
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(float(_bar[0]) / maxf(float(_bar[1]), 0.001), 0.0, 1.0), r.size.y)), Color8(209, 168, 100))
		draw_rect(r, FRAME, false, 1.0)
	var rs := _button_rects()
	for i in rs.size():
		var br: Rect2 = rs[i]
		draw_rect(br, Color8(39, 82, 110, 160))
		draw_rect(br, Color(FRAME, 0.8), false, 1.0)
		if i == _sel:
			draw_rect(br, Color8(255, 255, 255, 100))   # 光棒 0x49a9e0(…, 0x64FFFFFF)
		var t := str(_buttons[i][0])
		Sw4Ui.tx(self, t, Vector2(br.position.x + (br.size.x - Sw4Ui.nb(t) * 8) * 0.5, br.position.y + 5), 16, C_SEL if i == _sel else C_TEXT)


## 按宽度断行 (全角占一个字号宽、半角一半, 同 Sw4Ui.tx)
func _wrap(s: String, fsz: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	var w := 0.0
	for ch in s:
		var cw := fsz * 0.5 if ch.unicode_at(0) < 0x80 else float(fsz)
		if w + cw > width and cur != "":
			out.append(cur)
			cur = ""
			w = 0.0
		cur += ch
		w += cw
	out.append(cur)
	return out
