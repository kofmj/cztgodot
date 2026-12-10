class_name FxEmitter
extends MultiMeshInstance3D
## Effect.dat 粒子发射器 (参数含义见 effects.json 的 _meta.particle_fields / particle_sim)
## 每个粒子原版会播放自己的 ACT 外观动画 (记录 +0xc4/+0xc6):
##   外观是 3D 模型 → 每个粒子生成一个 Fx (循环播放, 颜色 = 粒子颜色, 缩放 + 粒子尺寸), 与原版一致
##   外观是 2D 精灵 → 朝向相机的面片 (MultiMesh, 加法混合), 尺寸取外观包围盒; 每个粒子从出生起按外观动作的 frame 轨道逐帧播放
##   (原版粒子 +0x94/+0x96 = 外观 ACT / 动作, 0x492c48 出生时设定; 每帧 0x41d1e3 推进, 绘制 0x4934fd 取 +0x9c 精灵组的第 +0x9e 帧)。
##   以前只画首帧: 开宝箱 2036 等 7 个粒子的外观 8122 / 8119 首帧全黑, 加法混合下完全看不见

const U := 0.01

var p: Dictionary
var anchor: Node3D
var anchor_local := Vector3.ZERO
var owner_fx: Node
var fixed_point: Variant = null   # 被覆盖句柄后冻结的发射点 (freeze)
var mult := 1                     # 合并进来的同参数、同发射点的发射器个数 (merge_from)
var stop_tick := 0
var emitting := true
const TICK := 1.0 / 35.0
var _floor_w := 0.0
var _parts: Array = []      # 每粒子: [pos, vel, age, life, col0, a0, size0, size1, g0]
var _spawn_acc := 0.0
var _total := 0
var _vis_size := 0.5
var _rng := RandomNumberGenerator.new()
var _vis_key := ""        # 3D 外观: 每个粒子一个 Fx
var _cam: Camera3D
var _spr_frames: Array = []   # 精灵外观: 每 tick 的帧号 (frame 轨道展开); 空 = 不是精灵或只有一帧
var _spr_loop := true
static var _arr_cache := {}   # 精灵外观 → [贴图数组, 帧号表, 循环]
var _batch: FxModelBatch      # 3D 外观的批量绘制 (FxModelBatch); null = 照旧每个粒子一个 Fx
var _batch_nodes: Array = []
var _batch_buf := PackedFloat32Array()
var _in_process := false      # _spawn 是否在本节点 _process 里调用 (见 _draw_batch)
static var _seed_n := 0       # --fx-seed=N (测试用): 按创建顺序给每个发射器固定种子


func setup(params: Dictionary, visual: Dictionary, base_dir: String, camera: Camera3D = null) -> void:
	p = params
	top_level = true
	_rng.randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fx-seed="):
			_rng.seed = hash("%s_%d" % [a.substr(10), _seed_n])
			_seed_n += 1
	_cam = camera
	if visual.get("kind", "") == "model" and Fx.has(str(p.get("visual", ""))):
		_vis_key = str(p.visual)
		if FxModelBatch.enabled() and is_inside_tree():
			_batch = FxModelBatch.get_batch(_vis_key, _cam != null, self)
			if _batch:
				_batch_nodes = _batch.make_nodes(self)
	_floor_w = float(p.get("floor_y", 0.0)) * U
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = visual.get("kind", "") == "sprite"
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = maxi(int(p.get("count", 20)), 1)
	mm.visible_instance_count = 0
	multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = Fx._shader_pt
	var arr := _sprite_frames(visual, base_dir) if visual.get("kind", "") == "sprite" else null
	if arr:
		mat.shader = Fx.particle_array_shader()
		mat.set_shader_parameter("frames", arr)
	else:
		_spr_frames = []
		mat.set_shader_parameter("tex", _visual_texture(visual, base_dir))
	mat.set_shader_parameter("boost", Enhance.fx_boost())
	material_override = mat
	var bb: Array = visual.get("bbox", [-50, -50, -50, 50, 50, 50])
	_vis_size = maxf(bb[3] - bb[0], bb[4] - bb[1]) * U
	if not int(p.get("continuous", 1)):
		for i in int(p.get("count", 1)):
			_spawn()
		if _batch:
			_draw_spawned()


