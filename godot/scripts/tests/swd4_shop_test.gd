extends SceneTree
## 黑龙商店 (ShopSwd4) 买卖测试: 键盘操作买恢复类 / 买武器 (问要马上装备吗) / 钱不够 / 卖出 / 叉关闭 → SHOP4 PASS / FAIL
## godot --path godot -s res://scripts/tests/swd4_shop_test.gd -- --bg --game=swd4 --no-music --no-encounter --map=12529 [--out=截图目录]

var fails: Array = []
var _started := false
var out := ""
var f: Node


func _process(_d: float) -> bool:
	if not _started:
		_started = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--out="):
				out = a.substr(6)
		_run.call_deferred()
	return false


func _check(ok: bool, what: String) -> void:
	print("SHOP4 %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _key(k: int) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await create_timer(0.07).timeout
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await create_timer(0.07).timeout


func _shot(name: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name))


func _open(goods: Array, selling: bool):
	var sh = load("res://scripts/swd4/shop_swd4.gd").new()
	sh.goods = goods
	sh.selling = selling
	f.add_child(sh)
	await create_timer(0.3).timeout
	return sh


func _run() -> void:
	var S = root.get_node("State")
	S.reset()
	change_scene_to_file("res://scenes/field.tscn")
	await create_timer(5.0).timeout
	f = current_scene
	S.money = 1000
	S.set_flag(1, true)
	S.set_flag(2, true)
	for id in [3001, 3301]:
		S.give_item(id, -S.item_count(id))
	var goods := [3001, 3002, 3003, 3301, 3302, 3551, 3903]   # 洛阳城商店 (事件 2195) 的一部分
	var sh = await _open(goods, false)
	_check(sh._state == 1 and sh._list() == [3001, 3002, 3003], "页签 201 清单 %s" % str(sh._list()))
	await _key(KEY_ENTER)
	_check(sh._state == 2, "Enter 进清单")
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	_check(int(sh._cart.get(0, 0)) == 2 and sh._total() == 100, "草药 ×2 总价 %d" % sh._total())
	await _shot("shop_buy.png")
	await _key(KEY_ENTER)
	_check(sh._state == 3, "Enter 到按钮")
	await _key(KEY_ENTER)
	_check(S.money == 900 and S.item_count(3001) == 2 and sh._state == 3 and sh._cart.is_empty(), "买成: 钱 %d 草药 %d, 恢复类停在按钮态 (%d)" % [S.money, S.item_count(3001), sh._state])
	await _key(KEY_ESCAPE)   # 按钮 → 2
	await _key(KEY_ESCAPE)   # 2 → 1
	_check(sh._state == 1, "Esc 回页签")
	await _key(KEY_RIGHT)    # 页签 202 武器
	_check(sh._tab == 1 and sh._list() == [3301, 3302], "→ 换页签 202: %s" % str(sh._list()))
	await _key(KEY_DOWN)     # ↓ 进清单
	_check(sh._state == 2 and sh._cursor == 0, "↓ 进清单, 光标 0")
	await _key(KEY_RIGHT)
	await _shot("shop_weapon.png")
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	_check(S.money == 600 and S.item_count(3301) == 1 and sh._state == 5, "买木剑: 钱 %d, 问要马上装备吗 (状态 %d)" % [S.money, sh._state])
	await create_timer(0.2).timeout
	await _shot("shop_equip_ask.png")
	await _key(KEY_ESCAPE)
	_check(sh._state == 2 and sh._ask.is_empty(), "取消 → 状态 2")
	S.money = 100
	await _key(KEY_DOWN)   # 光标到袖剑 600
	await _key(KEY_RIGHT)
	_check(int(sh._cart.get(1, 0)) == 0 and sh._msg != "", "钱不够: 数量不加, 提示「%s」" % sh._msg)
	await create_timer(0.3).timeout
	await _shot("shop_money.png")
	await create_timer(1.0).timeout
	var got := [false, false]
	var sh1 = sh
	sh.closed.connect(func(): got[0] = true; got[1] = sh1.left)
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	_check(got[0] and not got[1], "页签状态 Esc → 回主提示 (left=false)")
	# 卖
	S.money = 0
	sh = await _open(goods, true)
	_check(sh._list() == [3001], "卖清单 (背包里 201 的) %s" % str(sh._list()))
	await _key(KEY_ENTER)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	_check(int(sh._cart.get(0, 0)) == 2 and sh._total() == 50, "卖数量不超过持有: %d 总价 %d" % [int(sh._cart.get(0, 0)), sh._total()])
	await _shot("shop_sell.png")
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	_check(S.money == 50 and S.item_count(3001) == 0, "卖出: 钱 %d 草药 %d (单价 = 50>>1)" % [S.money, S.item_count(3001)])
	# 叉关闭
	got[0] = false
	var sh2 = sh
	sh.closed.connect(func(): got[0] = true; got[1] = sh2.left)
	sh._mpos = Vector2(620, 10)
	sh._kb = false
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = root.get_viewport().get_final_transform() * Vector2(620, 10)
	Input.parse_input_event(e)
	await create_timer(0.1).timeout
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await create_timer(0.1).timeout
	_check(got[0] and got[1], "点叉直接关店 (left=true)")
	print("SHOP4 PASS" if fails.is_empty() else "SHOP4 FAIL %s" % str(fails))
	quit(0 if fails.is_empty() else 1)
