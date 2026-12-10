class_name Sw4TsResid
extends RefCounted
## 黑龙 (SWD4.exe) 天书 工具栏分页 2「居民」(逆向规格: scratchpad/ts4/resid/spec.md)
## 输入 0x4f3c80 (0x4ef850 @0x4efc05 调) / 绘制 0x4f7090 → 0x4f7840 (列表) → 0x4f8470 (每行一次: 右侧摘要 / 详细资料)
## 进本页 0x4f08c0(2) → 0x4f3c50: 子状态 = 0, 光标 = 1 (滚动顶不清)。
## 子状态 t.resid_sub = [0xee1d80]: 0 列表 / 1 子菜单 / 2 詳細資料 / 3 驅逐确认 / 4 交換 (选第二位)
## 清单 (下标从 1 起): 流放居民 t.exiles ([0xee19c0], 不排序) 在前, 再按链表顺序列「类型 ≤ 3 节点里妖怪号 ≠ 0 的槽位」(不看 built)

const UI := 9925
const ICON_HMS := 9081    # 0x2379 命 / 靈 / 體
const ICON_RACE := 9098   # 0x238a 种族
const ICON_SKILL := 9062  # 0x2366 奇术分类
const VIS := 13           # 可见行
## 窗口基点 (exe 常量 0x52b23c..0x52b268)
const L := Vector2(25, 42)     # 0x52b23c 列表窗
const R := Vector2(380, 42)    # 0x52b244 右侧摘要
const B1 := Vector2(25, 42)    # 0x52b24c 详细资料左窗
const B2 := Vector2(270, 42)   # 0x52b254 详细资料右窗
const C := Vector2(250, 250)   # 0x52b25c 驱逐确认框
const M := Vector2(200, 200)   # 0x52b264 子菜单
const LBL5 := ["攻擊:", "防禦:", "速度:", "仙攻:", "仙防:"]   # [0x52b214]
const LBL4 := ["仙速:", "冶金:", "整備:", "製藥:"]           # [0x52b22c]
const MENU := ["詳細資料", "交換居民", "驅逐居民"]          # 0x51762c / 0x517620 / 0x517614

var t: TianshuSwd4
var cur := 1        # [0xee1bc8] 光标 (1 起)
var cur2 := 1       # [0xee1bc0] 交换的第二光标
var top := 0        # [0xee1d74] 滚动顶
var top1 := 0       # [0xee1d78] 交换时第一位的滚动顶
var slot_r := 0     # [0xee1d7c] 0x4f3260 结果槽位
var total := 0      # [0xee1d68] 列表总数 (绘制写, 输入读上一帧的)
var mcur := 1       # [0xee1d84] 子菜单光标 1..3
var yn := 1         # [0xee1d8c] 确认框 0 是 / 1 否

var _races := {}
var _actor: FieldActor
var _actor_key := ""
var _want_key := ""
var _want_frame := -10
var _hooked := false


func _init(tt: TianshuSwd4) -> void:
	t = tt
	# 种族名 0x4089d0 (MAPS.DAT 段, 池 [0x52e6e4]): game/ts4_races.json (tools/export_swd4_ts_races.py; 同屋舍页)
	var p := Game.extracted_dir.path_join("game/ts4_races.json")
	if FileAccess.file_exists(p):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary:
			_races = d


## 0x4f3c50
func enter() -> void:
	t.resid_sub = 0
	cur = 1


# ---------------- 清单 ----------------

## 住屋居民 [节点, 槽] (链表顺序; 类型 ≤ 3, 0..cap−1, 妖怪 ≠ 0)
static func housed() -> Array:
	var out := []
	for n in State.sw4_fac:
		if int(n.type) > 3:
			continue
		for j in int(n.cap):
			if int(Sw4Facility.slot(n, j)[0]) != 0:
				out.append([n, j])
	return out


## 0x4f3260(abs): abs ≤ 流放数 → {}; 否则第 abs 个住屋居民的节点, 并写 slot_r ([0xee1d7c])
func node_at(abs_i: int) -> Dictionary:
	var k := t.exiles.size()
	for e in housed():
		k += 1
		if k == abs_i:
			slot_r = int(e[1])
			return e[0]
	return {}


# ---------------- 输入 0x4f3c80 ----------------

func tick() -> void:
	var c_slot := slot_r   # [ebp−0xc] = [0xee1d7c] (帧初, 上一帧留下的值)
	var vis := mini(VIS, total - top)
	t.mouse_moved()   # 0x4f3cc4: 鼠标动了 → kb_used 为 0 记坐标, 否则清 kb_used
	match t.resid_sub:
		0:
			_tick_list(vis)
		1:
			_tick_menu()
		2:
			_tick_detail()
		3:
			_tick_confirm()
		4:
			_tick_swap(vis, c_slot)
	_hook()


