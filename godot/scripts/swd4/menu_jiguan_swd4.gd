class_name Sw4MenuJiguan
extends RefCounted
## 黑龙主菜单「机关」页 (规格 scratchpad/mmenu/jiguan/spec.md)。页号 [0xcaf8ac] = 4, 没有 init 函数 (0x4b2977 只设页号)。
## 输入内联在 0x4b25d0 的 0x4b2fa9..0x4b3130; 绘制 0x4b4350 (0x4b3330 跳表调用)。
## 页签表 0x52abc4 / 个数 [0xcaf8d0] 在开菜单 0x4b232e..0x4b2381 建 (旗标 30/31/32 → 0/1/2, 框架 menu.mechs);
## 当前页签 [0xcaf8cc] 开菜单时不重置, 跨菜单保留 (static)。0x52abc4 初值 {0, 1, 2} (静态数据), 个数之外的格子保留旧值。

## 页签名 0x52aba8[i] → 0x516a58 / 0x516a50 / 0x516a48 (页签写「雲中塔」, 说明文字写「紫雲塔」, 原版如此)
const TAB_NAMES := ["機關鳶", "機關屋", "雲中塔"]
## 3D 模型镜头 (0x4b4350 开头设镜头对象 0xac0c38; 换算同 OrigCamera): 注视点 / 角度 (俯仰, 偏航, 滚转) / 距离, 三通道模式 1 瞬切
const CAM_F := Vector3(-200.0, 750.0, 0.0)    # 0x483970
const CAM_ANG := Vector3(10.0, 335.0, 0.0)    # 0x4839b0
const CAM_D := 4000.0                         # 0x4839f0 / 0x4c9ea0

static var cur := 0                    # [0xcaf8cc]
static var _tbl: Array = [0, 1, 2]     # 0x52abc4

var menu: MainMenuSwd4
var _vp: SubViewport
var _cam: Camera3D
var _ocam: OrigCamera
var _actor: FieldActor
var _act := -1


func _init(m: MainMenuSwd4) -> void:
	menu = m
	for i in menu.mechs.size():   # 0x4b2350: 开菜单时写的表 (框架已算出 menu.mechs)
		_tbl[i] = int(menu.mechs[i])


func _count() -> int:   # [0xcaf8d0]
	return menu.mechs.size()


# ---------------- 输入 (0x4b2fa9..0x4b3130) ----------------

func tick() -> void:
	# 1. 取消: 回指令页, 无音效, 本帧继续往下
	if menu.rep(MainMenuSwd4.K_RMB) or menu.rep(MainMenuSwd4.K_CTRL) or menu.rep(MainMenuSwd4.K_ESC):
		_free_3d()
		menu.page = 0
		menu.sub = null
	var n := _count()
	if n == 0:
		return
	# 3. 鼠标: x ∈ [125, 225 + 100i)、y ∈ [10, 34) (左界固定, 第一个命中) 且左键按下 → 换页签, 直接结束输入
	for i in n:
		if menu.in_rect(125, 10, 225 + 100 * i, 34):
			if menu.edge(MainMenuSwd4.K_LMB):
				Game.play_sound(0x131)
				cur = i
				return
			break
	# 4/5. ← → (连发)
	if menu.rep(MainMenuSwd4.K_LEFT):
		Game.play_sound(0x131)
		cur -= 1
		if cur < 0:
			cur = n - 1
	if menu.rep(MainMenuSwd4.K_RIGHT):
		Game.play_sound(0x131)
		cur += 1
		if cur >= n:
			cur = 0


func on_leave() -> void:
	_free_3d()


func on_close() -> void:
	_free_3d()


# ---------------- 绘制 0x4b4350 ----------------

