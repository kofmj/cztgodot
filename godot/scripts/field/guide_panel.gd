class_name GuidePanel
extends CanvasLayer
## 创意工坊 tweaks.json guide: 大地图攻略面板 (原版没有; 字段见 mod_manager.gd 头部 guide 节)
## 布局 800×600: 左 200px 章节目录 (↑↓ 选 / 点击, 超长截断), 右侧正文按结构化 blocks 排版:
##   段落 p / 列表项 li (圆点缩进) / 小标题 h / 插图 img (按正文宽缩放 + 配图注) / 表格 tbl (首行表头)。
## 定位模式 (底栏按钮 / T / 手柄X 切换, 按 pos_key = mod id 存设置; 旧版按攻略哈希存, 读时回退一次):
##   自动联动 = 打开跳当前地点章 (guide.json maps); 手动标记 = 「标记此处」可用 (Space / A), 打开跳上次标记。
## 阅读位置 (结构锚): 实际滚动/换段后关闭或停 0.5s 才保存 (瞄一眼就关不冲位) {段+正文块序号+块内偏移}
##   (guide_pos_<mod id>), 重开按「该块顶部+偏移」落位 —— 内容更新重排后仍回到所读内容, 不是旧像素。
##   打开落点 = 定段 (地点锚定 > 阅读位置段 > 标记段) → 定滚动 (同章续读: 落到的段=位置段则恢复滚动,
##   锚定同段也续; 异章从头)。设置键按 pos_key (mod id) 存 (攻略更新哈希变而位置可续读); 旧哈希键回退读。
## 插图: 悬停高亮, 点击弹出全屏放大 (再点任意处 / Esc / 攻略键收起, 不影响面板)。
##   看图焦点 (手柄友好): ←/→ (手柄十字键) 在当前可见图片间移动焦点, A/Space 放大焦点图, B/Esc 收起。
## 手柄: 攻略键开合 (pad.gd: Guide 键或 LT+R3 → KEY_F20), 十字键上/下换段 · 左/右选图, A(Space) 看图/标记,
##   B(Esc) 关闭, LB/RB(F14/F15) 翻页, Y(F13) 跳标记段, X(F16) 切模式, 右摇杆上下 = 正文连续滚动 (Pad.axis)。
##   Esc / 再按攻略键 / 点右上关闭。
## 打开时 field 置 busy (玩家停走、地图事件暂停), 同主菜单的处理。

signal closed

var map_id := 0           # field 在 add_child 前写入; 自动联动模式按它定位当前地点章

const X0 := 40.0          # 面板左上
const Y0 := 30.0
const W := 720.0
const H := 540.0
const TOC_W := 200.0      # 左目录宽
const PAD := 14.0
const TOPBAR := 56.0      # 标题栏高 (标题 + 作者 + 关闭)
const BOTBAR := 44.0      # 底栏高 (按钮 + 帮助), 不透明覆盖正文溢出
const LINE := 24.0        # 目录行高
const LI_IND := 16.0      # 列表项缩进
const BODY_SIZE := 16
const H_SIZE := 18        # 小标题
const TITLE_SIZE := 20
const IMG_MAX_H := 320.0  # 插图最高 (超了缩小)
const RS_DEAD := 0.25     # 右摇杆滚动死区 (比走路 STICK 紧: 慢滚微调要用到小幅偏移; 只影响本面板)
const RS_SPEED := 700.0   # 右摇杆满推滚动速度 (px/s, 偏移线性缩放)
const POS_SAVE_AFTER := 0.5   # 滚动停止这么久后保存阅读位置 (崩溃/被杀也保住; 关闭时另存一次)
const BG := Color(0.06, 0.05, 0.04, 0.94)
const FRAME := Color(0.55, 0.45, 0.28)
const TITLE_COL := Color(0.95, 0.87, 0.66)
const BODY_COL := Color(0.92, 0.9, 0.86)
const DIM_COL := Color(0.6, 0.58, 0.54)
const SEL_COL := Color(1, 1, 1, 0.14)
const MARK_COL := Color(1, 0.75, 0.2)
const HRULE := Color(0.55, 0.45, 0.28, 0.5)

