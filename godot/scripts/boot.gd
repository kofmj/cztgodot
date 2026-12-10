extends Node
## 便携模式入口 + 补丁 pck 叠加 (autoload: Boot, 排在 Game 之前 —— Game/Mods._ready 一到就要读设置和扫 Mod)。
## 逻辑全在 Portable 类 (见该类的说明; 第三方补丁替换 game/mod_manager 字节码也不影响):
##   1. settings 双向同步 (见 sync_settings)。
##   2. 自动补 settings 的 paths/game_dir = 程序旁的 orig (补丁版 game.gd 没有 orig 回退)。
## 存档/认识度由 state/fame 直接经 Portable 写便携目录; Mod 目录由发行流水线注入的
## mod_manager.gdc (ROOT 经 Portable.path_in, 见 tools/make_portable_mods.py) 直接指到
## <程序目录>/userdata/mods —— 引擎原生路径, 不再需要目录联接。
## 非便携 (旁边没有 orig/) 时全部是空操作。
##
## 补丁 pck (见 _load_patches): 本类必须留在主 pck 里, 且是**第一个** autoload ——
## 它执行时 Game/State/Mods/Pad 都还没实例化, 此刻叠加的 pck 才会被后面全部用上。

const PATCH_DIR := "patches"   # <程序目录>/patches/*.pck, 按文件名排序叠加 (后者覆盖前者)


## 必须在 autoload 脚本被 load 之前挂载: 试过 _ready (太晚) 和 _enter_tree (场景脚本能覆盖,
## autoload 仍不能) —— 说明引擎在 add_child 之前就把整批 autoload 脚本 load 了。_init 是
## Boot.new() 时执行, 若引擎是「逐个 load→instantiate→add_child」则它早于 Game 的 load。
func _init() -> void:
	_load_patches()


func _ready() -> void:
	Portable.sync_settings()
	Portable.heal_game_dir()


## 叠加 <程序目录>/patches/*.pck。补丁只替换脚本字节码, 不动主 pck:
## 上游更新时换掉 czt.pck 即可, patches 目录原样留着继续生效 (补丁与主 pck 版本无关)。
func _load_patches() -> void:
	# 只认程序目录 (便携/非便携都是 exe 所在处); 编辑器里跑源码时用工程上级目录
	var base := OS.get_executable_path().get_base_dir()
	if OS.has_feature("editor"):
		base = ProjectSettings.globalize_path("res://").path_join("..")
	var dir := base.path_join(PATCH_DIR)
	if not DirAccess.dir_exists_absolute(dir):
		return
	var names := Array(DirAccess.get_files_at(dir)).filter(
		func(f: String) -> bool: return f.get_extension() == "pck")
	names.sort()
	for f in names:
		var p := dir.path_join(f)
		if ProjectSettings.load_resource_pack(p, true):
			print("[PATCH] 已叠加 ", f)
		else:
			push_warning("[PATCH] 加载失败: " + str(f))
