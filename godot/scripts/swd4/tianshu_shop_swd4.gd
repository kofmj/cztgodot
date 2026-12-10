class_name Sw4TsShop
extends RefCounted
## 黑龙 (SWD4.exe) 天书状态 2–5: 工房 / 店铺「生产」画面 (逆向规格 scratchpad/ts4/shop/spec.md)
##   2 武器 (类型 4–6): 输入 0x4fd5d0 / 绘制 0x4feac0 → 0x4fee90, 清单 MAPS 段 11
##   3 防具 (类型 7–9): 0x4d1e40 / 0x4d32c0 → 0x4d3690, 段 12   (与 2 逐指令相同, 只差全局; 无教学)
##   4 道具 (类型 10–12): 0x4e7690 / 0x4e8b10 → 0x4e8ee0, 段 10 (同上)
##   5 法宝 (类型 13–15): 0x4f0970 / 0x4f1a80 → 0x4f1e50, 段 13 (每页 13 行、无数量框改确认框、已有就不能做)
## 共用: 可否生产 0x5004b0、扣 1 件 0x500250、退 n 件 0x5003d0、回设施详情 0x4d5a00 (t.goto_house)。
## 生产没有耗时 / 随机: 每 +1 件立即扣四资源 + 材料; 工作妖怪只通过设施节点 sk (+0x1a0..+0x1ac, 派工页 0x4fa710 算) 当技能门槛。
## 成品在「完成提示框关闭后的下一帧绘制」里入包 0x487570(0xc0f220, 号, 件数, 1) (Sw4Bag.add, 新品)。
## 清单 = tools/export_swd4_prodlist.py 导出的 game/sw4_prodlist.json (0x408870 / 0x4088a0)。

var t: TianshuSwd4
## 设施档 (= 类型 − 3 / 6 / 9 / 12): 原版 [0x52b284] / [0x52b09c] / [0x52b170] / [0x52b1ec], 由设施详情 (house 页) 进状态时写
var level := 1

## 每状态一份 (原版四套全局, 进出不清)
const CFG := {
	2: {"seg": "11", "title": "可生產武器清單", "mat": "現有需求資源", "rows": 12, "dlg": Vector2(215, 160)},   # 0x5177a0 / 0x5177b0
	3: {"seg": "12", "title": "可生產防具清單", "mat": "現有特殊資源", "rows": 12, "dlg": Vector2(215, 160)},   # 0x517070 / 0x5170b8
	4: {"seg": "10", "title": "可生產道具清單", "mat": "現有特殊資源", "rows": 12, "dlg": Vector2(215, 160)},   # 0x517428 / 0x5170b8
	5: {"seg": "13", "title": "可生產法寶清單", "mat": "", "rows": 13, "dlg": Vector2(215, 280)},              # 0x51754c
}
const LP := Vector2(27, 42)    # 列表基点 [0x52b288]/[0x52b28c] (四状态同值)
const DP := Vector2(260, 42)   # 详情基点 [0x52b290]/[0x52b294]
const SK_NAMES := ["冶金", "整備", "製藥", "神技"]   # 0x5170e8 / 0x5170e0 / 0x5170d8 / 0x5170d0
const MSG_FULL := "個數已達上限%Q"                    # 0x517030 ("…%%Q" 经 sprintf)

static var _lists := {}        # sw4_prodlist.json

var v := {}                    # 状态 → 变量表 (见 _vars)
## 0x5004b0 的结果 (0x52b2a0 技能 / 0x52b2b0 资源 [金属, 木材, 煤炭, 金钱] / 0x52b2c0 材料; 0xee29a8 材料表 [[号, 个数]])
var sk_ok := [true, true, true, true]
var res_ok := [true, true, true, true]
var mat_ok := [true, true, true]
var mats: Array = []


func _init(tt: TianshuSwd4) -> void:
	t = tt


## 进状态 (house 页调用, 若有): 原版进入时只写档 / 设施编号 / 状态 (0x4d8dfc), 本页变量不重置
func enter() -> void:
	_vars()


