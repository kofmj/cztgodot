class_name Sw4MenuQishu
extends RefCounted
## 黑龙主菜单「奇术」页 (规格 scratchpad/mmenu/qishu/spec.md)。页号 [0xcaf8ac] = 3; init 0x4b70e0; 输入 0x4b7400; 绘制 0x4b7e70;
## 退出 0x4b7350; 特殊法术 0x4b8d10; 消耗检查 0x4b8840; 效果 0x4b88a0; 扣消耗 0x4b8bd0; 施放特效 0x4be5f0。
## 子状态 [0xcb0278]: 1 技能列表 / 2 选施法对象 (0 只在退出后出现, 页内用不到)
##
## 技能表 = 队员记录自身的链表 (R + 0x24c), 表首是抬头行 5001–5004 (flags & 2)。State.skills[角色号] 是数组, 这里按编号升序
## 排 (= 0x487c20 冒泡排序) 当作链表顺序。
## 已装备仙术 [0xac0de0 + i·0x250] (i = 0..7, State.sw4_magic, 天书仙術道場子页 0x4eb340 维护): init 0x4b70e0 (0x4b7176..0x4b71a7)
## 各 0x487570(0xc0e11c, 编号, 1, 1) 加到槽 1 记录 (0xc0db78 + 1·0x5a4 = 0xc0e11c, 即 ObjData 2 姬良; 0x4b3215 升级也按槽 1 用它) 的技能表并排序,
## 退出 0x4b7350 (0x4b7386..0x4b73b8) 各 0x487d60(…, 编号, 1) 扣掉。节点有计数 (+8): 本来就会的仙术加 1 再减 1, 不受影响 ——
## 这里不改 State.skills, 只在取表时并进去 (_list)。
## 队员状态位 +0x4e8 bit0 没有单独建模: 按框架约定用 HP ≤ 0 (倒下) 代替。

const ROWS := 9
const MAGIC_MEMBER := 2   # 0xc0e11c = 队员记录槽 1 (ObjData 2)
## 分类掩码 [0x52ac54 + 2t]: 0 恢復 0x40 / 1 其他 0x04 / 2 攻擊 0x80 / 3 輔助 0x20; 图标 ACT 9062 (平常) / 9063 (当前) 动作 = t
const CAT_MASK := [0x40, 0x04, 0x80, 0x20]
## 抬头行的默认名 [0x529c58 + 16k] (按队伍位置 k 取; k = 2 是空串 → 不替换)。原版串是繁体「水鏡 / 姬良」, 技能名用简体记录名, 这里同用简体比较
const HEAD_DEFAULT := ["水镜", "姬良", ""]
const DASHES := "------------------------"   # 0x516bbc (24 个半角 -)
const TUDI := 0x14c3     # 5315 土地神念法
const DRAGON := 0x14c2   # 5314 乘龍念法
## [0x529b38]: 0x489070 检查的旗标号。初值 3818 (0xEEA); 运行时由 0x488e90 / 0x489490 / 0x489d90 / 0x4a5db0 改写 —— 乘龙系统未建模, 用初值

