class_name Sw4MenuEquip
extends RefCounted
## 黑龙主菜单「装备」页 (规格 scratchpad/mmenu/equip/spec.md)。init 0x4b4640 (页号 [0xcaf8ac] = 2 在这里设); 输入 0x4b47b0;
## 绘制 0x4b4e10 → 人物面板 0x4b59f0 / 装备格 0x4b4f40 / 候选 0x4b54b0 / 能力变化 0x4b6270; 退出 0x4b4760; 换装 0x4b6d40。
## 子状态 [0xcb0180]: 1 选队员 + 选格, 2 选候选道具。
## 候选表 0xcafa40: 原版把符合的节点从背包摘下 (0x4b6f40), 退出 / 下次进入时接回背包尾并按编号排序 (0x4b7020 → 0x487c20)。
## 我们的道具不真的搬走: 进入候选时把背包按编号排序, 候选 = 背包里 类别相同 且 记录 +0xf9 (x803) & 队员掩码 ≠ 0 的。

## 装备格: [类别码 0x52ac38, 名称 0x52ac10, 图标动作 0x52ac28 (ACT 9066)]
const SLOTS := [[202, "武器", 0], [203, "護具", 1], [204, "飾品", 2], [204, "飾品", 2], [206, "法寶", 3], [206, "法寶", 3]]
## 队员掩码 [0x52ac34 + 槽号]
const MASK := [1, 2, 8]
const STAT_ROWS := [["攻擊力:", "atk"], ["防禦力:", "def"], ["速度:", "spd"], ["仙攻:", "matk"], ["仙防:", "mdef"]]

var menu: MainMenuSwd4
var state := 1           # [0xcb0180]
var who := 0             # [0xcb0184] 队伍位置
var slot := 0            # [0xcb0188]
var cands: Array = []    # 候选 (编号)
var pick := 0            # [0xcafa3c] 光标所指候选 (0 = 「無」)
var cur_name := "無"     # 0xcafd00 当前装备名 (子状态 1 最后一帧留下)
var ctl := Sw4Ui.ListCtl.new()   # 0xcafc90
var pnl := Sw4Ui.Mover.new()     # 0xcaf970 人物面板
var desc := Sw4Ui.Mover.new()    # 0xcaf9b4 说明面板
var box := Sw4Ui.Mover.new()     # 0xcaf9f8 装备格面板
var _note := ""
var _desc := ""


func _init(m: MainMenuSwd4) -> void:
	menu = m
	menu.page = 2
	ctl.act = 9024
	ctl.q = 4
	ctl.thumb_w = 13
	ctl.track = 0xb3
	ctl.vis = 6
	for mv in [pnl, desc, box]:
		mv.mode = 3
		mv.speed = 4
	pnl.setup(-200, 38, 96, 38)
	desc.setup(90, 480, 90, 345)
	box.setup(640, 38, 380, 38)


func _member() -> int:
	return menu.member_of(who)


func _eq(m: int) -> Array:
	var eq: Array = State.equip.get(m, [])
	while eq.size() < 8:
		eq.append(0)
	State.equip[m] = eq
	return eq


## 0x4b4760: 退出 (候选并回背包 → 排序)
func _leave() -> void:
	if not cands.is_empty():
		Sw4Bag.sort()
	cands = []
	menu.page = 0
	menu.sub = null


func on_leave() -> void:
	if not cands.is_empty():
		Sw4Bag.sort()
	cands = []


func on_close() -> void:
	on_leave()


## 0x4b6f40: 候选
func _build(cat: int, mask: int) -> void:
	Sw4Bag.sort()
	cands = []
	for id in Sw4Bag.order():
		var r := Sw4Bag.rec(int(id))
		if int(r.get("sub", 0)) == cat and int(r.get("x803", 0)) & mask:
			cands.append(int(id))


# ---------------- 输入 0x4b47b0 ----------------

