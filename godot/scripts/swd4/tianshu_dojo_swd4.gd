class_name Sw4TsDojo
extends RefCounted
## 黑龙 (SWD4.exe) 天书状态 7「仙術道場」(设施类型 17; 类型名表 0x52acf0 + 17·32)。规格: scratchpad/ts4/s7/spec.md
## 子画面 t.dojo_sub = [0xee1034]: 0 修练清单 / 1「是否替換?」/ 2「是否撤回?」/ 3 装备仙术 (设施详情按钮 3 置 3)
## 输入 0x4ea2a0 (跳表 0x4eb321; 子画面 3 → 0x4eb340), 绘制 [0xee1034]==3 ? 0x4ed730 : 0x4eda00。
## 数据: State.sw4_train = 当前修练 0xab8f70 {id +4, prog +6, need +8, done +0xc};
##       State.sw4_learned = 已修练表 [0xab8f40] (节点同上, 表头在前); State.sw4_magic = 已装备仙术 0xac0de0 + k·0x250 (8 格 u16)。
## 妖怪 ObjData +0x42 (x41a) = 能教的仙术; 仙术 +0xae 等级 (level), +0xca 所需修练点 (x7e4, u16), +0x13f 说明 (desc)。
## 没有金钱 / 物品消耗, 不改角色数组。

var t: TianshuSwd4

const L := Vector2(27, 42)     # [0x52b198] / [0x52b19c] 左窗
const R := Vector2(260, 42)    # [0x52b1a0] / [0x52b1a4] 右窗
const D := Vector2(215, 150)   # [0x52b1a8] / [0x52b1ac] 确认框
const B := Vector2(27, 42)     # [0x52b1b0] / [0x52b1b4] 装备子画面
const BAR_COL := Color8(0x9b, 0x5f, 0x23, 0x96)   # 0x969B5F23 (0x428200 模式 2)

# 子画面 0
var items: Array = []    # 0xee0dd8 + 12i: {type +0, fac +4, mon +8}; 项数 [0xee114c]; 绘制里每帧重建
var cur := 1             # [0x52b18c] (静态初值 1)
var top := 0             # [0xee1148]
var btn := 0             # [0xee103c] 确认框 0 是 / 1 否
var slot_out := 0        # [0xee1030] 0x4ef630 输出的槽号
# 子画面 3
var mode := 0            # [0xee1038] 0 左表 / 1 右表 / 2 右表选被替换格
var l_top := 0           # [0xee1150]
var l_cnt := 0           # [0xee1154]
var l_cur := 1           # [0x52b190]
var r_top := 0           # [0xee1158]
var r_cnt := 0           # [0xee115c]
var r_cur := 1           # [0x52b194]
var sel_id := 0          # [0xee1040] 左光标仙术号 (只在模式 0 绘制左表时更新)


func _init(tt: TianshuSwd4) -> void:
	t = tt


## 原版进状态 7 没有 init (各全局沿用)
func enter() -> void:
	pass


# ---------------- 数据: 已修练表 / 当前修练 / 已装备 ----------------

static func _node(src: Dictionary) -> Dictionary:
	return {"id": int(src.get("id", 0)), "prog": int(src.get("prog", 0)), "need": int(src.get("need", 0)), "done": int(src.get("done", 0))}


## 0xab8f70 (空字典 = 全 0)
static func train() -> Dictionary:
	if State.sw4_train.is_empty() or not State.sw4_train.has("id"):
		State.sw4_train = _node({})
	return State.sw4_train


## 0x488a30(src): 编号 0 → 不处理; 表里有同编号 → 覆盖 +6/+8/+0xc; 否则新节点插到表头 ([0xc0f470]++)
static func learned_save(src: Dictionary) -> void:
	var id := int(src.get("id", 0))
	if id == 0:
		return
	for n in State.sw4_learned:
		if int(n.id) == id:
			n.prog = int(src.get("prog", 0))
			n.need = int(src.get("need", 0))
			n.done = int(src.get("done", 0))
			return
	State.sw4_learned.push_front(_node(src))


## 0x488c50(id): 节点 (引用) / 无 → {}
static func learned_find(id: int) -> Dictionary:
	for n in State.sw4_learned:
		if int(n.id) == (id & 0xffff):
			return n
	return {}


## 0x488ba0(id)
static func learned_has(id: int) -> bool:
	return not learned_find(id).is_empty()


## 0x488bf0(i): 第 i 个节点的编号, 越界 0
static func learned_at(i: int) -> int:
	return int(State.sw4_learned[i].id) if i >= 0 and i < State.sw4_learned.size() else 0


## 0xac0de0 8 格 (k = 8 时原版读到第 9 条记录, 视为 0)
static func magic() -> Array:
	while State.sw4_magic.size() < 8:
		State.sw4_magic.append(0)
	return State.sw4_magic