## 精灵外观的全部帧做成贴图数组 + 每 tick 的帧号表; 只有一帧时返回 null (照旧用单张贴图)
func _sprite_frames(visual: Dictionary, base_dir: String) -> Texture2DArray:
	var files: Array = []
	for fr in visual.get("sprites", {}):
		files = visual.sprites[fr].get("frames", [])
		if files.size():
			break
	if files.size() < 2:
		return null
	var key := base_dir.path_join(files[0]) + "|" + str(visual.get("act", "")) + "_" + str(visual.get("sub", ""))
	if _arr_cache.has(key):
		var c: Array = _arr_cache[key]
		_spr_frames = c[1]
		_spr_loop = c[2]
		return c[0]
	var imgs: Array[Image] = []
	var size := Vector2i.ZERO
	for f in files:
		var t := Fx.texture(base_dir.path_join(f))
		var im: Image = t.get_image() if t else null
		if im == null:
			return null
		im = im.duplicate()
		if im.is_compressed():
			im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		if size == Vector2i.ZERO:
			size = im.get_size()
		elif im.get_size() != size:
			im.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
		im.generate_mipmaps()
		imgs.append(im)
	var arr := Texture2DArray.new()
	if arr.create_from_images(imgs) != OK:
		return null
	var ticks := maxi(int(visual.get("ticks", 1)), 1)
	var tr: Array = visual.get("tracks", {}).get("frame", [])
	_spr_frames = []
	var v := 0
	var j := 0
	for t in ticks:
		while j < tr.size() and int(tr[j][0]) <= t:
			v = int(tr[j][1])
			j += 1
		_spr_frames.append(clampi(v, 0, imgs.size() - 1))
	_spr_loop = bool(visual.get("loop", true))
	_arr_cache[key] = [arr, _spr_frames, _spr_loop]
	return arr


func _visual_texture(visual: Dictionary, base_dir: String) -> Texture2D:
	if visual.get("kind", "") == "sprite":
		for fr in visual.get("sprites", {}):
			var frames: Array = visual.sprites[fr].get("frames", [])
			if frames.size():
				return Fx.texture(base_dir.path_join(frames[0]))
	for fr in visual.get("models", {}):
		var n := Fx.template(visual.models[fr].glb)
		if n:
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var m := (mi as MeshInstance3D).mesh.surface_get_material(0)
				if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture:
					var tex := (m as BaseMaterial3D).albedo_texture
					n.free()
					return tex
			n.free()
	return null


func alive() -> bool:
	return emitting or not _parts.is_empty() or not _mf.is_empty()


## 挂点粒子的旧句柄被覆盖 (苍之涛 0x46e0cc / 黑龙 0x49ad6d 直接写新指针): 原版旧发射器留在粒子管理器里 (0x9f2fb8 / 0xa35ce0),
## 既不停止 (停止帧检查 0x4914eb / 0x4c5760 和 0x46e16a 都只对当前句柄), 发射点也不再更新 (0x4914cc / 0x4c56a0 只对当前句柄),
## 持续发射的就一直以最后的位置发射, 直到换图清空管理器 (0x493830)。这里冻结发射点、继续发射
func freeze() -> void:
	fixed_point = _emit_point()
	anchor = null


func can_merge(other: FxEmitter) -> bool:
	return is_instance_valid(other) and other != self and emitting and other.emitting and fixed_point != null \
		and other.fixed_point != null and int(p.get("id", -1)) == int(other.p.get("id", -2)) and int(p.get("continuous", 1)) \
		and int(p.get("max_total", 0)) == 0 and (fixed_point as Vector3).is_equal_approx(other.fixed_point)


## 性能: 冻结在同一点、参数相同、不限总数的持续发射器, 原版是各自独立地按同样的速率 / 池大小发射 (互不影响),
## 合成一个: 速率、粒子池都乘个数, 统计上等价; 被合并的那个停发, 已有粒子照常飞完
func merge_from(other: FxEmitter) -> void:
	mult += other.mult
	other.emitting = false
	if _vis_key == "" and multimesh:
		multimesh.instance_count = maxi(int(p.get("count", 20)), 1) * eff_mult()


