extends SceneTree
## Compare against a copy of Machine.gd from 4ffca56 outside res://.
func _initialize():
	call_deferred("run")

func report(label: String, values: Array):
	values.sort()
	print(label," median_us=",values[values.size()/2]," p95_us=",values[ceili(values.size()*.95)-1])

func equal_mesh(old: ArrayMesh, new: ArrayMesh, label: String) -> bool:
	var expected := old.surface_get_arrays(0)
	var actual := new.surface_get_arrays(0)
	var matches := expected == actual and old.get_aabb() == new.get_aabb()
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
		if expected[channel].to_byte_array() != actual[channel].to_byte_array():
			matches = false
			break
	if not matches:
		push_error("Mesh mismatch "+label)
		quit(1)
		return false
	return true

func run():
	if OS.get_environment("GODIVA_BENCH_PROFILE") != OS.get_environment("APPDATA") or OS.get_environment("APPDATA").is_empty():
		quit(2)
		return
	var script := GDScript.new()
	# Load only the original paper methods. Instantiating another whole
	# machine would also allocate a second set of unrelated controls.
	var source := FileAccess.get_file_as_string(OS.get_environment("PAPER_ORACLE"))
	var first := source.find("func paper_section(")
	var last := source.find("func update_camera(", first)
	if first < 0 or last < 0:
		quit(2)
		return
	script.source_code = "extends RefCounted\nvar writer\nvar sheet_pull\nvar sheet_pull_side\nvar postcard_flex\nvar bail_grabs\nvar sheet\n" + source.substr(first,last-first)
	if script.source_code.is_empty() or script.reload() != OK:
		quit(2)
		return
	change_scene_to_file("res://Desk.tscn")
	for i in 8: await process_frame
	var desk = current_scene
	var machine = desk.machine
	var reference = script.new()
	reference.writer = machine.writer
	reference.sheet_pull = machine.sheet_pull
	reference.sheet_pull_side = machine.sheet_pull_side
	reference.postcard_flex = machine.postcard_flex
	reference.bail_grabs = machine.bail_grabs
	reference.sheet = MeshInstance3D.new()
	var total := 0
	var flex = machine.postcard_flex
	var exact_returns := 0
	for i in 24:
		desk.type_char("h")
		for frame in 8: await process_frame
		desk.type_char("\n")
		reference.update_sheet()
		if not equal_mesh(reference.sheet.mesh,machine.sheet.mesh,"Return %d" % i): return
		exact_returns += 1
		for frame in 29: await process_frame
	print("Exact returns ",exact_returns)
	for stock in ["Letter","Postcard"]:
		for skew in [0.,.05,-.03]:
			machine.writer.reset(stock)
			machine.writer.data.paper_skew = skew
			var baseline := []
			var candidate := []
			for i in 24:
				machine.writer.data.half = i*2
				machine.writer.data.paper_side = .15 if i>=12 else 0.
				for j in 2:
					var builder = reference if (i+j)%2==0 else machine
					var start := Time.get_ticks_usec()
					builder.update_sheet()
					var elapsed := Time.get_ticks_usec()-start
					if builder==reference: baseline.append(elapsed)
					else: candidate.append(elapsed)
				if not equal_mesh(reference.sheet.mesh,machine.sheet.mesh,str([stock,skew,i])): return
				total+=1
			report(stock+" "+str(skew)+" reference",baseline)
			report(stock+" "+str(skew)+" candidate",candidate)
	# Include shifted supports, pulled sheets, and a postcard bent around a roller.
	for stock in ["Letter","Postcard"]:
		machine.writer.reset(stock)
		flex.reset()
		for i in 12:
			machine.writer.data.half = i*7
			machine.writer.data.paper_skew = .032 if i%2 else 0.
			machine.bail_grabs.support_pose = float(i%3)*.5
			machine.sheet_pull = .015*(i%4)
			machine.sheet_pull_side = .02*(i%3)
			reference.sheet_pull = machine.sheet_pull
			reference.sheet_pull_side = machine.sheet_pull_side
			if stock=="Postcard":
				flex.begin(Vector2(.33,.7))
				flex.drag(Vector3(.015,.04,.07))
				flex.finish(true,false)
			reference.update_sheet()
			machine.update_sheet()
			if not equal_mesh(reference.sheet.mesh,machine.sheet.mesh,stock+" pull %d" % i): return
			total += 1
	reference.sheet.free()
	desk.mechanism_audio.stop_all()
	# Fixed simulation steps can outrun the audio driver's wall clock.
	var drain_until := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < drain_until: await process_frame
	desk.queue_free()
	for i in 6: await process_frame
	print("GODIVA_MESH_OK ",total)
	quit()