static func _mg(k: int) -> int:
	var m := magic()
	return int(m[k]) if k < 8 else 0


## 0x4ef120(id): 已有 → 0; 写进第一个空格 → 1; 8 格全满 → 1 (未写入)
static func magic_add(id: int) -> int:
	var m := magic()
	for k in 8:
		if int(m[k]) == (id & 0xffff):
			return 0
		if int(m[k]) == 0:
			m[k] = id & 0xffff
			return 1
	return 1


## 0x4ef1b0(id): 清掉第一个等于 id 的格
static func magic_del(id: int) -> bool:
	var m := magic()
	for k in 8:
		if int(m[k]) == (id & 0xffff):
			m[k] = 0
			return true
	return false


static func _obj(id: int) -> Dictionary:
	return Battle.obj(id) if id > 0 else {}


static func _spell_need(sp: Dictionary) -> int:
	return int(sp.get("x7e4", 0)) & 0xffff   # +0xca 按 u16 读


# ---------------- 设施槽位操作 ----------------

## 0x4ef630(idx): 清单第 idx 项 (1 起) 的妖怪所在节点; [0xee1030] = 槽号
func _find_slot(idx: int) -> Dictionary:
	var fac := 0
	var mon := 0
	for i in items.size():
		if i + 1 == idx:
			fac = int(items[i].fac)
			mon = int(items[i].mon)
	for n in State.sw4_fac:
		if int(n.id) != fac:
			continue
		for j in int(n.cap):
			if int(Sw4Facility.slot(n, j)[0]) == mon:
				slot_out = j
				return n
	return {}


## 0x4f2fe0(dest, src, j): src 槽 j 的关联 = dest 编号; dest 第一个空槽 = [妖怪, src 编号]; dest +0x134 +1
static func _put(dest: Dictionary, src: Dictionary, j: int) -> void:
	var s := Sw4Facility.slot(src, j)
	s[1] = int(dest.id)
	for k in int(dest.cap):
		if int(Sw4Facility.slot(dest, k)[0]) == 0:
			dest.slots[k] = [int(s[0]), int(src.id), 0]
			dest.cnt = int(dest.cnt) + 1
			return


## 0x4f30c0(节点, k): 移走槽 k−1 的妖怪 (类型 16 清位置字节, +0x134 −1); 关联为 0 → 音 0x0a 返回 false;
## 再在住屋 (编号 = 关联) 里找「同妖怪且关联 = 本设施」的槽清其关联, 找到返回 true
static func _remove(n: Dictionary, k: int) -> bool:
	var m := 0
	var h := 0
	var fid := 0
	for j in int(n.cap):
		if j == k - 1 and int(Sw4Facility.slot(n, j)[0]) != 0:
			var s := Sw4Facility.slot(n, j)
			m = int(s[0])
			h = int(s[1])
			fid = int(n.id)
			n.slots[j] = [0, 0, 0]
			n.cnt = int(n.cnt) - 1
			break
	if h == 0:
		Game.play_sound(0x0a)
		return false
	for w in State.sw4_fac:
		if int(w.id) != h:
			continue
		for j in int(w.cap):
			var s := Sw4Facility.slot(w, j)
			if int(s[0]) == m and int(s[1]) == fid:
				s[1] = 0
				return true
	return false


# ---------------- 规则 ----------------

## 0x4ef220: 派清单光标项的妖怪去当师范 (对每个类型 17 节点, 不 break)
func _assign() -> void:
	var h := _find_slot(top + cur)
	if h.is_empty():
		return
	var s := slot_out
	var rec := _obj(int(Sw4Facility.slot(h, s)[0]))
	var sp_id := int(rec.get("x41a", 0))
	var sp := _obj(sp_id)
	for tn in State.sw4_fac:
		if int(tn.type) != 17:
			continue
		if int(tn.cnt) < int(tn.cap):
			_put(tn, h, s)
			var p := learned_find(sp_id)
			if p.is_empty():
				var tr := train()
				tr.id = sp_id
				tr.need = _spell_need(sp)
				learned_save(tr)   # +6 / +0xc 保持 0xab8f70 原值
			else:
				State.sw4_train = _node(p)
			t.dojo_sub = 0
			cur = 1
		else:
			t.dojo_sub = 1
			btn = 1


## 0x4ef3d0: 「是否替換?」选是 (只处理第一个类型 17 节点)
func _replace() -> void:
	var h := _find_slot(top + cur)
	if h.is_empty():
		return
	var s := slot_out
	var rec := _obj(int(Sw4Facility.slot(h, s)[0]))
	var sp_id := int(rec.get("x41a", 0))
	var sp := _obj(sp_id)
	for tn in State.sw4_fac:
		if int(tn.type) != 17:
			continue
		if _remove(tn, 1):
			_put(tn, h, s)
		else:
			t.hint = "交換怪物發生錯誤"   # sprintf(0xee12f0 = 底栏提示)
		learned_save(train())
		var p := learned_find(sp_id)
		if p.is_empty():
			State.sw4_train = {"id": sp_id, "prog": 0, "need": _spell_need(sp), "done": 0}
		else:
			State.sw4_train = _node(p)
		t.dojo_sub = 0
		cur = 1
		return