var _g: Dictionary = {}
var _segs: Array = []
var _cur := 0             # 当前段序号
var _top := 0             # 目录滚动
var _scroll := 0.0        # 正文滚动 (px)
var _items: Array = []    # 当前段排版结果 [{k, y, ...}]
var _total_h := 0.0       # 排版总高
var _line_h := 22.0
var _marked := ""         # 本攻略的标记段 id (设置里读回)
var _auto := true         # true = 自动联动 (按当前地图定位); false = 手动标记
var _view_tex: ImageTexture   # 放大查看中的插图 (null = 无)
var _img_hits: Array = []     # 每次绘制重建: [{"r": 屏幕 Rect2, "tex": ImageTexture}]
var _hover: ImageTexture      # 悬停中的插图 (高亮 + 提示; null = 无)
var _focus_tex: ImageTexture  # 键盘/手柄看图焦点 (十字键←→选图, A 放大; 与 hover 同样高亮)
var _focus_i := -1            # 焦点在当前段图片列表 (_img_list) 中的下标
var _c: Control           # 绘制宿主
var _open := true
var _dirty := false       # 阅读位置有未保存变化 (滚动后起, 保存后清)
var _still := 0.0         # 距上次滚动变化的静止秒数 (够 POS_SAVE_AFTER 则保存)


func _ready() -> void:
	layer = 13   # 主菜单 (12) 之上
	_g = Mods.tweaks.get("guide", {})
	_segs = _g.get("segments", [])
	_marked = str(_get_cfg("mark", ""))
	var has_maps: bool = not _g.get("maps", {}).is_empty()
	var saved := str(_get_cfg("mode", ""))
	_auto = saved == "auto" if saved in ["auto", "manual"] else has_maps
	_cur = maxi(_seg_index(_marked), 0)
	# 打开落点 = 定段 → 定滚动 (两段独立, 不再由入口短路):
	#   定段优先级: 地点锚定 (自动模式且地图命中) > 上次阅读位置段 > 手动标记段 > 第 0 段
	#   定滚动: 最终落到的段 == 阅读位置所在段 → 恢复结构锚滚动 (同章续读, 锚定同段也续);
	#           不同段 → 章顶 (异章从头)。入口类型不干预滚动。
	var pos: Variant = _get_cfg("pos", {})
	var pos_seg := str(pos.get("seg", "")) if pos is Dictionary else ""
	var anchor := _auto and _locate_map()
	if not anchor and pos_seg != "" and _seg_index(pos_seg) >= 0:
		_cur = _seg_index(pos_seg)   # 无地点锚定时落阅读位置段
	_sync_toc()   # 排版后 _scroll 归零, 再按同章判定恢复
	if pos_seg != "" and pos_seg == str(_segs[_cur].get("id", "")):
		if pos.has("block"):
			# 结构锚: 该块顶部 + 块内偏移 (重排后仍落到所读内容; 越界由 clamp 兜底)
			if not _items.is_empty():
				var bi := clampi(int(pos.get("block", 0)), 0, _items.size() - 1)
				_scroll = clampf(float(_items[bi].y) + float(pos.get("offset", 0.0)),
					0.0, maxf(_total_h - _view_h(), 0.0))
		elif pos.has("scroll"):
			_scroll = clampf(float(pos.get("scroll", 0.0)), 0.0, maxf(_total_h - _view_h(), 0.0))  # 旧格式: 裸像素
	_c = Control.new()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_c)
	_c.draw.connect(_draw_all)
	set_process_input(true)


## 面板设置 (pos/mark/mode) 存取: 按 pos_key (mod id) 存 —— 同 mod 更新攻略内容后位置仍可按结构锚续读,
## 换不同攻略 mod 不串位。旧版按攻略文件哈希存过 → pos_key 键未写过时读旧哈希键 (各自首次保存起不再回退)。
func _cfg_key(kind: String, pk: String) -> String:
	return "guide_%s_%s" % [kind, pk]


func _get_cfg(kind: String, default: Variant) -> Variant:
	var pk := str(_g.get("pos_key", ""))
	if pk != "" and Game.has_setting("mods", _cfg_key(kind, pk)):
		return Game.get_setting("mods", _cfg_key(kind, pk), default)
	return Game.get_setting("mods", _cfg_key(kind, str(_g.get("hash", ""))), default)


func _set_cfg(kind: String, value: Variant) -> void:
	Game.set_setting("mods", _cfg_key(kind, str(_g.get("pos_key", _g.get("hash", "")))), value)


func close() -> void:
	if not _open:
		return
	_open = false
	# 只有本次真滚过/换过段才保存 (瞄一眼就关 = 不冲掉已有阅读位置); 与去抖保存共用 _dirty 条件
	if _dirty:
		_save_pos()
	emit_signal("closed")
	queue_free()


