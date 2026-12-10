class_name Bag
extends RefCounted
## 苍之涛 (SWDMD_GB.EXE) 背包 0xbceca0: 单链表 (表头 +0x28c, 节点 0x290 字节: +0 编号, +6 普通数量, +8 新得到的数量,
## +0xc 起 ObjDATA 记录 (0x4037b2), 子类 +0xa4)。黑龙同一套见 Sw4Bag。
## 我们的表示: State.items[编号] = 总数 (+6 + +8, 其他代码照旧用), State.item_new[编号] = 新得到的数量 (+8),
## State.item_order = 链表顺序 (表头在前)。
##
## 加 0x461f55(表, 号, n, 类型): 已有 → 类型 1 加到 +8 (> 99 时 +8 = 99 且 +6 清 0) / 类型 2 加到 +6 (> 99 时 +6 = 99 且 +8 清 0);
##   没有 → 新节点插到表头 (类型 1 → +8 = n, 类型 2 → +6 = n)。
##   放进主背包的 38 处调用逐个查过: 全是类型 1 (新品) —— 开局道具 0x404841、事件 give_item、战斗掉落 0x45aa94 / 0x45ab01 / 0x45ab4e /
##   0x45aba4、商店买 0x45d93b、0x461543、天书生产 / 收获 0x49a0fc / 0x4a979f / 0x4b0503 / 0x4ba6e8 / 0x4bcb77、0x4bde65、
##   卸下装备 (先进装备页的工作表 0xc70600, 0x482503 类型 1, 再 0x4825b5 接回主背包);
##   类型 2 只有读档 0x475632 (普通数量; 新得到的数量 0x47564e 用类型 1) 和装备页工作表 0x48552e。其余调用是别的表
##   (队员记录 0xbcda90 + 0x5fc·k、0xbce08c、0xbce688 等), 不是背包。
## 扣 0x46245a(表, 号, n): [0x9f253c] == 0 先扣 +6 再扣 +8 (编号 0x1ce9..0x1d09 扣到 +8 时 +8 直接清 0), == 1 反过来
##   (物品页在「新品」页签使用 / 丢弃时置 1: 0x489b1a / 0x489be6); 两个都 0 → 删节点;
##   否则 [0x4e4150] == 1 (默认) 时把节点移到表头 —— 只有商店卖出 0x45da6f 临时置 0。扣完 [0x9f253c] 复 0
## 排序 0x4623ca: 按编号升序 (冒泡)。读档后 0x47565c、进装备清单 0x480773 / 离开装备页 0x4802d4 (0x4825b5)、整理 0x489b97 时排
## 整理 0x489b97: 0x462435 把 +8 并进 +6, 再排序

const NEW_CAT := 0xea60


static func order() -> Array:
	# 旧存档 (没有顺序表) 或别处直接改了 State.items: 补齐 / 去掉, 不改已有顺序
	var o: Array = State.item_order
	for id in State.items:
		if not o.has(int(id)):
			o.append(int(id))
	for i in range(o.size() - 1, -1, -1):
		if not State.items.has(int(o[i])):
			o.remove_at(i)
	return o


static func total(id: int) -> int:
	return int(State.items.get(id, 0))


static func new_n(id: int) -> int:
	return mini(int(State.item_new.get(id, 0)), total(id))


static func normal(id: int) -> int:
	return total(id) - new_n(id)


static func _put(id: int, nrm: int, nw: int) -> void:
	if nrm <= 0 and nw <= 0:
		State.items.erase(id)
		State.item_new.erase(id)
		State.item_order.erase(id)
		return
	State.items[id] = maxi(nrm, 0) + maxi(nw, 0)
	if nw > 0:
		State.item_new[id] = nw
	else:
		State.item_new.erase(id)


## 0x461f55
static func add(id: int, n: int, kind := 1) -> void:
	var o := order()
	if o.has(id):
		var nrm := normal(id)
		var nw := new_n(id)
		if kind == 1:
			nw += n
			if nw > 99:
				nw = 99
				nrm = 0
		else:
			nrm += n
			if nrm > 99:
				nrm = 99
				nw = 0
		_put(id, nrm, nw)
		return
	o.push_front(id)
	if kind == 1:
		_put(id, 0, n)
	else:
		_put(id, n, 0)


## 0x46245a (new_first = [0x9f253c], move_front = [0x4e4150])
static func take(id: int, n: int, new_first := false, move_front := true) -> void:
	var o := order()
	if not o.has(id):
		return
	var nrm := normal(id)
	var nw := new_n(id)
	if new_first:
		# 0x4624f9: 先扣 +8, 剩下的扣 +6
		var d := mini(n, nw)
		nw -= d
		if n - d > 0:
			nrm = maxi(nrm - (n - d), 0)
	else:
		# 0x462499: 先扣 +6, 剩下的扣 +8; 编号 0x1ce9..0x1d09 扣到 +8 时 +8 清 0 (0x4624e9)
		var d2 := mini(n, nrm)
		nrm -= d2
		var k := n - d2
		if k > 0 and nw > 0:
			if k >= nw or (id >= 0x1ce9 and id <= 0x1d09):
				nw = 0
			else:
				nw -= k
	_put(id, nrm, nw)
	if (nrm > 0 or nw > 0) and move_front:
		o.erase(id)
		o.push_front(id)


## 0x4623ca: 按编号升序
static func sort() -> void:
	order().sort()


## 0x489b97 整理: 0x462435 新得到的并进普通数量 + 0x4623ca 排序
static func tidy() -> void:
	State.item_new.clear()
	sort()


## 物品页清单 (0x462134(表, 类, −1) 数, 0x4625ad 取第 n 个): 0xea60 → 新得到的 > 0; 否则子类 == 类 且普通数量 > 0
static func list(subs: Array, new_page := false) -> Array:
	var out: Array = []
	for id in order():
		if new_page:
			if new_n(id) > 0:
				out.append(id)
		elif normal(id) > 0 and int(Battle.obj(id).get("sub", 0)) in subs:
			out.append(id)
	return out


## 物品页显示的数量 (0x48894f): 新品页印 +8, 其余页印 +6
static func shown(id: int, new_page: bool) -> int:
	return new_n(id) if new_page else normal(id)