## 0x4ef590: 「是否撤回?」选是: 当前道场满员才移走槽 0 (不满员什么都不做, 框不关)
func _withdraw() -> void:
	for n in State.sw4_fac:
		if int(n.cnt) == int(n.cap) and int(n.id) == t.cur_fac:
			if _remove(n, 1):
				Sw4Facility.compact(n)   # 0x4e73a0
			learned_save(train())
			State.sw4_train = _node({})
			t.dojo_sub = 0
			cur = 1


# ---------------- 输入 0x4ea2a0 ----------------

func tick() -> void:
	t.mouse_moved()   # 0x4ea2b3
	match t.dojo_sub:
		0:
			_tick_list()
		1, 2:
			_tick_confirm(t.dojo_sub)
		3:
			_tick_equip()


## 工具栏 (0x4ea47f / 0x4eb53b / 0x4ec4f3, 与其它状态相同): 返回 true = 已切页, 本帧结束
func _toolbar() -> bool:
	if not t.rep(TianshuSwd4.K_LMB):
		return false
	var m := t.mouse()
	if not (m.y > 0 and m.y < 30):   # ([0xee13f4], [0xee13f4] + 0x1e)
		return false
	for k in 4:
		if m.x > TianshuSwd4.BTN_X[k] and m.x < TianshuSwd4.BTN_X[k] + 30:
			if k + 1 == t.tab:
				return false
			t.to_toolbar()
			t.tab = k + 1
			t.open_tab(k + 1)
			t.house_sub = 0
			cur = 1
			if t.dojo_sub == 3:
				mode = 0   # 子画面 3 另置 [0xee1038]=0; [0xee1034] 不改 (原版怪癖)
			if k == 3:   # 離開: 面板滑出 (0x4cc2d0 左 0→−320 / 右 326→640, 音 0x23) + 0x4d17d0(备份镜头)
				t.slide_out()
				t.cam_restore()
			else:
				Game.play_sound(0x21)
			return true
	return false


func _exit_keys(rmb_rep := false) -> bool:
	var rmb := t.rep(TianshuSwd4.K_RMB) if rmb_rep else t.edge(TianshuSwd4.K_RMB)
	return rmb or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL)


## 通用滚动: 返回 [首行, 光标]
static func _key_up(tp: int, c: int) -> Array:
	c -= 1
	if c < 1:
		tp = maxi(tp - 1, 0)
		c = 1
	return [tp, c]


static func _key_down(tp: int, c: int, cnt: int, page: int, over: int) -> Array:
	c += 1
	if c > page:
		tp += 1
		if tp > cnt - page:
			tp = cnt - page
		c = over
	if tp + c > cnt:
		c = cnt - tp
	return [tp, c]


static func _page_down(tp: int, cnt: int, page: int) -> int:
	if cnt - tp > page:
		tp += page
		if cnt - tp < page:
			tp = cnt - page
	return tp


static func _page_up(tp: int, page: int) -> int:
	if tp > 0:
		tp = maxi(tp - page, 0)
	return tp