func _vars() -> Dictionary:
	if not v.has(t.st):
		# cur 光标 (1 起) / top 滚动 / sub 子状态 / qty 数量 (i16) / making 正在做的编号 / done 入包标志 / focus OK 0 取消 1 /
		# pm 减 / 加钮悬停 / n 可见清单长度 / counts 现有 / rec 选中行记录 / rec_id / f1 说明 0 附注 1
		v[t.st] = {"cur": 1, "top": 0, "sub": 0, "qty": 0, "making": 0, "done": false, "focus": 0, "pm": [0, 0],
			"n": 0, "counts": [], "rec": {}, "rec_id": 0, "f1": 0}
	return v[t.st]


static func lists() -> Dictionary:
	if _lists.is_empty():
		var p := Game.extracted_dir.path_join("game/sw4_prodlist.json")
		if FileAccess.file_exists(p):
			_lists = JSON.parse_string(FileAccess.get_file_as_string(p))
	return _lists


## 0x408870(k) + 0x4088a0(档): 键 == 档 且 旗标成立的记录里的物品, 按顺序
func ids() -> Array:
	var out := []
	for r in lists().get(str(CFG[t.st].seg), []):
		if int(r[0]) == level and State.test_flag(int(r[1])):
			for id in r[2]:
				out.append(int(id))
	return out


# ---------------- 规则 ----------------

static func _arr(r: Dictionary, k: String, n: int) -> Array:
	var a: Array = r.get(k, [])
	var o := []
	for i in n:
		o.append(int(a[i]) if i < a.size() else 0)
	return o


## 四资源 (记录 +0xcc / +0xce / +0xd0 / +0xd2 = x834[0..3]): 金属 [0xc0f210] / 木材 [0xc0f20c] / 煤炭 [0xc0f214] / 金钱 [0xc0f208]
static func _res() -> Array:
	return [State.metal, State.wood, State.coal, State.money]


static func _res_add(c: Array, mul: int) -> void:
	State.metal += int(c[0]) * mul
	State.wood += int(c[1]) * mul
	State.coal += int(c[2]) * mul
	State.money += int(c[3]) * mul


## 0x5004b0(记录, n, 提示): 技能 节点 sk[k] ≥ x837[k]; 资源 现值 − n·x834[k] ≥ 0; 材料 x835 去重最多 3 项 (第 4 种起被忽略), 背包 ≥ 个数·n
func check(r: Dictionary, n: int, msg: bool) -> bool:
	var node := Sw4Facility.by_id(t.cur_fac)
	var sk: Array = node.get("sk", [0, 0, 0, 0])
	sk_ok = [true, true, true, true]
	res_ok = [true, true, true, true]
	mat_ok = [true, true, true]
	var good := true
	var req := _arr(r, "x837", 4)
	for k in 4:
		if int(sk[k]) < req[k]:
			sk_ok[k] = false
			good = false
	var txt := ""
	if msg and not good:
		txt += " 生產技能不足  "    # 0x5177e4
	var c := _arr(r, "x834", 4)
	var rs := _res()
	for k in 4:
		if rs[k] - n * c[k] < 0:
			res_ok[k] = false
			good = false
	if msg and not good and res_ok.has(false):
		txt += " 生產資源不足  "    # 0x5177d4
	mats = []
	for id in _arr(r, "x835", 5):
		if id == 0:
			continue
		var hit := false
		for m in mats:
			if int(m[0]) == id:
				m[1] = int(m[1]) + 1
				hit = true
				break
		if not hit and mats.size() < 3:
			mats.append([id, 1])
	for j in mats.size():
		if Sw4Bag.total(int(mats[j][0])) < int(mats[j][1]) * n:   # 0x487b60
			mat_ok[j] = false
			good = false
	if msg and not good:
		if mat_ok.has(false):
			txt += " 特殊資源不足  "   # 0x5177c4
		txt += "%Q"
		t.popup(txt, 224, 196, 210, (Sw4Ui.nb(txt) / 8) * 16 + 35)
	return good