func _row_at(vis: int) -> int:
	for i in vis:
		if t.in_open(L.x + 0xf, L.y + 0x2f + 25 * i, L.x + 0x113, L.y + 0x48 + 25 * i):
			return i
	return -1


func _tick_list(vis: int) -> void:
	# 0x4f3d27: 教学事件 (旗标 0x48): 0x409d50 跑事件 0x48, 清旗标, w[0xac3ea2] = 9 (鼠标光标普通), 音效 0x21, 本帧结束
	if State.test_flag(0x48) and t.panel_ok:
		t.run_event(0x48)
		State.set_flag(0x48, false)
		t.cursor_q = 9
		Game.play_sound(0x21)
		return
	if t.mouse().x > L.x + 0xf and t.mouse().x < L.x + 0x113 and not t.kb_used:
		var i := _row_at(vis)
		if i >= 0 and cur != i + 1:
			cur = i + 1
			Game.play_sound(0x20)
	# 调试键 'z' (IDD_MONSTER 对话框) / 'c' (随机加流放) 只在旗标 0x1f45 时有: 未实现
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		t.st = 0   # 0x4f3f91 回城镇 (移动器 / 镜头 / 音效 0x23 = t.slide_out + 0x4d17d0 备份恢复)
		t.tab = 0
		top = 0
		t.focus = 0
		t.slide_out()
		t.cam_restore()
	if t.rep(TianshuSwd4.K_LMB) and t.mouse().y > 0 and t.mouse().y < 30:   # 工具栏 y ∈ ([0xee13f4]=0, +30)
		for i in 4:
			var bx: float = TianshuSwd4.BTN_X[i]
			if t.mouse().x > bx and t.mouse().x < bx + 30:
				t.to_toolbar()
				t.tab = i + 1
				t.open_tab(i + 1)
				t.resid_sub = 0
				if i == 3:
					t.slide_out()
					t.cam_restore()
				else:
					Game.play_sound(0x21)
				return
	if total == 0:
		return
	if t.rep(TianshuSwd4.K_LMB):
		if _scroll_click(false):
			return
		if t.mouse().x > L.x + 0xf and t.mouse().x < L.x + 0x113 and _row_at(vis) >= 0:
			_open_menu()
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_open_menu()
	_keys_scroll(false)


func _open_menu() -> void:
	t.resid_sub = 1
	mcur = 1
	Game.play_sound(0x1e)


func _gc(second: bool) -> int:
	return cur2 if second else cur


func _sc(second: bool, v: int) -> void:
	if second:
		cur2 = v
	else:
		cur = v


func _up(second: bool) -> void:
	var c := _gc(second) - 1
	if c < 1:
		top = maxi(top - 1, 0)
		c = 1
	_sc(second, c)


func _down(second: bool) -> void:
	var c := _gc(second) + 1
	if c > VIS:
		top += 1
		if top > total - VIS:
			top = total - VIS
		c = VIS
	if top + c > total:
		c = total - top
	_sc(second, c)


func _page_down() -> void:
	if total - top > VIS:
		top += VIS
		if total - top < VIS:
			top = total - VIS


func _page_up() -> void:
	if top > 0:
		top = maxi(top - VIS, 0)


## 滚动条点击 (0x4f4284..0x4f458e / 子状态 4: 0x4f5518..): ▲ / ▼ / 滑块下方 / 滑块上方, 都是音效 0x20 后本帧结束
func _scroll_click(second: bool) -> bool:
	var x0 := L.x + 0x122
	var x1 := L.x + 0x136
	if t.in_rect(x0, L.y + 0x30, x1, L.y + 0x44):
		_up(second)
	elif t.in_rect(x0, L.y + 0x158, x1, L.y + 0x16c):
		_down(second)
	elif t.in_rect(x0, L.y + 0x4e + int((top + VIS) * 0x104 / total), x1, L.y + 0x152):
		_page_down()
	elif t.in_rect(x0, L.y + 0x4e, x1, L.y + 0x4e + int(top * 0x104 / total)):
		_page_up()
	else:
		return false
	Game.play_sound(0x20)
	return true


## 上 / 下 (连发) / 0x9a / 0x9b (物理键未确认: 按 PgUp / PgDn)
func _keys_scroll(second: bool) -> void:
	if t.rep(TianshuSwd4.K_UP):
		_up(second)
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_DOWN):
		_down(second)
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_PGUP):
		if top == 0:
			_sc(second, 1)
			t.kb_used = true
		_page_up()
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_PGDN):
		if total - top <= VIS:
			_sc(second, total - top)
			t.kb_used = true
		_page_down()
		Game.play_sound(0x20)


