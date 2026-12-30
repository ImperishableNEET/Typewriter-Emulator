extends SceneTree
const Lens = preload("res://machines/ReadingLens.gd")
func _initialize(): call_deferred("run")
func run():
	if OS.get_environment("HILDA_QA")!="isolated" or OS.get_environment("SERENA_TEST_PROFILE")!="isolated":
		quit(2)
		return
	var failed := false
	root.size=Vector2i(1440,900)
	for serena in [false,true]:
		change_scene_to_file("res://machines/serena/SerenaDesk.tscn" if serena else "res://Desk.tscn")
		for i in 6: await process_frame
		var desk=current_scene
		var rig=desk.view if serena else desk.machine
		if serena: desk.power_button.button_pressed=true
		for c in "hello world\n\n\n":
			if serena:
				desk.strike_key("return" if c=="\n" else "space" if c==" " else c)
				desk.mechanism.tick(1.)
				desk.refresh_display()
			else:
				desk.type_char(c)
				desk.machine.sync()
		for j in 20: await process_frame
		var cam=rig.camera
		var vp=cam.get_viewport()
		var e=InputEventMouseButton.new()
		e.pressed=true
		e.position=rig.size*(Vector2(.44,.345) if serena else Vector2(.42,.397))
		e.button_index=MOUSE_BUTTON_WHEEL_UP
		var initial: Transform3D = cam.transform
		var start_size: float = cam.size
		var pixel: Vector2 = e.position*Vector2(vp.size)/rig.size
		var mark: Vector3 = cam.project_ray_origin(pixel)+Lens.screen_ray(cam,pixel)*10.
		var before := var_to_bytes(desk.mechanism.impressions if serena else desk.writer.data)
		for n in 66:
			if n: rig._gui_input(e)
			if serena: desk.refresh_display()
			if n in [0,10,20,27,32,43,65]:
				var miss: float = cam.unproject_position(mark).distance_to(pixel)
				if miss > .25:
					print("Anchor drift ",serena," step ",n," px ",miss)
					failed=true
				if serena and Lens.screen_ray(cam,pixel).distance_to((mark-cam.global_position).normalized())>.0001:
					failed=true
				await process_frame
				await RenderingServer.frame_post_draw
				vp.get_texture().get_image().save_png(OS.get_environment("SHOTS")+"/%s%d.png"%["s" if serena else "g",n])
		if serena:
			if not is_equal_approx(rig.camera_zoom,.11/8.): failed=true
		elif not is_equal_approx(rig.zoom,.095/8.): failed=true
		e.button_index=MOUSE_BUTTON_RIGHT
		e.double_click=true
		rig._gui_input(e)
		if serena: desk.refresh_display()
		if not initial.is_equal_approx(cam.transform) or not is_equal_approx(cam.size,start_size) and not serena:
			print("Reset failed ",serena)
			failed=true
		if before != var_to_bytes(desk.mechanism.impressions if serena else desk.writer.data):
			print("Document changed ",serena)
			failed=true
	current_scene.queue_free()
	for i in 6: await process_frame
	if not failed: print("READING_DESKS_OK")
	quit(int(failed))
