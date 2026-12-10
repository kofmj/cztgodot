class_name Sw4TsBuild
extends RefCounted
## 黑龙 (SWD4.exe) 天书工具栏分页 1「建造」(规格: scratchpad/ts4/build/spec.md)
## 输入 0x4d5ba0 (子状态 t.build_sub = [0xedf4b4]: 0 清单 / 1 放置 / 2 确认框); 绘制 0 → 0x4d7230 (+0x4d7500), 1 → 0x4ddc40 /
## 0x4ddcc0 / 0x4ddde0, 2 → 0x4d73d0; 分页 init 0x4d1890 = enter()。
## 粒子特效 (建造完成 0x384、常驻 0x7d2/0x7d3/0x7d5, 0x4e0820): 未实现 (无特效数据)。

const UI := 9925
const ICONS := 9926
const L := Vector2(27, 42)     # [0x52b0bc] / [0x52b0c0] 左框基点
const R := Vector2(260, 42)    # [0x52b0c4] / [0x52b0c8] 右框基点
const MM := Vector2(50, 60)    # [0x52b0cc] / [0x52b0d0] 小地图基点
const GX := 5700.0             # [0x52b038] 建造格原点 x (0x4d1ac6)
const GZ := 5700.0             # [0x52b040] 建造格原点 z (0x4d1adb)
const CELL := 300.0            # [0x517120]

var t: TianshuSwd4

var cur := 1          # [0x52b0b8] 清单光标 (屏内行 1..9)
var top := 0          # [0xedf4d0] 清单顶端
var cnt := 0          # [0xedf4cc] 清单条目数 (绘制 0x4d7500 每帧重算)
var sel := 0          # [0xedf4bc] 光标所在类型 (绘制时求出; 0 = 无)
var yes_no := 0       # [0xedf4c4] 确认框 0 是 / 1 否
var can_put := false  # [0xedfb30] 放置位置可放 (绘制 0x4ddde0 每帧算)
var dbg_box := false  # [0xedfcc0] B 键调试包围盒 (旗标 0x1f45); 包围盒本身由 0x4ddb00 在 3D 里画: 未实现
var minimap := false  # [0xedfcc4] M 键 2D 小地图
var pv_ang := 0.0     # [0xee13f8] 预览模型转角 (每画一次 +1.0)
var placed_at := Vector3.ZERO   # [0xedf5d0..d8]

var _pv: Node3D = null    # 0x4f04e0 设施预览 (叠加 3D)
var _pv_rec := 0
var _pv_frame := -10
var _pv_tick := 0
var _hooked: Object = null


func _init(tt: TianshuSwd4) -> void:
	t = tt


## 0x4d1890 (0x4f08c0(1) 调): 类型 3/5/6/8/9/11..17 按旗标 0x32..0x3d 列入可建清单 (其余 0x4ce660 已置)
func enter() -> void:
	for ty in Sw4Facility.TYPES:
		var f := int(Sw4Facility.TYPES[ty][4])
		if f != 0:
			t.can_build[ty] = State.test_flag(f)


## 记录号: 类型 1..15 = 9900 + 类型, 16 → 9916, 17 → 9922 (0x4d7500 跳表 0x4d7cad / 0x4dfc60 / 0x4d4f30)
static func rec_of(ty: int) -> int:
	return Sw4Facility.cost_record(ty, 1)


func _count(ty: int) -> int:
	var n := 0
	for f in State.sw4_fac:
		if int(f.type) == ty:
			n += 1
	return n


## 0x4dfc60(type, 弹提示): 四项资源都够 且 同类型节点数 < 上限 (类型 < 4: 22, 16: 2, 其他 1)
func can_build_type(ty: int, msg: bool) -> bool:
	var c := Sw4Facility.fac_cost(ty, 1)
	for k in c:
		if Sw4Facility.res(k) < int(c[k]):
			if msg:
				t.popup("建造需求資源不足", 224, 196, 225, 64, 0, 0)   # 0x517344, w 0xe1
			return false
	var lim := 22 if ty < 4 else (2 if ty == 16 else 1)
	if _count(ty) < lim:
		return true
	if msg:   # 0x517388 / 0x517370 / 0x517358: "%%C9%s%%C0 限制N幢%%Q"
		var s := "%%C9%s%%C0 限制%d幢" % [str(Sw4Facility.fac_rec(rec_of(ty)).get("name", "")), lim]
		t.popup(s, 224, 196, 115 + 5 * Sw4Ui.nb(s + "%Q"), 64, 0, 0)
	return false


