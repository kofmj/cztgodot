class_name MainMenu
extends CanvasLayer
## 主菜单 (原版 [0xa83ce0]==1: 地图上按 Enter / 小键盘 Enter 打开 0x47c918 → 0x47e45a, 音效 510; 绘制 0x47f1c6)
##   背景 0065 主介面底图 18 帧轮播; 顶栏 0068 第 0 帧 (0,5), 底栏第 1 帧 (0,560)
##   右侧 10 块木板 0068 第 3–12 帧 (619, 48+50k), 从 y=−120 落下
##   7 个指令 (从 x=810 滑入, 表 0x4e60cc/0x4e60e8): 物品 (641,170) 装备 (710,180) 奇术 (674,260) 机关 (623,322)
##     天书 (692,356) 记载 (621,426) 系统 (708,447); 平常 0252 第 k 帧, 悬停 0089 第 2k/2k+1 帧交替; 机关要旗标 7, 天书要旗标 9
##   关闭 0171 (740,4)
##   状态页 0x47f46d: 第 k 个入队角色 (旗标 1/2/3 顺序) 的面板在 (415/215/15, 55), 从下方滑入; 面板 0068 第 13+角色 帧 196×486;
##     名字 (+30,+310) 16px; 等级「%2d 级」(+30,+332); 生命 / 灵力 / 体力: 图标 0266 (+32,+387/408/430),
##     条 0068 第 17(车芸)/18、19、20 帧 (+50,+385/407/429) 长 80×值/上限, 文字「%d/%-4d」12px (+35,+377/399/421);
##     下一级经验值 (+30,+448), 数值 (+122,+448)
##   资源 0x47fa35: 图标 0068 第 25–29 帧 (633, 50+25k), 数值「%-6d」(660, 50+25k): 金钱 金属 木材 煤炭 木甲技术
##   物品页 0x487676 / 0x48860e: 清单 0081 第 0 帧 (240,73), 「名称」「数量」, 行高 32, 选中行 280×32 白 alpha 0x32; 说明栏 0081 第 1 帧 (62,478)
##   装备页 0x4801e6 / 0x480820: 立绘 0082 第 0–2 帧 (62,70), 装备栏 0082 第 3 帧 (360,70), 可换装备 0082 第 4 帧 (355,272), 底栏 (62,478)
## 子画面内部的文字坐标只逆向了主要部分, 其余按素材格子摆放

signal closed

const BG := "ui/all_sys/0065_000_主介面底图/%03d.png"
const EL := "ui/all_sys/0068_000_主介面底图元件/%03d.png"
const CMD_N := "ui/all_sys/0252_000_主命令小图平常/%03d.png"
const CMD_H := "ui/all_sys/0089_000_主命令小图形/%03d.png"
const CLOSE := "ui/all_sys/0171_000_离开叉叉/%03d.png"
const ICON3 := "ui/all_sys/0266_000_命灵体/%03d.png"
const ICON3_PC := Vector2(12, 15)   # ACT 9004 各帧的 PC 绘制偏移 (draw_act 0x46ab27 画在 (x,y) − PC)
const ITEM_UI := "ui/all_sys/0081_000_主介面物品/%03d.png"
const EQUIP_UI := "ui/all_sys/0082_000_主介面装备/%03d.png"
const CAT := "ui/all_sys/0106_000_物品分类icon/%03d.png"
const CAT_SEL := "ui/all_sys/0107_000_物品分类icon选/%03d.png"
const SAVE_UI := "ui/all_sys/0087_000_主介面存档/%03d.png"
const CMD_POS := [Vector2(641, 170), Vector2(710, 180), Vector2(674, 260), Vector2(623, 322), Vector2(692, 356),
	Vector2(621, 426), Vector2(708, 447)]
const CMD_NAMES := ["物品", "装备", "奇术", "机关", "天书", "记载", "系统"]
const PANEL_POS := [Vector2(415, 55), Vector2(215, 55), Vector2(15, 55)]
const PANEL_FROM := [Vector2(-200, 600), Vector2(800, 600), Vector2(15, 600)]
const TEXT_COL := Color8(117, 76, 36)      # 调色板 15
const DARK_COL := Color8(89, 63, 32)       # 调色板 14
const CREAM := Color8(234, 217, 182)       # 调色板 22
const GREY_COL := Color8(192, 80, 88)
const MEMBER_NAMES := {1: "车芸", 2: "嬴诗", 3: "桓远之"}
## 物品分类页签 (ACT 9024 第 i 个动作 = 0106 的图标帧; 选中画第 i+15 个 = 0107): [图标帧, 名称, 分类码]
## 原版 11 个页签 (分类表 0x4e6498, 名称 = MAPS.DAT 第 19 段提示串 9+i, 0x488fdd):
##   新品 (60000, 背包条目 +8「新得到的数量」≠ 0) / 恢復 202 / 輔助 203 / 攻擊 201 / 武器 204 / 防具 205 / 飾品 206 / 足部 208 /
##   法寶 207 / 劇情 209 / 整理 (分类码 1, 没有物品属于它; 在这一页按确认 = 0x489b97 把新品并进普通数量再按编号排序, 提示「整理完畢!!」)
## 背包两个数量见 Bag: 新品页列「新得到的数量」> 0 的、印 +8; 其余页只列普通数量 > 0 的、印 +6 (0x462134 / 0x48894f)
const ITEM_TABS := [[0, "新品", []], [10, "恢复", [202]], [11, "辅助", [203]], [9, "攻击", [201]], [2, "武器", [204]],
	[3, "防具", [205]], [4, "饰品", [206]], [6, "足部", [208]], [5, "法宝", [207]], [7, "剧情", [209]], [8, "整理", [1]]]
const ITEM_TAB_ORG := Vector2(210, 6)   # [0x4e64b0] / [0x4e64b4]: 第 i 个页签画在 (210 + 35i, 6), 判定 x ∈ [210+35i, 236+35i), y ∈ [6, 38)
const ITEM_SORT_TAB := 10
## 装备栏: [名称, 分类码] — 装备栏 0..5 = 武器 護具 飾品 足部 法寶 法寶 (档案 +0x58a..+0x594; 标签表 0x4e6170、子类表 0x4e618c, 逆向确认)
const SLOTS := [["武器", 204], ["防具", 205], ["饰品", 206], ["鞋", 208], ["法宝", 207], ["法宝", 207]]

var field: Node
var page := "status"
var _c: Control
var _tex := {}
var _t := 0.0                 # 打开后的时间 (滑入动画)
var _hover := -1
static var _bg_player := UiAct.Player.new()    # 0xc70300: 不随菜单开关清零
static var _cmd_player := UiAct.Player.new()   # 0xc701e8
static var _cmd_cur := -1                      # [0xc70128] − 1
static var _gear_ang := [0.0, 0.0, 0.0]        # [0xc70150] / [0xc70154] / [0xc70158], 初值 0, 从不复位
var _gear_acc := 0.0


## 三个转动的齿轮 (0x47fead, 记载页 [0xc70124] = 6 不画): ACT 9011 qq14 (PD (−127,−128), 1 倍) 用 0x46a983 画,
## 中心 (79,169) / (199,386) / (528,−1); 每逻辑帧先画再 +0.5° / −0.5° / +0.5° (正 = 顺时针), 只在画菜单时推进
func _draw_gears() -> void:
	if page == "jizai":
		return
	var f := UiAct.frame(9011, 14, 0)
	var pts := [Vector2(79, 169), Vector2(199, 386), Vector2(528, -1)]
	for i in 3:
		UiAct.draw_sprite(_c, f, pts[i], 0.0, float(_gear_ang[i]))
	_gear_acc += get_process_delta_time()
	while _gear_acc >= UiAct.TICK_FIELD:
		_gear_acc -= UiAct.TICK_FIELD
		_gear_ang[0] = 0.0 if float(_gear_ang[0]) + 0.5 >= 360.0 else float(_gear_ang[0]) + 0.5
		_gear_ang[1] = 360.0 if float(_gear_ang[1]) - 0.5 <= 0.0 else float(_gear_ang[1]) - 0.5
		_gear_ang[2] = 0.0 if float(_gear_ang[2]) + 0.5 >= 360.0 else float(_gear_ang[2]) + 0.5
var _sel := 0                 # 指令选择
var _members: Array = []      # 入队角色号
var _msg := ""
var _msg_t := 0.0
# 物品页
var _tab := 0
var _isel := 0
var _itop := 0
var _target := -1             # 使用物品时选的队员 (下标), -1 = 还没进入选人
var _ipop := -1               # 物品页子状态 1 ([0xc725ec] = 1)「使用 / 丟棄」小窗的选中项 [0xc725f4]; −1 = 没开
var _idisc: Dictionary = {}   # 子状态 3:「確定要丟棄嗎? 放棄 / 確定」固定框 (Dialog.tip_layout + sel)
var _itip := 0                # [0xc7013c]: 底下 (60,565) 提示的是第几个页签 (悬停改它, 换页签时 = 当前页签)
var _ibounce := 0.0           # 选中页签弹跳 (0xc70160, y0 = 8)
# 装备页
var _who := 0
var _slot := 0
var _choose := false          # 正在挑选装备
var _csel := 0
var _ctop := 0   # 可换装备列表第一行 (一屏 EQ_ROWS 行)
# 系统页
var _ssel := 0
# 机关 / 奇术 / 记载 / 天书 页 (各自一个脚本, 复用这里的绘图与音效)
var _sub: RefCounted


func _ready() -> void:
	layer = 12
	_c = Control.new()
	_c.size = Vector2(800, 600)
	_c.draw.connect(_draw)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE   # 点击交给 _unhandled_input (STOP 会让 GUI 吞掉鼠标按键, 菜单收不到点击)
	add_child(_c)
	for m in [1, 2, 3]:
		if State.test_flag(m):
			_members.append(m)
	if _members.is_empty():
		_members = [1]
	Game.play_sound(510)


func tex(p: String) -> Texture2D:
	if not _tex.has(p):
		_tex[p] = Game.load_texture(p)
	return _tex[p]


## 鼠标位置 (800×600); 录制时调试参数 --mouse 注入的位置优先 (Viewport 的鼠标位置读的是真实光标)
func mouse() -> Vector2:
	if field and field._dbg_mouse_on:
		return field._dbg_mouse_ui
	return _c.get_local_mouse_position()


func _img(p: String, pos: Vector2, mod := Color.WHITE) -> void:
	var t := tex(p)
	if t:
		_c.draw_texture(t, pos, mod)


## 原版文字 (0x40d9fc, GDI 栅格): (x, y) 是字格左上角; 半角字符占字号的一半宽, 全角占一个字号宽
## 半角 = ASCII (Big5 单字节); ★ ※ 「」 这类符号在 Big5 里是双字节, 占全格 —
## 格式串靠空格对齐 (如「    %d/%-4d」「%-6d」), 所以逐字按格子排, 不用比例字体的字宽
const OUTLINE_INK: = Color8(58, 36, 16)


