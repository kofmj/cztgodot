class_name FieldActor
extends Node3D
const HELD_MORPH := preload("res://scripts/held_morph.gd")
## 地图上的角色 (原版角色结构 0xaff1a8 + k*0x674): ACT 模型 + 动作 (QQ) + 路径行走 + 朝向 + 显示 / 透明度
## 模型: extracted/game/actors/act_<ACT>.json (tools/export_actors.py), 动作所在的网格组不同时切换模型节点
## 坐标一律用游戏单位 (地图 MAP 坐标), 由 field 换算到 Godot

## 逻辑帧长: 地图 1/35 秒; 战斗中 1/27 秒 (原版战斗开始 0x43fc94 把帧间隔设成 1000/27 ms, 结束 0x440907 改回 1000/35;
## 主循环 0x46e640 只有到帧才跑逻辑和 ACT 播放, 所以战斗里角色动作 / 特效 / 招式脚本都是 27 帧/秒)。由 Battle 切换
static var TICK := 1.0 / 35.0
static var PI := false   # [懒人补丁] 物理插值模式: 开启时角色位移走物理帧 + 引擎插值
var _dbg_last := Vector3.ZERO


func _enter_tree() -> void :
	PI = bool(ProjectSettings.get_setting("physics/common/physics_interpolation", false))
	if PI:
		physics_interpolation_mode = 1
		for c in get_children():
			if c is Node3D:
				(c as Node3D).physics_interpolation_mode = 1
const CLIP_TICK := 1.0 / 35.0   # GLB 动画按 35 帧/秒烘焙 (tools/export_actors.py FPS), 播放速度按 TICK 缩放
const NO_TURN_WALK := 0x200800   # 路径步进不转向 (0x46a172), 例: 木甲工房电梯 15014 上下时朝向不变
const DEFAULT_SPEED := 8.0      # 默认移动速度 [0x4e48c4] = 8.0 单位/帧 (35 帧/秒)

var field: Node                 # Field
var id := 0
var act := 0
var meta: Dictionary = {}
var _groups := {}               # 组号 → 模型节点
var _ap: AnimationPlayer
var _skel: Skeleton3D
var _cur_g := -1
var pose := 0
var pose_tick := 0.0            # 当前动作已播放的帧数
var pose_len := 1
var pose_loop := true
var event_id := 0               # 被调查时触发的事件 (set_actor_event / MAPS.DAT)
var ai := 0
var hidden := false
var facing := 0.0               # 原版角度 f: 移动方向 = (sin f, 0, −cos f) (exe 0x47c1d9)
## 角色标志 (+0x1a4): 0x1 隐藏 0x8 不画模型 (地图绘制循环 0x477fda `test flags, 9` 跳过; 迷宫里的隐形阻挡 / 机关触发角色) 0x4 不挡路
var flags := 0:
	set(v):
		flags = v
		_refresh_visible()
## (续) 标志: 0x4 不挡路 0x10 碰到触发 0x400/0x800 调查型 0x1000 不转身 0x2000/0x4000 可对话
var gpos := Vector3.ZERO        # 游戏坐标
var path: Array = []            # 待走的路径点 (游戏坐标)
var speed := DEFAULT_SPEED
var walk_pose := -1             # 行走时播放的动作 (-1 = 保持当前)
var alpha := 1.0
var _alpha_to := 1.0
var _alpha_step := 0.0
var _acc := 0.0
var is_player := false
var map_actor := false          # 地图角色表里的角色 (Field._spawn); 战斗单位 / 预览模型不是 (见 _act_frozen)
var expr_act := 0              # 表情 (set_expression 0x78): all_sys ACT 10001+ 与动作 QQ; 0 = 原脸
var expr_qq := 0
var _expr_frames: Array = []
var _expr_loop := true
var _expr_i := 0
var _expr_left := 0
var _expr_mats: Array = []      # 当前组里脸部那一格的材质 [StandardMaterial3D, 原贴图]
static var _faces: Dictionary = {}
static var _face_tex: Dictionary = {}
## ACT 指令 ER 的挂点粒子 (地图角色 0x46e05c, 绘制 0x46b10d 里调用): 动作脚本执行到 ER (动作开始、每次 VO 循环) 时把粒子号写进
## 播放器 +0xc4[slot] (这里 _er_pending), 绘制时在挂点 slot+1 上生成 (0x493634, 停止帧写 +0xf0) 并把 +0xc4[slot] 清 0;
## 之后每帧: 当前模型帧 (AP 值, +0x29e) 等于停止帧 → 停止发射且停止帧清 0 (0x4914eb, 帧 0 不比), 发射点跟着挂点移动。
## set_pose / set_act / hide_actor / set_actor_flag3 先停掉并丢弃全部句柄 (0x46e16a)。例: 「秘密寶箱」粒子 2038 = 树下的发光点 (ACT 16002 动作 5)
var _er_pending := false
var _er_ems := {}                # slot → [FxEmitter, 停止帧]
var _er_frozen: Array = []       # 被覆盖句柄后仍在发射的旧发射器 (_er_retire)
var held: Array = []            # 手持物 [物品, qq, 挂点] (set_weapon_model 0x8a); 空 = 没拿东西
var held_shown := true          # 黑龙战斗: 单位 +0x17b0 & 8 (FIGTALK 0x3c) 时不画手持武器 (SWD4 0x4535aa), 见 show_held; 苍之涛不改它
var _held_node: Node3D


func setup(f: Node, actor_id: int, act_id: int) -> void:
	field = f
	id = actor_id
	name = "actor_%d" % actor_id
	set_act(act_id)


func set_act(act_id: int) -> void:
	if act_id == act and not meta.is_empty():
		return
	act = act_id
	clear_er()   # set_act (0x14 → 0x46e16a)
	for n in _groups.values():
		n.queue_free()
	_groups.clear()
	_cur_g = -1
	meta = {}
	var p := Game.extracted_dir.path_join("game/actors/act_%d.json" % act_id)
	if Mods.has_model(act_id):   # 创意工坊自定义模型 (mod 的 models.json)
		meta = Mods.model_meta(act_id)
	elif FileAccess.file_exists(p):
		meta = JSON.parse_string(FileAccess.get_file_as_string(p))
	else:
		push_warning("缺少角色模型 ACT %d (运行 make actors)" % act_id)
	play(0, true)


func _group_node(g: int) -> Node3D:
	if _groups.has(g):
		return _groups[g]
	var grs: Array = meta.get("groups", [])
	if g < 0 or g >= grs.size():
		return null
	var n: Node3D = Mods.instantiate_model(act) if str(grs[g].glb) == "@mod" else Game.load_glb("game/actors/" + str(grs[g].glb))
	if n == null:
		return null
	add_child(n)
	field.unshade(n, false, true)   # 贴图 × 顶点色 (原版 PLY 同场景: diffuse = 顶点色; 人物全白, 地图物件 111 个有烘好的明暗)
	Enhance.light_actor(n)   # 画面增强第二档: 人物明暗 + 轮廓光 + 投影
	if str(grs[g].glb) != "@mod":
		HELD_MORPH.attach(n, "game/actors/" + str(grs[g].glb))   # 逐帧 UV 动画 (例 解封轩辕剑 ACT 4115 道具剑身光流)
	if act == EXIT_ARROW_ACT:
		_exit_arrow_style(n)
	_groups[g] = n
	_shadow_mis.clear()
	return n


