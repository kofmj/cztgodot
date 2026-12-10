extends Node
## 战斗剧情 (FIGTALK) 选项验收: 井陉树精 (战场 49, FIGTALK 48)「是 / 否」选项
## field 收到 --figtalk-choice-test=<输入>:<选项>:<有无物品> 时挂上, 例 key:1:item / mouse:0:none
##   输入 key = 方向键 + Enter, pad = 手柄十字键 + A, mouse = 移到按钮上左键; 选项 0 = 是, 1 = 否; item = 身上带一个神木精元 (3706)
## 用模拟事件 (Input.parse_input_event) 推进对白、选选项, 检查走到的分支:
##   是 → 开打分支对白 → 旗标 5055、解锁开打
##   否 + 没有 → 放行对白→ 旗标 5055、战斗直接结束
##   否 + 有   → 识破说谎两句对白 → 旗标 5055、解锁开打
## 键盘模式 [0xafdc4c] (Game.kb_mode) 用例 (对白都用 Enter 推进, 推进时就进入键盘模式):
##   kbclick  鼠标不动停在别的按钮上 → 不抢方向键选的项; 第一下左键不确认 (战斗 0x44d227 只清键盘模式) → 悬停生效 → 再点确认
##   kbrclick 鼠标不动停在按钮上 → 不选; 右键不取消 (只清键盘模式) → 悬停生效 → 左键确认
##   kbmotion 方向键选第 1 项 → 鼠标移到第 0 项 (清键盘模式, 选中第 0 项) → 方向键再选第 1 项 (鼠标不动, 不抢回) → Enter
## 黑龙 (--game=swd4): 墨地 战场 9 (FIGTALK 8, 原版 20% 随机触发, 这里用 Battle.dbg_roll 固定触发) 秦军士兵
##   两项选项 (0 离开 / 1 前进)(text %B + menu_switch, 走 Dialog 的选项窗口): 0 → 离开分支对白 → force_victory2 直接胜利; 1 → 开打分支对白解锁开打
## 输出 FTC ok / FAIL, 最后 FTC PASS / FAIL

var field: Node
var mode := "key"
var pick := 0
var has_item := false
var _fail := 0
var _texts: Array = []
var _bt: Battle
var _sw := false


func _ok(c: bool, what: String) -> void:
	print("FTC %s %s" % ["ok  " if c else "FAIL", what])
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