## 放置中的节点: 链表里第一个 +0x194 ≠ 1 的
func _placing() -> Dictionary:
	for n in State.sw4_fac:
		if int(n.get("placed", 1)) != 1:
			return n
	return {}


# ======================= 输入 0x4d5ba0 =======================

func tick() -> void:
	t.mouse_moved()
	if State.test_flag(0x47) and t.panel_ok:   # 教学事件 0x47 = 71 (发起者 0xff01)
		t.run_event(71)
		State.set_flag(0x47, false)
		t.cursor_q = 9   # w[0xac3ea2] = 9
		Game.play_sound(0x21)
		return
	match t.build_sub:
		0:
			_tick_list()
		1:
			_tick_place()
		2:
			_tick_confirm()


func _cancel_keys() -> bool:
	return t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB)


## 子状态 0 清单 (0x4d5c87)
func _tick_list() -> void:
	t.cam.set_mode(0, 3)   # 0xe139a8.0x483620(3) / 0x4836e0(3)
	t.cam.set_mode(2, 3)
	var vis := mini(9, cnt - top)
	# 悬停 x ∈ (50, 210), y ∈ (102 + 35i, 132 + 35i)
	for i in vis:
		if t.in_open(L.x + 23, L.y + 60 + 35 * i, L.x + 183, L.y + 90 + 35 * i) and not t.kb_used and cur != i + 1:
			cur = i + 1
			Game.play_sound(0x20)
			break
	if _cancel_keys():   # 回主画面 (不 return)
		t.st = 0
		t.tab = 0
		top = 0
		cur = 1
		t.focus = 0
		t.hint = ""
		t.slide_out()
		t.cam_restore()
	if cnt == 0:
		return
	if t.rep(TianshuSwd4.K_LMB):
		if _click_list():
			return
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_try_build()
	if t.rep(TianshuSwd4.K_UP):
		_cur_up()
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_DOWN):
		cur += 1
		if cur > 9:
			top = mini(top + 1, cnt - 9)
			cur = 9
		if cur > vis:
			cur = vis
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_PGUP):
		if top == 0:
			cur = 1
			t.kb_used = true
		if top > 0:
			top = maxi(top - 9, 0)
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_PGDN):
		if cnt - top <= 9:
			cur = cnt - top
			t.kb_used = true
		if cnt - top > 9:
			top += 9
			if cnt - top < 9:
				top = cnt - 9
		Game.play_sound(0x20)


func _cur_up() -> void:
	cur -= 1
	if cur < 1:
		top = maxi(top - 1, 0)
		cur = 1


## 左键 (带连发) 各热区; 返回 true = 本帧结束
func _click_list() -> bool:
	var m := t.mouse()
	if m.y > 0 and m.y < 30:   # 工具栏 [0xee13f4] = 0
		for i in 4:
			if m.x > TianshuSwd4.BTN_X[i] and m.x < TianshuSwd4.BTN_X[i] + 30:
				if i + 1 == t.tab:
					break
				t.to_toolbar()
				t.tab = i + 1
				t.open_tab(i + 1)
				t.build_sub = 0
				cur = 1
				if i == 3:
					t.slide_out()
					t.cam_restore()
				else:
					Game.play_sound(0x21)
				return true
	for i in 9:   # 清单行 (不管有没有内容): 建的是光标那一项 [0xedf4bc]
		if t.in_rect(L.x + 33, L.y + 60 + 35 * i, L.x + 183, L.y + 90 + 35 * i):
			_try_build()
			break
	if t.in_rect(L.x + 188, L.y + 58, L.x + 208, L.y + 78):   # 上箭头
		_cur_up()
		Game.play_sound(0x20)
		return true
	if t.in_rect(L.x + 188, L.y + 354, L.x + 208, L.y + 374):   # 下箭头
		cur += 1
		if cur > 9:
			top = mini(top + 1, cnt - 9)
			cur = 9
		if top + cur > cnt:
			cur = cnt - top
		Game.play_sound(0x20)
		return true
	if t.in_rect(L.x + 188, L.y + 88 + (top + 9) * 260 / cnt, L.x + 208, L.y + 348):   # 滑块下方
		if cnt - top > 9:
			top += 9
			if cnt - top < 9:
				top = cnt - 9
			Game.play_sound(0x20)
		return true
	if t.in_rect(L.x + 188, L.y + 88, L.x + 208, L.y + 88 + top * 260 / cnt):   # 滑块上方
		if top > 0:
			top = maxi(top - 9, 0)
			Game.play_sound(0x20)
		return true
	return false


