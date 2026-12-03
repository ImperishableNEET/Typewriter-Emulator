extends "service_pointer.gd"

const ORBITS := [
	Vector2(0.0, 0.0), Vector2(2.50, 0.45), Vector2(2.75, 0.45),
	Vector2(-1.90, 0.20), Vector2(1.35, 0.20), Vector2(2.50, 0.05),
	Vector2(-1.90, -0.40), Vector2(1.35, -0.40), Vector2(0.0, -0.80),
	Vector2(0.0, -1.13), Vector2(2.75, 0.80), Vector2(0.0, 0.85),
]

func target_pixel(id: String, require_travel: bool) -> Vector2:
	if not require_travel or not desk.service_grab.CABINET_CONTROLS.has(id):
		return key_pixel(id)
	# A hinge pin is clickable, but the dragged surface needs leverage.
	for mesh: MeshInstance3D in grab.targets:
		if grab.targets[mesh] != id or not mesh.is_visible_in_tree():
			continue
		var faces: PackedVector3Array = grab.surfaces.get(mesh, mesh.mesh.get_faces())
		for index in range(0, faces.size(), 3):
			var point := mesh.to_global((faces[index] + faces[index + 1] + faces[index + 2]) / 3.0)
			if view.camera.is_position_behind(point):
				continue
			var at: Vector2 = grab.screen_point(point)
			var end: Vector3 = view.cabinet_grab_end(id, point, view.service.away.has(id))
			if at.distance_to(grab.screen_point(end)) >= 5.0 and grab.pick(at).get("id") == id:
				return at
	return Vector2.INF

func locate_target(id: String, require_travel := false) -> Vector2:
	var at := target_pixel(id, require_travel)
	if at.is_finite():
		return at
	for orbit in ORBITS:
		view.camera_orbit = orbit
		desk.refresh_display()
		at = target_pixel(id, require_travel)
		if at.is_finite():
			return at
	check(false, "Cannot find cabinet control " + id)
	return Vector2.INF

func cabinet_click(id: String):
	var at := locate_target(id)
	if at.is_finite():
		button(at, MOUSE_BUTTON_LEFT, true)
		button(at, MOUSE_BUTTON_LEFT, false)
	settle()

func cabinet_drag(id: String, direction := 1.0, cancel := false):
	var at := locate_target(id, true)
	if not at.is_finite():
		return
	button(at, MOUSE_BUTTON_LEFT, true)
	check(desk.service_grab.id == id, "Cabinet gesture started for %s (%s)" % [id, desk.document_notice.text])
	var travel: Vector2 = desk.service_grab.travel
	check(travel.length() >= 3.0, "Cabinet gesture has a visible direction for " + id)
	var end := at + travel * direction
	drag(end)
	desk.refresh_display()
	if cancel:
		check(float(desk.service_grab.preview.get(id, -1.0)) >= 0.9, "The paper table follows the drag before committing")
		button(end, MOUSE_BUTTON_RIGHT, true)
		button(end, MOUSE_BUTTON_RIGHT, false)
	else:
		button(end, MOUSE_BUTTON_LEFT, false)
	settle()

func check_state(id: String, open: bool):
	check(view.service.away.has(id) == open, "%s should be %s (%s)" % [id, "released" if open else "seated", desk.document_notice.text])

