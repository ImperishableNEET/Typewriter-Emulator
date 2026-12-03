extends "feed_service_pointer.gd"

func turn_spring(direction: float, cancel := false):
	var at := locate_target("rotate_spring")
	if not at.is_finite():
		return
	button(at, MOUSE_BUTTON_LEFT, true)
	check(desk.service_grab.id == "rotate_spring", "Mouse captures spring rim")
	var center: Vector2 = desk.service_grab.turn_center
	var radial := (at - center).normalized() * 18
	var end := at
	var was_released: bool = view.service.away.has("rotate_spring")
	for i in range(1, 26):
		end = center + radial.rotated(direction * TAU * i / 24)
		drag(end)
		if i == 12:
			desk.refresh_display()
			check(absf(desk.service_grab.preview.get("rotate_spring", -1.0) - 0.5) < 0.03, "Rim follows a half turn")
			check(not view.parts.RotateSpan1.visible, "Rotate tape develops visible slack")
			if cancel:
				break
	if cancel:
		button(end, MOUSE_BUTTON_RIGHT, true)
		button(end, MOUSE_BUTTON_RIGHT, false)
	else:
		button(end, MOUSE_BUTTON_LEFT, false)
	settle()
	check_state("rotate_spring", was_released if cancel else not was_released)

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
	for part in ["deflector", "rear_roll", "front_roll"]:
		feed_drag(part)
	check(not desk.service_request("tilt_tape"), "Cardholder blocks tape access")
	feed_drag("cardholder")
	choose_view(4)
	settle()
	check(not desk.service_request("rotate_spring"), "Tilt tape comes out first")
	feed_drag("tilt_tape", true)
	feed_drag("tilt_tape")
	check(not view.parts.TiltSpan0.visible and view.parts.RotateSpan0.visible, "Only tilt tape unroutes")
	check(not desk.service_request("cardholder") and not desk.service_request("rotate_tape"), "Cardholder and tension interlocks")
	turn_spring(1.0, true)
	check(view.parts.RotateSpan1.visible, "Cancelling restores tension")
	turn_spring(1.0)
	feed_drag("rotate_tape")
	check(not desk.service_request("tilt_tape") and not desk.service_request("rotate_spring"), "Loose rotate tape blocks reassembly")
	desk.power_button.button_pressed = true
	check(not machine.powered and not desk.hand_cycle_available(), "Disassembled selector blocks drive")
	feed_drag("rotate_tape", true)
	feed_drag("rotate_tape")
	turn_spring(-1.0, true)
	turn_spring(-1.0)
	feed_drag("tilt_tape")
	check(view.parts.RotateSpan1.visible and view.parts.TiltSpan1.visible, "Both tapes back on pulleys")
	choose_view(16)
	settle()
	for part in ["cardholder", "rear_roll", "front_roll", "deflector"]:
		feed_drag(part)
	# Inspect both rotate extremes in the refitted, unpowered machine.
	var access := ["case_left_release", "case_right_release", "margin_left_lift", "margin_right_lift",
		"pointer_lift", "case", "grille", "platen", "bottom_release", "chassis_tilt"]
	for id in access:
		check(desk.service_request(id), "Reach handwheel after refit: " + id)
		settle()
	for key in ["m", "w"]:
		check(desk.set_hand_lockout(true), "Lockout bail permits manual trip")
		desk.strike_key(key)
		desk.set_hand_lockout(false)
		check(machine.active.get("hand_driven", false), "Refitted selector trips by hand")
		var angle: float = 180 * machine.timing("contact")
		check(desk.turn_hand_cycle(angle), "Handwheel reaches contact")
		if not machine.active.is_empty():
			var pose: Dictionary = machine.pose(machine.active, machine.phase)
			check(is_equal_approx(pose.tilt, 2) and is_equal_approx(pose.rotate, -5 if key == "m" else 5),
				"Manual stroke reaches the expected element address for " + key)
		desk.turn_hand_cycle(181.0 - angle)
		check(machine.active.is_empty(), "Clutch stops after the manual stroke")
	access.reverse()
	for id in access:
		check(desk.service_request(id), "Restore cabinet after hand test: " + id)
		settle()
	cabinet_drag("platen")
	set_platen_latches(false)
	cabinet_drag("paper_table")
	desk.change_sheet()
	desk.paper_release_control.button_pressed = false
	desk.bail_control.button_pressed = false
	desk.power_button.button_pressed = true
	for key in ["m", "w"]:
		desk.set_model_key_depth(key, 1.0)
		desk.set_model_key_depth(key, 0.0)
		settle()
		check(not machine.impressions.is_empty() and machine.impressions.back().face == key, "Reassembled machine prints " + key)
	var rows := ["13784z25609", "xudcltnekhb", "mvrao[.'isw", "gf;,/j=pqy-"]
	for shifted in [false, true]:
		machine.locate(-600)
		machine.set_shift(shifted)
		machine.tick(1.0)
		for row in rows.size():
			for col in rows[row].length():
				var key: String = rows[row][col]
				check(machine.strike(key), "Chart key starts after refit")
				var pose: Dictionary = machine.pose(machine.active, machine.timing("contact"))
				check(is_equal_approx(pose.tilt, row) and is_equal_approx(pose.rotate, col - 5 + 11 * int(shifted)), "Restored address for " + key)
				machine.tick(1.0)
	if not failures:
		print("SERENA_TAPE_SERVICE_POINTER_OK")
	quit(1 if failures else 0)