## 子画面 0 (0x4ea316)
func _tick_list() -> void:
	var cnt := items.size()
	var n := mini(12, cnt - top)
	var node := _find_slot(top + cur)
	var m := t.mouse()
	if m.x > L.x + 0x14 and m.x < L.x + 0xb4:
		for i in n:
			if m.y > L.y + 0x4b + 25 * i and m.y < L.y + 0x64 + 25 * i and not t.kb_used:
				if cur != i + 1:
					cur = i + 1
					Game.play_sound(0x20)
				break
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		t.goto_house(t.cur_fac)   # 0x4d5a00 (不 return)
		cur = 1
		Game.play_sound(0x1f)
	if _toolbar():
		return
	if t.edge(0x7a) and State.test_flag(0x1f45) and learned_has(int(train().id)):   # 调试: 立刻修成
		var tr := train()
		tr.prog = int(tr.need)
		tr.done = 1
		learned_save(tr)
		State.sw4_train = _node({})
		Game.play_sound(0x1e)
	if cnt == 0:
		return
	if t.rep(TianshuSwd4.K_LMB):
		if t.in_rect(L.x + 0xbc, L.y + 0x3a, L.x + 0xd0, L.y + 0x4e):   # 上箭头: 只有滚动时放音
			cur -= 1
			if cur < 1:
				top = maxi(top - 1, 0)
				cur = 1
				Game.play_sound(0x20)
		if t.in_rect(L.x + 0xbc, L.y + 0x162, L.x + 0xd0, L.y + 0x176):   # 下箭头: 越界光标 = 1
			var r := _key_down(top, cur, cnt, 12, 1)
			top = r[0]
			cur = r[1]
			Game.play_sound(0x20)
		if m.x >= L.x + 0xbc and m.x < L.x + 0xd0 and m.y >= L.y + 0x58 + (top + 12) * 0x104 / cnt and m.y < L.y + 0x15c:
			top = _page_down(top, cnt, 12)
			Game.play_sound(0x20)
		if m.x >= L.x + 0xbc and m.x < L.x + 0xd0 and m.y >= L.y + 0x58 and m.y < L.y + 0x58 + top * 0x104 / cnt:
			top = _page_up(top, 12)
			Game.play_sound(0x20)
		if m.x > L.x + 0x14 and m.x < L.x + 0xb4:
			for i in n:
				if m.y > L.y + 0x4b + 25 * i and m.y < L.y + 0x64 + 25 * i:
					_select(node)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_select(node)
	if t.rep(TianshuSwd4.K_UP):
		var r := _key_up(top, cur)
		top = r[0]
		cur = r[1]
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_DOWN):
		var r := _key_down(top, cur, cnt, 12, 12)
		top = r[0]
		cur = r[1]
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_PGUP):
		if top == 0:
			cur = 1
			t.kb_used = true
		top = _page_up(top, 12)
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_PGDN):
		if cnt - top <= 12:
			cur = cnt - top
			t.kb_used = true
		top = _page_down(top, cnt, 12)
		Game.play_sound(0x20)


## 选中清单项: 道场里的师范 → 「是否撤回?」(默认否); 否则 0x4ef220
func _select(node: Dictionary) -> void:
	if node.is_empty():
		return
	if int(node.type) == 17:
		t.dojo_sub = 2
		btn = 1
	else:
		_assign()
	Game.play_sound(0x1e)


## 确认框 (0x4eacec「是否替換?」/ 0x4eaffe「是否撤回?」)
func _tick_confirm(which: int) -> void:
	var m := t.mouse()
	if m.y > D.y + 0x39 and m.y < D.y + 0x5e:
		for k in 2:
			if m.x > D.x + 0x36 + 0x5a * k and m.x < D.x + 0x5e + 0x5a * k and not t.kb_used:
				if btn != k:
					btn = k
					Game.play_sound(0x20)
				break
	if t.edge(TianshuSwd4.K_RMB):
		t.dojo_sub = 0
		Game.play_sound(0x1f)
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC):
		t.dojo_sub = 0
		Game.play_sound(0x1f)
	if t.rep(TianshuSwd4.K_LEFT):
		btn = 1 if btn - 1 < 0 else btn - 1
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_RIGHT):
		btn = 0 if btn + 1 > 1 else btn + 1
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_LMB):
		if t.in_rect(D.x + 0x36, D.y + 0x39, D.x + 0x5e, D.y + 0x5e):
			if btn != 0:
				return
			_yes(which)
			Game.play_sound(0x1e)
			return
		if t.in_rect(D.x + 0x90, D.y + 0x39, D.x + 0xb8, D.y + 0x5e):
			if btn != 1:
				return
			t.dojo_sub = 0
			Game.play_sound(0x1f)
			return
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		if btn == 0:
			_yes(which)
			Game.play_sound(0x1e)
		elif btn == 1:
			t.dojo_sub = 0
			Game.play_sound(0x1f)


func _yes(which: int) -> void:
	if which == 1:
		_replace()
	else:
		_withdraw()


## 子画面 3 (0x4eb340)
func _tick_equip() -> void:
	match mode:
		0:
			_tick_eq0()
		1:
			_tick_eq1()
		2:
			_tick_eq2()


func _leave_equip() -> void:
	t.goto_house(t.cur_fac)
	cur = 1
	l_cur = 1
	r_cur = 1
	t.dojo_sub = 0
	Game.play_sound(0x1f)


func _hover_rows(x0: float, x1: float, n: int, right: bool) -> void:
	var m := t.mouse()
	if not (m.x > x0 and m.x < x1):
		return
	for i in n:
		if m.y > B.y + 0x37 + 25 * i and m.y < B.y + 0x50 + 25 * i and not t.kb_used:
			if right:
				if r_cur != i + 1:
					r_cur = i + 1
					Game.play_sound(0x20)
			elif l_cur != i + 1:
				l_cur = i + 1
				Game.play_sound(0x20)
			return


func _row_hit(x0: float, x1: float, n: int) -> bool:
	var m := t.mouse()
	if not (m.x > x0 and m.x < x1):
		return false
	for i in n:
		if m.y > B.y + 0x37 + 25 * i and m.y < B.y + 0x50 + 25 * i:
			return true
	return false


