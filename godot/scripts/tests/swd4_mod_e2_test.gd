extends Swd4ModTest
## 黑龙创意工坊 E2 验收 (Makefile test-swd4-mod-e2): --game=swd4 --mod=../mods/swd4-e2-override --map=12103 --auto-advance=0.05
## 方案覆盖原版 (洛阳城): 1. 老人 2174 的原版事件整段替换 (台词改了、多设一个旗标)  2. 感伤的老人 2158 改用方案的新事件
## 3. 朱佬 2189 挪位置、改名  4. 农夫 2160 删掉  5. 没改的老汉 2159 照旧。结果 SWE2 PASS / FAIL

const MOD_ID := "kp.swd4-e2-override"


func _ready() -> void:
	tag = "SWE2"
	_run.call_deferred()


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	await idle()
	check(Mods.has_override(2174) and not Mods.has_override(2159), "方案改了原版事件 2174, 没改 2159")
	check(not field.actors.has(2160), "农夫 2160 删掉了")
	var zhu: FieldActor = field.actors.get(2189)
	check(zhu != null and absf(zhu.gpos.z - 12400) < 1.0 and field.person_name(2189) == "改过名的朱佬",
		"朱佬挪到 z=%s, 名字「%s」" % [str(zhu.gpos.z if zhu else -1), field.person_name(2189)])
	var old: FieldActor = field.actors.get(2158)
	check(old != null and old.event_id == Mods.event_id(MOD_ID, 1), "感伤的老人的对话事件 = 方案事件 %d" % (old.event_id if old else -1))
	var a: FieldActor = field.actors.get(2174)
	if a:
		await talk(a)
	check(said("（方案改过的台词）听说鲁班遗迹") and State.test_flag(Mods.flag_id(MOD_ID, 1)), "和老人 2174 说话: 改过的台词、旗标都有")
	if old:
		await talk(old)
	check(said("（方案的新事件）") and State.test_flag(Mods.flag_id(MOD_ID, 2)), "和感伤的老人说话: 走方案的新事件")
	var b: FieldActor = field.actors.get(2159)
	if b:
		await talk(b)
	check(said("老伯你在做什么呢") or said("我在思考自己的价值"), "老汉 2159 没改: 原版台词照旧")
	done()