## 0x500250(记录, n): 只按 1 件预检四资源, 过了扣 n 倍; 再每格材料 0x487d60(背包, 号, n)
func pay(r: Dictionary, n: int) -> bool:
	var c := _arr(r, "x834", 4)
	var rs := _res()
	for k in 4:
		if rs[k] - c[k] < 0:
			return false
	_res_add(c, -n)
	for id in _arr(r, "x835", 5):
		if id != 0:
			if Sw4Bag.total(id) <= 0:   # 0x487d60 找不到节点返回 0 (已扣的不回滚)
				return false
			Sw4Bag.take(id, n)
	return true


## 0x5003d0(记录, n): n 次: 四资源各加回 1 件份; 每格材料 0x487570(背包, 号, 1, 1) 以新品加回
func refund(r: Dictionary, n: int) -> void:
	for _i in n:
		_res_add(_arr(r, "x834", 4), 1)
		for id in _arr(r, "x835", 5):
			if id != 0:
				Sw4Bag.add(id, 1, 1)


## 现有数 (0x4fef15 / 法宝 0x4f1f07): 背包件数; 状态 5 背包为 0 时再数队员 0..3 (记录 0xc0db78 + i·0x5a4) 法宝格 +0x512 / +0x514
## 等于此号的人数。我们只有 3 个队员槽 (State.SWD4_SLOTS → 档案 1/2/4, 法宝格 = 装备第 4 / 5 格); 第 4 个记录对应谁未确认, 不数
func count_of(id: int) -> int:
	var c := Sw4Bag.total(id)
	if t.st == 5 and c == 0:
		for m in State.SWD4_SLOTS:
			var eq: Array = State.equip.get(m, [])
			if (eq.size() > 3 and int(eq[3]) == id) or (eq.size() > 4 and int(eq[4]) == id):
				c += 1
	return c


func _cnt(V: Dictionary) -> int:
	var i: int = int(V.top) + int(V.cur) - 1
	var a: Array = V.counts
	return int(a[i]) if i >= 0 and i < a.size() else 0


func _limit_msg() -> void:
	t.popup(MSG_FULL, 224, 196, Sw4Ui.nb(MSG_FULL) * 5 + 150, 64)
	Game.play_sound(0x27)


func _done_msg(V: Dictionary) -> void:
	var nm := str((V.rec as Dictionary).get("name", ""))
	if t.st == 5:   # 0x517538「完成 %%C9%s%%C0%%Q」
		var s := "完成 %C9" + nm + "%C0%Q"
		t.popup(s, 224, 196, Sw4Ui.nb(s) * 5 + 115, 64)
	else:           # 0x517018「完成 %%C9%s%%C0 X %d%%Q」
		var s2 := "完成 %C9" + nm + "%C0 X " + str(int(V.qty)) + "%Q"
		t.popup(s2, 224, 196, Sw4Ui.nb(s2) * 5 + 118, 64)


# ---------------- 输入 (0x4fd5d0 等) ----------------

func tick() -> void:
	var V := _vars()
	t.mouse_moved()
	match int(V.sub):
		0:
			_tick_list(V)
		1:
			if t.st == 5:
				_tick_confirm(V)
			else:
				_tick_qty(V)
		2:
			if not t.msg_open():   # 0x48d1d0() == 1
				V.done = true      # [0xee2438] = 1 (绘制里入包)
				V.sub = 0
				t.hint = ""        # 清 0xee12f0
				Game.play_sound(0x1e)


func _exit(V: Dictionary) -> void:
	t.goto_house(t.cur_fac)   # 0x4d5a00
	V.cur = 1
	Game.play_sound(0x1f)


## 开始生产 (Enter / 点「確定生產」/ 点行); 返回 true = 原版直接跳到函数末尾
func _start(V: Dictionary) -> bool:
	if V.rec.is_empty():
		return false
	if t.st == 5:
		if _cnt(V) > 0:
			_limit_msg()
			return true
	elif _cnt(V) >= 99:
		_limit_msg()
		return true
	if check(V.rec, 1, true):
		pay(V.rec, 1)
		V.sub = 1
		V.qty = 1
		V.focus = 0
		if t.st != 5:
			V.making = int(V.rec_id)   # rec+0x5c
		Game.play_sound(0x1e)
	else:
		Game.play_sound(0x27)
	return false


