class_name FxModelBatch
extends RefCounted
## 模型外观粒子的批量绘制 (只改绘制方式; 粒子的生成 / 寿命 / 运动 / 数量都还在 FxEmitter 里, 一点没动)
##
## 以前: 每个粒子一个 Fx 节点 (整套 GLB 复制 + AnimationPlayer 逐帧 seek + 每面一份材质), 几千个粒子就是几千个节点 / 绘制调用
## (黑龙 12115「水面閃爍」粒子 108 按原版规则累积到两三千个, 帧率掉到 1–2)。
## 现在: 把外观动作每个 tick 的样子预先算好 (直接用 Fx._apply 把模板摆到该 tick, 读出蒙皮后的顶点 / UV), 存成顶点动画贴图;
## 每个发射器、外观的每个面一个 MultiMesh, 逐粒子只写 实例变换 (= Fx 节点世界变换 × 该 tick 的 xf) / 颜色 (tint) / tick 号。
##
## 逐项对应 Fx 的做法 (fx.gd):
##   - tick: 粒子 Fx 不在生成那一帧 _process (Godot 新加的子节点下一帧才处理) → 生成帧显示 Fx.spawn 里 _apply(0) 的样子:
##     粒子颜色 / 尺寸还是默认 (白, 0), 也没做 _billboard; 之后每帧 t += delta, tick = int(t / TICK), 到头 fmod 回绕 (Fx._process 的 particle 分支)
##   - 变换: Fx 节点 = (自转 basis 或单位阵, 粒子位置); 模型根 = xf (rot / scale + 粒子尺寸 / offset, Fx._apply); 根以下的节点链和骨骼姿势烘进贴图
##   - 公告板骨骼 (Fx._billboard, 原版 0x416a07): 骨骼全局姿势 = (相机 basis, 原平移), 子骨骼随之; 顶点 = A + CB·L (CB 只在着色器里乘),
##     A / L 按 tick 烘焙, 根到网格的 basis 也按 tick 存
##   - 颜色: tint = 轨道颜色 × particle_mod, 片元 = 贴图 × vc(顶点色) × 顶点 alpha × tint.rgb × tint.a × boost (tint 预乘后放 INSTANCE_CUSTOM) (同 Fx._make_shader 的加法版)
##   - 混合: 只批量 所有面在所有 tick 都是混合模式 1 (加法, SRCALPHA,ONE) 的外观 —— 加法与绘制顺序无关, 合批不改结果;
##     普通混合 (2) / 乘法 (4, 8) / 不透明 (0) 的外观以及其他不支持的结构 (见 _bake 里的检查) 照旧每粒子一个 Fx
##
## 调试: --fx-no-batch 关掉批量 (对比用); --trace-fx-batch 打印每个外观是否批量及原因

static var _cache := {}       # "外观|有无相机" → FxModelBatch, 不能批量时存 null
static var _shader: Shader

var key := ""
var ticks := 1
var parts: Array = []         # 每个面: {mesh: ArrayMesh, tex: Texture2D, vat: ImageTexture, pbt: ImageTexture}
var tick_tint: Array = []     # 每 tick 轨道颜色 (未乘 particle_mod)
var tick_sc: Array = []
var tick_rot: Array = []      # Basis
var tick_off: Array = []      # Vector3 (已乘 U 前的 (x, y, −z))
var reason := ""
var bound := AABB()           # 所有面网格包围盒的并 (模型根空间), 发射器据此给 MultiMeshInstance3D 设 custom_aabb


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--fx-no-batch")


static func clear() -> void:
	_cache.clear()


static func get_batch(vis_key: String, use_cam: bool, host: Node) -> FxModelBatch:
	var ck := "%s|%d" % [vis_key, int(use_cam)]
	if _cache.has(ck):
		return _cache[ck]
	var b := FxModelBatch.new()
	b.key = vis_key
	var ok := b._bake(use_cam, host)
	if OS.get_cmdline_user_args().has("--trace-fx-batch"):
		print("FXBATCH %s cam=%d %s" % [vis_key, int(use_cam), "ok parts=%d ticks=%d" % [b.parts.size(), b.ticks] if ok else "fallback: " + b.reason])
	_cache[ck] = b if ok else null
	return _cache[ck]


