extends Node
## 实际画面里的键盘模式 / 鼠标 / 结算验收 (field 收到 --screen-kb-test=<用例> 时挂上; make test-screen-kb, 要窗口: --bg --park-mouse)
## 真实鼠标停在屏幕外: 悬停读注入的位置 (Battle.dbg_mouse / field._dbg_mouse_ui / Dialog.dbg_mouse), 移动 / 点击用模拟事件。
## 苍之涛:
##   ring  战场 2: 指令环 (0x44ce3b) 按当前方向 = 确认、键盘模式时鼠标停在别的格上不抢 (0x44d1d1)、按鼠标键清掉并点中;
##         掉落 (0x45aa24) 还站着的也掷、逃跑的不掷; FIGTALK 0x96 (0x45cb95) 不打倒敌人就胜利、经验 0、胜利姿势 0x23
##   fv2   战场 2: FIGTALK 0x97 (0x45cb64) 胜利姿势 0xf (0x44314f)、不掷掉落
##   shop  商店 (0x45d688): ↑↓ 置键盘模式; 键盘模式时按钮悬停 / 页签点击都不看; 鼠标动了才恢复
##   itempop 物品页页签布局 / 悬停提示 / 「使用 丢弃」小窗 / 丢弃确认 / 整理 (0x487860 / 0x488f64 / 0x48977e)
##   menu  主菜单物品页 (0x487b14) / 装备页 (0x4806ad / 0x48036b / 0x480611): 悬停改选中、点一下 = 选中 + 确认、键盘模式不悬停、箭头按住
## 黑龙 (--game=swd4):
##   swring 战场 3: 指令十字同方向 = 确认 只认方向键 (含连发), 小键盘不确认 (0x472019)
##   swflee 战场 3: R 逃跑 (0x47240f) 不能逃时不置键盘模式, 能逃时置; 掉落 (0x47dac0) 还站着的也掷、逃跑的不掷、0x10000000 不掷
##   swask  主菜单 / 召唤 / 大地图 的询问框 (0x48d380): 点在按钮外不确认、键盘模式时点按钮也不确认、鼠标动了悬停 + 点按钮确认、
##          右键 (0x48d45f) 在非键盘模式时取消、键盘模式时不取消
## 输出 SKB ok / FAIL, 最后 SKB PASS / FAIL

var field: Node
var mode := ""
var _fail := 0
var _bt: Battle


