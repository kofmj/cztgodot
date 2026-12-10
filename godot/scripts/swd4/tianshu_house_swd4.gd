class_name Sw4TsHouse
extends RefCounted
## 黑龙 (SWD4.exe) 天书分页 3「屋舍」: 设施清单 / 详情 / 拆除 / 升级 / 派工 (逆向规格 scratchpad/ts4/house/spec.md)
## 输入 0x4d7cf0 (子页 [0xedf4b0] = t.house_sub 跳表 0x4da5ab: 0 清单 / 1 详情 / 2 派工 0x4f5b10 / 3 拆除确认 / 4 升级确认)
## 绘制 0x4da620 (house_sub != 2: 0x4daaa0 清单 + 详情, 0x4dca80 升级预览) / 0x4fa410 (house_sub == 2: 0x4fa710 + 0x4fbcc0)
## 全局对应: [0xedf4b8] 按钮序号 = t.from_click; [0xe1ab7c] = t.cur_fac; [0xee1034] = t.dojo_sub; [0xee12f0] = t.hint;
##   流放队列 [0xee19c0] = t.exiles; 其余是本页字段 (原版静态全局, 页对象整个进程保留)
## 设施记录 9901..9929 (ObjData kind 4) 走 Sw4Facility.fac_rec (game/tianshu_objs.json);
## 种族名 (MAPS.DAT 第 8 段, 0x4089d0) 由 tools/export_swd4_ts_races.py 导出到 game/ts4_races.json

const UI := 9925
const ICONS := 9926
## 基点 (.data 静态值, 全 exe 无写入): 清单 [0x52b0dc]/[0x52b0e0]、详情 [0x52b0e4]/[0x52b0e8]、确认框 [0x52b0ec]/[0x52b0f0]
const BX := 27
const BY := 42
const PX := 260
const PY := 42
const DX := 250
const DY := 250
## 派工页: 左栏 [0x52b26c]/[0x52b270], 右栏 [0x52b274]/[0x52b278]
const AX := 27
const AY := 42
const WX := 260
const WY := 42

var t: TianshuSwd4

# ---- 清单 0xedf160 (0x4dc850): [{type +0, seq +4, id +8, lv +0xc}] ----
var list: Array = []
var off := 0            # [0xedf4d8]
var row := 1            # [0x52b0b8] 屏幕行 1..9
var sel_type := 0       # [0xedf4bc] (绘制每帧写)
var sel_id := 0         # [0xedf4c0] (绘制每帧写)
var opt := 0            # [0xedf4c4] 确认框选项
var nbtn := 0           # [0xedf4c8] 按钮数 (绘制写)
var btns: Array = []    # w[0xedf490 + 4i] 动作 / w[0xedf492 + 4i] id
var upgrading := false  # [0xedfb34]
# ---- 派工页 ----
var a_cur := 0          # [0xee1bc8] 0 = 顶行「退出配置」, 1..12 = 候补行
var a_off := 0          # [0xee1d74]
var a_cnt := 0          # [0xee1d6c] 候补数 (0x4fbcc0 写, 别处读到的是上一帧的值)
var a_slot := 0         # [0xee1d7c] 0x4f3310 找到的住屋槽号
var a_sub := 0          # [0xee1d88] 0 派入 / 1 撤下 / 2 满员替换
var w_cur := 1          # [0x52b27c] 工人光标 1..
var prev := [0, 0, 0, 0]   # [0xee19b0..0xee19bc] 预览合计
# ---- 绘制状态 ----
var spin := 0.0         # [0xee13f8] 0x4f04e0 每次 += 1
var _pulse := 0.0       # [0xa35cc0] 0x48e2a0 呼吸
var _pulse_up := true   # [0x529b54]
var _bn_y := 42.0       # 按钮弹跳 0xcaf8e0: +0x24 当前 y (起点 42.0, 0x4ce660)
var _bn_v := 3.0        # +0x44 当前速度 (初速 3.0, 重力 0.5)
var _bn_on := false     # +0x5c 已起跳
var _prev_size := 0

var _root: Node3D       # 本页放进 t.ov 的模型
var _models := {}       # key → [Node3D, 描述串]
var _want := {}
var _drawn_at := -10

static var _races := {}


func _init(tt: TianshuSwd4) -> void:
	t = tt


# ================= 数据 =================

static func _load_tables() -> void:
	if not _races.is_empty():
		return
	var p := Game.extracted_dir.path_join("game/ts4_races.json")
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null
	_races = d if d is Dictionary else {"_": ""}


## read_Item 0x404f60: 设施记录取 tianshu_objs.json, 其他取 battle.json (Sw4Facility.fac_rec); 0 / 不存在 → {}
static func rec(id: int) -> Dictionary:
	if id <= 0:
		return {}
	return Sw4Facility.fac_rec(id)


## 设施名字记录 (0x4daaa0 跳表 0x4dbf6e): 1..15 → 0x26ac + 类型; 16 → 0x26bb + 等级; 17 → 0x26c1 + 等级
static func fac_rec_id(type: int, lv: int) -> int:
	if type == 16:
		return 0x26bb + lv
	if type == 17:
		return 0x26c1 + lv
	return 0x26ac + type


static func _fname(r: Dictionary) -> String:
	return str(r.get("name", ""))


static func _mname(r: Dictionary) -> String:
	return str(r.get("name", ""))


## 0x4dc850: 收全部节点 (不看 +0x190), 类型降序、同类型 seq 升序 (i<j 交换式排序)
func rebuild() -> void:
	list = []
	for n in State.sw4_fac:
		if list.size() >= 50:
			break
		list.append({"type": int(n.type), "seq": int(n.get("seq", 0)), "id": int(n.id), "lv": int(n.get("lv", 1))})
	for i in list.size():
		for j in range(i, list.size()):
			var a: Dictionary = list[i]
			var b: Dictionary = list[j]
			if int(a.type) < int(b.type) or (int(a.type) == int(b.type) and int(a.seq) > int(b.seq)):
				list[i] = b
				list[j] = a
	# 0x4d54e0 删节点后 (0x4d55bb): 条数 − 偏移 ≤ 9 → 偏移 −1。core 的 remove_dead 只调 rebuild, 条数变少只会来自删节点, 所以在这里做
	if list.size() < _prev_size and list.size() - off <= 9:
		off = maxi(off - 1, 0)
	_prev_size = list.size()


## 0x4f08c0(3) → 0x4dc850
func enter() -> void:
	rebuild()


## 0x4d5a00 的清单部分 (core goto_house 已置 st / tab / house_sub / 滑入): 重建并把光标定位到编号 id
func select(id: int) -> void:
	rebuild()
	for i in list.size():
		if int(list[i].id) == id:
			row = i + 1
			if row > 9:
				off = (row / 9) * 9
				if list.size() - off < 9:
					off = list.size() - 9
				row -= off
			break


## 0x4de520: 链表中 类型 == 表[off+row−1].类型 且 seq == 表[…].seq 的第一个节点
func sel_node() -> Dictionary:
	var k := off + row - 1
	if k < 0 or k >= list.size():
		return {}
	var e: Dictionary = list[k]
	for n in State.sw4_fac:
		if int(n.type) == int(e.type) and int(n.get("seq", 0)) == int(e.seq):
			return n
	return {}


func _vis_rows() -> int:
	return mini(9, list.size() - off)


func _pop(s: String, w: int, h := 0x40, y := 0xb0) -> void:
	# 0x48d080(0xe0, y, w, h, 0x32, 0x320, 串, 2); 原串末尾的 %Q 是结束码, 这里不带
	t.popup(s, 0xe0, y, w, h, 0x32, 0x320)


# ================= 输入 0x4d7cf0 =================