func tick() -> void:
	var n := menu.members.size()
	if state == 1:
		if menu.rep(MainMenuSwd4.K_LEFT) or menu.rep(MainMenuSwd4.K_RIGHT):
			Game.play_sound(0x131)
			who = posmod(who + (1 if menu.rep(MainMenuSwd4.K_RIGHT) else -1), maxi(n, 1))
			menu.kb = true
			menu.f1_close()
		var up: bool = menu.rep(MainMenuSwd4.K_UP) or menu.wheel > 0
		var dn: bool = menu.rep(MainMenuSwd4.K_DOWN) or menu.wheel < 0
		if up or dn:
			Game.play_sound(0x12e)
			slot = posmod(slot + (-1 if up else 1), 6)
			menu.kb = true
			if menu.wheel != 0:
				menu.warp(Vector2(480, 105 + 40 * slot))
		var confirm: bool = menu.rep(MainMenuSwd4.K_ENTER) or menu.rep(MainMenuSwd4.K_SPACE)
		if not menu.kb:
			for i in n:
				if menu.in_rect(125, 10, 225 + 100 * i, 40):
					if menu.edge(MainMenuSwd4.K_LMB):
						Game.play_sound(0x131)
						menu.f1_close()
						who = i
					break
			for i in 6:
				if menu.in_rect(380, 90, 580, 130 + 40 * i):
					if i != slot:
						Game.play_sound(0x12e)
					slot = i
					if menu.edge(MainMenuSwd4.K_LMB):
						confirm = true
					break
		if confirm:
			Game.play_sound(0x12f)
			state = 2
			ctl.cur = 0
			ctl.top = 0
			_build(int(SLOTS[slot][0]), MASK[menu.slot_of(who)])
			ctl.total = cands.size() + 1
			ctl.vis = 6
		if menu.rep(MainMenuSwd4.K_RMB) or menu.rep(MainMenuSwd4.K_CTRL) or menu.rep(MainMenuSwd4.K_ESC):
			Game.play_sound(0x130)
			_leave()
		return
	# 子状态 2
	ctl.update(menu, menu.wheel)
	var ok: bool = menu.rep(MainMenuSwd4.K_ENTER) or menu.rep(MainMenuSwd4.K_SPACE)
	if not menu.kb:
		for i in 6:
			if i >= ctl.total:
				break
			if menu.in_rect(380, 90, 580, 120 + 30 * i):
				if i != ctl.cur:
					Game.play_sound(0x12e)
				ctl.cur = i
				if menu.edge(MainMenuSwd4.K_LMB):
					ok = true
				break
	if ok:
		Game.play_sound(0x12f)
		_equip(_member(), slot, pick)
		state = 1
		pick = 0
	elif menu.rep(MainMenuSwd4.K_RMB) or menu.rep(MainMenuSwd4.K_CTRL) or menu.rep(MainMenuSwd4.K_ESC):
		Game.play_sound(0x130)
		state = 1
		pick = 0


## 0x4b6d40(槽, 格, 节点)。属性加减 (0x486d60 / 0x487080) 在我们这里由 State.member_stats 按装备现算;
## 法寶成长记录: 卸下 0x487080 / 装上 0x486d60 → 0x487380 减 / 加节点加值 (生命 / 灵力 / 体力上限由 Sw4Artifact.apply_max 改,
## 攻防速等 State.member_stats 现算); 最后 0x4b6f27 0x470600(新, 0, 0, 1) 登记 (任何格子)。+0x575 / +0x576 两个字节未实现
func _equip(m: int, s: int, id: int) -> void:
	var eq := _eq(m)
	var old := int(eq[s])
	if id == 0:
		if old == 0:
			return
		if s == 0:
			Game.play_sound(0x135)
			menu.say("不能卸下武器!!", 320, 200)
			return
		Sw4Bag.add(old, 1, 1)   # 0x487570(候选表, 旧, 1, 模式 1): 回到新品数量
		if s >= 4:
			Sw4Artifact.apply_max(m, old, -1)
		eq[s] = 0
	else:
		if old != 0:
			Sw4Bag.add(old, 1, 2)   # 模式 2: 普通数量
			if s >= 4:
				Sw4Artifact.apply_max(m, old, -1)
		eq[s] = id
		Sw4Bag.take(id, 1)
		if s >= 4:
			Sw4Artifact.apply_max(m, id, 1)
		Sw4Artifact.add(id, 0, 0)
	State.inventory_changed.emit()


# ---------------- 绘制 0x4b4e10 ----------------

func draw(ci: CanvasItem) -> void:
	for mv in [pnl, box, desc]:
		mv.tick()
	_note = ""
	_desc = ""
	var m := _member()
	_draw_person(ci, menu.slot_of(who), m, pnl.ipos())
	if state == 1:
		_draw_slots(ci, box.ipos())
	else:
		_draw_cands(ci, Vector2(380, 38))
	var D := desc.ipos()
	Sw4Ui.act(ci, 9040, 0, D)
	Sw4Ui.para(ci, _note, D + Vector2(15, 5), 5, 440, 26)
	menu.f1_draw(ci, _desc)
	menu.f1_label(ci)


