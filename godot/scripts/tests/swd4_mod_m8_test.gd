extends Swd4ModTest
## 黑龙创意工坊 M8 验收 (Makefile test-swd4-mod-m8): --game=swd4 --mod=../mods/swd4-m8-battle --map=12103 --auto-battle --speed=4
## 1. 怪物数值公式 (单位建立 0x4505f0) 移植后对全部原版怪物结果一致  2. mod 怪物 = 原版黏怪 148 复制 + 改名 / 等级 / 系数 / 经验 / 金钱 / 资源 / 掉落,
## AI / 技能 / 普攻 / 抗性照抄  3. mod 战场 = 原版战场 3 复制、敌人换掉  4. 对话开战 → 打赢 → 经验 / 金钱 / 资源 / 掉落按记录结算
## 5. mod 怪物不能收化  6. 打完再对话不再开战。结果 SWM8 PASS / FAIL

const MOD_ID := "kp.swd4-m8-battle"
const HERB := 3001
var _battle: Battle
var _seen_units: Array = []
var _result := ""
var _rewards := {}


func _ready() -> void:
	tag = "SWM8"
	_run.call_deferred()


func _on_child(n: Node) -> void:
	if n is Battle:
		_battle = n
		_battle.finished.connect(func(r: String):
			_result = r
			_rewards = _battle.rewards.duplicate(true))
		await get_tree().create_timer(1.0).timeout
		if is_instance_valid(_battle):
			_seen_units = _battle.units.filter(func(u): return u != null and not u.party and not u.absent).map(func(u):
				return {"id": u.id, "name": u.name, "hp": u.hp_max, "level": u.level, "act": u.actor.act if u.actor else -1})


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	await idle()
	# 1. 数值公式移植核对 (battle.json 的 derived 是 tools/objdata_swd4.unit_stats 按原版算的)
	var bad: Array = []
	var n := 0
	for k in Battle.db.objs:
		var r: Dictionary = Battle.db.objs[k]
		if int(k) < Mods.ITEM_BASE and int(r.get("kind", 0)) == 1 and r.has("derived") and r.has("attr_coef"):
			n += 1
			var dv: Dictionary = ModSwd4._mon_derived(r)
			for key in r.derived:
				if str(dv.get(key)) != str((r.derived[key] as Array).map(func(x): return int(x)) if r.derived[key] is Array else int(r.derived[key])):
					bad.append("%s.%s" % [k, key])
	check(n > 200 and bad.is_empty(), "数值公式对 %d 条原版记录一致 (不一致 %s)" % [n, str(bad.slice(0, 5))])
	var mid: int = Mods.monster_id(MOD_ID, 1)
	var bid: int = Mods.battle_id(MOD_ID, 1)
	var slime: Dictionary = Battle.obj(148)
	var rec: Dictionary = Battle.obj(mid)
	check(str(rec.get("name")) == "山贼黏怪" and int(rec.get("level", 0)) == 8 and int(rec.derived.hp) == 205 and int(rec.derived.atk) == 68 and int(rec.spd) == 16,
		"怪物 %d = 山贼黏怪 8 级 生命 205 攻击 68 (按系数现算)" % mid)
	check(rec.ai == slime.ai and rec.skills == slime.skills and rec.atk_id == slime.atk_id and rec.x7db == slime.x7db and rec.steal_id == slime.steal_id,
		"AI / 技能 / 普攻 / 抗性 / 偷窃照抄原版黏怪 (ai %s)" % str(rec.ai))
	check(int(rec.exp) == 200 and int(rec.money) == 230 and int(rec.drop_rate) == 100 and int(rec.drop_id) == HERB and int(rec.res1) == 2,
		"经验 200 金钱 230 资源 [1,2,3] 掉落 [100%, 草药]")
	var bf: Dictionary = Battle.db.battlefields.get(str(bid), {})
	var b3: Dictionary = Battle.db.battlefields["3"]
	check(bf.get("scene") == b3.scene and bf.get("figtalk") == b3.figtalk and bf.enemies.size() == 2 and int(bf.enemies[0].id) == mid
		and bf.enemies[0].pos == b3.enemies[0].pos and int(bf.enemies[1].id) == 114, "战场 %d = 原版 3 的场景 / 脚本 / 站位, 敌人 山贼黏怪 + 蝙蝠" % bid)
	check(not ModSwd4._mon_is_base(103) and ModSwd4._mon_is_base(148) and not ModSwd4._bat_is_base(262) and ModSwd4._bat_is_base(3), "子类 130 (秦军什长 103) / 剧情战 262 不能当底子")
	field.child_entered_tree.connect(_on_child)
	for m in State.SWD4_SLOTS:   # 练到 60 级: 一下打倒 (黏怪的 AI 生命低时会逃跑, 逃掉的不给经验 / 掉落, 原版如此)
		var md := State.member(int(m))
		State.add_exp(int(m), State.exp_threshold(59, int(m)) - int(md.exp))
		md.hp = md.hp_max
	var herb0: int = Sw4Bag.total(HERB)
	var money0: int = State.money
	var npc: FieldActor = field.actors.get(Mods.actor_id(MOD_ID, 1))
	check(npc != null, "山贼 NPC 在场")
	if npc == null:
		done()
		return
	await talk(npc)
	check(_seen_units.size() == 2 and str(_seen_units[0].name) == "山贼黏怪" and int(_seen_units[0].hp) == 205 and int(_seen_units[0].act) == 148,
		"战斗里的敌人: %s" % str(_seen_units))
	check(_result == "win", "打赢了 (%s)" % _result)
	var bat: Dictionary = Battle.obj(114)
	check(int(_rewards.get("exp", 0)) == 200 + int(bat.exp), "经验 = 200 + 蝙蝠 %d = %d" % [int(bat.exp), int(_rewards.get("exp", 0))])
	check(int(_rewards.get("money", 0)) == 230 + int(bat.money) and State.money - money0 == int(_rewards.get("money", 0)),
		"战后金钱 %d, 背包 +%d" % [int(_rewards.get("money", 0)), State.money - money0])
	check(Sw4Bag.total(HERB) > herb0 and (_rewards.get("items", []) as Array).has(HERB), "掉落草药 (背包 %d → %d)" % [herb0, Sw4Bag.total(HERB)])
	check(State.test_flag(Mods.flag_id(MOD_ID, 1)) and said("好汉饶命"), "战后剧情继续: 旗标置位、台词")
	# 收化: mod 怪物一律失败 (BattleSwd4._capture_run), 原版怪物照旧按 capture_ok
	check(not State.sw4_seen.has(mid), "mod 怪物没有进认识度 / 天书")
	_result = ""
	await talk(npc)
	check(_result == "" and said("不敢了不敢了"), "打完后再对话不再开战")
	done()
