extends "pointer.gd"

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	desk = Desk.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	await process_frame
	await process_frame
	desk.set_process(false)
	view = desk.view
	machine = desk.mechanism
	desk.locate(0)
	desk.set_motor_power(true)
	machine.tick(1)
	choose_view(view.RIBBON_VIEW)
	var crank: Node3D = view.parts.RibbonFeedWheel
	for key in ["m", "correct", "m", "w"]:
		desk.strike_key(key)
		machine.tick(1)
		desk.seek(machine.timing("contact"))
		desk.refresh_display()
		for id in ["RibbonLiftArm", "RibbonFeedWheel", "TapeLiftArm", "TapeFeedPawl"]:
			check(view.camera.is_position_in_frustum(view.parts[id].global_position), id + " fits the cutaway")
		for medium in ["ribbon", "tape"]:
			var span = view.consumable_spans[medium][2]
			check(span.is_visible_in_tree() and (span.layers & view.camera.cull_mask) != 0, medium + " threads the strike point in cutaway")
		if machine.last.get("correcting", false):
			var film = view.consumable_spans.ribbon[2]
			var tape = view.consumable_spans.tape[2]
			check(tape.global_position.z < film.global_position.z and film.global_position.z - tape.global_position.z > 0.025, "Lift-off tape sits between the film and platen with material clearance")
			check(absf(tape.global_position.y - film.global_position.y) < 0.26, "Both lifted media cover the strike line")
		desk.seek(1.0)
		desk.refresh_display()
		desk.stop_replay()
	check(is_equal_approx(crank.rotation.y, -TAU * 3.0 / 18.0), "Three printing cycles rotate the cassette feed wheel by three windows")
	check(machine.impressions.size() == 3 and desk.sheet.marks[-1].face == "w", "Replay leaves the chronological strike, lift and replacement intact")
	choose_view(0)
	check(view.camera.cull_mask == 1, "Exterior view restored")
	if failures == 0: print("SERENA_RIBBON_VIEW_OK")
	quit(1 if failures else 0)
