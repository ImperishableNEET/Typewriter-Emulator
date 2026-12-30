extends SceneTree

func _initialize(): call_deferred("run")

func run():
	var folder := OS.get_environment("SHOTS")
	if OS.get_environment("HILDA_QA") != "isolated" or not DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	for i in 5: await process_frame
	var desk = current_scene
	var rig = desk.machine
	for c in "hello hilda\n\n":
		desk.type_character(c)
		rig.flush()
	for i in 15: await process_frame
	var before := var_to_bytes(desk.writer.data)
	var failed := false
	var initial := Vector3.ZERO
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_UP
	event.pressed = true
	event.position = rig.size*Vector2(.499,.386)
	for n in 33:
		rig._gui_input(event)
		if n in [0,11,17,21,31]:
			var pixel: Vector2 = event.position*Vector2(rig.view.size)/rig.size
			var ray: Vector3 = rig.pointer_ray(pixel)
			if n == 0: initial = ray
			var screen: Vector2 = rig.camera.unproject_position(rig.camera.global_position+ray)
			if screen.distance_to(pixel)>.02 or ray.distance_to(initial)>.00001: failed = true
			await process_frame
			await RenderingServer.frame_post_draw
			if rig.view.get_texture().get_image().save_png(folder+"/read%d.png"%n) != OK: failed = true
	if not is_equal_approx(rig.lens_zoom,7.45*8./2.2): failed = true
	event.button_index = MOUSE_BUTTON_RIGHT
	event.double_click = true
	rig._gui_input(event)
	if rig.lens_zoom != 1. or rig.camera.projection != Camera3D.PROJECTION_PERSPECTIVE: failed = true
	if before != var_to_bytes(desk.writer.data): failed = true
	desk.queue_free()
	for j in 8: await process_frame
	if not failed: print("HILDA_READING_OK")
	quit(int(failed))
