extends SceneTree
## Exercises the imported cover, cap, and exposed action through viewport input.

var failures := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, description: String):
	if not ok:
		failures += 1
		push_error(description)

func button(rig, pointer: Vector2, which: MouseButton, pressed: bool):
	var event := InputEventMouseButton.new()
	event.position = pointer
	event.button_index = which
	event.pressed = pressed
	rig._gui_input(event)

func drag(rig, pointer: Vector2):
	var event := InputEventMouseMotion.new()
	event.position = pointer
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	rig._gui_input(event)

func surface_pixel(rig, surfaces: Array, accepts: Callable) -> Vector2:
	for surface: MeshInstance3D in surfaces:
		var faces := surface.mesh.get_faces()
		for index in range(0, faces.size(), 3):
			var local := (faces[index] + faces[index + 1] + faces[index + 2]) / 3.0
			var world := surface.to_global(local)
			if rig.camera.is_position_behind(world):
				continue
			var pixel: Vector2 = rig.camera.unproject_position(world) * rig.size / Vector2(rig.view.size)
			if Rect2(Vector2.ZERO, rig.size).has_point(pixel) and accepts.call(rig._pick(pixel, true)):
				return pixel
	return Vector2.INF

func check_rigid_trains(rig) -> void:
	var max_error := 0.0
	var max_reversal := 0.0
	for shifted in [false, true]:
		rig._shift(shifted, 1.0)
		for label in rig.actions:
			var forward: Array[float] = []
			for step in range(33):
				var depth := (step if step <= 16 else 32 - step) / 16.0
				rig._pose(label, depth, pow(depth, 1.5), "Black")
				var y: float = rig.caps[label].global_position.y
				if step <= 16:
					if not forward.is_empty():
						max_reversal = maxf(max_reversal, y - forward.back())
					forward.append(y)
				else:
					max_reversal = maxf(max_reversal, absf(y - forward[32 - step]))
				for rod in rig.linkage.wires[label]:
					var span: float = rod[1].global_position.distance_to(rod[2].global_position)
					max_error = maxf(max_error, absf(span - rod[3]))
					var tip: Vector3 = rod[0].to_global(Vector3.FORWARD)
					max_error = maxf(max_error, tip.distance_to(rod[2].global_position))
	rig._shift(false, 1.0)
	rig._pose("", 0.0, 0.0, "")
	check(max_error < 0.00001, "All 88 draw wires retain length and pin contact throughout both Shift positions (%.8f)" % max_error)
	check(max_reversal < 0.00001, "Every key descends monotonically and retraces its forward positions (%.8f)" % max_reversal)
	print("Hilda draw-wire maximum closure error %.8f, reversal error %.8f" % [max_error, max_reversal])

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	var desk = current_scene
	var rig = desk.machine
	desk.writer.reset()
	desk.browse(-1)
	rig.set_process(false)
	check_rigid_trains(rig)
	var cover := surface_pixel(rig, rig.control_meshes["Ribbon cover"],
		func(hit: Dictionary): return hit.get("label") == "Ribbon cover")
	check(cover.is_finite(), "The cover is pickable from the operator view")
	if not cover.is_finite():
		quit(1)
		return
	button(rig, cover, MOUSE_BUTTON_LEFT, true)
	drag(rig, cover + rig.grab_axis * rig.grab_travel_px * 0.65)
	check(rig.cover_depth > 0.5 and not rig.cover_open, "Cover follows the pointer before it commits")
	button(rig, cover, MOUSE_BUTTON_RIGHT, true)
	button(rig, cover, MOUSE_BUTTON_RIGHT, false)
	rig._process(1.0)
	check(is_zero_approx(rig.cover_depth), "Right click reseats the cover")
	button(rig, cover, MOUSE_BUTTON_LEFT, true)
	button(rig, cover, MOUSE_BUTTON_LEFT, false)
	rig._process(1.0)
	check(rig.cover_open and rig.cover_depth == 1.0, "A click opens the physical cover")
	var cap := surface_pixel(rig, [rig.cap_for_key("H")],
		func(hit: Dictionary): return hit.get("label") == "H")
	check(cap.is_finite(), "The H key is pickable")
	if cap.is_finite():
		button(rig, cap, MOUSE_BUTTON_LEFT, true)
		drag(rig, cap + rig.print_grab.axis * rig.print_grab.pixels * 0.5)
		check(desk.writer.data.events.is_empty() and rig.posed_key == "H" and rig.print_grab.depth > 0.45,
			"Partial cap drag moves the action without printing")
		var held_bar: Transform3D = rig.pivots[rig.actions.H[2]].transform
		for shift_step in range(16):
			rig._shift(shift_step < 8, 0.003)
			for rod in rig.linkage.wires.H:
				var tip: Vector3 = rod[0].to_global(Vector3.FORWARD)
				check(tip.distance_to(rod[2].global_position) < 0.00001, "Both pins stay seated as the basket shifts during a held stroke")
		check(rig.pivots[rig.actions.H[2]].transform.is_equal_approx(held_bar), "Shift preserves the held bar angle")
		button(rig, cap, MOUSE_BUTTON_RIGHT, true)
		button(rig, cap, MOUSE_BUTTON_RIGHT, false)
		check(rig.pivots[&"HildaHBar"].transform.is_equal_approx(rig.rest[&"HildaHBar"]),
			"Cancel returns the linked bar to rest")
	rig.elevation = 1.1
	rig.distance = 4.2
	rig.camera_pan = Vector3(0, 0, -0.5)
	rig._frame()
	var blade_surfaces: Array = []
	for surfaces: Array in rig.action_meshes.values():
		for surface: MeshInstance3D in surfaces:
			if str(surface.name).ends_with("blade"):
				blade_surfaces.append(surface)
	var bar := surface_pixel(rig, blade_surfaces, func(hit: Dictionary):
		return str(hit.get("label", "")).begins_with("Action ") and str(hit.mesh.name).ends_with("blade"))
	check(bar.is_finite(), "A real typebar can be selected with the cover open")
	if bar.is_finite():
		button(rig, bar, MOUSE_BUTTON_LEFT, true)
		var key: String = rig.grabbed_key
		var partial: Vector2 = rig.action_path[4] if not rig.action_path.is_empty() else rig.print_grab.axis * rig.print_grab.pixels * 0.45
		drag(rig, bar + partial)
		var key_pivot = rig.actions[key][0]
		check(not rig.pivots[key_pivot].transform.is_equal_approx(rig.rest[key_pivot]), "The grabbed bar moves the key")
		var partial_y: float = rig.caps[key].global_position.y
		drag(rig, bar + partial * 0.5)
		check(rig.caps[key].global_position.y > partial_y, "Reversing a partial bar drag lifts its key")
		drag(rig, bar + partial)
		check(is_equal_approx(rig.caps[key].global_position.y, partial_y), "The cap retraces its position before contact")
		var full: Vector2 = rig.action_path[-1] if not rig.action_path.is_empty() else rig.print_grab.axis * rig.print_grab.pixels
		drag(rig, bar + full)
		button(rig, bar + full, MOUSE_BUTTON_LEFT, false)
		rig.flush()
		check(desk.writer.data.events.size() == 1, "A full manual bar stroke reaches contact just once")
		if desk.writer.data.events.size() == 1:
			check(desk.writer.data.events[0].has("pointer_strength"), "Manual travel speed reaches Hilda’s strike model")
	rig.set_linkage_view()
	var wire_surfaces: Array = []
	for surfaces: Array in rig.action_meshes.values():
		for surface: MeshInstance3D in surfaces:
			if str(surface.name).ends_with("Wire"):
				wire_surfaces.append(surface)
	var wire := surface_pixel(rig, wire_surfaces, func(hit: Dictionary):
		return str(hit.get("label", "")).begins_with("Action ") and str(hit.mesh.name).ends_with("Wire"))
	check(wire.is_finite(), "A draw wire can be picked in the linkage cutaway")
	if wire.is_finite():
		button(rig, wire, MOUSE_BUTTON_LEFT, true)
		var key: String = rig.grabbed_key
		var partial: Vector2 = rig.action_path[4] if not rig.action_path.is_empty() else rig.print_grab.axis * rig.print_grab.pixels * 0.5
		var before: int = desk.writer.data.events.size()
		drag(rig, wire + partial)
		var bar_pivot = rig.actions[key][2]
		check(not rig.pivots[bar_pivot].transform.is_equal_approx(rig.rest[bar_pivot]), "The draw-wire grab moves the bar")
		button(rig, wire + partial, MOUSE_BUTTON_LEFT, false)
		check(desk.writer.data.events.size() == before, "Releasing partial linkage travel leaves the sheet alone")
	# Seed a reproducible two-bar jam, then operate the actual projected mesh.
	desk.type_character("h")
	rig.flush()
	desk.type_character("l")
	rig.flush()
	desk.writer.data.events.back().jam = true
	desk.writer.data.jammed = true
	rig.sync()
	var count: int = desk.writer.data.events.size()
	var col: int = desk.writer.data.col
	check(rig.lodged_depths.size() == 2, "Both engaged actions stay lodged")
	var caught := surface_pixel(rig, rig.action_meshes["Action L"], func(hit: Dictionary):
		return hit.get("label") == "Action L")
	check(caught.is_finite(), "A lodged linkage is pickable")
	if caught.is_finite():
		for cancelled in [true, false]:
			button(rig, caught, MOUSE_BUTTON_LEFT, true)
			var back: Vector2 = rig.action_path[0] if not rig.action_path.is_empty() else -rig.print_grab.axis * rig.print_grab.pixels
			drag(rig, caught + back)
			check(float(rig.lodged_depths.L) < 0.22, "Pulling the caught train back moves it toward rest")
			if cancelled:
				button(rig, caught + back, MOUSE_BUTTON_RIGHT, true)
				button(rig, caught + back, MOUSE_BUTTON_RIGHT, false)
				check(desk.writer.data.jammed and is_equal_approx(rig.lodged_depths.L, 0.78), "Cancel restores the caught pair")
			else:
				button(rig, caught + back, MOUSE_BUTTON_LEFT, false)
				check(not desk.writer.data.jammed and rig.lodged_depths.is_empty(), "Pull-back release frees both trains")
		check(count == desk.writer.data.events.size() and col == desk.writer.data.col, "Freeing the mechanism adds no mark or spacing")
	rig._pose("H", 1.0, 1.0, "Stencil")
	for mount in rig.ribbon_forks:
		check(mount.fork.position.is_equal_approx(mount.home), "Stencil leaves the ribbon below the slug")
	if failures == 0:
		print("HILDA_POINTER_OK")
	quit(0 if failures == 0 else 1)