## 2.1.1 开始建造: 0x4dfc60(sel, 1) → 0x4d4f30 → 0x4d58d0
func _try_build() -> void:
	if sel < 1:   # 原版 sel = 0 时跳表落空, 读空记录; 正常操作碰不到, 这里不动作
		return
	if not can_build_type(sel, true):
		Game.play_sound(0x27)
		return
	t.build_sub = 1
	Sw4Facility.new_node(sel)   # (5700, 500, 5700), 行列 5/5
	# 0x4d58d0: 角度 (35, 30, 0)、距离 12000 (注视点不动); 面板滑出 (右面板目标写成 6400)
	t.cam_set(t.cam_cur.get("f", t.cam_def.f), Vector3(35, 30, 0), 12000.0)
	t.slide_out(true)
	Game.play_sound(0x23)   # 0x4d61a6 再播一次


## 子状态 1 放置 (0x4d6755)
func _tick_place() -> void:
	if not t.panel_ok:
		return
	var n := _placing()
	if n.is_empty():
		return
	if not t.kb_used:
		_pick(n)
	var p: Array = n.pos
	if t.rep(TianshuSwd4.K_LEFT):
		_step(n, "col", -1, 0, -CELL, 13)
	if t.rep(TianshuSwd4.K_RIGHT):
		_step(n, "col", 1, 0, CELL, 13)
	if t.rep(TianshuSwd4.K_UP):
		_step(n, "row", -1, 2, CELL, 12)
	if t.rep(TianshuSwd4.K_DOWN):
		_step(n, "row", 1, 2, -CELL, 12)
	# 左右 Shift (内部键 0x80 / 0x81, 扫描码 2A / 36 → 0x41c0d0 键表): 同一方向转 90°
	if t.edge(TianshuSwd4.K_LSHIFT) or t.edge(TianshuSwd4.K_RSHIFT):
		n.rot = 0 if int(n.rot) + 1 > 3 else int(n.rot) + 1
		Sw4Facility.make_fp(n)   # 0x4dea00
		n.yaw = fmod(float(n.yaw) + 90.0, 360.0)
		Game.play_sound(0x21)
	if t.edge(0x62) and State.test_flag(0x1f45):   # 'b' (扫描码 30)
		dbg_box = not dbg_box
	if t.edge(0x6d):   # 'm' (扫描码 32)
		minimap = not minimap
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE) or t.edge(TianshuSwd4.K_LMB):
		if can_put:
			t.build_sub = 2
			p[1] = 200.0
			Game.play_sound(0x1e)
		else:
			Game.play_sound(0x27)
	if _cancel_keys():
		n.built = 0   # +0x190 = 0 → 0x4d54e0 删除
		t.hint = ""
		t.st = 1
		t.tab = 1
		t.build_sub = 0
		t.slide_in()
		t.cam.set_mode(0, 1)
		t.cam.set_mode(2, 1)


## 键盘移动一格: 越界改回且不播音效
func _step(n: Dictionary, key: String, d: int, axis: int, dv: float, mx: int) -> void:
	var p: Array = n.pos
	p[axis] = float(p[axis]) + dv
	n[key] = int(n[key]) + d
	if int(n[key]) < 0 or int(n[key]) > mx:
		n[key] = clampi(int(n[key]), 0, mx)
		p[axis] = float(p[axis]) - dv
	else:
		Game.play_sound(0x20)
	t.kb_used = true


