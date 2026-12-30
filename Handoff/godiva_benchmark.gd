extends SceneTree
# Run with a disposable APPDATA and set GODIVA_BENCH_PROFILE to the same directory.
func _initialize():
	call_deferred("run")

func report(label: String, series: Array):
	series.sort()
	print("BENCH ",label," n=",series.size()," median_us=",series[series.size()/2]," p95_us=",series[ceili(series.size()*.95)-1])

func run():
	var profile := OS.get_environment("GODIVA_BENCH_PROFILE")
	if profile.is_empty() or OS.get_environment("APPDATA") != profile or not OS.get_user_data_dir().replace("\\","/").begins_with(profile.replace("\\","/")+"/"):
		quit(2)
		return
	var desk = load("res://Desk.tscn").instantiate()
	var paired := not OS.get_environment("PAPER_ORACLE").is_empty()
	if paired:
		# Route the regular Return command through alternating builders in
		# the same process. The reference is the unmodified 4ffca56 method.
		var source := FileAccess.get_file_as_string(OS.get_environment("PAPER_ORACLE"))
		var start := source.find("func update_sheet():")
		var end := source.find("func update_camera():",start)
		if start < 0 or end < 0:
			quit(2)
			return
		var rig := GDScript.new()
		rig.source_code = 'extends "res://Machine.gd"\nvar use_reference := false\n' + \
			'func update_sheet():\n	if use_reference: reference_sheet()\n	else: super.update_sheet()\n' + \
			source.substr(start,end-start).replace("func update_sheet():","func reference_sheet():")
		if rig.reload() != OK:
			quit(2)
			return
		desk.machine_profile = desk.machine_profile.duplicate()
		desk.machine_profile.rig_script = rig
	root.add_child(desk)
	current_scene = desk
	for i in 8:
		await process_frame
	var machine = desk.machine
	var times := [[],[]]
	var stages := [[[],[],[],[],[],[]],[[],[],[],[],[],[]]]
	for pass_index in (2 if paired else 1):
		desk.writer.reset("Letter")
		desk.sync()
		for i in 24:
			var mode := (i+pass_index)%2 if paired else 0
			if paired: machine.use_reference = mode == 1
			desk.type_char("h")
			for frame in 8: await process_frame
			machine.sheet_profile_enabled = true
			var start := Time.get_ticks_usec()
			desk.type_char("\n")
			times[mode].append(Time.get_ticks_usec() - start)
			if machine.sheet_timings.size() != 1:
				push_error("Expected one paper rebuild during Return")
				quit(1)
				return
			for j in stages[mode].size():
				stages[mode][j].append(machine.sheet_timings[0][j])
			machine.sheet_profile_enabled = false
			machine.sheet_timings.clear()
			for frame in 29: await process_frame
	for mode in (2 if paired else 1):
		var name := "reference " if mode else "candidate "
		report(name+"Return", times[mode])
		for j in stages[mode].size():
			report(name+["sheet","profile","sampling","indices","normals","submission"][j],stages[mode][j])
	for i in 60:
		await process_frame
	desk.mechanism_audio.stop_all()
	# Fixed simulation steps can outrun the audio driver's wall clock.
	var drain_until := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < drain_until: await process_frame
	desk.queue_free()
	for frame in 5: await process_frame
	quit()