## MAPS.DAT 第 18 段 (段指针 [0x52e6fc] = 池 + 偏移表 +0x48, 0x406aa8), 0x408b50 查表用。
## 记录 = 名字 (Big5) … "%Q", u16 事件号, u16 地图[] … 0xffff; 表尾 0xffff。
## 来源: /Volumes/Users/kingsearch/Desktop/swd/SWD4/MAPS.DAT (u16@8 × 16 = 池起点, 池开头 u32 偏移表, 段 18 = 偏移表[18],
## 同 tools/mapsdat.py MapsDat.seg(18)), 316 字节, 15 条。[名字, 事件号, 地图列表]
const TUDI_TABLE := [
	["無名山丘", 7001, [13001]],
	["潛元洞", 7019, [13010]],
	["博浪沙", 7030, [13002, 13003]],
	["魯班遺跡", 7072, [13011, 13012, 13013, 13014, 13015, 13016, 13017, 13018]],
	["東海濱", 7209, [13020, 13021, 13022, 13023, 13024, 13025]],
	["地裂迷宮", 7251, [13027, 13028]],
	["海底隧道", 7233, [13029, 13030]],
	["水魚國森林", 7239, [13032]],
	["機關山", 7321, [13035, 13036, 13037, 13038, 13039, 13040]],
	["鎬京遺跡", 7388, [13041, 13043, 13044, 13045, 13046]],
	["巴蜀遺跡", 7824, [13050, 13051, 13054, 13055, 13056, 13057, 13058]],
	["泗水迷宮", 7708, [13052, 13053, 13070, 13071, 13072]],
	["雲彩之塔", 7622, [13060, 13061, 13062, 13063, 13064, 13065]],
	["玄冥宮", 7495, [13073, 13074]],
	["壺中世界", 7496, [13077]],
]

var menu: MainMenuSwd4
var state := 1           # [0xcb0278]
var caster := 0          # [0xcb0274] 施法者 (队伍位置)
var target := 0          # [0xcaf8c0] 目标 (队伍位置)
var cat := 0             # [0xcb027c] 分类
var counts: Array = [0, 0, 0]   # [0xcb0280 + 4k] 每人行数 (含抬头)
var sel_id := 0          # [0xcb026c] 上一帧绘制选出的可施放技能 (编号; 0 = 无)
var ctl := Sw4Ui.ListCtl.new()  # 0xcb0298
var lst := Sw4Ui.Mover.new()    # 0xcb0190 列表框
var desc := Sw4Ui.Mover.new()   # 0xcb01d4 说明框
var cost := Sw4Ui.Mover.new()   # 0xcb0218 消耗框
## 分类图标弹跳 0xcaf8e0 (0x4cd450): +4 地面 4.0, +0x24 当前 y, +0x44 速度 (初速 +0x38 = 3.0), +0x48 重力 0.5, +0x5c 已起跳 ([0xcaf93c])
var _by := 4.0
var _bv := 3.0
var _bstarted := false   # [0xcaf93c]
var _rows: Array = []    # 本帧可见行 [{id, rec, k, head, col, text}]


func _init(m: MainMenuSwd4) -> void:
	menu = m
	Battle.load_db()
	# 0x4b70e0
	_bstarted = false
	caster = 0
	target = 0
	cat = 0
	state = 1
	# (0xac0de0 的 8 格 → 槽 1: 无数据, 不加)
	_recount()
	ctl.act = 9042
	ctl.q = 0
	ctl.thumb_w = 13
	ctl.track = 235
	ctl.cur = 0
	ctl.top = 0
	ctl.vis = ROWS
	ctl.row_h = 30
	for mv in [lst, desc, cost]:
		mv.mode = 3
		mv.speed = 4
	lst.setup(-200, 38, 105, 38)
	desc.setup(90, 480, 90, 345)
	cost.setup(640, 48, 425, 48)
	_bounce_reset()


# ---------------- 数据 ----------------

## 队伍第 k 位的技能表 (编号升序 = 0x487c20)
func _list(k: int) -> Array:
	var ids: Array = (State.skills.get(menu.member_of(k), []) as Array).duplicate()
	if menu.member_of(k) == MAGIC_MEMBER:
		for id in Sw4TsDojo.magic():
			if int(id) != 0 and not ids.has(int(id)):
				ids.append(int(id))
	ids.sort()
	return ids


static func _rec(id: int) -> Dictionary:
	return Battle.obj(id)


static func _flags(r: Dictionary) -> int:
	return int(r.get("flags", 0))


static func _b(r: Dictionary, key: String, i: int) -> int:
	var a: Array = r.get(key, [])
	return int(a[i]) if a.size() > i else 0


