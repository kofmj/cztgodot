class_name Minimap
extends Control






## 地图上的小地图 (对象 0xa83b30; 绘制 0x4793da + 外框 0x479048, 输入 0x47a826–0x47ac42; 逆向见 development.md「小地图」)
## 窗口: 每次进图回到 (10,30)–(160,170) (0x4681ef); 拖动不限位
## 图片: 场景 ACT 的第 <楼层> 号动作 (extracted/game/minimap.json), 1000×1000, 1 像素 = 30 游戏单位, 窗口中心 = 主角
## 三态 [0xafe894] (随存档保存): 0 不透明, 1 半透明, 2 隐藏 (旗标 8041)
## 只画主角标记: 其他标记是编号 0x46a–0x473 的角色, 只有「使用中 / 閒置中」物品部署才会产生, 我们还没有这个系统, 地图数据里也没有这些角色

const FLAG_HIDDEN := 8041
const FLAG_EVENT := 8080
const FLAG_BLOCK := 45             # 0x478563: 置位时不画
const MAP_HAS_MINIMAP := 0x40      # 地图标志
const UNITS_PER_PX := 30.0         # 0x468130 → 0x469240
const MARK_SIZE := 5               # 标记半径 (0x4680dd)
const MARK_COLOR := Color(1, 1, 0) # 0xffffff00; 混合模式 0 (src=ONE, dst=ZERO), 半透明时也不透明
const VEIL := Color8(0x50, 0x82, 0x50, 0x78)
const EDGE_OUT := Color8(0xc0, 0xc0, 0xc0)
const EDGE_IN := Color8(0x18, 0x50, 0x70)
const ALPHA := 5.0 / 16.0          # 贴图模式 0x14, 透明度 5 (0–15 档)
const ACT := 9006                  # 外框 0, 齿轮 1, 指针 2, 三个按钮 3/4/5
## 这些地图的图和世界坐标有偏移 (0x468142–0x4681e0): 地图号 → (x, y) 像素
const GOAL_COLOR: = Color(0.93, 0.1, 0.1)
const GOAL_EDGE: = Color(0.18, 0.0, 0.0, 0.85)
const SCROLL := {13019: Vector2i(261, -248), 12622: Vector2i(248, -155), 12631: Vector2i(305, -373), 12632: Vector2i(305, -373),
	12633: Vector2i(305, -373), 12634: Vector2i(305, -373), 12635: Vector2i(305, -373), 12636: Vector2i(232, -215), 12638: Vector2i(70, -83)}

static var _table: Dictionary = {}


## 这部游戏的小地图参数 (GameProfiles minimap; 没写的 = 苍之涛)
static func mm(k: String, def: Variant) -> Variant:
	return Game.profile.get("minimap", {}).get(k, def)


static func _home() -> Rect2i:
	var r: Array = mm("rect", [10, 30, 150, 140])
	return Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))


static var _quest_db: Dictionary = {}
var field: Node
var rect := Rect2i(10, 30, 150, 140)
var translucent := false
var scroll := Vector2i.ZERO
var _floors: Dictionary = {}
var _tex: Texture2D
var _gear := 0.0            # [0xc6e240]
var _gear_acc := 0.0
var _hover := [false, false, false]   # [0xc6e664] / [0xc6e668] / [0xc6e66c]
var _in_window := false
var _drag := false          # [0xc6e65c]
var _drag_from := Vector2i.ZERO
var _goal: Variant = null
var _goal_map: = -1
var _goal_acc: = 0.0
var _pan: = Vector2.ZERO
var _last_p: = Vector3.INF


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _table.is_empty():
		var p := Game.extracted_dir.path_join("game/minimap.json")
		if FileAccess.file_exists(p):
			_table = JSON.parse_string(FileAccess.get_file_as_string(p))


## 0x4680af–0x468225: 进图时窗口回到默认位置, 换上这张图当前楼层的图片, 再按三态设定
func load_map(mid: int) -> void:
	rect = _home()
	var sc: Dictionary = mm("scroll", {})
	scroll = Vector2i(int(sc[mid][0]), int(sc[mid][1])) if sc.has(mid) else (SCROLL.get(mid, Vector2i.ZERO) if not Game.profile.has("minimap") else Vector2i.ZERO)
	_pan = Vector2.ZERO
	_last_p = Vector3.INF
	_floors = _table.get(str(mid), {})
	set_floor(State.map_floor)
	apply_mode()