## 0x4de2e0: r = 0..12, c = 0..13 依次, 盒子 x ∈ [gx−2250+300c, +300], y ∈ [350, 352], z ∈ [gz+1450−300r−300, gz+1450−300r];
## 鼠标射线与盒子求交 (0x41f180), 第一个命中生效。这里用射线与 y = 352 (盒顶) 平面的交点判定 (盒子只有 2 单位厚)
func _pick(n: Dictionary) -> void:
	var ray := t.mouse_ray()
	var o: Vector3 = ray[0]
	var d: Vector3 = ray[1]
	if absf(d.y) < 1e-6:
		return
	var s := (352.0 - o.y) / d.y
	if s < 0.0:
		return
	var h := o + d * s
	for r in Sw4Facility.GRID_R:
		for c in Sw4Facility.GRID_C:
			var x0 := GX - 2250.0 + CELL * c
			var z1 := GZ + 1450.0 - CELL * r
			if h.x >= x0 and h.x <= x0 + CELL and h.z >= z1 - CELL and h.z <= z1:
				if int(n.row) != r or int(n.col) != c:
					Game.play_sound(0x20)
				var p: Array = n.pos
				p[0] = GX - 1500.0 + CELL * c
				p[2] = GZ + 1500.0 - CELL * r - 50.0
				n.row = r
				n.col = c
				return


## 子状态 2 确认框 (0x4d6c75): 热区 y ∈ (310, 345); 是 x ∈ (305, 342), 否 x ∈ (395, 432)
func _tick_confirm() -> void:
	var n := _placing()
	if n.is_empty():
		return
	for i in 2:
		if t.in_open(305 + 90 * i, 310, 342 + 90 * i, 345) and not t.kb_used and yes_no != i:
			yes_no = i
			Game.play_sound(0x20)
			break
	if _cancel_keys():
		_back_to_place(n)
	if t.edge(TianshuSwd4.K_LMB):
		var m := t.mouse()
		if m.y > 310 and m.y < 345:
			if m.x > 305 and m.x < 342:
				if not Sw4Facility.fac_pay(sel, 1):   # 0x4de6a0(sel, 1)
					Game.play_sound(0x1f)
					return
				_finish(n)
				return
			if m.x > 395 and m.x < 432:
				if yes_no == 1:
					_back_to_place(n)
				else:
					return
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		if yes_no == 1:
			_back_to_place(n)
		else:
			if not Sw4Facility.fac_pay(sel, 1):
				Game.play_sound(0x1f)
				return
			_finish(n)
			return
	if t.rep(TianshuSwd4.K_LEFT):
		yes_no -= 1
		if yes_no < 0:
			yes_no = 0
		else:
			Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_RIGHT):
		yes_no += 1
		if yes_no > 1:
			yes_no = 1
		else:
			Game.play_sound(0x20)
		t.kb_used = true


func _back_to_place(n: Dictionary) -> void:
	t.build_sub = 1
	n.pos[1] = 500.0
	yes_no = 0
	Game.play_sound(0x1f)


## 2.3.1 放置完成 (0x4d6e13 / 0x4d7038)
func _finish(n: Dictionary) -> void:
	Game.play_sound(0x25)
	Sw4Facility.occupy(n, true)   # 0x4de5a0
	n.placed = 1      # +0x194
	n.refund = 1      # +0x1c8
	var p: Array = n.pos
	placed_at = Vector3(float(p[0]), float(p[1]), float(p[2]))
	_settle_exiles()  # 0x4fca70
	# 0x4e0820 常驻特效: 未实现 (无特效数据)
	p[1] = float(p[1]) - 300.0
	n.rise = 30       # +0x1b0 升起动画 (core 0x4e02d0)
	# 0xe1ac38.0x4c9ac0(0x384, …) 建造特效: 未实现 (无特效数据)
	t.st = 0
	t.tab = 0
	t.build_sub = 0
	top = 0
	cur = 1
	t.focus = 0
	t.cam_set(t.cam_def.f, t.cam_def.ang, t.cam_def.d)   # 0x4d17d0(0xe13678..0xe13694)


