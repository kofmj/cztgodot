class_name Sw4Fame
extends RefCounted
## 黑龙 (SWD4.exe) fame.dat: 链表 [0xa31d24] 里类 0 / 2 / 3 的节点 + 0x204 字节块 0xc0f678, 跨存档共用 (游戏目录 fame.dat)。地址都是 SWD4.exe 的。
##   类 0 妖怪登记 = State.sw4_seen (妖怪号 → 计数, Sw4Facility 等写)
##   类 2 道具登记 = items (0x487570 新建背包节点时 0x4876dd: 编号 ∈ [3001, 5000) 且 ≠ 0xffdc、ObjData 读得到)
##   类 3 去过的地图 = maps (换地图 0x4912f0 → 0x491389, 每次换图都调, 不读 ObjData)
##   类 1 (法宝成长) 不在这里, 随存档 (Sw4Artifact)
## 0x470600 对类 2 / 3: 链表里只要有同编号的节点 (不论哪一类) 就不再新建 (0x470b97..0x470bbc 不比较类)。
## 写 0x471220: u16 个数 + 每个非类 1 节点 (u16 编号, u16 类), LZO 压缩; 再写 0x204 字节块 0xc0f678 (+0 = 0xa001, +2 [0xc0f67a] 通关标记)。
##   调用: 存档写完 (0x4a574f)、事件 0xa9 置 [0xc0f67a] = 1 后 (0x40fc27)。
## 读 0x471450: 先清空整个链表 (0x471640, 类 1 也清), 再逐条 0x470600(编号, 1, 0, 类) 重新登记; [0xc0f67a] == 1 → 置旗标 0x25 (0x471610)。
##   调用: 新游戏 (0x49e516)、读档 (0x4a5f5a, 在恢复背包 / 法宝记录之前)。
## 我们存 user://<游戏>/fame4.json: {"nodes": [[编号, 类], …], "clear": 0/1} (原版是二进制; 这里不追求文件兼容)。
## 节点顺序: 原版按链表顺序 (新节点插表头) 写, 读回时逐个插表头 → 顺序反转。三类编号区间互不重叠
## (妖怪 ≤ 1165、道具 3001..4158、地图 ≥ 12001), 顺序不影响任何结果, 这里不保存顺序。

static var items := {}   # 类 2: 编号 → true
static var maps := {}    # 类 3: 地图号 → true
static var clear := 0    # [0xc0f67a]


static func path() -> String:
	return Game.user_path("fame4.json")


## 任意类里有没有这个编号的节点 (0x470600 对类 2 / 3 的去重)
static func _any(id: int) -> bool:
	return State.sw4_seen.has(id) or items.has(id) or maps.has(id) or not Sw4Artifact.find(id).is_empty()


## 0x4876dd: 背包等表新建节点时登记道具 (调用方保证 ObjData 有记录, 0x48768d 失败时 0x487570 根本不建节点)
static func reg_item(id: int) -> void:
	if id == 0xffdc or id < 3001 or id >= 5000:
		return
	if _any(id):
		return
	Battle.load_db()
	if Battle.obj(id).is_empty():   # 0x470c21 → 0x404f60 读不到记录: 不建
		return
	items[id] = true


## 0x491389: 换地图时登记 (类 3 不读 ObjData, 0x470c13)
static func reg_map(mid: int) -> void:
	if _any(mid):
		return
	maps[mid] = true


## 0x471450
static func load_file() -> void:
	State.sw4_seen = {}
	items = {}
	maps = {}
	clear = 0
	if not FileAccess.file_exists(path()):
		return   # 0x4714c2: 打不开 → 返回 0, 链表保持清空
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path()))
	if not v is Dictionary:
		return
	Battle.load_db()
	for e in (v as Dictionary).get("nodes", []):
		var id := int(e[0])
		match int(e[1]):
			0:   # 0x470600(id, 1, 0, 0): 新节点要 ObjData, 计数 +0x10 = 1 (0x470e2d)
				if State.sw4_seen.has(id):
					State.sw4_seen[id] = int(State.sw4_seen[id]) + 1
				elif not Battle.obj(id).is_empty():
					State.sw4_seen[id] = 1
			2:
				if not _any(id) and not Battle.obj(id).is_empty():
					items[id] = true
			3:
				reg_map(id)
	clear = int((v as Dictionary).get("clear", 0))
	if clear == 1:
		State.set_flag(0x25)   # 0x471610


## 0x471220
static func write_file() -> void:
	var nodes: Array = []
	for id in State.sw4_seen:
		nodes.append([int(id), 0])
	for id in items:
		nodes.append([int(id), 2])
	for id in maps:
		nodes.append([int(id), 3])
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f == null:
		push_warning("fame4 写入失败: " + path())   # 原版 0x471378 报错 0x5151a0
		return
	f.store_string(JSON.stringify({"nodes": nodes, "clear": clear}))
