extends Node
## 黑龙敌人死亡特效 (0x456ae4): 普通怪 → ACT 6038; 子类 0x76 (机关) → 粒子 3007; 物件号在爆炸表 → 粒子 3008。结果 SWDF PASS / FAIL
## Godot --path . res://scripts/tests/swd4_death_fx_test.tscn -- --game=swd4 --map=12103 --battle=3 --no-music --no-encounter --bg --park-mouse [--shots=目录]
var fail := 0
var shots := ""


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "Sw4DeathFx"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
	_run.call_deferred()


func _ok(c: bool, s: String) -> void:
	print(("SWDF ok   " if c else "SWDF FAIL ") + s)
	if not c:
		fail += 1


func _fx_keys(b: Node) -> Array:
	var out: Array = []
	for n in b.world_node().find_children("*", "", true, false):
		if n is FxEmitter:
			out.append("p%d" % int((n as FxEmitter).p.get("id", -1)))
		elif n is Fx:
			out.append((n as Fx).key)
	return out


var first_tick := -1   # 第一个新特效出现时, 倒下动作播到第几帧


func _kill(b: Node, u: BattleUnit) -> Array:
	var before := _fx_keys(b)
	first_tick = -1
	u.hp = 0
	b._check_down(u)
	var g := 0
	while g < 400:
		g += 1
		await get_tree().process_frame
		var now := _fx_keys(b)
		if now.size() > before.size():
			first_tick = u.actor.pose_tick if u.actor and u.actor.pose == BattleSwd4.DOWN_POSE else -1
			print("SWDF   出现于倒下动作第 %d / %d 帧" % [first_tick, u.actor.pose_len if u.actor else -1])
			await get_tree().create_timer(0.4).timeout
			return _fx_keys(b).filter(func(k): return not before.has(k))
	return []


func _run() -> void:
	var b: Node = null
	for i in 600:
		await get_tree().process_frame
		var fs := get_tree().root.find_children("*", "BattleSwd4", true, false)
		if fs.size():
			b = fs[0]
			break
	_ok(b != null, "进入黑龙战斗")
	if b == null:
		return _end()
	await get_tree().create_timer(4.0).timeout
	var es: Array = b.units.filter(func(u): return u != null and not u.party and not u.absent and not u.dead)
	_ok(es.size() >= 2, "至少两个敌人 (%d)" % es.size())
	if es.size() < 2:
		return _end()
	es[1].rec = es[1].rec.duplicate()
	var normal: Array = await _kill(b, es[0])
	print("SWDF normal %s id=%d sub=%d → %s" % [es[0].name, es[0].id, int(es[0].rec.get("sub", 0)), normal])
	if shots != "":
		get_viewport().get_texture().get_image().save_png(shots.path_join("swd4_death_6038.png"))
	_ok(normal.any(func(k): return str(k).contains("6038")), "普通怪放 ACT 6038")
	_ok(first_tick >= es[0].actor.pose_len - 2, "6038 在倒下动作播完时放")
	es[1].rec["sub"] = 0x76
	es[1].id = 0xb2
	var mech: Array = await _kill(b, es[1])
	print("SWDF boom %s → %s" % [es[1].name, mech])
	if shots != "":
		get_viewport().get_texture().get_image().save_png(shots.path_join("swd4_death_boom.png"))
	_ok(first_tick >= 0 and first_tick <= 2, "爆炸在倒下动作开头放")
	_ok(mech.has("p3007") and mech.has("p3008") and not mech.any(func(k): return str(k).contains("6038")), "机关 + 爆炸表: 粒子 3007、3008, 不放 6038")
	_end()


func _end() -> void:
	print("SWDF %s (%d fail)" % ["PASS" if fail == 0 else "FAIL", fail])
	get_tree().quit()
