extends SceneTree

var failed := false

func _initialize():
	call_deferred("run")

func check(condition: bool, description: String):
	if condition: return
	failed = true
	push_error(description)

func button(position: Vector2, index: MouseButton, pressed: bool, ctrl := false, double := false):
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = index
	event.pressed = pressed
	event.ctrl_pressed = ctrl
	event.double_click = double
	root.push_input(event, true)

func move(position: Vector2, mask: int):
	var event := InputEventMouseMotion.new()
	event.position = position
	event.button_mask = mask
	root.push_input(event, true)

func triangle_target(machine, label := "Mounted postcard") -> Dictionary:
	var arrays: Array = machine.sheet.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var uv := uvs[a] * .20 + uvs[b] * .37 + uvs[c] * .43
		if uv.x < .65 or uv.y > .30: continue
		var point: Vector3 = machine.sheet.to_global(points[a] * .20 + points[b] * .37 + points[c] * .43)
		var pos: Vector2 = machine.camera.unproject_position(point)
		if not Rect2(Vector2.ZERO, machine.size).has_point(pos): continue
		if machine.choose_grab(pos).get("label") != label: continue
		if machine.paper_grabs.sheet_hit(pos).point.distance_to(point) > .0002: continue
		return {"pos": pos, "uv": uv}
	return {}

func run():
	change_scene_to_file("res://Desk.tscn")
	for i in 6: await process_frame
	var desk = current_scene
	desk.test_mode = true
	desk.writer.reset()
	desk.load_practice_postcard()
	for i in 12: await process_frame
	var machine = desk.machine
	var flex = machine.postcard_flex
	var target := triangle_target(machine)
	check(not target.is_empty(), "The normal operator view exposes a grabbable postcard triangle")
	if not target.is_empty():
		var cursor: Vector2 = machine.get_global_transform_with_canvas() * target.pos
		var end := cursor + Vector2(40, -48)
		var rest: Dictionary = desk.writer.data.duplicate(true)
		move(cursor, 0)
		check(machine.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "Hover advertises the postcard")
		button(cursor, MOUSE_BUTTON_LEFT, true, true)
		button(cursor, MOUSE_BUTTON_LEFT, false, true)
		check(not flex.held and not flex.pinned and desk.writer.data == rest, "A stationary Ctrl click leaves the card alone")
		button(cursor, MOUSE_BUTTON_LEFT, true)
		move(end, MOUSE_BUTTON_MASK_LEFT)
		check(flex.held and flex.grip.distance_to(target.uv) < .0002, "Drag grips the interpolated material UV")
		check(flex.pull.length() > .03, "Drag displaces the held card")
		button(end, MOUSE_BUTTON_LEFT, false, true)
		check(not flex.held and flex.pinned, "Ctrl first applied on release pins the deformation")
		var pinned_pull: Vector3 = flex.pull
		var pinned_grip: Vector2 = flex.grip
		await process_frame
		var bent_target := triangle_target(machine)
		check(not bent_target.is_empty(), "The deformed postcard is still grabbable")
		if not bent_target.is_empty():
			cursor = machine.get_global_transform_with_canvas() * bent_target.pos
			end = cursor + Vector2(-50, 26)
			button(cursor, MOUSE_BUTTON_LEFT, true)
			move(end, MOUSE_BUTTON_MASK_LEFT)
			check(flex.held and flex.pull != pinned_pull, "A second drag changes the pinned pose")
			button(end, MOUSE_BUTTON_RIGHT, true)
			button(end, MOUSE_BUTTON_RIGHT, false)
			button(end, MOUSE_BUTTON_LEFT, false)
			check(not flex.held and flex.pinned and flex.pull == pinned_pull and flex.grip == pinned_grip, "Right click restores the earlier pinned grip and deformation")
			button(cursor, MOUSE_BUTTON_LEFT, true, true)
			move(end, MOUSE_BUTTON_MASK_LEFT)
			button(end, MOUSE_BUTTON_LEFT, false)
			check(not flex.held and not flex.pinned, "Ctrl held at press alone does not pin the card")
		flex.begin(Vector2(.75,.15))
		flex.drag(Vector3(.2,.18,.04))
		flex.finish(true,false)
		desk.writer.data.paper_side=.02
		desk.writer.data.paper_skew=.035
		desk.writer.data.edge_guide_mm=-84.
		machine.update_sheet()
		var crooked := triangle_target(machine)
		check(not crooked.is_empty(),"A crooked bent card stays reachable")
		if not crooked.is_empty():
			cursor = machine.get_global_transform_with_canvas()*crooked.pos
			var preserved: Dictionary = desk.writer.data.duplicate(true)
			var image: PackedByteArray = desk.writer.raster.get_data()
			button(cursor,MOUSE_BUTTON_LEFT,true,false,true)
			button(cursor,MOUSE_BUTTON_LEFT,false)
			check(machine.grab_owner==null and not flex.pinned and not flex.has_residue and not flex.held,"Double click reseats without grabbing")
			var card_side: float = -.84+desk.writer.dimensions().x*.025/desk.writer.PITCH*.5
			check(is_equal_approx(desk.writer.data.paper_side,card_side) and desk.writer.data.paper_skew==0.,"Reseat squares the postcard against the moved guide")
			for key in ["half","platen_half","ratchet_half","grip_half","edge_guide_mm","bail_left","bail_right","wear","ribbon_pos"]:
				check(desk.writer.data[key] == preserved[key],"Reseat preserves "+key)
			check(desk.writer.raster.get_data()==image,"Reseat preserves ink")
			desk.writer.data.paper_side=.015
			desk.writer.data.paper_skew=.025
			var used_button := false
			for candidate in desk.settings.find_children("*","Button",true,false):
				if candidate.text != "Straighten sheet":continue
				candidate.pressed.emit()
				used_button=true
				break
			check(used_button and is_equal_approx(desk.writer.data.paper_side,card_side) and desk.writer.data.paper_skew==0. and desk.writer.data.half==preserved.half,"Godiva's paper settings straighten at the same line")
		desk.writer.data.paper_loose = true
		var released := triangle_target(machine,"Loose sheet")
		check(not released.is_empty(),"Released postcard keeps its loose-sheet gesture")
		if not released.is_empty():
			var previous_feed: float = desk.writer.data.half
			cursor = machine.get_global_transform_with_canvas()*released.pos
			button(cursor,MOUSE_BUTTON_LEFT,true,false,true)
			button(cursor,MOUSE_BUTTON_LEFT,false)
			check(desk.writer.data.paper_loose and desk.writer.data.half==previous_feed,"Reseat leaves the release lever open and the current line unchanged")
		desk.load_next_sheet("Letter")
		desk.writer.data.half=14.
		desk.writer.data.paper_loose=true
		desk.writer.data.edge_guide_mm=-84.
		machine.paper_grabs.reset_default("Loose sheet")
		var letter_side: float = -.84+desk.writer.dimensions().x*.025/desk.writer.PITCH*.5
		check(is_equal_approx(desk.writer.data.paper_side,letter_side) and desk.writer.data.half==14. and desk.writer.data.paper_loose,"Legacy loose-sheet reset seats letter width without resetting feed")
	if not failed: print("GODIVA_POSTCARD_POINTER_MATCH")
	desk.mechanism_audio.stop_all()
	unload_current_scene()
	await process_frame
	quit(1 if failed else 0)