## 0x4fca70: 流放居民队首依次收进住屋 (0x4f2f20 失败就停)
func _settle_exiles() -> void:
	var n0 := t.exiles.size()
	while not t.exiles.is_empty() and int(t.exiles[0]) != 0:
		var m := int(t.exiles[0])
		if not Sw4Facility.add_monster(m):
			break
		var refill: Variant = t.get("refill")   # [0xee1d70] 「原位递补」(分页 2 置; core 字段名未定)
		if refill == true:
			Battle.load_db()
			var s := "原位由 %%C9%s%%C0 遞補" % str(Battle.obj(m).get("name", ""))   # 0x5176d8
			t.popup(s, 224, 176, 130 + 5 * Sw4Ui.nb(s + "%Q"), 64, 50, 800)
			t.set("refill", false)
			n0 -= 1
		t.exiles.pop_front()   # 0x4f3b50(1) + 0x4f3bb0
	var k := n0 - t.exiles.size()
	if k > 0:
		var s2 := "%%C9%d%%C0 名流放居民進住" % k   # 0x5176b8
		t.popup(s2, 224, 242, 115 + 5 * Sw4Ui.nb(s2 + "%Q"), 64, 50, 800)


# ======================= 绘制 =======================

func draw(ci: CanvasItem) -> void:
	match t.build_sub:
		0:
			_draw_list(ci)
		1:
			_draw_place(ci)
		2:
			_draw_confirm(ci)


## 0x49a9e0(x, y, w, h, 色): ACT 9043 动作 1「光棒」拉伸, 颜色 0xAARRGGBB
static func _glow(ci: CanvasItem, r: Rect2, argb: int) -> void:
	var col := _argb(argb)
	var f := UiAct.frame(9043, 1, 0)
	if f.is_empty() or f.tex == null:
		ci.draw_rect(r, col)
		return
	var src: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	ci.draw_texture_rect_region(f.tex, r, src, col)


