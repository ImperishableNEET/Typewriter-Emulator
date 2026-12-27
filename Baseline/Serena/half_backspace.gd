extends "pointer.gd"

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
	desk.power_button.button_pressed = true
	machine.tick(1.0)
	for pitch in [10,12]:
		machine.pitch = pitch
		desk.locate(0)
		desk.refresh_display()
		var at := key_pixel("half_backspace")
		check(at.is_finite(), "Half backspace is reachable")
		if not at.is_finite(): break
		button(at, MOUSE_BUTTON_LEFT, true)
		var end: Vector2 = at + desk.paper_grab.actuation_axis.normalized() * 100
		drag(end)
		var step: int = machine.column_step()
		check(machine.half_backspace > 0.99, "Hand pull moves lever")
		for i in 2:
			desk.strike_key("t")
			desk._process(0.01)
			machine.tick(1.0)
			check(not machine.impressions.is_empty() and machine.impressions[-1].position == i*step-step/2, "Held strike is offset")
		button(end, MOUSE_BUTTON_LEFT, false)
		check(machine.half_backspace == 0 and machine.position == 2*step, "Release restores ordinary position")
	if failures == 0: print("SERENA_HALF_BACKSPACE_OK")
	quit(int(failures > 0))
