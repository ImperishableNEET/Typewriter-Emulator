extends "clutch_pointer.gd"

const Cycle := preload("res://machines/serena/SelectricCycle.gd")

func test_powered(pitch: int) -> void:
	var model := Cycle.new()
	var steps: Array[String] = []
	model.backspaced.connect(func(cycle): steps.append(cycle.key))
	model.pitch = pitch
	model.locate(0)
	model.set_power(true)
	model.tick(1.0)
	var step := model.column_step()
	for key in ["backspace", "correct"]:
		var origin := model.position
		check(model.strike(key), "Start powered " + key)
		var record := model.active
		var duration := model.cycle_duration(record)
		check(is_equal_approx(duration * model.drive_speed(), 360.0), "The operational cam makes one revolution")
		model.tick(duration * 0.26)
		var before_drive := model.pose(record, model.phase)
		check(is_equal_approx(before_drive.position, float(origin)) and before_drive.backspace_index_inhibit > 0.95,
			"The index interlock is in place before the driver pulls the drum")
		model.tick(duration * 0.24)
		var pull := model.pose(record, model.phase)
		check(pull.backspace_driver > 0.0 and pull.backspace_pawl > 0.95 and pull.backspace_cam > before_drive.backspace_cam
			and pull.backspace_ratchet > 0.0 and pull.backspace_ratchet < step,
			"The engaged driver pulls the drum before the carrier settles")
		check(is_equal_approx(pull.position, float(origin) - pull.backspace_ratchet), "The cable and carrier agree")
		check(pull.backspace_keylever > 0.95 and (pull.correction_key > 0.95) == (key == "correct")
			and (pull.backspace > 0.95) == (key == "backspace"), "Both keys move the lever and only their own cap")
		var armed: bool = key == "correct"
		check(model.correction_armed == armed and (pull.correction_inhibit > 0.95) == armed, "Only Correct arms the inhibit")
		model.tick(duration)
		check(model.position == origin - step and model.line == 0.0 and model.platen_turn == 0.0,
			"Each key retreats one pitch without indexing the paper")
		check(model.print_count == 0 and model.impressions.is_empty() and model.correction_feed == 0,
			"Neither backspace key prints or advances tape")
		var replay := model.pose(model.last, 0.5)
		check(is_equal_approx(replay.position, pull.position) and is_equal_approx(replay.backspace_ratchet, pull.backspace_ratchet),
			"Replay retraces the live drum and carrier")
		var home := model.pose(model.last, 1.0)
		check(home.backspace_pawl == 0.0 and home.backspace_driver == 0.0 and home.backspace_index_inhibit == 0.0,
			"The linkage restores at the cam stop")
	check(steps == ["backspace", "correct"], "Replay does not emit a second movement event")
	check(model.strike("space"), "Space may cancel an armed correction")
	var cancel_position := model.position
	model.tick(1.0)
	check(model.position == cancel_position and not model.correction_armed and model.correction_feed == 0,
		"Cancel resets the trigger without moving the carrier or tape")
	model.set_margin("left", cancel_position)
	check(model.strike("backspace"), "Backspace can cycle against the margin")
	model.tick(1.0)
	check(model.position == cancel_position and model.pose(model.last, 1.0).backspace_ratchet == 0.0, "No carrier motion beyond the left margin")
	check(model.strike("margin_release"), "Margin release enables travel past the stop")
	model.tick(1.0)
	check(model.strike("backspace"), "Backspace starts beyond the released stop")
	model.tick(1.0)
	check(model.position == cancel_position - step, "Released travel retains a full pitch")
	model.locate(Cycle.MIN_POSITION)
	check(model.strike("correct"), "Correct may arm against the physical track limit")
	model.tick(1.0)
	check(model.position == Cycle.MIN_POSITION and model.correction_armed, "Correct cannot cross the physical stop")
	check(model.strike("t"), "The armed strike can operate at the track limit")
	model.tick(1.0)
	check(model.position == Cycle.MIN_POSITION and model.correction_feed == 1 and not model.correction_armed
		and model.impressions.is_empty() and not model.last.get("paper_contact", false), "One correcting strike resets the mode and advances the tape")

func trip_key(code: Key):
	var bail := key_pixel("clutch_trip")
	check(bail.is_finite(), "The mouse can reach the tilted machine’s power lockout")
	if not bail.is_finite():
		return
	button(bail, MOUSE_BUTTON_LEFT, true)
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)
	button(bail, MOUSE_BUTTON_LEFT, false)

func test_hand(pitch: int):
	machine.pitch = pitch
	for code in [KEY_BACKSPACE, KEY_INSERT]:
		var origin: int = machine.position
		trip_key(code)
		check(machine.active.get("hand_driven", false) and machine.phase == 0.0, "The lockout permits a hand-driven trip")
		turn_arc(170.0)
		check(machine.phase > 0.45 and machine.phase < 0.50 and machine.position == origin,
			"A near-half turn engages the driver without reaching the next tooth")
		var stopped_at: float = machine.phase
		turn_arc(-35.0)
		machine.tick(1.0)
		check(is_equal_approx(stopped_at, machine.phase), "The tripped cam waits for positive wheel travel")
		turn_arc(100.0)
		turn_arc(95.0)
		check(machine.active.is_empty() and machine.position == origin - machine.column_step(),
			"Mouse handwheel completes one powered-backspace equivalent step")
		check(machine.correction_armed == (code == KEY_INSERT), "Only the hand-tripped Correct key arms tape")
	trip_key(KEY_T)
	turn_arc(185.0)
	check(not machine.correction_armed, "The hand-driven restrike restores correction mode")

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	test_powered(10)
	test_powered(12)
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
	settle()
	for id in ["paper_table", "platen", "case_left_release", "case_right_release", "margin_left_lift",
			"margin_right_lift", "pointer_lift", "case", "grille", "platen", "bottom_release", "chassis_tilt"]:
		check(desk.service_request(id), "Prepare bench " + id)
		settle()
	view.camera_mode = 11
	settle()
	test_hand(10)
	test_hand(12)
	if failures == 0:
		print("SERENA_BACKSPACE_DRIVE_OK")
	quit(0 if failures == 0 else 1)