## 出入口箭头 (ACT 16005) 醒目化 — 用户要求, 不是原版: 原版模型只有约 16 × 36 单位 (车芸身高约 150), 没有缩放指令,
## 远看像地上的碎片, 坡地 / 草丛里会被地面遮住。放大 EXIT_ARROW_SCALE 倍 (演员节点缩放; 模型组节点的 transform 每帧被 ACT 变换覆盖),
## 关掉深度测试并排在后面画, 地面挡不住 (代价: 房子、墙后面的箭头也会透出来)
const EXIT_ARROW_ACT := 16005
const EXIT_ARROW_SCALE := 2.5


func _exit_arrow_style(n: Node3D) -> void:
	scale = Vector3.ONE * EXIT_ARROW_SCALE
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if m.has_meta("enh_shadow"):
			m.remove_meta("enh_shadow")
		for k in m.mesh.get_surface_count():
			var mat := m.get_active_material(k)
			if mat is BaseMaterial3D:
				var sm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				sm.no_depth_test = true
				sm.render_priority = Material.RENDER_PRIORITY_MAX
				sm.next_pass = null   # 画面增强的明暗 / 轮廓光附加层还按深度测试, 会只盖住一半
				m.set_surface_override_material(k, sm)


## 播放动作 QQ (原版 set_pose 0x15): 循环与否取自 ACT 动作结尾 (VO 循环 / 2O 停在末帧)
## ACT 每帧变换 (tools/act.py xform; 原版 ACT 播放器 0x41d1e3, 绘制 0x495255 + 0x414758, 逆向确认):
##   顶点 = Ry(TR.y + 朝向)·Rx(TR.x) · (CS × v + PD × CS) + 单位位置 (列向量; 数据里有 TR.x 的行 TR.z 都是 0)
##   颜色 = OC (ARGB, 乘到贴图上); 混合 = XF & 0xF: 0 不透明 (忽略 alpha) / 1 加法 src×α + dst / 2 半透明 (0x41676c)
## 例: 嬴诗 穿迷雾 动作 61 九帧内向前位移到 550 (冲过敌人), 雷神多数动作放大 1.6 倍, 鬼魂类动作加法半透明
var _xform: Array = []
var _xf_state := ""          # 当前已套用的颜色 / 混合 (避免每帧改材质)
var tint := Color.WHITE      # 状态染色 (战斗 0x432a6a: 毒 1E A0 00 / 石化 64 64 64 / 咒封 00 BE E6), 乘在动作颜色上
var _xf_orig := {}           # 材质 → [albedo_color, transparency, blend_mode] 原值


## 黑龙: 世界地图上 ACT 51 (载具) 每次绘制把模型偏移 Y (+0x260, ACT 指令 PD 写的那一项) 覆写成 700 (0x49695e), 模型浮在离地 7 米处;
## 位置和碰撞不变 (任何 ACT 51 的角色都这样, 不只主控)。苍之涛没有
func _pd_y_override() -> float:
	if act == 51 and Game.profile.get("vehicle_acts", []).has(51) and field and field.has_method("map_flags") and field.map_flags() & 0x80:
		return 700.0
	return NAN


func _apply_xform() -> void:
	if not _groups.has(_cur_g):
		return
	var n: Node3D = _groups[_cur_g]
	var pd_y_override := _pd_y_override()
	if not is_nan(pd_y_override):
		var rw: Array = []
		for r0 in _xform:
			if int(r0[0]) <= int(pose_tick):
				rw = r0
		if rw.is_empty():
			n.transform = Transform3D(Basis(), Vector3(0, pd_y_override * 0.01, 0))
			return
	var row: Array = []
	if not _xform.is_empty():
		var f := int(pose_tick)
		row = _xform[0]
		for r in _xform:
			if int(r[0]) <= f:
				row = r
			else:
				break
	if row.is_empty():
		if n.transform != Transform3D.IDENTITY:
			n.transform = Transform3D.IDENTITY
		_set_xf_color(n, Color.WHITE, 0)
		return
	var sc := Vector3(float(row[1]), float(row[2]), float(row[3]))
	# 原版 Ry(θ) 是标准右手 Ry(−θ) (0x4135a5), 与朝向的换算一致; Rx 是标准 Rx(+θ) (0x4134d8)
	var r := Basis(Vector3.UP, deg_to_rad(-float(row[8]))) * Basis(Vector3.RIGHT, deg_to_rad(float(row[7])))
	var pd := Vector3(float(row[4]), float(row[5]) if is_nan(pd_y_override) else pd_y_override, float(row[6])) * sc * 0.01
	n.transform = Transform3D(r * Basis.from_scale(sc), r * pd)
	var xf := int(row[14]) & 0xF if row.size() > 14 else 0
	_set_xf_color(n, Color8(int(row[11]), int(row[12]), int(row[13]), int(row[10])), xf)


func set_tint(c: Color) -> void:
	if c == tint:
		return
	tint = c
	_xf_state = ""
	_apply_xform()


func _set_xf_color(n: Node3D, c: Color, xf: int) -> void:
	c = Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a)
	var key := "%s|%d" % [c.to_html(), xf]
	if key == _xf_state:
		return
	_xf_state = key
	_xf_alpha = c.a if xf in [1, 2] else 1.0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for si in m.get_surface_override_material_count():
			var sm := m.get_surface_override_material(si) as StandardMaterial3D
			if sm == null:
				continue
			if not _xf_orig.has(sm):
				_xf_orig[sm] = [sm.albedo_color, sm.transparency, sm.blend_mode]
			var o: Array = _xf_orig[sm]
			var base: Color = o[0]
			if sm.next_pass is ShaderMaterial:   # 画面增强的明暗通道跟着动作透明一起减弱
				(sm.next_pass as ShaderMaterial).set_shader_parameter("mat_alpha", c.a if xf in [1, 2] else 1.0)
			match xf:
				1:   # 加法: src × α + dst
					sm.albedo_color = Color(base.r * c.r, base.g * c.g, base.b * c.b, c.a)
					sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				2:   # 半透明
					sm.albedo_color = Color(base.r * c.r, base.g * c.g, base.b * c.b, c.a)
					sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					sm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
				_:   # 不透明: alpha 不起作用
					sm.albedo_color = Color(base.r * c.r, base.g * c.g, base.b * c.b, base.a)
					sm.transparency = o[1]
					sm.blend_mode = o[2]


## ATK wait_anim N (0x13): 定格在第 N 帧 (播放器 +0xa4 / +0xa6 都设成 N), 直到下一次 play()
var _hold := false
var _pose_wrapped := false
var _idle_next := false
var _fit := 1.0   # 动画时长 / 动作帧数时长 (创意工坊战斗模型: 自定义动画拉伸到原版动作的帧数, 见 Mods 怪物 model)


func resume_anim() -> void:
	if _hold:
		_hold = false
		if _ap:
			_ap.play()


func hold_at(frame: int) -> void:
	_hold = true
	pose_tick = float(frame)
	if _ap:
		_ap.seek(float(frame) / 35.0 * _fit, true)
		_ap.pause()


