extends SceneTree

const Desk := preload("res://machines/serena/SerenaDesk.tscn")
var desk
var failures := 0

func _initialize():
	call_deferred("verify")

func check(condition: bool, description: String):
	if not condition:
		failures += 1
		push_error(description)

func settle():
	desk.mechanism.tick(1.0)
	desk.view.advance_service(1.0, desk.mechanism.motor.speed)
	desk.refresh_display()

func visible_spans(medium: String) -> int:
	var visible := 0
	for span in desk.view.consumable_spans.get(medium, []):
		if span.visible:
			visible += 1
	return visible

func mouse_button(index: MouseButton, pressed: bool, position: Vector2):
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = index
	event.pressed = pressed
	root.push_input(event, true)

func mouse_drag(position: Vector2, delta: Vector2, pan: bool):
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	event.relative = delta
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	event.ctrl_pressed = pan
	root.push_input(event, true)

func verify():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		push_error("Run this test with an isolated user directory")
		quit(1)
		return
	root.size = Vector2i(1400, 900)
	desk = Desk.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	for frame in 2:
		await process_frame
	var view = desk.view
	check(view.camera_mode == 0 and desk.view_selector.get_item_text(0) == "Free camera",
		"Free camera is the initial selection")
	var at: Vector2 = view.get_global_rect().get_center()
	var initial: Transform3D = view.camera.transform
	mouse_button(MOUSE_BUTTON_RIGHT, true, at)
	mouse_drag(at + Vector2(70, 24), Vector2(70, 24), false)
	mouse_button(MOUSE_BUTTON_RIGHT, false, at + Vector2(70, 24))
	desk.refresh_display()
	check(not view.camera.transform.basis.is_equal_approx(initial.basis), "Right mouse orbit reaches the viewport")
	mouse_button(MOUSE_BUTTON_RIGHT, true, at)
	mouse_drag(at + Vector2(30, 15), Vector2(30, 15), true)
	mouse_button(MOUSE_BUTTON_RIGHT, false, at + Vector2(30, 15))
	check(not view.camera_pan.is_zero_approx(), "Ctrl+right drags the camera target")
	var former_zoom: float = view.camera_zoom
	mouse_button(MOUSE_BUTTON_WHEEL_UP, true, at)
	check(view.camera_zoom < former_zoom, "Mouse wheel zooms in the viewport")
	var orientation: Vector2 = view.camera_orbit
	view.camera_mode = 7
	desk.refresh_display()
	view.camera_mode = 0
	desk.refresh_display()
	check(view.camera_orbit.is_equal_approx(orientation), "Leaving a preset restores the prior free-camera framing")
	desk.locate(0)
	check(view.camera_mode == 0 and view.camera_orbit.is_equal_approx(orientation),
		"Carrier positioning keeps the free camera")
	var rig_parts := ["RibbonLoadLever", "TapeLoadLever", "RibbonRoute0", "RibbonRoute5",
		"CorrectionRoute0", "CorrectionRoute5", "TapeGuideRelease", "TapeSeparator", "TapeFeedSwing"]
	check(view.parts.has_all(rig_parts), "All loading controls and route endpoints are imported")
	desk.on_loading_menu(3)
	check(view.service.away.is_empty(), "The loading menu requires the matching lever")
	check(desk.request_load("ribbon"), "Ribbon load lever opens")
	settle()
	check(view.parts.RibbonLift.position.y > view.rest.RibbonLift.origin.y + 0.95, "Ribbon load raises the guides")
	check(not desk.request_load("tape"), "Tape load lever is mechanically interlocked")
	check(desk.service_request("cassette"), "Cartridge lifts in ribbon load")
	settle()
	check(visible_spans("ribbon") == 0 and visible_spans("tape") == 5, "Removed ribbon clears only its route")
	check(desk.service_request("cassette"), "Cartridge seats for threading")
	settle()
	check(not desk.request_load("ribbon"), "Unthreaded ribbon holds the load lever open")
	for index in 5:
		check(desk.thread_consumable(), "Each ribbon guide accepts the next segment")
		desk.refresh_display()
		check(visible_spans("ribbon") == index + 1, "Only threaded ribbon segments are visible")
	check(desk.request_load("ribbon"), "Threaded ribbon returns to type")
	settle()
	check(desk.request_load("tape"), "Correction tape load opens with the ribbon seated")
	settle()
	check(view.parts.TapeSeparator.rotation.x > 0.50 and view.parts.TapeFeedSwing.rotation.y < -0.50,
		"Tape load swings the separator and feed wheel out of the threading path")
	check(not desk.service_request("takeup"), "Supply spool lifts first")
	check(desk.service_request("supply"), "Supply spool lifts with the cartridge seated")
	settle()
	check(desk.service_request("takeup"), "Take-up spool lifts second")
	settle()
	check(desk.service_request("supply"), "Supply spool seats first")
	settle()
	check(not desk.service_request("takeup"), "Take-up spool remains out until the leader is through the guides")
	for index in 5:
		check(desk.thread_consumable(), "Each tape guide accepts the next segment")
		desk.refresh_display()
		check(visible_spans("tape") == index + 1, "Only threaded tape segments are visible")
		if index == 3:
			check(desk.service_request("takeup"), "Take-up spool seats after the guides")
			settle()
	check(desk.request_load("tape"), "Threaded correction tape returns to type")
	settle()
	check(view.camera_mode == 0 and view.camera_orbit.is_equal_approx(orientation), "Servicing never forces a camera preset")
	desk.power_button.button_pressed = true
	for key in ["m", "correct", "m"]:
		desk.strike_key(key)
		desk.mechanism.tick(1.0)
	check(desk.mechanism.impressions.size() == 2 and desk.mechanism.impressions.back().kind == "lift",
		"Machine prints and corrects after both load sequences")
	desk.machine_audio.silence()
	if failures == 0:
		print("SERENA_LOADING_CAMERA_OK")
	quit(1 if failures else 0)
