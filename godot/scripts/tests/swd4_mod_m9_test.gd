extends Swd4ModTest
## 黑龙创意工坊 M9 验收 (Makefile test-swd4-mod-m9): --game=swd4 --mod=../mods/swd4-m9-model --map=12103 --auto-battle --speed=4
## 怪物「飞天山贼」= 原版黏怪 148 复制 + 自定义战斗模型 (mon440): 1. 动作表照抄黏怪的 ACT (帧数 / 命中记号 / 音效), 动画换成 mod 指定的,
## 没指定的用待机 0x18 (24) 的动画  2. 战斗里用自定义模型: 待机 24 / 受伤 0x1b (27) / 出手播指定动画, 不循环的拉伸到原版帧数
## 3. 打赢。结果 SWM9 PASS / FAIL

const MOD_ID := "kp.swd4-m9-model"
var _played := {}      # 动作号 → 实际播放的动画名
var _fit := {}         # 动作号 → 拉伸系数
var _result := ""
var _enemy_act := -1
var _hurt_seen := false


func _ready() -> void:
	tag = "SWM9"
	_run.call_deferred()


func _process(dt: float) -> void:
	super(dt)
	for b in field.get_children():
		if not b is Battle:
			continue
		var u: BattleUnit = b.units[6] if b.units.size() > 6 else null
		if u == null or u.actor == null:
			continue
		_enemy_act = u.actor.act
		var ap: AnimationPlayer = u.actor._ap
		if ap and ap.assigned_animation != "":   # 招式开头 anim_pause 时 current_animation 是空的, 看 assigned
			_played[u.actor.pose] = ap.assigned_animation
			_fit[u.actor.pose] = u.actor._fit
		if u.hp < u.hp_max:
			_hurt_seen = true


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	await idle()
	var mid: int = Mods.monster_id(MOD_ID, 1)
	var rec: Dictionary = Battle.obj(mid)
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Game.extracted_dir.path_join("game/actors/act_148.json")))
	check(int(rec.get("act", 0)) == mid and Mods.has_model(mid), "怪物 %d 的战斗模型 = 虚拟 ACT %d" % [mid, int(rec.get("act", 0))])
	var meta: Dictionary = Mods.model_meta(mid)
	var p25: Dictionary = meta.poses.get("25", {})
	check(str(p25.get("clip")) == "mon440_handatk01" and int(p25.ticks) == int(base.poses["25"].ticks) and p25.marks == base.poses["25"].marks
		and p25.sounds == base.poses["25"].sounds and p25.fit, "动作 25: 动画 handatk01, 帧数 %d / 记号 %s / 音效照抄黏怪" % [int(p25.get("ticks", 0)), str(p25.get("marks"))])
	check(meta.poses.size() == base.poses.size() and str(meta.poses["50"].clip) == "mon440_stand01" and not meta.poses["24"].fit,
		"黏怪的 %d 个动作都在, 没指定的用待机 24 的动画, 循环动作不拉伸" % base.poses.size())
	var npc: FieldActor = field.actors.get(Mods.actor_id(MOD_ID, 1))
	check(npc != null and npc.act == Mods.model_id(MOD_ID, 1), "地图上的 NPC 也用自定义模型")
	if npc == null:
		done()
		return
	for m in State.SWD4_SLOTS:
		var md := State.member(int(m))
		State.add_exp(int(m), State.exp_threshold(19, int(m)) - int(md.exp))
		md.hp = md.hp_max
	rec.derived.hp = 5000   # 血厚一点, 保证它出手几次 (出手 / 受伤动作都看得到)
	field.child_entered_tree.connect(func(n: Node):
		if n is Battle:
			(n as Battle).finished.connect(func(r: String): _result = r))
	await talk(npc)
	check(_enemy_act == mid, "战斗里的敌人用自定义模型 (ACT %d)" % _enemy_act)
	check(_played.get(24) == "mon440_stand01", "待机 24 播 stand01 (%s)" % str(_played.get(24)))
	check(_played.get(27) == "mon440_hurt" and _hurt_seen, "受伤 27 播 hurt (%s)" % str(_played.get(27)))
	var atk := [25, 26].filter(func(q): return _played.has(q))
	check(atk.size() > 0 and atk.all(func(q): return _played[q] == str(meta.poses[str(q)].clip) and float(_fit[q]) > 0.0),
		"出手动作 %s 播指定动画, 拉伸 %s" % [str(atk), str(atk.map(func(q): return snappedf(float(_fit[q]), 0.01)))])
	check(_result == "win", "打赢了 (%s)" % _result)
	print("SWM9 动作 → 动画: %s" % str(_played))
	done()