## 阅读位置 = 结构锚 {段id, 正文块序号, 块内偏移}: 记下此刻视口顶部压在哪一块、进入该块几像素。
## 存块序号而非总像素: 攻略中间章节增删后本块序号不变 (其前内容不变), 重开仍落所读内容; 越界读回时 clamp。
func _save_pos() -> void:
	if _segs.is_empty():
		return
	var bi := 0
	for k in _items.size():
		if float(_items[k].y) > _scroll:
			break
		bi = k
	var off := 0.0
	if not _items.is_empty():
		off = _scroll - float(_items[bi].y)
	_set_cfg("pos", {"seg": str(_segs[_cur].get("id", "")), "block": bi, "offset": off})
	_dirty = false
	_still = 0.0


## 右摇杆上下 = 正文连续滚动 (下推往下读, 死区 RS_DEAD 内不动, 偏移线性缩放速度, 顶/底钳止)。
## 放大层打开时不滚 (与滚轮同规则); 滚动变化起算去抖保存, 停 RS 后落盘。
func _process(delta: float) -> void:
	if not _open:
		return
	if _view_tex == null:
		var ry := Pad.axis(JOY_AXIS_RIGHT_Y)
		if absf(ry) > RS_DEAD:
			var v := (absf(ry) - RS_DEAD) / (1.0 - RS_DEAD) * signf(ry)
			var before := _scroll
			_scroll = clampf(_scroll + v * RS_SPEED * delta, 0.0, maxf(_total_h - _view_h(), 0.0))
			if _scroll != before:
				_dirty = true
				_still = 0.0
				_c.queue_redraw()
	if _dirty:
		_still += delta
		if _still >= POS_SAVE_AFTER:
			_save_pos()


func _seg_index(id: String) -> int:
	return _segs.find_custom(func(s): return s.id == id)


## 自动联动: 当前地图在 maps 表里 → 跳到对应章; 命中返回 true
func _locate_map() -> bool:
	var mp: Dictionary = _g.get("maps", {})
	if map_id == 0 or not mp.has(str(map_id)):
		return false
	var mi := _seg_index(str(mp[str(map_id)]))
	if mi < 0:
		return false
	_cur = mi
	_sync_toc()
	return true


func _sync_toc() -> void:
	_relayout()
	_top = clampi(_cur - 6, 0, maxi(_segs.size() - _toc_rows(), 0))


func _map_seg_id() -> String:
	return str(_g.get("maps", {}).get(str(map_id), ""))


func _toc_rows() -> int:
	return int((H - TOPBAR - 34 - 56) / LINE)


# ---------------- 正文排版 (blocks → 带坐标的绘制项) ----------------

func _relayout() -> void:
	_items = []
	_total_h = 0.0
	_scroll = 0.0
	_focus_tex = null   # 换段 = 看图焦点失效
	_focus_i = -1
	if _segs.is_empty():
		return
	_line_h = int(Game.font_body.get_string_size("文", HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE).y) + 6
	var maxw := W - TOC_W - 2 * PAD
	var y := 0.0
	for blk in _segs[_cur].get("blocks", []):
		var kind := str(blk[0])
		match kind:
			"h":
				var hl := _wrap(str(blk[1]), Game.font_title, H_SIZE, maxw)
				y += 8.0
				_items.append({"k": "h", "lines": hl, "y": y, "lh": _line_h + 4.0})
				y += hl.size() * (_line_h + 4.0) + 6.0
			"p":
				var pl := _wrap(str(blk[1]), Game.font_body, BODY_SIZE, maxw)
				_items.append({"k": "p", "lines": pl, "y": y, "lh": float(_line_h)})
				y += pl.size() * _line_h + 8.0
			"li":
				var ll := _wrap(str(blk[1]), Game.font_body, BODY_SIZE, maxw - LI_IND)
				_items.append({"k": "li", "lines": ll, "y": y, "lh": float(_line_h)})
				y += ll.size() * _line_h + 3.0
			"img":
				y = _layout_img(blk, y, maxw)
			"tbl":
				y = _layout_tbl(blk, y, maxw)
			_:
				pass
	_total_h = y


## 图片块: 字节 → 纹理 (缓存回 blk), 按正文宽缩放、限高; 配图注排在图下; 失败退化为文字
func _layout_img(blk: Array, y: float, maxw: float) -> float:
	var cap := str(blk[2]) if blk.size() > 2 else ""
	var tex: Variant = blk[4] if blk.size() > 4 else null
	if tex == null:
		tex = _load_tex(blk[1], blk[3])
		if blk.size() > 4:
			blk[4] = tex
	if tex == null:
		var fl := _wrap("[图片缺失] " + cap, Game.font_body, BODY_SIZE, maxw)
		_items.append({"k": "p", "lines": fl, "y": y, "lh": float(_line_h)})
		return y + fl.size() * _line_h + 8.0
	var w := minf(float(tex.get_width()), maxw)
	var h := float(tex.get_height()) * (w / float(tex.get_width()))
	if h > IMG_MAX_H:
		w *= IMG_MAX_H / h
		h = IMG_MAX_H
	y += 6.0
	_items.append({"k": "img", "tex": tex, "w": w, "h": h, "y": y})
	y += h + 4.0
	if cap != "":
		var cl := _wrap(cap, Game.font_body, 13, maxw)
		_items.append({"k": "cap", "lines": cl, "y": y, "lh": 18.0})
		y += cl.size() * 18.0
	return y + 10.0


