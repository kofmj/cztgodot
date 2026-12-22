extends SceneTree
## 打「补丁 pck」: 只含我们改过/新增的脚本字节码 + 基线清单; 由用户侧 czt-patch-tool.exe
## 在游戏运行前离线写进 czt.pck (不是运行时叠加)。
## godot --headless --path godot -s res://scripts/tools/make_patch_pck.gd -- <plan.json> <out.pck>
## plan.json: [[ "res://scripts/game.gdc", "D:/.../game.gdc" ], ...]
## 路径必须与主 pck 里完全一致 (导出时是 .gdc), 否则不会覆盖。


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 2:
		printerr("用法: -- <plan.json> <out.pck>")
		quit(1)
		return
	var txt := FileAccess.get_file_as_string(a[0])
	var plan: Variant = JSON.parse_string(txt)
	if not plan is Array or (plan as Array).is_empty():
		printerr("PATCH plan 读不出来: ", a[0])
		quit(1)
		return
	var out: String = a[1]
	var pk := PCKPacker.new()
	if pk.pck_start(out) != OK:
		printerr("PATCH 无法写入 ", out)
		quit(1)
		return
	for e in plan:
		if pk.add_file(str(e[0]), str(e[1])) != OK:
			printerr("PATCH 加不进去 ", e[0])
			quit(1)
			return
	pk.flush()
	var f := FileAccess.open(out, FileAccess.READ)
	print("PATCH %d 个文件 %.0f KB -> %s" % [plan.size(),
		(f.get_length() if f else 0) / 1024.0, out])
	quit()