func _set_info(id: int) -> void:
	if id == 0:
		return
	var r := Sw4Bag.rec(id)
	_note = str(r.get("note", ""))
	_desc = str(r.get("desc", ""))


## 0x4b4f40(x, y)
func _draw_slots(ci: CanvasItem, o: Vector2) -> void:
	var c15 := Sw4Ui.pal(15)
	Sw4Ui.act(ci, 9024, 1, o)
	Sw4Ui.tx(ci, "角色所有裝備", o + Vector2(60, 10), Sw4Ui.F12, c15, 1, c15)
	Sw4Ui.tx(ci, "角色所有裝備", o + Vector2(59, 10), Sw4Ui.F12, c15, 1, c15)
	for i in menu.members.size():   # 队员名 (绝对坐标)
		var nm := str(State.member(menu.member_of(i)).get("name", ""))
		Sw4Ui.tx(ci, nm, Vector2(125 + 100 * i, 10), Sw4Ui.F20, c15, 1, c15)
		Sw4Ui.tx(ci, nm, Vector2(124 + 100 * i, 10), Sw4Ui.F20, c15, 1, c15)
	Sw4Ui.glow(ci, Rect2(118 + 100 * who, 4, 90, 30))
	var eq := _eq(_member())
	for i in 6:
		var id := int(eq[i])
		var nm2 := str(Sw4Bag.rec(id).get("name", "")) if id else "無"
		Sw4Ui.act(ci, 9066, int(SLOTS[i][2]), o + Vector2(5, 55 + 40 * i))
		Sw4Ui.tx(ci, "%s:%s" % [SLOTS[i][1], _ljust(nm2, 10)], o + Vector2(32, 60 + 40 * i), Sw4Ui.F20, Sw4Ui.pal(20), 4)
		if i == slot:
			cur_name = nm2
			_set_info(id)
			if i >= 4 and id:
				_draw_artifact(ci, id)
	Sw4Ui.glow(ci, Rect2(o.x + 2, o.y + 50 + 40 * slot, 200, 32))


## 法寶信息 (绝对坐标 16px 色 20, 0x4b5331 / 0x4b584c): 成长记录 0x471090(编号, 1) 有 → 「等級:  %5d/10」+0x12、「經驗值:%5d/%d」+0x16 / +0x34;
## 没有 → 等级 1, 经验 0 / (物品记录 +0x28 ÷ 10)
func _draw_artifact(ci: CanvasItem, id: int) -> void:
	var r := Sw4Bag.rec(id)
	var n := Sw4Artifact.find(id)
	var lv := int(n.lv) if not n.is_empty() else 1
	var ex := int(n.exp) if not n.is_empty() else 0
	var need := int(n.need) if not n.is_empty() else (int(r.get("x3e9", 0)) if r.get("x3e9") != null else 0) / 10
	Sw4Ui.tx(ci, "等級:  %5d/10" % lv, Vector2(120, 280), Sw4Ui.F16, Sw4Ui.pal(20), 4)
	Sw4Ui.tx(ci, "經驗值:%5d/%d" % [ex, need], Vector2(120, 305), Sw4Ui.F16, Sw4Ui.pal(20), 4)


## 0x4b54b0(380, 38)
func _draw_cands(ci: CanvasItem, o: Vector2) -> void:
	var c15 := Sw4Ui.pal(15)
	Sw4Ui.act(ci, 9024, 2, o)
	var title := "目前裝備" + str(SLOTS[slot][1])
	Sw4Ui.tx(ci, title, o + Vector2(60, 10), Sw4Ui.F12, c15, 1, c15)
	Sw4Ui.tx(ci, title, o + Vector2(59, 10), Sw4Ui.F12, c15, 1, c15)
	Sw4Ui.tx(ci, cur_name, o + Vector2(30, 28), Sw4Ui.F16, c15, 1, c15)
	Sw4Ui.tx(ci, cur_name, o + Vector2(29, 28), Sw4Ui.F16, c15, 1, c15)
	ctl.sx = o.x + 210
	ctl.sy = o.y
	ctl.home = Vector2(o.x + 100, o.y + 70)
	ctl.draw(ci)
	pick = 0
	for i in 6:
		var n := ctl.top + i
		var y := o.y + 60 + 30 * i
		if n >= cands.size():
			Sw4Ui.tx(ci, "無", Vector2(o.x + 15, y), Sw4Ui.F20, Sw4Ui.pal(7), 4)
			break
		var id: int = cands[n]
		var r := Sw4Bag.rec(id)
		Sw4Ui.tx(ci, str(r.get("name", "")), Vector2(o.x + 15, y), Sw4Ui.F20, Sw4Ui.pal(7), 4)
		Sw4Ui.tx(ci, "%2d" % Sw4Bag.total(id), Vector2(o.x + 170, y), Sw4Ui.F20, Sw4Ui.pal(7), 4)
		if i == ctl.cur:
			pick = id
			_set_info(id)
			if int(SLOTS[slot][0]) == 206:
				_draw_artifact(ci, id)
	Sw4Ui.glow(ci, Rect2(o.x + 2, o.y + 50 + 30 * ctl.cur, 200, 32))


