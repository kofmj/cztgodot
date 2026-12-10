class_name BattleHudSwd4
extends BattleHud
## 黑龙 (SWD4.exe) 战斗界面, 640×480。逆向规格: 战斗绘制 0x466870 → 状态栏 0x477af0(100,374) / 指令 0x478c00(180,150) /
## 结算 0x4793b0; 飘字 0x457960 / 0x457f50 / 0x4cd450; 状态图标 0x460690 / 0x460480; 目标名牌 0x47d500; 护驾清单 0x47c820;
## 敌人资料 0x467c90。battle.gd 在黑龙战斗时实例化本类代替 BattleHud, 公共接口 (ring / list / pick / guard_list / pop /
## results / awaiting_input / symbol_pop / slide_in ...) 签名不变。
## 黑龙没有的 (不画): 苍之涛底框、自动 / 逃跑按钮、头顶符号 ACT 9007、吟咒光圈 (苍之涛 ACT 8123)、面板滑入。
##
## 文字 0x41a7b0(字体, 表面, x, y, 串, 色, flags): 字体 0xabab60 細明體 20 / 0xabbfa8 16 / 0xab98b8 12; (x, y) = 字格左上角,
##   全角占一个字号宽、半角占一半 (+0x128c / 2, 0x41a87e)。flags 选字形画法 (逐像素逆向 0x418a40 / 0x4190e0 / 0x4194b0 / 0x419dd0):
##   1 = 单像素; 2 = 字 + 下方一行影子 (x, y+1)(x+1, y+1); 4 = 字横向加粗 2 像素 + 影子 (x+1, y+1)(x+2, y+1);
##   0x10 = 字 + 四周描边。影子 / 描边色 = 字体 +0x1290 (0x418a10 设置, 默认 0 = 黑; 状态栏名字前设成调色板 15, 0x477d4c)。
##   系统字体近似: 4 = 画两次 (x, x+1) + 影子两次; 0x10 = draw_string_outline 2 像素
## 颜色 [0xac4d50 + 2k] = 调色板 0x529b84[k] 转 RGB555 (0x4a33ce, 共 40 项); 这里直接用 8 位原值 (RGB555 截掉的低 3 位未还原)
## 逻辑帧: 黑龙战斗 35 帧/秒 (BattleSwd4.TICK4; 进战斗 0x4122cb 调 0x490340(0x23))

const PAL := [Color8(255, 255, 255), Color8(0, 0, 0), Color8(255, 0, 0), Color8(0, 255, 0), Color8(0, 0, 255),
	Color8(231, 207, 171), Color8(209, 168, 100), Color8(204, 196, 178), Color8(245, 245, 75), Color8(255, 168, 50),
	Color8(0, 128, 255), Color8(0, 0, 0, 0), Color8(0, 0, 0, 0), Color8(0, 0, 0, 0), Color8(232, 215, 190),
	Color8(54, 47, 45), Color8(155, 95, 35), Color8(119, 47, 0), Color8(39, 82, 110), Color8(67, 95, 31),
	Color8(200, 184, 136), Color8(192, 80, 88), Color8(251, 235, 223), Color8(117, 76, 36), Color8(251, 215, 111),
	Color8(191, 47, 0), Color8(203, 191, 179), Color8(104, 104, 72), Color8(0, 118, 98), Color8(83, 79, 161),
	Color8(251, 223, 166), Color8(186, 144, 97), Color8(158, 130, 101), Color8(229, 164, 94)]

const F20 := 20   # 0xabab60
const F16 := 16   # 0xabbfa8
const F12 := 12   # 0xab98b8

## 人物图像动作表 [0x529988 + 2·档案号] (读自 SWD4.exe: 0,1,2,0); 档案号 = member − 1 (未确认 battle.gd 的 member 编号是否从 1 起)
const PORTRAIT := [0, 1, 2, 0]
## 状态位 → ACT 9139 动作 (0x45e400); 0x10 / 0x40 / 0x80 无图标
const ST_ICON := [[0x1, 0], [0x2, 1], [0x4, 2], [0x8, 3], [0x20, 8], [0x10000, 4], [0x20000, 5], [0x40000, 6], [0x80000, 7]]
## 增减益 → ACT 9142 动作 (偶数 ↑ / 奇数 ↓); +0x550 / +0x558 两项变化不出图标
const BUFF_ACT := {"atk": 0, "def": 2, "spd": 4, "matk": 6, "mdef": 8}
## 指令面板目标 (表 0x529b08 / 0x529b18): 0 上 1 下 2 左 3 右; 飞入起点 (180,150)
const CROSS_TO := [Vector2(180, 86), Vector2(180, 214), Vector2(120, 150), Vector2(240, 150)]
const CROSS_FROM := Vector2(180, 150)
const LIST_O := Vector2(120, 60)

var spy_values := true   # [0x969c10]: 敌人资料显示数值 (F3 打开时置 1; 单位带 0x1971 自动打开时不改)
var _acc2 := 0.0
var _fr := 0             # 逻辑帧计数
var _hl_v := 0           # [0xa3277c] 当前队员面板底色呼吸 0..80 步 3
var _hl_d := 1
var _lim_v := 0          # [0xa32774] 必杀闪烁 0..30 步 1 ([0xa32778] 方向)
var _lim_d := 0
var _lim_b := {}         # 本帧要闪的队员 → 闪烁值 (加蓝量)
var _lim_mask: Texture2D = null   # ACT 9132 动作 1 的剪影 (白色, 保留透明度), 加色用
var _atb_t := {}         # 单位 → 就绪图播放器 (+0x578) 走过的拍数
var _bars := {}          # 敌方单位 → 名牌血条显示宽 (+0x17e4)
var _fl: Array = []      # 飘字节点
var _fl_frame := -1
var _fl_same := {}       # 同一帧同一单位已生成几行 (推迟 15 帧一行)
var _ev: Array = []      # 本帧按键 [名字, 连发]
var _mouse_moved := false
var _turn_key: Variant = null
var _go: Dictionary = {}   # GameOver


func _ready() -> void:
	super._ready()
	_c.size = Game.ui_size()
	_add.size = Game.ui_size()


# ---------------- 文字 / 小工具 ----------------

static func pal(i: int) -> Color:
	return PAL[i] if i >= 0 and i < PAL.size() else PAL[0]