func _tick_list(V: Dictionary) -> void:
	var R: int = CFG[t.st].rows
	var X := LP.x
	var Y := LP.y
	if t.st == 2 and State.test_flag(0x4a) and t.panel_ok:   # 0x4fd658 教学 (只状态 2)
		t.run_event(0x4a)
		State.set_flag(0x4a, false)
		t.cursor_q = 9   # [0xac3ea2] = 9
		Game.play_sound(0x21)
		return
	var n: int = V.n
	var vis := mini(R, n - int(V.top))
	for i in vis:
		if t.in_open(X + 20, Y + 75 + 25 * i, X + 180, Y + 100 + 25 * i) and not t.kb_used:
			if int(V.cur) != i + 1:
				V.cur = i + 1
				Game.play_sound(0x20)
			break
	if t.edge(TianshuSwd4.K_RMB):
		_exit(V)
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC):
		_exit(V)
	if n == 0:
		return
	if t.rep(TianshuSwd4.K_LMB):
		for i in 4:   # 工具栏 0x52b1c0, y ∈ ([0xee13f4] = 0, +30)
			if t.in_open(TianshuSwd4.BTN_X[i], 0, TianshuSwd4.BTN_X[i] + 30, 30):
				if i + 1 == t.tab:
					break
				t.to_toolbar()                 # 0x4ef800
				t.open_tab(i + 1)              # 0x4f08c0
				t.house_sub = 0
				V.cur = 1
				if i == 3:
					t.slide_out()              # 移动器 + [0x52b034]=0 + 音效 0x23
					t.cam_restore()
				else:
					Game.play_sound(0x21)
				return
		if t.in_rect(X + 188, Y + 58, X + 208, Y + 78):   # 上箭头
			_up(V)
			Game.play_sound(0x20)
			return
		if t.in_rect(X + 188, Y + 354, X + 208, Y + 374):  # 下箭头
			_down(V, R)
			Game.play_sound(0x20)
			return
		if t.in_rect(X + 188, Y + 88 + (int(V.top) + 12) * 260 / n, X + 208, Y + 348):   # 滑槽下半 (原版这里用 12)
			if n - int(V.top) > R:
				V.top = int(V.top) + R
				if n - int(V.top) < R:
					V.top = n - R
			Game.play_sound(0x20)
			return
		if t.in_rect(X + 188, Y + 88, X + 208, Y + 88 + int(V.top) * 260 / n):
			if int(V.top) > 0:
				V.top = maxi(int(V.top) - R, 0)
			Game.play_sound(0x20)
			return
		if t.in_open(DP.x + 230, DP.y + 240, DP.x + 322, DP.y + 265):   # 「確定生產」
			if _start(V):
				return
		for i in vis:   # 点行: 失败继续查下一行, 成功跳出 (0x4fdf63 → 0x4fdfad)
			if t.in_open(X + 20, Y + 75 + 25 * i, X + 180, Y + 100 + 25 * i):
				if _start(V):
					return
				if int(V.sub) == 1:
					break
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		if _start(V):
			return
	if t.rep(TianshuSwd4.K_UP):
		_up(V)
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_DOWN):
		_down(V, R)
		Game.play_sound(0x20)
		t.kb_used = true
	if t.rep(TianshuSwd4.K_PGUP):   # 0x9a
		if int(V.top) == 0:
			V.cur = 1
			t.kb_used = true
		if int(V.top) > 0:
			V.top = maxi(int(V.top) - R, 0)
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_PGDN):   # 0x9b
		if n - int(V.top) <= R:
			V.cur = n - int(V.top)
			t.kb_used = true
		if n - int(V.top) > R:
			V.top = int(V.top) + R
			if n - int(V.top) < R:
				V.top = n - R
		Game.play_sound(0x20)
	if t.rep(0x8a):   # F1
		V.f1 = 1 - int(V.f1)
		Game.play_sound(0x21)


