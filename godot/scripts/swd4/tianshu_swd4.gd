class_name TianshuSwd4
extends CanvasLayer
## 黑龙 (SWD4.exe) 天书城镇画面 = 游戏模式 [0xac3dd0] 10 (逆向规格: scratchpad/ts4/core/spec.md 及各页 spec)
## 主菜单点「天書」(0x4b2986) → 0x4ce660 初始化; 每帧 0x49b510: 输入 0x4ceae0 + 逻辑 0x4cfd70 + 绘制 0x4cfde0; 离开 0x4d02e0 回主菜单页 0。
## 天书状态 st = [0xe1b30c] (0x4ceae0 跳表 0x4cfd15):
##   0 城镇主画面 / 1 工具栏分页 (tab = [0xee11e8]: 0 只有工具栏焦点, 1 建造 0x4d5ba0, 2 居民 0x4f3c80, 3 屋舍 0x4d7cf0, 4 离开)
##   2–5 工房生产 (类型 4–6 / 7–9 / 10–12 / 13–15) / 6 鬼神陣配置 / 7 仙術道場 / 8 离开确认 (有流放居民时)
## 本文件 = core (状态 0 / 8、工具栏分页 0 / 4、3D 场景、镜头、面板滑动、顶栏 / 底栏、悬停标签); 各页是独立的 RefCounted:
##   Sw4TsBuild (分页 1) / Sw4TsResid (分页 2) / Sw4TsHouse (分页 3 + 派工) / Sw4TsShop (状态 2–5) / Sw4TsArray (状态 6) / Sw4TsDojo (状态 7)
##   页接口: _init(t: TianshuSwd4); enter() (= 原版的分页 init / 进状态); tick() (= 输入函数, 每逻辑帧); draw(ci) (= 绘制函数);
##   可选 draw_top(ci) (画在叠加 3D 模型之上的部分);
##   可选 logic() (每逻辑帧, 输入之后; 状态 6 的 0x4e2910)。页对象在整个游戏进程里保留 (原版这些是静态全局, 进出天书不清)
## 画面层次: 3D 城镇 (SubViewport) → 2D 画布 (面板 / 顶栏 / 各页) → 叠加 3D (各页的妖怪 / 设施预览模型, 同一镜头) → 提示框

signal closed

const K_UP := 0x88
const K_DOWN := 0x89
const K_LEFT := 0x86
const K_RIGHT := 0x87
const K_ENTER := 0x0d
const K_SPACE := 0x20
const K_ESC := 0x1b
const K_CTRL := 0x82    # 左 Ctrl
const K_RCTRL := 0x83   # 右 Ctrl
const K_LMB := 0x100
const K_RMB := 0x101
const K_HOME := 0x98    # 0x41c0d0 扩展键表: Home (E0 47) = 0x98, PgUp (E0 49) = 0x9a, PgDn (E0 51) = 0x9b; End = 0x99 未核对
const K_END := 0x99
const K_PGUP := 0x9a
const K_PGDN := 0x9b

const MAP := 14999      # 0x4d1a60: 0x490800(0xe1ac58, 0x3a97) 载入 WLD14999.MAP「天书_主题乐园」
const UI := 9925        # 天书界面 (0141 / 0144 素材)
const ICONS := 9926     # 天书图标 (0147 / 0146 / …)
## 工具栏按钮 x (0x52b1c0) 建造 / 居民 / 屋舍 / 離開; y ∈ ([0xee13f4] = 0, +30)
const BTN_X := [60, 110, 160, 610]
const BTN_HINT := ["建造", "居民", "屋舍", "離開"]
## 顶栏资源 (0x4f0130): x, 格式, 取值
const RES_X := [260, 339, 407, 476, 538]
const RES_HINT := ["金錢", "金屬", "木材", "煤炭", "人口"]
## 特殊物件 (0x4d1c60 → 0x4d4c50): 种类 → [名字, 创建旗标, 位置 (写入前), ACT, 动作, yaw, 存续旗标, +0x1b0]
const SPECIALS := {
	1: ["機關鳶", 0x21, Vector3(3900, 150, 7000), 9927, 0, -60.0, 5, 200],
	2: ["機關屋", 6, Vector3(8500, 200, 5400), 9928, 0, 0.0, 6, 0],
	3: ["紫雲塔", 7, Vector3(3400, 200, 5500), 9929, 0, 0.0, 7, 0],
	4: ["DOMO小屋", 0x24, Vector3(5900, 880, 7750), 9921, 3, 0.0, 0x24, 0],
	5: ["玄冥宮", 0x25, Vector3(7900, 770, 7300), 9921, 1, 0.0, 0x25, 0],
}
const SPECIAL_NO_MAPS := [14982, 13073, 13074, 13033]   # DOMO / 玄冥宮 在这些地图上不建 (0x4d1c60)

var menu: Node          # MainMenuSwd4 (天书期间停用、隐藏)
var field: Node

# ---- 状态 (原版全局) ----
var st := 0             # [0xe1b30c]
var tab := 0            # [0xee11e8]
var focus := 0          # [0xee11e4] 工具栏焦点 1..4 (顶栏高亮)
var panel_ok := true    # [0x52b034] 面板已滑到位 (静态初值 1)
var skip_draw := 0      # [0xede818] 到位后跳过分页绘制的帧数
var from_click := 0     # [0xedf4b8] 面板由点设施打开 (1) / 工具栏 (0) —— 分页 3 里另作按钮序号
var house_sub := 0      # [0xedf4b0] 屋舍页子状态 (分页 3 负责; core 读它决定画什么)
var build_sub := 0      # [0xedf4b4] 建造页子状态 (1 = 放置中, 2 = 确认框)
var resid_sub := 0      # [0xee1d80] 居民页子状态
var dojo_sub := 0       # [0xee1034] 仙術道場子画面 (3 = 装备仙术; 设施详情按钮 3 置)
var cur_fac := 0        # [0xe1ab7c] 当前设施编号 (点 3D / 设施详情进状态 2–7)
var rdrag := false      # [0xe1b310] 右键拖动中
var mrec := Vector2.ZERO   # [0xede820] / [0xede824] 记下的鼠标坐标
var kb_used := false    # [0xedea70] 刚用过键盘 (为 true 时鼠标悬停不改光标; 鼠标一动先清它)
var s8_sel := 1         # [0xee13f0] 离开确认光标 0 是 / 1 否
var hint := ""          # [0xee12f0] 底栏提示 (0x100 字节)
var exiles: Array = []  # [0xee19c0] 流放居民 (u16 [0] = 个数, 其后妖怪号): 进 / 离开天书清零, 不存档
var can_build := {}     # [0xedf11c + 4(t−1)] 类型 t 列入可建清单
var specials: Array = []   # 特殊物件链表 [0xedfb2c] (每次进天书重建)
var temps: Array = []   # 临时物件链表 [0xedfe00] (屋舍页 0x4e0590 生成)
var cursor_q := 9       # 鼠标光标 ACT 9001 动作 (w[0xac3ea2]: 9 普通, 11 转镜头)
var debug := false      # 旗标 0x1f45 (调试键)
var refill := false     # [0xee1d70] 「原位由…遞補」提示的一次性开关 (居民页置 1, 流放入住 0x4fca70 读后清)
var ticks := 0
var wheel := 0          # 本逻辑帧滚轮 (+1 上 / −1 下)

