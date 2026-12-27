extends SceneTree
## Works Hilda's return lever through viewport input. Isolated APPDATA only.
var failures := 0
var rig
var desk
var writer

func _initialize(): call_deferred("run")

func check(ok: bool, label: String):
	if not ok:
		failures += 1
		push_error(label)

func button(at: Vector2, which: MouseButton, pressed: bool):
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = which
	event.pressed = pressed
	rig._gui_input(event)

func pull(at: Vector2):
	var event := InputEventMouseMotion.new()
	event.position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	rig._gui_input(event)

func lever_pixel(part: String) -> Vector2:
	for surface: MeshInstance3D in ([rig.return_arm] if part == "arm" else rig.control_meshes["Return"]):
		var faces: PackedVector3Array = surface.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var spot := surface.to_global((faces[i] + faces[i+1] + faces[i+2]) / 3.0)
			var pixel: Vector2 = rig.camera.unproject_position(spot) * rig.size / Vector2(rig.view.size)
			if Rect2(Vector2.ZERO, rig.size).has_point(pixel) and rig._pick(pixel, true).get("label") == "Return": return pixel
	return Vector2.INF

func settle(): for i in 20: rig._process(0.05)

func place(column: int):
	rig.flush()
	writer.move_col(column)
	rig.sync()

func at(columns: float) -> Vector2:
	# Pointer offset for a full throw followed by this much carriage travel.
	return rig.return_pull.axis * (rig.return_pull.throw_distance + columns * rig.COLUMN_PITCH)

