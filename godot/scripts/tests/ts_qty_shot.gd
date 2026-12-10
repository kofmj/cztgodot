extends Node
## 苍之涛天书「生产数量」框截图 (核对 - / + 之间的数字)
## Godot --path . res://scripts/tests/ts_qty_shot.tscn -- --map=12204 --pos=1000,230,500 --flags=1,2,9 --ts-init --no-music --bg --park-mouse --shots=目录
var shots := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "TsQtyShot"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	var field := get_tree().current_scene
	field.open_menu()
	await get_tree().create_timer(0.5).timeout
	var mm: MainMenu = field.get_node("MainMenu")
	mm._sub = MenuTianshu.new(mm)
	mm.page = "tianshu"
	await get_tree().create_timer(0.5).timeout
	var t: MenuTianshu = mm._sub
	t.sel = 1   # --ts-init 第 2 幢是 type 8 工房
	t._house_action(0)
	await get_tree().create_timer(0.5).timeout
	State.money = 99999
	State.metal = 999
	State.wood = 999
	State.coal = 999
	var p: TianshuProd = t.prod
	p.state = 1
	p.qty = 7
	p.making = 1
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join("ts_qty.png"))
	print("TSQTY shot")
	get_tree().quit()
