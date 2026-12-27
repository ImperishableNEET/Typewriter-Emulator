extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	var desk = current_scene
	var before := var_to_bytes(desk.writer.data)
	desk.operate_machine_menu(6)
	await process_frame
	var study = desk.get_child(-1)
	var failed := false
	for mode in ["Normal","Pile","Skip"]:
		study.preset(mode)
		study.stop()
		var previous := 0.
		for i in 101:
			study.phase.value = i
			var x: float = study.rig.pivots.HildaCarriage.position.x
			if i and x > previous+.00001: failed = true
			if i == 0: study.set_meta("start",x)
			previous = x
		var distance: float = (study.get_meta("start")-previous)/study.rig.COLUMN_PITCH
		if absf(distance-{"Normal":1.,"Pile":0.,"Skip":2.}[mode]) > .0001: failed = true
	study.preset("Normal")
	study.stop()
	for zoom in [1,2]:
		study.zoom.select(zoom)
		var modes := {}
		for i in 101:
			study.phase.value = i
			var pose: Dictionary = study.at_cursor(i*.01,study.window_start())
			modes[pose.mode] = true
			if pose.tooth != 0 or pose.receiving != (zoom == 1): failed = true
		for mode in ["Compressing","Recovering","Rebounding","Seated"]:
			if not modes.has(mode): failed = true
	study.preset("Pile")
	study.stop()
	study.zoom.select(1)
	if study.window_start() >= 0.: failed = true
	study.zoom.select(0)
	print("Study actions: ",study.keys.size())
	for i in study.keys.size():
		study.drive.select(i)
		for upper in [false,true]:
			study.shifted.button_pressed = upper
			for color in [0,1,2]:
				study.band.select(color)
				study.phase.value = 46
				study.refresh()
				if study.rig.posed_key != study.keys[i]: failed = true
				var height: float = 0. if i == 1 or color == 2 else (.07 if color == 0 else .122)
				if not is_equal_approx(study.rig.ribbon_pull.lift,height): failed = true
				if study.rig.shift_depth != float(upper): failed = true
				study.phase.value = 100
	study.drive.select(0)
	study.band.select(0)
	study.shifted.button_pressed = false
	study.preset("Normal")
	study.stop()
	var material = study.specimen
	for i in 20:
		study.selected.value = i+1
		var a = study.sample_at(.69)
		var b = study.sample_at(1.)
		if i==0:
			var trial = material.evaluate(a)
			if absf(trial.pressure-1882.45)>1. or trial.dent!=0.: failed = true
			material.force_unit = 8.
			if not material.apply_block(a,b,1) or material.dent[0][0]<=0.: failed = true
			material.reset()
			material.force_unit = 4.
			if material.residual(599.,1.)!=0. or material.residual(700.,1.)<=0.: failed = true
		if a.tooth!=i or b.tooth!=i or not material.apply_block(a,b,1): failed = true
		var dent = material.dent[0][i]
		var wear = material.wear[0][i]
		material.slip = 0.
		if not material.apply_block(a,b,10000) or material.dent[0][i]!=dent or material.wear[0][i]!=wear or wear<=0.: failed = true
		material.slip = .1
		material.patch = 0
		if material.apply_block(a,b,1) or material.cycles[1][i]!=10001: failed = true
		material.patch = 2
	study.selected.value = 1
	study.block(0)
	study.block(10000)
	if material.wear[0][0]<=0.: failed = true
	if material.cycles[0][0]!=10000 or material.cycles[0][1]!=0: failed = true
	study.preset("Pile")
	study.block(1)
	if material.cycles[0][0]!=10000: failed = true
	study.block(0)
	if DisplayServer.get_name() != "headless":
		study.preset("Normal")
		study.stop()
		study.find_child("MaterialToggle",true,false).button_pressed = true
		for index in range(6):
			study.angle.select(index)
			study.view_changed(index)
			for t in [0,46,62,100]:
				study.phase.value = t
				await process_frame
				await RenderingServer.frame_post_draw
				study.get_texture().get_image().save_png(OS.get_environment("SHOTS")+"/study%d-%d.png"%[index,t])
	study.queue_free()
	await process_frame
	if before != var_to_bytes(desk.writer.data): failed = true
	if not failed: print("HILDA_STUDY_OK")
	quit(int(failed))