## 左 / 右表的箭头与滚动槽 (x0 = 按钮列左沿); up_snd_always: 模式 2 的上箭头总放音 (0x4ed158 → 0x4ed186)
func _scroll_click(x0: float, right: bool, up_snd_always := false) -> bool:
	var m := t.mouse()
	var tp := r_top if right else l_top
	var c := r_cur if right else l_cur
	var cnt := r_cnt if right else l_cnt
	var hit := false
	if t.in_rect(x0, B.y + 0x3a, x0 + 0x14, B.y + 0x4e):
		c -= 1
		if c < 1:
			tp = maxi(tp - 1, 0)
			c = 1
			if not up_snd_always:
				Game.play_sound(0x20)
		if up_snd_always:
			Game.play_sound(0x20)
		hit = true
	elif t.in_rect(x0, B.y + 0xe2, x0 + 0x14, B.y + 0xf6):
		var r := _key_down(tp, c, cnt, 7, 7)
		tp = r[0]
		c = r[1]
		Game.play_sound(0x20)
		hit = true
	elif cnt != 0 and m.x >= x0 and m.x < x0 + 0x14 and m.y >= B.y + 0x58 + ((tp + 7) << 7) / cnt and m.y < B.y + 0xd8:
		tp = _page_down(tp, cnt, 7)
		Game.play_sound(0x20)
		hit = true
	elif cnt != 0 and m.x >= x0 and m.x < x0 + 0x14 and m.y >= B.y + 0x58 and m.y < B.y + 0x58 + (tp << 7) / cnt:
		tp = _page_up(tp, 7)
		Game.play_sound(0x20)
		hit = true
	if right:
		r_top = tp
		r_cur = c
	else:
		l_top = tp
		l_cur = c
	return hit


func _scroll_keys(right: bool) -> void:
	var tp := r_top if right else l_top
	var c := r_cur if right else l_cur
	var cnt := r_cnt if right else l_cnt
	if t.rep(TianshuSwd4.K_UP):
		var r := _key_up(tp, c)
		tp = r[0]
		c = r[1]
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_DOWN):
		var r := _key_down(tp, c, cnt, 7, 7)
		tp = r[0]
		c = r[1]
		Game.play_sound(0x20)
		t.kb_used = true
	if right:
		r_top = tp
		r_cur = c
	else:
		l_top = tp
		l_cur = c


func _scroll_pages(right: bool) -> void:
	var tp := r_top if right else l_top
	var c := r_cur if right else l_cur
	var cnt := r_cnt if right else l_cnt
	if t.rep(TianshuSwd4.K_PGUP):
		if tp == 0:
			c = 1
			t.kb_used = true
		tp = _page_up(tp, 7)
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_PGDN):
		if cnt - tp <= 7:
			c = cnt - tp
			t.kb_used = true
		tp = _page_down(tp, cnt, 7)
		Game.play_sound(0x20)
	if right:
		r_top = tp
		r_cur = c
	else:
		l_top = tp
		l_cur = c


## 模式 0: 左表选要装的
func _tick_eq0() -> void:
	_hover_rows(B.x + 0x3c, B.x + 0xf0, mini(7, l_cnt - l_top), false)
	if _exit_keys(true):   # 右键这里用连发 0x476f30
		_leave_equip()
	if _toolbar():
		return
	# 调试键 0x7a (Win32 对话框输入仙术号) / 0x63 (随机 0x16a9 + 0x44ded0(30)): 旗标 0x1f45, 未实现
	if l_cnt == 0:
		return
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_equip()
	if t.rep(TianshuSwd4.K_LMB):
		if t.in_rect(B.x + 0x125, B.y + 0x12, B.x + 0x201, B.y + 0xf8):
			if r_cnt != 0:
				mode = 1
				Game.play_sound(0x21)
			else:
				Game.play_sound(0x27)
		if _scroll_click(B.x + 0x101, false):
			return
		if _row_hit(B.x + 0x3c, B.x + 0xf0, mini(7, l_cnt - l_top)):
			_equip()
	_scroll_keys(false)
	if t.rep(TianshuSwd4.K_LEFT) or t.rep(TianshuSwd4.K_RIGHT):
		mode = 1
		if r_cnt == 0:
			mode = 0
			Game.play_sound(0x27)
		else:
			Game.play_sound(0x21)
		t.kb_used = true
	_scroll_pages(false)


## 装上左光标仙术 [0xee1040] (0x4eba20 / 0x4ebf06)
func _equip() -> void:
	if magic_add(sel_id) == 1:
		if r_cnt >= 8:
			mode = 2
		Game.play_sound(0x1e)
	else:
		t.popup("已裝配此法術!!", 0xe0, 0xb0, 0x108, 0x40, 0x32, 0x320)
		Game.play_sound(0x27)


