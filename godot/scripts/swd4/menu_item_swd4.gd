class_name Sw4MenuItem
extends RefCounted
## 黑龙主菜单「物品」页 (规格 scratchpad/mmenu/item/spec.md)。init 0x4bbe20; 输入 0x4bc040 + 使用后延时 0x4bd2f0;
## 绘制 0x4bd3b0 → 页签 0x4bdca0(120,4) / 列表 0x4bd530 / 子菜单 0x4be680(360,150) / 选对象 (队员面板 0x4b3670 + 选择框 0x48e460)。
## 使用 0x4be770 → 效果 0x4bdd80 / 特效 0x4be5f0; 丢弃 0x4bed30; 整理 0x4bed00。
## 状态 [0xcb1924]: 0 列表 / 1 使用·丢弃子菜单 / 2 选对象 / 3 丢弃确认 / 0xa 指向傀儡
## 背包两种数量 (普通 +6 / 新品 +8) 与链表顺序见 Sw4Bag。

## 页签 → 类别码 (表 0x52ac8c): 新品 / 一般物品 / 武器 / 護具 / 飾品 / 法寶 / 劇情物品 / 整理
const TAB_CAT := [0xea60, 201, 202, 203, 204, 206, 205, 1]
const ROWS := 8
const MYSTERY_FRUIT := 3071   # 神秘果: 打开存档画面
const XUEJI := 3074           # 雪肌冰鲍: 升一级
const CRANE := 3075           # 符纸鹤: 世界地图回城选点
const TUDI := 3076            # 土地神符: 执行本地图的土地神事件
const LURE := 3058            # 诱妖小娃: 强制遇敌
const PUPPET := 4155          # 指向傀儡

var menu: MainMenuSwd4
var state := 0           # [0xcb1924]
var tab := 0             # [0xcb1928]
var hover_tab := -1
var sub_sel := 0         # [0xcb192c]
var target := 0          # [0xcaf8c0]
var selecting := false   # [0xcb1938]
var after := 0           # [0xcb1930] 使用后延时计数
var busy := false        # [0xcb1948]
var cur_id := 0          # [0xcb179c] 光标所指物品 (编号)
var usable := false      # [0xcb193c]
var bounce_t := 0        # 页签跳动 0xcaf8e0 ([0xcaf93c] 重来)
var ctl := Sw4Ui.ListCtl.new()   # 0xcb18b8
var lst := Sw4Ui.Mover.new()     # 0xcb1710 列表框
var desc := Sw4Ui.Mover.new()    # 0xcb16c8 说明栏
var pic := Sw4Ui.Mover.new()     # 0xcb1758 物品图
var _asking := false
var pup_n := 0           # [0xcb16c0] 指向傀儡: 拥有数量 (进状态 0xa 时取)
var pup_cur := 0         # [0xcb16c4] 傀儡光标
var pup_used := false    # [0xcb1940] 1 = 问的是「回收」(原来已放置)
var _pup_ask := false    # 傀儡确认框开着 ([0xac4dd8] != 0)


func _init(m: MainMenuSwd4) -> void:
	menu = m
	for mv in [lst, desc, pic]:
		mv.mode = 3
		mv.speed = 4
	lst.setup(-200, 38, 105, 38)
	desc.setup(90, 480, 90, 345)
	pic.setup(640, 80, 450, 80)
	ctl.act = 9042
	ctl.vis = ROWS
	ctl.thumb_w = 13
	ctl.track = 235
	ctl.total = Sw4Bag.count(Sw4Bag.NEW_CAT)


func cat() -> int:
	return TAB_CAT[tab]


func rows() -> Array:
	return Sw4Bag.list(cat()) if cat() != 1 else []


func rec(id: int) -> Dictionary:
	return Sw4Bag.rec(id)


## 0x4bd8b8: 可用 = (sub == 201 且 x7d5[3] == 1) 或 x7d5[3] == 0
static func can_use(r: Dictionary) -> bool:
	var x: Array = r.get("x7d5", [0, 0, 0, 0])
	var u := int(x[3]) if x.size() > 3 else 0
	return (int(r.get("sub", 0)) == 201 and u == 1) or u == 0


static func all_targets(r: Dictionary) -> bool:
	var x: Array = r.get("x7d5", [0, 0, 0, 0])
	return x.size() > 1 and int(x[1]) == 1