func set_platen_latches(released: bool):
	for id in ["platen_right_latch", "platen_left_latch"]:
		cabinet_click(id)
		check(view.service.platen_latches[id] == released, "Platen latch moved independently: " + id)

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
	click_through_window("power_on")
	settle()
	check(machine.powered and desk.power_button.button_pressed, "Power rocker turns the motor on through the window")
	click_through_window("power_off")
	settle()
	check(not machine.powered and not desk.power_button.button_pressed, "Power rocker turns the motor off through the window")
	cabinet_click("cover")
	view.camera_orbit = Vector2(0.0, -1.13)
	settle()
	cabinet_drag("bottom")
	check_state("bottom", true)
	cabinet_click("power_on")
	check(not machine.powered, "An opened inspection pan blocks power")
	view.camera_orbit = Vector2(0.0, -1.13)
	settle()
	cabinet_drag("bottom")
	check_state("bottom", false)
	view.camera_orbit = Vector2.ZERO
	settle()
	cabinet_click("cover")
	view.camera_mode = 5
	settle()
	cabinet_click("case")
	check_state("case", false)
	check(desk.document_notice.text.contains("platen"), "Seated platen blocks the upper cabinet")
	cabinet_click("paper_table")
	check_state("paper_table", false)
	desk.locate(0)
	desk.bail_control.button_pressed = true
	desk.paper_release_control.button_pressed = true
	desk.change_sheet()
	settle()

	cabinet_drag("paper_table", -1.0)
	check_state("paper_table", false)
	cabinet_drag("paper_table", 1.0, true)
	check_state("paper_table", false)
	cabinet_drag("paper_table")
	check_state("paper_table", true)
	cabinet_click("platen_right_latch")
	check(view.service.platen_latches.platen_right_latch and not view.service.platen_latches.platen_left_latch,
		"Releasing the right latch leaves the left engaged")
	cabinet_click("platen")
	check_state("platen", false)
	check(desk.document_notice.text.contains("both"), "One latch keeps the platen seated")
	cabinet_click("platen_left_latch")
	cabinet_drag("platen")
	check_state("platen", true)
	cabinet_drag("case_left_release")
	check_state("case_left_release", true)
	check_state("case_right_release", false)
	cabinet_click("margin_left_lift")
	check_state("margin_left_lift", false)
	cabinet_click("case_right_release")
	check_state("case_right_release", true)
	for id in ["margin_left_lift", "margin_right_lift"]:
		cabinet_click(id)
		check_state(id, true)
	cabinet_click("case")
	check_state("case", false)
	check(desk.document_notice.text.contains("pointer"), "The red pointer blocks removal even with both margin levers raised")
	cabinet_click("pointer_lift")
	check_state("pointer_lift", true)
	cabinet_drag("case")
	check_state("case", true)
	check(view.parts.Cover.get_parent() == view.parts.CaseShell and view.parts.CaseShell.position.x < -45.0, "The cover stays with the lifted cabinet")
	cabinet_click("bottom_release")
	check_state("bottom_release", false)
	cabinet_drag("grille")
	check_state("grille", true)
	cabinet_drag("platen")
	check_state("platen", false)
	set_platen_latches(false)
	cabinet_click("chassis_tilt")
	check_state("chassis_tilt", false)
	cabinet_drag("bottom_release")
	check_state("bottom_release", true)
	cabinet_drag("chassis_tilt")
	check_state("chassis_tilt", true)
	cabinet_click("bottom_release")
	check_state("bottom_release", true)
	cabinet_click("power_on")
	check(not machine.powered, "A tilted chassis blocks power")

	cabinet_drag("chassis_tilt")
	check_state("chassis_tilt", false)
	cabinet_drag("bottom_release")
	check_state("bottom_release", false)
	set_platen_latches(true)
	cabinet_drag("platen")
	check_state("platen", true)
	cabinet_drag("grille")
	check_state("grille", false)
	cabinet_drag("case")
	check_state("case", false)
	for id in ["pointer_lift", "margin_right_lift", "margin_left_lift", "case_right_release", "case_left_release"]:
		cabinet_click(id)
		check_state(id, false)
	cabinet_drag("platen")
	check_state("platen", false)
	set_platen_latches(false)
	cabinet_drag("paper_table")
	check(view.service.away.is_empty(), "The full cabinet and chassis sequence is reversible")
	desk.change_sheet()
	desk.bail_control.button_pressed = false
	desk.paper_release_control.button_pressed = false
	settle()
	cabinet_click("power_on")
	desk.strike_key("m")
	machine.tick(1.0)
	check(machine.powered and machine.impressions.size() == 1, "The reassembled machine powers up and prints")
	if failures == 0:
		print("SERENA_CABINET_POINTER_OK")
	quit(0 if failures == 0 else 1)
