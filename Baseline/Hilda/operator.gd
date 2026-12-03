extends SceneTree
func _initialize():
	call_deferred("run")

func key(code: Key, pressed := true, ctrl := false, shift := false, letter := 0, location := KEY_LOCATION_UNSPECIFIED):
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.unicode = letter
	event.location = location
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
	var rig = desk.machine
	writer.reset()
	desk.browse(-1)
	var errors := []
	key(KEY_CTRL)
	key(KEY_SHIFT,true,true,true)
	key(KEY_SHIFT,false,true,false)
	key(KEY_CTRL,false)
	if not writer.data.locked: errors.append("chord did not engage")
	key(KEY_A,true,false,false,97)
	rig.flush()
	if writer.data.events.is_empty() or writer.data.events.back().glyph != "A": errors.append("lock did not produce A")
	for side in [KEY_LOCATION_LEFT,KEY_LOCATION_RIGHT]:
		desk.set_shift_lock(true)
		key(KEY_SHIFT,true,false,true,0,side)
		key(KEY_SHIFT,false,false,false,0,side)
		if writer.data.locked: errors.append("shift did not release " + str(side))
	key(KEY_END,true)
	key(KEY_RIGHT)
	if not writer.carriage_held() or writer.data.col != 2: errors.append("release travel")
	key(KEY_END,false,true)
	if writer.carriage_held(): errors.append("release remained held")
	desk.operate_machine_menu(2)
	if writer.data.right != 2: errors.append("right margin placement")
	key(KEY_BACKSLASH)
	key(KEY_B,true,false,false,98)
	key(KEY_C,true,false,false,99)
	key(KEY_BACKSLASH,false)
	rig.flush()
	if writer.data.events.size()!=3 or not writer.data.margin_released: errors.append("margin bypass")
	desk.reset_mechanism()
	if writer.data.events.size()!=3 or writer.data.right!=67: errors.append("reset with sheet")
	desk.start_typing("a\nb")
	while desk.demo_index >= 0:
		desk.demo_timer.stop()
		desk.type_demo_character()
	rig.flush()
	if writer.data.events.size()!=5 or writer.data.events.back().half!=2: errors.append("paced paste")
	if errors.is_empty(): print("HILDA_PARITY_OK")
	else: push_error(str(errors))
	quit(0 if errors.is_empty() else 1)
