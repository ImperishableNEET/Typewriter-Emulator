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
	change_scene_to_file("res://Desk.tscn")
	for i in 8:
		await process_frame
	var desk = current_scene
	var machine = desk.machine
	var returns = []
	var stages = [[],[],[],[],[],[]]
	for i in 24:
		desk.type_char("h")
		for frame in 8:
			await process_frame
		machine.sheet_profile_enabled = true
		var start = Time.get_ticks_usec()
		desk.type_char("\n")
		returns.append(Time.get_ticks_usec() - start)
		if machine.sheet_timings.size() != 1:
			push_error("Expected one paper rebuild during Return")
			quit(1)
			return
		for j in stages.size():
			stages[j].append(machine.sheet_timings[0][j])
		machine.sheet_profile_enabled = false
		machine.sheet_timings.clear()
		for frame in 29:
			await process_frame
	report("Return",returns)
	for j in stages.size():
		report(["sheet","profile","sampling","indices","normals","submission"][j],stages[j])
	for i in 60:
		await process_frame
	desk.queue_free()
	for frame in 5: await process_frame
	quit()
