extends Node
## 战斗里换战场 / 强制胜利的实际画面验收 (field 收到 --wave-test=<用例> 时挂上; make test-wave, 要窗口: --bg --park-mouse)
##   w35   战场 35 (滏口陉, 没有旗标 2): FIGTALK 34 第一条 0x9a 换到 36 (0x4458b9) —— 同一场战斗 (不重开)、敌人换成 36 的两只熊、
##         新一波图鉴 +5 (0x445b83)、接着跑 FIGTALK 35 (出指令环); 再直接调一次换波: 经验 / 金钱累计、我方生命 / ATB / 状态
##         都保留、原位 = 当前位置 (0x445bae); 打倒新一波 → 结算经验 = 换波前的累计 + 新一波
##   b177a 战场 177 (昆仑第二重天, FIGTALK 176): 打倒 6 号幻影巨雷 → if_unit_down_goto 6 → 0x96 强制胜利:
##         胜利、经验 = 6 号的 2000、状态栏隐藏 (0x4515ce(0))
##   b177b 战场 177: 车芸、嬴诗都倒下 → 剧情对白→ 0x99 结束 (按胜利, 0x4405c1)、不算输 ([0x92520f]&1)、
##         6 号还站着、经验 0
## 输出 WAVE ok / FAIL, 最后 WAVE PASS / FAIL。图鉴 (user://fame.json) 测完还原

var field: Node
var mode := ""
var _fail := 0
var _bt: Battle
var _fame0: Dictionary


func _ok(c: bool, what: String) -> void:
	print("WAVE %s %s" % ["ok  " if c else "FAIL", what])
	if not c:
		_fail += 1


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wave-test="):
			mode = a.substr(12)
	print("WAVE mode=%s" % mode)
	Fame._load()
	_fame0 = Fame._data.duplicate(true)
	while field.player == null or field.busy:
		await get_tree().process_frame
	await _wait(0.5)
	match mode:
		"w35":
			await _w35()
		"b177a", "b177b":
			await _b177(mode == "b177a")
		"fxclr":
			await _fxclr()
		"s92":
			await _s92()
		_:
			_ok(false, "未知用例 %s" % mode)
	Fame._data = _fame0
	Fame.save()
	print("WAVE %s mode=%s" % ["PASS" if _fail == 0 else "FAIL", mode])
	get_tree().quit(0 if _fail == 0 else 1)


func _start(bf: int) -> bool:
	field._encounter(bf)
	var t0 := Time.get_ticks_msec()
	while _bt == null and Time.get_ticks_msec() - t0 < 20000:
		for c in field.get_children():
			if c is Battle:
				_bt = c
		await get_tree().process_frame
	return _bt != null