func tick() -> void:
	t.mouse_moved()   # 0x4d7d2b
	if State.test_flag(0x49) and t.panel_ok:   # 0x4d7d73: 教学事件 0x49 (= 事件 73), w[0xac3ea2] = 9 (鼠标光标)
		t.run_event(0x49)
		State.set_flag(0x49, false)
		t.cursor_q = 9
		Game.play_sound(0x21)
		return
	match t.house_sub:
		0:
			_in_list()
		1:
			_in_detail()
		2:
			_in_assign()
		3:
			_in_demolish()
		4:
			_in_upgrade()


## Ctrl / Esc / 右键 (0x4d7f0a) 和工具栏「離開」: 离开分页 3
func _leave_tab() -> void:
	t.st = 0
	t.tab = 0
	off = 0
	row = 1
	t.focus = 0
	t.hint = ""
	t.slide_out()      # 两个移动器 模式 3 速度 5 滑出, [0x52b034] = 0, 音效 0x23
	t.cam_restore()    # 0x4d17d0([0xee11c0..])


## 左键工具栏 (三个子页同一段; 返回 true = 本帧结束)。same → 点到当前分页: 原版跳去后面的热区判断 (返回 false)
func _toolbar(on_assign := false) -> bool:
	var m := t.mouse()
	if not (m.y > 0 and m.y < 30):   # [0xee13f4] = 0
		return false
	for i in 4:
		if m.x > TianshuSwd4.BTN_X[i] and m.x < TianshuSwd4.BTN_X[i] + 30:
			if i + 1 == t.tab:
				return false
			if on_assign:   # 0x4f5df0
				t.house_sub = 0
				a_cur = 1
			t.to_toolbar()   # 0x4ef800
			t.tab = i + 1
			t.open_tab(i + 1)   # 0x4f08c0
			if on_assign:
				t.resid_sub = 0   # [0xee1d80] = 0
			else:
				t.house_sub = 0
				row = 1
			if i == 3:
				t.slide_out()
				t.cam_restore()
			else:
				Game.play_sound(0x21)
			return true
	return false


func _row_hit(x0: int, x1: int, i_from := 0) -> int:
	var m := t.mouse()
	if not (m.x > x0 and m.x < x1):
		return -1
	for i in range(i_from, _vis_rows()):
		if m.y > BY + 0x3c + 35 * i and m.y < BY + 0x5a + 35 * i:
			return i
	return -1


func _open_detail() -> void:
	t.house_sub = 1
	t.from_click = 1
	t.warp(Vector2(PX + 0x2c, PY + 0x24))   # 0x41b530 → (304, 78)
	t.hint = ""
	Game.play_sound(0x1e)


## 子页 0 清单 (0x4d7e01)
func _in_list() -> void:
	var cnt := list.size()
	var n := _vis_rows()
	var i := _row_hit(BX + 0x17, BX + 0xb7)
	if i >= 0 and not t.kb_used:
		if row != i + 1:
			Game.play_sound(0x20)
			row = i + 1
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		_leave_tab()
	if t.rep(TianshuSwd4.K_LMB):
		if _toolbar():
			return
		if _row_hit(BX + 0x21, BX + 0xb7) >= 0:
			_open_detail()
		if _scroll_click(9, cnt):
			return
	_list_keys(n, cnt)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_open_detail()


## 箭头 / 滑槽 (x ∈ [BX+0xbc, BX+0xd0) 左闭右开); 返回 true = 本帧结束
func _scroll_click(page: int, cnt: int) -> bool:
	var x0 := BX + 0xbc
	var x1 := BX + 0xd0
	if t.in_rect(x0, BY + 0x3a, x1, BY + 0x4e):   # 上箭头
		row -= 1
		if row < 1:
			off = maxi(off - 1, 0)
			row = 1
		Game.play_sound(0x20)
		return true
	if t.in_rect(x0, BY + 0x162, x1, BY + 0x176):   # 下箭头
		row += 1
		if row > page:
			off += 1
			if off > cnt - page:
				off = cnt - page
			row = page
		if off + row > cnt:
			row = cnt - off
		Game.play_sound(0x20)
		return true
	if cnt <= 0:
		return false
	if t.in_rect(x0, BY + 0x58 + (off + page) * 0x104 / cnt, x1, BY + 0x15c):   # 滑块下方
		if cnt - off > page:
			off += page
			if cnt - off < page:
				off = cnt - page
		Game.play_sound(0x20)
		return true
	if t.in_rect(x0, BY + 0x58, x1, BY + 0x58 + off * 0x104 / cnt):   # 滑块上方
		if off > 0:
			off = maxi(off - page, 0)
		Game.play_sound(0x20)
		return true
	return false


## ↑↓ / PgUp / PgDn (0x4d860b..0x4d882a)
func _list_keys(n: int, cnt: int) -> void:
	if t.rep(TianshuSwd4.K_LEFT) or t.rep(TianshuSwd4.K_RIGHT):
		t.kb_used = true
	if t.rep(TianshuSwd4.K_UP):
		row -= 1
		if row < 1:
			off = maxi(off - 1, 0)
			row = 1
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_DOWN):
		row += 1
		if row > 9:
			off += 1
			if off > cnt - 9:
				off = cnt - 9
			row = 9
		if row > n:
			row = n
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_PGUP):
		if off == 0:
			row = 1
			t.kb_used = true
		if off > 0:
			off = maxi(off - 9, 0)
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_PGDN):
		if cnt - off <= 9:
			row = cnt - off
			t.kb_used = true
		if cnt - off > 9:
			off += 9
			if cnt - off < 9:
				off = cnt - 9
		Game.play_sound(0x20)


## 子页 1 详情 (0x4d889b)
func _in_detail() -> void:
	if upgrading:   # [0xedfb34] == 1: 升级特效播放中整页不响应
		return
	var m := t.mouse()
	if m.y > PY + 5 and m.y < PY + 0x28:
		for i in nbtn:
			if m.x > PX + 0x1e + 30 * i and m.x < PX + 0x37 + 30 * i and not t.kb_used:
				if t.from_click != i + 1:
					t.from_click = i + 1
					Game.play_sound(0x20)
				break
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		t.house_sub = 0
		t.from_click = 0
		t.hint = ""
		Game.play_sound(0x1f)
	if t.rep(TianshuSwd4.K_LEFT):
		t.from_click = maxi(t.from_click - 1, 1)
		t.kb_used = true
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_RIGHT):
		t.from_click = mini(t.from_click + 1, nbtn)
		t.kb_used = true
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_UP) or t.rep(TianshuSwd4.K_DOWN):
		t.kb_used = true
	if t.edge(TianshuSwd4.K_LMB):
		if _toolbar():
			return
		if _row_hit(BX + 0x21, BX + 0xb7) >= 0:
			t.house_sub = 0
			t.from_click = 0
			t.hint = ""
			Game.play_sound(0x1e)
		if m.y > PY + 5 and m.y < PY + 0x28:
			for i in nbtn:
				if m.x > PX + 0x1e + 30 * i and m.x < PX + 0x37 + 30 * i:
					_button(true)
					break
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_button(false)


func _demolish_ask() -> void:
	opt = 1
	t.house_sub = 3
	Game.play_sound(0x1e)