func _ok(c: bool, what: String) -> void:
	print("SKB %s %s" % ["ok  " if c else "FAIL", what])
	if not c:
		_fail += 1


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _key(k: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k as Key
		e.physical_keycode = k as Key
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


var _mp := Vector2(-1000, -1000)


## 只改悬停读到的位置 (鼠标「一直停在那里」, 不发移动事件)
func _place(p: Vector2) -> void:
	_mp = p
	if _bt and is_instance_valid(_bt):
		_bt.dbg_mouse = p
	Dialog.dbg_mouse = p
	field._dbg_mouse_on = true
	field._dbg_mouse_ui = p


func _move(p: Vector2) -> void:
	var from := _mp
	_place(p)
	var e := InputEventMouseMotion.new()
	e.position = Game.ui_warp(p)
	e.global_position = e.position
	e.relative = p - from if from != p else Vector2(1, 0)
	e.set_meta("syn", true)   # 测试注入 (--park-mouse 时 Game 只认带这个标记的移动)
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


func _btn(b: int, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b as MouseButton
	e.pressed = down
	e.position = Game.ui_warp(_mp)
	e.global_position = e.position
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


## 按一下 (按住 0.1 秒, 和真人点击差不多; 黑龙界面按 35 帧 / 秒的逻辑帧看按键状态)
func _press(b: int) -> void:
	await _btn(b, true)
	await _wait(0.1)
	await _btn(b, false)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--screen-kb-test="):
			mode = a.substr(17)
	print("SKB mode=%s" % mode)
	while field.player == null or field.busy:
		await get_tree().process_frame
	await _wait(0.5)
	Game.kb_mode = false
	_place(Vector2(-1000, -1000))
	match mode:
		"ring", "fv2":
			await _ring_case()
		"shop":
			await _shop_case()
		"menu":
			await _menu_case()
		"itempop":
			await _itempop_case()
		"swflee":
			await _swflee_case()
		"swring":
			await _swring_case()
		"swask":
			await _swask_case()
		_:
			_ok(false, "未知用例 %s" % mode)
	_end()


func _end() -> void:
	Dialog.dbg_mouse = null
	field._dbg_mouse_on = false
	print("SKB %s mode=%s" % ["PASS" if _fail == 0 else "FAIL", mode])
	get_tree().quit(0 if _fail == 0 else 1)


func _start_battle(bf: int) -> bool:
	field._encounter(bf)
	var t0 := Time.get_ticks_msec()
	while _bt == null and Time.get_ticks_msec() - t0 < 20000:
		for c in field.get_children():
			if c is Battle:
				_bt = c
		await get_tree().process_frame
	_place(_mp)
	return _bt != null


func _wait_ring(limit := 30.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < limit * 1000.0:
		if _bt.dialog.windows.size():
			_bt.dialog.advance()
		if not _bt.hud._ring.is_empty() and float(_bt.hud._ring.t) > 0.3:
			return true
		await get_tree().process_frame
	return false


## 单位的掉落记录换成 100% (拷贝, 不改数据库)
func _drop100(u: BattleUnit) -> int:
	u.rec = u.rec.duplicate(true)
	if State.is_swd4():
		u.rec["drop_id"] = 3001 if int(u.rec.get("drop_id", 0)) == 0 else int(u.rec.drop_id)
		u.rec["drop_rate"] = 100
		return int(u.rec.drop_id)
	var d: Array = u.rec.get("drops", [[0, 0], [0, 0], [0, 0]])
	var iid := int(d[0][1]) if int(d[0][1]) else 3301
	d[0] = [100, iid]
	u.rec["drops"] = d
	return iid


func _ring_case() -> void:
	_ok(await _start_battle(2), "战场 2 开打")
	_ok(await _wait_ring(), "指令环出现")
	var h: BattleHud = _bt.hud
	var s0 := int(h._ring.sel)
	_ok(s0 == 0, "开环选中第 0 格 (上)")
	# 1) 方向键选另一格 → 键盘模式; 鼠标停在第 0 格上 (不动) → 不抢
	var other := 1 if h._usable(1) else (2 if h._usable(2) else 3)
	var keys := [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
	await _key(keys[other])
	_ok(int(h._ring.sel) == other and Game.kb_mode, "方向键选第 %d 格, 进入键盘模式" % other)
	var p0: Vector2 = BattleHud.RING_MAIN[0] + Vector2(33, 33) + Vector2(h._R(), 0)
	_place(p0)
	await _wait(0.3)
	_ok(not h._ring.is_empty() and int(h._ring.sel) == other, "键盘模式: 鼠标停在第 0 格上不抢 (0x44d1d1 整段跳过)")
	# 2) 按上 → 选中第 0 格 (还没确认); 再按上 = 按当前方向 → 确认 (0x44cfa0)
	_place(Vector2(-1000, -1000))
	await _key(KEY_UP)
	_ok(not h._ring.is_empty() and int(h._ring.sel) == 0, "↑ 先选中第 0 格, 指令环还在")
	await _key(KEY_UP)
	await get_tree().process_frame
	_ok(h._ring.is_empty(), "再按 ↑ (当前方向) → 确认, 指令环收起")
	_ok(Game.kb_mode, "按方向确认也置键盘模式")
	# 退回指令环 (选目标时 Esc)
	await _wait(0.3)
	await _key(KEY_ESCAPE)
	_ok(await _wait_ring(10.0), "Esc 回到指令环")
	# 4) 掉落 0x45aa24: 敌方槽全掷 (还站着的也掷), 逃跑的不掷; 0x10000000 (0x97) 整段跳过
	var e: BattleUnit = _bt.units[6]
	var iid := _drop100(e)
	_bt.rewards.items = []
	_bt._roll_drops()
	_ok(_bt.rewards.items == [iid], "还站着的敌人也掷掉落 (100%% → %d)" % iid)
	e.fled = true
	_bt.rewards.items = []
	_bt._roll_drops()
	_ok(_bt.rewards.items.is_empty(), "逃跑的敌人不掷 (0x43d35c 清 +0x13c4)")
	e.fled = false
	_bt.rewards.items = []
	e.hp_max = 999999
	e.hp = e.hp_max   # 点中「攻击」后可能真的出手: 别让它被打倒
	# 3) 键盘模式下鼠标停在第 0 格上按左键: 0x44d227 清掉键盘模式, 同一帧悬停 + 点中 → 确认第 0 格
	await _key(keys[other])
	_ok(Game.kb_mode and int(h._ring.sel) == other, "再进键盘模式 (第 %d 格)" % other)
	_place(p0)
	await _wait(0.2)
	await _press(MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_ok(not Game.kb_mode, "按左键清掉键盘模式")
	_ok(h._ring.is_empty(), "同一下点中第 0 格 → 确认")
	# 点中后会去选目标 / 出手 (只有一个敌人时这一下也可能直接选中目标): 等这一回合做完再测强制胜利
	_place(Vector2(-1000, -1000))
	var t1 := Time.get_ticks_msec()
	while h._ring.is_empty() and _bt.result == "" and Time.get_ticks_msec() - t1 < 20000:
		if _bt.dialog.windows.size():
			_bt.dialog.advance()
		if not h._gl.is_empty() or h.awaiting_input():
			await _key(KEY_ENTER)
		await _wait(0.2)
	# 5) 强制胜利
	var exp0 := int(_bt.rewards.exp)
	var two := mode == "fv2"
	_bt._force_victory(two)
	await _wait(1.5)
	_ok(_bt.result == "win", "FIGTALK 0x%x → 胜利 (result=%s)" % [0x97 if two else 0x96, _bt.result])
	_ok(not e.dead and e.hp > 0, "敌人没有被打倒 (以前 0x96 把活着的都打倒)")
	_ok(int(_bt.rewards.exp) == exp0, "没有倒下 → 不加经验 (exp=%d)" % int(_bt.rewards.exp))
	_ok(not _bt.hud_panel, "状态栏隐藏 (0x4515ce(0))")
	if two:
		_ok(not _bt.rewards.items.has(iid), "0x97: 不掷掉落 (0x45aa29)")
	else:
		_ok(_bt.rewards.items.has(iid), "0x96: 结算时还站着的敌人照样掷掉落")
	var want := 0xf if two else 0x23
	for u in _bt.units:
		if u and u.party and not u.dead and not u.summon and u.actor and u.actor.has_pose(want):
			_ok(u.actor.pose == want, "%s 胜利姿势 0x%x (pose=0x%x)" % [u.name, want, u.actor.pose])
			break


func _shop_case() -> void:
	var sh := Shop.new()
	sh.goods = [3301, 3302, 3101]
	field.add_child(sh)
	await _wait(0.8)
	_place(Vector2(-1000, -1000))
	await _key(KEY_DOWN)
	_ok(Game.kb_mode, "商店 ↓ 置键盘模式 (0x45dc44)")
	# 键盘模式: 鼠标停在「确定」按钮上 → 不悬停; 点页签 → 不换页
	_place(Vector2(445 + 22, 442 + 15))
	await _wait(0.2)
	_ok(not sh._btn_hover, "键盘模式: 按钮不悬停 (0x45e36d 跳过)")
	var tab0 := int(sh._tab)
	_place(Vector2(150 + 30 * 2 + 15, 4 + 16))
	await _press(MOUSE_BUTTON_LEFT)
	_ok(int(sh._tab) == tab0, "键盘模式: 点页签不换页 (0x45d759 跳过), 点击也不退出键盘模式")
	_ok(Game.kb_mode, "商店没有「按下鼠标键就清」")
	# 鼠标动了 → 退出键盘模式, 悬停生效
	await _move(Vector2(445 + 22, 442 + 15))
	await _wait(0.2)
	_ok(not Game.kb_mode and sh._btn_hover, "鼠标动了: 退出键盘模式, 按钮悬停")
	sh.queue_free()


func _menu_case() -> void:
	for it in [3301, 3302, 3101, 3102]:
		State.give_item(it, 2)
	for m in [1, 2, 3]:   # 三个队员都在队 (装备页箭头)
		State.set_flag(m)
	# 饰品 (第 2 栏, 子类 206) 给两件车芸能用的, 可换装备至少 3 行 (含「无」)
	var got := 0
	for k in Battle.db.get("objs", {}):
		var r: Dictionary = Battle.db.objs[k]
		if int(r.get("sub", 0)) == 206 and int(r.get("users", 7)) & 1 and got < 2:
			State.give_item(int(k), 1)
			got += 1
	field.open_menu()
	await _wait(1.5)
	var mm: Node = field.get_node_or_null("MainMenu")
	_ok(mm != null, "主菜单打开")
	if mm == null:
		return
	await _move(Vector2(10, 590))
	mm._open_page(0)
	await _wait(0.6)
	var n: int = mm._item_list().size()
	_ok(n >= 2, "物品页有 %d 件" % n)
	# 悬停第 1 行 (y 98 + 25 = 123 .. 148)
	await _move(Vector2(300, 130))
	await _wait(0.1)
	_ok(mm._isel == 1, "悬停第 1 行 → 选中 (0x487b5c)")
	await _move(Vector2(300, 100))
	await _wait(0.1)
	_ok(mm._isel == 0, "悬停第 0 行 (y 98 起) → 选中")
	# 键盘模式: ↓ 选第 1 行, 鼠标停在第 0 行 → 不抢
	await _key(KEY_DOWN)
	await _wait(0.1)
	_ok(mm._isel == 1 and Game.kb_mode, "↓ 选第 1 行, 键盘模式")
	_ok(mm._isel == 1, "键盘模式: 鼠标停在第 0 行不抢 (0x487a7e)")
	mm._back()
	await _wait(0.3)
	# 装备页
	mm._open_page(1)
	await _wait(0.6)
	await _move(Vector2(450, 106 + 46 * 2 + 10))
	await _wait(0.1)
	_ok(mm._slot == 2 and not mm._choose, "装备页: 悬停第 2 栏 → 选中, 不进入")
	await _press(MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_ok(mm._choose, "点一下 = 选中 + 确认 → 进可换装备 (0x4806f8)")
	var c: Array = mm._candidates(mm._members[mm._who], mm._slot)
	if c.size() >= 2:
		await _move(Vector2(400, 336))
		await _wait(0.1)
		_ok(mm._csel == 1, "可换装备: 悬停第 1 行 (334..359) → 选中 (0x4803ab)")
	await _key(KEY_ESCAPE)
	await _wait(0.2)
	_ok(not mm._choose, "Esc 退出可换装备")
	if mm._members.size() >= 2:
		mm._who = 0
		# 右箭头 (312..332, 84..109) 按住: 第 1 拍 +1, 到最后一个为止
		await _move(Vector2(320, 95))
		await _btn(MOUSE_BUTTON_LEFT, true)
		await _wait(0.05)
		_ok(mm._who == 1, "右箭头按下 → 队员 +1 (0x480681)")
		await _wait(1.5)
		_ok(mm._who == mm._members.size() - 1, "按住连发到最后一个为止, 不循环 (who=%d)" % mm._who)
		await _btn(MOUSE_BUTTON_LEFT, false)
		await _move(Vector2(90, 95))
		await _press(MOUSE_BUTTON_LEFT)
		await _wait(0.05)
		_ok(mm._who == mm._members.size() - 2, "左箭头 → 队员 −1 (0x480641)")
		mm._who = 0
		await _key(KEY_LEFT)
		_ok(mm._who == 0, "← 到头不循环 (0x480505)")
	else:
		print("SKB note 只有一个队员, 跳过箭头")
	mm._close()


## 物品页 (0x487860 输入 / 0x488f64 页签 / 0x48977e 小窗): 页签 (210+35i, 6) 判定 26×32、悬停只改底下提示 [0xc7013c]、
## 顺序 新品 恢复 辅助 攻击 武器 防具 饰品 足部 法宝 剧情 整理; 确认 → 子状态 1「使用 / 丢弃」小窗 (360,150), 悬停 / ↑↓ 循环;
## 使用 → 选人, 取消回小窗; 剧情物品丢不掉; 丢弃 → 子状态 3 固定框, 悬停按钮 + 点「确定」丢一个; 整理页再点整理 = 整理完毕
func _itempop_case() -> void:
	State.items = {}
	State.give_item(3001, 3)   # 草药 202
	State.give_item(5501, 1)   # 糖 209
	State.give_item(4002, 2)   # 冷烟 204
	for m in [1, 2, 3]:
		State.set_flag(m)
	field.open_menu()
	await _wait(1.5)
	var mm: Node = field.get_node_or_null("MainMenu")
	_ok(mm != null, "主菜单打开")
	if mm == null:
		return
	await _move(Vector2(10, 590))
	mm._open_page(0)
	await _wait(0.6)
	_ok(mm._item_tab_at(Vector2(210 + 35 * 3 + 2, 7)) == 3 and mm._item_tab_at(Vector2(210 + 35 * 3 + 27, 20)) == -1 and mm._item_tab_at(Vector2(220, 39)) == -1,
		"页签判定 x ∈ [210+35i, 236+35i), y ∈ [6, 38)")
	# 背包两个数量 (Bag): 刚放进来的都是「新得到」→ 只在新品页 (第 0 页, 印 +8), 链表表头在前 (后放进来的在前); 整理后才进分类页
	_ok(str(mm.ITEM_TABS[0][1]) == "新品" and mm._item_list() == [4002, 5501, 3001], "新品页: 新得到的、表头在前 (%s)" % str(mm._item_list()))
	mm._set_item_tab(1)
	_ok(mm._item_list().is_empty(), "整理前恢复页是空的 (普通数量 0, 0x462134)")
	Bag.tidy()
	_ok(mm._item_list() == [3001] and Bag.shown(3001, false) == 3 and Bag.new_n(3001) == 0, "整理 (0x489b97) 后进恢复页, 印普通数量 3")
	mm._set_item_tab(0)
	_ok(str(mm.ITEM_TABS[1][1]) == "恢复" and str(mm.ITEM_TABS[2][1]) == "辅助" and str(mm.ITEM_TABS[3][1]) == "攻击" and str(mm.ITEM_TABS[9][1]) == "剧情" and str(mm.ITEM_TABS[10][1]) == "整理",
		"页签顺序同 0x4e6498")
	await _move(Vector2(210 + 35 * 3 + 10, 20))
	await _wait(0.1)
	_ok(mm._itip == 3 and mm._tab == 0, "悬停攻击页签: 提示换成第 3 个, 不换页 (0x487ad7)")
	await _move(Vector2(210 + 35 * 1 + 10, 20))
	await _press(MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_ok(mm._tab == 1 and mm._itip == 1 and mm._item_list() == [3001], "点恢复页签 → 换页 (%s)" % str(mm._item_list()))
	await _move(Vector2(300, 100))
	await _wait(0.1)
	await _key(KEY_ENTER)
	await _wait(0.1)
	_ok(mm._ipop == 0 and mm._target < 0, "确认 → 「使用 / 丢弃」小窗 (子状态 1)")
	Game.kb_mode = false
	await _move(Vector2(380, 185))
	await _wait(0.1)
	_ok(mm._ipop == 1, "悬停第 2 项 (y 176..202) → 选中丢弃")
	await _key(KEY_DOWN)
	_ok(mm._ipop == 0, "↓ 从丢弃循环回使用")
	await _key(KEY_UP)
	_ok(mm._ipop == 1, "↑ 从使用循环到丢弃")
	await _wait(0.2)
	_ok(mm._ipop == 1 and Game.kb_mode, "键盘模式: 鼠标停在别项不抢")
	await _key(KEY_UP)
	await _key(KEY_ENTER)
	await _wait(0.1)
	_ok(mm._ipop < 0 and mm._target == 0, "使用 → 选人 (子状态 2)")
	await _key(KEY_ESCAPE)
	await _wait(0.1)
	_ok(mm._target < 0 and mm._ipop == 0, "选人时取消 → 回到小窗 (0x4885ad)")
	await _key(KEY_ESCAPE)
	await _wait(0.1)
	_ok(mm._ipop < 0 and mm.page == "item", "小窗取消 → 回清单")
	# 剧情物品丢不掉
	mm._set_item_tab(9)
	mm._isel = 0
	await _key(KEY_ENTER)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	await _wait(0.1)
	_ok(mm._ipop == 1 and mm._idisc.is_empty() and str(mm._msg).contains("无法丢弃"), "剧情物品丢弃 → 「此物品无法丢弃!!」, 小窗不关")
	await _key(KEY_ESCAPE)
	# 武器: 丢弃 → 固定框 → 悬停「确定」+ 点 → 少一个
	mm._set_item_tab(4)
	mm._isel = 0
	var n0 := State.item_count(4002)
	await _key(KEY_ENTER)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	await _wait(0.1)
	_ok(not mm._idisc.is_empty() and int(mm._idisc.sel) == 0, "丢弃 → 「确定要丢弃吗?」固定框 (子状态 3), 默认放弃")
	var hr: Rect2 = mm._idisc.hits[1]
	await _move(hr.position + hr.size * 0.5)
	await _wait(0.1)
	_ok(int(mm._idisc.sel) == 1, "悬停「确定」按钮 → 选中")
	await _press(MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_ok(mm._idisc.is_empty() and mm._ipop < 0 and State.item_count(4002) == n0 - 1, "点「确定」→ 丢一个 (%d → %d)" % [n0, State.item_count(4002)])
	# 整理页
	await _move(Vector2(210 + 35 * 10 + 10, 20))
	await _press(MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_ok(mm._tab == 10 and mm._item_list().is_empty(), "整理页没有物品")
	mm._msg = ""
	await _press(MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_ok(str(mm._msg).contains("整理完毕"), "整理页再点整理 → 整理完毕")


func _swflee_case() -> void:
	_ok(await _start_battle(3), "黑龙战场 3 开打")
	var h = _bt.hud
	var t0 := Time.get_ticks_msec()
	while h._ring.is_empty() and Time.get_ticks_msec() - t0 < 30000:
		if _bt.dialog.windows.size():
			_bt.dialog.advance()
		await get_tree().process_frame
	_ok(not h._ring.is_empty(), "指令环出现")
	await _wait(0.5)
	# 掉落 0x47dac0
	var e: BattleUnit = null
	for i in range(6, _bt.units.size()):
		if _bt.units[i] and not _bt.units[i].party:
			e = _bt.units[i]
			break
	var iid := _drop100(e)
	for i in range(6, _bt.units.size()):   # 别的敌人掉落几率清 0, 只看这一个
		var o: BattleUnit = _bt.units[i]
		if o and o != e and not o.party:
			o.rec = o.rec.duplicate(true)
			o.rec["drop_rate"] = 0
	_bt.rewards.items = []
	_bt._roll_drops()
	_ok(_bt.rewards.items == [iid], "还站着的敌人也掷掉落 (rand(100) < +0xe36)")
	e.fled = true
	_bt.rewards.items = []
	_bt._roll_drops()
	_ok(_bt.rewards.items.is_empty(), "逃跑的敌人不掷 (0x457493 清 +0xe32)")
	e.fled = false
	_bt._fv2 = true
	_bt.rewards.items = []
	_bt._roll_drops()
	_ok(_bt.rewards.items.is_empty(), "0x10000000 时整段跳过 (0x47dac9)")
	_bt._fv2 = false
	_bt.rewards.items = []
	# R: 不能逃
	Game.kb_mode = false
	_bt.no_escape = true
	await _key(KEY_R)
	await _wait(0.3)
	_ok(not Game.kb_mode and not h.want_escape, "不能逃时按 R: 只提示, 不置键盘模式 (0x47241f)")
	_bt.no_escape = false
	await _key(KEY_R)
	await _wait(0.1)
	_ok(Game.kb_mode, "能逃时按 R: 置键盘模式 (0x472458)")


## 黑龙指令十字 (0x472019 状态 1): 同方向再按 = 确认只认方向键 0x88/0x89/0x86/0x87 (含连发 0x476f30), 小键盘 8 2 4 6 只选中
func _swring_case() -> void:
	_ok(await _start_battle(3), "黑龙战场 3 开打")
	var h = _bt.hud
	var t0 := Time.get_ticks_msec()
	while h._ring.is_empty() and Time.get_ticks_msec() - t0 < 30000:
		if _bt.dialog.windows.size():
			_bt.dialog.advance()
		await get_tree().process_frame
	_ok(not h._ring.is_empty(), "指令十字出现")
	await _wait(0.5)
	_ok(int(h._ring.sel) == 0, "开环选中 0 (上)")
	await _key(KEY_KP_2)
	_ok(not h._ring.is_empty() and int(h._ring.sel) == 1, "小键盘 2 选中 1 (下)")
	await _key(KEY_KP_2)
	await _wait(0.1)
	_ok(not h._ring.is_empty() and int(h._ring.sel) == 1, "小键盘 2 再按: 不确认 (0x4721a0 起只认 0x89)")
	await _key(KEY_LEFT)
	_ok(not h._ring.is_empty() and int(h._ring.sel) == 2, "← 选中 2 (左)")
	Game.kb_mode = false
	# 系统的按键重复 (echo) 不算, 连发按原版节奏 (0x476f30: 计数 1, 之后 > 10 且 5 的倍数; 35 帧/秒)
	await _raw(KEY_LEFT, true, true)
	await _raw(KEY_LEFT, false)
	_ok(not h._ring.is_empty() and int(h._ring.sel) == 2 and not bool(h._ring.get("sub", false)), "系统按键重复 (echo) 不当连发, 不确认")
	# 左摇杆 (原版 0x104–0x107): 指令十字不认
	await _raw(KEY_DOWN, true, false, true)
	await _raw(KEY_DOWN, false)
	_ok(not h._ring.is_empty() and int(h._ring.sel) == 2, "左摇杆的方向: 十字不认 (只认 0x86–0x89 / 小键盘)")
	# 按住 →: 第 1 帧选中右格, 连发第 15 帧 (≈0.43 秒) 才到 → 同方向确认
	await _raw(KEY_RIGHT, true)
	await _wait(0.25)
	_ok(not h._ring.is_empty() and int(h._ring.sel) == 3 and not bool(h._ring.get("sub", false)), "按住 → 0.25 秒 (< 15 帧): 只选中右格, 还没连发")
	await _wait(0.45)
	await _raw(KEY_RIGHT, false)
	_ok(h._ring.is_empty() or bool(h._ring.get("sub", false)), "按住到第 15 帧连发 (当前方向) → 确认, 主十字收起")
	_ok(Game.kb_mode, "同方向确认置键盘模式")


func _ask_box(dlg: Dialog):
	for w in dlg.windows.values():
		if w.choosing():
			return w
	return null


func _btn_center(w, k: int) -> Vector2:
	var r: Rect2 = w._option_rect(k)
	return r.position + w.position + r.size * 0.5


## 一个询问框的一套操作。press_clears: 这个画面按着鼠标键会退出键盘模式 (主菜单 0x4b262a 有; 召唤 0x49ecf0 / 大地图只看鼠标移动)
func _ask_round(name: String, dlg: Dialog, open: Callable, answered: Callable, press_clears: bool) -> void:
	await open.call()
	var t0 := Time.get_ticks_msec()
	while _ask_box(dlg) == null and Time.get_ticks_msec() - t0 < 5000:
		await get_tree().process_frame
	var w = _ask_box(dlg)
	_ok(w != null, "%s: 询问框出现" % name)
	if w == null:
		return
	await _move(Vector2(5, 5))
	await _wait(0.1)
	Game.kb_mode = false
	await _press(MOUSE_BUTTON_LEFT)
	_ok(_ask_box(dlg) != null, "%s: 点在按钮外不确认 (0x48d3b3 逐个按钮矩形)" % name)
	await _move(_btn_center(w, 0))
	await _wait(0.1)
	_ok(int(w.sel) == 0, "%s: 悬停第 0 项" % name)
	await _key(KEY_RIGHT)
	await _wait(0.1)
	_ok(Game.kb_mode and int(w.sel) == 1, "%s: → 选第 1 项, 键盘模式 (0x48d539); 鼠标还停在第 0 项上也不抢 (0x48d397)" % name)
	# 键盘模式下右键: 0x48d45f 在鼠标分支里 → 不取消
	await _press(MOUSE_BUTTON_RIGHT)
	await _wait(0.1)
	_ok(_ask_box(dlg) != null, "%s: 键盘模式时右键不取消" % name)
	if press_clears:
		_ok(not Game.kb_mode and int(w.sel) == 0, "%s: 按着鼠标键退出键盘模式 (0x4b2650), 悬停选回第 0 项" % name)
		await _key(KEY_RIGHT)
		await _wait(0.1)
	else:
		_ok(Game.kb_mode and int(w.sel) == 1, "%s: 按鼠标键不退出键盘模式 (只看鼠标移动)" % name)
	# 键盘模式下左键点在第 0 项上: 不确认
	await _press(MOUSE_BUTTON_LEFT)
	await _wait(0.1)
	_ok(_ask_box(dlg) != null, "%s: 键盘模式时点按钮不确认" % name)
	if press_clears:
		_ok(not Game.kb_mode and int(w.sel) == 0, "%s: 第一下清掉键盘模式, 悬停选中第 0 项" % name)
	else:
		_ok(Game.kb_mode and int(w.sel) == 1, "%s: 还在键盘模式, 选中不变" % name)
	await _move(_btn_center(w, 1))
	await _wait(0.1)
	_ok(not Game.kb_mode and int(w.sel) == 1, "%s: 鼠标动了 → 退出键盘模式 (0x48bce7), 悬停选中第 1 项" % name)
	await _press(MOUSE_BUTTON_LEFT)
	await _wait(0.2)
	_ok(_ask_box(dlg) == null and answered.call() == 1, "%s: 点在第 1 项上 → 确认第 1 项 (0x48d42c)" % name)


func _swask_case() -> void:
	# 主菜单的询问框 (0x48d080 + 0x48d700(1))
	field.open_menu()
	await _wait(1.5)
	var mm: Node = field.get_node_or_null("MainMenu")
	_ok(mm != null, "主菜单打开")
	if mm:
		await _ask_round("主菜单", mm._dlg, func():
			Game.cancel_lock = 1
			mm.ask("測試? %B是./%B否.", 200, 200, 300, 80)
			await _wait(0.6), func(): return mm._dlg.last_choice, true)
		# 右键取消: 非键盘模式时 0x48d45f → 取消 (0x48d6cc: [0xa35bb8] == 1 才算取消)
		Game.cancel_lock = 1
		Game.cancel_residual = false
		mm.ask("測試? %B是./%B否.", 200, 200, 300, 80)
		await _wait(0.6)
		Game.kb_mode = false
		await _move(Vector2(5, 5))
		await _press(MOUSE_BUTTON_RIGHT)
		await _wait(0.2)
		_ok(_ask_box(mm._dlg) == null and Game.cancel_residual, "主菜单: 非键盘模式时右键取消 (0x48d45f)")
		Game.cancel_residual = false
		Game.cancel_lock = 0
		mm._dlg.close_all()
		mm.queue_free()
		await _wait(0.5)
		field.busy = false
	# 召唤界面的询问框 (0x49ef85)
	Battle.load_db()
	State.sw4_fac = []
	Sw4Facility.tianshu_init()
	for f in [3400, 3401, 3402, 3403, 3404, 3405, 3406, 3407, 3408]:
		State.set_flag(f, false)
	State.set_flag(3403)
	State.items.erase(SummonSwd4.EGG)
	State.give_item(SummonSwd4.EGG, 3)
	var s := SummonSwd4.new()
	s.field = field
	field.add_child(s)
	await _wait(0.5)
	await _ask_round("召唤", s._dlg, func():
		s.ctl.cur = 2
		s.tick()
		s._edge[MainMenuSwd4.K_ENTER] = true
		s._rep[MainMenuSwd4.K_ENTER] = true
		s._last_mouse = s.mouse()
		s.tick()
		s._edge.clear()
		s._rep.clear()
		await _wait(0.6), func(): return s._dlg.last_choice, false)
	s.close()   # 清旗标 8015 (0x1f4f): 不清的话大地图输入 0x4890c0 直接返回
	await _wait(0.3)
	# 大地图选点的询问框
	for f in [3818, 3819, 3820, 3821, 3822, 3823]:
		State.set_flag(f)
	field._dbg_mouse_on = false   # 大地图选点时用真实 (停在窗口外的) 鼠标, 同 swd4_worldmap_test; 注入位置会让它悬停 / 卷动
	Dialog.dbg_mouse = null
	WorldMapSwd4.cancel_ok = false
	WorldMapSwd4.kind = 0
	var res := [null]
	var go := func(): res[0] = await WorldMapSwd4.run(field, 3818)
	go.call()
	await _wait(0.8)
	var ui: Node = null
	for c in field.get_children():
		if c is WorldMapSwd4:
			ui = c
	_ok(ui != null, "大地图打开")
	if ui:
		await _ask_round("大地图", ui._dlg, func():
			await _key(KEY_LEFT)
			await _key(KEY_ENTER)
			await _wait(1.2), func(): return ui._dlg.last_choice, false)


## 原样发一个按键事件 (不自动松开); stick = 模拟 Pad 左摇杆转出来的方向键
func _raw(k: int, down: bool, echo := false, stick := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k as Key
	e.physical_keycode = k as Key
	e.pressed = down
	e.echo = echo
	if stick:
		e.set_meta("pad_stick", true)
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame
