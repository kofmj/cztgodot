class_name ModSwd4
## 黑龙 (SWD4.exe) 的创意工坊数据解析 (Mods._load_mod 在黑龙里调用)。
## 通用部分 (mod.json、maps/ 的 npcs / npc_edits / encounters、events.json、overrides.json、models.json、tweaks.json、.pod)
## 两部游戏共用 Mods 的代码; 这里只管跟原版数据格式绑定的文件 —— 黑龙的 ObjData 是新格式 (键 0x26B1–0x26B8 / 0x07D1–0x0898,
## 见 battle.json objs), 不拿苍之涛的字段硬套:
##   items.json / monsters.json / battles.json / skills.json / characters.json / newgame.json / quests.json
## 七种文件都已按黑龙接好 (2026-12-01, 验收 make test-swd4-mod-*); 以后再加的文件没接好之前用 _todo 拒绝整个 mod (不静默忽略)。
## 不适用黑龙的: voice/ 配音 (按苍之涛剧本做的); characters.json 的 map_act (主角 ACT 牵涉手持武器 / 表情 / 载具, 未逆向完)。
## 编号 (@item / @monster / @battle / @skill ...) 和苍之涛同一套 (Mods.item_id 等), 都在黑龙原版编号范围之外:
##   黑龙原版最大 角色 11518、事件 324360、旗标 8108、ObjData 记录 < 1 万、战场 < 300

## 解析黑龙专用文件 → {items, monsters, bestiary, battles, skills, sedits, chars, newgame, quests}; 有错 → mm._reject 并返回 null
## new_models: 本 mod 已解析的自定义模型 (怪物战斗模型要用)
static func parse(mm: Node, m: Dictionary, files: Dictionary, new_models: Dictionary) -> Variant:
	var out := {"items": {}, "monsters": {}, "bestiary": [], "battles": {}, "skills": {}, "sedits": {}, "chars": {}, "newgame": {}, "quests": []}
	if not _items(mm, m, files, out):
		return null
	if not _quests(mm, m, files, out):
		return null
	if not _monsters(mm, m, files, out, new_models):
		return null
	if not _battles(mm, m, files, out):
		return null
	if not _skills(mm, m, files, out):
		return null
	if not _chars(mm, m, files, out):
		return null
	if not _newgame(mm, m, files, out):
		return null
	return out


static func _todo(mm: Node, m: Dictionary, files: Dictionary, path: String) -> bool:
	if files.has(path):
		mm._reject(m, "黑龙还不支持 %s" % path)
		return false
	return true


# ---------------- 物品 (items.json) ----------------
## mod items.json {"1": {"base": 原版物品号, "name", "desc", "note", "price", "fx_hp", "fx_mp", "fx_sp"}} (name_tc / desc_tc / note_tc 可选)
## = 复制一条黑龙原版物品记录 (分类、图标、使用演出 atk_id、单人 / 群体 x7d5、可用场合、复活 x7d8 照抄), 只改上面这些。
## 能当底子的 (_item_base_ok): 一般物品 sub 201 里 flags & 0x40 (恢复类: 地图菜单 0x4bdd80 / 战斗数值效果 0x4598bb 都只按记录字段算)
##   或 flags & 0x10 (永久加成, 同 0x4bdd80 的另一支), 且不是按编号写死逻辑的 (Sw4MenuItem: 神秘果 3071 / 雪肌冰鲍 3074 /
##   符纸鹤 3075 / 土地神符 3076 / 诱妖小娃 3058, 指向傀儡 4155); 以及剧情物品 sub 205 里没有 atk_id 的 (有 atk_id 的是菜单启动事件 0x4bc91c)。
##   武器 / 护具 / 饰品 / 法宝 (202–204, 206) 不开放: 手持模型、装备加成、法宝成长都另有按编号 / 记录的逻辑, 没逐项核对 (未确认)。
## fx_hp / fx_mp / fx_sp: 恢复量, 只收 0–9999 定值 —— 地图菜单 0x4bdd80 直接加 (不认百分比), 战斗 0x4598bb 才有 > 10000 = 百分比一档,
##   两边对 ≤ 10000 的解释一致 (Sw4MenuItem.effect / FormulaSwd4.fx_value); 原版最大 9999 (轮回盘 3035 等「全满」)。剧情物品不能改恢复量。
## price: 买价 (键 0x7d1 → rec+0x24, 卖价 = price >> 1, ShopSwd4.price); 原版按 u16 用 (法宝成长计数 & 0xffff), 限 0–65535。
## 编号 "@item:N" → Mods.item_id; 商店: 事件 open_shop [物品...] 里写 "@item:N" 就能卖 (ShopSwd4 按 Battle.obj 取记录)。
## 道具图鉴 (Sw4Fame.reg_item) 只登记 3001..4999, mod 物品不登记 (同原版对编号区间外的处理)。
const ITEM_SPECIAL := [3058, 3071, 3074, 3075, 3076, 4155]
const ITEM_TEXT_KEYS := ["name", "name_tc", "desc", "desc_tc", "note", "note_tc"]
const ITEM_FX_KEYS := ["fx_hp", "fx_mp", "fx_sp"]


