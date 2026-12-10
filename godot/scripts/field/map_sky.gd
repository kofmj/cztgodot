extends Node3D
## 地图天空 (两作共用; 黑龙 SWD4.exe、苍之涛 SWDMD_GB.EXE 都逆向确认, 流程和参数相同):
##   load_map 把 MAP/WLD<图>.MAP 头 +0x0a/+0x0c 场景 ACT / 动作、+0x0e/+0x10 天空 ACT / 动作读进地图结构:
##     黑龙 0x490800 → [0xac4e0e] / [0xac4e10]; 苍之涛 0x467901 (结构 0xa84d18) → [0xa84d1e] / [0xa84d20]。
##   地图绘制 (黑龙 0x4a8f60, 苍之涛地图帧 0x477d28), 顺序:
##     全屏黑四边形 (黑龙 0x4a909a 0x428200 z 0.99999; 苍之涛 0x477e08 0x4155b5(0,0,800,600,0,0x8000000), 标志 0x8000000 → z 0.9999) —— 没有天空的图外面就是黑的;
##     天空 ACT / 动作写进 ACT 播放器 (黑龙 0xac5150 +0x94/+0x96, 0x436d60 推进; 苍之涛 0xa85060 +0x94/+0x96 = [0xa850f4]/[0xa850f6], 0x41d1e3 推进), 有模型才画;
##     投影 (k, near 200, far 50000) (黑龙 0x4a90f4 0x4265b0; 苍之涛 0x477e65 0x414677(0,0,800,600, k [0x4e48fc], [0x4cd384] 200, [0x4cd388] 50000))
##       —— 天空用自己的远裁剪面 50000, 不受场景视距限制;
##     世界矩阵 = 平移 −[WLD+0..8] (黑龙 0x4a91e5 0x425e40; 苍之涛 0x477efa 0x4141f3, 震屏 [0xa85188]&2 的抖动也一样加) —— 和画场景 WLD 同一个 → 天空模型和 WLD 渲染坐标同一空间;
##     普通 ACT 模型绘制 (黑龙 0x4a9316 0x426710 → 0x42a6b0; 苍之涛 0x477fa9 0x414758(矩阵, 帧 +0x9e, 模型 +0x9c, 场景色 [0xa85194], XF 标志 +0x74), 与地图角色同一个函数):
##       ACT 的 PD 位移不用 (黑龙播放器 +0x5c..+0x64、苍之涛 0xa850bc..0xa850c4 全 EXE 无引用); 场景色 (事件 0x34) 也传进去;
##       逐顶点雾用这次投影的 sz (黑龙 0x423bb0 / 0x42aed4; 苍之涛 0x412d6e 取变换后顶点 +8), 雾开关 = 旗标 8081 (0x1f91);
##     换回场景投影 (near 200, far 视距) (黑龙 0x49a220; 苍之涛 0x477fb0 0x46da31, far [0x4e4900]), 之后才画角色和 WLD —— 中间没有清 Z。
##   「天空 UV 滚动」(地图索引第 5 段最后一个字 → 表 6 字节一行: 黑龙 0x407fa0 → 0x408167 [0x52e6f4]; 苍之涛 0x404bc1 → 0x404cb0 第 16 段 [0x4e8844],
##     0x477f10 起给天空模型某组 UV 每帧加) 两作数据全是 0 (苍之涛第 16 段只有结尾 0xFFFF), 不做。
##   所以天空的深度是按 far 50000 算的 sz_k = Qk(1 − 200/D), 场景按 sz_s = Qs(1 − 200/d) 和它比 (Qk = 50000/49800, Qs = F/(F−200)):
##   这里把天空每个顶点的深度写成「场景投影下 sz 相同的距离」, 深度比较、OrigFog (按深度缓冲用场景投影算雾) 都和原版一致;
##   sz 在屏幕空间线性插值, 和原版 TL 顶点的 sz 插值相同。黑四边形的 z (0.9999 / 0.99999) 只挡 D 接近 50000 的天空像素, 没做。
## 数据: maps.json 的 sky = [ACT, 动作] (tools/export_game.py; 黑龙每张图都有这一项, 苍之涛只有 14999 有 [15001, 0]),
##   模型 game/actors/act_<ACT>.json (export_actors)。

const FIELD_ACTOR := preload("res://scripts/field/field_actor.gd")
const HELD_MORPH := preload("res://scripts/held_morph.gd")
const Q_SKY := 50000.0 / (50000.0 - 200.0)

static var _sh_opaque: Shader
static var _sh_add: Shader

var _cam: Camera3D
var _mats: Array = []