## 按 类型 + [0xedf4b8] 分派 (鼠标 0x4d8dd0 / 键盘 0x4d9310; 两者只差类型 17 按钮 3 的 [0xe1ab7c])
func _button(mouse: bool) -> void:
	var b := t.from_click
	var ty := sel_type
	if ty >= 1 and ty <= 3:
		_demolish_ask()
		return
	if ty >= 4 and ty <= 15:
		match b:
			1:   # 进状态 2–5, 层级号 [0x52b284]/[0x52b09c]/[0x52b170]/[0x52b1ec] = 类型 − 3/6/9/12 (写在 shop 页的 level)
				row = 1
				var grp := (ty - 4) / 3
				t.st = 2 + grp
				var sp := t.get_page("shop")
				t.cur_fac = sel_id
				if sp:
					sp.set("level", ty - 3 * (grp + 1))
					if sp.has_method("enter"):   # shop 页约定: 进状态时由 house 页调 (原版无 init, 只写上面这些全局)
						sp.enter()
				Game.play_sound(0x1e)
			2:   # 派工页 + 0x4f5ae0
				row = 1
				t.house_sub = 2
				a_cur = 0
				a_off = 0
				Game.play_sound(0x1e)
			3:
				_demolish_ask()
		return
	if ty == 16 or ty == 17:
		var top := 5 if ty == 16 else 2
		if b == 1:
			row = 1
			t.st = 6 if ty == 16 else 7
			t.cur_fac = sel_id
			if ty == 16:   # 0x4e0fb0: [0xee0854] = 0, [0xedffac] = 0
				var ap := t.get_page("array")
				if ap and ap.has_method("enter"):
					ap.enter()
			Game.play_sound(0x1e)
		elif b == 2:
			# 上限预检: [0xedf16c + ([0x52b0b8] − 1)·16] (原版没加滚动偏移)
			var lv := int(list[row - 1].lv) if row - 1 >= 0 and row - 1 < list.size() else 0
			if lv == top:
				_pop("等級最高，無法再升級!", 0x10e)
				Game.play_sound(0x27)
			else:
				opt = 0
				t.cur_fac = sel_id
				t.house_sub = 4
				Game.play_sound(0x1e)
		elif b == 3 and ty == 16:
			_demolish_ask()
		elif b == 3:   # 类型 17 按钮 3: 状态 7 子画面 3 (键盘路径 0x4d979c 不写 [0xe1ab7c])
			t.st = 7
			t.dojo_sub = 3
			if mouse:
				t.cur_fac = sel_id
			Game.play_sound(0x1e)
		elif b == 4 and ty == 17:
			_demolish_ask()


## 子页 3 拆除确认 (0x4d97f6)
func _in_demolish() -> void:
	var m := t.mouse()
	var yin := m.y > DY + 0x3c and m.y < DY + 0x5f
	if yin and not t.kb_used:
		for i in 2:
			if m.x > DX + 0x36 + 90 * i and m.x < DX + 0x5b + 90 * i:
				if opt != i:
					Game.play_sound(0x20)
					opt = i
				break
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		_cancel_confirm()
	if t.edge(TianshuSwd4.K_LMB) and yin:
		if m.x > DX + 0x36 and m.x < DX + 0x5b:
			if opt != 0:
				return
			if not _demolish(true):
				return
		if m.x > DX + 0x90 and m.x < DX + 0xb5:
			if opt != 1:
				return
			_cancel_confirm()
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		if opt == 1:
			_cancel_confirm()
		elif not _demolish(false):
			return
	if t.rep(TianshuSwd4.K_LEFT):
		opt = maxi(opt - 1, 0)
		t.kb_used = true
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_RIGHT):
		opt = mini(opt + 1, 1)
		t.kb_used = true
		Game.play_sound(0x20)


func _cancel_confirm() -> void:
	t.house_sub = 1
	opt = 0
	Game.play_sound(0x1f)
	t.hint = ""


## 拆除 (鼠标 0x4d997c / 键盘 0x4d9d67)。返回 false = 失败 (原版 jmp 本帧结束, 停在确认页)
func _demolish(mouse: bool) -> bool:
	var n := sel_node()
	if not n.is_empty():
		if int(n.type) < 4:
			var houses := 0   # 0x4dfc00 (不看 +0x190)
			for x in State.sw4_fac:
				if int(x.type) < 4:
					houses += 1
			if houses <= 1:
				_pop("請留一棟居住屋吧~~", 0x108)
				Game.play_sound(0x27)
				return false
			for j in int(n.cap):
				if int(Sw4Facility.slot(n, j)[1]) != 0:
					_pop("請先解除屋內怪物指派!", 0x10e)
					Game.play_sound(0x27)
					return false
			for j in int(n.cap):
				var mm := int(Sw4Facility.slot(n, j)[0])
				if mm != 0 and int(rec(mm).get("locked", 0)) == 1:   # 记录 +0xf5
					_pop("劇情角色存在無法刪除!", 0x10e)
					Game.play_sound(0x27)
					return false
			if int(n.cnt) != 0:
				for k in int(n.cnt):   # 0x4fcc50: 按下标 k 推入 (原版不跳空槽; 空槽号 0 在数组表示里放不进, 跳过)
					var mm := int(Sw4Facility.slot(n, k)[0]) if k < int(n.cap) else 0
					if mm != 0:
						Sw4Facility.exile_add(t.exiles, mm)
				_pop("屋內怪物流放!", 0xc8)
		elif int(n.cnt) != 0:
			for j in int(n.cap):
				if int(n.cnt) == 0:
					break
				if not release(n, j + 1):
					var s := "釋放 %s 內 第%d個 怪物出錯" % [Sw4Facility.type_name(int(n.type)), j]
					if mouse:
						t.hint = s   # sprintf(0xee12f0, 0x5171a4)
					else:
						_pop(s + "!", 0xe6, 0x5a)   # 0x517170 → 0xedfc3c
			_pop("屋內怪物任務解除!", 0x108)
		Sw4Facility.occupy(n, false)   # 0x4de900
		n.built = 0                    # +0x190 = 0 → core remove_dead (0x4d54e0) 删节点 / 退款
		settle_exiles()                # 0x4fca70
		Game.play_sound(0x2a)
	row = maxi(row - 1, 1)
	t.from_click = 0
	t.house_sub = 0
	return true


## 0x4fca70: 流放队列队首依次 0x4f2f20 安置; [0xee1d70] (分页 2 0x4f3c80 置 1) 为 1 时第一只弹「原位由…遞補」
func settle_exiles() -> void:
	var n0 := t.exiles.size()
	while not t.exiles.is_empty():
		var id := int(t.exiles[0])
		if id == 0 or not Sw4Facility.add_monster(id):
			break
		if t.refill:   # [0xee1d70]
			var s := "原位由 %%C9%s%%C0 遞補" % _mname(rec(id))
			t.popup(s, 0xe0, 0xb0, Sw4Ui.nb(s + "%Q") * 5 + 0x82, 0x40, 0x32, 0x320)
			t.refill = false
			n0 -= 1
		t.exiles.pop_front()   # 0x4f3b50(1) + 0x4f3bb0
	var k := n0 - t.exiles.size()
	if k > 0:
		var s2 := "%%C9%d%%C0 名流放居民進住" % k
		t.popup(s2, 0xe0, 0xf2, Sw4Ui.nb(s2 + "%Q") * 5 + 0x73, 0x40, 0x32, 0x320)


## 0x4f30c0(N, j): 清 N 的槽 j−1 (类型 16 连位置字节), +0x134 −1; 再清住屋那边的关联。记录的住屋编号为 0 → 音效 0xa, false
func release(nd: Dictionary, j: int) -> bool:
	var m := 0
	var h := 0
	if j - 1 >= 0 and j - 1 < int(nd.cap):
		var s := Sw4Facility.slot(nd, j - 1)
		if int(s[0]) != 0:
			m = int(s[0])
			h = int(s[1])
			nd.slots[j - 1] = [0, 0, 0]
			nd.cnt = int(nd.cnt) - 1
	if h == 0:
		Game.play_sound(0xa)
		return false
	for x in State.sw4_fac:
		if int(x.id) == h:
			for k in int(x.cap):
				var s2 := Sw4Facility.slot(x, k)
				if int(s2[0]) == m and int(s2[1]) == int(nd.id):
					s2[1] = 0
					return true
	return false