static func _items(mm: Node, m: Dictionary, files: Dictionary, out: Dictionary) -> bool:
	if not files.has("items.json"):
		return true
	var itm: Variant = mm._json(files, "items.json")
	if not itm is Dictionary:
		mm._reject(m, "items.json 要写成对象")
		return false
	Battle.load_db()
	var mod_id: String = m.id
	for k in itm:
		var e: Variant = itm[k]
		if int(k) < 1 or int(k) >= 256 or not e is Dictionary:
			mm._reject(m, "物品编号要在 1–255 之间")
			return false
		var bid := int(e.get("base", 0))
		var base: Dictionary = Battle.db.objs.get(str(bid), {})
		if not _item_base_ok(bid, base):
			mm._reject(m, "物品 %s 的 base %d 不能复制 (只能复制恢复 / 永久加成类一般物品或剧情物品)" % [k, bid])
			return false
		var rec: Dictionary = base.duplicate(true)
		for key in e:
			if key == "base":
				continue
			var v: Variant = e[key]
			if key in ITEM_TEXT_KEYS:
				rec[key] = str(v)
			elif key == "price":
				rec[key] = clampi(int(v), 0, 65535)
			elif key in ITEM_FX_KEYS and int(base.get("sub", 0)) == 201:
				if not (v is int or v is float) or int(v) < 0 or int(v) > 9999:
					mm._reject(m, "物品 %s 的 %s 要是 0–9999" % [k, key])
					return false
				rec[key] = int(v)
			else:
				mm._reject(m, "物品 %s 不能改字段 %s" % [k, key])
				return false
		if e.has("name") and not e.has("name_tc"):
			rec["name_tc"] = rec.name   # 繁体名也换掉 (不然有地方显示原版名)
		if e.has("desc") and not e.has("desc_tc"):
			rec["desc_tc"] = rec.desc
		if e.has("note") and not e.has("note_tc"):
			rec["note_tc"] = rec.note
		rec["mod"] = mod_id
		rec["base"] = bid
		out.items[mm.item_id(mod_id, int(k))] = rec
	return true


static func _item_base_ok(id: int, r: Dictionary) -> bool:
	if r.is_empty() or int(r.get("kind", 0)) != 2 or id in ITEM_SPECIAL:
		return false
	var sub := int(r.get("sub", 0))
	if sub == 201:
		return (int(r.get("flags", 0)) & 0x50) != 0
	return sub == 205 and int(r.get("atk_id", 0)) == 0


# ---------------- 任务 (quests.json) ----------------
## 黑龙原版任务 (記載「事」页, Sw4MenuJizai init 0x4b9020): 第 i 条 = 旗标 7001+i 接受 / 7257+i 完成 (i < 256),
## 文字 Mission.gll 第 7001+i 条 (◆ 主线 / ◇ 支线 写在文字开头); 「未完成任務」= 接受且未完成, 「已完成任務」= 完成。
## 「歷史相關」(旗标 7513+i) 不开放给 mod。mod quests.json 同苍之涛格式 {"1": {"text", "accept": "@flag:N", "done": "@flag:M"}},
## 旗标只能用本 mod 的 @flag; 記載页把 mod 任务接在原版后面 (Sw4MenuJizai._init / mission)
static func _quests(mm: Node, m: Dictionary, files: Dictionary, out: Dictionary) -> bool:
	var qs: Variant = mm._json(files, "quests.json")
	if qs == null:
		if files.has("quests.json"):
			mm._reject(m, "quests.json 不是 JSON")
			return false
		return true
	if not qs is Dictionary:
		mm._reject(m, "quests.json 要写成对象")
		return false
	var mod_id: String = m.id
	var keys: Array = qs.keys()
	keys.sort_custom(func(x, y): return int(x) < int(y))
	var lo: int = mm.flag_id(mod_id, 0)
	for k in keys:
		var e: Variant = qs[k]
		if not e is Dictionary or str(e.get("text", "")).strip_edges() == "":
			mm._reject(m, "任务 %s 没有文字" % k)
			return false
		var fa: Variant = mm._resolve(e.get("accept"), mod_id)
		var fd: Variant = mm._resolve(e.get("done"), mod_id)
		if not (fa is int and fd is int and fa > lo and fa < lo + 1000 and fd > lo and fd < lo + 1000 and fa != fd):
			mm._reject(m, "任务 %s 的旗标要用本 mod 的 @flag:N (接受和完成不同)" % k)
			return false
		var text := str(e.text)
		out.quests.append({"text": text, "flag_accept": fa, "flag_done": fd, "main": text.begins_with("◆"), "mod": mod_id})
	return true


