extends SceneTree
## Operate the inspection controls while a live strike is in flight.

func _initialize():
	call_deferred("run")

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	var desk = current_scene
	desk.writer.reset()
	desk.writer.data.mechanical = false
	desk.browse(-1)
	var rig = desk.machine
	var controls := {}
	for node in desk.find_children("*", "Button", true, false):
		controls[node.text] = node
	controls["View ▾"].get_popup().id_pressed.emit(3)
	controls["Pause action"].button_pressed = true
	var start: int = desk.writer.data.col
	desk.type_character("h")
	rig._process(0.5)
	if rig.queue.is_empty() or rig.elapsed != 0 or not controls["Step action"].is_visible_in_tree():
		push_error("Cutaway pause did not hold the live stroke at rest")
		quit(1)
		return
	controls["Step action"].pressed.emit()
	var first: float = rig.elapsed
	rig._process(0.5)
	if first <= 0 or not is_equal_approx(first, rig.elapsed):
		push_error("Step did not advance and hold a partial stroke")
		quit(1)
		return
	for i in 38:
		controls["Step action"].pressed.emit()
	if not rig.queue.is_empty() or desk.writer.data.col != start + 1 or desk.writer.data.events.size() != 1:
		push_error("Stepping through an H must finish exactly one character")
		quit(1)
		return
	var before: PackedByteArray = desk.writer.raster.get_data()
	var ribbon: float = desk.writer.data.ribbon_pos
	controls["Replay stroke"].pressed.emit()
	controls["Step action"].pressed.emit()
	if rig.queue.is_empty() or rig.elapsed <= 0:
		push_error("Replay did not enter the paused stroke")
		quit(1)
		return
	for i in 38:
		controls["Step action"].pressed.emit()
	if desk.writer.data.col != start + 1 or desk.writer.data.events.size() != 1 or desk.writer.raster.get_data() != before or desk.writer.data.ribbon_pos != ribbon:
		push_error("Replay changed the page or ribbon")
		quit(1)
		return
	controls["View ▾"].get_popup().id_pressed.emit(0)
	if rig.inspection_paused or controls["Pause action"].is_visible_in_tree():
		push_error("Operator view did not resume normal playback")
		quit(1)
		return
	print("HILDA_INSPECTION_OK")
	quit(0)