## 子页 4 升级确认 (0x4da1b4)
func _in_upgrade() -> void:
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		t.house_sub = 1
		opt = 0
		Game.play_sound(0x22)
		t.hint = ""
	if t.edge(TianshuSwd4.K_LMB) and t.in_open(PX + 0xe6, PY + 0xbe, PX + 0x142, PY + 0xd7):
		_upgrade()
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		if opt == 0:   # 第一次 Enter 只选中
			opt = 1
			Game.play_sound(0x22)
			return
		_upgrade()


## 新等级记录 (16 → 9915 + 新等级, 17 → 9921 + 新等级) 的 x834 = [金属, 木材, 煤炭, 金钱]
static func up_cost(type: int, new_lv: int) -> Array:
	var c := Sw4Facility.fac_cost(type, new_lv)
	return [int(c.metal), int(c.wood), int(c.coal), int(c.money)]


## 0x4de6a0(类型, 新等级): 四项都够才扣
static func pay(type: int, new_lv: int) -> bool:
	return Sw4Facility.fac_pay(type, new_lv)


func _upgrade() -> void:
	t.house_sub = 1
	var n := sel_node()
	if n.is_empty():
		return
	var lv := int(n.get("lv", 1))
	if (int(n.type) == 16 and lv == 5) or (int(n.type) == 17 and lv == 2):
		Game.play_sound(0x27)
		return
	if not pay(int(n.type), lv + 1):
		_pop("資源不足，無法升級!", 0x108)
		Game.play_sound(0x27)
		return
	upgrading = true
	# 0x4e0590(2, (5800, 1100, 2500), …): 临时物件 7102 (升级特效) 挂到 [0xedfe00]; 未实现 (无特效数据),
	# 所以下一次绘制 0x4e07d0(2) 就是 0 → 立即生效 (原版在特效动画播完、被 0x4e03c0 摘掉的那一帧生效)
	Game.play_sound(0x26)


## 0x4e0130: 16 → 等级 +1、槽位 +1、模型 0x26bb + 等级; 17 → 等级 +1、模型 0x26c1 + 等级; 重建清单
func _apply_upgrade(n: Dictionary) -> void:
	var ty := int(n.type)
	if ty == 16:
		n.lv = int(n.lv) + 1
		n.cap = int(n.cap) + 1
		(n.slots as Array).append([0, 0, 0])
		n.model = 0x26bb + int(n.lv)
		rebuild()
	elif ty == 17:
		n.lv = int(n.lv) + 1
		n.model = 0x26c1 + int(n.lv)
		rebuild()


# ================= 派工页输入 0x4f5b10 =================

func _w() -> Dictionary:
	return Sw4Facility.by_id(sel_id)


## 0x4f3310(k): 第 k 个 (1 起) 闲置妖怪 (类型 < 4 节点, 链表顺序 × 槽位顺序, 妖怪号 ≠ 0 且 +2 == 0) → 住屋节点, a_slot = 槽号
func cand(k: int) -> Dictionary:
	var c := 0
	for n in State.sw4_fac:
		if int(n.type) >= 4:
			continue
		for j in int(n.cap):
			var s := Sw4Facility.slot(n, j)
			if int(s[0]) != 0 and int(s[1]) == 0:
				c += 1
				if c == k:
					a_slot = j
					return n
	return {}


## 0x4f2fe0(W, H, s): 住屋槽 s 的 +2 = W 编号; W 第一个空槽 = {妖怪, 住屋编号}, W +0x134 +1
static func link(w: Dictionary, h: Dictionary, s: int) -> void:
	var hs := Sw4Facility.slot(h, s)
	hs[1] = int(w.id)
	for j in int(w.cap):
		if int(Sw4Facility.slot(w, j)[0]) == 0:
			w.slots[j] = [int(hs[0]), int(h.id), 0]
			w.cnt = int(w.cnt) + 1
			return


func _in_assign() -> void:
	t.mouse_moved()   # 0x4f5b4b (0x4f5b10 开头再做一次)
	var w := _w()
	match a_sub:
		0:
			_as0(w)
		1:
			_as1(w)
		2:
			_as2(w)


func _a_rows() -> int:
	return mini(12, a_cnt - a_off)


func _assign(w: Dictionary) -> void:
	var h := cand(a_cur + a_off)
	if int(w.cnt) < int(w.cap):
		if not h.is_empty():
			link(w, h, a_slot)
		if a_cnt - a_off <= 12:
			a_off = maxi(a_off - 1, 0)
		a_cur = 0
	elif int(w.cnt) == int(w.cap):
		a_sub = 2
	Game.play_sound(0x1e)


func _a_up() -> void:
	a_cur -= 1
	if a_cur < 1:
		a_off -= 1
		a_cur = 1
		if a_off < 0:
			a_off = 0
			a_cur = 0
	Game.play_sound(0x20)


func _a_down() -> void:
	a_cur += 1
	if a_cur > 12:
		a_off += 1
		if a_off > a_cnt - 12:
			a_off = a_cnt - 12
		a_cur = 12
	if a_off + a_cur > a_cnt:
		a_cur = a_cnt - a_off
	Game.play_sound(0x20)


## 子状态 0 (0x4f5bba)
func _as0(w: Dictionary) -> void:
	if State.test_flag(0x4b) and t.panel_ok:   # 教学事件 0x4b
		t.run_event(0x4b)
		State.set_flag(0x4b, false)
		t.cursor_q = 9
		Game.play_sound(0x21)
		return
	var nr := _a_rows()
	var m := t.mouse()
	if m.x > AX + 0x14 and m.x < AX + 0xb4:
		for i in range(-1, nr):
			if m.y > AY + 0x4b + 25 * i and m.y < AY + 0x64 + 25 * i and not t.kb_used:
				if a_cur != i + 1:
					a_cur = i + 1
					Game.play_sound(0x20)
				break
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		t.goto_house(sel_id)   # 0x4d5a00([0xedf4c0])
		t.house_sub = 1
		a_cur = 0
		w_cur = 1
		t.hint = ""
		Game.play_sound(0x22)
		return
	if w.is_empty():
		return
	if t.rep(TianshuSwd4.K_LMB):
		if _toolbar(true):
			return
		if t.in_open(AX + 0x14, AY + 0x32, AX + 0xb4, AY + 0x4b) and a_cur == 0:
			if int(w.cnt) != 0:
				a_sub = 1
				Game.play_sound(0x1e)
			return
		if t.in_open(AX + 0xfd, AY + 0x3a, AX + 0x254, AY + 0xd8):
			if int(w.cnt) != 0:
				a_cur = 0
				a_sub = 1
				Game.play_sound(0x1e)
			return
	if (t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE)) and a_cur == 0:
		if int(w.cnt) != 0:
			a_sub = 1
			Game.play_sound(0x1e)
		return
	if a_cnt == 0:
		return
	if t.rep(TianshuSwd4.K_UP):
		_a_up()
		t.kb_used = true
	if t.rep(TianshuSwd4.K_DOWN):
		_a_down()
		t.kb_used = true
	if t.rep(TianshuSwd4.K_PGUP):
		if a_off == 0:
			a_cur = 1
			t.kb_used = true
		if a_off > 0:
			a_off = maxi(a_off - 12, 0)
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_PGDN):
		if a_cnt - a_off <= 12:
			a_cur = a_cnt - a_off
			t.kb_used = true
		if a_cnt - a_off > 12:
			a_off += 12
			if a_cnt - a_off < 12:
				a_off = a_cnt - 12
		Game.play_sound(0x20)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_assign(w)
	if t.rep(TianshuSwd4.K_LMB):
		var x0 := AX + 0xbc
		var x1 := AX + 0xd0
		if t.in_rect(x0, AY + 0x3a, x1, AY + 0x4e):
			_a_up()
			return
		if t.in_rect(x0, AY + 0x160, x1, AY + 0x174):
			_a_down()
			return
		if t.in_rect(x0, AY + 0x58 + (a_off + 12) * 0x104 / a_cnt, x1, AY + 0x15c):
			if a_cnt - a_off > 12:
				a_off += 12
				if a_cnt - a_off < 12:
					a_off = a_cnt - 12
			Game.play_sound(0x20)
			return
		if t.in_rect(x0, AY + 0x58, x1, AY + 0x58 + a_off * 0x104 / a_cnt):
			if a_off > 0:
				a_off = maxi(a_off - 12, 0)
			Game.play_sound(0x20)
			return
		if m.x > AX + 0x14 and m.x < AX + 0xb4:
			for i in nr:
				if m.y > AY + 0x4b + 25 * i and m.y < AY + 0x64 + 25 * i:
					_assign(w)   # 按悬停光标 (不按点到的行)
					break