func _up(V: Dictionary) -> void:
	V.cur = int(V.cur) - 1
	if int(V.cur) < 1:
		V.top = maxi(int(V.top) - 1, 0)
		V.cur = 1


func _down(V: Dictionary, R: int) -> void:
	var n: int = V.n
	V.cur = int(V.cur) + 1
	if int(V.cur) > R:
		V.top = int(V.top) + 1
		if int(V.top) > n - R:
			V.top = n - R
		V.cur = R
	if int(V.top) + int(V.cur) > n:
		V.cur = n - int(V.top)


func _cancel_qty(V: Dictionary) -> void:
	V.sub = 0
	if int(V.qty) > 0:
		refund(V.rec, int(V.qty))
		V.qty = 0
		V.making = 0
	Game.play_sound(0x1f)


func _plus(V: Dictionary) -> void:
	if check(V.rec, 1, false):
		pay(V.rec, 1)
		V.qty = int(V.qty) + 1
		var have := _cnt(V)
		if have + int(V.qty) > 99:
			V.qty = 99 - have
			refund(V.rec, 1)
		Game.play_sound(0x2c)


func _minus(V: Dictionary) -> void:
	V.qty = int(V.qty) - 1
	if int(V.qty) < 1:
		V.qty = 1
	else:
		refund(V.rec, 1)
	Game.play_sound(0x2c)


func _finish(V: Dictionary) -> void:
	V.sub = 2
	Game.play_sound(0x28)
	_done_msg(V)


## 子状态 1 数量框 (0x4fe2ea..)
func _tick_qty(V: Dictionary) -> void:
	var D: Vector2 = CFG[t.st].dlg
	for i in 2:
		if t.in_open(D.x + 76 + 90 * i, D.y + 170, D.x + 116 + 90 * i, D.y + 207) and not t.kb_used:
			if int(V.focus) != i:
				V.focus = i
				Game.play_sound(0x20)
			break
	for i in 2:
		V.pm[i] = 1 if t.in_open(D.x + 120 + 90 * i, D.y + 127, D.x + 150 + 90 * i, D.y + 152) else 0
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		_cancel_qty(V)
	if t.rep(TianshuSwd4.K_LMB):
		if t.in_rect(D.x + 76, D.y + 170, D.x + 116, D.y + 207):
			if int(V.focus) != 0:
				return
			_finish(V)
		if t.in_rect(D.x + 166, D.y + 170, D.x + 206, D.y + 207):
			if int(V.focus) != 1:
				return
			_cancel_qty(V)
		if t.in_rect(D.x + 210, D.y + 132, D.x + 245, D.y + 162):
			_plus(V)
		if t.in_rect(D.x + 120, D.y + 132, D.x + 155, D.y + 162):
			_minus(V)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		if int(V.focus) == 0:
			_finish(V)
		else:
			_cancel_qty(V)
	if t.rep(TianshuSwd4.K_UP):
		_plus(V)
	if t.rep(TianshuSwd4.K_DOWN):
		_minus(V)
	if t.rep(TianshuSwd4.K_LEFT):
		V.focus = maxi(int(V.focus) - 1, 0)
		t.kb_used = true
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_RIGHT):
		V.focus = mini(int(V.focus) + 1, 1)
		t.kb_used = true
		Game.play_sound(0x20)