## 子状态 1 (0x4f4869)
func _tick_menu() -> void:
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		t.resid_sub = 0
		Game.play_sound(0x1f)
	var m := t.mouse()
	if m.x > M.x + 0x37 and m.x < M.x + 0x9b:
		for i in 3:
			if m.y > M.y + 0xf + 35 * i and m.y < M.y + 0x2d + 35 * i and not t.kb_used:
				if mcur != i + 1:
					mcur = i + 1
					Game.play_sound(0x20)
				break
	if t.rep(TianshuSwd4.K_UP):
		mcur = maxi(mcur - 1, 1)
		t.kb_used = true
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_DOWN):
		mcur = mini(mcur + 1, 3)
		t.kb_used = true
		Game.play_sound(0x20)
	if t.edge(TianshuSwd4.K_LMB) and t.in_open(M.x + 0x37, M.y + 0xf + 35 * (mcur - 1), M.x + 0x9b, M.y + 0x2d + 35 * (mcur - 1)):
		_menu_go(0x1e)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_menu_go(0x02)
		Game.play_sound(0x20)   # 0x4f4baa: Enter 后不论选了什么再播 0x20


func _menu_go(snd: int) -> void:
	match mcur:
		1:
			t.resid_sub = 2
		2:
			cur2 = 1
			t.resid_sub = 4
			top1 = top
		3:
			t.resid_sub = 3
			yn = 1
		_:
			return
	Game.play_sound(snd)


## 子状态 2 (0x4f5a19)
func _tick_detail() -> void:
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		t.resid_sub = 1
		Game.play_sound(0x1f)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE) or t.edge(TianshuSwd4.K_LMB):
		t.resid_sub = 0
		Game.play_sound(0x1e)


## 子状态 3 (0x4f4bbb)
func _tick_confirm() -> void:
	var node := node_at(cur + top)
	var m := t.mouse()
	if m.y > C.y + 0x3c and m.y < C.y + 0x5f and not t.kb_used:
		for i in 2:
			if m.x > C.x + 0x36 + 0x5a * i and m.x < C.x + 0x5b + 0x5a * i:
				if yn != i:
					yn = i
					Game.play_sound(0x20)
				break
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		t.resid_sub = 1
		Game.play_sound(0x1f)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		if yn == 0:
			if not _do_expel(node):
				return
		else:
			t.resid_sub = 1
			Game.play_sound(0x1f)
	if t.edge(TianshuSwd4.K_LMB) and m.y > C.y + 0x3c and m.y < C.y + 0x5f:
		if m.x > C.x + 0x36 and m.x < C.x + 0x5b:
			if yn != 0:
				return
			if not _do_expel(node):
				return
		elif m.x > C.x + 0x90 and m.x < C.x + 0xb5:
			t.resid_sub = 1
			Game.play_sound(0x1f)
	if t.rep(TianshuSwd4.K_RIGHT):
		yn = 0 if yn + 1 > 1 else yn + 1
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_LEFT):
		yn = 1 if yn - 1 < 0 else yn - 1
		Game.play_sound(0x20)
		t.kb_used = true


## 确认「是」(0x4f4cfd / 0x4f4e76); 返回 false = 本帧结束 (失败)
func _do_expel(node: Dictionary) -> bool:
	var a := cur + top
	if a <= t.exiles.size():
		t.exiles.remove_at(a - 1)   # 0x4f3b50 + 0x4f3bb0 (无剧情检查)
	else:
		if not expel(node, slot_r):
			t.resid_sub = 1
			Game.play_sound(0x1f)
			return false
		Sw4Facility.compact(node)   # 0x4e73a0(住屋)
		t.refill = true
		settle()   # 0x4fca70
		if total - top <= VIS:
			top = maxi(top - 1, 0)
	cur = maxi(cur - 1, 1)
	t.resid_sub = 0
	Game.play_sound(0x2b)
	return true


