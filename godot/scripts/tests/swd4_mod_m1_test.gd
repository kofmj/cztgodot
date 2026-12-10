extends Swd4ModTest
## 黑龙创意工坊 M1 验收 (Makefile test-swd4-mod-m1; field 收到 --swd4-mod-test=m1 时挂上):
## --game=swd4 --mod=../mods/swd4-npc-gold --map=12103 --auto-advance=0.05
## 1. mod 的 NPC 出现在洛阳城、人名  2. 对话 → 金钱 +9999、mod 旗标  3. 再对话金钱不变  4. 存读档后旗标仍在
## 5. 适用游戏: 苍之涛的 mod (没写 target) 在黑龙里列出但不加载。结果 SWM1 PASS / FAIL

const MOD_ID := "kp.swd4-npc-gold"


func _ready() -> void:
	tag = "SWM1"
	_run.call_deferred()


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	await idle()
	var aid: int = Mods.actor_id(MOD_ID, 1)
	var flag: int = Mods.flag_id(MOD_ID, 1)
	check(Mods.mods.any(func(m): return m.id == MOD_ID), "mod 已加载 (%s)" % str(Mods.mods.map(func(m): return m.id)))
	var npc: FieldActor = field.actors.get(aid)
	check(npc != null and not npc.hidden, "NPC %d 出现在地图 %d" % [aid, field.map_id])
	if npc == null:
		done()
		return
	check(field.person_name(aid) == "送盘缠的老伯", "人名 = %s" % field.person_name(aid))
	State.set_flag(flag, false)
	var m0: int = State.money
	await talk(npc)
	check(said("小姑娘出门在外不容易"), "老伯的台词出现")
	check(State.money == m0 + 9999, "第一次对话 金钱 %d → %d" % [m0, State.money])
	check(State.test_flag(flag), "mod 旗标 %d 已置位" % flag)
	var m1: int = State.money
	await talk(npc)
	check(State.money == m1 and said("钱已经给过妳啦"), "第二次对话 金钱不变 (%d)" % State.money)
	field.save_game(81)
	State.set_flag(flag, false)
	State.load_slot(81)
	check(State.test_flag(flag), "存档 / 读档后旗标仍在")
	check((State.to_dict().get("mods", []) as Array).any(func(x): return x.id == MOD_ID), "存档记录了启用的 mod")
	# 适用游戏: 苍之涛的 mod 不加载, 黑龙的 mod 在苍之涛里也不加载 (Mods._read_source)
	var cz: Dictionary = Mods._read_source(ProjectSettings.globalize_path("res://").path_join("../mods/cheyun-gold"), true, [])
	check(cz.status == "error" and str(cz.error).contains("苍之涛"), "苍之涛 mod (没写 target) 在黑龙里拒绝: %s" % cz.error)
	check(Mods._sect() == "mods_swd4", "启用列表存在设置节 %s" % Mods._sect())
	done()


