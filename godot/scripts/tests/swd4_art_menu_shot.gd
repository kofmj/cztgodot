extends Node
## 黑龙装备页法宝记录显示自查 (0x4b5331 / 0x4b584c): 装上法宝、预设成长记录 → 打开装备页选第 4 格截图。
## Godot --path . res://scripts/tests/swd4_art_menu_shot.tscn -- --game=swd4 --map=12001 --pos=1000,0,1000 --flags=1,2,4 --no-music --bg --park-mouse --shots=目录
## 输出 ART4M ok / FAIL / PASS

var _fail := 0
var _shots := ""


func _ok(c: bool, s: String) -> void:
	print(("ART4M ok   " if c else "ART4M FAIL ") + s)
	if not c:
		_fail += 1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (load("res://scripts/tests/swd4_art_menu_shot.gd") as GDScript).new()
		r.name = "Sw4ArtMenuShot"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, name])
	print("ART4M shot %s" % name)


func _run() -> void:
	await _wait(3.0)
	var field: Node = get_tree().current_scene
	State.give_item(3209, 1)
	State.give_item(3217, 1)
	field.open_menu()
	await _wait(1.5)
	var mm: Node = field.get_node_or_null("MainMenu")
	mm.page = 0
	mm.sub = null
	mm._open_page(1)
	await _wait(1.0)
	var eq = mm.sub
	# 装上 3209 到第 4 格 (走菜单的换装 0x4b6d40: 0x470600(3209, 0, 0, 1) 登记)
	eq._equip(eq._member(), 4, 3209)
	_ok(not Sw4Artifact.find(3209).is_empty(), "换装登记成长记录 (0x4b6f27)")
	var n: Dictionary = Sw4Artifact.find(3209)
	n.lv = 3
	n.exp = 456
	eq.slot = 4
	await _wait(0.8)
	await _shot("equip_art_lv3")
	# 第 5 格: 连锁客栈卡, 预设加值生命 +20 → 卸下 / 装上时上限减 / 加
	var m: int = eq._member()
	eq._equip(m, 5, 3217)
	var n2: Dictionary = Sw4Artifact.find(3217)
	n2.hp = 20
	var hp0 := int(State.member(m).hp_max)
	eq._equip(m, 5, 0)
	_ok(int(State.member(m).hp_max) == hp0 - 20, "卸下: 生命上限 −20")
	eq._equip(m, 5, 3217)
	_ok(int(State.member(m).hp_max) == hp0, "装上: 生命上限 +20")
	eq.slot = 5
	await _wait(0.8)
	await _shot("equip_art_new")
	print("ART4M %s (%d fail)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	get_tree().quit()
