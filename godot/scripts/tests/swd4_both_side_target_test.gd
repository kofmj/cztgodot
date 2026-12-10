extends Node
## 黑龙「敌我都能选」的攻击法术 (初阳温火 5304 / 寒冰蚀骨 5308, x7d2_f6 = 1) 初始光标停在敌人 (0x476a5a–0x476aec),
## 不会停在客串队友 (屈娴) 身上。结果 BOTH PASS / FAIL
## Godot --path . res://scripts/tests/swd4_both_side_target_test.tscn -- --game=swd4 --map=12103 --battle=3 --flags=3 --auto-battle --no-music --no-encounter --bg --park-mouse
var fail := 0


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "BothSide"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	_run.call_deferred()


func _ok(c: bool, s: String) -> void:
	print(("BOTH ok   " if c else "BOTH FAIL ") + s)
	if not c:
		fail += 1


func _run() -> void:
	var b: Battle = null
	for i in 900:
		await get_tree().process_frame
		var fs := get_tree().root.find_children("*", "Battle", true, false)
		if fs.size():
			b = fs[0]
			break
	_ok(b != null, "进入战斗")
	if b == null:
		return _end()
	await get_tree().create_timer(2.0).timeout
	var hero: BattleUnit = null
	var guest: BattleUnit = null
	for x in b.units:
		if x and x.party and not x.guest and hero == null:
			hero = x
		if x and x.party and x.guest:
			guest = x
	_ok(hero != null and guest != null, "有主角和客串队友 (%s / %s)" % [hero.name if hero else "-", guest.name if guest else "-"])
	if hero == null or guest == null:
		return _end()
	for id in [5304, 5308]:
		var r := Battle.obj(id)
		var ts: Array = await b._targets_for(hero, r)
		var t: BattleUnit = ts[0] if ts.size() else null
		_ok(t != null and not t.party, "%s 第一个目标是敌人 (%s)" % [r.get("name", id), t.name if t else "无"])
	_end()


func _end() -> void:
	print("BOTH %s (%d fail)" % ["PASS" if fail == 0 else "FAIL", fail])
	get_tree().quit()