func draw(ci: CanvasItem) -> void:
	menu.select_mode = false
	var n := _count()
	# 2. 页签文字: 20px, 影子色 = 色 15 (0x418a10), (125+100i, 10) 与 (124+100i, 10) 各画一次, 色 15, flags 1
	var c15 := Sw4Ui.pal(15)
	for i in n:
		var s: String = TAB_NAMES[int(_tbl[i])]
		Sw4Ui.tx(ci, s, Vector2(125 + 100 * i, 10), Sw4Ui.F20, c15, 1, c15)
		Sw4Ui.tx(ci, s, Vector2(124 + 100 * i, 10), Sw4Ui.F20, c15, 1, c15)
	# 3. 光棒 0x49a9e0(118 + 100·cur, 4, 90, 30, 0x64ffffff)
	if n != 0:
		Sw4Ui.glow(ci, Rect2(118 + 100 * cur, 4, 90, 30))
	# 4. 显示条件: 旗标 idx+5 (5/6/7, 意义未确认) 或 idx+30
	var idx := int(_tbl[clampi(cur, 0, 2)])
	if State.test_flag(idx + 5) or State.test_flag(idx + 30):
		_draw_model(ci, idx + 46)                      # a. ACT idx+46 动作 0, 世界原点
		Sw4Ui.act(ci, 9040, 0, Vector2(90, 345))       # b. 详细说明框
		Sw4Ui.para(ci, _desc(idx + 46), Vector2(105, 350), 4, 440, 26)   # c. Name.gll[idx+46] (0x409590)


func _desc(n: int) -> String:
	if menu.field and menu.field.has_method("person_name"):
		return str(menu.field.person_name(n))
	return ""


## 3D 模型 (0xcb17a0: +0x94 ACT, +0x96 动作 0; 0x436d60 推进, 0x4964c0 画): 不缩放、不转、放在世界原点; 镜头固定 (见常量)。
## 用独立的 SubViewport 画 (与地图镜头互不影响), 原版左手系 → 画面水平翻转贴到界面上。
## 投影焦距沿用地图镜头当前的 k (原版本页不设, 未确认实际值); 镜头参数原版下一帧才生效 (首帧差异不做)。
## ACT 46 (機關鳶) 还没导出 (out/…/game/actors/ 只有 47、48): 没有模型文件时不画 (占位)
func _draw_model(ci: CanvasItem, act: int) -> void:
	_ensure_3d()
	if act != _act:
		_act = act
		if is_instance_valid(_actor):
			_actor.queue_free()
		_actor = null
		if FileAccess.file_exists(Game.extracted_dir.path_join("game/actors/act_%d.json" % act)) or Mods.has_model(act):
			_actor = FieldActor.new()
			_vp.add_child(_actor)
			_actor.setup(menu.field, act, act)
			_actor.play(0, true)
			_actor.position = Vector3.ZERO
			_actor.rotation = Vector3.ZERO
	if _actor == null:
		return
	var sz := Game.ui_size()
	ci.draw_set_transform(Vector2(sz.x, 0), 0, Vector2(-1, 1))
	ci.draw_texture_rect(_vp.get_texture(), Rect2(Vector2.ZERO, sz), false)
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _ensure_3d() -> void:
	if is_instance_valid(_vp):
		return
	_vp = SubViewport.new()
	_vp.size = Vector2i(Game.ui_size() * 2.0)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	menu.add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_vp.add_child(env)
	_cam = Camera3D.new()
	_vp.add_child(_cam)
	_cam.current = true
	_ocam = OrigCamera.new(_cam, Vector3.ZERO)
	var fc: Variant = menu.field.get("cam") if menu.field else null
	if fc is OrigCamera:
		_ocam.zoom_kt = (fc as OrigCamera).zoom_k
		_ocam.view_dist = (fc as OrigCamera).view_dist
	for ch in 3:   # 0x483620 / 0x483680 / 0x4836e0 (1): 瞬切
		_ocam.set_mode(ch, 1)
	_ocam.set_target(CAM_F)
	_ocam.set_angles(CAM_ANG.x, CAM_ANG.y, CAM_ANG.z)
	_ocam.set_distance(CAM_D)
	_ocam.snap()
	_act = -1


func _free_3d() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_actor = null
	_act = -1