## 记录 +0xf1 (x7d5 第 4 字节) ∈ {0, 1}: 可在地图上使用
static func _map_usable(r: Dictionary) -> bool:
	var u := _b(r, "x7d5", 3)
	return u == 0 or u == 1


static func _cost_mp(r: Dictionary) -> int:   # +0x56 x7d4[2] 消耗 [灵] (扣 +0x4ec)
	return _b(r, "x7d4", 2)


static func _cost_sp(r: Dictionary) -> int:   # +0x54 x7d4[1] 消耗 [体] (扣 +0x4f0)
	return _b(r, "x7d4", 1)


static func _dead(m: int) -> bool:   # 状态位 +0x4e8 bit0 (按 HP ≤ 0)
	return int(State.member(m).hp) <= 0


## 0x487990(表, 掩码): flags & 掩码, 或 (掩码含 0x80 且 flags & 8)
func _count(k: int, mask: int) -> int:
	var n := 0
	for id in _list(k):
		var f := _flags(_rec(int(id)))
		if f & mask or (mask & 0x80 and f & 8):
			n += 1
	return n


## 0x488140(表, 掩码, 0, n): 第 n 个 flags & 掩码 或 flags & 2 (抬头) 的节点 (不看 +0xfd); 没有返回 0
func _nth(k: int, mask: int, n: int) -> int:
	var i := 0
	for id in _list(k):
		var f := _flags(_rec(int(id)))
		if f & mask or f & 2:
			if i == n:
				return int(id)
			i += 1
	return 0


func _recount() -> void:
	var total := 0
	counts = [0, 0, 0]
	for k in menu.members.size():
		counts[k] = _count(k, CAT_MASK[cat]) + 1
		total += counts[k]
	ctl.total = total


## 0x4b8840(槽, 记录): 记录 +0x56 ≤ +0x4ec 且 +0x54 ≤ +0x4f0
static func can_pay(m: int, r: Dictionary) -> bool:
	var d := State.member(m)
	return _cost_mp(r) <= int(d.mp) and _cost_sp(r) <= int(d.sp)


## 0x4b88a0(槽, 记录): 恢复命 / 灵 / 体、解状态位 0; 需要恢复才算成功
static func effect(m: int, r: Dictionary) -> bool:
	var d := State.member(m)
	var fh := int(r.get("fx_hp", 0))
	var fm := int(r.get("fx_mp", 0))
	var fs := int(r.get("fx_sp", 0))
	var need := false
	if fh > 0:
		need = int(d.hp) != int(d.hp_max)
	if fm > 0 and not need:
		need = int(d.mp) != int(d.mp_max)
	if fs > 0 and not need:
		need = int(d.sp) != int(d.sp_max)
	var dead := _dead(m)
	var cure := (int(r.get("x7d7", 0)) | (int(r.get("x7d8", 0)) << 4)) & 0x10   # 记录 +0xf8 & 0x10
	if cure and dead:
		need = true
		dead = false   # 清 +0x4e8 bit0 (没有单独建模: 命仍为 0 时下面加 fx_hp)
	if not need or dead:
		return false
	d.hp = mini(int(d.hp) + fh, int(d.hp_max))
	d.mp = mini(int(d.mp) + fm, int(d.mp_max))
	d.sp = mini(int(d.sp) + fs, int(d.sp_max))
	return true


## 0x4b8bd0: 施法者 [0xcb0274] 扣消耗 (任一不够就不扣)
func _pay(r: Dictionary) -> bool:
	var d := State.member(menu.member_of(caster))
	if _cost_mp(r) > int(d.mp) or _cost_sp(r) > int(d.sp):
		return false
	d.mp = int(d.mp) - _cost_mp(r)
	d.sp = int(d.sp) - _cost_sp(r)
	return true


