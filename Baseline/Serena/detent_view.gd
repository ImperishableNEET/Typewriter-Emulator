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
		check(desk.selector_readout.text.begins_with("Tilt detent seated · Rotate detent seated\n"), "Both stops seat at impact for " + key)
		check(desk.selector_readout.text.contains("%s key · Lowercase · Typeface %s" % [key.to_upper(), key]),
			"Replay identifies the lowercase key and typeface at contact")
		if key in ["m", "w"]:
			check_slow_takeup(key)
		if key == "w":
			desk.rotate_offset_preview.button_pressed = true
			check(desk.selector_readout.text.contains("Preview at contact: M"),
				"One tooth wraps from the lowercase half into the uppercase half")
			desk.rotate_offset_preview.button_pressed = false
		check(view.clutch_labels.active_parts.get("DetentTiltTip") and view.clutch_labels.active_parts.get("DetentRotateTip"), "Both tip callouts follow contact")
		for id in ["DetentTiltTip", "DetentRotateTip", "DetentCam"]:
			var anchor: Vector3 = view.parts[id].global_position
			check(view.camera.is_position_in_frustum(anchor), "Camera contains " + id + " on " + key)
		desk.seek(1.0)
		desk.refresh_display()
		check(desk.selector_readout.text.begins_with("Tilt detent clear · Rotate detent clear\n"), "Both stops release after " + key)
		desk.stop_replay()
	choose_view(view.Overview.MODE)
	check(machine.impressions.size() == 5, "Five live impressions across five replay inspections")
	choose_view(view.DETENT_VIEW)
	machine.set_shift(true)
	machine.tick(1)
	desk.strike_key("t")
	machine.tick(1)
	desk.seek(machine.timing("contact"))
	desk.refresh_display()
	check(desk.selector_readout.text.contains("T key · Uppercase · Typeface T"),
		"Replay uses the case recorded at selection")
	var saved_marks: Array = machine.impressions.duplicate(true)
	var element: Node3D = view.parts["Rotate"]
	desk.seek(0.0)
	desk.refresh_display()
	var home_basis := element.basis
	desk.rotate_offset_preview.button_pressed = true
	check(not element.basis.is_equal_approx(home_basis),
		"The indexing error is visible before the selector starts moving")
	desk.rotate_offset_preview.button_pressed = false
	desk.seek(machine.timing("contact"))
	desk.refresh_display()
	var healthy_basis := element.basis
	check(desk.rotate_offset_preview.visible, "The offset toggle appears during print replay")
	desk.rotate_offset_preview.button_pressed = true
	check(desk.selector_readout.text.contains("Preview at contact: N"),
		"One tooth moves the model from uppercase T to uppercase N")
	var nominal_trace: String = desk.selector_trace(machine.last, 0.0)
	var offset_trace: String = desk.selector_trace(machine.last, 1.0)
	check(nominal_trace.contains(",\"t\",upper,\"T\",\"T\",1,0,1.00000,0.00000,11.00000,1.00000,1.00000"),
		"The trace records the nominal T address and seated detents")
	check(offset_trace.contains(",\"t\",upper,\"T\",\"N\",1,0,1.00000,0.00000,12.00000,1.00000,1.00000"),
		"The trace separates selector effort from the displaced head")
	check(offset_trace.split("\ncontact,").size() == 2, "The exact contact phase appears once")
	check(desk.selector_readout.text.begins_with("Tilt detent seated · Rotate detent seated\n"),
		"The full-tooth comparison leaves both detents seated at contact")
	check(not element.basis.is_equal_approx(healthy_basis), "The preview changes the element pose")
	check(machine.impressions == saved_marks and machine.last.face.glyph == "T",
		"The comparison leaves the actual cycle and paper intact")
	var negative_basis: Basis
	for offset in [-0.25, 0.25]:
		desk.rotate_offset_amount.value = offset
		check(desk.selector_readout.text.contains("%+.2f teeth · Detent capture unresolved" % offset),
			"Fractional offsets show a signed displacement and leave capture unresolved")
		check(not desk.selector_readout.text.contains("Preview at contact:"),
			"Fractional offsets do not predict a glyph")
		var fractional: String = desk.selector_trace(machine.last, offset)
		check(fractional.contains(",\"T\",,1,0,1.00000,0.00000,%.5f,1.00000,1.00000,fractional_rotate_offset" % (11.0 + offset)),
			"The trace records signed head displacement and omits the contact glyph")
		if offset < 0:
			negative_basis = element.basis
		else:
			check(not element.basis.is_equal_approx(negative_basis), "Opposite offsets lead to distinct head poses")
	check(machine.impressions == saved_marks, "Fractional preview leaves the document intact")
	desk.stop_replay()
	desk.refresh_display()
	check(not desk.rotate_offset_preview.visible and not desk.rotate_offset_preview.button_pressed,
		"Returning to live view removes the preview")
	check(not desk.copy_selector_trace.visible, "The trace control appears only in print replay")
	choose_view(0)
	check(view.camera.cull_mask == 1, "Free camera restored")
	if failures == 0: print("SERENA_DETENT_VIEW_OK")
	quit(1 if failures else 0)

func check_slow_takeup(key: String):
	var contact: float = machine.timing("contact")
	var cycle: Dictionary = machine.last
	var nominal: Dictionary = machine.pose(cycle, contact)
	var preview: float = desk.slow_takeup_angle(cycle, contact)
	if key == "m":
		check(preview > nominal.rotate, "Spring-driven negative selection lags the tape at contact")
	else:
		check(is_equal_approx(preview, nominal.rotate), "Tape-driven positive selection reaches its target")
		check(desk.slow_takeup_angle(cycle, 1.0) > 0.0, "Spring-driven restoration still lags at cycle end")
	var head: Node3D = view.parts["Rotate"]
	desk.slow_takeup_preview.button_pressed = true
	var contact_pose := head.basis
	check(desk.selector_readout.text.contains("Detent capture unresolved"), "Lag preview labels detent capture as unresolved")
	check(desk.selector_trace(cycle, 0.0, true).contains("illustrative_slow_takeup"), "The trace identifies the qualitative preview")
	desk.seek(0.0)
	desk.refresh_display()
	check(is_zero_approx(desk.slow_takeup_angle(cycle, 0.0)), "Slow take-up starts at the nominal home")
	desk.seek(contact)
	desk.refresh_display()
	check(head.basis.is_equal_approx(contact_pose), "The head pose does not depend on scrub direction")
	desk.slow_takeup_preview.button_pressed = false