# ---------------- 怪物 (monsters.json, 含战斗模型) ----------------
## 黑龙 mod 怪物 = 复制一只原版怪物 (_mon_is_base: battle.json objs kind 1、子类 110–118、在某个原版战场里当过敌人),
## 只许改下面这些 (其余照抄: 普攻 atk_id、技能 skills / uses、AI ai、属性抗性 x7db、偷窃 steal_*、手持 x7d6、x4b0 / x5dc / x7d4 …):
##   name / desc                         ObjData 0x26B2 / 0x26B6 (名字、说明)
##   level                               0x26B3 → rec+0xae: 单位建立 0x4505f0 按它和 attr_coef 现算数值; 收化成功率 0x4562f0 比等级
##   attr_coef: [8 个]                   0x26B4 → rec+0x68 (值 / 10 存 float): 8 项基础属性系数, 生命 / 灵力 / 体力 / 攻防等由
##                                       0x4507a3–0x450d22 按等级算出 (_mon_derived, 同 tools/objdata_swd4.unit_stats) —— 原版怪物记录里没有
##                                       「生命」这种直接写的数值, 所以 mod 也只能改等级 / 系数
##   spd                                 0x3F2 → rec+0xde: 行动值增长 (BattleSwd4._enemy_unit base.spd)
##   exp / money                         0x44D → rec+0xb0 / +0xc8: 被打倒时累计 (0x466f0d 一带, BattleSwd4._check_down)
##   res: [金属, 木材, 煤]               0x44D → rec+0xcc / +0xce / +0xd0: 同上累计成资源
##   drop: [几率 %, 物品]                0x44C → rec+0xc6 / +0xc2: 胜利时每个被打倒的敌人 rand(100) < 几率 得物品 (BattleSwd4._victory)
##   counter: N                          (mod 机制) 被打倒时 mod 变量 N +1 (同苍之涛 M10, BattleSwd4._check_down)
##   model / poses                       (M9) 自定义战斗模型, 动作表照抄来源怪物的 ACT (_mon_model)
## 子类 130 (人类 / 首领 / 剧情角色: 生命 ×5、不能逃 / 收化, 不少有按编号的剧情特例) 不能当底子。
## 黑龙的「人」图鉴 = 收化登记过的妖怪 (Sw4Fame 类 0, menu_jizai_swd4), mod 怪物不能收化 (BattleSwd4._capture_run), 所以没有图鉴条目
const MON_KEYS := ["name", "desc", "level", "attr_coef", "spd", "exp", "money", "res", "drop", "counter"]
const MON_SUBS := [110, 111, 112, 113, 114, 115, 116, 117, 118]
static var _mon_enemies := {}


static func _mon_is_base(id: int) -> bool:
	Battle.load_db()
	if _mon_enemies.is_empty():
		for b in Battle.db.battlefields.values():
			for e in b.get("enemies", []):
				_mon_enemies[int(e.id)] = true
	var r: Dictionary = Battle.db.objs.get(str(id), {})
	return id < Mods.ITEM_BASE and _mon_enemies.has(id) and int(r.get("kind", 0)) == 1 and int(r.get("sub", 0)) in MON_SUBS


static func _f32(x: float) -> float:
	return PackedFloat32Array([x])[0]


## 单位建立 0x4505f0 (0x4507a3–0x450d22) 的数值推导, 逐行同 tools/objdata_swd4.unit_stats (原版 float 运算按 f32 截断):
## attr[i] = ftol(f32((系数/10 · 15 · m + 等级 · 15) / 10)), m 从 6 级起每 5 级 ×1.2 (≤60) / ×1.1;
## 生命 = ftol(f32(a0·5 + a3/2 + a6/2) · 1.02^(等级+1)) (子类 130 再 ×5)
static func _mon_derived(r: Dictionary) -> Dictionary:
	var lv := int(r.get("level", 0))
	var coef: Array = (r.get("attr_coef", [0, 0, 0, 0, 0, 0, 0, 0]) as Array).map(func(c): return _f32(float(c) / 10.0))
	var mul := _f32(1.0)
	var k := 6
	while k < 100 and k <= lv:
		mul = _f32(mul * (_f32(1.2) if k <= 60 else _f32(1.1)))
		k += 5
	var a: Array = coef.map(func(c): return int(_f32((float(c) * 15.0 * mul + lv * 15) / 10.0)))
	var hm := _f32(1.02)
	for _i in lv:
		hm = _f32(hm * _f32(1.02))
	var base: int = int(a[0]) * 5 + int(a[3]) / 2 + int(a[6]) / 2
	return {
		"attr": a,
		"hp": int(_f32(float(base)) * hm * (5.0 if int(r.get("sub", 0)) == 130 else 1.0)),
		"sp": (int(a[1]) * 5 + int(a[4]) / 2 + int(a[6]) / 2) / 4 * 6,
		"mp": (int(a[7]) * 5 + (int(a[2]) + int(a[5])) / 4 + int(a[6]) / 2) / 4 * 6,
		"atk": int((int(a[1]) * 5 + int(a[4]) / 2 + int(a[6]) / 2) / 2.5),
		"def": (int(a[0]) * 5 + int(a[3]) / 2 + int(a[6]) / 2) / 10,
		"x9c": (int(a[3]) * 2 + int(a[4]) + int(a[6])) / 4,
		"matk": (int(a[2]) * 3 + int(a[7]) / 2 + int(a[6]) / 2) / 3,
		"mdef": (int(a[5]) * 3 + int(a[7]) / 2 + int(a[6]) / 2) / 10,
		"mhit": (int(a[2]) + int(a[3]) + int(a[4]) + int(a[6])) / 4,
	}


