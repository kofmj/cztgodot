class_name Sw4Ui
extends RefCounted
## 黑龙 (SWD4.exe) 界面绘制小工具: 菜单各页共用。规格同 BattleHudSwd4 文件头 (文字 0x41a7b0 / 调色板 0x529b84 / ACT 0x4960d0)
## 逻辑帧 35 / 秒 (0x490340(0x23))

const TICK := 1.0 / 35.0
const F20 := 20   # 字体 0xabab60
const F16 := 16   # 0xabbfa8
const F12 := 12   # 0xab98b8


static func pal(i: int) -> Color:
	return BattleHudSwd4.pal(i)


## 文字 0x41a7b0(字体, 表面, x, y, 串, 色, flags): (x, y) = 字格左上角; 全角占一个字号宽、半角一半。
## flags 1 单像素 / 2 字 + 下方影子 / 4 横向加粗 + 影子 / 0x10 四周描边; 影子 / 描边色 = 0x418a10 设的色 (默认黑)
static func tx(ci: CanvasItem, s: String, pos: Vector2, fsz: int, col: Color, flags := 4, shadow := Color(0, 0, 0)) -> void:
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
				ci.draw_string(f, p + Vector2(1, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shadow)
				ci.draw_string(f, p + Vector2(2, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shadow)
				ci.draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
				ci.draw_string(f, p + Vector2(1, 0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			elif flags & 2:
				ci.draw_string(f, p + Vector2(0, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shadow)
				ci.draw_string(f, p + Vector2(1, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shadow)
				ci.draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			elif flags & 0x10:
				ci.draw_string_outline(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 2, shadow)
				ci.draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			else:
				ci.draw_string(f, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += adv


## Big5 字节数 (strlen): 全角 2 / 半角 1
static func nb(s: String) -> int:
	var n := 0
	for ch in s:
		n += 1 if ch.unicode_at(0) < 0x80 else 2
	return n


## 0x4960d0(act, 动作, x, y, 0): 画在 (点 − 锚点); ticks = 已过逻辑帧 (动画)
static func act(ci: CanvasItem, a: int, q: int, pos: Vector2, ticks := 0, mod := Color.WHITE) -> void:
	UiAct.draw(ci, a, q, ticks, pos, 1.0, mod)


## 0x496230(act, 动作, x, y, w, 0): 只画源图左边 w 像素 (w 为 0 时原版按 1)
static func act_w(ci: CanvasItem, a: int, q: int, pos: Vector2, w: float) -> void:
	var f := UiAct.frame(a, q, 0)
	if f.is_empty() or f.tex == null or w <= 0:
		return
	var r: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	var ww := minf(w, r.size.x)
	ci.draw_texture_rect_region(f.tex, Rect2(pos - (f.pivot as Vector2), Vector2(ww, r.size.y)), Rect2(r.position, Vector2(ww, r.size.y)))


## 0x49abb0(act, 动作, x, y, w): 先画动作 0 底条, 再画动作 q 的左 w 像素
static func bar(ci: CanvasItem, a: int, q: int, pos: Vector2, w: float) -> void:
	act(ci, a, 0, pos)
	act_w(ci, a, q, pos, w)


## 精灵移动器 (每个 0x44 字节; 0x4cc2a0 模式 / 0x4cc2d0 起终点 / 0x4cc3e0 速度 / 0x4cc400 延迟 / 0x4cc390 目标偏移 / 0x4cc420 每帧更新)
##   模式 1: 立即到位; 2: 延迟后匀速 speed 像素 / 帧 (剩余 < speed 到位);
##   3: 延迟后每帧走剩余距离的 1/speed, 剩余 < speed 时每帧走 1 像素 (常量 0x5130c8 = 1.0), 剩余 ≤ 1 到位并转模式 1
##   取位置 0x4cc720 / 0x4cc740 = _ftol (向零取整)
class Mover:
	var pos := Vector2.ZERO
	var to := Vector2.ZERO
	var mode := 0
	var speed := 0
	var delay := 0
	var done := false

	func setup(x0: float, y0: float, x1: float, y1: float) -> void:
		pos = Vector2(x0, y0)
		to = Vector2(x1, y1)
		done = false

	func shift(dx: float, dy: float) -> void:
		to += Vector2(dx, dy)
		done = false

	func tick() -> void:
		match mode:
			1:
				pos = to
				done = true
			2, 3:
				if delay > 0:
					delay -= 1
					return
				var d := to - pos
				var l := d.length()
				var u := d / l if l > 0.0 else Vector2.ZERO
				if mode == 2:
					if l < float(speed):
						pos = to
						done = true
					else:
						pos += u * float(speed)
				elif l < float(speed):
					pos += u
					if l <= 1.0:
						done = true
						mode = 1
						pos = to
				else:
					pos += u * (l / float(speed))

	func ipos() -> Vector2:
		return Vector2(int(pos.x), int(pos.y))


## 0x49a9e0(x, y, w, h, 0x64FFFFFF): ACT 9043 动作 1「光棒」拉伸到 w×h, 颜色 0x64FFFFFF (alpha 100)
static func glow(ci: CanvasItem, r: Rect2) -> void:
	var f := UiAct.frame(9043, 1, 0)
	if f.is_empty() or f.tex == null:
		ci.draw_rect(r, Color(1, 1, 1, 100 / 255.0))
		return
	var src: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	ci.draw_texture_rect_region(f.tex, r, src, Color(1, 1, 1, 100 / 255.0))


## 0x48d990(9002, x, y, w, h) 九宫格 (中心格纹理, 同对白窗口皮肤)
static func nine(ci: CanvasItem, r: Rect2) -> void:
	var f := UiAct.frame(9002, 0, 0)
	Dialog.draw_nine(ci, f.tex if not f.is_empty() else null, r, true)


## 0x48e460(9003, 0, x, y, w, h): 呼吸缩放的选择框; 缩放 = (w / 帧宽 + p, h / 帧高 + p), p 每次调用 ±0.005 在 0..0.05 往返
## ([0xa35cc4] / [0x529b58] 全局, 所有调用共用)
static var _pulse := 0.0
static var _pulse_d := 0.005


static func pulse_step() -> void:
	_pulse += _pulse_d
	if _pulse >= 0.05:
		_pulse = 0.05
		_pulse_d = -0.005
	elif _pulse <= 0.0:
		_pulse = 0.0
		_pulse_d = 0.005


static func select_box(ci: CanvasItem, pos: Vector2, w: float, h: float) -> void:
	var f := UiAct.frame(9003, 0, 0)
	if f.is_empty() or f.tex == null:
		return
	var r: Rect2 = f.region if f.region != null else Rect2(Vector2.ZERO, (f.tex as Texture2D).get_size())
	var s := Vector2(w / r.size.x + _pulse, h / r.size.y + _pulse)
	ci.draw_set_transform(pos, 0, s)
	ci.draw_texture_rect_region(f.tex, Rect2(f.pd as Vector2, r.size), r, f.oc as Color)
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## 说明文字 0x4885a0(字体, 串, x, y, 最多行, 宽, 初始色): 逐字节排, 每字节 11px, 行高 25; "%N" 换行, "%C<d>" 换色,
## "%Q" / 结尾停; (已排字节 + 本段字节)·10 > 宽 时换行; 到最多行 − 1 行后不再换行; 20px flags 4
static func para(ci: CanvasItem, text: String, pos: Vector2, max_lines: int, width: int, col_i: int) -> void:
	var col := pal(col_i)
	var line := 0
	var bytes := 0
	var i := 0
	var n := text.length()
	while i < n:
		var ch := text[i]
		if ch == "%" and i + 1 < n:
			var c2 := text[i + 1]
			if c2 == "Q":
				break
			if c2 == "N":
				if line < max_lines - 1:
					line += 1
					bytes = 0
				i += 2
				continue
			if c2 == "C":
				var j := i + 2
				var num := ""
				while j < n and text[j].is_valid_int():
					num += text[j]
					j += 1
				if num != "":
					col = pal(int(num))
				i = j
				continue
		var b := 1 if ch.unicode_at(0) < 0x80 else 2
		if (bytes + b) * 10 > width and line < max_lines - 1:
			line += 1
			bytes = 0
		tx(ci, ch, pos + Vector2(11 * bytes, 25 * line), F20, col, 4)
		bytes += b
		i += 1


## 通用滚动列表控件 (结构 0x6c 字节; 输入 0x48e630 / 绘制 0x48ef60)
## 键 0x98 / 0x99 / 0x9a / 0x9b 的物理键未确认, 这里按 Home / End / PgUp / PgDn
class ListCtl:
	var act := 9042
	var q := 0
	var cur := 0          # +0x18 光标 (可见行内)
	var top := 0          # +0x1c 顶行
	var vis := 8          # +0x20
	var total := 0        # +0x24
	var sx := 0.0         # +0x28 滚动条位置
	var sy := 0.0         # +0x2c
	var thumb_w := 13     # +0x30
	var track := 235      # +0x34
	var home := Vector2.ZERO   # +0x50 / +0x54 鼠标归位基点
	var row_h := 30            # +0x58
	var scrolled := false      # +0x60
	var by_mouse := false      # +0x64
	var dir := 0               # +4 箭头方向 0 上 1 下
	var blink := 0             # +6

	func thumb_off() -> int:
		return int(float(top) / float(total) * track) if total > 0 else 0

	func thumb_len() -> int:
		return int(float(vis) / float(total) * track) if total > 0 else 0

	func _up() -> void:
		Game.play_sound(0x12e)
		cur -= 1
		if cur < 0:
			cur = 0
			top = maxi(top - 1, 0)
		dir = 0

	func _down() -> void:
		Game.play_sound(0x12e)
		cur += 1
		if cur >= vis:
			cur = vis - 1
			top += 1
			if cur + top >= total:
				top -= 1
		elif cur >= total:
			cur = total - 1
		dir = 1

	## menu: MainMenuSwd4 (按键 / 鼠标)
	func update(menu: Object, wheel := 0) -> void:
		scrolled = false
		by_mouse = false
		if total <= 0:
			return
		var moved := false
		var lmb: bool = menu.rep(0x100)
		var x0 := sx + 5
		var x1 := sx + 20
		var off := thumb_off()
		var ln := thumb_len()
		if menu.rep(0x88) or wheel > 0 or (lmb and menu.in_rect(x0, sy + 5, x1, sy + 25)):
			by_mouse = lmb and not menu.rep(0x88)
			_up()
			moved = true
		if menu.rep(0x89) or wheel < 0 or (lmb and menu.in_rect(x0, sy + track + 40, x1, sy + track + 65)):
			by_mouse = lmb and not menu.rep(0x89)
			_down()
			moved = true
		if menu.rep(0x98):
			Game.play_sound(0x12e)
			cur = 0
			top = 0
			dir = 0
			moved = true
		if menu.rep(0x99):
			Game.play_sound(0x12e)
			if total < vis:
				cur = total - 1
			else:
				cur = vis - 1
				top = total - vis
			dir = 1
			moved = true
		var pg_up: bool = menu.rep(0x9a) or (lmb and menu.in_rect(x0, sy + 35, x1, sy + 35 + off))
		var pg_dn: bool = menu.rep(0x9b) or (lmb and menu.in_rect(x0, sy + 35 + off + ln, x1, sy + 35 + track))
		if pg_up:
			by_mouse = lmb and not menu.rep(0x9a)
			Game.play_sound(0x139)
			if cur != 0:
				cur = 0
			else:
				top = maxi(top - vis, 0)
			dir = 0
			moved = true
		if pg_dn:
			by_mouse = lmb and not menu.rep(0x9b)
			Game.play_sound(0x139)
			if total < vis:
				cur = total - 1
			elif cur != vis - 1:
				cur = vis - 1
			else:
				top += vis
				if top + vis > total:
					top = total - vis
			dir = 1
			moved = true
		if moved:
			scrolled = true
			menu.set("kb", true)
			if not by_mouse and menu.has_method("warp"):
				menu.warp(home + Vector2(0, row_h * cur))

	func draw(ci: CanvasItem) -> void:
		if total <= vis:
			return
		UiAct.draw(ci, act, q, 0, Vector2(sx, sy))
		ci.draw_rect(Rect2(sx + 5, sy + 35 + thumb_off(), thumb_w, thumb_len()), Color.WHITE)
		if scrolled or blink != 0:
			UiAct.draw(ci, 9069, dir, 0, Vector2(sx - 2, sy + 10) if dir == 0 else Vector2(sx - 2, sy + track + 30))
			blink += 1
			if blink >= 5:
				blink = 0
