extends SceneTree
## make test-guishen-upgrade 的启动脚本: 进地图 (field.tscn, 参数同命令行) 后挂上 guishen_upgrade_test.gd

var _n := 0


func _process(_d: float) -> bool:
	_n += 1
	if _n == 1:
		change_scene_to_file("res://scenes/field.tscn")
	elif _n == 5 and current_scene:
		var t: Node = load("res://scripts/tests/guishen_upgrade_test.gd").new()
		t.set("field", current_scene)
		current_scene.add_child(t)
	return false