static func _mon_is_item(id: int, out: Dictionary) -> bool:
	if out.items.has(id):
		return true
	var r: Dictionary = Battle.db.objs.get(str(id), {})
	return id < Mods.ITEM_BASE and int(r.get("kind", 0)) == 2


static func _monsters(mm: Node, m: Dictionary, files: Dictionary, out: Dictionary, new_models: Dictionary) -> bool:
	var mon: Variant = mm._json(files, "monsters.json")
	if mon == null:
		if files.has("monsters.json"):
			mm._reject(m, "monsters.json 不是 JSON")
			return false
		return true
	if not mon is Dictionary:
		mm._reject(m, "monsters.json 要写成对象")
		return false
	var mod_id: String = m.id
	Battle.load_db()
	for k in mon:
		var e: Variant = mon[k]
		if int(k) < 1 or int(k) >= 256 or not e is Dictionary:
			mm._reject(m, "怪物编号要在 1–255 之间")
			return false
		var bid := int(e.get("base", 0))
		if not _mon_is_base(bid):
			mm._reject(m, "怪物 %s 的 base %s 不是黑龙原版怪物 (子类 110–118、在战场里出现过)" % [k, str(e.get("base"))])
			return false
		var rec: Dictionary = (Battle.db.objs[str(bid)] as Dictionary).duplicate(true)
		var mid: int = mm.monster_id(mod_id, int(k))
		for key in e:
			if key in ["base", "model", "poses"]:
				continue
			if key not in MON_KEYS:
				mm._reject(m, "怪物 %s 不能改字段 %s" % [k, key])
				return false
			var v: Variant = mm._resolve(e[key], mod_id)
			match key:
				"name", "desc":
					rec[key] = str(v)
					rec[key + "_tc"] = str(v)
				"level":
					rec.level = clampi(int(v), 1, 99)
				"spd":
					rec.spd = clampi(int(v), 0, 255)   # u8 (0x3F2)
				"exp", "money":
					rec[key] = clampi(int(v), 0, 65535)   # u16 (0x44D)
				"attr_coef", "res":
					var want := 8 if key == "attr_coef" else 3
					if not v is Array or (v as Array).size() != want:
						mm._reject(m, "怪物 %s 的 %s 要是 %d 个数" % [k, key, want])
						return false
					var vs: Array = (v as Array).map(func(x): return clampi(int(x), 0, 65535))
					if key == "attr_coef":
						rec.attr_coef = vs
					else:
						for i in 3:
							rec["res%d" % i] = vs[i]
				"drop":
					if not v is Array or (v as Array).size() != 2:
						mm._reject(m, "怪物 %s 的 drop 要是 [几率, 物品]" % k)
						return false
					var it := int(v[1])
					if it != 0 and not _mon_is_item(it, out):
						mm._reject(m, "怪物 %s 掉落的 %s 不是物品" % [k, str(e[key][1])])
						return false
					rec.drop_rate = clampi(int(v[0]), 0, 100)
					rec.drop_id = it
				"counter":
					rec["kill_var"] = [mm.actor_id(mod_id, 0), clampi(int(v), 1, 999)]
		rec.derived = _mon_derived(rec)
		rec["mod"] = mod_id
		rec["base"] = bid
		rec["act"] = int(Battle.db.objs[str(bid)].get("act", bid))   # 黑龙怪物 ACT = 怪物号 (BattleSwd4._enemy_unit)
		if e.has("model"):
			var maid: Variant = mm._resolve(e.model, mod_id)
			if not (maid is int and new_models.has(maid)):
				mm._reject(m, "怪物 %s 的 model 要用本 mod 的 @model:N" % k)
				return false
			var bm := _mon_model(int(rec.act), new_models[maid], e.get("poses", {}))
			if bm.is_empty():
				mm._reject(m, "怪物 %s 的来源 %d 没有动作表" % [k, bid])
				return false
			new_models[mid] = bm   # 虚拟 ACT 号 = 怪物号 (FieldActor 按 ACT 号找 Mods.models)
			rec["act"] = mid
		out.monsters[mid] = rec
	return true