func _text(s: String, pos: Vector2, size: int, col: = TEXT_COL, outline: = OUTLINE_INK, ow: = 0) -> void :
	var f: Font = Game.font_body
	var x := pos.x
	var base_y := pos.y + size * 0.88
	for ch in s:
		var half := ch.unicode_at(0) < 0x80
		if ch != " ":
			# ★ ☆ ※ 这类符号 (U+2000–U+2BFF) 在这套字体里占满整格, 原版字体里比汉字小一圈: 缩到 80%, 在格里居中, 和后面的字留出间隔
			var cu := ch.unicode_at(0)
			var fs := int(size * 0.8) if cu >= 0x2000 and cu < 0x2c00 else (Game.half_size(size, 2) if half else size)
			var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var cx := x + ((size * 0.5 + Game.HALF_GAP if half else float(size)) - w) * 0.5
			var by := base_y - (size - fs) * 0.4
			if ow > 0:
				_c.draw_string_outline(f, Vector2(cx, by), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ow, outline)
			_c.draw_string(f, Vector2(cx, by), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += size * 0.5 + Game.HALF_GAP if half else float(size)


func _process(delta: float) -> void:
	_t += delta
	if Game.cursor:
		Game.cursor.set_state(9001, 9)   # 主菜单 (0x47f1c6): 普通指针; 天书城镇画面在 draw 里另设
		Game.cursor.fps = GameCursor.FPS_FIELD
		Game.cursor.idle_hidden = false
	if _msg_t > 0:
		_msg_t -= delta
	var m := mouse()
	# 0x47e7d9..0x47e7ff (主菜单每帧, 在各分页之前): 按着左 / 右键 → 清键盘模式 [0xafdc4c] (鼠标动了由 Game 清)
	if Game.kb_mode and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
		Game.kb_mode = false
	# 键盘模式时分页的鼠标悬停不跑 (奇术 0x4829dd、记载 0x484150 / 0x484561 / 0x484838 / 0x484b9c、机关 0x48af50 / 0x48b515 / 0x48b71c);
	# 天书 (own_bg) 用自己的标志 [0xea1c90], 转生台再看 [0xafdc4c] (TianshuRebirth.kb)
	if _sub and _sub.has_method("mouse") and (_sub.has_method("own_bg") or not Game.kb_mode):
		_sub.mouse(m, false)
	_calc_hover(m)
	_page_hover(m, delta)
	_c.queue_redraw()


## 物品页 / 装备页的鼠标悬停 (键盘模式 [0xafdc4c] 时整段不跑: 物品 0x487a7e、装备 0x480604 / 0x48035b)。原版悬停就改选中行 (换了才播 0x201),
## 同一帧按下左键 (0x4428b1(0x100) 刚按下) 就确认这一行 —— 所以点一下 = 选中 + 确认 (见 _click_items / _click_equip)。以前这两页没有悬停
const ITEM_ROW_X := Vector2(0xf0, 0x208)   # 物品清单行 0x487b27: x ∈ [240, 520), 第 i 行 y ∈ [98 + 25i, 123 + 25i)
const EQ_SLOT_X := Vector2(0x190, 0x230)   # 装备栏 0x4806c0: x ∈ [400, 560), 第 i 栏 y ∈ [106 + 46i, 152 + 46i), 6 栏
const EQ_LIST_X := Vector2(0x165, 0x22d)   # 可换装备 0x480385: x ∈ [357, 557), 下界固定 308, 第 i 行上界 334 + 25i (第 0 行 [308, 334))
var _arrow_hold := -1.0   # 装备页箭头按住的时间 (秒); 0x44efdc(0x100) 连发: 第 1 拍, 之后超过 10 拍的 5 的倍数 (同 Pad.REPEAT)


func _item_row_at(m: Vector2) -> int:
	if m.x < ITEM_ROW_X.x or m.x >= ITEM_ROW_X.y:
		return -1
	for i in ITEM_ROWS:
		if m.y >= 98 + 25 * i and m.y < 123 + 25 * i:
			return i
	return -1


func _eq_slot_at(m: Vector2) -> int:
	if m.x < EQ_SLOT_X.x or m.x >= EQ_SLOT_X.y:
		return -1
	for i in 6:
		if m.y >= 106 + 46 * i and m.y < 152 + 46 * i:
			return i
	return -1


func _eq_list_at(m: Vector2) -> int:
	if m.x < EQ_LIST_X.x or m.x >= EQ_LIST_X.y or m.y < 308:
		return -1
	for i in EQ_ROWS:
		if m.y < 334 + 25 * i:
			return i
	return -1


func _page_hover(m: Vector2, delta: float) -> void:
	if Game.kb_mode or (_sub and _sub.has_method("own_bg")):
		_arrow_hold = -1.0
		return
	if page == "item" and not _idisc.is_empty():
		for k in (_idisc.hits as Array).size():   # 0x465656: 鼠标在按钮上 → 选中
			if (_idisc.hits[k] as Rect2).has_point(m) and int(_idisc.sel) != k:
				_idisc.sel = k
				Game.play_sound(0x201)
	elif page == "item" and _ipop >= 0:
		# 0x487bae: 子状态 1 两项 x ∈ [360, 424), y ∈ [150 + 26i, 176 + 26i) → [0xc725f4] = i (换了才 0x201)
		var pi := _ipop_at(m)
		if pi >= 0 and pi != _ipop:
			Game.play_sound(0x201)
			_ipop = pi
	elif page == "item" and _target < 0:
		# 0x487a97: 页签 i 悬停 → [0xc7013c] = i (底下提示换成这个页签的名字, 不换页); 离开不复原
		var tk := _item_tab_at(m)
		if tk >= 0:
			_itip = tk
		# 0x487b14: 第 i 行 (i < 一屏行数 [0xc725a0], i < 件数 [0xc725a4]) → 光标行 [0xc72598] = i (光标是窗口内的行号, 物品 = 顶行 + i)
		var i := _item_row_at(m)
		if i >= 0 and _itop + i < _item_list().size() and _isel != _itop + i:
			Game.play_sound(Game.SFX_UI_SELECT)
			_isel = _itop + i
	elif page == "equip" and _choose:
		# 0x48036b: 第 i 行 (i < 一屏 [0xc708b0] = 6, i < 总行数 [0xc708b4]) → 光标行 [0xc708a8] = i
		var i := _eq_list_at(m)
		var c: Array = _candidates(_members[_who], _slot)
		if i >= 0 and i < c.size() and _ctop + i < c.size() and _csel != _ctop + i:
			Game.play_sound(Game.SFX_UI_SELECT)
			_csel = _ctop + i
	elif page == "equip":
		# 0x4806ad: 装备栏悬停 → [0xc70dc8] = i
		var i := _eq_slot_at(m)
		if i >= 0 and _slot != i:
			Game.play_sound(Game.SFX_UI_SELECT)
			_slot = i
		# 0x480611 / 0x480650: 立绘面板左右箭头按住左键 (0x44efdc 连发): 左 (82..102, 84..109) 队员 −1 到 0 为止、不播音效;
		# 右 (312..332, 84..109) 播 0x201、+1 到最后一个为止 (不循环)
		var left := Rect2(0x52, 0x54, 0x14, 0x19).has_point(m)
		var right := Rect2(0x138, 0x54, 0x14, 0x19).has_point(m)
		if (left or right) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			var fire := false
			if _arrow_hold < 0:
				_arrow_hold = 0.0
				fire = true   # 第 1 拍
			else:
				var n0 := int(_arrow_hold / Pad.TICK) + 1
				_arrow_hold += delta
				for n in range(n0 + 1, int(_arrow_hold / Pad.TICK) + 2):
					if n > 10 and n % Pad.REPEAT == 0:
						fire = true
			if fire:
				if left:
					_who = maxi(_who - 1, 0)
				else:
					Game.play_sound(Game.SFX_UI_SELECT)
					_who = mini(_who + 1, _members.size() - 1)
		else:
			_arrow_hold = -1.0


## 指令图标悬停 (0x47e883): 键盘模式 [0xafdc4c] 或全屏子页时不看鼠标
func _calc_hover(m: Vector2) -> void:
	_hover = -1
	if Game.kb_mode:
		return
	for k in (0 if _sub and _sub.has_method("own_bg") else 7):
		if Rect2(_cmd_pos(k), tex(CMD_N % k).get_size() if tex(CMD_N % k) else Vector2(80, 80)).has_point(m):
			_hover = k


## 主菜单各页的键盘操作置键盘模式 [0xafdc4c] (原版各页按下列键时置 1):
##   主画面 0x47eda0 / 0x47ee30 / 0x47ee8a: ← → (含手柄); 物品 0x487930..0x487a78 / 装备 0x480516..0x4805fe / 奇术 0x482912..0x4829d7: ↑ ↓ ← →;
##   记载 0x4844fd..0x484b92: ↑ ↓, 0x484996 / 0x484d48: 取消; 机关 0x48b1ed..0x48bb0c: ↑ ↓ ← →、确认、取消; 系统 0x48a51e: 不置
func _kb_key(code: int) -> void:
	var arrows := [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
	var ok := [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	var cancel := [KEY_ESCAPE, KEY_CTRL]
	var hit := false
	match page:
		"status":
			hit = code in [KEY_LEFT, KEY_RIGHT]
		"item", "equip", "qishu":
			hit = code in arrows
		"jizai":
			hit = code in [KEY_UP, KEY_DOWN] or code in cancel
		"jiguan":
			hit = code in arrows or code in ok or code in cancel
	if hit:
		Game.kb_mode = true


func _slide(k: float) -> float:
	return clampf((_t - k) / 0.3, 0.0, 1.0)



func _R() -> float:
	return Game.ui_dx()


func _vw() -> float:
	return Game.ui_vp().x


func _cmd_pos(k: int) -> Vector2:
	var to: Vector2 = CMD_POS[k]
	return Vector2(lerpf(810, to.x, _slide(0.05 * k)) + _R(), to.y)


func _cmd_enabled(k: int) -> bool:
	match k:
		3:
			return State.test_flag(7)
		4:
			return State.test_flag(9)
	return true


# ---------------- 绘制 ----------------

func _draw() -> void:
	# 天书: 自己画 3D 画面和工具栏
	if _sub and _sub.has_method("own_bg"):
		_sub.draw(_t, get_process_delta_time())
		_draw_msg()
		return
	_c.draw_rect(Rect2( - _R(), 0, _vw(), 600), Color(0, 0, 0, 1))
	# 背景齿轮 ACT 9011 qq0 (0x47f1c6): 全局播放器 0xc70300 整个进程只播一次 (18 帧 × 27 逻辑帧, 只在画菜单时推进),
	# 之后每次打开菜单都停在最后一帧 017 (以前是每 0.5 秒换一帧一直循环)
	_bg_player.set_state(9011, 0)
	_bg_player.advance(get_process_delta_time())

	var bgt: Texture2D = _bg_player.current().get("tex", null)
	if bgt:
		var r: = _R()
		_c.draw_texture(bgt, Vector2(0, 0))
		if r > 0.5 and r < 800.0:
			_c.draw_set_transform(Vector2(0, 0), 0.0, Vector2(-1, 1))
			_c.draw_texture_rect_region(bgt, Rect2(0, 0, r, 600), Rect2(0, 0, r, 600))
			_c.draw_set_transform(Vector2(800 + r, 0), 0.0, Vector2(-1, 1))
			_c.draw_texture_rect_region(bgt, Rect2(0, 0, r, 600), Rect2(800 - r, 0, r, 600))
			_c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		_bg_player.draw(_c, Vector2.ZERO)   # [懒人补丁] 有背景纹理时上方已镜像补宽, 不再走 draw_wide_sides
	_draw_gears()

	var t0: = tex(EL % 0)
	if t0:
		_c.draw_texture_rect(t0, Rect2( - _R(), 5, _vw(), t0.get_size().y), false)
	var t1: = tex(EL % 1)
	if t1:
		_c.draw_texture_rect(t1, Rect2( - _R(), 560, _vw(), t1.get_size().y), false)
	# 全屏子页 (记载页、奇术选施法对象 [0xc701d8]=1) 不画右侧木板 / 指令 / 资源 (0x47f2f4)
	var full: bool = _sub != null and _sub.has_method("fullscreen") and _sub.fullscreen()
	if full:
		_sub.draw(_t, get_process_delta_time())
		var cm0 := mouse()
		_img(CLOSE % (1 if Rect2(740 + _R(), 4, 30, 30).has_point(cm0) else 0), Vector2(740 + _R(), 4))
		_draw_msg()
		return
	for k in 10:
		_img(EL % (3 + k), Vector2(619 + _R(), lerpf(-120, 48 + 50 * k, _slide(0.02 * k))))
	_draw_resources(Vector2(660 + _R(), 50))
	# 指令图标 (0x47f948): 只有「当前项」[0xc70128] 用共用播放器 0xc701e8 画 ACT 9019 —— 主页 qq k (两帧各 7 逻辑帧循环),
	# 子页 qq 20 + k (单帧); qq 一变就从头播。鼠标移开时当前项不清 (最后悬停的那个一直播); 其他项画静态图
	if _hover >= 0:
		_cmd_cur = _hover
	_cmd_player.advance(get_process_delta_time())
	for k in 7:
		var p := _cmd_pos(k)
		var mod := Color(1, 1, 1, 1) if _cmd_enabled(k) else Color(0.5, 0.5, 0.5, 0.8)
		if k == _cmd_cur and _cmd_enabled(k):
			_cmd_player.set_state(9019, k if page == "status" else 20 + k)
			_cmd_player.draw(_c, p, 1.0, mod)
		else:
			_img(CMD_N % k, p, mod)
	var cm := mouse()
	_img(CLOSE % (1 if Rect2(740 + _R(), 4, 30, 30).has_point(cm) else 0), Vector2(740 + _R(), 4))
	match page:
		"status":
			for i in _members.size():
				var to: Vector2 = PANEL_POS[i] + Vector2(_R(), 0.0)
				var from: Vector2 = PANEL_FROM[i]
				if from.x < 0.0:
					from.x = - _R() - 200.0
				elif from.x > 400.0:
					from.x = _vw() - _R() + 200.0
				else:
					from.x = from.x + _R()
				_draw_panel(_members[i], from.lerp(to, _slide(0.1)))
		"item":
			_draw_items()
		"equip":
			_draw_equip()
		"system":
			_draw_system()
		_:
			if _sub:
				_sub.draw(_t, get_process_delta_time())
	_draw_msg()


func _draw_msg() -> void:
	if _msg_t > 0:
		var r := Rect2(200, 260, 400, 60)
		_c.draw_rect(r, Color(0, 0, 0, 0.7))
		_text(_msg, r.position + Vector2(20, 18), 18, CREAM, Color(0.1, 0.07, 0.03))


func _draw_resources(o: Vector2) -> void:
	var vals := [State.money, State.metal, State.wood, State.coal, State.tech]
	for k in 5:
		_img(EL % (25 + k), Vector2(o.x - 27, o.y + 25 * k))
		_text("%-6d" % int(vals[k]), Vector2(o.x, o.y + 25 * k), 16)


## 状态面板 (0x47f46d)
func _draw_panel(m: int, o: Vector2) -> void:
	var idx := m - 1
	_img(EL % (13 + idx), o)
	var d := State.member(m)
	_text(MEMBER_NAMES.get(m, ""), o + Vector2(30, 310), 16, DARK_COL)
	_text("%2d" % int(d.lv), o + Vector2(30, 332), 16)
	_text("级", o + Vector2(49, 332), 16, DARK_COL)
	var rows := [[int(d.hp), int(d.hp_max), 0 if m == 1 else 1, 17 if m == 1 else 18, 0],
		[int(d.mp), int(d.mp_max), 2, 19, 22], [int(d.sp), int(d.sp_max), 3, 20, 44]]
	for r in rows:
		var dy: int = r[4]
		_text("    %d/%-4d" % [r[0], r[1]], o + Vector2(35, 377 + dy), 12)
		_img(ICON3 % int(r[2]), o + Vector2(32, 387 + dy) - ICON3_PC)
		# 数值条 0x46df94: 先画底槽 (9011 qq18 = 0068 第 16 帧), 再按比例画填充
		_img(EL % 16, o + Vector2(50, 385 + dy))
		var bar := tex(EL % int(r[3]))
		var w := 80.0 * float(r[0]) / maxf(float(r[1]), 1.0)
		if bar and w > 0:
			_c.draw_texture_rect_region(bar, Rect2(o + Vector2(50, 385 + dy), Vector2(w, 8)), Rect2(0, 0, w, 8))
	_text("下一级经验值:", o + Vector2(30, 448), 12, DARK_COL)
	_text("%-8d" % maxi(State.exp_threshold(int(d.lv)) - int(d.exp), 0), o + Vector2(122, 448), 12)


# ---------------- 输入 ----------------

func _unhandled_input(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and Game.kb_mode:
		Game.kb_mode = false   # 0x47e7ff: 按下左 / 右键当帧就清, 悬停和点击照常处理
		_calc_hover(mouse())
		if _sub and _sub.has_method("mouse") and not _sub.has_method("own_bg"):
			_sub.mouse(mouse(), false)
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_RIGHT:
			if _sub and _sub.has_method("own_bg"):
				if _sub.has_method("right_click"):
					_sub.right_click()   # 天书分页里右键 = 取消 (道场 0x101); 主画面右键拖动转镜头
				return
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var up: bool = e.button_index == MOUSE_BUTTON_WHEEL_UP
			if _sub and _sub.has_method("wheel"):
				_sub.wheel(up)
			elif page == "equip" and _choose:
				_key_equip(KEY_UP if up else KEY_DOWN)
			elif page == "item" and _target < 0 and _ipop < 0 and _idisc.is_empty():
				_key_items(KEY_UP if up else KEY_DOWN)
			return
			_back()
			return
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
		var m := mouse()
		if _sub and _sub.has_method("own_bg"):
			_sub.mouse(m, true)
			return
		if Rect2(740 + _R(), 4, 30, 30).has_point(m):
			_close()
			return
		if _hover >= 0 and not (_sub and _sub.has_method("fullscreen") and _sub.fullscreen()):
			_open_page(_hover)
			return
		match page:
			"item":
				_click_items(m)
			"equip":
				_click_equip(m)
			"system":
				_click_system(m)
			_:
				if _sub and _sub.has_method("mouse"):
					_sub.mouse(m, true)
		return
	if not (e is InputEventKey and e.pressed):
		return
	_kb_key(e.keycode)
	if e.keycode in [KEY_ESCAPE, KEY_CTRL]:   # 取消 = ESC / 左右 Ctrl (内部键码 0x1b / 0x82 / 0x83, 各画面都按这一组判断, 例 0x48045c)
		if _sub and _sub.key(KEY_ESCAPE):
			return
		_back()
		return
	match page:
		"status":
			if e.keycode in [KEY_DOWN, KEY_RIGHT]:
				_sel = (_sel + 1) % 7
				_cmd_cur = _sel
				Game.play_sound(Game.SFX_UI_SELECT)
			elif e.keycode in [KEY_UP, KEY_LEFT]:
				_sel = (_sel + 6) % 7
				_cmd_cur = _sel
				Game.play_sound(Game.SFX_UI_SELECT)
			elif e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				_open_page(_sel)
		"item":
			_key_items(e.keycode)
		"equip":
			_key_equip(e.keycode)
		"system":
			_key_system(e.keycode)
		_:
			if _sub:
				_sub.key(e.keycode)


func _open_page(k: int) -> void:
	if not _cmd_enabled(k):
		Game.play_sound(Game.SFX_UI_ERROR)
		return
	_clear_subpage()
	Game.play_sound(Game.SFX_UI_OK)
	_sel = k
	_cmd_cur = k
	match k:
		0:
			page = "item"
			_tab = 0
			_itip = 0
			_isel = 0
			_itop = 0
			_target = -1
			_ipop = -1
			_idisc = {}
			_ibounce = 0.0
		1:
			page = "equip"
			_who = 0
			_slot = 0
			_choose = false
			_equip_sort()
		6:
			page = "system"
			_ssel = 0
			_sys_quit = false
			_sys_set = false
		2:
			page = "qishu"
			_sub = MenuQishu.new(self)
		3:
			page = "jiguan"
			_sub = MenuJiguan.new(self)
		4:
			page = "tianshu"
			_sub = MenuTianshu.new(self)
		5:
			page = "jizai"
			_sub = MenuJizai.new(self)
		_:
			_say("%s：暂未开放" % CMD_NAMES[k])


func _clear_subpage() -> void:
	if _sub and _sub.has_method("free_fx"):
		_sub.free_fx()
	_sub = null


func _back() -> void:
	Game.play_sound(514 if page in ["system", "item"] else Game.SFX_UI_CANCEL)   # 系统页 / 物品页取消 0x202 (0x488561)
	# 物品页取消 (0x48856c): 子状态 3 → 0 并关掉固定框 (0x465625); 2 (选人) → 1 (回到「使用 / 丟棄」); 1 → 0; 0 → 离开分页
	if page == "item" and not _idisc.is_empty():
		_idisc = {}
		Game.cancel_lock = 0
		_ipop = -1
	elif page == "item" and _target >= 0:
		_target = -1
		_ipop = 0
	elif page == "item" and _ipop >= 0:
		_ipop = -1
	elif page == "equip" and _choose:
		_choose = false
		_equip_sort()   # 0x480814: 可换装备清单取消 → 0x4802d4
	elif page == "system" and _sys_quit:
		return   # 离开确认框不能用取消键关 (0x4658cb(1))
	elif page == "system" and _sys_set:
		_sys_set = false   # 设定面板: Esc / 右键回到页签
	elif page != "status":
		page = "status"
		_clear_subpage()
	else:
		_close()


func _close() -> void:
	Game.play_sound(514)
	closed.emit()
	queue_free()


func _say(s: String, secs := 1.6) -> void:
	_msg = s
	_msg_t = secs


# ---------------- 物品 ----------------

## 清单按背包链表顺序 (表头在前: 新放进来 / 刚用过的在前; 整理、读档、开装备页时按编号排), 不再自己排序
func _item_list() -> Array:
	return Bag.list(ITEM_TABS[_tab][2], _tab == 0)


## 物品页扣 1 个 (0x489b0d / 0x489bd8): 在新品页签使用 / 丢弃时先扣「新得到的数量」([0x9f253c] = 1, 0x4625a3)
func _consume(iid: int) -> void:
	if State.is_swd4():
		State.give_item(iid, -1)
		return
	Bag.take(iid, 1, _tab == 0)
	State.inventory_changed.emit()


## 物品页 (0x488747(x,y), 清单原点 (240,73)): 表头「名称」(+25,+6)「数量」(+250,+6) 12px;
## 第 k 行 名字 (+19, +26+25k) 12px, 数量「%2d」(+249, 同行); 选中行 (x, +18+25k, 280×32) 白 alpha 0x32
## 大图标 (0xc72420 对象) 在 (55,95); 说明栏 (62,478) 见 note_rows
const ITEM_ROWS := 12


## 说明栏: 功能说明 (例「恢复生命200」) 和描述合并显示, 不用按 F1。这是有意偏离原版 (原版平时只有描述, F1 切换 [0xc701dc], 0x47fc78),
## 所以「F1详细说明」标签也去掉了, 文字从标签的位置开始; 每行 [文字, 颜色], 功能说明用深色, 最多 3 行, 16px, 行高 25
static func note_rows(r: Dictionary, width := 540.0) -> Array:
	var rows: Array = []
	for line in wrap_note(str(r.get("note", "")), width):
		rows.append([line, DARK_COL])
	for line in wrap_note(str(r.get("desc", "")), width):
		if rows.size() < 3:
			rows.append([line, TEXT_COL])
	return rows


func _draw_note(r: Dictionary, b: Vector2) -> void:
	var rows := MainMenu.note_rows(r)
	for i in rows.size():
		_text(rows[i][0], b + Vector2(12, 3 + 25 * i), 16, rows[i][1])


static func wrap_note(s: String, width := 540.0, size := 16, max_lines := 3) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	var x := 0.0
	for ch in s:
		var w := size * 0.5 if ch.unicode_at(0) < 0x80 else float(size)
		if x + w > width:
			out.append(line)
			line = ""
			x = 0.0
			if out.size() >= max_lines:
				return out
		line += ch
		x += w
	if line != "":
		out.append(line)
	return out


func _draw_items() -> void:
	var o := Vector2(lerpf(640, 240, _slide(0)), 73)
	if _target < 0:   # 0x488f64: 选人 (子状态 2) 时这里画的是别的 (0x488706)
		_ibounce += get_process_delta_time() * 35.0
		for k in ITEM_TABS.size():
			if k != _tab:
				_img(CAT % int(ITEM_TABS[k][0]), ITEM_TAB_ORG + Vector2(35 * k, 0))
		_img(CAT_SEL % int(ITEM_TABS[_tab][0]), Vector2(ITEM_TAB_ORG.x + 35 * _tab, UiAct.bounce(8, int(_ibounce))))
		_text(str(ITEM_TABS[_itip][1]), Vector2(60, 565), 20, Color8(89, 63, 32))   # 0x46dfe4(9 + [0xc7013c], 60, 565), 调色板 14
	_img(ITEM_UI % 0, o)
	_text("名称", o + Vector2(25, 6), 12)
	_text("数量", o + Vector2(250, 6), 12)
	var list := _item_list()
	for i in ITEM_ROWS:
		var k := _itop + i
		if k >= list.size():
			break
		var r := Battle.obj(int(list[k]))
		if k == _isel:
			_c.draw_rect(Rect2(o.x, o.y + 18 + 25 * i, 280, 32), Color(1, 1, 1, 0x32 / 255.0))
		var col := TEXT_COL if _usable(int(list[k])) else DARK_COL
		_text(str(r.get("name", list[k])), o + Vector2(19, 26 + 25 * i), 16, col)   # 0x4889dd: 16px 字 0xa7a6d0
		_text("%2d" % Bag.shown(int(list[k]), _tab == 0), o + Vector2(249, 26 + 25 * i), 16, col)
	var b := Vector2(62, lerpf(600, 478, _slide(0)))
	_img(ITEM_UI % 1, b)
	if _isel < list.size():
		var r2 := Battle.obj(int(list[_isel]))
		_draw_note(r2, b)
		var icon := str(r2.get("icon", ""))
		if icon != "" and _target < 0:
			_img(icon, Vector2(lerpf(-200, 55, _slide(0)), 95))
	if _ipop >= 0:
		_draw_item_pop()
	if _target >= 0:
		_draw_panel(_members[_target], Vector2(30, 55))
		_text("◀ 使用对象 ▶", Vector2(60, 40), 16, CREAM, Color(0.1, 0.07, 0.03))
	if not _idisc.is_empty():
		Dialog.draw_tip_layout(_c, _idisc, int(_idisc.sel))


## 子状态 1 小窗 (0x48977e(360, 150)): 九宫格 ACT 9008 (360,150) 64×64; 「使用」「丟棄」在 (370, 158 + 26i),
## 颜色 调色板 7 [0xa84c6e], 「使用」在不能用 ([0xc72604] = 0) 时 调色板 14 [0xa84c7c]; 选中条 (360, 150 + 26·sel, 64, 30) 白 alpha 0x64 (0x46de7a)
const ITEM_POP := Vector2(0x168, 0x96)


func _draw_item_pop() -> void:
	Dialog.draw_nine(_c, tex(Dialog.SKIN), Rect2(ITEM_POP, Vector2(64, 64)))
	var pal7 := Color8(204, 196, 178)
	for i in 2:
		var col := pal7 if i == 1 or _c72604() else DARK_COL
		_text(["使用", "丢弃"][i], ITEM_POP + Vector2(10, 8 + 26 * i), 16, col)
	_c.draw_rect(Rect2(ITEM_POP + Vector2(0, 26 * _ipop), Vector2(64, 30)), Color(1, 1, 1, 0x64 / 255.0))


## [0xc72604] (0x488af9): 「使用」可不可以按 —— 子类 202 / 203 且可用场合 (+0xea) 1 或 2 且有队员; 或 子类 209 的玉蝉 5526–5533 且旗标 1037
func _c72604() -> bool:
	var list := _item_list()
	if _isel >= list.size():
		return false
	var id := int(list[_isel])
	var r := Battle.obj(id)
	var sub := int(r.get("sub", 0))
	if sub in [202, 203] and int(r.get("field_use", 0)) in [1, 2] and _members.size() > 0:
		return true
	return sub == 209 and id >= 5526 and id <= 5533 and State.test_flag(1037)


func _ipop_at(m: Vector2) -> int:
	if m.x < 0x168 or m.x >= 0x1a8:
		return -1
	for i in 2:   # 0x487bae: y ∈ [150 + 26i, 176 + 26i)
		if m.y >= 150 + 26 * i and m.y < 176 + 26 * i:
			return i
	return -1


## 地图上能否选对象使用 (0x488af9): 子类 202 恢复 / 203 辅助, 且「可用场合」(背包条目 +0xea = 记录 +0xde = field_use) 为 1 或 2。
## 机关金乌 3903、指向小狐 3904 原版另有处理, 还没逆完, 先不开放 (雪肌冰鲍 3803 见 State.item_level_up)
func _usable(id: int) -> bool:
	var r := Battle.obj(id)
	if id == 3801:
		return true
	if id in [3903, 3904]:
		return false
	return int(r.get("sub", 0)) in [202, 203] and int(r.get("field_use", 0)) in [1, 2]


func _key_items(k: int) -> void:
	var list := _item_list()
	if not _idisc.is_empty():
		_key_idisc(k)
		return
	if _ipop >= 0:
		# 子状态 1 (0x4878ba / 0x487936): ↑↓ 在两项之间循环, 每次 0x201; 确认 → 0x48828d
		if k == KEY_UP:
			_ipop = 1 if _ipop == 0 else 0
			Game.play_sound(0x201)
		elif k == KEY_DOWN:
			_ipop = 0 if _ipop == 1 else 1
			Game.play_sound(0x201)
		elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_ipop_confirm()
		return
	if _target >= 0:
		if k in [KEY_LEFT, KEY_UP]:
			_target = (_target + _members.size() - 1) % _members.size()
		elif k in [KEY_RIGHT, KEY_DOWN]:
			_target = (_target + 1) % _members.size()
		elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_use_item(int(list[_isel]), _members[_target])
		return
	if k == KEY_DOWN:
		_isel = mini(_isel + 1, maxi(list.size() - 1, 0))
		Game.play_sound(Game.SFX_UI_SELECT)
	elif k == KEY_UP:
		_isel = maxi(_isel - 1, 0)
		Game.play_sound(Game.SFX_UI_SELECT)
	elif k == KEY_RIGHT or k == KEY_LEFT:
		_set_item_tab((_tab + (1 if k == KEY_RIGHT else ITEM_TABS.size() - 1)) % ITEM_TABS.size())   # 0x4879df / 0x487a40: 0..10 循环
	elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and _tab == ITEM_SORT_TAB:
		# 0x487e6e: 整理页按确认 → 0x20c、0x489b97 (新品并入 + 按编号排序; 我们的清单本来就按编号排)、「整理完畢!!」(0x466f7d(320,200), 0.8 秒)
		Game.play_sound(0x20c)
		Bag.tidy()
		_isel = 0
		_itop = 0
		_say("整理完毕!!", 0.8)
	elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and _isel < list.size():
		var iid := int(list[_isel])
		if iid >= 5526 and iid <= 5533:
			# 玉蝉 (0x4883c3 / 0x48982f, 逆向确认): 旗标 1037 (事件 516 设) 成立才能用, 不选人;
			# 启动事件 = 道具号 − 5001 (525–532), 不查地图和位置 (位置判断在脚本里); 菜单不扣, 由脚本 take_item 扣
			if State.test_flag(1037):
				_use_event_item(iid - 5001, iid, false)
			else:
				Game.play_sound(Game.SFX_UI_ERROR)
				_say("这个物品不能使用!!")
		elif iid == 3902:
			# 土地神符: 当前地图在 MAPS.DAT 第 17 段表里 (maps.json talisman_event) 才能用, 启动那条事件, 菜单扣 1 个
			var tev: Variant = field.map_info.get("talisman_event") if field else null
			if tev != null:
				_use_event_item(int(tev), iid, true)
			else:
				Game.play_sound(Game.SFX_UI_ERROR)
				_say("现在无法使用!!")
		elif iid == 3901:
			# 诱敌女娃 (0x48997e, 逆向确认): 0x404f17(主角, 步数, 强制=1) 跳过步数分段和机率, 只要地图能遇敌且主角在遇敌区里就挑一个战场;
			# 成功: 音效 0x21d、扣 1 个、关菜单开战 (0x43fb05); 失败: 音效 0x20e +「现在无法使用!!」(0x4e3220), 不扣 (用户反馈: 以前没效果)
			var bf: int = field.lure_battle() if field else 0
			if bf > 0:
				pending_battle = bf
				_use_event_item(-1, iid, true)
			else:
				Game.play_sound(Game.SFX_UI_ERROR)
				_say("现在无法使用!!")
		elif iid == 3801:
			_use_mystery_fruit()
		elif iid in [3903, 3904]:
			# 机关金乌 / 指向小狐是剧情机关，原版也不是从物品菜单吃出效果；明确说明，别让玩家以为又「空放」。
			Game.play_sound(Game.SFX_UI_ERROR)
			_say("这是剧情机关，不能从物品菜单直接使用")
		elif _usable(int(list[_isel])):
			_target = 0
			Game.play_sound(Game.SFX_UI_OK)
		else:
			Game.play_sound(Game.SFX_UI_ERROR)
			_say("现在无法使用")
			return
		# 0x488413: 0x1fe, 开「使用 / 丟棄」小窗 (子状态 1), 鼠标移到 (400, 165)
		Game.play_sound(0x1fe)
		var rec := Battle.obj(iid)
		if int(rec.get("sub", 0)) == 209 and int(rec.get("atk_id", 0)) > 0:
			# 0x48846d: 劇情 (0xd1) 且记录 +0x64 (ObjDATA 键 0x3ED, 导出成 atk_id) > 0 → 关菜单 (0x47e45a(0x40000000)),
			# 以队长为发起者启动这个事件 (0x405c21), 不开小窗、不扣。原版数据里 65 件剧情物品这一项全是 0, 实际只有 mod 物品会走到
			pending_event = int(rec.atk_id)
			closed.emit()
			queue_free()
			return
		_ipop = 0
		Game.warp_mouse(Vector2(0x190, 0xa5))
	_itop = clampi(_itop, _isel - ITEM_ROWS + 1, _isel)


## 子状态 1 确认 (0x48828d)
func _ipop_confirm() -> void:
	var list := _item_list()
	if _isel >= list.size():
		_ipop = -1
		return
	var iid := int(list[_isel])
	if _ipop == 1:
		# 丟棄: 子类 209 (劇情) → 0x20e「此物品無法丟棄!!」; 否则 0x1fe、子状态 3 固定框 0x465467(180,150,320,64)、鼠标移到 (386,180)
		if int(Battle.obj(iid).get("sub", 0)) == 209:
			Game.play_sound(Game.SFX_UI_ERROR)
			_say("此物品无法丢弃!!", 1.0)
			return
		Game.play_sound(0x1fe)
		Game.cancel_lock = 1   # 0x4658cb(1): 取消键关不掉
		var L := Dialog.tip_layout("确定要丢弃吗? %B放弃./%B确定.%Q", Vector2(320, 200))
		var box := Rect2(180, 150, 320, 64)
		var d: Vector2 = box.position + Vector2(24, 24) - L.box.position - Vector2(20, 16)
		L.box = box
		L.buttons = L.buttons.map(func(r): return Rect2(r.position + d, r.size))
		L.hits = L.hits.map(func(r): return Rect2(r.position + d, r.size))
		for g in L.glyphs:
			g[1] += d
		L.sel = 0
		_idisc = L
		Game.warp_mouse(Vector2(0x182, 0xb4))
		return
	# 使用 (0x48831b): [0xc72604] = 0 →「這個物品不能使用!!」(0x466f7d(320,240), 1 秒), 小窗不关
	if not _c72604():
		_say("这个物品不能使用!!", 1.0)
		Game.play_sound(Game.SFX_UI_ERROR)
		return
	Game.play_sound(0x201)
	_ipop = -1
	_use_selected(iid)


## 子状态 3「確定要丟棄嗎?」(选项输入 0x465656: 方向不循环、每次 0x201; 鼠标悬停按钮 (非键盘模式) 改选中, 点按钮 = 确认)
func _key_idisc(k: int) -> void:
	if k in [KEY_LEFT, KEY_UP]:
		_idisc.sel = 0
		Game.play_sound(0x201)
	elif k in [KEY_RIGHT, KEY_DOWN]:
		_idisc.sel = 1
		Game.play_sound(0x201)
	elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_idisc_pick(int(_idisc.sel))


## 0x488228: 回答 1 (確定) → 0x20d + 0x489bad 丟一个; 否则 0x1ff。都回到子状态 0
func _idisc_pick(k: int) -> void:
	_idisc = {}
	k = Game.take_answer(k)
	Game.cancel_lock = 0
	_ipop = -1
	if k != 1:
		Game.play_sound(Game.SFX_UI_CANCEL)
		return
	Game.play_sound(0x20d)
	var list := _item_list()
	if _isel >= list.size():
		return
	var iid := int(list[_isel])
	# 0x489bad: 劇情 (209)、青铜古剑 4101、轩辕剑 4115 → 0x20e「此物品無法丟棄!!」; 否则扣 1 个, 光标超出就退到最后一行
	if int(Battle.obj(iid).get("sub", 0)) == 209 or iid in [4101, 4115]:
		Game.play_sound(Game.SFX_UI_ERROR)
		_say("此物品无法丢弃!!", 1.0)
		return
	_consume(iid)
	var n := _item_list().size()
	if n > 0 and _isel >= n:
		_isel = n - 1
	_itop = clampi(_itop, maxi(_isel - ITEM_ROWS + 1, 0), _isel)


## 换页签 (0x487dd0: [0xc7013c] = 新页签、重数件数、顶行 0、光标行超出件数就回 0、0x201)
func _set_item_tab(k: int) -> void:
	var row := _isel - _itop
	_tab = k
	_itip = k
	_itop = 0
	_isel = row if row < _item_list().size() else 0
	Game.play_sound(0x201)


## 「使用」之后 (0x488350 之后): 神秘果 / 土地神符 / 诱敌女娃 / 玉蝉 直接用 (0x48982f), 其余进选人 (子状态 2)
func _use_selected(iid: int) -> void:
	if iid >= 5526 and iid <= 5533:
		# 玉蝉 (0x4883c3 / 0x48982f, 逆向确认): 旗标 1037 (事件 516 设) 成立才能用, 不选人;
		# 启动事件 = 道具号 − 5001 (525–532), 不查地图和位置 (位置判断在脚本里); 菜单不扣, 由脚本 take_item 扣
		if State.test_flag(1037):
			_use_event_item(iid - 5001, iid, false)
		else:
			Game.play_sound(Game.SFX_UI_ERROR)
			_say("这个物品不能使用!!")
	elif iid == 3902:
		# 土地神符: 当前地图在 MAPS.DAT 第 17 段表里 (maps.json talisman_event) 才能用, 启动那条事件, 菜单扣 1 个
		var tev: Variant = field.map_info.get("talisman_event") if field else null
		if tev != null:
			_use_event_item(int(tev), iid, true)
		else:
			Game.play_sound(Game.SFX_UI_ERROR)
			_say("现在无法使用!!")
	elif iid == 3901:
		# 诱敌女娃 (0x48997e, 逆向确认): 0x404f17(主角, 步数, 强制=1) 跳过步数分段和机率, 只要地图能遇敌且主角在遇敌区里就挑一个战场;
		# 成功: 音效 0x21d、扣 1 个、关菜单开战 (0x43fb05); 失败: 音效 0x20e +「现在无法使用!!」(0x4e3220), 不扣 (用户反馈: 以前没效果)
		var bf: int = field.lure_battle() if field else 0
		if bf > 0:
			pending_battle = bf
			_use_event_item(-1, iid, true)
		else:
			Game.play_sound(Game.SFX_UI_ERROR)
			_say("现在无法使用!!")
	elif iid == 3801:
		_use_mystery_fruit()
	else:
		_target = 0   # 子状态 2: 选人 (0x4883f0)


func _item_tab_at(m: Vector2) -> int:
	if m.y < ITEM_TAB_ORG.y or m.y >= ITEM_TAB_ORG.y + 0x20:
		return -1
	for k in ITEM_TABS.size():
		var x0 := ITEM_TAB_ORG.x + 0x23 * k
		if m.x >= x0 and m.x < x0 + 0x1a:
			return k
	return -1


func _click_items(m: Vector2) -> void:
	if not _idisc.is_empty():
		for k in (_idisc.hits as Array).size():
			if (_idisc.hits[k] as Rect2).has_point(m):
				_idisc.sel = k
				_idisc_pick(k)
				return
		return
	if _ipop >= 0:
		# 0x487bed: 悬停那一项就是选中项, 同一帧左键 → 确认
		var pi := _ipop_at(m)
		if pi >= 0:
			if pi != _ipop:
				Game.play_sound(0x201)
			_ipop = pi
			_ipop_confirm()
		return
	if _target < 0:
		var tk := _item_tab_at(m)
		if tk >= 0:
			# 0x487ad7: 点页签 → 换页签; 已经在整理页再点整理 = 确认 (整理)
			if _tab == ITEM_SORT_TAB and tk == ITEM_SORT_TAB:
				_key_items(KEY_ENTER)
				return
			_set_item_tab(tk)
			return
	var list := _item_list()
	if _target >= 0:
		_use_item(int(list[_isel]), _members[_target])
		return
	# 0x487b5c: 悬停那一行就是光标行, 同一帧左键刚按下 → 确认 (同确认键)。键盘模式下按左键当帧先清掉 (0x47e7ff), 这里照样生效
	var i := _item_row_at(m)
	if i >= 0 and _itop + i < list.size():
		if _isel != _itop + i:
			Game.play_sound(Game.SFX_UI_SELECT)
			_isel = _itop + i
		_key_items(KEY_ENTER)


## 道具启动事件 (0x48982f → 0x405c21): 先关菜单 (0x47e45a), 事件发起者 = 队长, 播 0x21d, 需要时扣 1 个;
## 事件由 field 在菜单关闭后启动 (pending_event)
var pending_event := -1
var pending_battle := 0   # 诱敌女娃: 菜单关闭后开这场战斗


func _use_event_item(ev: int, iid: int, consume: bool) -> void:
	pending_event = ev
	Game.play_sound(0x21d)
	if consume:
		_consume(iid)
	closed.emit()
	queue_free()


## 神秘果 (3801「随时存档」, 0x48839d): 打开存档画面, 不查禁存标志; 云梦泽 12621 不能用; 真的存了档才扣 1 个 (0x489c73)
func _use_mystery_fruit() -> void:
	if field and int(field.map_id) == 12621:
		Game.play_sound(Game.SFX_UI_ERROR)
		_say("云梦泽莫名的力量,使神秘果无法使用!!")
		return
	Game.play_sound(Game.SFX_UI_OK)
	var sc := SaveLoadScreen.new()
	sc.mode = "save"
	sc.thumb = field.menu_thumb if field else null
	sc.field = field
	add_child(sc)
	await sc.closed
	if sc.saved:
		State.give_item(3801, -1)


## 地图上对队员使用道具 (0x48982f): 全体道具 (scope 1, 0x4899cf) 对每个队员各套一次 0x488ffa, 全部无效才算失败;
## 单人道具先按对象类别 (0xC22, 0x489a43: 车芸 & 4 / 其他人 & 8) 拒绝「此角色无法使用此物品!!」, 再套 0x488ffa;
## 失败「目前不需要恢复!!」(0x4e62a0, 音效 0x20e), 不扣道具; 成功播 0x21d (0x489af8) 并扣 1 个
func _use_item(id: int, m: int) -> void:
	var r := Battle.obj(id)
	var ok := false
	if int(r.get("scope", 0)) == 1:
		for mem in _members:
			ok = _item_effect(mem, r) or ok
	else:
		var tc := int(r.get("target_class", 0))
		if (m == 1 and tc & 0x4) or (m != 1 and tc & 0x8):
			Game.play_sound(Game.SFX_UI_ERROR)
			_say("此角色无法使用此物品!!")
			return
		ok = State.item_level_up(m) if id == 3803 else _item_effect(m, r)
	if not ok:
		Game.play_sound(Game.SFX_UI_ERROR)
		_say("等级已到上限!!" if id == 3803 else "目前不需要恢复!!")  # 0x489abb: 3803 用 0x4e65ac
		return
	_consume(id)
	Game.play_sound(0x21d)
	_say("%s使用了【%s】" % [MEMBER_NAMES.get(m, ""), r.get("name", "")])
	if int(State.items.get(id, 0)) <= 0:
		_target = -1


## 道具对一个队员的效果 (0x488ffa, 记录 = 背包条目 +0xc); 返回是否有效。
## 1. 全体道具 (scope 1) 按对象类别跳过: 车芸 & 4、其他人 & 8
## 2. 永久加值 (加在队员数值上, 原版这些格子含装备加成 — 见 0x461bd8): 生命 / 灵力 / 体力上限 (0xBBA)、
##    攻 防 (fx1[2] [3])、仙攻 仙防 (fx2[1] [2])、速度 (fx2[5]) — 大于 10000 时按 (值 − 10000)% (99 当 100) 算, 算出 0 就按原值加;
##    命中 (fx1[4])、回避 (fx1[5])、仙命中 (fx2[3])、仙回避 (fx2[4])、会心 (0x3EF) 直接加。有任何一项就算有效
## 3. 回复: 生命 fx1[0] / 灵力 fx2[0] / 体力 fx1[1], 同样的百分比规则, 加完不超过上限;
##    「有效」改看回复: 有生命回复就看生命是否未满, 否则依次看灵力、体力 (永久加值的结果被覆盖)
## 4. 状态 (0xC21 = status | status_op << 16): 含 0x10000000 一定有效, 再含 2 就复活; 倒下的人 (HP 0) 不复活就无效
##    注意原版在第 4 步才判无效, 所以对倒下的人用永久加值道具会先加上数值、但道具不扣 — 照原版
func _item_effect(m: int, r: Dictionary) -> bool:
	var d := State.member(m)
	var tc := int(r.get("target_class", 0))
	if int(r.get("scope", 0)) == 1 and ((m == 1 and tc & 0x4) or (m != 1 and tc & 0x8)):
		return false
	var fx1: Array = r.get("fx1", [0, 0, 0, 0, 0, 0])
	var fx2: Array = r.get("fx2", [0, 0, 0, 0, 0, 0, 0])
	var eff := false
	for kv in [["hp_max", int(r.get("hp", 0))], ["mp_max", int(r.get("mp", 0))], ["sp_max", int(r.get("sp", 0))],
			["hit", int(fx1[4]) if int(fx1[4]) else int(r.get("hit", 0))],
			["eva", int(fx1[5]) if int(fx1[5]) else int(r.get("eva", 0))],
			["mhit", int(fx2[3]) if int(fx2[3]) else int(r.get("mhit", 0))],
			["meva", int(fx2[4]) if int(fx2[4]) else int(r.get("meva", 0))],
			["crit", int(r.get("crit", 0))]]:
		if int(kv[1]) > 0:
			d[kv[0]] = int(d.get(kv[0], 0)) + int(kv[1])
			eff = true
	var cur := State.member_stats(m)
	for kv in [["atk", int(fx1[2])], ["def", int(fx1[3])], ["matk", int(fx2[1])], ["mdef", int(fx2[2])], ["spd", int(fx2[5])]]:
		var v: int = kv[1]
		if v <= 0:
			continue
		d[kv[0]] = int(d.get(kv[0], 0)) + _item_amount(v, int(cur[kv[0]]))
		eff = true
	# 神兵令：全体蓄劲值全满（juji_gain）。以前地图菜单完全没处理这个字段，所以只扣道具。
	var jj := int(r.get("juji_gain", 0))
	if jj > 0 and int(d.get("juji", 0)) < 100:
		d.juji = mini(100, int(d.get("juji", 0)) + jj)
		eff = true
	var hp := 0
	var mp := 0
	var sp := 0
	if int(fx1[0]) > 0:
		hp = _item_amount(int(fx1[0]), int(d.hp_max))
		eff = int(d.hp) != int(d.hp_max)
	if int(fx2[0]) > 0:
		mp = _item_amount(int(fx2[0]), int(d.mp_max))
		if not eff:
			eff = int(d.mp) != int(d.mp_max)
	if int(fx1[1]) > 0:
		sp = _item_amount(int(fx1[1]), int(d.sp_max))
		if not eff:
			eff = int(d.sp) != int(d.sp_max)
	var smask := int(r.get("status", 0)) & 0x0BFC
	var revive := int(r.get("status", 0)) & 0x2
	var sop := int(r.get("status_op", 0))
	var dead := int(d.hp) <= 0
	# 解除类状态药 (status_op 0x1000 / 0x4000)：真正清掉地图状态位，而不是只看一眼 status 字段。
	# 以前 State.member 根本没有 status，所以这些药只会扣道具、提示使用了，状态一个都没解。
	if sop & 0x5000:
		var cleared := State.clear_status(m, smask)
		if cleared:
			eff = true
		if revive and dead:
			d.hp = maxi(int(d.hp), 1)
			dead = false
			eff = true
	# 只有 status 字段本身带 0x10000000 才是「无条件生效」；不能拿 status_op<<16 后的 st 去判，
	# 否则所有 0x1000 解除药都会被当成无条件生效，没状态也照样扣药。
	if int(r.get("status", 0)) & 0x10000000:
		eff = true
		if revive and dead:
			dead = false
			d.hp = maxi(int(d.hp), 1)
	if not eff or dead:
		return false
	d.hp = mini(int(d.hp) + hp, int(d.hp_max))
	d.mp = mini(int(d.mp) + mp, int(d.mp_max))
	d.sp = mini(int(d.sp) + sp, int(d.sp_max))
	return true


## 0x488ffa 的数值: 大于 10000 = 底数的 (值 − 10000)% (正好 99 当 100), 算出 0 就用原值; 否则就是原值
static func _item_amount(v: int, base: int) -> int:
	if v > 10000:
		var p := v - 10000
		if p == 99:
			p = 100
		var inc := base * p / 100
		if inc != 0:
			return inc
	return v


# ---------------- 装备 ----------------

func _equip_of(m: int) -> Array:
	var eq: Array = State.equip.get(m, [])
	while eq.size() < 8:
		eq.append(0)
	State.equip[m] = eq
	return eq


func _candidates(m: int, slot: int) -> Array:
	var sub: int = SLOTS[slot][1]
	var bit := 1 << (m - 1)
	var out: Array = []
	for it in State.items:
		var r := Battle.obj(int(it))
		if int(State.items[it]) > 0 and int(r.get("sub", 0)) == sub and int(r.get("users", 7)) & bit:
			out.append(int(it))
	out.append(0)   # 0 = 卸下: 原版列在最后一行「无」(0x481654, 总行数 = 件数 + 1, 0x4807a9)
	return out


## 装备页: 立绘面板 0x4816cf(62,70): 名字 (+41,+14) 等级「%2d」(+210,+14)「级」(+230,+14), 左右箭头 0082 第 7/6 帧 (+20/+250,+14);
##   生命 / 灵力 / 体力: 标签 (+163, +72/116/160), 数值「%d/%-4d」(+195, +90/134/178), 图标 0266 (+170, +100/143/187), 条 (+183, +98/142/186);
##   累计经验值 (+163,+202) 数值 (+175,+220); 攻击 / 防御 / 速度 (+35, +310/332/354), 仙攻 / 仙防 (+160, +310/332) 「      %-4d」
## 装备栏 0x480a04(360,70): 标题「角色所有装备」(+52,+13); 第 k 栏名称 (+62, +58+46k), 选中 (+47, +50+46k, 155×32)
## 可换装备 0x480ea9(355,272): 标题「目前装备」+栏位 12px (+60,+5), 当前装备名 16px (+70,+20), 第 i 行 名字 12px (+15, +52+25i) 数量「%2d」12px (+170),
##   一屏 6 行 (0x4807aa), 末行「无」; 选中框 0x4816bc (+2, +40+25i, 200×26) 白色 alpha 0x32
func _draw_equip() -> void:
	var m: int = _members[_who]
	var p := Vector2(lerpf(-200, 62, _slide(0)), 70)
	_img(EQUIP_UI % (m - 1), p)
	var d := State.member(m)
	var cur := State.member_stats(m)
	if _members.size() > 1:
		_img(EQUIP_UI % 7, p + Vector2(20, 14))
		_img(EQUIP_UI % 6, p + Vector2(250, 14))
	_text(MEMBER_NAMES.get(m, ""), p + Vector2(41, 14), 16, DARK_COL)
	_text("%2d" % int(d.lv), p + Vector2(210, 14), 16)
	_text("级", p + Vector2(230, 14), 16, DARK_COL)
	var rows := [["生命:", int(d.hp), int(cur.hp_max), 0 if m == 1 else 1, 17 if m == 1 else 18],
		["灵力:", int(d.mp), int(cur.mp_max), 2, 19], ["体力:", int(d.sp), int(cur.sp_max), 3, 20]]
	for i in 3:
		var r: Array = rows[i]
		var dy := 44 * i
		_text(str(r[0]), p + Vector2(163, 72 + dy), 14, DARK_COL)
		_text("%d/%-4d" % [r[1], r[2]], p + Vector2(195, 90 + dy), 12)
		_img(ICON3 % int(r[3]), p + Vector2(170, 100 + dy) - ICON3_PC)
		_img(EL % 16, p + Vector2(183, 98 + dy))
		var bar := tex(EL % int(r[4]))
		var w := 80.0 * float(r[1]) / maxf(float(r[2]), 1.0)
		if bar and w > 0:
			_c.draw_texture_rect_region(bar, Rect2(p + Vector2(183, 98 + dy), Vector2(w, 8)), Rect2(0, 0, w, 8))
	_text("累计经验值:", p + Vector2(163, 202), 12, DARK_COL)
	_text("%d" % int(d.exp), p + Vector2(175, 220), 12)
	_draw_artifact_exp(m, p)
	var nxt := cur
	var eq := _equip_of(m)
	var stats := [["攻击:", "atk", 35, 310], ["防御:", "def", 35, 332], ["速度:", "spd", 35, 354],
		["仙攻:", "matk", 160, 310], ["仙防:", "mdef", 160, 332]]
	for st in stats:
		var at := p + Vector2(float(st[2]), float(st[3]))
		_text(str(st[0]), at, 14, DARK_COL)
		_text("      %-4d" % int(cur[st[1]]), at + Vector2(0, 1), 14)
	if _choose:
		_draw_equip_preview(m, p)
	# 装备栏
	var s2 := Vector2(lerpf(640, 360, _slide(0)), 70)
	_img(EQUIP_UI % 3, s2)
	_text("角色所有装备", s2 + Vector2(52, 13), 16, DARK_COL)
	for k in 6:
		if k == _slot:
			_c.draw_rect(Rect2(s2 + Vector2(47, 50 + 46 * k), Vector2(155, 32)), Color(1, 1, 1, 0x64 / 255.0))
		var id := int(eq[k])
		_text("%-10s" % (str(Battle.obj(id).get("name", "")) if id else ""), s2 + Vector2(62, 58 + 46 * k), 16)
	var b := Vector2(62, lerpf(600, 478, _slide(0)))
	_img(ITEM_UI % 1, b)
	var sel_id := int(eq[_slot])
	if _choose:
		var cc: Array = _candidates(m, _slot)
		sel_id = int(cc[_csel])
	if sel_id:
		_draw_note(Battle.obj(sel_id), b)
	if _choose:
		var l := Vector2(355, 272)
		_img(EQUIP_UI % 4, l)
		_text("目前装备" + str(SLOTS[_slot][0]), l + Vector2(60, 5), 12, DARK_COL)
		var curid := int(eq[_slot])
		_text(str(Battle.obj(curid).get("name", "")) if curid else "（无）", l + Vector2(70, 20), 16)
		var c2: Array = _candidates(m, _slot)
		for i in mini(c2.size() - _ctop, EQ_ROWS):
			if _ctop + i == _csel:
				_c.draw_rect(Rect2(l + Vector2(2, 40 + 25 * i), Vector2(200, 26)), Color(1, 1, 1, 0x32 / 255.0))
			var id2 := int(c2[_ctop + i])
			_text(str(Battle.obj(id2).get("name", "")) if id2 else "无", l + Vector2(15, 52 + 25 * i), 12)
			if id2:
				_text("%2d" % int(State.items[id2]), l + Vector2(170, 52 + 25 * i), 12)


const EQ_ROWS := 6
const PREVIEW_STATS := ["atk", "def", "spd", "matk", "mdef"]
const PREVIEW_UP := Color8(44, 141, 245)    # 调色板 17 [0xa84c82] (静态表 0x4e4818 第 17 项, 0x473968 转 RGB565)
const PREVIEW_DOWN := Color8(229, 69, 16)   # 调色板 16 [0xa84c80]


## 换装备预览 (0x48202d, 只在可换装备清单 [0xc70dc0] = 2 时由 0x48092c 调用, 不分栏位): 候选和这一栏现有装备编号相同 (记录 +0x60) 整个不画;
## 否则 新值 = 队员现值 − 现有装备 + 候选 (攻 / 防 / 速 / 仙攻 / 仙防 五项), 返回有变化的项 {键: [现值, 新值]}
func _equip_preview(m: int, slot: int, id: int) -> Dictionary:
	var eq := _equip_of(m)
	var old := int(eq[slot])
	if old == id:
		return {}
	var cur := State.member_stats(m)
	eq[slot] = id
	var nxt := State.member_stats(m)
	eq[slot] = old
	var out := {}
	for k in PREVIEW_STATS:
		if int(nxt[k]) != int(cur[k]):
			out[k] = [int(cur[k]), int(nxt[k])]
	return out


## 画法 (0x48202d(队员, 面板 x + 0x5f, 面板 y + 0x136)): 攻 / 防 / 速 在 (x, y + 22k), 仙攻 / 仙防 在 (x + 0x7d, y + 22k);
## 升: 色 17、箭头 ACT 9068 动作 0; 降: 色 16、动作 1。字「  %4d」(新值) 同色画在 (x+4, y+1) 和 (x+5, y+1), 箭头 0x46ab27 画在 (x−4, y−9)
func _draw_equip_preview(m: int, p: Vector2) -> void:
	var c: Array = _candidates(m, _slot)
	if _csel >= c.size():
		return
	var pv := _equip_preview(m, _slot, int(c[_csel]))
	var o := p + Vector2(0x5f, 0x136)
	for i in PREVIEW_STATS.size():
		var k: String = PREVIEW_STATS[i]
		if not pv.has(k):
			continue
		var at := o + (Vector2(0, 22 * i) if i < 3 else Vector2(0x7d, 22 * (i - 3)))
		var up: bool = int(pv[k][1]) > int(pv[k][0])
		var col := PREVIEW_UP if up else PREVIEW_DOWN
		var s := "  %4d" % int(pv[k][1])
		_text(s, at + Vector2(4, 1), 14, col, Color(0, 0, 0, 0))
		_text(s, at + Vector2(5, 1), 14, col, Color(0, 0, 0, 0))
		UiAct.draw(_c, 9068, 0 if up else 1, 0, at + Vector2(-4, -9))


## 法宝修练 (画在立绘面板上): 装备栏光标在法宝栏 (第 5 / 6 栏) 且装着可修练法宝 (0x480c72), 或换装备时选中的是法宝 (0x4811a7);
##   「法宝等级:」14px (+163,+242), 等级 (记录 +0x12) 12px (+243,+242);「经验值:」14px (+163,+267),「%d/%d」12px (+198,+287) =
##   修练值 (+0x14) / 下一级门槛 (+0x18, 0x4034e5; 满级时不再更新, 修练值等于它)。换装备时选中不能修练的法宝: 等级「1」、经验值「0」(+223,+267) (0x4813ac)
func _draw_artifact_exp(m: int, p: Vector2) -> void:
	var id := 0
	var any := false   # 换装备列表里的法宝, 不能修练也显示
	if _choose:
		var c: Array = _candidates(m, _slot)
		if _csel < c.size() and int(c[_csel]) and int(SLOTS[_slot][1]) == 207:
			id = int(c[_csel])
			any = true
	elif _slot >= 4:
		id = int(_equip_of(m)[_slot])
	if not id or not (any or State.artifact_refinable(id)):
		return
	_text("法宝等级:", p + Vector2(163, 242), 14, DARK_COL)
	_text("经验值:", p + Vector2(163, 267), 14, DARK_COL)
	if not State.artifact_refinable(id):
		_text("1", p + Vector2(243, 242), 12)
		_text("0", p + Vector2(223, 267), 12)
		return
	var lv := State.artifact_level(id)
	var rows: Array = Battle.db.get("refine", {}).get(str(id), [])
	var nxt := int(rows[lv][0]) if lv < 5 and lv < rows.size() else int(rows[lv - 1][0])
	_text("%d" % lv, p + Vector2(243, 242), 12)
	_text("%d/%d" % [int(State.artifact_exp.get(id, 0)), nxt], p + Vector2(198, 287), 12)


func _key_equip(k: int) -> void:
	var m: int = _members[_who]
	if _choose:
		var c: Array = _candidates(m, _slot)
		if k == KEY_DOWN:
			_csel = mini(_csel + 1, c.size() - 1)
		elif k == KEY_UP:
			_csel = maxi(_csel - 1, 0)
		elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_do_equip(m, _slot, int(c[_csel]))
		_ctop = clampi(_ctop, _csel - EQ_ROWS + 1, _csel)
		return
	if k == KEY_DOWN:
		_slot = (_slot + 1) % 6
		Game.play_sound(Game.SFX_UI_SELECT)
	elif k == KEY_UP:
		_slot = (_slot + 5) % 6
		Game.play_sound(Game.SFX_UI_SELECT)
	elif k in [KEY_LEFT, KEY_RIGHT]:
		# 0x4804d9 / 0x48051c: ← → 播 0x201, 队员 −1 / +1 到头为止 (不循环; 以前循环、播翻页音效)
		_who = clampi(_who + (1 if k == KEY_RIGHT else -1), 0, _members.size() - 1)
		Game.play_sound(Game.SFX_UI_SELECT)
	elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_choose = true
		_csel = 0
		_ctop = 0
		Game.play_sound(0x1fe)   # 0x480743: 进可换装备播 0x1fe (以前播 0x200)
		_equip_sort()


## 装备页左键 (悬停见 _page_hover): 悬停的行就是光标行, 同一帧左键刚按下 → 确认 (状态 2 换装 0x4803c8、状态 1 进可换装备 0x4806f8);
## 立绘面板的左右箭头是按住连发, 在 _page_hover 里处理
func _click_equip(m: Vector2) -> void:
	if _choose:
		var i := _eq_list_at(m)
		var c: Array = _candidates(_members[_who], _slot)
		if i >= 0 and i < c.size() and _ctop + i < c.size():
			if _csel != _ctop + i:
				Game.play_sound(Game.SFX_UI_SELECT)
				_csel = _ctop + i
			_key_equip(KEY_ENTER)
		return
	var k := _eq_slot_at(m)
	if k >= 0:
		if _slot != k:
			Game.play_sound(Game.SFX_UI_SELECT)
			_slot = k
		_key_equip(KEY_ENTER)


## 装备页的工作表 0xc70600 接回背包并按编号排序 (0x4825b5): 开装备页 (0x47e985 → 0x4802d4)、进可换装备清单 (0x480773)、
## 清单取消 (0x480814 → 0x4802d4)。卸下的旧装备先进工作表 (0x482503 类型 1 = 新得到), 所以回背包后在新品页
func _equip_sort() -> void:
	if not State.is_swd4():
		Bag.sort()


## 换装备 (0x461bd8 / 0x461da9): 旧装备回背包, 新装备从背包取出
func _do_equip(m: int, slot: int, id: int) -> void:
	var eq := _equip_of(m)
	var old := int(eq[slot])
	if old == id:
		_choose = false
		return
	if id and slot >= 4 and int(eq[9 - slot]) == id and int(State.items.get(id, 0)) < 1:
		_say("已经装备了这件法宝")
		return
	if old:
		State.give_item(old, 1)
	if id:
		State.give_item(id, -1)
	eq[slot] = id
	Game.play_sound(524)
	_choose = false


# ---------------- 系统 (0x48a51e 输入 / 0x48a9e5 绘制; re/verify_save.md §1) ----------------
## 右上角 4 个页签图标: 存档 / 读档 / 设定 / 离开 (原版没有「回标题」); 第一次点只选中, 再点一次 = 确认

const SYS_TAB := "ui/all_sys/0086_000_主介面系统/%03d.png"
const SYS_TIPS := ["存档", "读档", "设定", "离开"]
var _sys_quit := false      # 「确定要离开吗?」确认框

const QUIT_OPTS: = ["离开游戏.", "回主菜单.", "取消."]
var _sys_set := false       # 设定面板 (子状态 3)
var _set_row := 0
var _sys_qsel := 0
var _sys_bounce := 0.0


func _sys_tab_at(m: Vector2) -> int:
	# 命中区左边界不随 i 增加 (原版 bug, 和记载页一样): [450,476) [476,511) [511,546) [546,581)
	if m.y < 6 or m.y >= 38 or m.x < 450:
		return -1
	for i in 4:
		if m.x < 476 + 35 * i:
			return i
	return -1


func _draw_system() -> void:
	if not _sys_quit and not _sys_set:   # 进入子画面后弹跳停住
		_sys_bounce += get_process_delta_time() * 35.0
	var y := UiAct.bounce(8, int(_sys_bounce))   # 0x489f04
	for i in 4:
		if i != _ssel:
			_img(SYS_TAB % (i + 4), Vector2(450 + 35 * i, 6))
	_img(SYS_TAB % (_ssel + 8), Vector2(450 + 35 * _ssel, y))
	var hv := -1 if Game.kb_mode else _sys_tab_at(mouse())   # 0x48a55a: 键盘模式时不看鼠标
	_text(SYS_TIPS[hv if hv >= 0 else _ssel], Vector2(60, 565), 20, Color8(89, 63, 32))
	if _sys_set:
		_draw_settings()
	if _sys_quit:

		var r: = Rect2(144, 88, 512, 108)
		Dialog.draw_nine(_c, tex(Dialog.SKIN), r)
		var f2: Font = Game.font_body
		_c.draw_string(f2, Vector2(160, 124), "确定要离开吗?", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.BLACK)
		_c.draw_string(f2, Vector2(159, 123), "确定要离开吗?", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		for k in QUIT_OPTS.size():
			var rr: = _sys_quit_rect(k)
			if k == _sys_qsel and tex(Dialog.BAR):
				_c.draw_texture_rect(tex(Dialog.BAR), Rect2(rr.position.x - 4, rr.position.y, rr.size.x + 8, rr.size.y), false, Color(1, 1, 1, 120 / 255.0))
			_c.draw_string(f2, Vector2(rr.position.x + 1, rr.position.y + 22), QUIT_OPTS[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.BLACK)
			_c.draw_string(f2, Vector2(rr.position.x, rr.position.y + 21), QUIT_OPTS[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)


# ---- 设定面板 (0x48aa7b; re/verify_save.md §1.5) ----
## 面板 0086/001 (487×441) 画在 (100,70), 6 行行距 66: 3 条滑杆 (文字速度 / 音乐 / 音效) + 3 个二选一开关
## 后 3 个开关按原版代码的用法 (0x477d28 / 0x47a3f6): 场景特效 开/关 ([0xbcf448]=0 才更新绘制特效列表 0x48fc24),
## 第 5 项「任务更新提示」开/关 = 旗标 38 (关 → 置位, 剧情脚本里 282 处 if_flag_goto 38 跳过「任务更新」提示框;
## 原版在进地图 0x4688cf 和关系统页 0x489f91 时同步), 镜头模式 模式二 = 鼠标到屏幕左右边缘 (x<10 / x>790) 时每帧转 2°
const SET_ROWS := [["text_speed", "慢", "快"], ["music", "小", "大"], ["sfx", "小", "大"],
	["effects", "开", "关"], ["quest_tip", "开", "关"], ["cam_mode", "模式一", "模式二"]]
const SET_TRACK := Rect2(272, 0, 218, 14)


static func setting(key: String) -> float:
	match key:
		"music", "sfx":
			return float(Game.get_setting("audio", key, 0.8))
		"text_speed":
			return float(Game.get_setting("ui", key, 0.4))
	return float(Game.get_setting("ui", key, 0))


static func set_setting(key: String, v: float) -> void:
	Game.set_setting("audio" if key in ["music", "sfx"] else "ui", key, v)
	if key == "quest_tip":
		sync_quest_tip()


static func sync_quest_tip() -> void:
	State.set_flag(38, int(setting("quest_tip")) == 1)


func _set_row_y(i: int) -> float:
	return 70 + 53 + 66 * i


func _draw_settings() -> void:
	_img(SYS_TAB % 1, Vector2(100, 70))
	_text("轩辕剑外传 苍之涛 V1.04", Vector2(250, 70), 16, Color8(89, 63, 32))
	_text("设定后请按Esc离开", Vector2(400, 490), 16, Color8(89, 63, 32))
	for i in 6:
		var y := _set_row_y(i)
		var r: Array = SET_ROWS[i]
		var v := setting(str(r[0]))
		if i < 3:
			var bar := tex("ui/all_sys/0253_000_设定滑轨棒/000.png")
			var w := SET_TRACK.size.x * clampf(v, 0.0, 1.0)
			if bar and w > 0:
				_c.draw_texture_rect_region(bar, Rect2(SET_TRACK.position.x, y - 7, w, 14), Rect2(0, 0, bar.get_width() * w / SET_TRACK.size.x, bar.get_height()))
			_text(str(r[1]), Vector2(248, y - 8), 16)
			_text(str(r[2]), Vector2(496, y - 8), 16)
		else:
			_img(SYS_TAB % 3, Vector2(254 + 90 * int(v), y - 6))
			_text(str(r[1]), Vector2(270, y - 8), 16)
			_text(str(r[2]), Vector2(360, y - 8), 16)
		if i == _set_row:
			_img(SYS_TAB % 2, Vector2(130, y - 7))


func _key_settings(k: int) -> void:
	var r: Array = SET_ROWS[_set_row]
	var key := str(r[0])
	if k == KEY_DOWN:
		_set_row = (_set_row + 1) % 6
		Game.play_sound(Game.SFX_UI_SELECT)
	elif k == KEY_UP:
		_set_row = (_set_row + 5) % 6
		Game.play_sound(Game.SFX_UI_SELECT)
	elif k in [KEY_LEFT, KEY_RIGHT]:
		var d := -1 if k == KEY_LEFT else 1
		if _set_row < 3:
			set_setting(key, clampf(snappedf(setting(key) + 0.1 * d, 0.05), 0.0, 1.0))
		else:
			set_setting(key, 0 if d < 0 else 1)
		Game.play_sound(Game.SFX_UI_SELECT)


func _click_settings(m: Vector2) -> void:
	for i in 6:
		var y := _set_row_y(i)
		if absf(m.y - y) > 16:
			continue
		_set_row = i
		var key := str(SET_ROWS[i][0])
		if i < 3 and m.x >= SET_TRACK.position.x - 10 and m.x <= SET_TRACK.end.x + 10:
			set_setting(key, clampf((m.x - SET_TRACK.position.x) / SET_TRACK.size.x, 0.0, 1.0))
			Game.play_sound(Game.SFX_UI_SELECT)
		elif i >= 3:
			for v in 2:
				if absf(m.x - (260 + 90 * v)) < 30:
					set_setting(key, v)
					Game.play_sound(Game.SFX_UI_SELECT)


func _sys_quit_rect(k: int) -> Rect2:

	var x: = 160.0
	for j in k:
		x += 20.0 * str(QUIT_OPTS[j]).length() + 24.0
	return Rect2(x - 4, 152, 20.0 * str(QUIT_OPTS[k]).length() + 8, 28)


func _key_system(k: int) -> void:
	if _sys_set:
		_key_settings(k)
		return
	if _sys_quit:
		if k in [KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			Game.kb_mode = true   # 选项输入 0x465656: 方向 / 确认置键盘模式
		if k in [KEY_LEFT, KEY_UP]:   # [懒人补丁] 三选项: 左右键逐项移动 (不循环)
			_sys_qsel = maxi(_sys_qsel - 1, 0)
			Game.play_sound(0x201)
		elif k in [KEY_RIGHT, KEY_DOWN]:
			_sys_qsel = mini(_sys_qsel + 1, QUIT_OPTS.size() - 1)
			Game.play_sound(0x201)
		elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_sys_quit_pick(_sys_qsel)
		return
	if k == KEY_RIGHT:
		_ssel = (_ssel + 1) % 4
		Game.play_sound(Game.SFX_UI_SELECT)
	elif k == KEY_LEFT:
		_ssel = (_ssel + 3) % 4
		Game.play_sound(Game.SFX_UI_SELECT)
	elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_sys_confirm()


func _click_system(m: Vector2) -> void:
	if _sys_set:
		_click_settings(m)
		return
	if _sys_quit:
		for k in QUIT_OPTS.size():
			if _sys_quit_rect(k).has_point(m):
				_sys_quit_pick(k)
		return
	var i := _sys_tab_at(m)
	if i < 0:
		return
	if i == _ssel:
		_sys_confirm()
		return
	Game.play_sound(Game.SFX_UI_SELECT)
	_ssel = i


func _sys_quit_pick(k: int) -> void:
	Game.play_sound(Game.SFX_UI_OK)
	_sys_quit = false
	k = Game.take_answer(k)   # 0x46559d: 有「已取消」标记时当成 −1 (回到系统页)
	Game.cancel_lock = 0      # 0x48a6bc: 回答之后清 0
	if k == 0:
		if OS.get_cmdline_user_args().has("--autoplay"):
			print("AP QUIT via system menu %s" % str(get_stack()))
		get_tree().quit()
	elif k == 1:
		_back_to_title()



func _back_to_title() -> void :
	Engine.time_scale = 1.0
	if field:
		field.busy = false
	get_tree().change_scene_to_file.call_deferred("res://scenes/title.tscn")


func _sys_confirm() -> void:
	match _ssel:
		0:
			# 禁存地图 (MAPS.DAT seg5 flags & 0x10, 基本是迷宫和山路)
			if field and int(field.map_info.get("flags", 0)) & 0x10:
				Game.play_sound(Game.SFX_UI_ERROR)
				_say("现在不能存档!!")
				return
			Game.play_sound(Game.SFX_UI_OK)
			_sys_screen("save")
		1:
			Game.play_sound(Game.SFX_UI_OK)
			_sys_screen("load")
		2:
			Game.play_sound(Game.SFX_UI_OK)
			_sys_set = true
			_set_row = 0
		3:
			Game.play_sound(Game.SFX_UI_OK)
			_sys_quit = true
			_sys_qsel = 0
			Game.cancel_lock = 1   # 0x48a866: 显示「确定要离开吗?」前置 1


func _sys_screen(mode: String) -> void:
	var s := SaveLoadScreen.new()
	s.mode = mode
	s.thumb = field.menu_thumb if field else null   # 用打开菜单前截的场景画面
	s.field = field
	add_child(s)
	var loaded: bool = await s.closed
	if loaded:
		get_tree().change_scene_to_file("res://scenes/field.tscn")
