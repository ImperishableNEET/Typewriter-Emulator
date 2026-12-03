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
	choose_view(view.DETENT_VIEW)
	check(view.camera.cull_mask == 1 << (view.DETENT_LAYER - 1), "The contact close-up has a dedicated layer")
	for key in "mwztj":
		desk.strike_key(key)
		machine.tick(1)
		desk.seek(machine.timing("contact"))
		desk.refresh_display()
		check(desk.selector_readout.text == "Tilt detent seated · Rotate detent seated", "Both stops seat at impact for " + key)
		check(view.clutch_labels.active_parts.get("DetentTiltTip") and view.clutch_labels.active_parts.get("DetentRotateTip"), "Both tip callouts follow contact")
		for id in ["DetentTiltTip", "DetentRotateTip", "DetentCam"]:
			var anchor: Vector3 = view.parts[id].global_position
			check(view.camera.is_position_in_frustum(anchor), "Camera contains " + id + " on " + key)
		desk.seek(1.0)
		desk.refresh_display()
		check(desk.selector_readout.text == "Tilt detent clear · Rotate detent clear", "Both stops release after " + key)
		desk.stop_replay()
	choose_view(view.Overview.MODE)
	check(machine.impressions.size() == 5, "Five live impressions across five replay inspections")
	choose_view(0)
	check(view.camera.cull_mask == 1, "Free camera restored")
	if failures == 0: print("SERENA_DETENT_VIEW_OK")
	quit(1 if failures else 0)
