extends Node
## PR #16 #18: 黑龙对白里的物品名 (%I / 宝箱「得到…」) 要显示名字, 不是编号。结果 INAME PASS / FAIL
## Godot --path . res://scripts/tests/swd4_item_name_test.tscn -- --game=swd4 --map=12199 --pos=10796,484,10040 --flags=1,2,4,9 --no-music --bg --park-mouse


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "ItemName"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _run() -> void:
	for i in 120:
		await get_tree().process_frame
	var f := get_tree().current_scene
	var got: Array = [f.dialog.item_name(3001), f.dialog.item_name(3002), f.dialog.item_name(3003)]
	print("INAME %s" % str(got))
	print("INAME %s" % ("PASS" if got == ["草药", "跌打药酒", "鹿茸膏"] else "FAIL"))
	get_tree().quit()