## ---- 黑龙事件指令用到的角色状态 (苍之涛不写这些, 保持默认值时行为不变) ----
## 0x16 set_anim_speed (SWD4 0x40b8d2): 动画块 +0xaa = 每走一步后多停的 tick 数 (0x43719f / 0x4382db 倒数), 即每帧显示 n+1 tick;
##   同时置 +0x7c bit0 锁定: 换动作时 0x436d60 清动画块但保留 +0xaa (0x436f41), ACT 自己的速度指令也不再覆盖 (0x43784c)
var frame_hold := 0
var _hold_lock := false
## 0xa8 play_actor_action (0x40f9f9): +0x178 = 下一个动作 | 0x8000; 非循环动作播到 2O (动画块 +0xc0 bit0, 0x4371e9) 后
##   0x4970b4 把 +0x296 换成它并写常驻表 (0x495840)。-1 = 没有
var next_pose := -1
## +0x1a8 (常驻表记录 +4, 进图 0x406d02 载入): bit0 = 事件结束 (0xffff, 0x417373) 时不清表情、不复位动作 / 朝向 (0x87 置 / 0xaa 清)
var st1a8 := 0
## +0x66d: 被交谈时置 1 并把朝向存进 +0x1ac (0x4adae2 / 0x4adaf9); 事件结束时 1 = 平滑转回、0 = 立刻转回, 其它值不转 (0x41743b)
var flag_66d := 0
var saved_facing := 0.0
## 0x6e actor_move_to: +0xb4 起的抛物线插值块 (0x4cd230), 见 start_arc
var arc: Dictionary = {}
## 黑龙 0x89 actor_path_to (0x4150cd): 路径走完时 +0x296 = 第 5 个操作数, 朝向 = 第 6 个 (第 7 个 = 1 时平滑转身) (0x494a05–0x494ad2)
var path_end_pose := -1
var path_end_facing := -1.0
var path_end_smooth := false


func set_frame_hold(n: int) -> void:
	frame_hold = maxi(n, 0)
	_hold_lock = true
	if _ap:
		_ap.speed_scale = CLIP_TICK / TICK * _fit / float(1 + frame_hold)


func play(q: int, force_loop := false) -> void:
	if OS.get_cmdline_user_args().has("--trace-play") and (id == 1 or id == 2 or id == 2020):
		print("PLAY f=%d q=%d from %s" % [Engine.get_process_frames(), q, str(get_stack().slice(1, 3).map(func(x): return "%s:%d" % [x.function, x.line]))])
	pose = q
	pose_tick = 0.0
	_pose_wrapped = false
	_idle_next = false
	_hold = false
	if not _hold_lock:
		frame_hold = 0
	var pm: Dictionary = meta.get("poses", {}).get(str(q), {})
	if pm.is_empty():
		return
	pose_len = int(pm.ticks)
	pose_loop = bool(pm.get("loop", false)) or force_loop
	_er_pending = not pm.get("er", []).is_empty()
	_xform = pm.get("xform", [])
	var g := int(pm.g)
	var n := _group_node(g)
	if n == null:
		return
	if g != _cur_g:
		for k in _groups:
			_groups[k].visible = (k == g)
		_cur_g = g
		var aps := n.find_children("*", "AnimationPlayer", true, false)
		_ap = aps[0] if aps.size() else null
		var sks := n.find_children("*", "Skeleton3D", true, false)
		_skel = sks[0] if sks.size() else null
		_attach_held()
		_apply_swaps(n, g)   # 先换成这个 ACT 的基础贴图, 表情再叠在上面 (表情还原时回到换过的贴图)
		_bind_face()
	if _ap and _ap.has_animation(str(pm.clip)):
		var anim := _ap.get_animation(str(pm.clip))
		anim.loop_mode = Animation.LOOP_LINEAR if pose_loop else Animation.LOOP_NONE
		if pose_loop:
			# glTF 的动画时长只到最后一个关键帧 ((n−1)/35 秒), 循环时最后一帧会瞬间跳回第一帧 (少一帧过渡, 每圈顿一下,
			# 例: 雷神待机 60 帧, 接缝处的位移是平常的两倍)。把时长补成完整的 n/35 秒, 最后一帧平滑过渡回第一帧
			anim.length = maxf(anim.length, float(pm.ticks) / 35.0)
		if _skel:
			_skel.reset_bone_poses()
		_fit = 1.0
		if pm.get("fit", false) and int(pm.ticks) > 0 and anim.length > 0.0:
			_fit = anim.length / (float(pm.ticks) / 35.0)
		_ap.speed_scale = CLIP_TICK / TICK * _fit / float(1 + frame_hold)
		_ap.play(str(pm.clip), 0.0)
		# 立刻套用新动作的第一帧: 否则要等下一帧才更新, 这一帧骨架停在绑定姿势 (reset_bone_poses 之后),
		# 绑定姿势和动作差很多的模型会闪一下 (例: 雷神 2020 被打 / 回待机时整个往上跳一帧)
		_ap.seek(0.0, true)
		_frozen_on = _act_frozen()
		if _frozen_on:   # 黑龙 ACT 不执行的角色: 换动作时只跑到第一帧 (见 _act_frozen)
			_ap.pause()
	_apply_xform()


## 手持物 (0x8a): 道具 ACT 第 qq 号动作的模型挂到挂点 marker 的骨骼上; marker = 0 卸下
## 模型由 tools/export_held.py 导出; 相对骨骼的基 (含导出时的 X 翻转) 见 act_*.json 各组的 marker_basis
func set_held(item: int, qq: int, marker: int) -> void:
	held = [item, qq, marker] if marker > 0 and item > 0 else []
	_attach_held()


func _attach_held() -> void:
	if is_instance_valid(_held_node):
		_held_node.get_parent().queue_free()
	_held_node = null
	if held.is_empty() or _skel == null:
		return
	var bone := -1
	for bi in _skel.get_bone_count():
		if _skel.get_bone_name(bi).begins_with("marker%d_" % int(held[2])):
			bone = bi
	if bone < 0:
		return
	var hp := "game/held/item_%d_%d.glb" % [int(held[0]), int(held[1])]
	if not FileAccess.file_exists(Game.asset_path(hp)):
		return   # 原版数据里的空槽武器 (例 5492, 部分狄族勇士的武器指向它), 没有模型
	var n := Game.load_glb(hp)
	if n == null:
		return
	var att := BoneAttachment3D.new()
	_skel.add_child(att)
	att.bone_idx = bone
	att.add_child(n)
	field.unshade(n, false, true)
	Enhance.light_actor(n)
	var grs: Array = meta.get("groups", [])
	var b: Array = [1, -1, -1]
	if _cur_g >= 0 and _cur_g < grs.size():
		b = grs[_cur_g].get("marker_basis", {}).get(str(int(held[2])), b)
	# ×100: 道具 GLB 自带 0.01 缩放, 角色骨架已缩放过
	n.transform = Transform3D(Basis.from_scale(Vector3(b[0], b[1], b[2]) * 100.0), Vector3.ZERO)
	var aps := n.find_children("*", "AnimationPlayer", true, false)
	if aps.size() and (aps[0] as AnimationPlayer).has_animation("held"):
		(aps[0] as AnimationPlayer).get_animation("held").loop_mode = Animation.LOOP_LINEAR
		(aps[0] as AnimationPlayer).play("held")
	HELD_MORPH.attach(n, hp)   # 逐帧 UV 动画 (例 解封轩辕剑 4115 剑身光流)
	n.visible = held_shown
	_held_node = n
	_shadow_mis.clear()


