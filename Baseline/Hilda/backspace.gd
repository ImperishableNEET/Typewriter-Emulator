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
	desk.writer.data.mechanical = false
	desk.type_character("a")
	rig.flush()
	for entry: MenuButton in desk.find_children("*", "MenuButton", true, false):
		var popup := entry.get_popup()
		for i in popup.item_count:
			if popup.get_item_text(i) == "Backspace linkage":
				popup.id_pressed.emit(popup.get_item_id(i))
	check(rig.backspace_view and rig.backspace_inset.visible, "View menu opens cutaway and magnified catch")
	var key := surface_pixel(rig, rig.control_meshes["backspace"],
		func(hit: Dictionary): return hit.get("label") == "backspace")
	check(key.is_finite(), "Actual backspace cap visible and pickable")
	if not key.is_finite():
		quit(1)
		return
	for id in ["HildaBackspaceDog", "HildaHoldingDog", "HildaEscapeWheel"]:
		var at: Vector2 = rig.camera.unproject_position(rig.pivots[id].global_position)
		check(Rect2(Vector2.ZERO, rig.view.size).has_point(at), id + " in same view as cap")
	var col: int = desk.writer.data.col
	var carriage = rig.pivots[&"HildaCarriage"]
	var start: float = carriage.position.x
	button(rig, key, MOUSE_BUTTON_LEFT, true)
	var motion: Vector2 = rig.print_grab.axis * rig.print_grab.pixels
	drag(rig, key + motion * 0.6)
	check(carriage.position.x > start and desk.writer.data.col == col, "Partial drag moves rack without committing")
	var partial: float = carriage.position.x
	var wire = rig.pivots[&"HildaBackspaceWire"]
	var transfer = rig.pivots[&"HildaBackspaceTransfer"]
	check(wire.to_global(Vector3.FORWARD * 0.69).distance_to(transfer.to_global(Vector3.RIGHT * 0.11)) < 0.00001, "Fixed-length wire stays on rear crank pin")
	drag(rig, key + motion * 0.25)
	check(carriage.position.x < partial, "Reversing a partial drag rolls the rack back")
	button(rig, key, MOUSE_BUTTON_RIGHT, true)
	button(rig, key, MOUSE_BUTTON_RIGHT, false)
	check(is_equal_approx(carriage.position.x, start) and desk.writer.data.col == col, "Cancel restores original tooth")
	button(rig, key, MOUSE_BUTTON_LEFT, true)
	drag(rig, key + motion)
	for i in 6:
		drag(rig, key + motion)
	check(is_equal_approx(carriage.position.x, start + rig.COLUMN_PITCH), "Carriage reverses one physical pitch")
	check(desk.writer.data.col == col - 1 and desk.writer.data.events.size() == 1, "Holding the key commits once without ink")
	check(rig.escape_phase == "Holding dog caught previous tooth", "Holding dog catches the preceding tooth")
	drag(rig, key + motion * 0.4)
	check(is_equal_approx(carriage.position.x, start + rig.COLUMN_PITCH), "Caught carriage stays indexed as key rises")
	button(rig, key + motion, MOUSE_BUTTON_LEFT, false)
	desk.type_character("b")
	rig.flush()
	check(desk.writer.data.events[0].col == desk.writer.data.events[1].col, "Subsequent strike overprints the first column")
	desk.type_character("\b")
	check(not rig.queue.is_empty(), "Keyboard backspace animates through the same service stroke")
	rig._advance_action(0.055)
	check(rig.tab_pivots["backspace"].rotation.x > 0.01, "Keyboard drives the backspace crank")
	rig._advance_action(1.0)
	check(is_zero_approx(rig.tab_pivots["backspace"].rotation.x), "Key returns to rest")
	if failures == 0: print("HILDA_BACKSPACE_OK")
	quit(1 if failures else 0)