func _pan_limits() -> void :
	if _tex == null:
		_pan = Vector2.ZERO
		return
	var ts: = _tex.get_size()
	var lim: = Vector2(maxf(0.0, (ts.x - rect.size.x) * 0.5), maxf(0.0, (ts.y - rect.size.y) * 0.5))
	_pan = Vector2(clampf(_pan.x, - lim.x, lim.x), clampf(_pan.y, - lim.y, lim.y))


## 事件 set_floor (0x40a00b) / 换图 (0x406e4d)
func set_floor(f: int) -> void:
	if not mm("floors", true):
		f = 1   # 黑龙没有楼层, 永远是动作 1
	State.map_floor = f
	var p: String = _floors.get(str(f), "")
	_tex = Game.load_texture(p) if p != "" else null


## 0x46e2b5: 进图和事件结束时按 [0xafe894] 恢复 (事件可能动过旗标 8041)
func apply_mode() -> void:
	match State.minimap_mode:
		0:
			translucent = false
			State.set_flag(FLAG_HIDDEN, false)
		1:
			translucent = true
			State.set_flag(FLAG_HIDDEN, false)
		2:
			State.set_flag(FLAG_HIDDEN, true)


## M 键 (0x47a826) / 双击窗口 (0x47a998): 不透明 → 半透明 → 隐藏 → 不透明
func cycle() -> void:
	if State.test_flag(FLAG_HIDDEN):
		State.minimap_mode = 0
	elif translucent:
		State.minimap_mode = 2
	else:
		State.minimap_mode = 1
	apply_mode()


func hide_map() -> void:
	State.minimap_mode = 2
	apply_mode()


## 第二个按钮 (0x47aaef): 不透明 ↔ 半透明
func toggle_translucent() -> void:
	State.minimap_mode = 0 if translucent else 1
	apply_mode()


func _button_at(m: Vector2i) -> int:
	if not mm("buttons", true):
		return -1
	var l := rect.position.x
	var b := rect.end.y
	if m.y < b or m.y >= b + 20:
		return -1
	if m.x >= l + 10 and m.x < l + 30:
		return 0
	if m.x >= l + 30 and m.x < l + 50:
		return 1
	if m.x >= l + 50 and m.x < l + 80:
		return 2
	return -1


## 每帧: 悬停状态 + 拖动 (0x47abb4: 按住就跟着移动, 不限位)
func tick(mouse: Vector2, held: bool) -> void:
	if not visible:
		idle()
		return
	var m := Vector2i(mouse)
	if _drag:
		if held:
			_pan += Vector2(m - _drag_from)
			_drag_from = m
			_pan_limits()   # [懒人补丁] 拖动限制在地图范围
		else:
			_drag = false
	var b := _button_at(m)
	for i in 3:
		_hover[i] = b == i
	_in_window = rect.has_point(m)


func idle() -> void:
	_drag = false
	_in_window = false
	_hover = [false, false, false]


## 左键按下; 返回 true = 点在小地图上, 这一下不算走路 / 调查
func press(mouse: Vector2, double: bool) -> bool:
	if not visible:
		return false
	var m := Vector2i(mouse)
	if rect.has_point(m):
		if double:
			_pan = Vector2.ZERO
		else:
			_drag = true
			_drag_from = m
		return true
	match _button_at(m):
		0:
			hide_map()
		1:
			toggle_translucent()
		2:
			field.reset_camera()   # 0x47ba99: 同 Tab
		_:
			return false
	return true


## 拖动中或鼠标在按钮上时, 按住左键不走路 (0x47b19d)
func blocks_walk() -> bool:
	return _drag or _hover.has(true)


## 光标: 窗口内 / 拖动中四向移动 qq12, 按钮上普通指针 qq9, 其余 −1
func cursor_q() -> int:
	if _hover.has(true):
		return 9
	return 12 if _in_window or _drag else -1


func _process(delta: float) -> void:
	if not visible:
		return
	_gear_acc += delta
	while _gear_acc >= UiAct.TICK_FIELD:
		_gear_acc -= UiAct.TICK_FIELD
		_gear += 0.5
		if _gear >= 360.0:
			_gear = 0.0
	_goal_acc += delta
	if _goal_acc >= 0.5 or _goal_map != State.map_id:
		_goal_acc = 0.0
		_goal_map = State.map_id
		_goal = _pick_goal()
	_restore_center(delta)
	queue_redraw()


# [懒人补丁] 玩家移动时把拖动过的小地图缓慢回中 (拖动中不回)
func _restore_center(delta: float) -> void :
	if field == null or field.player == null:
		_last_p = Vector3.INF
		return
	var p: Vector3 = field.player.gpos
	if _last_p == Vector3.INF:
		_last_p = p
		return
	if _drag:
		_last_p = p
		return
	if _pan != Vector2.ZERO and p.distance_to(_last_p) > 0.5:
		_pan = _pan.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))
		if _pan.length() < 1.0:
			_pan = Vector2.ZERO
	_last_p = p