## 显示 / 隐藏手持物 (不卸下; 换模型组重挂时保持)
func show_held(on: bool) -> void:
	held_shown = on
	if is_instance_valid(_held_node):
		_held_node.visible = on


## 表情 (0x78, 应用于 0x46b10d): 把模型材质表第 slot 格 (脸) 的贴图换成表情 ACT 当前帧的头部贴图; act = 0 恢复
## slot: 默认 5, 角色 ACT 为 4/5/0x22/0x23 时 6, 为 10/0x28/0x2b 时 4。帧序列见 tools/export_faces.py
func set_expression(a: int, q: int) -> void:
	expr_act = a
	expr_qq = q
	_expr_frames = []
	# 黑龙 (0x4142f9 同苍之涛写 +0x4bc / +0x4be, act = 0 清 +0x428 起 0x114 字节; 绘制 0x496d13 同 0x46b38d, 只是材质格固定 5, 见 _face_slot)
	if a > 0 and Game.has_feature("faces"):
		if _faces.is_empty():
			var p := Game.extracted_dir.path_join("game/faces.json")
			if FileAccess.file_exists(p):
				_faces = JSON.parse_string(FileAccess.get_file_as_string(p))
		var e: Dictionary = _faces.get(str(a), {}).get(str(q), {})
		_expr_frames = e.get("frames", [])
		_expr_loop = bool(e.get("loop", true))
	_expr_i = 0
	_expr_left = int(_expr_frames[0][1]) if _expr_frames.size() else 0
	_apply_face()


func _face_slot() -> int:
	if Game.profile.has("face_slot"):   # 黑龙 0x496d27: 不看 ACT, 一律第 5 格
		return int(Game.profile.face_slot)
	if act in [4, 5, 0x22, 0x23]:
		return 6
	if act in [10, 0x28, 0x2b]:
		return 4
	return 5


## 按 ACT 换贴图 (MAPS.DAT 第 18 段, 0x40518e; 战斗单位 0x431182 / 0x43152a, 地图角色 0x408350 / 0x408838 建好后按 ACT 查):
## 模型材质表第 n 格换成 all_sys.act 某 ACT / QQ 的图, 绘制时每帧套用 (0x43273e / 0x46b2b9)。表在 res://data/tex_swaps.json
## (tools/export_tex_swaps.py, make tex-swaps; 发行包里带我们导出的, 玩家不用重新提取)。例: 晋兵乙 1008 第 4 / 5 格 → 青绿配色
static var _swaps: Dictionary = {}
static var _swap_tex: Dictionary = {}


func _apply_swaps(n: Node, g: int) -> void:
	if not Game.has_feature("tex_swaps"):
		return
	if _swaps.is_empty():
		_swaps = {"_": true}
		# 黑龙的表 (MAPS.DAT 第 19 段, 0x406ac7 / 查表 0x408c20) 跟提取结果走: <提取目录>/game/tex_swaps.json
		var sp: String = Game.extracted_dir.path_join(str(Game.profile.tex_swaps_file)) if Game.profile.has("tex_swaps_file") else "res://data/tex_swaps.json"
		if FileAccess.file_exists(sp):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(sp))
			if d is Dictionary:
				_swaps.merge(d)
	var rows: Array = _swaps.get(str(act), [])
	for row in rows:
		var names: Array = row[0]
		if g >= names.size() or str(names[g]) == "":
			continue
		var path := str(row[1])
		if not _swap_tex.has(path):
			_swap_tex[path] = Game.load_texture(path)
		var tex: Texture2D = _swap_tex[path]
		if tex == null:
			continue
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var m3 := mi as MeshInstance3D
			for si in m3.mesh.get_surface_count():
				var mat := m3.get_surface_override_material(si)
				if mat is StandardMaterial3D and mat.resource_name == str(names[g]):
					(mat as StandardMaterial3D).albedo_texture = tex


## 换组 (换模型) 后重新找脸部材质, 原贴图记下来以便恢复
func _bind_face() -> void:
	for e in _expr_mats:
		(e[0] as StandardMaterial3D).albedo_texture = e[1]
	_expr_mats = []
	var grs: Array = meta.get("groups", [])
	if _cur_g < 0 or _cur_g >= grs.size() or not _groups.has(_cur_g):
		return
	var name_: String = str(grs[_cur_g].get("face_mats", {}).get(str(_face_slot()), ""))
	if name_ == "":
		return
	for mi in (_groups[_cur_g] as Node).find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for si in m3.mesh.get_surface_count():
			var mat := m3.get_surface_override_material(si)
			if mat is StandardMaterial3D and mat.resource_name == name_:
				_expr_mats.append([mat, (mat as StandardMaterial3D).albedo_texture])
	_apply_face()


func _apply_face() -> void:
	var tex: Texture2D = null
	if _expr_frames.size():
		var path := str(_expr_frames[_expr_i][0])
		if not _face_tex.has(path):
			_face_tex[path] = Game.load_texture(path)
		tex = _face_tex[path]
	for e in _expr_mats:
		(e[0] as StandardMaterial3D).albedo_texture = tex if tex else e[1]


func _tick_expr() -> void:
	if _expr_frames.size() < 2:
		return
	_expr_left -= 1
	if _expr_left > 0:
		return
	if _expr_i + 1 < _expr_frames.size():
		_expr_i += 1
	elif _expr_loop:
		_expr_i = 0
	else:
		return
	_expr_left = int(_expr_frames[_expr_i][1])
	_apply_face()


## 动作音效: ACT 播放表里的 VW 标记 (第 n 帧播放音效 id), 只有看得见的角色才出声
func _pose_sounds() -> void:
	if hidden or not is_visible_in_tree():
		return
	var pm: Dictionary = meta.get("poses", {}).get(str(pose), {})
	for snd in pm.get("sounds", []):
		if int(snd[0]) == int(pose_tick):
			Game.play_sound(int(snd[1]))
			if OS.get_cmdline_user_args().has("--trace-sounds"):
				print("POSESND act=%d pose=%d sound=%d" % [act, pose, int(snd[1])])


func has_pose(q: int) -> bool:
	return meta.get("poses", {}).has(str(q))


## wait_anim (0x57): 动作播到第 frame 帧 (0 = 播完) 时为真; 循环动作 frame=0 视为一轮
func anim_reached(frame: int) -> bool:
	if _pose_wrapped:   # 循环动作已经走完一圈: 不能只看当前帧, 卡一下就错过末帧的那一拍, 又多等一圈 (电梯门关两次)
		return true
	if frame <= 0:
		return pose_tick >= pose_len - 1
	return pose_tick >= frame