func run():
	if OS.get_environment("HILDA_QA") != "isolated": quit(2); return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	desk = current_scene
	rig = desk.machine
	writer = desk.writer
	rig.set_process(false)
	writer.reset()
	desk.browse(-1)
	writer.data.mechanical = false
	for label in ["Shift left", "Shift right"]:
		var cap: Node3D = rig.control_meshes[label][0]
		rig._begin_handle(label, Vector2.ZERO, cap.global_position)
		var travel: Vector2 = rig.grab_axis * maxf(16.0, rig.grab_travel_px)
		rig._drag_handle(travel * .5)
		check(is_equal_approx(rig.shift_depth, .5), "Half Shift couples the basket to the pointer")
		rig._drag_handle(travel)
		check(rig.shift_held, "Full Shift engages")
		rig._drag_handle(travel * .4)
		check(is_equal_approx(rig.shift_depth,.4), "Backing off eases the basket")
		rig._end_handle(false)
		settle()
		check(rig.shift_depth == 0 and not rig.shift_held, "Release seats the basket")
	writer.data.left = 4
	var carriage: Node3D = rig.pivots[&"HildaCarriage"]
	for part in ["grip", "arm"]:
		place(30)
		check(lever_pixel(part).is_finite(), "The lever's %s can be picked" % part)
	place(30)
	var hold := lever_pixel("grip")
	if not hold.is_finite(): quit(1); return
	# Shallow pull, then let go: the lever moves and nothing else does.
	button(hold, MOUSE_BUTTON_LEFT, true)
	pull(hold + at(0) * 0.07 + rig.return_pull.axis.normalized() * 0.0)
	button(hold, MOUSE_BUTTON_LEFT, false)
	settle()
	if rig.grab_moved: check(writer.data.half == 0 and writer.data.col == 30, "A shallow pull leaves page and carriage alone")
	place(30)
	writer.turn(-writer.data.half)
	# Full throw and part of the way home.
	var x := carriage.position.x
	hold = lever_pixel("grip")
	button(hold, MOUSE_BUTTON_LEFT, true)
	pull(hold + at(10.4))
	check(writer.data.half == 2 and is_equal_approx(rig.return_preload, 1.0), "Throw feeds one line")
	check(absf(carriage.position.x - x - 10.4 * rig.COLUMN_PITCH) < 0.0001, "Carriage follows the hand between teeth")
	settle()
	check(absf(carriage.position.x - x - 10.4 * rig.COLUMN_PITCH) < 0.0001, "Pausing holds the carriage")
	desk.type_character("x")
	desk.type_character("\n")
	check(writer.data.events.is_empty() and writer.data.half == 2, "Keys wait while the lever is held")
	pull(hold + at(10.4) - at(0) * 0.4)
	settle()
	check(writer.data.half == 2 and writer.data.col == 20 and absf(carriage.position.x - x - 10 * rig.COLUMN_PITCH) < 0.0001, "Easing off settles on a tooth without unwinding")
	pull(hold + at(15))
	check(writer.data.half == 2 and writer.data.col < 20 and writer.data.col > 4, "Resuming does not feed twice")
	button(hold, MOUSE_BUTTON_LEFT, false)
	settle()
	check(is_zero_approx(rig.return_preload) and rig.pivots[&"HildaReturnLever"].transform.is_equal_approx(rig.rest[&"HildaReturnLever"]), "Lever springs home")
	var paused: int = writer.data.col
	desk.type_character("h")
	rig.flush()
	check(writer.data.events.size() == 1 and writer.data.events[0].col == paused and writer.data.events[0].half == 2, "Letter lands where the carriage was left")
	# Regrip after release, finish, then undo a second pull.
	hold = lever_pixel("grip")
	button(hold, MOUSE_BUTTON_LEFT, true)
	pull(hold + at(80))
	check(writer.data.col == 4 and writer.data.half == 4, "Regripping feeds again and stops at the margin")
	button(hold, MOUSE_BUTTON_LEFT, false)
	settle()
	place(25)
	var before := {}
	for field in rig.return_pull.SNAPSHOT: before[field] = writer.data[field]
	hold = lever_pixel("arm")
	button(hold, MOUSE_BUTTON_LEFT, true)
	pull(hold + at(8.5))
	pull(hold + at(8.5) - at(0) * 1.0)
	pull(hold + at(8.5) + at(0))
	check(writer.data.half == before.half + 4, "Letting the lever right back readies a second feed")
	button(hold, MOUSE_BUTTON_RIGHT, true)
	button(hold, MOUSE_BUTTON_RIGHT, false)
	settle()
	for field in before: check(writer.data[field] == before[field], "Right-click restores " + field)
	check(writer.data.events.size() == 1, "Undo keeps earlier marks")
	# A click, Enter and a hand pull must put the next letter in the same place.
	for stock in ["Letter", "Postcard"]:
		for spacing in [1.0, 1.5, 2.0]:
			for start_offset in [6, 21]:
				var landed := []
				for route in ["enter", "click", "hand"]:
					writer.new_stock(stock)
					desk.browse(-1)
					writer.data.spacing = spacing
					writer.data.carbon = true
					writer.data.left = writer.bank_center_column() - 8
					place(writer.data.left + start_offset)
					if route == "enter": desk.type_character("\n")
					else:
						hold = lever_pixel("grip")
						button(hold, MOUSE_BUTTON_LEFT, true)
						if route == "hand":
							pull(hold + at(2))
							pull(hold + at(70))
						button(hold, MOUSE_BUTTON_LEFT, false)
					rig.flush()
					settle()
					desk.type_character("h")
					rig.flush()
					var mark: Dictionary = writer.data.events.back()
					landed.append([mark.col, mark.half, writer.data.platen_half - writer.data.ratchet_half, carriage.position.x])
				check(landed[0] == landed[1] and landed[0] == landed[2], "%s at %s spacing: %s" % [stock, spacing, landed])
				check(landed[2][1] == spacing * 2, "Selected spacing feeds the right distance")
	# Edges: bottom of sheet, left of margin, saving while held.
	writer.new_stock("Letter")
	desk.browse(-1)
	writer.data.left = 10
	writer.turn(writer.max_half())
	place(25)
	hold = lever_pixel("grip")
	button(hold, MOUSE_BUTTON_LEFT, true)
	pull(hold + at(12))
	check(writer.data.col == 25 and writer.data.half == writer.max_half() and writer.message == "Bottom of sheet", "Bottom of sheet refuses like Enter")
	button(hold, MOUSE_BUTTON_LEFT, false)
	writer.turn(-writer.data.half)
	place(6)
	hold = lever_pixel("grip")
	button(hold, MOUSE_BUTTON_LEFT, true)
	pull(hold + at(5))
	check(writer.data.col == 6, "A push home never drags the carriage left")
	button(hold, MOUSE_BUTTON_LEFT, false)
	place(30)
	hold = lever_pixel("grip")
	button(hold, MOUSE_BUTTON_LEFT, true)
	pull(hold + at(0) * 0.5)
	desk.machine.flush()
	desk.save_draft()
	var loaded = load("res://Writer.gd").new(writer.meta, desk.machine_profile)
	check(loaded.load_file(desk.machine_profile.autosave_path) and loaded.data.half == roundf(loaded.data.half) and not rig.return_pull.active, "Saving mid-pull seats the paper on a detent")
	# In the close-up the lever must stay under the pointer, not the camera's.
	rig.set_carriage_view(true)
	place(30)
	hold = lever_pixel("grip")
	check(hold.is_finite(), "The lever can be picked in the close-up")
	if hold.is_finite():
		var watching: Transform3D = rig.camera.global_transform
		button(hold, MOUSE_BUTTON_LEFT, true)
		pull(hold + at(12))
		check(writer.data.col == 18 and rig.camera.global_transform.is_equal_approx(watching), "Close-up camera holds still during a pull")
		button(hold, MOUSE_BUTTON_LEFT, false)
		settle()
		check(not rig.camera.global_transform.is_equal_approx(watching), "Close-up follows again after release")
	print("throw %.3f axis px/unit %.1f" % [rig.return_pull.throw_distance, rig.return_pull.axis.length()])
	if failures == 0: print("HILDA_HAND_RETURN_OK")
	quit(0 if failures == 0 else 1)