func _pending_quest_done_flags() -> Array:
	if _quest_db.is_empty():
		var qp: = Game.extracted_dir.path_join("game/records.json")
		if FileAccess.file_exists(qp):
			_quest_db = JSON.parse_string(FileAccess.get_file_as_string(qp))
	var out: = []
	for q in _quest_db.get("quests", []):
		var acc: = int(q.get("flag_accept", 0))
		var done: = int(q.get("flag_done", 0))
		if acc > 0 and done > 0 and State.test_flag(acc) and not State.test_flag(done):
			out.append([done, 1 if bool(q.get("main", false)) else 0, str(q.get("text", "")), acc])
	return out



func _dest_maps(eid: int, out: Array, depth: int) -> void :
	for ins in field.event_code(eid):
		var op: = str(ins[1])
		if op == "change_map":
			var to: = int(ins[2])
			if not out.has(to):
				out.append(to)
		elif op == "call_event" and depth < 1:
			_dest_maps(int(ins[2]), out, depth + 1)



func _title_in_text(title: String, texts: Array) -> bool:
	if title.length() < 2:
		return false
	for i in title.length() - 1:
		var bi: = title.substr(i, 2)
		for t in texts:
			if str(t).findn(bi) >= 0:
				return true
	return false



func _common_run(name_str: String, texts: Array) -> int:
	var best: = 0
	for t in texts:
		var s: = str(t)
		var n: = name_str.length()
		var m: = s.length()
		for i in n:
			for j in m:
				var k: = 0
				while i + k < n and j + k < m and name_str[i + k] == s[j + k]:
					k += 1
				if k > best:
					best = k
	return best



func _event_flags(eid: int, depth: int) -> Array:
	var out: = []
	for ins in field.event_code(eid):
		var op: = str(ins[1])
		if op == "set_flag":
			out.append(int(ins[2]))
		elif op == "call_event" and depth < 2:
			for f in _event_flags(int(ins[2]), depth + 1):
				out.append(f)
	return out



func _direct_exits(eid: int) -> Array:
	var out: = []
	for ins in field.event_code(eid):
		if str(ins[1]) == "change_map":
			out.append(int(ins[2]))
	return out





func _spot(x: float, z: float) -> Vector2i:
	return Vector2i(int(round(x / 100.0)), int(round(z / 100.0)))



const NEAR_SAME: = 400.0

const LEAVE_WORDS: = ["離開", "离开", "逃离", "逃出", "出去", "走出", "出口", "出關", "出关"]








func _raw_candidates() -> Array:
	var out: = []
	var live: = {}
	var acts: Dictionary = field.actors
	for k in acts:
		var a = acts[k]
		if a == null:
			continue
		live[int(a.id)] = a
	for key in ["boxes", "zones", "npcs"]:
		for r in field.map_info.get(key, []):
			var eid: = int(r.get("event", 0))
			var op: Array = r.get("pos", [])
			if eid <= 0 or op.size() < 3:
				continue
			var g: = Vector3(float(op[0]), float(op[1]), float(op[2]))
			if live.has(eid):
				var la = live[eid]
				if int(la.event_id) != eid:
					continue
				g = la.gpos
			var nm: = ""
			var pid: = int(r.get("id", 0))
			if pid > 0 and pid < 65280:
				nm = field.person_name(pid)
			out.append([eid, g, nm])
	return out