static func _code(add: bool) -> String:
	return """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, %s;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_tex = true;
uniform vec4 tint : source_color = vec4(1.0);
uniform float q_scene = 1.0204;
uniform float near_g = 200.0;
uniform float alpha_cut = 0.0;
const float Q_SKY = %.9f;
void vertex() {
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * vp;
	float d = max(-vp.z * 100.0, near_g);
	float sz = Q_SKY * (1.0 - near_g / d);
	float de = near_g / max(1.0 - sz / q_scene, 1e-6);
	vec4 pe = PROJECTION_MATRIX * vec4(0.0, 0.0, -de * 0.01, 1.0);
	POSITION.z = pe.z / pe.w * POSITION.w;
}
void fragment() {
	vec4 t = has_tex ? texture(tex, UV) : vec4(1.0);
	vec3 c = COLOR.rgb;
	c = mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92), lessThan(c, vec3(0.04045)));
	ALBEDO = t.rgb * c * tint.rgb;
	%s
}
""" % ["blend_add, depth_draw_never" if add else "blend_mix, depth_draw_opaque", Q_SKY,
		"ALPHA = t.a * COLOR.a;" if add else "if (t.a < alpha_cut) { discard; }"]


## sky = maps.json 的 [ACT, 动作]; 没有模型返回 null
static func create(sky: Variant, cam: Camera3D) -> Node3D:
	if not (sky is Array) or (sky as Array).size() < 2 or int(sky[0]) <= 0:
		return null
	var p := Game.extracted_dir.path_join("game/actors/act_%d.json" % int(sky[0]))
	if not FileAccess.file_exists(p):
		push_warning("缺少天空模型 ACT %d (运行 make actors)" % int(sky[0]))
		return null
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p))
	var pm: Dictionary = meta.get("poses", {}).get(str(int(sky[1])), {})
	var grs: Array = meta.get("groups", [])
	if pm.is_empty() or int(pm.g) >= grs.size():
		return null
	var glb := "game/actors/" + str(grs[int(pm.g)].glb)
	var n: Node3D = Game.load_glb(glb)
	if n == null:
		return null
	var s = (load("res://scripts/field/map_sky.gd") as GDScript).new()
	s.name = "Sky"
	s._cam = cam
	s.add_child(n)
	s._shade(n)
	HELD_MORPH.attach(n, glb)   # 逐帧 UV 动画 (例 13001 无名山丘的天空 ACT 15007, 361 帧)
	var aps := n.find_children("*", "AnimationPlayer", true, false)
	if aps.size() and (aps[0] as AnimationPlayer).has_animation(str(pm.clip)):
		var ap := aps[0] as AnimationPlayer
		var anim := ap.get_animation(str(pm.clip))
		var loop := bool(pm.get("loop", false))
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
		if loop:
			anim.length = maxf(anim.length, float(pm.ticks) / 35.0)   # 同 FieldActor.play: 补满 n/35 秒, 接缝不跳帧
		ap.speed_scale = FIELD_ACTOR.CLIP_TICK * 35.0   # ACT 每拍一帧, 35 拍/秒 (同场景 / 角色)
		ap.play(str(pm.clip), 0.0)
		ap.seek(0.0, true)
	return s


func _shade(root: Node) -> void:
	if _sh_opaque == null:
		_sh_opaque = Shader.new()
		_sh_opaque.code = _code(false)
		_sh_add = Shader.new()
		_sh_add.code = _code(true)
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		mi.extra_cull_margin = 16384.0   # 天空在场景远裁剪面外也要画 (原版天空 far 50000)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for si in mi.mesh.get_surface_count():
			var sm := mi.get_active_material(si) as StandardMaterial3D
			var add := sm != null and sm.resource_name.ends_with("_add")
			var m := ShaderMaterial.new()
			m.shader = _sh_add if add else _sh_opaque
			var t: Texture2D = sm.albedo_texture if sm else null
			m.set_shader_parameter("has_tex", t != null)
			if t:
				m.set_shader_parameter("tex", t)
			if sm and sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				m.set_shader_parameter("alpha_cut", sm.alpha_scissor_threshold)
			mi.set_surface_override_material(si, m)
			_mats.append(m)


## 场景色 (0x34, [0xac5284]): 原版同一个值也传给天空绘制 (0x4a92f7)
func set_tint(c: Color) -> void:
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("tint", c)


func _process(_delta: float) -> void:
	if _cam == null or not is_instance_valid(_cam):
		return
	var q := _cam.far / maxf(_cam.far - _cam.near, 1e-3)
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("q_scene", q)
		(m as ShaderMaterial).set_shader_parameter("near_g", _cam.near * 100.0)