## 子状态 4 (0x4f503c)
func _tick_swap(vis: int, c_slot: int) -> void:
	var n1 := node_at(cur + top1)
	if t.mouse().x > L.x + 0xf and t.mouse().x < L.x + 0x113 and not t.kb_used:
		var i := _row_at(vis)
		if i >= 0 and cur2 != i + 1:
			cur2 = i + 1
			Game.play_sound(0x20)
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC):
		t.resid_sub = 1
		Game.play_sound(0x1f)
	if t.edge(TianshuSwd4.K_RMB):
		t.resid_sub = 1
		Game.play_sound(0x1f)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		if not _do_swap(n1, c_slot):
			return
	if t.edge(TianshuSwd4.K_LMB):
		if t.mouse().x > L.x + 0xf and t.mouse().x < L.x + 0x113 and _row_at(vis) >= 0:
			if not _do_swap(n1, c_slot):
				return
		elif total > 0 and _scroll_click(true):
			return
	_keys_scroll(true)


## 交换 (0x4f5192..0x4f52fc); 返回 false = 留在子状态 4、本帧结束
func _do_swap(n1: Dictionary, c_slot: int) -> bool:
	var a2 := top + cur2
	var w := t.exiles.size()
	if not n1.is_empty():
		if a2 <= w:
			swap_exile(n1, c_slot, a2 - 1)
		else:
			var n2 := node_at(a2)
			if int(n2.id) == int(n1.id):
				var s := "同一屋舍無法交換"
				t.popup(s, 0xe0, 0xc4, (Sw4Ui.nb(s) + 2) * 5 + 0x96, 0x40)
				Game.play_sound(0x27)
				return false
			swap_house(n2, slot_r, n1, c_slot)
	else:
		if a2 > w:
			var n2 := node_at(a2)
			swap_exile(n2, slot_r, top1 + cur - 1)
		else:
			Game.play_sound(0x27)
			return false
	t.resid_sub = 0
	cur2 = 1
	Game.play_sound(0x1e)
	return true


# ---------------- 规则 (对设施节点的读写) ----------------

static func _locked(m: int) -> bool:
	return int(Battle.obj(m).get("locked", 0)) == 1   # ObjData 键 0x7D1 → rec+0xf5


## 0x4f38c0(住屋, j): 驱逐 (彻底删除, 不进流放)
func expel(h: Dictionary, j: int) -> bool:
	if j + 1 > int(h.cap):
		return false
	var s := Sw4Facility.slot(h, j)
	var m := int(s[0])
	if m != 0 and _locked(m):
		t.popup("劇情角色無法刪除!", 0xe0, 0xb0, 0x10e, 0x40)
		Game.play_sound(0x27)
		return false
	var link := int(s[1])
	if link != 0:
		for w in State.sw4_fac:   # 不 break: 后面的节点也查
			if int(w.id) != link:
				continue
			for k in int(w.cap):
				var ws := Sw4Facility.slot(w, k)
				if int(ws[0]) == m and int(ws[1]) == int(h.id):
					ws[0] = 0
					ws[1] = 0
					w.cnt = int(w.cnt) - 1
					if int(w.type) == 0x10:
						ws[2] = 0   # +0x14e+4k
						if int(w.cnt) == 1 or int(Sw4Facility.slot(w, 0)[0]) == 0:
							Sw4Facility.promote(w)   # 0x4e74b0
					Sw4Facility.compact(w)   # 0x4e73a0
					_recompute_array()       # 0x4e2910
					break
	s[1] = 0
	s[0] = 0
	h.cnt = int(h.cnt) - 1
	return true


## 0x4fccf0(住屋, j, 流放下标 0 起): 住屋居民 ↔ 流放居民
func swap_exile(h: Dictionary, j: int, ei: int) -> bool:
	if h.is_empty() or ei < 0 or ei >= t.exiles.size():
		return false
	var s := Sw4Facility.slot(h, j)
	var m := int(s[0])
	if m == 0:
		return false
	if _locked(m):
		t.popup("劇情角色無法流放!", 0xe0, 0xb0, 0xe6, 0x40)
		Game.play_sound(0x27)
		return false
	if int(t.exiles[ei]) == 0:
		return false
	for w in State.sw4_fac:
		if int(w.id) != int(s[1]):
			continue
		for k in int(w.cap):
			var ws := Sw4Facility.slot(w, k)
			if int(ws[0]) == m and int(ws[1]) == int(h.id):
				ws[0] = 0
				ws[1] = 0
				Sw4Facility.compact(w)   # 0x4e73a0 (先压实再减 +0x134, 照原版顺序)
				w.cnt = int(w.cnt) - 1
				break
	s[0] = int(t.exiles[ei])
	s[1] = 0
	t.exiles[ei] = m
	return true