## 等指令环出来 (对白自动翻页)
func _wait_ring(limit := 40.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < limit * 1000.0:
		if not is_instance_valid(_bt):
			return false
		if _bt.dialog.windows.size():
			_bt.dialog.advance()
		if not _bt.hud._ring.is_empty():
			return true
		await get_tree().process_frame
	return false


func _wait_result(limit := 60.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < limit * 1000.0:
		if not is_instance_valid(_bt):
			return false
		if _bt.result != "":
			return true
		if _bt.dialog.windows.size():
			_bt.dialog.advance()
		await get_tree().process_frame
	return false


func _enemy_ids() -> Array:
	var r: Array = []
	for i in range(6, _bt.units.size()):
		var u: BattleUnit = _bt.units[i]
		if u and not u.party:
			r.append(u.id)
	return r


func _bf_ids(bf: int) -> Array:
	return (Battle.db.battlefields[str(bf)].enemies as Array).map(func(e): return int(e.id))


func _fame(id: int) -> int:
	var e := Fame.monster(id)
	return int(e[0]) if e.size() else 0


func _kill(u: BattleUnit) -> void:
	u.hp = 0
	_bt._check_down(u)


func _w35() -> void:
	State.set_flag(2, false)
	var f1017 := _fame(1017)
	if not await _start(35):
		_ok(false, "战场 35 没开起来")
		return
	var bt0 := _bt
	var t0 := Time.get_ticks_msec()
	while _bt.bf_id != 36 and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
	_ok(_bt.bf_id == 36, "0x9a 换到战场 36 (bf_id=%d)" % _bt.bf_id)
	_ok(is_instance_valid(bt0) and bt0.result == "" and bt0.is_inside_tree(), "同一场战斗, 没有结束重开")
	var cnt := 0
	for c in field.get_children():
		if c is Battle:
			cnt += 1
	_ok(cnt == 1, "场上只有一个 Battle (%d)" % cnt)
	_ok(_enemy_ids() == _bf_ids(36), "敌人换成战场 36 的 %s (实际 %s)" % [str(_bf_ids(36)), str(_enemy_ids())])
	_ok(_fame(1017) == mini(f1017 + 5, 100) or Fame.known(1017, 100), "新一波每种 +5 (1017: %d → %d)" % [f1017, _fame(1017)])
	_ok(_bt._bf_scene_nodes.size() > 0, "场景重新载入 (%d 个节点)" % _bt._bf_scene_nodes.size())
	_ok(await _wait_ring(), "接着跑新战场的 FIGTALK, 出指令环")
	# 直接再换一次, 检查保留 / 不保留的东西
	var p: BattleUnit = _bt.units[0]
	p.hp = maxi(p.hp_max / 3, 1)
	p.gauge = 400
	p.status |= Formula.ST_POISON
	var st0 := p.status
	var hp0 := p.hp
	_bt.rewards.exp = 123
	_bt.rewards.money = 45
	_bt.rewards.res = [1, 2, 3]
	var f2 := _fame(1017)
	_bt.switch_wave(36)
	_ok(_bt.units[0] == p and p.hp == hp0 and p.gauge == 400 and p.status == st0, "我方生命 / ATB / 状态保留")
	_ok(p.home.is_equal_approx(p.actor.gpos), "我方原位 = 当前位置 (0x445bae)")
	_ok(int(_bt.rewards.exp) == 123 and int(_bt.rewards.money) == 45 and _bt.rewards.res == [1, 2, 3], "经验 / 金钱 / 资源累计不清 (只在开战 0x43fb90 清)")
	_ok(_fame(1017) == mini(f2 + 5, 100) or Fame.known(1017, 100), "两只同种熊只 +5 一次")
	var fresh := true
	for i in range(6, _bt.units.size()):
		var u: BattleUnit = _bt.units[i]
		if u and not u.party and (u.dead or u.hp != u.hp_max):
			fresh = false
	_ok(fresh, "新一波满血")
	var gain := 0
	for i in range(6, _bt.units.size()):
		var u: BattleUnit = _bt.units[i]
		if u and not u.party:
			gain += int(u.rec.get("reward", {}).get("exp", 0))
			_kill(u)
	_bt._check_end()   # 结束判定平时在行动结束后跑; 这里直接打倒, 手动跑一次
	_ok(await _wait_result(), "打倒新一波后结束")
	_ok(_bt.result == "win", "胜利 (%s)" % _bt.result)
	_ok(int(_bt.rewards.exp) == 123 + gain, "结算经验 = 123 + 新一波 %d (实际 %d)" % [gain, int(_bt.rewards.exp)])


func _b177(kill6: bool) -> void:
	if not await _start(177):
		_ok(false, "战场 177 没开起来")
		return
	var t0 := Time.get_ticks_msec()
	while (_bt.locked or not _bt.hud_panel) and Time.get_ticks_msec() - t0 < 60000:   # 开场剧情 (lock_battle … set_battle_param_4e38a0 1 / unlock_battle)
		if _bt.dialog.windows.size():
			_bt.dialog.advance()
		await get_tree().process_frame
	await _wait(0.5)
	_ok(not _bt.locked and _bt.hud_panel and _bt.result == "", "开场剧情跑完、解锁 (end_mode=%d)" % _bt.end_mode)
	var six: BattleUnit = _bt.units[6]
	var others: Array = []
	for i in range(7, _bt.units.size()):
		if _bt.units[i] and not _bt.units[i].party:
			others.append(_bt.units[i])
	print("WAVE note 敌方: 6 号 %s, 其他 %s" % [six.name, str(others.map(func(x): return "%d:%s" % [x.index, x.name]))])
	if kill6:
		_kill(six)
		_bt.hud.auto = true   # run_battle_turns 1 要等一次行动做完: 让我方自动出手
		_ok(await _wait_result(), "6 号倒下后结束")
		_ok(_bt.result == "win" and _bt._fv and not _bt._fv2, "0x96 强制胜利 (result=%s fv=%s)" % [_bt.result, _bt._fv])
		_ok(int(_bt.rewards.exp) == 2000, "经验只有 6 号的 2000 (实际 %d)" % int(_bt.rewards.exp))
		_ok(not _bt.hud_panel, "状态栏隐藏 (0x4515ce(0))")
		_ok(others.all(func(x): return not x.dead), "其他敌人没被打倒")
	else:
		_kill(_bt.units[0])
		_kill(_bt.units[1])
		_ok(await _wait_result(90.0), "车芸、嬴诗倒下后剧情结束")
		_ok(_bt.result == "win", "0x99 按胜利结算 (result=%s)" % _bt.result)
		_ok(not six.dead, "6 号还站着")
		_ok(int(_bt.rewards.exp) == 0, "经验 0 (实际 %d)" % int(_bt.rewards.exp))


## 换波开头清掉正在播的特效 / 粒子 (0x4900e9 / 0x493830) 和雨线 [0x9259fc] (0x4458b9 开头)
func _fxclr() -> void:
	State.set_flag(2, false)
	if not await _start(35):
		_ok(false, "战场 35 没开起来")
		return
	var t0 := Time.get_ticks_msec()
	while _bt.bf_id != 36 and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
	var em := FxEmitter.new()   # 没 setup 的空发射器: 停掉 _process, 只看换波会不会把它清掉
	_bt.world_node().add_child(em)
	em.set_process(false)
	_bt.rain_start(400, 0)
	await get_tree().process_frame
	_ok(is_instance_valid(_bt._rain) and em.is_inside_tree(), "换波前: 有粒子、有雨线")
	_bt.switch_wave(36)
	await get_tree().process_frame
	_ok(not is_instance_valid(em) or em.is_queued_for_deletion(), "换波清掉正在播的粒子 / 特效")
	_ok(_bt._rain == null, "换波拆掉雨线 (0x4458b9 开头 [0x9259fc])")


## 黑龙 0x9a (0x47fc6b → 0x46b020): 战场 92 的 FIGTALK 91 打 6 回合后换到 211; 这里直接调换波, 看同一场战斗里的结果
func _s92() -> void:
	if not await _start(92):
		_ok(false, "黑龙战场 92 没开起来")
		return
	await _wait_ring()
	var bt0 := _bt
	var p: BattleUnit = _bt.units[0]
	p.gauge = 400
	var hp0 := p.hp
	var f0 := Fame._data.duplicate(true)
	_bt.switch_wave(211)
	await get_tree().process_frame
	_ok(is_instance_valid(bt0) and bt0.result == "" and _bt.bf_id == 211, "同一场战斗换到战场 211")
	_ok(_enemy_ids() == _bf_ids(211), "敌人换成战场 211 的 %s (实际 %s)" % [str(_bf_ids(211)), str(_enemy_ids())])
	_ok(_bt.units[0] == p and p.hp == hp0 and p.gauge == 400, "我方生命 / 行动值保留")
	_ok(str(Fame._data) == str(f0), "黑龙换波不登记图鉴")
	var ok := true
	for i in range(6, _bt.units.size()):
		var e: BattleUnit = _bt.units[i]
		if e and not e.party and (e.gauge < 0 or e.gauge > 1000):
			ok = false
	_ok(ok, "新敌人行动值预走 rand(20) 拍 (0..1000)")