## 0x4b59f0(槽, x, y)
func _draw_person(ci: CanvasItem, s: int, m: int, o: Vector2) -> void:
	var d := State.member(m)
	Sw4Ui.act(ci, 9024, 0, o)
	Sw4Ui.act(ci, 9024, 3, o + Vector2(20, 10))
	Sw4Ui.act(ci, 9018, s, o + Vector2(70, 135))   # +0x4e8 bit0 时第二次绘制 (参数 0x28) 未确认, 不画
	Sw4Ui.tx(ci, "%2d級" % int(d.lv), o + Vector2(12, 150), Sw4Ui.F16, Sw4Ui.pal(20), 4)
	Sw4Ui.tx(ci, "%8d" % int(d.exp), o + Vector2(64, 150), Sw4Ui.F16, Sw4Ui.pal(26), 4)
	var rows := [[int(d.hp), int(d.hp_max)], [int(d.mp), int(d.mp_max)], [int(d.sp), int(d.sp_max)]]
	for i in 3:
		var cur: int = rows[i][0]
		var mx: int = rows[i][1]
		var w := int(float(cur) / float(mx) * 84.0) if mx != 0 else 0
		Sw4Ui.bar(ci, 9080, i + 1, o + Vector2(50, 182 + 20 * i), maxf(w, 1))
		Sw4Ui.tx(ci, "    %4d/%4d" % [cur, mx], o + Vector2(20, 170 + 20 * i), Sw4Ui.F16, Sw4Ui.pal(20), 4)
		Sw4Ui.act(ci, 9081, i, o + Vector2(30, 185 + 20 * i))
	var st := State.member_stats(m)
	if state == 2:
		_draw_change(ci, m, o + Vector2(220, 20), st)
	for k in 5:
		var p := o + Vector2(140, 20 + 20 * k)
		Sw4Ui.tx(ci, STAT_ROWS[k][0], p, Sw4Ui.F12, Sw4Ui.pal(26), 4)
		Sw4Ui.tx(ci, "       %4d" % int(st.get(STAT_ROWS[k][1], 0)), p, Sw4Ui.F12, Sw4Ui.pal(20), 4)


## 0x4b6270: 换上光标所指候选后的值 B 与现值 A 逐项比较, 不同才画 B (「  %4d」12px 色 20) + 箭头 ACT 9068 (0 升 / 1 降)。
## 五项含法寶记录加值 (0x4b6385 / 0x4b64c1, member_stats 现算)。HP / 灵 / 体上限三行 (记录 +0x1a / +0x1c / +0x1e) 的比较画法未核对, 不画
func _draw_change(ci: CanvasItem, m: int, o: Vector2, a: Dictionary) -> void:
	var eq := _eq(m)
	var keep := int(eq[slot])
	eq[slot] = pick
	var b := State.member_stats(m)
	eq[slot] = keep
	for k in 5:
		var key: String = STAT_ROWS[k][1]
		var dv := int(b.get(key, 0)) - int(a.get(key, 0))
		if dv != 0:
			var p := o + Vector2(0, 20 * k)
			Sw4Ui.tx(ci, "  %4d" % int(b.get(key, 0)), p, Sw4Ui.F12, Sw4Ui.pal(20), 4)
			Sw4Ui.act(ci, 9068, 0 if dv > 0 else 1, p - Vector2(10, 10))


## "%-10s": 按 Big5 字节补空格
static func _ljust(s: String, n: int) -> String:
	return s + " ".repeat(maxi(n - Sw4Ui.nb(s), 0))
