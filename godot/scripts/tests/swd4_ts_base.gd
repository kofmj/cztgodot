class_name Sw4TsTestBase
extends Node
## 黑龙天书测试共用底座。子类覆盖 _body() (用 await), 挂在 .tscn 根节点上。用法 (godot 目录):
##   Godot --path . res://scripts/tests/<测试>.tscn -- --game=swd4 --map=12001 --pos=1000,0,1000 --flags=1,2,4,9 --no-music --bg --park-mouse [--shots=目录]
## 先挂到 root (换场景不释放) → 进地图 → 开主菜单点「天書」→ 拿到 TianshuSwd4 节点 t; 用 key / click / hover 驱动, ok 断言, shot 截图。
## 输出 "<tag> ok / FAIL ... / PASS|FAIL (n fail)"

var tag := "TS4"
var fail := 0
var shots := ""
var field: Node
var t: TianshuSwd4


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "Sw4TsTest"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func ok(c: bool, s: String) -> void:
	print(("%s ok   " % tag if c else "%s FAIL " % tag) + s)
	if not c:
		fail += 1


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## 等 n 个逻辑帧 (35 / 秒)
func ticks(n: int) -> void:
	if not is_instance_valid(t):
		await wait(n / 35.0)
		return
	var t0 := t.ticks
	while is_instance_valid(t) and t.ticks < t0 + n:
		await get_tree().process_frame


func _run() -> void:
	await wait(3.0)
	field = get_tree().current_scene
	field._dbg_mouse_on = true
	field._dbg_mouse_ui = Vector2(320, 240)
	State.set_flag(9, true)
	await open_tianshu()
	await _body()
	print("%s %s (%d fail)" % [tag, "PASS" if fail == 0 else "FAIL", fail])
	get_tree().quit()


## 开主菜单 → 指令 5 天書
func open_tianshu() -> void:
	field.open_menu()
	await get_tree().process_frame
	var mm: Node = field.get_node_or_null("MainMenu")
	mm._open_page(4)
	await get_tree().process_frame
	t = field.get_node_or_null("Tianshu")
	await wait(0.5)


## 子类覆盖
func _body() -> void:
	pass


## 按一下键 (边沿 + 连发), 等 n 帧
func key(k: int, n := 2) -> void:
	t.press(k)
	await ticks(n)


## 鼠标移到 (x, y) 并左键 / 右键点一下
func click(x: float, y: float, btn := TianshuSwd4.K_LMB, n := 2) -> void:
	field._dbg_mouse_ui = Vector2(x, y)
	await ticks(1)
	t.press(btn)
	await ticks(n)


func hover(x: float, y: float, n := 2) -> void:
	field._dbg_mouse_ui = Vector2(x, y)
	await ticks(n)


func shot(name: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(shots)
	img.save_png(shots.path_join(name + ".png"))
	print("%s shot %s" % [tag, name])
