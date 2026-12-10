extends Node
## 黑龙地上物品测试 (field 收到 --ground-item-test 时挂上): 需同时给 --game=swd4 --map=12101 --auto-advance=0.05 --no-encounter
## 墨家大寨瞭望台的物品 4032 (ACT 30 动作 14, 标志 0x6c4 = 调查型 0x400 + 0x200, 事件 4032: 煤炭 +10 → hide_actor 4032)
## 1. 鼠标左键点物品 (0x4ad3da 点击拾取: 不看 0x200 / 旗标 8010, 水平距离 ≤ 350) → 拿到煤炭、物品隐藏
## 2. 恢复后空格调查 (0x47c770 同款) → 拿到煤炭、物品隐藏、挂点粒子全部停发
## 3. 光标悬停 (0x4acc4f) 仍按原版跳过 0x200 的物品 (光标不变成手)
## 4. 换图再回来物品仍隐藏
## 另: 太远 (> 350) 点击不拿
## 结果打印 GI PASS / GI FAIL

var field: Node
var fails: Array = []
const ID := 4032


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("GI %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _idle() -> void:
	await get_tree().create_timer(0.2).timeout
	while field.busy or not field.dialog.windows.is_empty():
		await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout


## 物品当前动作包围盒中心在视口里的位置 (点击用)
func _vp_of(a: FieldActor) -> Vector2:
	var bb: Array = a.meta.get("poses", {}).get(str(a.pose), {}).get("bbox", [])
	var c := Vector3((bb[0] + bb[3]) * 0.5, (bb[1] + bb[4]) * 0.5, (bb[2] + bb[5]) * 0.5) * 0.01
	return Game.ui_warp(field.screen_pos(a.global_transform * c))


func _stand_near(a: FieldActor, d: float) -> void:
	field.player.set_game_pos(a.gpos + Vector3(0, 0, -d))
	field.player.face_point(a.gpos)
	await get_tree().create_timer(0.3).timeout


func _emitting(a: FieldActor) -> int:
	var n := 0
	for h in a._er_ems.values():
		if is_instance_valid(h[0]) and (h[0] as FxEmitter).emitting:
			n += 1
	for em in a._er_frozen:
		if is_instance_valid(em) and (em as FxEmitter).emitting:
			n += 1
	return n


## 恢复: 清掉记录里的隐藏, 换图再回来重新生成 (show_actor 是否重放 ER 不在本测试范围)
func _reset() -> FieldActor:
	var back: Vector3 = field.player.gpos
	await field.change_map(12103, Vector3.ZERO, 0.0)
	await get_tree().create_timer(0.5).timeout
	State.actor_rec(ID).hidden = false   # 离开地图时 _save_actors 才写记录, 所以在别的图里改
	await field.change_map(12101, back, 0.0)
	await get_tree().create_timer(1.0).timeout
	return field.actor(ID)


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	while field.busy:
		await get_tree().process_frame
	var a: FieldActor = field.actor(ID)
	_check(a != null and a.pose == 14 and not a.hidden, "物品 %d 已生成 (动作 14, 未隐藏)" % ID)
	if a == null:
		_done()
		return
	await get_tree().create_timer(0.5).timeout
	await _stand_near(a, 150)
	await _shot("before")
	_check(_emitting(a) > 0, "物品有挂点粒子在发射 (%d)" % _emitting(a))
	# 悬停: 原版 0x4acc4f 跳过 0x200 (旗标 8010 是开发键)
	await _stand_near(a, 150)
	_check(field.pick_actor(field.screen_pos(a.global_transform * Vector3(0, 0.4, 0))) == null, "光标悬停不指到 0x200 物品 (原版如此)")
	# 太远: 水平距离 > 350 不拿
	await _stand_near(a, 500)
	var c0: int = State.coal
	field._click_actor(_vp_of(a))
	await _idle()
	_check(State.coal == c0 and not a.hidden, "距离 500 点击不拿 (煤炭 %d → %d)" % [c0, State.coal])
	# 鼠标点击拾取
	await _stand_near(a, 150)
	c0 = State.coal
	field._click_actor(_vp_of(a))
	await _idle()
	_check(State.coal == c0 + 10, "鼠标点击拾取: 煤炭 +10 (%d → %d)" % [c0, State.coal])
	_check(a.hidden and not a.visible, "鼠标拾取后物品隐藏")
	_check(_emitting(a) == 0, "鼠标拾取后挂点粒子全部停发 (%d)" % _emitting(a))
	await _shot("after_click")
	# 空格调查拾取
	a = await _reset()
	_check(a != null and not a.hidden and _emitting(a) > 0, "换图重进后物品恢复、粒子在发射")
	if a == null:
		_done()
		return
	await _stand_near(a, 60)
	c0 = State.coal
	field._investigate()
	await _idle()
	_check(State.coal == c0 + 10, "空格拾取: 煤炭 +10 (%d → %d)" % [c0, State.coal])
	_check(a.hidden and not a.visible, "空格拾取后物品隐藏")
	await get_tree().create_timer(1.0).timeout
	await _shot("after_space")
	_check(_emitting(a) == 0, "空格拾取 1 秒后挂点粒子全部停发 (%d)" % _emitting(a))
	# 换图再回来
	var back: Vector3 = field.player.gpos
	await field.change_map(12103, Vector3.ZERO, 0.0)
	await get_tree().create_timer(0.5).timeout
	await field.change_map(12101, back, 0.0)
	await get_tree().create_timer(1.0).timeout
	var b: FieldActor = field.actor(ID)
	_check(b == null or (b.hidden and not b.visible), "换图回来物品仍隐藏")
	_check(b == null or _emitting(b) == 0, "换图回来没有粒子")
	_done()


func _shot(nm: String) -> void:
	var dir := OS.get_environment("GI_SHOT_DIR")
	if dir == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img:
		img.save_png(dir.path_join(nm + ".png"))


func _done() -> void:
	print("GI %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
	get_tree().quit()