# ---- 镜头 0xe139a8 (参数块 0xe13650..0xe136cf; 备份 0xee1160) ----
var cam_def := {"f": Vector3(5600, 100, 5700), "ang": Vector3(18, 34, 0), "d": 8000.0}   # 0xe13678..0xe13694
var cam_cur := {}        # 0xe136b0..0xe136cc
var cam_bak := {}        # 0xee11c0..0xee11dc (开面板时备份的当前值)

# ---- 面板移动器 0xe1ab88 (左, ACT 9925 动作 3) / 0xe1abdc (右, 动作 4); +0x44/+0x48 = 目标 ----
var lp := Sw4Ui.Mover.new()
var rp := Sw4Ui.Mover.new()
var lp_goal := Vector2.ZERO
var rp_goal := Vector2(326, 0)

# ---- 3D ----
var _vp: SubViewport
var _view: TextureRect
var _world: Node3D
var cam: OrigCamera
var _ov_vp: SubViewport
var _ov_view: TextureRect
var ov: Node3D           # 叠加 3D 世界: 各页把自己的模型放这里 (同一镜头, 不画城镇)
var _ov_cam: Camera3D
var _offset := Vector3.ZERO
var _tris := PackedVector3Array()   # 天书地形碰撞三角 (天书坐标)
var _n3d := {}           # 设施 / 特殊物件节点 → [Node3D, act, action]
var _key_seq := 0

var _c: Control          # 2D 画布
var _top: Control        # 叠加 3D 之上的 2D (鼠标光标)
var _dlg: Dialog
var _acc := 0.0
var _edge := {}
var _rep := {}
var _held := {}
var _hover := {}         # 鼠标下的设施 / 特殊物件 (0x4d04f0 每帧拾取)

static var _pages := {}  # 页名 → 页对象 (整个进程保留)
static var _class_of := {}


## 0x4b2986 → 0x4ce660: 由 MainMenuSwd4._enter_tianshu 调
static func open(m: Node) -> TianshuSwd4:
	var t := TianshuSwd4.new()
	t.menu = m
	t.field = m.field
	t.name = "Tianshu"
	m.get_parent().add_child(t)
	return t


func _ready() -> void:
	layer = 9   # 事件对白层 (10) 在上面: 天书里跑的教学事件 70 / 76 的对白要盖在天书画面上
	menu.visible = false
	menu.process_mode = Node.PROCESS_MODE_DISABLED
	# 原版天书盖满整个画面; 宽屏时两侧多出来的地方垫黑, 不露出后面地图的小地图 / 罗盘 (全屏色块由 Game._fit_layer 往两侧补满)
	var blk := ColorRect.new()
	blk.color = Color.BLACK
	blk.set_anchors_preset(Control.PRESET_FULL_RECT)
	blk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(blk)
	_build_world()
	_c = Control.new()
	_c.size = Game.ui_size()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	add_child(_c)
	_build_overlay()
	_top = Control.new()
	_top.size = Game.ui_size()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.draw.connect(_draw_top)
	add_child(_top)
	_dlg = Dialog.new()
	_dlg.field = field
	add_child(_dlg)
	_dlg.layer = 11
	_init_tianshu()


# ---------------- 进入 0x4ce660 / 离开 0x4d02e0 ----------------

func _init_tianshu() -> void:
	var first := Sw4Facility.tianshu_init()   # 0x4d1a60: 表空 → 第一间住屋 + 妖怪 0x86
	if first or State.sw4_grid.size() != Sw4Facility.GRID_R * Sw4Facility.GRID_C:
		# 建造格只在第一次进天书 (表空) 时按地形算; 任务 B 时期的存档没有建造格时也补算 (再按现有设施标占用)
		Sw4Facility.compute_grid(_tris)
		if not first:
			State.sw4_grid[5 * Sw4Facility.GRID_C + 5] = 1
			State.sw4_grid[5 * Sw4Facility.GRID_C + 6] = 1
			for n in State.sw4_fac:
				Sw4Facility.occupy(n, true)
	_build_specials()   # 0x4d1c60
	# 镜头 0xe139a8: 类型 1; 注视点 A 模式 3、角度 B 模式 1、距离 C 模式 3; 步长 4 / 1° / 5, 除数都是 4
	cam.set_type(1)
	cam.set_mode(0, 3)
	cam.set_mode(1, 1)
	cam.set_mode(2, 3)
	cam.sp = [4.0, 1.0, 5.0]
	cam.div = [4.0, 4.0, 4.0]
	cam_cur = cam_def.duplicate(true)
	cam.f = cam_def.f
	cam.ft = cam_def.f
	cam.set_angles(cam_def.ang.x, cam_def.ang.y, cam_def.ang.z)
	cam.ang = cam_def.ang
	cam.d = cam_def.d
	cam.dt = cam_def.d
	cam.view_dist = 50000.0   # 0x4265b0(…, k 10, near 200, far 50000)
	cam.apply()
	can_build = {}
	for k in [1, 2, 4, 7, 10]:   # 0x4cea0f: 类型 1 / 2 / 4 / 7 / 10 一直可建, 其余由建造页 init 0x4d1890 按旗标置
		can_build[k] = true
	exiles = []   # [0xee19c0] 0x200 字节清零
	State.set_flag(0x41, true)   # 进过天书 (只供事件脚本)
	debug = State.test_flag(0x1f45)
	st = 0
	tab = 0
	focus = 0


## 0x4d02e0: 回主菜单 (模式 [0xac3dd4] = 1, 页 0); 流放名单丢弃; 设施表 / 建造格 / 资源保留
func leave() -> void:
	st = 0
	focus = 0
	tab = 0
	exiles = []
	temps = []
	if is_instance_valid(menu):
		menu.visible = true
		menu.process_mode = Node.PROCESS_MODE_INHERIT
	closed.emit()
	queue_free()


## 点 DOMO小屋 / 玄冥宮 (0x4cf4f9..): 跑事件 7480 / 7490 → 离开天书 → 0x4b2210 关主菜单 (事件在地图模式里跑)
func _leave_with_event(eid: int) -> void:
	Game.play_sound(0x21)
	var m := menu
	leave()
	if is_instance_valid(m):
		m.pending_event = eid
		m.close_menu(0)


# ---------------- 3D 场景 ----------------