## 战斗模型 (M9): 自定义模型 + 来源怪物 ACT 的动作表 (同 Mods._battle_model; 没指定动画的动作用待机的, 黑龙待机是 0x18 = 24,
## BattleSwd4.SW_IDLE, 苍之涛是 14)
static func _mon_model(base_act: int, model: Dictionary, clips: Dictionary) -> Dictionary:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(Game.extracted_dir.path_join("game/actors/act_%d.json" % base_act)))
	if not j is Dictionary or not (j as Dictionary).has("poses"):
		return {}
	var idle := str(clips.get(str(BattleSwd4.SW_IDLE), ""))
	var poses := {}
	for q in j.poses:
		var bp: Dictionary = j.poses[q]
		var xf: Array = []
		for row in bp.get("xform", []):
			var r: Array = (row as Array).duplicate()
			if r.size() > 6:
				for c in 3:   # 位移 = PD × 缩放 (field_actor._apply_xform); 缩放改成 1, 位移乘回去, 距离不变
					r[4 + c] = float(r[4 + c]) * float(r[1 + c])
					r[1 + c] = 1.0
			xf.append(r)
		var loop := bool(bp.get("loop", false))
		poses[str(q)] = {"g": 0, "clip": str(clips.get(str(q), idle)), "ticks": int(bp.ticks), "loop": loop, "fit": not loop,
			"marks": bp.get("marks", []), "sounds": bp.get("sounds", []), "bbox": bp.get("bbox", []), "xform": xf}
	var out := model.duplicate()
	out.meta = {"act": base_act, "poses": poses, "groups": [{"glb": "@mod"}]}
	return out


# ---------------- 战斗 (battles.json) ----------------
## 黑龙 mod 战斗 = 复制一个原版普通战场 (场景、镜头、雾、战斗脚本 FIGTALK), 敌人换掉; 站位 at = 原版第几个敌人的位置 / 朝向。
## 普通战场 = FIGTALK 只有 BAT_SIMPLE_OPS (放音乐 / 开打 / 跑回合 / 结束, 218 个); 剧情战的脚本会点名单位、说话、换战场, 不开放。
## 事件里 start_battle "@battle:N" 开打 (黑龙 start_battle 只有战场号一个参数); 遇敌见 maps/<图>.json 的 encounters
const BAT_SIMPLE_OPS := ["set_battle_music", "play_battle_music", "start_battle", "run_battle_turns", "end_script", "end"]


static func _bat_is_base(id: int) -> bool:
	Battle.load_db()
	var b: Dictionary = Battle.db.battlefields.get(str(id), {})
	if b.is_empty() or id >= Mods.BATTLE_BASE:
		return false
	var ft: Variant = Battle.db.figtalk.get(str(int(b.get("figtalk", -1))))
	if not ft is Array or (ft as Array).is_empty():
		return false
	for ins in ft:
		if str(ins[1]) not in BAT_SIMPLE_OPS:
			return false
	return true


static func _battles(mm: Node, m: Dictionary, files: Dictionary, out: Dictionary) -> bool:
	var bts: Variant = mm._json(files, "battles.json")
	if bts == null:
		if files.has("battles.json"):
			mm._reject(m, "battles.json 不是 JSON")
			return false
		return true
	if not bts is Dictionary:
		mm._reject(m, "battles.json 要写成对象")
		return false
	var mod_id: String = m.id
	for k in bts:
		var e: Variant = bts[k]
		if int(k) < 1 or int(k) >= 64 or not e is Dictionary:
			mm._reject(m, "战斗编号要在 1–63 之间")
			return false
		var bid := int(e.get("base", -1))
		if not _bat_is_base(bid):
			mm._reject(m, "战斗 %s 的 base %s 不是可用的黑龙原版普通战场" % [k, str(e.get("base"))])
			return false
		var base: Dictionary = Battle.db.battlefields[str(bid)]
		var rec: Dictionary = base.duplicate(true)
		rec.enemies = []
		var used := {}
		for en in e.get("enemies", []):
			var at := int(en.get("at", -1)) if en is Dictionary else -1
			if at < 0 or at >= base.enemies.size() or used.has(at):
				mm._reject(m, "战斗 %s 的站位 %s 不对 (原版战场有 %d 个位置)" % [k, str(at), base.enemies.size()])
				return false
			used[at] = true
			var mid: Variant = mm._resolve(en.get("monster"), mod_id)
			if mid is float and mid == floorf(mid):
				mid = int(mid)
			if not (mid is int and (out.monsters.has(mid) or _mon_is_base(mid))):
				mm._reject(m, "战斗 %s 的敌人 %s 不是怪物" % [k, str(en.get("monster"))])
				return false
			var slot: Dictionary = base.enemies[at]
			rec.enemies.append({"id": mid, "pos": slot.pos, "facing": slot.get("facing", 0.0)})
		if rec.enemies.is_empty():
			mm._reject(m, "战斗 %s 没有敌人" % k)
			return false
		rec["mod"] = mod_id
		rec["base"] = bid
		out.battles[mm.battle_id(mod_id, int(k))] = rec
	return true