func _back_to_list() -> void:
	state = 0
	selecting = false
	sub_sel = 0
	target = 0
	menu.select_mode = false


# ---------------- 输入 0x4bc040 ----------------

func tick() -> void:
	if state == 0:
		ctl.update(menu, menu.wheel)
	var tab_changed := false
	var confirm := false
	# 方向键
	if menu.rep(MainMenuSwd4.K_UP):
		if state == 1:
			Game.play_sound(0x12e)
			sub_sel = 1 if sub_sel - 1 < 0 else sub_sel - 1
		if state == 0xa and not _pup_ask:   # 0x4bc0d0: 傀儡光标 −1 回绕
			Game.play_sound(0x12e)
			pup_cur -= 1
			if pup_cur < 0:
				pup_cur = pup_n - 1
		menu.kb = true
	if menu.rep(MainMenuSwd4.K_DOWN):
		if state == 1:
			Game.play_sound(0x12e)
			sub_sel = 0 if sub_sel + 1 > 1 else sub_sel + 1
		if state == 0xa and not _pup_ask:   # 0x4bc17b: +1 回绕
			Game.play_sound(0x12e)
			pup_cur += 1
			if pup_cur >= pup_n:
				pup_cur = 0
		menu.kb = true
	for d in [[MainMenuSwd4.K_LEFT, -1], [MainMenuSwd4.K_RIGHT, 1]]:
		if menu.rep(d[0]):
			if state == 0:
				tab = posmod(tab + int(d[1]), 8)
				tab_changed = true
			elif menu.members.size():
				target = posmod(target + int(d[1]), menu.members.size())
			menu.kb = true
	# 鼠标 (只在非键盘模式)
	hover_tab = -1
	if not menu.kb:
		match state:
			0:
				for i in 8:
					if menu.in_rect(120, 4, 146 + 26 * i, 36):
						hover_tab = i
						if menu.edge(MainMenuSwd4.K_LMB):
							tab = i
							tab_changed = true
							if i == 7:
								confirm = true
						break
				for i in ROWS:
					if menu.in_rect(120, 70, 390, 100 + 30 * i):
						if i < ctl.total:
							if i != ctl.cur:
								Game.play_sound(0x12e)
							ctl.cur = i
							if menu.edge(MainMenuSwd4.K_LMB):
								confirm = true
						break
			1:
				for i in 2:
					if menu.in_rect(360, 150, 424, 176 + 26 * i):
						if i != sub_sel:
							Game.play_sound(0x12e)
						sub_sel = i
						if menu.edge(MainMenuSwd4.K_LMB):
							confirm = true
						break
			2:
				for k in menu.members.size():
					var p: Vector2 = menu.panels[k].ipos()
					if menu.in_rect(p.x, p.y, p.x + 265, p.y + 148):
						if k != target:
							Game.play_sound(0x12e)
						target = k
						if menu.edge(MainMenuSwd4.K_LMB):
							confirm = true
						break
			0xa:   # 0x4bc6d0: x∈[220,520), y∈[40, 70+30i)
				if not _pup_ask:
					for i in pup_n:
						if menu.in_rect(220, 40, 520, 70 + 30 * i):
							if pup_cur != i:
								Game.play_sound(0x12e)
							pup_cur = i
							if menu.edge(MainMenuSwd4.K_LMB):
								confirm = true
							break
	if state == 0xa and _pup_ask:   # 0x4bc794 / 0x4bcd63: 轮询确认框 0x48d230
		var a := menu.answer()
		if a >= 0:
			_pup_ask = false
			if _pup_answer(a):
				return
	if state == 3:
		_poll_discard()
	if tab_changed:   # 0x4bc7b6
		ctl.total = Sw4Bag.count(cat()) if cat() != 1 else 0
		ctl.top = 0
		if ctl.cur >= ctl.total:
			ctl.cur = 0
		bounce_t = 0
		menu.f1_close()
		Game.play_sound(0x131)
		ctl.update(menu, 0)
	if menu.rep(MainMenuSwd4.K_ENTER) or menu.rep(MainMenuSwd4.K_SPACE):
		confirm = true
	if confirm:
		if cat() == 1:   # 整理
			Game.play_sound(0x133)
			Sw4Bag.tidy()
			state = 0
			menu.say("整理完畢!!", 320, 200, 80)
		elif ctl.total > 0:
			if _confirm():
				return
	if menu.rep(MainMenuSwd4.K_RMB) or menu.rep(MainMenuSwd4.K_CTRL) or menu.rep(MainMenuSwd4.K_ESC):
		Game.play_sound(0x130)
		match state:
			0:
				menu.page = 0
				menu.sub = null
				menu.select_mode = false
			0xa:   # 仅 [0xac4dd8] == 0 时回状态 0 (不清其他变量)
				if not _pup_ask:
					state = 0
			3:
				menu.msg_close()
				_asking = false
				_back_to_list()
			_:
				state -= 1
				selecting = false
				sub_sel = 0
				target = 0
				menu.select_mode = false
	_after_tick()