## 状态 5 子状态 1 确认框 (0x4f15f9..)
func _tick_confirm(V: Dictionary) -> void:
	var D: Vector2 = CFG[5].dlg
	for i in 2:
		if t.in_open(D.x + 54 + 90 * i, D.y + 57, D.x + 94 + 90 * i, D.y + 94) and not t.kb_used:
			if int(V.focus) != i:
				V.focus = i
				Game.play_sound(0x20)
			break
	if t.edge(TianshuSwd4.K_CTRL) or t.edge(TianshuSwd4.K_RCTRL) or t.edge(TianshuSwd4.K_ESC) or t.edge(TianshuSwd4.K_RMB):
		V.sub = 0
		refund(V.rec, int(V.qty))   # [0xee1414] (恒 1, 不清)
		Game.play_sound(0x1f)
	if t.rep(TianshuSwd4.K_LMB):
		if t.in_rect(D.x + 54, D.y + 57, D.x + 94, D.y + 94):
			if int(V.focus) != 0:
				return
			_finish(V)
		if t.in_rect(D.x + 144, D.y + 57, D.x + 184, D.y + 94):
			if int(V.focus) != 1:
				return
			V.sub = 0
			refund(V.rec, int(V.qty))
			Game.play_sound(0x1f)
	if t.edge(TianshuSwd4.K_ENTER) or t.edge(TianshuSwd4.K_SPACE):
		if int(V.focus) == 0:
			_res_add(_arr(V.rec, "x834", 4), -1)   # 0x4f18ad: 键盘确认再直接扣一次四资源 (原版如此; 法宝配方 x834 全 0)
			_finish(V)
		else:
			V.sub = 0
			refund(V.rec, int(V.qty))
			Game.play_sound(0x1f)
	if t.rep(TianshuSwd4.K_LEFT):   # 循环
		V.focus = int(V.focus) - 1
		if int(V.focus) < 0:
			V.focus = 1
		t.kb_used = true
		Game.play_sound(0x20)
	if t.rep(TianshuSwd4.K_RIGHT):
		V.focus = int(V.focus) + 1
		if int(V.focus) > 1:
			V.focus = 0
		t.kb_used = true
		Game.play_sound(0x20)


# ---------------- 绘制 (0x4feac0 → 0x4fee90 等) ----------------

## 0x41a7b0; bold = 同串在 x 与 x+1 各画一次
static func _t(ci: CanvasItem, s: String, x: float, y: float, fsz: int, col: int, flags: int, bold := false, shadow := 1) -> void:
	TianshuSwd4.text(ci, s, Vector2(x, y), fsz, Sw4Ui.pal(col), flags, 0, Sw4Ui.pal(shadow))
	if bold:
		TianshuSwd4.text(ci, s, Vector2(x + 1, y), fsz, Sw4Ui.pal(col), flags, 0, Sw4Ui.pal(shadow))


