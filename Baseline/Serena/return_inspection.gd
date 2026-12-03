extends "service_pointer.gd"
## Replays a powered return after the real service procedure has removed the sheet.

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
	await process_frame
	await process_frame
	desk.locate(400)
	desk.set_motor_power(true)
	settle()
	desk.strike_key("return")
	settle()
	check(desk.last_return_operation.get("key") == "return", "Completed Return is available for inspection")
	desk.set_motor_power(false)
	settle()
	desk.locate(0)
	desk.bail_control.button_pressed = true
	desk.paper_release_control.button_pressed = true
	desk.change_sheet()
	settle()
	for id in ["paper_table", "platen", "case_left_release", "case_right_release", "margin_left_lift",
			"margin_right_lift", "pointer_lift", "case", "grille", "platen", "bottom_release", "chassis_tilt"]:
		check(desk.service_request(id), "Cabinet procedure: " + id)
		settle()
	choose_view(13)
	desk.refresh_display()
	check(view.camera.cull_mask == 8 and not desk.replay_button.disabled, "Tilted return inspection is available")
	var live_position: int = machine.position
	var live_line: float = machine.line
	desk.seek(0.2)
	desk.refresh_display()
	var early: Vector3 = view.parts.Carrier.global_position
	desk.seek(0.75)
	desk.refresh_display()
	check(early.distance_to(view.parts.Carrier.global_position) > 1.0, "Scrubbing moves the illustrated carrier")
	check(not machine.powered and not machine.paper_loaded and machine.position == live_position
		and machine.line == live_line and machine.active.is_empty(), "Recorded motion preserves live service state")
	desk.set_motor_power(true)
	check(not machine.powered, "Tilted chassis still blocks actual motor power")
	view.camera_mode = 0
	desk.refresh_display()
	check(not desk.replay and desk.replay_button.disabled, "Free camera returns to the live service position")
	if failures == 0:
		print("SERENA_RETURN_INSPECTION_OK")
	quit(0 if failures == 0 else 1)