func _fail(why: String) -> bool:
	reason = why
	return false


## 用真的 Fx 把外观逐 tick 摆好 (_apply), 读出每个面的顶点。row = tick (0..ticks−1), 另加 row = ticks: 生成帧 (tick 0、不做公告板)
func _bake(use_cam: bool, host: Node) -> bool:
	if not Fx.has(key):
		return _fail("no fx")
	var d: Dictionary = Fx._db[key]
	if d.get("kind", "") != "model":
		return _fail("not model")
	ticks = maxi(int(d.get("ticks", 1)), 1)
	var fx := Fx.spawn(host, key, Vector3.ZERO, Basis(), null, Callable(), true)
	if fx == null:
		return _fail("spawn")
	fx.set_process(false)
	var ok := _bake_fx(fx, use_cam)
	host.remove_child(fx)
	fx.free()
	return ok


func _bake_fx(fx: Fx, use_cam: bool) -> bool:
	if fx._models.is_empty():
		return _fail("no models")
	# 面列表 (按 FR → 网格 → 面), 每面每 row 的数据
	var surfs: Array = []
	for fr in fx._models:
		var e: Dictionary = fx._models[fr]
		for sf in e.surfs:
			var mi := sf.mi as MeshInstance3D
			if mi.mesh.get_blend_shape_count() > 0 and not e.has("morph_frames"):
				return _fail("blend shapes")
			surfs.append({"fr": fr, "e": e, "sf": sf, "rows": []})
	for row in ticks + 1:
		var t := 0 if row == ticks else row
		fx._apply(t)
		var fr_now := str(int(fx._track("fr", t, 0)))
		var col: Array = fx._track("color", t, [255, 255, 255, 255])
		if row < ticks:
			tick_tint.append(Color(col[1] / 255.0, col[2] / 255.0, col[3] / 255.0, col[0] / 255.0))
			var sc: Array = fx._track("scale", t, [1, 1, 1])
			var rot: Array = fx._track("rot", t, [0, 0, 0])
			var off: Array = fx._track("offset", t, [0, 0, 0])
			tick_sc.append(Vector3(sc[0], sc[1], sc[2]))
			tick_rot.append(Basis.from_euler(Vector3(deg_to_rad(rot[0]), deg_to_rad(rot[1]), deg_to_rad(rot[2]))))
			tick_off.append(Vector3(off[0], off[1], -off[2]))
		for s in surfs:
			var sf: Dictionary = s.sf
			if int(sf.mode) != 1:
				return _fail("blend mode %d" % int(sf.mode))
			var mi := sf.mi as MeshInstance3D
			for bi in mi.get_blend_shape_count():
				if mi.get_blend_shape_value(bi) != 0.0:
					return _fail("blend shape weight")
			var r: Variant = _bake_surface(s, mi, int(sf.s), use_cam and row < ticks)
			if r == null:
				return false
			r.vis = 1.0 if s.fr == fr_now else 0.0
			s.rows.append(r)
	for s in surfs:
		var part: Variant = _build_part(s)
		if part == null:
			return false
		bound = (part.mesh as ArrayMesh).custom_aabb if parts.is_empty() else bound.merge((part.mesh as ArrayMesh).custom_aabb)
		parts.append(part)
	return true