func _w_hover(w: Dictionary) -> int:
	var m := t.mouse()
	if not (m.y > WY + 0x3a and m.y < WY + 0xbc):
		return -1
	for i in int(w.cnt):
		if m.x > WX + 0x19 + 65 * i and m.x < WX + 0x55 + 65 * i:
			return i
	return -1


func _w_keys(w: Dictionary) -> void:
	var i := _w_hover(w)
	if i >= 0 and not t.kb_used:
		if w_cur != i + 1:
			w_cur = i + 1
			Game.play_sound(0x20)


## 子状态 1 撤下 (0x4f68c7)
func _as1(w: Dictionary) -> void:
	if w.is_empty():
		return
	_w_keys(w)
	if t.edge(TianshuSwd4.K_RMB) or t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC):
		a_sub = 0
		t.hint = ""
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_UP) or t.rep(TianshuSwd4.K_DOWN):
		t.kb_used = true
	_w_lr(w)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_unassign(w)
	if t.rep(TianshuSwd4.K_LMB) and _w_hover(w) >= 0:
		_unassign(w)


func _w_lr(w: Dictionary) -> void:
	if t.rep(TianshuSwd4.K_RIGHT):
		w_cur = mini(w_cur + 1, int(w.cnt))
		t.kb_used = true
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_LEFT):
		w_cur = maxi(w_cur - 1, 1)
		t.kb_used = true
		Game.play_sound(0x20)


func _unassign(w: Dictionary) -> void:
	if release(w, w_cur):
		Sw4Facility.compact(w)   # 0x4e73a0
	w_cur = maxi(w_cur - 1, 1)
	if int(w.cnt) == 0:
		a_sub = 0
	Game.play_sound(0x1e)


## 子状态 2 满员替换 (0x4f6c9f)
func _as2(w: Dictionary) -> void:
	if w.is_empty():
		return
	_w_keys(w)
	if t.edge(TianshuSwd4.K_RMB) or t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC):
		a_sub = 0
		t.hint = ""
		Game.play_sound(0x1f)
	_w_lr(w)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		_swap(w)
	if t.rep(TianshuSwd4.K_LMB) and _w_hover(w) >= 0:
		_swap(w)


func _swap(w: Dictionary) -> void:
	var h := cand(a_cur + a_off)   # 先取候补
	if release(w, w_cur):
		if not h.is_empty():
			link(w, h, a_slot)
		a_sub = 0
		w_cur = 1
		Game.play_sound(0x1e)
	else:
		t.hint = "交換怪物發生錯誤"   # 0x5173b0
		Game.play_sound(0x27)


# ================= 绘制 =================

static func _col(argb: int) -> Color:
	return Color(((argb >> 16) & 0xff) / 255.0, ((argb >> 8) & 0xff) / 255.0, (argb & 0xff) / 255.0, ((argb >> 24) & 0xff) / 255.0)


## 文字; twice = 画在 x 与 x+1 (横向假粗体)
static func _tx(ci: CanvasItem, s: String, x: float, y: float, fsz: int, ci_col: int, flags := 1, twice := true, adv := 0, sh := Color(0, 0, 0)) -> void:
	TianshuSwd4.text(ci, s, Vector2(x, y), fsz, Sw4Ui.pal(ci_col), flags, adv, sh)
	if twice:
		TianshuSwd4.text(ci, s, Vector2(x + 1, y), fsz, Sw4Ui.pal(ci_col), flags, adv, sh)


## 0xaa2ef8→0x428200(x, y, w, h, ARGB, 2) 实心矩形 (模式 2 混合方式未确认, 按 alpha 混合)
static func _fill(ci: CanvasItem, x: float, y: float, w: float, h: float, argb: int) -> void:
	ci.draw_rect(Rect2(x, y, w, h), _col(argb))


## 0x49a9e0(x, y, w, h, ARGB): ACT 9043 动作 1 光棒拉伸染色
static func _bar(ci: CanvasItem, x: float, y: float, w: float, h: float, argb: int) -> void:
	var f := UiAct.frame(9043, 1, 0)
	var r := Rect2(x, y, w, h)
	if f.is_empty() or f.tex == null:
		ci.draw_rect(r, _col(argb))
		return
	var src: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	ci.draw_texture_rect_region(f.tex, r, src, _col(argb))


## 0x48e2a0(x, y, w, h, _): ACT 9003/0 缩放 (w/帧宽 + p, h/帧高 + p), 固定色 0x96ffffff; p = [0xa35cc0] 每次 ±0.005 于 0..0.05
## (锚点: 帧的 pd 偏移, 同 Sw4Ui.select_box; 左上 / 中心未确认)
func _selbox(ci: CanvasItem, x: float, y: float, w: float, h: float) -> void:
	if _pulse_up:
		_pulse += 0.005
		if _pulse >= 0.05:
			_pulse = 0.05
			_pulse_up = false
	else:
		_pulse -= 0.005
		if _pulse < 0.0:
			_pulse = 0.0
			_pulse_up = true
	var f := UiAct.frame(9003, 0, 0)
	if f.is_empty() or f.tex == null:
		return
	var r: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	var s := Vector2(w / r.size.x + _pulse, h / r.size.y + _pulse)
	ci.draw_set_transform(Vector2(x, y), 0, s)
	ci.draw_texture_rect_region(f.tex, Rect2(f.pd as Vector2, r.size), r, _col(0x96ffffff))
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## 0x4885a0(F16, 串, x, y, 行数, 宽, 色): 每字节 11px、行高 25、(已排 + 本字)·10 > 宽换行; %N / %C<d> / %Q; flags 4, 影子色 C31
static func _wrap(ci: CanvasItem, s: String, x: float, y: float, max_lines: int, width: int, col_i: int) -> void:
	var col := Sw4Ui.pal(col_i)
	var sh := Sw4Ui.pal(31)
	var line := 0
	var bytes := 0
	var i := 0
	while i < s.length():
		var ch := s[i]
		if ch == "%" and i + 1 < s.length():
			var c2 := s[i + 1]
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
				while j < s.length() and s[j].is_valid_int():
					num += s[j]
					j += 1
				if num != "":
					col = Sw4Ui.pal(int(num))
				i = j
				continue
		var b := 1 if ch.unicode_at(0) < 0x80 else 2
		if (bytes + b) * 10 > width and line < max_lines - 1:
			line += 1
			bytes = 0
		Sw4Ui.tx(ci, ch, Vector2(x + 11 * bytes, y + 25 * line), 16, col, 4, sh)
		bytes += b
		i += 1