## 0x408b50(地图, &事件): 第 18 段里当前地图所在记录的事件号; 找不到 −1 (不含旗标 0x2c 判断)。物品页土地神符 3076 也用
static func tudi_event(map_id: int) -> int:
	for e in TUDI_TABLE:
		if (e[2] as Array).has(map_id):
			return int(e[1])
	return -1


# ---------------- 布局 (0x4b80e0 的取行部分; 绘制和输入共用) ----------------

## 算出可见行, 同时按原版在光标行设施法者 [0xcb0274] 与 [0xcb026c]
func _layout() -> void:
	_rows = []
	sel_id = 0
	var mask: int = CAT_MASK[cat]
	var s := ctl.top
	var r := 0
	for k in menu.members.size():
		if r >= ROWS:
			break
		var m := menu.member_of(k)
		var j := 0
		while r < ROWS:
			var id := _nth(k, mask, j + s)
			if id == 0:
				s = s - int(counts[k]) if s > int(counts[k]) else 0
				break
			var rc := _rec(id)
			var col := 27
			if _map_usable(rc):
				col = 20
				if not can_pay(m, rc):
					col = 21
				if _dead(m):
					col = 21
			var head := _flags(rc) & 2 != 0
			var text := str(rc.get("name", ""))
			if head:
				col = 26
				var dn: String = HEAD_DEFAULT[k] if k < HEAD_DEFAULT.size() else ""
				if dn != "" and text.begins_with(dn):   # 0x49a7c0: 名字开头的默认名换成队员名 (+0x4a0)
					text = str(State.member(m).get("name", "")) + text.substr(dn.length())
				var h := Sw4Ui.nb(text) / 2
				var pad := DASHES.substr(0, maxi(12 - h, 0))
				text = pad + text + pad
			if r == ctl.cur:
				caster = k
				if _map_usable(rc) and not head and can_pay(m, rc):
					sel_id = id
				if _dead(m):
					sel_id = 0
			_rows.append({"id": id, "rec": rc, "k": k, "head": head, "col": col, "text": text})
			j += 1
			r += 1


# ---------------- 输入 0x4b7400 ----------------

func tick() -> void:
	if state == 2:
		_tick_target()
		return
	_layout()   # [0xcb026c] / [0xcb0274] = 上一帧绘制的结果 (状态没变, 重算等价)
	ctl.update(menu, menu.wheel)
	var changed := false
	var confirm := false
	if menu.rep(MainMenuSwd4.K_LEFT):
		Game.play_sound(0x131)
		cat = 3 if cat - 1 < 0 else cat - 1
		changed = true
	if menu.rep(MainMenuSwd4.K_RIGHT):
		Game.play_sound(0x131)
		cat = 0 if cat + 1 >= 4 else cat + 1
		changed = true
	if not menu.kb:
		for t in 4:   # 0x4b765f: x ∈ [120, 146 + 26t), y ∈ [4, 36)
			if menu.in_rect(120, 4, 146 + 26 * t, 36):
				menu.hint = t   # [0xcaf8c4]
				if menu.edge(MainMenuSwd4.K_LMB):
					Game.play_sound(0x131)
					cat = t
					changed = true
				break
		for i in ctl.vis:   # 0x4b7706: x ∈ [120, 390), y ∈ [40, 70 + 30i)
			if menu.in_rect(120, 40, 390, 70 + 30 * i):
				if i >= ctl.total:
					break
				if i != ctl.cur:
					Game.play_sound(0x12e)
				ctl.cur = i
				if menu.edge(MainMenuSwd4.K_LMB):
					confirm = true
				break
	if changed:   # 0x4b77a5
		menu.hint = cat
		_recount()
		ctl.vis = ROWS
		ctl.top = 0
		if ctl.cur >= ctl.total:
			ctl.cur = 0
		_bstarted = false
		ctl.update(menu, 0)
		menu.f1_close()
	if menu.rep(MainMenuSwd4.K_ENTER) or menu.rep(MainMenuSwd4.K_SPACE) or confirm:
		if sel_id != 0:
			target = 0
			state = 2
			_special()
		else:
			Game.play_sound(0x135)
	if (menu.rep(MainMenuSwd4.K_RMB) or menu.rep(MainMenuSwd4.K_CTRL) or menu.rep(MainMenuSwd4.K_ESC)):
		Game.play_sound(0x130)
		_exit()