## 一面在当前姿势下: 每顶点 Q (模型根空间, 不含 CB 项) / L (网格空间, 乘 CB 的部分) / UV, 外加 根 → 网格 的 basis
func _bake_surface(s: Dictionary, mi: MeshInstance3D, si: int, bb_on: bool) -> Variant:
	var e: Dictionary = s.e
	var root: Node3D = e.node
	# 根 (e.node, 其 transform = xf, 由实例变换给出) 以下到网格的节点链
	var chain := Transform3D()
	var nd: Node = mi
	while nd != root:
		if nd == null or not (nd is Node3D):
			_fail("chain")
			return null
		chain = (nd as Node3D).transform * chain
		nd = nd.get_parent()
	var arr := mi.mesh.surface_get_arrays(si)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: Variant = arr[Mesh.ARRAY_TEX_UV]
	var cols: Variant = arr[Mesh.ARRAY_COLOR]
	var bones: Variant = arr[Mesh.ARRAY_BONES]
	var wts: Variant = arr[Mesh.ARRAY_WEIGHTS]
	var n := vs.size()
	var q := PackedVector3Array()
	var l := PackedVector3Array()
	q.resize(n)
	l.resize(n)
	var skel: Skeleton3D = null
	if bones != null and wts != null and (bones as PackedInt32Array).size() > 0:
		if mi.skin == null:
			_fail("skin null")
			return null
		skel = mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if skel == null:
			_fail("skeleton")
			return null
		# Godot 蒙皮: 世界 = 网格节点全局 × Σ w·(骨骼全局姿势 × 绑定姿势)·v; 网格节点不在骨架原点时 (要不要乘网格相对骨架的变换) 没核对, 不批量
		if not mi.transform.is_equal_approx(Transform3D()) or mi.get_parent() != skel:
			_fail("mesh not at skeleton")
			return null
	if skel == null:
		for i in n:
			q[i] = chain * vs[i]
			l[i] = Vector3.ZERO
	else:
		var bb: Array = e.bb if bb_on else []
		# 骨骼全局姿势: 常量 [false, Transform3D] 或 CB 形式 [true, Bm: Basis, bv: Vector3, ov: Vector3] = (CB·Bm, CB·bv + ov)
		var forms := {}
		for b in skel.get_bone_count():
			if _bone_form(skel, b, bb, forms) == null:
				_fail("billboard bone under billboard / scaled parent")
				return null
		var skin := mi.skin
		var bind_bone: Array = []
		var bind_pose: Array = []
		for j in skin.get_bind_count():
			var bn := skin.get_bind_name(j)
			var b := skel.find_bone(bn) if bn != "" else skin.get_bind_bone(j)
			if b < 0:
				_fail("bind bone")
				return null
			bind_bone.append(b)
			bind_pose.append(skin.get_bind_pose(j))
		var bi: PackedInt32Array = bones
		var bw: PackedFloat32Array = wts
		var nw := bi.size() / n
		for i in n:
			var a := Vector3.ZERO
			var lv := Vector3.ZERO
			for k in nw:
				var w := bw[i * nw + k]
				if w == 0.0:
					continue
				var j := bi[i * nw + k]
				var u: Vector3 = bind_pose[j] * vs[i]
				var f: Array = forms[bind_bone[j]]
				if f[0]:
					lv += w * ((f[1] as Basis) * u + (f[2] as Vector3))
					a += w * (f[3] as Vector3)
				else:
					a += w * ((f[1] as Transform3D) * u)
			q[i] = chain * a
			l[i] = lv
	var uv := PackedVector2Array()
	uv.resize(n)
	if uvs != null and (uvs as PackedVector2Array).size() == n:
		uv = uvs
	var cl := PackedColorArray()
	cl.resize(n)
	cl.fill(Color(1, 1, 1, 1))
	if cols != null and (cols as PackedColorArray).size() == n:
		cl = cols
	return {"q": q, "l": l, "uv": uv, "col": cl, "pb": chain.basis, "idx": arr[Mesh.ARRAY_INDEX], "vis": 1.0}


## 骨骼 b 的全局姿势形式 (见 _bake_surface)。Fx._billboard 对 e.bb 的骨骼 set_bone_global_pose((CB, 原平移)), 子骨骼局部姿势不变。
## 公告板骨骼的祖先也是公告板骨骼, 或父骨骼全局 basis 不是正交 (Godot 存局部姿势时拆成 四元数 + 缩放, 有剪切会丢) 时返回 null
func _bone_form(skel: Skeleton3D, b: int, bb: Array, forms: Dictionary) -> Variant:
	if forms.has(b):
		return forms[b]
	var par := skel.get_bone_parent(b)
	var pf: Variant = null
	if par >= 0:
		pf = _bone_form(skel, par, bb, forms)
		if pf == null:
			return null
	var f: Array
	if b in bb:
		if pf != null and (pf[0] or not _orthonormal((pf[1] as Transform3D).basis)):
			return null
		f = [true, Basis(), Vector3.ZERO, skel.get_bone_global_pose(b).origin]
	elif pf != null and pf[0]:
		var lp := skel.get_bone_pose(b)
		f = [true, (pf[1] as Basis) * lp.basis, (pf[1] as Basis) * lp.origin + (pf[2] as Vector3), pf[3]]
	else:
		f = [false, skel.get_bone_global_pose(b)]
	forms[b] = f
	return f