## 按钮弹跳 0x4cd450(0xcaf8e0): 返回 1 时 0x4daaa0 清 +0x5c (下次重新起跳)
func _bounce() -> void:
	if not _bn_on:
		_bn_y = 42.0
		_bn_v = 3.0
		_bn_on = true
	_bn_y -= _bn_v
	_bn_v -= 0.5
	if _bn_y > 42.0:
		_bn_y = 42.0
		_bn_on = false


func draw(ci: CanvasItem) -> void:
	_want = {}
	_drawn_at = Engine.get_process_frames()
	if t.house_sub == 2:
		_draw_assign(ci)
	else:
		_draw_main(ci)
	_sync_models()


## 0x4da620 的拆除确认 (画在 0x4daaa0 尾部的模型预览之后 → 叠加 3D 之上)
func draw_top(ci: CanvasItem) -> void:
	if t.st != 1 or t.tab != 3 or not t.panel_ok or t.house_sub != 3:
		return
	_fill(ci, 0, 0, 640, 480, 0x50000000)
	Sw4Ui.act(ci, UI, 6, Vector2(DX, DY))
	_tx(ci, "屋舍拆除確定", DX + 0x3c, DY + 0x16, 18, 20, 0x10, false, 20)   # F18 字宽临时 20
	Sw4Ui.act(ci, UI, 7 if opt == 0 else 8, Vector2(DX + 0x36, DY + 0x39))
	Sw4Ui.act(ci, UI, 9 if opt == 1 else 10, Vector2(DX + 0x91, DY + 0x39))


## 0x4da620
func _draw_main(ci: CanvasItem) -> void:
	Sw4Ui.act(ci, UI, 11, Vector2(BX, BY))
	Sw4Ui.act(ci, UI, 5, Vector2(BX + 0xbc, BY + 0x3a))
	var cnt := list.size()
	if cnt > 0 and cnt <= 9:
		_fill(ci, BX + 0xc2, BY + 0x58, 11, 0x104, 0x969b5f23)
	elif cnt > 9:
		_fill(ci, BX + 0xc2, BY + 0x58 + off * 0x104 / cnt, 11, 0x924 / cnt, 0x969b5f23)
	_tx(ci, "現有屋舍清單", BX + 0x32, BY + 0x15, 16, 20, 0x10, false)
	_bar(ci, BX + 0x17, BY + 0x3c + (row - 1) * 0x23, 0xa0, 0x1e, 0x78696969 if t.house_sub == 1 else 0x78ffffff)
	if t.house_sub == 4:
		_draw_up(ci)
	else:
		_draw_detail(ci)
	_tx(ci, "升級需求" if t.house_sub == 4 else "屋舍資料", PX + 0xd7, PY + 0x14, 16, 20, 0x10, false)
	if t.house_sub == 4:
		_tx(ci, "升級預覽", PX + 0x32, PY + 0x14, 16, 20, 0x10, false)
		Sw4Ui.act(ci, ICONS, 0x2a, Vector2(PX + 0x127, PY + 0xbe))
		_tx(ci, "確定升級", PX + 0xeb, PY + 0xc8, 12, 17)
		if opt == 1:
			_selbox(ci, PX + 0x10e, PY + 0xca, 0x5c, 0x19)


## 清单行 (0x4daaa0 / 0x4dca80 共用): 写 sel_*; 返回 [sel_seq, sel_lv, 最后读的记录]
func _draw_rows(ci: CanvasItem) -> Array:
	sel_type = 0
	sel_id = 0
	var suf := 0
	var lv := 1
	var last := {}
	for i in list.size():
		if i < off or i >= off + 9:
			continue
		var e: Dictionary = list[i]
		var ty := int(e.type)
		var r := i - off
		last = rec(fac_rec_id(ty, int(e.lv)))
		if (ty == 16 or ty == 17) and int(e.lv) > 1:
			Sw4Ui.act(ci, ICONS, int(e.lv) + 0x29, Vector2(BX + 0x67, BY + 0x3f + r * 0x23))
		var s := _fname(last)
		if ty < 4 or ty == 16:
			s += Sw4Facility.STEMS[clampi(int(e.seq), 0, 21)]
		_tx(ci, s, BX + 0x21, BY + 0x46 + r * 0x23, 16, 15)
		if i == off + row - 1:
			sel_type = ty
			sel_id = int(e.id)
			suf = int(e.seq)
			lv = int(e.lv)
	return [suf, lv, last]


## 0x4daaa0 右侧四种面板 + 公共尾部
func _draw_detail(ci: CanvasItem) -> void:
	var rr := _draw_rows(ci)
	var suf: int = rr[0]
	var lv: int = rr[1]
	var r240: Dictionary = rr[2]
	var n := Sw4Facility.by_id(sel_id)
	btns = []
	var ty := sel_type
	if ty >= 1 and ty <= 3 and not n.is_empty():
		Sw4Ui.act(ci, UI, 12, Vector2(PX, PY))
		btns = [[0x14, 4]]
		_tx(ci, "居民數量", PX + 0xbe, PY + 0x3c, 16, 15)
		_tx(ci, "%d/%d" % [int(n.cnt), int(n.cap)], PX + 0x118, PY + 0x3f, 12, 16)
		r240 = rec(0x26ac + ty)
	elif ty >= 4 and ty <= 15 and not n.is_empty():
		Sw4Ui.act(ci, UI, 13, Vector2(PX, PY))
		btns = [[0x0b, 1], [0x0e, 2], [0x14, 4]]
		for j in int(n.cap):
			var mr := rec(int(Sw4Facility.slot(n, j)[0]))
			if not mr.is_empty():
				_tx(ci, _mname(mr), PX + 0xc8, PY + 0x71 + j * 0x19, 16, 18)
		var sk: Array = n.get("sk", [0, 0, 0, 0])
		var lab := ["冶金", "整備", "製藥", "神技"]
		for k in 4:
			var lx := PX + 0xc8 + (k % 2) * 0x3c
			var ly := PY + 0x36 + (k / 2) * 0x14
			_tx(ci, lab[k], lx, ly, 12, 17)
			_tx(ci, "%3d" % int(sk[k]), lx + 0x1e, ly, 12, 16)
		r240 = rec(0x26ac + ty)
	elif ty == 16 and not n.is_empty():
		Sw4Ui.act(ci, UI, 14, Vector2(PX, PY))
		if lv > 1:
			Sw4Ui.act(ci, ICONS, lv + 0x29, Vector2(PX + 0x73, PY + 0xdf))
		btns = [[0x0e, 2], [0x11, 3], [0x14, 4]]
		_tx(ci, "主 護 駕", PX + 0xe1, PY + 0x35, 12, 17)
		var m0 := rec(int(Sw4Facility.slot(n, 0)[0])) if int(n.cap) > 0 else {}
		if not m0.is_empty():
			_tx(ci, _mname(m0), PX + 0xdc, PY + 0x4e, 16, 25)
		_tx(ci, "後備妖魔", PX + 0xdf, PY + 0x71, 12, 17)
		for j in range(1, int(n.cap)):
			var mr := rec(int(Sw4Facility.slot(n, j)[0]))
			if not mr.is_empty():
				_tx(ci, _mname(mr), PX + 0xdc, PY + 0x71 + j * 0x19, 16, 18)
		r240 = rec(0x26bb + int(n.lv))
	elif ty == 17 and not n.is_empty():
		Sw4Ui.act(ci, UI, 15, Vector2(PX, PY))
		if lv > 1:
			Sw4Ui.act(ci, ICONS, lv + 0x29, Vector2(PX + 0x73, PY + 0xdf))
		btns = [[0x17, 5], [0x11, 3], [0x1a, 6], [0x14, 4]]
		_tx(ci, "師範妖魔", PX + 0xdf, PY + 0x35, 12, 17)
		var last := {}
		for j in int(n.cap):
			var mr := rec(int(Sw4Facility.slot(n, j)[0]))
			if not mr.is_empty():
				last = mr
				_tx(ci, _mname(mr), PX + 0xdd, PY + 0x4e + j * 0x19, 16, 18)
		_tx(ci, "學習法術", PX + 0xdf, PY + 0x71, 12, 17)
		# 法术 = 最后一个读到的师范妖怪记录 +0x42 (x41a); 「%4d/%d」= u16 [0xab8f76] (sw4_train.prog) / 法术 +0xca (x7e4)
		var sp := rec(int(last.get("x41a", 0)))
		if not sp.is_empty():
			_tx(ci, _mname(sp), PX + 0xdd, PY + 0x8a, 16, 19)
			_tx(ci, "%4d/%d" % [int(State.sw4_train.get("prog", 0)), int(sp.get("x7e4", 0))], PX + 0xd2, PY + 0xa3, 16, 16)
		r240 = rec(0x26c1 + int(n.lv))
	nbtn = btns.size()   # [0xedf4c8] (其他类型不改, 沿用上次; 这里清单空时为 0)
	# ---- 公共尾部 0x4dbc8e ----
	_bounce()
	for i in nbtn:
		var x := PX + 0x1e + i * 0x1e
		if t.from_click == i + 1:
			Sw4Ui.act(ci, ICONS, int(btns[i][0]) + 1, Vector2(x, int(_bn_y + 10.0)))
		else:
			Sw4Ui.act(ci, ICONS, int(btns[i][0]), Vector2(x, PY + 0xa))
	Sw4Ui.act(ci, ICONS, 0x31, Vector2(PX + 0xa, PY + 0xe0))
	Sw4Ui.act(ci, ICONS, 0x32, Vector2(PX + 0x82, PY + 0xe0))
	var nm := " " + _fname(r240)
	if ty == 16 or ty < 4:
		nm += Sw4Facility.STEMS[clampi(suf, 0, 21)]
	_tx(ci, nm, PX + 0x28, PY + 0xe6, 16, 15)
	_wrap(ci, str(r240.get("desc_tc", r240.get("desc", ""))), PX + 0x1e, PY + 0x11a, 4, 0x136, 15)
	if upgrading and not n.is_empty():   # 0x4dbf08: [0xedfb34] 且临时物件表里没有种类 2 (特效未实现 → 立即)
		_apply_upgrade(n)
		upgrading = false
	elif upgrading:
		upgrading = false
	if not n.is_empty():
		_preview(sel_type, int(n.lv))