## 放置 (place_actor 0x1b: 写位置后做一次贴地修正)
func set_game_pos(p: Vector3, snap := true) -> void:
	if is_player and OS.get_cmdline_user_args().has("--trace-jump") and Vector2(p.x - gpos.x, p.z - gpos.z).length() > 2000:
		print("JUMP map=%d %s -> %s from %s" % [field.map_id, str(gpos.round()), str(p.round()), str(get_stack().slice(1, 5).map(func(x): return "%s:%d" % [x.function, x.line]))])
	gpos = p
	if snap and field.has_method("free_move") and field.free_move(self):
		snap = false   # 带 0x40 的角色原版不贴地 (0x468a89), 照数据高度放
	if snap:
		var y: Variant = field.floor_at(p, p.y)
		if y != null:
			gpos.y = y
	position = field.to_world(gpos)
	if snap and field.has_method("visual_dy") and act < 15000:
		position.y += field.visual_dy(gpos) * 0.01   # 画到看得见的地面上 (碰撞面可能比画面地面高)


func set_facing(deg: float) -> void:
	if OS.get_cmdline_user_args().has("--trace-play") and id == 1:
		print("FACING f=%d %.1f -> %.1f from %s" % [Engine.get_process_frames(), facing, fposmod(deg, 360.0), str(get_stack().slice(1, 3).map(func(x): return "%s:%d" % [x.function, x.line]))])
	facing = fposmod(deg, 360.0)
	# 模型正面是局部 -Z; Godot 旋转 θ 把 -Z 转到 (−sin θ, 0, −cos θ), 要等于 (sin f, 0, −cos f) → θ = −f
	rotation.y = deg_to_rad(-facing)


## 当前动作的 XB 包围盒 [min x, y, z, max x, y, z] (ACT 播放器 +0x200; 换动作时整个结构清零, 没写 XB 就是全 0)
func xb() -> Array:
	var bb: Array = meta.get("poses", {}).get(str(pose), {}).get("bbox", [])
	return bb if bb.size() >= 6 else [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]


## 黑龙平滑转身 (事件 0x18 / 0x76 / 0x83 的 w = 1, 处理 0x40bb02 / 0x413dda / 0x4147f3): 置 +0x1a4 |= 0xc0000, 目标角度写 +0x1b4,
## 0x499a20 按最短方向定步长 ±5°; 逐帧推进 (0x4afc2f, 按逻辑帧): 转动中角色带 pose_mask 标志就保持动作 8, 转到后改回动作 0。
## 苍之涛不走这里 (转身是立即的)。步长按逻辑帧 (35 帧/秒) 未与原版帧率逐一核对
var turn_t := -1.0               # 转身目标角度 (+0x1b4); < 0 = 没在转
var _turn_mask := 0


func turn_smooth(deg: float, pose_mask: int) -> void:
	turn_t = fposmod(deg, 360.0)
	_turn_mask = pose_mask
	if flags & pose_mask and pose != 8 and has_pose(8):
		play(8)


func turning() -> bool:
	return turn_t >= 0.0


func _tick_turn() -> void:
	if turn_t < 0.0:
		return
	var diff := fposmod(turn_t - facing + 180.0, 360.0) - 180.0
	if absf(diff) <= 5.0:
		set_facing(turn_t)
		turn_t = -1.0
		if flags & _turn_mask and pose != 0:
			play(0)
		return
	set_facing(facing + signf(diff) * 5.0)


## 黑龙路径走完 (0x4949d8 起, 路径记录标志 0x80000000): 清 +0x1a4 的 0x200000 (0x494ae3, 事件 0xa0 置的「走路不转向」);
## 0x89 记的结束动作 / 朝向 (0x494a2b–0x494ad2: 标志 0x20 → +0x296 = 记录 +0x10; 0x10 → 平滑转到 +0x12, 否则直接写朝向)。苍之涛不走这里
func _path_done_swd4() -> void:
	if not State.is_swd4():
		return
	flags &= ~0x200000
	flags |= 0x20   # 0x494aff: 路径走完, ACT 交回逻辑循环每 tick 推进
	# 路径走完 0x494a05: +0x174 = 当前动作 +0x296 (标志 0x20 时为结束动作), +0x296 = 0, 这一拍不调 ACT 0x436d60, 画面不变。
	# 下一逻辑拍 0x4afec5 (同一拍里在事件 0x417ed0、路径 0x494990 之前): +0x174 ≠ 0 且无 +0x1a4 & 0x80000000 → +0x296 = +0x174, 再推进 ACT,
	# 动作原样保留。跳过还原的: 标志 0x1 (0x4afb74) / 0x4000 (0x4afebf, 可对话 NPC) / 0x80000000 → 0 号生效 = 站立。
	# 例: 韩国古墓 13007 石按钮 2219/2220 (ACT 31 动作 3, 标志 0x8E0) 下沉 100 后仍是按钮; 0 号是博浪沙投石机。主角不在此列 (操控代码 0x4ada81 另管 +0x174)
	if not is_player and pose != 0 and not flags & (0x1 | 0x4000 | 0x80000000):
		_idle_next = false
	if has_meta("path_cam"):   # 路径标志 2 (0xab): 只在路径进行中每帧设注视点 (0x49515e), 走完就不再跟
		remove_meta("path_cam")
		if field.cam and field.cam.follow == self:
			field.cam.follow = null
	if path_end_pose >= 0:
		_idle_next = false
		if pose != path_end_pose:
			play(path_end_pose)
		if path_end_smooth:
			turn_smooth(path_end_facing, 0x2000 | 0x8000)   # 0x494a83: +0x1a4 |= 0xc0000, 目标 +0x1b4, 0x499a20
		else:
			turn_t = -1.0
			set_facing(path_end_facing)   # 0x494ad2: +0x1b0 = 角度
		path_end_pose = -1


## 黑龙 0x6e actor_move_to (0x413215): 置 +0x1a4 |= 0x1000000, 块 +0xb4 = 起点 (当前位置), +0xc4 = 终点, +0xec = v0 (第 5 个操作数), +0xfc = 1.0;
## +0xe4 / +0xe8 (块 +0x30 / +0x34) 不写 (结束或碰撞时整块 0x6c 字节清零, 所以是 0); +0x110 (块 +0x5c, 已初始化) 不清 —— 移动中再下指令只换起终点
func start_arc(tgt: Vector3, v0: float) -> void:
	flags |= 0x1000000
	var keep := arc.duplicate()
	arc = keep
	arc.s = gpos
	arc.t = tgt
	arc.v = v0
	arc.g = 1.0
	if not arc.has("init"):
		arc.init = false
		arc.n = 0.0