static func _orthonormal(m: Basis) -> bool:
	return m.orthonormalized().is_equal_approx(m)


func _build_part(s: Dictionary) -> Variant:
	var rows: Array = s.rows
	var n: int = (rows[0].q as PackedVector3Array).size()
	if n == 0 or n > 16384 or rows.size() * 2 + 1 > 16384:
		_fail("size")
		return null
	var idx: Variant = rows[0].idx
	for r in rows:
		if (r.q as PackedVector3Array).size() != n or (r.idx == null) != (idx == null) \
				or (idx != null and (r.idx as PackedInt32Array) != (idx as PackedInt32Array)):
			_fail("topology changes")
			return null
	# 顶点动画贴图: 宽 = 顶点数, 每 row 两行 (Q.xyz + u, L.xyz + v), 最后一行顶点色
	var h := rows.size() * 2 + 1
	var fa := PackedFloat32Array()
	fa.resize(n * h * 4)
	var aabb := AABB()
	var first := true
	for ri in rows.size():
		var r: Dictionary = rows[ri]
		var q: PackedVector3Array = r.q
		var l: PackedVector3Array = r.l
		var uv: PackedVector2Array = r.uv
		var pb: Basis = r.pb
		var ext := pb.x.length() + pb.y.length() + pb.z.length()
		for i in n:
			var o := ((ri * 2) * n + i) * 4
			fa[o] = q[i].x
			fa[o + 1] = q[i].y
			fa[o + 2] = q[i].z
			fa[o + 3] = uv[i].x
			o += n * 4
			fa[o] = l[i].x
			fa[o + 1] = l[i].y
			fa[o + 2] = l[i].z
			fa[o + 3] = uv[i].y
			if float(r.vis) > 0.0:
				var rad := l[i].length() * ext
				var bx := AABB(q[i] - Vector3.ONE * rad, Vector3.ONE * rad * 2.0)
				aabb = bx if first else aabb.merge(bx)
				first = false
	var cl: PackedColorArray = rows[0].col
	for i in n:
		var o := ((h - 1) * n + i) * 4
		fa[o] = cl[i].r
		fa[o + 1] = cl[i].g
		fa[o + 2] = cl[i].b
		fa[o + 3] = cl[i].a
	var vat := ImageTexture.create_from_image(Image.create_from_data(n, h, false, Image.FORMAT_RGBAF, fa.to_byte_array()))
	# 每 row: 根 → 网格 basis 三列 + (可见, 0, 0, 0)
	var pa := PackedFloat32Array()
	pa.resize(4 * rows.size() * 4)
	for ri in rows.size():
		var pb: Basis = rows[ri].pb
		var cs := [pb.x, pb.y, pb.z]
		for c in 3:
			var o := (ri * 4 + c) * 4
			pa[o] = cs[c].x
			pa[o + 1] = cs[c].y
			pa[o + 2] = cs[c].z
		pa[(ri * 4 + 3) * 4] = float(rows[ri].vis)
	var pbt := ImageTexture.create_from_image(Image.create_from_data(4, rows.size(), false, Image.FORMAT_RGBAF, pa.to_byte_array()))
	var ma := []
	ma.resize(Mesh.ARRAY_MAX)
	ma[Mesh.ARRAY_VERTEX] = rows[0].q
	ma[Mesh.ARRAY_TEX_UV] = rows[0].uv
	var white := PackedColorArray()
	white.resize(n)
	white.fill(Color(1, 1, 1, 1))
	ma[Mesh.ARRAY_COLOR] = white
	if idx != null:
		ma[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ma)
	mesh.custom_aabb = aabb.grow(0.001)
	return {"mesh": mesh, "tex": s.sf.tex, "vat": vat, "pbt": pbt}