## 0x4dca80 升级预览 (house_sub 4)
func _draw_up(ci: CanvasItem) -> void:
	var rr := _draw_rows(ci)
	var lv: int = rr[1]
	var r240: Dictionary = rr[2]
	_fill(ci, 0, 0, 640, 480, 0x50000000)
	var n := Sw4Facility.by_id(sel_id)
	btns = []
	if sel_type == 16 and not n.is_empty():
		Sw4Ui.act(ci, UI, 12, Vector2(PX, PY))
		if lv < 5:
			Sw4Ui.act(ci, ICONS, lv + 0x2a, Vector2(PX + 0x64, PY + 0xdf))
		r240 = rec(0x26bc + int(n.lv))
	elif sel_type == 17 and not n.is_empty():
		Sw4Ui.act(ci, UI, 12, Vector2(PX, PY))
		if lv < 2:
			Sw4Ui.act(ci, ICONS, lv + 0x2a, Vector2(PX + 0x73, PY + 0xdf))
		r240 = rec(0x26c2 + int(n.lv))
	Sw4Ui.act(ci, ICONS, 0x21, Vector2(PX + 0xbe, PY + 0x2c))
	Sw4Ui.act(ci, ICONS, 0x1e, Vector2(PX + 0xfd, PY + 0x2d))
	Sw4Ui.act(ci, ICONS, 0x1f, Vector2(PX + 0xbe, PY + 0x41))
	Sw4Ui.act(ci, ICONS, 0x20, Vector2(PX + 0xfd, PY + 0x3f))
	var c: Array = r240.get("x834", [0, 0, 0, 0])   # 0x4e0040: 够 → C16, 不够 → C25
	_tx(ci, "%d" % int(c[3]), PX + 0xda, PY + 0x36, 12, 16 if State.money >= int(c[3]) else 25)
	_tx(ci, "%d" % int(c[0]), PX + 0x11a, PY + 0x36, 12, 16 if State.metal >= int(c[0]) else 25)
	_tx(ci, "%d" % int(c[1]), PX + 0xda, PY + 0x4a, 12, 16 if State.wood >= int(c[1]) else 25)
	_tx(ci, "%d" % int(c[2]), PX + 0x11a, PY + 0x4a, 12, 16 if State.coal >= int(c[2]) else 25)
	Sw4Ui.act(ci, ICONS, 0x31, Vector2(PX + 0xa, PY + 0xe0))
	Sw4Ui.act(ci, ICONS, 0x32, Vector2(PX + 0x82, PY + 0xe0))
	_tx(ci, " " + _fname(r240), PX + 0x28, PY + 0xe6, 16, 15)
	_wrap(ci, str(r240.get("desc_tc", r240.get("desc", ""))), PX + 0x1e, PY + 0x11a, 4, 0x136, 15)
	if not n.is_empty():
		_preview(sel_type, int(n.lv) + 1)


## 0x4f04e0(类型, 等级, 1, 5800, 1000, 2500): 设施模型预览 (动作 1), 每次调用绕 Y 转 +1°
func _preview(ty: int, lv: int) -> void:
	var act := 0
	if ty >= 1 and ty <= 15:
		act = 0x26ac + ty
	elif ty == 16:
		act = 0x26bb + lv
	elif ty == 17:
		act = 0x26c1 + mini(lv, 2)
	spin += 1.0
	if act == 0:
		return
	_want["fac"] = {"kind": "ui", "act": act, "q": 1, "pos": Vector3(5800, 1000, 2500), "yaw": fmod(spin, 360.0), "scale": 1.0}


# ---- 派工页 0x4fa410 ----

func _draw_assign(ci: CanvasItem) -> void:
	var w := _w()
	Sw4Ui.act(ci, UI, 11, Vector2(AX, AY))
	Sw4Ui.act(ci, UI, 22, Vector2(WX, WY))
	Sw4Ui.act(ci, UI, 5, Vector2(AX + 0xbc, AY + 0x3a))
	if a_cnt != 0:
		if a_cnt > 12:
			_fill(ci, AX + 0xc2, AY + 0x58 + a_off * 260 / a_cnt, 11, 3120 / a_cnt, 0x969b5f23)
		else:
			_fill(ci, AX + 0xc2, AY + 0x58, 11, 260, 0x969b5f23)
	_tx(ci, "閒置居民清單", AX + 0x32, AY + 0x15, 16, 20, 0x10, false)
	var wcnt := int(w.get("cnt", 0))
	if wcnt != 0 and a_cur == 0:
		_tx(ci, "退出配置", AX + 0x21, AY + 0x3a, 12, 24, 0x10, false, 0, Sw4Ui.pal(25))
	else:
		_tx(ci, "退出配置", AX + 0x21, AY + 0x3a, 12, 0, 0x10, false, 0, Sw4Ui.pal(23))
	if not (a_cnt == 0 and wcnt == 0) and a_sub in [0, 2] and a_cur != 0:
		_bar(ci, AX + 0x14, AY + 0x4b + (a_cur - 1) * 25, 160, 25, 0x78ffffff)
	if wcnt != 0 and a_sub > 0:
		_selbox(ci, WX + 0x2d + (w_cur - 1) * 0x44, WY + 0x76, 60, 130)
	if not w.is_empty():
		_draw_w(ci, w)
	_draw_idle(ci)


