extends SceneTree
## Return sequence from an isolated desk. The camera is fixed per view.
var machine

func _initialize():
	call_deferred("run")

func run():
	var output := OS.get_environment("SHOTS")
	if not DirAccess.dir_exists_absolute(output) or OS.get_environment("GODIVA_BENCH_PROFILE") != OS.get_environment("APPDATA"):
		quit(2)
		return
	root.size = Vector2i(1440,900)
	change_scene_to_file("res://Desk.tscn")
	for i in 8: await process_frame
	var desk = current_scene
	machine = desk.machine
	machine.set_process(false)
	for view in ["front","angle","cut"]:
		desk.writer.reset("Letter")
		desk.writer.data.half = 24
		desk.writer.move_col(desk.writer.bank_center_column())
		desk.sync()
		machine._process(.8)
		machine.set_cut(view=="cut")
		machine.yaw = .04 if view=="front" else -.58
		machine.tilt = .53
		machine.zoom = 3.6
		machine.inspection.offset = Vector3(0,.6,-.5)
		machine.update_camera()
		for pose in ["rest","moving","settled"]:
			if pose=="moving":
				desk.type_char("\n")
				# Both runs use one duration so adaptive typing cadence cannot
				# move the carriage to a different point at mid-stroke.
				machine.return_duration = .37
				machine._process(.185)
			elif pose=="settled":
				machine._process(1.)
			for i in 3: await process_frame
			await RenderingServer.frame_post_draw
			machine.view.get_texture().get_image().save_png(output+"/"+view+"-"+pose+".png")
	desk.mechanism_audio.stop_all()
	# Fixed simulation steps can outrun the audio driver's wall clock.
	var drain_until := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < drain_until: await process_frame
	desk.queue_free()
	for i in 8: await process_frame
	print("GODIVA_RETURN_VIEWS_OK")
	quit()