## 0x4e71a0(A, a, B, b): 住屋居民互换 (工作随人走, 工作设施的反向引用改写)
static func swap_house(na: Dictionary, a: int, nb_: Dictionary, b: int) -> bool:
	var sa := Sw4Facility.slot(na, a)
	var sb := Sw4Facility.slot(nb_, b)
	if int(sa[0]) == 0 or int(sb[0]) == 0:
		return false
	for w in State.sw4_fac:
		if int(w.id) == int(sa[1]):
			for k in int(w.cap):
				var ws := Sw4Facility.slot(w, k)
				if int(ws[0]) == int(sa[0]) and int(ws[1]) == int(na.id):
					ws[1] = int(nb_.id)
					break
		if int(w.id) == int(sb[1]):
			for k in int(w.cap):
				var ws := Sw4Facility.slot(w, k)
				if int(ws[0]) == int(sb[0]) and int(ws[1]) == int(nb_.id):
					ws[1] = int(na.id)
					break
	var tm := int(sa[0])
	sa[0] = int(sb[0])
	sb[0] = tm
	var tl := int(sa[1])
	sa[1] = int(sb[1])
	sb[1] = tl
	return true


## 0x4fca70: 流放队首依次收进住屋 (0x4f2f20), 失败就停; 提示「原位由…遞補」/「n 名流放居民進住」
func settle() -> void:
	var w0 := t.exiles.size()
	while not t.exiles.is_empty() and int(t.exiles[0]) != 0:
		var m := int(t.exiles[0])
		if not Sw4Facility.add_monster(m):
			break
		if t.refill:
			var s := "原位由 %%C9%s%%C0 遞補" % str(Battle.obj(m).get("name", ""))
			t.popup(s, 0xe0, 0xb0, (Sw4Ui.nb(s) + 2) * 5 + 0x82, 0x40, 0x32, 0x320)
			t.refill = false
			w0 -= 1
		t.exiles.remove_at(0)
	var n := w0 - t.exiles.size()
	if n > 0:
		var s2 := "%%C9%d%%C0 名流放居民進住" % n
		t.popup(s2, 0xe0, 0xf2, (Sw4Ui.nb(s2) + 2) * 5 + 0x73, 0x40, 0x32, 0x320)


## 0x4e2910 鬼神阵合成能力重算 (状态 6 页负责; 没有就跳过)
func _recompute_array() -> void:
	var scr := TianshuSwd4._script_of("Sw4TsArray")   # Sw4TsArray.recompute() 是 static
	if scr:
		scr.call("recompute")


# ---------------- 绘制 0x4f7090 ----------------

## 0x405ef0 记录 (= 记载页 _calc) + 本页的子类 0x82 生命 /10 (0x4f793b)
static func stats(m: int) -> Dictionary:
	var rec := Battle.obj(m)
	var st := Sw4MenuJizai._calc(rec)
	if int(rec.get("sub", 0)) == 0x82:
		st.hp = int(int(st.hp) / 10)
	st["rec"] = rec
	st["id"] = m
	return st


func _tx(ci: CanvasItem, s: String, p: Vector2, fsz: int, col: int, flags := 1, two := true) -> void:
	TianshuSwd4.text(ci, s, p, fsz, Sw4Ui.pal(col), flags)
	if two:
		TianshuSwd4.text(ci, s, p + Vector2(1, 0), fsz, Sw4Ui.pal(col), flags)


## 0x49a9e0(x, y, w, h, 0x78FFFFFF): 光棒 (ACT 9043 动作 1) 拉伸; alpha 0x78
static func _bar(ci: CanvasItem, r: Rect2) -> void:
	var f := UiAct.frame(9043, 1, 0)
	var col := Color(1, 1, 1, 0x78 / 255.0)
	if f.is_empty() or f.tex == null:
		ci.draw_rect(r, col)
		return
	var src: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	ci.draw_texture_rect_region(f.tex, r, src, col)


## 0x428200(x, y, w, h, ARGB, 2): 按 ARGB 半透明填充 (混合方式未确认)
static func _fill(ci: CanvasItem, r: Rect2, argb: int) -> void:
	ci.draw_rect(r, Color8((argb >> 16) & 0xff, (argb >> 8) & 0xff, argb & 0xff, (argb >> 24) & 0xff))


