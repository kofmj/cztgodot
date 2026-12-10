class_name Sw4Puppet
extends RefCounted
## 黑龙 (SWD4.exe) 指向傀儡 (物品 4155 = 0x103b): 傀儡 i 是常驻角色 1130 + i (0x46a + i), 最多 10 个 (0x46a..0x473)。
## 开局角色表 (MAPS.DAT 段 2) 里 1130..1139 都是 地图 0、ACT 17000、事件 4900 + i、flags 0x1825 (bit 0 隐藏)。
## 物品菜单状态 0xa 列出前「拥有数量」个 (0x4bc94c: 0x487b60(背包, 0x103b)); 傀儡本身不扣数量。
##
## 放置 (0x4bce61..0x4bd106, 对话框答「確定」且原来闲置):
##   0x495490(角色, 当前地图 [0xac4e08]) 记地图; 0x495550(角色, 队长 x, 队长 y + 5.0 (0x512604), 队长 z) 记坐标;
##   0x4955e0(角色, 1, 0) 清记录隐藏位; 0x4956f0(角色, fmod(队长 +0x1b0, 360)) 记朝向;
##   小地图 0xac3c20.0x4ab960(角色, 0xffff0000, x, z, 朝向, 5, 0) 加标记 + 0x4abb60(角色, i + 1) 标号;
##   场景里没有这个角色 (0x4951b0 == 0xffff) → 0x4071c0(地图, 角色) 生成; 有 → 复制坐标 (y + 5) / 朝向并清 +0x1a4 bit 0;
##   最后 0x4b2210(0x40000000) 关主菜单。
## 回收 (0x4bcdab..0x4bce57, 原来已放置): 0x4955e0(角色, 1, 1) 记录隐藏; 场景里有就 +0x1a4 |= 1; 0xac3c20.0x4aba80(角色) 去掉小地图标记;
##   留在状态 0xa (不关菜单)。事件 4900 + i 的「回收」走 hide_actor (0x40cb84: 角色号 1130..1139 时同样 0x4aba80 去标记)。
## 进图生成场景角色时 (0x406f0a..0x40700d): 角色号 1130..1139 且没隐藏 → 同样加小地图标记 (红, 大小 5) + 标号 (号 − 0x469)。
## 小地图标记 = 0xac3c20 +0x158 的 map (角色 → {+8 x·比例, +0xc z·比例, +0x10 大小 5, +0x14 朝向, +0x18 色 0xffff0000, +0x1c 标号}),
## 绘制在 0x4aacf0 (0x4ab018 起): 超出小地图框的贴边画 (0x4ab0e2..0x4ab1bc)。原版不单独存档, 进图时由角色重建。

const ITEM := 4155
const BASE := 1130
const MAX := 10
const COLOR := Color(1, 0, 0)   # 0xffff0000
const SIZE := 5


static func actor_id(i: int) -> int:
	return BASE + i


## 0x495690(角色) & 1: 角色表 (常驻记录) 的隐藏位。我们: State.actors 记录 → 没有就看开局 / 地图的原始记录 flags bit 0
static func hidden(field: Node, i: int) -> bool:
	var id := actor_id(i)
	var r: Dictionary = State.actors.get(id, {})
	if r.has("hidden"):
		return bool(r.hidden)
	var br: Dictionary = field.base_recs.get(id, {}) if field else {}
	return bool(int(br.get("flags", 1)) & 1)


## 0x4954f0(角色): 角色表里的地图号
static func map_of(field: Node, i: int) -> int:
	var id := actor_id(i)
	var r: Dictionary = State.actors.get(id, {})
	if r.has("map"):
		return int(r.map)
	var br: Dictionary = field.base_recs.get(id, {}) if field else {}
	return int(br.get("map", 0))


## 0x4bdb53..0x4bdbfe: "%d"(i) + 「  閒置中」/「  」+ 地名 (0x408f00 找到) /「  使用中」(找不到)
static func label(field: Node, i: int) -> String:
	var s := "%d" % i
	if hidden(field, i):
		return s + "  閒置中"
	var nm := Sw4MapNames.name_of(map_of(field, i))
	return s + ("  使用中" if nm == "" else "  " + nm)


## 放置 (见文件头)。field: Field
static func place(field: Node, i: int) -> void:
	var id := actor_id(i)
	var lead: Node = field.player
	if lead == null:
		return
	var p: Vector3 = lead.gpos + Vector3(0, 5.0, 0)
	var dir := fmod(float(lead.facing), 360.0)
	var r := State.actor_rec(id)
	r.hidden = false
	r.facing = dir
	var existed: bool = field.actor(id) != null
	field.place_actor_map(id, int(field.map_id), p)   # 0x495490 + 0x495550; 场景里没有就生成 (0x4071c0)
	var a: Node = field.actor(id)
	if a:
		a.set_facing(dir)
		if existed:
			a.set_hidden(false)


## 回收 (见文件头)
static func recycle(field: Node, i: int) -> void:
	field.set_actor_hidden(actor_id(i), true)


## 小地图标记 (0xac3c20 的 map): 当前场景里没隐藏的傀儡。返回 [{id, label (i + 1), pos (游戏坐标 x / z), facing, color, size}]
## 原版在放置 / 进图时记下坐标, 之后傀儡不会自己动, 所以直接取场景角色的位置等价。
static func markers(field: Node) -> Array:
	var out: Array = []
	if field == null:
		return out
	for i in MAX:
		var a: Node = field.actor(actor_id(i))
		if a == null or a.hidden:
			continue
		out.append({"id": actor_id(i), "label": i + 1, "pos": Vector2(a.gpos.x, a.gpos.z), "facing": fmod(float(a.facing), 360.0),
			"color": COLOR, "size": SIZE})
	return out