# ---------------- 技能 (skills.json) ----------------
## 黑龙技能 = ObjData kind 3。战斗里按子类分页 (battle_swd4 _list_rows, 0x4883a0 / 0x488140 / 0x487fd0):
##   300 武术 (0x12c)、303 奇术 (0x12f, 只看 flags 掩码)、304 机关 (0x130, 另耗金属 / 木材 / 煤炭 / 金钱 x834, 0x45c21b)、305 绝技 (0x131, 耗必杀值)
## 能复制的: 300 / 303 / 305, 且 flags & 2 = 0 (battle_swd4._battle_usable 不列 flags & 2; 带 2 的 5001–5004 是各人的占位记录)、atk_id ≠ 0 (演出照抄要有招式);
## 304 机关不开放 (资源消耗 x834 的四种资源名在黑龙里未确认, 机关术还要木甲目标)。
## 能改的字段 (都是战斗 / 奇术菜单读的记录字段, 照抄的演出 / 范围 / 属性 / 状态不动):
##   name / desc / note (战斗技能表说明优先用 note, battle_swd4 技能表行)
##   power  → x7d6 威力 (rec+0x64, formula_swd4._pow 读 movsx word)
##   cost   → {"hp": x7d4[0], "sp": x7d4[1], "mp": x7d4[2], "juji": x7d4_3} (够不够 0x45c190, 扣除 battle_swd4._pay4; juji = 必杀值 0..100)
##   fx_hp / fx_mp / fx_sp → 回复量 (formula_swd4 fx_block: ≤ 10000 定值, > 10000 = 上限百分比; fx_hp < 0 = 按现值百分比攻击)
## {"1": {"base": 原版技能号, ...}} = 新技能 @skill:N; {"5304": {...}} (键是原版号、不写 base) = 改原版技能这几项
const SK_SUBS := [300, 303, 305]
const SK_KEYS := ["name", "desc", "note", "power", "cost", "fx_hp", "fx_mp", "fx_sp"]


static func _skills(mm: Node, m: Dictionary, files: Dictionary, out: Dictionary) -> bool:
	var sk: Variant = mm._json(files, "skills.json")
	if sk == null:
		if files.has("skills.json"):
			mm._reject(m, "skills.json 不是 JSON")
			return false
		return true
	if not sk is Dictionary:
		mm._reject(m, "skills.json 要写成对象")
		return false
	Battle.load_db()
	var mod_id: String = m.id
	for k in sk:
		var e: Variant = sk[k]
		if not e is Dictionary:
			mm._reject(m, "技能 %s 格式不对" % k)
			return false
		var orig_edit := not (e as Dictionary).has("base")
		var bid := int(k) if orig_edit else int(e.base)
		var base: Dictionary = Battle.db.objs.get(str(bid), {})
		if base.is_empty() or int(base.get("kind", 0)) != 3:
			mm._reject(m, "技能 %s: %d 不是原版技能" % [k, bid])
			return false
		if not _sk_copyable(base):
			mm._reject(m, "技能 %s: %d 不能用 (只能是武术 300 / 奇术 303 / 绝技 305 里战斗能用、有招式的技能)" % [k, bid])
			return false
		if not orig_edit and (int(k) < 1 or int(k) >= 256):
			mm._reject(m, "新技能编号要在 1–255 之间")
			return false
		var fields: Variant = _sk_fields(mm, m, k, e, base)
		if fields == null:
			return false
		if orig_edit:
			out.sedits[bid] = fields
		else:
			var rec: Dictionary = base.duplicate(true)
			rec.merge(fields, true)
			rec["mod"] = mod_id
			rec["base"] = bid
			out.skills[mm.skill_id(mod_id, int(k))] = rec
	return true


static func _sk_copyable(r: Dictionary) -> bool:
	return int(r.get("sub", 0)) in SK_SUBS and not (int(r.get("flags", 0)) & 2) and int(r.get("atk_id", 0)) != 0


## mod 写的字段 → 记录字段 (Mods 注入时 merge 进记录)
static func _sk_fields(mm: Node, m: Dictionary, k: Variant, e: Dictionary, base: Dictionary) -> Variant:
	var f := {}
	for key in e:
		if key == "base":
			continue
		if key not in SK_KEYS:
			mm._reject(m, "技能 %s 不能改字段 %s" % [k, key])
			return null
		var v: Variant = e[key]
		match key:
			"name", "desc", "note":
				f[key] = str(v)
			"power":
				f["x7d6"] = clampi(int(v), 0, 32767)
			"fx_hp", "fx_mp", "fx_sp":
				f[key] = clampi(int(v), -32768, 32767)
			"cost":
				if not v is Dictionary:
					mm._reject(m, "技能 %s 的 cost 要是 {hp, sp, mp, juji}" % k)
					return null
				for ck in v:
					if ck not in ["hp", "sp", "mp", "juji"]:
						mm._reject(m, "技能 %s 的 cost 不认识 %s" % [k, ck])
						return null
				var c: Array = (base.get("x7d4", [0, 0, 0]) as Array).map(func(x): return int(x))
				for i in 3:
					var ck: String = ["hp", "sp", "mp"][i]
					if (v as Dictionary).has(ck):
						c[i] = clampi(int(v[ck]), 0, 9999)
				f["x7d4"] = c
				if (v as Dictionary).has("juji"):
					f["x7d4_3"] = clampi(int(v.juji), 0, 100)
	return f


