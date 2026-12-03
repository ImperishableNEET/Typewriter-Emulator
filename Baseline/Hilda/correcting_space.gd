extends SceneTree

var failed := false

func _initialize():
	call_deferred("run")

func check(condition: bool, message: String):
	if not condition:
		failed = true
		push_error(message)

func key(code: int, pressed: bool, repeat := false):
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.unicode = 32 if code == KEY_SPACE else 104
	event.pressed = pressed
	event.echo = repeat
	root.push_input(event)

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	var desk = current_scene
	var writer = desk.writer
	var machine = desk.machine
	writer.new_stock("Letter")
	writer.data.alignment = 0.0
	key(KEY_SPACE, true)
	key(KEY_SPACE, true, true)
	check(writer.carriage_column() == 0.5, "Space did not stop halfway between columns")
	key(KEY_H, true)
	key(KEY_H, false)
	check(writer.data.events.size() == 1 and writer.data.events[0].col == 0.5, "Held space did not print H halfway between columns")
	check(writer.carriage_column() == 0.5, "H advanced the held escapement")
	key(KEY_SPACE, false)
	check(writer.carriage_column() == 1.0, "Releasing Space did not settle at the next column")
	key(KEY_H, true)
	key(KEY_H, false)
	machine.flush()
	check(writer.data.events.size() == 2 and writer.data.events[1].col == 1, "Normal H after the release did not print at the whole column")
	check(writer.carriage_column() == 2.0, "Normal typing did not resume")

	key(KEY_SPACE, true)
	var path := "user://hilda-correcting-space-check.json"
	var original: Image = writer.export_image(false)
	check(writer.save_file(path), "Could not save the draft while Space was held")
	var reloaded = load("res://Writer.gd").new(desk.machine_profile.load_manifest(), desk.machine_profile)
	check(reloaded.load_file(path), "Could not reopen draft with a half-space impression")
	check(reloaded.data.events.size() == 2 and reloaded.data.events[0].col == 0.5, "Reload lost the half-space impression")
	check(reloaded.carriage_column() == 3.0, "Reload did not settle a held space at the next column")
	check(original.get_data() == reloaded.export_image(false).get_data(), "Reload changed the rasterized impressions")
	desk._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(writer.carriage_column() == 3.0, "Focus loss left Space held")
	key(KEY_SPACE, false)
	check(writer.carriage_column() == 3.0, "A late release advanced Space twice")
	machine.flush()

	var cap = machine.cap_for_key("Space")
	check(cap != null, "Spacebar mesh could not be located")
	if cap:
		var midpoint: Vector3 = cap.to_global(cap.get_aabb().get_center())
		var mouse := InputEventMouseButton.new()
		mouse.position = machine.camera.unproject_position(midpoint) * machine.size / Vector2(machine.view.size)
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = true
		machine._gui_input(mouse)
		check(writer.carriage_column() == 3.5, "Pointer-held Space did not stop halfway")
		key(KEY_H, true)
		key(KEY_H, false)
		mouse.pressed = false
		machine._gui_input(mouse)
		machine.flush()
		check(writer.data.events.size() == 3 and writer.data.events[2].col == 3.5, "Pointer-held Space did not allow an in-between impression")
		check(writer.carriage_column() == 4.0, "Pointer release did not complete the space")
	if not failed:
		print("HILDA_CORRECTING_SPACE_OK")
	quit(int(failed))
