extends "pointer.gd"

func hold(id: String, ctrl := false, shifted := false) -> Vector2:
	var at := key_pixel(id)
	check(at.is_finite(), "Physical target reachable: " + id)
	if at.is_finite():
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		event.ctrl_pressed = ctrl
		event.shift_pressed = shifted
		view._gui_input(event)
	return at

func release(at: Vector2):
	button(at, MOUSE_BUTTON_LEFT, false)
	desk.refresh_display()

func cancel(at: Vector2):
	button(at, MOUSE_BUTTON_RIGHT, true)
	button(at, MOUSE_BUTTON_RIGHT, false)
	desk.refresh_display()

func offset_from(at: Vector2, displacement: Vector3) -> Vector2:
	return grab.screen_point(grab.pick(at).point + displacement)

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
	var hand = desk.paper_grab
	var at := hold("cover")
	if not at.is_finite():
		quit(1)
		return
	var cover_at: Vector2 = at - hand.actuation_axis.normalized() * maxf(32.0, hand.actuation_axis.length() * 0.75)
	drag(cover_at)
	desk.refresh_display()
	check(view.service.cover_open and hand.preview.get("cover", 1.0) < 0.5, "Cover pose previews without changing service state")
	cancel(cover_at)
	check(view.service.cover_position == 1.0 and hand.preview.is_empty(), "Right click restores cover")
	hold("cover")
	drag(cover_at)
	release(cover_at)
	machine.tick(1.0)
	view.advance_service(1.0, machine.motor.speed)
	desk.refresh_display()
	check(not view.service.cover_open and view.service.cover_position == 0.0, "Hinge drag closes the cover")
	machine.set_power(true)
	click_key("cover")
	machine.tick(1.0)
	view.advance_service(1.0, machine.motor.speed)
	desk.refresh_display()
	check(view.service.cover_open, "Ordinary cover movement works with the motor idling")
	click_key("cover")
	machine.tick(1.0)
	view.advance_service(1.0, machine.motor.speed)
	desk.refresh_display()
	desk.locate(0)
	machine.strike("m")
	machine.tick(1.0)
	var original_page: PackedByteArray = desk.Page.render(desk.sheet, machine.impressions).get_data()
	machine.set_power(false)
	desk.refresh_display()
	# The knob at each end is graspable from its side of the machine.
	view.camera_orbit.x = 0.27
	desk.refresh_display()
	at = hold("right_knob")
	if at.is_finite():
		var end: Vector2 = at + hand.actuation_axis.normalized() * maxf(5.0, hand.actuation_axis.length() * 3.0)
		drag(end)
		release(end)
	check(machine.line >= 0.5 and machine.ratchet_turn == machine.platen_turn, "Right knob feeds paper and ratchet together")
	var ratchet: float = machine.ratchet_turn
	var line: float = machine.line
	view.camera_orbit.x = -1.05
	desk.refresh_display()
	at = hold("left_knob", true)
	if at.is_finite():
		var end: Vector2 = at + hand.actuation_axis.normalized() * maxf(5.0, hand.actuation_axis.length() * 2.0)
		drag(end)
		release(end)
	check(machine.line > line and machine.ratchet_turn == ratchet and not machine.platen_variable,
		"Held left knob registers continuously and reseats without advancing the ratchet")
	at = hold("left_knob")
	if at.is_finite():
		var pushed: Vector2 = at + hand.lateral_axis * 14.0
		drag(pushed)
		desk.refresh_display()
		check(hand.variable and hand.preview.get("platen_variable", false), "Inward drag depresses the left knob")
		cancel(pushed)
		check(not machine.platen_variable and machine.ratchet_turn == ratchet, "Cancel releases the coupling without moving the ratchet")
	view.camera_orbit.x = 0.0
	desk.refresh_display()
	at = hold("bail")
	if at.is_finite():
		var end: Vector2 = at + hand.actuation_axis.normalized() * maxf(20.0, hand.actuation_axis.length() * 0.75)
		drag(end)
		release(end)
	check(machine.bail_open, "Bail can be swung open on the model")
	for side in ["left", "right"]:
		at = hold(side + "_roller")
		if at.is_finite():
			var direction := 1.0 if side == "left" else -1.0
			var end := offset_from(at, Vector3.RIGHT * direction * 5.0)
			drag(end)
			release(end)
	check(machine.bail_left_x > -13.0 and machine.bail_right_x < 10.0, "Each pressure roller slides independently")
	at = hold("sheet")
	check(hand.flexing_sheet(),"Mounted stock accepts a local grip with the feed rollers engaged")
	if at.is_finite():
		var base_line: float = machine.line
		var grip_point: Vector3 = grab.pick(at).point
		var end: Vector2 = grab.screen_point(grip_point+view.paper_direction()*5.4+Vector3.RIGHT*.65)
		drag(end)
		var local_slip: Vector2 = view.paper_flex.registration_at(grip_point.x)
		check(view.paper_flex.pull.length()>1.0 and local_slip.length()>.05,
			"A strong pointer pull bends the sheet and overcomes local feed resistance")
		check(machine.line == base_line and machine.paper_offset == 0.0,"A local pull leaves whole-sheet registration in place")
		var pin := InputEventMouseButton.new()
		pin.position = end
		pin.button_index = MOUSE_BUTTON_LEFT
		pin.ctrl_pressed = true
		view._gui_input(pin)
		var state: Dictionary = machine.paper_flex_state.duplicate(true)
		check(view.paper_flex.pinned and view.paper_flex.valid_state(state),"Ctrl on mouse-up pins a serializable grip")
		view.paper_flex.restore(state)
		var restored_slip: Vector2 = view.paper_flex.registration_at(grip_point.x)
		check(view.paper_flex.pinned and local_slip.distance_to(restored_slip)<.04,"Pinned shape and slip survive restoration")
		at = hold("sheet")
		if at.is_finite():
			drag(at+Vector2(12.,9.))
			cancel(at)
		check(machine.paper_flex_state == state,"Cancelling a regrip restores the previous pin")
		view.paper_flex.relax()
		view.paper_flex.tick(2.)
		check(view.paper_flex.pull == Vector3.ZERO and view.paper_flex.registration_at(grip_point.x) == restored_slip,
			"Springback releases the bend and retains the settled feed displacement")
		view.paper_flex.restore({})
		machine.paper_flex_state = {}
		view.paper_flex.tick(0.)
	click_key("paper_release")
	desk.refresh_display()
	check(machine.paper_released, "The actual lever releases the feed rollers")
	line = machine.line
	at = hold("sheet")
	if at.is_finite():
		var end := offset_from(at, Vector3.RIGHT * 1.7 + view.paper_direction() * 2.5)
		drag(end)
		desk.refresh_display()
		check(view.paper_offset > 1.0 and machine.paper_offset == 0.0, "The paper itself moves while held")
		release(end)
	check(machine.paper_offset > 1.0 and machine.line > line, "Released paper registers laterally and along the feed")
	at = hold("sheet", false, true)
	if at.is_finite():
		var end := offset_from(at, Vector3.RIGHT * 2.0)
		drag(end)
		release(end)
	check(machine.paper_skew > 0.01, "Shift-drag rotates the paper on the platen")
	check(machine.impressions.size() == 1 and not machine.impressions[0].has("paper_offset"),
		"Registration keeps the deposited impression attached to its original stock coordinates")
	check(original_page == desk.Page.render(desk.sheet, machine.impressions).get_data(),
		"Moving the stock does not shift existing artwork in the exported paper coordinates")
	var skew: float = machine.paper_skew
	var lateral: float = machine.paper_offset
	line = machine.line
	at = hold("sheet")
	if at.is_finite():
		var end := offset_from(at, view.paper_direction() * 16.0)
		drag(end)
		release(end)
	check(not machine.paper_loaded and view.loose_stock.visible, "Pulling the released sheet clear stages it beside the machine")
	at = hold("loose_sheet")
	if at.is_finite():
		var end: Vector2 = grab.screen_point(view.PLATEN_CENTER + Vector3(0.0, 2.6, -0.4))
		drag(end)
		release(end)
	check(machine.paper_loaded and not view.loose_stock.visible, "Dragging stock to the platen reinserts it")
	check(machine.line == line and machine.paper_skew == skew and machine.paper_offset == lateral,
		"Reinsertion keeps the sheet and its registration")
	click_key("paper_release")
	machine.set_power(true)
	machine.strike("m")
	machine.tick(1.0)
	check(machine.impressions.size() == 2 and machine.impressions.back().get("paper_offset", 0.0) == lateral,
		"The next strike records the new location on the same stock")
	view.camera_orbit.x = -0.42
	desk.refresh_display()
	click_key("pitch")
	desk.refresh_display()
	check(machine.column_step() == 12 and desk.pitch_selector.selected == 1, "Model pitch changes escapement to 10 CPI")
	click_key("pitch")
	check(machine.column_step() == 10, "Model pitch returns to 12 CPI")
	view.camera_orbit.x = 0.48
	desk.refresh_display()
	click_key("spacing")
	desk.refresh_display()
	check(machine.line_spacing == 1.5, "Model spacing selects the middle detent")
	at = hold("spacing")
	if at.is_finite():
		var target: Vector2 = at + hand.actuation_axis.normalized() * maxf(24.0, hand.actuation_axis.length())
		drag(target)
		cancel(target)
	check(machine.line_spacing == 1.5, "Cancel preserves the original spacing detent")
	click_key("spacing")
	line = machine.line
	desk.strike_key("index")
	machine.tick(1.0)
	check(machine.line_spacing == 2.0 and is_equal_approx(machine.line, line + 2.0), "Model spacing controls the next index")
	desk.refresh_display()
	click_key("line_finder")
	check(machine.platen_detent_released, "Model line finder releases the platen detent")
	click_key("line_finder")
	check(not machine.platen_detent_released, "Model line finder reengages the platen detent")
	# Reseat the deposited sheet via both normal UI entry points.
	var kept: Array = machine.impressions.duplicate(true)
	var registration_line: float = machine.line
	var old_bail: bool = machine.bail_open
	var old_release: bool = machine.paper_released
	machine.set_paper_edge_guide(-.85)
	machine.paper_skew = .035
	machine.paper_offset = .25
	desk.refresh_display()
	at = hold("sheet")
	if at.is_finite():
		var bend_end := offset_from(at, view.paper_direction()*4.)
		drag(bend_end)
		var pin_event := InputEventMouseButton.new()
		pin_event.position = bend_end
		pin_event.button_index = MOUSE_BUTTON_LEFT
		pin_event.ctrl_pressed = true
		view._gui_input(pin_event)
	check(view.paper_flex.pinned and view.paper_flex.has_slip,"Sheet is pinned and displaced before reseating")
	at = key_pixel("sheet")
	check(at.is_finite(),"Bent sheet remains pickable")
	if at.is_finite():
		var double := InputEventMouseButton.new()
		double.position=at
		double.button_index=MOUSE_BUTTON_LEFT
		double.pressed=true
		double.double_click=true
		view._gui_input(double)
		button(at,MOUSE_BUTTON_LEFT,false)
	check(not view.paper_flex.pinned and not view.paper_flex.has_slip and machine.paper_flex_state.is_empty(),
		"Double-click removes the bend and settled slip")
	check(machine.paper_offset==machine.paper_edge_guide and machine.paper_skew==0. and machine.line==registration_line,
		"Double-click reseats the sheet at the current guide and platen line")
	check(machine.impressions==kept and machine.bail_open==old_bail and machine.paper_released==old_release,
		"Reseating preserves the ink, bail and feed release settings")
	machine.paper_offset = .4
	machine.paper_skew = -.04
	desk.refresh_display()
	check(not desk.straighten_sheet_button.disabled,"Paper controls expose Straighten sheet")
	desk.straighten_sheet_button.pressed.emit()
	check(machine.paper_skew==0. and machine.paper_offset==machine.paper_edge_guide and machine.impressions==kept,
		"Straighten sheet uses the same registered fit as double-click")
	if failures == 0:
		print("SERENA_PAPER_POINTER_OK")
	quit(0 if failures == 0 else 1)
