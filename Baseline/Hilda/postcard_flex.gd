extends SceneTree

var failures := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, message: String):
	if ok: return
	failures += 1
	push_error(message)

func button(position: Vector2, index: MouseButton, pressed: bool, ctrl := false, double := false):
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = index
	event.pressed = pressed
	event.ctrl_pressed = ctrl
	event.double_click = double
	root.push_input(event,true)

func drag(position: Vector2):
	var event := InputEventMouseMotion.new()
	event.position = position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)

func card_pixel(rig, wanted: Vector2) -> Dictionary:
	var mesh: Array = rig.sheet.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = mesh[Mesh.ARRAY_TEX_UV]
	var near := INF
	var choice := {}
	for i in range(0,vertices.size(),3):
		var barycentric := Vector3(.23,.36,.41)
		var grip := uv[i]*barycentric.x+uv[i+1]*barycentric.y+uv[i+2]*barycentric.z
		var distance := grip.distance_squared_to(wanted)
		if distance >= near: continue
		var point: Vector3 = rig.sheet.to_global(vertices[i]*barycentric.x+vertices[i+1]*barycentric.y+vertices[i+2]*barycentric.z)
		var cursor: Vector2 = rig.camera.unproject_position(point)*rig.size/Vector2(rig.view.size)
		if not Rect2(Vector2.ZERO,rig.size).has_point(cursor): continue
		var hit: Dictionary = rig._pick(cursor,true)
		if hit.get("label") != rig.MOUNTED_POSTCARD or hit.point.distance_to(point) > .001: continue
		near = distance
		choice = {"cursor":rig.get_global_transform_with_canvas()*cursor,"uv":grip}
	return choice

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	for i in 4: await process_frame
	var desk = current_scene
	var rig = desk.machine
	var writer = desk.writer
	writer.reset("Letter")
	desk.operate_machine_menu(5)
	check(writer.data.paper=="Postcard" and desk.relax_bend_button.visible,"Machine menu mounts a one-roller postcard and exposes Relax bend")
	var card_half_width: float = writer.dimensions().x*rig.COLUMN_PITCH/writer.PITCH*.5
	check(absf(lerpf(rig.BAIL_RAIL.x,rig.BAIL_RAIL.y,writer.data.bail_left)) < card_half_width and lerpf(rig.BAIL_RAIL.x,rig.BAIL_RAIL.y,writer.data.bail_right) > card_half_width,"Preset leaves the left tire over the card and the right tire clear")
	check(not card_pixel(rig,Vector2(.88,.09)).is_empty(),"The preset view exposes the free postcard corner")
	writer.data.alignment = 0.
	writer.move_col(writer.bank_center_column()+15)
	desk.browse(-1)
	rig._process(.05)
	var flex = rig.postcard_flex
	var target := card_pixel(rig,Vector2(.88,.09))
	check(not target.is_empty(),"Hilda has a pickable visible postcard triangle")
	if not target.is_empty():
		var cursor: Vector2 = target.cursor
		var end := cursor+Vector2(78,-66)
		flex.begin(target.uv)
		flex.drag(Vector3(.04,.01,.02))
		check(flex.pull.length()>.03 and flex.registration()==Vector2.ZERO and writer.postcard_ink_offset()==Vector2.ZERO,"Elastic corner motion leaves the print line registered")
		flex.finish(false,true)
		var original: PackedVector3Array = rig.sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var before: Dictionary = writer.data.duplicate(true)
		button(cursor,MOUSE_BUTTON_LEFT,true)
		button(cursor,MOUSE_BUTTON_LEFT,false,true)
		check(writer.data == before and not flex.pinned,"A Ctrl click alone leaves the postcard alone")
		button(cursor,MOUSE_BUTTON_LEFT,true)
		drag(end)
		check(flex.held and flex.grip.distance_to(target.uv) < .0002,"Pointer drag uses the nearest triangle's interpolated material coordinates")
		rig._process(.05)
		var bent: PackedVector3Array = rig.sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = rig.sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var local_motion := 0.
		var remote_motion := 0.
		for i in original.size():
			var distance := uv[i].distance_to(target.uv)
			if distance < .15: local_motion = maxf(local_motion,original[i].distance_to(bent[i]))
			if distance > .75: remote_motion = maxf(remote_motion,original[i].distance_to(bent[i]))
		check(local_motion > .08 and local_motion > remote_motion*2.,"The grabbed corner bends locally")
		var x: float = flex.lane_x(.80)
		writer.data.bail_left = .1
		writer.data.bail_right = inverse_lerp(rig.BAIL_RAIL.x,rig.BAIL_RAIL.y,x)
		rig.sync()
		var restrained: float = flex.registration_at(x).length()
		writer.data.bail_right = .95
		rig.sync()
		var free: float = flex.registration_at(x).length()
		check(free > .02 and free > restrained*1.5,"Moving the roller away from the lane increases registration slip")
		button(end,MOUSE_BUTTON_LEFT,false,true)
		check(flex.pinned and not flex.held,"Ctrl first applied on release pins a Hilda bend")
		var pinned: Vector3 = flex.pull
		var bent_target := card_pixel(rig,Vector2(.84,.09))
		check(not bent_target.is_empty(),"Bent Hilda postcard is still grabbable")
		if not bent_target.is_empty():
			cursor = bent_target.cursor
			end = cursor+Vector2(-61,32)
			button(cursor,MOUSE_BUTTON_LEFT,true)
			drag(end)
			button(end,MOUSE_BUTTON_RIGHT,true)
			button(end,MOUSE_BUTTON_RIGHT,false)
			button(end,MOUSE_BUTTON_LEFT,false)
			check(flex.pinned and not flex.held and pinned == flex.pull,"Right-click rolls back to the prior Hilda pin")
		var offset: Vector2 = writer.postcard_ink_offset()
		check(offset.length() > .25,"Slip reaches the actual Hilda typing lane")
		desk.type_character("a")
		rig.flush()
		check(writer.data.events.size() == 1,"Typing with a pin registers the strike")
		if writer.data.events.size() == 1:
			var strike: Dictionary = writer.data.events[0]
			check(Vector2(strike.dx,strike.dy).is_equal_approx(offset),"The physical Hilda contact stamps the shifted material lane")
		var path := "user://hilda-postcard-check.godiva"
		var raster: PackedByteArray = writer.raster.get_data()
		check(writer.save_file(path),"Hilda postcard draft saves")
		check(writer.load_file(path),"Hilda postcard draft reopens")
		rig.sync()
		check(flex.pinned and flex.pull.is_equal_approx(pinned) and writer.raster.get_data() == raster,"Reopening restores Hilda's pin and ink pixels")
		var registration: Vector2 = flex.registration()
		desk.relax_bend_button.pressed.emit()
		rig._process(2.)
		check(not flex.pinned and flex.pull == Vector3.ZERO and flex.registration().is_equal_approx(registration),"Relax bend preserves the physical slip")
		writer.data.paper_side=.02
		writer.data.paper_skew=.04
		writer.data.edge_guide_mm=-84.
		rig.sync()
		var crooked := card_pixel(rig,Vector2(.84,.10))
		check(not crooked.is_empty(),"Crooked Hilda stock is reachable")
		if not crooked.is_empty():
			var preserved: Dictionary = writer.data.duplicate(true)
			button(crooked.cursor,MOUSE_BUTTON_LEFT,true,false,true)
			button(crooked.cursor,MOUSE_BUTTON_LEFT,false)
			var card_side: float = (-.84+writer.dimensions().x*rig.COLUMN_PITCH/writer.PITCH*.5)*.025/rig.COLUMN_PITCH
			check(rig.handle_grab.is_empty() and not flex.has_residue and is_equal_approx(writer.data.paper_side,card_side) and writer.data.paper_skew==0.,"Double-click squares Hilda's postcard at the moved guide without grabbing")
			for key in ["half","platen_half","ratchet_half","grip_half","edge_guide_mm","bail_left","bail_right","wear","ribbon_pos"]:
				check(writer.data[key]==preserved[key],"Reseating Hilda preserves "+key)
			check(writer.raster.get_data()==raster,"Reseating Hilda preserves ink")
			writer.data.paper_side=.015
			writer.data.paper_skew=.025
			desk.straighten_sheet_button.pressed.emit()
			check(is_equal_approx(writer.data.paper_side,card_side) and writer.data.paper_skew==0. and writer.data.half==preserved.half,"Hilda's toolbar straightens at the same line")
		var stacked: int = writer.data.finished_pages.size()
		desk.operate_machine_menu(5)
		check(desk.documents.prompt.visible and writer.data.events.size() == 1,"Preset asks before stacking a used postcard")
		desk.documents.prompt.hide()
		desk.documents.prompt.confirmed.emit()
		check(writer.data.finished_pages.size() == stacked+1 and writer.data.events.is_empty(),"Confirmed preset archives the old card and mounts a fresh one")
		desk.documents.load_stock("Letter")
		writer.data.half=14.
		writer.data.paper_loose=true
		writer.data.edge_guide_mm=-84.
		desk.straighten_sheet_button.pressed.emit()
		var letter_side: float = (-.84+writer.dimensions().x*rig.COLUMN_PITCH/writer.PITCH*.5)*.025/rig.COLUMN_PITCH
		check(is_equal_approx(writer.data.paper_side,letter_side) and writer.data.half==14. and writer.data.paper_loose,"Hilda's toolbar seats letter width while the feed stays released")
		writer.data.paper_loose=false
		writer.data.half=30.
		rig.sync()
		rig._process(.1)
		for i in 3: await process_frame
		var edge := card_pixel(rig,Vector2(.78,.1))
		check(not edge.is_empty(),"Mounted letter paper exposes its free edge to the mouse")
		if not edge.is_empty():
			button(edge.cursor,MOUSE_BUTTON_LEFT,true)
			drag(edge.cursor+Vector2(22,-10))
			check(flex.held,"Letter paper uses the mounted-sheet grip")
			button(edge.cursor+Vector2(22,-10),MOUSE_BUTTON_LEFT,false)
	# Let the strike sample triggered earlier in this desk session finish.
	await create_timer(.6).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://hilda-postcard-check.godiva"))
	if failures == 0: print("HILDA_POSTCARD_FLEX_OK")
	quit(0 if failures == 0 else 1)