static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform;
uniform sampler2D tex : source_color, filter_linear, repeat_enable;
uniform highp sampler2D vat : filter_nearest;
uniform highp sampler2D pbt : filter_nearest;
uniform int rows = 1;
uniform float boost = 1.0;
varying vec4 vcol;
varying vec3 tint;   // tint.rgb × tint.a (片元只用到这个乘积)
// 同 Fx._make_shader("blend_add"): 顶点色按 sRGB 解码再乘
vec3 vc(vec3 s) { return mix(s / 12.92, pow((s + 0.055) / 1.055, vec3(2.4)), step(0.04045, s)); }
void vertex() {
	int t = int(INSTANCE_CUSTOM.a + 0.5);
	tint = INSTANCE_CUSTOM.rgb;
	int v = VERTEX_ID;
	vec4 a = texelFetch(vat, ivec2(v, t * 2), 0);
	vec4 l = texelFetch(vat, ivec2(v, t * 2 + 1), 0);
	vcol = texelFetch(vat, ivec2(v, rows * 2), 0);
	mat3 pb = mat3(texelFetch(pbt, ivec2(0, t), 0).xyz, texelFetch(pbt, ivec2(1, t), 0).xyz, texelFetch(pbt, ivec2(2, t), 0).xyz);
	float vis = texelFetch(pbt, ivec2(3, t), 0).x;
	// 公告板骨骼: 骨骼 basis = 相机 basis (Fx._billboard 的 cam.global_transform.basis)
	vec3 p = (a.xyz + pb * (mat3(INV_VIEW_MATRIX) * l.xyz)) * vis;
	UV = vec2(a.w, l.w);
	VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz * 0.995;
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * vc(vcol.rgb) * vcol.a * tint * boost;
}
"""
	return _shader


## 给一个发射器建绘制节点 (每面一个 MultiMeshInstance3D, top_level, 实例变换即世界变换)
func make_nodes(parent: Node) -> Array:
	var out: Array = []
	for part in parts:
		var mmi := MultiMeshInstance3D.new()
		mmi.top_level = true
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = part.mesh
		mm.instance_count = 0
		mmi.multimesh = mm
		var mat := ShaderMaterial.new()
		mat.shader = shader()
		mat.set_shader_parameter("tex", part.tex)
		mat.set_shader_parameter("vat", part.vat)
		mat.set_shader_parameter("pbt", part.pbt)
		mat.set_shader_parameter("rows", ticks + 1)
		mat.set_shader_parameter("boost", Enhance.fx_boost())
		mmi.material_override = mat
		parent.add_child(mmi)
		mmi.global_transform = Transform3D()
		out.append(mmi)
	return out


## 写一个实例 (buffer 布局: 3×4 变换按行, 自定义 4 = (tint.rgb × tint.a, row))。g = Fx 节点世界变换, row = tick 或 ticks (生成帧)
func write(buf: PackedFloat32Array, i: int, g: Transform3D, tick: int, row: int, mod: Color, psize: float) -> Transform3D:
	var sv: Vector3 = tick_sc[tick] + Vector3.ONE * psize
	var rb: Basis = tick_rot[tick]
	var m := g * Transform3D(rb * Basis.from_scale(sv), rb * (tick_off[tick] * Fx.U * sv))
	# Fx 是把 tint 当 Color 设给 vec4 uniform (Fx._apply → set_shader_parameter("tint")), Godot 会把 rgb 按 sRGB → 线性转换 (alpha 不变);
	# 这里走 INSTANCE_CUSTOM 没有这一步, 在 CPU 上做同样的转换
	var c: Color = (tick_tint[tick] * mod).srgb_to_linear()
	var o := i * 16
	var b := m.basis
	buf[o] = b.x.x
	buf[o + 1] = b.y.x
	buf[o + 2] = b.z.x
	buf[o + 3] = m.origin.x
	buf[o + 4] = b.x.y
	buf[o + 5] = b.y.y
	buf[o + 6] = b.z.y
	buf[o + 7] = m.origin.y
	buf[o + 8] = b.x.z
	buf[o + 9] = b.y.z
	buf[o + 10] = b.z.z
	buf[o + 11] = m.origin.z
	buf[o + 12] = c.r * c.a
	buf[o + 13] = c.g * c.a
	buf[o + 14] = c.b * c.a
	buf[o + 15] = float(row)
	return m
