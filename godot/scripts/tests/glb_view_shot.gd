extends SceneTree
## 把一个 GLB 当普通模型载入 (不播动画) 截图 —— 核对 tools/glb_bake_pose.py 的输出
## godot --path godot -s res://scripts/tests/glb_view_shot.gd -- --bg --src=模型.glb --out=截图.png
func _initialize() -> void:
	var src := ""
	var out := ""
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--src="):
			src = x.substr(6)
		elif x.begins_with("--out="):
			out = x.substr(6)
	if src == "" or not out.ends_with(".png"):   # 只写 png: 以前参数错位把截图写到了模型路径上
		printerr("用法: -s glb_view_shot.gd -- --src=模型.glb --out=截图.png")
		quit(1)
		return
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(src, st)
	var scene := doc.generate_scene(st)
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 768)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(scene)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.9, 2.6)
	cam.fov = 40
	vp.add_child(cam)
	cam.current = true
	vp.own_world_3d = true
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-30, 30, 0)
	vp.add_child(l)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.85, 0.85, 0.85)
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.8
	vp.add_child(env)
	for i in 10:
		await process_frame
	vp.get_texture().get_image().save_png(out)
	quit()