## 子状态 2 (0x4b7957..0x4b7e5e)
func _tick_target() -> void:
	var n := menu.members.size()
	var confirm := false
	if menu.rep(MainMenuSwd4.K_LEFT):
		Game.play_sound(0x12e)
		target = n - 1 if target - 1 < 0 else target - 1
		menu.kb = true
	if menu.rep(MainMenuSwd4.K_RIGHT):
		Game.play_sound(0x12e)
		target = 0 if target + 1 >= n else target + 1
		menu.kb = true
	if menu.rep(MainMenuSwd4.K_UP):
		Game.play_sound(0x12e)
		target = 0
		menu.kb = true
	if menu.rep(MainMenuSwd4.K_DOWN):
		Game.play_sound(0x12e)
		target = n - 1
		menu.kb = true
	if not menu.kb:
		for k in n:   # 面板热区 x ∈ [px, px + 265), y ∈ [py, py + 148)
			var p: Vector2 = menu.panels[k].ipos()
			if menu.in_rect(p.x, p.y, p.x + 265, p.y + 148):
				if target != k:
					Game.play_sound(0x12e)
				target = k
				if menu.edge(MainMenuSwd4.K_LMB):
					confirm = true
				break
	if menu.edge(MainMenuSwd4.K_ENTER) or menu.edge(MainMenuSwd4.K_SPACE) or confirm:   # 边沿 0x466c20, 不连发
		if sel_id != 0:
			var r := _rec(sel_id)
			if can_pay(menu.member_of(caster), r):
				if not _cast(r):
					return   # 失败提示后本帧结束 (jmp 0x4b7e63)
	if menu.rep(MainMenuSwd4.K_RMB) or menu.rep(MainMenuSwd4.K_CTRL) or menu.rep(MainMenuSwd4.K_ESC):
		Game.play_sound(0x130)
		state = 1
		menu.msg_close()


## 确定施放 (0x4b7bc2..0x4b7df7)。返回 false = 失败 (已提示)
func _cast(r: Dictionary) -> bool:
	var n := menu.members.size()
	if _b(r, "x7d5", 1) == 1:   # +0xfb == 1 对全体: 边检查边生效
		var fail := 0
		for k in n:
			if not effect(menu.member_of(k), r):
				fail += 1
		if fail == n:
			Game.play_sound(0x135)
			menu.msg_close()
			menu.say("目前不需要恢復!!", 320, 240, 0x64)
			return false
		for k in n:
			_fx(k)
		_pay(r)
		return true
	var t_slot := menu.slot_of(target)
	if sel_id in [0x1451, 0x1452, 0x1453] and t_slot != 2:   # 機關修復術 / 鐵石註生術 / 鬼斧神工術 只能对槽 2
		Game.play_sound(0x135)
		menu.msg_close()
		menu.say("無法使用!!", 320, 240, 0x64)
		return false
	var f7 := int(r.get("x7d2_f7", 0))   # +0x103
	if (f7 == 1 or f7 == 2) and t_slot == 2:
		Game.play_sound(0x135)
		menu.msg_close()
		menu.say("無法使用!!", 320, 240, 0x64)
		return false
	if not effect(menu.member_of(target), r):
		Game.play_sound(0x135)
		menu.msg_close()
		menu.say("此角色並不需要恢復!!", 320, 240, 0x64)
		return false
	_fx(t_slot)   # 原版传槽号, 0x4be5f0 当队伍位置用 (取面板移动器) —— 照搬
	_pay(r)
	return true


