extends Node
## PR #16 #10: 天书按键表要认 F1 (0x8a), 生产页靠它切换说明。结果 TSF1 PASS / FAIL
## Godot --path . res://scripts/tests/swd4_ts_f1_test.tscn -- --bg --park-mouse


func _ready() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_F1
	e.pressed = true
	var k := TianshuSwd4.key_code(e)
	print("TSF1 key_code(F1) = 0x%x" % k)
	print("TSF1 %s" % ("PASS" if k == 0x8a else "FAIL"))
	get_tree().quit()