func draw(ci: CanvasItem) -> void:
	var sub := t.resid_sub
	if sub != 2:
		Sw4Ui.act(ci, UI, 16, L)
		Sw4Ui.act(ci, UI, 17, R)
		Sw4Ui.act(ci, UI, 5, L + Vector2(0x122, 0x30))
		if total != 0:
			var h := (0xd34 / total) if total > VIS else 0x104
			_fill(ci, Rect2(L.x + 0x128, L.y + 0x4e + int(top * 0x104 / total), 0xb, h), 0x969b5f23)
	else:
		Sw4Ui.act(ci, UI, 17, B1)
		Sw4Ui.act(ci, UI, 18, B2)
	if sub != 2:
		if total != 0 and sub <= 3:
			_bar(ci, Rect2(L.x + 0xf, L.y + 0x2f + 25 * (cur - 1), 0x104, 0x19))
		if sub == 4 and total > 1:
			_bar(ci, Rect2(L.x + 0xf, L.y + 0x2f + 25 * (cur2 - 1), 0x104, 0x19))
			var a1 := top1 + cur
			if a1 > top and a1 <= top + VIS:
				_bar(ci, Rect2(L.x + 0xf, L.y + 0x2f + 25 * (a1 - top - 1), 0x104, 0x19))
		_tx(ci, "住處", L + Vector2(0x23, 0x14), 16, 20, 0x10, false)
		_tx(ci, "居民數", L + Vector2(0x69, 0x14), 16, 20, 0x10, false)
		_tx(ci, "居民名稱", L + Vector2(0xaf, 0x14), 16, 20, 0x10, false)
		_tx(ci, "工作地", Vector2(R.x + 0x28, L.y + 0x14), 16, 20, 0x10, false)
	_draw_list(ci, true)


## 原版画在妖怪模型之后的部分 (0x4f8470 的面板文字、0x4f7090 的子菜单 / 详细表头 / 确认框): 盖在叠加 3D 之上
func draw_top(ci: CanvasItem) -> void:
	var sub := t.resid_sub
	_draw_list(ci, false)
	if sub == 1:
		_fill(ci, Rect2(0, 0, 640, 480), 0x50000000)
		Sw4Ui.act(ci, UI, 19, M)
		for i in 3:
			var on := mcur == i + 1
			TianshuSwd4.text(ci, MENU[i], M + Vector2(0x4b, 0x16 + 0x23 * i), 16, Sw4Ui.pal(24 if on else 22), 0x10, 0,
				Sw4Ui.pal(25 if on else 23))
	if sub == 2:
		_tx(ci, "招 式", B2 + Vector2(0x3c, 0x14), 16, 20, 0x10, false)
		_tx(ci, "靈 力", B2 + Vector2(0xb4, 0x14), 16, 20, 0x10, false)
		_tx(ci, "體 力", B2 + Vector2(0x10e, 0x14), 16, 20, 0x10, false)
	if sub == 3:
		_fill(ci, Rect2(0, 0, 640, 480), 0x50000000)
		Sw4Ui.act(ci, UI, 6, C)
		TianshuSwd4.text(ci, "確定驅逐此居民", C + Vector2(0x28, 0x16), 18, Sw4Ui.pal(20), 0x10, 20)
		Sw4Ui.act(ci, UI, 7 if yn == 0 else 8, C + Vector2(0x36, 0x39))
		Sw4Ui.act(ci, UI, 9 if yn == 1 else 10, C + Vector2(0x91, 0x39))


## 0x4f7840: 列表行 + 每行调 0x4f8470; 写 total
func _draw_list(ci: CanvasItem, rows: bool) -> void:
	var sub := t.resid_sub
	var idx := 0
	var work := ""
	var shown := false
	for m in t.exiles:   # 流放居民
		var st := stats(int(m))
		if rows and idx >= top and idx < top + VIS and sub != 2:
			var y := L.y + 0x36 + 25 * (idx - top)
			_tx(ci, "流放中", Vector2(L.x + 0x1b, y), 16, 15)
			_tx(ci, "%-10s" % str(st.rec.get("name", "")), Vector2(L.x + 0xb1, y), 16, 18)
		idx += 1
		if rows and ((idx == cur + top and sub == 0) or (idx == cur2 + top and sub == 4)):
			_tx(ci, "流放中", Vector2(R.x + 0x78, R.y + 0x14), 16, 15)
		_panel(ci, st, idx, rows)
	for e in housed():
		var n: Dictionary = e[0]
		var j: int = e[1]
		var s := Sw4Facility.slot(n, j)
		var st := stats(int(s[0]))
		var w := Sw4Facility.by_id(int(s[1])) if int(s[1]) != 0 else {}
		if rows and idx >= top and idx < top + VIS and sub != 2:
			var y := L.y + 0x36 + 25 * (idx - top)
			if j == 0:
				_tx(ci, _fac_name(n, true), Vector2(L.x + 0x1b, y), 16, 15)
				_tx(ci, "%d/%d" % [int(n.cnt), int(n.cap)], Vector2(L.x + 0x73, y), 16, 16)
			_tx(ci, ("%-8s" if not w.is_empty() else "%-10s") % str(st.rec.get("name", "")), Vector2(L.x + 0xb1, y), 16, 18)
		if w.is_empty():
			work = "閒置中"
		else:
			work = _fac_name(w, int(w.type) == 16)
		if rows and ((idx == top + cur - 1 and sub <= 1) or (idx == top + cur2 - 1 and sub == 4)):
			_tx(ci, work, Vector2(R.x + 0x78, R.y + 0x14), 16, 15)
		idx += 1
		_panel(ci, st, idx, rows)
	if not rows:
		return
	total = idx
	shown = _want_frame == Engine.get_process_frames()
	if not shown:
		_want_key = ""


