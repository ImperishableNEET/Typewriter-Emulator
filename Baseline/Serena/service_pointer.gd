extends "pointer.gd"

func settle():
	machine.tick(1.0)
	view.advance_service(1.0, machine.motor.speed)
	desk.refresh_display()

func hold_service(id: String, control := false) -> Vector2:
	var at := key_pixel(id)
	check(at.is_finite(), "Service target visible: " + id)
	if at.is_finite():
		var event := InputEventMouseButton.new()
		event.position = at
		event.pressed = true
		event.button_index = MOUSE_BUTTON_LEFT
		event.ctrl_pressed = control
		view._gui_input(event)
	return at

func move_service_part(id: String):
	var at := hold_service(id)
	if not at.is_finite():
		return
	var target: Vector2 = at + desk.service_grab.travel
	desk._process(0.01)
	check(grab.held == id, "Service mode keeps the pointer captured: " + id)
	drag(target)
	button(target, MOUSE_BUTTON_LEFT, false)
	settle()

func drag_leader(medium: String, step: int):
	var at := hold_service(medium + "_leader")
	var guide := key_pixel("%s_guide_%d" % [medium, step])
	check(guide.is_finite(), "Next thread guide is visible")
	if at.is_finite() and guide.is_finite():
		drag(guide)
		button(guide, MOUSE_BUTTON_LEFT, false)
	settle()

func wind(medium: String):
	var at := hold_service(medium + "_wind")
	if not at.is_finite():
		return
	var center: Vector2 = desk.service_grab.turn_center
	var radial := (at - center).normalized() * 18.0
	if radial.is_zero_approx():
		radial = Vector2.RIGHT * 18.0
	for step in range(6):
		drag(center + radial.rotated(step * PI / 7.0))
	button(center + radial.rotated(5.0 * PI / 7.0), MOUSE_BUTTON_LEFT, false)
	settle()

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
	machine.set_power(true)
	settle()
	click_key("cover")
	settle()
	check(not view.service.cover_open and machine.powered, "The powered idle cover closes on the model")
	var menu: MenuButton = desk.service_menu
	var popup := menu.get_popup()
	menu.show_popup()
	check(popup.visible and popup.get_item_text(0) == "Open cover", "Service menu opens with the available cover action")
	popup.id_pressed.emit(0)
	popup.hide()
	settle()
	check(view.service.cover_open, "Selecting the menu cover item opens it")
	machine.set_power(false)
	view.camera_mode = 7
	view.camera_orbit = Vector2.ZERO
	settle()
	click_key("element_latch")
	check(desk.service_grab.latch_open, "Lift the physical latch")
	move_service_part("element")
	check(view.service.away.has("element"), "Lift the typeball off its post")
	var at := hold_service("element", true)
	if at.is_finite():
		var end := at + Vector2(36.0, 0.0)
		drag(end)
		button(end, MOUSE_BUTTON_LEFT, false)
		settle()
	move_service_part("element")
	check(view.service.away.has("element"), "A misaligned ball cannot seat")
	at = hold_service("element", true)
	if at.is_finite():
		var end := at - Vector2(36.0, 0.0)
		drag(end)
		button(end, MOUSE_BUTTON_LEFT, false)
		settle()
	move_service_part("element")
	check(not view.service.away.has("element"), "The aligned ball seats on its post")
	click_key("element_latch")
	check(not desk.service_grab.latch_open, "Seat and lock the ball")
	click_key("ribbon_lever")
	settle()
	check(view.service.load_mode == "ribbon", "Move the visible ribbon load lever")
	move_service_part("cassette")
	check(view.service.away.has("cassette"), "Lift the actual ribbon cassette")
	move_service_part("cassette")
	check(not view.service.away.has("cassette") and int(view.service.threaded.ribbon) == 0, "Seat the cassette")
	for step in range(4):
		drag_leader("ribbon", step)
		check(int(view.service.threaded.ribbon) == step + 1, "Ribbon guide %d advances threading" % step)
	wind("ribbon")
	check(int(view.service.threaded.ribbon) == 5, "Winding the visible ribbon hub takes up slack")
	click_key("ribbon_lever")
	settle()
	check(view.service.load_mode.is_empty(), "Ribbon lever returns to type")
	click_key("tape_lever")
	settle()
	check(view.service.load_mode == "tape", "Move the visible correction-tape load lever")
	move_service_part("supply")
	move_service_part("takeup")
	check(view.service.away.has_all(["supply", "takeup"]), "Lift the two tape spools in order")
	move_service_part("supply")
	for step in range(4):
		drag_leader("tape", step)
		check(int(view.service.threaded.tape) == step + 1, "Tape guide %d advances threading" % step)
	move_service_part("takeup")
	wind("tape")
	check(int(view.service.threaded.tape) == 5, "Turning the take-up spool finishes threading")
	click_key("tape_lever")
	settle()
	check(view.service.load_mode.is_empty() and view.service.away.is_empty(), "Tape lever returns to type")
	desk.power_button.button_pressed = true
	desk.strike_key("m")
	machine.tick(1.0)
	desk.strike_key("correct")
	machine.tick(1.0)
	desk.strike_key("m")
	machine.tick(1.0)
	check(machine.impressions.size() == 2 and machine.impressions.back().kind == "lift", "The reassembled machine prints and corrects")
	if failures == 0:
		print("SERENA_SERVICE_POINTER_OK")
	quit(0 if failures == 0 else 1)
