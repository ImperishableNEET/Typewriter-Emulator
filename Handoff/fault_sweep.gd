extends SceneTree
func _initialize(): call_deferred("run")
func press(parent,label):
	for b in parent.find_children("*","Button",true,false):
		if b.text==label:
			b.pressed.emit()
			return
	assert(false,label)
func run():
	root.size=Vector2i(1600,1000)
	var desk=load("res://Desk.tscn").instantiate()
	root.add_child(desk)
	for i in 3:await process_frame
	var w=desk.writer
	var bench=load("res://FaultWriter.gd").new(w.meta)
	desk.show_settings()
	await process_frame
	var before=w.data.duplicate(true)
	press(desk.settings,"Escapement faults")
	var dialog=desk.settings.get_child(-1)
	for spec in [["Normal",1.,0,0,[0,1,2]],["Skip",1.,36,1,[0,2,3]],["Pile",.95,0,0,[0,0,1]]]:
		press(dialog,spec[0])
		for i in 5:await process_frame
		dialog.get_texture().get_image().save_png(OS.get_environment("SHOTS")+"/fault-"+spec[0].to_lower()+".png")
		var sample=bench.specimen("QHL",spec[1],spec[2],spec[3])
		print(spec[0],sample.trace,sample.arrival)
		assert(sample.trace.map(func(e):return e.col)==spec[4])
	assert(bench.specimen("Q H",.90,0,0).trace[1].advance==1)
	assert(bench.specimen("QH",1.,20,0).skips==0)
	assert(bench.specimen("QH",1.,36,2).trace[0].advance==1)
	assert(bench.specimen("☃",1.,0,0).has("error"))
	assert(bench.specimen("QH",.95,0,0,5.,5.).trace[0].advance==1)
	assert(bench.specimen("QH",.95,0,0,2.,5.).trace[0].advance==0)
	assert(w.data==before)
	print("FAULT_SWEEP_OK")
	quit()