static func _argb(v: int) -> Color:
	return Color8((v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff, (v >> 24) & 0xff)


## 0x4d7230 + 0x4d7500
func _draw_list(ci: CanvasItem) -> void:
	Sw4Ui.act(ci, UI, 11, L)
	Sw4Ui.act(ci, UI, 5, L + Vector2(188, 58))
	if cnt > 9:
		ci.draw_rect(Rect2(L.x + 194, L.y + 88 + top * 260 / cnt, 11, 2340 / cnt), _argb(0x969b5f23))
	elif cnt != 0:
		ci.draw_rect(Rect2(L.x + 194, L.y + 88, 11, 260), _argb(0x969b5f23))
	_glow(ci, Rect2(L.x + 23, L.y + 60 + (cur - 1) * 35, 160, 30), 0x78ffffff)
	# 0x4d7500: 重算清单 / 选中类型
	cnt = 0
	sel = 0
	for i in 17:
		var ty := i + 1
		if not t.can_build.get(ty, false):
			continue
		cnt += 1
		if cnt > top and cnt <= top + 9:
			var nm := str(Sw4Facility.fac_rec(rec_of(ty)).get("name", ""))
			var col := Sw4Ui.pal(15) if can_build_type(ty, false) else Sw4Ui.pal(21)
			var y := L.y + 70 + 35 * (cnt - top - 1)
			TianshuSwd4.text(ci, nm, Vector2(L.x + 33, y), 16, col, 1)
			TianshuSwd4.text(ci, nm, Vector2(L.x + 34, y), 16, col, 1)
			if cur + top == cnt:
				sel = ty
	var rec: Dictionary = {}
	if sel >= 1 and sel <= 17:
		Sw4Ui.act(ci, UI, 12, R)
		rec = Sw4Facility.fac_rec(rec_of(sel))
	Sw4Ui.act(ci, ICONS, 49, R + Vector2(10, 224))
	Sw4Ui.act(ci, ICONS, 50, R + Vector2(130, 224))
	var nm2 := " %s" % str(rec.get("name", ""))   # 0x517154
	TianshuSwd4.text(ci, nm2, R + Vector2(40, 230), 16, Sw4Ui.pal(15), 1)
	TianshuSwd4.text(ci, nm2, R + Vector2(41, 230), 16, Sw4Ui.pal(15), 1)
	Sw4Ui.act(ci, ICONS, 33, R + Vector2(190, 44))
	Sw4Ui.act(ci, ICONS, 30, R + Vector2(253, 45))
	Sw4Ui.act(ci, ICONS, 31, R + Vector2(190, 65))
	Sw4Ui.act(ci, ICONS, 32, R + Vector2(253, 63))
	var c: Array = rec.get("x834", [0, 0, 0, 0])
	var nums := [[int(c[3]), Vector2(218, 54)], [int(c[0]), Vector2(282, 54)], [int(c[1]), Vector2(218, 74)], [int(c[2]), Vector2(282, 74)]]
	for e in nums:   # 金錢 / 金屬 / 木材 / 煤炭, "%d" 12px 色 16 flags 1, 画两次
		TianshuSwd4.text(ci, "%d" % int(e[0]), R + (e[1] as Vector2), 12, Sw4Ui.pal(16), 1)
		TianshuSwd4.text(ci, "%d" % int(e[0]), R + (e[1] as Vector2) + Vector2(1, 0), 12, Sw4Ui.pal(16), 1)
	# 0x418a10(色 31) 影子 → 0x4885a0(16px, 说明 rec+0x13f, (290, 324), 4 行, 宽 310, 色 15) → 影子色回 0
	para16(ci, str(rec.get("desc", "")), R + Vector2(30, 282), 4, 310, 15, Sw4Ui.pal(31))
	TianshuSwd4.text(ci, "可建造屋舍清單", L + Vector2(45, 21), 16, Sw4Ui.pal(20), 0x10)   # 0x517134
	TianshuSwd4.text(ci, "建造需求資源", R + Vector2(200, 20), 16, Sw4Ui.pal(20), 0x10)      # 0x517124
	_draw_preview(sel)


## 0x4885a0(字体, 串, x, y, 最多行, 宽, 初始色): 按段 (换行 / %C 换色之间) 画; 段起点 x + 11·(段前字节数), 行高 25;
## (段起点字节 + 段内字节)·10 > 宽 时先画出本段再换行 (到最多行 − 1 后不再换行, 也不重置段起点); flags 4
static func para16(ci: CanvasItem, text: String, pos: Vector2, max_lines: int, width: int, col_i: int, shadow: Color) -> void:
	var col := col_i
	var line := 0
	var start := 0   # [ebp−0x10] 段起点字节
	var seg := 0     # [ebp−0x14] 段内字节
	var buf := ""
	var i := 0
	var n := text.length()
	while true:
		var at_end := i >= n or (text[i] == "%" and i + 1 < n and text[i + 1] == "Q")
		if at_end:
			TianshuSwd4.text(ci, buf, pos + Vector2(11 * start, 25 * line), 16, Sw4Ui.pal(col), 4, 0, shadow)
			return
		var is_n := text[i] == "%" and i + 1 < n and text[i + 1] == "N"
		if is_n or (start + seg) * 10 > width:
			TianshuSwd4.text(ci, buf, pos + Vector2(11 * start, 25 * line), 16, Sw4Ui.pal(col), 4, 0, shadow)
			buf = ""
			if line + 1 < max_lines:
				start = 0
				seg = 0
				line += 1
				if is_n:
					i += 2
				continue
		if text[i] == "%" and i + 2 < n and text[i + 1] == "C":
			TianshuSwd4.text(ci, buf, pos + Vector2(11 * start, 25 * line), 16, Sw4Ui.pal(col), 4, 0, shadow)
			buf = ""
			start += seg
			seg = 0
			col = int(text[i + 2]) if text[i + 2].is_valid_int() else col
			i += 3
			continue
		buf += text[i]
		seg += 1 if text[i].unicode_at(0) < 0x80 else 2
		i += 1


## 0x4f04e0(sel, 1, 动作 1, 5800, 1000, 2500): 设施预览 (叠加 3D), 转角每画一次 +1
func _draw_preview(ty: int) -> void:
	_hook()
	if ty < 1:
		if is_instance_valid(_pv):
			_pv.visible = false
		return
	var rec := rec_of(ty)
	if not is_instance_valid(_pv) or _pv_rec != rec:
		if is_instance_valid(_pv):
			_pv.queue_free()
		_pv = t.ui_model(rec, 1)
		_pv_rec = rec
		if _pv:
			t.ov.add_child(_pv)
	pv_ang += float(maxi(t.ticks - _pv_tick, 0))
	_pv_tick = t.ticks
	_pv_frame = Engine.get_process_frames()
	if _pv:
		_pv.visible = true
		_pv.position = t.to_world(Vector3(5800, 1000, 2500))
		_pv.rotation.y = deg_to_rad(-pv_ang)


## 预览只在清单画出时显示: 每帧检查, 超过 1 帧没画就藏起来
func _hook() -> void:
	if _hooked == t:
		return
	_hooked = t
	if not t.get_tree().process_frame.is_connected(_pv_check):
		t.get_tree().process_frame.connect(_pv_check)


func _pv_check() -> void:
	if is_instance_valid(_pv) and Engine.get_process_frames() - _pv_frame > 1:
		_pv.visible = false


## 放置中 (状态 1 分页 1 子状态 1): 0x4ddc40 空地格 / 0x4ddcc0 小地图 / 0x4ddde0 占地
## 3D 四边形 (0x4de070: y = 285 的 300×300 格, 颜色 0xAARRGGBB, 无贴图) 这里投影到 2D 画 (不与城镇模型做深度遮挡)
func _draw_place(ci: CanvasItem) -> void:
	for r in Sw4Facility.GRID_R:
		for c in Sw4Facility.GRID_C:
			if Sw4Facility.grid_at(r, c) == 1:
				_quad(ci, r, c, Color8(250, 250, 10, 50))
	if minimap:   # 0x4ddcc0
		ci.draw_rect(Rect2(MM, Vector2(150, 140)), _argb(0x50fafafa))
		for r in Sw4Facility.GRID_R:
			for c in Sw4Facility.GRID_C:
				var v := Sw4Facility.grid_at(r, c)
				if v == 1:
					ci.draw_rect(Rect2(MM + Vector2(10 * c, 10 * r), Vector2(10, 10)), _argb(0x64fac80a))
				elif v == 2:
					ci.draw_rect(Rect2(MM + Vector2(10 * c, 10 * r), Vector2(10, 10)), _argb(0x64323232))
	for n in State.sw4_fac:
		if int(n.get("placed", 1)) != 0:
			continue
		can_put = Sw4Facility.can_place(n)   # 0x4ddde0 → [0xedfb30]
		var rgb := Color8(10, 10, 250, 100) if can_put else Color8(250, 10, 10, 100)
		var k := 0
		for i in 3:   # 0x4ddf20: 掩码格 (数到 +0x184 停; 不看格值, 不查越界)
			for j in 3:
				if k >= int(n.fpn):
					break
				if int(n.fp[i * 3 + j]) != 1:
					continue
				k += 1
				_quad(ci, int(n.row) + i, int(n.col) + j, rgb)
				if minimap:
					ci.draw_rect(Rect2(MM + Vector2(10 * (int(n.col) + j), 10 * (int(n.row) + i)), Vector2(10, 10)), rgb)


func _quad(ci: CanvasItem, r: int, c: int, col: Color) -> void:
	var x0 := GX - 2250.0 + CELL * c
	var z1 := GZ + 1550.0 - 100.0 - CELL * r
	var pts := PackedVector2Array()
	for v in [Vector3(x0, 285, z1), Vector3(x0 + CELL, 285, z1), Vector3(x0 + CELL, 285, z1 - CELL), Vector3(x0, 285, z1 - CELL)]:
		var s := t.project(v)
		if s == Vector2(850, 0):
			return
		pts.append(s)
	ci.draw_colored_polygon(pts, col)


## 0x4d73d0 确认框
func _draw_confirm(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, Game.ui_size()), _argb(0x50000000))
	Sw4Ui.act(ci, UI, 6, Vector2(250, 250))
	Sw4Ui.act(ci, UI, 7 if yes_no == 0 else 8, Vector2(304, 307))
	Sw4Ui.act(ci, UI, 9 if yes_no == 1 else 10, Vector2(395, 307))
	TianshuSwd4.text(ci, "屋舍建造確定", Vector2(310, 272), 18, Sw4Ui.pal(20), 0x10, 20)   # 0x517144; 0x4189b0(0x14)