## 每逻辑帧 (0x4afea0 → 0x4b02c0 → 0x4cd230): 第一次: vy = v0, y = 起点 y, T = 2·g·v0, T += 2·(起点 y − 终点 y)/T;
## 之后每帧 xz (连同 y) = 起点 + (终点 − 起点)·n/T (0x420300), 再 y = 上帧 y + vy, vy −= g; n += 1;
## n ≥ T 时 y ≤ 终点 y → y = 终点 y, 结束 (清 0x1000000 和整块); 否则 n −= 1 继续落。
## 没结束时原版还做一次零位移的 0x4922d0 再把 y 改回插值值 (等于不动), 这里省略
func _tick_arc() -> void:
	if not flags & 0x1000000:
		arc = {}
		return
	var s: Vector3 = arc.s
	var t: Vector3 = arc.t
	if not arc.init:
		arc.vy = float(arc.v)
		arc.y = s.y
		var tt := 2.0 * float(arc.g) * float(arc.v)
		tt = 2.0 * ((s.y - t.y) / tt) + tt
		arc.T = tt
		arc.init = true
	var out := s + (t - s) * (float(arc.n) / float(arc.T))
	var v0 := float(arc.vy)
	arc.vy = v0 - float(arc.g)
	out.y = v0 + float(arc.y)
	arc.y = out.y
	arc.n = float(arc.n) + 1.0
	var done := false
	if float(arc.n) >= float(arc.T):
		if out.y <= t.y:
			out.y = t.y
			done = true
		else:
			arc.n = float(arc.n) - 1.0
	gpos = out
	position = field.to_world(gpos)
	if done:
		flags &= ~0x1000000
		arc = {}
	elif arc.get("cam", false) and field.cam:
		field.cam.set_target(gpos + Vector3(0, 100, 0))   # 0x4b03cf: [0x55ecb8] 是这个角色 → 镜头注视点 = 位置 + (0, 100, 0) ([0x512440])


static func facing_of(d: Vector3) -> float:
	return rad_to_deg(atan2(d.x, -d.z))


static func dir_of(deg: float) -> Vector3:
	var r := deg_to_rad(deg)
	return Vector3(sin(r), 0, -cos(r))


func face_point(p: Vector3) -> void:
	var d := p - gpos
	if absf(d.x) + absf(d.z) < 0.01:
		return
	set_facing(facing_of(d))


func walk_to(p: Vector3, spd: float, pose_q := -1) -> void:
	if is_player and OS.get_cmdline_user_args().has("--trace-jump"):
		print("WALKTO map=%d %s -> %s from %s" % [field.map_id, str(gpos.round()), str(p.round()), str(get_stack().slice(1, 5).map(func(x): return "%s:%d" % [x.function, x.line]))])
	path = [p]
	speed = spd
	walk_pose = pose_q
	if State.is_swd4():
		flags &= ~0x20   # 黑龙路径开始 0x494490 (0x4944dc) 清 0x20; 走动中由移动函数推进 ACT, 走完 0x494aff 再置位
	if walk_pose >= 0 and pose != walk_pose:
		play(walk_pose)


func is_moving() -> bool:
	return not path.is_empty()


## hide_actor (0x23) / show_actor (0x24) 置 / 清的就是标志 +0x1a4 bit0: 标志里的 0x1 一起改,
## 否则开局隐藏 (记录标志带 0x1) 后被脚本显示的角色仍被调查 (0x9) / 碰撞 / 踩踏触发当成隐藏跳过 (例: 令狐国古井 2060)
func set_hidden(h: bool) -> void:
	hidden = h
	flags = (flags | 0x1) if h else (flags & ~0x1)
	if h:
		clear_er()
	_refresh_visible()


func _refresh_visible() -> void:
	visible = not hidden and not (flags & 0x8)


func fade_alpha(from: int, to: int, spd: int) -> void:
	alpha = from / 255.0
	_alpha_to = to / 255.0
	_alpha_step = maxf(spd, 1) / 255.0
	_apply_alpha()


func fading() -> bool:
	return not is_equal_approx(alpha, _alpha_to)


func _apply_alpha() -> void:
	for n in _groups.values():
		for mi in (n as Node).find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).transparency = 1.0 - alpha


## 画面增强的投影不受 transparency / 材质 alpha 影响: 隐身 (脚本淡出、动作逐帧透明) 时模型看不见了影子还在 (例 云狐旋空收招)。
## 不透明度低于一半就不投影 (原版没有投影, 这是增强档自己的规则)
var _shadow_mis: Array = []
var _xf_alpha := 1.0


func _sync_shadow() -> void:
	if _shadow_mis.is_empty():
		for mi in find_children("*", "MeshInstance3D", true, false):
			if mi.has_meta("enh_shadow"):
				_shadow_mis.append(mi)
		if _shadow_mis.is_empty():
			return
	for mi in _shadow_mis:
		if not is_instance_valid(mi):
			_shadow_mis.clear()
			return
		var g := mi as GeometryInstance3D
		var want := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if g.transparency < 0.5 and _xf_alpha >= 0.5 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if g.cast_shadow != want:
			g.cast_shadow = want


func _process(delta: float) -> void:
	if PI:
		if OS.get_cmdline_user_args().has("--trace-pi") and Engine.get_process_frames() % 4 == 0:
			var raw: Vector3 = transform.origin
			if raw.length() > 0.01:
				var itp: Vector3 = get_global_transform_interpolated().origin
				print("[PI3] raw=(%.3f,%.3f) itp=(%.3f,%.3f) phys=%d proc=%d" % [raw.x, raw.z, itp.x, itp.z, Engine.get_physics_frames(), Engine.get_process_frames()])
		return
	_adv(delta)


func _physics_process(delta: float) -> void :
	if not PI:
		return
	_adv(delta)


func _adv(delta: float) -> void :
	_acc += delta
	var ticks := int(_acc / TICK)
	_acc -= ticks * TICK
	process_actor_frame(ticks)


## 地图角色共用地图的逻辑拍, 让脚本同时移动的浮台和乘员在同一画面帧更新。
func process_actor_frame(ticks: int) -> void:
	_sync_shadow()
	# [懒人补丁] --trace-pi: 打印原始位置与插值位置的差
	if PI and OS.get_cmdline_user_args().has("--trace-pi") and not path.is_empty() and Engine.get_process_frames() % 2 == 0:
		var raw: Vector3 = transform.origin
		var itp: Vector3 = get_global_transform_interpolated().origin
		print("[PI2] raw=(%.2f,%.2f) itp=(%.2f,%.2f) phys=%d proc=%d" % [raw.x, raw.z, itp.x, itp.z, Engine.get_physics_frames(), Engine.get_process_frames()])
	# 走到终点后下一帧才回站立: 脚本 wait_move 后紧接的 set_pose 先执行 (process_frame 信号在 _process 之前), 这时就不用切了。
	# 否则多画一帧 0 号动作, 像电梯 ACT 15014 的 0 号是另一个模型, 到层时门会闪一下
	if _idle_next:
		_idle_next = false
		if pose != 0 and has_pose(0):
			play(0)
	for i in ticks:
		_tick()


