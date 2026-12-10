extends SceneTree
## 魔王生命上限按无符号 16 位读 (0x403b36 movzx): battle.json 里是负数的 22 个怪 → BOSSHP PASS / FAIL
## make test-boss-hp   (autoload 要等第一帧才有, 所以在 _process 里跑、用 load() 不写类型)

var _done := false


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	var B = load("res://scripts/battle/battle.gd")
	B.load_db()
	var b = B.new()
	# Battle 没进场景树 (_ready 没跑) → _world / _w 为空: _enemy_unit 建模型时 _make_actor 的 _world.add_child、
	# 首领光环 aura_setup 的 Fx.spawn(world_node()) 报空值 (以前日志里 5 条)。只测数值, 给它一个挂在 root 下的空节点放模型 / 光环
	var holder := SubViewport.new()
	root.add_child(holder)
	b._w = holder
	b._world = Node3D.new()
	holder.add_child(b._world)
	var fails := []
	var want := {2022: 42000, 2422: 16000, 2103: 64800, 2003: 36000, 2014: 1200}
	for id in want:
		var u = b._enemy_unit(id, 6, Vector3.ZERO, 0.0)
		var ok: bool = u.hp_max == want[id] and u.hp == want[id]
		print("BOSSHP %s %d %s hp_max=%d" % ["ok  " if ok else "FAIL", id, u.name, u.hp_max])
		if not ok:
			fails.append(id)
	holder.free()
	b.free()
	print("BOSSHP PASS" if fails.is_empty() else "BOSSHP FAIL %s" % str(fails))
	quit(0 if fails.is_empty() else 1)
	return false