## 类型名 [0x52acf0 + 32t] (+ 干支 [0x52aff0 + 3·seq])
static func _fac_name(n: Dictionary, stem: bool) -> String:
	var s := Sw4Facility.type_name(int(n.type))
	if stem:
		s += Sw4Facility.STEMS[clampi(int(n.get("seq", 0)), 0, Sw4Facility.STEMS.size() - 1)]
	return s


## 0x4f8470(记录, idx): 右侧摘要 (子状态 0/1/3 当前行, 子状态 4 第二光标行) / 详细资料 (子状态 2 当前行)
## rows = true: 底层 pass (只登记模型); false: draw_top pass (画文字, 盖在模型上)
func _panel(ci: CanvasItem, st: Dictionary, idx: int, rows: bool) -> void:
	var sub := t.resid_sub
	var rec: Dictionary = st.rec
	var a := (idx == cur + top and sub in [0, 1, 3]) or (idx == cur2 + top and sub == 4)
	var b := idx == cur + top and sub == 2
	if not a and not b:
		return
	var p := R if a else B1
	if not _want_model(int(st.id), a):   # 0x436d60 取帧失败 → 整个面板不画
		return
	if rows:
		return
	var sb := int(rec.get("sub", 0))
	var race := 9 if sb == 0x82 else sb - 0x6e
	var ox := 0x1e
	var hy := 0x3a if a else 0x12       # 名字 y
	_tx(ci, str(rec.get("name", "")), p + Vector2(ox, hy), 16, 18)
	Sw4Ui.act(ci, ICON_RACE, race, p + Vector2(0x4b, 0x49 if a else 0x32))
	var ly := 0x51 if a else 0x3a       # 种族 / 等级 y
	_tx(ci, str(_races.get(str(sb), "")), p + Vector2(0x69, ly), 16, 15)
	_tx(ci, "%2d級" % int(rec.get("level", 0)), p + Vector2(ox, ly), 16, 15)
	var iy := 0x69 if a else 0x55
	var vy := 0x70 if a else 0x5c
	var hms := [int(st.hp), int(st.mp), int(st.sp)]   # rec+0x2c / +0x36 / +0x3a
	for i in 3:
		Sw4Ui.act(ci, ICON_HMS, i, p + Vector2(ox, iy + 20 * i))
		_tx(ci, "%d" % hms[i], p + Vector2(0x46, vy + 20 * i), 12, 15)
	var l5 := 0xb4 if a else 0xa0
	var v5 := 0xb6 if a else 0xa2
	var x5: Array = rec.get("x5dc", [0, 0, 0, 0])
	var vals5 := [int(st.atk), int(st.def), int(rec.get("spd", 0)), int(st.matk), int(st.mdef)]   # +0x98 / +0x9a / +0xde / +0xa0 / +0xa2
	for i in 5:
		_tx(ci, LBL5[i], p + Vector2(ox, l5 + 20 * i), 14, 25)
		_tx(ci, "%d" % vals5[i], p + Vector2(0x46, v5 + 20 * i), 12, 15)
	var l4 := 0x11d if a else 0x10e
	var v4 := 0x11f if a else 0x110
	for i in 4:   # +0xdf..+0xe2 = ObjData 键 0x5DC 原值
		_tx(ci, LBL4[i], p + Vector2(ox, l4 + 20 * i), 14, 17)
		_tx(ci, "%d" % (int(x5[i]) if i < x5.size() else 0), p + Vector2(0x46, v4 + 20 * i), 12, 15)
	if b:
		_draw_detail(ci, rec)


