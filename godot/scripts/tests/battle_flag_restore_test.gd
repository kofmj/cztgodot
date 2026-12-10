extends Node
## PR #16 #12: 战斗节点一加进场景 (_ready 期间) 开场招式脚本就置 8051; 战后要还原成开战前的值, 不能把地图冻住。
## 结果 FLAGR PASS / FAIL
## Godot --path . res://scripts/tests/battle_flag_restore_test.tscn -- --game=swd4 --map=… --auto-battle --no-music --bg --park-mouse


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "FlagRestore"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


var _b: Battle = null
var _gone := false


func _on_added(n: Node) -> void:
	if n is Battle and _b == null:
		_b = n
		n.ready.connect(func(): State.set_flag(8051, true); print("FLAGR ready, set 8051"), CONNECT_ONE_SHOT)
		n.tree_exited.connect(func(): _gone = true)


func _run() -> void:
	for i in 300:
		await get_tree().process_frame
	var f := get_tree().current_scene
	State.set_flag(8051, false)
	get_tree().node_added.connect(_on_added)
	f.start_battle(41)
	get_tree().node_added.disconnect(_on_added)
	var b: Battle = _b
	print("FLAGR after start 8051=%s" % State.test_flag(8051))
	if b:
		await get_tree().create_timer(2.0).timeout
		for u in b.units:
			if u and not u.party and not u.absent:
				u.hp = 0
				b._check_down(u)
		b.locked = false
		b._check_end()
		var t0 := Time.get_ticks_msec()
		while is_instance_valid(b) and Time.get_ticks_msec() - t0 < 60000:
			await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	var ok := _gone and not State.test_flag(8051)
	print("FLAGR ended=%s 8051=%s" % [_gone, State.test_flag(8051)])
	print("FLAGR %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit()