## 0x4fa710: 设施 W 的工人 (3D + 名字)、能力合计 (写回 W.sk = +0x1a0..+0x1ac)、预览行
func _draw_w(ci: CanvasItem, w: Dictionary) -> void:
	var s := [0, 0, 0, 0]
	if a_sub == 1 or a_cnt == 0 or (a_sub in [0, 2] and a_cur == 0):
		prev = [0, 0, 0, 0]
	for i in int(w.cap):
		var mid := int(Sw4Facility.slot(w, i)[0])
		var r := rec(mid)
		if r.is_empty():
			continue
		_tx(ci, _mname(r), WX + 0x14 + 70 * i, WY + 0xc1, 12, 18, 0x10, false, 12)   # 0x4189b0(12) 临时字宽
		var f := float(i)
		if i == 2:
			f = 2.4
		elif i == 3:
			f = 3.3
		var a := i % 3 if i <= 2 else i % 2
		_want["w%d" % i] = {"kind": "mon", "act": mid, "q": 50,
			"pos": Vector3(310.0 * f + 5550.0, 1100.0 - 100.0 * a, 2500.0 + 650.0 * a), "yaw": -3.0 * i, "scale": 3.0}
		var x5: Array = r.get("x5dc", [0, 0, 0, 0])
		for k in 4:
			s[k] += int(x5[k])
		if i == w_cur - 1 and a_sub >= 1:
			_info(ci, r, "工作居民資料")
			for k in 4:
				prev[k] -= int(x5[k])
	w.sk = s.duplicate()
	for k in 4:
		prev[k] += s[k]
	var lab := ["冶金", "整備", "製藥", "神技"]
	for k in 4:
		_tx(ci, lab[k], WX + 0x1e + 0x50 * k, WY + 0x12, 12, 17)
		_tx(ci, "%3d" % s[k], WX + 0x3c + 0x50 * k, WY + 0x12, 12, 15)
	if (a_sub == 0 and a_cur != 0 and int(w.cnt) < int(w.cap) and a_cnt != 0) or (a_sub >= 1 and int(w.cnt) != 0):
		for k in 4:
			if prev[k] > s[k]:
				Sw4Ui.act(ci, ICONS, 35, Vector2(WX + 0x23 + 80 * k, WY + 0x1e))
			elif prev[k] < s[k]:
				Sw4Ui.act(ci, ICONS, 36, Vector2(WX + 0x23 + 80 * k, WY + 0x1e))
			_tx(ci, "%3d" % prev[k], WX + 0x3e + 80 * k, WY + 0x28, 12, 15, 1, false)
			_tx(ci, "%3d" % prev[k], WX + 0x3d + 80 * k, WY + 0x28, 12, 22, 1, false)
			_tx(ci, "%3d" % prev[k], WX + 0x3c + 80 * k, WY + 0x28, 12, 22, 1, false)


## 0x4fbcc0: 闲置居民清单 (条件 类型 ≤ 4 —— 0x4fbdb4 jle; 输入 0x4f3310 是 < 4, 正常数据结果相同) + 閒置居民資料
func _draw_idle(ci: CanvasItem) -> void:
	var k := 0
	for n in State.sw4_fac:
		for j in int(n.cap):
			var sl := Sw4Facility.slot(n, j)
			if int(sl[0]) == 0 or int(n.type) > 4 or int(sl[1]) != 0:
				continue
			var r := rec(int(sl[0]))
			if k >= a_off and k < a_off + 12:
				_tx(ci, _mname(r), AX + 0x21, AY + 0x53 + 25 * (k - a_off), 16, 18)
			if a_cur + a_off == k + 1:
				if a_sub == 0:
					_want["idle"] = {"kind": "mon", "act": int(sl[0]), "q": 50, "pos": Vector3(6500, 550, 1800), "yaw": -20.0, "scale": 3.0}
					_info(ci, r, "閒置居民資料")
				if a_sub in [0, 2]:
					var x5: Array = r.get("x5dc", [0, 0, 0, 0])
					prev = [int(x5[0]), int(x5[1]), int(x5[2]), int(x5[3])]
			k += 1
	a_cnt = k


## 资料面板 (0x4faf9e / 0x4fc26b)
func _info(ci: CanvasItem, r: Dictionary, title: String) -> void:
	_load_tables()
	_tx(ci, title, WX + 0x37, WY + 0xeb, 16, 17)
	_tx(ci, _mname(r), WX + 0x50, WY + 0x10c, 16, 18)
	_tx(ci, "%2d" % int(r.get("level", 0)), WX + 0x28, WY + 0x12a, 16, 16)
	_tx(ci, "級", WX + 0x46, WY + 0x12a, 16, 15)
	var sub := int(r.get("sub", 0))
	Sw4Ui.act(ci, 9098, 9 if sub == 130 else sub - 110, Vector2(WX + 0x78, WY + 0x122))
	if _races.has(str(sub)):   # 0x4089d0 MAPS.DAT 第 8 段; 找不到时原版缓冲区不动 (这里不画)
		_tx(ci, str(_races[str(sub)]), WX + 0x96, WY + 0x12a, 16, 15)
	var x5: Array = r.get("x5dc", [0, 0, 0, 0])
	var lab := ["冶金", "整備", "製藥", "神技"]
	for k in 4:
		var lx := WX + 0x32 + (k % 2) * 0x3c
		var ly := WY + 0x152 + (k / 2) * 0x14
		_tx(ci, lab[k], lx, ly, 12, 17)
		_tx(ci, "%2d" % int(x5[k]), lx + 0x1e, ly, 12, 16)


# ---- 叠加 3D (t.ov) ----

## 本页的叠加模型根: 只在本页被画的那一帧可见 (页不画时自动隐藏)
class _Root extends Node3D:
	var page: Sw4TsHouse

	func _process(_d: float) -> void:
		visible = page != null and Engine.get_process_frames() - page._drawn_at <= 1


func _sync_models() -> void:
	if not is_instance_valid(t) or t.ov == null:
		return
	if not is_instance_valid(_root) or _root.get_parent() != t.ov:
		_root = _Root.new()
		_root.page = self
		t.ov.add_child(_root)
		_models = {}
	for k in _models.keys():
		var e: Array = _models[k]
		var w: Dictionary = _want.get(k, {})
		var desc := "%s/%d/%d" % [w.get("kind", ""), int(w.get("act", 0)), int(w.get("q", 0))]
		if w.is_empty() or str(e[1]) != desc or not is_instance_valid(e[0]):
			if is_instance_valid(e[0]):
				(e[0] as Node).queue_free()
			_models.erase(k)
	for k in _want:
		var w: Dictionary = _want[k]
		var desc := "%s/%d/%d" % [w.kind, int(w.act), int(w.q)]
		if not _models.has(k):
			var nd := _make(w)
			_models[k] = [nd, desc]
		var e: Array = _models[k]
		var nd2: Node3D = e[0]
		if nd2 == null:
			continue
		nd2.position = t.to_world(w.pos)
		if nd2 is FieldActor:
			(nd2 as FieldActor).set_facing(float(w.yaw))
		else:
			nd2.rotation.y = deg_to_rad(-float(w.yaw))
		nd2.scale = Vector3.ONE * float(w.scale)


func _make(w: Dictionary) -> Node3D:
	if w.kind == "ui":
		var nd := t.ui_model(int(w.act), int(w.q))
		if nd:
			_root.add_child(nd)
		return nd
	# 妖怪: 游戏 ACT (= 妖怪号) 动作 50 (同 menu_tianshu.gd 的 _actor)
	if not FileAccess.file_exists(Game.extracted_dir.path_join("game/actors/act_%d.json" % int(w.act))):
		return null
	var a := FieldActor.new()
	_root.add_child(a)
	a.setup(t.field, int(w.act), int(w.act))
	a.play(int(w.q), true)
	return a