func _tick() -> void:
	_tick_expr()
	_tick_turn()
	_pose_sounds()
	if _layer_ap:
		_tick_layer()
	var frz := _act_frozen()
	_sync_frozen(frz)
	if not frz:   # 黑龙: ACT 不执行的角色动作帧不走、不播完换动作、VO 不循环 (见 _act_frozen)
		if not _hold:
			pose_tick += 1.0 / float(1 + frame_hold)
		if next_pose >= 0 and not pose_loop and pose_tick >= pose_len:
			var nq := next_pose   # 黑龙 0x4970b4: 播完 (2O) → 换成 +0x178 记的动作, 并写常驻表
			next_pose = -1
			play(nq)
			State.actor_rec(id).pose = nq
		if pose_loop and pose_tick >= pose_len:
			pose_tick = 0.0
			_pose_wrapped = true
			_er_pending = not meta.get("poses", {}).get(str(pose), {}).get("er", []).is_empty()   # VO 回到动作开头, ER 再执行一次
	_tick_er()
	if not _xform.is_empty() or act == 51 or (_groups.has(_cur_g) and (_groups[_cur_g] as Node3D).transform != Transform3D.IDENTITY):
		_apply_xform()
	if not is_equal_approx(alpha, _alpha_to):
		alpha = move_toward(alpha, _alpha_to, _alpha_step)
		_apply_alpha()
	if not arc.is_empty():
		_tick_arc()
	if path.is_empty():
		return
	var tgt: Vector3 = path[0]
	# 路径步进 (0x46a086, 逆向确认): 带 0x40 (set_collision w=0) 时位移含 Y 分量 (目标 − 当前, 三维长度和速度比),
	# 再交给 0x468a89 直接位移不贴地 —— 例 昊天界电梯事件 1518: 关碰撞后同一 XZ 走到 y 8309, 车芸随升降台下到下层
	if flags & 0x40 and not flags & 0x1000000:
		var d3 := tgt - gpos
		var arrive := d3.length() <= speed
		if not arrive and not flags & NO_TURN_WALK:
			face_point(tgt)
		field._map_move(self, d3 if arrive else d3.normalized() * speed)
		if arrive:
			path.pop_front()
			if path.is_empty():
				walk_pose = -1
				_idle_next = true
				_path_done_swd4()
		return
	var d := Vector3(tgt.x - gpos.x, 0, tgt.z - gpos.z)
	if d.length() <= speed:
		set_game_pos(Vector3(tgt.x, gpos.y, tgt.z))
		path.pop_front()
		if path.is_empty():
			walk_pose = -1
			# 原版路径走完 (0x469f18, 路径标志 0x80000000): 动作 +0x296 清 0 = 站立, 并重播动画 (+0x1a4 |= 0x20)。
			# 脚本常写「set_pose 4 → walk_to → wait_move」后不再设动作 (例: 事件 12 车芸走到端木老人面前), 靠这里停下
			_idle_next = true
			_path_done_swd4()
		return
	if not flags & NO_TURN_WALK:
		face_point(tgt)
	var step := d.normalized() * speed
	var np := Vector3(gpos.x + step.x, gpos.y, gpos.z + step.z)
	var y: Variant = field.floor_at(np, gpos.y)
	if y != null:
		np.y = y
	gpos = np
	position = field.to_world(gpos)
	if field.has_method("visual_dy") and act < 15000:
		position.y += field.visual_dy(gpos) * 0.01


## 四首木甲 (单位 2024 / 2124 / 2224 / 2324, exe 0x43dba7): 武器 ACT (ObjDATA 武器编号 5474) 的第 3 号动作 = 四个头的转盘
## (80 帧, 用本体矩阵画, 变化号 v = 0/1/2/3 时转到第 1/61/21/41 帧停住, 其余时间一直转); 第 4+v 号动作 = 该头的眼光 (31 帧循环),
## 转盘停在目标帧时画在转盘模型的挂点 (0x1e,0x1f)/(0x22,0x23)/(0x24,0x25)/(0x20,0x21) 上, 缩放 3 (0x46ade2)
const LAYER_FRAME := {0: 1, 1: 61, 2: 21, 3: 41}
const LAYER_EYES := {0: [31, 32], 1: [35, 36], 2: [37, 38], 3: [33, 34]}   # 原版挂点号 +1 (导出的骨骼名同手持物挂点)
var variant := 0
var _layer_item := 0
var _layer_node: Node3D
var _layer_ap: AnimationPlayer
var _layer_skel: Skeleton3D
var _glow: Array = []   # [节点, 节点]


func set_layer(item: int) -> void:
	_layer_item = item
	if is_instance_valid(_layer_node):
		_layer_node.queue_free()
	_layer_node = null
	_layer_ap = null
	_layer_skel = null
	var hp := "game/held/item_%d_3.glb" % item
	if item <= 0 or not FileAccess.file_exists(Game.asset_path(hp)):
		return
	var n := Game.load_glb(hp)
	if n == null:
		return
	add_child(n)
	field.unshade(n)
	Enhance.light_actor(n)
	_shadow_mis.clear()
	_layer_node = n
	var aps := n.find_children("*", "AnimationPlayer", true, false)
	_layer_ap = aps[0] if aps.size() else null
	var sks := n.find_children("*", "Skeleton3D", true, false)
	_layer_skel = sks[0] if sks.size() else null
	if _layer_ap and _layer_ap.has_animation("held"):
		_layer_ap.get_animation("held").loop_mode = Animation.LOOP_LINEAR
		_layer_ap.play("held")
		_layer_ap.seek(float(LAYER_FRAME.get(variant, 1)) / 35.0, true)
		_layer_ap.pause()
	set_variant(variant)


func set_variant(v: int) -> void:
	variant = v
	for g in _glow:
		if is_instance_valid(g):
			g.queue_free()
	_glow = []
	if _layer_ap == null:
		return
	if _layer_ap.current_animation == "":
		_layer_ap.play("held")
	var hp := "game/held/item_%d_%d.glb" % [_layer_item, 4 + v]
	if not FileAccess.file_exists(Game.asset_path(hp)):
		return
	for m in LAYER_EYES.get(v, []):
		var bone := -1
		if _layer_skel:
			for bi in _layer_skel.get_bone_count():
				if _layer_skel.get_bone_name(bi).begins_with("marker%d_" % int(m)):
					bone = bi
		if bone < 0:
			continue
		var n := Game.load_glb(hp)
		if n == null:
			continue
		var att := BoneAttachment3D.new()
		_layer_skel.add_child(att)
		att.bone_idx = bone
		att.add_child(n)
		field.unshade(n)
		# 0x46ade2: 位置 = 挂点, 旋转 0, 缩放 3; 挂点骨骼带着本体缩放, 道具 GLB 自带 0.01 → 反掉骨骼的缩放再乘 3×100
		n.top_level = false
		n.transform = Transform3D(Basis.from_scale(Vector3.ONE * 300.0), Vector3.ZERO)
		var aps := n.find_children("*", "AnimationPlayer", true, false)
		if aps.size() and (aps[0] as AnimationPlayer).has_animation("held"):
			(aps[0] as AnimationPlayer).get_animation("held").loop_mode = Animation.LOOP_LINEAR
			(aps[0] as AnimationPlayer).play("held")
		HELD_MORPH.attach(n, hp)   # 眼光 5474 qq4–7 的逐帧变形
		n.visible = false
		_glow.append(n)


func _tick_layer() -> void:
	var target := int(LAYER_FRAME.get(variant, 1))
	var frame := int(roundf(_layer_ap.current_animation_position * 35.0))
	var at := frame == target
	if at:
		_layer_ap.pause()
	elif not _layer_ap.is_playing():
		_layer_ap.play("held")
	for g in _glow:
		if is_instance_valid(g):
			g.visible = at