## 0x4bd2f0: 状态 2 用掉后 15 帧解锁; 用完了回列表, 没用完留在选对象可连续用
func _after_tick() -> void:
	if state == 2 and after != 0:
		after += 1
		if after >= 15:
			after = 0
			busy = false
			if Sw4Bag.total(cur_id) == 0:
				_back_to_list()


## 确认分派 (跳表 0x4bd2c7 / 0x4bd2df)。返回 true = 本帧结束
func _confirm() -> bool:
	var r := rec(cur_id)
	match state:
		0:
			Game.play_sound(0x12f)
			if cur_id == PUPPET:   # 0x4bc91c: 进状态 0xa (Sw4Puppet)
				selecting = false
				sub_sel = 0
				target = 0
				pup_cur = 0
				pup_n = mini(Sw4Bag.total(PUPPET), Sw4Puppet.MAX)
				state = 0xa
				menu.warp(Vector2(310, 60))
			elif int(r.get("sub", 0)) == 205 and int(r.get("atk_id", 0)) > 0:
				menu.pending_event = int(r.atk_id)   # 关菜单 0x4b2210(0x40000000) 后执行事件 (4.3), 不扣
				menu.close_menu(0)
				return true
			else:
				state = 1
				menu.warp(Vector2(400, 165))
		1:
			if sub_sel == 0:
				if not can_use(r):
					menu.say("這個物品不能使用!!")
					Game.play_sound(0x135)
					return false
				Game.play_sound(0x12e)
				if cur_id == MYSTERY_FRUIT:
					Game.play_sound(0x132)
					_open_save()   # 0x4a5770(0x10000000): 存档画面写档时才扣 (0x4bee50)
					state = 0
				elif cur_id in [TUDI, CRANE, LURE]:
					if _use():
						Game.play_sound(0x132)
						state = 0
						return true
				else:
					state = 2
					selecting = true
					menu.select_mode = true
			else:
				if int(r.get("sub", 0)) == 205:
					Game.play_sound(0x135)
					menu.say("此物品無法丟棄!!")
				else:
					Game.play_sound(0x12f)
					state = 3
					_asking = true
					menu.ask("確定要丟棄嗎? %B放棄./%B確定.", 180, 150, 320, 64)
					menu.warp(Vector2(386, 180))
		0xa:
			if not _pup_ask:
				_pup_open_ask()
		2:
			if busy:
				return false
			if _use():
				Game.play_sound(0x132)
				after = 1
				return true
	return false


## 状态 3: 轮询确认框 (0x48d230); 第 2 项「確定」→ 丢弃
func _poll_discard() -> void:
	var a := menu.answer()
	if a < 0:
		return
	_asking = false
	if a == 1:
		Game.play_sound(0x134)
		_discard()
	else:
		Game.play_sound(0x130)
	_back_to_list()


## 0x4bed30: 剧情物品不能丢; 新品页先扣新品; 只扣 1 个且不移到最前 ([0x529b34] = 0);
## 扣之前 0x4bedb5: 0x471a50(8, 节点 +0x30 = 记录 +0x24 售价 (u16), 0) —— 装着 x41a 0x3b 的法宝成长计数 (种类 8 当场 0x471680 结算)
func _discard() -> void:
	if int(rec(cur_id).get("sub", 0)) == 205:
		return
	Sw4Artifact.count(8, int(rec(cur_id).get("price", 0)) & 0xffff, 0)
	Sw4Bag.take(cur_id, 1, cat() == Sw4Bag.NEW_CAT, false)
	menu.emit_inventory()
	ctl.total = Sw4Bag.count(cat())
	if ctl.cur >= ctl.total:
		ctl.cur = maxi(ctl.total - 1, 0)