# ---------------- 合并发射器的封顶 (平均场) ----------------
## 原版没有上限: 发射器管理器 (苍之涛 0x9f2fb8 / 黑龙 0xa35ce0) 是 std::map<句柄, 指针>, 新建 0x493634 / 0x4c9ac0 直接插入, 不查个数;
## 每个发射器自带 count 个粒子槽 (0x4912c8 按 +0xd4 分配 count × 0x1bc), 持续发射的 (+0x14 = 1) 永不结束
## (0x492377 只有停发后才标记槽位死亡, 全部死亡才置 +0xc → 管理器 0x493718 删除), 只有换图 0x493830 清空。
## 黑龙 ACT 30 动作 13 / 14 (单帧循环 + ER (0, 108, 1), 模型帧恒为 0, 停止帧 1 永远等不到) 每 tick 新建一个、旧的照常发射,
## 原版几分钟就是上万个发射器、几万个粒子。
##
## 这里: mult 个同点同参数的冻结发射器里, 只有 eff_mult() 个 (平均 LIVE_ALIVE 个粒子) 逐粒子模拟; 其余 R = mult − eff_mult() 个
## 用「平均场」画: 单个发射器平稳状态下的粒子样本 (静止, 同种粒子共用一份, 最多 MF_MAX 个, 分帧生成),
## 每个样本的加法贡献乘 R × 单个发射器平均粒子数 (rate × 平均寿命) / 样本数 (乘在材质 boost 上)。
## 等价性: 原版这 R 个发射器两两独立同分布且已平稳 (冻结点不动, 粒子寿命有上限, 池子永远不满 —— 只在 rate × 最大寿命 + 1 ≤ count 时启用),
##   R 个叠加的期望亮度 = R × 单个期望; 样本取自同一平稳分布, 逐像素期望相同 (加法混合, 线性空间)。R 越大原版画面越接近期望 (大数定律),
##   饱和区两边都夹到 1。样本的出生点 (x, z)、寿命、年龄用低差异序列 (Halton) 取, 边缘不会出现孤立的亮点。
##   mult ≤ 上限时 eff_mult() = mult, 没有平均场, 与逐个模拟完全一样 (苍之涛没有会累积的挂点粒子, 永远走这一支)。
## 停发 (角色删除) 后: 取一部分样本作私有副本照常推进、到寿命消失 —— 正是停发时那批存活粒子的去向。
## --fx-exact: 不封顶 (对比 / 验证用)
const LIVE_ALIVE := 128        # 封顶后逐粒子模拟部分的平均粒子数
const MF_MAX := 32768          # 平均场共用样本数上限
const MF_DECAY := 2048         # 停发后私有副本的样本数
const MF_STEP := 1.0 / 60.0    # 生成样本时把粒子从出生推进到它的年龄所用的步长
const MF_FRAME_STEPS := 2000   # 每帧 (全部发射器合计) 生成样本最多推进的步数
static var _exact := -1
static var _mf_sets := {}      # 粒子号 (+ 地面高度) → 共用样本集 (见 _mf_set)
static var _mf_frame := -1
static var _mf_budget := 0
var _cap := -1
var _mean_l := -1.0            # 单个粒子的平均寿命 (含 0.05 下限)
var _mf_key := ""
var _mf_nodes: Array = []      # 本发射器画样本的 MultiMeshInstance3D (共用样本集的 MultiMesh, 自己的材质)
var _mf_gain := 0.0            # 每个样本代表的原版粒子数
var _mf: Array = []            # 停发后的私有副本 (格式同 _parts, [2] = 年龄)
var _mf_own: Dictionary = {}   # 私有副本的样本集


func _life_range() -> Vector2:
	return Vector2(float(p.get("life", 1.0)), float(p.get("life", 1.0)) + float(p.get("life_random", 0.0)))


## 寿命 L = max(life + U·life_random, 0.05) 的期望
func _life_mean() -> float:
	if _mean_l < 0.0:
		var r := _life_range()
		var c := 0.05
		if r.y - r.x <= 0.0:
			_mean_l = maxf(r.x, c)
		elif c <= r.x:
			_mean_l = (r.x + r.y) * 0.5
		elif c >= r.y:
			_mean_l = c
		else:
			_mean_l = ((c - r.x) * c + (r.y * r.y - c * c) * 0.5) / (r.y - r.x)
	return _mean_l


## 能否用平均场: 冻结点、持续发射、不限总数、加法外观 (精灵 _shader_pt / 批量模型 FxModelBatch 只收加法)、池子永远不满
func _mf_ok() -> bool:
	return fixed_point != null and anchor == null and int(p.get("continuous", 1)) == 1 and int(p.get("max_total", 0)) == 0 \
		and (_vis_key == "" or _batch != null) \
		and float(p.get("rate", 10)) * maxf(_life_range().y, 0.05) + 1.0 <= float(maxi(int(p.get("count", 20)), 1))


func eff_mult() -> int:
	if mult <= 1:
		return mult
	if _exact < 0:
		_exact = int(OS.get_cmdline_user_args().has("--fx-exact"))
	if _exact or not _mf_ok():
		return mult
	if _cap < 0:
		_cap = maxi(ceili(LIVE_ALIVE / maxf(float(p.get("rate", 10)) * _life_mean(), 0.01)), 1)
	return mini(mult, _cap)


static func _halton(i: int, b: int) -> float:
	var f := 1.0
	var r := 0.0
	while i > 0:
		f /= b
		r += f * (i % b)
		i /= b
	return r


var _preset: Array = []   # _r() 先依次取这里的值 (生成样本时给出生点用低差异序列)


func _r() -> float:
	if not _preset.is_empty():
		return _preset.pop_front()
	return _rng.randf()


