class_name Sw4Bag
extends RefCounted
## 黑龙 (SWD4.exe) 背包: 链表 (哨兵 0xc0f220, next +0x24c, 节点 0x250 字节: +0 编号, +6 普通数量, +8 新品数量, +0xc 起 ObjData 记录)。
## 我们的表示: State.items[编号] = 总数 (+6 + +8, 其他代码照旧用), State.sw4_new[编号] = 新品数 (+8), State.sw4_order = 链表顺序。
## 加 0x487570(表, 号, n, 类型): 已有 → 类型 1 加到 +8 (>99 时 +8 = 99 且 +6 清 0) / 类型 2 加到 +6 (>99 时 +6 = 99 且 +8 清 0);
##   没有 → 新节点插到表头。游戏里得物几乎都是类型 1 (新品), 要「整理」才并入普通数量。
## 扣 0x487d60(表, 号, n): [0xa35264] == 0 先扣 +6 再扣 +8, == 1 反过来 (扣完清 0); 两个都 0 → 删节点;
##   否则 [0x529b34] == 1 (默认) 时把节点移到表头 (最近用过的排最前; 丢弃时为 0 不移)

const NEW_CAT := 0xea60


static func order() -> Array:
	# 旧数据 (没有顺序表) 或别处直接改了 State.items: 补齐 / 去掉, 不改已有顺序
	var o: Array = State.sw4_order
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
	return mini(int(State.sw4_new.get(id, 0)), total(id))


static func normal(id: int) -> int:
	return total(id) - new_n(id)


static func _put(id: int, nrm: int, nw: int) -> void:
	if nrm <= 0 and nw <= 0:
		State.items.erase(id)
		State.sw4_new.erase(id)
		State.sw4_order.erase(id)
		return
	State.items[id] = maxi(nrm, 0) + maxi(nw, 0)
	if nw > 0:
		State.sw4_new[id] = nw
	else:
		State.sw4_new.erase(id)


## 0x487570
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
	Sw4Fame.reg_item(id)   # 0x4876dd: 新建节点时登记道具图鉴 (类 2; 3001..4999, 要有 ObjData)
	if kind == 1:
		_put(id, 0, n)
	else:
		_put(id, n, 0)


## 0x487d60 (new_first = [0xa35264], move_front = [0x529b34])
static func take(id: int, n: int, new_first := false, move_front := true) -> void:
	var o := order()
	if not o.has(id):
		return
	var nrm := normal(id)
	var nw := new_n(id)
	var k := n
	if new_first:
		var d := mini(k, nw)
		nw -= d
		k -= d
		nrm -= k
	else:
		var d2 := mini(k, nrm)
		nrm -= d2
		k -= d2
		nw -= k
	nrm = maxi(nrm, 0)
	nw = maxi(nw, 0)
	_put(id, nrm, nw)
	if (nrm > 0 or nw > 0) and move_front:
		o.erase(id)
		o.push_front(id)


## 0x487c20: 按编号升序 (冒泡, 稳定)
static func sort() -> void:
	order().sort()


## 0x4bed00 整理: 新品并入普通数量 (0x487d00) + 排序
static func tidy() -> void:
	State.sw4_new.clear()
	sort()


## 0x487860(表, 类): 0 → 全部; 0xea60 → 新品 > 0; 否则 sub == 类 且普通 > 0
static func count(cat: int) -> int:
	return list(cat).size()


## 类别清单 (0x488240 第 n 个: 0xea60 数新品 > 0; 否则 (sub == 类 或 flags & 2) 且普通 > 0 —— flags & 2 现有物品没有)
static func list(cat: int) -> Array:
	var out: Array = []
	for id in order():
		if cat == 0:
			out.append(id)
		elif cat == NEW_CAT:
			if new_n(id) > 0:
				out.append(id)
		elif normal(id) > 0 and int(rec(id).get("sub", 0)) == cat:
			out.append(id)
	return out


static func rec(id: int) -> Dictionary:
	Battle.load_db()
	return Battle.obj(id)
