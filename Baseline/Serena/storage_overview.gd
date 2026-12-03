extends "clutch_pointer.gd"

func key_event(code: Key, down: bool):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)
	desk.refresh_display()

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
	grab = view.pointer
	view.camera_mode = view.Overview.MODE
	desk.set_motor_power(true)
	machine.tick(1)
	var overview = view.overview_keys
	var hardware = overview.storage_hardware
	key_event(KEY_A, true)
	key_event(KEY_A, false)
	key_event(KEY_S, true)
	check(overview.displayed.has("s") and desk.selector_readout.text.contains("Blocked: S"), "A blocked S is exposed under keyboard input")
	check(overview.trains.trains.s.lever.rotation.x < deg_to_rad(2.0), "A blocked key stops short")
	key_event(KEY_S, false)
	check(not overview.displayed.has("s"), "Releasing a blocked attempt restores live history")
	machine.tick(180.0 * 0.4 / machine.drive_speed())
	key_event(KEY_S, true)
	key_event(KEY_S, false)
	key_event(KEY_D, true)
	var snapshot: Dictionary = machine.pose(machine.active, machine.phase).storage
	check(snapshot.queued == "s" and "d" in snapshot.blocked, "S remains latched after keyboard release and blocks D")
	check(overview.displayed == ["a", "s", "d"] and hardware.root.visible, "All three mechanisms share the cutaway")
	check(hardware.springs.s.visible and absf(hardware.springs.s.rotation.x) > 0 and absf(hardware.shaft.rotation.x) > 0, "Stored S bears on its latch beside the turned filter shaft")
	check(overview.trains.trains.s.interposer.position.y < overview.trains.trains.s.rest.y, "Stored interposer stays down independently of its keycap")
	key_event(KEY_D, false)
	machine.tick(1)
	desk.refresh_display()
	check(machine.impressions.size() == 2 and machine.impressions[0].face == "a" and machine.impressions[1].face == "s", "Only A and S print in order")
	desk.set_motor_power(false)
	machine.tick(1)
	desk.locate(0)
	desk.bail_control.button_pressed = true
	desk.paper_release_control.button_pressed = true
	desk.change_sheet()
	settle()
	for id in ["paper_table", "platen", "case_left_release", "case_right_release", "margin_left_lift",
			"margin_right_lift", "pointer_lift", "case", "grille", "platen", "bottom_release", "chassis_tilt"]:
		check(desk.service_request(id), "Prepare bench " + id)
		settle()
	view.camera_mode = 11
	settle()
	var bail := key_pixel("clutch_trip")
	check(bail.is_finite(), "Tilted chassis exposes the lockout")
	if bail.is_finite():
		button(bail, MOUSE_BUTTON_LEFT, true)
		key_event(KEY_A, true)
		key_event(KEY_A, false)
		button(bail, MOUSE_BUTTON_LEFT, false)
		turn_arc(72)
		button(key_pixel("clutch_trip"), MOUSE_BUTTON_LEFT, true)
		key_event(KEY_S, true)
		key_event(KEY_S, false)
		key_event(KEY_D, true)
		check(machine.queued_key == "s" and machine.blocked_keys.has("d"), "Mouse wheel and lockout handoff leaves S stored and D blocked")
		key_event(KEY_D, false)
		button(key_pixel("clutch_trip"), MOUSE_BUTTON_LEFT, false)
		turn_arc(114)
		check(machine.active.get("key") == "s", "Mouse handwheel picks up stored S")
		turn_arc(180)
		check(machine.active.is_empty() and machine.queued_key.is_empty(), "Hand cycling reaches the second stop")
	if failures == 0: print("SERENA_STORAGE_OVERVIEW_OK")
	quit(1 if failures else 0)