## 模式 1: 右表卸下
func _tick_eq1() -> void:
	_hover_rows(B.x + 0x127, B.x + 0x1db, mini(7, r_cnt - r_top), true)
	if _exit_keys():
		mode = 0
		_leave_equip()
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_unequip()
	if t.rep(TianshuSwd4.K_LMB):
		if _toolbar():
			return
		if t.in_rect(B.x + 0x3a, B.y + 0x12, B.x + 0x116, B.y + 0xf8):
			mode = 0
			Game.play_sound(0x21)
		if _scroll_click(B.x + 0x1ed, true):
			return
		if _row_hit(B.x + 0x127, B.x + 0x1db, mini(7, r_cnt - r_top)):
			_unequip()
	_scroll_keys(true)
	if t.rep(TianshuSwd4.K_LEFT) or t.rep(TianshuSwd4.K_RIGHT):
		mode = 0
		Game.play_sound(0x21)
		t.kb_used = true
	_scroll_pages(true)


## 0x4ec388: 卸下右光标格, 整理一遍 (k 空且 k+1 非空 → 前移; 都空 → 停), 光标 −1 (下限 1)
func _unequip() -> void:
	var m := magic()
	var idx := r_top + r_cur - 1
	if not magic_del(_mg(idx)):
		t.hint = "解除法術失敗"   # sprintf(0xee12f0)
		Game.play_sound(0x27)
		return
	for k in 8:
		if int(m[k]) == 0 and _mg(k + 1) != 0:
			m[k] = _mg(k + 1)
			m[k + 1] = 0
		if int(m[k]) == 0 and _mg(k + 1) == 0:
			break
	r_cur = maxi(r_cur - 1, 1)
	Game.play_sound(0x1e)


## 模式 2: 右表已满, 选一格替换成 [0xee1040]
func _tick_eq2() -> void:
	_hover_rows(B.x + 0x127, B.x + 0x1db, mini(7, r_cnt - r_top), true)
	if _exit_keys():
		mode = 0
		Game.play_sound(0x1f)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_swap()
	if t.rep(TianshuSwd4.K_LMB):
		if _scroll_click(B.x + 0x1ed, true, true):
			return
		if _row_hit(B.x + 0x127, B.x + 0x1db, mini(7, r_cnt - r_top)):
			_swap()
	_scroll_keys(true)
	_scroll_pages(true)


func _swap() -> void:
	var idx := r_top + r_cur - 1
	if _mg(idx) != 0:
		magic()[idx] = sel_id & 0xffff
		mode = 0
		r_cur = 1
		Game.play_sound(0x1e)
	else:
		t.hint = "法術替換錯誤"   # sprintf(0xee12f0, 0x517440)
		Game.play_sound(0x27)


# ---------------- 绘制 ----------------

func draw(ci: CanvasItem) -> void:
	if t.dojo_sub == 3:
		_draw_equip(ci)
	else:
		_draw_list(ci)


static func _glow(ci: CanvasItem, r: Rect2) -> void:   # 0x49a9e0(…, 0x78FFFFFF)
	var f := UiAct.frame(9043, 1, 0)
	var c := Color(1, 1, 1, 0x78 / 255.0)
	if f.is_empty() or f.tex == null:
		ci.draw_rect(r, c)
		return
	var src: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	ci.draw_texture_rect_region(f.tex, r, src, c)


static func _tx2(ci: CanvasItem, s: String, p: Vector2, fsz: int, col_i: int) -> void:   # 画两遍 (x, x+1), flags 1
	TianshuSwd4.text(ci, s, p, fsz, Sw4Ui.pal(col_i), 1)
	TianshuSwd4.text(ci, s, p + Vector2(1, 0), fsz, Sw4Ui.pal(col_i), 1)


## 0x4885a0(16px 0xe14e38, 串, x, y, 行, 宽, 色): 每字节 11px、行高 25、flags 4; 描边 / 影子色 = [0xac4d8e] (色 31)
static func _para(ci: CanvasItem, text: String, pos: Vector2, max_lines: int, width: int, col_i: int) -> void:
	var col := Sw4Ui.pal(col_i)
	var sh := Sw4Ui.pal(31)
	var line := 0
	var bytes := 0
	var i := 0
	var n := text.length()
	while i < n:
		var ch := text[i]
		if ch == "%" and i + 1 < n:
			var c2 := text[i + 1]
			if c2 == "Q":
				break
			if c2 == "N":
				if line < max_lines - 1:
					line += 1
					bytes = 0
				i += 2
				continue
			if c2 == "C":
				var j := i + 2
				var num := ""
				while j < n and text[j].is_valid_int():
					num += text[j]
					j += 1
				if num != "":
					col = Sw4Ui.pal(int(num))
				i = j
				continue
		var b := 1 if ch.unicode_at(0) < 0x80 else 2
		if (bytes + b) * 10 > width and line < max_lines - 1:
			line += 1
			bytes = 0
		Sw4Ui.tx(ci, ch, pos + Vector2(11 * bytes, 25 * line), 16, col, 4, sh)
		bytes += b
		i += 1