func _pick_goal() -> Variant:
	if field == null or field.player == null:
		return null
	var p: Vector3 = field.player.gpos
	var quests: = _pending_quest_done_flags()
	var texts: = []
	var leaves: = false
	for q in quests:
		var t: = str(q[2])
		texts.append(t)
		for w in LEAVE_WORDS:
			if t.findn(w) >= 0:
				leaves = true
				break
	var cands: = []
	for c in _raw_candidates():
		var eid: = int(c[0])
		var g: Vector3 = c[1]
		var nm: = str(c[2])
		var code: Array = field.event_code(eid)
		if code.size() <= 1:
			continue
		if field.events_run.has(eid) or State.triggers_off.has(eid):
			continue
		var nl: = 0
		if not texts.is_empty():
			nl = _common_run(nm, texts)
		var dirs: = _direct_exits(eid)
		var dests: = dirs.duplicate()
		_dest_maps(eid, dests, 0)

		if _floors.size() > 1 and dests.is_empty() and absf(g.y - p.y) > 500.0:
			continue
		var fls: = _event_flags(eid, 0)
		var hit_done: = false
		var hit_main: = false
		for q in quests:
			if fls.has(int(q[0])):
				hit_done = true
				if int(q[1]) == 1:
					hit_main = true
		var score: = 0
		if leaves and not dirs.is_empty():
			score = 8
		elif hit_done:
			score = 6 if hit_main else 5
		elif not dests.is_empty() and not texts.is_empty():
			for d in dests:
				var title: = str(field.maps.get(str(d), {}).get("title", ""))
				if title != "" and _title_in_text(title, texts):
					score = 4
					break
		if score == 0 and not dirs.is_empty():
			score = 3
		if score == 0 and not quests.is_empty():
			for q in quests:
				if fls.has(int(q[3])):
					score = 2
					break
		if score == 0:
			score = 1
		if nl >= 3:
			score = maxi(score, 10 + nl)
		cands.append([score, g, Vector2(g.x - p.x, g.z - p.z).length(), nm])
	if cands.is_empty():
		return null

	var best: = 0
	for c in cands:
		best = maxi(best, int(c[0]))
	if best >= 2:
		var keep: = []
		for c in cands:
			if int(c[0]) >= 2:
				keep.append(c)
		cands = keep
	cands.sort_custom( func(x: Array, y: Array) -> bool:

		if absf(x[2] - y[2]) > NEAR_SAME:
			return x[2] < y[2]
		if x[0] != y[0]:
			return x[0] > y[0]
		return x[2] < y[2])
	if OS.get_cmdline_user_args().has("--trace-goal"):
		var f: = FileAccess.open("user://pick.log", FileAccess.WRITE)
		if f != null:
			for i in mini(5, cands.size()):
				f.store_line("map=%d p=%s -> g=%s name=%s score=%d d=%.0f" % [State.map_id, str(p), str(cands[i][1]), str(cands[i][3]), int(cands[i][0]), cands[i][2]])
			f.close()
	if cands[0][0] <= 0:
		return null
	return cands[0][1]



func _draw_goal() -> void :
	if _goal == null or _tex == null or field == null or field.player == null:
		return
	var p: Vector3 = field.player.gpos
	var cx: = rect.position.x + rect.size.x / 2.0 + _pan.x
	var cy: = rect.position.y + rect.size.y / 2.0 + _pan.y

	var c: = Vector2(cx + scroll.x + (_goal.x - p.x) / UNITS_PER_PX, cy + scroll.y + (p.z - _goal.z) / UNITS_PER_PX)

	if not _clip_rect().has_point(c):
		return
	_draw_flag(c, 1)



func _clip_rect() -> Rect2:
	return Rect2(rect.position.x + 1, rect.position.y + 1, rect.size.x - 2, rect.size.y - 2)



func _fill_clipped(pts: PackedVector2Array, col: Color) -> void :
	var cr: = _clip_rect()
	var cp: = PackedVector2Array([cr.position, Vector2(cr.end.x, cr.position.y), cr.end, Vector2(cr.position.x, cr.end.y)])
	var out: = Geometry2D.intersect_polygons(pts, cp)
	for poly in out:
		if poly.size() >= 3:
			draw_colored_polygon(poly, col)



func _rect_clipped(r: Rect2, col: Color) -> void :
	var rr: = r.intersection(_clip_rect())
	if rr.has_area():
		draw_rect(rr, col)



func _draw_flag(c: Vector2, d: int) -> void :
	_rect_clipped(Rect2(c.x - 1, c.y - 11, 2, 11), Color(0.15, 0.1, 0.05))
	_fill_clipped(PackedVector2Array([c + Vector2(1 * d, -11), c + Vector2(9 * d, -8), c + Vector2(1 * d, -4)]), GOAL_EDGE)
	_fill_clipped(PackedVector2Array([c + Vector2(1 * d, -10), c + Vector2(7 * d, -8), c + Vector2(1 * d, -5)]), GOAL_COLOR)
	_rect_clipped(Rect2(c.x - 3, c.y - 1, 6, 2), Color(0.15, 0.1, 0.05))



func _draw_quests() -> void :
	if field == null or not visible:
		return
	var qs: = _pending_quest_done_flags()
	if qs.is_empty():
		return
	qs.sort_custom( func(x: Array, y: Array) -> bool: return int(x[1]) > int(y[1]))
	var lines: = []
	for q in qs:
		var t: = str(q[2])
		if t == "":
			continue
		var i: = 0
		while i < t.length() and lines.size() < 3:
			lines.append(t.substr(i, 14))
			i += 14
		if lines.size() >= 3:
			break
	if lines.is_empty():
		return
	var f: Font = Game.font_body
	var x: = rect.end.x + 8
	var y: = rect.position.y + 14
	for i in lines.size():
		var t: = str(lines[i])
		draw_string_outline(f, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0.05, 0.02, 0.0, 0.9))
		draw_string(f, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.92, 0.5))
		y += 20