## 表格: 等宽列, 首行表头金色; 单元格不折行 (素材表窄, 超宽截断)
func _layout_tbl(blk: Array, y: float, maxw: float) -> float:
	var rows: Array = blk[1]
	var ncols := 1
	for r in rows:
		ncols = maxi(ncols, (r as Array).size())
	y += 6.0
	_items.append({"k": "tbl", "rows": rows, "cw": maxw / float(ncols), "y": y, "lh": float(_line_h) + 2.0})
	return y + rows.size() * (_line_h + 2.0) + 12.0


func _load_tex(path: String, b: Variant) -> ImageTexture:
	if not b is PackedByteArray:
		return null
	var img := Image.new()
	var ext := path.get_extension().to_lower()
	var ok := false
	match ext:
		"png":
			ok = img.load_png_from_buffer(b) == OK
		"jpg", "jpeg":
			ok = img.load_jpg_from_buffer(b) == OK
		"webp":
			ok = img.load_webp_from_buffer(b) == OK
		_:
			ok = img.load_png_from_buffer(b) == OK or img.load_jpg_from_buffer(b) == OK
	if not ok:
		return null
	return ImageTexture.create_from_image(img)


## 按字体实测宽逐字折行 (%N = 强制换行, 兼容旧版纯文本)
func _wrap(s: String, f: Font, size: int, maxw: float) -> PackedStringArray:
	var out := PackedStringArray()
	for part in s.split("%N"):
		var cur := ""
		for ch in part:
			var t := cur + ch
			if f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > maxw and cur != "":
				out.append(cur)
				cur = ch
			else:
				cur = t
		out.append(cur)
	return out


## 超长文本截断加 … (目录条目 / 段头 / 标题用)
func _clip(s: String, f: Font, size: int, maxw: float) -> String:
	if f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= maxw:
		return s
	var t := s
	while t.length() > 1 and f.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > maxw:
		t = t.substr(0, t.length() - 2)
	return t + "…"


# ---------------- 输入 ----------------

