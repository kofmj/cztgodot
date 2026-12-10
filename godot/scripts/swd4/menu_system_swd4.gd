class_name Sw4MenuSystem
extends RefCounted
## 黑龙主菜单「系統」页 (页号 [0xcaf8ac] = 7)。规格 scratchpad/mmenu/system/spec.md
##   init 0x4bf070 / 输入 0x4bf8c0 / 绘制 0x4bfea0; 背景 ACT 9011 动作 6 由框架画 (0x4b3330)
##   页签 [0xcb209c] 0 存檔 / 1 讀檔 / 2 設定 / 3 離開; 状态 [0xcb20a0] 0 选页签 / 3 设定编辑 / 4 离开确认
##   「設定」面板 (0x4bef80 / 0x4bf1b0 / 0x4bffb0) 用共用的 SettingsSwd4 (标题设定同一套): 本页只管页签栏与状态切换。
##   离开系统页 (0x4bf100) → SettingsSwd4.apply_flags(); 关主菜单 (0x4b2403) → SettingsSwd4.save_cfg()

const TAB_ACT := 9067
## 0x516d80 (%B = 选项; 与事件对话框同一套)
const QUIT_TEXT := "確定要離開嗎? %B離開遊戲. / %B取消.%Q"

var menu: MainMenuSwd4
var tab := 0            # [0xcb209c]
var state := 0          # [0xcb20a0]
var quitting := false   # [0xcb20a4]
var show_tabs := true   # [0xcb20b4]
var bounce := Sw4MenuJizai.Bounce.new(4.0)   # 0xcaf8e0 (底 4、初速 3、重力 0.5)
var settings: SettingsSwd4
var _ask := {}          # 离开确认框 (Dialog.tip_layout)
var _busy := false      # 存 / 读档画面开着 (原版模式 2 / 3)
var _lmb_prev := false


## 0x4bf070
func _init(m: MainMenuSwd4) -> void:
	menu = m
	bounce.started = false
	tab = 0
	state = 0
	quitting = false
	menu.hint = 0
	show_tabs = true
	settings = SettingsSwd4.new()   # 0x4bef80 建滑杆 (三根: 訊息速度 0..100 / 音樂 0..128 / 音效 0..128)
	settings.ingame = true
	settings.active = false
	settings.sel = 0                # [0xcb20a8]
	settings.visible = false
	menu.add_child(settings)
	settings.exited.connect(_on_settings_exit)


func _free_settings() -> void:
	if is_instance_valid(settings):
		settings.queue_free()
	settings = null


## 状态 3 取消 (0x4bf1b0): 音效 0x130 已由 SettingsSwd4 播, 回状态 0
func _on_settings_exit() -> void:
	state = 0
	if settings:
		settings.active = false


## 0x4bf100: 离开系统页 (状态 0 取消), 按设定套用旗标
func _leave() -> void:
	tab = 0
	state = 0
	quitting = false
	show_tabs = false
	SettingsSwd4.apply_flags()   # 旗标 38 (任務提示) / 41 (影子關閉)
	# 原版另设 [0xac590e] 并对演员 0xac5878 调 0x436d60 (影子 ACT): 那个演员是什么未确认, 不做
	_free_settings()


## 点了别的指令 (框架 _open_cmd 前调)。原版点别的指令时是否走 0x4bf100 未确认; 照任务约定在此套用旗标
func on_leave() -> void:
	SettingsSwd4.apply_flags()
	_free_settings()


## 关主菜单 (0x4b2403 写设定)
func on_close() -> void:
	SettingsSwd4.save_cfg()
	_free_settings()


# ---------------- 输入 0x4bf8c0 ----------------

func tick() -> void:
	if _busy:
		return
	if settings:
		settings.visible = tab == 2
	var lmb := menu.edge(MainMenuSwd4.K_LMB)
	if state == 3:   # 设定编辑时鼠标键被 SettingsSwd4 吃掉: 直接读按钮状态判页签点击
		var now := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		lmb = now and not _lmb_prev
		_lmb_prev = now
	else:
		_lmb_prev = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var confirm := false
	# 3.1 鼠标
	if not menu.kb and state != 4:
		for i in 4:
			if not menu.in_rect(120, 4, 146 + 26 * i, 36):
				continue
			menu.hint = i
			if lmb:
				Game.play_sound(0x131)
				if i == tab:
					confirm = true
				bounce.started = false
				tab = i
				state = 0
				if settings:
					settings.active = false
					settings.sel = 0
					settings.call("_end_drag")
				menu.msg_close()
				lmb = false
			break
		if state == 0 and tab == 2 and lmb and settings:
			if settings.try_enter(menu.mouse()):
				state = 3
				settings.active = true
	if settings:
		settings.visible = tab == 2
	match state:
		0:
			_tick_tabs(confirm)
		3:
			bounce.y = 4.0   # [0xcaf904] = 4.0 (停跳); 输入交给 SettingsSwd4 (0x4bf1b0)
		4:
			_tick_quit()