## 0x4be5f0(k): 特效管理器 0xcaeb18 → 0x4c9ac0(0x3fc, 面板 k.x + 100, 面板 k.y + 70) 启动 + 音效 0x2ca。
## 特效 0x3fc 的资源没有导出 / 没有菜单特效播放器: 只放音效
func _fx(_k: int) -> void:
	Game.play_sound(0x2ca)


## 0x4b8d10: 土地神念法 / 乘龍念法 确定后立即生效 (不选目标)
func _special() -> void:
	if sel_id == TUDI:
		var map_id: int = int(menu.field.map_id) if menu.field else int(State.map_id)
		var ev := tudi_event(map_id)
		if ev < 0 or State.test_flag(0x2c):
			_special_fail()
			return
		_pay(_rec(sel_id))
		var mm := menu
		mm.pending_event = ev   # 0xab8fa0 结构 +0x17e = 事件号 → 0x409d50 (关菜单后执行)
		_exit()                 # 0x4b7350 (之后本对象可能已释放, 只用局部变量)
		mm.close_menu(0)        # 0x4b2210(0x40000000, 0, 0)
		Game.play_sound(0x2dc)
		return
	if sel_id == DRAGON:
		# 0x4b8e8d: 0x489070(0) (当前节点 [0x529b38] 旗标; 成功即置可取消 [0xa35538], 后面失败也不撤销) && !旗标 0x2b && 地图标志 0x80
		var ok := WorldMapSwd4.arm(0) and not State.test_flag(0x2b) \
			and menu.field != null and menu.field.has_method("map_flags") and int(menu.field.map_flags()) & 0x80
		if not ok:
			_special_fail()
			return
		_pay(_rec(sel_id))   # 0x4b8bd0
		var mm := menu
		mm.pending_worldmap = WorldMapSwd4.node_for_map(int(mm.field.map_id))   # 0x4b8f2a..: 不在表里的地图 = 0, 原版什么都不做
		_exit()              # 0x4b7350
		mm.close_menu(0)     # 0x4b2210(0x40000000, 0, 0); 乘龙没有音效
		return


func _special_fail() -> void:
	target = 0
	state = 1
	Game.play_sound(0x135)
	menu.msg_close()
	menu.say("現在無法使用!!", 320, 200, 0x64)


## 0x4b7350: (从槽 1 扣掉 0xac0de0 的 8 格: 无) 状态清零, 回指令页
func _exit() -> void:
	caster = 0
	state = 1
	target = 0
	menu.select_mode = false
	menu.page = 0
	menu.sub = null


func on_leave() -> void:   # 0x4b27e7 点别的指令: 0x4b7350
	menu.select_mode = false


func on_close() -> void:
	menu.select_mode = false


# ---------------- 动画 (原版在绘制里每帧推进; 这里放到逻辑帧) ----------------

func tick_anim() -> void:
	if menu.page != 3:
		return
	if state == 2:
		var boxes := menu.members.size() if _b(_rec(sel_id), "x7d5", 1) == 1 else 1
		for i in boxes:   # 0x48e460 每次调用推进一次呼吸
			Sw4Ui.pulse_step()
		return
	lst.tick()
	desc.tick()
	cost.tick()
	_bounce_step()


func _bounce_reset() -> void:
	_bstarted = false
	_by = 4.0


## 0x4cd450 (+0x64 == 1, +0x68 ≠ 1, +0x60 == 0): 首次复制起点 y = 4、速度 = 初速 3; 每次 y −= v, v −= 0.5;
## y > 地面 4 时 y = 4 并返回 1 → [0xcaf93c] = 0 (下次重新起跳)
func _bounce_step() -> void:
	if not _bstarted:
		_by = 4.0
		_bv = 3.0
		_bstarted = true
	_by -= _bv
	_bv -= 0.5
	if _by > 4.0:
		_by = 4.0
		_bstarted = false


