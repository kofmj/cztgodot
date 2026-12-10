class_name GameProfiles
## 同一个程序里的几部游戏 (启动时选择, 进去之后整局只跑这一部)。
## 每部游戏各自的: 标题场景、存档 / 工坊 / 认识度的子目录、素材包目录、设置里记原版目录和提取目录的节。
## 苍之涛沿用最早的路径 (子目录为空 = user:// 根下的 saves / mods / fame.json, 包在 packs/, 设置节 [paths]),
## 老玩家的存档、mod、设置都不用迁移。
##   ready = false: 还没做到能玩, 选择画面默认不列 (调试 --wip-games 才列)
##   features: 这部游戏已经按它自己的原版逆向、可以打开的系统 (没列的一律关掉, 不拿别的游戏的逻辑硬套):
##     battle 战斗 (含遇敌、战斗数据库预读), npc_ai 地图 NPC AI 脚本, mods 创意工坊,
##     tex_swaps 按 ACT 换贴图 (苍之涛 MAPS.DAT 第 18 段; 黑龙第 19 段, 第 18 段是文本表), faces 人物表情 (set_expression)

const DEFAULT := "czt"

const LIST := [
	{
		"id": "czt",
		"name": "轩辕剑外传·苍之涛",
		"title_scene": "res://scenes/title.tscn",
		"user_sub": "",
		"packs_sub": "packs",
		"paths_section": "paths",
		"ready": true,
		"features": ["battle", "npc_ai", "mods", "tex_swaps", "faces"],
		"walk_pose": 4, "run_pose": 12,   # 0x47c111: 走 4 / 跑 12 (世界地图也用 12)
	},
	{
		"id": "swd4",
		"name": "轩辕剑肆·黑龙舞兮云飞扬",
		"title_scene": "res://scenes/title_swd4.tscn",
		"user_sub": "swd4",
		"packs_sub": "packs_swd4",
		"paths_section": "paths_swd4",
		"original_exe": "SWD4.exe",   # 验证正版 (Game.check_game_dir): 有这个程序 + 下面的资源文件夹 (不分大小写)
		"original_dirs": ["Act", "Map", "Model", "Music", "Tex", "Video"],
		"extract_version": "swd4-4",   # 本机提取规则版本, 同 tools/extractor.py 的 'swd4-%d' % VERSION_SWD4 (苍之涛的 Game.EXTRACT_VERSION 不跟着改)
		"screen": [640, 480],   # 原版分辨率 640×480 (标题 / 存档 / 对白等界面坐标都按它; 0x86 set_camera_fov 视口 640×480)
		"ready": true,
		"features": ["npc_ai", "battle", "faces", "tex_swaps", "mods"],   # 已按黑龙逆向: 地图 NPC AI (0x4011a0); 战斗 (BattleSwd4, 0x4505f0 起); 表情 (0x4142f9 / 0x496d13); 换贴图 (0x408c20 / 0x496bb2); mods 创意工坊 (黑龙专用数据见 ModSwd4, user://swd4/mods, 设置节 [mods_swd4])
		"face_slot": 5,                             # 表情换材质表第 5 格, 不看 ACT (0x496d27; 苍之涛 0x46b39b 按 ACT 选 4 / 5 / 6)
		"tex_swaps_file": "game/tex_swaps.json",    # MAPS.DAT 第 19 段 (0x406ac7 → [0x52e700]), tools/export_tex_swaps.py 导出到提取目录
		# 小地图 (对象 0xac3c20, 进图 0x4915a7, 绘制 0x4a9a18 + 0x4aacf0; 对照苍之涛 0xa83b30 / 0x4680af / 0x478530)
		"minimap": {
			"rect": [10, 10, 150, 150],   # 0x4916a1, 苍之涛 (10,30)–(160,170)
			"act": 9082,                  # 0269_000_小地图: 外框 0 / 齿轮 1 / 指针 2 (0x4963a0)
			"frame_off": [-15, -10],
			"gear_off": [66, 186], "needle_off": [66, 186],
			"needle_base": 360.0,         # 指针角度 = 360 − 偏航 (苍之涛 180 − 偏航)
			"buttons": false,             # 没有隐藏 / 半透明 / 回正三个按钮 (输入 0x4ad15c–0x4ad3d5)
			"floors": false,              # 永远取动作 1, 不响应 set_floor (0x491613)
			"flag_block": false,          # 不看旗标 45 (0x4a9a2b–0x4a9a60)
			"scroll": {13030: [120, 0], 13051: [50, 0], 13060: [280, 0]},   # 0x491643
		},
		"npc_ai_wait_latch": true,   # 地图 NPC AI 0x10 等完不清 0x8000 位 (0x40157f), 见 field._npc_ai
		"fade_yield": true,   # 事件 0x35 fade 前后各多让出 1 帧 (0x410988 / 0x410b33)
		"walk_pose": 8, "run_pose": 16,   # SWD4.exe 0x4aedd4 / 0x4aee0d: 走 8 / 跑 16 (世界地图 0x4aee73 也用 16)
		# 停下后的待机小动作 (0x4af443–0x4af4ff): 计数初值 / 走动时 1000 (0x4aedbc), 播完后 200 (0x4af47c), 表 0x52ab70 (field._idle_tick)
		"idle": {"first": 1000, "next": 200, "poses": [94, 98, 99, 128, 160]},
		"vehicle_acts": [50, 51],   # 载具: 世界地图旗标 6 → ACT 50, 旗标 7 → ACT 51 (change_map 0x491855, 见 field._apply_vehicle); 速度 16 (0x4aef14)
		"eye_rise": 1400.0,         # 地图标志 0x100 (12105 多毛国) 固定机位眼睛 = 主角 y + [0x512e38] (0x411858 / 0x491c65 / 0x4af159)
		# 对白窗口 (talk_render 0x48a070 / add_talkmsg 0x48bfd0, 对照苍之涛 0x463be8 / 0x464be7); 没写的项沿用苍之涛
		"dialog": {
			"skin": "ui/all_sys/0139_公用_九公格/000.png",   # 0x0a 写 ACT 9002 (0x40ace1)
			"border": false,           # 0x2 纯色底分支不画边框图 (0x48a902 → 0x48a941)
			"center_tex": true,        # 九宫格中心格是纹理, 染 0x96FFFFFF, 起点 x+2 (0x48da52–0x48da6e)
			"center_dx": 2.0,
			"arrow": [9003, 8],        # 翻页箭头 (0x48ad05), 苍之涛 9019 / 16
			"inset": [15, 15],         # 0x0a 的文字内缩 (0x40aec3), 苍之涛 (15, 10)
			"palette": {8: [245, 245, 75]},   # %C8 (调色板 0x529b84)
			"caption": "plate",        # 名字栏: ACT 9002 动作 9 名牌拉伸到 (−15, −34), (字节数×9+20, 40), 染 alpha 150; 名字在 (0, −22) (0x48bb8b → 0x48f470)
			"snd_move": 0x12e, "snd_cancel": 0x130,   # 选项输入 0x48d380
			"cancel_lock_on": 1,       # 取消 = 选第 0 项并确认的条件: [0xa35bb8] == 1 (0x48d6cc); 苍之涛 [0x9f2e90] == 0
			# 0x4000 (宽高以字/行计) 优先于 0x2000 (头顶锚定): 建窗口 0x48c6f3 先按 0x4000 定宽高, 宽 0 时 0x48f0b0 量第一行字节数
			# (不算 % 控制码和选项后的「.」, 句尾空格算); 0x2000 只管锚定 (0x48c81e)。苍之涛没有这段 (未逆向), 仍按旧规则
			"units_over_head": true,
		},
	},
]


static func find(id: String) -> Dictionary:
	for p in LIST:
		if p.id == id:
			return p
	return {}


## 选择画面列出的游戏: 做好的; 调试 --wip-games 时连没做好的一起列
static func selectable() -> Array:
	var wip := OS.get_cmdline_user_args().has("--wip-games")
	return LIST.filter(func(p): return bool(p.ready) or wip)
