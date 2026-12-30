extends SceneTree
func _initialize(): call_deferred("run")
func run():
	root.size=Vector2i(1600,1000)
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	for i in 5: await process_frame
	var rig=current_scene.machine
	rig.set_process(false)
	rig.set_escapement_view()
	for i in [0,322,572,1000]:
		var pose=rig.Transfer.sample(i*.001)
		rig._pose_dogs(pose.release,pose.receive,pose.reset)
		rig._place_column(pose.travel,0.,pose)
		for yaw in [.46,-.65]:
			rig.yaw=yaw
			rig._frame()
			for j in 3: await process_frame
			rig.view.get_texture().get_image().save_png(OS.get_environment("SHOTS")+"/dog"+str(i)+"-"+str(yaw)+".png")
	print("BENCH frames done")
	quit()