# ---------------- 绘制 0x4b7e70 ----------------

func draw(ci: CanvasItem) -> void:
	menu.select_mode = false
	if state == 1:
		_draw_icons(ci, Vector2(120, 4))
		_draw_list(ci)
	elif state == 2:
		menu.select_mode = true   # [0xcaf95c] = 1: 底图换动作 7, 不画指令栏
		var all := _b(_rec(sel_id), "x7d5", 1) == 1
		for k in menu.members.size():
			MainMenuSwd4.draw_panel(ci, menu.slot_of(k), menu.panels[k].ipos())
		for k in menu.members.size():
			if all or k == target:
				Sw4Ui.select_box(ci, menu.panels[k].ipos() + Vector2(120, 62), 260, 132)   # 0x48e460(9003, 0, px+120, py+62, 260, 132)


## 0x4b8020(120, 4)
func _draw_icons(ci: CanvasItem, o: Vector2) -> void:
	for t in 4:
		if t != cat:
			Sw4Ui.act(ci, 9062, t, o + Vector2(26 * t, 0))
	Sw4Ui.act(ci, 9063, cat, Vector2(o.x + 26 * cat, int(_by)))   # _ftol 截断
	MainMenuSwd4.draw_hint(ci, menu.hint + 20)   # 0x49ac30([0xcaf8c4] + 20, 60, 448)


## 0x4b80e0
func _draw_list(ci: CanvasItem) -> void:
	_layout()
	var L := lst.ipos()
	var C := cost.ipos()
	var D := desc.ipos()
	Sw4Ui.act(ci, 9025, 0, L)
	Sw4Ui.act(ci, 9025, 1, C)
	Sw4Ui.act(ci, 9040, 0, D)
	ctl.sx = L.x + 280
	ctl.sy = L.y
	ctl.home = Vector2(L.x + 140, L.y + 20)
	ctl.row_h = 30
	ctl.draw(ci)
	for r in _rows.size():
		var row: Dictionary = _rows[r]
		var col := Sw4Ui.pal(int(row.col))
		var text: String = row.text
		Sw4Ui.tx(ci, text, Vector2(L.x + 20, L.y + 10 + 30 * r), Sw4Ui.F20, col, 4)
		if r != ctl.cur:
			continue
		Sw4Ui.tx(ci, text, Vector2(L.x + 19, L.y + 9 + 30 * r), Sw4Ui.F20, col, 4)
		var rc: Dictionary = row.rec
		var c20 := Sw4Ui.pal(20)
		Sw4Ui.tx(ci, "   %3d" % _cost_mp(rc), C + Vector2(30, 10), Sw4Ui.F16, c20, 4)   # +0x62 [灵]
		Sw4Ui.act(ci, 9081, 1, C + Vector2(30, 20))
		Sw4Ui.tx(ci, "   %3d" % _cost_sp(rc), C + Vector2(30, 40), Sw4Ui.F16, c20, 4)   # +0x60 [体]
		Sw4Ui.act(ci, 9081, 2, C + Vector2(30, 50))
		Sw4Ui.tx(ci, "   %3d" % int(rc.get("x7d4_3", 0)), C + Vector2(30, 70), Sw4Ui.F16, c20, 4)   # +0x64
		Sw4Ui.act(ci, 9081, 3, C + Vector2(30, 80))
		if not row.head:   # 说明 0x4885a0(20px, 记录 +0xff, dx+15, dy+5, 5 行, 宽 440, 色 26)
			Sw4Ui.para(ci, str(rc.get("note", "")), D + Vector2(15, 5), 5, 440, 26)
		Sw4Ui.glow(ci, Rect2(L.x, L.y + 2 + 30 * ctl.cur, 270, 30))
		menu.f1_draw(ci, str(rc.get("desc", "")))   # 0x4b4170(记录 +0x13f)
	menu.f1_label(ci)   # 0x4b42c0(540, 420)