func _open_save() -> void:
	var s := SaveLoadScreen.new()
	s.mode = "save"
	s.thumb = menu.field.menu_thumb if menu.field else null
	s.field = menu.field
	menu.add_child(s)
	await s.closed
	if s.saved:   # 0x4bee50: 存档画面真的写了档才扣 1 个神秘果
		Sw4Bag.take(MYSTERY_FRUIT, 1)
		menu.emit_inventory()


## 0x4be770: 地图上使用 (返回 true = 成功)
func _use() -> bool:
	var r := rec(cur_id)
	match cur_id:
		TUDI:   # 0x408b50 查 MAPS.DAT 第 18 段 + 旗标 0x2c
			var qs: GDScript = Sw4MenuQishu
			var ev: int = int(qs.call("tudi_event", int(menu.field.map_id))) if menu.field and qs.has_method("tudi_event") else -1
			if ev < 0 or State.test_flag(0x2c):
				Game.play_sound(0x135)
				menu.say("現在無法使用!!", 320, 200)
				return false
			_consume()
			menu.pending_event = ev
			Game.play_sound(0x2dc)
			menu.close_menu(0)
			return true
		CRANE:   # 0x4be89e: 0x489070(1) && !旗标 0x2b && 地图标志 0x80; 这里不扣, 选「是」时 WorldMapSwd4 扣 (0x48952b)
			if not (WorldMapSwd4.arm(1) and not State.test_flag(0x2b) and menu.field != null and int(menu.field.map_flags()) & 0x80):
				Game.play_sound(0x135)
				menu.say("現在無法使用!!", 320, 200)
				return false
			menu.pending_worldmap = WorldMapSwd4.node_for_map(int(menu.field.map_id))
			menu.close_menu(0)
			Game.play_sound(0x2dc)
			return true
		LURE:   # 0x408570(队长, 步数, 强制 1)
			var bf: int = menu.field.lure_battle() if menu.field else 0
			if bf <= 0:
				Game.play_sound(0x135)
				menu.say("現在無法使用!!", 320, 200)
				return false
			_consume()
			menu.pending_battle = bf
			menu.close_menu(0)
			return true
	if all_targets(r):
		var ok := false
		for k in menu.members.size():
			if effect(menu.member_of(k), r, cur_id):
				ok = true
		if not ok:
			Game.play_sound(0x135)
			menu.say("目前不需要恢復!!")
			return false
		for k in menu.members.size():
			_fx(k)
	else:
		if not effect(menu.member_of(target), r, cur_id):
			Game.play_sound(0x135)
			menu.say("等級已到上限!!" if cur_id == XUEJI else "此角色並不需要恢復!!")
			return false
		_fx(target)
	_consume()
	return true


## 0x4be5f0(k): 特效 0x3fc 于 (面板 k + (100, 70)) (资源未确认, 不画) + 音效 0x2ca
func _fx(_k: int) -> void:
	Game.play_sound(0x2ca)


## 扣除公共尾 0x4bec2c: 新品页先扣新品; 没扣光则节点移到最前; 重算总数, 光标 / 顶行归 0
func _consume() -> void:
	Game.play_sound(0x2ca)
	Sw4Bag.take(cur_id, 1, cat() == Sw4Bag.NEW_CAT, true)
	menu.emit_inventory()
	ctl.total = Sw4Bag.count(cat())
	ctl.top = 0
	ctl.cur = 0
	busy = true