## 第 i 个平稳状态的样本 (发射点 origin): 寿命按长度加权 (寿命长的在场时间长), 年龄在 [0, 寿命) 均匀; 从出生起用同样的规则推进到该年龄。
## 出生点 x / z、寿命、年龄取 Halton(2, 3, 5, 7) 加随机平移 sh, 其余随机量照常
func _mf_sample(i: int, sh: Array, origin: Vector3) -> Array:
	var u: Array = []
	for d in 4:
		u.append(fmod(_halton(i + 1, [2, 3, 5, 7][d]) + float(sh[d]), 1.0))
	var r := _life_range()
	var life: float
	if r.x >= 0.05 and r.y > r.x:
		life = sqrt(r.x * r.x + float(u[2]) * (r.y * r.y - r.x * r.x))   # 密度 ∝ L 的反函数
	elif r.y <= r.x:
		life = maxf(r.x, 0.05)
	else:
		var lmax := maxf(r.y, 0.05)
		while true:
			life = maxf(float(p.life) + _rng.randf() * float(p.life_random), 0.05)
			if _rng.randf() * lmax <= life:
				break
	var age := float(u[3]) * life
	var keep_fp: Variant = fixed_point
	var keep_in := _in_process
	fixed_point = origin
	_in_process = false
	_preset = [u[0], _rng.randf(), u[1]]   # _spawn 先取 x、y、z 抖动
	_spawn()
	_preset = []
	fixed_point = keep_fp
	_in_process = keep_in
	_total -= 1
	var q: Array = _parts.pop_back()
	q[3] = life
	var t := 0.0
	while t + MF_STEP < age:
		_advance(q, MF_STEP, origin)
		t += MF_STEP
	_advance(q, age - t, origin)
	q[2] = age
	q[12] = age
	return q


## 共用样本集: {origin, n, cap, sh, mm: [MultiMesh...], buf, keep: 前 MF_DECAY 个样本, lo, hi, box}
func _mf_set() -> Dictionary:
	if _mf_key == "":
		_mf_key = str(int(p.get("id", -1))) + ("|%.3f" % (fixed_point as Vector3).y if _floor_w != 0.0 else "")
	if _mf_sets.has(_mf_key):   # 样本相对发射点, 换图后照样能用 (吸引朝发射点; 有地面高度的按高度分开)
		return _mf_sets[_mf_key]
	var st := {"origin": fixed_point, "n": 0, "cap": MF_MAX, "sh": [_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()],
		"mm": [], "buf": PackedFloat32Array(), "keep": [], "lo": Vector3.ZERO, "hi": Vector3.ZERO}
	if _batch:
		for part in _batch.parts:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = part.mesh
			mm.instance_count = MF_MAX
			mm.visible_instance_count = 0
			st.mm.append(mm)
		var buf := PackedFloat32Array()
		buf.resize(MF_MAX * 16)
		st.buf = buf
	else:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = multimesh.use_custom_data
		mm.mesh = multimesh.mesh
		mm.instance_count = MF_MAX
		mm.visible_instance_count = 0
		st.mm.append(mm)
	_mf_sets[_mf_key] = st
	return st


## 样本集里再生成一批 (全部发射器每帧合计 MF_FRAME_STEPS 步)
func _mf_grow(st: Dictionary) -> void:
	var f := Engine.get_process_frames()
	if f != _mf_frame:
		_mf_frame = f
		_mf_budget = MF_FRAME_STEPS
	var n0: int = st.n
	var buf: PackedFloat32Array = st.buf
	while int(st.n) < int(st.cap) and _mf_budget > 0:
		var q := _mf_sample(int(st.n), st.sh, st.origin)
		_mf_budget -= int(q[2] / MF_STEP) + 1
		_mf_write(st, buf, int(st.n), q)
		if (st.keep as Array).size() < MF_DECAY:
			(st.keep as Array).append(q)
		st.n = int(st.n) + 1
	st.buf = buf
	if int(st.n) == n0:
		return
	for mm in st.mm:
		if _batch:
			(mm as MultiMesh).buffer = buf
		(mm as MultiMesh).visible_instance_count = int(st.n)
	_mf_bounds(st)


## 一个样本写进样本集 (画法逐项同 _draw_batch / _process 的精灵分支)
func _mf_write(st: Dictionary, buf: PackedFloat32Array, i: int, q: Array) -> void:
	var ce: Array = p.color_end
	var k: float = q[2] / q[3]
	var size: float = q[6] if float(p.size_end) <= 0.0 else lerpf(q[6], q[7], k)
	var c: Color = q[4]
	var mod := Color(lerpf(c.r, ce[0] / 255.0, k), lerpf(c.g, ce[1] / 255.0, k), lerpf(c.b, ce[2] / 255.0, k),
		lerpf(q[5], float(p.alpha_end) / 255.0, k))
	var o: Vector3
	if _batch:
		var total := _batch.ticks
		var g := Transform3D(q[14], q[0])
		if int(p.get("spin", 0)):
			var a := deg_to_rad(q[11] * q[2])
			g.basis = Basis(Vector3.UP, q[10]) * Basis.from_euler(Vector3(a, 0.0, a))
		var tick := mini(int(fmod(q[12], total * Fx.TICK) / Fx.TICK), total - 1)
		o = _batch.write(buf, i, g, tick, tick, mod, size).origin
	else:
		var mm: MultiMesh = st.mm[0]
		var s := _vis_size * maxf(1.0 + size, 0.05)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), q[0]))
		mm.set_instance_color(i, mod)
		if not _spr_frames.is_empty():
			var tk := int(q[2] / Fx.TICK)
			tk = tk % _spr_frames.size() if _spr_loop else mini(tk, _spr_frames.size() - 1)
			mm.set_instance_custom_data(i, Color(float(_spr_frames[tk]), 0, 0, 0))
		o = q[0]
	st.lo = o if i == 0 else (st.lo as Vector3).min(o)
	st.hi = o if i == 0 else (st.hi as Vector3).max(o)