static func _argb(c: int) -> Color:
	return Color8((c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff, (c >> 24) & 0xff)


func draw(ci: CanvasItem) -> void:
	var V := _vars()
	var X := LP.x
	var Y := LP.y
	var n: int = V.n
	Sw4Ui.act(ci, TianshuSwd4.UI, 0xb, LP)
	Sw4Ui.act(ci, TianshuSwd4.UI, 0x14, DP)
	Sw4Ui.act(ci, TianshuSwd4.UI, 5, Vector2(X + 188, Y + 58))
	if n != 0:   # 0x428200 滑块 (四状态都按 12)
		if n > 12:
			ci.draw_rect(Rect2(X + 194, Y + 88 + int(V.top) * 260 / n, 11, 3120 / n), _argb(0x969b5f23))
		else:
			ci.draw_rect(Rect2(X + 194, Y + 88, 11, 260), _argb(0x969b5f23))
	var node := Sw4Facility.by_id(t.cur_fac)
	_t(ci, Sw4Facility.type_name(int(node.get("type", 0))), X + 65, Y + 21, 16, 20, 0x10)   # 0x52acf0 + 类型·32
	_t(ci, "生產需求資源", DP.x + 50, DP.y + 23, 16, 20, 0x10)
	_t(ci, "特殊需求資源", DP.x + 50, DP.y + 142, 16, 20, 0x10)
	_t(ci, str(CFG[t.st].title), X + 55, Y + 58, 12, 17, 1, true)
	_t(ci, "----------------------", X + 28, Y + 70, 12, 17, 1)
	Sw4Ui.act(ci, TianshuSwd4.ICONS, 0x2a, Vector2(DP.x + 295, DP.y + 240))
	_t(ci, "確定生產", DP.x + 235, DP.y + 250, 12, 17, 1, true)
	_t(ci, "F1說明切換", DP.x + 260, DP.y + 378, 12, 23, 1, true)
	if n != 0:   # 0x49a9e0 选中条
		ci.draw_rect(Rect2(X + 20, Y + 75 + 25 * (int(V.cur) - 1), 160, 25), _argb(0x78ffffff))
	_draw_rows(ci, V)


func _draw_rows(ci: CanvasItem, V: Dictionary) -> void:
	var X := LP.x
	var Y := LP.y
	var s := 0
	var counts := []
	V.counts = counts
	for id in ids():
		var c := count_of(id)
		if counts.size() <= s:
			counts.resize(s + 1)
		counts[s] = c
		s += 1
		var r := Battle.obj(id)
		if r.is_empty():   # 0x404f60 失败: 跳过 (序号不回退)
			continue
		if s == int(V.top) + int(V.cur):
			V.rec = r
			V.rec_id = id
		var hidden := int(r.get("level", 0)) != 0   # +0xae 隐藏配方
		if t.st == 5:
			if hidden and (not check(r, 1, false) or c != 0):
				s -= 1
				continue
		elif hidden:
			if not check(r, 1, false):
				s -= 1
				if int(V.qty) != 0 and int(V.making) == id:   # 正在做的保留并把光标移到它
					s += 1
					if s != int(V.top) + int(V.cur):
						V.top = maxi(int(V.top) - (int(V.top) + int(V.cur) - s), 0)
						V.cur = s - int(V.top)
				else:
					continue
			elif int(V.qty) != 0 and int(V.making) == id and s != int(V.top) + int(V.cur):
				V.cur = s - int(V.top)
				if int(V.cur) < 1:
					V.top = int(V.top) + int(V.cur) - 1
					V.cur = 1
		if s <= int(V.top) or s > int(V.top) + 12:   # 只画 12 行 (状态 5 也是, 0x4f2065)
			continue
		var ry := Y + 83 + 25 * (s - int(V.top) - 1)
		var nm := str(r.get("name", ""))
		if not hidden:
			var good := check(r, 1, false) and (c == 0 if t.st == 5 else c < 99)
			_t(ci, nm, X + 33, ry, 16, 15 if good else 21, 1, true)
		else:
			_t(ci, nm, X + 33, ry, 16, 29, 0x10, false, 30)
		if t.st != 5:
			_t(ci, "%2d" % c, X + 148, ry, 16, 16, 1, true)
		var sel := s == int(V.top) + int(V.cur)
		if bool(V.done) and sel:   # 0x4ff393: 入包
			Sw4Bag.add(id, int(V.qty), 1)   # 状态 5: [0xee1414]
			V.qty = 0
			V.making = 0
			V.done = false
		if sel:
			_draw_detail(ci, V, r, id)
			if int(V.sub) == 1:
				if t.st == 5:
					_draw_confirm(ci, V)
				else:
					_draw_qty(ci, V)
	V.n = s


func _draw_detail(ci: CanvasItem, V: Dictionary, r: Dictionary, id: int) -> void:
	# 物品 ACT = 编号 动作 0 (0x4f0700): 物品 ACT 未导出, 照物品页按左上角画 ObjData 图标; 3D 帧路径未实现
	var icon := str(r.get("icon", ""))
	if icon != "":
		var tex := UiAct._texture(icon)
		if tex:
			ci.draw_texture(tex, DP + Vector2(210, 18))
	for k in 4:   # 图标 ACT 9926 动作 0x21 / 0x1e / 0x1f / 0x20
		Sw4Ui.act(ci, TianshuSwd4.ICONS, [0x21, 0x1e, 0x1f, 0x20][k], DP + Vector2(30, 43 + 20 * k))
	var c := _arr(r, "x834", 4)
	var rows := [[c[3], res_ok[3]], [c[0], res_ok[0]], [c[1], res_ok[1]], [c[2], res_ok[2]]]   # 金钱 / 金属 / 木材 / 煤炭
	var req := _arr(r, "x837", 4)
	for k in 4:
		_t(ci, "%2d" % int(rows[k][0]), DP.x + 60, DP.y + 53 + 20 * k, 12, 16 if rows[k][1] else 25, 1, true)
		_t(ci, SK_NAMES[k], DP.x + 105, DP.y + 53 + 20 * k, 12, 17, 1, true)
		_t(ci, "%2d" % req[k], DP.x + 140, DP.y + 53 + 20 * k, 12, 16 if sk_ok[k] else 25, 1, true)
	for j in mats.size():
		var mr := Battle.obj(int(mats[j][0]))
		var col := 15 if mat_ok[j] else 25
		_t(ci, "%-12s" % str(mr.get("name", "")), DP.x + 60, DP.y + 178 + 20 * j, 16, col, 1, true)
		_t(ci, "%d" % int(mats[j][1]), DP.x + 135, DP.y + 178 + 20 * j, 16, col, 1, true)
	_para(ci, str(r.get("desc" if int(V.f1) == 0 else "note", "")), DP + Vector2(30, 282), 4, 310, 15)


## 0x4885a0(16px, 串, x, y, 4 行, 宽 310, 色 15), 阴影色 31: 换行规则同 Sw4Ui.para; 16px 的每字节步进 / 行高未确认 (按 9 / 20)
static func _para(ci: CanvasItem, text: String, pos: Vector2, max_lines: int, width: int, col_i: int) -> void:
	var col := Sw4Ui.pal(col_i)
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
		Sw4Ui.tx(ci, ch, pos + Vector2(9 * bytes, 20 * line), 16, col, 4, Sw4Ui.pal(31))
		bytes += b
		i += 1


## 数量框 (状态 2–4): 画在行循环中间, 之后的行会盖在暗幕上 (原版如此)
func _draw_qty(ci: CanvasItem, V: Dictionary) -> void:
	var D: Vector2 = CFG[t.st].dlg
	ci.draw_rect(Rect2(0, 0, 640, 480), _argb(0x50000000))
	Sw4Ui.act(ci, TianshuSwd4.UI, 0x15, D)
	_t(ci, str(CFG[t.st].mat), D.x + 80, D.y + 24, 16, 20, 0x10)
	_t(ci, "生產數量", D.x + 40, D.y + 134, 16, 17, 1, true)
	Sw4Ui.act(ci, TianshuSwd4.ICONS, 0x28 + int(V.pm[0]), D + Vector2(120, 127))   # 减
	Sw4Ui.act(ci, TianshuSwd4.ICONS, 0x26 + int(V.pm[1]), D + Vector2(210, 127))   # 加
	Sw4Ui.act(ci, TianshuSwd4.UI, 7 if int(V.focus) == 0 else 8, D + Vector2(76, 170))
	Sw4Ui.act(ci, TianshuSwd4.UI, 9 if int(V.focus) == 1 else 10, D + Vector2(160, 170))
	for j in mats.size():
		var mid := int(mats[j][0])
		_t(ci, "%-12s %4d" % [str(Battle.obj(mid).get("name", "")), Sw4Bag.total(mid)], D.x + 87, D.y + 60 + 20 * j, 16,
			15 if mat_ok[j] else 25, 1, true)
	_t(ci, "%2d" % int(V.qty), D.x + 170, D.y + 134, 20, 24, 0x10)


## 状态 5 确认框 (0x4f2d59..)
func _draw_confirm(ci: CanvasItem, V: Dictionary) -> void:
	var D: Vector2 = CFG[5].dlg
	ci.draw_rect(Rect2(0, 0, 640, 480), _argb(0x50000000))
	Sw4Ui.act(ci, TianshuSwd4.UI, 6, D)
	_t(ci, "確定生產此法寶嗎?", D.x + 40, D.y + 22, 18, 20, 0x10)   # 0x51755c
	Sw4Ui.act(ci, TianshuSwd4.UI, 7 if int(V.focus) == 0 else 8, D + Vector2(54, 57))
	Sw4Ui.act(ci, TianshuSwd4.UI, 9 if int(V.focus) == 1 else 10, D + Vector2(145, 57))
