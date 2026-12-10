extends Swd4ModTest
## 黑龙创意工坊 M6 验收 (Makefile test-swd4-mod-m6): --game=swd4 --mod=../mods/swd4-m6-items --map=12103 --auto-advance=0.05
## 1. 物品记录复制草药 3001 / 地脉血泉 3011 (分类 / 图标 / 使用演出 / 单人群体照抄), 只改名字 / 价格 / 恢复量
## 2. 和洪掌柜对话拿到 2 + 1 个  3. 地图菜单使用 (Sw4MenuItem.effect 0x4bdd80) 恢复 250 并扣 1
## 4. 伙计的 open_shop 卖 mod 物品, 买成 (ShopSwd4)  5. 存读档 (槽 82)  6. 没启用的 mod 物品 = 失效物品 (剧情类 205, 不能用)
## 7. 不能复制的底子 / 不能改的字段整个 mod 拒绝。结果 SWM6 PASS / FAIL

const MOD_ID := "kp.swd4-m6-items"


func _ready() -> void:
	tag = "SWM6"
	_run.call_deferred()


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	await idle()
	var i1: int = Mods.item_id(MOD_ID, 1)
	var i2: int = Mods.item_id(MOD_ID, 2)
	var r := Battle.obj(i1)
	var base := Battle.obj(3001)
	check(str(r.get("name")) == "熊胆续命丹" and str(r.get("name_tc")) == "熊胆续命丹" and int(r.get("price")) == 120,
		"物品 %d = %s 价格 %s" % [i1, r.get("name"), r.get("price")])
	check(int(r.sub) == int(base.sub) and int(r.atk_id) == int(base.atk_id) and str(r.icon) == str(base.icon) and r.x7d5 == base.x7d5
		and int(r.flags) == int(base.flags), "分类 / 图标 / 使用演出 / 单人照抄草药 (sub %s atk %s)" % [r.get("sub"), r.get("atk_id")])
	check(int(r.fx_hp) == 250 and int(Battle.obj(i2).get("fx_sp", 0)) == 150 and int(Battle.obj(i2).get("fx_mp", 0)) == 30,
		"恢复量 熊胆 fx_hp %s / 清心露 fx_sp %s fx_mp %s" % [r.get("fx_hp"), Battle.obj(i2).get("fx_sp"), Battle.obj(i2).get("fx_mp")])
	check(int(Battle.obj(3001).fx_hp) == 100, "原版草药没被改 (fx_hp %s)" % Battle.obj(3001).fx_hp)
	check(field.dialog.item_name(i1) == "熊胆续命丹", "对白物品名 = %s" % field.dialog.item_name(i1))
	# 对话拿物品
	var npc: FieldActor = field.actors.get(Mods.actor_id(MOD_ID, 1))
	check(npc != null, "洪掌柜在洛阳城")
	if npc == null:
		done()
		return
	State.give_item(i1, -State.item_count(i1))
	State.give_item(i2, -State.item_count(i2))
	await talk(npc)
	check(State.item_count(i1) == 2 and State.item_count(i2) == 1 and said("熊胆续命丹"), "对话后 熊胆 %d 个 / 清心露 %d 个" % [State.item_count(i1), State.item_count(i2)])
	check(Sw4Bag.list(201).has(i1) or Sw4Bag.list(Sw4Bag.NEW_CAT).has(i1), "背包「新品」/ 一般物品页签里有它")
	# 地图菜单使用 (0x4bdd80)
	var m: int = State.SWD4_SLOTS[0]
	var d := State.member(m)
	check(Sw4MenuItem.can_use(r), "菜单判定可用 (0x4bd8b8)")
	var hp_max0 := int(d.hp_max)
	d.hp_max = maxi(hp_max0, 1000)   # 上限放大, 看清恢复的是 250 (测完还原)
	d.hp = 1
	var ok := Sw4MenuItem.effect(m, r, i1)
	if ok:
		Sw4Bag.take(i1, 1, false, true)   # 同 Sw4MenuItem._consume
	check(ok and int(d.hp) == 251, "使用后命 1 → %d (+250)" % d.hp)
	d.hp_max = hp_max0
	d.hp = hp_max0
	check(State.item_count(i1) == 1, "用掉 1 个, 剩 %d" % State.item_count(i1))
	# 商店: 伙计事件的 open_shop 商品表里是 mod 物品的实际编号
	var code: Array = Mods.event_code(Mods.event_id(MOD_ID, 2))
	var goods: Array = []
	for ins in code:
		if str(ins[1]) == "open_shop":
			goods = (ins[2] as Array).map(func(x): return int(x))
	check(goods.has(i1) and goods.has(i2) and goods.has(3001), "open_shop 商品 %s" % str(goods))
	var sh := ShopSwd4.new()
	sh.goods = goods.map(func(x): return int(x))
	sh.selling = false
	add_child(sh)
	await get_tree().process_frame
	check(sh._list() == [i1, i2, 3001, 3011], "商店一般物品页签 %s" % str(sh._list()))
	State.money = 1000
	var n0 := State.item_count(i2)
	sh._cart = {1: 2}   # 清心露 ×2
	sh._btn = 0
	sh._confirm()
	check(State.money == 1000 - 180 and State.item_count(i2) == n0 + 2, "买清心露 ×2: 钱 %d, 有 %d 个" % [State.money, State.item_count(i2)])
	sh.queue_free()
	# 存档 / 读档
	field.save_game(82)
	State.give_item(i1, -State.item_count(i1))
	State.load_slot(82)
	check(State.item_count(i1) == 1 and State.item_count(i2) == n0 + 2, "读档后 熊胆 %d / 清心露 %d" % [State.item_count(i1), State.item_count(i2)])
	# 没启用的 mod 物品
	var gone := Battle.obj(Mods.ITEM_BASE + 9999 * 256 + 7)
	check(str(gone.get("name")) == "失效物品" and int(gone.get("sub")) == 205 and not Sw4MenuItem.can_use(gone), "未启用 mod 的物品 = %s (sub %s, 不能用)" % [gone.get("name"), gone.get("sub")])
	# 校验: 不能复制的底子 / 不能改的字段
	for bad in [{"1": {"base": 3301, "name": "x"}}, {"1": {"base": 3074, "name": "x"}}, {"1": {"base": 3001, "atk_id": 5}}, {"1": {"base": 3001, "fx_hp": 20000}}]:
		var mm := {"id": "zz.bad", "status": "pending", "error": ""}
		var out := {"items": {}}
		var f := {"items.json": JSON.stringify(bad).to_utf8_buffer()}
		check(not ModSwd4._items(Mods, mm, f, out) and mm.status == "error", "拒绝 %s: %s" % [JSON.stringify(bad), mm.error])
	done()