## 黑龙: 角色标志 (+0x1a4) 没有 0x20 时, 逻辑循环 0x4afae0 不调用 ACT 播放器 0x436d60 (0x4b003d / 0x4b00e3 / 0x4b0189 `test 0x20`),
## 只在载入地图时执行一次 (0x406ef3 / 0x407387), 换动作 (play_actor_action 0xa8) 才 |= 0x20 再推进。所以 ER 只写一次 → 只建一个发射器。
## 模型帧 (+0x29e) 只由 ACT 的 AP 写 (0x4373cc, 全 exe 唯一写入点), 所以模型也停在载入那一次执行的第一帧。
## ACT 另外还会被调用的情况 (这时照常推进): 走路径时由移动函数每 tick 调 (0x4943bb / 0x494416 / 0x49442a / 0x49447e);
## 平滑转身 (+0x1a4 & 0x40000) 时逻辑循环每 tick 调 (0x4afb8f → 0x4afe7e)。
## 0x20 置位: set_act 0x14 (0x40b521) / set_pose 0x15 (0x40b780) / 0xa8 (0x40fb49) / 0x2b w≠0 (0x40da93) / 路径走完 (0x494aff);
## 清位: 路径开始 0x494490 (0x4944dc; 0x1d / 0x1e / 0x1f / 0x89 调用后又各清一次 0x40c431 / 0x40c68e / 0x40d312 / 0x4152c9) /
## 0x2b w=0 (0x40dade) / 0x7a · 0xffff 只清主角 (0x4144d5 / 0x4172a9 / 0x417640)。常驻表 +0x16 只有 0x2b 会写 → 换图回来又从记录的标志开始。
## 主角不在这里冻结: 我们的主角标志不是从常驻表来的 (_spawn_player), 由走动 / 站立代码自己播。
## 只管地图角色 (逻辑循环 0x4afae0 遍历的地图角色表); 战斗单位也用 FieldActor, 由 ATK 驱动, 不冻结。
## 例: 地上物品 ACT 30 动作 13 / 14 (605 个, 常驻表标志都没有 0x20, 如 12101 的 4032 = 0x6C4): ER (0, 108, 1) 只生成一个
## 持续发射的「水面閃爍」(帧号停在 0, 停止帧 1 等不到), 原版稳定闪烁; 以前每 tick 新建一个, 几秒就叠成白条。
## 苍之涛同样有这个判断 (0x47cc98 / 0x47cc9c `test 0x20` → 0x41d1e3), 树下发光点 16002 动作 5 (78 个没有 0x20) 原版也只建一次;
## 我们苍之涛仍是每 90 tick 重建 (停止帧 89 在动作内, 画面几乎一样), 按要求未改。模型动画是否也该停住未改 (只管 ER)。
func _act_frozen() -> bool:
	return map_actor and State.is_swd4() and not (flags & 0x20) and not is_player and path.is_empty() and turn_t < 0.0


var _frozen_on := false


## 冻结时动画播放器停在当前位置 (载入 / 换动作时 play() 已套用第一帧); 解冻 (0x20 置位、开始走路 / 转身) 从停的位置接着播
func _sync_frozen(frz: bool) -> void:
	if frz == _frozen_on:
		return
	_frozen_on = frz
	if _ap == null:
		return
	if frz:
		_ap.pause()
	elif not _hold and _ap.assigned_animation != "":
		_ap.play()


## 挂点粒子: 角色画出来时 (不隐藏) 才生成 / 检查停止 (原版只在绘制 0x46b10d 里做)
func _tick_er() -> void:
	if hidden or not is_visible_in_tree():
		return
	var pm: Dictionary = meta.get("poses", {}).get(str(pose), {})
	if _er_pending:
		_er_pending = false
		for e in pm.get("er", []):
			var em := _spawn_er(int(e[0]), int(e[1]))
			if em:
				_er_retire(int(e[0]))
				_er_ems[int(e[0])] = [em, int(e[2])]   # 同一挂点的旧句柄直接覆盖 (0x46e0cc), 不停旧的
	if _er_ems.is_empty():
		return
	var aps: Array = pm.get("aps", [])
	var fr := int(aps[mini(int(pose_tick), aps.size() - 1)]) if aps.size() else int(pose_tick)
	if _act_frozen():   # ACT 只在载入 / 换动作时跑到第一帧, 当前帧号 (+0x29e = AP) 停在第一个 AP
		fr = int(aps[0]) if aps.size() else 0
	for k in _er_ems.keys():
		var h: Array = _er_ems[k]
		if not is_instance_valid(h[0]):
			_er_ems.erase(k)
			continue
		if fr != 0 and int(h[1]) == fr:
			(h[0] as FxEmitter).emitting = false
			h[1] = 0


func _spawn_er(slot: int, pid: int) -> FxEmitter:
	if _skel == null or not Fx.load_db():
		return null
	var bone := -1
	for bi in _skel.get_bone_count():
		if _skel.get_bone_name(bi).begins_with("marker%d_" % (slot + 1)):
			bone = bi
	if bone < 0:
		return null
	var p: Dictionary = Fx._db.get("_particles", {}).get(str(pid), {})
	if p.is_empty():
		return null
	var nm := "er_%d" % slot
	var att := _skel.get_node_or_null(nm) as BoneAttachment3D   # 每轮循环都会再生成, 挂点节点复用
	if att == null:
		att = BoneAttachment3D.new()
		att.name = nm
		_skel.add_child(att)
		att.bone_idx = bone
	var em := FxEmitter.new()
	em.anchor = att
	field._world.add_child(em)
	em.setup(p, Fx._db.get(str(p.get("visual", "")), {}), Fx._dir, field._cam3d)
	return em


## 0x46e16a: 停止并丢弃全部挂点粒子 (已生成的粒子照常飞完)
## 换图时角色被 queue_free, 但 ER 粒子挂在 field._world 上 (不随角色删除): 不停掉的话会一直留在下一张图里发射
## (用户反馈: 房间地上有闪光却调查不到, 读档后正常)
func _exit_tree() -> void:
	clear_er()
	for em in _er_frozen:   # 换图: 原版 0x4688b8 → 0x493830 清空整个粒子管理器, 被覆盖的旧发射器也在这时才结束
		if is_instance_valid(em):
			(em as FxEmitter).emitting = false
	_er_frozen.clear()


## 0x46e0cc 覆盖旧句柄: 旧发射器不停、发射点冻结 (FxEmitter.freeze); 同一点同参数的合并成一个 (只为性能, 见 merge_from);
## 原版发射器个数没有上限, 合并数很大时只逐个模拟一部分、其余画平稳分布的平均场 (FxEmitter.eff_mult)
func _er_retire(slot: int) -> void:
	var h: Array = _er_ems.get(slot, [])
	if h.is_empty() or not is_instance_valid(h[0]) or not (h[0] as FxEmitter).emitting:
		return
	var old: FxEmitter = h[0]
	old.freeze()
	_er_frozen = _er_frozen.filter(func(x): return is_instance_valid(x) and (x as FxEmitter).alive())
	for f in _er_frozen:
		if (f as FxEmitter).can_merge(old):
			(f as FxEmitter).merge_from(old)
			return
	_er_frozen.append(old)


func clear_er() -> void:
	for h in _er_ems.values():
		if is_instance_valid(h[0]):
			(h[0] as FxEmitter).emitting = false
	_er_ems.clear()