static func _vbar(ci: CanvasItem, x: float, y0: float, tp: int, cnt: int, page: int, track: int) -> void:
	if cnt == 0:
		return
	if cnt > page:
		ci.draw_rect(Rect2(x, y0 + tp * track / cnt, 11, page * track / cnt), BAR_COL)
	else:
		ci.draw_rect(Rect2(x, y0, 11, track), BAR_COL)


## 0x4eda00
func _draw_list(ci: CanvasItem) -> void:
	var fac := Sw4Facility.by_id(t.cur_fac)
	Sw4Ui.act(ci, TianshuSwd4.UI, 11, L)
	Sw4Ui.act(ci, TianshuSwd4.UI, 23, R)
	Sw4Ui.act(ci, TianshuSwd4.UI, 5, L + Vector2(0xbc, 0x3a))
	_vbar(ci, L.x + 0xc2, L.y + 0x58, top, items.size(), 12, 0x104)
	if int(train().id) == 0:   # 0x4edb3b: 没有当前修练且道场满员 → 移走槽 0 并整理
		for n in State.sw4_fac:
			if int(n.cnt) == int(n.cap) and int(n.id) == t.cur_fac:
				if _remove(n, 1):
					Sw4Facility.compact(n)
	if not fac.is_empty():
		TianshuSwd4.text(ci, Sw4Facility.type_name(int(fac.type)), L + Vector2(0x46, 0x15), 16, Sw4Ui.pal(20), 0x10)
	_tx2(ci, "師範妖魔清單", L + Vector2(0x44, 0x3a), 12, 17)
	TianshuSwd4.text(ci, "----------------------", L + Vector2(0x1c, 0x46), 12, Sw4Ui.pal(17), 1)
	TianshuSwd4.text(ci, "修練中仙術", R + Vector2(0x78, 0x17), 16, Sw4Ui.pal(20), 0x10)
	TianshuSwd4.text(ci, "可修練妖魔仙術", R + Vector2(0x64, 0xd2), 16, Sw4Ui.pal(20), 0x10)
	if not items.is_empty():
		_glow(ci, Rect2(L.x + 0x14, L.y + 0x4b + 25 * (cur - 1), 160, 25))
	_build_draw(ci)
	if t.dojo_sub == 1 or t.dojo_sub == 2:
		ci.draw_rect(Rect2(0, 0, 640, 480), Color(0, 0, 0, 0x50 / 255.0))
		Sw4Ui.act(ci, TianshuSwd4.UI, 6, D)
		TianshuSwd4.text(ci, "是否替換?" if t.dojo_sub == 1 else "是否撤回?", D + Vector2(0x46, 0x16), 18, Sw4Ui.pal(20), 0x10, 20)
		Sw4Ui.act(ci, TianshuSwd4.UI, 7 if btn == 0 else 8, D + Vector2(0x36, 0x39))
		Sw4Ui.act(ci, TianshuSwd4.UI, 9 if btn == 1 else 10, D + Vector2(0x91, 0x39))


## 右窗一只妖魔 + 仙术 (上半 dy = 0 / 下半 dy = 0xbc; 说明宽 0x154 / 0x15e)
func _draw_mon(ci: CanvasItem, rec: Dictionary, sp: Dictionary, prog: int, dy: int, w: int) -> void:
	var sub := int(rec.get("sub", 0))
	Sw4Ui.act(ci, 9098, 9 if sub == 0x82 else sub - 0x6e, R + Vector2(0x19, 0x2d + dy))
	_tx2(ci, str(rec.get("name", "")), R + Vector2(0x4b, 0x32 + dy), 16, 18)
	_tx2(ci, "%2d" % int(rec.get("level", 0)), R + Vector2(0xf0, 0x32 + dy), 16, 16)
	_tx2(ci, "級", R + Vector2(0x10e, 0x32 + dy), 16, 15)
	_tx2(ci, str(sp.get("name", "")), R + Vector2(0x4b, 0x4b + dy), 16, 19)
	_tx2(ci, "%d/%d" % [prog, _spell_need(sp)], R + Vector2(0xb4, 0x4b + dy), 16, 16)
	_para(ci, str(sp.get("desc", "")), R + Vector2(0x20, 0x6a + dy), 4, w, 15)