func _outline(x: int, y: int, w: int, h: int, c: Color) -> void:
	draw_rect(Rect2(x + 0.5, y + 0.5, w, h), c, false, 1.0)


func _draw() -> void:
	var p: Vector3 = field.player.gpos if field.player else Vector3.ZERO
	var facing: float = field.player.facing if field.player else 0.0
	var pos := rect.position

	var cx: = pos.x + rect.size.x / 2.0 + _pan.x
	var cy: = pos.y + rect.size.y / 2.0 + _pan.y
	_outline(pos.x - 1, pos.y - 1, rect.size.x + 1, rect.size.y + 1, EDGE_OUT)
	_outline(pos.x, pos.y, rect.size.x + 1, rect.size.y + 1, EDGE_IN)

	draw_rect(Rect2(pos.x, pos.y, rect.size.x - 2, rect.size.y), Color8(8, 24, 48))
	if _tex:
		draw_rect(Rect2(pos.x, pos.y, rect.size.x - 2, rect.size.y), VEIL)
		# 贴图左下角 = 世界原点: 屏幕 x = 中心 + 偏移 − 主角 x/30, 屏幕 y = 中心 + 偏移 + 主角 z/30 − 贴图高
		var ts := Vector2i(_tex.get_size())
		var o: = Vector2i(int(cx + scroll.x) - int(p.x / UNITS_PER_PX), int(cy + scroll.y) + int(p.z / UNITS_PER_PX) - ts.y)
		var clip := rect.intersection(Rect2i(o, ts))
		if clip.has_area():
			draw_texture_rect_region(_tex, Rect2(clip), Rect2(clip.position - o, clip.size), Color(1, 1, 1, ALPHA if translucent else 1.0))
	_draw_goal()
	_draw_mark(Vector2(cx, cy), fposmod(facing + 180.0, 360.0))
	_draw_frame()
	_draw_quests()


## 主角箭头 (0x4797e1): 尖 (0,−s), 两翼 (±(s−1), s), 凹口 (0, s/2), 绕 Y 转 −角度 (0x4135a5), 取 x / z 当屏幕 x / y
func _draw_mark(c: Vector2, ang: float) -> void:
	var s := MARK_SIZE
	if not Rect2(c.x - s - 1, c.y - s - 1, s * 2 + 2, s * 2 + 2).intersects(_clip_rect()):
		return
	var r := deg_to_rad(ang)
	var pts: Array[Vector2] = []
	for v in [Vector2(1 - s, s), Vector2(0, -s), Vector2(s - 1, s), Vector2(0, s * 2 / 4)]:
		pts.append(Vector2(c.x + int(cos(r) * v.x + sin(r) * v.y), c.y + int(-sin(r) * v.x + cos(r) * v.y)))
	_fill_clipped(PackedVector2Array([pts[0], pts[1], pts[3]]), MARK_COLOR)
	_fill_clipped(PackedVector2Array([pts[3], pts[1], pts[2]]), MARK_COLOR)


## 外框 (0x479048): 没悬停的按钮才画 (悬停时露出外框图里画好的高亮样子); 齿轮每帧转 0.5°; 指针随镜头
func _draw_frame() -> void:
	var l := rect.position.x
	var t := rect.position.y
	var b := rect.end.y
	var act := int(mm("act", ACT))
	var fo: Array = mm("frame_off", [-3, -3])
	UiAct.draw(self, act, 0, 0, Vector2(l + fo[0], t + fo[1]))
	if mm("buttons", true):
		for i in 3:
			if not _hover[i]:
				UiAct.draw(self, act, 3 + i, 0, Vector2(l + 5 + 20 * i, b - 2))
	var go: Array = mm("gear_off", [0x91, 0x93])
	UiAct.draw_sprite(self, UiAct.frame(act, 1, 0), Vector2(l + go[0], t + go[1]), 0.0, _gear)
	var needle: float = float(mm("needle_base", 180.0)) - field.cam.ang.y
	if needle >= 360.0:
		needle = 0.0
	var no: Array = mm("needle_off", [0x91, 0x94])
	UiAct.draw_sprite(self, UiAct.frame(act, 2, 0), Vector2(l + no[0], t + no[1]), 0.0, needle)
