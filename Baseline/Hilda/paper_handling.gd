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


var rig
func point(label:String)->Vector2:
	var pixel := surface_pixel(rig,rig.control_meshes[label],func(hit): return hit.get("label")==label)
	check(pixel.is_finite(),"Reachable control "+label)
	return pixel

func gesture(label:String,motion:Vector3=Vector3.ZERO,shifted:=false):
	var pixel := point(label)
	if not pixel.is_finite():return
	var hit:Vector3 = rig._pick(pixel,true).point
	var end:Vector2 = pixel + rig._screen_direction(hit,motion)
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.shift_pressed = shifted
	rig._gui_input(event)
	if motion != Vector3.ZERO: drag(rig,end)
	button(rig,end,MOUSE_BUTTON_LEFT,false)

func run():
	if OS.get_environment("HILDA_QA")!="isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	var desk = current_scene
	rig = desk.machine
	desk.writer.reset()
	desk.browse(-1)
	check(rig.support_setting==2 and rig.support_travel==2., "Support starts upright and extended")
	for target in [1.,0.]:
		gesture("Paper bail")
		check(rig.bail_position()==1.-target,"Click starts at current hinge angle")
		rig._process(.115)
		check(is_equal_approx(rig.bail_position(),.5),"Bail passes through half swing")
		rig._process(.14)
		check(rig.bail_position()==target,"Bail settles")
	gesture("Paper bail")
	rig._process(.07)
	var partial: float = rig.bail_position()
	gesture("Paper bail")
	check(is_equal_approx(partial,rig.bail_position()),"Second click reverses without jumping")
	rig._process(.25)
	check(rig.bail_position()==0.,"Reversed bail settles closed")
	rig.set_paper_support(0)
	rig._process(1.)
	gesture("Paper release")
	gesture("Released sheet",Vector3.UP*5)
	check(not desk.writer.data.sheet_loaded,"Withdrew the original sheet")
	rig.set_rear_view(true)
	gesture("Rest hinge",Vector3.UP*1.1)
	rig._process(1)
	check(rig.support_setting==1,"Raised the hinge")
	gesture("Rest slide",Vector3.UP*1.2)
	rig._process(1)
	check(rig.support_setting==2,"Extended the rest")
	gesture("Paper fence",Vector3.RIGHT*.24)
	check(desk.writer.data.edge_guide_mm > -100,"Moved the registration fence")
	gesture("Loose stock",Vector3.DOWN*.4)
	check(rig.hand_paper.staged,"Staged postcard at nip")
	rig.set_rear_view(false)
	gesture("Right knob")
	check(desk.writer.data.paper=="Postcard" and rig.hand_paper.remaining_feed()>0,"Knob captured the card")
	for step in 40:
		if rig.hand_paper.remaining_feed()<=0:break
		gesture("Right knob")
	rig.flush()
	check(rig.hand_paper.remaining_feed()==0,"Rolled card to typing line")
	gesture("Paper release")
	gesture("Released sheet",Vector3.RIGHT*.28,true)
	check(absf(desk.writer.data.paper_skew)>.05,"Card rotated under released rollers")
	gesture("Released sheet",Vector3.LEFT*.28,true)
	check(absf(desk.writer.data.paper_skew)<.025,"Straightened the card")
	gesture("Paper release")
	# The left rail stop can fall outside this narrow card.
	desk.writer.move_col(desk.writer.bank_center_column())
	rig.sync()
	var blank := desk.writer.raster.get_data() as PackedByteArray
	var key := surface_pixel(rig,[rig.caps["H"]],func(hit): return hit.get("label")=="H")
	if key.is_finite():
		button(rig,key,MOUSE_BUTTON_LEFT,true)
		button(rig,key,MOUSE_BUTTON_LEFT,false)
	rig.flush()
	check(desk.writer.raster.get_data()!=blank,"The impression changed visible card pixels")
	check(desk.writer.data.events.size()==1,"Printed a character on the registered card")
	gesture("Paper release")
	gesture("Released sheet",Vector3.UP*3)
	check(not desk.writer.data.sheet_loaded and desk.writer.data.finished_pages.back().events.size()==1,"Printed card retained after pulling it free")
	rig.set_rear_view(true)
	gesture("Loose stock",Vector3.DOWN*.4,true)
	rig.set_rear_view(false)
	gesture("Right knob")
	check(desk.writer.data.sheet_loaded and desk.writer.data.paper=="Letter" and rig.hand_paper.remaining_feed()>0,"Inserted full-size letter stock")
	if failures==0:print("HILDA_PAPER_HANDLING_OK")
	quit(1 if failures else 0)