# ---------------- 队员 (characters.json) ----------------
## 约定: 键 "1" / "2" / "3" = 队员槽 0 / 1 / 2 (同 new_game.json init 的键), 对应 ObjData 1 水镜 / 2 姬良 / 4 疾鹏 (State.SWD4_SLOTS, 0x49e69a)。
## 黑龙队员数值不是存好的数, 是开局 0x49e680 / 升级 0x4045a0 / 推导 0x404800 现算的 (state.gd _swd4_*):
##   开局 F = 记录 attr_coef (键 0x26b4) / 10, 等级 = 记录 level (键 0x26b3), A = 公式(F, 等级), 上限 / 攻防 = 0x404800(A)
##   升级 A = 公式(F, 新等级) + LEVEL.GLL 本槽该级 inc[8], 该级 skill 学会
## 所以开放的是这些输入 (改了照原版公式算, 不直接写结果):
##   name   名字 (槽 0 / 1 原版用 0x529c58 的默认名 水鏡 / 姬良, 槽 2 拷记录名; mod 改了三个都用 mod 的; 也进人名表)
##   desc   说明 (记录 desc)
##   level  开局等级 1–60 (SWD4_LV_CAP, 0x47adbe)
##   attr_coef  8 项属性系数 (记录键 0x26b4, 0–9999)
##   growth [[等级, inc×8, 习得技能], ...] 改 LEVEL.GLL 本槽那几级的行 (没写的级照旧; 技能可写 @skill:N, 0 = 不学)
## 不开放: 地图模型 (主角 ACT 关联手持武器 held、表情 faces、载具 ACT 50/51 换回, 未逆向完)、经验表 exp_next
const CH_KEYS := ["name", "desc", "level", "attr_coef", "growth"]


static func _chars(mm: Node, m: Dictionary, files: Dictionary, out: Dictionary) -> bool:
	var ch: Variant = mm._json(files, "characters.json")
	if ch == null:
		if files.has("characters.json"):
			mm._reject(m, "characters.json 不是 JSON")
			return false
		return true
	if not ch is Dictionary:
		mm._reject(m, "characters.json 要写成对象")
		return false
	var mod_id: String = m.id
	for k in ch:
		if int(k) not in [1, 2, 3] or not ch[k] is Dictionary:
			mm._reject(m, "characters.json 只能改 1 水镜 / 2 姬良 / 3 疾鹏 (队员槽)")
			return false
		var e: Dictionary = mm._resolve(ch[k], mod_id)
		var r := {}
		for key in e:
			if key not in CH_KEYS:
				mm._reject(m, "队员 %s 不能改字段 %s" % [k, key])
				return false
			var v: Variant = e[key]
			match key:
				"name", "desc":
					r[key] = str(v)
				"level":
					r.level = clampi(int(v), 1, State.SWD4_LV_CAP)
				"attr_coef":
					if not v is Array or (v as Array).size() != 8:
						mm._reject(m, "队员 %s 的 attr_coef 要 8 个数" % k)
						return false
					r.attr_coef = (v as Array).map(func(x): return clampi(int(x), 0, 9999))
				"growth":
					if not v is Array:
						mm._reject(m, "队员 %s 的 growth 要写成列表" % k)
						return false
					var rows: Array = []
					for row in v:
						if not row is Array or (row as Array).size() != 10 or int(row[0]) < 1 or int(row[0]) > State.SWD4_LV_CAP:
							mm._reject(m, "队员 %s 的 growth 每行要 10 个数 [等级 1–60, 8 项加值, 技能]" % k)
							return false
						var sid := int(row[9])
						if sid != 0 and not (out.skills.has(sid) or int(Battle.obj(sid).get("kind", 0)) == 3):
							mm._reject(m, "队员 %s 的 growth 第 %d 级的技能 %s 不是技能" % [k, int(row[0]), str(row[9])])
							return false
						rows.append((row as Array).map(func(x): return int(x)))
					r.growth = rows
		out.chars[int(State.SWD4_SLOTS[int(k) - 1])] = r   # 按 ObjData 号记 (Mods.apply 的人名表、State 都用这个号)
	return true


