extends SceneTree
func _initialize(): call_deferred("run")

func run():
	if OS.get_environment("HILDA_QA") != "isolated" or not DirAccess.dir_exists_absolute(OS.get_environment("SHOTS")):
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	current_scene.operate_machine_menu(6)
	await process_frame
	var study = current_scene.get_child(-1)
	study.stop()
	study.inspect.button_pressed = true
	for mode in ["Normal","Skip","Fast"]:
		study.preset(mode)
		if mode=="Fast":
			study.delay.value=24
			study.pull.value=150
			study.mass.value=75
			study.spring.value=125
		study.stop()
		for index in [0,5,4]:
			study.angle.select(index)
			study.view_changed(index)
			for t in ([0,32.2,57.1,100] if mode=="Normal" else [76,80,85] if mode=="Skip" else [0,91.641,91.68,92.266,100]):
				study.phase.value = t
				await process_frame
				await RenderingServer.frame_post_draw
				study.get_texture().get_image().save_png(OS.get_environment("SHOTS")+"/%s%d-%s.png"%[mode,index,t])
	study.queue_free()
	await process_frame
	quit()
