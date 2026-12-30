extends SceneTree
## Run with HILDA_QA=isolated and a disposable APPDATA. GRAPH_ORACLE
## points to HildaStudy.gd from ea596ff outside the project.
var study
var failed := false
var checks := 0
var rebounds := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, message: String):
	if not ok:
		if not failed: push_error(message)
		failed = true

func make_study():
	var source := FileAccess.get_file_as_string(OS.get_environment("GRAPH_ORACLE"))
	var first := source.find("func plot():")
	var last := source.find("var specimen =", first)
	if first < 0 or last < 0: return null
	# Keep the original drawing routine intact, adding only a timing
	# wrapper and a way to inspect its numerical results without drawing.
	var original := source.substr(first,last-first).replace("func plot():","func original_plot():")
	var numeric := original.replace("func original_plot():","func reference_curve():")
	numeric = numeric.replace("		chart.draw_line(Vector2(0,y),Vector2(span,y),Color(\"#40504c\"))","		guides.append(y)")
	numeric = numeric.replace("	var span :=", "	var guides := PackedFloat64Array()\n	var span :=")
	numeric = numeric.substr(0,numeric.find("	chart.draw_polyline")) + "	return [points,guides]\n"
	# Compare the complete cursor state with the pre-change time mapping.
	var pose_start := source.find("func sample_at(")
	var pose_end := source.find("func refresh():",pose_start)
	var original_pose := source.substr(pose_start,pose_end-pose_start)
	for method in ["sample_at","window_start","at_cursor"]:
		original_pose = original_pose.replace(method+"(","reference_"+method+"(")
	var script := GDScript.new()
	script.source_code = 'extends "res://machines/hilda/HildaStudy.gd"\n' + """
var calls := 0
var old := false
var elapsed := 0
var samples := 0
func sample_at(t: float) -> Dictionary:
	calls += 1
	return super.sample_at(t)
func plot():
	var first := calls
	var start := Time.get_ticks_usec()
	if old: original_plot()
	else: super.plot()
	elapsed = Time.get_ticks_usec()-start
	samples = calls-first
""" + original + numeric + original_pose
	if script.reload() != OK: return null
	return script.new()

func compare(label: String):
	study.ensure_curve()
	var original: Array = study.reference_curve()
	check(study.curve_points.to_byte_array()==original[0].to_byte_array(),label+" curve")
	check(study.curve_guides.to_byte_array()==original[1].to_byte_array(),label+" guides")
	check(study.curve_points.size()==101,label+" size")
	checks+=1

func check_cursor(label: String):
	var start: float = study.window_start()
	var previous: PackedVector2Array = study.curve_points
	for n in 101:
		study.phase.value = n
		var pose: Dictionary = study.at_cursor(n*.01,start)
		if pose.mode=="Rebounding": rebounds+=1
		var expected: Dictionary = study.reference_at_cursor(n*.01,study.reference_window_start())
		check(var_to_bytes(pose)==var_to_bytes(expected),label+" pose")
		study.calls=0
		study.ensure_curve()
		check(study.calls==0 and study.curve_points==previous,label+" cache")
		if failed: return

func report(label: String, times: Array):
	times.sort()
	print(label," median_us=",times[times.size()/2]," p95_us=",times[ceili(times.size()*.95)-1])

func capture(label: String):
	var folder := OS.get_environment("SHOTS")
	if folder.is_empty(): return
	var image: Image = study.get_texture().get_image()
	var rect := Rect2i(study.chart.get_global_rect())
	image.get_region(rect).save_png(folder+"/"+label+"-graph.png")
	image.save_png(folder+"/"+label+".png")

func graphical():
	var times := [[],[]]
	for zoom in [0,2]:
		study.zoom.select(zoom)
		study.refresh()
		study.ensure_curve()
		for i in 120:
			var mode := i%2
			study.old = mode==1
			study.phase.value = (i*17)%101
			study.chart.queue_redraw()
			await process_frame
			await RenderingServer.frame_post_draw
			times[mode].append(study.elapsed)
			check(study.samples==(102+int(zoom!=0) if mode else 0),"Unexpected samples")
	report("Original plot",times[1])
	report("Cached plot",times[0])
	study.inspect.button_pressed=true
	for zoom in [0,1,2]:
		study.zoom.select(zoom)
		for t in ([0.,91.641,91.68,92.266,100.] if zoom==0 else [0.,17.345,55.321,100.]):
			study.phase.value=t
			study.refresh()
			var graphs := []
			for old in [true,false]:
				study.old = old
				study.chart.queue_redraw()
				await process_frame
				await RenderingServer.frame_post_draw
				var image: Image = study.get_texture().get_image()
				graphs.append(image.get_region(Rect2i(study.chart.get_global_rect())).get_data())
			check(not graphs[0].is_empty() and graphs[0]==graphs[1],"Graph pixels %d %.3f" % [zoom,t])
			capture("impact%d-%.3f"%[zoom,t])
	print("Compared 13 graph images")

func run():
	if OS.get_environment("HILDA_QA")!="isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	for i in 3: await process_frame
	var desk=current_scene
	var before:=var_to_bytes(desk.writer.data)
	study=make_study()
	if not study:
		quit(2)
		return
	desk.add_child(study)
	study.setup(desk.machine_profile)
	for i in 3: await process_frame
	for mode in ["Normal","Pile","Skip","Fast"]:
		study.preset(mode)
		study.stop()
		if mode=="Fast":
			study.delay.value=24
			study.pull.value=150
			study.mass.value=75
			study.spring.value=125
		for z in [0,1,2]:
			study.zoom.select(z)
			study.refresh()
			compare(mode+str(z))
			check_cursor(mode+str(z))
	for pair in [[study.lift,95],[study.delay,12],[study.pull,90],[study.mass,110],[study.spring,95],[study.play_gap,6],[study.selected,7],[study.tooth_rate,80]]:
		pair[0].value=pair[1]
		compare("changed setting")
	var original_size: Vector2i = study.size
	study.size.x += 60
	for i in 3: await process_frame
	compare("width")
	study.size = original_size
	for i in 3: await process_frame
	study.rig.writer.reset("Postcard")
	compare("extension")
	study.rig.writer.reset("Letter")
	study.selected.value=1
	study.preset("Skip")
	study.stop()
	study.delay.value=24
	study.pull.value=150
	study.mass.value=75
	study.spring.value=125
	study.angle.select(5)
	study.view_changed(5)
	var finish: Dictionary=study.sample_at(1.)
	check(finish.travel==4. and finish.tooth==3,"Four-tooth skip")
	var rebound: Dictionary=study.sample_at(.92265625)
	for time in [finish.hit,finish.hit+finish.peak_time,finish.hit+finish.release_time,.92265625,.92275,1.]:
		check(var_to_bytes(study.sample_at(time))==var_to_bytes(study.reference_sample_at(time)),"Impact state")
	check(rebound.mode=="Rebounding" and rebound.reaction==0. and rebound.gap>0.,"Four-tooth rebound")
	if DisplayServer.get_name()!="headless":
		await graphical()
	print("Curves ",checks," rebound samples ",rebounds)
	study.queue_free()
	await process_frame
	check(before==var_to_bytes(desk.writer.data),"Desk isolation")
	desk.queue_free()
	for i in 6: await process_frame
	if not failed: print("HILDA_GRAPH_OK")
	quit(int(failed))
