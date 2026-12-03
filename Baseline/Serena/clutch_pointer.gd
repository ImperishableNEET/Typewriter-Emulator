extends "service_pointer.gd"
## Exercise the inspection controls on actual imported mesh surfaces.

func button(where: Vector2, which: MouseButton, pressed: bool):
	var event := InputEventMouseButton.new()
	event.position = view.get_global_transform_with_canvas() * where
	event.global_position = event.position
	event.button_index = which
	event.button_mask = (1 << (which - 1)) if pressed else 0
	event.pressed = pressed
	root.push_input(event, true)

func drag(where: Vector2, buttons := MOUSE_BUTTON_MASK_LEFT):
	var event := InputEventMouseMotion.new()
	event.position = view.get_global_transform_with_canvas() * where
	event.global_position = event.position
	event.button_mask = buttons
	root.push_input(event, true)

func turn_arc(degrees: float, cancel := false) -> void:
	var at := key_pixel("clutch_grip")
	check(at.is_finite(), "Hand cycle wheel is reachable from the inspection view")
	if not at.is_finite():
		return
	button(at, MOUSE_BUTTON_LEFT, true)
	var hand = desk.service_grab
	check(hand.id == "clutch_grip", "Hand wheel accepted the grip: " + desk.document_notice.text)
	if hand.id != "clutch_grip":
		button(at, MOUSE_BUTTON_LEFT, false)
		return
	var center: Vector3 = hand.wheel_center
	var radius: Vector3 = hand.wheel_radius
	var axis: Vector3 = hand.wheel_plane.normal
	for step in range(1, 9):
		at = grab.screen_point(center + radius.rotated(axis, deg_to_rad(degrees * step / 8.0)))
		drag(at)
	desk.refresh_display()
	if cancel:
		button(at, MOUSE_BUTTON_RIGHT, true)
		var before_orbit: Vector2 = view.camera_orbit
		desk._process(0.02)
		var motion := InputEventMouseMotion.new()
		motion.position = at + Vector2(15, 12)
		motion.relative = Vector2(15, 12)
		motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
		view._gui_input(motion)
		check(view.camera_orbit == before_orbit, "Cancelling a hand-wheel grip consumes the right drag")
		button(at, MOUSE_BUTTON_RIGHT, false)
	button(at, MOUSE_BUTTON_LEFT, false)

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
	check(not view.service_target_visible("clutch_grip"), "Hand wheel is unavailable with the chassis seated")
	desk.locate(0)
	desk.bail_control.button_pressed = true
	desk.paper_release_control.button_pressed = true
	desk.change_sheet()
	settle()
	for id in ["paper_table", "platen", "case_left_release", "case_right_release", "margin_left_lift",
			"margin_right_lift", "pointer_lift", "case", "grille", "platen", "bottom_release", "chassis_tilt"]:
		check(desk.service_request(id), "Bench setup " + id + " " + desk.document_notice.text)
		settle()
	check(desk.hand_cycle_available(), "Tilted chassis permits hand cycling")
	view.camera_mode = 11
	settle()
	var drive_start: float = machine.operational_angle
	turn_arc(35.0)
	check(absf(fposmod(machine.operational_angle - drive_start, 360.0) - 35.0) < 0.1 and machine.active.is_empty(),
		"Mouse travel turns the idle operational shaft by the measured angle without tripping a key")
	var lockout := key_pixel("clutch_trip")
	check(lockout.is_finite(), "Power-off lockout is reachable from the inspection view")
	if lockout.is_finite():
		button(lockout, MOUSE_BUTTON_LEFT, true)
		check(machine.hand_lockout_held, "Pressing the exposed bail releases the lockout")
		button(lockout, MOUSE_BUTTON_RIGHT, true)
		button(lockout, MOUSE_BUTTON_RIGHT, false)
		check(not machine.hand_lockout_held and desk.service_grab.id.is_empty() and machine.active.is_empty(),
			"Right-click releases the lockout without tripping")
		button(lockout, MOUSE_BUTTON_LEFT, true)
		for pressed in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_B
			event.pressed = pressed
			root.push_input(event, true)
		button(lockout, MOUSE_BUTTON_LEFT, false)
		check(machine.active.get("key") == "b" and not machine.hand_lockout_held,
			"A keyboard letter trips the mechanism while the mouse holds the bail")
		turn_arc(185.0)
		check(machine.active.is_empty(), "Wheel completes the physically keyed cycle")

	lockout = key_pixel("clutch_trip")
	var key := key_pixel("m")
	check(key.is_finite() and lockout.is_finite(), "The inspection preset shows the lockout and printable M cap together")
	if not key.is_finite() or not lockout.is_finite():
		quit(1)
		return
	button(key, MOUSE_BUTTON_LEFT, true)
	button(key, MOUSE_BUTTON_LEFT, false)
	check(machine.active.is_empty(), "A print key alone cannot defeat the power-off lockout")
	button(lockout, MOUSE_BUTTON_LEFT, true)
	drag(key)
	button(key, MOUSE_BUTTON_LEFT, false)
	check(machine.active.get("key") == "m", "Dropping the held lockout gesture onto M trips M")
	view.camera_mode = 11
	settle()
	var start_phase: float = machine.phase
	turn_arc(-35.0)
	check(is_equal_approx(start_phase, machine.phase), "Reverse wheel motion leaves the stopped mechanism in place")
	turn_arc(45.0, true)
	check(machine.phase > start_phase and machine.phase < 1.0, "Partial wheel travel advances the tripped mechanism")
	var spring := view.parts.get("ClutchWinding") as MeshInstance3D
	check(spring != null and spring.get_blend_shape_count() == 1 and spring.get_blend_shape_value(0) > 0.9,
		"The driving end of the spring grips the pulley arbor during the turn")
	var paused_at: float = machine.phase
	desk._process(0.5)
	check(is_equal_approx(paused_at, machine.phase), "Right-click releases the wheel at its inspection angle")
	turn_arc(140.0)
	check(machine.active.is_empty(), "Regripping and completing a half revolution finishes the manual cycle")
	check(spring != null and spring.get_blend_shape_count() == 1 and spring.get_blend_shape_value(0) < 0.01,
		"The clutch spring releases the arbor at the opposite stop")
	if failures == 0:
		print("SERENA_CLUTCH_POINTER_OK")
	quit(0 if failures == 0 else 1)
