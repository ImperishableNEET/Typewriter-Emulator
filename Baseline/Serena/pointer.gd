extends SceneTree

const Desk := preload("res://machines/serena/SerenaDesk.tscn")
var failures := 0
var desk
var machine
var view
var grab

func _initialize():
	call_deferred("run")

func check(condition: bool, description: String):
	if not condition:
		failures += 1
		push_error(description)

func choose_view(mode: int):
	var index: int = desk.view_selector.get_item_index(mode)
	check(index >= 0, "View menu contains camera mode %d" % mode)
	if index >= 0:
		desk.view_selector.select(index)
		desk.view_selector.item_selected.emit(index)
		desk.refresh_display()

func button(where: Vector2, which: MouseButton, pressed: bool):
	var event := InputEventMouseButton.new()
	event.position = where
	event.button_index = which
	event.pressed = pressed
	view._gui_input(event)

func drag(where: Vector2, buttons := MOUSE_BUTTON_MASK_LEFT):
	var event := InputEventMouseMotion.new()
	event.position = where
	event.button_mask = buttons
	view._gui_input(event)

func key_pixel(id: String) -> Vector2:
	for mesh: MeshInstance3D in grab.targets:
		var kind: String = grab.targets[mesh]
		if kind != id and not (kind == "tab_rocker" and id in ["tab_set", "tab_clear"]) \
				and not (kind == "power_rocker" and id in ["power_on", "power_off"]):
			continue
		if not mesh.is_visible_in_tree() or not mesh.mesh:
			continue
		var faces: PackedVector3Array = grab.surfaces.get(mesh, mesh.mesh.get_faces())
		for index in range(0, faces.size(), 3):
			var point := mesh.to_global((faces[index] + faces[index + 1] + faces[index + 2]) / 3.0)
			var at: Vector2 = grab.screen_point(point)
			if not view.camera.is_position_behind(point) and grab.pick(at).get("id") == id:
				return at
	return Vector2.INF

func click_key(id: String):
	var at := key_pixel(id)
	check(at.is_finite(), "Cannot find " + id)
	if at.is_finite():
		button(at, MOUSE_BUTTON_LEFT, true)
		button(at, MOUSE_BUTTON_LEFT, false)

func click_through_window(id: String):
	var at := key_pixel(id)
	var screen: Vector2 = view.get_global_transform_with_canvas() * at
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = screen
		event.global_position = screen
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)