## 0x4bdd80(队员, 记录): 返回 true 成功
static func effect(m: int, r: Dictionary, id: int) -> bool:
	var d := State.member(m)
	if id == XUEJI:   # 升一级: 经验 = 下一级, 0x4045a0 重算, 复活, 学该级法术
		if int(d.lv) >= State.SWD4_LV_CAP:
			return false
		d.exp = State.exp_threshold(int(d.lv), m)
		State._level_up(m)
		return true
	var fh := int(r.get("fx_hp", 0))
	var fm := int(r.get("fx_mp", 0))
	var fs := int(r.get("fx_sp", 0))
	if int(r.get("flags", 0)) & 0x10:   # 永久加成: 命 / 灵 / 体 上限与现值, 攻防仙攻仙防 (防原版加两次, 照搬)
		d.hp_max = int(d.hp_max) + fh
		d.hp = int(d.hp) + fh
		d.mp_max = int(d.mp_max) + fm
		d.mp = int(d.mp) + fm
		d.sp_max = int(d.sp_max) + fs
		d.sp = int(d.sp) + fs
		d.atk = int(d.get("atk", 0)) + int(r.get("fx_atk", 0))
		d.def = int(d.get("def", 0)) + 2 * int(r.get("fx_def", 0))
		d.matk = int(d.get("matk", 0)) + int(r.get("fx_matk", 0))
		d.mdef = int(d.get("mdef", 0)) + int(r.get("fx_mdef", 0))
		return true
	var dead := int(d.hp) <= 0
	var need := (fh > 0 and int(d.hp) != int(d.hp_max)) or (fm > 0 and int(d.mp) != int(d.mp_max)) \
		or (fs > 0 and int(d.sp) != int(d.sp_max))
	if int(r.get("x7d8", 0)) & 1 and dead:   # 可复活 (记录 +0xf8 & 0x10)
		need = true
		dead = false
	if not need or dead:
		return false
	d.hp = mini(int(d.hp) + fh, int(d.hp_max))
	d.mp = mini(int(d.mp) + fm, int(d.mp_max))
	d.sp = mini(int(d.sp) + fs, int(d.sp_max))
	return true


func on_close() -> void:
	menu.select_mode = false


# ---------------- 绘制 0x4bd3b0 ----------------

func draw(ci: CanvasItem) -> void:
	lst.tick()
	desc.tick()
	pic.tick()
	bounce_t += 1
	if selecting:   # 选对象: [0xcaf95c] = 1, 只画队员面板 + 选择框
		menu.select_mode = true
		Sw4Ui.pulse_step()
		var all := all_targets(rec(cur_id))
		for k in menu.members.size():
			var p: Vector2 = menu.panels[k].ipos()
			MainMenuSwd4.draw_panel(ci, menu.slot_of(k), p)
		for k in menu.members.size():
			if all or k == target:
				var p2: Vector2 = menu.panels[k].ipos()
				Sw4Ui.select_box(ci, p2 + Vector2(120, 62), 260, 132)
		return
	menu.select_mode = false
	_draw_tabs(ci)
	_draw_list(ci)
	if state == 0xa:
		_draw_puppets(ci)


## 0x4bdafc: 傀儡清单 九宫格 0x48de10(9002, 220, 40, 300, 30·数量+10, 1) (末参数 1 的含义未确认, 按普通九宫格画);
## 行 i: Sw4Puppet.label 20px 色 20 flags 4 于 (230, 50+30i); 光棒 0x49a9e0(218, 40+30i, 300, 32)
func _draw_puppets(ci: CanvasItem) -> void:
	Sw4Ui.nine(ci, Rect2(220, 40, 300, 30 * pup_n + 10))
	for i in pup_n:
		Sw4Ui.tx(ci, Sw4Puppet.label(menu.field, i), Vector2(230, 50 + 30 * i), Sw4Ui.F20, Sw4Ui.pal(20), 4)
		if i == pup_cur:
			Sw4Ui.glow(ci, Rect2(218, 40 + 30 * i, 300, 32))


## 0x4bd113: 已放置 → 问回收; 闲置 → 问使用。0x48cf50 + 0x48d700(1) + 0x48d080(250,100,340,64), 鼠标移到 (488,134)
func _pup_open_ask() -> void:
	pup_used = not Sw4Puppet.hidden(menu.field, pup_cur)
	menu.msg_close()
	menu.ask("使用中 要回收嗎? %B確定./%B放棄." if pup_used else "閒置中 要使用嗎? %B確定./%B放棄.", 250, 100, 340, 64)
	_pup_ask = true
	menu.warp(Vector2(488, 134))


## 0x4bcd94: 答 0 (確定) → 回收 (留在状态 0xa) / 放置 (关菜单 0x4b2210(0x40000000))
## 返回 true = 菜单已关
func _pup_answer(a: int) -> bool:
	var was_used := pup_used
	pup_used = false
	if a != 0 or menu.field == null:
		return false
	if was_used:
		Sw4Puppet.recycle(menu.field, pup_cur)
		return false
	Sw4Puppet.place(menu.field, pup_cur)
	menu.close_menu(0)
	return true


