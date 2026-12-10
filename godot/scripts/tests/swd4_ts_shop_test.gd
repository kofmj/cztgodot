extends Sw4TsTestBase
## 天书状态 2–5 生产画面 (Sw4TsShop): 清单 / 技能门槛 / 数量框扣退 / 完成入包 / 法宝确认框 / 退出回设施详情


func _enter(st: int, type: int, sk: Array) -> Dictionary:
	var n := Sw4Facility.new_node(type)
	n.sk = sk
	n.placed = 1
	var p: Sw4TsShop = t._page("shop")
	t.st = st
	t.tab = 3
	t.cur_fac = int(n.id)
	p.level = type - [0, 0, 3, 6, 9, 12][st]
	p.enter()
	await ticks(3)
	return n


func _body() -> void:
	tag = "TS4S"
	State.money = 100000
	State.metal = 100
	State.wood = 100
	State.coal = 100
	var p: Sw4TsShop = t._page("shop")
	ok(p != null, "页对象 Sw4TsShop")
	# ---- 状态 2 武器工房 (档 2), 技能 0 → 全部不够 ----
	await _enter(2, 5, [0, 0, 0, 0])
	var V: Dictionary = p.v[2]
	ok(int(V.n) == 11, "武器工房 档 2 可见清单 11 件 (隐藏配方 2 件不显示): %d" % int(V.n))
	await key(TianshuSwd4.K_ENTER)
	ok(int(V.sub) == 0 and t.msg_open(), "技能不足 → 提示框, 不进数量框")
	await shot("shop_s2_fail")
	t.msg_close()
	await ticks(2)
	# 技能够: 軒轅菜刀 (3308) x834 [11,6,12,750] x837 [38,23,15,26]
	Sw4Facility.by_id(t.cur_fac).sk = [99, 99, 99, 99]
	await ticks(2)
	ok(int(V.rec_id) == 3308, "光标 1 = 軒轅菜刀 %d" % int(V.rec_id))
	await shot("shop_s2_list")
	await key(TianshuSwd4.K_ENTER)
	ok(int(V.sub) == 1 and int(V.qty) == 1 and State.money == 100000 - 750 and State.metal == 89, "开始 → 数量 1, 立即扣 1 件资源")
	await key(TianshuSwd4.K_UP)
	await key(TianshuSwd4.K_UP)
	ok(int(V.qty) == 3 and State.money == 100000 - 2250 and State.coal == 64, "上键 ×2 → 3 件, 扣 3 件")
	await shot("shop_s2_qty")
	await key(TianshuSwd4.K_DOWN)
	ok(int(V.qty) == 2 and State.money == 100000 - 1500, "下键 → 2 件, 退 1 件")
	await key(TianshuSwd4.K_ENTER)
	ok(int(V.sub) == 2 and t.msg_open(), "确定 → 完成提示")
	await shot("shop_s2_done")
	t.msg_close()
	await ticks(4)
	ok(Sw4Bag.total(3308) == 2 and int(V.qty) == 0, "提示关后入包 2 件: %d" % Sw4Bag.total(3308))
	# 取消退款
	var m0 := State.money
	await key(TianshuSwd4.K_ENTER)
	await key(TianshuSwd4.K_ESC)
	ok(int(V.sub) == 0 and State.money == m0, "数量框 Esc 取消 → 全退")
	# 隐藏配方: 血飢 (3310, level 1, 材料 3307) 没有材料不显示, 有材料就出现
	var n0 := int(V.n)
	Sw4Bag.add(3307, 1, 1)
	await ticks(2)
	ok(int(V.n) == n0 + 1, "有材料 → 隐藏配方出现 %d → %d" % [n0, int(V.n)])
	# 退出 → 状态 1 分页 3
	await key(TianshuSwd4.K_ESC)
	ok(t.st == 1 and t.tab == 3 and t.house_sub == 1, "Esc → 回设施详情")
	# ---- 状态 3 / 4 截图 ----
	await _enter(3, 8, [99, 99, 99, 99])
	ok(int(p.v[3].n) > 0, "鎧裝工房清单 %d 件" % int(p.v[3].n))
	await shot("shop_s3")
	await key(TianshuSwd4.K_ENTER)
	await shot("shop_s3_qty")
	await key(TianshuSwd4.K_ESC)
	await _enter(4, 10, [99, 99, 99, 99])
	ok(int(p.v[4].n) == 12, "雜貨鋪清单 12 件: %d" % int(p.v[4].n))
	await shot("shop_s4")
	# ---- 状态 5 法宝: 确认框, 已有就不能做 ----
	await _enter(5, 13, [99, 99, 99, 99])
	var W: Dictionary = p.v[5]
	ok(int(W.n) == 4 and int(W.rec_id) == 3209, "魯班園 4 件, 光标 1 = 火眼金睛鏡")
	await key(TianshuSwd4.K_ENTER)
	ok(int(W.sub) == 1, "Enter → 确认框")
	await shot("shop_s5_confirm")
	await key(TianshuSwd4.K_RIGHT)
	ok(int(W.focus) == 1, "→ 焦点 取消")
	await key(TianshuSwd4.K_RIGHT)
	ok(int(W.focus) == 0, "→ 循环回 确定")
	await key(TianshuSwd4.K_ENTER)
	ok(int(W.sub) == 2, "确定 → 完成提示")
	t.msg_close()
	await ticks(4)
	ok(Sw4Bag.total(3209) == 1, "法宝入包 1 件")
	await key(TianshuSwd4.K_ENTER)
	ok(int(W.sub) == 0 and t.msg_open(), "已有 → 個數已達上限")
	await shot("shop_s5_full")
	t.msg_close()
	await key(TianshuSwd4.K_RMB)
	ok(t.st == 1 and t.tab == 3, "右键 → 回设施详情")