func _build_world() -> void:
	var info: Dictionary = field.maps.get(str(MAP), {}) if field else {}
	var off: Array = info.get("offset", [0, 0, 0])
	_offset = Vector3(off[0], off[1], off[2])
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.size = Game.view_px()
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var fog: Array = info.get("fog", [])
	if fog.size() >= 6 and float(fog[3]) > 0:   # 0x426610(0xe1ade8): 地图头的雾 (同地图模式)
		env.fog_enabled = true
		env.fog_light_color = Color(float(fog[0]), float(fog[1]), float(fog[2]))
		env.fog_density = 0.0005
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	_world = Node3D.new()
	_vp.add_child(_world)
	var stage := Game.load_glb(str(info.get("scene", "")))
	if stage:
		_world.add_child(stage)
		if field and field.has_method("unshade"):
			field.unshade(stage, false, true)
		# 天空穹顶半径只有 50 米, 天书镜头在 80 米外俯瞰: 同苍之涛天书, 以地图中心放大 3 倍把镜头包进去 (渲染上的适配)
		for n in stage.find_children("*_backdrop", "Node3D", true, false) + stage.find_children("*_fx", "Node3D", true, false):
			(n as Node3D).scale *= 3.0
	var c3 := Camera3D.new()
	_vp.add_child(c3)
	cam = OrigCamera.new(c3, _offset * 0.01)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.flip_h = true   # 原版左手系: 水平翻转显示 (同地图 / 苍之涛天书)
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.set_meta("ui_fit_inner", true)   # 3D 画面只有界面大小 (640×480), 跟界面一起居中; 不标的话宽屏时整层不偏移、贴在左边
	_view.size = Game.ui_size()
	add_child(_view)
	_load_tris(str(info.get("wld", "")))