func move_stop(side: String, columns: int, cancel := false) -> bool:
	var id := side + "_margin"
	var at := key_pixel(id)
	check(at.is_finite(), "Cannot find " + id)
	if not at.is_finite():
		return false
	var translation: Vector3 = Vector3.RIGHT * columns * view.MM_PER_UNIT / 10.0
	var target: Vector2 = grab.screen_point(grab.pick(at).point + translation)
	button(at, MOUSE_BUTTON_LEFT, true)
	drag(target)
	desk.refresh_display()
	if cancel:
		button(target, MOUSE_BUTTON_RIGHT, true)
		drag(target + Vector2(20.0, 0.0), MOUSE_BUTTON_MASK_RIGHT)
		button(target, MOUSE_BUTTON_RIGHT, false)
	else:
		button(target, MOUSE_BUTTON_LEFT, false)
	desk.refresh_display()
	return true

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
	var access: String = view.PRINT_KEY_ORDER + " "
	for cap in access:
		var id: String = "space" if cap == " " else cap
		check(key_pixel(id).is_finite(), "Model cap reachable from operator view " + id)
	for id in ["left_shift", "right_shift", "shift_lock", "return", "index", "exp", "margin_release",
			"left_margin", "right_margin", "tab", "tab_set", "tab_clear", "backspace", "correct"]:
		check(key_pixel(id).is_finite(), "Model control reachable from operator view " + id)
	if failures > 0:
		quit(1)
		return
	view.service.cover_open = false
	view.service.cover_position = 0.0
	desk.refresh_display()
	check(key_pixel("left_margin").is_finite() and key_pixel("right_margin").is_finite(),
		"Both stops are accessible with the cover closed")
	view.service.cover_open = true
	view.service.cover_position = 1.0
	desk.refresh_display()
	click_key("m")
	machine.tick(1.0)
	check(machine.impressions.is_empty(), "Motor off blocks a full printing stroke")
	machine.set_power(true)
	var at := key_pixel("m")
	var m_cap: Node3D = view.parts["PrintKey_%02d" % view.PRINT_KEY_ORDER.find("m")]
	var cap_home := m_cap.position
	button(at, MOUSE_BUTTON_LEFT, true)
	drag(at + grab.stroke.axis * grab.stroke.pixels * 0.5)
	desk.refresh_display()
	machine.tick(0.10)
	check(m_cap.position.y < cap_home.y, "Partial travel moves the 3D cap")
	check(machine.impressions.is_empty() and machine.active.is_empty(), "Partial travel leaves the clutch idle")
	drag(at + grab.stroke.axis * grab.stroke.pixels * 0.9)
	var contact_cycle: Dictionary = machine.active.duplicate()
	machine.tick(1.0)
	button(at, MOUSE_BUTTON_RIGHT, true)
	button(at, MOUSE_BUTTON_RIGHT, false)
	check(machine.impressions.size() == 1 and machine.impressions[0].face == "m", "Crossing the trip prints once")
	click_through_window("m")
	check(machine.active.face == contact_cycle.face and machine.cycle_duration(machine.active) == machine.cycle_duration(contact_cycle),
		"Click and drag use the same powered face selection and cycle timing")
	machine.tick(1.0)
	check(machine.impressions.size() == 2, "Two trips make two strikes")
	click_key("shift_lock")
	machine.tick(1.0)
	check(machine.shift_locked and machine.shift_position == 1.0, "The model LOCK key latches the powered shift")
	click_key("m")
	machine.tick(1.0)
	check(machine.impressions.back().face == "M", "A model key prints uppercase under the lock")
	for shift in ["left_shift", "right_shift"]:
		var shift_at := key_pixel(shift)
		button(shift_at, MOUSE_BUTTON_LEFT, true)
		grab.update(0.15)
		check(not machine.shift_locked and machine.shift_requested, "The model shifter releases the lock and stays held")
		button(shift_at, MOUSE_BUTTON_LEFT, false)
		machine.tick(1.0)
		check(not machine.shift_requested and machine.shift_position == 0.0, "The model shifter releases on mouse-up")
		if shift == "left_shift":
			click_key("shift_lock")
			machine.tick(1.0)
	var column: int = machine.position
	click_key("index")
	machine.tick(1.0)
	check(machine.line == 1.0 and machine.position == column, "Index advances the paper without returning")
	click_key("return")
	machine.tick(1.0)
	check(machine.line == 2.0 and machine.position == machine.left_margin, "Return advances the paper and homes the carrier")
	desk.locate(140)
	desk.refresh_display()
	var exp_at := key_pixel("exp")
	button(exp_at, MOUSE_BUTTON_LEFT, true)
	drag(exp_at + grab.stroke.axis * grab.stroke.pixels)
	machine.tick(0.07)
	check(machine.express and machine.position < 140 and machine.position > machine.left_margin, "EXP runs left while held")
	desk.set_exp(true, "keyboard")
	button(exp_at, MOUSE_BUTTON_RIGHT, true)
	button(exp_at, MOUSE_BUTTON_RIGHT, false)
	check(machine.express, "Releasing the model EXP preserves an independent keyboard hold")
	desk.set_exp(false, "keyboard")
	check(not machine.express and machine.active.is_empty() and machine.line == 2.0, "Last EXP release stops without feeding paper")
	desk.locate(140)
	desk.set_exp(true, "keyboard")
	machine.set_power(false)
	machine.set_power(true)
	click_key("exp")
	check(machine.express and machine.active.get("key") == "exp", "A fresh model EXP hold works after power was cycled")
	grab.update(0.12)
	check(not machine.express, "A short model EXP press releases")
	desk.locate(-140)
	desk.refresh_display()
	move_stop("left", 700)
	check(machine.left_margin == -140, "The left margin snaps to the carrier limit")
	var orbit: Vector2 = view.camera_orbit
	move_stop("right", -150, true)
	check(machine.right_margin == 600 and view.camera_orbit == orbit, "Cancelling a margin drag restores the stop and leaves the camera still")
	move_stop("right", -450)
	check(machine.right_margin == 150, "The right margin commits a legal detent")
	desk.locate(150)
	desk.refresh_display()
	check(machine.keyboard_locked, "The carrier respects the newly set margin")
	machine.set_power(false)
	click_key("margin_release")
	machine.tick(1.0)
	check(machine.margin_released and not machine.keyboard_locked, "The manual margin release works with the motor off")
	column = machine.position
	click_key("index")
	click_key("return")
	click_key("exp")
	grab.update(0.12)
	machine.tick(1.0)
	check(machine.position == column and machine.line == 2.0, "Powered transport stays idle with the motor off")
	machine.set_power(true)
	desk.locate(0)
	click_key("m")
	var clear_at := key_pixel("tab_clear")
	button(clear_at, MOUSE_BUTTON_LEFT, true)
	drag(clear_at + grab.stroke.axis * grab.stroke.pixels)
	button(clear_at, MOUSE_BUTTON_LEFT, false)
	check(not machine.tab_clear_held, "Clear Tab does not remain held after an interrupted press")
	machine.tick(1.0)
	machine.pitch = 10
	desk.refresh_display()
	move_stop("right", 71)
	check(machine.right_margin == 216, "The 10-pitch scale snaps to 12-unit teeth")
	for pitch in [10,12]:
		machine.pitch=pitch
		desk.locate(0)
		machine.set_margin("left",-120)
		machine.set_margin("right",120)
		desk.refresh_display()
		move_stop("left",-850)
		move_stop("right",850)
		check(machine.left_margin==-780 and machine.right_margin==780 and is_equal_approx(view.parts.LeftMarginStop.position.x,-16.51) and is_equal_approx(view.parts.RightMarginStop.position.x,16.51),"Both physical margin levers reach the outer rail teeth at %d pitch"%pitch)
	if failures == 0:
		print("SERENA_POINTER_OK")
	quit(0 if failures == 0 else 1)