func _input(e: InputEvent) -> void:
	if not _open:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			if _view_tex != null:   # 放大查看中: 先收图
				_view_tex = null
				_c.queue_redraw()
			else:
				close()
			get_viewport().set_input_as_handled()
			return
		if Mods.guide_key(e):   # 再按攻略键 = 关 (放大中则先收图)
			if _view_tex != null:
				_view_tex = null
				_c.queue_redraw()
			else:
				close()
			get_viewport().set_input_as_handled()
			return
		match e.keycode:
			KEY_UP:
				_goto(_cur - 1)
			KEY_DOWN:
				_goto(_cur + 1)
			KEY_LEFT:                # 看图焦点: 上一张图 (自动滚进视口)
				_focus_img(-1)
			KEY_RIGHT:               # 看图焦点: 下一张图
				_focus_img(1)
			KEY_PAGEUP, Pad.LB:      # 手柄 LB 同 PgUp
				_scroll_body(-_view_h())
			KEY_PAGEDOWN, Pad.RB:    # 手柄 RB 同 PgDn
				_scroll_body(_view_h())
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if _view_tex != null:
					_view_tex = null   # A/B 同 Esc: 放大中 = 收图
					_c.queue_redraw()
				elif _focus_tex != null:
					_view_tex = _focus_tex   # A = 放大焦点图
					_c.queue_redraw()
				else:
					_toggle_mark()
			KEY_T:                   # 切 手动标记 / 自动联动
				_set_mode(not _auto)
			Pad.Y:                   # 手柄 Y = 跳到标记段 (手动模式、有标记才动)
				if not _auto:
					_jump_mark()
			Pad.X:                   # 手柄 X = 切模式
				_set_mode(not _auto)
			_:
				return
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed:
		var p := Game.ui_point(e.position)
		var inside := Rect2(X0, Y0, W, H).has_point(p)
		if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if _view_tex != null or not inside:
				if _view_tex != null:
					get_viewport().set_input_as_handled()   # 放大时滚轮不动正文
				return   # 面板外滚轮 = 不拦截
			# 滚轮按光标所在列分流: 左目录列翻目录, 其余翻正文
			if p.x < X0 + TOC_W and p.y > Y0 + TOPBAR and p.y < Y0 + H - BOTBAR:
				_scroll_toc(1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			else:
				_scroll_body(-120.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 120.0)
			get_viewport().set_input_as_handled()
			return
		if _view_tex != null:
			_view_tex = null   # 放大查看中: 点任意处收图
			_c.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if not inside:
			return   # 面板外: 当没按 (背景不吃点击, 防误关)
		# 插图命中 = 弹出放大 (优先于其它按钮; 图不会与按钮重叠)
		var hit := _img_at(p)
		if hit != null:
			_view_tex = hit
			_c.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if Rect2(X0 + W - 34, Y0 + 6, 28, 28).has_point(p):   # 右上角 ×
			close()
		elif Rect2(X0 + TOC_W + PAD, Y0 + H - BOTBAR + 7, 92, 26).has_point(p):   # [标记此处]
			_toggle_mark()
		elif Rect2(X0 + TOC_W + PAD + 100, Y0 + H - BOTBAR + 7, 96, 26).has_point(p):   # [模式切换]
			_set_mode(not _auto)
		elif p.x < X0 + TOC_W and p.y > Y0 + TOPBAR and p.y < Y0 + H - BOTBAR:   # 目录行
			var k := _top + int((p.y - (Y0 + TOPBAR)) / LINE)
			if k < _segs.size():
				_goto(k)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion and _view_tex == null:
		# 悬停插图 = 高亮 + "点击放大" 提示 (仅命中变化时重绘)
		var mp := Game.ui_point(e.position)
		var mh := _img_at(mp)
		if mh != _hover:
			_hover = mh
			_c.queue_redraw()


## 命中测试: 屏幕点 p → 插图纹理 (无 = null)。_img_hits 每次 _draw_body 重建
func _img_at(p: Vector2) -> ImageTexture:
	for h in _img_hits:
		if (h.r as Rect2).has_point(p):
			return h.tex
	return null


func _view_h() -> float:
	return H - TOPBAR - BOTBAR - 30   # 段头占一行 + 底 margin


func _goto(k: int) -> void:
	_cur = clampi(k, 0, _segs.size() - 1)
	_relayout()
	_touch_scroll()   # 换段 = 阅读位置变为新段顶部, 同样去抖保存
	if _cur < _top:
		_top = _cur
	elif _cur >= _top + _toc_rows():
		_top = _cur - _toc_rows() + 1
	_c.queue_redraw()


## 标记 = 把「当前段」记为本攻略的阅读位置 (仅手动模式; 存设置, 按攻略文件哈希分键); 再按一次取消。
## 标记后视图即定位在该段顶部 = "跳转到对应内容"
func _toggle_mark() -> void:
	if _auto:
		return   # 自动联动模式下标记关闭 (避免和地图定位互相覆盖)
	var id := str(_segs[_cur].get("id", ""))
	_marked = "" if _marked == id else id
	_set_cfg("mark", _marked)
	_c.queue_redraw()


## 手柄 Y (手动模式): 跳到标记段 (没标记时不动)
func _jump_mark() -> void:
	if _marked == "":
		return
	var at := _seg_index(_marked)
	if at >= 0:
		_goto(at)


## 切换定位模式并记住 (见 _set_cfg 键说明): 自动 → 立即按当前地图联动; 手动 → 立即跳上次标记
func _set_mode(auto: bool) -> void:
	_auto = auto
	_set_cfg("mode", "auto" if auto else "manual")
	if auto:
		_locate_map()
	elif _marked != "":
		var at := _seg_index(_marked)
		if at >= 0:
			_goto(at)
	_c.queue_redraw()


## 目录滚轮滚动 (每次一行)
func _scroll_toc(d: int) -> void:
	_top = clampi(_top + d, 0, maxi(_segs.size() - _toc_rows(), 0))
	_c.queue_redraw()


## 看图焦点 (手柄/键盘): 在当前段图片间移动 (d=±1), 自动滚动把图完整带进视口; A/Space 放大
func _focus_img(d: int) -> void:
	var imgs: Array = []
	for k in _items.size():
		if _items[k].k == "img":
			imgs.append(k)
	if imgs.is_empty():
		return
	var at := 0
	if _focus_i >= 0:
		var pos := imgs.find(_focus_i)
		at = clampi(pos + d, 0, imgs.size() - 1)
	_focus_i = imgs[at]
	var it: Dictionary = _items[_focus_i]
	var ih := float(it.h)
	var top_y := Y0 + TOPBAR + 28.0   # 与 _draw_body 视口一致 (段头下方)
	var bot_y := Y0 + H - BOTBAR - 4.0
	var want := float(it.y)
	var maxs := maxf(_total_h - (bot_y - top_y), 0.0)
	if float(it.y) - _scroll < 0.0:
		_scroll = want   # 图顶贴视口顶
	elif float(it.y) + ih - _scroll > bot_y - top_y:
		_scroll = clampf(want + ih - (bot_y - top_y), 0.0, maxs)
	_touch_scroll()
	_focus_tex = it.get("tex", null)
	_c.queue_redraw()


func _scroll_body(dy: float) -> void:
	_scroll = clampf(_scroll + dy, 0.0, maxf(_total_h - _view_h(), 0.0))
	_touch_scroll()
	_c.queue_redraw()


## 滚动位置有变化 → 起去抖计时 (摇杆在 _process 里自己记, 其余入口走这里)
func _touch_scroll() -> void:
	_dirty = true
	_still = 0.0


# ---------------- 绘制 ----------------

func _draw_all() -> void:
	var ci := _c
	_img_hits = []   # 本帧重建
	ci.draw_rect(Rect2(0, 0, 800, 600), Color(0, 0, 0, 0.45))
	ci.draw_rect(Rect2(X0, Y0, W, H), BG)
	ci.draw_rect(Rect2(X0, Y0, W, 2), FRAME)
	ci.draw_rect(Rect2(X0, Y0 + H - 2, W, 2), FRAME)
	ci.draw_rect(Rect2(X0, Y0, 2, H), FRAME)
	ci.draw_rect(Rect2(X0 + W - 2, Y0, 2, H), FRAME)
	ci.draw_rect(Rect2(X0 + TOC_W, Y0 + 2, 1, H - 4), Color(FRAME, 0.5))
	_draw_topbar(ci)
	_draw_toc(ci)
	_draw_body(ci)
	# 底栏不透明带: 盖住正文/图片的纵向溢出, 保证按钮区干净
	ci.draw_rect(Rect2(X0 + TOC_W + 2, Y0 + H - BOTBAR, W - TOC_W - 4, BOTBAR - 2), BG)
	ci.draw_rect(Rect2(X0 + TOC_W + 2, Y0 + H - BOTBAR, W - TOC_W - 4, 1), Color(FRAME, 0.4))
	_draw_botbar(ci)
	if _view_tex != null:
		_draw_zoom(ci)


## 插图放大层: 全屏压暗 + 原图比例放大到 760×510 框内居中; 点任意处/Esc 收起
func _draw_zoom(ci: Control) -> void:
	var t := _view_tex
	var tw := float(t.get_width())
	var th := float(t.get_height())
	var s := minf(760.0 / tw, 510.0 / th)
	if s > 1.0:
		s = 1.0   # 小图不放大到糊
	var w := tw * s
	var h := th * s
	var at := Vector2((800 - w) / 2.0, (600 - h) / 2.0 - 8.0)
	ci.draw_rect(Rect2(0, 0, 800, 600), Color(0, 0, 0, 0.72))
	var r := Rect2(at, Vector2(w, h))
	ci.draw_texture_rect(t, r, false)
	ci.draw_rect(r, FRAME, false, 2.0)
	var tip := "点击任意处 或 Esc 关闭"
	var tw2: float = Game.font_body.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	ci.draw_rect(Rect2(400 - tw2 / 2.0 - 10, at.y + h + 8, tw2 + 20, 22), Color(0.1, 0.09, 0.07, 0.9))
	_text(Game.font_body, tip, Vector2(400 - tw2 / 2.0, at.y + h + 23), 13, TITLE_COL)


func _draw_topbar(ci: Control) -> void:
	# 标题超长按剩余宽截断 (右侧固定留给 作者信息 + 模式徽章 + 关闭)
	var tf := Game.font_title
	var by := str(_g.get("author", ""))
	var author_s := "作者: %s · %d 章" % [by, _segs.size()] if by != "" else "%d 章" % _segs.size()
	var aw := tf.get_string_size(author_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	_text(tf, _clip(str(_g.get("title", "攻略")), tf, TITLE_SIZE, W - aw - 60),
		Vector2(X0 + PAD, Y0 + 30), TITLE_SIZE, TITLE_COL)
	_text(Game.font_body, author_s, Vector2(X0 + W - 28 - aw, Y0 + 28), 13, DIM_COL)
	_text(Game.font_body, "×", Vector2(X0 + W - 28, Y0 + 28), 20, DIM_COL)


func _draw_toc(ci: Control) -> void:
	var rows := _toc_rows()
	for k in rows:
		var i := _top + k
		if i >= _segs.size():
			break
		var s: Dictionary = _segs[i]
		var y := Y0 + TOPBAR + 4 + k * LINE
		if i == _cur:
			ci.draw_rect(Rect2(X0 + 4, y - LINE + 5, TOC_W - 8, LINE), SEL_COL)
		if str(s.get("id", "")) == _marked:
			_text(Game.font_body, "●", Vector2(X0 + 8, y), 12, MARK_COL)
		# 条目宽度锁定 TOC_W (圆点位 + 左右边距), 超长截断 —— 不再溢出到正文列
		_text(Game.font_body, _clip(str(s.get("section", s.get("id", ""))), Game.font_body, 14, TOC_W - 40),
			Vector2(X0 + 22, y), 14, BODY_COL if i == _cur else DIM_COL)
	if _top > 0:
		_text(Game.font_body, "▲", Vector2(X0 + TOC_W / 2.0 - 6, Y0 + TOPBAR - 6), 12, DIM_COL)
	if _top + rows < _segs.size():
		_text(Game.font_body, "▼", Vector2(X0 + TOC_W / 2.0 - 6, Y0 + H - BOTBAR - 6), 12, DIM_COL)


func _draw_body(ci: Control) -> void:
	if _segs.is_empty():
		return
	var seg: Dictionary = _segs[_cur]
	var bx := X0 + TOC_W + PAD
	var vy := Y0 + TOPBAR + 8.0
	# 段头: [n/30] 章名 (+当前地点徽章 / 模式徽章), 超宽截断
	var sid := str(seg.get("id", ""))
	var tag := ""
	if _auto and sid != "" and sid == _map_seg_id():
		tag = "　· 当前地点"
	var head := "[%d/%d] %s%s" % [_cur + 1, _segs.size(), str(seg.get("section", "")), tag]
	_text(Game.font_body, _clip(head, Game.font_body, 15, W - TOC_W - 2 * PAD - 10),
		Vector2(bx, vy), 15, TITLE_COL if tag == "" else MARK_COL)
	var top_y := vy + 20.0
	var bot_y := Y0 + H - BOTBAR - 4.0
	# 可见项才画 (项都带绝对 y, 滚动 = 整体偏移); 逐行/逐图手动裁剪:
	# 半截项不越出正文视口 —— 上行不压标题栏, 下行不溢底栏 (图片按源区裁剪)
	for it in _items:
		var y0 := top_y + float(it.y) - _scroll
		if y0 + float(it.get("lh", _line_h)) < top_y:
			continue
		if y0 > bot_y:
			break
		match str(it.k):
			"h":
				var yy := y0
				if yy >= top_y - 12.0:
					ci.draw_rect(Rect2(bx, maxf(y0, top_y) - 10, W - TOC_W - 2 * PAD, 1), HRULE)
				for ln in it.lines:
					if yy > bot_y:
						break
					if yy > top_y + 6.0:
						_text(Game.font_title, ln, Vector2(bx, yy), H_SIZE, TITLE_COL)
					yy += float(it.lh)
			"p":
				var yy := y0
				for ln in it.lines:
					if yy > bot_y:
						break
					if yy > top_y + 6.0:
						ci.draw_string(Game.font_body, Vector2(bx, yy), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE, BODY_COL)
					yy += float(it.lh)
			"li":
				var yy := y0
				if yy <= bot_y and yy > top_y + 6.0:
					_text(Game.font_body, "·", Vector2(bx + 4, yy), BODY_SIZE, FRAME)
				for ln in it.lines:
					if yy > bot_y:
						break
					if yy > top_y + 6.0:
						ci.draw_string(Game.font_body, Vector2(bx + LI_IND, yy), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE, BODY_COL)
					yy += float(it.lh)
			"cap":
				var yy := y0
				for ln in it.lines:
					if yy > bot_y:
						break
					if yy > top_y + 6.0:
						_text(Game.font_body, ln, Vector2(bx, yy), 13, DIM_COL)
					yy += float(it.lh)
			"img":
				var itex: ImageTexture = it.tex
				var iw := float(it.w)
				var ih := float(it.h)
				var ix := bx + (W - TOC_W - 2 * PAD - iw) / 2.0
				# 上下缘都按可见比例裁源区: 半截图只在正文视口内露出, 不压标题也不溢底栏
				var vy0 := maxf(y0, top_y)
				var vy1 := minf(y0 + ih, bot_y + 4.0)
				var vis := vy1 - vy0
				if vis > 1.0:
					var tw := float(itex.get_width())
					var th := float(itex.get_height())
					ci.draw_texture_rect_region(itex,
						Rect2(ix, vy0, iw, vis),
						Rect2(0.0, (vy0 - y0) / ih * th, tw, vis / ih * th))
					ci.draw_rect(Rect2(ix, vy0, iw, vis), Color(FRAME, 0.7), false, 1.0)
					# 命中区 = 可见部分 (点图 = 放大); 悬停/看图焦点高亮 + 角标提示
					_img_hits.append({"r": Rect2(ix, vy0, iw, vis), "tex": itex})
					if itex == _hover or itex == _focus_tex:
						ci.draw_rect(Rect2(ix, vy0, iw, vis), MARK_COL, false, 2.0)
						_text(Game.font_body, "点击放大" if itex == _hover else "A 放大",
							Vector2(ix + iw - 64, vy0 + 16), 12, MARK_COL)
			"tbl":
				var yy := y0
				var cw: float = it.cw
				for ri in it.rows.size():
					if yy > bot_y:
						break
					if yy > top_y + 6.0:
						var r: Array = it.rows[ri]
						if ri == 0:
							ci.draw_rect(Rect2(bx, yy - 14, cw * r.size(), 1), HRULE)
						for c in r.size():
							_text(Game.font_body, _clip(str(r[c]), Game.font_body, BODY_SIZE, cw - 8),
								Vector2(bx + c * cw + 4, yy), BODY_SIZE, TITLE_COL if ri == 0 else BODY_COL)
					yy += float(it.lh)
	var maxs := maxf(_total_h - _view_h(), 0.0)
	if maxs > 0:   # 右侧滚动条
		var bh: float = maxf(_view_h() * _view_h() / maxf(_total_h, 1.0), 24.0)
		var tt := _scroll / maxs
		ci.draw_rect(Rect2(X0 + W - 8, top_y + tt * (_view_h() - bh), 3, bh), Color(0.7, 0.6, 0.4, 0.7))


func _draw_botbar(ci: Control) -> void:
	var bx := X0 + TOC_W + PAD
	var by := Y0 + H - BOTBAR + 7
	var hot := false
	if not _auto and not _segs.is_empty():
		hot = _marked == str(_segs[_cur].get("id", ""))
	# [标记此处] —— 仅手动模式可用 (自动模式下置灰)
	ci.draw_rect(Rect2(bx, by, 92, 26), Color(FRAME, 0.7 if hot else (0.35 if not _auto else 0.12)))
	_text(Game.font_body, "取消标记" if hot else "标记此处", Vector2(bx + 10, by + 18), 14,
		TITLE_COL if not _auto else DIM_COL)
	# [定位模式]
	ci.draw_rect(Rect2(bx + 100, by, 96, 26), Color(0.35, 0.5, 0.68, 0.5))
	_text(Game.font_body, "自动联动" if _auto else "手动标记", Vector2(bx + 110, by + 18), 14,
		Color(0.85, 0.92, 1))
	# 帮助两行 (按 手柄/键鼠 + 模式 区分, 超长 _clip 截断)
	var pad_on := not Input.get_connected_joypads().is_empty()
	var help := ""
	var note := ""
	if pad_on:
		help = "A 看图/标记 · X 切模式 · B 关闭" if not _auto else "A 看图 · X 切模式 · B 关闭"
		note = "右摇杆滚正文 · ↑↓换段 ←→选图 LB/RB 翻页 · Y 跳标记" if not _auto \
			else "右摇杆滚正文 · ↑↓换段 ←→选图 LB/RB 翻页 · 按地图定位"
	else:
		help = "Space 标记 · T 切模式 · Esc 关闭" if not _auto else "T 切模式 · Esc 关闭"
		note = "滚轮翻页 · ↑↓换段 · ←→/点击看图 · 关后记位" if not _auto else "滚轮翻页 · ↑↓换段 · ←→/点击看图 · 关后记位"
	var help_maxw := W - TOC_W - PAD - 208 - 12
	# 两行都上提 2px: 底栏下沿 = 面板边框, 原来第二行基线贴着边框, 字底被边框线切掉
	_text(Game.font_body, _clip(help, Game.font_body, 12, help_maxw), Vector2(bx + 208, by + 16), 12, DIM_COL)
	_text(Game.font_body, _clip(note, Game.font_body, 12, help_maxw),
		Vector2(bx + 208, by + 31), 12, Color(DIM_COL, 0.75))


func _text(f: Font, s: String, at: Vector2, size: int, col: Color) -> void:
	_c.draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