func _mf_bounds(st: Dictionary) -> void:
	var rad := _batch_rad() if _batch else _vis_size * 2.0 * maxf(1.0 + absf(float(p.size_start)) + absf(float(p.size_random)),
		1.0 + absf(float(p.size_end)) + absf(float(p.get("size_end_random", 0.0))))
	st.box = AABB(st.lo - Vector3.ONE * rad, st.hi - st.lo + Vector3.ONE * rad * 2.0)


func _mf_tick(delta: float) -> void:
	if emitting:
		var extra := mult - eff_mult()
		if extra <= 0:
			return
		var st := _mf_set()
		_mf_grow(st)
		if int(st.n) == 0:
			return
		if _mf_nodes.is_empty() or (_mf_nodes[0] as MultiMeshInstance3D).multimesh != st.mm[0]:
			_mf_attach(st)
		for mmi in _mf_nodes:
			if st.has("box"):
				(mmi as MultiMeshInstance3D).custom_aabb = st.box
		_mf_gain = float(extra) * float(p.get("rate", 10)) * _life_mean() / float(st.n)
	elif not _mf_nodes.is_empty() or not _mf.is_empty():
		if _mf_own.is_empty():   # 刚停发: 取样本集的前 MF_DECAY 个做私有副本, 之后照常推进
			var st := _mf_set() if _mf_key != "" else {}
			if st.is_empty() or int(st.n) == 0:
				_mf_clear()
				return
			_mf = []
			for q in st.keep:
				_mf.append((q as Array).duplicate(true))
			_mf_gain *= float(st.n) / float(maxi(_mf.size(), 1))
			_mf_own = {"origin": st.origin, "n": 0, "cap": MF_DECAY, "mm": [], "buf": PackedFloat32Array(), "lo": Vector3.ZERO,
				"hi": Vector3.ZERO}
			for mm0 in st.mm:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = (mm0 as MultiMesh).use_colors
				mm.use_custom_data = (mm0 as MultiMesh).use_custom_data
				mm.mesh = (mm0 as MultiMesh).mesh
				mm.instance_count = MF_DECAY
				_mf_own.mm.append(mm)
			var b0 := PackedFloat32Array()
			b0.resize(MF_DECAY * 16)
			_mf_own.buf = b0
			_mf_attach(_mf_own)
		var keep: Array = []
		for q in _mf:
			if _advance(q, delta, _mf_own.origin):
				q[12] += delta
				keep.append(q)
		_mf = keep
		var ob: PackedFloat32Array = _mf_own.buf
		for i in _mf.size():
			_mf_write(_mf_own, ob, i, _mf[i])
		_mf_own.buf = ob
		for mm in _mf_own.mm:
			if _batch:
				(mm as MultiMesh).buffer = ob
			(mm as MultiMesh).visible_instance_count = _mf.size()
		_mf_bounds(_mf_own)
		for mmi in _mf_nodes:
			(mmi as MultiMeshInstance3D).custom_aabb = _mf_own.box
		if _mf.is_empty():
			_mf_clear()
			return
	var b := Enhance.fx_boost() * _mf_gain
	for n in _mf_nodes:
		((n as MultiMeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("boost", b)


## 本发射器画样本集 st 的节点: 共用 st 的 MultiMesh, 节点平移到 (本发射点 − 样本集的发射点), 材质各自一份 (boost 不同)
func _mf_attach(st: Dictionary) -> void:
	for n in _mf_nodes:
		(n as Node).queue_free()
	_mf_nodes = []
	for i in (st.mm as Array).size():
		var mmi := MultiMeshInstance3D.new()
		mmi.top_level = true
		mmi.multimesh = st.mm[i]
		if _batch:
			mmi.material_override = (_batch_nodes[i] as MultiMeshInstance3D).material_override.duplicate()
		else:
			mmi.material_override = material_override.duplicate()
		add_child(mmi)
		mmi.global_transform = Transform3D(Basis(), (fixed_point as Vector3) - (st.origin as Vector3))
		_mf_nodes.append(mmi)


func _mf_clear() -> void:
	for n in _mf_nodes:
		(n as Node).queue_free()
	_mf_nodes = []
	_mf = []
	_mf_own = {}
	_mf_gain = 0.0


func _emit_point() -> Vector3:
	if fixed_point != null:
		return fixed_point
	if anchor and is_instance_valid(anchor):
		return anchor.global_transform * anchor_local
	return owner_fx.global_position if owner_fx else global_position


func _spawn() -> void:
	var maxt := int(p.get("max_total", 0))
	if maxt > 0 and _total >= maxt:
		return
	_total += 1
	# 出生 (0x492377, 逆向确认): 位置 = 发射点 + ((U−0.5)·抖动x, (U−0.5)·抖动y, (U−0.5)·抖动z);
	# attract 与 flag_f7 都为 1 时 y 不抖动 (留在发射点高度)
	var e := _emit_point()
	var pos := e + Vector3((_r() - 0.5) * p.spawn_box_x, (_r() - 0.5) * p.spawn_box_y, (_r() - 0.5) * p.spawn_box_z) * U
	if int(p.get("attract", 0)) == 1 and int(p.get("flag_f7", 0)) == 1:
		pos.y = e.y
	# 方向: 方向表 6 个值全 0 → 球面, A = (r1−r2)/32767·2π, B = (r3−r4)/32767·spread·π/180 (都是三角分布),
	#   v = (cosA·sinB, cosB, sinA·sinB) —— 极轴是 +Y, spread 小时近乎正上方 (以前当成离水平面的俯仰角, 是推测, 错的);
	# 否则在 [min, max] 区间均匀取 x / y / z, 不归一化。方向是世界坐标, 不随特效朝向旋转; 再乘速度 (速度 + U·随机量)
	var db: Array = p.get("dir_box", [0, 0, 0, 0, 0, 0])
	var dir: Vector3
	var a := (_r() - _r()) * TAU
	var b := (_r() - _r()) * deg_to_rad(float(p.spread_deg))
	if db.max() == 0 and db.min() == 0:
		dir = Vector3(cos(a) * sin(b), cos(b), sin(a) * sin(b))
	else:
		dir = Vector3(lerpf(db[0], db[1], _r()), lerpf(db[2], db[3], _r()), lerpf(db[4], db[5], _r()))
	var speed := (float(p.speed) + _r() * float(p.speed_random)) * U
	var c0: Array = p.color_start
	var cr: Array = p.color_random
	var col := Color(clampf((c0[0] + _r() * cr[0]) / 255.0, 0, 1), clampf((c0[1] + _r() * cr[1]) / 255.0, 0, 1),
		clampf((c0[2] + _r() * cr[2]) / 255.0, 0, 1))
	var a0 := clampf((float(p.alpha_start) + _r() * float(p.alpha_random)) / 255.0, 0, 1)
	var s0 := float(p.size_start) + _r() * float(p.size_random)
	var s1 := float(p.size_end) + _r() * float(p.get("size_end_random", 0.0))
	var g0 := float(p.gravity_start) + _r() * float(p.gravity_random)
	var life := maxf(float(p.life) + _r() * float(p.life_random), 0.05)
	var node: Fx = null
	if _vis_key != "" and _batch == null:
		node = Fx.spawn(self, _vis_key, pos, Basis(), _cam, Callable(), true)
		if node:
			node.top_level = true
	var yaw := atan2(dir.x, dir.z) if Vector2(dir.x, dir.z).length() > 0.0001 else 0.0
	# 批量绘制时另记 [12] 外观动画时间 (= 那个 Fx 的 t), [13] 是否生成帧, [14] Fx 节点出生时的 basis (Fx.spawn: ignore_facing 时随父节点)
	var b0 := global_basis if _batch and bool(Fx._db.get(_vis_key, {}).get("ignore_facing", false)) else Basis()
	_parts.append([pos, dir * speed, 0.0, life, col, a0, s0, s1, g0, node, yaw, -speed / U, 0.0, _in_process, b0])


## 一个粒子推进 delta 秒; 到寿命返回 false
func _advance(q: Array, delta: float, origin: Vector3) -> bool:
	q[2] += delta
	var k: float = q[2] / q[3]
	if k >= 1.0:
		return false
	var g := lerpf(q[8], float(p.gravity_end), k)
	q[1].y += g * -9.8 * 9.8 * U * delta
	if int(p.get("attract", 0)):
		var to: Vector3 = origin - q[0]
		if int(p.get("attract_flat", 0)):
			to.y = 0
		if to.length() > 0.001:
			q[1] += to.normalized() * 500.0 * U * delta
	var prev_y: float = q[0].y
	q[0] += q[1] * delta
	if _floor_w != 0.0 and q[0].y < _floor_w:
		# 0x492e0c: 粒子落到 floor_y 以下 → 竖直速度快 (< −5/tick) 时退回上一帧位置, 否则放到地面; 竖直速度 ×(−反弹系数),
		# 反弹系数 (+0xc8) 初始化为 0 且从不改写, 所以都是停住不弹 (皓月宝镜、散轩辕之一、封灵孢子等 11 个粒子)
		q[0].y = prev_y if q[1].y * delta / TICK < -5.0 * U else _floor_w
		q[1].y = 0.0
	return true


func _process(delta: float) -> void:
	if anchor != null and not is_instance_valid(anchor):   # 挂点已删 (角色 / 特效不在了): 不再发射, 剩下的粒子放完自删
		anchor = null
		emitting = false
	if owner_fx and owner_fx.has_method("current_frame") and stop_tick > 0 and owner_fx.current_frame() >= stop_tick:
		emitting = false
	if emitting and int(p.get("continuous", 1)):
		var em := eff_mult()
		_spawn_acc += float(p.get("rate", 10)) * em * delta
		while _spawn_acc >= 1.0:
			_spawn_acc -= 1.0
			if _parts.size() < maxi(int(p.get("count", 20)), 1) * em:
				_in_process = true
				_spawn()
				_in_process = false
	if mult > 1 or not _mf_nodes.is_empty():
		_mf_tick(delta)
	var origin := _emit_point()
	var keep: Array = []
	var ce: Array = p.color_end
	for q in _parts:
		if not _advance(q, delta, origin):
			if q[9] and is_instance_valid(q[9]):
				(q[9] as Node).queue_free()
			continue
		keep.append(q)
	_parts = keep
	if _batch:
		_draw_batch(delta, ce)
		if not alive():
			queue_free()
		return
	if _vis_key != "":
		multimesh.visible_instance_count = 0
		for q in _parts:
			var fx: Fx = q[9]
			if fx == null or not is_instance_valid(fx):
				continue
			var k: float = q[2] / q[3]
			var size: float = q[6] if float(p.size_end) <= 0.0 else lerpf(q[6], q[7], k)
			var c: Color = q[4]
			fx.particle_mod = Color(lerpf(c.r, ce[0] / 255.0, k), lerpf(c.g, ce[1] / 255.0, k), lerpf(c.b, ce[2] / 255.0, k),
				lerpf(q[5], float(p.alpha_end) / 255.0, k))
			fx.particle_size = size
			fx.global_position = q[0]
			if int(p.get("spin", 0)):
				# 0x492b5a (出生时): 只按初速度的水平方向定 Y 轴转角 (与 (0,0,-1) 的夹角, x<0 取 360−角), X/Z 转角清 0;
				# 0x49307d (每帧): X/Z 转角各加 −初速度 度/秒 (fmod 360)。模型不会按飞行方向俯仰 —— 铄雷咒的雷 (8005_10, 竖直模型)
				# 落下时仍竖直; 以前用 looking_at 把它放倒成贴地的横雷
				var a := deg_to_rad(q[11] * q[2])
				fx.global_basis = Basis(Vector3.UP, q[10]) * Basis.from_euler(Vector3(a, 0.0, a))
			fx._last_tick = -1
		if not alive():
			queue_free()
		return
	var n := mini(_parts.size(), multimesh.instance_count)
	multimesh.visible_instance_count = n
	# 粒子坐标是世界坐标 (原版: 出生 = 系统发射点 +0x100 + 抖动 (苍之涛 0x49267c / 黑龙同结构), 绘制 0x493484 / 0x49353f
	# 直接用粒子 +0x114 建矩阵, 不再加系统位置)。MultiMesh 实例变换却是相对本节点的: 本节点不在原点时 (Fx.spawn_particles
	# 把节点放在发射点) 要先换回本地, 否则画到「节点位置 + 世界坐标」= 两倍远处
	var inv := global_transform.affine_inverse()
	for i in n:
		var q: Array = _parts[i]
		var k: float = q[2] / q[3]
		var size: float = q[6] if float(p.size_end) <= 0.0 else lerpf(q[6], q[7], k)
		var s := _vis_size * maxf(1.0 + size, 0.05)
		multimesh.set_instance_transform(i, inv * Transform3D(Basis.from_scale(Vector3(s, s, s)), q[0]))
		var c: Color = q[4]
		var col := Color(lerpf(c.r, ce[0] / 255.0, k), lerpf(c.g, ce[1] / 255.0, k), lerpf(c.b, ce[2] / 255.0, k),
			lerpf(q[5], float(p.alpha_end) / 255.0, k))
		multimesh.set_instance_color(i, col)
		if not _spr_frames.is_empty():
			var tk := int(q[2] / Fx.TICK)
			tk = tk % _spr_frames.size() if _spr_loop else mini(tk, _spr_frames.size() - 1)
			multimesh.set_instance_custom_data(i, Color(float(_spr_frames[tk]), 0, 0, 0))
	if not alive():
		queue_free()


## 3D 外观的批量绘制 (FxModelBatch): 逐粒子算出原来那个 Fx 节点此帧的状态 (位置 / 自转 / 颜色 / 尺寸 / 外观 tick), 写进 MultiMesh。
## 与上面每粒子一个 Fx 的分支逐项对应; 外观 tick 按 Fx._process 的 particle 分支推进。
## Fx 是本节点的子节点, 在本节点之后处理; 本帧 _process 里新生成的 Fx 这一帧还不处理 (Godot: 处理中新加的节点下一帧才处理),
## 显示 Fx.spawn 时 _apply(0) 的样子 (颜色 / 尺寸默认, 不做公告板) —— [13] 为真。setup 里一次生成的粒子见 _draw_spawned
func _draw_batch(delta: float, ce: Array) -> void:
	var n := _parts.size()
	if _batch_buf.size() < n * 16:
		_batch_buf.resize(maxi(n, 16) * 2 * 16)
	var total := _batch.ticks
	var spin := int(p.get("spin", 0))
	for i in n:
		var q: Array = _parts[i]
		var g := Transform3D(q[14], q[0])
		if spin:
			var a := deg_to_rad(q[11] * q[2])
			g.basis = Basis(Vector3.UP, q[10]) * Basis.from_euler(Vector3(a, 0.0, a))
		if q[13]:
			q[13] = false
			_grow(i, _batch.write(_batch_buf, i, g, 0, total, Color(1, 1, 1, 1), 0.0))
			continue
		q[12] += delta
		var tick := int(q[12] / Fx.TICK)
		if tick >= total:
			q[12] = fmod(q[12], total * Fx.TICK)
			tick = int(q[12] / Fx.TICK)
		var k: float = q[2] / q[3]
		var size: float = q[6] if float(p.size_end) <= 0.0 else lerpf(q[6], q[7], k)
		var c: Color = q[4]
		var mod := Color(lerpf(c.r, ce[0] / 255.0, k), lerpf(c.g, ce[1] / 255.0, k), lerpf(c.b, ce[2] / 255.0, k),
			lerpf(q[5], float(p.alpha_end) / 255.0, k))
		_grow(i, _batch.write(_batch_buf, i, g, mini(tick, total - 1), mini(tick, total - 1), mod, size))
	_flush_batch(n)


## setup 里一次生成的粒子 (非连续发射): setup 多半在别的节点处理中调用, 本节点和那些 Fx 这一帧都不处理, 画面是 Fx.spawn 时的样子
## (生成位置、无自转、tick 0 默认颜色 / 尺寸), 这里先写进去; 下一次本节点 _process 时那些 Fx 也会处理, 照常推进 ([13] 为假)。
## setup 若在处理阶段之前调用 (同一帧本节点还会处理), 这份马上被 _process 覆盖, 也一致
func _draw_spawned() -> void:
	var n := _parts.size()
	if _batch_buf.size() < n * 16:
		_batch_buf.resize(maxi(n, 16) * 2 * 16)
	for i in n:
		var q: Array = _parts[i]
		_grow(i, _batch.write(_batch_buf, i, Transform3D(q[14], q[0]), 0, _batch.ticks, Color(1, 1, 1, 1), 0.0))
	_flush_batch(n)


var _lo := Vector3.ZERO
var _hi := Vector3.ZERO
var _rad := -1.0


## 包围盒: 各实例原点的范围, 再外扩 外观包围盒半径 × 最大缩放 (每 tick 缩放 + 粒子尺寸的上限)
func _grow(i: int, m: Transform3D) -> void:
	if i == 0:
		_lo = m.origin
		_hi = m.origin
	else:
		_lo = _lo.min(m.origin)
		_hi = _hi.max(m.origin)


## 包围盒只取存活的粒子: buffer 里 visible_instance_count 之后的空位是零矩阵 (世界原点), 算进去的话包围盒中心跑偏,
## 透明物体排序 (按包围盒中心深度) 就和原来每粒子一个 Fx 时不一样 (黑龙 12115: 闪光画到树叶前面)
func _batch_rad() -> float:
	if _rad < 0.0:
		var smax := 0.0
		for v in _batch.tick_sc:
			smax = maxf(smax, maxf(absf(v.x), maxf(absf(v.y), absf(v.z))))
		var ps := maxf(absf(float(p.size_start)) + absf(float(p.size_random)), absf(float(p.size_end)) + absf(float(p.get("size_end_random", 0.0))))
		var b: AABB = _batch.bound
		_rad = maxf(b.position.length(), b.end.length()) * (smax + ps) * sqrt(3.0)
	return _rad


func _flush_batch(n: int) -> void:
	_batch_rad()
	var box := AABB(_lo - Vector3.ONE * _rad, _hi - _lo + Vector3.ONE * _rad * 2.0) if n > 0 else AABB()
	var cap := _batch_buf.size() / 16
	for mmi in _batch_nodes:
		(mmi as MultiMeshInstance3D).custom_aabb = box
		var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
		if mm.instance_count != cap:
			mm.instance_count = cap
		mm.buffer = _batch_buf
		mm.visible_instance_count = n
