class_name Swd4ModTest
extends Node
## 黑龙创意工坊验收测试的共用步骤 (scripts/tests/swd4_mod_*_test.gd 继承它):
## 每帧记下对话框里出现过的文字 (同 mod_e2_test), 站到 NPC 旁边调查, 等事件结束

var field: Node
var fails: Array = []
var tag := "SWMOD"
var _seen: Array = []


func _process(_dt: float) -> void:
	if field == null or field.dialog == null:
		return
	for k in field.dialog.windows:   # 每页 = [行...], 行 = [[字符, 颜色, 速度]...] → 拼回文字
		var t := ""
		for pg in field.dialog.windows[k].pages:
			for ln in pg:
				for ch in ln:
					t += str(ch[0])
		if not _seen.has(t):
			_seen.append(t)


func check(ok: bool, what: String) -> void:
	print("%s %s %s" % [tag, "ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func said(s: String) -> bool:
	return _seen.any(func(t): return (t as String).contains(s))


func idle() -> void:
	await get_tree().create_timer(0.5).timeout
	while field.busy or not field.dialog.windows.is_empty():
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout


## 站到 NPC 旁边 (四个方向里第一个能调查到它的) 调查, 等事件结束
func talk(npc: FieldActor) -> void:
	for off in [Vector3(0, 0, 90), Vector3(0, 0, -90), Vector3(90, 0, 0), Vector3(-90, 0, 0)]:
		field.player.set_game_pos(npc.gpos + off)
		field.player.face_point(npc.gpos)
		if field.is_investigate_hit(npc, field.player.gpos, field.player.facing):
			break
	field.cam.set_target(npc.gpos + Vector3(0, 100, 45))
	field.cam.snap()
	field._investigate()
	await idle()


func done() -> void:
	print("%s %s" % [tag, "PASS" if fails.is_empty() else "FAIL " + str(fails)])
	get_tree().quit()