## 3.2 状态 0
func _tick_tabs(confirm: bool) -> void:
	if menu.rep(MainMenuSwd4.K_LEFT) or menu.rep(MainMenuSwd4.K_RIGHT):
		Game.play_sound(0x131)
		tab = posmod(tab + (-1 if menu.rep(MainMenuSwd4.K_LEFT) else 1), 4)
		bounce.started = false
		menu.hint = tab
	# Enter / 空格 0x466cb0 (按下或按住时每 3 帧一次; 按住的相位未确认) 或 ↓ (0x476f30)
	var held_ok := (menu.held(MainMenuSwd4.K_ENTER) or menu.held(MainMenuSwd4.K_SPACE)) and menu.ticks % 3 == 0
	if confirm or menu.edge(MainMenuSwd4.K_ENTER) or menu.edge(MainMenuSwd4.K_SPACE) or held_ok or menu.rep(MainMenuSwd4.K_DOWN):
		_confirm()
		return
	if menu.rep(MainMenuSwd4.K_RMB) or menu.rep(MainMenuSwd4.K_CTRL) or menu.rep(MainMenuSwd4.K_ESC):
		Game.play_sound(0x130)
		_leave()
		menu.page = 0
		menu.sub = null


## 第 2 节 (0x4bfb1c)
func _confirm() -> void:
	match tab:
		0:
			if menu.field and menu.field.has_method("map_flags") and int(menu.field.map_flags()) & 0x10:   # [0xac4e12] & 0x10
				Game.play_sound(0x135)
				menu.msg_close()
				menu.say("現在不能存檔!!", 320, 120, 0x64)
				return
			# 原版先把开菜单时备份的镜头 0xa3a210 拷回 0xac0c38 (0x4bfc68): 我们的菜单不动地图镜头, 不需要
			Game.play_sound(0x12f)
			_screen("save")   # 0x4a5770(0x10000000, 0, 0)
		1:
			Game.play_sound(0x12f)
			_screen("load")   # 0x4a6bc0(0x10000000, 0, 0)
		2:
			Game.play_sound(0x12f)
			state = 3   # [0xcb1950] / [0xcb20ac] = 3、[0xcb20b0] = 0: 用途未确认
			if settings:
				settings.active = true
		3:
			Game.play_sound(0x12f)
			quitting = true
			state = 4
			Game.cancel_lock = 1   # 0x48d700(1): [0xa35bb8] = 1
			_ask = Dialog.tip_layout(QUIT_TEXT, Vector2(144 + 370 / 2.0, 100 + 64 / 2.0))   # 0x48d080(144,100,370,64): 参数按 x,y,w,h 取中心, 未核对
			_ask.sel = 0
			menu.warp(Vector2(376, 136))


## 存 / 读档画面: 退出 (参数 0) 后模式回 1, 菜单页号仍 7、状态仍 0 → 直接回系统页
func _screen(mode: String) -> void:
	_busy = true
	var s := SaveLoadScreen.new()
	s.mode = mode
	s.thumb = menu.field.menu_thumb if menu.field else null
	s.field = menu.field
	menu.add_child(s)
	var loaded: bool = await s.closed
	if loaded:
		menu.get_tree().change_scene_to_file("res://scenes/field.tscn")
		return
	_busy = false
	state = 0


## 3.4 状态 4: 0x48d230 等对话框结束 (r = 选中项 0 起, 取消 −1)
func _tick_quit() -> void:
	var pick := -99
	if menu.rep(MainMenuSwd4.K_LEFT) or menu.rep(MainMenuSwd4.K_UP):
		_ask.sel = maxi(int(_ask.sel) - 1, 0)
		Game.play_sound(0x12e)
	elif menu.rep(MainMenuSwd4.K_RIGHT) or menu.rep(MainMenuSwd4.K_DOWN):
		_ask.sel = mini(int(_ask.sel) + 1, 1)
		Game.play_sound(0x12e)
	elif menu.edge(MainMenuSwd4.K_ENTER) or menu.edge(MainMenuSwd4.K_SPACE):
		pick = int(_ask.sel)
	elif menu.edge(MainMenuSwd4.K_RMB) or menu.edge(MainMenuSwd4.K_CTRL) or menu.edge(MainMenuSwd4.K_ESC):
		pick = -1
	elif menu.edge(MainMenuSwd4.K_LMB):
		for k in (_ask.hits as Array).size():
			if (_ask.hits[k] as Rect2).has_point(menu.mouse()):
				pick = k
	if not menu.kb:
		for k in (_ask.hits as Array).size():
			if (_ask.hits[k] as Rect2).has_point(menu.mouse()):
				_ask.sel = k
	if pick == -99:
		return
	_ask = {}
	SettingsSwd4.save_cfg()   # 0x499740 (原版写 User.cfg; 这里写 settings.cfg)
	Game.cancel_lock = 0      # 0x48d700(0)
	quitting = false
	if pick == 0:   # [0xac3dc4] = 1 → 主循环末尾 0x49c561 再存一次设定并结束程序
		menu.get_tree().quit()
		return
	state = 0


func tick_anim() -> void:
	if state == 0 and show_tabs:
		bounce.step()


# ---------------- 绘制 0x4bfea0 ----------------

func draw(ci: CanvasItem) -> void:
	if show_tabs:   # 0x4bfee0(120, 4)
		for i in 4:
			if i != tab:
				Sw4Ui.act(ci, TAB_ACT, i, Vector2(120 + 26 * i, 4))
		Sw4Ui.act(ci, TAB_ACT, tab + 4, Vector2(120 + 26 * tab, int(bounce.y)))
	MainMenuSwd4.draw_hint(ci, 29 + menu.hint)   # 每帧都画
	# 页签 2: 设定面板由 SettingsSwd4 (菜单的子节点) 自己画; 0x483440(4) 设镜头类型的用途未确认, 不做
	if not _ask.is_empty():
		Dialog.draw_tip_layout(ci, _ask, int(_ask.sel))