## 0x4bdca0(120, 4)
func _draw_tabs(ci: CanvasItem) -> void:
	for i in 8:
		if i == tab:
			Sw4Ui.act(ci, 9061, i, Vector2(120 + 26 * i, UiAct.bounce(4.0, maxi(bounce_t - 1, 0))))
		else:
			Sw4Ui.act(ci, 9060, i, Vector2(120 + 26 * i, 4))
	MainMenuSwd4.draw_hint(ci, (hover_tab if hover_tab >= 0 else tab) + 10)


## 0x4bd530
func _draw_list(ci: CanvasItem) -> void:
	var L := lst.ipos()
	var D := desc.ipos()
	Sw4Ui.act(ci, 9023, 0, L)
	Sw4Ui.act(ci, 9040, 0, D)
	var c15 := Sw4Ui.pal(15)
	Sw4Ui.tx(ci, "物品名", L + Vector2(20, 8), Sw4Ui.F12, c15, 1, c15)
	Sw4Ui.tx(ci, "數量", L + Vector2(200, 8), Sw4Ui.F12, c15, 1, c15)
	ctl.sx = L.x + 280
	ctl.sy = L.y
	ctl.home = Vector2(L.x + 100, L.y + 45)
	ctl.draw(ci)
	cur_id = 0
	var ids := rows()
	for i in ROWS:
		var n := ctl.top + i
		if n >= ids.size():
			break
		var id: int = ids[n]
		var r := rec(id)
		var col := 21
		if can_use(r):
			col = 20
		elif int(r.get("sub", 0)) == 205:
			col = 20 if (id == PUPPET or int(r.get("atk_id", 0)) > 0) else 33
		var cnt := Sw4Bag.new_n(id) if cat() == Sw4Bag.NEW_CAT else Sw4Bag.normal(id)
		var nm := str(r.get("name", ""))
		var y := L.y + 40 + 30 * i
		if i == ctl.cur:
			Sw4Ui.tx(ci, nm, Vector2(L.x + 19, y - 1), Sw4Ui.F20, Sw4Ui.pal(col), 4)
			Sw4Ui.tx(ci, "%2d" % cnt, Vector2(L.x + 199, y - 1), Sw4Ui.F20, Sw4Ui.pal(7), 4)
			Sw4Ui.glow(ci, Rect2(L.x, L.y + 30 + 30 * i, 280, 32))
			cur_id = id
			usable = can_use(r)
			Sw4Ui.para(ci, str(r.get("note", "")), D + Vector2(15, 5), 3, 440, 26)
		else:
			Sw4Ui.tx(ci, nm, Vector2(L.x + 20, y), Sw4Ui.F20, Sw4Ui.pal(col), 4)
			Sw4Ui.tx(ci, "%2d" % cnt, Vector2(L.x + 200, y), Sw4Ui.F20, Sw4Ui.pal(7), 4)
	if state == 1:
		_draw_sub(ci)
	# 物品图: ACT = 物品编号 动作 0, 2D 帧画在移动器 (450,80) (0x4963a0); 3D 帧 (0x4964c0) 未实现。
	# 物品 ACT 的锚点没导出, 这里按左上角画 ObjData 导出的图标
	if cur_id:
		var icon := str(rec(cur_id).get("icon", ""))
		if icon != "":
			var t := UiAct._texture(icon)   # 缓存 (每帧新建贴图会在渲染前被释放)
			if t:
				ci.draw_texture(t, pic.ipos())
	menu.f1_draw(ci, str(rec(cur_id).get("desc", "")) if cur_id else "")
	menu.f1_label(ci)


## 0x4be680(360, 150)
func _draw_sub(ci: CanvasItem) -> void:
	Sw4Ui.nine(ci, Rect2(360, 150, 64, 64))
	Sw4Ui.tx(ci, "使用", Vector2(370, 158), Sw4Ui.F20, Sw4Ui.pal(7 if usable else 14), 4)
	Sw4Ui.tx(ci, "丟棄", Vector2(370, 184), Sw4Ui.F20, Sw4Ui.pal(7), 4)
	Sw4Ui.glow(ci, Rect2(360, 150 + 26 * sub_sel, 64, 30))