## 0x4edfa0: 重建清单 (0xee0dd8) 并画清单行与右窗
func _build_draw(ci: CanvasItem) -> void:
	items = []
	var lvl := 1
	for n in State.sw4_fac:   # 当前道场里的师范
		if int(n.type) != 17 or int(n.id) != t.cur_fac:
			continue
		lvl = int(n.get("lv", 1))   # +0x198
		for j in int(n.cap):
			var mon := int(Sw4Facility.slot(n, j)[0])
			if mon == 0:
				continue
			var rec := _obj(mon)   # 0x405ef0 (只用名字 / +0x42 / +0xac / +0xae, 与 read_Item 相同)
			var sp_id := int(rec.get("x41a", 0))
			if sp_id == 0:
				continue
			items.append({"type": int(n.type), "fac": int(n.id), "mon": mon})
			_draw_mon(ci, rec, _obj(sp_id), int(train().prog), 0, 0x154)
	for n in State.sw4_fac:   # 住屋里闲置、仙术未学会、道场等级够的妖魔
		if int(n.type) >= 4:
			continue
		for j in int(n.cap):
			var s := Sw4Facility.slot(n, j)
			var mon := int(s[0])
			if mon == 0 or int(s[1]) != 0:
				continue
			var sp_id := int(_obj(mon).get("x41a", 0))
			if sp_id == 0:
				continue
			var p := learned_find(sp_id)
			if not p.is_empty() and int(p.done) != 0:
				continue
			if _in_list(mon):   # 0x4ef0b0
				continue
			if lvl < int(_obj(sp_id).get("level", 0)):
				continue
			items.append({"type": int(n.type), "fac": int(n.id), "mon": mon})
	for i in items.size():
		var e: Dictionary = items[i]
		var rec := _obj(int(e.mon))
		if i >= top and i < top + 12:
			_tx2(ci, str(rec.get("name", "")), L + Vector2(0x21, 0x53 + 25 * (i - top)), 16, 0x15 if int(e.type) == 17 else 0x12)
		if int(e.type) == 17:
			continue
		if i + 1 != cur + top:
			continue
		var sp_id := int(rec.get("x41a", 0))
		var p := learned_find(sp_id)
		_draw_mon(ci, rec, _obj(sp_id), 0 if p.is_empty() else int(p.prog), 0xbc, 0x15e)


func _in_list(mon: int) -> bool:
	for e in items:
		if int(e.mon) == mon:
			return true
	return false


## 0x4ed730
func _draw_equip(ci: CanvasItem) -> void:
	Sw4Ui.act(ci, TianshuSwd4.UI, 25, B)
	Sw4Ui.act(ci, TianshuSwd4.UI, 26, B + Vector2(0x101, 0x3a))
	Sw4Ui.act(ci, TianshuSwd4.UI, 26, B + Vector2(0x1ec, 0x3a))
	Sw4Ui.act(ci, 9135, 1, B + Vector2(0x14a, 0x11))
	_vbar(ci, B.x + 0x107, B.y + 0x58, l_top, l_cnt, 7, 0x80)   # 原版 >7 时 y 基准取 [0x52b19c], 值同为 42
	_vbar(ci, B.x + 0x1f2, B.y + 0x58, r_top, r_cnt, 7, 0x80)
	if l_cnt != 0 and mode != 1:
		_glow(ci, Rect2(B.x + 0x3c, B.y + 0x37 + 25 * (l_cur - 1), 0xb4, 25))
	if r_cnt != 0 and mode != 0:
		_glow(ci, Rect2(B.x + 0x127, B.y + 0x37 + 25 * (r_cur - 1), 0xb4, 25))
	TianshuSwd4.text(ci, "未裝備仙術", B + Vector2(0x82, 0x16), 16, Sw4Ui.pal(20), 0x10)
	TianshuSwd4.text(ci, "已裝備仙術", B + Vector2(0x167, 0x16), 16, Sw4Ui.pal(20), 0x10)
	# 0x4eeec0 右表 (已装备)
	r_cnt = 0
	for k in 8:
		var id := _mg(k)
		if id == 0:
			break
		var sp := _obj(id)
		if r_cnt >= r_top and r_cnt < r_top + 7:
			_tx2(ci, str(sp.get("name", "")), B + Vector2(0x12e, 0x3c + 25 * (r_cnt - r_top)), 16, 19)
			if r_cnt + 1 == r_cur + r_top and mode != 0:
				_para(ci, str(sp.get("desc", "")), B + Vector2(0x63, 0x112), 4, 0x19a, 15)
		r_cnt += 1
	# 0x4eec20 左表 (已修练, done == 1; 已装备的变色 21)
	l_cnt = 0
	var i := 0
	while true:
		var id := learned_at(i)
		if id == 0:
			break
		var nd := learned_find(id)
		i += 1
		if int(nd.done) != 1:
			continue
		if l_cnt >= l_top and l_cnt < l_top + 7:
			var sp := _obj(id)
			var col := 0x13
			for k in r_cnt:
				if _mg(k) == id:
					col = 0x15
			_tx2(ci, str(sp.get("name", "")), B + Vector2(0x43, 0x3c + 25 * (l_cnt - l_top)), 16, col)
			if l_cnt + 1 == l_cur + l_top and mode == 0:
				sel_id = id
				_para(ci, str(sp.get("desc", "")), B + Vector2(0x63, 0x112), 4, 0x19a, 15)
		l_cnt += 1
