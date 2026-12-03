extends "cabinet_pointer.gd"

func feed_drag(id: String, cancel := false):
	var at := locate_target(id)
	if not at.is_finite():
		return
	var part: Node3D = view.parts[view.service.PARTS[id].node]
	var before := part.global_position
	var was_away: bool = view.service.away.has(id)
	button(at, MOUSE_BUTTON_LEFT, true)
	check(desk.service_grab.id == id, "Grab " + id + " " + desk.document_notice.text)
	var end: Vector2 = at + desk.service_grab.travel
	drag(end)
	desk.refresh_display()
	check(part.global_position.distance_to(before) > 0.2, "Mouse moves " + id)
	if cancel:
		button(end, MOUSE_BUTTON_RIGHT, true)
		button(end, MOUSE_BUTTON_RIGHT, false)
	else:
		button(end, MOUSE_BUTTON_LEFT, false)
	settle()
	check_state(id, was_away if cancel else not was_away)
	if cancel:
		check(part.global_position.distance_to(before) < 0.01, "Cancelled drag restores " + id)

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	desk = Desk.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	machine = desk.mechanism
	view = desk.view
	grab = view.pointer
	await process_frame
	await process_frame
	desk.locate(0)
	desk.bail_control.button_pressed = true
	desk.paper_release_control.button_pressed = true
	desk.change_sheet()
	choose_view(16)
	settle()
	cabinet_drag("paper_table")
	set_platen_latches(true)
	cabinet_drag("platen")
	check(not desk.service_request("front_roll"), "Deflector retains the feed rolls")
	feed_drag("deflector", true)
	feed_drag("deflector")
	feed_drag("rear_roll")
	check(not desk.service_request("cardholder"), "Both rolls must be out")
	feed_drag("front_roll")
	feed_drag("cardholder")
	check(view.clutch_labels.visible and view.clutch_labels.captions_for_view().size() == 5,
		"Paper-feed service view identifies all five parked assemblies")
	check(not desk.service_request("front_roll"), "Cardholder seats before rolls")
	feed_drag("cardholder", true)
	feed_drag("cardholder")
	feed_drag("rear_roll")
	check(not desk.service_request("deflector"), "Both rolls seat before deflector")
	feed_drag("front_roll")
	check(not desk.service_request("platen"), "Deflector seats before platen")
	feed_drag("deflector")
	cabinet_drag("platen")
	set_platen_latches(false)
	cabinet_drag("paper_table")
	desk.change_sheet()
	desk.paper_release_control.button_pressed = false
	desk.bail_control.button_pressed = false
	desk.power_button.button_pressed = true
	for key in ["a", "index", "b"]:
		desk.set_model_key_depth(key, 1.0)
		desk.set_model_key_depth(key, 0.0)
		settle()
	check(machine.paper_loaded and machine.impressions.size() == 2, "Reloaded sheet takes two impressions")
	if machine.impressions.size() == 2:
		check(machine.impressions[1].line == machine.impressions[0].line + 1, "Restored paper feed advances the writing line")
	if not failures:
		print("SERENA_FEED_SERVICE_POINTER_OK")
	quit(1 if failures else 0)
