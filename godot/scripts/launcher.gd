extends Node
## 启动选择画面 (同人新增): 启动声明之后选这次玩哪一部游戏, 进去之后整局只跑这一部 (换游戏要重开程序)。
## 只有一部能选时不经过这里 (Game.after_splash 直接去标题)。上次选的那部默认停在光标上。
## 方向键 / 手柄上下 / 鼠标悬停换选项, Enter / 空格 / 手柄 A / 鼠标左键进入

var _box: Control
var _items: Array = []      # GameProfiles 的项
var _labels: Array = []
var _sel := 0
var _leaving := false
var _note: Label

const COL := Color(0.86, 0.74, 0.50)
const COL_DIM := Color(0.55, 0.52, 0.46)


func _ready() -> void:
	# 还没选游戏: 素材没加载, 用系统鼠标、不放音效 (Game.use_profile 之后才有原版光标和音效)
	var layer := CanvasLayer.new()
	layer.set_meta("no_ui_fit", true)   # 内容按视口全屏居中, 宽屏不用再偏移
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 26)
	center.add_child(_box)
	_box.add_child(_label("选 择 游 戏", Game.font_menu, 26, COL_DIM))
	_items = GameProfiles.selectable()
	var last := str(Game.get_setting("launcher", "last_game", GameProfiles.DEFAULT))
	for i in _items.size():
		var p: Dictionary = _items[i]
		var l := _label(str(p.name) + ("" if bool(p.ready) else "（制作中）"), Game.font_menu, 32, COL)
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.mouse_entered.connect(_hover.bind(i))
		l.gui_input.connect(_on_item_input.bind(i))
		_box.add_child(l)
		_labels.append(l)
		if p.id == last:
			_sel = i
	_note = _label("", Game.font_body, 16, COL_DIM)
	_box.add_child(_note)
	_refresh()
	_box.modulate.a = 0.0
	create_tween().tween_property(_box, "modulate:a", 1.0, 0.6)
	var auto := ""   # 测试: --launcher-pick=游戏 id 进画面 1 秒后自动选
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--launcher-pick="):
			auto = a.substr(16)
	for a in OS.get_cmdline_user_args():   # 测试: --launcher-shot=路径 进画面 1.5 秒后截图
		if a.begins_with("--launcher-shot="):
			await get_tree().create_timer(1.5).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(16))
			print("LAUNCHER SHOT")
	if auto != "":
		await get_tree().create_timer(1.0).timeout
		for i in _items.size():
			if _items[i].id == auto:
				_sel = i
		_refresh()
		_pick()


func _label(t: String, f: Font, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l


func _refresh() -> void:
	for i in _labels.size():
		var on := i == _sel
		var l: Label = _labels[i]
		var p: Dictionary = _items[i]
		var t := str(p.name) + ("" if bool(p.ready) else "（制作中）")
		l.text = ("◆ " + t + " ◆") if on else t
		l.add_theme_color_override("font_color", COL if on else COL_DIM)


func _hover(i: int) -> void:
	if _leaving or i == _sel:
		return
	_sel = i
	_refresh()


func _on_item_input(e: InputEvent, i: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_sel = i
		_refresh()
		_pick()


func _unhandled_input(e: InputEvent) -> void:
	if _leaving or _items.is_empty():
		return
	if e.is_action_pressed("ui_up") or e.is_action_pressed("ui_down"):
		_sel = (_sel + (1 if e.is_action_pressed("ui_down") else -1) + _items.size()) % _items.size()
		_refresh()
	elif e.is_action_pressed("ui_accept"):
		_pick()


func _pick() -> void:
	if _leaving:
		return
	var p: Dictionary = _items[_sel]
	if str(p.title_scene) == "":
		_note.text = "这一部还在制作中，暂时不能进入"
		return
	_leaving = true
	var next := Game.use_profile(str(p.id))
	Game.play_sound(Game.SFX_UI_OK)   # 选好游戏才有音效
	var tw := create_tween()
	tw.tween_property(_box, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func(): get_tree().change_scene_to_file(next))
