extends SceneTree
## 黑龙洛阳城 12103 的 NPC 2172 (ACT 1027, (5614, 1076, 6815), 标志 0x2020) 够不够得到。
## godot --path . -s res://scripts/tests/swd4_reach2172_test.gd -- --bg --park-mouse --game=swd4 --map=12103 --pos=5800,1076,7000 --no-encounter --no-music --no-video
## 原版 (SWD4.exe, 逆向确认):
##   地图移动 0x4922d0: 竖直线段 (y+dy+100 → y−100) 只查 WLD 段 0x20000 格子里列的段 0x10000 三角形, 找不到地面返回 0 不动;
##     找到后脚下方盒 (±30, y..y+100) 碰段 0x80000 阻挡盒 (0x420730 / 0x41efc0 严格重叠) 也不动
##   空格调查 0x4af65b: 探测框 (朝向 × 50) 与对方盒子重叠 (0x492f70), 或 3D 距离 ≤ 100 (0x417ce0)
##   鼠标点击 0x4ad734–0x4ad7ec: 指到的角色 (标志含 0x6c00) 与主角 XZ 距离 (坐标先截成整数) ≤ 350 就对话
## 1) 2172 周围 300 内每 2 单位扫一遍: 能站的点 (有地面、不碰阻挡盒和角色) 里空格调查一个都碰不到 (原版也碰不到)
## 2) 朝 2172 走 (try_move, 跑步 14 / 步) 能停到 350 以内
## 3) 在那里用鼠标左键点 2172 (走 field._unhandled_input 正常路径) → 事件 2172 开始, 推进对白后拿到道具 4103

var fails: Array = []
var _started := false


func _process(_d: float) -> bool:
	if _started:
		return false
	_started = true
	_run.call_deferred()
	return false


func _check(ok: bool, what: String) -> void:
	print("R2172 %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _run() -> void:
	var S = root.get_node("State")
	S.reset()
	change_scene_to_file("res://scenes/field.tscn")
	await _wait(6.0)
	var f = current_scene
	_check(f != null and f.player != null and f.map_id == 12103, "进图 12103")
	if f == null or f.player == null:
		_finish()
		return
	var npc = f.actors.get(2172)
	_check(npc != null and not npc.hidden, "NPC 2172 在场且可见")
	if npc == null:
		_finish()
		return
	var ap: Vector3 = npc.gpos
	print("R2172 npc pos=%s box=%s" % [str(ap), str(f.actor_box(npc))])
	# 1) 扫描
	var stand := 0
	var kb_hits := 0
	var best_d := 1e9
	var best_p := Vector3.ZERO
	var x := ap.x - 300.0
	while x <= ap.x + 300.0:
		var z := ap.z - 300.0
		while z <= ap.z + 300.0:
			var g := Vector3(x, ap.y, z)
			var fy: Variant = f.floor_at(g, ap.y)
			if fy != null:
				g.y = fy
				if not f._blocked_by_box(g) and not f.blocked_by_actor_at(g, [npc]) and not f.box_overlap(f.actor_box(f.player, g - f.player.gpos), f.actor_box(npc)):
					stand += 1
					if f.is_investigate_hit(npc, g, _facing_of(ap - g)):
						kb_hits += 1
					var d := Vector2(g.x - ap.x, g.z - ap.z).length()
					if d < best_d:
						best_d = d
						best_p = g
			z += 2.0
		x += 2.0
	print("R2172 可站点 %d, 空格调查命中 %d, 最近可站 %s 水平距离 %.1f" % [stand, kb_hits, str(best_p.round()), best_d])
	_check(stand > 0, "2172 周围有可站的点")
	_check(kb_hits == 0, "空格调查够不到 (同原版: 没地面 + 阻挡盒 20)")
	_check(best_d <= 350.0, "最近可站点在鼠标点击距离 350 以内")
	# 2) 走过去 (先放到起点, 朝 NPC 一步步试, 被挡就只走单轴, 同 try_move)
	var moved := 0
	for i in 200:
		var dir := Vector3(ap.x - f.player.gpos.x, 0, ap.z - f.player.gpos.z)
		if dir.length() < 1.0:
			break
		if f.try_move(f.player, dir.normalized() * 14.0):
			moved += 1
	var pd := Vector2(f.player.gpos.x - ap.x, f.player.gpos.z - ap.z)
	var di := Vector2(float(int(f.player.gpos.x) - int(ap.x)), float(int(f.player.gpos.z) - int(ap.z))).length()
	print("R2172 走了 %d 步, 停在 %s, 水平距离 %.1f (整数 %.1f)" % [moved, str(f.player.gpos.round()), pd.length(), di])
	_check(di <= 350.0, "走得到鼠标点击距离以内")
	f.player.face_point(ap)
	await _wait(1.5)   # 镜头跟上
	# 3) 鼠标点
	var bb: Array = npc.meta.get("poses", {}).get(str(npc.pose), {}).get("bbox", [])
	var c := Vector3((bb[0] + bb[3]) * 0.5, (bb[1] + bb[4]) * 0.5, (bb[2] + bb[5]) * 0.5) * 0.01
	var ui: Vector2 = f.screen_pos(npc.global_transform * c)
	var picked = f.pick_actor(ui)
	print("R2172 NPC 屏幕位置 %s, 指到 %s" % [str(ui.round()), str(picked.id) if picked else "-"])
	_check(picked == npc, "鼠标指得到 2172")
	var n0: int = S.item_count(4103)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = root.get_node("Game").ui_warp(ui)
	f._unhandled_input(ev)
	await _wait(0.5)
	_check(f.events_run.has(2172), "点击后事件 2172 开始")
	for i in 120:
		if not f.busy:
			break
		f.dialog.advance()
		await _wait(0.25)
	print("R2172 道具 4103: %d → %d" % [n0, S.item_count(4103)])
	_check(S.item_count(4103) > n0, "事件 2172 给了道具 4103")
	_finish()


func _finish() -> void:
	print("R2172 %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
	quit()


## 同 FieldActor.facing_of (测试脚本不能直接引用依赖自动加载的类)
static func _facing_of(d: Vector3) -> float:
	return rad_to_deg(atan2(d.x, -d.z))