func _build_overlay() -> void:
	_ov_vp = SubViewport.new()
	_ov_vp.own_world_3d = true
	_ov_vp.transparent_bg = true
	_ov_vp.msaa_3d = Viewport.MSAA_4X
	_ov_vp.size = Game.view_px()
	add_child(_ov_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	_ov_vp.add_child(we)
	ov = Node3D.new()
	_ov_vp.add_child(ov)
	_ov_cam = Camera3D.new()
	_ov_vp.add_child(_ov_cam)
	_ov_view = TextureRect.new()
	_ov_view.texture = _ov_vp.get_texture()
	_ov_view.flip_h = true
	_ov_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ov_view.stretch_mode = TextureRect.STRETCH_SCALE
	_ov_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ov_view.set_meta("ui_fit_inner", true)   # 3D 画面只有界面大小 (640×480), 跟界面一起居中; 不标的话宽屏时整层不偏移、贴在左边
	_ov_view.size = Game.ui_size()
	add_child(_ov_view)


## 天书地形碰撞 (建造格 0x4d1a60 用; 世界模型 0xe122e0 +0x84 三角数组)
func _load_tris(wld: String) -> void:
	var f := FileAccess.open(Game.extracted_dir.path_join("game/collision/%s.bin" % wld), FileAccess.READ)
	if f == null:
		return
	var nt := f.get_32()
	f.get_32()
	var tri := f.get_buffer(nt * 36).to_float32_array()
	_tris.resize(nt * 3)
	for i in nt * 3:
		_tris[i] = Vector3(tri[i * 3], tri[i * 3 + 1], tri[i * 3 + 2])


## 天书坐标 → Godot 世界 (同地图: (g + offset) × 0.01)
func to_world(g: Vector3) -> Vector3:
	return (g + _offset) * 0.01


func to_game(w: Vector3) -> Vector3:
	return w / 0.01 - _offset


## 投影到界面坐标 (已水平翻转; 镜头后方返回 (850, 0))
func project(g: Vector3) -> Vector2:
	var w := to_world(g)
	var zv := -(cam.cam.global_transform.affine_inverse() * w).z
	if zv <= 0.0:
		return Vector2(850, 0)
	var p := cam.cam.unproject_position(w)
	var s := Vector2(_vp.size)
	var r := Game.ui_size()
	return Vector2((1.0 - p.x / s.x) * r.x, p.y / s.y * r.y)


## 鼠标射线 (天书坐标): [起点, 单位方向]
func mouse_ray() -> Array:
	var m := mouse()
	var s := Vector2(_vp.size)
	var r := Vector2(Game.ui_size())
	var vp := Vector2((1.0 - m.x / r.x) * s.x, m.y / r.y * s.y)
	var o := cam.cam.project_ray_origin(vp)
	var d := cam.cam.project_ray_normal(vp)
	return [to_game(o), d.normalized()]


## 界面 ACT 的 3D 模型帧 (PT 0: {model, mf, cs, pd, xb}) → 节点 (不打光; 停在 mf 帧)
func ui_model(act: int, q: int) -> Node3D:
	var f := UiAct.frames(act, q)
	if f.is_empty():
		return null
	var ex: Dictionary = (f[0] as Array)[5] if (f[0] as Array).size() > 5 else {}
	if not ex.has("model"):
		return null
	var root := Node3D.new()
	var m := Game.load_glb(str(ex.model))
	if m == null:
		return root
	if field and field.has_method("unshade"):
		field.unshade(m, false, true)
	var cs: Array = ex.get("cs", [1.0, 1.0])
	var pd: Array = ex.get("pd", [0.0, 0.0])
	var sc := Vector3(float(cs[0]), float(cs[1]), float(cs[0]))
	m.transform = Transform3D(Basis.from_scale(sc), Vector3(float(pd[0]), float(pd[1]), 0) * sc * 0.01)
	root.add_child(m)
	var aps := m.find_children("*", "AnimationPlayer", true, false)
	if aps.size():
		var ap := aps[0] as AnimationPlayer
		var names := ap.get_animation_list()
		if names.size():
			ap.play(names[0])
			ap.pause()
			var an := ap.get_animation(names[0])
			var nk := an.track_get_key_count(0) if an.get_track_count() > 0 else 1
			ap.seek(an.length * int(ex.get("mf", 0)) / maxf(nk - 1, 1.0), true)
	root.set_meta("xb", ex.get("xb", [0, 0, 0, 0, 0, 0, 0, 0]))
	return root


## 当前帧包围盒 (节点 +0x14..+0x33: min xyzw, max xyzw)
static func act_xb(act: int, q: int) -> Array:
	var f := UiAct.frames(act, q)
	if f.is_empty() or (f[0] as Array).size() < 6:
		return [0, 0, 0, 0, 0, 0, 0, 0]
	return ((f[0] as Array)[5] as Dictionary).get("xb", [0, 0, 0, 0, 0, 0, 0, 0])


## 3D 放置 (0x4dd510 / 拾取 / 标签共用, core §2.5): M = 绕 Y 转 yaw → 平移 T;
##   yaw ∈ {0, 180} (特殊表还有 −60): T = (x + bb.max.x − 750, y, z + bb.min.z); {90, 270}: T = (x + bb.max.z − 750, y, z + bb.min.x)
##   其它角度原版不设平移 (不会出现)
static func draw_origin(pos: Vector3, bb: Array, yaw: float) -> Vector3:
	var r := int(yaw)
	if r in [90, 270]:
		return Vector3(float(bb[6]) + pos.x - 750.0, pos.y, float(bb[0]) + pos.z)
	if r in [0, 180, -60]:
		return Vector3(float(bb[4]) + pos.x - 750.0, pos.y, float(bb[2]) + pos.z)
	return pos


func _node_pos(n: Dictionary) -> Vector3:
	var p: Array = n.pos
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


## 设施 / 特殊物件模型同步 (每帧; 新节点建模型, 删掉的节点释放)
func _sync_models() -> void:
	var live := {}
	for list in [State.sw4_fac, specials]:
		for n in list:
			if not n.has("_k"):
				_key_seq += 1
				n["_k"] = _key_seq
			var k := int(n._k)
			live[k] = true
			var act := int(n.get("model", 0))
			var q := int(n.get("action", 0))
			var e: Array = _n3d.get(k, [])
			if e.is_empty() or int(e[1]) != act or int(e[2]) != q:
				if not e.is_empty() and is_instance_valid(e[0]):
					(e[0] as Node).queue_free()
				var nd: Node3D = ui_model(act, q) if act != 0 else null
				if nd:
					_world.add_child(nd)
				e = [nd, act, q]
				_n3d[k] = e
			var nd2: Node3D = e[0]
			if nd2 == null:
				continue
			var bb: Array = nd2.get_meta("xb")
			var yaw := float(n.get("yaw", 0.0))
			nd2.rotation.y = deg_to_rad(-yaw)
			nd2.position = to_world(draw_origin(_node_pos(n), bb, yaw))
			nd2.visible = _world_visible()
	for k in _n3d.keys():
		if not live.has(k):
			var e: Array = _n3d[k]
			if is_instance_valid(e[0]):
				(e[0] as Node).queue_free()
			_n3d.erase(k)


## 拾取 (0x41f180): 包围盒 8 角经放置矩阵投影, 鼠标在外包矩形内、深度最近 (t 初值 1.0) 者; 先设施表再特殊表。
## 屏幕空间判定细节未确认 (core 未确认 4), 这里同苍之涛天书的做法 (矩形含两端、中心在画面内)
func pick() -> Dictionary:
	var best := {}
	var bd := 1.0
	var mx := int(mouse().x)
	var my := int(mouse().y)
	for list in [State.sw4_fac, specials]:
		for n in list:
			var e: Array = _n3d.get(int(n.get("_k", -1)), [])
			if e.is_empty() or e[0] == null:
				continue
			var r := _proj_box(e[0])
			if r.is_empty():
				continue
			var c := Vector2((r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5)
			if not (c.x > 0 and c.x < Game.ui_w() and c.y > 0 and c.y < Game.ui_h()):
				continue
			if mx < int(r[0]) or mx > int(r[2]) or my < int(r[1]) or my > int(r[3]):
				continue
			if float(r[4]) < bd:
				bd = float(r[4])
				best = n
	return best


## 节点在屏幕上的外包矩形 [x0, y0, x1, y1, 深度] (测试 / 各页用); 没有模型返回 []
func node_rect(n: Dictionary) -> Array:
	var e: Array = _n3d.get(int(n.get("_k", -1)), [])
	if e.is_empty() or e[0] == null:
		return []
	return _proj_box(e[0])


func _proj_box(nd: Node3D) -> Array:
	var bb: Array = nd.get_meta("xb")
	var c3 := cam.cam
	var inv := c3.global_transform.affine_inverse()
	var nn := 200.0
	var ff := 50000.0
	var lo := Vector2(INF, INF)
	var hi := -lo
	var zlo := INF
	var zhi := -INF
	for i in 8:
		var l := Vector3(bb[4] if i & 1 else bb[0], bb[5] if i & 2 else bb[1], bb[6] if i & 4 else bb[2])
		var w := nd.global_transform * (l * 0.01)
		var zv := -(inv * w).z * 100.0
		if zv <= 0.0:
			continue
		var sp := project(to_game(w))
		lo = lo.min(sp)
		hi = hi.max(sp)
		var zp := ff / (ff - nn) * (1.0 - nn / zv)
		zlo = minf(zlo, zp)
		zhi = maxf(zhi, zp)
	if zlo == INF:
		return []
	return [lo.x, lo.y, hi.x, hi.y, (zlo + zhi) * 0.5]


## 画 3D 城镇的条件 (0x4cfe2a..0x4cfe82)
func _world_visible() -> bool:
	return st == 0 or st == 8 or (st == 1 and tab in [0, 4]) or (st == 1 and tab == 1 and build_sub >= 1) or not panel_ok


## 0x4d1c60: 特殊物件 (同种类不重复; 编号 = 序号; z −= 50)
func _build_specials() -> void:
	specials = []
	var map_id := int(State.map_id)
	for k in [1, 2, 3, 4, 5]:
		var s: Array = SPECIALS[k]
		if not State.test_flag(int(s[1])):
			continue
		if k >= 4 and map_id in SPECIAL_NO_MAPS:
			continue
		var p: Vector3 = s[2]
		specials.append({"id": specials.size() + 1, "type": k, "special": true, "pos": [p.x, p.y, p.z - 50.0], "model": int(s[3]),
			"action": int(s[4]), "yaw": float(s[5]), "seq": int(s[6]), "rise": int(s[7]), "lv": 1, "built": 1, "placed": 1})


## 每帧: 特殊物件存续 (0x4d5600, 一次只删一个) + 機關鳶悬浮 (0x4dd81f)
func _tick_specials() -> void:
	for i in specials.size():
		var n: Dictionary = specials[i]
		if not State.test_flag(int(n.seq)):
			specials.remove_at(i)
			break
	for n in specials:
		if int(n.type) == 1:
			n.rise = int(n.rise) - 1
			n.pos[1] = float(n.pos[1]) + (0.25 if int(n.rise) < 100 else -0.25)
			if int(n.rise) <= 0:
				n.rise = 200


## 每帧 (0x4dd510): 升起动画 0x4e02d0、类型 17 浮动 (0x4e0b80; 条件同特效可见性)、删除 +0x190==0 的设施 (0x4d54e0)
func _tick_facilities() -> void:
	if _world_visible():
		for n in State.sw4_fac:
			if int(n.get("rise", 0)) > 0:   # 0x4e02d0: y += 10; 偶数 z −= 10 / 奇数 z += 10; 计数 −1
				n.pos[1] = float(n.pos[1]) + 10.0
				n.pos[2] = float(n.pos[2]) + (-10.0 if int(n.rise) % 2 == 0 else 10.0)
				n.rise = int(n.rise) - 1
				if int(n.rise) == 0 and State.test_flag(0x4c):
					run_event(76)
					State.set_flag(0x4c, false)
					Game.play_sound(0x21)
			elif int(n.cnt) != 0 and int(n.type) > 3 and panel_ok and State.test_flag(0x1f7c) and int(n.type) == 17:
				var c := int(n.get("float", -1))   # 浮动: <101 → y −= 1; 101..201 → y += 1; 到 202 → 0
				if c < 101:
					n.pos[1] = float(n.pos[1]) - 1.0
				else:
					n.pos[1] = float(n.pos[1]) + 1.0
				c += 1
				if c >= 202:
					c = 0
				n.float = c
	remove_dead()


## 0x4d54e0: 删除第一个 +0x190 == 0 的设施 (+0x1c8 == 1 时退一半造价 0x4d56d0); 之后屋舍清单重建 (0x4dc850)
func remove_dead() -> void:
	for i in State.sw4_fac.size():
		var n: Dictionary = State.sw4_fac[i]
		if int(n.built) == 0:
			if int(n.get("refund", 0)) == 1:
				Sw4Facility.refund_half(int(n.type))
			State.sw4_fac.remove_at(i)
			var hp := page("house")
			if hp and hp.has_method("rebuild"):
				hp.rebuild()
			return


# ---------------- 页 ----------------

static func page(nm: String) -> RefCounted:
	return _pages.get(nm)


## 取页对象 (没有就建): "build" / "resid" / "house" / "shop" / "array" / "dojo"
func get_page(nm: String) -> RefCounted:
	return _page(nm)


func _page(nm: String) -> RefCounted:
	if not _pages.has(nm):
		var cls: Variant = {"build": "Sw4TsBuild", "resid": "Sw4TsResid", "house": "Sw4TsHouse", "shop": "Sw4TsShop",
			"array": "Sw4TsArray", "dojo": "Sw4TsDojo"}.get(nm)
		var scr := _script_of(str(cls))
		if scr == null:
			return null
		_pages[nm] = scr.new(self)
	var p: RefCounted = _pages[nm]
	p.set("t", self)
	return p


## 按 class_name 找脚本 (页文件还没写时返回 null, 画面照常跑)
static func _script_of(cls: String) -> Script:
	if _class_of.has(cls):
		return _class_of[cls]
	var s: Script = null
	for c in ProjectSettings.get_global_class_list():
		if str(c.get("class", "")) == cls:
			s = load(str(c.path))
	_class_of[cls] = s
	return s


## 当前状态 / 分页对应的页
func cur_page() -> RefCounted:
	match st:
		1:
			match tab:
				1:
					return _page("build")
				2:
					return _page("resid")
				3:
					return _page("house")
		2, 3, 4, 5:
			return _page("shop")
		6:
			return _page("array")
		7:
			return _page("dojo")
	return null


func _page_enter(nm: String) -> void:
	var p := _page(nm)
	if p and p.has_method("enter"):
		p.enter()


## 0x4ef800: 进状态 1 分页 0 (工具栏键盘焦点)
func to_toolbar() -> void:
	focus = 1
	from_click = 0
	st = 1
	tab = 0


## 0x4f08c0(tab): 打开分页 (焦点 = 分页, 镜头注视点 / 距离改瞬切, 分页 init: 1 → 0x4d1890 / 2 → 0x4f3c50 / 3 → 0x4dc850)
func open_tab(k: int) -> void:
	focus = k
	tab = k
	cam.set_mode(0, 1)
	cam.set_mode(2, 1)
	match k:
		1:
			_page_enter("build")
		2:
			_page_enter("resid")
		3:
			_page_enter("house")


## 「面板滑入」(0x4cef5d / 0x4d5a23 / 0x4ef9xx): 两个移动器 模式 3 速度 5; 左 (−320,0)→(0,0), 右 (640,0)→(326,0); [0x52b034]=0; 音效 0x23
func slide_in() -> void:
	for mv in [lp, rp]:
		mv.mode = 3
		mv.speed = 5
	lp.setup(-320, 0, 0, 0)
	lp_goal = Vector2(0, 0)
	rp.setup(640, 0, 326, 0)
	rp_goal = Vector2(326, 0)
	panel_ok = false
	Game.play_sound(0x23)


## 「面板滑出」: 左 (0,0)→(−320,0), 右 (326,0)→(640,0); bad_goal = 0x4d58d0 的写法 (右面板目标写成 6400, 只有左面板能到位)
func slide_out(bad_goal := false) -> void:
	for mv in [lp, rp]:
		mv.mode = 3
		mv.speed = 5
	lp.setup(0, 0, -320, 0)
	lp_goal = Vector2(-320, 0)
	rp.setup(326, 0, 640, 0)
	rp_goal = Vector2(6400 if bad_goal else 640, 0)
	panel_ok = false
	Game.play_sound(0x23)


## 镜头参数块备份 (0xe13650 → 0xee1160, 0x80 字节)
func cam_backup() -> void:
	cam_bak = cam_cur.duplicate(true)


## 0x4d17d0(注视点, 俯仰, 偏航, 滚转, 距离, 距离): 改镜头并写回当前参数
func cam_set(f: Vector3, ang: Vector3, d: float) -> void:
	cam_cur = {"f": f, "ang": ang, "d": d}
	cam.set_target(f)
	cam.set_angles(ang.x, ang.y, ang.z)
	cam.set_distance(d)


## 各状态退出时 0x4d17d0(0xee11c0..0xee11dc): 用备份里的当前值恢复镜头
func cam_restore() -> void:
	if cam_bak.is_empty():
		cam_bak = cam_def.duplicate(true)
	cam_set(cam_bak.f, cam_bak.ang, cam_bak.d)


## 0x4d5a00(编号): 回 / 进状态 1 分页 3 的设施详情, 光标定位到该设施 (状态 < 2 且屋舍子页 ≠ 2 时先滑入面板)
func goto_house(id: int) -> void:
	if st < 2 and house_sub != 2:
		slide_in()
		from_click = 1
	st = 1
	tab = 3
	house_sub = 1
	var hp := _page("house")
	if hp and hp.has_method("select"):
		hp.select(id)


## 跑事件 (0x409d50: 0xab8fa0 清零, 发起者 0xff01; 天书模式下由 0x4cfd70 的角色脚本槽执行)
func run_event(eid: int) -> void:
	if field and field.has_method("run_event") and field.has_method("event_code") and field.event_code(eid).size():
		field.run_event(eid, 0xff01)


# ---------------- 文字 ----------------

## 天书字体 (0x4ce660: 细明体, 0x4187c0 字号 / 0x4189b0 写 +0x128c): 字号 → +0x128c
## 0xe12378 20/20, 0xe198d8 12/14, 0xe13b90 14/14, 0xe160e0 15/15, 0xe14e38 16/18, 0xe17388 18/18, 0xe18630 25/25。
## +0x128c 按「全角字的步进」实现 (半角取一半); 是字距还是行距各页 spec 都标了未确认
const FONT_ADV := {20: 20, 12: 14, 14: 14, 15: 15, 16: 18, 18: 18, 25: 25}


## 0x41a7b0(字体, 表面, x, y, 串, 色, flags): adv = 0 时用该字号的 +0x128c (FONT_ADV); 画完改字距的地方 (例「確定離開」18) 传 adv
static func text(ci: CanvasItem, s: String, pos: Vector2, fsz: int, col: Color, flags := 4, adv := 0, shadow := Color(0, 0, 0)) -> void:
	var a := float(adv if adv > 0 else FONT_ADV.get(fsz, fsz))
	var x := pos.x
	for ch in s:
		var half := ch.unicode_at(0) < 0x80
		Sw4Ui.tx(ci, ch, Vector2(x, pos.y), fsz, col, flags, shadow)
		x += a * 0.5 if half else a


# ---------------- 提示框 ----------------

## 0x48fa70(x, y, _, 时长, 串, _): 以 (x, y) 为中心的提示框 (同主菜单 say)
func say(text: String, x := 320, y := 240, dur := 0x64) -> void:
	_dlg.show_text(0xff01, [dur, x, y, x, y, 0, 0, 1, 0x4008], text, Color(0, 0, 0, 0.6), "")


## 0x48d080(x, y, w, h, a, b, 串, 2): 提示框; (x, y, w, h) = 框的左上角与宽高 (同选项提示框 0x465467 的参数排法, 标志 8);
## a / b (0/0、50/800 两种) 的含义未确认 (各页 spec 未确认项), b 非 0 时当作时长 (×10ms), 否则默认 0x64
func popup(text: String, x: int, y: int, w: int, h: int, _a := 0, b := 0) -> void:
	# 同苍之涛选项提示框 0x465467 的画法 (Dialog.show_prompt: 字距 2、行距 6、内缩 24); 两作参数排法相同, 黑龙内部细节未逐条核对
	_dlg.show_text(0xff01, [b if b > 0 else 0x64, x, y, x, y, 0, w, h, 8], text, Color.BLACK, "", 2, 6)
	var win = _dlg.windows.get(0xff01)
	if win:
		win.inset = Vector2(24, 24)
		win.tip_skin = true


func msg_open() -> bool:
	return not _dlg.windows.is_empty()


func msg_close() -> void:
	_dlg.close_all()


# ---------------- 输入采集 ----------------

## 0x41b530(x, y): 鼠标移到界面坐标 (测试时改调试鼠标)
func warp(p: Vector2) -> void:
	if field and field.get("_dbg_mouse_on"):
		field._dbg_mouse_ui = p
	elif _c and not OS.get_cmdline_user_args().has("--park-mouse"):
		_c.warp_mouse(p)


func mouse() -> Vector2:
	if field and field.get("_dbg_mouse_on"):
		return field._dbg_mouse_ui
	return _c.get_local_mouse_position() if _c else Vector2.ZERO


func edge(k: int) -> bool:
	return _edge.has(k)


func rep(k: int) -> bool:
	return _rep.has(k)


func held(k: int) -> bool:
	return _held.has(k)


## 左闭右开
func in_rect(x0: float, y0: float, x1: float, y1: float) -> bool:
	var m := mouse()
	return m.x >= x0 and m.y >= y0 and m.x < x1 and m.y < y1


## 开区间 (原版大量 cmp jle / jge 判定: x0 < x < x1)
func in_open(x0: float, y0: float, x1: float, y1: float) -> bool:
	var m := mouse()
	return m.x > x0 and m.y > y0 and m.x < x1 and m.y < y1


## 各页通用的鼠标移动检测 (例 0x4d5ba0 开头): 鼠标 ≠ 记下的坐标时: kb_used 为 false → 记下; 否则只清 kb_used (这一帧不记)
func mouse_moved() -> bool:
	var m := mouse()
	if Vector2i(m) == Vector2i(mrec):
		return false
	if not kb_used:
		mrec = m
	else:
		kb_used = false
	return true


## 内部键码: 字母 / 数字 = ASCII 小写 ('q' 0x71、'x' 0x78 …, 原版按字母小写判断); 方向 / Enter / Esc / 空格 / Ctrl 同主菜单
## Shift (0x41c0d0 扫描码 → 内部键表): 左 Shift (2A) = 0x80, 右 Shift (36) = 0x81 (建造页旋转用)
const K_LSHIFT := 0x80
const K_RSHIFT := 0x81


static func key_code(e: InputEventKey) -> int:
	var kc := e.keycode
	if kc >= KEY_A and kc <= KEY_Z:
		return 0x61 + (kc - KEY_A)
	if kc >= KEY_0 and kc <= KEY_9:
		return 0x30 + (kc - KEY_0)
	match kc:
		KEY_UP:
			return K_UP
		KEY_DOWN:
			return K_DOWN
		KEY_LEFT:
			return K_LEFT
		KEY_RIGHT:
			return K_RIGHT
		KEY_ENTER, KEY_KP_ENTER:
			return K_ENTER
		KEY_SPACE:
			return K_SPACE
		KEY_ESCAPE:
			return K_ESC
		KEY_CTRL:
			return K_RCTRL if e.location == KEY_LOCATION_RIGHT else K_CTRL
		KEY_SHIFT:
			return K_RSHIFT if e.location == KEY_LOCATION_RIGHT else K_LSHIFT
		KEY_HOME:
			return K_HOME
		KEY_END:
			return K_END
		KEY_PAGEUP:
			return K_PGUP
		KEY_PAGEDOWN:
			return K_PGDN
		KEY_F1:
			return 0x8a   # F1: 生产页切换说明 (tianshu_shop_swd4.gd 读 0x8a; 以前这里漏了, 按了没反应 —— PR #16 反馈)
	return -1


func _unhandled_input(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if e is InputEventKey:
		var k := key_code(e)
		if k < 0:
			return
		if e.pressed:
			if not e.echo:
				_edge[k] = true
				_held[k] = true
			_rep[k] = true
		else:
			_held.erase(k)
	elif e is InputEventMouseButton:
		var b := K_LMB if e.button_index == MOUSE_BUTTON_LEFT else (K_RMB if e.button_index == MOUSE_BUTTON_RIGHT else -1)
		if b < 0:
			if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				wheel = 1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			return
		if e.pressed:
			_edge[b] = true
			_rep[b] = true
			_held[b] = true
		else:
			_held.erase(b)


## 测试钩子: 模拟按键 (下一逻辑帧生效)
func press(k: int, hold := false) -> void:
	_edge[k] = true
	_rep[k] = true
	if hold:
		_held[k] = true
	else:
		_held.erase(k)


func release(k: int) -> void:
	_held.erase(k)


func _process(delta: float) -> void:
	if Game.cursor:
		Game.cursor.set_state(9001, cursor_q)
	_acc += delta
	while _acc >= Sw4Ui.TICK:
		_acc -= Sw4Ui.TICK
		_tick()
		_edge.clear()
		_rep.clear()
		wheel = 0
		if not is_inside_tree():
			return
	cam.tick(delta)
	_ov_cam.global_transform = cam.cam.global_transform
	_ov_cam.fov = cam.cam.fov
	_ov_cam.near = cam.cam.near
	_ov_cam.far = cam.cam.far
	_sync_models()
	_view.visible = _world_visible()
	_c.queue_redraw()
	_top.queue_redraw()


# ---------------- 逻辑帧: 输入 0x4ceae0 + 逻辑 0x4cfd70 ----------------

func _tick() -> void:
	ticks += 1
	if not State.test_flag(0x1f4f):   # 0x4ceae0: 事件进行中 (旗标 8015) 不收输入
		match st:
			0:
				_input_main()
			1:
				rdrag = false
				_input_tab()
			2, 3, 4, 5, 6, 7:
				rdrag = false
				var p := cur_page()
				if p:
					p.tick()
			8:
				rdrag = false
				_input_s8()
	if not is_inside_tree():
		return
	if st == 6:   # 0x4cfd70: 状态 6 → 0x4e2910 (鬼神阵合成能力)
		var ap := _page("array")
		if ap and ap.has_method("logic"):
			ap.logic()
	_tick_panels()
	_tick_specials()
	_tick_facilities()


## 0x4cebda: 状态 0
func _input_main() -> void:
	if State.test_flag(0x46):   # 事件 70 (教学), 本帧继续
		run_event(70)
		State.set_flag(0x46, false)
		Game.play_sound(0x21)
	if edge(K_ESC) or edge(0x71) or edge(K_CTRL) or edge(K_RCTRL):
		focus = 4
		_ask_leave()
		return
	if edge(K_RMB):
		rdrag = true
		mrec = mouse()
	elif held(K_RMB) and rdrag:
		cursor_q = 11
		var dx := mouse().x - mrec.x
		if dx > 0:
			mrec = mouse()
			_yaw_sub(4.0)
		elif dx < 0:
			mrec = mouse()
			_yaw_add(4.0)
		return
	else:
		cursor_q = 9
	if edge(K_LMB):
		_click_main()
		if not is_inside_tree() or st != 0:
			return
	if edge(K_ENTER) or edge(K_SPACE):
		to_toolbar()
		Game.play_sound(0x1e)
	if debug:
		_debug_keys()
	if held(K_LEFT):
		_yaw_add(1.0)
		cursor_q = 11
		return
	if cursor_q == 0:
		cursor_q = 9
	if held(K_RIGHT):
		_yaw_sub(1.0)
		cursor_q = 11
		return


## Esc / 分页 4: 有流放居民 → 状态 8 (默认「否」, 音效 0x1e); 否则音效 0x29 + 离开
func _ask_leave() -> void:
	if not exiles.is_empty():
		st = 8
		s8_sel = 1
		Game.play_sound(0x1e)
	else:
		Game.play_sound(0x29)
		leave()


## 偏航限制 [290,360) ∪ [0,110] (0x4ced59..): 增: 加后 110 < yaw < 290 → 110, 再 fmod 360; 减: 减后同区间 → 290, < 0 → +360
func _yaw_add(v: float) -> void:
	var y := float(cam_cur.ang.y) + v
	if y > 110.0 and y < 290.0:
		y = 110.0
	y = fmod(y, 360.0)
	_set_yaw(y)


func _yaw_sub(v: float) -> void:
	var y := float(cam_cur.ang.y) - v
	if y > 110.0 and y < 290.0:
		y = 290.0
	if y < 0.0:
		y += 360.0
	_set_yaw(y)


func _set_yaw(y: float) -> void:
	var a: Vector3 = cam_cur.ang
	cam_cur.ang = Vector3(a.x, y, a.z)
	cam.set_angles(a.x, y, a.z)


## 状态 0 左键 (0x4ceea9..): 工具栏 → 分页; 之后仍做 3D 拾取 (原版行为)
func _click_main() -> void:
	var m := mouse()
	if m.y > 0 and m.y < 30:
		for i in 4:
			if m.x > BTN_X[i] and m.x < BTN_X[i] + 30 and i + 1 != tab:
				to_toolbar()
				tab = i + 1
				open_tab(i + 1)
				if i != 3:
					slide_in()
					cam_backup()
				break
	var n := pick()
	if n.is_empty():
		return
	if not n.get("special", false):
		cur_fac = int(n.id)
		if int(n.type) <= 3:
			Game.play_sound(0x27)
		else:
			focus = 3
			goto_house(int(n.id))
			cam_backup()
			cam.set_mode(0, 1)
			cam.set_mode(2, 1)
			Game.play_sound(0x21)
		return
	match int(n.type):
		1, 2, 3:
			Game.play_sound(0x27)
		4:
			_leave_with_event(7480)
		5:
			_leave_with_event(7490)


## 调试键 (旗标 0x1f45; 正常游戏不成立)
func _debug_keys() -> void:
	if edge(0x78):   # 'x': 金錢 +1000, 木材 / 金屬 / 煤炭 +100
		State.money += 1000
		State.wood += 100
		State.metal += 100
		State.coal += 100
		Game.play_sound(0x1d)
	if edge(0x63):   # 'c': 置旗标 0x46..0x4c
		for f in range(0x46, 0x4d):
			State.set_flag(f, true)
		Game.play_sound(0x1e)


## 状态 1 公共输入 0x4ef850 (分页 0 工具栏焦点、分页 4 离开; 1/2/3 交给页)
func _input_tab() -> void:
	match tab:
		0:
			if edge(K_LMB):
				var m := mouse()
				if m.y > 0 and m.y < 30:
					for i in 4:
						if m.x > BTN_X[i] and m.x < BTN_X[i] + 30:
							to_toolbar()
							tab = i + 1
							open_tab(i + 1)
							if i != 3:
								slide_in()
								cam_backup()
							return
			if edge(K_CTRL) or edge(K_RCTRL) or edge(K_ESC) or edge(K_RMB):
				st = 0
				tab = 0
				focus = 0
				Game.play_sound(0x1f)
				return
			if edge(K_LEFT):
				focus = maxi(focus - 1, 1)
				Game.play_sound(0x21)
			if edge(K_RIGHT):
				focus = mini(focus + 1, 4)
				Game.play_sound(0x21)
			if edge(K_ENTER) or edge(K_SPACE):
				tab = focus
				if tab != 4:
					slide_in()
				cam_backup()
				open_tab(tab)
		4:
			if panel_ok:
				focus = 4
				_ask_leave()
		_:
			var p := cur_page()
			if p:
				p.tick()


## 状态 8 离开确认 (0x4efc80): 基点 (210, 230); 光标 0 是 / 1 否
func _input_s8() -> void:
	var m := mouse()
	if Vector2i(m) != Vector2i(mrec):
		if not kb_used:
			mrec = m
		else:
			kb_used = false
	if m.y > 290 and m.y < 325 and not kb_used:
		for i in 2:
			if m.x > 264 + 90 * i and m.x < 301 + 90 * i:
				if s8_sel != i:
					Game.play_sound(0x20)
				s8_sel = i
	if edge(K_CTRL) or edge(K_RCTRL) or edge(K_ESC) or edge(K_RMB):
		_s8_back()
		return
	if edge(K_ENTER) or edge(K_SPACE):
		if s8_sel == 0:
			Game.play_sound(0x29)
			leave()
		else:
			_s8_back()
		return
	if edge(K_LMB) and m.y > 290 and m.y < 325:
		if m.x > 264 and m.x < 301:
			if s8_sel == 0:
				Game.play_sound(0x29)
				leave()
			return
		if m.x > 354 and m.x < 391:
			_s8_back()
			return
	if rep(K_RIGHT):
		s8_sel = 0 if s8_sel + 1 > 1 else s8_sel + 1
		Game.play_sound(0x20)
		kb_used = true
	if rep(K_LEFT):
		s8_sel = 1 if s8_sel - 1 < 0 else s8_sel - 1
		Game.play_sound(0x20)
		kb_used = true


func _s8_back() -> void:
	st = 0
	tab = 0
	focus = 0
	Game.play_sound(0x1f)


## 面板移动器 (绘制 0x4cffd1..0x4d00ab 里更新; 这里放逻辑帧): 任一个到目标 → [0x52b034]=1; 状态 1 → [0xede818]=2;
## 状态 1 分页 3 且屋舍子页 1 → 鼠标移到 (304, 78) (0x41b530)
func _tick_panels() -> void:
	if panel_ok:
		return
	lp.tick()
	rp.tick()
	if Vector2(lp.ipos()) == lp_goal or Vector2(rp.ipos()) == rp_goal:
		panel_ok = true
		if st == 1:
			skip_draw = 2
		if st == 1 and tab == 3 and house_sub == 1:
			warp(Vector2(304, 78))


# ---------------- 绘制 0x4cfde0 ----------------

func _draw() -> void:
	var ci := _c
	var wv := _world_visible()
	if not wv and panel_ok:   # 两块面板盖满 (3D 不画), 每帧 0x4d17d0(默认注视点, (16,0,0), 默认距离)
		Sw4Ui.act(ci, UI, 3, Vector2(0, 0))
		Sw4Ui.act(ci, UI, 4, Vector2(326, 0))
		cam_set(cam_def.f, Vector3(16, 0, 0), cam_def.d)
	if not panel_ok:
		Sw4Ui.act(ci, UI, 3, Vector2(lp.ipos()))
		Sw4Ui.act(ci, UI, 4, Vector2(rp.ipos()))
	_draw_bars(ci)
	if st == 1 and panel_ok:
		if tab == 1 and build_sub == 1:   # 0x4ddc40 / 0x4ddcc0 / 0x4ddde0 放置格在跳帧检查之前画
			var bp := cur_page()
			if bp and bp.has_method("draw_place"):
				bp.draw_place(ci)
		if skip_draw > 0:
			skip_draw -= 1
			return
		var p := cur_page()
		if p:
			p.draw(ci)
	elif st >= 2 and st <= 7:
		var p := cur_page()
		if p:
			p.draw(ci)
	elif st == 8:
		_draw_s8(ci)
	if not State.test_flag(0x1f4f):
		_draw_hints(ci)


## 叠加 3D 之上的 2D: 页的可选 draw_top(ci) (原版画在模型之后的东西: 压暗层、子菜单、确认框等)
func _draw_top() -> void:
	if (st == 1 and panel_ok and skip_draw == 0) or (st >= 2 and st <= 7):
		var p := cur_page()
		if p and p.has_method("draw_top"):
			p.draw_top(_top)


## 0x4f0130 顶栏 / 底栏 (所有状态)
func _draw_bars(ci: CanvasItem) -> void:
	Sw4Ui.act(ci, UI, 0, Vector2(0, 0))
	Sw4Ui.act(ci, UI, 1, Vector2(0, 445))
	Sw4Ui.act(ci, ICONS, 1 if focus == 1 else 0, Vector2(BTN_X[0], 1))
	Sw4Ui.act(ci, ICONS, 3 if focus == 2 else 2, Vector2(BTN_X[1], 1))
	Sw4Ui.act(ci, ICONS, 5 if focus == 3 else 4, Vector2(BTN_X[2], 1))
	if focus == 4:
		Sw4Ui.act(ci, ICONS, 7, Vector2(BTN_X[3], 1))
	var pop := Sw4Facility.population()
	var vals := ["%-6d" % State.money, "%-5d" % State.metal, "%-5d" % State.wood, "%-5d" % State.coal, "%3d/%-3d" % [pop[0], pop[1]]]
	for i in 5:   # 12px 色 15 flags 1, 每个画两次 (x 与 x+1)
		text(ci, vals[i], Vector2(RES_X[i], 12), 12, Sw4Ui.pal(15), 1)
		text(ci, vals[i], Vector2(RES_X[i] + 1, 12), 12, Sw4Ui.pal(15), 1)
	if hint != "":   # 16px 色 14 描边 (50, 455)
		text(ci, hint, Vector2(50, 455), 16, Sw4Ui.pal(14), 0x10)


## 0x4d0400 / 0x4d04f0 / 0x4d0ef0: 状态 0 的 3D 悬停标签 + 工具栏 / 资源悬停提示 (其它页的 0x4dbfb0 / 0x4dc3b0 由页自己画)
func _draw_hints(ci: CanvasItem) -> void:
	var tb := st == 0 or (st == 1 and (tab == 0 or (tab == 1 and build_sub == 0) or (tab == 2 and resid_sub in [0, 2]) or (tab == 3 and house_sub == 2))) or st > 1
	if st == 0:
		var n := pick()
		if not n.is_empty():
			var sp := project(_node_pos(n))
			if not n.get("special", false):
				var t := int(n.type)
				hint = ("%s%s: %d/%d " % [Sw4Facility.type_name(t), Sw4Facility.STEMS[int(n.seq) % 22], int(n.cnt), int(n.cap)]) \
					if t < 4 or t == 16 else ("%s: %d/%d" % [Sw4Facility.type_name(t), int(n.cnt), int(n.cap)])
				text(ci, hint, Vector2(sp.x - 70, sp.y - 60), 16, Sw4Ui.pal(0), 0x10)
			else:
				hint = str(SPECIALS[int(n.type)][0])
				text(ci, hint, Vector2(sp.x - 70, sp.y - 50), 16, Sw4Ui.pal(24), 0x10)
			return
	if tb:
		_toolbar_hint()


func _toolbar_hint() -> void:
	var m := mouse()
	for i in 4:
		if m.x >= BTN_X[i] and m.x < BTN_X[i] + 25 and m.y >= 0 and m.y < 30:
			hint = BTN_HINT[i]
			return
	for i in 5:
		if m.x >= RES_X[i] - 23 and m.x < RES_X[i] - 4 and m.y >= 7 and m.y < 25:
			hint = RES_HINT[i]
			return
	hint = ""


## 0x4effc0 状态 8: 全屏半透明黑 + ACT 9925 动作 6 于 (210, 230); 15px 色 20 flags 4
func _draw_s8(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, Game.ui_size()), Color(0, 0, 0, float(0x50) / 255.0))
	Sw4Ui.act(ci, UI, 6, Vector2(210, 230))
	text(ci, "流放居民將自動驅逐", Vector2(260, 248), 15, Sw4Ui.pal(20), 4)
	text(ci, "確定離開", Vector2(290, 265), 15, Sw4Ui.pal(20), 4, 18)
	Sw4Ui.act(ci, UI, 7 if s8_sel == 0 else 8, Vector2(264, 287))
	Sw4Ui.act(ci, UI, 9 if s8_sel == 1 else 10, Vector2(355, 287))