## 0x41a7b0 的近似 (见文件头)
func _tx(s: String, pos: Vector2, fsz: int, col: Color, flags := 4, shadow := Color(0, 0, 0)) -> void:
	var f: Font = Game.font_body
	var x := pos.x
	var by := pos.y + fsz * 0.88
	for ch in s:
		var half := ch.unicode_at(0) < 0x80
		var adv := fsz * 0.5 if half else float(fsz)
		if ch != " ":
			var fs := Game.half_size(fsz, 0) if half else fsz
			var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := Vector2(x + (adv - w) * 0.5, by)
			if flags & 4:
				_c.draw_string(f, p + Vector2(1, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shadow)
				_c.draw_string(f, p + Vector2(2, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shadow)
				_c.draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
				_c.draw_string(f, p + Vector2(1, 0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			elif flags & 2:
				_c.draw_string(f, p + Vector2(0, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shadow)
				_c.draw_string(f, p + Vector2(1, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shadow)
				_c.draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			elif flags & 0x10:
				_c.draw_string_outline(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 2, shadow)
				_c.draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			else:
				_c.draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += adv


## Big5 字节数 (strlen): 全角 2 / 半角 1
static func _nb(s: String) -> int:
	return BattleHud._gbytes(s)


## "%-Ns": 按字节补空格
static func _ljust(s: String, n: int) -> String:
	return s + " ".repeat(maxi(n - _nb(s), 0))


## 0x4960d0(act, 动作, x, y, flags): 画首帧于 (点 − 锚点)
func _act(act: int, q: int, pos: Vector2, mod := Color.WHITE, ticks := 0) -> void:
	UiAct.draw(_c, act, q, ticks, pos, 1.0, mod)


## 0x496230(act, 动作, x, y, w, h): 只画源图左边 w 像素
func _act_w(act: int, q: int, pos: Vector2, w: float) -> void:
	var f := UiAct.frame(act, q, 0)
	if f.is_empty() or f.tex == null or w <= 0:
		return
	var r: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	var ww := minf(w, r.size.x)
	_c.draw_texture_rect_region(f.tex, Rect2(pos - (f.pivot as Vector2), Vector2(ww, r.size.y)), Rect2(r.position, Vector2(ww, r.size.y)))


## 0x49abb0(act, 动作, x, y, w): 先画动作 0 底条, 再画动作 q 宽 w
func _bar(act: int, q: int, pos: Vector2, w: float) -> void:
	_act(act, 0, pos)
	_act_w(act, q, pos, w)


## 0x48d990(act, x, y, w, h) 九宫格 (中心格纹理染 0x96FFFFFF, 起点 x+2: 见 GameProfiles 黑龙 dialog)
func _nine(act: int, r: Rect2) -> void:
	var f := UiAct.frame(act, 0, 0)
	Dialog.draw_nine(_c, f.tex if not f.is_empty() else null, r, true)


func _fade_rect(a: float) -> void:
	if a > 0.0:
		_c.draw_rect(Game.ui_full(), Color(0, 0, 0, clampf(a, 0.0, 1.0)))


# ---------------- 逐帧 ----------------

func _process(delta: float) -> void:
	super._process(delta)
	_acc2 += delta
	while _acc2 >= BattleSwd4.TICK4:
		_acc2 -= BattleSwd4.TICK4
		_tick()


func _tick() -> void:
	_fr += 1
	# 0x477af0: 当前队员底色 V 每帧 ±3 于 0..80 往返 ([0xa32780] 方向)
	_hl_v += 3 * _hl_d
	if _hl_v >= 80:
		_hl_v = 80
		_hl_d = -1
	elif _hl_v <= 0:
		_hl_v = 0
		_hl_d = 1
	# 0x478103: 每画一个必杀条长 ≥ 33 (必杀值 ≥ 66) 的队员, [0xa32774] 就 0..30 往返走一步 (两人都满时一帧走两步), 走完的值给这个队员用
	_lim_b.clear()
	for pm in _panel_members():
		var lu: BattleUnit = pm[0]
		if _lim_len(_limit(lu)) < 33:
			continue
		if _lim_d == 0:
			_lim_v += 1
			if _lim_v >= 30:
				_lim_d = 1
		else:
			_lim_v -= 1
			if _lim_v <= 0:
				_lim_d = 0
		_lim_b[lu] = _lim_v
	# 0x452092: 就绪 (+0x1860) 时单位自带的播放器 +0x578 播 ACT 9134 动作 1 / 3 —— 动作不变就不重置 (0x436e18), 所以每个单位
	# 一场战斗里接着上次的进度播; 只在画行动条时推进
	if bt and _status_drawn():
		for au in bt.units:
			if au != null and au.atb_ready and not au.dead:
				_atb_t[au] = int(_atb_t.get(au, 0)) + 1
	# 0x453d71: 敌方名牌血条显示宽每帧趋近目标 max(1, 差/6); 初值 84
	# 未接: 目标 = (HP − 预扣 +0x180c) / 上限 × 84 的「预扣」(飘字 9004 / 9005 累加), 需要 battle.gd 给字段
	if bt:
		for u in bt.units:
			if u == null or u.party:
				continue
			var cur: float = _bars.get(u, 84.0)
			var to := clampf(float(u.hp), 0.0, float(maxi(u.hp_max, 1))) / float(maxi(u.hp_max, 1)) * 84.0
			var d := to - cur
			if absf(d) > 0.0:
				var st := maxf(1.0, absf(d) / 6.0)
				cur = to if absf(d) <= st else cur + signf(d) * st
			_bars[u] = cur
	_tick_floats()
	if not _ring.is_empty():
		for p in _ring.panels:
			(p as BattleHud.ResPanel).tick()
	if not _result.is_empty():
		_res_tick()
	if not _go.is_empty():
		_go.t = int(_go.t) + 1
		_go.fade = clampf(float(_go.fade) + float(_go.fdir) / 255.0, 0.0, 1.0)


# ---------------- 绘制总入口 (0x466870) ----------------

func _draw() -> void:
	if bt == null:
		return
	if not _go.is_empty():
		_draw_gameover()
		return
	var bg_only := not _result.is_empty() and int(_result.st) >= 101
	if not bg_only:
		# 单位层 (0x4529a0 尾部 / 0x453f50 / 0x457f50): 敌人头顶状态图标、目标名牌、护驾名牌、飘字
		_draw_enemy_icons()
		_draw_target()
		for n in _fl:
			_draw_float(n)
		# 0x466c0e: 旗标 8053 未置位且 [0x969424] == 0 → 状态栏 0x477af0(100,374) + 指令 0x478c00(180,150)
		if not bt.end_hide_panel:
			_draw_status()
		if not _ring.is_empty():
			_draw_cross()
		if not _list.is_empty():
			_draw_list()
		if not _gl.is_empty():
			_draw_guard_list()
	if not _result.is_empty():
		_draw_result()
	if spy:
		_draw_spy()


# ---------------- 状态栏 0x477af0(100,374) ----------------

## 我方队员 (护驾 / 召唤 +0x187c 另画名牌); i = 我方单位序号 (不在场 +0x1898 的跳过但占位)
func _party() -> Array:
	return bt.units.filter(func(x): return x != null and x.party and not x.summon and x.sw_guard_k < 0)


## _draw 会不会画状态栏 (0x466c0e 条件 + 结算页 / GameOver)
func _status_drawn() -> bool:
	if bt == null or not _go.is_empty() or bt.end_hide_panel:
		return false
	return _result.is_empty() or int(_result.st) < 101


## 要画面板的队员 [单位, 左上角]
func _panel_members() -> Array:
	var out: Array = []
	if not _status_drawn() or not bt.hud_panel:   # [0x529980] == 1
		return out
	var ps := _party()
	for i in ps.size():
		var u: BattleUnit = ps[i]
		if u.absent or u.sw_frozen:   # +0x1898: 跳过但占位
			continue
		out.append([u, Vector2(100 + 165 * i, 374)])
	return out


func _draw_status() -> void:
	for pm in _panel_members():
		_draw_member(pm[0], pm[1])
	var k := 0
	for u in bt.units:   # 0x47d6f0: 护驾 / 召唤名牌 (500, 5+40k)
		if u and u.party and (u.summon or u.sw_guard_k >= 0) and not u.dead and not u.absent:
			_draw_summon(u, k)
			k += 1
	_draw_atb()
	if auto:   # 0x478222: [0x969c2c] == 1
		_act(9143, 0, Vector2(35, 270))
	# 祭符小图 0x4786c0 静止状态 (0x4789b7): 第 k 张 (k < 层数 [0x969898]) ACT 9144 (0x23b8) 动作 slots[k] 于 (x[k], y[k]);
	# 层数 > 0 且不在飞 ([0x9698a4] == 0) → ACT 9145 (0x23b9) 动作 阵营 [0x96989a] − 1 于 (x[n−1], y[n−1] + 30)。
	# x / y 是飞行路径 (0xa32730, 0x4cc2d0) 的终点 = (0, 4 + 4k) (见 bhud 规格); 飞行动画 / 落地特效 1100 未做
	var al: Variant = bt.get("altar")
	if al is Dictionary:
		var n := mini(int(al.lv), 3)
		for j in n:
			_act(9144, int(al.slots[j]), Vector2(0, 4 + 4 * j))
		if n > 0 and int(al.get("x8a4", 0)) == 0 and int(al.side) > 0:
			_act(9145, int(al.side) - 1, Vector2(0, 4 + 4 * (n - 1) + 30))


func _draw_member(u: BattleUnit, o: Vector2) -> void:
	# 底色 (o, 161 × (480 − oy)) 0x50323232; 正在下指令的队员 0x50VVVV00 呼吸
	var bgc := Color8(0x32, 0x32, 0x32, 0x50)
	if bt.active == u:
		bgc = Color8(_hl_v, _hl_v, 0, 0x50)
	_c.draw_rect(Rect2(o, Vector2(161, 480 - o.y)), bgc)
	_act(9131, 0, o)
	_tx(u.name, o + Vector2(10, 5), F16, pal(14), 0x10, pal(15))
	var rows := [[u.hp, u.hp_max, 0, 1, 36, 30, 34, 82.0], [u.mp, u.mp_max, 1, 2, 54, 46, 50, 84.0],
		[u.sp, u.sp_max, 2, 3, 72, 62, 66, 84.0]]
	for r in rows:
		_act(9081, int(r[2]), o + Vector2(15, float(r[4])))
		_tx("%5d" % int(r[0]), o + Vector2(25, float(r[5])), F16, pal(22), 4)
		var w := int(float(r[0]) / float(maxi(int(r[1]), 1)) * float(r[7]))
		_bar(9080, int(r[3]), o + Vector2(70, float(r[6])), w)
	# 必杀条 0x47805b..0x4781d7: ACT 9132 动作 0 底条于 (x+80, y+12); L = 0x4522e0 > 0 → 0x496230 动作 1 只画左边 L 宽 (高 6);
	# L ≥ 33 → 闪烁 (画在加色层 _draw_add); 数字「%3d」(0x515320) 记录 +0x4cc 于 (x+130, y+6) 16 号字 色 22 flags 4
	var lv := _limit(u)
	_act(9132, 0, o + Vector2(80, 12))
	var L := _lim_len(lv)
	if L > 0:
		_act_w(9132, 1, o + Vector2(80, 12), L)
	_tx("%3d" % lv, o + Vector2(130, 6), F16, pal(22), 4)
	_draw_icons(u, o + Vector2(20, 76))


## 必杀值 char+0x4cc (0..100)。以前读 BattleUnit.juji (开战时的值, 战斗里从不更新, 所以整场显示不变);
## 黑龙战斗里真正的值由 BattleSwd4._x4cc 管 (队员资料 juji / 机关屋单位自己的)
func _limit(u: BattleUnit) -> int:
	if bt and bt.has_method("_x4cc"):
		return int(bt._x4cc(u))
	return u.juji


## 0x4522e0: L = ftol(f32(f32(+0x4cc / 100.0) × 50.0)) (常量 0x512440 = 100.0、0x514920 = 50.0; 0x504a70 截断)。
## 按 f32 算: 例如 58 → 29 (直接用双精度会得 28)
static func _lim_len(v: int) -> int:
	return int(FormulaSwd4.f32(FormulaSwd4.f32(float(v) / 100.0) * 50.0))


## 闪烁 0x478152..0x47817e: [0x8e44d4] = 闪烁值后用 flags 0x10 画 ACT 9132 动作 1 (整条, 不按 L 裁): 带色键的图走 blit 表 [0x8e48fc + 0x10·4]
## = 0x440d10 —— 不读源像素, 只在源图不透明的位置把屏幕像素的 R / G / B 各加 [0x8e6108] / [0x8e44dc] / [0x8e44d4] × 单位
## (0x938c3c / 0x938c58 / 0x938c0c, 蓝 = 5 位掩码 >> 4 = 1) 并饱和, 画完三个加值清 0 (0x43d19e)。所以 = 整条底条位置加蓝 v/31
func _draw_add() -> void:
	if _lim_b.is_empty():
		return
	var m := _limit_mask()
	if m == null:
		return
	var f := UiAct.frame(9132, 1, 0)
	for pm in _panel_members():
		var u: BattleUnit = pm[0]
		if not _lim_b.has(u):
			continue
		var at: Vector2 = (pm[1] as Vector2) + Vector2(80, 12) - (f.pivot as Vector2)
		_add.draw_texture_rect(m, Rect2(at, (f.tex as Texture2D).get_size()), false, Color(0, 0, float(_lim_b[u]) / 31.0))


func _limit_mask() -> Texture2D:
	if _lim_mask != null:
		return _lim_mask
	var f := UiAct.frame(9132, 1, 0)
	if f.is_empty() or f.tex == null:
		return null
	var img: Image = (f.tex as Texture2D).get_image()
	if img == null:
		return null
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(1, 1, 1, c.a))
	_lim_mask = ImageTexture.create_from_image(img)
	return _lim_mask


func _draw_summon(u: BattleUnit, k: int) -> void:
	_act(9136, 0, Vector2(500, 5 + 40 * k))
	var hw := _nb(u.name) * 8 / 2
	_tx(u.name, Vector2(560 - hw, 12 + 40 * k), F16, pal(15), 1)
	_tx(u.name, Vector2(559 - hw, 12 + 40 * k), F16, pal(15), 1)
	_bar(9080, 1, Vector2(524, 30 + 40 * k), float(u.hp) / float(maxi(u.hp_max, 1)) * 84.0)


## 状态图标 (单位 +0x1610 链表, 挂上顺序; 每项自带播放器)。battle.gd 可给 u.swd4_icons = [[act, 动作], ...] 直接指定;
## 否则按黑龙状态位 (u.status 须存黑龙的位) + 增减益 (u.buffs) 生成, 顺序按挂上时刻 u.status_born
func _icons_of(u: BattleUnit) -> Array:
	var given: Variant = u.get("swd4_icons")
	if given is Array:
		return given
	var out: Array = []
	var nodes: Variant = u.get("sw_nodes")
	if nodes is Array and not (nodes as Array).is_empty():
		# 黑龙状态节点 (BattleUnit.sw_nodes, 挂上顺序 = 图标链表顺序; 每个节点一个图标)
		for nd in nodes:
			for e in ST_ICON:
				if int(nd.bit) & int(e[0]):
					out.append([9139, int(e[1]), -1])
					break
	else:
		for e in ST_ICON:
			if u.status & int(e[0]):
				out.append([9139, int(e[1]), int(u.status_born.get(int(e[0]), 0))])
	for k in BUFF_ACT:
		if u.buffs.has(k):
			var up := int(u.buffs[k][0]) >= 0
			out.append([9142, int(BUFF_ACT[k]) + (0 if up else 1), int(u.status_born.get(k, 0))])
	for i in out.size():
		out[i].append(i)
	out.sort_custom(func(a, b): return int(a[2]) < int(b[2]) or (int(a[2]) == int(b[2]) and int(a[3]) < int(b[3])))
	return out


## 0x460690: 从 (x, y) 起每个 +22, 单行不换行 (画法 0x495ea0)
func _draw_icons(u: BattleUnit, at: Vector2) -> void:
	var ic := _icons_of(u)
	for i in ic.size():
		UiAct.draw_sprite(_c, UiAct.frame(int(ic[i][0]), int(ic[i][1]), _fr), at + Vector2(22 * i, 0))


## 0x460480: 敌方 (+0x183a & 2) 且 +0x1834 == 0 (无受击 / 特殊动作; 这里没有该字段, 一律画) 时, 挂点 3 投影 (sx, sy),
## 第 i 个画在 (sx − 22 + 22i, sy − 15), y 不夹取
func _draw_enemy_icons() -> void:
	for u in bt.units:
		if u == null or u.party or u.dead or u.absent or u.actor == null or not u.actor.visible:
			continue
		var ic := _icons_of(u)
		if ic.is_empty():
			continue
		var w: Variant = bt.marker_world(u, 3)
		var s: Vector2 = bt.screen_pos(w if w != null else u.actor.global_position)
		for i in ic.size():
			UiAct.draw_sprite(_c, UiAct.frame(int(ic[i][0]), int(ic[i][1]), _fr), Vector2(s.x - 22 + 22 * i, s.y - 15))


# ---------------- 竖行动条 0x478250(38, 300) ----------------

## 种族图标动作 = +0x1850: 敌人 / 护驾建单位时 0x49ab90(子类) = 子类 − 110 (0x450799 / 0x450e61), 子类 130 (0x82) 改 9
## (0x4509ac / 0x450f8c)。battle.gd 可给 u.race
func _race(u: BattleUnit) -> int:
	var r: Variant = u.get("race")
	if r != null:
		return int(r)
	var sb := int(u.rec.get("sub", 110))
	return 9 if sb == 130 else clampi(sb - 110, 0, 10)


## 状态栏 0x477af0 在 0x47820e 调 0x478250(38, 300) (cdecl, 后压的 0x26 是第一个参数 = x)。以前写成 (300, 38),
## 行动条被画到了屏幕上方正中; 原版在左下, 「Auto」图 (35, 270) 正下方、队员面板 (x 100 起) 左边。
const ATB_O := Vector2(38, 300)


## 0x478250(x, y): ACT 9133 动作 0 于 (x, y) (14×172, 锚点 8,7 → 左上 (30, 293)); 然后先我方 (单位 0..[0x9693a0]−1,
## 跳过倒下 0x404320 = +0x1878 和 +0x1898 0x461ea0) 再敌方 (6..6+[0x9693a2]−1, 只跳过倒下), 每个调 0x452030(x − 2, y, 高亮)。
## 高亮 = [0x529928] ≥ 0 (有我方单位在下指令) 且序号 == [0x9692b8] (选目标游标)
func _draw_atb() -> void:
	_act(9133, 0, ATB_O)
	var bx := ATB_O.x - 2
	for u in bt.units:
		if u == null or u.absent or u.dead or u.sw_frozen or u.actor == null and not _fake_units():
			continue
		var hl: bool = bt.active != null and cursor_unit == u
		_draw_atb_unit(u, bx, ATB_O.y, hl)


## 0x452030(this, x, y, hl): off = ftol(f32(f32(+0x17ec / 1000.0) × 140)) (0x513d54 = 1000.0, 140 = [ebp−8]); my = y + 140 − off + 10。
## 底图 ACT 9134: 我方动作 0、敌方 (0x457870) 动作 2; 就绪 (+0x1860 == 1) 时改由单位自带播放器 +0x578 播动作 1 / 3 (各 2 帧 × 6 拍, 循环)。
## 小图: 我方 (0x4578a0) 且客串 (0x4578d0 = +0x187c) 且 +0x1884 == 0 (护驾) → 种族 ACT 9098 / 9099 (高亮) 动作 +0x1850 于 (x − 35, my − 2);
##       其他我方 → 头像 ACT 9135 动作 +0x1850 − 1 / 高亮 +0x1850 + 3 于 (x − 35, my − 2)。+0x1850: 队员 = 物件号 1 / 2 / 4 (0x450289),
##       剧情客串 = 3 (0x451120, 同时 +0x1884 = 1), 机关屋单位 = 种族 (0x450d70; 紫云塔子类 130 → 9, 动作 8 / 12 不存在 → 不画)。
## 敌方 → 种族 ACT 9098 / 9099 动作 +0x1850 于 (x + 8, my − 4)
func _draw_atb_unit(u: BattleUnit, x: float, y: float, hl: bool) -> void:
	var off := int(FormulaSwd4.f32(FormulaSwd4.f32(float(u.gauge) / 1000.0) * 140.0))
	var my := y + 140 - off + 10
	var rv: Variant = u.get("atb_ready")
	var ready: bool = bool(rv) if rv != null else u.gauge >= 1000
	var q := 0 if u.party else 2
	if ready:
		_act(9134, q + 1, Vector2(x, my), Color.WHITE, int(_atb_t.get(u, 0)))
	else:
		_act(9134, q, Vector2(x, my))
	if u.party:
		if u.summon or (u.guest and u.sw_guard_k >= 0):
			_act(9099 if hl else 9098, _race(u), Vector2(x - 35, my - 2))
		else:
			var p1850 := 3 if u.guest else (_race(u) if u.sw_x1880 else u.member)
			_act(9135, p1850 + 3 if hl else p1850 - 1, Vector2(x - 35, my - 2))
	else:
		_act(9099 if hl else 9098, _race(u), Vector2(x + 8, my - 4))


## 截图测试用假单位没有模型
func _fake_units() -> bool:
	return bt.get("fake") == true


# ---------------- 目标名牌 0x47d500 ----------------

## 只在选目标时 ([0x9692b8] 为活着的敌人) 画; 原版在每个单位绘制尾部都调用, [0x9692b8] 在选目标以外何时有值未确认
func _draw_target() -> void:
	var u := target
	if u == null or u.party or u.dead:
		return
	var tal: Variant = bt.get("swd4_talisman_count")
	var x0 := 30 if tal != null and int(tal) != 0 else 10
	_act(9136, 0, Vector2(x0, 5))
	var hw := _nb(u.name) * 8 / 2
	_tx(u.name, Vector2(x0 + 60 - hw, 12), F16, pal(15), 1)
	_tx(u.name, Vector2(x0 + 59 - hw, 12), F16, pal(15), 1)
	_bar(9080, 1, Vector2(x0 + 24, 30), float(_bars.get(u, 84.0)))


# ---------------- 指令十字 (状态 1 / 2, 0x478e60) ----------------

## labels / enabled 同父类 (0 上 1 下 2 左 3 右; 空字符串 = 空槽, 子选单里不可选)。sub = 子选单 ([0xa32720] == 1);
## center 黑龙没有。主选单没有禁用; 子选单禁用 (状态 0x20 时 奇術/武術/機關、状态 8 时 絕技) = 动作 0 + 颜色 0x64FFFFFF。
## 返回 0..3; 子选单取消返回 −1 (主选单原版取消无反应); 按 R 逃跑: want_escape = true 并返回 −1 (battle.gd 需检查)
func ring(labels: Array, enabled: Array, sub := false, center := "") -> int:
	_drop_clicks()
	_ev.clear()
	# 每次进入状态 1 / 2 都 0x47d890: 四块从 (180,150) 飞向各自目标, 模式 3 速度 3
	var panels: Array = []
	for k in 4:
		panels.append(BattleHud.ResPanel.new(CROSS_FROM, CROSS_TO[k], 3.0))
	var sel := 0
	if sub:
		while sel < 4 and str(labels[sel]) == "":
			sel += 1
		sel = sel % 4
	elif _turn_key != null and _turn_key == _cur_turn() and _ring_last_main >= 0:
		sel = _ring_last_main   # 同一回合从子选单退回: [0x969c48] 不变
	else:
		Game.play_sound(0x12d)   # 0x465467 回合开始
		_turn_key = _cur_turn()
	_ring = {"labels": labels, "enabled": enabled, "sub": sub, "center": center, "sel": sel, "panels": panels, "t": 0.0}
	if bt.auto_pick():
		await get_tree().create_timer(0.35).timeout
		_ring = {}
		return sel
	while true:
		await get_tree().process_frame
		if _ring.is_empty():
			return -1   # 被外部关掉
		if bt.auto_pick():
			_ring = {}
			return -1
		var evs := _ev.duplicate()
		_ev.clear()
		evs.append_array(_cross_repeat(get_process_delta_time()))
		var hit := _cross_hit()
		var click := _clicked()
		var rclick := _rclicked()
		if hit >= 0 and _mouse_moved and hit != int(_ring.sel) and _selectable(hit):
			_ring.sel = hit
			Game.play_sound(0x12e)
		_mouse_moved = false
		var ok := false
		var ok_snd := false
		var cancel := rclick
		for e in evs:
			var d := ["up", "down", "left", "right"].find(e[0])
			if bool(e[1]) and d < 0:
				continue   # 确认 / 取消 / 逃跑不连发
			if d >= 0 and e.size() > 3 and bool(e[3]):
				continue   # 左摇杆 (原版键码 0x104–0x107): 指令十字不认
			if d >= 0 and bool(e[1]) and not (e.size() > 4 and bool(e[4])):
				continue   # 系统的按键重复不算; 连发由 _cross_repeat 按原版节奏补
			if d >= 0:
				# 方向键 0x476f30 = 刚按下或连发 (按住 > 10 帧后每 [+0x18e0] 帧一次)。
				# 同方向 (0x472019 状态 1 看 [0x969c48] / 0x472211 状态 2 看 [0x969c4c]): 只认方向键 0x88 0x89 0x86 0x87 (上下左右),
				# 按的就是当前选中的那格 → 音效 0x12f、键盘模式、0x474250 确认; 所以按住方向键: 第一下选中, 连发到了就确认。
				# 小键盘 8 2 4 6 (0xaa 0xa4 0xa6 0xa8) 只选中 (0x47230d 起 0x473290 / 0x4734c0 / 0x4736f0 / 0x473ca0, 换格才响 0x12e)
				if not _selectable(d):
					continue
				var kp: bool = e.size() > 2 and bool(e[2])
				if d == int(_ring.sel):
					if not kp:
						ok = true
						ok_snd = true
						Game.kb_mode = true
				else:
					_ring.sel = d
					Game.play_sound(0x12e)
			elif e[0] == "ok":
				ok = true
			elif e[0] == "cancel":
				cancel = true
			elif e[0] == "wheel_down" or e[0] == "wheel_up":
				# 滚轮循环 0..3 并把鼠标移到 (X+50, Y) (方向与是否跳过空槽未确认: 这里跳过不可选的)
				var dd := 1 if e[0] == "wheel_down" else -1
				var s2 := int(_ring.sel)
				for i in 4:
					s2 = (s2 + dd + 4) % 4
					if _selectable(s2):
						break
				if s2 != int(_ring.sel):
					_ring.sel = s2
					Game.play_sound(0x12e)
				var p: Vector2 = (_ring.panels[s2] as BattleHud.ResPanel).pos
				_warp(p + Vector2(50, 0))
			elif e[0] == "escape":
				# 0x47240f: R 只在指令环状态 ([0x969294] 1 / 2) 处理; [0x969434] == 1 时音效 0x135 + 提示, 不置键盘模式;
				# 否则 0x472458 置键盘模式 [0xb3dd34]、指令 [0xa326f4] = 0x32 (逃跑) 后 0x474250
				if bt.no_escape:   # [0x969434] == 1
					Game.play_sound(0x135)
					_popup("无法脱离战斗!!")
				else:
					Game.kb_mode = true
					want_escape = true
					_ring = {}
					return -1
		if click and hit >= 0:
			ok = true
			ok_snd = true
		if ok:
			var s: int = _ring.sel
			if not bool(_ring.enabled[s]) or str(_ring.labels[s]) == "":
				Game.play_sound(0x135)   # 0x474736 等: 「現在無法使用!!」
				_popup("现在无法使用!!")
				continue
			if ok_snd:
				Game.play_sound(0x12f)
			if not sub:
				_ring_last_main = s
			_ring = {}
			return s
		if cancel and sub:
			_ring = {}
			return -1
	return -1


var _ring_last_main := -1


## 指令十字的连发 (0x476f30): 按键计数 [+0x18f0 + 键·16] 每个逻辑帧 +1 (0x41c780, 每帧轮询 0x498dc0), 刚按下 (= 1) 或
## 计数 > 10 且是 [+0x18e0] = 5 (0x41b013) 的倍数时成立 → 第 1 帧, 之后 15、20、25… 帧。黑龙逻辑 35 帧/秒。
## 方向键 (0x86–0x89) 和小键盘 8 2 4 6 (0xaa 0xa4 0xa6 0xa8) 都这样; 只因左摇杆按着的不算 (Pad.stick_only)。
## 返回补的连发事件 [方向, true(重复), 小键盘?, false, true(原版节奏)]
var _cross_held := {}
const CROSS_KEYS := {KEY_UP: ["up", false], KEY_DOWN: ["down", false], KEY_LEFT: ["left", false], KEY_RIGHT: ["right", false],
	KEY_KP_8: ["up", true], KEY_KP_2: ["down", true], KEY_KP_4: ["left", true], KEY_KP_6: ["right", true]}


func _cross_repeat(delta: float) -> Array:
	var out: Array = []
	var tick := 1.0 / 35.0
	for code in CROSS_KEYS:
		var down: bool = Input.is_key_pressed(code) and not Pad.stick_only.has(code)
		if not down:
			_cross_held.erase(code)
			continue
		if not _cross_held.has(code):
			_cross_held[code] = 0.0   # 刚按下那一下 (计数 1) 由按键事件本身给
			continue
		var before := int(float(_cross_held[code]) / tick) + 1
		_cross_held[code] = float(_cross_held[code]) + delta
		for n in range(before + 1, int(float(_cross_held[code]) / tick) + 2):
			if n > 10 and n % 5 == 0:
				out.append([CROSS_KEYS[code][0], true, CROSS_KEYS[code][1], false, true])
	return out


func _cur_turn() -> Variant:
	var a: Variant = bt.active
	return [a, a.turn_count] if a != null else null


## 子选单空槽 (指令号 0) 不可选; 变灰的可以选, 确认时提示
func _selectable(k: int) -> bool:
	return str(_ring.labels[k]) != ""


## 鼠标框 x ∈ [X, X+110), y ∈ [Y−20, Y+30) (X, Y = 面板当前位置)
func _cross_hit() -> int:
	var m := _c.get_local_mouse_position()
	for k in 4:
		var p: Vector2 = (_ring.panels[k] as BattleHud.ResPanel).pos
		if m.x >= p.x and m.x < p.x + 110 and m.y >= p.y - 20 and m.y < p.y + 30:
			return k
	return -1


func _warp(p: Vector2) -> void:
	var vp := _c.get_viewport()
	if vp:
		vp.warp_mouse(_c.get_global_transform_with_canvas() * p)


## 0x48cf50 + 0x48fa70(320, 40, 0, 100, 文字, 2): 提示框; 用 battle.gd 的 _message
func _popup(t: String) -> void:
	if bt.has_method("_message"):
		bt._message(t, 40.0)


func _draw_cross() -> void:
	var sub: bool = _ring.sub
	for k in 4:
		var p: Vector2 = (_ring.panels[k] as BattleHud.ResPanel).pos
		var q := 1 if k == int(_ring.sel) else 0
		var mod := Color.WHITE
		if sub and str(_ring.labels[k]) != "" and not bool(_ring.enabled[k]):
			q = 0
			mod = Color(1, 1, 1, 0x64 / 255.0)
		UiAct.draw_sprite(_c, UiAct.frame(9130, q, 0), p, 0.0, 0.0, mod)
	for k in 4:   # 字在面板之后统一画 (0x47906d)
		var lab := str(_ring.labels[k])
		if lab == "":
			continue
		var p2: Vector2 = (_ring.panels[k] as BattleHud.ResPanel).pos
		_tx(lab, p2 + Vector2(40, -5), F20, pal(14), 0x10)


# ---------------- 清单 (物品 0x47b900 / 奇術 0x47bbb0 / 武術 0x47bee0 / 機關 0x47c210 / 絕技 0x47c540, 都在 (120,60)) ----------------

## 同父类: pages 每页 [{id, name, right, ok, desc, ricon / cost_icon}]; tabs ≥ 0 有页签 (0x47b810), −1 无 (絕技)。返回 id / null。
## 原版没有标题字; 可见 6 行 (絕技 7 行), 行距 30
## list_page: 最后停留的页签 (BattleSwd4 记成各清单的「上次页签」, 0x472580 / 0x4736f0 / 0x473ca0 换页签时写 [0xa3270c..0xa32718])
var list_page := 0


func list(title: String, pages: Array, tabs: int, page := 0, juji := false) -> Variant:
	_drop_clicks()
	_ev.clear()
	list_page = page
	_list = {"title": title, "pages": pages, "tabs": tabs, "page": page, "sel": 0, "top": 0, "juji": juji, "t0": _fr}
	if bt.auto_pick():
		await get_tree().create_timer(0.4).timeout
		_list = {}
		for pg in [page] + range(pages.size()):
			for e in pages[pg]:
				if e.ok and bool(e.get("affordable", true)):
					return e.id
		return null
	while true:
		await get_tree().process_frame
		if _list.is_empty():
			return null
		if bt.auto_pick():
			_list = {}
			return null
		var rows := 7 if juji else 6
		var es: Array = _list.pages[_list.page]
		var evs := _ev.duplicate()
		_ev.clear()
		var m := _c.get_local_mouse_position()
		var click := _clicked()
		var rclick := _rclicked()
		# 鼠标行 x ∈ [120, 360), y ∈ [90+30i, 120+30i): 悬停选中 (0x12e), 左键确认
		var hover := -1
		if m.x >= 120 and m.x < 360 and m.y >= 90 and m.y < 90 + 30 * rows:
			hover = int(_list.top) + int((m.y - 90) / 30)
			if hover >= es.size():
				hover = -1
		if hover >= 0 and _mouse_moved and hover != int(_list.sel):
			_list.sel = hover
			Game.play_sound(0x12e)
		_mouse_moved = false
		# 页签框 (规格「x ∈ [120, 154+34k), y ∈ [60, 86)」原文有歧义, 这里按第 k 个 = [120+34k, 154+34k), 未确认)
		var tab := -1
		if tabs >= 0 and m.y >= 60 and m.y < 86 and m.x >= 120:
			tab = int((m.x - 120) / 34)
			if tab > 2:
				tab = -1
		var ok := click and hover >= 0
		var cancel := rclick
		for e in evs:
			# 清单 = 通用列表控件 0xa32688: 打开时 ([0x969274] & 0x40000000) 按键处理 0x471f5f 每帧调 0x48e630, 滚轮 = ↑↓,
			# 不看键盘模式 (PR #16 反馈: 战斗清单滚轮不翻页)
			match e[0]:
				"down", "wheel_down":
					if int(_list.sel) < es.size() - 1:
						_list.sel = int(_list.sel) + 1
						Game.play_sound(0x12e)
				"up", "wheel_up":
					if int(_list.sel) > 0:
						_list.sel = int(_list.sel) - 1
						Game.play_sound(0x12e)
				"left", "right":
					if tabs >= 0 and not bool(e[1]):
						var d := 1 if e[0] == "right" else -1
						_list.page = (int(_list.page) + d + pages.size()) % pages.size()
						list_page = int(_list.page)
						_list.sel = 0
						_list.top = 0
						_list.t0 = _fr
						Game.play_sound(0x131)
				"ok":
					if not bool(e[1]):
						ok = true
				"cancel":
					cancel = true
		if click and tab >= 0 and tab < pages.size() and tab != int(_list.page):
			_list.page = tab
			list_page = tab
			_list.sel = 0
			_list.top = 0
			_list.t0 = _fr
			Game.play_sound(0x131)
			ok = false
		es = _list.pages[_list.page]
		if ok and es.size():
			var it: Dictionary = es[_list.sel]
			if it.ok and bool(it.get("affordable", true)):
				_list = {}
				return it.id
			Game.play_sound(0x135)
			if not it.ok:
				_popup("消耗点数不足，无法使用!!")
			# affordable == false (BattleSwd4 的技能 / 物品清单): 0x4768d9 消耗不够只放音效 0x135, 停在清单
		elif cancel:
			_list = {}   # 0x476470 取消无音效
			return null
		if int(_list.sel) < int(_list.top):
			_list.top = _list.sel
		elif int(_list.sel) >= int(_list.top) + rows:
			_list.top = int(_list.sel) - rows + 1
	return null


## 消耗图标 ACT 9081: 2 = 體 (+0x60 ≠ 0), 1 = 靈 (+0x62); battle.gd 给 cost_icon 直接用, 否则把苍之涛的 ricon (3 体 / 2 灵) 换过来
func _cost_icon(e: Dictionary) -> int:
	if e.has("cost_icon"):
		return int(e.cost_icon)
	if e.has("ricon"):
		return {3: 2, 2: 1}.get(int(e.ricon), -1)
	return -1


func _draw_list() -> void:
	var o := LIST_O
	var juji: bool = _list.juji
	var rows := 7 if juji else 6
	_act(9137, 0, o)
	if int(_list.tabs) >= 0:   # 0x47b810 页签: 未选动作 k (x+5+32k, y+3); 选中动作 tab+3 跳动 (基准 60, 初速 3, 重力 0.5)
		var pg := int(_list.page)
		for k in 3:
			if k != pg:
				_act(9138, k, o + Vector2(5 + 32 * k, 3))
		_act(9138, pg + 3, Vector2(o.x + 5 + 32 * pg, UiAct.bounce(60.0, _fr - int(_list.t0))))
	_nine(9009, Rect2(o.x - 50, o.y + 220, 560, 40))   # 说明框
	var es: Array = _list.pages[_list.page]
	if es.size() > rows:   # 0x48ef60: 总数 > 可见 → 滚动条底 9137 动作 1 (x+244, y); 滑块 / 箭头的长度与闪烁算法未逆向, 不画
		_act(9137, 1, o + Vector2(244, 0))
	var usable := pal(20)    # [0x969c88]
	var short := pal(21)     # [0x969c8c]
	for r in rows:
		var k := int(_list.top) + r
		if k >= es.size():
			break
		var e: Dictionary = es[k]
		var y := o.y + 30 + 30 * r
		var col := usable if (e.ok and bool(e.get("affordable", true))) else short   # 0x47bb.. 画行时按 0x45c190 (消耗够不够) 选色
		var is_item := not e.has("ricon") and not e.has("cost_icon") and not juji
		_tx(str(e.name), Vector2(o.x + 10, y), F20, usable if is_item else col, 4)
		if is_item:
			_tx("%2d" % str(e.right).strip_edges().to_int(), Vector2(o.x + 180, y), F20, usable, 4)
		elif juji:
			_tx("%3d" % str(e.right).strip_edges().to_int(), Vector2(o.x + 180, y), F20, usable, 4)
		else:
			var ic := _cost_icon(e)
			if ic >= 0:
				_act(9081, ic, Vector2(o.x + 180, y + 10))
			_tx("%4d" % str(e.right).strip_edges().to_int(), Vector2(o.x + 190, y), F20, usable, 4)
		if k == int(_list.sel):
			if is_item:
				_tx(str(e.name), Vector2(o.x + 9, y - 1), F20, usable, 4)
			# 白块 0x49a9e0(x, y+22+30r, 240, 30, 0x78FFFFFF) (絕技 x−5, 宽 245); 混合方式按普通 alpha
			_c.draw_rect(Rect2(o.x - (5 if juji else 0), o.y + 22 + 30 * r, 245 if juji else 240, 30), Color(1, 1, 1, 0x78 / 255.0))
			_tx(str(e.get("desc", "")), Vector2(o.x - 40, o.y + 230), F20, pal(7), 4)


# ---------------- 護駕清单 0x47c820(170,80) ----------------

## rows[k] = {rec: {name, cost: {sp}, hp, level, atk, def, matk, mdef, spd, skills, sub}, out}; rec 为空 = 该槽没有记录。
## ↑↓ 换槽 (无音效, 0x473437); 鼠标操作未逆向 (不支持)
func guard_list(rows: Array) -> Variant:
	_drop_clicks()
	_ev.clear()
	_gl = {"rows": rows, "sel": 0}
	if bt.auto_pick():
		await get_tree().create_timer(0.4).timeout
		var k := -1
		for i in rows.size():
			if not (rows[i] as Dictionary).is_empty():
				k = i
				break
		_gl = {}
		return k if k >= 0 else null
	while true:
		await get_tree().process_frame
		if _gl.is_empty():
			return null
		if bt.auto_pick():
			_gl = {}
			return null
		var evs := _ev.duplicate()
		_ev.clear()
		var cancel := _rclicked()
		_clicked()
		for e in evs:
			match e[0]:
				"up", "down":
					_gl.sel = 1 - int(_gl.sel)
				"ok":
					var k2 := int(_gl.sel)
					_gl = {}
					return k2
				"cancel":
					cancel = true
		if cancel:
			_gl = {}
			return null
	return null


func _draw_guard_list() -> void:
	var x := 170.0
	var y := 80.0
	var rows: Array = _gl.rows
	var sel := int(_gl.sel)
	_act(9146, 0, Vector2(x, y))
	for k in 2:
		_act(9146, 1, Vector2(x - 60, y + 40 * k))
		var r: Dictionary = rows[k].get("rec", {}) if k < rows.size() else {}
		var sb := int(r.get("sub", 0))
		var at := Vector2(x - 45, y + 5 + 40 * k)
		if sb != 0:   # +0xac: 0x49ab90 = 子类 − 110, 130 → 9
			_act(9099 if k == sel else 9098, 9 if sb == 130 else sb - 110, at)
		else:
			_act(9069, 3 if k == sel else 2, at)
	var row: Dictionary = rows[sel] if sel < rows.size() else {}
	var rec: Dictionary = row.get("rec", {})
	if not rec.is_empty():
		_tx(str(rec.get("name", "")), Vector2(x + 12, y + 10), F20, pal(14), 0x10)
		_act(9081, 2, Vector2(x + 180, y + 20))
		_act(9068, 1, Vector2(x + 180, y + 5))
		_tx("%3d" % int((rec.get("cost", {}) as Dictionary).get("sp", 0)), Vector2(x + 205, y + 12), F16, pal(7), 4)
		_act(9081, 0, Vector2(x + 20, y + 50))
		_tx(":%3d" % int(rec.get("hp", 0)), Vector2(x + 32, y + 40), F16, pal(20), 4)
		_tx("等级:", Vector2(x + 95, y + 44), F12, pal(26), 4)
		_tx("%2d" % int(rec.get("level", 1)), Vector2(x + 140, y + 40), F16, pal(20), 4)
		_tx("攻击力:     防御力:", Vector2(x + 12, y + 70), F12, pal(26), 4)
		_tx("%3d         %3d" % [int(rec.get("atk", 0)), int(rec.get("def", 0))], Vector2(x + 60, y + 70), F12, pal(20), 4)
		_tx("仙  攻:     仙  防:", Vector2(x + 12, y + 90), F12, pal(26), 4)
		_tx("%3d         %3d" % [int(rec.get("matk", 0)), int(rec.get("mdef", 0))], Vector2(x + 60, y + 90), F12, pal(20), 4)
		_tx("速  度:", Vector2(x + 12, y + 110), F12, pal(26), 4)
		_tx("%3d" % int(rec.get("spd", 0)), Vector2(x + 60, y + 110), F12, pal(20), 4)
		var sk: Array = rec.get("skills", [])
		for i in 3:
			_tx("使用仙术%s:" % ["一", "二", "三"][i], Vector2(x + 12, y + 140 + 24 * i), F12, pal(26), 4)
			var sid := int(sk[i]) if i < sk.size() else 0
			_tx(str(Battle.obj(sid).get("name", "")) if sid > 0 else "", Vector2(x + 96, y + 138 + 24 * i), F16, pal(20), 4)
	elif bool(row.get("out", false)):
		_tx("召唤中", Vector2(x + 80, y + 80), F20, pal(14), 0x10)
	else:
		_tx("没有护驾", Vector2(x + 70, y + 80), F20, pal(14), 0x10)


# ---------------- 选目标 (状态 3) ----------------

## 标记 = 父类的 3D 模型 SYS00017 (ACT 9109 动作 2); 名牌 0x47d500。←→ / 滚轮 循环 (0x12e), 鼠标指到即选, 左键 / Enter 确认;
## ↑↓ 切换敌我 ([0x969420] 允许时) 由 battle.gd 的 pool 决定, 这里不处理
func pick(pool: Array) -> Variant:
	_drop_clicks()
	_ev.clear()
	var k := 0
	cursor_unit = pool[0]
	target = cursor_unit
	if bt.auto_pick():
		await get_tree().create_timer(0.3).timeout
		cursor_unit = null
		target = null
		return pool[0]
	while true:
		await get_tree().process_frame
		if bt.auto_pick():
			cursor_unit = null
			target = null
			return null
		var evs := _ev.duplicate()
		_ev.clear()
		var m := _c.get_local_mouse_position()
		var click := _clicked()
		var rclick := _rclicked()
		var k0 := k
		if _mouse_moved:
			for i in pool.size():
				if _unit_hit(pool[i], m):
					k = i
					break
		_mouse_moved = false
		var ok := click
		var cancel := rclick
		for e in evs:
			match e[0]:
				"right", "wheel_down":
					k = (k + 1) % pool.size()
				"left", "wheel_up":
					k = (k - 1 + pool.size()) % pool.size()
				"ok":
					if not bool(e[1]):
						ok = true
				"cancel":
					cancel = true
		if k != k0:
			Game.play_sound(0x12e)
		cursor_unit = pool[k]
		target = cursor_unit
		if ok:
			cursor_unit = null
			target = null
			return pool[k]
		if cancel:
			cursor_unit = null
			target = null
			return null
	return null


func _unit_hit(u: BattleUnit, m: Vector2) -> bool:
	if u.actor == null:
		return false
	var bb: Array = u.actor.xb()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in 8:
		var w: Vector3 = u.actor.global_transform * (Vector3(bb[3] if c & 1 else bb[0], bb[4] if c & 2 else bb[1], bb[5] if c & 4 else bb[2]) * 0.01)
		if bt.cam3d().is_position_behind(w):
			return false
		var sp: Vector2 = bt.screen_pos(w)
		lo = lo.min(sp)
		hi = hi.max(sp)
	var ctr := (lo + hi) * 0.5
	var sz := Game.ui_size()
	return ctr.x > 0 and ctr.x < sz.x and ctr.y > 0 and ctr.y < sz.y and m.x >= lo.x and m.x <= hi.x and m.y >= lo.y and m.y <= hi.y


# ---------------- 按键 ----------------

## 方向 ↑↓←→ / 小键盘 8 2 4 6; 确认 Enter / 空格 / 小键盘 5; 取消 Esc / Ctrl / 小键盘 0 / 右键; A 自动; R 逃跑 (0x471e30)
func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_mouse_moved = true
		return
	if e is InputEventMouseButton and e.pressed:
		_lclick = _lclick or e.button_index == MOUSE_BUTTON_LEFT
		_rclick = _rclick or e.button_index == MOUSE_BUTTON_RIGHT
		if Game.kb_mode and _list.is_empty() and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
			return   # 滚轮在鼠标处理 0x472580 里: 键盘模式 [0xb3dd34] 时整段跳过 (左 / 右键按下才清, 见 _mouse_ok)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_ev.append(["wheel_down", false])
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_ev.append(["wheel_up", false])
		return
	if not e.is_pressed():
		return
	var echo: bool = e is InputEventKey and e.echo
	# 0x471e30: 等指令时方向 (含小键盘 8 2 4 6)、确认 (Enter / 空格 / 小键盘 5) 置键盘模式 [0xb3dd34]
	# (0x472044..0x4724f4 共 14 处); 取消不置。逃跑 R 只在逃跑成立时置 (0x472458, 见指令环的 "escape")。
	# 鼠标悬停本来就只在鼠标动了时才看 (动了就清键盘模式), 这里只补置位
	if not echo and (awaiting_input() or not _gl.is_empty()):
		var kbk: bool = e is InputEventKey and (e.keycode in [KEY_KP_8, KEY_KP_2, KEY_KP_4, KEY_KP_6, KEY_KP_5])
		for act in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
			if e.is_action(act):
				kbk = true
		if kbk:
			Game.kb_mode = true
	if e is InputEventKey:
		var kc: int = e.keycode
		var kp := {KEY_KP_8: "up", KEY_KP_2: "down", KEY_KP_4: "left", KEY_KP_6: "right", KEY_KP_5: "ok", KEY_KP_0: "cancel", KEY_CTRL: "cancel"}
		if kp.has(kc):
			_ev.append([kp[kc], echo, kc in [KEY_KP_8, KEY_KP_2, KEY_KP_4, KEY_KP_6]])   # 第 3 项: 小键盘方向 (指令十字同方向不确认)
			return
		if kc == KEY_A or kc == Pad.Y:
			if not echo:
				auto = not auto   # 0x61: 开 / 关自动
			return
		if kc == KEY_R:
			if not echo:
				_ev.append(["escape", false])
			return
	for a in [["ui_up", "up"], ["ui_down", "down"], ["ui_left", "left"], ["ui_right", "right"], ["ui_accept", "ok"], ["ui_cancel", "cancel"]]:
		if e.is_action_pressed(a[0], true):
			_ev.append([a[1], echo, false, e.has_meta("pad_stick")])   # 第 4 项: 来自左摇杆 (Pad.stick_only)
			return


# ---------------- 飘字 (0x457960 生成 / 0x457f50 画 / 0x4cd450 弹跳) ----------------

## kind: hp → ACT 9004 / heal → 9005 / mp → 9031 / sp → 9032 / miss → 9030 失誤 / invalid → 9022 無效。
## 苍之涛才有的 money / doom 不画。延迟: 同一帧同一单位第 n 行推迟 15n 帧 (0x4691a0 [0x969cbc] += 15 的近似; 原版按一次结算累加)
func pop(u: BattleUnit, kind: String, n := 0) -> void:
	var act: int = {"hp": 9004, "heal": 9005, "mp": 9031, "sp": 9032, "miss": 9030, "invalid": 9022}.get(kind, 0)
	if act == 0 or u == null:
		return
	if u.party and (act == 9005 or act == 9004):
		bt.hud_panel = true   # 0x4783b0(1): 我方回复 / 受击 → 状态栏显示
	if Engine.get_process_frames() != _fl_frame:
		_fl_frame = Engine.get_process_frames()
		_fl_same.clear()
	var same := int(_fl_same.get(u, 0))
	_fl_same[u] = same + 1
	pop_delay(u, act, n, same * 15)


## 直接按原版参数生成: act = ACT 号, value = 数值, delay = 推迟帧数
func pop_delay(u: BattleUnit, act: int, value: int, delay: int) -> void:
	var s := Vector2(320, 240)
	if u.actor != null:
		s = bt.screen_pos(u.actor.global_position + Vector3(0, 0.8, 0))   # +0x1698 世界坐标 y + 80
	elif u.has_meta("fake_screen"):   # 截图测试
		s = u.get_meta("fake_screen")
	if s.x > 600:
		s.x = 600
	if s.x < 40:
		s.x = 40
	if s.y > 480:
		s.y = 400
	if s.y < 50:
		s.y = 50
	_fl.append({"unit": u, "act": act, "action": 0, "value": absi(value), "delay": delay, "img": act == 9030 or act == 9022,
		"x0": s.x, "y0": s.y, "x": s.x, "y": s.y, "b": 5.0, "v": 5.0, "g": 1.0, "n": 3, "init": false,
		"vx": 0.5 - float(randi() % 100) / 100.0, "alpha": 255, "shown": false})
	var ms := _mod_num_style(MOD_KIND.get(act, ""))
	if not ms.is_empty():   # 创意工坊 tweaks.json damage_numbers (原版没有): 起点 / 推迟照原版, 样式和寿命按 mod (同苍之涛 _draw_pop_mod)
		_fl[-1].merge({"mod": ms, "kind": MOD_KIND[act], "n": absi(value), "t": 0.0, "off": 0}, true)


## 飘字 ACT → tweaks.json damage_numbers 的种类 (同 pop 的对应; 黑龙没有金钱飘字, money 不会用到)
const MOD_KIND := {9004: "hp", 9005: "heal", 9031: "mp", 9032: "sp"}


## 0x457dc0(ACT, 动作, 推迟): 飘一张图 (增减益图标 ACT 9142, 0x45c9e0)
func pop_img(u: BattleUnit, act: int, action: int, delay: int) -> void:
	pop_delay(u, act, 0, delay)
	if _fl.size():
		_fl[-1].img = true
		_fl[-1].action = action


func _tick_floats() -> void:
	for nd in _fl.duplicate():
		if int(nd.delay) > 0:
			nd.delay = int(nd.delay) - 1
			continue
		if nd.has("mod"):   # mod 样式: 按 anim.duration 计时, 到了就删 (不走原版弹跳 / 淡出)
			nd.t = float(nd.t) + BattleSwd4.TICK4
			if float(nd.t) >= _pop_life(nd):
				_fl.erase(nd)
			continue
		if not bool(nd.shown):
			nd.shown = true   # 第一帧画在起点, 之后每帧先画后动
			continue
		if _float_step(nd):
			nd.alpha = maxi(int(nd.alpha) - 20, 0)
			if int(nd.alpha) == 0:
				_fl.erase(nd)


## 0x4cd450 (模式 +0x64 = 1, +0x68 = 0, 反弹 +0x60 = 1): 返回 true = 本帧计入淡出
func _float_step(nd: Dictionary) -> bool:
	if not bool(nd.init):
		nd.init = true
		nd.x = nd.x0
		nd.y = nd.y0
		nd.v = nd.b
	nd.x = float(nd.x) + float(nd.vx)
	nd.y = float(nd.y) - float(nd.v)
	nd.v = float(nd.v) - float(nd.g)
	if float(nd.y) <= float(nd.y0):
		return false
	nd.y = nd.y0
	nd.b = float(nd.b) - float(nd.b) / 2.0
	nd.v = nd.b
	if float(nd.v) <= 1.0:
		nd.b = 0.0
		nd.v = 0.0
		nd.n = int(nd.n) - 1
		return int(nd.n) <= 0
	return false


func _draw_float(nd: Dictionary) -> void:
	if int(nd.delay) > 0:
		return
	if nd.has("mod"):
		_draw_pop_mod(nd, nd.mod, Vector2(float(nd.x0), float(nd.y0)))
		return
	var mod := Color(1, 1, 1, int(nd.alpha) / 255.0)
	var p := Vector2(float(nd.x), float(nd.y))
	if bool(nd.img):   # 0x4ccf30: 画单图 (失手 / 无效是动作 0; 增减益图标 9142 带动作号)
		_act(int(nd.act), int(nd.get("action", 0)), p, mod)
		return
	# 0x4ccb90: 从十亿位往下, 前导零不画也不占位, 个位必画; 每位左端在当前 x, x += 帧宽 × 0.8
	var v := int(nd.value)
	var div := 1000000000
	var started := false
	while div >= 1:
		var d := v / div
		v -= d * div
		if d != 0 or started or div == 1:
			started = true
			var f := UiAct.frame(int(nd.act), d, 0)
			UiAct.draw_frame(_c, f, p, 1.0, mod)
			var w := 22.0
			if not f.is_empty() and f.region != null:
				w = (f.region as Rect2).size.x
			p.x += w * 0.8
		div /= 10


func symbol_pop(_u: BattleUnit, _qq: int) -> void:
	pass   # 头顶符号 ACT 9007: 黑龙没有


func slide_in() -> void:
	pass   # 黑龙队员面板没有滑入 (0x477af0 的 y 偏移 [ebp−0x14] 来源未逆向, 按 0)


# ---------------- 敌人资料 0x467c90 ----------------

## 九宫格 ACT 9002 (10,10,620,460); 第 r 行 y = 25+35r: 标签 20 号 色 7 x=30, 值 色 6 x=140 (r<5) / 130 (r≥5);
## [0x969c10] == 0 时值 (连名字) 显示「??????」。值取单位 +0xd70 结构 (怪物原始记录, 不含增减益): 这里用 base_stat
func _draw_spy() -> void:
	var t := spy
	_nine(9002, Rect2(10, 10, 620, 460))
	var rows := [["名字", t.name], ["等级", str(t.level)], ["生命", "%d/%d" % [t.hp, t.hp_max]], ["灵力", "%d/%d" % [t.mp, t.mp_max]],
		["体力", "%d/%d" % [t.sp, t.sp_max]], ["攻击力", str(t.base_stat("atk"))], ["防御力", str(t.base_stat("def"))],
		["速度", str(t.base_stat("spd"))], ["仙攻", str(t.base_stat("matk"))], ["仙防", str(t.base_stat("mdef"))],
		["仙命", str(t.base_stat("mhit"))]]
	for r in rows.size():
		var y := 25 + 35 * r
		_tx(str(rows[r][0]), Vector2(30, y), F20, pal(7), 4)
		_tx(str(rows[r][1]) if spy_values else "??????", Vector2(140 if r < 5 else 130, y), F20, pal(6), 4)


# ---------------- 结算 0x4793b0 (状态 100 → 101 → 102/103 → 110 → 300) ----------------

## data: {cards: [{member, name, lv, exp, gain, art, next_exp?, slot?}], exp_total?,
##        levelups: [{member, name, lv, old: {hp_max, mp_max, sp_max, atk, def, spd, matk, mdef}, new: {...}, learned: [名字]}],
##        items: [{name, n}], money: 待加, money_total: 加完后的总数, res: [3 项待加], res_total: [3 项加完后]}
## 经验 / 金钱的滚动只是显示 (存档由 battle.gd 先加好); 99 → 黑龙等级上限 60 (0x479e5c / 0x47adbe)
func results(data: Dictionary) -> void:
	var cards: Array = data.get("cards", [])
	var tot := int(data.get("exp_total", cards.reduce(func(a, c): return a + int(c.gain), 0)))
	_result = {"st": 100, "data": data, "wait": 220, "fade": 0.0, "fdir": 0, "rolling": false, "tot": tot,
		"rem": cards.map(func(c): return int(c.gain)), "exp": cards.map(func(c): return int(c.exp)), "snd": 0, "press": false}
	# 100 (0x479720): [0x529984] = 220 每帧 −2 (确认清 0) → 淡出 0→255 步 20 → 清旗标 8020 (不画 3D) → 淡入 255→0 步 25
	await _res_wait(func(): return int(_result.wait) <= 0, true)
	_result.fdir = 20
	await _res_wait(func(): return float(_result.fade) >= 1.0)
	if bt.has_method("swd4_hide_scene"):
		bt.swd4_hide_scene()   # 旗标 8020: battle.gd 停画 3D 场景
	var n := cards.size()
	var panels: Array = []
	for i in n:   # 卡 0 (−640,60) / 卡 1 (640,200) / 卡 2 (−640,340) → x 0, 速 6; 标题 (0,−100)→(0,0) 速 4
		var sl := int(cards[i].get("slot", i))
		var yy: float = [60.0, 200.0, 340.0][mini(sl, 2)]
		panels.append(BattleHud.ResPanel.new(Vector2(-640.0 if sl % 2 == 0 else 640.0, yy), Vector2(0, yy), 6.0))
	_result.panels = panels
	_result.title = BattleHud.ResPanel.new(Vector2(0, -100), Vector2.ZERO, 4.0)
	_result.fdir = -25
	_result.st = 101   # 粒子 0x47e130 (效果 1101) 不做
	# 101 确认 (0x476146): 第一次开始滚经验; 总经验 [0x96929c] ≠ 0 时要等滚完 (滚完置 0) 再按一次
	await _res_press()
	# 0x47614f → 0x47dd60: 法宝升级提示「法寶%s升級」0x48fa70(520, 100 + 140·单位 + 60·格, 0, 100000, …) + 音效 0x26。
	# 文字缓冲是同一个静态区 0xa35bbc, 几条同时在的提示都显示最后一条的文字 (照原版); 提示消失的时机 (时长 100000 ×10 毫秒) 未核对, 画到结算结束
	var au: Array = data.get("art_up", [])
	if au.size():
		_result.art_tips = au.map(func(x): return Vector2(520, 100 + 140 * int(x.unit) + 60 * int(x.k)))
		_result.art_text = "法宝%s升级" % str(au[-1].name)
		for _x in au:
			Game.play_sound(0x26)
	# 同一个 0x47dd60 的尾段: 仙術道場学会 → 「学到法术%s」0x48fa70(520, 240, …) + 音效 0x26; 文字缓冲同上 (共用), 在法宝提示之后写 → 都显示这一条
	var dj := str(data.get("dojo_tip", ""))
	if dj != "":
		var tips: Array = _result.get("art_tips", [])
		tips.append(Vector2(520, 240))
		_result.art_tips = tips
		_result.art_text = "学到法术%s" % dj
		Game.play_sound(0x26)
	_result.rolling = true
	if int(_result.tot) != 0:
		await _res_wait(func(): return int(_result.tot) == 0)
		await _res_press()
	# 102: 0x47ad40 找升级者 (音效 0x1f7), 升级页 0x47a3a0(100,50); 框 (−400,50)→(100,50) / 头像 (680,55)→(105,55) 速 4
	_result.st = 102
	for lu in data.get("levelups", []):
		Game.play_sound(0x1f7)
		_result.lu = lu
		_result.box = BattleHud.ResPanel.new(Vector2(-400, 50), Vector2(100, 50), 4.0)
		_result.face = BattleHud.ResPanel.new(Vector2(680, 55), Vector2(105, 55), 4.0)
		_result.learn = ""
		# 确认只在框到位后有效 (0x4761b0); 学到技能 → 103 叠学到框 0x47afb0(320,320), 再确认回 102 找下一个
		await _res_press(func(): return (_result.box as BattleHud.ResPanel).done)
		var ln: Array = lu.get("learned", [])
		if ln.size():
			_result.st = 103
			_result.learn = "%s学到%s" % [str(lu.name), str(ln[-1])]
			await _res_press()
			_result.st = 102
	# 110: 获得物品页 (0x47b0f0(200,200)); 有物品时音效 0x1f6
	var items: Array = data.get("items", [])
	if items.size():
		Game.play_sound(0x1f6)
	var res: Array = data.get("res", [0, 0, 0])
	var rt: Array = data.get("res_total", [0, 0, 0])
	_result.st = 110
	_result.lu = null
	_result.money = int(data.get("money", 0))
	_result.res = res.duplicate()
	_result.res_now = [int(rt[0]) - int(res[0]), int(rt[1]) - int(res[1]), int(rt[2]) - int(res[2])]
	_result.money_now = int(data.get("money_total", 0)) - int(data.get("money", 0))
	_result.rolling = false
	# 110 确认 (0x47621a): 第一次 → 资源一次加入、金钱开始滚; 金钱 [0x969298] ≠ 0 时等滚完再按
	await _res_press()
	_result.rolling = true
	if int(_result.money) != 0:
		await _res_wait(func(): return int(_result.money) == 0)
		await _res_press()
	# → 淡出 0→255 步 20, 状态 300; 淡出完 (或 300 时再按确认) → 0x463da0 结束战斗
	_result.st = 300
	_result.fdir = 20
	await _res_wait(func(): return float(_result.fade) >= 1.0, true)
	_result = {}


## 等条件成立; skip_on_press: 确认键也算 (100 的倒数 / 300 的淡出)
func _res_wait(cond: Callable, skip_on_press := false) -> void:
	_ev.clear()
	_clicked()
	while not bool(cond.call()):
		await get_tree().process_frame
		if skip_on_press and _res_pressed():
			if int(_result.st) == 100:
				_result.wait = 0
			else:
				return


## 等一次确认 (Enter / 空格 / 小键盘 Enter 0xa7 / 左键); ready 为 false 时按了也不算
func _res_press(ready := Callable()) -> void:
	_ev.clear()
	_clicked()
	var idle := 0.0
	while true:
		await get_tree().process_frame
		idle += get_process_delta_time()
		var p: bool = _res_pressed() or (bt.auto_pick() and idle > 1.2)
		if p and (not ready.is_valid() or bool(ready.call())):
			return


func _res_pressed() -> bool:
	var p := _clicked()
	for e in _ev:
		if e[0] == "ok" and not bool(e[1]):
			p = true
	_ev.clear()
	return p


func _res_tick() -> void:
	var r := _result
	if r.has("fdir") and int(r.fdir) != 0:
		r.fade = clampf(float(r.fade) + float(r.fdir) / 255.0, 0.0, 1.0)
		if float(r.fade) <= 0.0 and int(r.fdir) < 0:
			r.fdir = 0
	match int(r.st):
		100:
			if int(r.wait) > 0:
				r.wait = int(r.wait) - 2
		101:
			for p in r.panels:
				(p as BattleHud.ResPanel).tick()
			(r.title as BattleHud.ResPanel).tick()
			if bool(r.rolling) and int(r.tot) != 0:
				_roll_exp()
		102, 103:
			if r.get("box") != null:
				(r.box as BattleHud.ResPanel).tick()
				(r.face as BattleHud.ResPanel).tick()
		110:
			if bool(r.rolling):
				_roll_money()


## 0x479d62: 每帧每人 加 = 剩余 ≥ 4 ? 剩余/4 : 剩余; 等级 ≥ 60 只扣不加; 全员剩 0 → 总经验清 0; 否则每 2 帧音效 0x2c
func _roll_exp() -> void:
	var cards: Array = _result.data.cards
	var done := 0
	for i in cards.size():
		var rem := int(_result.rem[i])
		if rem == 0:
			done += 1
			continue
		var add := rem / 4 if rem >= 4 else rem
		if rem > 0:
			_result.rem[i] = rem - add
		if int(cards[i].lv) >= 60:
			continue
		_result.exp[i] = int(_result.exp[i]) + add
	if done >= cards.size():
		_result.tot = 0
	else:
		_result.snd = int(_result.snd) + 1
		if int(_result.snd) >= 2:
			_result.snd = 0
			Game.play_sound(0x2c)


## 0x47b2a7: 资源三项一次加入; 金钱每帧 加 = |剩余| ≥ 4 ? 剩余/4 : 剩余, 每 2 帧音效 0x2c
func _roll_money() -> void:
	for k in 3:
		if int(_result.res[k]) != 0:
			_result.res_now[k] = int(_result.res_now[k]) + int(_result.res[k])
			_result.res[k] = 0
	var m := int(_result.money)
	if m == 0:
		return
	_result.snd = int(_result.snd) + 1
	if int(_result.snd) >= 2:
		_result.snd = 0
		Game.play_sound(0x2c)
	var add := m
	if m >= 4 or m <= -4:
		add = int(m / 4.0) if m < 0 else m / 4   # cdq / and 3 / sar 2 = 向零取整
	_result.money = m - add
	_result.money_now = int(_result.money_now) + add


func _draw_result() -> void:
	var st := int(_result.st)
	if st >= 101:
		_act(9140, 2, Vector2.ZERO)   # 胜利底图 0182 (640×480)
	match st:
		101:
			_draw_cards()
		102, 103:
			_draw_lvpage(Vector2(100, 50))
			if st == 103:
				_draw_learn(Vector2(320, 320))
		110, 300:
			_draw_items()
	for p in _result.get("art_tips", []):
		Dialog.draw_top_tip(_c, str(_result.art_text), 1.0, p)
	_fade_rect(float(_result.get("fade", 0.0)))


## 0x479990 后半: 卡 i 九宫格 9009 (sx, sy, 640, 140); 头像 ACT 9018 (sx+100, 185+140i) (y 不跟卡片);
## 档案 +0x48 & 1 时再叠画一次 flags 0x28 (含义未确认, 不画); 字 20 号 标签色 7 / 数值色 24 在 (sx+180, sy+15/45/75/105)
func _draw_cards() -> void:
	var cards: Array = _result.data.cards
	for i in cards.size():
		var cd: Dictionary = cards[i]
		var sl := int(cd.get("slot", i))
		var o: Vector2 = (_result.panels[i] as BattleHud.ResPanel).pos
		_nine(9009, Rect2(o, Vector2(640, 140)))
		var mi := clampi(int(cd.member) - 1, 0, PORTRAIT.size() - 1)
		_act(9018, PORTRAIT[mi], Vector2(o.x + 100, 185 + 140 * sl))
		var nx: Variant = cd.get("next_exp")
		var need := int(nx) if nx != null else State.exp_threshold(int(cd.lv))
		var rows := [["等级:", "     %2d" % int(cd.lv)], ["获得经验值:", "             %8d" % int(_result.rem[i])],
			["下一级经验值:", "             %8d" % maxi(need - int(_result.exp[i]), 0)],
			["每个法宝经验值:", "             %8d" % int(cd.get("art", 0))]]
		for k in 4:
			_tx(rows[k][0], Vector2(o.x + 180, o.y + 15 + 30 * k), F20, pal(7), 4)
			_tx(rows[k][1], Vector2(o.x + 180, o.y + 15 + 30 * k), F20, pal(24), 4)
	var tp: Vector2 = (_result.title as BattleHud.ResPanel).pos
	_nine(9009, Rect2(tp, Vector2(640, 60)))
	_tx("战斗结果", Vector2(280, tp.y + 22), F20, pal(26), 4)


## 0x47a3a0(100,50): ACT 9141 动作 0 在框位置, 动作 1 在头像位置, ACT 9018 头像 (头像位置 + (55,120));
## 框到位后才画字: 标题 (x+170, y+10); 第 k 行 (x+130, y+40+25k) 旧值 色 7, 新值 > 旧值时补 15 个空格画新值 (色 24) + 箭头 9068 动作 0 (x+260, y+35+25k)
const LV_ROWS := [["生命:  ", "hp_max"], ["灵力:  ", "mp_max"], ["体力:  ", "sp_max"], ["攻击力:", "atk"], ["防御力:", "def"],
	["速度:  ", "spd"], ["仙攻:  ", "matk"], ["仙防:  ", "mdef"]]


func _draw_lvpage(o: Vector2) -> void:
	var lu: Variant = _result.get("lu")
	if lu == null:
		return
	var bp: Vector2 = (_result.box as BattleHud.ResPanel).pos
	var fp: Vector2 = (_result.face as BattleHud.ResPanel).pos
	_act(9141, 0, bp)
	_act(9141, 1, fp)
	var mi := clampi(int(lu.member) - 1, 0, PORTRAIT.size() - 1)
	_act(9018, PORTRAIT[mi], fp + Vector2(55, 120))   # [0xa34018] 粒子 6500 不做
	if not (_result.box as BattleHud.ResPanel).done:
		return
	_tx("%s升第%d级" % [str(lu.name), int(lu.lv)], o + Vector2(170, 10), F20, pal(7), 4)
	for k in LV_ROWS.size():
		var r: Array = LV_ROWS[k]
		var y := o.y + 25 * k
		var a := int((lu.old as Dictionary).get(r[1], 0))
		var b := int((lu.new as Dictionary).get(r[1], 0))
		_tx("%s%4d" % [r[0], a], Vector2(o.x + 130, y + 40), F20, pal(7), 4)
		if b > a:
			_tx("               %4d" % b, Vector2(o.x + 130, y + 40), F20, pal(24), 4)
			_act(9068, 0, Vector2(o.x + 260, y + 35))


## 0x47afb0(320,320): 「%s學到%s」, 字节数 n: 九宫格 ACT 9002 (x − 6n, y, (n/2)·26, 50), 字 (x + 16 − 6n, y + 12) 色 7
func _draw_learn(o: Vector2) -> void:
	var s := str(_result.learn)
	if s == "":
		return
	var nb := _nb(s)
	_nine(9002, Rect2(o.x - 6 * nb, o.y, (nb / 2) * 26, 50))
	_tx(s, Vector2(o.x + 16 - 6 * nb, o.y + 12), F20, pal(7), 4)


## 0x47b0f0: 框 (0,100,640,60)「获得物品」(280,122) 色 26; 框 (0,160,640,320) 物品「%-16s X %2d」(200, 180+30i) 色 20;
## 框 (0,0,640,100): 「获得」(50,20) /「现有」(50,55) 色 26; 四栏数值「        %-7d」x = 50/170/290/410, 待加色 24 在 y 20, 现有色 20 在 y 55;
## 图标 ACT 9926 动作 0x21 / 0x1e / 0x1f / 0x20 在 (x+50, 14) 和 (x+50, 50)。第 2–4 栏对应 res[0..2] ([0x9692a0/a4/a8]), 含义未确认
func _draw_items() -> void:
	_nine(9009, Rect2(0, 100, 640, 60))
	_tx("获得物品", Vector2(280, 122), F20, pal(26), 4)
	_nine(9009, Rect2(0, 160, 640, 320))
	var items: Array = _result.data.get("items", [])
	for i in items.size():
		var it: Dictionary = items[i]
		_tx("%s X %2d" % [_ljust(str(it.name), 16), int(it.n)], Vector2(200, 180 + 30 * i), F20, pal(20), 4)
	_nine(9009, Rect2(0, 0, 640, 100))
	_tx("获得", Vector2(50, 20), F20, pal(26), 4)
	_tx("现有", Vector2(50, 55), F20, pal(26), 4)
	var pend := [int(_result.money), int(_result.res[0]), int(_result.res[1]), int(_result.res[2])]
	var now := [int(_result.money_now), int(_result.res_now[0]), int(_result.res_now[1]), int(_result.res_now[2])]
	var icon := [0x21, 0x1e, 0x1f, 0x20]
	for k in 4:
		var x := 50 + 120 * k
		_tx("        %s" % _ljust(str(pend[k]), 7), Vector2(x, 20), F20, pal(24), 4)
		_act(9926, icon[k], Vector2(x + 50, 14))
		_tx("        %s" % _ljust(str(now[k]), 7), Vector2(x, 55), F20, pal(20), 4)
		_act(9926, icon[k], Vector2(x + 50, 50))


# ---------------- GameOver (状态 200 → 201, 0x47e1d0) ----------------

## 新接口 (父类没有): battle.gd 战败时 await hud.game_over()。200: 60 帧后自动确认 → 淡出 0→255 步 10, 停音乐 (0x500e20(4,1,0));
## 201: 淡出完 → 淡入 255→0 步 10, 播 MAPS 乐 0x5a (这里不播, 交给 battle.gd), 画 ACT 9120 (3 帧各 9 拍, 不循环) 与
## 「請按ENTER鍵離開」(520,440) 12 号 色 18 flags 2; 确认且淡入完 → 0x463da0 返回。[0x969274] & 0x1000000 (可输的战斗) 时直接返回
func game_over(can_lose := false) -> void:
	_go = {"st": 200, "t": 0, "fade": 0.0, "fdir": 0}
	while int(_go.t) < 60:
		await get_tree().process_frame
	_go.fdir = 10
	while float(_go.fade) < 1.0:
		await get_tree().process_frame
	if can_lose:
		_go = {}
		return
	_go.st = 201
	_go.t = 0
	_go.fdir = -10
	_ev.clear()
	_clicked()
	while true:
		await get_tree().process_frame
		if _res_pressed() and float(_go.fade) <= 0.0:
			break
	_go = {}


func _draw_gameover() -> void:
	if int(_go.st) == 201:
		_act(9120, 0, Vector2.ZERO, Color.WHITE, int(_go.t))
		_tx("请按ENTER键离开", Vector2(520, 440), F12, pal(18), 2)
	_fade_rect(float(_go.fade))