func _draw_detail(ci: CanvasItem, rec: Dictionary) -> void:
	# 说明 0x4885a0(16 号, rec+0x13f, 300, 324, 4 行, 宽 310, 色 15), 影子色 31
	_para16(ci, str(rec.get("desc", "")), B2 + Vector2(0x1e, 0x11a), 4, 0x136, 15)
	var n := 0
	var sk: Array = rec.get("skills", [])
	for i in 4:   # rec+0xb2 + 2i (只看前 4 个)
		var id := int(sk[i]) if i < sk.size() else 0
		if id == 0:
			continue
		var r2 := Battle.obj(id)
		Sw4Ui.act(ci, ICON_SKILL, int(r2.get("flags", 0)), B2 + Vector2(0x14, 0x38 + 30 * n))   # (s8) 招式 rec+0xf3
		_tx(ci, "%-10s" % str(r2.get("name", "")), B2 + Vector2(0x3c, 0x3e + 30 * n), 16, 21)
		n += 1
	var lid := int(rec.get("x41a", 0))   # rec+0x42 可學招術
	if lid != 0:
		var r3 := Battle.obj(lid)
		var c: Array = r3.get("x7d4", [0, 0, 0])   # +0x52/+0x54/+0x56
		_tx(ci, "可學招術", B2 + Vector2(0x1e, 0xb4), 12, 17)
		_tx(ci, "%-10s" % str(r3.get("name", "")), B2 + Vector2(0x3c, 0xc3), 16, 19)
		_tx(ci, "%4d" % (int(c[2]) if c.size() > 2 else 0), B2 + Vector2(0xb9, 0xc3), 16, 16)
		_tx(ci, "%4d" % (int(c[1]) if c.size() > 1 else 0), B2 + Vector2(0x113, 0xc3), 16, 16)


## 0x4885a0 的 16 号版: 换行规则同 Sw4Ui.para; 每字节宽 9 (= +0x128c 18 / 2)、行高 18 —— 16 号下的步进 / 行高未确认
func _para16(ci: CanvasItem, text: String, pos: Vector2, max_lines: int, width: int, col_i: int) -> void:
	var col := Sw4Ui.pal(col_i)
	var shadow := Sw4Ui.pal(31)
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
		var bb := 1 if ch.unicode_at(0) < 0x80 else 2
		if (bytes + bb) * 10 > width and line < max_lines - 1:
			line += 1
			bytes = 0
		Sw4Ui.tx(ci, ch, pos + Vector2(9 * bytes, 18 * line), 16, col, 4, shadow)
		bytes += bb
		i += 1


# ---------------- 3D 妖怪模型 (0x4f8470: ACT = 妖怪号, 动作 0x32, 放进叠加世界 t.ov) ----------------
## 摘要: 0x4cc780(矩阵, 帧, 6500, 700, 1800, −20°); 详细: (5100, 700, 1800, 0°); 帧缩放临时 ×4 (0x514980)。
## 世界坐标直接当天书坐标、角度当 set_facing 用、不加 XB 偏移 —— 与原版 0x426710 投影的对应未确认。
## 0xaa 号妖怪另挂 ACT rec+0x64 动作 1 (0x430fc0 / 0x4cc8c0): 未实现。换贴图 0x408c20 由 FieldActor 按 ACT 自动套 tex_swaps。

func _want_model(m: int, summary: bool) -> bool:
	if not FileAccess.file_exists(Game.extracted_dir.path_join("game/actors/act_%d.json" % m)):
		return false
	_want_key = "%d:%d" % [m, 1 if summary else 0]
	_want_frame = Engine.get_process_frames()
	_hook()
	return true


func _hook() -> void:
	if _hooked or t == null or not t.is_inside_tree():
		return
	_hooked = true
	t.get_tree().process_frame.connect(_frame)


func _frame() -> void:
	if not is_instance_valid(t) or not t.is_inside_tree():
		_drop()
		return
	var key := _want_key if Engine.get_process_frames() - _want_frame <= 1 and t.st == 1 and t.tab == 2 else ""
	if key == _actor_key:
		return
	_drop()
	if key == "":
		return
	var parts := key.split(":")
	var m := int(parts[0])
	var summary := parts[1] == "1"
	var a := FieldActor.new()
	t.ov.add_child(a)
	a.setup(t.field, m, m)
	a.play(0x32, true)
	var g := Vector3(6500, 700, 1800) if summary else Vector3(5100, 700, 1800)
	a.position = t.to_world(g)
	a.set_facing(-20.0 if summary else 0.0)
	a.scale = Vector3(4, 4, 4)
	_actor = a
	_actor_key = key


func _drop() -> void:
	if is_instance_valid(_actor):
		_actor.queue_free()
	_actor = null
	_actor_key = ""
	if not is_instance_valid(t) or not t.is_inside_tree():
		if _hooked and is_instance_valid(t) and t.get_tree() and t.get_tree().process_frame.is_connected(_frame):
			t.get_tree().process_frame.disconnect(_frame)
		_hooked = false
