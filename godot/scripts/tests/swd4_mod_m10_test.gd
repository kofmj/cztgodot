extends Swd4ModTest
## 黑龙创意工坊 M10 验收 (Makefile test-swd4-mod-m10): --game=swd4 --mod=../mods/swd4-m10-encounter --map=12103 --auto-battle --speed=4
## 1. 墨丘大地图 12001 的遇敌区域加了 mod 战斗 ×20、原版条目不变 (黑龙遇敌 0x408570: 区域战场表 rand(个数) 等概率挑, 重复 = 权重, 同苍之涛)
## 2. 遇敌战 (非剧情战) 打赢, 两只山贼蝙蝠被打倒 → mod 变量 1 = 2  3. mod 怪物不能收化, 原版蝙蝠照旧
## 4. 猎户按变量给 300 钱一次。结果 SWM10 PASS / FAIL

const MOD_ID := "kp.swd4-m10-encounter"
var _result := ""
var _story := true


func _ready() -> void:
	tag = "SWM10"
	_run.call_deferred()


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	await idle()
	var bid: int = Mods.battle_id(MOD_ID, 1)
	var mid: int = Mods.monster_id(MOD_ID, 1)
	var who: int = Mods.actor_id(MOD_ID, 0)
	var orig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Game.extracted_dir.path_join("game/maps.json")))
	var zones: Array = field.maps["12001"].zones
	var ok := zones.size() == (orig["12001"].zones as Array).size() and zones.size() > 0
	for zi in zones.size():
		var bl: Array = zones[zi].battlefields
		var ob: Array = orig["12001"].zones[zi].battlefields
		ok = ok and bl.slice(0, ob.size()) == ob and bl.count(bid) == 20 and bl.size() == ob.size() + 20
	check(ok, "墨丘大地图 %d 个遇敌区域都加了 mod 战斗 ×20, 原版条目不变" % zones.size())
	check(Battle.obj(mid).get("kill_var") == [who, 1], "山贼蝙蝠被打倒时给变量 1 +1 (%s)" % str(Battle.obj(mid).get("kill_var")))
	check(BattleSwd4.capture_mod_blocked(mid) and not BattleSwd4.capture_mod_blocked(114), "收化: 山贼蝙蝠不能收, 原版蝙蝠 114 照旧按 capture_ok")
	var npc: FieldActor = field.actors.get(Mods.actor_id(MOD_ID, 1))
	check(npc != null, "猎户在场")
	if npc == null:
		done()
		return
	var m0: int = State.money
	await talk(npc)
	check(State.money == m0 and State.actor_var(who, 1) == 0 and said("打倒两只再来"), "还没打: 猎户不给钱")
	for m in State.SWD4_SLOTS:
		var md := State.member(int(m))
		State.add_exp(int(m), State.exp_threshold(59, int(m)) - int(md.exp))
		md.hp = md.hp_max
	field.child_entered_tree.connect(func(n: Node):
		if n is Battle:
			var b := n as Battle
			b.finished.connect(func(r: String): _result = r)
			_story = b.story)
	await field._encounter(bid)   # 遇敌战 (同 _check_encounter 选中这场)
	await idle()
	check(_result == "win" and not _story, "遇敌战打赢 (非剧情战: %s)" % str(not _story))
	check(State.actor_var(who, 1) == 2, "打倒两只山贼蝙蝠, 变量 = %d" % State.actor_var(who, 1))
	var m1: int = State.money
	await talk(npc)
	check(State.money == m1 + 300 and State.test_flag(Mods.flag_id(MOD_ID, 1)), "够两只: 给 300 钱 (%d → %d)" % [m1, State.money])
	await talk(npc)
	check(State.money == m1 + 300 and said("赏钱已经给过啦"), "领过以后不再给")
	done()
