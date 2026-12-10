extends Swd4ModTest
## 黑龙创意工坊 M7 验收 (Makefile test-swd4-mod-m7): --game=swd4 --mod=../mods/swd4-m7-quest --map=12103 --auto-advance=0.05
## 任务 (記載「事」页, 原版旗标 7001+i / 7257+i 那套): 1. 接任务 → 未完成任務有它  2. 草药不够不收  3. 凑够交任务收 3 株 +500 钱
## 4. 已完成任務有它、未完成里没有  5. 再对话不变  6. 存读档后仍是完成。结果 SWM7 PASS / FAIL

const MOD_ID := "kp.swd4-m7-quest"
const TITLE := "◇替药铺掌柜收集三株草药"


func _ready() -> void:
	tag = "SWM7"
	_run.call_deferred()


## 记載页「事」三个子页的文字 (同 Sw4MenuJizai 的数据: ev_ids + mission)
func _pages() -> Array:
	var j := Sw4MenuJizai.new(null)
	var out: Array = []
	for k in 2:
		out.append((j.ev_ids[k] as Array).map(func(id): return Sw4MenuJizai.mission(int(id))))
	return out


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	await idle()
	var fa: int = Mods.flag_id(MOD_ID, 901)
	var fd: int = Mods.flag_id(MOD_ID, 951)
	check(Mods.quests.size() == 1 and str(Mods.quests[0].text) == TITLE and not Mods.quests[0].main, "mod 任务已加载: %s" % str(Mods.quests.map(func(q): return q.text)))
	var p0 := _pages()
	check(not p0[0].has(TITLE) and not p0[1].has(TITLE), "没接时記載页没有它")
	var npc: FieldActor = field.actors.get(Mods.actor_id(MOD_ID, 1))
	check(npc != null, "药铺掌柜在场")
	if npc == null:
		done()
		return
	State.give_item(3001, -State.item_count(3001))
	await talk(npc)
	var p1 := _pages()
	check(State.test_flag(fa) and not State.test_flag(fd) and p1[0].has(TITLE) and not p1[1].has(TITLE), "接任务: 未完成任務有它 %s" % str(p1[0]))
	check(p1[0].size() >= 1 and p1[0][-1] == TITLE, "mod 任务排在原版后面")
	State.give_item(3001, 2)
	var m0: int = State.money
	await talk(npc)
	check(said("草药还不够三株") and State.item_count(3001) == 2 and not State.test_flag(fd), "草药 2 株: 不收")
	State.give_item(3001, 2)
	await talk(npc)
	var p2 := _pages()
	check(State.test_flag(fd) and State.item_count(3001) == 1 and State.money == m0 + 500, "交任务: 收 3 株、+500 钱 (剩 %d, 钱 %d → %d)" % [State.item_count(3001), m0, State.money])
	check(p2[1].has(TITLE) and not p2[0].has(TITLE), "已完成任務有它、未完成里没有")
	var m1: int = State.money
	await talk(npc)
	check(State.money == m1 and said("多谢姑娘相助"), "再对话不变")
	field.save_game(83)
	State.set_flag(fd, false)
	State.load_slot(83)
	check(_pages()[1].has(TITLE), "存读档后仍在已完成任務")
	done()