# ---------------- 开局 (newgame.json) ----------------
## 同 new_game.json init (MAPS.DAT 第 1 段, 0x4076c0): money / items / equip {"槽": [8 格]} / skills {"槽": [技能...]} (槽 1/2/3 同上),
## party = 开局在队的队员槽 [1, 2, 3] —— 黑龙「在队」= 旗标 1 / 2 / 4 (队员槽 0/1/2 的 ObjData 号; 主菜单 0x52abb8、存档头 0x4a4b30、
## 法宝 0x471680 都按它), 原版剧情入队就是置这几个旗标
static func _newgame(mm: Node, m: Dictionary, files: Dictionary, out: Dictionary) -> bool:
	var ng: Variant = mm._json(files, "newgame.json")
	if ng == null:
		if files.has("newgame.json"):
			mm._reject(m, "newgame.json 不是 JSON")
			return false
		return true
	if not ng is Dictionary:
		mm._reject(m, "newgame.json 要写成对象")
		return false
	for key in ng:
		if key not in ["money", "items", "equip", "skills", "party"]:
			mm._reject(m, "newgame.json 不能改 %s" % key)
			return false
	var r: Dictionary = mm._resolve(ng, m.id)
	var o := {}
	if r.has("money"):
		o.money = clampi(int(r.money), 0, 99999999)
	if r.has("items"):
		if not r["items"] is Array:
			mm._reject(m, "newgame.json 的 items 要写成列表")
			return false
		for it in r["items"]:
			if not _ng_is_item(int(it), out):
				mm._reject(m, "newgame.json 的物品 %s 不是物品" % str(it))
				return false
		o["items"] = (r["items"] as Array).map(func(x): return int(x))
	for key in ["equip", "skills"]:
		if not r.has(key):
			continue
		if not r[key] is Dictionary:
			mm._reject(m, "newgame.json 的 %s 要写成 {\"队员槽\": [...]}" % key)
			return false
		var d := {}
		for k in r[key]:
			var l: Variant = r[key][k]
			if int(k) not in [1, 2, 3] or not l is Array or (key == "equip" and (l as Array).size() != 8):
				mm._reject(m, "newgame.json 的 %s.%s 不对 (队员槽 1–3%s)" % [key, k, "，装备 8 格" if key == "equip" else ""])
				return false
			for x in l:
				var id := int(x)
				var ok: bool = (id == 0 or _ng_is_item(id, out)) if key == "equip" else (out.skills.has(id) or int(Battle.obj(id).get("kind", 0)) == 3)
				if not ok:
					mm._reject(m, "newgame.json 的 %s.%s 里 %s 不对" % [key, k, str(x)])
					return false
			d[str(int(k))] = (l as Array).map(func(x): return int(x))
		o[key] = d
	if r.has("party"):
		if not r.party is Array or (r.party as Array).any(func(x): return int(x) not in [1, 2, 3]):
			mm._reject(m, "newgame.json 的 party 只能写队员槽 1 / 2 / 3")
			return false
		o.party = (r.party as Array).map(func(x): return int(x))
	out.newgame = o
	return true


static func _ng_is_item(id: int, out: Dictionary) -> bool:
	return out.items.has(id) or int(Battle.obj(id).get("kind", 0)) == 2


## Mods._inject_items 之后: 把改队员覆盖进原版数据 (备份记在 mm._orig, 键 "obj:<号>" 或 "sw4:<种类>:<键>")
## 队员: 记录 name / desc / level / attr_coef (开局 0x49e680 读); growth → battle.json level_segments[槽] 那几级的 inc / skill
static func inject(mm: Node) -> void:
	for c in mm.chars:
		var e: Dictionary = mm.chars[c]
		var sk := str(c)
		mm._orig["obj:" + sk] = Battle.db.objs[sk]
		var rec: Dictionary = (Battle.db.objs[sk] as Dictionary).duplicate(true)
		for key in ["name", "desc", "level", "attr_coef"]:
			if e.has(key):
				rec[key] = e[key]
		Battle.db.objs[sk] = rec
		if e.has("growth"):
			var slot := State.SWD4_SLOTS.find(int(c))
			var segs: Array = Battle.db.get("level_segments", [])
			if slot < 0 or slot >= segs.size():
				continue
			var gk := "sw4:growth:%d" % slot
			if not mm._orig.has(gk):
				mm._orig[gk] = (segs[slot] as Array).duplicate(true)
			for row in e.growth:
				for r in segs[slot]:
					if int(r.lv) == int(row[0]):
						r.inc = (row as Array).slice(1, 9)
						r.skill = int(row[9])


## 还原 inject 备份的 "sw4:..." 数据 (Mods.reload 时)
static func restore(key: String, val: Variant) -> void:
	if key.begins_with("sw4:growth:"):
		var slot := int(key.get_slice(":", 2))
		var segs: Array = Battle.db.get("level_segments", [])
		if slot >= 0 and slot < segs.size():
			segs[slot] = val


## field 读完 new_game.json 后 (Mods.apply_newgame 在黑龙里转到这里): 改开局金钱 / 物品 / 装备 / 技能 / 在队
static func apply_newgame(mm: Node, ng: Dictionary) -> void:
	var o: Dictionary = mm.newgame
	if o.is_empty():
		return
	var ini: Dictionary = ng.init
	if o.has("money"):
		ini.money = int(o.money)
	if o.has("items"):
		ini["items"] = (o["items"] as Array).duplicate()
	for key in ["equip", "skills"]:
		if o.has(key):
			for k in o[key]:
				ini[key][str(k)] = (o[key][k] as Array).duplicate()
	if o.has("party"):   # field.new_game 逐个置旗标: 槽 → 入队旗标 1 / 2 / 4
		ng["party"] = (o.party as Array).map(func(s): return int(State.SWD4_SLOTS[int(s) - 1]))