## 后台窗口的真实鼠标停在屏幕外 (--park-mouse), 提示框的悬停判定读 Battle.dbg_mouse; 点击事件本身照常走 GUI → _unhandled_input
func _pad(b: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(0.1)


## 推进 / 确认: 键盘 Enter, 手柄 A (= 空格), 鼠标左键 (点在对白区; 黑龙点在选项框外的左下角)
func _confirm() -> void:
	if mode == "mouse":
		if _sw:
			await _press(MOUSE_BUTTON_LEFT)   # 鼠标不动 (点哪都翻页), 免得移到选项框上
			return
		await _click(Vector2(400, 450))
	elif mode == "pad":
		await _pad(JOY_BUTTON_A)
	else:
		await _key(KEY_ENTER)


var _mp := Vector2(-1000, -1000)


## 只改悬停判定读到的鼠标位置, 不发移动事件 (鼠标「一直停在那里」)
func _mouse_place(p: Vector2) -> void:
	_mp = p
	if _bt:
		_bt.dbg_mouse = p
	Dialog.dbg_mouse = p


func _mouse_to(p: Vector2) -> void:
	var from := _mp
	_mouse_place(p)
	var e := InputEventMouseMotion.new()
	e.position = Game.ui_warp(p)
	e.global_position = e.position
	e.relative = p - from if from != p else Vector2(1, 0)
	e.set_meta("syn", true)   # 测试注入 (--park-mouse 时 Game 只认带这个标记的移动)
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


## 原地按一下鼠标键 (不发移动事件)
func _press(btn: int) -> void:
	for down in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = btn as MouseButton
		b.pressed = down
		b.position = Game.ui_warp(_mp)
		b.global_position = b.position
		Input.parse_input_event(b)
		await get_tree().process_frame
		await get_tree().process_frame


func _click(p: Vector2) -> void:
	await _mouse_to(p)
	for down in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		b.position = Game.ui_warp(p)
		b.global_position = b.position
		Input.parse_input_event(b)
		await get_tree().process_frame


func _win_text(w) -> String:
	var s := ""
	for pg in w.pages:
		for ln in pg:
			for c in ln:
				s += str(c[0])
	return s


func _record() -> void:
	for w in _bt.dialog.windows.values():
		var t := _win_text(w)
		if t != "" and not _texts.has(t):
			_texts.append(t)
			print("FTC text: %s" % t.left(40))


## 用片段的 md5 比对, 免得把原版对白写进仓库
func _saw_h(md5: String, n: int) -> bool:
	for t in _texts:
		var u := str(t)
		for i in range(u.length() - n + 1):
			if u.substr(i, n).md5_text() == md5:
				return true
	return false


func _saw(part: String) -> bool:
	for t in _texts:
		if part in str(t):
			return true
	return false


## 选项: 苍之涛 = 战斗提示框 _tm (system_message %B); 黑龙 = Dialog 里带选项的窗口 (text %B)
func _choice_win():
	for w in _bt.dialog.windows.values():
		if w.choosing():
			return w
	return null


func _choosing() -> bool:
	if _sw:
		return _choice_win() != null
	return not _bt._tm.is_empty() and int(_bt._tm.nbtn) > 0 and int(_bt._tm.answer) < 0


func _nbtn() -> int:
	return (_choice_win().options.size() if _choice_win() else 0) if _sw else int(_bt._tm.nbtn)


func _sel() -> int:
	return (int(_choice_win().sel) if _choice_win() else -1) if _sw else int(_bt._tm.sel)


## 第 k 个按钮的判定矩形 (界面坐标)
func _rect(k: int) -> Rect2:
	if _sw:
		var w = _choice_win()
		var r: Rect2 = w._option_rect(k)
		return Rect2(r.position + w.position, r.size)
	return _bt._tm.rects[k]


## 推进对白 (左键 / Enter, 和输入方式一致), 直到出现选项提示框或超时
func _advance_until_choice(limit: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < limit * 1000.0:
		_record()
		if _choosing():
			return true
		if _bt.dialog.windows.size():
			await _confirm()
			await _wait(0.3)
		else:
			await get_tree().process_frame
	return false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--figtalk-choice-test="):
			var p := a.substr(22).split(":")
			mode = p[0]
			pick = int(p[1]) if p.size() > 1 else 0
			has_item = p.size() > 2 and p[2] == "item"
	_sw = State.is_swd4()
	print("FTC mode=%s pick=%d item=%s game=%s" % [mode, pick, has_item, "swd4" if _sw else "czt"])
	while field.player == null or field.busy:
		await get_tree().process_frame
	await _wait(0.5)
	Game.kb_mode = false
	_mouse_place(Vector2(-1000, -1000))   # 键盘 / 手柄: 不让真实鼠标 (别的程序可能在动) 悬停换项
	if _sw:
		Battle.dbg_roll = 0   # FIGTALK 8 开头 if_random_goto 20 → 必定走对白 + 选项
		field._encounter(9)
	else:
		State.set_flag(5055, false)
		State.items.erase(3706)
		if has_item:
			State.give_item(3706, 1)
		field._encounter(49)   # 走遇怪的真实路径 (busy = true, 地图不接输入)
	while _bt == null:
		for c in field.get_children():
			if c is Battle:
				_bt = c
		await get_tree().process_frame
	_mouse_place(_mp)
	# 1) 开场对白 → 选项提示框
	var got := await _advance_until_choice(60.0)
	_ok(got, "选项提示框出现")
	if not got:
		return _end()
	Battle.dbg_roll = -1
	_ok(_nbtn() == 2, "两个按钮")
	if _sw:
		_ok(_saw_h("9dbf530feeedbc22902c60c766b97a66", 4), "选项前的秦军士兵对白")
	else:
		_ok(_saw_h("b7de171132e87e39ac4a37120eadb338", 8), "选项前的树精对白")
	await _wait(2.5)   # 提示框原定 2 秒; 有选项时计时暂停, 不能自己消失
	_ok(_choosing(), "等 2.5 秒提示框仍在等回答")
	# 2) 选
	if mode.begins_with("kb"):
		_ok(Game.kb_mode, "用 Enter 推进对白后进入键盘模式")
	if mode == "mouse":
		var r: Rect2 = _rect(pick)
		await _mouse_to(r.get_center())
		await _wait(0.2)
		_ok(_sel() == pick, "鼠标移到第 %d 项上就选中" % pick)
		await _click(r.get_center())
	elif mode == "kbclick":
		await _key(KEY_RIGHT if pick == 0 else KEY_LEFT)
		_mouse_place(_rect(pick).get_center())   # 鼠标停在要选的那项上, 没有移动
		await _wait(0.3)
		_ok(_sel() == 1 - pick and Game.kb_mode, "键盘模式: 鼠标停在第 %d 项上不抢方向键选的项" % pick)
		await _press(MOUSE_BUTTON_LEFT)
		await _wait(0.3)
		_ok(_choosing(), "键盘模式: 第一下左键不确认")
		_ok(not Game.kb_mode, "战斗里按住鼠标键退出键盘模式 (0x44d227)")
		_ok(_sel() == pick, "退出键盘模式后悬停选中第 %d 项" % pick)
		await _press(MOUSE_BUTTON_LEFT)
	elif mode == "kbrclick":
		_mouse_place(_rect(pick).get_center())
		await _wait(0.3)
		_ok(_sel() == 0 and Game.kb_mode, "键盘模式: 鼠标停在第 %d 项上不选" % pick)
		await _press(MOUSE_BUTTON_RIGHT)
		await _wait(0.3)
		_ok(_choosing(), "键盘模式: 右键不取消")
		_ok(not Game.kb_mode, "右键退出键盘模式")
		_ok(_sel() == pick, "退出键盘模式后悬停选中第 %d 项" % pick)
		await _press(MOUSE_BUTTON_LEFT)
	elif mode == "kbmotion":
		await _key(KEY_RIGHT)
		_ok(_sel() == 1 and Game.kb_mode, "方向键选第 1 项, 键盘模式")
		await _mouse_to(_rect(0).get_center())
		await _wait(0.2)
		_ok(not Game.kb_mode and _sel() == 0, "鼠标移动退出键盘模式, 悬停选中第 0 项")
		await _key(KEY_RIGHT)
		await _wait(0.3)
		_ok(_sel() == 1 and Game.kb_mode, "再按方向键: 鼠标不动停在第 0 项上, 不抢回")
		await _key(KEY_ENTER)
	else:
		for k in pick:
			if mode == "pad":
				await _pad(JOY_BUTTON_DPAD_RIGHT)
			else:
				await _key(KEY_RIGHT)
		await _wait(0.1)
		_ok(_sel() == pick, "方向键选中第 %d 项" % pick)
		await _confirm()
	# 3) 分支
	if mode.begins_with("kb"):
		mode = "key"   # 之后的对白用 Enter 推进
	var t0 := Time.get_ticks_msec()
	var want_fight := (pick == 1) if _sw else (pick == 0 or has_item)
	while Time.get_ticks_msec() - t0 < 60000:
		_record()
		if _bt.result != "" or not is_instance_valid(_bt):
			break
		if want_fight and not _bt.locked and not _bt.dialog.windows.size() and (_sw or State.test_flag(5055)):
			break
		if _bt.dialog.windows.size():
			await _confirm()
			await _wait(0.3)
		else:
			await get_tree().process_frame
	if _sw:
		if pick == 0:
			_ok(_saw_h("490f00a90b0cd4d0eb96663f39f28654", 5) and _saw_h("2dc35f595bb2204067b179c53805549d", 7), "选 0 → 离开分支两句对白")
			_ok(not _saw_h("43eccab4b0a5da35526af10b0f29ee87", 5), "选 0 → 没走开打分支")
		else:
			_ok(_saw_h("43eccab4b0a5da35526af10b0f29ee87", 5), "选 1 → 开打分支对白")
			_ok(not _saw_h("490f00a90b0cd4d0eb96663f39f28654", 5), "选 1 → 没走离开分支")
	else:
		_ok(State.test_flag(5055), "旗标 5055 已置")
	if _sw:
		pass
	elif pick == 0:
		_ok(_saw_h("9dcf679f617cb7ec61a97825b95a263c", 9), "是 → 开打分支对白")
		_ok(not _saw_h("00a593aa7f78fa77d9f1208c76bf86fe", 3) and not _saw_h("d828d60bbfd4960e66837d698cc60e48", 5), "是 → 没走其它分支")
	elif has_item:
		_ok(_saw_h("00a593aa7f78fa77d9f1208c76bf86fe", 3), "否 + 有 → 识破说谎对白 1")
		_ok(_saw_h("b6c98a216e475ad41bcfa746b61c4122", 4), "否 + 有 → 识破说谎对白 2")
		_ok(not _saw_h("d828d60bbfd4960e66837d698cc60e48", 5), "否 + 有 → 没走放行分支")
	else:
		_ok(_saw_h("d828d60bbfd4960e66837d698cc60e48", 5), "否 + 没有 → 放行对白")
		_ok(not _saw_h("00a593aa7f78fa77d9f1208c76bf86fe", 3) and not _saw_h("9dcf679f617cb7ec61a97825b95a263c", 9), "否 + 没有 → 没走开打分支")
	if _sw and pick == 0:
		# 之后是 unlock_battle + force_victory2 (0x97, 0x47fb54): 倒下数 = 总数、[0x969274] |= 4 | 0x10000000、状态栏隐藏 →
		# 胜利; 敌人没被打倒 (没有经验 / 金钱)、不掷掉落 (0x47dac0)、我方播 0x16 (0x467832)
		_ok(_bt.result == "win", "选 0 → 战斗按胜利结束 (result=%s)" % _bt.result)
		_ok(int(_bt.rewards.exp) == 0 and int(_bt.rewards.money) == 0, "没有打倒敌人 → 经验 / 金钱 0 (exp=%d money=%d)" % [int(_bt.rewards.exp), int(_bt.rewards.money)])
		_ok(_bt.alive(false).size() > 0, "敌人还站着 (%d 个)" % _bt.alive(false).size())
		_ok(not _bt.hud_panel, "状态栏隐藏 (0x4783b0(0))")
		var u0: BattleUnit = _bt.units[0]
		if u0 and u0.actor and u0.actor.has_pose(0x16):
			_ok(u0.actor.pose == 0x16, "我方播 0x16 而不是胜利 0x22 (pose=0x%x)" % u0.actor.pose)
		else:
			print("FTC note 单位 0 没有动作 0x16")
	elif want_fight:
		_ok(_bt.result == "" and not _bt.locked, "解锁, 战斗继续 (locked=%s result=%s)" % [_bt.locked, _bt.result])
	else:
		_ok(_bt.result != "", "战斗结束 (result=%s)" % _bt.result)
	_end()


func _end() -> void:
	Dialog.dbg_mouse = null
	Battle.dbg_roll = -1
	print("FTC %s mode=%s pick=%d item=%s" % ["PASS" if _fail == 0 else "FAIL", mode, pick, has_item])
	get_tree().quit(0 if _fail == 0 else 1)
